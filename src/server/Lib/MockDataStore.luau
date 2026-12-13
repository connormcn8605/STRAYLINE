--!strict
-- In-memory stand-in for a GlobalDataStore, used in Studio when API access is
-- off (File > Game Settings > Security > Enable Studio Access to API Services).
-- Implements only what PlayerData uses. Data is lost when the session stops.

local MockDataStore = {}
MockDataStore.__index = MockDataStore

export type Mock = typeof(setmetatable({} :: { data: { [string]: any } }, MockDataStore))

function MockDataStore.new(): Mock
	return setmetatable({ data = {} }, MockDataStore)
end

local function copy(v: any): any
	if typeof(v) ~= "table" then
		return v
	end
	local out = {}
	for k, val in v do
		out[k] = copy(val)
	end
	return out
end

function MockDataStore.GetAsync(self: Mock, key: string): any
	return copy(self.data[key])
end

function MockDataStore.UpdateAsync(self: Mock, key: string, transform: (any) -> any): any
	local result = transform(copy(self.data[key]))
	if result ~= nil then
		self.data[key] = copy(result)
	end
	return copy(self.data[key])
end

return MockDataStore
