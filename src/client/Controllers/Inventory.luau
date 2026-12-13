--!strict
-- Grid inventory screen. Renders the server's view of your gear plus either
-- the stash (hideout) or the container you're searching (expedition).
--
--   TAB             open / close
--   drag            move (R while dragging rotates)
--   double-click    quick move (gear <-> stash / container, or equip)
--   right-click     use (food, drink, medical)
--
-- The client never edits items: every action is a request, and the screen
-- re-renders when the server's next sync arrives. Drop previews use the same
-- shared Grid module the server validates with.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Util.Format)
local Grid = require(Shared.Util.Grid)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Progression = require(Shared.Util.Progression)
local Types = require(Shared.Types)

local Client = script.Parent.Parent
local Create = require(Client.UI.Create)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local Theme = require(Client.UI.Theme)

local New = Create.New

type ItemInstance = Types.ItemInstance

type Zone = {
	cid: string,
	frame: GuiObject,
	kind: "grid" | "slot",
	w: number,
	h: number,
	items: { ItemInstance },
	slot: string?,
}

local Inventory = {}
Inventory.priority = 50

local CELL = Theme.cell_px
local MENU = "Inventory"

local isOpen = false
local overlay: Frame
local main: Frame
local content: Frame
local header: TextLabel
local tooltip: Frame
local tooltipText: TextLabel
local zones: { Zone } = {}
local preview: Frame? = nil

local drag: {
	item: ItemInstance,
	from: string,
	ghost: Frame,
	rotated: boolean,
	grab: Vector2, -- pixel offset from ghost top-left to the mouse
}? =
	nil
local pressed: { item: ItemInstance, from: string, at: Vector2, tile: GuiObject }? = nil
local lastClick = { uid = "", t = 0 }

local function rarityColor(def: Items.ItemDef): Color3
	return Color3.fromHex(Items.RARITY_COLORS[def.rarity] or "#5b5d58")
end

local function tileColor(def: Items.ItemDef): Color3
	return Color3.fromHex(def.tint or "#3a3a3a"):Lerp(Theme.cell, 0.35)
end

-- Tooltip -----------------------------------------------------------------------

local function describe(item: ItemInstance, def: Items.ItemDef): string
	local lines = {
		string.upper(def.name),
		def.rarity .. " " .. def.category,
		"",
		def.desc,
		"",
		string.format(
			"Weight %s   Value %s",
			Format.kg(def.weight * item.n),
			Format.scrip(Items.valueOf(def.id, item.n, item.d))
		),
	}
	local w = def.weapon
	if w then
		local ammoDef = Items.get(w.ammo)
		table.insert(
			lines,
			string.format(
				"Damage %d%s  RPM %d  Mag %d",
				w.damage,
				if w.pellets then "x" .. w.pellets else "",
				w.rpm,
				w.mag
			)
		)
		table.insert(
			lines,
			"Ammo: " .. (if ammoDef then ammoDef.name else w.ammo) .. (if w.auto then "  (auto)" else "")
		)
	end
	if def.protection then
		table.insert(lines, string.format("Protection %d%%", math.floor(def.protection * 100)))
	end
	if item.d then
		table.insert(lines, string.format("Condition %d%%", math.floor(item.d)))
	end
	if def.grid then
		table.insert(lines, string.format("Capacity %dx%d", def.grid.w, def.grid.h))
	end
	local u = def.use
	if u then
		local fx = {}
		if u.heal then
			table.insert(fx, "+" .. tostring(u.heal) .. " HP")
		end
		if u.hunger then
			table.insert(fx, (if u.hunger > 0 then "+" else "") .. tostring(u.hunger) .. " food")
		end
		if u.hydration then
			table.insert(fx, (if u.hydration > 0 then "+" else "") .. tostring(u.hydration) .. " water")
		end
		if u.stopBleed then
			table.insert(fx, "stops bleeding")
		end
		if u.fixFracture then
			table.insert(fx, "fixes fracture")
		end
		table.insert(lines, table.concat(fx, ", ") .. string.format("  (%ss, right-click)", tostring(u.time)))
	end
	return table.concat(lines, "\n")
end

local function showTooltip(item: ItemInstance?)
	if not item or drag then
		tooltip.Visible = false
		return
	end
	local def = Items.get(item.id)
	if not def then
		return
	end
	tooltipText.Text = describe(item, def)
	tooltip.Visible = true
end

-- Rendering ----------------------------------------------------------------------

local function gridBackground(parent: Instance, w: number, h: number): Frame
	local frame = New("Frame", {
		BackgroundColor3 = Theme.cell,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(w * CELL, h * CELL),
		ClipsDescendants = false,
		Parent = parent,
	})
	New("UIStroke", { Color = Theme.cellLine, Parent = frame })
	for x = 1, w - 1 do
		New("Frame", {
			BackgroundColor3 = Theme.cellLine,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(x * CELL, 0),
			Size = UDim2.new(0, 1, 1, 0),
			Parent = frame,
		})
	end
	for y = 1, h - 1 do
		New("Frame", {
			BackgroundColor3 = Theme.cellLine,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, y * CELL),
			Size = UDim2.new(1, 0, 0, 1),
			Parent = frame,
		})
	end
	return frame
end

local function beginPress(item: ItemInstance, from: string, tile: GuiObject)
	pressed = { item = item, from = from, at = UserInputService:GetMouseLocation(), tile = tile }
end

local function makeTile(
	parent: Instance,
	item: ItemInstance,
	from: string,
	pos: Vector2,
	size: Vector2
): TextButton
	local def = Items.get(item.id) :: Items.ItemDef
	local tile: TextButton = New("TextButton", {
		Name = item.uid,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = tileColor(def),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(pos.X + 1, pos.Y + 1),
		Size = UDim2.fromOffset(size.X - 2, size.Y - 2),
		ZIndex = 3,
		Parent = parent,
	})
	New("UIStroke", {
		Color = rarityColor(def),
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = tile,
	})
	New("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
		Parent = tile,
	})
	Create.label(def.short, 12, {
		Font = Theme.fontHead,
		Position = UDim2.fromOffset(4, 1),
		Size = UDim2.new(1, -6, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
		Parent = tile,
	})
	local corner = ""
	if def.weapon then
		corner = if State.inRaid() then string.format("%d/%d", item.a or 0, def.weapon.mag) else ""
	elseif item.n > 1 then
		corner = tostring(item.n)
	end
	if corner ~= "" then
		Create.label(corner, 11, {
			Font = Theme.fontMono,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -3, 1, -1),
			Size = UDim2.fromOffset(60, 13),
			ZIndex = 4,
			Parent = tile,
		})
	end
	if item.d then
		New("Frame", {
			BackgroundColor3 = if item.d < 30 then Theme.danger else Theme.ok,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 2, 1, -2),
			Size = UDim2.new(math.clamp(item.d / 100, 0, 1), -4, 0, 2),
			ZIndex = 4,
			Parent = tile,
		})
	end
	tile.MouseEnter:Connect(function()
		showTooltip(item)
	end)
	tile.MouseLeave:Connect(function()
		showTooltip(nil)
	end)
	tile.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
				Net.send("QuickMove", item.uid)
				return
			end
			beginPress(item, from, tile)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			if def.use then
				Net.send("UseItem", item.uid)
			end
		end
	end)
	return tile
end

local function addGrid(
	parent: Instance,
	x: number,
	y: number,
	title: string,
	cid: string,
	w: number,
	h: number,
	items: { ItemInstance },
	scroll: number?
): number
	Create.label(title, 14, {
		Font = Theme.fontHead,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w * CELL, 18),
		Parent = parent,
	})
	local host: Instance = parent
	local gx, gy = x, y + 20
	if scroll and h > scroll then
		local sf: ScrollingFrame = New("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(x, y + 20),
			Size = UDim2.fromOffset(w * CELL + 10, scroll * CELL),
			CanvasSize = UDim2.fromOffset(w * CELL, h * CELL),
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = Theme.stroke,
			Parent = parent,
		})
		host = sf
		gx, gy = 0, 0
	end
	local frame = gridBackground(host, w, h)
	frame.Position = UDim2.fromOffset(gx, gy)
	table.insert(zones, { cid = cid, frame = frame, kind = "grid", w = w, h = h, items = items } :: Zone)
	for _, item in items do
		local def = Items.get(item.id)
		if def then
			local fw, fh = Items.footprint(item.id, item.r)
			makeTile(
				frame,
				item,
				cid,
				Vector2.new(item.x * CELL, item.y * CELL),
				Vector2.new(fw * CELL, fh * CELL)
			)
		end
	end
	return y + 20 + (if scroll then math.min(h, scroll) else h) * CELL
end

local function addSlot(
	parent: Instance,
	x: number,
	y: number,
	title: string,
	slot: string,
	w: number,
	h: number,
	gear: Types.Gear
)
	Create.label(title, 13, {
		Font = Theme.fontHead,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w * CELL, 16),
		Parent = parent,
	})
	local frame = New("Frame", {
		BackgroundColor3 = Theme.cell,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(x, y + 18),
		Size = UDim2.fromOffset(w * CELL, h * CELL),
		Parent = parent,
	})
	New("UIStroke", { Color = Theme.cellLine, Parent = frame })
	table.insert(
		zones,
		{ cid = "slot:" .. slot, frame = frame, kind = "slot", w = w, h = h, items = {}, slot = slot } :: Zone
	)
	local item = gear.slots[slot]
	if item then
		makeTile(frame, item, "slot:" .. slot, Vector2.zero, Vector2.new(w * CELL, h * CELL))
	end
end

local function render()
	if not isOpen then
		return
	end
	for _, child in content:GetChildren() do
		child:Destroy()
	end
	table.clear(zones)
	preview = nil
	local profile = State.profile
	if not profile then
		return
	end
	local gear = profile.gear
	local weight = 0
	for _, slot in { "weapon", "armor", "helmet", "backpack" } do
		local it = gear.slots[slot]
		if it then
			weight += Items.weightOf(it.id, it.n)
		end
	end
	for _, list in { gear.pockets, gear.backpack, gear.secure } do
		for _, it in list do
			weight += Items.weightOf(it.id, it.n)
		end
	end
	header.Text = string.format(
		"%s     LVL %d     %s     %s / %d kg",
		if State.inRaid() then "EXPEDITION" else "HIDEOUT",
		Progression.levelFromXp(profile.xp),
		Format.scrip(profile.scrip),
		Format.kg(weight),
		Config.CARRY_COMFORT
	)

	-- column 1: equipment
	local c1 = 0
	Create.label("EQUIPMENT", 18, {
		Font = Theme.fontHead,
		Position = UDim2.fromOffset(c1, 0),
		Size = UDim2.fromOffset(300, 22),
		Parent = content,
	})
	addSlot(content, c1, 30, "HELMET", "helmet", 2, 2, gear)
	addSlot(content, c1 + 2 * CELL + 10, 30, "WEAPON", "weapon", 5, 2, gear)
	addSlot(content, c1, 30 + 2 * CELL + 30, "ARMOR", "armor", 3, 3, gear)
	addSlot(content, c1 + 3 * CELL + 10, 30 + 2 * CELL + 30, "BACKPACK", "backpack", 3, 3, gear)

	-- column 2: carried grids
	local c2 = 7 * CELL + 40
	Create.label("CARRIED", 18, {
		Font = Theme.fontHead,
		Position = UDim2.fromOffset(c2, 0),
		Size = UDim2.fromOffset(300, 22),
		Parent = content,
	})
	local y = addGrid(content, c2, 30, "POCKETS", "pockets", Config.POCKETS_W, Config.POCKETS_H, gear.pockets)
	y = addGrid(
		content,
		c2,
		y + 10,
		"SECURE POUCH  (kept on death)",
		"secure",
		Config.SECURE_W,
		Config.SECURE_H,
		gear.secure
	)
	local bp = gear.slots.backpack
	local bpDef = bp and Items.get(bp.id)
	if bpDef and bpDef.grid then
		addGrid(
			content,
			c2,
			y + 10,
			string.upper(bpDef.name),
			"backpack",
			bpDef.grid.w,
			bpDef.grid.h,
			gear.backpack
		)
	else
		Create.label("No backpack equipped", 14, {
			TextColor3 = Theme.textDim,
			Position = UDim2.fromOffset(c2, y + 14),
			Size = UDim2.fromOffset(280, 18),
			Parent = content,
		})
	end

	-- column 3: stash or container
	local c3 = c2 + 7 * CELL + 40
	if not State.inRaid() then
		Create.label("STASH", 18, {
			Font = Theme.fontHead,
			Position = UDim2.fromOffset(c3, 0),
			Size = UDim2.fromOffset(300, 22),
			Parent = content,
		})
		addGrid(content, c3, 30, "", "stash", Config.STASH_W, Config.STASH_H, profile.stash, 15)
	elseif State.container then
		local c = State.container
		Create.label(string.upper(c.name), 18, {
			Font = Theme.fontHead,
			TextColor3 = Theme.accent,
			Position = UDim2.fromOffset(c3, 0),
			Size = UDim2.fromOffset(400, 22),
			Parent = content,
		})
		addGrid(content, c3, 30, if #c.items == 0 then "EMPTY" else "", "loot", c.w, c.h, c.items)
	else
		Create.label(
			"Search containers and bodies with [E].\n\nDouble-click to move items quickly.\nRight-click to use.\nR rotates while dragging.",
			15,
			{
				TextColor3 = Theme.textDim,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
				Position = UDim2.fromOffset(c3, 30),
				Size = UDim2.fromOffset(380, 200),
				Parent = content,
			}
		)
	end
end

-- Dragging ----------------------------------------------------------------------------

local function zoneAt(mouse: Vector2): Zone?
	for _, z in zones do
		local pos, size = z.frame.AbsolutePosition, z.frame.AbsoluteSize
		if
			mouse.X >= pos.X
			and mouse.X <= pos.X + size.X
			and mouse.Y >= pos.Y
			and mouse.Y <= pos.Y + size.Y
		then
			-- ignore grids scrolled out of view
			local parent = z.frame.Parent
			if parent and parent:IsA("ScrollingFrame") then
				local sp, ss = parent.AbsolutePosition, parent.AbsoluteSize
				if mouse.Y < sp.Y or mouse.Y > sp.Y + ss.Y then
					continue
				end
			end
			return z
		end
	end
	return nil
end

local function ghostSize(item: ItemInstance, rotated: boolean): Vector2
	local fw, fh = Items.footprint(item.id, rotated)
	local px = CELL * Root.scale()
	return Vector2.new(fw * px, fh * px)
end

local function startDrag(p: typeof(pressed))
	if not p then
		return
	end
	local def = Items.get(p.item.id)
	if not def then
		return
	end
	local size = ghostSize(p.item, p.item.r)
	local tilePos = p.tile.AbsolutePosition
	local ghost: Frame = New("Frame", {
		BackgroundColor3 = tileColor(def),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size.X, size.Y),
		ZIndex = 50,
		Parent = Root.layer("Top"),
	})
	New("UIStroke", { Color = rarityColor(def), Parent = ghost })
	Create.label(
		def.short,
		13,
		{ Font = Theme.fontHead, Position = UDim2.fromOffset(4, 1), ZIndex = 51, Parent = ghost }
	)
	p.tile.Visible = false
	drag = {
		item = p.item,
		from = p.from,
		ghost = ghost,
		rotated = p.item.r,
		grab = p.at - tilePos,
	}
	tooltip.Visible = false
end

local function dropTarget(mouse: Vector2): (Zone?, number, number)
	local d = drag
	if not d then
		return nil, 0, 0
	end
	local z = zoneAt(mouse)
	if not z then
		return nil, 0, 0
	end
	if z.kind == "slot" then
		return z, 0, 0
	end
	local cellPx = z.frame.AbsoluteSize.X / z.w
	local topLeft = mouse - d.grab
	local cx = math.floor((topLeft.X - z.frame.AbsolutePosition.X) / cellPx + 0.5)
	local cy = math.floor((topLeft.Y - z.frame.AbsolutePosition.Y) / cellPx + 0.5)
	return z, cx, cy
end

local function updatePreview(mouse: Vector2)
	local d = drag
	if not d then
		return
	end
	local size = ghostSize(d.item, d.rotated)
	d.ghost.Size = UDim2.fromOffset(size.X, size.Y)
	d.ghost.Position = UDim2.fromOffset(mouse.X - d.grab.X, mouse.Y - d.grab.Y)
	local z, cx, cy = dropTarget(mouse)
	if preview then
		preview:Destroy()
		preview = nil
	end
	if not z then
		return
	end
	local ok: boolean
	local px, py, pw, ph
	if z.kind == "slot" then
		local def = Items.get(d.item.id)
		local occupied = State.profile ~= nil
			and State.profile.gear.slots[z.slot or ""] ~= nil
			and d.from ~= z.cid
		ok = def ~= nil and def.slot == z.slot and not occupied
		px, py, pw, ph = 0, 0, z.w * CELL, z.h * CELL
	else
		local fw, fh = Items.footprint(d.item.id, d.rotated)
		local under = Grid.itemAt(z.items, Items.footprint, cx, cy)
		local stackable = under ~= nil
			and under.uid ~= d.item.uid
			and under.id == d.item.id
			and Items.maxStack(d.item.id) > 1
		ok = stackable or Grid.fits(z.w, z.h, z.items, Items.footprint, cx, cy, fw, fh, d.item.uid)
		px, py, pw, ph = cx * CELL, cy * CELL, fw * CELL, fh * CELL
	end
	preview = New("Frame", {
		BackgroundColor3 = if ok then Theme.ok else Theme.danger,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(px, py),
		Size = UDim2.fromOffset(pw, ph),
		ZIndex = 10,
		Parent = z.frame,
	})
end

local function endDrag(mouse: Vector2)
	local d = drag
	drag = nil
	if preview then
		preview:Destroy()
		preview = nil
	end
	if not d then
		return
	end
	d.ghost:Destroy()
	local z, cx, cy = dropTarget(mouse)
	if z then
		Net.send("MoveItem", d.item.uid, z.cid, cx, cy, d.rotated)
	end
	-- show the tile again until the server's sync re-renders
	render()
end

-- Open / close -----------------------------------------------------------------------

function Inventory.isOpen(): boolean
	return isOpen
end

function Inventory.open()
	if isOpen or not State.flags.entered then
		return
	end
	isOpen = true
	overlay.Visible = true
	Root.pushMenu(MENU)
	render()
end

function Inventory.close()
	if not isOpen then
		return
	end
	isOpen = false
	overlay.Visible = false
	tooltip.Visible = false
	if drag then
		drag.ghost:Destroy()
		drag = nil
	end
	pressed = nil
	Root.popMenu(MENU)
	if State.container then
		Net.send("CloseContainer")
	end
end

function Inventory.toggle()
	if isOpen then
		Inventory.close()
	else
		Inventory.open()
	end
end

function Inventory.init()
	overlay = New("Frame", {
		Name = "InventoryOverlay",
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = Root.layer("Menus"),
	})
	main = Create.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1180, 820),
		Parent = overlay,
	})
	Root.addScale(main)
	header = Create.label("", 16, {
		Font = Theme.fontMono,
		TextColor3 = Theme.textDim,
		Position = UDim2.fromOffset(24, 14),
		Size = UDim2.new(1, -48, 0, 20),
		Parent = main,
	})
	Create.label("[TAB] CLOSE", 14, {
		Font = Theme.fontHead,
		TextColor3 = Theme.textDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 14),
		Size = UDim2.fromOffset(200, 20),
		Parent = main,
	})
	content = New("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 50),
		Size = UDim2.new(1, -48, 1, -70),
		Parent = main,
	})
	tooltip = Create.panel({
		Size = UDim2.fromOffset(320, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 60,
		Parent = Root.layer("Top"),
	}, { Create.padding(10) })
	tooltipText = Create.label("", 14, {
		Font = Theme.fontBody,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		ZIndex = 61,
		Parent = tooltip,
	})

	State.ProfileChanged:Connect(function()
		if not drag then
			render()
		end
	end)
	State.ContainerChanged:Connect(function(c)
		if c and not isOpen then
			Inventory.open()
		elseif not drag then
			render()
		end
	end)
	State.RaidChanged:Connect(function()
		Inventory.close()
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.Tab then
			if isOpen then
				Inventory.close()
			elseif not processed and not Root.isMenuOpen() then
				Inventory.open()
			end
		elseif input.KeyCode == Enum.KeyCode.R and drag then
			drag.rotated = not drag.rotated
			updatePreview(UserInputService:GetMouseLocation())
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		local mouse = UserInputService:GetMouseLocation()
		if drag then
			endDrag(mouse)
		elseif pressed then
			local p = pressed
			pressed = nil
			local now = os.clock()
			if lastClick.uid == p.item.uid and now - lastClick.t < 0.35 then
				Net.send("QuickMove", p.item.uid)
				lastClick.uid = ""
			else
				lastClick.uid = p.item.uid
				lastClick.t = now
			end
		end
	end)
end

function Inventory.start()
	RunService.RenderStepped:Connect(function()
		if not isOpen then
			return
		end
		local mouse = UserInputService:GetMouseLocation()
		if pressed and not drag and (mouse - pressed.at).Magnitude > 5 then
			local p = pressed
			pressed = nil
			startDrag(p)
		end
		if drag then
			updatePreview(mouse)
		end
		if tooltip.Visible then
			tooltip.Position = UDim2.fromOffset(mouse.X + 18, mouse.Y + 12)
		end
	end)
	-- dying or leaving the character closes the screen
	Players.LocalPlayer.CharacterAdded:Connect(function()
		Inventory.close()
	end)
end

return Inventory
