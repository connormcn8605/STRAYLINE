--!strict
-- Level curve. Pure.

local Progression = {}

Progression.MAX_LEVEL = 50

-- Total XP required to reach `level` (level 1 = 0 xp).
function Progression.xpForLevel(level: number): number
	if level <= 1 then
		return 0
	end
	return math.floor(1000 * (level - 1) ^ 1.6)
end

function Progression.levelFromXp(xp: number): number
	local level = 1
	while level < Progression.MAX_LEVEL and xp >= Progression.xpForLevel(level + 1) do
		level += 1
	end
	return level
end

-- 0..1 progress towards the next level.
function Progression.progress(xp: number): number
	local level = Progression.levelFromXp(xp)
	if level >= Progression.MAX_LEVEL then
		return 1
	end
	local lo = Progression.xpForLevel(level)
	local hi = Progression.xpForLevel(level + 1)
	return (xp - lo) / (hi - lo)
end

return Progression
