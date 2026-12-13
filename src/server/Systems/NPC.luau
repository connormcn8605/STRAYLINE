--!strict
-- Hostile Stray scavengers. Simple, readable state machine per NPC:
--   patrol  -> wander between nearby waypoints
--   engage  -> target seen: face, aim (accuracy improves while tracking), shoot
--   search  -> target lost: walk to last known position, then give up
-- NPCs only perceive players who are on an expedition. Server-owned physics.
--
-- Known limits (see DEVELOPMENT.md): direct MoveTo (no pathfinding), no
-- cover usage, no squad behaviour, no hearing of gunshots beyond 40 studs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Species = require(Shared.Species)

local Server = script.Parent.Parent
local CharacterBuilder = require(Server.World.CharacterBuilder)
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local Combat = require(script.Parent.Combat)
local Loot = require(script.Parent.Loot)
local World = require(script.Parent.World)

local NPC = {}
NPC.priority = 70

local rng = Random.new()
local alive: { [Model]: boolean } = {}

local LOADOUTS = {
	{ weapon = "pistol_pm9", weight = 55 },
	{ weapon = "smg_kestrel", weight = 25 },
	{ weapon = "shotgun_tz12", weight = 15 },
	{ weapon = "rifle_vsk74", weight = 5 },
}

local function pickLoadout(): string
	local total = 0
	for _, l in LOADOUTS do
		total += l.weight
	end
	local r = rng:NextNumber() * total
	for _, l in LOADOUTS do
		r -= l.weight
		if r <= 0 then
			return l.weapon
		end
	end
	return LOADOUTS[1].weapon
end

local function randomAppearance(): any
	local a = Species.defaultAppearance(Species.ids[rng:NextInteger(1, #Species.ids)]) :: any
	a.outfit = rng:NextInteger(1, #Species.OUTFIT_PALETTE)
	a.fur = rng:NextInteger(1, #Species.FUR_PALETTE)
	a.scar = rng:NextInteger(0, #Species.SCARS - 1)
	return a
end

local function raidingTargets(): { { player: Player, root: BasePart, head: BasePart } }
	local list = {}
	for _, player in Players:GetPlayers() do
		local session = Sessions.get(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if
			session
			and session.mode == "raid"
			and not session.resolving
			and humanoid
			and humanoid.Health > 0
			and root
			and head
		then
			table.insert(list, { player = player, root = root, head = head })
		end
	end
	return list
end

local function lineOfSight(from: Vector3, toPart: BasePart, ignore: Model): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ignore }
	local dir = toPart.Position - from
	local result = workspace:Raycast(from, dir, params)
	return result ~= nil and result.Instance:IsDescendantOf(toPart.Parent :: Instance)
end

local function spawnNpc(home: Vector3)
	local rig = CharacterBuilder.newRig("Stray Scavenger")
	rig:SetAttribute("NPC", true)
	rig.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = rig:FindFirstChild("Head") :: BasePart
	if not humanoid or not root or not head then
		rig:Destroy()
		return
	end
	humanoid.MaxHealth = 85
	humanoid.Health = 85
	humanoid.WalkSpeed = 10
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false

	local weaponId = pickLoadout()
	local def = Items.get(weaponId)
	local weapon = def and def.weapon
	if not weapon then
		rig:Destroy()
		return
	end
	local gear = InvOps.emptyGear()
	gear.slots.weapon = InvOps.newItem(weaponId, 1, { a = weapon.mag, d = rng:NextInteger(30, 85) })
	if rng:NextNumber() < 0.3 then
		gear.slots.armor = InvOps.newItem("armor_workvest", 1, { d = rng:NextInteger(30, 80) })
	end
	if rng:NextNumber() < 0.25 then
		gear.slots.helmet = InvOps.newItem("helmet_steel", 1, { d = rng:NextInteger(30, 80) })
	end

	rig:PivotTo(CFrame.new(home + Vector3.new(0, 3, 0)) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0))
	rig.Parent = World.folder("NPCs")
	root:SetNetworkOwner(nil)
	CharacterBuilder.apply(rig, randomAppearance())
	CharacterBuilder.applyGear(rig, gear)
	alive[rig] = true

	-- brain ---------------------------------------------------------------------
	local waypoints = World.map().waypoints
	local state = "patrol"
	local target: Player? = nil
	local lastSeenPos: Vector3? = nil
	local lastSeenAt = 0
	local trackingSince = 0
	local nextShot = 0
	local ammo = weapon.mag
	local moveGoal: Vector3? = nil
	local lastProgressPos = root.Position
	local lastProgressAt = os.clock()
	local idleUntil = 0

	local function newPatrolGoal()
		local candidates = {}
		for _, wp in waypoints do
			local d = (wp - home).Magnitude
			if d < 160 then
				table.insert(candidates, wp)
			end
		end
		if #candidates == 0 then
			candidates = waypoints
		end
		moveGoal = candidates[rng:NextInteger(1, #candidates)]
			+ Vector3.new(rng:NextNumber() * 10 - 5, 0, rng:NextNumber() * 10 - 5)
	end

	local function face(pos: Vector3)
		local flat = Vector3.new(pos.X, root.Position.Y, pos.Z)
		if (flat - root.Position).Magnitude > 0.1 then
			root.CFrame = CFrame.lookAt(root.Position, flat)
		end
	end

	local function perceive(): (Player?, BasePart?)
		local best: Player?, bestHead: BasePart?, bestDist = nil, nil, math.huge
		local eye = head.Position
		for _, t in raidingTargets() do
			local offset = t.head.Position - eye
			local dist = offset.Magnitude
			if dist <= Config.NPC_SIGHT and dist < bestDist then
				local inFov = root.CFrame.LookVector:Dot(offset.Unit) >= Config.NPC_FOV_DOT
				local close = dist < 18
				local provoked = (Combat.lastAttackerOf(humanoid) or {} :: any).player == t.player
				if (inFov or close or provoked) and lineOfSight(eye, t.head, rig) then
					best, bestHead, bestDist = t.player, t.head, dist
				end
			end
		end
		return best, bestHead
	end

	task.spawn(function()
		while rig.Parent and humanoid.Health > 0 do
			task.wait(0.2)
			if humanoid.Health <= 0 then
				break
			end
			local now = os.clock()
			local seen, seenHead = perceive()
			if seen and seenHead then
				if state ~= "engage" or target ~= seen then
					trackingSince = now
					nextShot = math.max(nextShot, now + 0.5 + rng:NextNumber() * 0.4) -- reaction time
				end
				state = "engage"
				target = seen
				lastSeenPos = seenHead.Position
				lastSeenAt = now
			elseif state == "engage" then
				state = "search"
			end

			if state == "engage" and target and lastSeenPos then
				humanoid.AutoRotate = false
				face(lastSeenPos)
				local dist = (lastSeenPos - head.Position).Magnitude
				-- keep some distance with shotguns/pistols closing in, rifles holding
				if dist > weapon.range * 0.7 then
					humanoid:MoveTo(lastSeenPos)
				else
					humanoid:MoveTo(root.Position + root.CFrame.RightVector * (rng:NextNumber() * 6 - 3))
				end
				if now >= nextShot and seenHead then
					if ammo <= 0 then
						ammo = weapon.mag
						nextShot = now + weapon.reload
					else
						local tracked = now - trackingSince
						local spread = math.max(1.2, 7 - tracked * 1.6) + dist / 60
						local origin = head.Position + root.CFrame.LookVector * 1.2
						local aimPoint = seenHead.Position - Vector3.new(0, rng:NextNumber() * 1.6, 0)
						local hits = Combat.shoot(
							{ player = nil, name = "Stray scavenger" },
							{ rig },
							origin,
							(aimPoint - origin).Unit,
							weapon,
							spread
						)
						Net.fireAll("WeaponFx", nil, origin, hits, weaponId)
						ammo -= 1
						local interval = 60 / weapon.rpm
						if weapon.auto then
							interval = math.max(interval, 0.12) * (if rng:NextNumber() < 0.25 then 4 else 1) -- bursts
						else
							interval = math.max(interval, 0.45)
						end
						nextShot = now + interval + rng:NextNumber() * 0.15
					end
				end
			elseif state == "search" then
				humanoid.AutoRotate = true
				if lastSeenPos and now - lastSeenAt < 10 then
					humanoid:MoveTo(lastSeenPos)
					if (root.Position - lastSeenPos).Magnitude < 4 then
						lastSeenPos = nil
					end
				else
					state = "patrol"
					target = nil
					moveGoal = nil
				end
			else
				humanoid.AutoRotate = true
				if now < idleUntil then
					continue
				end
				if not moveGoal then
					newPatrolGoal()
				end
				local goal = moveGoal :: Vector3
				humanoid:MoveTo(goal)
				if (Vector3.new(goal.X, root.Position.Y, goal.Z) - root.Position).Magnitude < 4 then
					moveGoal = nil
					idleUntil = now + 2 + rng:NextNumber() * 5
				end
			end

			-- stuck detection
			if (root.Position - lastProgressPos).Magnitude > 2 then
				lastProgressPos = root.Position
				lastProgressAt = now
			elseif now - lastProgressAt > 3 and state ~= "engage" and now >= idleUntil then
				humanoid.Jump = true
				moveGoal = nil
				lastProgressAt = now
			end
		end
	end)

	humanoid.Died:Connect(function()
		alive[rig] = nil
		local items = {}
		local w = gear.slots.weapon
		if w then
			w.a = rng:NextInteger(0, weapon.mag)
			table.insert(items, w)
		end
		if gear.slots.armor then
			table.insert(items, gear.slots.armor)
		end
		if gear.slots.helmet then
			table.insert(items, gear.slots.helmet)
		end
		Loot.spawnBody(root.Position - Vector3.new(0, 2.6, 0), "Stray Scavenger", items, "NpcBody")
		task.delay(3, function()
			rig:Destroy()
		end)
		task.delay(Config.NPC_RESPAWN, function()
			NPC.spawnAwayFromPlayers()
		end)
	end)
end

function NPC.spawnAwayFromPlayers()
	local spawns = World.map().npcSpawns
	local targets = raidingTargets()
	for _ = 1, 10 do
		local home = spawns[rng:NextInteger(1, #spawns)]
		local ok = true
		for _, t in targets do
			if (t.root.Position - home).Magnitude < 90 then
				ok = false
			end
		end
		if ok then
			spawnNpc(home)
			return
		end
	end
end

function NPC.spawnAt(position: Vector3)
	spawnNpc(position)
end

function NPC.count(): number
	local n = 0
	for _ in alive do
		n += 1
	end
	return n
end

function NPC.start()
	local spawns = table.clone(World.map().npcSpawns)
	for i = 1, math.min(Config.NPC_COUNT, #spawns) do
		local idx = rng:NextInteger(1, #spawns)
		local home = table.remove(spawns, idx) :: Vector3
		task.spawn(spawnNpc, home)
		if i % 3 == 0 then
			task.wait() -- spread rig construction across frames
		end
	end
end

return NPC
