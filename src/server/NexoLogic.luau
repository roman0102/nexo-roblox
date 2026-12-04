--!strict
-- NexoLogic.luau — Pure Server-Authoritative Gameplay & Economy Engine for Nexo.
-- Strictly backed by KirinoDB + KirinoServerGuard (zero hardcoded puzzle/relic numbers).

export type MistakeEntry = {
	puzzleId: string,
	prompt: string,
	expected: { string },
	submitted: { string },
	hint: string,
}

export type GatePlanEntry = {
	gateIndex: number,
	zone: number,
	puzzleId: string,
	gateZ: number,
	isHiddenZone: boolean,
}

export type PlayerEconomy = {
	gold: number,
	dust: number,
	ownedRelics: { [string]: boolean },
}

export type GateResolution = {
	correct: boolean,
	shieldUsed: boolean,
	elementMultiplier: number,
	speedBoost: number,
	knockback: number,
	goldEarned: number,
	expectedChain: { string },
	hint: string,
	prompt: string,
}

local NexoLogic = {}

function NexoLogic.shuffleCopy(items: { string }, rng: (() -> number)?): { string }
	local out: { string } = {}
	for i = 1, #items do
		out[i] = items[i]
	end
	for i = #out, 2, -1 do
		local r = if rng then rng() else math.random()
		local j = math.clamp(math.floor(r * i) + 1, 1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

--- Builds an escalating 3-link -> 4-link -> 5-link gate playlist for any Kirino knowledge pack.
function NexoLogic.buildRunPlaylist(
	kirinoDB: any,
	nexoConfig: any,
	packId: string,
	rng: (() -> number)?
): { GatePlanEntry }
	local allPuzzles = kirinoDB.getEntitiesByKind("puzzle")
	local byTier: { [number]: { any } } = { [1] = {}, [2] = {}, [3] = {} }
	local packAll: { any } = {}

	for _, entity in ipairs(allPuzzles) do
		if tostring(entity.fields.pack_id) == packId then
			local tier = math.clamp(tonumber(entity.fields.tier) or 1, 1, 3)
			table.insert(byTier[tier], entity)
			table.insert(packAll, entity)
		end
	end

	-- Fallback to sh_g7_en if requested pack is unknown
	if #packAll == 0 then
		for _, entity in ipairs(allPuzzles) do
			if tostring(entity.fields.pack_id) == "sh_g7_en" then
				local tier = math.clamp(tonumber(entity.fields.tier) or 1, 1, 3)
				table.insert(byTier[tier], entity)
				table.insert(packAll, entity)
			end
		end
	end

	local function pickShuffled(pool: { any }, maxCount: number): { any }
		local copy: { any } = {}
		for i = 1, #pool do
			copy[i] = pool[i]
		end
		for i = #copy, 2, -1 do
			local r = if rng then rng() else math.random()
			local j = math.clamp(math.floor(r * i) + 1, 1, i)
			copy[i], copy[j] = copy[j], copy[i]
		end
		local chosen: { any } = {}
		local limit = math.min(#copy, maxCount)
		for i = 1, limit do
			table.insert(chosen, copy[i])
		end
		return chosen
	end

	local plan: { GatePlanEntry } = {}
	local function appendGates(list: { any }, zone: number, isHidden: boolean)
		for _, entity in ipairs(list) do
			local idx = #plan + 1
			local gateZ = nexoConfig.TRACK_START_Z - idx * nexoConfig.GATE_SPACING
			table.insert(plan, {
				gateIndex = idx,
				zone = zone,
				puzzleId = entity.id,
				gateZ = gateZ,
				isHiddenZone = isHidden,
			})
		end
	end

	if #packAll >= 12 then
		-- Full 3-zone campaign (3x Zone1 [3-link], 3x Zone2 [4-link], 3x Zone3 [5-link]) + 2 Hidden Zone4 gates
		local t1 = pickShuffled(byTier[1], 3)
		local t2 = pickShuffled(byTier[2], 3)
		local t3All = pickShuffled(byTier[3], 5)
		local t3Main: { any } = {}
		local t3Hidden: { any } = {}
		for i = 1, #t3All do
			if i <= 3 then
				table.insert(t3Main, t3All[i])
			else
				table.insert(t3Hidden, t3All[i])
			end
		end
		appendGates(t1, 1, false)
		appendGates(t2, 2, false)
		appendGates(t3Main, 3, false)
		appendGates(t3Hidden, 4, true)
	else
		-- Compact showcase pack (e.g., TOEFL 4-pack or Shanghainese 4-pack): play every curated tier cleanly!
		appendGates(pickShuffled(byTier[1], 2), 1, false)
		appendGates(pickShuffled(byTier[2], 2), 2, false)
		appendGates(pickShuffled(byTier[3], 2), 3, false)
	end

	return plan
end

--- Compute server-authoritative passive bonuses from owned KirinoDB relics.
function NexoLogic.computeRelicBonuses(kirinoDB: any, serverGuard: any, ownedRelics: { [string]: boolean })
	local slowmoBonus = 0
	local shieldCharges = 0
	local goldBonusPct = 0
	local speedBonus = 0
	local knockbackBonus = 0
	local hasAstralSeal = false

	for relicId, owned in pairs(ownedRelics) do
		if owned and serverGuard.isKnownEntity(relicId) then
			slowmoBonus += serverGuard.getNumericField(relicId, "slowmo_bonus", 0)
			shieldCharges += math.floor(serverGuard.getNumericField(relicId, "shield_charges", 0))
			goldBonusPct += serverGuard.getNumericField(relicId, "gold_bonus_pct", 0)
			speedBonus += serverGuard.getNumericField(relicId, "speed_bonus", 0)
			knockbackBonus += serverGuard.getNumericField(relicId, "knockback_bonus", 0)
			local entity = kirinoDB.findEntity(relicId)
			if entity and entity.fields.unlock_sanctum == true then
				hasAstralSeal = true
			end
		end
	end

	return {
		slowmoBonus = slowmoBonus,
		shieldCharges = shieldCharges,
		goldBonusPct = goldBonusPct,
		speedBonus = speedBonus,
		knockbackBonus = knockbackBonus,
		hasAstralSeal = hasAstralSeal,
	}
end

--- Server-authoritative chain grading using KirinoDB + KirinoServerGuard elemental multipliers.
function NexoLogic.evaluateGateSubmission(
	kirinoDB: any,
	serverGuard: any,
	nexoConfig: any,
	puzzleId: string,
	zone: number,
	submitted: { string },
	comboBefore: number,
	ownedRelics: { [string]: boolean },
	shieldsRemaining: number
): GateResolution
	local puzzle = kirinoDB.getEntity(puzzleId)
	local expectedRaw = puzzle.fields.answer_chain
	local expected: { string } = {}
	if type(expectedRaw) == "table" then
		for i = 1, #expectedRaw do
			expected[i] = tostring(expectedRaw[i])
		end
	end

	local prompt = tostring(puzzle.fields.prompt or puzzle.displayName)
	local hint = tostring(puzzle.fields.hint or "")
	local correct = nexoConfig.validateChain(submitted, expected)

	local zoneTheme = (nexoConfig.ZONE_THEMES :: any)[math.clamp(zone, 1, 4)]
	local pursuer = kirinoDB.findEntity(zoneTheme.pursuerId)
	local defenderElement = if pursuer then pursuer.element else "frost"
	local elemMult = kirinoDB.getElementMultiplier(puzzle.element, defenderElement)
	local bonuses = NexoLogic.computeRelicBonuses(kirinoDB, serverGuard, ownedRelics)

	if correct then
		local baseSpeed = serverGuard.getNumericField(puzzleId, "speed_boost", 16)
		local elemKnockback = serverGuard.computeElementDamage(puzzleId, defenderElement, "knockback")
		local baseGold = serverGuard.getNumericField(puzzleId, "gold_reward", 25)
		local comboBonus = math.min(comboBefore * 0.12, 0.60)
		local relicGoldMult = 1 + (bonuses.goldBonusPct / 100)
		local totalGold = math.max(1, math.round(baseGold * (1 + comboBonus) * relicGoldMult))

		return {
			correct = true,
			shieldUsed = false,
			elementMultiplier = elemMult,
			speedBoost = baseSpeed + bonuses.speedBonus,
			knockback = elemKnockback + bonuses.knockbackBonus,
			goldEarned = totalGold,
			expectedChain = expected,
			hint = hint,
			prompt = prompt,
		}
	end

	if shieldsRemaining > 0 then
		return {
			correct = false,
			shieldUsed = true,
			elementMultiplier = 1.0,
			speedBoost = 0,
			knockback = 8,
			goldEarned = 0,
			expectedChain = expected,
			hint = hint,
			prompt = prompt,
		}
	end

	return {
		correct = false,
		shieldUsed = false,
		elementMultiplier = 1.0,
		speedBoost = -12,
		knockback = -15,
		goldEarned = 0,
		expectedChain = expected,
		hint = hint,
		prompt = prompt,
	}
end

--- Server-authoritative relic purchase (E01/E03 guarded). Never accepts client prices.
function NexoLogic.buyRelic(
	kirinoDB: any,
	serverGuard: any,
	econ: PlayerEconomy,
	relicId: string
): (boolean, string)
	if not serverGuard.isKnownEntity(relicId) then
		return false, "未知圣物 ID"
	end
	local entity = kirinoDB.getEntity(relicId)
	if entity.kind ~= "relic" then
		return false, "目标实体不是可购买圣物"
	end
	if econ.ownedRelics[relicId] then
		return false, "你已拥有该圣物"
	end
	local cost = serverGuard.getNumericField(relicId, "cost", math.huge)
	if cost == math.huge or cost < 0 then
		return false, "圣物价格异常"
	end
	if econ.gold < cost then
		return false, string.format("符文币不足（需要 %d，当前 %d）", cost, econ.gold)
	end
	econ.gold -= cost
	econ.ownedRelics[relicId] = true
	return true, "已装备 " .. entity.displayName
end

--- Server-authoritative relic dismantle (E03 egglog verified 70% refund + 1 dust, zero dupe).
function NexoLogic.dismantleRelic(
	kirinoDB: any,
	serverGuard: any,
	nexoConfig: any,
	econ: PlayerEconomy,
	relicId: string
): (boolean, string)
	if not econ.ownedRelics[relicId] then
		return false, "尚未拥有该圣物"
	end
	local entity = kirinoDB.getEntity(relicId)
	local cost = serverGuard.getNumericField(relicId, "cost", 0)
	local refund = nexoConfig.computeDismantleRefund(cost)
	econ.ownedRelics[relicId] = nil
	econ.gold += refund
	econ.dust += 1
	return true, string.format("已拆解 %s（返还 %d 符文币 + 1 星尘）", entity.displayName, refund)
end

return table.freeze(NexoLogic)
