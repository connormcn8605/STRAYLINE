--!strict
-- Minimal HUD. Most information is hidden until it matters:
--   vitals (bottom-left, faint), stamina (only while recovering), action and
--   extraction progress, damage vignette, hit marker, notifications.
--   [O] shows expedition time and known exits for a few seconds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Net = require(Shared.Net)
local Types = require(Shared.Types)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local Theme = require(Client.UI.Theme)

local New = Create.New

local HUD = {}
HUD.priority = 20

local player = Players.LocalPlayer
local layer = Root.layer("HUD")
local top = Root.layer("Top")

local stamina = 100
local staminaMax = 100

-- Elements ----------------------------------------------------------------------
local vitalsFrame: Frame
local hpBar: Frame
local hungerBar: Frame
local waterBar: Frame
local statusLabel: TextLabel
local staminaFrame: Frame
local staminaFill: Frame
local actionFrame: Frame
local actionFill: Frame
local actionLabel: TextLabel
local extractFrame: Frame
local extractFill: Frame
local extractLabel: TextLabel
local notifyList: Frame
local infoFrame: Frame
local infoText: TextLabel
local vignette: Frame
local hitmarker: Frame
local dot: Frame
local titleLabel: TextLabel

local function bar(parent: Instance, y: number, color: Color3, label: string): Frame
	local holder = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.fromOffset(0, y),
		Parent = parent,
	})
	Create.label(label, 11, {
		Font = Theme.fontMono,
		TextColor3 = Theme.textDim,
		Size = UDim2.fromOffset(28, 12),
		Parent = holder,
	})
	local back = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(30, 4),
		Size = UDim2.new(1, -30, 0, 4),
		Parent = holder,
	})
	return New("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = back,
	})
end

local function build()
	vitalsFrame = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.fromOffset(190, 70),
		Parent = layer,
	})
	hpBar = bar(vitalsFrame, 0, Theme.text, "HP")
	hungerBar = bar(vitalsFrame, 16, Color3.fromHex("#8a7a52"), "FOOD")
	waterBar = bar(vitalsFrame, 32, Theme.info, "H2O")
	statusLabel = Create.label("", 13, {
		Font = Theme.fontHead,
		TextColor3 = Theme.danger,
		Position = UDim2.fromOffset(0, 48),
		Parent = vitalsFrame,
	})

	staminaFrame = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(220, 3),
		Visible = false,
		Parent = layer,
	})
	staminaFill = New("Frame", {
		BackgroundColor3 = Theme.text,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = staminaFrame,
	})

	actionFrame = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -70),
		Size = UDim2.fromOffset(260, 30),
		Visible = false,
		Parent = layer,
	})
	actionLabel = Create.label("", 14, {
		Font = Theme.fontHead,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = actionFrame,
	})
	local actionBack = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 3),
		Parent = actionFrame,
	})
	actionFill = New("Frame", {
		BackgroundColor3 = Theme.accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = actionBack,
	})

	extractFrame = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.68),
		Size = UDim2.fromOffset(340, 40),
		Visible = false,
		Parent = layer,
	})
	extractLabel = Create.label("", 18, {
		Font = Theme.fontHead,
		TextColor3 = Theme.ok,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = extractFrame,
	})
	local extractBack = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 0, 4),
		Parent = extractFrame,
	})
	extractFill = New("Frame", {
		BackgroundColor3 = Theme.ok,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = extractBack,
	})

	notifyList = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(520, 200),
		Parent = top,
	}, {
		New(
			"UIListLayout",
			{ Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center }
		),
	})

	infoFrame = Create.panel({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 24),
		Size = UDim2.fromOffset(260, 120),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		BackgroundTransparency = 0.25,
		Parent = layer,
	}, { Create.padding(10) })
	infoText = Create.label("", 15, {
		Font = Theme.fontMono,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = infoFrame,
	})

	vignette = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = layer })
	local edges: { { size: UDim2, pos: UDim2, rot: number } } = {
		{ size = UDim2.fromScale(1, 0.25), pos = UDim2.fromScale(0, 0), rot = 90 },
		{ size = UDim2.fromScale(1, 0.25), pos = UDim2.fromScale(0, 0.75), rot = -90 },
		{ size = UDim2.fromScale(0.2, 1), pos = UDim2.fromScale(0, 0), rot = 0 },
		{ size = UDim2.fromScale(0.2, 1), pos = UDim2.fromScale(0.8, 0), rot = 180 },
	}
	for _, spec in edges do
		local edge = New("Frame", {
			Name = "Edge",
			BackgroundColor3 = Theme.blood,
			BorderSizePixel = 0,
			Size = spec.size,
			Position = spec.pos,
			BackgroundTransparency = 1,
			Parent = vignette,
		})
		New("UIGradient", {
			Rotation = spec.rot,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = edge,
		})
	end

	dot = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(3, 3),
		BackgroundColor3 = Theme.text,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Parent = layer,
	}, { New("UICorner", { CornerRadius = UDim.new(1, 0) }) })

	hitmarker = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = layer,
	})
	for _, rot in { 45, -45 } do
		New("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(22, 2),
			Rotation = rot,
			BackgroundColor3 = Theme.text,
			BorderSizePixel = 0,
			Parent = hitmarker,
		})
	end

	titleLabel = Create.label("", 34, {
		Font = Theme.fontHead,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(800, 50),
		TextTransparency = 1,
		Parent = top,
	})
end

-- Public API -------------------------------------------------------------------------

function HUD.notify(text: string, kind: string?)
	if kind == "title" then
		titleLabel.Text = string.upper(text)
		titleLabel.TextTransparency = 1
		TweenService:Create(titleLabel, TweenInfo.new(1.2), { TextTransparency = 0.1 }):Play()
		task.delay(4, function()
			TweenService:Create(titleLabel, TweenInfo.new(2), { TextTransparency = 1 }):Play()
		end)
		return
	end
	local color = if kind == "warn"
		then Theme.accent
		elseif kind == "dev" then Theme.info
		elseif kind == "good" then Theme.ok
		else Theme.text
	local label = Create.label(text, 16, {
		Font = Theme.fontBody,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.6,
		Size = UDim2.new(1, 0, 0, 20),
		Parent = notifyList,
	})
	task.delay(3.5, function()
		TweenService:Create(label, TweenInfo.new(1), { TextTransparency = 1, TextStrokeTransparency = 1 })
			:Play()
		task.wait(1)
		label:Destroy()
	end)
	local children = notifyList:GetChildren()
	if #children > 7 then
		for _, c in children do
			if c:IsA("TextLabel") then
				c:Destroy()
				break
			end
		end
	end
end

local actionToken = 0
function HUD.action(label: string?, duration: number)
	actionToken += 1
	local token = actionToken
	if not label or duration <= 0 then
		actionFrame.Visible = false
		return
	end
	State.flags.busyUntil = os.clock() + duration
	actionLabel.Text = string.upper(label)
	actionFill.Size = UDim2.fromScale(0, 1)
	actionFrame.Visible = true
	TweenService
		:Create(
			actionFill,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(1, 1) }
		)
		:Play()
	task.delay(duration, function()
		if token == actionToken then
			actionFrame.Visible = false
		end
	end)
end

function HUD.setStamina(value: number, max: number)
	stamina, staminaMax = value, max
end

function HUD.hit(killed: boolean)
	hitmarker.Visible = true
	for _, line in hitmarker:GetChildren() do
		if line:IsA("Frame") then
			line.BackgroundColor3 = if killed then Theme.danger else Theme.text
		end
	end
	task.delay(0.12, function()
		hitmarker.Visible = false
	end)
end

function HUD.hurt(amount: number)
	local strength = math.clamp(amount / 40, 0.25, 0.9)
	for _, edge in vignette:GetChildren() do
		if edge:IsA("Frame") then
			edge.BackgroundTransparency = 1 - strength
			TweenService:Create(edge, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
		end
	end
end

function HUD.showInfo(text: string, seconds: number)
	infoText.Text = text
	infoFrame.Visible = true
	task.delay(seconds, function()
		if infoText.Text == text then
			infoFrame.Visible = false
		end
	end)
end

local function showRaidInfo()
	local raid = State.raid
	if raid.mode ~= "raid" then
		HUD.showInfo("HIDEOUT\nUse the blast door to begin an expedition.", 4)
		return
	end
	local left = (raid.endsAt or 0) - workspace:GetServerTimeNow()
	local lines = { "TIME LEFT  " .. Format.clock(left), "", "EXITS" }
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local extracts: { Types.ExtractInfo } = raid.extracts or {}
	for _, e in extracts do
		local dist = if root then math.floor((e.position - root.Position).Magnitude) else 0
		table.insert(lines, string.format("  %-18s %4dm", e.name, dist))
	end
	HUD.showInfo(table.concat(lines, "\n"), 5)
end

local function renderVitals()
	local v = State.vitals
	if not v then
		return
	end
	hpBar.Size = UDim2.fromScale(math.clamp(v.hp / v.maxHp, 0, 1), 1)
	hpBar.BackgroundColor3 = if v.hp / v.maxHp < 0.35 then Theme.danger else Theme.text
	hungerBar.Size = UDim2.fromScale(math.clamp(v.hunger / 100, 0, 1), 1)
	waterBar.Size = UDim2.fromScale(math.clamp(v.hydration / 100, 0, 1), 1)
	local tags = {}
	if v.bleeding then
		table.insert(tags, "BLEEDING")
	end
	if v.fracture then
		table.insert(tags, "FRACTURE")
	end
	if v.hunger <= 0 then
		table.insert(tags, "STARVING")
	end
	if v.hydration <= 0 then
		table.insert(tags, "DEHYDRATED")
	end
	local character = player.Character
	if character and (character:GetAttribute("Overweight") or 0) > 0 then
		table.insert(tags, "OVERWEIGHT " .. Format.kg(v.weight))
	end
	statusLabel.Text = table.concat(tags, "  ")
end

function HUD.init()
	build()
	State.VitalsChanged:Connect(renderVitals)
	Net.listen("Notify", function(text: string, kind: string?)
		HUD.notify(text, kind)
	end)
	Net.listen("ActionProgress", function(label: string?, duration: number)
		HUD.action(label, duration)
	end)
	Net.listen("HitMarker", function(killed: boolean)
		HUD.hit(killed)
	end)
	Net.listen("Hurt", function(_from: Vector3?, amount: number)
		HUD.hurt(amount)
	end)
	Net.listen("ExtractProgress", function(name: string?, progress: number)
		if not name then
			extractFrame.Visible = false
			return
		end
		extractFrame.Visible = true
		extractLabel.Text = "EXTRACTING - " .. string.upper(name)
		extractFill.Size = UDim2.fromScale(progress, 1)
	end)
	State.RaidChanged:Connect(function(raid)
		if raid.mode == "hideout" then
			extractFrame.Visible = false
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.O then
			showRaidInfo()
		end
	end)
end

function HUD.start()
	RunService.RenderStepped:Connect(function()
		local show = State.flags.entered and not State.flags.scriptedCamera
		layer.Visible = show
		staminaFrame.Visible = stamina < staminaMax - 0.5
		staminaFill.Size = UDim2.fromScale(stamina / staminaMax, 1)
		staminaFill.BackgroundColor3 = if stamina < 25 then Theme.accent else Theme.text
		vitalsFrame.Visible = not Root.isMenuOpen()
		dot.Visible = not Root.isMenuOpen() and not State.flags.ads
	end)
	-- low health: a slow pulse at the screen edges
	task.spawn(function()
		while true do
			task.wait(1.1)
			local v = State.vitals
			if v and State.inRaid() and v.hp > 0 and v.hp / v.maxHp < 0.3 then
				HUD.hurt(10)
			end
		end
	end)
end

return HUD
