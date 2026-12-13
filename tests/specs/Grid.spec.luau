--!strict
return function(t: any, deps: any)
	local Grid = deps.Grid
	local describe, it, expect = t.describe, t.it, t.expect

	-- simple footprint table for tests: id -> {w, h}
	local sizes = { a = { 1, 1 }, wide = { 3, 1 }, big = { 2, 2 }, tall = { 1, 3 } }
	local function fp(id: string, rotated: boolean): (number, number)
		local s = sizes[id]
		if rotated then
			return s[2], s[1]
		end
		return s[1], s[2]
	end

	describe("inBounds", function()
		it("accepts items fully inside", function()
			expect(Grid.inBounds(4, 4, 0, 0, 4, 4)).toBe(true)
		end)
		it("rejects negative or overflowing positions", function()
			expect(Grid.inBounds(4, 4, -1, 0, 1, 1)).toBe(false)
			expect(Grid.inBounds(4, 4, 3, 0, 2, 1)).toBe(false)
			expect(Grid.inBounds(4, 4, 0, 4, 1, 1)).toBe(false)
		end)
	end)

	describe("fits", function()
		local items = { { uid = "1", id = "big", x = 0, y = 0, r = false } }
		it("detects overlap", function()
			expect(Grid.fits(4, 4, items, fp, 1, 1, 1, 1)).toBe(false)
		end)
		it("allows adjacent placement", function()
			expect(Grid.fits(4, 4, items, fp, 2, 0, 2, 2)).toBe(true)
		end)
		it("ignores the item being moved", function()
			expect(Grid.fits(4, 4, items, fp, 1, 1, 2, 2, "1")).toBe(true)
		end)
	end)

	describe("findSpace", function()
		it("fills row-major from the top-left", function()
			local x, y, r = Grid.findSpace(4, 4, {}, fp, "big")
			expect(x).toBe(0)
			expect(y).toBe(0)
			expect(r).toBe(false)
		end)
		it("rotates when only the rotated orientation fits", function()
			local x, y, r = Grid.findSpace(1, 3, {}, fp, "wide")
			expect(x).toBe(0)
			expect(y).toBe(0)
			expect(r).toBe(true)
		end)
		it("returns nil when full", function()
			local items = { { uid = "1", id = "big", x = 0, y = 0, r = false } }
			local x = Grid.findSpace(2, 2, items, fp, "a")
			expect(x).toBeNil()
		end)
		it("packs many 1x1 items without overlap", function()
			local items = {}
			for i = 1, 16 do
				local x, y, r = Grid.findSpace(4, 4, items, fp, "a")
				expect(x).toBeTruthy()
				table.insert(items, { uid = tostring(i), id = "a", x = x, y = y, r = r })
			end
			expect((Grid.validate(4, 4, items, fp))).toBe(true)
			expect(Grid.findSpace(4, 4, items, fp, "a")).toBeNil()
		end)
	end)

	describe("itemAt / validate", function()
		local items = { { uid = "t", id = "tall", x = 2, y = 1, r = false } }
		it("finds the item covering a cell", function()
			expect(Grid.itemAt(items, fp, 2, 3).uid).toBe("t")
			expect(Grid.itemAt(items, fp, 1, 1)).toBeNil()
		end)
		it("flags overlaps", function()
			local bad = {
				{ uid = "1", id = "big", x = 0, y = 0, r = false },
				{ uid = "2", id = "a", x = 1, y = 1, r = false },
			}
			expect((Grid.validate(4, 4, bad, fp))).toBe(false)
		end)
	end)
end
