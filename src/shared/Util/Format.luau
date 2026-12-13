--!strict
-- Display formatting helpers. Pure.

local Format = {}

-- 25000 -> "25,000"
function Format.thousands(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return if n < 0 then "-" .. out else out
end

function Format.scrip(n: number): string
	return Format.thousands(n) .. " SCR"
end

-- 125 -> "02:05"
function Format.clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

function Format.kg(n: number): string
	return string.format("%.1f kg", n)
end

return Format
