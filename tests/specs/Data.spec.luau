--!strict
-- Content integrity: catches broken references when items, loot tables or
-- trader offers are edited.
return function(t: any, deps: any)
	local Items = deps.Items
	local LootTables = deps.LootTables
	local TraderCatalog = deps.TraderCatalog
	local Species = deps.Species
	local describe, it, expect = t.describe, t.it, t.expect

	describe("Items", function()
		it("has unique, well-formed definitions", function()
			local seen = {}
			for _, def in Items.list do
				expect(seen[def.id]).toBeNil()
				seen[def.id] = true
				expect(def.w >= 1 and def.h >= 1).toBe(true)
				expect(def.weight >= 0).toBe(true)
				expect(def.value > 0).toBe(true)
				expect(Items.RARITY_COLORS[def.rarity]).toBeTruthy()
			end
		end)
		it("weapons reference real ammo and sane stats", function()
			for _, def in Items.list do
				local w = def.weapon
				if w then
					expect(def.slot).toBe("weapon")
					local ammo = Items.get(w.ammo)
					expect(ammo).toBeTruthy()
					expect(ammo.category).toBe("Ammo")
					expect(w.rpm > 0 and w.mag > 0 and w.range > 0).toBe(true)
				end
			end
		end)
		it("equipment has the right slot and data", function()
			for _, def in Items.list do
				if def.category == "Backpack" then
					expect(def.slot).toBe("backpack")
					expect(def.grid).toBeTruthy()
				elseif def.category == "Armor" then
					expect(def.slot).toBe("armor")
					expect(def.protection).toBeTruthy()
				elseif def.category == "Helmet" then
					expect(def.slot).toBe("helmet")
				end
			end
		end)
		it("every backpack fits a stash and is smaller than its capacity budget", function()
			for _, def in Items.list do
				if def.grid then
					expect(def.w <= 10 and def.h <= 30).toBe(true)
				end
			end
		end)
		it("food/drink/meds have use effects", function()
			for _, def in Items.list do
				if def.category == "Food" or def.category == "Drink" or def.category == "Medical" then
					expect(def.use).toBeTruthy()
					expect(def.use.time > 0).toBe(true)
				end
			end
		end)
		it("footprint swaps on rotation", function()
			local w, h = Items.footprint("rifle_vsk74", false)
			local rw, rh = Items.footprint("rifle_vsk74", true)
			expect(w).toBe(rh)
			expect(h).toBe(rw)
		end)
		it("values stacks per unit and scales durability", function()
			expect(Items.valueOf("ammo_9x18", 10)).toBe(400)
			expect(Items.valueOf("pistol_pm9", 1, 50)).toBeLessThan(Items.valueOf("pistol_pm9", 1, 100))
		end)
	end)

	describe("LootTables", function()
		for kind, tbl in LootTables do
			it(kind .. " references real items that fit the container", function()
				expect(#tbl.entries > 0).toBe(true)
				expect(tbl.rolls[1] <= tbl.rolls[2]).toBe(true)
				for _, e in tbl.entries do
					local def = Items.get(e.id)
					expect(def).toBeTruthy()
					local fits = (def.w <= tbl.w and def.h <= tbl.h) or (def.h <= tbl.w and def.w <= tbl.h)
					expect(fits).toBe(true)
					if e.max then
						expect(e.max <= Items.maxStack(e.id)).toBe(true)
					end
				end
			end)
		end
	end)

	describe("TraderCatalog", function()
		it("offers are valid and can't be flipped for profit", function()
			local ids = {}
			for _, offer in TraderCatalog.offers do
				expect(ids[offer.id]).toBeNil()
				ids[offer.id] = true
				expect(Items.get(offer.item)).toBeTruthy()
				expect(offer.n <= Items.maxStack(offer.item)).toBe(true)
				local resale = math.floor(Items.valueOf(offer.item, offer.n) * TraderCatalog.sellMultiplier)
				expect(offer.price > resale).toBe(true)
			end
		end)
	end)

	describe("Species", function()
		it("defaults are valid appearances", function()
			for _, def in Species.list do
				local a = Species.defaultAppearance(def.id)
				expect(Species.sanitize(a)).toBeTruthy()
			end
		end)
		it("rejects malformed appearances", function()
			local good = Species.defaultAppearance("fox")
			expect(Species.sanitize(nil)).toBeNil()
			expect(Species.sanitize("fox")).toBeNil()
			local bad = table.clone(good)
			bad.species = "dragon"
			expect(Species.sanitize(bad)).toBeNil()
			bad = table.clone(good)
			bad.fur = 999
			expect(Species.sanitize(bad)).toBeNil()
			bad = table.clone(good)
			bad.eyes = 0 / 0
			expect(Species.sanitize(bad)).toBeNil()
			bad = table.clone(good)
			bad.outfit = 1.5
			expect(Species.sanitize(bad)).toBeNil()
			bad = table.clone(good)
			bad.marking = "glitter"
			expect(Species.sanitize(bad)).toBeNil()
		end)
		it("strips unknown fields", function()
			local a = Species.defaultAppearance("lynx")
			a.admin = true
			local clean = Species.sanitize(a)
			expect(clean.admin).toBeNil()
		end)
	end)
end
