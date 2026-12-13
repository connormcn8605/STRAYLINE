--!strict
-- STRAYLINE server entry point (the only server Script).
-- Two-phase bootstrap: every system's init() runs (sorted by `priority`,
-- lower first) before any start(). init wires remotes/signals and must not
-- block for long; start runs loops and is spawned.

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)

Net.setupServer()

type System = { priority: number?, init: (() -> ())?, start: (() -> ())? }

local systems: { { name: string, mod: System } } = {}
for _, child in script.Systems:GetChildren() do
	if child:IsA("ModuleScript") then
		table.insert(systems, { name = child.Name, mod = require(child) :: any })
	end
end
table.sort(systems, function(a, b)
	return (a.mod.priority or 100) < (b.mod.priority or 100)
end)

for _, s in systems do
	if s.mod.init then
		local t = os.clock()
		s.mod.init()
		local took = os.clock() - t
		if took > 0.5 then
			print(string.format("[STRAYLINE] %s.init took %.2fs", s.name, took))
		end
	end
end

for _, s in systems do
	if s.mod.start then
		task.spawn(s.mod.start)
	end
end

print(`[STRAYLINE] server started ({#systems} systems)`)
