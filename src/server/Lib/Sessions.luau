--!strict
-- Per-player runtime state that is NOT persisted: raid status, open
-- containers, cooldowns, vitals. Every system reads/writes it through here so
-- there's exactly one source of truth and no require cycles between systems.

local Players = game:GetService("Players")

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

export type ExtractZone = {
	name: string,
	cframe: CFrame,
	size: Vector3,
}

export type Session = {
	mode: "hideout" | "raid",
	kind: ("main" | "stray")?,
	strayGear: Types.Gear?,
	raidStartedAt: number,
	raidEndsAt: number,
	extracts: { ExtractZone },
	extractZone: string?,
	extractProgress: number,
	kills: number,
	openContainer: string?,
	-- vitals
	hp: number,
	bleeding: boolean,
	fracture: boolean,
	-- combat
	lastShot: number,
	reloadingUntil: number,
	usingUntil: number,
	lastHitBy: { name: string, player: Player?, time: number }?,
	-- misc
	isDev: boolean,
	resolving: boolean, -- true while death/extract is being processed
}

local Sessions = {}

local sessions: { [Player]: Session } = {}

function Sessions.create(player: Player): Session
	local s: Session = {
		mode = "hideout",
		kind = nil,
		strayGear = nil,
		raidStartedAt = 0,
		raidEndsAt = 0,
		extracts = {},
		extractZone = nil,
		extractProgress = 0,
		kills = 0,
		openContainer = nil,
		hp = 100,
		bleeding = false,
		fracture = false,
		lastShot = 0,
		reloadingUntil = 0,
		usingUntil = 0,
		lastHitBy = nil,
		isDev = false,
		resolving = false,
	}
	sessions[player] = s
	return s
end

function Sessions.get(player: Player): Session?
	return sessions[player]
end

function Sessions.all(): { [Player]: Session }
	return sessions
end

function Sessions.inRaid(player: Player): boolean
	local s = sessions[player]
	return s ~= nil and s.mode == "raid"
end

-- The gear the player is currently carrying: their Stray kit during a Stray
-- run, otherwise their main character's gear.
function Sessions.activeGear(player: Player, profile: Types.Profile): Types.Gear
	local s = sessions[player]
	if s and s.mode == "raid" and s.kind == "stray" and s.strayGear then
		return s.strayGear
	end
	return profile.gear
end

-- (Re)spawn a player's character. Centralised so the eventual switch to
-- Player:LoadCharacterAsync (newer API) is a one-line change.
function Sessions.respawn(player: Player)
	if player.Parent then
		player:LoadCharacter()
	end
end

Players.PlayerRemoving:Connect(function(player)
	-- Deferred so PlayerRemoving handlers in systems can still read the session.
	task.defer(function()
		sessions[player] = nil
	end)
end)

return Sessions
