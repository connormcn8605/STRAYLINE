--!strict
-- World loot containers: crates placed by the map, plus bodies left by dead
-- players/NPCs. Containers are rolled server-side, restock on a timer after
-- being searched, and only stream their contents to players who opened them
-- and are standing next to them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local LootRoll = require(Shared.Util.LootRoll)
local Net = require(Shared.Net)
local Types = require(Shared.Types)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local LootTables = require(Server.Data.LootTables)
local Sessions = require(Server.Lib.Sessions)
local World = require(script.Parent.World)

type ItemInstance = Types.ItemInstance

export type Container = {
	id: string,
	kind: string,
	name: string,
	w: number,
	h: number,
	items: { ItemInstance },
	part: BasePart,
	restockAt: number?,
	searched: boolean,
	openers: { [Player]: boolean },
	isBody: boolean,
}

local Loot = {}
Loot.priority = 30

local containers: { [string]: Container } = {}
local rng = Random.new()
local nextId = 0

local function newId(prefix: string): string
	nextId += 1
	return prefix .. nextId
end

local function rand(): number
	return rng:NextNumber()
end

local function fill(c: Container)
	table.clear(c.items)
	local tbl = LootTables[c.kind]
	if not tbl then
		return
	end
	for _, drop in LootRoll.roll(tbl :: any, rand) do
		if Items.exists(drop.id) then
			local def = Items.get(drop.id)
			local opts: { d: number?, a: number? }? = nil
			if def and def.weapon then
				opts = { d = rng:NextInteger(45, 95), a = rng:NextInteger(0, def.weapon.mag) }
			elseif def and def.protection then
				opts = { d = rng:NextInteger(40, 100) }
			end
			InvOps.store(c.items, c.w, c.h, InvOps.newItem(drop.id, drop.n, opts))
		end
	end
	c.searched = false
	c.restockAt = nil
end

function Loot.view(c: Container): Types.ContainerView
	return { id = c.id, name = c.name, w = c.w, h = c.h, items = c.items }
end

function Loot.get(id: string): Container?
	return containers[id]
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function Loot.inReach(player: Player, c: Container, slack: number?): boolean
	local root = rootOf(player)
	if not root or not c.part.Parent then
		return false
	end
	return (root.Position - c.part.Position).Magnitude <= Config.INTERACT_RANGE * (slack or 1)
end

-- The container this player currently has open, if they're still allowed to use it.
function Loot.openFor(player: Player): Container?
	local session = Sessions.get(player)
	if not session or not session.openContainer then
		return nil
	end
	local c = containers[session.openContainer]
	if not c or not c.openers[player] or not Loot.inReach(player, c, 1.5) then
		return nil
	end
	return c
end

function Loot.sync(c: Container)
	local view = Loot.view(c)
	for player in c.openers do
		Net.fire("ContainerSync", player, view)
	end
end

function Loot.close(player: Player)
	local session = Sessions.get(player)
	if not session then
		return
	end
	local id = session.openContainer
	session.openContainer = nil
	if id and containers[id] then
		containers[id].openers[player] = nil
	end
	Net.fire("ContainerSync", player, nil)
end

function Loot.open(player: Player, id: string)
	local session = Sessions.get(player)
	local c = containers[id]
	if not session or not c or session.resolving then
		return
	end
	if session.mode ~= "raid" and not session.isDev then
		return
	end
	if not Loot.inReach(player, c, 1.2) then
		return
	end
	if session.openContainer and session.openContainer ~= id then
		Loot.close(player)
	end
	session.openContainer = id
	c.openers[player] = true
	if not c.searched then
		c.searched = true
		if not c.isBody then
			c.restockAt = os.clock() + Config.LOOT_RESPAWN
		end
	end
	Net.fire("ContainerSync", player, Loot.view(c))
end

local function makePart(
	kind: string,
	name: string,
	cf: CFrame,
	sizeT: { number },
	color: string,
	searchTime: number,
	id: string
): BasePart
	local size = Vector3.new(sizeT[1], sizeT[2], sizeT[3])
	local part = Instance.new("Part")
	part.Name = kind
	part.Anchored = true
	part.Size = size
	part.CFrame = cf * CFrame.new(0, size.Y / 2, 0)
	part.Color = Color3.fromHex(color)
	part.Material = if kind == "JacketPile" or kind == "Body"
		then Enum.Material.Fabric
		else Enum.Material.Metal
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("ContainerId", id)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Search"
	prompt.ObjectText = name
	prompt.HoldDuration = searchTime
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Action", "Loot")
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		Loot.open(player, id)
	end)
	part.Parent = World.folder("LootContainers")
	return part
end

local function spawnContainer(kind: string, cf: CFrame)
	local tbl = LootTables[kind]
	if not tbl then
		warn(`[Loot] unknown container kind {kind}`)
		return
	end
	local id = newId("c")
	local c: Container = {
		id = id,
		kind = kind,
		name = tbl.name,
		w = tbl.w,
		h = tbl.h,
		items = {},
		part = makePart(kind, tbl.name, cf, tbl.size, tbl.color, tbl.searchTime, id),
		restockAt = nil,
		searched = false,
		openers = {},
		isBody = false,
	}
	containers[id] = c
	fill(c)
end

-- Drop a searchable body at `position` holding `items` (+ optional rolled extras).
function Loot.spawnBody(position: Vector3, name: string, items: { ItemInstance }, extraTable: string?): string
	local id = newId("b")
	local tbl = LootTables.NpcBody
	local c: Container = {
		id = id,
		kind = "Body",
		name = name,
		w = 6,
		h = 8,
		items = {},
		part = makePart(
			"Body",
			name,
			CFrame.new(position) * CFrame.Angles(0, rng:NextNumber() * 6, 0),
			tbl.size,
			tbl.color,
			tbl.searchTime,
			id
		),
		restockAt = nil,
		searched = false,
		openers = {},
		isBody = true,
	}
	for _, it in items do
		InvOps.store(c.items, c.w, c.h, it)
	end
	if extraTable and LootTables[extraTable] then
		for _, drop in LootRoll.roll(LootTables[extraTable] :: any, rand) do
			InvOps.store(c.items, c.w, c.h, InvOps.newItem(drop.id, drop.n))
		end
	end
	containers[id] = c
	-- bodies decay after 10 minutes
	task.delay(600, function()
		for player in c.openers do
			Loot.close(player)
		end
		c.part:Destroy()
		containers[id] = nil
	end)
	return id
end

function Loot.restockAll()
	for _, c in containers do
		if not c.isBody and next(c.openers) == nil then
			fill(c)
		end
	end
end

function Loot.init()
	Net.on("CloseContainer", function(player)
		Loot.close(player)
	end)
end

function Loot.start()
	for _, point in World.map().loot do
		spawnContainer(point.kind, point.cframe)
	end

	while true do
		task.wait(1)
		local now = os.clock()
		-- auto-close containers players walked away from
		for _, c in containers do
			for player in c.openers do
				if not player.Parent or not Loot.inReach(player, c, 1.5) then
					c.openers[player] = nil
					local s = Sessions.get(player)
					if s and s.openContainer == c.id then
						s.openContainer = nil
						Net.fire("ContainerSync", player, nil)
					end
				end
			end
			if c.restockAt and now >= c.restockAt and next(c.openers) == nil then
				fill(c)
			end
		end
	end
end

return Loot
