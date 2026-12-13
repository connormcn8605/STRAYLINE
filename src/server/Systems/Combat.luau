--!strict
-- Hitscan weapons. The client sends (origin, direction) for each shot; the
-- server checks fire rate, ammo, reload/use state and that the origin is at
-- the shooter's head, then raycasts and computes damage from the SERVER item
-- catalogue. Armor, headshots, limb multipliers, range falloff, kill credit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Guard = require(Shared.Util.Guard)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local PlayerData = require(script.Parent.PlayerData)
local Survival = require(script.Parent.Survival)

export type Attacker = { player: Player?, name: string }

local Combat = {}
Combat.priority = 45

-- (victim humanoid, attacker) fired once when something dies to a weapon.
Combat.Killed = Signal.new() :: Signal.Signal<Humanoid, Attacker>

local lastAttacker: { [Humanoid]: Attacker } = setmetatable({}, { __mode = "k" }) :: any
local rng = Random.new()

local function limbMultiplier(partName: string): number
	if partName == "Head" then
		return Config.HEADSHOT_MULT
	end
	if partName:find("Arm") or partName:find("Hand") or partName:find("Leg") or partName:find("Foot") then
		return Config.LIMB_MULT
	end
	return 1
end

function Combat.lastAttackerOf(humanoid: Humanoid): Attacker?
	return lastAttacker[humanoid]
end

-- Can `attacker` hurt the model that owns `humanoid` right now?
local function canDamage(attacker: Attacker, model: Model): boolean
	local attackerSession = attacker.player and Sessions.get(attacker.player)
	local attackerInRaid = attacker.player == nil
		or (attackerSession ~= nil and attackerSession.mode == "raid")
	if model:GetAttribute("TrainingDummy") then
		return attacker.player ~= nil and not attackerInRaid
	end
	if model:GetAttribute("NPC") then
		return attacker.player ~= nil and attackerInRaid -- no NPC friendly fire
	end
	local victim = Players:GetPlayerFromCharacter(model)
	if victim then
		return attackerInRaid and Sessions.inRaid(victim) and victim ~= attacker.player
	end
	return false
end

-- Apply damage with armor. Returns (damage dealt, killed).
function Combat.damage(
	humanoid: Humanoid,
	amount: number,
	partName: string,
	attacker: Attacker,
	fromPos: Vector3?
): (number, boolean)
	local model = humanoid.Parent
	if not model or not model:IsA("Model") or humanoid.Health <= 0 then
		return 0, false
	end
	if not canDamage(attacker, model) then
		return 0, false
	end
	local victim = Players:GetPlayerFromCharacter(model)
	if victim then
		local profile = PlayerData.get(victim)
		if profile then
			local gear = Sessions.activeGear(victim, profile)
			local slot = if partName == "Head"
				then "helmet"
				elseif partName:find("Torso") then "armor"
				else nil
			local piece = slot and gear.slots[slot]
			local def = piece and Items.get(piece.id)
			if piece and def and def.protection then
				local cond = (piece.d or 100) / 100
				amount *= 1 - def.protection * cond
				piece.d = math.max(0, (piece.d or 100) - amount * 0.6)
			end
		end
		local session = Sessions.get(victim)
		if session then
			session.lastHitBy = { name = attacker.name, player = attacker.player, time = os.clock() }
		end
		Net.fire("Hurt", victim, fromPos, amount)
		Survival.onHit(victim, partName)
	end
	if model:GetAttribute("TrainingDummy") then
		-- range dummies report damage but never die (a dead Humanoid can't be revived)
		if attacker.player then
			Net.fire(
				"Notify",
				attacker.player,
				string.format("%s: %.0f dmg (%s)", model.Name, amount, partName),
				"info"
			)
		end
		return amount, false
	end
	lastAttacker[humanoid] = attacker
	humanoid:TakeDamage(amount)
	local killed = humanoid.Health <= 0
	if killed then
		if attacker.player then
			local s = Sessions.get(attacker.player)
			local p = PlayerData.get(attacker.player)
			if s and p and not model:GetAttribute("TrainingDummy") then
				s.kills += 1
				if victim then
					p.stats.kills += 1
					p.xp += Config.XP_PER_PLAYER_KILL
				else
					p.stats.npcKills += 1
					p.xp += Config.XP_PER_NPC_KILL
				end
				PlayerData.markDirty(attacker.player)
			end
		end
		Combat.Killed:Fire(humanoid, attacker)
	end
	return amount, killed
end

local function spreadDir(dir: Vector3, degrees: number): Vector3
	local cf = CFrame.lookAt(Vector3.zero, dir)
	local a = rng:NextNumber() * math.pi * 2
	local r = math.rad(degrees) * math.sqrt(rng:NextNumber())
	return (cf * CFrame.Angles(math.cos(a) * r, math.sin(a) * r, 0)).LookVector
end

-- Shared raycast used by players and NPCs. Returns hit positions for FX.
function Combat.shoot(
	attacker: Attacker,
	ignore: { Instance },
	origin: Vector3,
	direction: Vector3,
	weapon: Items.WeaponStats,
	extraSpread: number?
): ({ Vector3 }, boolean, boolean)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hits: { Vector3 } = {}
	local anyHit, anyKill = false, false
	local pellets = weapon.pellets or 1
	for _ = 1, pellets do
		local dir = direction
		if pellets > 1 then
			dir = spreadDir(direction, weapon.spread)
		elseif extraSpread and extraSpread > 0 then
			dir = spreadDir(direction, extraSpread)
		end
		local result = workspace:Raycast(origin, dir * weapon.range, params)
		if result then
			table.insert(hits, result.Position)
			local model = result.Instance:FindFirstAncestorOfClass("Model")
			local humanoid = model and model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				local dist = (result.Position - origin).Magnitude
				local falloff = 1 + (weapon.falloff - 1) * math.clamp(dist / weapon.range, 0, 1)
				local dmg = weapon.damage * falloff * limbMultiplier(result.Instance.Name)
				local dealt, killed = Combat.damage(humanoid, dmg, result.Instance.Name, attacker, origin)
				if dealt > 0 then
					anyHit = true
				end
				anyKill = anyKill or killed
			end
		else
			table.insert(hits, origin + dir * weapon.range)
		end
	end
	return hits, anyHit, anyKill
end

local function onFire(player: Player, origin: unknown, direction: unknown)
	if not Guard.vec3(origin) or not Guard.vec3(direction) then
		return
	end
	local dir = direction :: Vector3
	if dir.Magnitude < 0.5 or dir.Magnitude > 1.5 then
		return
	end
	dir = dir.Unit
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not profile or not session or not character or not humanoid or not head or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if session.resolving or now < session.reloadingUntil or now < session.usingUntil then
		return
	end
	local gear = Sessions.activeGear(player, profile)
	local item = gear.slots.weapon
	local def = item and Items.get(item.id)
	local weapon = def and def.weapon
	if not item or not weapon then
		return
	end
	if now - session.lastShot < (60 / weapon.rpm) * Config.FIRE_RATE_TOLERANCE then
		return
	end
	if ((origin :: Vector3) - head.Position).Magnitude > Config.MAX_MUZZLE_OFFSET then
		return
	end
	local inRaid = session.mode == "raid"
	if inRaid then
		if (item.a or 0) <= 0 then
			return
		end
		item.a = (item.a or 0) - 1
		item.d = math.max(0, (item.d or 100) - 0.04)
	end
	session.lastShot = now

	local ignore: { Instance } = { character }
	local hits, anyHit, anyKill =
		Combat.shoot({ player = player, name = player.DisplayName }, ignore, origin :: Vector3, dir, weapon)
	Net.fireAll("WeaponFx", player, origin, hits, item.id)
	if anyHit then
		Net.fire("HitMarker", player, anyKill)
	end
	if inRaid and item.a == 0 then
		PlayerData.markDirty(player)
	end
end

local function onReload(player: Player)
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session or session.resolving then
		return
	end
	local now = os.clock()
	if now < session.reloadingUntil or now < session.usingUntil then
		return
	end
	local gear = Sessions.activeGear(player, profile)
	local item = gear.slots.weapon
	local def = item and Items.get(item.id)
	local weapon = def and def.weapon
	if not item or not weapon then
		return
	end
	local need = weapon.mag - (item.a or 0)
	if need <= 0 then
		return
	end
	local inRaid = session.mode == "raid"
	if inRaid and InvOps.countAmmo(gear, weapon.ammo) <= 0 then
		local ammoDef = Items.get(weapon.ammo)
		Net.fire(
			"Notify",
			player,
			"No " .. (if ammoDef then ammoDef.name else "ammo") .. " in pockets or backpack.",
			"warn"
		)
		return
	end
	session.reloadingUntil = now + weapon.reload
	Net.fire("ActionProgress", player, "Reloading", weapon.reload)
	local uid = item.uid
	task.delay(weapon.reload, function()
		local p = PlayerData.get(player)
		local s = Sessions.get(player)
		if not p or not s or s.resolving then
			return
		end
		local g = Sessions.activeGear(player, p)
		local current = g.slots.weapon
		if not current or current.uid ~= uid then
			return
		end
		local missing = weapon.mag - (current.a or 0)
		if s.mode == "raid" then
			current.a = (current.a or 0) + InvOps.takeAmmo(g, weapon.ammo, missing)
		else
			current.a = weapon.mag -- range ammo is free
		end
		PlayerData.markDirty(player)
	end)
end

function Combat.init()
	Net.on("Fire", onFire)
	Net.on("Reload", onReload)
end

return Combat
