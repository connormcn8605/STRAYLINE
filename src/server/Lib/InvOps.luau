--!strict
-- Inventory operations shared by every server system that touches items:
-- creating instances, resolving a player's containers, placing items into
-- grids, weight/value totals. Owns no state.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Grid = require(Shared.Util.Grid)
local Items = require(Shared.Items)
local Types = require(Shared.Types)

type ItemInstance = Types.ItemInstance
type Gear = Types.Gear

local InvOps = {}

InvOps.SLOTS = { "weapon", "armor", "helmet", "backpack" }

function InvOps.newUid(): string
	return (HttpService:GenerateGUID(false):gsub("-", "")):sub(1, 16)
end

-- Fresh item instance. Weapons spawn with random-ish durability unless given.
function InvOps.newItem(id: string, n: number?, opts: { d: number?, a: number? }?): ItemInstance
	local def = Items.get(id)
	assert(def, `unknown item {id}`)
	local item: ItemInstance = {
		uid = InvOps.newUid(),
		id = id,
		x = 0,
		y = 0,
		r = false,
		n = math.clamp(n or 1, 1, def.stack or 1),
	}
	if def.weapon or def.protection then
		item.d = if opts and opts.d then opts.d else 100
	end
	if def.weapon then
		item.a = if opts and opts.a then math.clamp(opts.a, 0, def.weapon.mag) else 0
	end
	return item
end

function InvOps.emptyGear(): Gear
	return { slots = {}, pockets = {}, backpack = {}, secure = {} }
end

function InvOps.deepCopy<T>(v: T): T
	if typeof(v) ~= "table" then
		return v
	end
	local out = {}
	for k, val in v :: any do
		out[k] = InvOps.deepCopy(val)
	end
	return out :: any
end

-- Size of a gear grid container. Backpack grid depends on the equipped pack.
function InvOps.gearGridSize(gear: Gear, cid: string): (number, number)
	if cid == "pockets" then
		return Config.POCKETS_W, Config.POCKETS_H
	elseif cid == "secure" then
		return Config.SECURE_W, Config.SECURE_H
	elseif cid == "backpack" then
		local bp = gear.slots.backpack
		local def = bp and Items.get(bp.id)
		if def and def.grid then
			return def.grid.w, def.grid.h
		end
		return 0, 0
	end
	return 0, 0
end

-- Place an item into a grid list at the first free spot. Mutates item.x/y/r.
function InvOps.autoPlace(list: { ItemInstance }, w: number, h: number, item: ItemInstance): boolean
	local x, y, r = Grid.findSpace(w, h, list, Items.footprint, item.id)
	if x == nil or y == nil then
		return false
	end
	item.x, item.y, item.r = x, y, r == true
	table.insert(list, item)
	return true
end

-- Merge a stackable item into existing stacks first, then auto-place the rest.
-- Returns the count that could NOT be stored.
function InvOps.store(list: { ItemInstance }, w: number, h: number, item: ItemInstance): number
	local max = Items.maxStack(item.id)
	if max > 1 then
		for _, other in list do
			if other.id == item.id and other.n < max then
				local moved = math.min(max - other.n, item.n)
				other.n += moved
				item.n -= moved
				if item.n <= 0 then
					return 0
				end
			end
		end
	end
	if InvOps.autoPlace(list, w, h, item) then
		return 0
	end
	return item.n
end

-- Try pockets, then backpack. Returns leftover count.
function InvOps.storeInGear(gear: Gear, item: ItemInstance): number
	local pw, ph = InvOps.gearGridSize(gear, "pockets")
	local left = InvOps.store(gear.pockets, pw, ph, item)
	if left == 0 then
		return 0
	end
	local bw, bh = InvOps.gearGridSize(gear, "backpack")
	if bw > 0 then
		return InvOps.store(gear.backpack, bw, bh, item)
	end
	return left
end

function InvOps.indexOf(list: { ItemInstance }, uid: string): number?
	for i, it in list do
		if it.uid == uid then
			return i
		end
	end
	return nil
end

-- Every item a gear set holds, including equipped slots.
function InvOps.gearItems(gear: Gear): { ItemInstance }
	local out = {}
	for _, slot in InvOps.SLOTS do
		local it = gear.slots[slot]
		if it then
			table.insert(out, it)
		end
	end
	for _, list in { gear.pockets, gear.backpack, gear.secure } do
		for _, it in list do
			table.insert(out, it)
		end
	end
	return out
end

function InvOps.weight(gear: Gear): number
	local total = 0
	for _, it in InvOps.gearItems(gear) do
		total += Items.weightOf(it.id, it.n)
	end
	return total
end

function InvOps.value(list: { ItemInstance }): number
	local total = 0
	for _, it in list do
		total += Items.valueOf(it.id, it.n, it.d)
	end
	return total
end

-- Count rounds of a given ammo id across pockets + backpack.
function InvOps.countAmmo(gear: Gear, ammoId: string): number
	local n = 0
	for _, list in { gear.pockets, gear.backpack } do
		for _, it in list do
			if it.id == ammoId then
				n += it.n
			end
		end
	end
	return n
end

-- Remove up to `count` rounds; returns how many were removed.
function InvOps.takeAmmo(gear: Gear, ammoId: string, count: number): number
	local taken = 0
	for _, list in { gear.pockets, gear.backpack } do
		for i = #list, 1, -1 do
			local it = list[i]
			if it.id == ammoId and taken < count then
				local take = math.min(it.n, count - taken)
				it.n -= take
				taken += take
				if it.n <= 0 then
					table.remove(list, i)
				end
			end
		end
	end
	return taken
end

-- Drop any item whose def no longer exists (removed from the catalogue) and
-- any grid item that overlaps or is out of bounds. Used when loading saves.
function InvOps.sanitizeList(list: { ItemInstance }, w: number, h: number): { ItemInstance }
	local clean: { ItemInstance } = {}
	local overflow: { ItemInstance } = {}
	for _, it in list do
		if Items.exists(it.id) then
			local fw, fh = Items.footprint(it.id, it.r)
			if Grid.fits(w, h, clean, Items.footprint, it.x, it.y, fw, fh) then
				table.insert(clean, it)
			else
				table.insert(overflow, it)
			end
		end
	end
	for _, it in overflow do
		InvOps.autoPlace(clean, w, h, it)
	end
	return clean
end

return InvOps
