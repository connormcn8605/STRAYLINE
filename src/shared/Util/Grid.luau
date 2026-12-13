--!strict
-- Pure grid-inventory math. No Roblox globals, no requires: the caller passes
-- a footprint function so this module stays testable from the CLI.
--
-- Coordinates are 0-based cells. An item occupies [x, x+w) x [y, y+h).

export type GridItem = {
	uid: string,
	id: string,
	x: number,
	y: number,
	r: boolean,
}

-- (itemId, rotated) -> (width, height)
export type FootprintFn = (string, boolean) -> (number, number)

local Grid = {}

local function overlaps(
	ax: number,
	ay: number,
	aw: number,
	ah: number,
	bx: number,
	by: number,
	bw: number,
	bh: number
): boolean
	return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

function Grid.inBounds(cw: number, ch: number, x: number, y: number, w: number, h: number): boolean
	return x >= 0 and y >= 0 and x + w <= cw and y + h <= ch
end

-- Can a w*h footprint sit at (x, y)? `ignoreUid` lets an item be moved within
-- its own container without colliding with itself.
function Grid.fits(
	cw: number,
	ch: number,
	items: { any },
	footprint: FootprintFn,
	x: number,
	y: number,
	w: number,
	h: number,
	ignoreUid: string?
): boolean
	if not Grid.inBounds(cw, ch, x, y, w, h) then
		return false
	end
	for _, it in items do
		if it.uid ~= ignoreUid then
			local iw, ih = footprint(it.id, it.r)
			if overlaps(x, y, w, h, it.x, it.y, iw, ih) then
				return false
			end
		end
	end
	return true
end

-- Item occupying a given cell, if any.
function Grid.itemAt(items: { any }, footprint: FootprintFn, cx: number, cy: number): any?
	for _, it in items do
		local iw, ih = footprint(it.id, it.r)
		if cx >= it.x and cx < it.x + iw and cy >= it.y and cy < it.y + ih then
			return it
		end
	end
	return nil
end

-- First free spot, scanning row-major. Tries the unrotated orientation first,
-- then rotated (if the item isn't square). Returns nil when the item can't fit.
function Grid.findSpace(
	cw: number,
	ch: number,
	items: { any },
	footprint: FootprintFn,
	itemId: string,
	ignoreUid: string?
): (number?, number?, boolean?)
	local orientations = { false, true }
	for _, rotated in orientations do
		local w, h = footprint(itemId, rotated)
		if rotated and w == h then
			continue
		end
		for y = 0, ch - h do
			for x = 0, cw - w do
				if Grid.fits(cw, ch, items, footprint, x, y, w, h, ignoreUid) then
					return x, y, rotated
				end
			end
		end
	end
	return nil, nil, nil
end

-- Sanity check used by tests and the data loader: no overlaps, all in bounds.
function Grid.validate(cw: number, ch: number, items: { any }, footprint: FootprintFn): (boolean, string?)
	for i, a in items do
		local aw, ah = footprint(a.id, a.r)
		if not Grid.inBounds(cw, ch, a.x, a.y, aw, ah) then
			return false, `item {a.uid} out of bounds`
		end
		for j = i + 1, #items do
			local b = items[j]
			local bw, bh = footprint(b.id, b.r)
			if overlaps(a.x, a.y, aw, ah, b.x, b.y, bw, bh) then
				return false, `items {a.uid} and {b.uid} overlap`
			end
		end
	end
	return true, nil
end

return Grid
