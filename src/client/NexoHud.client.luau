--!strict
-- NexoHud.client.luau — De-Spreadsheet Dark Neon UI + Interactive 3-to-5-Node CAPTCHA Swipe/Tap Pad
-- + Multi-Pack Lobby Switcher + E03 Relic Workshop + Post-Run Mistake Review Card.
-- Strictly read-only KirinoDB access on Client (zero server guard calls, zero table mutations).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local KirinoData = ReplicatedStorage:WaitForChild("KirinoData", 10)
assert(KirinoData, "[NexoHud] ReplicatedStorage.KirinoData missing!")
local KirinoDB = require(KirinoData:WaitForChild("KirinoDB") :: ModuleScript)
local NexoConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NexoConfig") :: ModuleScript)
local Remotes = ReplicatedStorage:WaitForChild("NexoRemotes", 10)
assert(Remotes, "[NexoHud] ReplicatedStorage.NexoRemotes missing!")

local StartRunRemote = Remotes:WaitForChild("StartRun") :: RemoteEvent
local AbortRunRemote = Remotes:WaitForChild("AbortRun") :: RemoteEvent
local SwitchPackRemote = Remotes:WaitForChild("SwitchPack") :: RemoteEvent
local SubmitChainRemote = Remotes:WaitForChild("SubmitChain") :: RemoteEvent
local BuyRelicRemote = Remotes:WaitForChild("BuyRelic") :: RemoteEvent
local DismantleRelicRemote = Remotes:WaitForChild("DismantleRelic") :: RemoteEvent
local HudSyncRemote = Remotes:WaitForChild("HudSync") :: RemoteEvent
local GatePromptRemote = Remotes:WaitForChild("GatePrompt") :: RemoteEvent
local GateResultRemote = Remotes:WaitForChild("GateResult") :: RemoteEvent
local RunEndedRemote = Remotes:WaitForChild("RunEnded") :: RemoteEvent
local ShopSyncRemote = Remotes:WaitForChild("ShopSync") :: RemoteEvent
local ZoneBannerRemote = Remotes:WaitForChild("ZoneBanner") :: RemoteEvent

local laneEvent = script.Parent:WaitForChild("NexoLaneShift", 5) :: BindableEvent?

-- UI State
local availablePacks = NexoConfig.getAvailablePacks(KirinoDB)
local selectedPackId = if #availablePacks > 0 then availablePacks[1].id else "sh_g7_en"
local ownedRelicsSet: { [string]: boolean } = {}
local currentGold = 120
local currentDust = 0
local inRun = false

-- Active CAPTCHA Gate State
local activeGateNonce: string? = nil
local activeChainLen = 3
local activeGateDeadline = 0
local activeGateDuration = 9.0
local activeGateColor = Color3.fromRGB(0, 230, 255)
local selectedIndices: { number } = {}
local nodeButtons: { { btn: TextButton, text: string, badge: TextLabel, stroke: UIStroke } } = {}
local connectorLines: { Frame } = {}
local isDraggingChain = false

local function rgb(arr: { number }): Color3
	return Color3.fromRGB(arr[1], arr[2], arr[3])
end

local function addCorner(inst: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = inst
end

local function addStroke(inst: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

-- Root ScreenGui with responsive viewport auto-scaling (Studio viewport, Desktop & Mobile)
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "NexoHud"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local uiScale = Instance.new("UIScale")
uiScale.Scale = 1
uiScale.Parent = screenGui

local function updateResponsiveScale()
	local sz = screenGui.AbsoluteSize
	if sz.X > 0 and sz.Y > 0 then
		uiScale.Scale = math.clamp(math.min(sz.X / 840, sz.Y / 540), 0.55, 1.05)
	end
end
screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveScale)
task.defer(updateResponsiveScale)

-- ============================================================================
-- 1. DANGER VIGNETTE + TOP BANNER TOAST
-- ============================================================================
local dangerFlash = Instance.new("Frame")
dangerFlash.Name = "DangerFlash"
dangerFlash.Size = UDim2.fromScale(1, 1)
dangerFlash.BackgroundColor3 = Color3.fromRGB(255, 42, 74)
dangerFlash.BackgroundTransparency = 1
dangerFlash.BorderSizePixel = 0
dangerFlash.ZIndex = 1
dangerFlash.Parent = screenGui

local feedbackBanner = Instance.new("Frame")
feedbackBanner.Name = "FeedbackBanner"
feedbackBanner.AnchorPoint = Vector2.new(0.5, 0)
feedbackBanner.Position = UDim2.new(0.5, 0, 0.13, 0)
feedbackBanner.Size = UDim2.fromOffset(540, 62)
feedbackBanner.BackgroundColor3 = Color3.fromRGB(12, 16, 36)
feedbackBanner.BackgroundTransparency = 0.12
feedbackBanner.Visible = false
feedbackBanner.ZIndex = 30
feedbackBanner.Parent = screenGui
addCorner(feedbackBanner, 14)
local feedbackStroke = addStroke(feedbackBanner, Color3.fromRGB(0, 232, 255), 2, 0.1)

local feedbackTitle = Instance.new("TextLabel")
feedbackTitle.Size = UDim2.new(1, -24, 0, 30)
feedbackTitle.Position = UDim2.fromOffset(12, 6)
feedbackTitle.BackgroundTransparency = 1
feedbackTitle.Font = Enum.Font.GothamBlack
feedbackTitle.TextSize = 20
feedbackTitle.TextColor3 = Color3.fromRGB(135, 248, 255)
feedbackTitle.Text = ""
feedbackTitle.ZIndex = 31
feedbackTitle.Parent = feedbackBanner

local feedbackSub = Instance.new("TextLabel")
feedbackSub.Size = UDim2.new(1, -24, 0, 22)
feedbackSub.Position = UDim2.fromOffset(12, 34)
feedbackSub.BackgroundTransparency = 1
feedbackSub.Font = Enum.Font.GothamMedium
feedbackSub.TextSize = 14
feedbackSub.TextColor3 = Color3.fromRGB(220, 228, 248)
feedbackSub.Text = ""
feedbackSub.TextTruncate = Enum.TextTruncate.AtEnd
feedbackSub.ZIndex = 31
feedbackSub.Parent = feedbackBanner

local feedbackToken = 0
local function showBanner(title: string, subtitle: string, color: Color3, duration: number)
	feedbackToken += 1
	local myToken = feedbackToken
	feedbackTitle.Text = title
	feedbackTitle.TextColor3 = color
	feedbackSub.Text = subtitle
	feedbackStroke.Color = color
	feedbackBanner.Visible = true
	feedbackBanner.Position = UDim2.new(0.5, 0, 0.11, 0)
	TweenService:Create(feedbackBanner, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0.135, 0),
	}):Play()

	task.delay(duration, function()
		if feedbackToken == myToken then
			feedbackBanner.Visible = false
		end
	end)
end

-- ============================================================================
-- 2. LOBBY SANCTUARY OVERLAY (Pack Switcher + Start Run + Workshop)
-- ============================================================================
local lobbyPanel = Instance.new("Frame")
lobbyPanel.Name = "LobbyOverlay"
lobbyPanel.AnchorPoint = Vector2.new(0.5, 1)
lobbyPanel.Position = UDim2.new(0.5, 0, 0.94, 0)
lobbyPanel.Size = UDim2.fromOffset(700, 250)
lobbyPanel.BackgroundColor3 = Color3.fromRGB(11, 15, 32)
lobbyPanel.BackgroundTransparency = 0.14
lobbyPanel.ZIndex = 10
lobbyPanel.Parent = screenGui
addCorner(lobbyPanel, 20)
addStroke(lobbyPanel, Color3.fromRGB(0, 224, 255), 2, 0.25)

local lobbyTitle = Instance.new("TextLabel")
lobbyTitle.Size = UDim2.new(0.65, 0, 0, 36)
lobbyTitle.Position = UDim2.fromOffset(22, 14)
lobbyTitle.BackgroundTransparency = 1
lobbyTitle.TextXAlignment = Enum.TextXAlignment.Left
lobbyTitle.Font = Enum.Font.GothamBlack
lobbyTitle.TextSize = 26
lobbyTitle.TextColor3 = Color3.fromRGB(130, 246, 255)
lobbyTitle.Text = "NEXO · 知识连线逃亡"
lobbyTitle.ZIndex = 11
lobbyTitle.Parent = lobbyPanel

local lobbyGoldLabel = Instance.new("TextLabel")
lobbyGoldLabel.Size = UDim2.new(0.32, -20, 0, 32)
lobbyGoldLabel.Position = UDim2.new(0.68, 0, 0, 16)
lobbyGoldLabel.BackgroundColor3 = Color3.fromRGB(22, 28, 56)
lobbyGoldLabel.TextColor3 = Color3.fromRGB(255, 218, 96)
lobbyGoldLabel.Font = Enum.Font.GothamBold
lobbyGoldLabel.TextSize = 15
lobbyGoldLabel.Text = "🪙 120 符文币  ·  ✨ 0 星尘"
lobbyGoldLabel.ZIndex = 11
lobbyGoldLabel.Parent = lobbyPanel
addCorner(lobbyGoldLabel, 10)

local lobbyHint = Instance.new("TextLabel")
lobbyHint.Size = UDim2.new(1, -44, 0, 20)
lobbyHint.Position = UDim2.fromOffset(22, 50)
lobbyHint.BackgroundTransparency = 1
lobbyHint.TextXAlignment = Enum.TextXAlignment.Left
lobbyHint.Font = Enum.Font.GothamMedium
lobbyHint.TextSize = 13
lobbyHint.TextColor3 = Color3.fromRGB(178, 194, 232)
lobbyHint.Text = "选择知识题库（来自同一份 KirinoDB 冻结数据 · 零改代码秒切学科），按 A/D 换道，遇门 3~5 连线破障！"
lobbyHint.ZIndex = 11
lobbyHint.Parent = lobbyPanel

-- Knowledge Pack Selector Row
local packRow = Instance.new("Frame")
packRow.Size = UDim2.new(1, -44, 0, 74)
packRow.Position = UDim2.fromOffset(22, 80)
packRow.BackgroundTransparency = 1
packRow.ZIndex = 11
packRow.Parent = lobbyPanel

local packLayout = Instance.new("UIListLayout")
packLayout.FillDirection = Enum.FillDirection.Horizontal
packLayout.Padding = UDim.new(0, 12)
packLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
packLayout.Parent = packRow

local packCardStrokes: { [string]: UIStroke } = {}
local packCardBgs: { [string]: TextButton } = {}

local function refreshPackCardStyles()
	for pid, stroke in pairs(packCardStrokes) do
		local active = (pid == selectedPackId)
		stroke.Color = if active then Color3.fromRGB(0, 236, 255) else Color3.fromRGB(68, 78, 120)
		stroke.Thickness = if active then 2.5 else 1.2
		local btn = packCardBgs[pid]
		if btn then
			btn.BackgroundColor3 = if active then Color3.fromRGB(22, 42, 74) else Color3.fromRGB(18, 22, 44)
		end
	end
end

local cardWidth = math.floor((656 - math.max(0, #availablePacks - 1) * 12) / math.max(1, #availablePacks))
for _, pack in ipairs(availablePacks) do
	local card = Instance.new("TextButton")
	card.Name = "Pack_" .. pack.id
	card.Size = UDim2.fromOffset(cardWidth, 72)
	card.BackgroundColor3 = Color3.fromRGB(18, 22, 44)
	card.AutoButtonColor = true
	card.Text = ""
	card.ZIndex = 12
	card.Parent = packRow
	addCorner(card, 12)
	local stroke = addStroke(card, Color3.fromRGB(68, 78, 120), 1.5, 0)
	packCardStrokes[pack.id] = stroke
	packCardBgs[pack.id] = card

	local pTitle = Instance.new("TextLabel")
	pTitle.Size = UDim2.new(1, -16, 0, 26)
	pTitle.Position = UDim2.fromOffset(10, 8)
	pTitle.BackgroundTransparency = 1
	pTitle.TextXAlignment = Enum.TextXAlignment.Left
	pTitle.Font = Enum.Font.GothamBold
	pTitle.TextSize = 14
	pTitle.TextColor3 = Color3.fromRGB(240, 246, 255)
	pTitle.Text = string.format("%s (%d题)", pack.label, pack.count)
	pTitle.TextTruncate = Enum.TextTruncate.AtEnd
	pTitle.ZIndex = 13
	pTitle.Parent = card

	local pSub = Instance.new("TextLabel")
	pSub.Size = UDim2.new(1, -16, 0, 32)
	pSub.Position = UDim2.fromOffset(10, 34)
	pSub.BackgroundTransparency = 1
	pSub.TextXAlignment = Enum.TextXAlignment.Left
	pSub.TextWrapped = true
	pSub.Font = Enum.Font.Gotham
	pSub.TextSize = 11
	pSub.TextColor3 = Color3.fromRGB(165, 184, 220)
	pSub.Text = pack.subtitle
	pSub.ZIndex = 13
	pSub.Parent = card

	card.MouseButton1Click:Connect(function()
		selectedPackId = pack.id
		refreshPackCardStyles()
		SwitchPackRemote:FireServer(pack.id)
	end)
end
refreshPackCardStyles()

-- Bottom Action Buttons (Start Escape + Relic Workshop)
local startBtn = Instance.new("TextButton")
startBtn.Name = "StartEscapeBtn"
startBtn.Size = UDim2.fromOffset(390, 56)
startBtn.Position = UDim2.fromOffset(22, 174)
startBtn.BackgroundColor3 = Color3.fromRGB(0, 198, 240)
startBtn.TextColor3 = Color3.fromRGB(10, 14, 28)
startBtn.Font = Enum.Font.GothamBlack
startBtn.TextSize = 20
startBtn.Text = "▶  开始逃亡  START ESCAPE"
startBtn.ZIndex = 12
startBtn.Parent = lobbyPanel
addCorner(startBtn, 14)

local workshopBtn = Instance.new("TextButton")
workshopBtn.Name = "WorkshopBtn"
workshopBtn.Size = UDim2.fromOffset(250, 56)
workshopBtn.Position = UDim2.fromOffset(428, 174)
workshopBtn.BackgroundColor3 = Color3.fromRGB(36, 28, 72)
workshopBtn.TextColor3 = Color3.fromRGB(228, 192, 255)
workshopBtn.Font = Enum.Font.GothamBold
workshopBtn.TextSize = 17
workshopBtn.Text = "🔮 圣物工坊（E03 防刷金）"
workshopBtn.ZIndex = 12
workshopBtn.Parent = lobbyPanel
addCorner(workshopBtn, 14)
addStroke(workshopBtn, Color3.fromRGB(196, 118, 255), 1.8, 0.2)

-- ============================================================================
-- 3. E03 RELIC WORKSHOP MODAL
-- ============================================================================
local workshopModal = Instance.new("Frame")
workshopModal.Name = "WorkshopModal"
workshopModal.AnchorPoint = Vector2.new(0.5, 0.5)
workshopModal.Position = UDim2.fromScale(0.5, 0.48)
workshopModal.Size = UDim2.fromOffset(660, 440)
workshopModal.BackgroundColor3 = Color3.fromRGB(12, 16, 36)
workshopModal.BackgroundTransparency = 0.04
workshopModal.Visible = false
workshopModal.ZIndex = 40
workshopModal.Parent = screenGui
addCorner(workshopModal, 18)
addStroke(workshopModal, Color3.fromRGB(196, 118, 255), 2, 0.15)

local wsTitle = Instance.new("TextLabel")
wsTitle.Size = UDim2.new(0.8, 0, 0, 34)
wsTitle.Position = UDim2.fromOffset(22, 16)
wsTitle.BackgroundTransparency = 1
wsTitle.TextXAlignment = Enum.TextXAlignment.Left
wsTitle.Font = Enum.Font.GothamBlack
wsTitle.TextSize = 21
wsTitle.TextColor3 = Color3.fromRGB(224, 182, 255)
wsTitle.Text = "🔮 符文圣物工坊 · Kirino E01/E03 服务端校验"
wsTitle.ZIndex = 41
wsTitle.Parent = workshopModal

local wsClose = Instance.new("TextButton")
wsClose.Size = UDim2.fromOffset(36, 36)
wsClose.Position = UDim2.new(1, -52, 0, 14)
wsClose.BackgroundColor3 = Color3.fromRGB(40, 46, 82)
wsClose.TextColor3 = Color3.fromRGB(240, 244, 255)
wsClose.Font = Enum.Font.GothamBold
wsClose.TextSize = 18
wsClose.Text = "✕"
wsClose.ZIndex = 41
wsClose.Parent = workshopModal
addCorner(wsClose, 10)
wsClose.MouseButton1Click:Connect(function()
	workshopModal.Visible = false
end)

local wsSub = Instance.new("TextLabel")
wsSub.Size = UDim2.new(1, -44, 0, 20)
wsSub.Position = UDim2.fromOffset(22, 50)
wsSub.BackgroundTransparency = 1
wsSub.TextXAlignment = Enum.TextXAlignment.Left
wsSub.Font = Enum.Font.Gotham
wsSub.TextSize = 12
wsSub.TextColor3 = Color3.fromRGB(172, 188, 224)
wsSub.Text = "全部价格由服务端读取只读 KirinoDB；拆解返还 70% 金币 + 1 星尘（egglog 证明零刷金永动机）。"
wsSub.ZIndex = 41
wsSub.Parent = workshopModal

local wsScroll = Instance.new("ScrollingFrame")
wsScroll.Size = UDim2.new(1, -40, 1, -96)
wsScroll.Position = UDim2.fromOffset(20, 78)
wsScroll.BackgroundTransparency = 1
wsScroll.BorderSizePixel = 0
wsScroll.ScrollBarThickness = 6
wsScroll.CanvasSize = UDim2.fromOffset(0, 480)
wsScroll.ZIndex = 41
wsScroll.Parent = workshopModal

local wsGrid = Instance.new("UIGridLayout")
wsGrid.CellSize = UDim2.fromOffset(298, 106)
wsGrid.CellPadding = UDim2.fromOffset(14, 12)
wsGrid.Parent = wsScroll

local relicActionButtons: { [string]: TextButton } = {}

local function rebuildRelicWorkshopButtons()
	for _, child in ipairs(wsScroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	table.clear(relicActionButtons)

	local relics = KirinoDB.getEntitiesByKind("relic")
	for _, relic in ipairs(relics) do
		local owned = ownedRelicsSet[relic.id] == true
		local cost = tonumber(relic.fields.cost) or 100
		local refund = NexoConfig.computeDismantleRefund(cost)
		local theme = NexoConfig.getElementTheme(relic.element)

		local card = Instance.new("Frame")
		card.BackgroundColor3 = if owned then Color3.fromRGB(22, 42, 66) else Color3.fromRGB(18, 22, 46)
		card.ZIndex = 42
		card.Parent = wsScroll
		addCorner(card, 12)
		addStroke(card, if owned then Color3.fromRGB(0, 232, 255) else rgb(theme.color), if owned then 2 else 1.2, 0.35)

		local rName = Instance.new("TextLabel")
		rName.Size = UDim2.new(1, -20, 0, 24)
		rName.Position = UDim2.fromOffset(12, 8)
		rName.BackgroundTransparency = 1
		rName.TextXAlignment = Enum.TextXAlignment.Left
		rName.Font = Enum.Font.GothamBold
		rName.TextSize = 14
		rName.TextColor3 = Color3.fromRGB(242, 246, 255)
		rName.Text = relic.displayName
		rName.TextTruncate = Enum.TextTruncate.AtEnd
		rName.ZIndex = 43
		rName.Parent = card

		local rDesc = Instance.new("TextLabel")
		rDesc.Size = UDim2.new(1, -20, 0, 32)
		rDesc.Position = UDim2.fromOffset(12, 32)
		rDesc.BackgroundTransparency = 1
		rDesc.TextXAlignment = Enum.TextXAlignment.Left
		rDesc.TextWrapped = true
		rDesc.Font = Enum.Font.Gotham
		rDesc.TextSize = 11
		rDesc.TextColor3 = Color3.fromRGB(178, 196, 232)
		rDesc.Text = tostring(relic.fields.desc or "")
		rDesc.ZIndex = 43
		rDesc.Parent = card

		local actBtn = Instance.new("TextButton")
		actBtn.Size = UDim2.new(1, -24, 0, 30)
		actBtn.Position = UDim2.fromOffset(12, 68)
		actBtn.Font = Enum.Font.GothamBold
		actBtn.TextSize = 13
		actBtn.ZIndex = 43
		if owned then
			actBtn.BackgroundColor3 = Color3.fromRGB(58, 34, 72)
			actBtn.TextColor3 = Color3.fromRGB(255, 206, 138)
			actBtn.Text = string.format("✓ 已装备 · 拆解返还 %d 币 + 1 星尘", refund)
		else
			actBtn.BackgroundColor3 = if currentGold >= cost
				then Color3.fromRGB(0, 192, 235)
				else Color3.fromRGB(36, 42, 68)
			actBtn.TextColor3 = if currentGold >= cost
				then Color3.fromRGB(10, 14, 26)
				else Color3.fromRGB(140, 152, 184)
			actBtn.Text = string.format("购买装备 · 🪙 %d", cost)
		end
		actBtn.Parent = card
		addCorner(actBtn, 8)
		relicActionButtons[relic.id] = actBtn

		actBtn.MouseButton1Click:Connect(function()
			if ownedRelicsSet[relic.id] then
				DismantleRelicRemote:FireServer(relic.id)
			else
				BuyRelicRemote:FireServer(relic.id)
			end
		end)
	end
end

workshopBtn.MouseButton1Click:Connect(function()
	rebuildRelicWorkshopButtons()
	workshopModal.Visible = true
end)

startBtn.MouseButton1Click:Connect(function()
	workshopModal.Visible = false
	StartRunRemote:FireServer(selectedPackId)
end)

-- ============================================================================
-- 4. IN-RUN MINIMAL CHASE HUD (De-Spreadsheet Top Bar + Mobile Lane Tap)
-- ============================================================================
local runTopBar = Instance.new("Frame")
runTopBar.Name = "RunTopBar"
runTopBar.AnchorPoint = Vector2.new(0.5, 0)
runTopBar.Position = UDim2.new(0.5, 0, 0.025, 0)
runTopBar.Size = UDim2.fromOffset(760, 56)
runTopBar.BackgroundColor3 = Color3.fromRGB(10, 14, 30)
runTopBar.BackgroundTransparency = 0.2
runTopBar.Visible = false
runTopBar.ZIndex = 15
runTopBar.Parent = screenGui
addCorner(runTopBar, 14)
addStroke(runTopBar, Color3.fromRGB(0, 212, 255), 1.5, 0.35)

local zoneLabel = Instance.new("TextLabel")
zoneLabel.Size = UDim2.fromOffset(220, 24)
zoneLabel.Position = UDim2.fromOffset(14, 7)
zoneLabel.BackgroundTransparency = 1
zoneLabel.TextXAlignment = Enum.TextXAlignment.Left
zoneLabel.Font = Enum.Font.GothamBlack
zoneLabel.TextSize = 14
zoneLabel.TextColor3 = Color3.fromRGB(125, 245, 255)
zoneLabel.Text = "ZONE 1 · 霓虹神殿"
zoneLabel.ZIndex = 16
zoneLabel.Parent = runTopBar

local progressLabel = Instance.new("TextLabel")
progressLabel.Size = UDim2.fromOffset(220, 18)
progressLabel.Position = UDim2.fromOffset(14, 32)
progressLabel.BackgroundTransparency = 1
progressLabel.TextXAlignment = Enum.TextXAlignment.Left
progressLabel.Font = Enum.Font.GothamMedium
progressLabel.TextSize = 12
progressLabel.TextColor3 = Color3.fromRGB(178, 198, 232)
progressLabel.Text = "破门 0/9  ·  0m"
progressLabel.ZIndex = 16
progressLabel.Parent = runTopBar

-- Center Chase Danger Meter
local chaseTrack = Instance.new("Frame")
chaseTrack.Size = UDim2.fromOffset(240, 14)
chaseTrack.Position = UDim2.fromOffset(252, 12)
chaseTrack.BackgroundColor3 = Color3.fromRGB(28, 34, 62)
chaseTrack.ZIndex = 16
chaseTrack.Parent = runTopBar
addCorner(chaseTrack, 7)

local chaseFill = Instance.new("Frame")
chaseFill.Size = UDim2.fromScale(0.6, 1)
chaseFill.BackgroundColor3 = Color3.fromRGB(0, 224, 255)
chaseFill.ZIndex = 17
chaseFill.Parent = chaseTrack
addCorner(chaseFill, 7)

local chaseLabel = Instance.new("TextLabel")
chaseLabel.Size = UDim2.fromOffset(240, 20)
chaseLabel.Position = UDim2.fromOffset(252, 30)
chaseLabel.BackgroundTransparency = 1
chaseLabel.Font = Enum.Font.GothamBold
chaseLabel.TextSize = 12
chaseLabel.TextColor3 = Color3.fromRGB(255, 190, 125)
chaseLabel.Text = "👹 暗影巨兽距离：42m"
chaseLabel.ZIndex = 16
chaseLabel.Parent = runTopBar

-- Right Compact Stats
local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.fromOffset(195, 36)
statsLabel.Position = UDim2.fromOffset(505, 10)
statsLabel.BackgroundTransparency = 1
statsLabel.TextXAlignment = Enum.TextXAlignment.Right
statsLabel.Font = Enum.Font.GothamBold
statsLabel.TextSize = 14
statsLabel.TextColor3 = Color3.fromRGB(255, 224, 112)
statsLabel.Text = "🔥 x0  🛡️ 0  🪙 120"
statsLabel.ZIndex = 16
statsLabel.Parent = runTopBar

local abortBtn = Instance.new("TextButton")
abortBtn.Size = UDim2.fromOffset(44, 34)
abortBtn.Position = UDim2.new(1, -54, 0, 11)
abortBtn.BackgroundColor3 = Color3.fromRGB(54, 28, 44)
abortBtn.TextColor3 = Color3.fromRGB(255, 155, 168)
abortBtn.Font = Enum.Font.GothamBold
abortBtn.TextSize = 12
abortBtn.Text = "退出"
abortBtn.ZIndex = 16
abortBtn.Parent = runTopBar
addCorner(abortBtn, 8)
abortBtn.MouseButton1Click:Connect(function()
	AbortRunRemote:FireServer()
end)

-- Mobile-Friendly Subtle Lane Shift Controls (left/right/jump)
local mobileBar = Instance.new("Frame")
mobileBar.Size = UDim2.fromScale(1, 0.14)
mobileBar.Position = UDim2.fromScale(0, 0.82)
mobileBar.BackgroundTransparency = 1
mobileBar.Visible = false
mobileBar.ZIndex = 12
mobileBar.Parent = screenGui

local function makeLaneBtn(text: string, pos: UDim2, delta: number)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(66, 54)
	b.Position = pos
	b.BackgroundColor3 = Color3.fromRGB(14, 20, 42)
	b.BackgroundTransparency = 0.25
	b.TextColor3 = Color3.fromRGB(130, 245, 255)
	b.Font = Enum.Font.GothamBlack
	b.TextSize = 22
	b.Text = text
	b.ZIndex = 13
	b.Parent = mobileBar
	addCorner(b, 14)
	addStroke(b, Color3.fromRGB(0, 210, 255), 1.5, 0.4)
	b.MouseButton1Click:Connect(function()
		if laneEvent then
			laneEvent:Fire(delta)
		end
	end)
end

makeLaneBtn("◀", UDim2.new(0, 22, 0.2, 0), -1)
makeLaneBtn("▶", UDim2.new(0, 98, 0.2, 0), 1)
makeLaneBtn("▲", UDim2.new(1, -88, 0.2, 0), 0)

-- ============================================================================
-- 5. INTERACTIVE 3-TO-5-NODE CAPTCHA RUNE CHAIN PAD (Swipe + Tap Dual Mode!)
-- ============================================================================
local captchaPad = Instance.new("Frame")
captchaPad.Name = "CaptchaPad"
captchaPad.AnchorPoint = Vector2.new(0.5, 1)
captchaPad.Position = UDim2.new(0.5, 0, 0.96, 0)
captchaPad.Size = UDim2.fromOffset(680, 268)
captchaPad.BackgroundColor3 = Color3.fromRGB(10, 14, 30)
captchaPad.BackgroundTransparency = 0.08
captchaPad.Visible = false
captchaPad.ZIndex = 20
captchaPad.Parent = screenGui
addCorner(captchaPad, 20)
local captchaStroke = addStroke(captchaPad, Color3.fromRGB(0, 232, 255), 2.5, 0.05)

-- Timer bar along very top of CAPTCHA pad
local timerTrack = Instance.new("Frame")
timerTrack.Size = UDim2.new(1, -28, 0, 8)
timerTrack.Position = UDim2.fromOffset(14, 12)
timerTrack.BackgroundColor3 = Color3.fromRGB(28, 34, 62)
timerTrack.ZIndex = 21
timerTrack.Parent = captchaPad
addCorner(timerTrack, 4)

local timerFill = Instance.new("Frame")
timerFill.Size = UDim2.fromScale(1, 1)
timerFill.BackgroundColor3 = Color3.fromRGB(0, 236, 255)
timerFill.ZIndex = 22
timerFill.Parent = timerTrack
addCorner(timerFill, 4)

local gateElemBadge = Instance.new("TextLabel")
gateElemBadge.Size = UDim2.fromOffset(168, 26)
gateElemBadge.Position = UDim2.fromOffset(16, 28)
gateElemBadge.BackgroundColor3 = Color3.fromRGB(20, 36, 66)
gateElemBadge.TextColor3 = Color3.fromRGB(130, 246, 255)
gateElemBadge.Font = Enum.Font.GothamBlack
gateElemBadge.TextSize = 13
gateElemBadge.Text = "⚡ 雷电 · 3连线"
gateElemBadge.ZIndex = 22
gateElemBadge.Parent = captchaPad
addCorner(gateElemBadge, 8)

local gatePromptLabel = Instance.new("TextLabel")
gatePromptLabel.Size = UDim2.new(1, -206, 0, 28)
gatePromptLabel.Position = UDim2.fromOffset(192, 27)
gatePromptLabel.BackgroundTransparency = 1
gatePromptLabel.TextXAlignment = Enum.TextXAlignment.Left
gatePromptLabel.Font = Enum.Font.GothamBold
gatePromptLabel.TextSize = 16
gatePromptLabel.TextColor3 = Color3.fromRGB(246, 249, 255)
gatePromptLabel.Text = ""
gatePromptLabel.TextTruncate = Enum.TextTruncate.AtEnd
gatePromptLabel.ZIndex = 22
gatePromptLabel.Parent = captchaPad

-- Live selected chain preview strip
local previewStrip = Instance.new("TextLabel")
previewStrip.Size = UDim2.new(1, -130, 0, 26)
previewStrip.Position = UDim2.fromOffset(18, 60)
previewStrip.BackgroundColor3 = Color3.fromRGB(16, 22, 46)
previewStrip.TextColor3 = Color3.fromRGB(165, 245, 255)
previewStrip.Font = Enum.Font.GothamBold
previewStrip.TextSize = 14
previewStrip.Text = "按住拖拽一笔划连线，或依次点击词块（自动提交）"
previewStrip.ZIndex = 22
previewStrip.Parent = captchaPad
addCorner(previewStrip, 8)

local clearBtn = Instance.new("TextButton")
clearBtn.Size = UDim2.fromOffset(96, 26)
clearBtn.Position = UDim2.new(1, -110, 0, 60)
clearBtn.BackgroundColor3 = Color3.fromRGB(48, 34, 72)
clearBtn.TextColor3 = Color3.fromRGB(245, 210, 255)
clearBtn.Font = Enum.Font.GothamBold
clearBtn.TextSize = 12
clearBtn.Text = "↺ 重连"
clearBtn.ZIndex = 22
clearBtn.Parent = captchaPad
addCorner(clearBtn, 8)

-- Pattern canvas containing live neon beams + interactive rune nodes
local patternCanvas = Instance.new("Frame")
patternCanvas.Name = "PatternCanvas"
patternCanvas.Size = UDim2.new(1, -32, 0, 166)
patternCanvas.Position = UDim2.fromOffset(16, 92)
patternCanvas.BackgroundTransparency = 1
patternCanvas.ZIndex = 21
patternCanvas.Parent = captchaPad

local beamsLayer = Instance.new("Frame")
beamsLayer.Name = "Beams"
beamsLayer.Size = UDim2.fromScale(1, 1)
beamsLayer.BackgroundTransparency = 1
beamsLayer.BorderSizePixel = 0
beamsLayer.ZIndex = 23
beamsLayer.Parent = patternCanvas

local function clearConnectorBeams()
	for _, line in ipairs(connectorLines) do
		line:Destroy()
	end
	table.clear(connectorLines)
end

local function redrawCaptchaVisuals()
	clearConnectorBeams()

	-- Build quick index -> order map
	local orderOf: { [number]: number } = {}
	local previewParts: { string } = {}
	for step, nodeIdx in ipairs(selectedIndices) do
		orderOf[nodeIdx] = step
		local rec = nodeButtons[nodeIdx]
		if rec then
			table.insert(previewParts, rec.text)
		end
	end

	for idx, rec in ipairs(nodeButtons) do
		local step = orderOf[idx]
		if step then
			rec.btn.BackgroundColor3 = Color3.fromRGB(24, 56, 92)
			rec.stroke.Color = activeGateColor
			rec.stroke.Thickness = 3
			rec.badge.Visible = true
			rec.badge.Text = tostring(step)
		else
			rec.btn.BackgroundColor3 = Color3.fromRGB(20, 26, 52)
			rec.stroke.Color = Color3.fromRGB(78, 92, 142)
			rec.stroke.Thickness = 1.6
			rec.badge.Visible = false
		end
	end

	-- Draw live glowing neon connector beams in local patternCanvas space (immune to UIScale)
	for i = 1, #selectedIndices - 1 do
		local a = nodeButtons[selectedIndices[i]]
		local b = nodeButtons[selectedIndices[i + 1]]
		if a and b then
			local p1 = Vector2.new(
				a.btn.Position.X.Offset + a.btn.Size.X.Offset * 0.5,
				a.btn.Position.Y.Offset + a.btn.Size.Y.Offset * 0.5
			)
			local p2 = Vector2.new(
				b.btn.Position.X.Offset + b.btn.Size.X.Offset * 0.5,
				b.btn.Position.Y.Offset + b.btn.Size.Y.Offset * 0.5
			)
			local diff = p2 - p1
			local dist = diff.Magnitude
			local mid = (p1 + p2) * 0.5
			local angle = math.deg(math.atan2(diff.Y, diff.X))

			local beam = Instance.new("Frame")
			beam.AnchorPoint = Vector2.new(0.5, 0.5)
			beam.Position = UDim2.fromOffset(mid.X, mid.Y)
			beam.Size = UDim2.fromOffset(dist, 6)
			beam.Rotation = angle
			beam.BackgroundColor3 = activeGateColor
			beam.BorderSizePixel = 0
			beam.ZIndex = 23
			beam.Parent = beamsLayer
			addCorner(beam, 3)
			table.insert(connectorLines, beam)
		end
	end

	if #previewParts > 0 then
		previewStrip.Text = string.format("已连 (%d/%d)：%s", #previewParts, activeChainLen, table.concat(previewParts, "  →  "))
	else
		previewStrip.Text = string.format("请连出 %d 个正确符文（支持一笔划拖拽或依次点击）", activeChainLen)
	end
end

local function submitCurrentChain()
	if not activeGateNonce then
		return
	end
	local chain: { string } = {}
	for _, idx in ipairs(selectedIndices) do
		local rec = nodeButtons[idx]
		if rec then
			table.insert(chain, rec.text)
		end
	end
	local nonceToSend = activeGateNonce
	activeGateNonce = nil
	isDraggingChain = false
	captchaPad.Visible = false
	SubmitChainRemote:FireServer({
		nonce = nonceToSend,
		chain = chain,
	})
end

local function selectNodeIndex(idx: number)
	if not activeGateNonce then
		return
	end
	-- If tapping the last selected node (not dragging), pop it for easy undo
	if not isDraggingChain and #selectedIndices > 0 and selectedIndices[#selectedIndices] == idx then
		table.remove(selectedIndices)
		redrawCaptchaVisuals()
		return
	end
	-- Ignore duplicates
	for _, existing in ipairs(selectedIndices) do
		if existing == idx then
			return
		end
	end
	table.insert(selectedIndices, idx)
	redrawCaptchaVisuals()

	if #selectedIndices >= activeChainLen then
		task.delay(0.08, function()
			if activeGateNonce and #selectedIndices >= activeChainLen then
				submitCurrentChain()
			end
		end)
	end
end

clearBtn.MouseButton1Click:Connect(function()
	table.clear(selectedIndices)
	isDraggingChain = false
	redrawCaptchaVisuals()
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		isDraggingChain = false
	end
end)

local function openCaptchaPad(data: any)
	-- Clear old nodes
	for _, rec in ipairs(nodeButtons) do
		rec.btn:Destroy()
	end
	table.clear(nodeButtons)
	table.clear(selectedIndices)
	clearConnectorBeams()
	isDraggingChain = false

	local theme = NexoConfig.getElementTheme(tostring(data.element or "astral"))
	activeGateColor = rgb(theme.color)
	activeGateNonce = tostring(data.nonce)
	activeChainLen = math.max(1, tonumber(data.chainLen) or 3)
	activeGateDuration = math.max(2, tonumber(data.timeLimit) or 9)
	activeGateDeadline = os.clock() + activeGateDuration

	captchaStroke.Color = activeGateColor
	timerFill.BackgroundColor3 = activeGateColor
	gateElemBadge.Text = string.format("%s · %d连线", theme.label, activeChainLen)
	gateElemBadge.TextColor3 = rgb(theme.accent)
	gatePromptLabel.Text = tostring(data.prompt or "")

	local nodes: { string } = data.nodes or {}
	local totalNodes = #nodes
	local cols = if totalNodes <= 4 then 2 else 3
	local rows = math.ceil(totalNodes / cols)
	local cellW = math.floor((648 - (cols - 1) * 18) / cols)
	local cellH = if rows <= 2 then 70 else 48

	for i = 1, totalNodes do
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local xPos = col * (cellW + 18)
		local yPos = row * (cellH + 16) + 6

		local btn = Instance.new("TextButton")
		btn.Name = "RuneNode_" .. tostring(i)
		btn.Size = UDim2.fromOffset(cellW, cellH)
		btn.Position = UDim2.fromOffset(xPos, yPos)
		btn.BackgroundColor3 = Color3.fromRGB(20, 26, 52)
		btn.TextColor3 = Color3.fromRGB(246, 250, 255)
		btn.Font = Enum.Font.GothamBlack
		btn.TextSize = 20
		btn.TextScaled = false
		btn.TextWrapped = true
		btn.Text = tostring(nodes[i])
		btn.AutoButtonColor = false
		btn.ZIndex = 25
		btn.Parent = patternCanvas
		addCorner(btn, 14)
		local stroke = addStroke(btn, Color3.fromRGB(78, 92, 142), 1.6, 0)

		local badge = Instance.new("TextLabel")
		badge.Size = UDim2.fromOffset(26, 26)
		badge.Position = UDim2.fromOffset(8, 8)
		badge.BackgroundColor3 = activeGateColor
		badge.TextColor3 = Color3.fromRGB(10, 14, 28)
		badge.Font = Enum.Font.GothamBlack
		badge.TextSize = 14
		badge.Visible = false
		badge.ZIndex = 26
		badge.Parent = btn
		addCorner(badge, 13)

		table.insert(nodeButtons, {
			btn = btn,
			text = tostring(nodes[i]),
			badge = badge,
			stroke = stroke,
		})

		-- Dual Input: Press starts drag-chain AND selects node; entering another node while holding chains it!
		btn.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				selectNodeIndex(i)
				isDraggingChain = true
			end
		end)

		btn.MouseEnter:Connect(function()
			if isDraggingChain then
				selectNodeIndex(i)
			end
		end)
	end

	captchaPad.Visible = true
	captchaPad.Position = UDim2.new(0.5, 0, 1.05, 0)
	TweenService:Create(captchaPad, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0.96, 0),
	}):Play()

	redrawCaptchaVisuals()
end

-- Support touch drag across nodes smoothly on mobile screens
UserInputService.InputChanged:Connect(function(input: InputObject)
	if not isDraggingChain or not activeGateNonce then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement then
		local pos = input.Position
		for i, rec in ipairs(nodeButtons) do
			local ap = rec.btn.AbsolutePosition
			local as = rec.btn.AbsoluteSize
			if pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then
				selectNodeIndex(i)
				break
			end
		end
	end
end)

-- ============================================================================
-- 6. POST-RUN SETTLEMENT & MISTAKE REVIEW CARD (逃亡战报与错题本)
-- ============================================================================
local summaryModal = Instance.new("Frame")
summaryModal.Name = "SummaryModal"
summaryModal.AnchorPoint = Vector2.new(0.5, 0.5)
summaryModal.Position = UDim2.fromScale(0.5, 0.5)
summaryModal.Size = UDim2.fromOffset(680, 470)
summaryModal.BackgroundColor3 = Color3.fromRGB(11, 15, 34)
summaryModal.BackgroundTransparency = 0.04
summaryModal.Visible = false
summaryModal.ZIndex = 45
summaryModal.Parent = screenGui
addCorner(summaryModal, 20)
local summaryStroke = addStroke(summaryModal, Color3.fromRGB(0, 232, 255), 2.5, 0.1)

local sumHeader = Instance.new("TextLabel")
sumHeader.Size = UDim2.new(1, -40, 0, 40)
sumHeader.Position = UDim2.fromOffset(20, 16)
sumHeader.BackgroundTransparency = 1
sumHeader.Font = Enum.Font.GothamBlack
sumHeader.TextSize = 24
sumHeader.TextColor3 = Color3.fromRGB(130, 246, 255)
sumHeader.Text = "✨ 逃出生天！"
sumHeader.ZIndex = 46
sumHeader.Parent = summaryModal

local sumStats = Instance.new("TextLabel")
sumStats.Size = UDim2.new(1, -40, 0, 32)
sumStats.Position = UDim2.fromOffset(20, 60)
sumStats.BackgroundColor3 = Color3.fromRGB(18, 26, 52)
sumStats.TextColor3 = Color3.fromRGB(240, 246, 255)
sumStats.Font = Enum.Font.GothamBold
sumStats.TextSize = 15
sumStats.Text = ""
sumStats.ZIndex = 46
sumStats.Parent = summaryModal
addCorner(sumStats, 10)

local reviewHeading = Instance.new("TextLabel")
reviewHeading.Size = UDim2.new(1, -40, 0, 24)
reviewHeading.Position = UDim2.fromOffset(20, 102)
reviewHeading.BackgroundTransparency = 1
reviewHeading.TextXAlignment = Enum.TextXAlignment.Left
reviewHeading.Font = Enum.Font.GothamBold
reviewHeading.TextSize = 14
reviewHeading.TextColor3 = Color3.fromRGB(255, 204, 128)
reviewHeading.Text = "📖 本局逃亡错题回放卡"
reviewHeading.ZIndex = 46
reviewHeading.Parent = summaryModal

local reviewScroll = Instance.new("ScrollingFrame")
reviewScroll.Size = UDim2.new(1, -40, 0, 252)
reviewScroll.Position = UDim2.fromOffset(20, 130)
reviewScroll.BackgroundColor3 = Color3.fromRGB(16, 20, 42)
reviewScroll.BorderSizePixel = 0
reviewScroll.ScrollBarThickness = 6
reviewScroll.CanvasSize = UDim2.fromOffset(0, 260)
reviewScroll.ZIndex = 46
reviewScroll.Parent = summaryModal
addCorner(reviewScroll, 12)

local reviewLayout = Instance.new("UIListLayout")
reviewLayout.Padding = UDim.new(0, 8)
reviewLayout.Parent = reviewScroll

local reviewPad = Instance.new("UIPadding")
reviewPad.PaddingTop = UDim.new(0, 10)
reviewPad.PaddingLeft = UDim.new(0, 12)
reviewPad.PaddingRight = UDim.new(0, 12)
reviewPad.Parent = reviewScroll

local replayBtn = Instance.new("TextButton")
replayBtn.Size = UDim2.fromOffset(310, 50)
replayBtn.Position = UDim2.fromOffset(20, 400)
replayBtn.BackgroundColor3 = Color3.fromRGB(0, 206, 242)
replayBtn.TextColor3 = Color3.fromRGB(10, 14, 28)
replayBtn.Font = Enum.Font.GothamBlack
replayBtn.TextSize = 18
replayBtn.Text = "▶ 再逃一局"
replayBtn.ZIndex = 46
replayBtn.Parent = summaryModal
addCorner(replayBtn, 12)

local backLobbyBtn = Instance.new("TextButton")
backLobbyBtn.Size = UDim2.fromOffset(310, 50)
backLobbyBtn.Position = UDim2.fromOffset(350, 400)
backLobbyBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 76)
backLobbyBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
backLobbyBtn.Font = Enum.Font.GothamBold
backLobbyBtn.TextSize = 16
backLobbyBtn.Text = "📚 返回大厅 / 切换题库"
backLobbyBtn.ZIndex = 46
backLobbyBtn.Parent = summaryModal
addCorner(backLobbyBtn, 12)

replayBtn.MouseButton1Click:Connect(function()
	summaryModal.Visible = false
	StartRunRemote:FireServer(selectedPackId)
end)

backLobbyBtn.MouseButton1Click:Connect(function()
	summaryModal.Visible = false
	lobbyPanel.Visible = true
end)

-- ============================================================================
-- 7. REMOTE EVENT BINDINGS & LIVE TIMER ANIMATION
-- ============================================================================
ShopSyncRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	currentGold = tonumber(data.gold) or currentGold
	currentDust = tonumber(data.dust) or currentDust
	if type(data.selectedPack) == "string" then
		selectedPackId = data.selectedPack
		refreshPackCardStyles()
	end
	table.clear(ownedRelicsSet)
	if type(data.ownedRelics) == "table" then
		for _, id in ipairs(data.ownedRelics) do
			ownedRelicsSet[tostring(id)] = true
		end
	end
	lobbyGoldLabel.Text = string.format("🪙 %d 符文币  ·  ✨ %d 星尘", currentGold, currentDust)
	if workshopModal.Visible then
		rebuildRelicWorkshopButtons()
	end
	if type(data.toast) == "string" and #data.toast > 0 then
		showBanner(data.toast, "Kirino Go E03 服务端校验通过", Color3.fromRGB(165, 245, 255), 2.2)
	end
end)

ZoneBannerRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	local z = tonumber(data.zone) or 1
	local col = if z == 4
		then Color3.fromRGB(224, 150, 255)
		elseif z == 3 then Color3.fromRGB(255, 134, 82)
		else Color3.fromRGB(115, 242, 255)
	showBanner(tostring(data.title or ""), tostring(data.dialogue or ""), col, 2.8)
end)

HudSyncRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	if data.running then
		inRun = true
		lobbyPanel.Visible = false
		summaryModal.Visible = false
		workshopModal.Visible = false
		runTopBar.Visible = true
		mobileBar.Visible = not captchaPad.Visible

		local zone = math.clamp(tonumber(data.zone) or 1, 1, 4)
		local zTheme = (NexoConfig.ZONE_THEMES :: any)[zone]
		zoneLabel.Text = zTheme.name
		zoneLabel.TextColor3 = rgb(zTheme.railColor)
		progressLabel.Text = string.format(
			"破门 %d/%d  ·  %dm",
			tonumber(data.gatesBroken) or 0,
			tonumber(data.totalMainGates) or 9,
			tonumber(data.distance) or 0
		)

		local gap = tonumber(data.hunterGap) or 40
		local ratio = math.clamp(gap / NexoConfig.MAX_HUNTER_GAP, 0.04, 1)
		chaseFill.Size = UDim2.fromScale(ratio, 1)
		if gap < 16 then
			chaseFill.BackgroundColor3 = Color3.fromRGB(255, 58, 92)
			chaseLabel.TextColor3 = Color3.fromRGB(255, 108, 126)
			chaseLabel.Text = string.format("⚠️ 巨兽逼近！%.0fm", gap)
		else
			chaseFill.BackgroundColor3 = Color3.fromRGB(0, 224, 255)
			chaseLabel.TextColor3 = Color3.fromRGB(226, 236, 255)
			chaseLabel.Text = string.format("👹 暗影巨兽距离：%.0fm", gap)
		end

		statsLabel.Text = string.format(
			"🔥 x%d  🛡️ %d  🪙 %d",
			tonumber(data.combo) or 0,
			tonumber(data.shields) or 0,
			tonumber(data.gold) or currentGold
		)
	end
end)

GatePromptRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	mobileBar.Visible = false
	openCaptchaPad(data)
end)

GateResultRemote.OnClientEvent:Connect(function(res: any)
	if type(res) ~= "table" then
		return
	end
	activeGateNonce = nil
	captchaPad.Visible = false
	if inRun then
		mobileBar.Visible = true
	end

	if res.correct then
		local multStr = if (tonumber(res.elementMultiplier) or 1) > 1.05
			then string.format(" · 元素克制 %.2fx!", tonumber(res.elementMultiplier))
			else ""
		showBanner(
			string.format("⚡ 破门极速冲刺！COMBO x%d%s", tonumber(res.combo) or 1, multStr),
			string.format("+%d 符文币  ·  冲击波震退巨兽 %dm", tonumber(res.goldEarned) or 0, math.round(tonumber(res.knockback) or 20)),
			Color3.fromRGB(92, 252, 212),
			2.1
		)
	else
		-- Brief crimson danger pulse
		dangerFlash.BackgroundTransparency = 0.68
		TweenService:Create(dangerFlash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()

		local expectedStr = if type(res.expectedChain) == "table" then table.concat(res.expectedChain, " → ") else ""
		local title = if res.shieldUsed
			then "🛡️ 语源护盾触发！免受减速"
			elseif res.timedOut then "⏱️ 连线超时！暗影巨兽扑近！"
			else "✖ 连线失误！巨兽距离拉近！"
		showBanner(
			title,
			"正确连线：" .. expectedStr,
			if res.shieldUsed then Color3.fromRGB(255, 224, 110) else Color3.fromRGB(255, 96, 116),
			2.8
		)
	end
end)

RunEndedRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	inRun = false
	activeGateNonce = nil
	captchaPad.Visible = false
	runTopBar.Visible = false
	mobileBar.Visible = false
	lobbyPanel.Visible = false

	local outcome = tostring(data.outcome or "caught")
	if outcome == "true_ending" then
		sumHeader.Text = "🏆 隐藏真结局 · 突破星穹语源圣殿！"
		sumHeader.TextColor3 = Color3.fromRGB(234, 178, 255)
		summaryStroke.Color = Color3.fromRGB(214, 130, 255)
	elseif outcome == "escaped" then
		sumHeader.Text = "✨ 逃出生天 · 成功突破深渊断桥！"
		sumHeader.TextColor3 = Color3.fromRGB(110, 252, 210)
		summaryStroke.Color = Color3.fromRGB(80, 240, 198)
	elseif outcome == "aborted" then
		lobbyPanel.Visible = true
		return
	else
		sumHeader.Text = "💀 被暗影巨兽吞噬 · 差一点就逃掉了！"
		sumHeader.TextColor3 = Color3.fromRGB(255, 108, 126)
		summaryStroke.Color = Color3.fromRGB(255, 76, 102)
	end

	sumStats.Text = string.format(
		"破门 %d/%d  ·  正确率 %d%%  ·  最高连击 x%d  ·  本局 +%d 🪙",
		tonumber(data.gatesBroken) or 0,
		tonumber(data.gatesAttempted) or 0,
		tonumber(data.accuracy) or 0,
		tonumber(data.maxCombo) or 0,
		tonumber(data.goldEarned) or 0
	)

	-- Populate Mistake Review Card
	for _, child in ipairs(reviewScroll:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local mistakes: { any } = data.mistakes or {}
	if #mistakes == 0 then
		local perfect = Instance.new("TextLabel")
		perfect.Size = UDim2.new(1, -16, 0, 72)
		perfect.BackgroundTransparency = 1
		perfect.Font = Enum.Font.GothamBlack
		perfect.TextSize = 20
		perfect.TextColor3 = Color3.fromRGB(122, 252, 206)
		perfect.Text = "🎉 零失误通关！本局所有知识连线 100% 精准破门！"
		perfect.ZIndex = 47
		perfect.Parent = reviewScroll
		reviewScroll.CanvasSize = UDim2.fromOffset(0, 96)
	else
		for idx, m in ipairs(mistakes) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -12, 0, 78)
			row.BackgroundColor3 = Color3.fromRGB(24, 30, 58)
			row.ZIndex = 47
			row.Parent = reviewScroll
			addCorner(row, 10)

			local qLbl = Instance.new("TextLabel")
			qLbl.Size = UDim2.new(1, -16, 0, 22)
			qLbl.Position = UDim2.fromOffset(10, 6)
			qLbl.BackgroundTransparency = 1
			qLbl.TextXAlignment = Enum.TextXAlignment.Left
			qLbl.Font = Enum.Font.GothamBold
			qLbl.TextSize = 13
			qLbl.TextColor3 = Color3.fromRGB(245, 248, 255)
			qLbl.Text = string.format("%d. %s", idx, tostring(m.prompt or ""))
			qLbl.TextTruncate = Enum.TextTruncate.AtEnd
			qLbl.ZIndex = 48
			qLbl.Parent = row

			local ansLbl = Instance.new("TextLabel")
			ansLbl.Size = UDim2.new(1, -16, 0, 20)
			ansLbl.Position = UDim2.fromOffset(10, 28)
			ansLbl.BackgroundTransparency = 1
			ansLbl.TextXAlignment = Enum.TextXAlignment.Left
			ansLbl.Font = Enum.Font.GothamBold
			ansLbl.TextSize = 12
			ansLbl.TextColor3 = Color3.fromRGB(115, 252, 205)
			local expStr = if type(m.expected) == "table" then table.concat(m.expected, " → ") else ""
			ansLbl.Text = "✅ 正确连线：" .. expStr
			ansLbl.ZIndex = 48
			ansLbl.Parent = row

			local hintLbl = Instance.new("TextLabel")
			hintLbl.Size = UDim2.new(1, -16, 0, 24)
			hintLbl.Position = UDim2.fromOffset(10, 49)
			hintLbl.BackgroundTransparency = 1
			hintLbl.TextXAlignment = Enum.TextXAlignment.Left
			hintLbl.TextWrapped = true
			hintLbl.Font = Enum.Font.Gotham
			hintLbl.TextSize = 11
			hintLbl.TextColor3 = Color3.fromRGB(255, 212, 138)
			hintLbl.Text = "💡 " .. tostring(m.hint or "")
			hintLbl.ZIndex = 48
			hintLbl.Parent = row
		end
		reviewScroll.CanvasSize = UDim2.fromOffset(0, #mistakes * 88 + 20)
	end

	summaryModal.Visible = true
end)

-- Animate CAPTCHA countdown bar at 60fps
RunService.RenderStepped:Connect(function()
	if activeGateNonce and captchaPad.Visible then
		local remain = math.max(0, activeGateDeadline - os.clock())
		local frac = math.clamp(remain / activeGateDuration, 0, 1)
		timerFill.Size = UDim2.fromScale(frac, 1)
		if frac < 0.28 then
			timerFill.BackgroundColor3 = Color3.fromRGB(255, 68, 96)
		else
			timerFill.BackgroundColor3 = activeGateColor
		end
	end
end)

print("[NexoClient] NexoHud ready — De-spreadsheet Neon UI & 3-to-5-Node CAPTCHA Pad initialized")
