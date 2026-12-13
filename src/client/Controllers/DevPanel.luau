--!strict
-- QA panel (F8). Only shown when the server marks you IsDev (everyone in
-- Studio, allowlisted UserIds in live servers). The server re-checks every
-- command; this is just a convenient front end.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage.Shared.Net)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Root = require(Client.UI.Root)
local Theme = require(Client.UI.Theme)

local New = Create.New

local DevPanel = {}
DevPanel.priority = 95

local MENU = "DevPanel"
local panel: Frame
local isOpen = false

local QUICK = {
	{ "Run unit tests", "tests", "" },
	{ "Heal", "heal", "" },
	{ "Spawn NPC ahead", "npc", "" },
	{ "Raid time -> 30s", "time", "30" },
	{ "Instant extract", "extract", "" },
	{ "Kill self", "kill", "" },
	{ "Restock loot", "restock", "" },
	{ "Clear Stray cooldown", "stray", "" },
	{ "+100k scrip", "scrip", "100000" },
	{ "+5000 xp", "xp", "5000" },
	{ "Give VSK-74 + ammo", "give", "rifle_vsk74" },
	{ "Give 5.45 x60", "give", "ammo_545 60" },
	{ "Give Raid Pack 40", "give", "bp_tactical" },
	{ "Give plate carrier", "give", "armor_plated" },
	{ "Teleport: map", "tp", "map" },
	{ "Teleport: hideout", "tp", "hideout" },
	{ "Reset profile", "reset", "" },
}

local function toggle()
	if not Players.LocalPlayer:GetAttribute("IsDev") then
		return
	end
	isOpen = not isOpen
	panel.Visible = isOpen
	if isOpen then
		Root.pushMenu(MENU)
	else
		Root.popMenu(MENU)
	end
end

function DevPanel.init()
	panel = Create.panel({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -20, 0.5, 0),
		Size = UDim2.fromOffset(300, 700),
		Visible = false,
		Parent = Root.layer("Overlay"),
	})
	Root.addScale(panel)
	Create.label("DEV TOOLS  [F8]", 18, {
		Font = Theme.fontHead,
		TextColor3 = Theme.info,
		Position = UDim2.fromOffset(14, 10),
		Parent = panel,
	})
	local box: TextBox = New("TextBox", {
		BackgroundColor3 = Theme.bg,
		BorderSizePixel = 0,
		PlaceholderText = "command args  (e.g. give med_fieldkit 1)",
		Text = "",
		ClearTextOnFocus = false,
		TextColor3 = Theme.text,
		PlaceholderColor3 = Theme.textDim,
		Font = Theme.fontMono,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -28, 0, 28),
		Parent = panel,
	})
	box.FocusLost:Connect(function(enter)
		if enter and box.Text ~= "" then
			local cmd, rest = box.Text:match("^(%S+)%s*(.*)$")
			if cmd then
				Net.send("DevCommand", cmd, rest)
			end
			box.Text = ""
		end
	end)
	local list = New("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(14, 78),
		Size = UDim2.new(1, -28, 1, -92),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 4,
		Parent = panel,
	}, { Create.list(4) })
	for i, q in QUICK do
		local b = Create.button(
			q[1],
			{ Size = UDim2.new(1, -6, 0, 30), TextSize = 14, LayoutOrder = i, Parent = list }
		)
		b.Activated:Connect(function()
			Net.send("DevCommand", q[2], q[3])
			if q[2] == "give" and q[3] == "rifle_vsk74" then
				Net.send("DevCommand", "give", "ammo_545 60")
			end
		end)
	end
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F8 then
			toggle()
		end
	end)
end

return DevPanel
