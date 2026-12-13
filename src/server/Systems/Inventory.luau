--!strict
-- Server-authoritative grid inventory. Clients send intents (move this uid to
-- that cell); the server resolves which containers the player may touch right
-- now, validates footprint/overlap/slot rules, mutates the profile and
-- re-syncs. Nothing about an item's identity or count is ever taken from the
-- client.
--
-- Container ids the client may address:
--   "pockets" | "backpack" | "secure"   active gear grids
--   "stash"                             hideout only
--   "loot"                              the world container the player has open (raid only)
--   "slot:weapon" | "slot:armor" | "slot:helmet" | "slot:backpack"

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Grid = require(Shared.Util.Grid)
local Guard = require(Shared.Util.Guard)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Types = require(Shared.Types)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local Characters = require(script.Parent.Characters)
local Loot = require(script.Parent.Loot)
local PlayerData = require(script.Parent.PlayerData)
local Survival = require(script.Parent.Survival)

type ItemInstance = Types.ItemInstance

type GridRef = {
	kind: "grid",
	cid: string,
	list: { ItemInstance },
	w: number,
	h: number,
	loot: Loot.Container?,
}
type SlotRef = { kind: "slot", cid: string, slot: string, gear: Types.Gear }
type Ref = GridRef | SlotRef

local Inventory = {}
Inventory.priority = 50

local TARGETS = {
	"pockets",
	"backpack",
	"secure",
	"stash",
	"loot",
	"slot:weapon",
	"slot:armor",
	"slot:helmet",
	"slot:backpack",
}

local function resolve(player: Player, profile: Types.Profile, session: Sessions.Session, cid: string): Ref?
	local gear = Sessions.activeGear(player, profile)
	if cid == "pockets" or cid == "secure" or cid == "backpack" then
		local w, h = InvOps.gearGridSize(gear, cid)
		if w == 0 then
			return nil
		end
		return { kind = "grid", cid = cid, list = (gear :: any)[cid], w = w, h = h } :: GridRef
	elseif cid == "stash" then
		if session.mode ~= "hideout" then
			return nil
		end
		return {
			kind = "grid",
			cid = cid,
			list = profile.stash,
			w = Config.STASH_W,
			h = Config.STASH_H,
		} :: GridRef
	elseif cid == "loot" then
		local c = Loot.openFor(player)
		if not c then
			return nil
		end
		return { kind = "grid", cid = cid, list = c.items, w = c.w, h = c.h, loot = c } :: GridRef
	elseif cid:sub(1, 5) == "slot:" then
		local slot = cid:sub(6)
		if not table.find(InvOps.SLOTS, slot) then
			return nil
		end
		return { kind = "slot", cid = cid, slot = slot, gear = gear }
	end
	return nil
end

type Found = { ref: Ref, item: ItemInstance, index: number? }

local function find(player: Player, profile: Types.Profile, session: Sessions.Session, uid: string): Found?
	for _, cid in TARGETS do
		local ref = resolve(player, profile, session, cid)
		if ref then
			if ref.kind == "grid" then
				local i = InvOps.indexOf(ref.list, uid)
				if i then
					return { ref = ref, item = ref.list[i], index = i }
				end
			else
				local it = ref.gear.slots[ref.slot]
				if it and it.uid == uid then
					return { ref = ref, item = it, index = nil }
				end
			end
		end
	end
	return nil
end

local function removeFrom(found: Found)
	local ref = found.ref
	if ref.kind == "grid" then
		local i = InvOps.indexOf(ref.list, found.item.uid)
		if i then
			table.remove(ref.list, i)
		end
	else
		ref.gear.slots[ref.slot] = nil
	end
end

local function putBack(found: Found)
	local ref = found.ref
	if ref.kind == "grid" then
		table.insert(ref.list, found.item)
	else
		ref.gear.slots[ref.slot] = found.item
	end
end

local function afterChange(player: Player, refs: { Ref })
	PlayerData.markDirty(player)
	local slotsChanged = false
	for _, ref in refs do
		if ref.kind == "grid" and ref.loot then
			Loot.sync(ref.loot)
		elseif ref.kind == "slot" then
			slotsChanged = true
		end
	end
	if slotsChanged then
		Characters.refreshGear(player)
	end
	Survival.publish(player)
end

local function canUnequip(found: Found): (boolean, string?)
	if found.ref.kind == "slot" and found.ref.slot == "backpack" then
		if #found.ref.gear.backpack > 0 then
			return false, "Empty the backpack before taking it off."
		end
	end
	return true, nil
end

local function busy(session: Sessions.Session): boolean
	return session.resolving or os.clock() < session.usingUntil
end

local function onMove(player: Player, uid: unknown, target: unknown, x: unknown, y: unknown, rotated: unknown)
	if not Guard.str(uid, 64) or not Guard.oneOf(target, TARGETS) or not Guard.bool(rotated) then
		return
	end
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session or busy(session) then
		return
	end
	local found = find(player, profile, session, uid :: string)
	local dest = resolve(player, profile, session, target :: string)
	if not found or not dest then
		return
	end
	local item = found.item
	local def = Items.get(item.id)
	if not def then
		return
	end
	local ok, why = canUnequip(found)
	if not ok then
		Net.fire("Notify", player, why, "warn")
		return
	end

	if dest.kind == "slot" then
		if def.slot ~= dest.slot or dest.gear.slots[dest.slot] ~= nil then
			return
		end
		removeFrom(found)
		item.x, item.y, item.r = 0, 0, false
		dest.gear.slots[dest.slot] = item
		afterChange(player, { found.ref, dest })
		return
	end

	-- grid destination
	if not Guard.int(x, 0, 64) or not Guard.int(y, 0, 64) then
		return
	end
	local cx, cy = x :: number, y :: number
	if found.ref.kind == "slot" and found.ref.slot == "backpack" and dest.cid == "backpack" then
		return -- can't put a backpack inside itself
	end
	local sameList = found.ref.kind == "grid" and dest.list == (found.ref :: GridRef).list

	-- stack merge when dropped onto a matching stack
	local maxStack = Items.maxStack(item.id)
	if maxStack > 1 then
		local under = Grid.itemAt(dest.list, Items.footprint, cx, cy)
		if under and under.uid ~= item.uid and under.id == item.id and under.n < maxStack then
			local moved = math.min(maxStack - under.n, item.n)
			under.n += moved
			item.n -= moved
			if item.n <= 0 then
				removeFrom(found)
			end
			afterChange(player, { found.ref, dest })
			return
		end
	end

	local w, h = Items.footprint(item.id, rotated :: boolean)
	if
		not Grid.fits(
			dest.w,
			dest.h,
			dest.list,
			Items.footprint,
			cx,
			cy,
			w,
			h,
			if sameList then item.uid else nil
		)
	then
		return
	end
	removeFrom(found)
	item.x, item.y, item.r = cx, cy, rotated :: boolean
	table.insert(dest.list, item)
	afterChange(player, { found.ref, dest })
end

local function onQuickMove(player: Player, uid: unknown)
	if not Guard.str(uid, 64) then
		return
	end
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session or busy(session) then
		return
	end
	local found = find(player, profile, session, uid :: string)
	if not found then
		return
	end
	local ok, why = canUnequip(found)
	if not ok then
		Net.fire("Notify", player, why, "warn")
		return
	end
	local item = found.item
	local def = Items.get(item.id)
	if not def then
		return
	end
	local gear = Sessions.activeGear(player, profile)
	local fromCid = found.ref.cid
	local fromOwnGear = fromCid == "pockets"
		or fromCid == "backpack"
		or fromCid == "secure"
		or found.ref.kind == "slot"

	local dest: Ref? = nil
	if fromOwnGear then
		dest = resolve(player, profile, session, if session.mode == "hideout" then "stash" else "loot")
		if not dest then
			return -- nowhere to send it (raid with no container open)
		end
	end

	local originalN = item.n
	removeFrom(found)
	local left = item.n
	local touched: { Ref } = { found.ref }
	if dest and dest.kind == "grid" then
		left = InvOps.store(dest.list, dest.w, dest.h, item)
		table.insert(touched, dest)
	elseif not fromOwnGear then
		-- from stash/loot into gear: equip if the slot is free, else pockets/backpack
		if def.slot and gear.slots[def.slot] == nil then
			item.x, item.y, item.r = 0, 0, false
			gear.slots[def.slot] = item
			left = 0
			table.insert(touched, { kind = "slot", cid = "slot:" .. def.slot, slot = def.slot, gear = gear })
		else
			left = InvOps.storeInGear(gear, item)
			table.insert(touched, { kind = "grid", cid = "pockets", list = gear.pockets, w = 0, h = 0 })
		end
	end

	if left > 0 then
		item.n = left
		putBack(found)
		if left == originalN then
			Net.fire("Notify", player, "No room.", "warn")
		end
	end
	afterChange(player, touched)
end

local function onUse(player: Player, uid: unknown)
	if not Guard.str(uid, 64) then
		return
	end
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session or busy(session) then
		return
	end
	local found = find(player, profile, session, uid :: string)
	if not found or found.ref.kind ~= "grid" or found.ref.cid == "loot" then
		return
	end
	local def = Items.get(found.item.id)
	if not def or not def.use then
		return
	end
	local use = def.use
	session.usingUntil = os.clock() + use.time
	Net.fire("ActionProgress", player, "Using " .. def.name, use.time)
	local mode = session.mode
	task.delay(use.time, function()
		local s = Sessions.get(player)
		local p = PlayerData.get(player)
		if not s or not p or s.mode ~= mode or s.resolving then
			return
		end
		local again = find(player, p, s, uid :: string)
		if not again or again.ref.kind ~= "grid" or again.ref.cid == "loot" then
			return
		end
		again.item.n -= 1
		if again.item.n <= 0 then
			removeFrom(again)
		end
		Survival.applyUse(player, use)
		afterChange(player, { again.ref })
	end)
end

function Inventory.init()
	Net.on("MoveItem", onMove)
	Net.on("QuickMove", onQuickMove)
	Net.on("UseItem", onUse)
end

return Inventory
