--!strict
-- CLI test entry: `luau scripts/run-tests.luau` from the repo root.
-- Loads the pure modules directly by path (they use no Roblox globals) and
-- runs the same specs Studio runs through DevTools ("tests" command).

local TestRunner = require("../tests/TestRunner")

local deps = {
	Grid = require("../src/shared/Util/Grid"),
	Items = require("../src/shared/Items"),
	LootRoll = require("../src/shared/Util/LootRoll"),
	LootTables = require("../src/server/Data/LootTables"),
	Progression = require("../src/shared/Util/Progression"),
	Species = require("../src/shared/Species"),
	Format = require("../src/shared/Util/Format"),
	TraderCatalog = require("../src/shared/TraderCatalog"),
}

local specs = {
	["Grid.spec"] = require("../tests/specs/Grid.spec"),
	["Data.spec"] = require("../tests/specs/Data.spec"),
	["Logic.spec"] = require("../tests/specs/Logic.spec"),
}

local result = TestRunner.run(specs :: any, deps)
for _, failure in result.failures do
	print("FAIL  " .. failure)
end
print(string.format("%d passed, %d failed", result.passed, result.failed))
if result.failed > 0 then
	error("tests failed", 0)
end
