--!strict
-- STRAYLINE client entry point (the only LocalScript).
-- Mounts the UI root, starts the state mirror, then boots controllers with
-- the same two-phase, priority-ordered pattern as the server.

local Root = require(script.UI.Root)
local State = require(script.Lib.State)

Root.mount()
State.init()

type Controller = { priority: number?, init: (() -> ())?, start: (() -> ())? }

local controllers: { { name: string, mod: Controller } } = {}
for _, child in script.Controllers:GetChildren() do
	if child:IsA("ModuleScript") then
		table.insert(controllers, { name = child.Name, mod = require(child) :: any })
	end
end
table.sort(controllers, function(a, b)
	return (a.mod.priority or 100) < (b.mod.priority or 100)
end)

for _, c in controllers do
	if c.mod.init then
		c.mod.init()
	end
end
for _, c in controllers do
	if c.mod.start then
		task.spawn(c.mod.start)
	end
end
