# STRAYLINE

A first-person tactical extraction shooter for Roblox, set in **Vyransk**, a fictional evacuated industrial zone in Eastern Europe. You play as an anthropomorphic animal survivor: prepare in your underground hideout, deploy into the zone, loot, fight, and get out before the clock runs down. Whatever you carry out is yours. Whatever you die with stays behind.

This repository holds the **vertical slice**: one map, the full loop, and the core systems everything else will build on.

> Collaborators (human or AI): read **[DEVELOPMENT.md](DEVELOPMENT.md)** before changing anything. It tracks status, open tasks, known issues and the branch workflow.

## What's playable

- **Hideout:** an underground shelter with a stash, a mirror for character customization, a FREEPAW trader, placeholder upgrade stations, and a test range with damage-reporting dummies.
- **Expedition:** *Kombinat No. 4*, a ~760×760 stud procedurally-built industrial zone. It has a factory hall, warehouses, a panel apartment block, an admin building, a rail yard, a container yard, a checkpoint and a pine forest.
- **Loop:** deploy → 25-minute timer → search containers → fight Stray scavengers and other players → reach an exit (two are always open, two open by chance) → stand in it for 8 s to extract.
- **Stakes:** death drops everything except the 2×2 secure pouch. Disconnecting mid-expedition counts as missing in action.
- **Stray runs:** a free, randomized kit on a 15-minute cooldown, so you can recover from losses.
- **Systems:** grid inventory (drag, rotate, stack, quick-move), weapons (5 guns, 4 ammo types, armor, headshots), survival (hunger, hydration, bleeding, fractures, carry weight, stamina), 9 playable species, session-locked saves.

## Quick start

1. Install the toolchain with [Rokit](https://github.com/rojo-rbx/rokit):
   ```sh
   rokit install            # rojo, wally, selene, stylua (pinned in rokit.toml)
   ```
2. Serve the project and connect from Studio with the Rojo plugin:
   ```sh
   rojo serve
   ```
   Or build a place file instead: `rojo build -o STRAYLINE.rbxlx`.
3. **In Studio, set Game Settings → Avatar → Avatar Type = R15.** The furry character builder needs R15 rigs.
4. Optional: Game Settings → Security → *Enable Studio Access to API Services*, so saves persist between play sessions. Without it, the game uses an in-memory store and warns about it in Output.
5. Press **Play**. You start on the title screen, then spawn in the hideout.

## Controls

| Key | Action |
| --- | --- |
| WASD / Shift / C / Space | move / sprint / crouch / jump (stamina-limited) |
| LMB / RMB | fire / aim down sights |
| R / T | reload / check magazine |
| Tab | inventory (stash in the hideout, searched container in the zone) |
| E | interact (search, stash, mirror, trader, blast door) |
| O | expedition time left and known exits |
| F8 | dev tools (Studio, or allowlisted UserIds) |

Inventory: drag to move, **R** while dragging rotates, double-click (or Ctrl+click) quick-moves, right-click uses food and meds.

## Project layout

```
src/
  shared/      -> ReplicatedStorage.Shared     types, config, item/species/trader data, Net, pure utils
  server/      -> ServerScriptService.Server   init.server.luau + Systems/ (one module per system)
    Lib/         sessions, inventory ops, mock DataStore
    Data/        loot tables, admin allowlist (server-only)
    World/       map / hideout / character generators
  client/      -> StarterPlayerScripts.Client  init.client.luau + Controllers/ + UI/ kit + Lib/
  character/   -> StarterCharacterScripts      disables default health regen
tests/         -> ServerStorage.Tests          TestRunner + specs (shared by CI and Studio)
scripts/       run-tests.luau (CLI entry for the tests)
```

## Checks

```sh
stylua --check src tests scripts     # formatting
selene src tests                     # lint
luau scripts/run-tests.luau          # unit tests (Luau CLI)
rojo build -o build/STRAYLINE.rbxlx  # project builds
```

CI runs all four on every push and pull request. In Studio, the **Run unit tests** button in the F8 panel runs the same specs.

## Content and assets

All names, factions, brands and places are fictional. The slice uses no external assets. Geometry is generated from primitives, and audio hooks are blank until licensed or uploaded sound IDs are added to `Config.SOUNDS`.
