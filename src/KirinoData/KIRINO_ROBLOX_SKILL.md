---
name: kirino-roblox-guard
description: Single-source-of-truth game rules & E01-E05 compiler guard for Roblox (Luau / Rojo + Built-in Roblox Studio MCP) powered by Kirino Go.
---

# Kirino Go × Roblox (`Luau` / `Rojo` + Studio MCP) Rule-Guard Skill

All verified stats, turrets/units/items, elemental counter multipliers, anti-dupe economy mechanics, and story/progression gates for **`nexo`** are compiled by **Kirino Go** into `ReplicatedStorage/KirinoData`:
- `KirinoTypes.luau` (`--!strict` literal union IDs & exported record types)
- `KirinoDB.luau` (pure-Luau `table.freeze()` immutable O(1) runtime database — 36 entities, 4 mechanics, 4 story/progression nodes, 4 element relations)
- `KirinoServerGuard.luau` (ServerScriptService anti-cheat & server-authoritative damage/stat validator)

## Mandatory Rules for AI Agents (Claude Code / Codex CLI / Cursor + Roblox Studio MCP)
1. **Server-Authoritative Always (`ServerScriptService`)**: Never calculate damage, currency payouts, gacha rolls, turret refunds, or shop rerolls inside `LocalScript` (`StarterPlayerScripts` / `StarterGui`). Always `require(ReplicatedStorage.KirinoData.KirinoDB)` and `KirinoServerGuard` on the **Server**.
2. **Zero Hardcoded Gameplay Numbers**: Never hardcode HP, DPS, unit costs, drop rates, or element multipliers in Luau scripts. Read every number from `KirinoDB.getEntity(KirinoDB.ENTITY_IDS.<ID>)`.
3. **Never Hand-Edit Generated `.luau` Data**: To rebalance stats or economy loops, mutate `.kirino/` TOML via `kirino_set_entity_field` / `kirino verify --strict` (confirming **E01 budgets + E03 egglog anti-infinite-gold/dupe + E04 reachability = 0 errors**), then re-run `kirino sync-engine --engine roblox`.
4. **Rojo + Studio MCP Split**:
   - Let **Rojo** own `.luau` source scripts on disk (clean Git history + `default.project.json`).
   - Use **Roblox Studio's Built-in MCP Server** for Workspace models, UI polish, live Playtest runs, console log collection, and screenshots.
5. **Run Official E05 Gate Before Publishing to Roblox**:
   ```bash
   kirino audit-engine <project.kirino> --roblox <rojo-project-root> --build-dir <rbxl-output-dir>
   ```
