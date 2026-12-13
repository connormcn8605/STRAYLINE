--!strict
return function(t: any, deps: any)
	local LootRoll = deps.LootRoll
	local Progression = deps.Progression
	local Format = deps.Format
	local describe, it, expect = t.describe, t.it, t.expect

	-- deterministic pseudo-random source
	local function lcg(seed: number): () -> number
		local s = seed
		return function()
			s = (s * 1103515245 + 12345) % 2147483648
			return s / 2147483648
		end
	end

	describe("LootRoll", function()
		local tbl = {
			rolls = { 2, 4 },
			entries = {
				{ id = "a", weight = 1 },
				{ id = "b", weight = 3, min = 5, max = 10 },
				{ id = "never", weight = 0 },
			},
		}
		it("rolls within the configured count range", function()
			local rand = lcg(7)
			for _ = 1, 200 do
				local drops = LootRoll.roll(tbl, rand)
				expect(#drops >= 2 and #drops <= 4).toBe(true)
			end
		end)
		it("respects stack ranges and never picks zero-weight entries", function()
			local rand = lcg(42)
			for _ = 1, 200 do
				for _, d in LootRoll.roll(tbl, rand) do
					expect(d.id ~= "never").toBe(true)
					if d.id == "b" then
						expect(d.n >= 5 and d.n <= 10).toBe(true)
					else
						expect(d.n).toBe(1)
					end
				end
			end
		end)
		it("weights picks roughly proportionally", function()
			local rand = lcg(1)
			local counts = { a = 0, b = 0 }
			for _ = 1, 4000 do
				local e = LootRoll.pick(tbl.entries, rand)
				counts[e.id] += 1
			end
			local ratio = counts.b / counts.a
			expect(ratio > 2.4 and ratio < 3.6).toBe(true)
		end)
		it("is deterministic for a given seed", function()
			local a = LootRoll.roll(tbl, lcg(99))
			local b = LootRoll.roll(tbl, lcg(99))
			expect(a).toEqual(b)
		end)
	end)

	describe("Progression", function()
		it("starts at level 1", function()
			expect(Progression.levelFromXp(0)).toBe(1)
		end)
		it("is monotonic and consistent with xpForLevel", function()
			local last = 0
			for level = 2, 20 do
				local need = Progression.xpForLevel(level)
				expect(need > last).toBe(true)
				expect(Progression.levelFromXp(need)).toBe(level)
				expect(Progression.levelFromXp(need - 1)).toBe(level - 1)
				last = need
			end
		end)
		it("reports progress between 0 and 1", function()
			for _, xp in { 0, 10, 999, 1000, 5555, 123456 } do
				local p = Progression.progress(xp)
				expect(p >= 0 and p <= 1).toBe(true)
			end
		end)
	end)

	describe("Format", function()
		it("groups thousands", function()
			expect(Format.thousands(0)).toBe("0")
			expect(Format.thousands(999)).toBe("999")
			expect(Format.thousands(1000)).toBe("1,000")
			expect(Format.thousands(1234567)).toBe("1,234,567")
			expect(Format.thousands(-25000)).toBe("-25,000")
		end)
		it("formats clocks", function()
			expect(Format.clock(0)).toBe("00:00")
			expect(Format.clock(125)).toBe("02:05")
			expect(Format.clock(-5)).toBe("00:00")
		end)
	end)
end
