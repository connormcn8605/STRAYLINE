--!strict
-- Hideout mirror: species, fur, markings, eyes, scars, hair and outfit.
-- Each change is sent to the server, which validates against the palettes,
-- saves it and rebuilds your character so everyone sees it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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

function Customization.open()
	local profile = State.profile
	if isOpen or not profile or State.inRaid() or Root.isMenuOpen() then
		return
	end
	isOpen = true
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
		"Changes are saved as you make them.",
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
		camera.FieldOfView = 45
		local focus = head.Position - Vector3.new(0, 1.1, 0)
		local eye = (root.CFrame * CFrame.new(-2.2, 1.6, -8.5)).Position
		camera.CFrame = CFrame.lookAt(eye, focus) * CFrame.new(-1.4, 0, 0)
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			end
		end
	end)
end

return Customization
