--!strict
-- Hunger, hydration, bleeding, fractures, carry weight and hideout recovery.
-- Humanoid.Health is the health source of truth (default regen is disabled
-- by the empty StarterCharacterScripts/Health script). Movement penalties are
-- published as character attributes for the client movement controller.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Net = require(Shared.Net)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local PlayerData = require(script.Parent.PlayerData)

local Survival = {}
Survival.priority = 40

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function Survival.applyUse(player: Player, use: Items.UseEffect)
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	local humanoid = humanoidOf(player)
	if not profile or not session or not humanoid or humanoid.Health <= 0 then
		return
	end
	if use.heal then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + use.heal)
	end
	if use.hunger then
		profile.hunger = math.clamp(profile.hunger + use.hunger, 0, 100)
	end
	if use.hydration then
		profile.hydration = math.clamp(profile.hydration + use.hydration, 0, 100)
	end
	if use.stopBleed then
		session.bleeding = false
	end
	if use.fixFracture then
		session.fracture = false
	end
	Survival.publish(player)
end

-- Called by Combat after a player takes a hit.
function Survival.onHit(player: Player, partName: string)
	local session = Sessions.get(player)
	if not session or session.mode ~= "raid" then
		return
	end
	if math.random() < Config.BLEED_CHANCE then
		session.bleeding = true
	end
	if partName:find("Leg") or partName:find("Foot") then
		if math.random() < Config.FRACTURE_CHANCE then
			session.fracture = true
		end
	end
	Survival.publish(player)
end

function Survival.resetStatus(player: Player)
	local session = Sessions.get(player)
	if session then
		session.bleeding = false
		session.fracture = false
	end
end

-- Push attributes for the movement controller and the HUD vitals packet.
function Survival.publish(player: Player)
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	local character = player.Character
	local humanoid = humanoidOf(player)
	if not profile or not session or not character or not humanoid then
		return
	end
	local gear = Sessions.activeGear(player, profile)
	local weight = InvOps.weight(gear)
	local over = math.clamp((weight - Config.CARRY_COMFORT) / (Config.CARRY_MAX - Config.CARRY_COMFORT), 0, 1)
	character:SetAttribute("Weight", weight)
	character:SetAttribute("Overweight", over)
	character:SetAttribute("Fracture", session.fracture)
	character:SetAttribute("Bleeding", session.bleeding)
	Net.fire("Vitals", player, {
		hp = humanoid.Health,
		maxHp = humanoid.MaxHealth,
		hunger = profile.hunger,
		hydration = profile.hydration,
		bleeding = session.bleeding,
		fracture = session.fracture,
		weight = weight,
	})
end

local function tick(player: Player, dt: number)
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	local humanoid = humanoidOf(player)
	if not profile or not session or not humanoid or humanoid.Health <= 0 then
		return
	end
	if session.mode == "raid" then
		profile.hunger = math.max(0, profile.hunger - Config.HUNGER_DRAIN * dt)
		profile.hydration = math.max(0, profile.hydration - Config.HYDRATION_DRAIN * dt)
		local damage = 0
		if profile.hunger <= 0 then
			damage += Config.STARVING_DAMAGE * dt
		end
		if profile.hydration <= 0 then
			damage += Config.STARVING_DAMAGE * dt
		end
		if session.bleeding then
			damage += Config.BLEED_DAMAGE * dt
		end
		if damage > 0 then
			if session.bleeding and humanoid.Health - damage <= 0 then
				session.lastHitBy = session.lastHitBy
					or { name = "Blood loss", player = nil, time = os.clock() }
			end
			humanoid:TakeDamage(damage)
		end
	else
		local regen = Config.HIDEOUT_REGEN * dt
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + regen * 2)
		profile.hunger = math.min(100, profile.hunger + regen)
		profile.hydration = math.min(100, profile.hydration + regen)
	end
	Survival.publish(player)
end

function Survival.start()
	local last = os.clock()
	while true do
		task.wait(1)
		local now = os.clock()
		local dt = now - last
		last = now
		for _, player in Players:GetPlayers() do
			tick(player, dt)
		end
	end
end

return Survival
