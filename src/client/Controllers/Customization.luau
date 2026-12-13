--!strict
-- Hideout mirror: species, fur, markings, eyes, scars, hair and outfit.
-- Each change is sent to the server, which validates against the palettes,
-- saves it and rebuilds your character so everyone sees it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Species = require(Shared.Species)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local Theme = require(Client.UI.Theme)

local New = Create.New

local Customization = {}
Customization.priority = 70

local MENU = "Customize"
local player = Players.LocalPlayer
local panel: Frame
local body: ScrollingFrame
local isOpen = false
local draft: { [string]: any } = {}
local yaw = 0 -- camera orbit around the character, radians (0 = mirror side)
local orbiting = false

local CAMERA_DISTANCE = 6
local STAND_DISTANCE = 6.5 -- studs between the mirror and where you stand

local function send()
	Net.send("SetAppearance", draft)
end

local function section(title: string, order: number, wide: boolean): Frame
	local holder = New("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = order,
		Parent = body,
	}, { Create.list(6) })
	Create.label(
		title,
		14,
		{ Font = Theme.fontHead, TextColor3 = Theme.textDim, LayoutOrder = 0, Parent = holder }
	)
	local row = New("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 1,
		Parent = holder,
	}, {
		New("UIGridLayout", {
			CellSize = UDim2.fromOffset(if wide then 110 else 30, 30),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	return row
end

local function selected(button: GuiButton, on: boolean)
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if on then Theme.accent else Theme.stroke
		stroke.Thickness = if on then 2 else 1
	end
end

local function textChoices(row: Frame, key: string, options: { string }, values: { any })
	for i, label in options do
		local b = Create.button(string.upper(label), { TextSize = 13, LayoutOrder = i, Parent = row })
		selected(b, draft[key] == values[i])
		b.Activated:Connect(function()
			draft[key] = values[i]
			if key == "species" then
				-- switching species resets markings to that species' default look
				local def = Species.get(values[i])
				if def then
					draft.marking = def.defaultMarking
				end
			end
			send()
			Customization.render()
		end)
	end
end

local function swatches(row: Frame, key: string, palette: { string })
	for i, hex in palette do
		local b: TextButton = New("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.fromHex(hex),
			BorderSizePixel = 0,
			LayoutOrder = i,
			Parent = row,
		})
		New("UIStroke", { Color = Theme.stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
		selected(b, draft[key] == i)
		b.Activated:Connect(function()
			draft[key] = i
			send()
			Customization.render()
		end)
	end
end

function Customization.render()
	for _, c in body:GetChildren() do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
			c:Destroy()
		end
	end
	local names, ids = {}, {}
	for _, def in Species.list do
		table.insert(names, def.name)
		table.insert(ids, def.id)
	end
	textChoices(section("SPECIES", 1, true), "species", names, ids)
	swatches(section("FUR", 2, false), "fur", Species.FUR_PALETTE)
	swatches(section("SECONDARY FUR", 3, false), "fur2", Species.FUR_PALETTE)
	textChoices(section("MARKINGS", 4, true), "marking", Species.MARKINGS, Species.MARKINGS)
	swatches(section("EYES", 5, false), "eyes", Species.EYE_PALETTE)
	local scarValues, hairValues = {}, {}
	for i = 1, #Species.SCARS do
		scarValues[i] = i - 1
	end
	for i = 1, #Species.HAIR do
		hairValues[i] = i - 1
	end
	textChoices(section("SCARS", 6, true), "scar", Species.SCARS, scarValues)
	textChoices(section("HAIR", 7, true), "hair", Species.HAIR, hairValues)
	swatches(section("CLOTHING", 8, false), "outfit", Species.OUTFIT_PALETTE)
end

-- Step back from the mirror and face it, so the camera has room to sit
-- between you and the glass. The client owns its character, so this replicates.
local function standAtMirror(mirror: BasePart)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local look = mirror.CFrame.LookVector
	local normal = Vector3.new(look.X, 0, look.Z)
	if normal.Magnitude < 0.01 then
		return
	end
	normal = normal.Unit
	-- the reflective side is the one facing the player
	if normal:Dot(root.Position - mirror.Position) < 0 then
		normal = -normal
	end
	local stand = Vector3.new(mirror.Position.X, root.Position.Y, mirror.Position.Z) + normal * STAND_DISTANCE
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(stand, stand - normal)
end

function Customization.open(mirror: BasePart?)
	local profile = State.profile
	if isOpen or not profile or State.inRaid() or Root.isMenuOpen() then
		return
	end
	isOpen = true
	yaw = 0
	if mirror then
		standAtMirror(mirror)
	end
	draft = table.clone(profile.appearance :: any)
	panel.Visible = true
	Root.pushMenu(MENU)
	State.flags.scriptedCamera = true
	Customization.render()
end

function Customization.close()
	if not isOpen then
		return
	end
	isOpen = false
	panel.Visible = false
	Root.popMenu(MENU)
	State.flags.scriptedCamera = false
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
end

function Customization.init()
	panel = Create.panel({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 40, 0.5, 0),
		Size = UDim2.fromOffset(430, 860),
		Visible = false,
		Parent = Root.layer("Menus"),
	})
	Root.addScale(panel)
	Create.label("MIRROR", 26, { Font = Theme.fontHead, Position = UDim2.fromOffset(20, 14), Parent = panel })
	Create.label(
		"Changes save as you make them. Hold right mouse and drag to turn the camera.",
		13,
		{ TextColor3 = Theme.textDim, Position = UDim2.fromOffset(20, 46), Parent = panel }
	)
	body = New("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 76),
		Size = UDim2.new(1, -32, 1, -140),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.stroke,
		Parent = panel,
	}, { Create.list(14) })
	local done = Create.button("DONE", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(200, 38),
		Parent = panel,
	})
	done.Activated:Connect(Customization.close)
end

function Customization.start()
	local camera = workspace.CurrentCamera
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if isOpen and input.UserInputType == Enum.UserInputType.MouseButton2 then
			orbiting = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			orbiting = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if isOpen and orbiting and input.UserInputType == Enum.UserInputType.MouseMovement then
			yaw -= input.Delta.X * 0.01
		end
	end)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	RunService:BindToRenderStep("STRAYLINE_Mirror", Enum.RenderPriority.Camera.Value + 3, function()
		if not isOpen then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if not character or not root or not head then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 50
		local focus = head.Position - Vector3.new(0, 1.0, 0)
		local look = root.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		forward = if forward.Magnitude > 0.01 then forward.Unit else Vector3.new(0, 0, -1)
		local dir = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(forward)
		local wanted = dir * CAMERA_DISTANCE + Vector3.new(0, 0.5, 0)
		-- never put the camera inside the mirror, a wall or furniture
		params.FilterDescendantsInstances = { character, camera }
		local hit = workspace:Raycast(focus, wanted, params)
		local eye = if hit then focus + wanted.Unit * math.max(1.5, hit.Distance - 0.6) else focus + wanted
		-- turn the view slightly left so you stand right of the panel
		camera.CFrame = CFrame.lookAt(eye, focus) * CFrame.Angles(0, math.rad(14), 0)
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			end
		end
	end)
end

return Customization
