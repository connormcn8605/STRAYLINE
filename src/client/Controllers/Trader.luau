--!strict
-- FREEPAW trader screen: buy from Ledger's catalogue (delivered to the
-- stash), sell anything in your stash. Prices shown are computed from the
-- same shared data the server charges from.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Progression = require(Shared.Util.Progression)
local TraderCatalog = require(Shared.TraderCatalog)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local Theme = require(Client.UI.Theme)

local New = Create.New

local Trader = {}
Trader.priority = 75

local MENU = "Trader"
local isOpen = false
local overlay: Frame
local buyList: ScrollingFrame
local sellList: ScrollingFrame
local scripLabel: TextLabel
local openedAt: Vector3? = nil

local function row(
	parent: Instance,
	order: number,
	name: string,
	detail: string,
	price: number,
	buttonText: string,
	enabled: boolean,
	onClick: () -> ()
)
	local r = New("Frame", {
		BackgroundColor3 = Theme.panelLight,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 0, 40),
		LayoutOrder = order,
		Parent = parent,
	})
	Create.label(name, 15, {
		Font = Theme.fontBody,
		Position = UDim2.fromOffset(10, 3),
		Size = UDim2.new(1, -200, 0, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = r,
	})
	Create.label(detail, 12, {
		Font = Theme.fontMono,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(10, 21),
		Size = UDim2.new(1, -200, 0, 14),
		Parent = r,
	})
	Create.label(Format.scrip(price), 14, {
		Font = Theme.fontMono,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -96, 0.5, 0),
		Size = UDim2.fromOffset(110, 18),
		Parent = r,
	})
	local b = Create.button(buttonText, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(78, 28),
		TextSize = 14,
		Active = enabled,
		AutoButtonColor = enabled,
		TextColor3 = if enabled then Theme.text else Theme.textDim,
		Parent = r,
	})
	if enabled then
		b.Activated:Connect(onClick)
	end
end

function Trader.render()
	if not isOpen then
		return
	end
	local profile = State.profile
	if not profile then
		return
	end
	for _, list in { buyList, sellList } do
		for _, c in list:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
	end
	scripLabel.Text = Format.scrip(profile.scrip)
	local level = Progression.levelFromXp(profile.xp)
	for i, offer in TraderCatalog.offers do
		local def = Items.get(offer.item)
		if def then
			local locked = level < offer.minLevel
			local detail = (if offer.n > 1 then "x" .. offer.n .. "  " else "")
				.. def.category
				.. (if locked then "   LVL " .. offer.minLevel else "")
			row(
				buyList,
				i,
				def.name,
				detail,
				offer.price,
				if locked then "LOCKED" else "BUY",
				not locked and profile.scrip >= offer.price,
				function()
					Net.send("TraderBuy", offer.id)
				end
			)
		end
	end
	local stash = table.clone(profile.stash)
	table.sort(stash, function(a, b)
		return Items.valueOf(a.id, a.n, a.d) > Items.valueOf(b.id, b.n, b.d)
	end)
	for i, item in stash do
		local def = Items.get(item.id)
		if def then
			local price = math.floor(Items.valueOf(item.id, item.n, item.d) * TraderCatalog.sellMultiplier)
			local detail = (if item.n > 1 then "x" .. item.n .. "  " else "")
				.. def.rarity
				.. (if item.d then string.format("  %d%%", item.d) else "")
			row(sellList, i, def.name, detail, price, "SELL", true, function()
				Net.send("TraderSell", item.uid)
			end)
		end
	end
end

function Trader.open()
	if isOpen or State.inRaid() or Root.isMenuOpen() then
		return
	end
	isOpen = true
	overlay.Visible = true
	Root.pushMenu(MENU)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	openedAt = root and root.Position
	Trader.render()
end

function Trader.close()
	if not isOpen then
		return
	end
	isOpen = false
	overlay.Visible = false
	Root.popMenu(MENU)
end

local function list(parent: Instance, x: number, title: string): ScrollingFrame
	Create.label(title, 18, {
		Font = Theme.fontHead,
		Position = UDim2.fromOffset(x, 70),
		Size = UDim2.fromOffset(440, 22),
		Parent = parent,
	})
	return New("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(x, 100),
		Size = UDim2.fromOffset(450, 560),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.stroke,
		Parent = parent,
	}, { Create.list(4) })
end

function Trader.init()
	overlay = New("Frame", {
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = Root.layer("Menus"),
	})
	local main = Create.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(980, 720),
		Parent = overlay,
	})
	Root.addScale(main)
	Create.label(
		string.upper(TraderCatalog.name) .. "  /  " .. TraderCatalog.faction,
		26,
		{ Font = Theme.fontHead, Position = UDim2.fromOffset(24, 14), Parent = main }
	)
	Create.label('"' .. TraderCatalog.greeting .. '"', 14, {
		Font = Theme.fontNote,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(24, 44),
		Parent = main,
	})
	scripLabel = Create.label("", 18, {
		Font = Theme.fontMono,
		TextColor3 = Theme.accent,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 18),
		Size = UDim2.fromOffset(240, 22),
		Parent = main,
	})
	buyList = list(main, 24, "BUY  (delivered to stash)")
	sellList = list(main, 504, "SELL FROM STASH")
	local close = Create.button("CLOSE", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Parent = main,
	})
	close.Activated:Connect(Trader.close)
	State.ProfileChanged:Connect(Trader.render)
	State.RaidChanged:Connect(Trader.close)
end

function Trader.start()
	RunService.Heartbeat:Connect(function()
		if not isOpen or not openedAt then
			return
		end
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or (root.Position - openedAt).Magnitude > 14 then
			Trader.close()
		end
	end)
end

return Trader
