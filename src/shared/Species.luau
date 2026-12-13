--!strict
-- Playable species and the customization palettes. Pure data.
-- Colours are hex strings so this module loads in the CLI tests; convert with
-- Color3.fromHex on Roblox. Palettes are deliberately muted/naturalistic.

export type EarShape = "pointed" | "tall" | "tufted" | "round" | "long"
export type TailStyle = "bushy" | "long" | "stub" | "ringed" | "thick"

export type SpeciesDef = {
	id: string,
	name: string,
	ears: EarShape,
	earSize: number, -- scale multiplier
	muzzle: number, -- muzzle length in studs
	muzzleWidth: number,
	tail: TailStyle,
	tailLength: number, -- studs
	defaultFur: number,
	defaultFur2: number,
	defaultMarking: string,
	headScale: number,
}

local Species = {}

Species.FUR_PALETTE = {
	"#6e6a63", -- 1 ash grey
	"#8a7b68", -- 2 dun
	"#9a6a3e", -- 3 rust
	"#b0763a", -- 4 fox orange (muted)
	"#4e4640", -- 5 charcoal brown
	"#2b2a29", -- 6 near-black
	"#c9c1b2", -- 7 cream
	"#e0ddd6", -- 8 snow
	"#a39c8f", -- 9 silver
	"#7d5b3f", -- 10 chestnut
	"#5c5a50", -- 11 slate olive
	"#b8a27e", -- 12 sand
	"#8c4f2e", -- 13 red brown
	"#9d9890", -- 14 smoke
	"#d2b48c", -- 15 tan
	"#3f3a36", -- 16 soot
}

Species.EYE_PALETTE = {
	"#c49a3a", -- amber
	"#7a8a3e", -- olive green
	"#5e7c8c", -- steel blue
	"#a0a6a8", -- pale grey
	"#4a3226", -- dark brown
	"#b8b04e", -- yellow
	"#8f4a2a", -- copper
	"#9cc0c8", -- ice
}

Species.OUTFIT_PALETTE = {
	"#3d4033", -- olive drab
	"#2f3237", -- gunmetal
	"#4a3f33", -- worn leather
	"#5b5246", -- canvas
	"#323a3f", -- navy grey
	"#4b2e2a", -- oxblood
	"#5c6052", -- faded green
	"#25272a", -- black
	"#6a5f4e", -- khaki
	"#44494d", -- concrete
}

Species.MARKINGS = { "none", "socks", "mask", "tipped", "saddle", "stripes" }
Species.SCARS = { "none", "eye", "muzzle", "ear notch" }
Species.HAIR = { "none", "tuft", "mane", "fringe" }

local defs: { SpeciesDef } = {
	{
		id = "wolf",
		name = "Grey Wolf",
		ears = "pointed",
		earSize = 1.0,
		muzzle = 0.75,
		muzzleWidth = 0.7,
		tail = "bushy",
		tailLength = 2.6,
		defaultFur = 1,
		defaultFur2 = 7,
		defaultMarking = "mask",
		headScale = 1.0,
	},
	{
		id = "manedwolf",
		name = "Maned Wolf",
		ears = "tall",
		earSize = 1.35,
		muzzle = 0.85,
		muzzleWidth = 0.6,
		tail = "bushy",
		tailLength = 2.4,
		defaultFur = 13,
		defaultFur2 = 6,
		defaultMarking = "socks",
		headScale = 0.95,
	},
	{
		id = "fox",
		name = "Red Fox",
		ears = "pointed",
		earSize = 1.15,
		muzzle = 0.7,
		muzzleWidth = 0.55,
		tail = "bushy",
		tailLength = 2.9,
		defaultFur = 4,
		defaultFur2 = 7,
		defaultMarking = "tipped",
		headScale = 0.92,
	},
	{
		id = "coyote",
		name = "Coyote",
		ears = "pointed",
		earSize = 1.1,
		muzzle = 0.72,
		muzzleWidth = 0.58,
		tail = "bushy",
		tailLength = 2.3,
		defaultFur = 12,
		defaultFur2 = 7,
		defaultMarking = "saddle",
		headScale = 0.95,
	},
	{
		id = "shepherd",
		name = "German Shepherd",
		ears = "tall",
		earSize = 1.1,
		muzzle = 0.8,
		muzzleWidth = 0.68,
		tail = "bushy",
		tailLength = 2.5,
		defaultFur = 15,
		defaultFur2 = 6,
		defaultMarking = "saddle",
		headScale = 1.0,
	},
	{
		id = "lynx",
		name = "Lynx",
		ears = "tufted",
		earSize = 0.95,
		muzzle = 0.35,
		muzzleWidth = 0.7,
		tail = "stub",
		tailLength = 0.8,
		defaultFur = 12,
		defaultFur2 = 7,
		defaultMarking = "stripes",
		headScale = 1.0,
	},
	{
		id = "snowleopard",
		name = "Snow Leopard",
		ears = "round",
		earSize = 0.8,
		muzzle = 0.35,
		muzzleWidth = 0.72,
		tail = "thick",
		tailLength = 3.4,
		defaultFur = 9,
		defaultFur2 = 16,
		defaultMarking = "stripes",
		headScale = 1.0,
	},
	{
		id = "rabbit",
		name = "Hare",
		ears = "long",
		earSize = 1.4,
		muzzle = 0.25,
		muzzleWidth = 0.6,
		tail = "stub",
		tailLength = 0.5,
		defaultFur = 2,
		defaultFur2 = 7,
		defaultMarking = "socks",
		headScale = 0.95,
	},
	{
		id = "raccoon",
		name = "Raccoon",
		ears = "round",
		earSize = 0.85,
		muzzle = 0.5,
		muzzleWidth = 0.55,
		tail = "ringed",
		tailLength = 2.4,
		defaultFur = 14,
		defaultFur2 = 6,
		defaultMarking = "mask",
		headScale = 0.95,
	},
}

local byId: { [string]: SpeciesDef } = {}
local ids: { string } = {}
for _, def in defs do
	byId[def.id] = def
	table.insert(ids, def.id)
end

Species.list = defs
Species.ids = ids

function Species.get(id: string): SpeciesDef?
	return byId[id]
end

-- Returns a fresh default appearance table for a species.
function Species.defaultAppearance(id: string?): { [string]: any }
	local def = byId[id or "wolf"] or byId.wolf
	return {
		species = def.id,
		fur = def.defaultFur,
		fur2 = def.defaultFur2,
		marking = def.defaultMarking,
		eyes = 1,
		scar = 0,
		hair = 0,
		outfit = 1,
	}
end

-- Validates an appearance table from an untrusted source. Returns a clean
-- copy or nil. Used by the server on every customization request.
function Species.sanitize(raw: unknown): { [string]: any }?
	if typeof(raw) ~= "table" then
		return nil
	end
	local t = raw :: { [any]: any }
	local species = t.species
	if typeof(species) ~= "string" or byId[species] == nil then
		return nil
	end
	local function idx(v: any, max: number, allowZero: boolean): number?
		if typeof(v) ~= "number" or v ~= v or v ~= math.floor(v) then
			return nil
		end
		local lo = if allowZero then 0 else 1
		if v < lo or v > max then
			return nil
		end
		return v
	end
	local fur = idx(t.fur, #Species.FUR_PALETTE, false)
	local fur2 = idx(t.fur2, #Species.FUR_PALETTE, false)
	local eyes = idx(t.eyes, #Species.EYE_PALETTE, false)
	local outfit = idx(t.outfit, #Species.OUTFIT_PALETTE, false)
	local scar = idx(t.scar, #Species.SCARS - 1, true)
	local hair = idx(t.hair, #Species.HAIR - 1, true)
	local marking = t.marking
	if typeof(marking) ~= "string" or table.find(Species.MARKINGS, marking) == nil then
		return nil
	end
	if not (fur and fur2 and eyes and outfit and scar and hair) then
		return nil
	end
	return {
		species = species,
		fur = fur,
		fur2 = fur2,
		marking = marking,
		eyes = eyes,
		scar = scar,
		hair = hair,
		outfit = outfit,
	}
end

return Species
