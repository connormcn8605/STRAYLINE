--!strict
-- Shared type definitions. Anything that crosses the client/server boundary
-- or is persisted lives here so both sides agree on the shape.

-- A concrete item somewhere in the world (stash, gear, loot crate).
-- Field names are short because whole inventories are saved and replicated.
export type ItemInstance = {
	uid: string, -- globally unique id
	id: string, -- ItemDef id (see Items.luau)
	x: number, -- 0-based column of top-left cell (ignored in equipment slots)
	y: number, -- 0-based row
	r: boolean, -- rotated 90 degrees
	n: number, -- stack count (1 for non-stackables)
	d: number?, -- durability 0..100 (weapons, armor)
	a: number?, -- rounds loaded (weapons)
}

export type SlotName = "weapon" | "armor" | "helmet" | "backpack"

export type Gear = {
	slots: { [string]: ItemInstance }, -- keyed by SlotName; missing = empty
	pockets: { ItemInstance },
	backpack: { ItemInstance }, -- contents of the equipped backpack
	secure: { ItemInstance }, -- survives death
}

export type Appearance = {
	species: string,
	fur: number, -- index into Species.FUR_PALETTE
	fur2: number, -- secondary fur
	marking: string, -- Species.MARKINGS
	eyes: number, -- index into Species.EYE_PALETTE
	scar: number, -- 0 none, see Species.SCARS
	hair: number, -- 0 none, see Species.HAIR
	outfit: number, -- index into Species.OUTFIT_PALETTE
}

export type Stats = {
	raids: number,
	extracts: number,
	deaths: number,
	mia: number,
	kills: number,
	npcKills: number,
	strayRuns: number,
	bestHaul: number,
}

export type Profile = {
	version: number,
	scrip: number,
	xp: number,
	appearance: Appearance,
	stash: { ItemInstance },
	gear: Gear,
	stats: Stats,
	hunger: number,
	hydration: number,
	inRaid: boolean, -- true while a main-character raid is live; a load with this set = disconnect death
	strayReadyAt: number, -- os.time() when the next free Stray run is available
	traderRep: { [string]: number },
	hideout: { [string]: number }, -- station id -> level
	created: number,
}

-- What the client is allowed to see of its own profile.
export type ClientView = {
	scrip: number,
	xp: number,
	level: number,
	appearance: Appearance,
	stash: { ItemInstance },
	gear: Gear, -- the ACTIVE gear (Stray kit during a Stray run)
	stats: Stats,
	strayReadyAt: number,
	serverTime: number,
	hideout: { [string]: number },
}

export type ContainerView = {
	id: string,
	name: string,
	w: number,
	h: number,
	items: { ItemInstance },
}

export type ExtractInfo = {
	name: string,
	position: Vector3,
}

export type RaidState = {
	mode: "hideout" | "raid",
	kind: ("main" | "stray")?,
	endsAt: number?, -- workspace:GetServerTimeNow() timestamp
	extracts: { ExtractInfo }?,
}

export type RaidResult = {
	outcome: "extracted" | "killed" | "mia",
	kind: "main" | "stray",
	duration: number,
	kills: number,
	lootValue: number,
	xp: number,
	extractName: string?,
	killer: string?,
}

export type Vitals = {
	hp: number,
	maxHp: number,
	hunger: number,
	hydration: number,
	bleeding: boolean,
	fracture: boolean,
	weight: number,
}

return nil
