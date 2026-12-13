--!strict
-- Expedition start screen (at the hideout blast door), screen fades, and the
-- post-expedition summary (extracted / killed / missing in action).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Util.Format)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Types = require(Shared.Types)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Fx = require(Client.Lib.Fx)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local Theme = require(Client.UI.Theme)

local New = Create.New

local Deploy = {}
Deploy.priority = 80

local MENU = "Deploy"
local isOpen = false
local overlay: Frame
local mainCard: Frame
local strayCard: Frame
local strayButton: TextButton
local strayStatus: TextLabel
local gearText: TextLabel
local fade: Frame
local summary: Frame
local summaryTitle: TextLabel
local summaryBody: TextLabel

function Deploy.fade(toBlack: boolean, time: number)
	fade.Visible = true
	TweenService:Create(fade, TweenInfo.new(time), { BackgroundTransparency = if toBlack then 0 else 1 })
		:Play()
	if not toBlack then
		task.delay(time, function()
			if fade.BackgroundTransparency >= 0.99 then
				fade.Visible = false
			end
		end)
	end
end

local function gearSummary(gear: Types.Gear): string
	local lines = {}
	for _, slot in { "weapon", "armor", "helmet", "backpack" } do
		local it = gear.slots[slot]
		local def = it and Items.get(it.id)
		table.insert(lines, string.format("%-9s %s", string.upper(slot), if def then def.name else "-"))
	end
	local value = 0
	local count = 0
	for _, list in { gear.pockets, gear.backpack } do
		for _, it in list do
			count += 1
			value += Items.valueOf(it.id, it.n, it.d)
		end
	end
	for _, slot in { "weapon", "armor", "helmet", "backpack" } do
		local it = gear.slots[slot]
		if it then
			value += Items.valueOf(it.id, it.n, it.d)
		end
	end
	table.insert(lines, "")
	table.insert(lines, string.format("%d items carried    at risk: %s", count, Format.scrip(value)))
	table.insert(lines, string.format("%d items in secure pouch (kept)", #gear.secure))
	return table.concat(lines, "\n")
end

local function refresh()
	local profile = State.profile
	if not profile or not isOpen then
		return
	end
	gearText.Text = gearSummary(profile.gear)
	-- server os.time() and GetServerTimeNow() share the Unix epoch
	local wait = profile.strayReadyAt - workspace:GetServerTimeNow()
	if wait > 0 then
		strayStatus.Text = "Available in " .. Format.clock(wait)
		strayButton.Active = false
		strayButton.TextColor3 = Theme.textDim
	else
		strayStatus.Text = "Ready"
		strayButton.Active = true
		strayButton.TextColor3 = Theme.text
	end
end

function Deploy.open()
	if isOpen or State.inRaid() or Root.isMenuOpen() then
		return
	end
	isOpen = true
	overlay.Visible = true
	Root.pushMenu(MENU)
	refresh()
end

function Deploy.close()
	if not isOpen then
		return
	end
	isOpen = false
	overlay.Visible = false
	Root.popMenu(MENU)
end

local function go(kind: string)
	Deploy.close()
	Deploy.fade(true, 0.6)
	task.wait(0.6)
	Net.send("Deploy", kind)
	-- if the server refuses, don't leave the screen black
	task.delay(3, function()
		if not State.inRaid() then
			Deploy.fade(false, 0.6)
		end
	end)
end

local function card(parent: Instance, x: number, title: string, blurb: string): Frame
	local c = Create.panel({
		BackgroundColor3 = Theme.panelLight,
		Position = UDim2.fromOffset(x, 110),
		Size = UDim2.fromOffset(430, 390),
		Parent = parent,
	})
	Create.label(title, 24, { Font = Theme.fontHead, Position = UDim2.fromOffset(18, 14), Parent = c })
	Create.label(blurb, 14, {
		TextColor3 = Theme.textDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(18, 48),
		Size = UDim2.new(1, -36, 0, 60),
		Parent = c,
	})
	return c
end

local function showSummary(r: Types.RaidResult)
	local title = if r.outcome == "extracted"
		then "EXTRACTED"
		elseif r.outcome == "killed" then "KILLED IN ACTION"
		else "MISSING IN ACTION"
	summaryTitle.Text = title
	summaryTitle.TextColor3 = if r.outcome == "extracted" then Theme.ok else Theme.danger
	local lines = {
		string.format("%-16s %s", "Expedition", if r.kind == "stray" then "Stray run" else "Main character"),
		string.format("%-16s %s", "Time in zone", Format.clock(r.duration)),
		string.format("%-16s %d", "Kills", r.kills),
	}
	if r.outcome == "extracted" then
		table.insert(lines, string.format("%-16s %s", "Exit", r.extractName or "-"))
		table.insert(lines, string.format("%-16s %s", "Carried out", Format.scrip(r.lootValue)))
	elseif r.outcome == "killed" then
		table.insert(lines, string.format("%-16s %s", "Killed by", r.killer or "unknown"))
		table.insert(lines, "")
		table.insert(lines, "Everything outside your secure pouch is lying where you fell.")
	else
		table.insert(lines, "")
		table.insert(lines, "You didn't reach an exit in time. The zone keeps what it takes.")
	end
	table.insert(lines, "")
	table.insert(lines, string.format("%-16s +%d", "Experience", r.xp))
	summaryBody.Text = table.concat(lines, "\n")
	summary.Visible = true
	Root.pushMenu("Summary")
	if r.outcome == "extracted" then
		Fx.sound("Extract")
	end
end

function Deploy.init()
	overlay = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = Root.layer("Menus"),
	})
	local main = Create.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(940, 600),
		Parent = overlay,
	})
	Root.addScale(main)
	Create.label(
		"EXPEDITION",
		30,
		{ Font = Theme.fontHead, Position = UDim2.fromOffset(24, 16), Parent = main }
	)
	Create.label(
		string.format(
			"VYRANSK - KOMBINAT No. 4     %d minutes     exits are not always open",
			Config.RAID_DURATION // 60
		),
		14,
		{
			Font = Theme.fontMono,
			TextColor3 = Theme.textDim,
			Position = UDim2.fromOffset(24, 56),
			Parent = main,
		}
	)
	mainCard = card(
		main,
		24,
		"YOUR CHARACTER",
		"Take what you're carrying. Extract to keep everything you find. Die and lose everything outside the secure pouch."
	)
	gearText = Create.label("", 14, {
		Font = Theme.fontMono,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(18, 120),
		Size = UDim2.new(1, -36, 0, 180),
		Parent = mainCard,
	})
	local goMain = Create.button("DEPLOY", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -18),
		Size = UDim2.fromOffset(180, 40),
		TextSize = 20,
		Parent = mainCard,
	})
	goMain.Activated:Connect(function()
		task.spawn(go, "main")
	end)

	strayCard = card(
		main,
		486,
		"STRAY RUN",
		"Go in as a nameless stray with a free, random kit. Your stash and gear are untouched. Anything you extract goes to your stash."
	)
	strayStatus = Create.label(
		"",
		16,
		{ Font = Theme.fontMono, Position = UDim2.fromOffset(18, 130), Parent = strayCard }
	)
	Create.label(
		string.format("Cooldown: %d minutes", Config.STRAY_COOLDOWN // 60),
		14,
		{ TextColor3 = Theme.textDim, Position = UDim2.fromOffset(18, 156), Parent = strayCard }
	)
	strayButton = Create.button("DEPLOY AS STRAY", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -18),
		Size = UDim2.fromOffset(220, 40),
		TextSize = 20,
		Parent = strayCard,
	})
	strayButton.Activated:Connect(function()
		if strayButton.Active then
			task.spawn(go, "stray")
		end
	end)
	local cancel = Create.button(
		"BACK",
		{ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Parent = main }
	)
	cancel.Activated:Connect(Deploy.close)

	fade = New("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 100,
		Parent = Root.layer("Top"),
	})

	summary = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = Root.layer("Overlay"),
	})
	local inner = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(640, 460),
		Parent = summary,
	})
	Root.addScale(inner)
	summaryTitle = Create.label("", 48, {
		Font = Theme.fontHead,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 60),
		Parent = inner,
	})
	summaryBody = Create.label("", 17, {
		Font = Theme.fontMono,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(60, 90),
		Size = UDim2.new(1, -120, 0, 280),
		Parent = inner,
	})
	local continueButton = Create.button("CONTINUE", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.fromOffset(220, 42),
		Parent = inner,
	})
	continueButton.Activated:Connect(function()
		summary.Visible = false
		Root.popMenu("Summary")
	end)

	State.ProfileChanged:Connect(refresh)
	State.RaidChanged:Connect(function(raid)
		if raid.mode == "raid" then
			Deploy.fade(false, 1.2)
		end
	end)
	State.RaidEnded:Connect(function(r)
		Deploy.fade(true, 0.3)
		task.delay(0.4, function()
			showSummary(r)
			Deploy.fade(false, 0.8)
		end)
	end)
end

function Deploy.start()
	-- keep the Stray cooldown ticking while the screen is open
	while true do
		task.wait(1)
		if isOpen then
			refresh()
		end
	end
end

return Deploy
