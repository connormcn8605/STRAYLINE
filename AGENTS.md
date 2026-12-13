# Agent instructions (Codex, Claude, and any other coding agent)

STRAYLINE is a Roblox game built with Rojo and strict Luau. Two AI agents (Claude and ChatGPT Codex) develop it in parallel for the repo owner.

**Before you change code, read [DEVELOPMENT.md](DEVELOPMENT.md).** It has the rules, the task board (claim a task by setting *Owner*), known bugs, and the progress log. Update it in the same PR as your change.

Essentials:

- Branch from `dev/vertical-slice`. Name branches `codex/<topic>` or `claude/<topic>`. Open PRs back into `dev/vertical-slice`.
- The server is authoritative: validate every remote argument, and declare remotes only in `src/shared/Net.luau`.
- New server logic goes in a module under `src/server/Systems/`; new client logic in `src/client/Controllers/` (with `priority`, `init`, `start`). Don't add Scripts or LocalScripts.
- Persist only through `PlayerData` (mutate the profile, then `markDirty`). Schema changes need a migration.
- Keep pure modules (`Grid`, `LootRoll`, `Progression`, `Format`, `Items`, `Species`, `TraderCatalog`, `LootTables`) free of Roblox globals.
- Before pushing: `stylua src tests scripts`, `selene src tests`, `luau scripts/run-tests.luau`, `rojo build -o build/STRAYLINE.rbxlx`.
- Add or extend specs in `tests/specs/` for any pure logic you add, and register them in `scripts/run-tests.luau`.
