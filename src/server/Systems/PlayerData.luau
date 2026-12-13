--!strict
-- Persistent player profiles: session-locked, retried, versioned, autosaved.
-- Gameplay code never touches DataStores; it mutates the in-memory profile
-- returned by PlayerData.get() and calls PlayerData.markDirty() so the client
-- view is re-sent. Persistence happens on autosave / leave / BindToClose.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Progression = require(Shared.Util.Progression)
local Signal = require(Shared.Util.Signal)
local Species = require(Shared.Species)
local Types = require(Shared.Types)

local Server = script.Parent.Parent
local Admins = require(Server.Data.Admins)
local InvOps = require(Server.Lib.InvOps)
local MockDataStore = require(Server.Lib.MockDataStore)
local Sessions = require(Server.Lib.Sessions)

type Profile = Types.Profile

local CURRENT_VERSION = 1

-- Migrations from version N to N+1. Never edit a shipped migration.
local MIGRATIONS: { [number]: (any) -> any } = {}

local PlayerData = {}
PlayerData.priority = 10

-- Fired after a profile is loaded and the session exists.
PlayerData.Loaded = Signal.new() :: Signal.Signal<Player, Profile>

local store: any = nil
local usingMock = false
local profiles: { [Player]: Profile } = {}
local dirty: { [Player]: boolean } = {}
local nextSave: { [Player]: number } = {}
local saving: { [Player]: boolean } = {}

local function key(player: Player): string
	return "u_" .. player.UserId
end

local function withRetry(attempts: number, fn: () -> ()): (boolean, any)
	local delaySeconds = 1
	local lastErr: any = nil
	for attempt = 1, attempts do
		local ok, err = pcall(fn :: any)
		if ok then
			return true, nil
		end
		lastErr = err
		warn(`[PlayerData] attempt {attempt}/{attempts} failed: {err}`)
		if attempt < attempts then
			task.wait(delaySeconds)
			delaySeconds = math.min(delaySeconds * 2, 16)
		end
	end
	return false, lastErr
end

local function starterProfile(): Profile
	local gear = InvOps.emptyGear()
	gear.slots.weapon = InvOps.newItem("pistol_pm9", 1, { a = 8, d = 92 })
	local pw, ph = InvOps.gearGridSize(gear, "pockets")
	local pocketKit: { { id: string, n: number } } = {
		{ id = "ammo_9x18", n = 24 },
		{ id = "med_bandage", n = 1 },
		{ id = "food_crackers", n = 1 },
		{ id = "med_painkillers", n = 1 },
	}
	for _, spec in pocketKit do
		InvOps.store(gear.pockets, pw, ph, InvOps.newItem(spec.id, spec.n))
	end

	local stash = {}
	local starterStash: { { id: string, n: number } } = {
		{ id = "armor_workvest", n = 1 },
		{ id = "bp_duffel", n = 1 },
		{ id = "helmet_steel", n = 1 },
		{ id = "ammo_9x18", n = 50 },
		{ id = "ammo_9x18", n = 50 },
		{ id = "drink_water", n = 1 },
		{ id = "drink_water", n = 1 },
		{ id = "food_stew", n = 1 },
		{ id = "food_sprats", n = 1 },
		{ id = "med_fieldkit", n = 1 },
		{ id = "med_splint", n = 1 },
		{ id = "med_bandage", n = 1 },
		{ id = "med_bandage", n = 1 },
		{ id = "col_photo", n = 1 },
	}
	for _, spec in starterStash do
		InvOps.autoPlace(stash, Config.STASH_W, Config.STASH_H, InvOps.newItem(spec.id, spec.n))
	end

	return {
		version = CURRENT_VERSION,
		scrip = Config.STARTING_SCRIP,
		xp = 0,
		appearance = Species.defaultAppearance("wolf") :: any,
		stash = stash,
		gear = gear,
		stats = {
			raids = 0,
			extracts = 0,
			deaths = 0,
			mia = 0,
			kills = 0,
			npcKills = 0,
			strayRuns = 0,
			bestHaul = 0,
		},
		hunger = 100,
		hydration = 100,
		inRaid = false,
		strayReadyAt = 0,
		traderRep = { freepaw = 0 },
		hideout = {
			generator = 0,
			water = 0,
			medical = 0,
			workshop = 0,
			kitchen = 0,
			comms = 0,
			quarters = 1,
			storage = 1,
			trophies = 0,
			recreation = 0,
		},
		created = os.time(),
	}
end

local function migrate(data: any): any
	while (data.version or 1) < CURRENT_VERSION do
		local step = MIGRATIONS[data.version]
		if not step then
			error(`missing migration from v{data.version}`)
		end
		data = step(data)
		data.version += 1
	end
	return data
end

-- Fill in any fields missing from older/partial saves and strip invalid items.
local function reconcile(profile: any): Profile
	local template = starterProfile() :: any
	for k, v in template do
		if profile[k] == nil then
			profile[k] = v
		end
	end
	for k, v in template.stats do
		if profile.stats[k] == nil then
			profile.stats[k] = v
		end
	end
	profile.appearance = Species.sanitize(profile.appearance) or Species.defaultAppearance("wolf")
	profile.gear.slots = profile.gear.slots or {}
	profile.gear.pockets = profile.gear.pockets or {}
	profile.gear.backpack = profile.gear.backpack or {}
	profile.gear.secure = profile.gear.secure or {}
	profile.stash = InvOps.sanitizeList(profile.stash, Config.STASH_W, Config.STASH_H)
	for _, cid in { "pockets", "backpack", "secure" } do
		local w, h = InvOps.gearGridSize(profile.gear, cid)
		profile.gear[cid] = InvOps.sanitizeList(profile.gear[cid], w, h)
	end
	return profile
end

-- A profile saved mid-raid means the player disconnected or the server died
-- while they were out there. That counts as missing in action.
local function applyDisconnectPenalty(profile: Profile)
	if not profile.inRaid then
		return
	end
	local secure = profile.gear.secure
	profile.gear = InvOps.emptyGear()
	profile.gear.secure = secure
	profile.inRaid = false
	profile.stats.mia += 1
	profile.stats.deaths += 1
end

local function load(player: Player): Profile?
	local loaded: any = nil
	for _ = 1, Config.LOAD_RETRIES do
		local claimed = false
		local ok = withRetry(4, function()
			store:UpdateAsync(key(player), function(old: any): any
				old = old or {}
				local lock = old.lock
				if
					lock
					and lock.job ~= game.JobId
					and os.time() - (lock.t or 0) < Config.LOCK_STALE_AFTER
				then
					claimed = false
					return nil -- another live server owns this profile; abort the write
				end
				claimed = true
				loaded = old.data
				old.lock = { job = game.JobId, t = os.time() }
				return old
			end)
		end)
		if not ok then
			return nil -- the call itself failed: never fall back to a fresh profile
		end
		if claimed then
			local profile: Profile
			if loaded == nil then
				profile = starterProfile()
			else
				profile = reconcile(migrate(loaded))
			end
			applyDisconnectPenalty(profile)
			return profile
		end
		task.wait(3) -- previous server may still be releasing
	end
	return nil
end

local function save(player: Player, release: boolean): boolean
	local profile = profiles[player]
	if not profile or saving[player] then
		return false
	end
	saving[player] = true
	local lostLock = false
	local ok = withRetry(if release then 5 else 3, function()
		store:UpdateAsync(key(player), function(old: any): any
			old = old or {}
			if old.lock and old.lock.job ~= game.JobId then
				lostLock = true
				return nil
			end
			return {
				data = profile,
				lock = if release then nil else { job = game.JobId, t = os.time() },
			}
		end)
	end)
	saving[player] = false
	if lostLock and not release then
		player:Kick("Your profile was opened on another server. Please rejoin.")
	end
	return ok and not lostLock
end

function PlayerData.get(player: Player): Profile?
	return profiles[player]
end

function PlayerData.isUsingMock(): boolean
	return usingMock
end

function PlayerData.markDirty(player: Player)
	dirty[player] = true
end

function PlayerData.level(profile: Profile): number
	return Progression.levelFromXp(profile.xp)
end

function PlayerData.view(player: Player): Types.ClientView?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	return {
		scrip = profile.scrip,
		xp = profile.xp,
		level = Progression.levelFromXp(profile.xp),
		appearance = profile.appearance,
		stash = profile.stash,
		gear = Sessions.activeGear(player, profile),
		stats = profile.stats,
		strayReadyAt = profile.strayReadyAt,
		serverTime = os.time(),
		hideout = profile.hideout,
	}
end

-- Wipe a profile back to the starter state (DevTools only).
function PlayerData.reset(player: Player)
	if profiles[player] then
		profiles[player] = starterProfile()
		dirty[player] = true
	end
end

local function onPlayerAdded(player: Player)
	local session = Sessions.create(player)
	session.isDev = RunService:IsStudio() or table.find(Admins, player.UserId) ~= nil
	player:SetAttribute("IsDev", session.isDev)

	local profile = load(player)
	if not player.Parent then
		-- left while loading: release the lock we may hold
		if profile then
			profiles[player] = profile
			save(player, true)
			profiles[player] = nil
		end
		return
	end
	if not profile then
		player:Kick("Your data couldn't be loaded. Nothing was lost - please rejoin in a moment.")
		return
	end
	profiles[player] = profile
	-- stagger autosaves across the interval
	nextSave[player] = os.clock() + Config.AUTOSAVE_INTERVAL + (player.UserId % Config.AUTOSAVE_INTERVAL)
	dirty[player] = true
	PlayerData.Loaded:Fire(player, profile)
end

local function onPlayerRemoving(player: Player)
	if profiles[player] then
		save(player, true)
	end
	profiles[player] = nil
	dirty[player] = nil
	nextSave[player] = nil
end

function PlayerData.init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		store = result
		if RunService:IsStudio() then
			local probeOk = pcall(function()
				store:GetAsync("__probe")
			end)
			if not probeOk then
				usingMock = true
			end
		end
	else
		usingMock = true
	end
	if usingMock then
		warn(
			"[PlayerData] DataStores unavailable in Studio - using an in-memory store. Progress resets when you stop."
		)
		store = MockDataStore.new()
	end

	Net.on("RequestSync", function(player)
		dirty[player] = true
	end)
end

function PlayerData.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		if usingMock then
			return
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)

	-- Flush dirty client views once per frame.
	RunService.Heartbeat:Connect(function()
		for player in dirty do
			dirty[player] = nil
			local view = PlayerData.view(player)
			if view then
				Net.fire("ProfileSync", player, view)
			end
		end
	end)

	-- Autosave loop.
	while true do
		task.wait(5)
		local now = os.clock()
		for player, due in nextSave do
			if now >= due and profiles[player] then
				nextSave[player] = now + Config.AUTOSAVE_INTERVAL
				task.spawn(save, player, false)
			end
		end
	end
end

return PlayerData
