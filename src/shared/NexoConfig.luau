--!strict
-- NexoConfig.luau — Shared pure constants, element themes, pack discovery & E03 helpers.
-- Works identically on Server, Client, and standalone Linux Luau unit tests.

export type ElementTheme = {
	id: string,
	label: string,
	gateName: string,
	color: { number },
	accent: { number },
}

export type PackSummary = {
	id: string,
	label: string,
	subtitle: string,
	count: number,
}

local NexoConfig = {}

NexoConfig.LANE_POSITIONS = table.freeze({ -9, 0, 9 })
NexoConfig.TRACK_Y = 6
NexoConfig.LOBBY_SPAWN = table.freeze({ 0, 10, 18 })
NexoConfig.TRACK_START_Z = -35
NexoConfig.GATE_SPACING = 165
NexoConfig.BASE_RUN_SPEED = 36
NexoConfig.BULLET_TIME_FACTOR = 0.22
NexoConfig.START_HUNTER_GAP = 42
NexoConfig.MAX_HUNTER_GAP = 78
NexoConfig.DISMANTLE_REFUND_RATE = 0.70 -- Matches E03 mechanics/rules.toml (70/100 = net -30 gold)

NexoConfig.PACK_ORDER = table.freeze({ "sh_g7_en", "toefl_vocab", "sh_dialect" })

NexoConfig.PACK_DESCRIPTIONS = table.freeze({
	sh_g7_en = "上海初一英语高频语法（3/4/5连线完整战役）",
	toefl_vocab = "托福高频词链与学术句（跨库即插即用演示）",
	sh_dialect = "地道上海话生存考（跨学科方言演示）",
})

NexoConfig.ELEMENT_THEMES = table.freeze({
	volt = table.freeze({
		id = "volt",
		label = "⚡ 雷电 · 时态/动词",
		gateName = "雷电符文门",
		color = table.freeze({ 0, 230, 255 }),
		accent = table.freeze({ 135, 248, 255 }),
	}),
	frost = table.freeze({
		id = "frost",
		label = "❄️ 霜晶 · 介词/搭配",
		gateName = "霜晶冰封门",
		color = table.freeze({ 96, 182, 255 }),
		accent = table.freeze({ 190, 232, 255 }),
	}),
	ember = table.freeze({
		id = "ember",
		label = "🔥 烈焰 · 从句/句型",
		gateName = "烈焰封印门",
		color = table.freeze({ 255, 114, 64 }),
		accent = table.freeze({ 255, 202, 128 }),
	}),
	astral = table.freeze({
		id = "astral",
		label = "✨ 星穹 · 语源/综合",
		gateName = "星穹终极门",
		color = table.freeze({ 196, 118, 255 }),
		accent = table.freeze({ 246, 212, 130 }),
	}),
})

NexoConfig.ZONE_THEMES = table.freeze({
	[1] = table.freeze({
		storyId = "z1_neon_temple",
		name = "ZONE 1 · 霓虹神殿入口",
		pursuerId = "shadow_hound",
		railColor = table.freeze({ 0, 224, 255 }),
	}),
	[2] = table.freeze({
		storyId = "z2_clockwork_hall",
		name = "ZONE 2 · 钟楼回廊",
		pursuerId = "prism_warden",
		railColor = table.freeze({ 105, 178, 255 }),
	}),
	[3] = table.freeze({
		storyId = "z3_abyss_bridge",
		name = "ZONE 3 · 深渊断桥",
		pursuerId = "syntax_titan",
		railColor = table.freeze({ 255, 110, 72 }),
	}),
	[4] = table.freeze({
		storyId = "z4_hidden_astral_sanctum",
		name = "HIDDEN ZONE 4 · 星穹语源圣殿",
		pursuerId = "syntax_titan",
		railColor = table.freeze({ 214, 130, 255 }),
	}),
})

function NexoConfig.getElementTheme(element: string): ElementTheme
	local found = (NexoConfig.ELEMENT_THEMES :: any)[element]
	if found then
		return found
	end
	return (NexoConfig.ELEMENT_THEMES :: any).astral
end

--- Dynamically discovers every knowledge pack declared in KirinoDB (zero code changes to add packs).
function NexoConfig.getAvailablePacks(kirinoDB: any): { PackSummary }
	local counts: { [string]: number } = {}
	local labels: { [string]: string } = {}
	local order: { string } = {}
	local seen: { [string]: boolean } = {}

	for _, presetId in ipairs(NexoConfig.PACK_ORDER) do
		seen[presetId] = true
		table.insert(order, presetId)
	end

	local puzzles = kirinoDB.getEntitiesByKind("puzzle")
	for _, p in ipairs(puzzles) do
		local pid = tostring(p.fields.pack_id or "default")
		counts[pid] = (counts[pid] or 0) + 1
		if not labels[pid] then
			labels[pid] = tostring(p.fields.pack_label or pid)
		end
		if not seen[pid] then
			seen[pid] = true
			table.insert(order, pid)
		end
	end

	local summaries: { PackSummary } = {}
	for _, pid in ipairs(order) do
		local count = counts[pid] or 0
		if count > 0 then
			table.insert(summaries, {
				id = pid,
				label = labels[pid] or pid,
				subtitle = (NexoConfig.PACK_DESCRIPTIONS :: any)[pid] or "自定义 Kirino Go 知识库",
				count = count,
			})
		end
	end
	return summaries
end

--- Pure exact ordered sequence comparator for 3-to-5-node CAPTCHA chains.
function NexoConfig.validateChain(submitted: { string }, expected: { string }): boolean
	if #submitted ~= #expected then
		return false
	end
	for i = 1, #expected do
		if submitted[i] ~= expected[i] then
			return false
		end
	end
	return true
end

--- E03 verified refund math: strictly < 100% (70% refund matches mechanics/rules.toml).
function NexoConfig.computeDismantleRefund(cost: number): number
	if cost <= 0 then
		return 0
	end
	return math.floor(cost * NexoConfig.DISMANTLE_REFUND_RATE)
end

return table.freeze(NexoConfig)
