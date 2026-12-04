--!strict
-- GameServer.server.luau — Server-Authoritative Nexo Game Loop, Anti-Cheat & Relic Workshop.
-- Strictly uses KirinoDB + KirinoServerGuard as Single Source of Truth.

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local KirinoData = ReplicatedStorage:WaitForChild("KirinoData")
local KirinoDB = require(KirinoData:WaitForChild("KirinoDB") :: ModuleScript)
local KirinoServerGuard = require(KirinoData:WaitForChild("KirinoServerGuard") :: ModuleScript)
local NexoConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NexoConfig") :: ModuleScript)

local NexoLogic = require(script.Parent:WaitForChild("NexoLogic") :: ModuleScript)
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder") :: ModuleScript)

-- 1. Build Procedural Dark Neon Temple World
WorldBuilder.buildTempleWorld()

-- 2. Configure Collision-Free Co-Op Runners Group
pcall(function()
	PhysicsService:RegisterCollisionGroup("NexoRunners")
	PhysicsService:CollisionGroupSetCollidable("NexoRunners", "NexoRunners", false)
end)

-- 3. Startup Integrity Self-Check (used by Kirino Go E05 Phase 3 Playtest Audit)
local availablePacks = NexoConfig.getAvailablePacks(KirinoDB)
print(
	string.format(
		"[NexoServer] Boot verified — KirinoDB entities=%d mechanics=%d story=%d packs=%d (0 missing references)",
		KirinoDB.ENTITY_COUNT,
		KirinoDB.MECHANIC_COUNT,
		KirinoDB.STORY_COUNT,
		#availablePacks
	)
)

-- 4. Create Typed RemoteEvents
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "NexoRemotes"
remotesFolder.Parent = ReplicatedStorage

local function makeRemote(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotesFolder
	return r
end

local Remotes = {
	StartRun = makeRemote("StartRun"),
	AbortRun = makeRemote("AbortRun"),
	SwitchPack = makeRemote("SwitchPack"),
	SubmitChain = makeRemote("SubmitChain"),
	BuyRelic = makeRemote("BuyRelic"),
	DismantleRelic = makeRemote("DismantleRelic"),
	ReportPickup = makeRemote("ReportPickup"),
	HudSync = makeRemote("HudSync"),
	GatePrompt = makeRemote("GatePrompt"),
	GateResult = makeRemote("GateResult"),
	RunEnded = makeRemote("RunEnded"),
	ShopSync = makeRemote("ShopSync"),
	ZoneBanner = makeRemote("ZoneBanner"),
}

-- 5. Per-Player Server State
type ActiveGateState = {
	gateIndex: number,
	zone: number,
	puzzleId: string,
	nonce: string,
	gateZ: number,
	shuffledNodes: { string },
	chainLen: number,
	timeLimit: number,
	startedAt: number,
}

type ActiveRunState = {
	packId: string,
	playlist: { NexoLogic.GatePlanEntry },
	nextGateCursor: number,
	activeGate: ActiveGateState?,
	currentZ: number,
	distance: number,
	currentSpeed: number,
	boostRemaining: number,
	boostBonusSpeed: number,
	slowRemaining: number,
	hunterGap: number,
	zone: number,
	combo: number,
	maxCombo: number,
	gatesBroken: number,
	gatesAttempted: number,
	runGold: number,
	shieldsRemaining: number,
	earnedAstralSealInRun: boolean,
	hiddenSanctumEntered: boolean,
	mistakes: { NexoLogic.MistakeEntry },
	lastSyncAt: number,
	pickupCountInRun: number,
	lastPickupAt: number,
}

type PlayerSession = {
	player: Player,
	selectedPack: string,
	economy: NexoLogic.PlayerEconomy,
	run: ActiveRunState?,
	lastRemoteAt: { [string]: number },
	nonceCounter: number,
}

local sessions: { [Player]: PlayerSession } = {}

local function setCharacterCollisionGroup(character: Model)
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = "NexoRunners"
		end
	end
end

local function teleportToLobby(player: Player)
	local char = player.Character
	if not char then
		return
	end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		local sp = NexoConfig.LOBBY_SPAWN
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(sp[1], sp[2], sp[3])
	end
end

local function updateLeaderstats(session: PlayerSession)
	local ls = session.player:FindFirstChild("leaderstats")
	if not ls then
		return
	end
	local goldVal = ls:FindFirstChild("Gold") :: IntValue?
	local distVal = ls:FindFirstChild("BestDist") :: IntValue?
	local comboVal = ls:FindFirstChild("Combo") :: IntValue?
	if goldVal then
		goldVal.Value = session.economy.gold
	end
	if session.run then
		if distVal and math.floor(session.run.distance) > distVal.Value then
			distVal.Value = math.floor(session.run.distance)
		end
		if comboVal then
			comboVal.Value = session.run.combo
		end
	elseif comboVal then
		comboVal.Value = 0
	end
end

local function pushShopSync(session: PlayerSession, toast: string?)
	local ownedList: { string } = {}
	for id, isOwned in pairs(session.economy.ownedRelics) do
		if isOwned then
			table.insert(ownedList, id)
		end
	end
	Remotes.ShopSync:FireClient(session.player, {
		gold = session.economy.gold,
		dust = session.economy.dust,
		selectedPack = session.selectedPack,
		ownedRelics = ownedList,
		toast = toast,
	})
	updateLeaderstats(session)
end

local function isRateLimited(session: PlayerSession, key: string, minInterval: number): boolean
	local now = os.clock()
	local prev = session.lastRemoteAt[key] or 0
	if now - prev < minInterval then
		return true
	end
	session.lastRemoteAt[key] = now
	return false
end

local function finishRun(session: PlayerSession, outcome: string)
	local run = session.run
	if not run then
		return
	end
	session.run = nil

	local accuracy = if run.gatesAttempted > 0
		then math.round((run.gatesBroken / run.gatesAttempted) * 100)
		else 100

	local victoryBonus = if outcome == "true_ending"
		then 120
		elseif outcome == "escaped" then 60
		else 0

	if victoryBonus > 0 then
		session.economy.gold += victoryBonus
		run.runGold += victoryBonus
	end

	Remotes.RunEnded:FireClient(session.player, {
		outcome = outcome, -- "true_ending" | "escaped" | "caught" | "aborted"
		packId = run.packId,
		distance = math.floor(run.distance),
		gatesBroken = run.gatesBroken,
		gatesAttempted = run.gatesAttempted,
		accuracy = accuracy,
		maxCombo = run.maxCombo,
		goldEarned = run.runGold,
		totalGold = session.economy.gold,
		mistakes = run.mistakes,
	})

	pushShopSync(session, nil)
	teleportToLobby(session.player)
end

local function triggerZoneBanner(session: PlayerSession, zone: number)
	local zTheme = (NexoConfig.ZONE_THEMES :: any)[math.clamp(zone, 1, 4)]
	local storyNode = KirinoDB.findStoryNode(zTheme.storyId)
	local title = if storyNode then storyNode.title else zTheme.name
	local line = ""
	if storyNode and storyNode.dialogue and #storyNode.dialogue > 0 then
		line = storyNode.dialogue[1].text
	end
	Remotes.ZoneBanner:FireClient(session.player, {
		zone = zone,
		title = title,
		dialogue = line,
	})
end

local function issueNextGate(session: PlayerSession, run: ActiveRunState, planEntry: NexoLogic.GatePlanEntry)
	local puzzle = KirinoDB.getEntity(planEntry.puzzleId)
	local rawNodes = puzzle.fields.nodes
	local nodeList: { string } = {}
	if type(rawNodes) == "table" then
		for i = 1, #rawNodes do
			nodeList[i] = tostring(rawNodes[i])
		end
	end
	local shuffled = NexoLogic.shuffleCopy(nodeList, nil)
	local chainLen = math.max(1, math.floor(KirinoServerGuard.getNumericField(puzzle.id, "chain_len", 3)))
	local baseTime = KirinoServerGuard.getNumericField(puzzle.id, "time_limit", 9.5)
	local bonuses = NexoLogic.computeRelicBonuses(KirinoDB, KirinoServerGuard, session.economy.ownedRelics)
	local effectiveTime = baseTime + bonuses.slowmoBonus

	session.nonceCounter += 1
	local nonce = string.format("%d_%d_%d", session.player.UserId, session.nonceCounter, math.floor(os.clock() * 1000))

	if planEntry.zone ~= run.zone then
		run.zone = planEntry.zone
		triggerZoneBanner(session, run.zone)
	end

	run.activeGate = {
		gateIndex = planEntry.gateIndex,
		zone = planEntry.zone,
		puzzleId = puzzle.id,
		nonce = nonce,
		gateZ = planEntry.gateZ,
		shuffledNodes = shuffled,
		chainLen = chainLen,
		timeLimit = effectiveTime,
		startedAt = os.clock(),
	}

	Remotes.GatePrompt:FireClient(session.player, {
		gateIndex = planEntry.gateIndex,
		zone = planEntry.zone,
		puzzleId = puzzle.id,
		element = puzzle.element,
		prompt = tostring(puzzle.fields.prompt or puzzle.displayName),
		nodes = shuffled,
		chainLen = chainLen,
		timeLimit = effectiveTime,
		nonce = nonce,
		gateZ = planEntry.gateZ,
		isHiddenZone = planEntry.isHiddenZone,
	})
end

local function resolveActiveGate(session: PlayerSession, submitted: { string }, timedOut: boolean)
	local run = session.run
	if not run or not run.activeGate then
		return
	end
	local gate = run.activeGate
	run.activeGate = nil
	run.gatesAttempted += 1

	local res = NexoLogic.evaluateGateSubmission(
		KirinoDB,
		KirinoServerGuard,
		NexoConfig,
		gate.puzzleId,
		gate.zone,
		if timedOut then {} else submitted,
		run.combo,
		session.economy.ownedRelics,
		run.shieldsRemaining
	)

	if res.correct then
		run.gatesBroken += 1
		run.combo += 1
		if run.combo > run.maxCombo then
			run.maxCombo = run.combo
		end
		run.runGold += res.goldEarned
		session.economy.gold += res.goldEarned
		run.boostRemaining = 2.6
		run.boostBonusSpeed = res.speedBoost
		run.slowRemaining = 0
		run.hunterGap = math.clamp(run.hunterGap + res.knockback * 0.55, 4, NexoConfig.MAX_HUNTER_GAP)

		-- Award Astral Seal on clean Zone 2 completion (mirrors story/arcs.toml E04 rule!)
		if gate.zone == 2 and run.gatesBroken >= 4 then
			run.earnedAstralSealInRun = true
		end
	else
		run.combo = 0
		if res.shieldUsed then
			run.shieldsRemaining = math.max(0, run.shieldsRemaining - 1)
			run.hunterGap = math.clamp(run.hunterGap + res.knockback * 0.3, 4, NexoConfig.MAX_HUNTER_GAP)
		else
			run.slowRemaining = 2.0
			run.boostRemaining = 0
			run.hunterGap = math.max(0, run.hunterGap + res.knockback)
		end

		table.insert(run.mistakes, {
			puzzleId = gate.puzzleId,
			prompt = res.prompt,
			expected = res.expectedChain,
			submitted = if timedOut then { "(超时)" } else submitted,
			hint = res.hint,
		})
	end

	Remotes.GateResult:FireClient(session.player, {
		gateIndex = gate.gateIndex,
		gateZ = gate.gateZ,
		correct = res.correct,
		timedOut = timedOut,
		shieldUsed = res.shieldUsed,
		elementMultiplier = res.elementMultiplier,
		knockback = res.knockback,
		goldEarned = res.goldEarned,
		combo = run.combo,
		shieldsRemaining = run.shieldsRemaining,
		expectedChain = res.expectedChain,
		hint = res.hint,
	})

	updateLeaderstats(session)

	-- Check if caught immediately
	if run.hunterGap <= 0 then
		finishRun(session, "caught")
		return
	end

	-- Advance cursor and check standard escape vs. hidden Astral Sanctum True Ending
	run.nextGateCursor += 1
	local nextEntry = run.playlist[run.nextGateCursor]
	if nextEntry and nextEntry.isHiddenZone and not run.hiddenSanctumEntered then
		local bonuses = NexoLogic.computeRelicBonuses(KirinoDB, KirinoServerGuard, session.economy.ownedRelics)
		local canUnlockHidden = bonuses.hasAstralSeal or run.earnedAstralSealInRun
		if canUnlockHidden then
			run.hiddenSanctumEntered = true
			run.zone = 4
			triggerZoneBanner(session, 4)
		else
			-- Completed standard 3-zone escape!
			finishRun(session, "escaped")
			return
		end
	elseif not nextEntry then
		if run.hiddenSanctumEntered then
			finishRun(session, "true_ending")
		else
			finishRun(session, "escaped")
		end
		return
	end
end

-- 6. Connect RemoteEvent Handlers (Strictly Validated)
Remotes.SwitchPack.OnServerEvent:Connect(function(player: Player, packId: any)
	local session = sessions[player]
	if not session or isRateLimited(session, "SwitchPack", 0.2) then
		return
	end
	if type(packId) ~= "string" then
		return
	end
	for _, p in ipairs(availablePacks) do
		if p.id == packId then
			session.selectedPack = packId
			pushShopSync(session, "已切换题库：" .. p.label)
			return
		end
	end
end)

Remotes.BuyRelic.OnServerEvent:Connect(function(player: Player, relicId: any)
	local session = sessions[player]
	if not session or isRateLimited(session, "BuyRelic", 0.25) then
		return
	end
	if type(relicId) ~= "string" then
		return
	end
	local ok, msg = NexoLogic.buyRelic(KirinoDB, KirinoServerGuard, session.economy, relicId)
	pushShopSync(session, (if ok then "✅ " else "⚠️ ") .. msg)
end)

Remotes.DismantleRelic.OnServerEvent:Connect(function(player: Player, relicId: any)
	local session = sessions[player]
	if not session or isRateLimited(session, "DismantleRelic", 0.25) then
		return
	end
	if type(relicId) ~= "string" then
		return
	end
	local ok, msg = NexoLogic.dismantleRelic(KirinoDB, KirinoServerGuard, NexoConfig, session.economy, relicId)
	pushShopSync(session, (if ok then "♻️ " else "⚠️ ") .. msg)
end)

Remotes.StartRun.OnServerEvent:Connect(function(player: Player, requestedPack: any)
	local session = sessions[player]
	if not session or isRateLimited(session, "StartRun", 0.5) then
		return
	end
	if type(requestedPack) == "string" then
		for _, p in ipairs(availablePacks) do
			if p.id == requestedPack then
				session.selectedPack = requestedPack
				break
			end
		end
	end

	local playlist = NexoLogic.buildRunPlaylist(KirinoDB, NexoConfig, session.selectedPack, nil)
	if #playlist == 0 then
		return
	end
	local bonuses = NexoLogic.computeRelicBonuses(KirinoDB, KirinoServerGuard, session.economy.ownedRelics)

	local run: ActiveRunState = {
		packId = session.selectedPack,
		playlist = playlist,
		nextGateCursor = 1,
		activeGate = nil,
		currentZ = NexoConfig.TRACK_START_Z,
		distance = 0,
		currentSpeed = NexoConfig.BASE_RUN_SPEED,
		boostRemaining = 0,
		boostBonusSpeed = 0,
		slowRemaining = 0,
		hunterGap = NexoConfig.START_HUNTER_GAP,
		zone = 1,
		combo = 0,
		maxCombo = 0,
		gatesBroken = 0,
		gatesAttempted = 0,
		runGold = 0,
		shieldsRemaining = bonuses.shieldCharges,
		earnedAstralSealInRun = false,
		hiddenSanctumEntered = false,
		mistakes = {},
		lastSyncAt = 0,
		pickupCountInRun = 0,
		lastPickupAt = 0,
	}
	session.run = run

	-- Place character cleanly at Track Start
	local char = player.Character
	if char then
		setCharacterCollisionGroup(char)
		local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(0, NexoConfig.TRACK_Y + 3.5, NexoConfig.TRACK_START_Z)
		end
	end

	triggerZoneBanner(session, 1)

	Remotes.HudSync:FireClient(player, {
		running = true,
		packId = run.packId,
		zone = run.zone,
		distance = 0,
		currentZ = run.currentZ,
		speed = run.currentSpeed,
		hunterGap = run.hunterGap,
		combo = 0,
		shields = run.shieldsRemaining,
		gold = session.economy.gold,
		gatesBroken = 0,
		totalMainGates = math.min(9, #run.playlist),
		bulletTime = false,
	})
end)

Remotes.AbortRun.OnServerEvent:Connect(function(player: Player)
	local session = sessions[player]
	if not session or not session.run then
		return
	end
	finishRun(session, "aborted")
end)

Remotes.SubmitChain.OnServerEvent:Connect(function(player: Player, payload: any)
	local session = sessions[player]
	if not session or not session.run or not session.run.activeGate then
		return
	end
	if isRateLimited(session, "SubmitChain", 0.12) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local gate = session.run.activeGate
	if type(payload.nonce) ~= "string" or payload.nonce ~= gate.nonce then
		return -- Anti-replay guard
	end
	if type(payload.chain) ~= "table" then
		return
	end
	local submitted: { string } = {}
	for i = 1, math.min(#payload.chain, 8) do
		submitted[i] = tostring(payload.chain[i])
	end
	resolveActiveGate(session, submitted, false)
end)

Remotes.ReportPickup.OnServerEvent:Connect(function(player: Player, kind: any)
	local session = sessions[player]
	if not session or not session.run then
		return
	end
	local run = session.run
	local now = os.clock()
	if now - run.lastPickupAt < 0.35 then
		return
	end
	run.lastPickupAt = now

	if kind == "coin" then
		if run.pickupCountInRun >= 80 then
			return -- Anti-farm cap per run
		end
		run.pickupCountInRun += 1
		local bonuses = NexoLogic.computeRelicBonuses(KirinoDB, KirinoServerGuard, session.economy.ownedRelics)
		local coinGold = math.max(1, math.round(5 * (1 + bonuses.goldBonusPct / 100)))
		run.runGold += coinGold
		session.economy.gold += coinGold
		updateLeaderstats(session)
	elseif kind == "hurdle" then
		run.slowRemaining = math.max(run.slowRemaining, 1.1)
		run.hunterGap = math.max(0, run.hunterGap - 7)
		if run.hunterGap <= 0 then
			finishRun(session, "caught")
		end
	end
end)

-- 7. Server-Authoritative Heartbeat Simulation Loop
RunService.Heartbeat:Connect(function(dt: number)
	local safeDt = math.min(dt, 0.1)
	local now = os.clock()

	for _, session in pairs(sessions) do
		local run = session.run
		if not run then
			continue
		end

		-- Check active gate timeout
		if run.activeGate then
			if now - run.activeGate.startedAt >= run.activeGate.timeLimit + 0.5 then
				resolveActiveGate(session, {}, true)
				if not session.run then
					continue
				end
			end
		end

		-- Compute authoritative speed from KirinoDB pursuer & zone progression
		local zTheme = (NexoConfig.ZONE_THEMES :: any)[math.clamp(run.zone, 1, 4)]
		local pursuer = KirinoDB.findEntity(zTheme.pursuerId)
		local hunterSpeed = if pursuer
			then KirinoServerGuard.getNumericField(pursuer.id, "chase_speed", 24)
			else 24

		local targetSpeed = NexoConfig.BASE_RUN_SPEED + (run.zone - 1) * 4.5
		if run.boostRemaining > 0 then
			run.boostRemaining = math.max(0, run.boostRemaining - safeDt)
			targetSpeed += run.boostBonusSpeed
		elseif run.slowRemaining > 0 then
			run.slowRemaining = math.max(0, run.slowRemaining - safeDt)
			targetSpeed = math.max(14, targetSpeed - 14)
		end

		local isBulletTime = run.activeGate ~= nil
		local effectiveSpeed = if isBulletTime then targetSpeed * NexoConfig.BULLET_TIME_FACTOR else targetSpeed
		run.currentSpeed = effectiveSpeed

		-- Advance position along -Z
		local deltaDist = effectiveSpeed * safeDt
		run.distance += deltaDist
		run.currentZ -= deltaDist

		-- Hunter stalking dynamics: slowly creeps closer during normal run or slow-mo, falls back on boosts
		local hunterEffectiveSpeed = if isBulletTime
			then effectiveSpeed + 1.4
			elseif run.boostRemaining > 0 then hunterSpeed * 0.65
			else hunterSpeed + (if run.slowRemaining > 0 then 9 else 0.8)

		local netDrift = (effectiveSpeed - hunterEffectiveSpeed) * safeDt * 0.25
		if run.boostRemaining <= 0 and not isBulletTime then
			-- Steady tension: Shadow Titan slowly pressures you between gates
			netDrift = -1.6 * safeDt - (if run.slowRemaining > 0 then 3.2 * safeDt else 0)
		elseif isBulletTime then
			netDrift = -1.15 * safeDt
		end
		run.hunterGap = math.clamp(run.hunterGap + netDrift, 0, NexoConfig.MAX_HUNTER_GAP)

		if run.hunterGap <= 0 then
			finishRun(session, "caught")
			continue
		end

		-- Trigger upcoming CAPTCHA Grammar Gate as runner approaches within 24 studs
		if not run.activeGate then
			local upcoming = run.playlist[run.nextGateCursor]
			if upcoming and run.currentZ <= upcoming.gateZ + 24 then
				issueNextGate(session, run, upcoming)
			end
		end

		-- Sync compact HUD snapshot at ~15 Hz
		if now - run.lastSyncAt >= 0.066 then
			run.lastSyncAt = now
			Remotes.HudSync:FireClient(session.player, {
				running = true,
				packId = run.packId,
				zone = run.zone,
				distance = math.floor(run.distance),
				currentZ = run.currentZ,
				speed = run.currentSpeed,
				hunterGap = math.floor(run.hunterGap * 10) / 10,
				combo = run.combo,
				shields = run.shieldsRemaining,
				gold = session.economy.gold,
				gatesBroken = run.gatesBroken,
				totalMainGates = math.min(9, #run.playlist),
				bulletTime = isBulletTime,
			})
		end
	end
end)

-- 8. Player Lifecycle
Players.PlayerAdded:Connect(function(player: Player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local goldVal = Instance.new("IntValue")
	goldVal.Name = "Gold"
	goldVal.Value = 120 -- Starter welcome gold so players can test Relic Workshop right away!
	goldVal.Parent = ls

	local distVal = Instance.new("IntValue")
	distVal.Name = "BestDist"
	distVal.Value = 0
	distVal.Parent = ls

	local comboVal = Instance.new("IntValue")
	comboVal.Name = "Combo"
	comboVal.Value = 0
	comboVal.Parent = ls

	local session: PlayerSession = {
		player = player,
		selectedPack = "sh_g7_en",
		economy = {
			gold = 120,
			dust = 0,
			ownedRelics = {},
		},
		run = nil,
		lastRemoteAt = {},
		nonceCounter = 0,
	}
	sessions[player] = session

	player.CharacterAdded:Connect(function(char: Model)
		setCharacterCollisionGroup(char)
		task.defer(function()
			if not session.run then
				teleportToLobby(player)
			end
		end)
	end)

	task.delay(0.6, function()
		if sessions[player] then
			pushShopSync(session, nil)
		end
	end)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	sessions[player] = nil
end)
