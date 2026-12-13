--!strict
-- Weighted loot rolling. Pure: the caller passes a random source so results
-- are deterministic under test (pass Random.new(seed):NextNumber on Roblox,
-- or any () -> number in [0,1) from the CLI).

export type Entry = {
	id: string,
	weight: number,
	min: number?, -- stack count range for stackables
	max: number?,
}

export type Table = {
	rolls: { number }, -- {min, max} number of items rolled
	entries: { Entry },
}

export type Drop = { id: string, n: number }

export type RandomFn = () -> number

local LootRoll = {}

local function randInt(rand: RandomFn, lo: number, hi: number): number
	if hi <= lo then
		return lo
	end
	return lo + math.floor(rand() * (hi - lo + 1))
end

function LootRoll.totalWeight(entries: { Entry }): number
	local total = 0
	for _, e in entries do
		total += math.max(e.weight, 0)
	end
	return total
end

function LootRoll.pick(entries: { Entry }, rand: RandomFn): Entry?
	local total = LootRoll.totalWeight(entries)
	if total <= 0 then
		return nil
	end
	local roll = rand() * total
	for _, e in entries do
		local w = math.max(e.weight, 0)
		if roll < w then
			return e
		end
		roll -= w
	end
	return entries[#entries]
end

function LootRoll.roll(tbl: Table, rand: RandomFn): { Drop }
	local drops: { Drop } = {}
	local count = randInt(rand, tbl.rolls[1], tbl.rolls[2] or tbl.rolls[1])
	for _ = 1, count do
		local e = LootRoll.pick(tbl.entries, rand)
		if e then
			local n = randInt(rand, e.min or 1, e.max or e.min or 1)
			table.insert(drops, { id = e.id, n = n })
		end
	end
	return drops
end

return LootRoll
