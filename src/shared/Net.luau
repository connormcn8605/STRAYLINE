--!strict
-- The one place remotes are declared. The server creates them at boot; the
-- client only looks them up. Every server handler goes through a per-player
-- token-bucket rate limiter before the system's own validation runs.
--
-- Adding a remote = one line in REMOTES.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

-- name -> { rate per second, burst } for client->server traffic.
-- Server->client-only remotes use false.
local REMOTES: { [string]: { number } | false } = {
	-- server -> client
	ProfileSync = false, -- ClientView
	ContainerSync = false, -- ContainerView?
	RaidState = false, -- RaidState
	RaidResult = false, -- RaidResult
	ExtractProgress = false, -- (name: string?, progress: number)
	Vitals = false, -- Vitals
	Notify = false, -- (text: string, kind: string?)
	ActionProgress = false, -- (label: string?, duration: number)
	WeaponFx = false, -- (shooter: Player, origin: Vector3, hits: {Vector3}, weaponId: string)
	HitMarker = false, -- (killed: boolean)
	Hurt = false, -- (fromPosition: Vector3?, amount: number)

	-- client -> server
	MoveItem = { 12, 20 }, -- (uid, target, x, y, rotated)
	QuickMove = { 10, 16 }, -- (uid)
	UseItem = { 3, 4 }, -- (uid)
	CloseContainer = { 5, 8 }, -- ()
	Deploy = { 1, 2 }, -- (kind: "main" | "stray")
	Fire = { 20, 25 }, -- (origin: Vector3, direction: Vector3)
	Reload = { 2, 3 }, -- ()
	SetAppearance = { 6, 10 }, -- (appearance table)
	TraderBuy = { 4, 6 }, -- (offerId)
	TraderSell = { 6, 10 }, -- (uid)
	RequestSync = { 1, 3 }, -- ()
	DevCommand = { 6, 10 }, -- (cmd: string, arg: string?)
}

local Net = {}

local folder: Folder? = nil
local cache: { [string]: RemoteEvent } = {}

type Bucket = { tokens: number, last: number }
local buckets: { [Player]: { [string]: Bucket } } = {}

local function allow(player: Player, name: string, rate: number, burst: number): boolean
	local now = os.clock()
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local b = perPlayer[name]
	if not b then
		b = { tokens = burst, last = now }
		perPlayer[name] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.last) * rate)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

-- Server: create every remote. Call once from the server bootstrap.
function Net.setupServer()
	assert(RunService:IsServer(), "Net.setupServer is server-only")
	local f = Instance.new("Folder")
	f.Name = FOLDER_NAME
	for name in REMOTES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = f
		cache[name] = remote
	end
	f.Parent = ReplicatedStorage
	folder = f
	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)
end

local function getRemote(name: string): RemoteEvent
	local cached = cache[name]
	if cached then
		return cached
	end
	assert(REMOTES[name] ~= nil, `unknown remote {name}`)
	if not folder then
		folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	end
	local remote = (folder :: Folder):WaitForChild(name) :: RemoteEvent
	cache[name] = remote
	return remote
end

-- Server: listen to a client->server remote. Arguments arrive as `unknown`
-- and MUST be validated by the handler.
function Net.on(name: string, handler: (Player, ...unknown) -> ())
	local limits = REMOTES[name]
	assert(limits, `{name} is not a client->server remote`)
	local pair = limits :: { number }
	local rate, burst = pair[1], pair[2]
	getRemote(name).OnServerEvent:Connect(function(player: Player, ...: unknown)
		if not allow(player, name, rate, burst) then
			return
		end
		handler(player, ...)
	end)
end

function Net.fire(name: string, player: Player, ...: any)
	getRemote(name):FireClient(player, ...)
end

function Net.fireAll(name: string, ...: any)
	getRemote(name):FireAllClients(...)
end

-- Client --------------------------------------------------------------------

function Net.send(name: string, ...: any)
	getRemote(name):FireServer(...)
end

function Net.listen(name: string, handler: (...any) -> ()): RBXScriptConnection
	return getRemote(name).OnClientEvent:Connect(handler)
end

return Net
