--!strict
-- Applies each player's saved appearance and equipment visuals to their
-- character, and handles customization requests from the hideout mirror.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Species = require(Shared.Species)

local Server = script.Parent.Parent
local CharacterBuilder = require(Server.World.CharacterBuilder)
local Sessions = require(Server.Lib.Sessions)
local PlayerData = require(script.Parent.PlayerData)

local Characters = {}
Characters.priority = 20

local pendingAppearance: { [Player]: boolean } = {}

function Characters.refreshGear(player: Player)
	local profile = PlayerData.get(player)
	local character = player.Character
	if profile and character then
		CharacterBuilder.applyGear(character, Sessions.activeGear(player, profile))
	end
end

function Characters.refreshAll(player: Player)
	local profile = PlayerData.get(player)
	local character = player.Character
	if profile and character then
		CharacterBuilder.apply(character, profile.appearance)
		CharacterBuilder.applyGear(character, Sessions.activeGear(player, profile))
	end
end

local warnedR6 = false

-- Every player must spawn as R15 (the anthropomorphic builder attaches to
-- R15 parts). Rather than relying on Game Settings > Avatar, build an R15
-- StarterCharacter at boot: Roblox spawns everyone from it when present.
local function installStarterCharacter()
	local StarterPlayer = game:GetService("StarterPlayer")
	if StarterPlayer:FindFirstChild("StarterCharacter") then
		return
	end
	local ok, err = pcall(function()
		local rig = CharacterBuilder.newRig("StarterCharacter")
		-- Roblox adds its default Animate script on spawn; avoid running two
		local animate = rig:FindFirstChild("Animate")
		if animate then
			animate:Destroy()
		end
		local humanoid = rig:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.UseJumpPower = false
			humanoid.JumpHeight = 4.4
			humanoid.WalkSpeed = Config.WALK_SPEED
		end
		rig.Parent = StarterPlayer
	end)
	if not ok then
		warn(
			`[Characters] couldn't build the R15 StarterCharacter ({err}); set Game Settings > Avatar to R15`
		)
	end
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid or character.Parent == nil then
		return
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		if not warnedR6 then
			warnedR6 = true
			warn(
				"[Characters] character spawned as R6; animal features need R15 (Game Settings > Avatar > R15)"
			)
		end
		return
	end
	character:WaitForChild("UpperTorso", 10)
	character:WaitForChild("Head", 10)
	humanoid.UseJumpPower = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.MaxHealth = Config.MAX_HEALTH
	humanoid.Health = Config.MAX_HEALTH
	humanoid.BreakJointsOnDeath = false
	Characters.refreshAll(player)
end

function Characters.init()
	installStarterCharacter() -- yields briefly; runs before any player is loaded
	PlayerData.Loaded:Connect(function(player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end)

	Net.on("SetAppearance", function(player, raw)
		local session = Sessions.get(player)
		local profile = PlayerData.get(player)
		if not session or not profile or session.mode ~= "hideout" then
			return
		end
		local clean = Species.sanitize(raw)
		if not clean then
			return
		end
		profile.appearance = clean :: any
		PlayerData.markDirty(player)
		-- coalesce rapid slider changes into one rebuild per frame
		if not pendingAppearance[player] then
			pendingAppearance[player] = true
			task.defer(function()
				pendingAppearance[player] = nil
				Characters.refreshAll(player)
			end)
		end
	end)
end

return Characters
