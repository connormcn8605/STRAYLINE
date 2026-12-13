--!strict
-- Title screen shown on join: logotype over a slow orbit of your own
-- character in the hideout (the "animated character preview"). Also turns
-- off core UI that doesn't belong in this game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Util.Format)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local Theme = require(Client.UI.Theme)

local New = Create.New

local Title = {}
Title.priority = 10

local player = Players.LocalPlayer
local screen: Frame
local status: TextLabel
local enter: TextButton
local orbit = 0
local music: Sound? = nil

local function disableCoreGui()
	for _, t in
		{
			Enum.CoreGuiType.PlayerList,
			Enum.CoreGuiType.Backpack,
			Enum.CoreGuiType.Health,
			Enum.CoreGuiType.EmotesMenu,
		}
	do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(t, false)
		end)
	end
end

local function showCharacter(character: Model?)
	if not character then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
		end
	end
end

local function enterGame()
	if State.flags.entered then
		return
	end
	TweenService:Create(screen, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
	for _, d in screen:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			TweenService:Create(d, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 })
				:Play()
		end
	end
	task.wait(0.8)
	screen.Visible = false
	Root.popMenu("Title")
	State.flags.scriptedCamera = false
	State.flags.entered = true
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	if music then
		TweenService:Create(music, TweenInfo.new(3), { Volume = 0 }):Play()
	end
end

function Title.init()
	disableCoreGui()
	screen = New("Frame", {
		Name = "Title",
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = Root.layer("Overlay"),
	})
	local column = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 90, 0.5, 0),
		Size = UDim2.fromOffset(620, 420),
		Parent = screen,
	})
	Root.addScale(column)
	Create.label("STRAYLINE", 96, {
		Font = Theme.fontHead,
		TextColor3 = Theme.text,
		Size = UDim2.new(1, 0, 0, 100),
		Parent = column,
	})
	Create.label("VYRANSK EXCLUSION ZONE", 22, {
		Font = Theme.fontHead,
		TextColor3 = Theme.accent,
		Position = UDim2.fromOffset(4, 100),
		Parent = column,
	})
	Create.label("Prototype " .. Config.VERSION, 14, {
		Font = Theme.fontMono,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(4, 130),
		Parent = column,
	})
	status = Create.label("Restoring your profile...", 16, {
		Font = Theme.fontBody,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(4, 190),
		Size = UDim2.new(1, 0, 0, 60),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = column,
	})
	enter = Create.button("ENTER", {
		Position = UDim2.fromOffset(4, 270),
		Size = UDim2.fromOffset(220, 44),
		TextSize = 22,
		Visible = false,
		Parent = column,
	})
	enter.Activated:Connect(function()
		task.spawn(enterGame)
	end)
	Create.label(
		"WASD move   SHIFT sprint   C crouch   TAB inventory   E interact\nLMB fire   RMB aim   R reload   T check mag   O time & exits",
		13,
		{
			Font = Theme.fontMono,
			TextColor3 = Theme.textDim,
			Position = UDim2.fromOffset(4, 340),
			Size = UDim2.new(1, 0, 0, 40),
			TextWrapped = true,
			Parent = column,
		}
	)
	Root.pushMenu("Title")
	State.flags.scriptedCamera = true

	State.ProfileChanged:Connect(function(view)
		if State.flags.entered then
			return
		end
		local s = view.stats
		status.Text = string.format(
			"Expeditions %d   Extracted %d   Lost %d\nScrip %s",
			s.raids + s.strayRuns,
			s.extracts,
			s.deaths,
			Format.scrip(view.scrip)
		)
		enter.Visible = true
	end)

	local id = Config.SOUNDS.MenuMusic
	if id ~= "" then
		local m = Instance.new("Sound")
		m.SoundId = id
		m.Looped = true
		m.Volume = 0.4
		m.Parent = screen
		m:Play()
		music = m
	end
end

function Title.start()
	local camera = workspace.CurrentCamera
	RunService:BindToRenderStep("STRAYLINE_Title", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		if State.flags.entered then
			return
		end
		local character = player.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if not head then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		orbit += dt * 0.12
		local focus = head.Position - Vector3.new(0, 0.8, 0)
		local offset = Vector3.new(math.sin(orbit) * 7, 1.2, math.cos(orbit) * 7)
		camera.CFrame = CFrame.lookAt(focus + offset, focus) * CFrame.new(-1.6, 0, 0)
		camera.FieldOfView = 50
		showCharacter(character)
	end)
end

return Title
