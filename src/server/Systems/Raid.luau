--!strict
-- The expedition loop: hideout -> deploy -> loot/fight -> extract or die.
--
-- Slice model: the map lives in the same server as the hideout and every
-- player runs their own expedition clock inside it (other raiders are live
-- PvP threats). Moving to TeleportService reserved servers per expedition is
-- tracked in DEVELOPMENT.md; this module is the only one that would change.
--
-- Persistence rule: a main-character deploy sets profile.inRaid = true.
-- Only a successful extraction clears it without penalty. A disconnect or
-- crash leaves it set, and PlayerData applies the death penalty on next load.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Guard = require(Shared.Util.Guard)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Types = require(Shared.Types)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local Characters = require(script.Parent.Characters)
local Loot = require(script.Parent.Loot)
local PlayerData = require(script.Parent.PlayerData)
local Survival = require(script.Parent.Survival)
local World = require(script.Parent.World)

local Raid = {}
Raid.priority = 60

local rng = Random.new()

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function sendState(player: Player)
	local session = Sessions.get(player)
	if not session then
		return
	end
	local state: Types.RaidState
	if session.mode == "raid" then
		local extracts: { Types.ExtractInfo } = {}
		for _, z in session.extracts do
			table.insert(extracts, { name = z.name, position = z.cframe.Position })
		end
		state = {
			mode = "raid",
			kind = session.kind,
			endsAt = workspace:GetServerTimeNow() + (session.raidEndsAt - os.clock()),
			extracts = extracts,
		}
	else
		state = { mode = "hideout" }
	end
	Net.fire("RaidState", player, state)
end

-- A free randomized kit for Stray runs.
local function strayKit(): Types.Gear
	local gear = InvOps.emptyGear()
	local roll = rng:NextNumber()
	local weaponId = if roll < 0.55
		then "pistol_pm9"
		elseif roll < 0.75 then "smg_kestrel"
		elseif roll < 0.93 then "shotgun_tz12"
		else "rifle_m91"
	local def = Items.get(weaponId)
	local weapon = def and def.weapon
	if weapon then
		gear.slots.weapon = InvOps.newItem(weaponId, 1, { a = weapon.mag, d = rng:NextInteger(35, 80) })
		local pw, ph = InvOps.gearGridSize(gear, "pockets")
		InvOps.store(
			gear.pockets,
			pw,
			ph,
			InvOps.newItem(
				weapon.ammo,
				math.min(Items.maxStack(weapon.ammo), weapon.mag * rng:NextInteger(1, 3))
			)
		)
	end
	if rng:NextNumber() < 0.45 then
		gear.slots.armor = InvOps.newItem("armor_workvest", 1, { d = rng:NextInteger(30, 70) })
	end
	if rng:NextNumber() < 0.5 then
		gear.slots.backpack = InvOps.newItem("bp_duffel")
	end
	local pw, ph = InvOps.gearGridSize(gear, "pockets")
	InvOps.store(gear.pockets, pw, ph, InvOps.newItem("med_bandage"))
	InvOps.store(
		gear.pockets,
		pw,
		ph,
		InvOps.newItem(if rng:NextNumber() < 0.5 then "food_crackers" else "food_sprats")
	)
	return gear
end

local function pickSpawn(player: Player): CFrame
	local spawns = World.map().spawns
	local others: { Vector3 } = {}
	for other, s in Sessions.all() do
		local root = rootOf(other)
		if other ~= player and s.mode == "raid" and root then
			table.insert(others, root.Position)
		end
	end
	if #others == 0 then
		return spawns[rng:NextInteger(1, #spawns)]
	end
	local best, bestScore = spawns[1], -math.huge
	for _, cf in spawns do
		local nearest = math.huge
		for _, pos in others do
			nearest = math.min(nearest, (cf.Position - pos).Magnitude)
		end
		nearest += rng:NextNumber() * 40 -- don't be fully predictable
		if nearest > bestScore then
			best, bestScore = cf, nearest
		end
	end
	return best
end

local function rollExtracts(): { Sessions.ExtractZone }
	local list: { Sessions.ExtractZone } = {}
	for _, e in World.map().extracts do
		if e.always or rng:NextNumber() < e.chance then
			table.insert(list, { name = e.name, cframe = e.cframe, size = e.size })
		end
	end
	return list
end

-- With StreamingEnabled the destination may not exist on the client yet;
-- ask for it first so the character doesn't land in an unloaded void.
local function streamTo(player: Player, position: Vector3)
	pcall(function()
		player:RequestStreamAroundAsync(position, 4)
	end)
end

local function teleportToHideout(player: Player)
	local target = World.hideout().spawn * CFrame.new(rng:NextNumber() * 4 - 2, 0, rng:NextNumber() * 4 - 2)
	streamTo(player, target.Position)
	local character = player.Character
	if character then
		character:PivotTo(target)
	end
end

local function onDeploy(player: Player, kind: unknown)
	if not Guard.oneOf(kind, { "main", "stray" }) then
		return
	end
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not profile
		or not session
		or session.mode ~= "hideout"
		or session.resolving
		or not character
		or not humanoid
		or humanoid.Health <= 0
	then
		return
	end
	if kind == "stray" then
		if os.time() < profile.strayReadyAt then
			Net.fire("Notify", player, "Stray run is on cooldown.", "warn")
			return
		end
		session.strayGear = strayKit()
		profile.strayReadyAt = os.time() + Config.STRAY_COOLDOWN
		profile.stats.strayRuns += 1
		humanoid.Health = humanoid.MaxHealth
	else
		profile.inRaid = true
		profile.stats.raids += 1
	end
	Loot.close(player)
	session.mode = "raid"
	session.kind = kind :: any
	session.raidStartedAt = os.clock()
	session.raidEndsAt = os.clock() + Config.RAID_DURATION
	session.kills = 0
	session.extracts = rollExtracts()
	session.extractZone = nil
	session.extractProgress = 0
	session.lastHitBy = nil
	Survival.resetStatus(player)
	local spawnCf = pickSpawn(player)
	streamTo(player, spawnCf.Position) -- yields briefly; session is already in raid mode so re-deploys are rejected
	if player.Character ~= character then
		return
	end
	character:PivotTo(spawnCf)
	Characters.refreshGear(player)
	PlayerData.markDirty(player)
	sendState(player)
	Survival.publish(player)
	Net.fire("Notify", player, World.map().name, "title")
end

-- End the current expedition. outcome: "extracted" | "killed" | "mia"
function Raid.resolve(player: Player, outcome: "extracted" | "killed" | "mia", extractName: string?)
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session or session.mode ~= "raid" or session.resolving then
		return
	end
	session.resolving = true
	Loot.close(player)
	local kind: "main" | "stray" = session.kind or "main"
	local gear = Sessions.activeGear(player, profile)
	local duration = os.clock() - session.raidStartedAt
	local carried = InvOps.gearItems(gear)
	local lootValue = InvOps.value(carried)
	local xp = math.floor(duration / 60) * Config.XP_SURVIVAL_PER_MIN
	local killer: string? = nil

	if outcome == "extracted" then
		xp += Config.XP_EXTRACT + math.floor(lootValue * Config.XP_LOOT_FRACTION)
		profile.stats.extracts += 1
		profile.stats.bestHaul = math.max(profile.stats.bestHaul, lootValue)
		if kind == "stray" then
			local lost = 0
			for _, it in carried do
				lost += InvOps.store(profile.stash, Config.STASH_W, Config.STASH_H, it)
			end
			if lost > 0 then
				Net.fire("Notify", player, "Stash full - some Stray loot was left behind.", "warn")
			end
		end
		profile.inRaid = false
	else
		lootValue = 0
		local body: { Types.ItemInstance } = {}
		for _, slot in InvOps.SLOTS do
			local it = gear.slots[slot]
			if it then
				table.insert(body, it)
			end
		end
		for _, list in { gear.pockets, gear.backpack } do
			for _, it in list do
				table.insert(body, it)
			end
		end
		local root = rootOf(player)
		if outcome == "killed" and root and #body > 0 then
			Loot.spawnBody(root.Position - Vector3.new(0, 2.6, 0), player.DisplayName, body, nil)
		end
		if kind == "main" then
			local secure = profile.gear.secure
			profile.gear = InvOps.emptyGear()
			profile.gear.secure = secure
			profile.inRaid = false
		end
		profile.stats.deaths += 1
		if outcome == "mia" then
			profile.stats.mia += 1
		end
		if session.lastHitBy then
			killer = session.lastHitBy.name
		end
	end
	profile.xp += xp

	local result: Types.RaidResult = {
		outcome = outcome,
		kind = kind,
		duration = duration,
		kills = session.kills,
		lootValue = lootValue,
		xp = xp,
		extractName = extractName,
		killer = killer,
	}
	session.mode = "hideout"
	session.kind = nil
	session.strayGear = nil
	session.extracts = {}
	session.extractZone = nil
	session.extractProgress = 0
	session.lastHitBy = nil
	Survival.resetStatus(player)
	Net.fire("ExtractProgress", player, nil, 0)
	Net.fire("RaidResult", player, result)
	sendState(player)
	PlayerData.markDirty(player)

	if outcome == "extracted" then
		teleportToHideout(player)
		Characters.refreshGear(player)
		session.resolving = false
	elseif outcome == "mia" then
		session.resolving = false
		Sessions.respawn(player)
	else
		task.delay(Config.RESPAWN_DELAY, function()
			session.resolving = false
			if player.Parent then
				Sessions.respawn(player)
			end
		end)
	end
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		local session = Sessions.get(player)
		if not session then
			return
		end
		if session.mode == "raid" then
			Raid.resolve(player, "killed")
		elseif not session.resolving then
			task.delay(Config.RESPAWN_DELAY, function()
				if player.Parent and player.Character == character then
					Sessions.respawn(player)
				end
			end)
		end
	end)
	-- characters always (re)spawn in the hideout
	task.defer(function()
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and not World.isInHideout(root.Position) then
			teleportToHideout(player)
		end
	end)
	Survival.publish(player)
end

local function inZone(pos: Vector3, zone: Sessions.ExtractZone): boolean
	local localPos = zone.cframe:PointToObjectSpace(pos)
	local half = zone.size / 2
	return math.abs(localPos.X) <= half.X
		and math.abs(localPos.Y) <= half.Y
		and math.abs(localPos.Z) <= half.Z
end

-- Dev/QA helpers --------------------------------------------------------------
function Raid.setTimeLeft(player: Player, seconds: number)
	local session = Sessions.get(player)
	if session and session.mode == "raid" then
		session.raidEndsAt = os.clock() + seconds
		sendState(player)
	end
end

function Raid.init()
	PlayerData.Loaded:Connect(function(player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		sendState(player)
		Sessions.respawn(player)
	end)
	Net.on("Deploy", onDeploy)
end

function Raid.start()
	local accum = 0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.25 then
			return
		end
		local step = accum
		accum = 0
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local session = Sessions.get(player)
			if not session or session.mode ~= "raid" or session.resolving then
				continue
			end
			if now >= session.raidEndsAt then
				Raid.resolve(player, "mia")
				continue
			end
			local root = rootOf(player)
			local zoneName: string? = nil
			if root then
				for _, zone in session.extracts do
					if inZone(root.Position, zone) then
						zoneName = zone.name
						break
					end
				end
			end
			if zoneName then
				if session.extractZone ~= zoneName then
					session.extractZone = zoneName
					session.extractProgress = 0
				end
				session.extractProgress += step
				Net.fire(
					"ExtractProgress",
					player,
					zoneName,
					math.clamp(session.extractProgress / Config.EXTRACT_TIME, 0, 1)
				)
				if session.extractProgress >= Config.EXTRACT_TIME then
					Raid.resolve(player, "extracted", zoneName)
				end
			elseif session.extractZone then
				session.extractZone = nil
				session.extractProgress = 0
				Net.fire("ExtractProgress", player, nil, 0)
			end
		end
	end)
end

return Raid
