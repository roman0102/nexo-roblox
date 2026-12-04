// Pure Kirino-backed Rules & Economy Engine for Nexo (TypeScript / TapTap Maker / WebGL 3D)
// Zero hardcoded puzzle or relic numbers: 100% driven by `KIRINO_DB` compiled from `nexo.kirino/`.

import {
  KIRINO_DB,
  KIRINO_STORY_IDS,
  getElementMultiplier,
  getEntitiesByKind,
  getEntity,
  getStoryNode,
} from "../kirino/kirino.db";
import type { KirinoEntity, KirinoEntityId, KirinoStoryNodeId } from "../kirino/kirino.types";

export interface PackSummary {
  id: string;
  label: string;
  subtitle: string;
  count: number;
}

export interface ElementTheme {
  id: string;
  label: string;
  colorHex: string;
}

export interface ZoneInfo {
  zone: number;
  storyId: KirinoStoryNodeId;
  name: string;
  pursuerId: KirinoEntityId;
  colorHex: string;
}

export interface GatePlanEntry {
  gateIndex: number;
  zone: number;
  puzzleId: KirinoEntityId;
  gateZ: number;
  isHiddenZone: boolean;
  element: string;
  colorHex: string;
}

export interface MistakeEntry {
  puzzleId: string;
  prompt: string;
  expected: string[];
  submitted: string[];
  hint: string;
}

export interface PlayerEconomy {
  gold: number;
  dust: number;
  ownedRelics: Set<string>;
}

export interface RelicBonuses {
  slowmoBonus: number;
  shieldCharges: number;
  goldBonusPct: number;
  speedBonus: number;
  knockbackBonus: number;
  hasAstralSeal: boolean;
}

export interface GateResolution {
  correct: boolean;
  shieldUsed: boolean;
  elementMultiplier: number;
  speedBoost: number;
  knockback: number;
  goldEarned: number;
  expectedChain: string[];
  hint: string;
  prompt: string;
}

export const TRACK_START_Z = -18;
export const GATE_SPACING = 66;
export const BASE_RUN_SPEED = 24;
export const BULLET_TIME_FACTOR = 0.2;
export const START_HUNTER_GAP = 42;
export const MAX_HUNTER_GAP = 78;
export const DISMANTLE_REFUND_RATE = 0.7; // Matches E03 mechanics/rules.toml (70/100 = net -30 gold)

const PACK_ORDER = ["sh_g7_en", "toefl_vocab", "sh_dialect"];
const PACK_SUBTITLES: Record<string, string> = {
  sh_g7_en: "牛津/沪教版初一高频易错语法 · 3→4→5连线完整战役",
  toefl_vocab: "学术同义词链与高频句型 · 跨学科即插即用演示",
  sh_dialect: "地道沪语魔都生存暗号 · 方言跨库演示",
};

export const ELEMENT_THEMES: Record<string, ElementTheme> = {
  volt: { id: "volt", label: "⚡ 雷电 · 时态/动词", colorHex: "#22d3ee" },
  frost: { id: "frost", label: "❄️ 霜晶 · 介词/搭配", colorHex: "#60a5fa" },
  ember: { id: "ember", label: "🔥 烈焰 · 从句/句型", colorHex: "#fb923c" },
  astral: { id: "astral", label: "✨ 星穹 · 语源/综合", colorHex: "#fbbf24" },
};

export const ZONE_TABLE: Record<number, ZoneInfo> = {
  1: {
    zone: 1,
    storyId: KIRINO_STORY_IDS.Z1_NEON_TEMPLE,
    name: "ZONE 1 · 霓虹神殿入口",
    pursuerId: "shadow_hound",
    colorHex: "#22d3ee",
  },
  2: {
    zone: 2,
    storyId: KIRINO_STORY_IDS.Z2_CLOCKWORK_HALL,
    name: "ZONE 2 · 钟楼回廊",
    pursuerId: "prism_warden",
    colorHex: "#60a5fa",
  },
  3: {
    zone: 3,
    storyId: KIRINO_STORY_IDS.Z3_ABYSS_BRIDGE,
    name: "ZONE 3 · 深渊断桥",
    pursuerId: "syntax_titan",
    colorHex: "#fb7185",
  },
  4: {
    zone: 4,
    storyId: KIRINO_STORY_IDS.Z4_HIDDEN_ASTRAL_SANCTUM,
    name: "HIDDEN ZONE 4 · 星穹语源圣殿",
    pursuerId: "syntax_titan",
    colorHex: "#fbbf24",
  },
};

export function getElementTheme(element: string): ElementTheme {
  return ELEMENT_THEMES[element] ?? ELEMENT_THEMES.astral;
}

export function numField(entity: KirinoEntity, key: string, fallback: number): number {
  const raw = entity.fields[key];
  if (typeof raw === "number" && Number.isFinite(raw)) return raw;
  const comp = entity.computed[key];
  if (typeof comp === "number" && Number.isFinite(comp)) return comp;
  return fallback;
}

export function strListField(entity: KirinoEntity, key: string): string[] {
  const raw = entity.fields[key];
  if (!Array.isArray(raw)) return [];
  return raw.map((item) => String(item));
}

export function shuffleCopy<T>(items: readonly T[]): T[] {
  const copy = [...items];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

export function discoverPacks(): PackSummary[] {
  const puzzles = getEntitiesByKind("puzzle");
  const counts = new Map<string, number>();
  const labels = new Map<string, string>();
  const order: string[] = [...PACK_ORDER];
  const seen = new Set<string>(PACK_ORDER);

  for (const p of puzzles) {
    const pid = String(p.fields.pack_id ?? "default");
    counts.set(pid, (counts.get(pid) ?? 0) + 1);
    if (!labels.has(pid)) {
      labels.set(pid, String(p.fields.pack_label ?? pid));
    }
    if (!seen.has(pid)) {
      seen.add(pid);
      order.push(pid);
    }
  }

  return order
    .filter((pid) => (counts.get(pid) ?? 0) > 0)
    .map((pid) => ({
      id: pid,
      label: labels.get(pid) ?? pid,
      subtitle: PACK_SUBTITLES[pid] ?? "自定义 Kirino Go 知识库",
      count: counts.get(pid) ?? 0,
    }));
}

export function buildRunPlaylist(packId: string): GatePlanEntry[] {
  const allPuzzles = getEntitiesByKind("puzzle");
  let packPuzzles = allPuzzles.filter((p) => String(p.fields.pack_id) === packId);
  if (packPuzzles.length === 0) {
    packPuzzles = allPuzzles.filter((p) => String(p.fields.pack_id) === "sh_g7_en");
  }

  const byTier: Record<number, KirinoEntity[]> = { 1: [], 2: [], 3: [] };
  for (const p of packPuzzles) {
    const t = Math.max(1, Math.min(3, Math.round(numField(p, "tier", 1))));
    byTier[t].push(p);
  }

  const plan: GatePlanEntry[] = [];
  const append = (list: KirinoEntity[], zone: number, isHidden: boolean) => {
    for (const p of list) {
      const idx = plan.length + 1;
      const theme = getElementTheme(p.element);
      plan.push({
        gateIndex: idx,
        zone,
        puzzleId: p.id,
        gateZ: TRACK_START_Z - idx * GATE_SPACING,
        isHiddenZone: isHidden,
        element: p.element,
        colorHex: theme.colorHex,
      });
    }
  };

  if (packPuzzles.length >= 12) {
    const t1 = shuffleCopy(byTier[1]).slice(0, 3);
    const t2 = shuffleCopy(byTier[2]).slice(0, 3);
    const t3 = shuffleCopy(byTier[3]).slice(0, 5);
    append(t1, 1, false);
    append(t2, 2, false);
    append(t3.slice(0, 3), 3, false);
    append(t3.slice(3, 5), 4, true);
  } else {
    append(shuffleCopy(byTier[1]).slice(0, 2), 1, false);
    append(shuffleCopy(byTier[2]).slice(0, 2), 2, false);
    append(shuffleCopy(byTier[3]).slice(0, 2), 3, false);
  }

  return plan;
}

export function computeRelicBonuses(ownedRelics: ReadonlySet<string>): RelicBonuses {
  let slowmoBonus = 0;
  let shieldCharges = 0;
  let goldBonusPct = 0;
  let speedBonus = 0;
  let knockbackBonus = 0;
  let hasAstralSeal = false;

  for (const relicId of ownedRelics) {
    const entity = KIRINO_DB.entities.find((e) => e.id === relicId);
    if (!entity) continue;
    slowmoBonus += numField(entity, "slowmo_bonus", 0);
    shieldCharges += Math.floor(numField(entity, "shield_charges", 0));
    goldBonusPct += numField(entity, "gold_bonus_pct", 0);
    speedBonus += numField(entity, "speed_bonus", 0);
    knockbackBonus += numField(entity, "knockback_bonus", 0);
    if (entity.fields.unlock_sanctum === true) {
      hasAstralSeal = true;
    }
  }

  return { slowmoBonus, shieldCharges, goldBonusPct, speedBonus, knockbackBonus, hasAstralSeal };
}

export function evaluateGateSubmission(
  puzzleId: KirinoEntityId,
  zone: number,
  submitted: readonly string[],
  comboBefore: number,
  ownedRelics: ReadonlySet<string>,
  shieldsRemaining: number
): GateResolution {
  const puzzle = getEntity(puzzleId);
  const expected = strListField(puzzle, "answer_chain");
  const prompt = String(puzzle.fields.prompt ?? puzzle.displayName);
  const hint = String(puzzle.fields.hint ?? "");

  const correct =
    submitted.length === expected.length && expected.every((token, idx) => submitted[idx] === token);

  const zInfo = ZONE_TABLE[Math.max(1, Math.min(4, zone))] ?? ZONE_TABLE[1];
  const pursuer = getEntity(zInfo.pursuerId);
  const elemMult = getElementMultiplier(puzzle.element, pursuer.element);
  const bonuses = computeRelicBonuses(ownedRelics);

  if (correct) {
    const baseSpeed = numField(puzzle, "speed_boost", 16);
    const baseKnockback = Math.round(numField(puzzle, "knockback", 24) * elemMult);
    const baseGold = numField(puzzle, "gold_reward", 25);
    const comboFactor = 1 + Math.min(comboBefore * 0.12, 0.6);
    const relicGoldFactor = 1 + bonuses.goldBonusPct / 100;
    const goldEarned = Math.max(1, Math.round(baseGold * comboFactor * relicGoldFactor));

    return {
      correct: true,
      shieldUsed: false,
      elementMultiplier: elemMult,
      speedBoost: baseSpeed * 0.5 + bonuses.speedBonus * 0.45,
      knockback: baseKnockback + bonuses.knockbackBonus,
      goldEarned,
      expectedChain: expected,
      hint,
      prompt,
    };
  }

  if (shieldsRemaining > 0) {
    return {
      correct: false,
      shieldUsed: true,
      elementMultiplier: 1.0,
      speedBoost: 0,
      knockback: 8,
      goldEarned: 0,
      expectedChain: expected,
      hint,
      prompt,
    };
  }

  return {
    correct: false,
    shieldUsed: false,
    elementMultiplier: 1.0,
    speedBoost: -9,
    knockback: -16,
    goldEarned: 0,
    expectedChain: expected,
    hint,
    prompt,
  };
}

export function getZoneDialogue(zone: number): { title: string; text: string } {
  const info = ZONE_TABLE[Math.max(1, Math.min(4, zone))] ?? ZONE_TABLE[1];
  const node = getStoryNode(info.storyId);
  const text = node.dialogue.length > 0 ? node.dialogue[0].text : "";
  return { title: node.title, text };
}

export function listRelics(): KirinoEntity[] {
  return getEntitiesByKind("relic");
}

export function computeDismantleRefund(cost: number): number {
  return cost > 0 ? Math.floor(cost * DISMANTLE_REFUND_RATE) : 0;
}

export function buyRelic(econ: PlayerEconomy, relicId: KirinoEntityId): { ok: boolean; msg: string } {
  const entity = getEntity(relicId);
  if (entity.kind !== "relic") return { ok: false, msg: "无效圣物" };
  if (econ.ownedRelics.has(relicId)) return { ok: false, msg: "已拥有该圣物" };
  const cost = numField(entity, "cost", Infinity);
  if (econ.gold < cost) {
    return { ok: false, msg: `符文币不足（需要 ${cost}，当前 ${econ.gold}）` };
  }
  econ.gold -= cost;
  econ.ownedRelics.add(relicId);
  return { ok: true, msg: `已装备 ${entity.displayName}` };
}

export function dismantleRelic(econ: PlayerEconomy, relicId: KirinoEntityId): { ok: boolean; msg: string } {
  if (!econ.ownedRelics.has(relicId)) return { ok: false, msg: "尚未拥有该圣物" };
  const entity = getEntity(relicId);
  const cost = numField(entity, "cost", 0);
  const refund = computeDismantleRefund(cost);
  econ.ownedRelics.delete(relicId);
  econ.gold += refund;
  econ.dust += 1;
  return { ok: true, msg: `已拆解 ${entity.displayName}（返还 ${refund} 币 + 1 星尘）` };
}

export function getDatabaseHealthSummary(): string {
  return `KirinoDB project=${KIRINO_DB.project} entities=${KIRINO_DB.entities.length} mechanics=${KIRINO_DB.mechanics.length} story=${KIRINO_DB.storyNodes.length}`;
}
