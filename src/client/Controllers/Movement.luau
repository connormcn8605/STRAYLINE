--!strict
-- First-person movement feel: stamina-limited sprint and jumps, crouch,
-- weight/fracture penalties (from server-set character attributes), head
-- bob, and breathing sway that grows with exhaustion and low health.
--
-- Note: character movement is client-simulated on Roblox. Server-side speed
-- sanity checks are a listed TODO; nothing valuable is gated on movement.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local Client = script.Parent.Parent
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local HUD = require(script.Parent.HUD)

local Movement = {}
Movement.priority = 30

local player = Players.LocalPlayer
local stamina = Config.STAMINA_MAX
local exhausted = false
local lastDrain = 0
local sprintHeld = false
local bobTime = 0
local breathTime = 0
local currentOffset = Vector3.zero

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function onCharacter(character: Model)
	local hum = character:WaitForChild("Humanoid") :: Humanoid
	stamina = Config.STAMINA_MAX
	exhausted = false
	State.flags.crouching = false
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			stamina = math.max(0, stamina - Config.STAMINA_JUMP_COST)
			lastDrain = os.clock()
		end
	end)
end

function Movement.applyCameraMode()
	if State.flags.scriptedCamera then
		player.CameraMode = Enum.CameraMode.Classic
	else
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	end
end

function Movement.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.LeftShift then
			sprintHeld = true
		end
		if processed or Root.isMenuOpen() then
			return
		end
		if input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl then
			State.flags.crouching = not State.flags.crouching
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift then
			sprintHeld = false
		end
	end)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

function Movement.start()
	local camera = workspace.CurrentCamera
	camera.FieldOfView = 72
	RunService.RenderStepped:Connect(function(dt: number)
		Movement.applyCameraMode()
		local hum = humanoid()
		local character = player.Character
		if not hum or not character or hum.Health <= 0 then
			return
		end
		local overweight = (character:GetAttribute("Overweight") or 0) :: number
		local fracture = character:GetAttribute("Fracture") == true
		local moving = hum.MoveDirection.Magnitude > 0.1
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local forward = root and hum.MoveDirection:Dot(root.CFrame.LookVector) > 0.3

		local canSprint = sprintHeld
			and moving
			and forward
			and not exhausted
			and not fracture
			and not State.flags.ads
			and not State.flags.crouching
			and overweight < 0.95
			and not Root.isMenuOpen()
		State.flags.sprinting = canSprint == true

		-- stamina
		if State.flags.sprinting then
			stamina = math.max(0, stamina - Config.STAMINA_SPRINT_COST * (1 + overweight) * dt)
			lastDrain = os.clock()
			if stamina <= 0 then
				exhausted = true
			end
		elseif os.clock() - lastDrain > Config.STAMINA_REGEN_DELAY then
			stamina =
				math.min(Config.STAMINA_MAX, stamina + Config.STAMINA_REGEN * (1 - overweight * 0.5) * dt)
		end
		if exhausted and stamina >= Config.STAMINA_EXHAUSTED_UNTIL then
			exhausted = false
		end
		HUD.setStamina(stamina, Config.STAMINA_MAX)

		-- speed
		local speed = Config.WALK_SPEED
		if State.flags.sprinting then
			speed = Config.SPRINT_SPEED
		elseif State.flags.crouching then
			speed = Config.CROUCH_SPEED
		elseif State.flags.ads then
			speed = Config.ADS_SPEED
		end
		speed *= 1 - overweight * 0.6
		if fracture then
			speed *= 0.65
		end
		local frozen = State.flags.scriptedCamera -- title screen / mirror
		hum.WalkSpeed = if frozen then 0 else speed
		hum.JumpHeight = if not frozen
				and stamina >= Config.STAMINA_JUMP_COST
				and not State.flags.crouching
				and overweight < 0.8
			then 4.4
			else 0

		-- camera offset: crouch + head bob + breathing
		local target = if State.flags.crouching then Vector3.new(0, -1.6, 0) else Vector3.zero
		if moving and hum.FloorMaterial ~= Enum.Material.Air then
			bobTime += dt * speed * 0.75
			local amp = if State.flags.sprinting then 0.12 else 0.05
			target += Vector3.new(math.cos(bobTime * 0.5) * amp, math.abs(math.sin(bobTime * 0.5)) * amp, 0)
		end
		local exhaustion = 1 - stamina / Config.STAMINA_MAX
		local hurt = 1 - hum.Health / hum.MaxHealth
		breathTime += dt * (1.2 + exhaustion * 2.5)
		local breath = (0.015 + exhaustion * 0.05 + hurt * 0.03) * (if State.flags.ads then 1.6 else 1)
		target += Vector3.new(0, math.sin(breathTime) * breath, 0)
		currentOffset = currentOffset:Lerp(target, math.clamp(dt * 10, 0, 1))
		hum.CameraOffset = currentOffset
	end)
end

function Movement.stamina(): number
	return stamina
end

return Movement
