# Kirino Go — Roblox (`--!strict` Luau / Rojo) Export (`nexo`)

- **Entities**: 36 | **Mechanics**: 4 | **Story Nodes**: 4 | **Elements**: 4

## Quick Usage (ServerScriptService / ReplicatedStorage)
```luau
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KirinoData = ReplicatedStorage:WaitForChild("KirinoData")
local KirinoDB = require(KirinoData.KirinoDB)
local KirinoServerGuard = require(KirinoData.KirinoServerGuard)

local unit = KirinoDB.getEntity(KirinoDB.ENTITY_IDS.ARIA_GUIDE)
local dmg = KirinoServerGuard.computeElementDamage(unit.id, "frost")
```

With **Rojo**, `kirino sync-engine --engine roblox` mounts this folder straight into `ReplicatedStorage.KirinoData` inside `default.project.json`.
