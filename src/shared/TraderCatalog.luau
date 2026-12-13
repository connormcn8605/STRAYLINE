--!strict
-- FREEPAW trader "Ledger" (raccoon, smuggler network). Shared so the client
-- can render the shop, but the server only ever reads prices from its own
-- copy - the client sends nothing but an offer id. Pure data.

export type Offer = {
	id: string,
	item: string,
	n: number, -- stack size delivered
	price: number,
	minLevel: number,
}

local TraderCatalog = {
	traderId = "freepaw",
	name = "Ledger",
	faction = "FREEPAW",
	greeting = "Everything has a price, friend. Even quiet.",
	sellMultiplier = 0.6, -- of item value, scaled by durability
	offers = {
		{ id = "o_ammo9", item = "ammo_9x18", n = 30, price = 1500, minLevel = 1 },
		{ id = "o_ammo545", item = "ammo_545", n = 30, price = 4200, minLevel = 3 },
		{ id = "o_ammo12", item = "ammo_12g", n = 10, price = 1100, minLevel = 2 },
		{ id = "o_ammo762", item = "ammo_762r", n = 10, price = 3400, minLevel = 4 },
		{ id = "o_pm9", item = "pistol_pm9", n = 1, price = 12500, minLevel = 1 },
		{ id = "o_tz12", item = "shotgun_tz12", n = 1, price = 31000, minLevel = 2 },
		{ id = "o_kestrel", item = "smg_kestrel", n = 1, price = 27000, minLevel = 3 },
		{ id = "o_m91", item = "rifle_m91", n = 1, price = 42000, minLevel = 4 },
		{ id = "o_bandage", item = "med_bandage", n = 1, price = 2400, minLevel = 1 },
		{ id = "o_splint", item = "med_splint", n = 1, price = 4000, minLevel = 1 },
		{ id = "o_salvo", item = "med_fieldkit", n = 1, price = 11000, minLevel = 2 },
		{ id = "o_water", item = "drink_water", n = 1, price = 2800, minLevel = 1 },
		{ id = "o_crackers", item = "food_crackers", n = 1, price = 1200, minLevel = 1 },
		{ id = "o_stew", item = "food_stew", n = 1, price = 3300, minLevel = 1 },
		{ id = "o_vest", item = "armor_workvest", n = 1, price = 15500, minLevel = 1 },
		{ id = "o_helmet", item = "helmet_steel", n = 1, price = 12000, minLevel = 2 },
		{ id = "o_duffel", item = "bp_duffel", n = 1, price = 9000, minLevel = 1 },
		{ id = "o_ruck", item = "bp_rucksack", n = 1, price = 24000, minLevel = 3 },
	} :: { Offer },
}

return TraderCatalog
