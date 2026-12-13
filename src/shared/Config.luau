--!strict
-- Tunable gameplay values. Replicated to clients: nothing secret lives here,
-- and the server never trusts a client-reported value derived from this file.
-- Pure data (no Roblox globals) so the CLI test runner can load it.

local Config = {
	VERSION = "0.1.0-slice",

	-- Persistence ---------------------------------------------------------
	DATASTORE_NAME = "STRAYLINE_Profiles_v1",
	AUTOSAVE_INTERVAL = 60, -- seconds
	LOCK_STALE_AFTER = 180, -- seconds; a lock older than this is considered abandoned
	LOAD_RETRIES = 5,

	-- Expedition ----------------------------------------------------------
	RAID_DURATION = 25 * 60, -- seconds (spec: 20-35 minutes)
	EXTRACT_TIME = 8, -- seconds standing in a zone
	STRAY_COOLDOWN = 15 * 60, -- seconds between free Stray runs
	RESPAWN_DELAY = 6,

	-- Inventory -----------------------------------------------------------
	STASH_W = 10,
	STASH_H = 30,
	POCKETS_W = 4,
	POCKETS_H = 1,
	SECURE_W = 2,
	SECURE_H = 2,
	INTERACT_RANGE = 12, -- studs, for loot containers / traders
	LOOT_RESPAWN = 8 * 60, -- seconds before a searched container restocks

	-- Survival ------------------------------------------------------------
	MAX_HEALTH = 100,
	HUNGER_DRAIN = 100 / (40 * 60), -- per second in raid (empty after ~40 min)
	HYDRATION_DRAIN = 100 / (30 * 60),
	STARVING_DAMAGE = 0.5, -- hp/s at 0 hunger or hydration
	BLEED_DAMAGE = 0.8, -- hp/s
	HIDEOUT_REGEN = 0.5, -- hp/s and hunger/hydration/s while in the hideout
	CARRY_COMFORT = 28, -- kg before movement penalties start
	CARRY_MAX = 55, -- kg at which you're crawling
	BLEED_CHANCE = 0.3,
	FRACTURE_CHANCE = 0.25, -- on leg hits

	-- Movement (client-simulated; server bounds checks are a TODO) --------
	WALK_SPEED = 12,
	SPRINT_SPEED = 19,
	CROUCH_SPEED = 6,
	ADS_SPEED = 8,
	STAMINA_MAX = 100,
	STAMINA_SPRINT_COST = 16, -- per second
	STAMINA_JUMP_COST = 14,
	STAMINA_REGEN = 11, -- per second
	STAMINA_REGEN_DELAY = 1.2,
	STAMINA_EXHAUSTED_UNTIL = 30, -- after hitting 0, sprint locked until this much regained

	-- Combat ----------------------------------------------------------------
	HEADSHOT_MULT = 2.0,
	LIMB_MULT = 0.65,
	FIRE_RATE_TOLERANCE = 0.85, -- accept shots this fraction faster than RPM (latency jitter)
	MAX_MUZZLE_OFFSET = 8, -- studs between claimed origin and the shooter's head

	-- Progression -------------------------------------------------------------
	XP_EXTRACT = 600,
	XP_PER_NPC_KILL = 150,
	XP_PER_PLAYER_KILL = 400,
	XP_SURVIVAL_PER_MIN = 20,
	XP_LOOT_FRACTION = 0.02, -- xp per scrip of extracted loot value

	-- NPCs ------------------------------------------------------------------
	NPC_COUNT = 9,
	NPC_RESPAWN = 120,
	NPC_SIGHT = 140,
	NPC_FOV_DOT = 0.25, -- cos of half view angle

	-- World -------------------------------------------------------------------
	DAY_CYCLE_MINUTES = 48, -- real minutes per in-game day
	START_CLOCK = 7.2,

	-- Economy -----------------------------------------------------------------
	SELL_MULT = 0.6,
	STARTING_SCRIP = 25000,

	-- Audio: put uploaded/licensed asset ids here ("rbxassetid://123").
	-- Empty strings are skipped, so the game runs silently until audio is added.
	SOUNDS = {
		AmbientWind = "",
		AmbientIndustrial = "",
		AmbientHideout = "",
		MenuMusic = "",
		Gunshot_Pistol = "",
		Gunshot_Rifle = "",
		Gunshot_Shotgun = "",
		Reload = "",
		Impact = "",
		Extract = "",
		Heartbeat = "",
	} :: { [string]: string },
}

return table.freeze(Config)
