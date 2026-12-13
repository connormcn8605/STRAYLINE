--!strict
-- Minimal test runner with describe/it/expect. Pure Luau (no Roblox APIs) so
-- the same specs run in CI via the Luau CLI and in Studio via DevTools.
--
-- A spec module returns: function(t: TestApi, deps: { [string]: any })

export type Expectation = {
	toBe: (expected: any) -> (),
	toEqual: (expected: any) -> (),
	toBeTruthy: () -> (),
	toBeFalsy: () -> (),
	toBeNil: () -> (),
	toBeGreaterThan: (n: number) -> (),
	toBeLessThan: (n: number) -> (),
	toBeCloseTo: (n: number, eps: number?) -> (),
}

export type TestApi = {
	describe: (name: string, fn: () -> ()) -> (),
	it: (name: string, fn: () -> ()) -> (),
	expect: (value: any) -> Expectation,
}

export type Result = { passed: number, failed: number, failures: { string } }

local TestRunner = {}

local function show(v: any): string
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function expect(value: any): Expectation
	local function fail(msg: string)
		error(msg, 3)
	end
	return {
		toBe = function(expected)
			if value ~= expected then
				fail(`expected {show(expected)}, got {show(value)}`)
			end
		end,
		toEqual = function(expected)
			if not deepEqual(value, expected) then
				fail("tables are not deeply equal")
			end
		end,
		toBeTruthy = function()
			if not value then
				fail(`expected truthy, got {show(value)}`)
			end
		end,
		toBeFalsy = function()
			if value then
				fail(`expected falsy, got {show(value)}`)
			end
		end,
		toBeNil = function()
			if value ~= nil then
				fail(`expected nil, got {show(value)}`)
			end
		end,
		toBeGreaterThan = function(n)
			if not (value > n) then
				fail(`expected {show(value)} > {n}`)
			end
		end,
		toBeLessThan = function(n)
			if not (value < n) then
				fail(`expected {show(value)} < {n}`)
			end
		end,
		toBeCloseTo = function(n, eps)
			if math.abs(value - n) > (eps or 1e-6) then
				fail(`expected {show(value)} ~= {n}`)
			end
		end,
	}
end

function TestRunner.run(
	specs: { [string]: (TestApi, { [string]: any }) -> () },
	deps: { [string]: any }
): Result
	local result: Result = { passed = 0, failed = 0, failures = {} }
	local names = {}
	for name in specs do
		table.insert(names, name)
	end
	table.sort(names)
	for _, specName in names do
		local path: { string } = { specName }
		local api: TestApi
		api = {
			describe = function(name, fn)
				table.insert(path, name)
				fn()
				table.remove(path)
			end,
			it = function(name, fn)
				local ok, err = pcall(fn)
				if ok then
					result.passed += 1
				else
					result.failed += 1
					table.insert(
						result.failures,
						table.concat(path, " > ") .. " > " .. name .. ": " .. tostring(err)
					)
				end
			end,
			expect = expect,
		}
		local ok, err = pcall(specs[specName], api, deps)
		if not ok then
			result.failed += 1
			table.insert(result.failures, specName .. ": spec crashed: " .. tostring(err))
		end
	end
	return result
end

return TestRunner
