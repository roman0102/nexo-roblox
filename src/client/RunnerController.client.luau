--!strict
-- RunnerController.client.luau — Smooth 60fps Temple-Run 3-Lane Movement, Chase Camera,
-- Chasing 3D Shadow Titan & Neon Gate Shatter VFX (Client-Only, Read-Only KirinoDB).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer

-- Safe WaitForChild with timeout (prevents infinite yield warnings in Studio Output)
local KirinoData = ReplicatedStorage:WaitForChild("KirinoData", 10)
assert(KirinoData, "[NexoClient] ReplicatedStorage.KirinoData missing — verify Rojo mount!")
local KirinoDB = require(KirinoData:WaitForChild("KirinoDB") :: ModuleScript)
local NexoConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NexoConfig") :: ModuleScript)
local Remotes = ReplicatedStorage:WaitForChild("NexoRemotes", 10)
assert(Remotes, "[NexoClient] ReplicatedStorage.NexoRemotes missing!")

local HudSyncRemote = Remotes:WaitForChild("HudSync") :: RemoteEvent
local GateResultRemote = Remotes:WaitForChild("GateResult") :: RemoteEvent
local RunEndedRemote = Remotes:WaitForChild("RunEnded") :: RemoteEvent
local ReportPickupRemote = Remotes:WaitForChild("ReportPickup") :: RemoteEvent

-- Optional shared lane-switch BindableEvent for mobile HUD tap buttons
local laneEvent = Instance.new("BindableEvent")
laneEvent.Name = "NexoLaneShift"
laneEvent.Parent = script.Parent

-- Runtime State
local isRunning = false
local laneIndex = 2 -- 1 = Left (-9), 2 = Center (0), 3 = Right (+9)
local currentX = 0
local currentZ = NexoConfig.TRACK_START_Z
local targetServerZ = NexoConfig.TRACK_START_Z
local currentSpeed = NexoConfig.BASE_RUN_SPEED
local hunterGap = NexoConfig.START_HUNTER_GAP
local isBulletTime = false
local isJumping = false
local jumpVelocity = 0
local jumpOffsetY = 0
local cameraFovTarget = 74
local cameraShake = 0
local tiltAngle = 0
local runTime = 0

local localVfxFolder: Folder? = nil
local titanModel: Model? = nil
local titanCore: BasePart? = nil
local collectibles: { { part: BasePart, kind: string, lane: number, z: number, collected: boolean } } = {}

local function rgb(arr: { number }): Color3
	return Color3.fromRGB(arr[1], arr[2], arr[3])
end

local function clearLocalVfx()
	if localVfxFolder then
		localVfxFolder:Destroy()
		localVfxFolder = nil
	end
	titanModel = nil
	titanCore = nil
	table.clear(collectibles)
end

local function restoreAllGateFields()
	local temple = Workspace:FindFirstChild("NexoTemple")
	if not temple then
		return
	end
	local gates = temple:FindFirstChild("GateFrames")
	if not gates then
		return
	end
	for _, m in ipairs(gates:GetChildren()) do
		local field = m:FindFirstChild("LaserField") :: BasePart?
		if field then
			field.Transparency = 0.25
		end
	end
end

--- Builds the towering glowing 3D Shadow Titan pursuer behind the player!
local function spawnLocalShadowTitan(parent: Instance): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "NexoLocalTitan"
	model.Parent = parent

	local body = Instance.new("Part")
	body.Name = "TitanTorso"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(10, 11, 7)
	body.Color = Color3.fromRGB(18, 12, 30)
	body.Material = Enum.Material.Basalt
	body.Parent = model

	local core = Instance.new("Part")
	core.Name = "MagmaCore"
	core.Anchored = true
	core.CanCollide = false
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(5.2, 5.2, 5.2)
	core.Color = Color3.fromRGB(255, 62, 92)
	core.Material = Enum.Material.Neon
	core.Parent = model

	local coreLight = Instance.new("PointLight")
	coreLight.Color = Color3.fromRGB(255, 58, 92)
	coreLight.Range = 36
	coreLight.Brightness = 3.2
	coreLight.Parent = core

	local head = Instance.new("Part")
	head.Name = "TitanHead"
	head.Anchored = true
	head.CanCollide = false
	head.Size = Vector3.new(6.8, 5.5, 6.2)
	head.Color = Color3.fromRGB(24, 14, 42)
	head.Material = Enum.Material.Obsidian
	head.Parent = model

	for _, eyeSide in ipairs({ -1.7, 1.7 }) do
		local eye = Instance.new("Part")
		eye.Name = if eyeSide < 0 then "LeftEye" else "RightEye"
		eye.Anchored = true
		eye.CanCollide = false
		eye.Size = Vector3.new(1.5, 0.9, 0.8)
		eye.Color = Color3.fromRGB(255, 45, 70)
		eye.Material = Enum.Material.Neon
		eye.Parent = model
	end

	for _, hornSide in ipairs({ -3.6, 3.6 }) do
		local horn = Instance.new("Part")
		horn.Name = if hornSide < 0 then "LeftHorn" else "RightHorn"
		horn.Anchored = true
		horn.CanCollide = false
		horn.Size = Vector3.new(1.4, 5.6, 1.4)
		horn.Color = Color3.fromRGB(255, 92, 60)
		horn.Material = Enum.Material.Neon
		horn.Parent = model
	end

	local ember = Instance.new("ParticleEmitter")
	ember.Color = ColorSequence.new(Color3.fromRGB(255, 80, 90), Color3.fromRGB(160, 40, 255))
	ember.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) })
	ember.Lifetime = NumberRange.new(0.4, 0.9)
	ember.Rate = 38
	ember.Speed = NumberRange.new(4, 12)
	ember.SpreadAngle = Vector2.new(35, 35)
	ember.Parent = core

	model.PrimaryPart = body
	return model, core
end

local function updateTitanPose(zCenter: number, timeSec: number)
	if not titanModel or not titanCore then
		return
	end
	local y = NexoConfig.TRACK_Y
	local strideBob = math.sin(timeSec * 8.5) * 1.15
	local swayX = math.sin(timeSec * 4.2) * 1.8
	local basePos = Vector3.new(swayX, y + 7.5 + strideBob, zCenter)

	local torso = titanModel:FindFirstChild("TitanTorso") :: BasePart?
	local head = titanModel:FindFirstChild("TitanHead") :: BasePart?
	local leftEye = titanModel:FindFirstChild("LeftEye") :: BasePart?
	local rightEye = titanModel:FindFirstChild("RightEye") :: BasePart?
	local leftHorn = titanModel:FindFirstChild("LeftHorn") :: BasePart?
	local rightHorn = titanModel:FindFirstChild("RightHorn") :: BasePart?

	if torso then
		torso.CFrame = CFrame.new(basePos) * CFrame.Angles(math.rad(-8), 0, math.sin(timeSec * 4.2) * 0.08)
	end
	titanCore.CFrame = CFrame.new(basePos + Vector3.new(0, 0.2, -3.2)) * CFrame.Angles(timeSec * 2, timeSec * 3, 0)
	if head then
		head.CFrame = CFrame.new(basePos + Vector3.new(0, 7.6, -0.8))
	end
	if leftEye then
		leftEye.CFrame = CFrame.new(basePos + Vector3.new(-1.7, 8.0, -3.8))
	end
	if rightEye then
		rightEye.CFrame = CFrame.new(basePos + Vector3.new(1.7, 8.0, -3.8))
	end
	if leftHorn then
		leftHorn.CFrame = CFrame.new(basePos + Vector3.new(-3.8, 11.2, -0.5)) * CFrame.Angles(0, 0, math.rad(22))
	end
	if rightHorn then
		rightHorn.CFrame = CFrame.new(basePos + Vector3.new(3.8, 11.2, -0.5)) * CFrame.Angles(0, 0, math.rad(-22))
	end
end

--- Spawns spinning golden rune coins & dodgeable crimson laser hurdles between gates!
local function spawnLanePickups(parent: Instance)
	local y = NexoConfig.TRACK_Y
	for gateIdx = 0, 10 do
		local segStartZ = NexoConfig.TRACK_START_Z - gateIdx * NexoConfig.GATE_SPACING - 35
		-- 3 coin trails along a chosen lane
		local coinLane = (gateIdx % 3) + 1
		local laneX = NexoConfig.LANE_POSITIONS[coinLane]
		for c = 0, 2 do
			local cz = segStartZ - c * 18
			local coin = Instance.new("Part")
			coin.Name = "RuneCoin"
			coin.Anchored = true
			coin.CanCollide = false
			coin.Shape = Enum.PartType.Cylinder
			coin.Size = Vector3.new(0.6, 2.8, 2.8)
			coin.Color = Color3.fromRGB(255, 214, 72)
			coin.Material = Enum.Material.Neon
			coin.CFrame = CFrame.new(laneX, y + 3.0, cz)
			coin.Parent = parent
			table.insert(collectibles, {
				part = coin,
				kind = "coin",
				lane = coinLane,
				z = cz,
				collected = false,
			})
		end

		-- 1 dodgeable low crimson hurdle in a different lane
		local hurdleLane = ((gateIdx + 1) % 3) + 1
		local hurdleX = NexoConfig.LANE_POSITIONS[hurdleLane]
		local hz = segStartZ - 76
		local hurdle = Instance.new("Part")
		hurdle.Name = "LaserHurdle"
		hurdle.Anchored = true
		hurdle.CanCollide = false
		hurdle.Size = Vector3.new(7.4, 2.6, 1.4)
		hurdle.Color = Color3.fromRGB(255, 58, 92)
		hurdle.Material = Enum.Material.Neon
		hurdle.CFrame = CFrame.new(hurdleX, y + 1.4, hz)
		hurdle.Parent = parent
		table.insert(collectibles, {
			part = hurdle,
			kind = "hurdle",
			lane = hurdleLane,
			z = hz,
			collected = false,
		})
	end
end

--- Spectacular neon gate shatter + expanding shockwave ring when CAPTCHA chain succeeds!
local function playGateShatterVfx(gateIndex: number, gateZ: number)
	local temple = Workspace:FindFirstChild("NexoTemple")
	if temple then
		local gates = temple:FindFirstChild("GateFrames")
		if gates then
			local gModel = gates:FindFirstChild(string.format("Gate_%02d", gateIndex))
			if gModel then
				local field = gModel:FindFirstChild("LaserField") :: BasePart?
				if field then
					field.Transparency = 1
				end
			end
		end
	end

	local parent = localVfxFolder or Workspace
	local y = NexoConfig.TRACK_Y
	local burstColor = Color3.fromRGB(0, 240, 255)

	-- 12 neon shard bursts flying outward
	for i = 1, 12 do
		local shard = Instance.new("Part")
		shard.Anchored = true
		shard.CanCollide = false
		shard.Material = Enum.Material.Neon
		shard.Color = if i % 2 == 0 then burstColor else Color3.fromRGB(224, 155, 255)
		shard.Size = Vector3.new(2.2, 2.2, 0.8)
		local startPos = Vector3.new(math.random(-12, 12), y + math.random(3, 14), gateZ)
		shard.CFrame = CFrame.new(startPos)
		shard.Parent = parent

		local targetCF = CFrame.new(startPos + Vector3.new(math.random(-18, 18), math.random(4, 16), -math.random(18, 42)))
			* CFrame.Angles(math.random() * 5, math.random() * 5, math.random() * 5)
		local tw = TweenService:Create(
			shard,
			TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = targetCF, Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2) }
		)
		tw:Play()
		task.delay(0.7, function()
			if shard.Parent then
				shard:Destroy()
			end
		end)
	end

	-- Blue-gold shockwave ring blasting backward into the Shadow Titan!
	local ring = Instance.new("Part")
	ring.Anchored = true
	ring.CanCollide = false
	ring.Shape = Enum.PartType.Ball
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(115, 242, 255)
	ring.Transparency = 0.35
	ring.Size = Vector3.new(4, 4, 4)
	ring.CFrame = CFrame.new(currentX, y + 5, currentZ)
	ring.Parent = parent

	local rTween = TweenService:Create(
		ring,
		TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Size = Vector3.new(44, 44, 44), Transparency = 1, CFrame = CFrame.new(currentX, y + 5, currentZ + 28) }
	)
	rTween:Play()
	task.delay(0.6, function()
		if ring.Parent then
			ring:Destroy()
		end
	end)
end

local function shiftLane(delta: number)
	if not isRunning then
		return
	end
	local nextLane = math.clamp(laneIndex + delta, 1, 3)
	if nextLane ~= laneIndex then
		laneIndex = nextLane
		tiltAngle = delta * -0.22
	end
end

local function triggerJump()
	if not isRunning or isJumping then
		return
	end
	isJumping = true
	jumpVelocity = 30
end

-- Input: Keyboard (A/D, Left/Right, Space/W) + Mobile Swipe
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or not isRunning then
		return
	end
	if input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.Left then
		shiftLane(-1)
	elseif input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.Right then
		shiftLane(1)
	elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up then
		triggerJump()
	end
end)

laneEvent.Event:Connect(function(delta: number)
	if delta == 0 then
		triggerJump()
	else
		shiftLane(delta)
	end
end)

-- Remote Listeners
HudSyncRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	if data.running and not isRunning then
		isRunning = true
		laneIndex = 2
		currentX = 0
		currentZ = data.currentZ or NexoConfig.TRACK_START_Z
		targetServerZ = currentZ
		currentSpeed = data.speed or NexoConfig.BASE_RUN_SPEED
		hunterGap = data.hunterGap or NexoConfig.START_HUNTER_GAP
		isBulletTime = false
		jumpOffsetY = 0
		isJumping = false
		cameraFovTarget = 74

		clearLocalVfx()
		restoreAllGateFields()

		local vfx = Instance.new("Folder")
		vfx.Name = "NexoLocalVfx"
		vfx.Parent = Workspace
		localVfxFolder = vfx

		local m, c = spawnLocalShadowTitan(vfx)
		titanModel = m
		titanCore = c
		spawnLanePickups(vfx)
	end

	if data.running then
		targetServerZ = data.currentZ or targetServerZ
		currentSpeed = data.speed or currentSpeed
		hunterGap = data.hunterGap or hunterGap
		isBulletTime = data.bulletTime == true
		if isBulletTime then
			cameraFovTarget = 64
		elseif currentSpeed > NexoConfig.BASE_RUN_SPEED + 12 then
			cameraFovTarget = 92
		else
			cameraFovTarget = 76
		end
	end
end)

GateResultRemote.OnClientEvent:Connect(function(res: any)
	if type(res) ~= "table" then
		return
	end
	if res.correct then
		cameraShake = 0.85
		cameraFovTarget = 95
		playGateShatterVfx(res.gateIndex or 1, res.gateZ or currentZ)
	else
		cameraShake = if res.shieldUsed then 0.5 else 1.25
		cameraFovTarget = 68
	end
end)

RunEndedRemote.OnClientEvent:Connect(function()
	isRunning = false
	isBulletTime = false
	cameraShake = 0
	clearLocalVfx()
	restoreAllGateFields()

	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
	local char = localPlayer.Character
	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.AutoRotate = true
		end
	end
end)

-- 60fps Smooth Auto-Runner & Temple Chase Camera Loop
RunService.RenderStepped:Connect(function(dt: number)
	local safeDt = math.min(dt, 0.08)
	runTime += safeDt

	if not isRunning then
		return
	end

	local char = localPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not hrp or not hum then
		return
	end

	-- Predict forward position smoothly while gently correcting toward authoritative server Z
	currentZ -= currentSpeed * safeDt
	currentZ += (targetServerZ - currentZ) * math.min(1, safeDt * 7.5)

	-- Smooth 3-lane lateral interpolation
	local targetX = NexoConfig.LANE_POSITIONS[laneIndex]
	currentX += (targetX - currentX) * math.min(1, safeDt * 15)
	tiltAngle += (0 - tiltAngle) * math.min(1, safeDt * 10)

	-- Crisp jump arc for dodging low laser hurdles
	if isJumping then
		jumpOffsetY += jumpVelocity * safeDt
		jumpVelocity -= 92 * safeDt
		if jumpOffsetY <= 0 then
			jumpOffsetY = 0
			jumpVelocity = 0
			isJumping = false
		end
	end

	local runnerY = NexoConfig.TRACK_Y + 3.2 + jumpOffsetY
	hum.AutoRotate = false
	hum:Move(Vector3.new(0, 0, -1), false)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(currentX, runnerY, currentZ) * CFrame.Angles(0, 0, tiltAngle)

	-- Animate 3D Shadow Titan right behind the player!
	updateTitanPose(currentZ + math.max(9, hunterGap), runTime)

	-- Spin coins & detect lane pickups
	for _, item in ipairs(collectibles) do
		if item.collected or not item.part.Parent then
			continue
		end
		if item.kind == "coin" then
			item.part.CFrame = CFrame.new(NexoConfig.LANE_POSITIONS[item.lane], NexoConfig.TRACK_Y + 3.0 + math.sin(runTime * 4 + item.z) * 0.45, item.z)
				* CFrame.Angles(0, runTime * 3.5, math.rad(90))
		end

		if math.abs(currentZ - item.z) < 4.5 and math.abs(currentX - NexoConfig.LANE_POSITIONS[item.lane]) < 3.6 then
			if item.kind == "coin" then
				item.collected = true
				item.part.Transparency = 1
				ReportPickupRemote:FireServer("coin")
			elseif item.kind == "hurdle" and jumpOffsetY < 2.1 then
				item.collected = true
				item.part.Transparency = 0.85
				cameraShake = 0.9
				ReportPickupRemote:FireServer("hurdle")
			end
		end
	end

	-- Dynamic Temple-Run 3rd-Person Chase Camera
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
		cameraShake = math.max(0, cameraShake - safeDt * 2.6)
		local shakeVec = if cameraShake > 0.01
			then Vector3.new(
				(math.random() - 0.5) * cameraShake * 1.4,
				(math.random() - 0.5) * cameraShake * 1.4,
				0
			)
			else Vector3.zero

		local camZOffset = if isBulletTime then 15.5 else 18.5
		local camYOffset = if isBulletTime then 8.2 else 9.6
		local camPos = Vector3.new(currentX * 0.55, NexoConfig.TRACK_Y + camYOffset, currentZ + camZOffset) + shakeVec
		local lookTarget = Vector3.new(currentX * 0.45, NexoConfig.TRACK_Y + 4.4, currentZ - 26)
		cam.CFrame = CFrame.lookAt(camPos, lookTarget)
		cam.FieldOfView += (cameraFovTarget - cam.FieldOfView) * math.min(1, safeDt * 7)
	end
end)

-- Print clean client boot line confirming read-only KirinoDB access
print(string.format("[NexoClient] RunnerController ready — %d KirinoDB entities loaded (read-only)", KirinoDB.ENTITY_COUNT))
