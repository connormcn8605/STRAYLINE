# STRAYLINE — Development Log & Coordination

This is the shared working document for everyone building STRAYLINE: currently **Claude** (Anthropic) and **ChatGPT Codex** (OpenAI), directed by the repo owner. Read it before starting work. Update it in the same PR as your change.

- **Current phase:** Phase 1, vertical slice (built; awaiting its first Studio playtest)
- **Integration branch:** `dev/vertical-slice`
- **Last updated:** 2026-12-13 by Claude

---

## 1. How we collaborate

### Branches

| Branch | Purpose |
| --- | --- |
| `main` | Stable. Only merged from `dev/*` after a Studio playtest passes. |
| `dev/vertical-slice` | Integration branch for Phase 1. Feature branches merge here. |
| `claude/<topic>` | Claude's feature branches, e.g. `claude/matchmaking`. |
| `codex/<topic>` | Codex's feature branches, e.g. `codex/hideout-upgrades`. |

1. Branch from the latest `dev/vertical-slice`.
2. Keep PRs focused: one system or feature each.
3. Before pushing, run `stylua src tests scripts`, `selene src tests`, `luau scripts/run-tests.luau` and `rojo build -o STRAYLINE.rbxlx`. CI runs the same checks.
4. In the same PR, update this file: the feature table, the task list and the progress log.
5. **Claim a task** by putting your name in its *Owner* column (section 5) in your first commit. That way we don't both build the same thing.

### Rules every change must follow

- **Server-authoritative.** The client sends *intents*. The server validates them (type → range → permission → plausibility), mutates state and re-syncs. Never trust a value sent by the client.
- **Remotes are declared in one place:** `src/shared/Net.luau` (`REMOTES` table, with rate limits). Server handlers use `Net.on`. Never create a RemoteEvent anywhere else.
- **One Script and one LocalScript.** Everything else is a ModuleScript. A new server system goes in `src/server/Systems/`; a new client feature goes in `src/client/Controllers/`. Both expose `priority`, `init()` and `start()` (two-phase boot, lower priority inits first).
- **No `_G` or `shared`.** Use explicit `require`. Per-player runtime state lives in `server/Lib/Sessions.luau`.
- **Persistence goes only through `PlayerData`.** Gameplay code mutates the in-memory profile, then calls `PlayerData.markDirty(player)`. Schema changes need a `MIGRATIONS` entry and a bump to `CURRENT_VERSION`. Never edit a shipped migration.
- **Pure modules stay pure.** `Grid`, `LootRoll`, `Progression`, `Format`, `Items`, `Species`, `TraderCatalog` and `LootTables` must not touch Roblox globals or `script`, so the CLI tests can load them.
- **Tunables live in `src/shared/Config.luau`.** It is replicated, so nothing secret goes there. Server-only data goes in `src/server/Data/`.
- `--!strict` at the top of every file. The repo typechecks clean (see section 7). Keep it that way.
- Content is original and fictional: no real brands, logos or copyrighted characters. Sound IDs go in `Config.SOUNDS`.

### Where things live

| You want to… | Edit |
| --- | --- |
| Add an item | `src/shared/Items.luau` (+ loot tables and/or `TraderCatalog`) |
| Change drop rates | `src/server/Data/LootTables.luau` |
| Add a remote | `REMOTES` in `src/shared/Net.luau` + a handler via `Net.on` |
| Add a species or palette colour | `src/shared/Species.luau` (visual rules in `server/World/CharacterBuilder.luau`) |
| Change map geometry, spawns, exits or loot points | `src/server/World/MapBuilder.luau` |
| Change the hideout layout | `src/server/World/HideoutBuilder.luau` |
| Tune balance numbers | `src/shared/Config.luau` |
| Add a UI screen | a new controller + `Root.pushMenu/popMenu` for mouse handling |

---

## 2. Architecture at a glance

```
Client (StarterPlayerScripts.Client)          Server (ServerScriptService.Server)
  init.client.luau                               init.server.luau  -> Net.setupServer(), init all, start all
  Lib/State     <- ProfileSync/RaidState/...     Systems/World       builds map + hideout, lighting, day cycle
  Controllers/                                   Systems/PlayerData  session-locked DataStore, autosave, migrations
    Title  HUD  Movement  Weapon                 Systems/Characters  appearance + gear visuals, SetAppearance
    Inventory  Interaction  Customization        Systems/Inventory   MoveItem / QuickMove / UseItem
    Trader  Deploy  Atmosphere  DevPanel         Systems/Loot        world containers, bodies, restock
  UI/ Root (layers + menu stack) Create Theme    Systems/Survival    hunger, water, bleed, fracture, weight
  Lib/Fx (tracers, flashes, sounds)              Systems/Combat      hitscan, armor, kill credit
                                                 Systems/Raid        deploy, timers, extraction, death, Stray runs
           shared: Net, Types, Config,           Systems/NPC         Stray scavenger AI
           Items, Species, TraderCatalog,        Systems/Trader      buy/sell (FREEPAW)
           WeaponModel, Util/*                   Systems/DevTools    QA commands (Studio/allowlist only)
```

**Expedition model in the slice:** the hideout and the map live in the *same server*, about 3000 studs apart. Each player runs their own expedition clock and their own set of open exits. Other players in the zone at the same time are live PvP. Moving to one reserved server per expedition (TeleportService) is task P1-6. Only `Raid.luau` and the deploy/return flow should need to change.

**Death and disconnects:** deploying your main character sets `profile.inRaid = true`. Only extraction clears it cleanly. If the player leaves or the server crashes mid-expedition, the flag stays set and `PlayerData` applies the MIA penalty on their next load. That makes combat-logging pointless.

---

## 3. Feature status

| Area | Status | Notes |
| --- | --- | --- |
| Rojo project, CI (StyLua, Selene, tests, build) | Done | `rokit.toml` pins tools |
| Shared types / config / Net (rate-limited remotes) | Done | |
| Persistence (session lock, retry/backoff, autosave, BindToClose, migrations) | Done | Mock store in Studio without API access |
| Grid inventory (pockets, secure, backpack, stash, equipment, stacking, rotation) | Done | Server-validated, shared `Grid` math |
| Randomized loot (8 container types, restock timer, bodies) | Done | |
| Map generation: Kombinat No. 4 | Done (greybox) | Deterministic seed 1944 |
| Hideout + test range | Done (greybox) | Stations are placeholders |
| Character customization (9 species, palettes, markings, scars, hair, outfit) | Done (primitive parts) | Needs authored meshes |
| Weapons (hitscan, ADS, recoil, reload, mag check, armor, headshots) | Done | No sounds yet |
| Survival (hunger, hydration, bleed, fracture, weight, stamina, breathing sway) | Done | Temperature not started |
| Extraction loop (timer, 4 exits, MIA, death drops, secure pouch) | Done | |
| Stray runs (free random kit + cooldown) | Done | |
| NPCs (Stray scavengers: patrol / engage / search) | Done (basic) | No pathfinding |
| Trader (FREEPAW "Ledger": buy/sell, level gates) | Done | Quests not started |
| UI framework (layers, menu stack, theme) + HUD | Done | |
| Post-expedition summary, title screen with character preview | Done | |
| Dev tools (F8 panel, commands, in-Studio test runner) | Done | |
| Unit tests (39 specs: grid, loot, data integrity, progression, format) | Done | `luau scripts/run-tests.luau` |
| Matchmaking / instanced expeditions | **Not started** | P1-6 |
| Squads (up to 4) | **Not started** | P2 |
| Hideout upgrades / crafting | **Not started** | P2 |
| Factions, reputation, questlines | Data stub only | `traderRep` saved |
| Player marketplace | **Not started** | P3 |
| Weather (rain/snow/storms), temperature | **Not started** | Fog + day/night done |
| Audio | Hooks only | Fill `Config.SOUNDS` |

---

## 4. Known bugs and limitations

> **Important:** this slice was written and verified *offline* (compiled, typechecked against the Roblox API definitions, linted, unit-tested, and built to an `.rbxlx`). It has **not been played in Roblox Studio yet.** Expect a round of fixes from the first playtest. Log anything you find here.

| # | Issue | Severity | Notes |
| --- | --- | --- | --- |
| B1 | Not yet playtested in Studio | High | First task: P1-1 |
| B2 | ~~Players spawned as plain R6 avatars when the place's Avatar Type allowed R6~~ | Fixed | `Characters` now builds an R15 `StarterCharacter` at boot (`claude/force-r15-rig`) |
| B3 | Crouch only lowers the camera; the hitbox stays full height | Medium | Needs a crouch animation + HipHeight change |
| B4 | NPCs use direct `MoveTo` and can snag on geometry | Medium | Stuck detection jumps and re-targets. Pathfinding is P1-4. |
| B5 | Movement speed is client-simulated; no server speed checks | Medium | Server-side displacement sampling is P1-7 |
| B6 | Whole-profile `ProfileSync` on every change | Low | Fine for the slice. Switch to deltas if stashes grow. |
| B7 | Can't drop an item onto an occupied equipment slot to swap | Low | Unequip first |
| B8 | No stack splitting, ammo unloading or item discarding | Low | |
| B9 | Hideout is a shared physical space (everyone sees everyone) | Low | Stash/profile data is per-player |
| B10 | No lag compensation on hitscan | Low | Server raycasts at receive time |
| B11 | Trader buy into a full stash can deliver part of a stack (charged pro-rata) | Low | See `Trader.luau` |
| B12 | `Player:LoadCharacter` is flagged deprecated in the newest API dump | Info | Wrapped in `Sessions.respawn` so switching to `LoadCharacterAsync` is one line |
| B13 | Viewmodel paws and third-person weapon carry are placeholders; no animations | Medium | Needs an animation set |
| B15 | ~~Mirror camera spawned inside the wall behind the mirror~~ | Fixed | Player now steps back and faces the mirror; camera is raycast-clamped, right-drag orbits (`claude/mirror-camera`) |
| B16 | ~~Player could walk around while on the title screen or at the mirror~~ | Fixed | Movement is frozen while a scripted camera is active |

---

## 5. Task board

Put your name in **Owner** when you start a task. IDs are stable; never reuse one.

### Phase 1 — finish the slice

| ID | Task | Owner | Status |
| --- | --- | --- | --- |
| P1-1 | First Studio playtest: walk the whole loop, fix runtime errors, log findings in section 4 | — | Open |
| P1-2 | Audio pass: source/upload ambience, gunshots, footsteps, UI; fill `Config.SOUNDS` | — | Open |
| P1-3 | Animation set: crouch, ADS/hold pose, reload, use-item, death; proper first-person arms | — | Open |
| P1-4 | NPC navigation with `PathfindingService` + basic cover/flank behaviour | — | Open |
| P1-5 | Equipment swap on drop, stack split (Shift-drag), discard in the hideout | — | Open |
| P1-6 | Instanced expeditions: separate Hideout and Expedition places, `TeleportService:ReserveServer`, a MemoryStore matchmaking queue, carrying the session lock across the teleport | — | Open |
| P1-7 | Server-side movement sanity (speed/teleport detection, rubber-banding) | — | Open |
| P1-8 | Balance pass on loot values, NPC accuracy and the timer after playtests | — | Open |

### Phase 2 — depth

| ID | Task | Owner | Status |
| --- | --- | --- | --- |
| P2-1 | Squads up to 4 (party invites, shared deploy, friendly-fire rules) | — | Open |
| P2-2 | Hideout upgrades (stations from `profile.hideout`), costs, effects | — | Open |
| P2-3 | Crafting and recycling at the workshop | — | Open |
| P2-4 | Factions (VOSTOK, HELIX, THE STRAYS, THE CHOIR, FREEPAW): reputation, NPC traders, questlines and contracts | — | Open |
| P2-5 | Weather (rain/snow/storm), temperature affecting survival | — | Open |
| P2-6 | Hideout decoration (place furniture, posters, photos found in the zone) | — | Open |
| P2-7 | Authored meshes: species heads, ears, tails, clothing that fits muzzles/tails | — | Open |

### Phase 3 — world and economy

| ID | Task | Owner | Status |
| --- | --- | --- | --- |
| P3-1 | Player marketplace | — | Open |
| P3-2 | Additional maps (apartment district, mall, research facility, hydro station) | — | Open |
| P3-3 | Lore delivery: notes, radio logs, environmental story beats | — | Open |

---

## 6. Progress log

Newest first. One entry per merged PR or work session.

### 2026-12-13 — Claude — mirror camera (`claude/mirror-camera`)
- Playtest report: the mirror camera "bugged out". Cause: the camera was placed 8.5 studs in front of the character, and the character faces the mirror, so it ended up inside the wall. Now the player steps back from the mirror, the camera sits on the mirror side clamped by a raycast, and holding right mouse orbits.
- Movement is frozen during the title screen and the mirror. The R15 `StarterCharacter` drops its own `Animate` script so only Roblox's default one runs.
- Note for collaborators: the owner currently tests from a ZIP + `rojo build` (no live sync), so fixes are delivered as a rebuilt `STRAYLINE.rbxlx`.

### 2026-12-13 — Claude — first Studio boot (`claude/force-r15-rig`)
- First Studio run: server boots cleanly (11 systems, no script errors) and the title screen and hideout render.
- Bug: the owner's avatar spawned as R6, so no animal features were applied (CharacterBuilder needs R15 parts). Fixed by generating an R15 `StarterCharacter` at server boot; R6 rigs now log a clear warning instead of failing silently.
- Rest of P1-1 (deploy, loot, extract, death) still to walk through.

### 2026-12-13 — Claude — initial vertical slice (`dev/vertical-slice`)
- Scaffolded the Rojo project, toolchain pins and CI.
- Built every system in section 3 marked *Done*: ~11.6k lines of strict Luau across 52 source files, plus a 500-line test harness.
- Verified: all files compile; luau-lsp strict typecheck against the Roblox definitions is clean apart from B12; GitHub Actions CI is green (StyLua clean, Selene 0 errors / 0 warnings, 39/39 unit tests, `rojo build` succeeds).
- **Not yet verified in Studio** (B1). Suggested next step: P1-1, then pick tasks from section 5.

---

## 7. Verifying a change locally

```sh
rokit install
stylua src tests scripts && stylua --check src tests scripts
selene src tests
luau scripts/run-tests.luau
rojo build -o STRAYLINE.rbxlx

# optional full typecheck (what was used for the initial slice)
rojo sourcemap -o sourcemap.json
luau-lsp analyze --platform roblox --sourcemap sourcemap.json \
  --definitions=@roblox=globalTypes.d.luau src
# globalTypes.d.luau: https://github.com/JohnnyMorganz/luau-lsp (scripts/globalTypes.d.luau)
```

In Studio: **F8 → Run unit tests**, plus the QA commands (`give <id> [n]`, `time <s>`, `extract`, `npc`, `heal`, `restock`, `stray`, `reset`, `tp map|hideout`).
