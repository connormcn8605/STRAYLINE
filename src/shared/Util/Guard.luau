--!strict
-- Runtime validators for remote arguments. Every value from a client is
-- `unknown` until one of these says otherwise.

local Guard = {}

function Guard.finite(v: unknown): boolean
	return typeof(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function Guard.int(v: unknown, lo: number, hi: number): boolean
	return Guard.finite(v)
		and (v :: number) == math.floor(v :: number)
		and (v :: number) >= lo
		and (v :: number) <= hi
end

function Guard.str(v: unknown, maxLen: number): boolean
	return typeof(v) == "string" and #(v :: string) > 0 and #(v :: string) <= maxLen
end

function Guard.bool(v: unknown): boolean
	return typeof(v) == "boolean"
end

function Guard.vec3(v: unknown, maxMagnitude: number?): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	local vec = v :: Vector3
	if not (Guard.finite(vec.X) and Guard.finite(vec.Y) and Guard.finite(vec.Z)) then
		return false
	end
	return maxMagnitude == nil or vec.Magnitude <= maxMagnitude
end

function Guard.oneOf(v: unknown, options: { string }): boolean
	if typeof(v) ~= "string" then
		return false
	end
	return table.find(options, v :: string) ~= nil
end

return Guard
