#!/usr/bin/env python3
"""
Headless Luau Runtime Verification Suite for Nexo.

Executes the REAL Kirino-generated `KirinoTypes.luau`, `KirinoDB.luau`,
`KirinoServerGuard.luau`, plus `NexoConfig.luau` and `NexoLogic.luau` inside
Roblox's official standalone `luau` VM with zero mocking of game math.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read_src(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def main() -> int:
    luau_bin = shutil.which("luau") or str(Path.home() / ".local" / "bin" / "luau")
    if not Path(luau_bin).is_file():
        print(f"[SKIP] `luau` binary not found at {luau_bin}", file=sys.stderr)
        return 2

    kirino_types_src = read_src("src/KirinoData/KirinoTypes.luau")
    kirino_db_src = read_src("src/KirinoData/KirinoDB.luau")
    kirino_guard_src = read_src("src/KirinoData/KirinoServerGuard.luau")
    nexo_config_src = read_src("src/shared/NexoConfig.luau")
    nexo_logic_src = read_src("src/server/NexoLogic.luau")

    # Wrap each real module source into a closure inside a single executable Luau test bundle
    bundle = f"""--!strict
local mockIsServer = true
local fakeRunService = {{
	IsServer = function(_self: any): boolean
		return mockIsServer
	end,
}}

local game: any = {{
	GetService = function(_self: any, name: string): any
		if name == "RunService" then
			return fakeRunService
		end
		error("Unexpected GetService: " .. tostring(name))
	end,
}}

local function makeKirinoTypes()
{kirino_types_src}
end

local KirinoTypes = makeKirinoTypes()

local function makeKirinoDB()
	local script: any = {{ Parent = {{ KirinoTypes = "KirinoTypes" }} }}
	local function require(mod: any): any
		if mod == "KirinoTypes" then return KirinoTypes end
		error("Unexpected require: " .. tostring(mod))
	end
{kirino_db_src}
end

local KirinoDB = makeKirinoDB()

local function makeKirinoServerGuard()
	local script: any = {{ Parent = {{ KirinoDB = "KirinoDB" }} }}
	local function require(mod: any): any
		if mod == "KirinoDB" then return KirinoDB end
		error("Unexpected require: " .. tostring(mod))
	end
{kirino_guard_src}
end

local KirinoServerGuard = makeKirinoServerGuard()

local function makeNexoConfig()
{nexo_config_src}
end

local NexoConfig = makeNexoConfig()

local function makeNexoLogic()
{nexo_logic_src}
end

local NexoLogic = makeNexoLogic()

-- =========================================================================
-- ASSERTION SUITE
-- =========================================================================
local passed = 0
local function check(cond: boolean, label: string)
	if not cond then
		error("[FAIL] " .. label)
	end
	passed += 1
	print("  [PASS] " .. label)
end

print("Running Nexo Headless Luau Runtime Verification...")

-- 1. Frozen KirinoDB counts & immutability
check(KirinoDB.PROJECT_NAME == "nexo", "KirinoDB project name == nexo")
check(KirinoDB.ENTITY_COUNT == 36, "KirinoDB ENTITY_COUNT == 36")
check(KirinoDB.STORY_COUNT == 4, "KirinoDB STORY_COUNT == 4")
check(KirinoDB.MECHANIC_COUNT == 4, "KirinoDB MECHANIC_COUNT == 4")
check(KirinoDB.ELEMENT_RELATION_COUNT == 4, "KirinoDB ELEMENT_RELATION_COUNT == 4")

local mutOk = pcall(function()
	(KirinoDB.Entities :: any)["shg7_t1_present_3sg"].level = 99
end)
check(not mutOk, "KirinoDB recursively frozen (runtime mutation rejected)")

-- 2. Dynamic multi-pack auto-discovery
local packs = NexoConfig.getAvailablePacks(KirinoDB)
check(#packs == 3, "Auto-discovered 3 knowledge packs from KirinoDB")
check(packs[1].id == "sh_g7_en" and packs[1].count == 18, "Pack 1 = sh_g7_en (18 Shanghai G7 English puzzles)")
check(packs[2].id == "toefl_vocab" and packs[2].count == 4, "Pack 2 = toefl_vocab (4 TOEFL showcase puzzles)")
check(packs[3].id == "sh_dialect" and packs[3].count == 4, "Pack 3 = sh_dialect (4 Shanghainese showcase puzzles)")

-- 3. Every single one of the 26 puzzles has valid nodes >= answer_chain & chain_len parity
local puzzles = KirinoDB.getEntitiesByKind("puzzle")
check(#puzzles == 26, "Exactly 26 puzzle entities loaded")
for _, p in ipairs(puzzles) do
	local nodes: {{ string }} = p.fields.nodes
	local ans: {{ string }} = p.fields.answer_chain
	local chainLen = tonumber(p.fields.chain_len) or 0
	assert(type(nodes) == "table" and type(ans) == "table", "Puzzle missing nodes/answer_chain: " .. p.id)
	assert(#ans == chainLen, "chain_len mismatch on " .. p.id)
	assert(#nodes > #ans, "Expected at least 1 decoy trap node on " .. p.id)
	local nodeSet: {{ [string]: boolean }} = {{}}
	for _, n in ipairs(nodes) do
		nodeSet[n] = true
	end
	for _, token in ipairs(ans) do
		assert(nodeSet[token], "Answer token missing from nodes in " .. p.id .. ": " .. token)
	end
end
check(true, "All 26 puzzles verified: chain_len parity + decoy trap + subset integrity")

-- 4. KirinoServerGuard anti-cheat server enforcement
mockIsServer = false
local clientGuardOk = pcall(function()
	KirinoServerGuard.computeElementDamage("shg7_t1_present_3sg", "frost", "knockback")
end)
check(not clientGuardOk, "KirinoServerGuard blocks client-side invocation")
mockIsServer = true

local voltVsFrost = KirinoServerGuard.computeElementDamage("shg7_t1_present_3sg", "frost", "knockback")
check(voltVsFrost == 36, "ServerGuard E02 multiplier: volt (24) vs frost (1.5x) == 36")

-- 5. Playlist builder across all 3 knowledge packs
local detRng = function(): number return 0.25 end
local shPlan = NexoLogic.buildRunPlaylist(KirinoDB, NexoConfig, "sh_g7_en", detRng)
check(#shPlan == 11, "sh_g7_en playlist builds 11 gates (9 main + 2 Hidden Zone 4)")
check(shPlan[1].zone == 1 and shPlan[4].zone == 2 and shPlan[7].zone == 3 and shPlan[10].isHiddenZone, "sh_g7_en escalates Zone 1 -> 2 -> 3 -> Hidden Zone 4")

local toeflPlan = NexoLogic.buildRunPlaylist(KirinoDB, NexoConfig, "toefl_vocab", detRng)
check(#toeflPlan == 4, "toefl_vocab showcase playlist builds 4 escalating gates")
local shdPlan = NexoLogic.buildRunPlaylist(KirinoDB, NexoConfig, "sh_dialect", detRng)
check(#shdPlan == 4, "sh_dialect showcase playlist builds 4 escalating gates")

-- 6. Gate evaluation (correct overdrive, shield save, unshielded penalty)
local okRes = NexoLogic.evaluateGateSubmission(
	KirinoDB, KirinoServerGuard, NexoConfig,
	"shg7_t1_present_3sg", 1,
	{{ "She", "walks", "to school" }},
	2, {{ combo_magnet = true, thunder_greaves = true }}, 0
)
check(okRes.correct and okRes.elementMultiplier == 1.5, "Correct 3-link chain passes with 1.5x volt->frost counter")
check(okRes.speedBoost == 22, "thunder_greaves adds +6 authoritative speed boost (16 + 6 = 22)")
check(okRes.goldEarned > 25, "combo + combo_magnet increases authoritative gold reward")

local shieldRes = NexoLogic.evaluateGateSubmission(
	KirinoDB, KirinoServerGuard, NexoConfig,
	"shg7_t1_present_3sg", 1,
	{{ "She", "walk", "to school" }},
	2, {{ aegis_glyph = true }}, 1
)
check(not shieldRes.correct and shieldRes.shieldUsed and shieldRes.knockback > 0, "Wrong trap token blocked by aegis_glyph shield")

local missRes = NexoLogic.evaluateGateSubmission(
	KirinoDB, KirinoServerGuard, NexoConfig,
	"shg7_t3_if_clause", 3,
	{{ "If it", "will rain", "tomorrow,", "I will", "stay home" }},
	0, {{}}, 0
)
check(not missRes.correct and not missRes.shieldUsed and missRes.knockback < 0, "Unshielded 5-link trap miss pulls Shadow Titan closer")

-- 7. E03 Relic Workshop anti-dupe buy/dismantle loop proof
local econ: any = {{ gold = 120, dust = 0, ownedRelics = {{}} }}
local buyOk = NexoLogic.buyRelic(KirinoDB, KirinoServerGuard, econ, "aegis_glyph")
check(buyOk and econ.gold == 20 and econ.ownedRelics.aegis_glyph == true, "Buy aegis_glyph deducts exact 100 gold from KirinoDB")
local dupBuyOk = NexoLogic.buyRelic(KirinoDB, KirinoServerGuard, econ, "aegis_glyph")
check(not dupBuyOk, "Duplicate buy rejected")
local disOk = NexoLogic.dismantleRelic(KirinoDB, KirinoServerGuard, NexoConfig, econ, "aegis_glyph")
check(disOk and econ.gold == 90 and econ.dust == 1, "Dismantle refunds strictly 70% (net -30 gold, E03 zero-dupe verified)")
local badRelicOk = NexoLogic.buyRelic(KirinoDB, KirinoServerGuard, econ, "fake_hack_item")
check(not badRelicOk, "Unknown spoofed relic ID rejected by KirinoServerGuard")

print(string.format("ALL %d HEADLESS LUAU RUNTIME TESTS PASSED!", passed))
"""

    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as tf:
        tf.write(bundle)
        tmp_path = Path(tf.name)

    try:
        res = subprocess.run([luau_bin, str(tmp_path)], capture_output=True, text=True, check=False)
        if res.stdout:
            print(res.stdout.strip())
        if res.stderr:
            print(res.stderr.strip(), file=sys.stderr)
        return res.returncode
    finally:
        tmp_path.unlink(missing_ok=True)


if __name__ == "__main__":
    sys.exit(main())
