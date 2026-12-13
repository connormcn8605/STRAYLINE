--!strict
-- QA commands for testing in Studio (and for allowlisted UserIds in live
-- servers - see Data/Admins). Every command is re-checked server-side; the
-- client DevPanel only appears for players with the IsDev attribute.
--
-- Commands: give <itemId> [n] | scrip <n> | xp <n> | time <seconds> | extract
--           kill | heal | npc | restock | reset | tests | stray | tp <hideout|map>

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Guard = require(Shared.Util.Guard)
local Items = require(Shared.Items)
local Net = require(Shared.Net)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local Loot = require(script.Parent.Loot)
local NPC = require(script.Parent.NPC)
local PlayerData = require(script.Parent.PlayerData)
local Raid = require(script.Parent.Raid)
local Survival = require(script.Parent.Survival)
local World = require(script.Parent.World)

local DevTools = {}
DevTools.priority = 90

local function reply(player: Player, text: string)
	Net.fire("Notify", player, text, "dev")
	print(`[DevTools] {player.Name}: {text}`)
end

-- Runs the unit specs mapped into ServerStorage.Tests (same specs CI runs).
function DevTools.runTests(): (number, number, { string })
	local tests = ServerStorage:FindFirstChild("Tests")
	if not tests then
		return 0, 0, { "ServerStorage.Tests not found" }
	end
	local runner = require(tests:FindFirstChild("TestRunner") :: ModuleScript) :: any
	local deps = {
		Grid = require(Shared.Util.Grid),
		Items = require(Shared.Items),
		LootRoll = require(Shared.Util.LootRoll),
		LootTables = require(Server.Data.LootTables),
		Progression = require(Shared.Util.Progression),
		Species = require(Shared.Species),
		Format = require(Shared.Util.Format),
		TraderCatalog = require(Shared.TraderCatalog),
	}
	local specs = {}
	local folder = tests:FindFirstChild("specs")
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("ModuleScript") then
				specs[child.Name] = require(child) :: any
			end
		end
	end
	local result = runner.run(specs, deps)
	return result.passed, result.failed, result.failures
end

local commands: { [string]: (Player, { string }) -> () } = {}

commands.give = function(player, args)
	local id, n = args[1], tonumber(args[2]) or 1
	if not Items.exists(id) then
		reply(player, `unknown item '{id}'`)
		return
	end
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session then
		return
	end
	local item = InvOps.newItem(id, n, { a = 999 })
	local left
	if session.mode == "raid" then
		left = InvOps.storeInGear(Sessions.activeGear(player, profile), item)
	else
		left = InvOps.store(profile.stash, Config.STASH_W, Config.STASH_H, item)
	end
	PlayerData.markDirty(player)
	reply(player, if left > 0 then `no room for {left}x {id}` else `gave {n}x {id}`)
end

commands.scrip = function(player, args)
	local profile = PlayerData.get(player)
	local n = tonumber(args[1])
	if profile and n then
		profile.scrip = math.max(0, profile.scrip + math.floor(n))
		PlayerData.markDirty(player)
		reply(player, `scrip now {profile.scrip}`)
	end
end

commands.xp = function(player, args)
	local profile = PlayerData.get(player)
	local n = tonumber(args[1])
	if profile and n then
		profile.xp = math.max(0, profile.xp + math.floor(n))
		PlayerData.markDirty(player)
		reply(player, `xp now {profile.xp}`)
	end
end

commands.time = function(player, args)
	local n = tonumber(args[1])
	if n then
		Raid.setTimeLeft(player, math.max(1, n))
		reply(player, `raid time set to {n}s`)
	end
end

commands.extract = function(player)
	Raid.resolve(player, "extracted", "Dev Extract")
end

commands.kill = function(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Health = 0
	end
end

commands.heal = function(player)
	local profile = PlayerData.get(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if profile and humanoid then
		humanoid.Health = humanoid.MaxHealth
		profile.hunger, profile.hydration = 100, 100
		Survival.resetStatus(player)
		Survival.publish(player)
	end
end

commands.npc = function(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		NPC.spawnAt(root.Position + root.CFrame.LookVector * 25)
		reply(player, "spawned a Stray scavenger 25 studs ahead")
	end
end

commands.restock = function(player)
	Loot.restockAll()
	reply(player, "restocked all unopened containers")
end

commands.reset = function(player)
	PlayerData.reset(player)
	Sessions.respawn(player)
	reply(player, "profile reset to starter kit")
end

commands.stray = function(player)
	local profile = PlayerData.get(player)
	if profile then
		profile.strayReadyAt = 0
		PlayerData.markDirty(player)
		reply(player, "stray cooldown cleared")
	end
end

commands.tp = function(player, args)
	local character = player.Character
	if not character then
		return
	end
	if args[1] == "map" then
		character:PivotTo(World.map().spawns[1])
	else
		character:PivotTo(World.hideout().spawn)
	end
end

commands.tests = function(player)
	local passed, failed, failures = DevTools.runTests()
	for _, f in failures do
		warn("[Tests] " .. f)
	end
	reply(player, `tests: {passed} passed, {failed} failed (details in Output)`)
end

function DevTools.init()
	Net.on("DevCommand", function(player, cmd, arg)
		local session = Sessions.get(player)
		if not session or not session.isDev then
			return
		end
		if not Guard.str(cmd, 24) then
			return
		end
		local args = {}
		if typeof(arg) == "string" and #arg <= 120 then
			for word in (arg :: string):gmatch("%S+") do
				table.insert(args, word)
			end
		end
		local fn = commands[(cmd :: string):lower()]
		if fn then
			fn(player, args)
		else
			reply(player, `unknown command '{cmd}'`)
		end
	end)
end

return DevTools
