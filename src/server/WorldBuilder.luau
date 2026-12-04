--!strict
-- WorldBuilder.luau — Procedural Dark Neon Ancient Temple 3-Lane World for Nexo.
-- Zero external private asset IDs: opens straight into a glowing triple-A neon ruin in Studio!

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local NexoConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NexoConfig") :: ModuleScript)

local WorldBuilder = {}

local function rgb(arr: { number }): Color3
	return Color3.fromRGB(arr[1], arr[2], arr[3])
end

local function makePart(props: {
	Name: string,
	Size: Vector3,
	Position: Vector3,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	Shape: Enum.PartType?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = props.Size
	p.Position = props.Position
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Parent = props.Parent
	return p
end

local function configureDarkNeonLighting()
	Lighting.Ambient = Color3.fromRGB(24, 28, 52)
	Lighting.OutdoorAmbient = Color3.fromRGB(30, 40, 74)
	Lighting.Brightness = 2.2
	Lighting.ClockTime = 0.5
	Lighting.FogColor = Color3.fromRGB(11, 13, 30)
	Lighting.FogStart = 120
	Lighting.FogEnd = 560
	Lighting.GlobalShadows = true

	if not Lighting:FindFirstChild("NexoAtmosphere") then
		local atmo = Instance.new("Atmosphere")
		atmo.Name = "NexoAtmosphere"
		atmo.Density = 0.28
		atmo.Offset = 0.12
		atmo.Color = Color3.fromRGB(32, 38, 88)
		atmo.Decay = Color3.fromRGB(14, 16, 40)
		atmo.Glare = 0.25
		atmo.Haze = 1.6
		atmo.Parent = Lighting
	end

	if not Lighting:FindFirstChild("NexoBloom") then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "NexoBloom"
		bloom.Intensity = 0.9
		bloom.Size = 26
		bloom.Threshold = 0.95
		bloom.Parent = Lighting
	end

	if not Lighting:FindFirstChild("NexoColorCorrection") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "NexoColorCorrection"
		cc.Brightness = 0.03
		cc.Contrast = 0.14
		cc.Saturation = 0.22
		cc.TintColor = Color3.fromRGB(238, 244, 255)
		cc.Parent = Lighting
	end
end

local function buildLobbySanctuary(root: Folder)
	local lobby = Instance.new("Folder")
	lobby.Name = "LobbySanctuary"
	lobby.Parent = root

	local y = NexoConfig.TRACK_Y

	-- Main obsidian lobby platform
	makePart({
		Name = "LobbyDeck",
		Size = Vector3.new(54, 4, 62),
		Position = Vector3.new(0, y - 2, 16),
		Color = Color3.fromRGB(16, 20, 38),
		Material = Enum.Material.Slate,
		Parent = lobby,
	})

	-- Glowing cyan rune perimeter trims
	makePart({
		Name = "TrimLeft",
		Size = Vector3.new(1.2, 0.6, 62),
		Position = Vector3.new(-26.5, y + 0.3, 16),
		Color = Color3.fromRGB(0, 232, 255),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})
	makePart({
		Name = "TrimRight",
		Size = Vector3.new(1.2, 0.6, 62),
		Position = Vector3.new(26.5, y + 0.3, 16),
		Color = Color3.fromRGB(196, 118, 255),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})

	-- Central glowing ritual pad
	local pad = makePart({
		Name = "RunePad",
		Size = Vector3.new(18, 0.4, 18),
		Position = Vector3.new(0, y + 0.2, 18),
		Color = Color3.fromRGB(0, 210, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
		Parent = lobby,
	})
	local padLight = Instance.new("PointLight")
	padLight.Color = Color3.fromRGB(0, 224, 255)
	padLight.Range = 36
	padLight.Brightness = 2.4
	padLight.Parent = pad

	-- Official SpawnLocation facing -Z down the temple runway
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "NexoSpawn"
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Transparency = 1
	spawnLoc.Size = Vector3.new(10, 1, 10)
	spawnLoc.CFrame = CFrame.new(0, y + 0.5, 18) * CFrame.Angles(0, 0, 0)
	spawnLoc.Duration = 0
	spawnLoc.Parent = lobby

	-- Iconic Grand "NEXO" Neon Temple Archway at Z = -14
	local archZ = -14
	for _, xSide in ipairs({ -16, 16 }) do
		makePart({
			Name = "ArchPillar",
			Size = Vector3.new(3.5, 24, 3.5),
			Position = Vector3.new(xSide, y + 12, archZ),
			Color = Color3.fromRGB(22, 26, 48),
			Material = Enum.Material.Basalt,
			Parent = lobby,
		})
		makePart({
			Name = "ArchRuneStrip",
			Size = Vector3.new(0.8, 22, 0.8),
			Position = Vector3.new(xSide * 0.88, y + 12, archZ + 1.4),
			Color = if xSide < 0 then Color3.fromRGB(0, 232, 255) else Color3.fromRGB(196, 118, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = lobby,
		})
	end

	local signBoard = makePart({
		Name = "NexoArchSign",
		Size = Vector3.new(35, 6.5, 2.4),
		Position = Vector3.new(0, y + 23.5, archZ),
		Color = Color3.fromRGB(14, 18, 36),
		Material = Enum.Material.Metal,
		Parent = lobby,
	})
	makePart({
		Name = "SignGlowFrame",
		Size = Vector3.new(35.6, 0.6, 2.8),
		Position = Vector3.new(0, y + 20.1, archZ),
		Color = Color3.fromRGB(0, 232, 255),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})

	local sGui = Instance.new("SurfaceGui")
	sGui.Name = "TitleSurface"
	sGui.Face = Enum.NormalId.Back -- Faces +Z toward Lobby Spawn!
	sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sGui.PixelsPerStud = 36
	sGui.Parent = signBoard

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.65)
	title.BackgroundTransparency = 1
	title.Text = "NEXO"
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(130, 245, 255)
	title.Parent = sGui

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.fromScale(1, 0.35)
	sub.Position = UDim2.fromScale(0, 0.64)
	sub.BackgroundTransparency = 1
	sub.Text = "KNOWLEDGE-CHAIN ESCAPE  ·  KIRINO GO v0.5.0"
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextColor3 = Color3.fromRGB(218, 175, 255)
	sub.Parent = sGui
end

local function zoneForDistance(zCoord: number): number
	local dist = math.max(0, NexoConfig.TRACK_START_Z - zCoord)
	local gateUnit = NexoConfig.GATE_SPACING
	if dist < gateUnit * 3.2 then
		return 1
	elseif dist < gateUnit * 6.2 then
		return 2
	elseif dist < gateUnit * 9.2 then
		return 3
	end
	return 4
end

local function buildTempleRunway(root: Folder)
	local runway = Instance.new("Folder")
	runway.Name = "TempleRunway"
	runway.Parent = root

	local y = NexoConfig.TRACK_Y
	local segmentLen = 110
	local totalSegments = 20 -- Covers 2,200 studs cleanly (enough for 11+ gates & Hidden Sanctum!)

	for i = 0, totalSegments - 1 do
		local segStartZ = -15 - i * segmentLen
		local segCenterZ = segStartZ - segmentLen / 2
		local zone = zoneForDistance(segCenterZ)
		local zTheme = (NexoConfig.ZONE_THEMES :: any)[zone]
		local railColor = rgb(zTheme.railColor)

		-- Main 3-lane obsidian runway deck
		makePart({
			Name = string.format("TrackDeck_%02d", i + 1),
			Size = Vector3.new(30, 3, segmentLen),
			Position = Vector3.new(0, y - 1.5, segCenterZ),
			Color = Color3.fromRGB(15, 19, 36),
			Material = Enum.Material.Slate,
			Parent = runway,
		})

		-- Subtle inlaid center tile stripes for 3 lanes (-9, 0, +9)
		for _, laneX in ipairs({ -4.5, 4.5 }) do
			makePart({
				Name = "LaneDivider",
				Size = Vector3.new(0.28, 0.14, segmentLen),
				Position = Vector3.new(laneX, y + 0.05, segCenterZ),
				Color = railColor,
				Material = Enum.Material.Neon,
				Transparency = 0.45,
				CanCollide = false,
				Parent = runway,
			})
		end

		-- Outer glowing neon safety rails
		for _, edgeX in ipairs({ -14.8, 14.8 }) do
			makePart({
				Name = "OuterRail",
				Size = Vector3.new(0.7, 1.4, segmentLen),
				Position = Vector3.new(edgeX, y + 0.7, segCenterZ),
				Color = railColor,
				Material = Enum.Material.Neon,
				CanCollide = true,
				Parent = runway,
			})
		end

		-- Stylized ancient obelisk pillars + floating glowing crystals every 55 studs
		for step = 0, 1 do
			local pz = segStartZ - 25 - step * 55
			for _, side in ipairs({ -1, 1 }) do
				local px = side * 18.5
				makePart({
					Name = "TemplePillar",
					Size = Vector3.new(3.2, 22, 3.2),
					Position = Vector3.new(px, y + 9, pz),
					Color = Color3.fromRGB(20, 24, 46),
					Material = Enum.Material.Basalt,
					CanCollide = false,
					Parent = runway,
				})
				local crystal = makePart({
					Name = "RuneCrystal",
					Size = Vector3.new(1.8, 3.4, 1.8),
					Position = Vector3.new(px, y + 22.5, pz),
					Color = railColor,
					Material = Enum.Material.Neon,
					CanCollide = false,
					Parent = runway,
				})
				crystal.Orientation = Vector3.new(12, 45, 12)
				if step == 0 and side == -1 then
					local light = Instance.new("PointLight")
					light.Color = railColor
					light.Range = 44
					light.Brightness = 1.6
					light.Parent = crystal
				end
			end
		end
	end

	-- Static Laser Gate Frames at each Gate Milestone (1..11) for strong visual depth down the corridor!
	local gatesFolder = Instance.new("Folder")
	gatesFolder.Name = "GateFrames"
	gatesFolder.Parent = root

	for gateIdx = 1, 11 do
		local gz = NexoConfig.TRACK_START_Z - gateIdx * NexoConfig.GATE_SPACING
		local zone = if gateIdx <= 3 then 1 elseif gateIdx <= 6 then 2 elseif gateIdx <= 9 then 3 else 4
		local zTheme = (NexoConfig.ZONE_THEMES :: any)[zone]
		local gColor = rgb(zTheme.railColor)

		local gateModel = Instance.new("Model")
		gateModel.Name = string.format("Gate_%02d", gateIdx)
		gateModel.Parent = gatesFolder

		for _, gx in ipairs({ -15.5, 15.5 }) do
			makePart({
				Name = "GatePost",
				Size = Vector3.new(2.8, 19, 2.8),
				Position = Vector3.new(gx, y + 9.5, gz),
				Color = Color3.fromRGB(24, 28, 52),
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = gateModel,
			})
		end

		local header = makePart({
			Name = "GateHeader",
			Size = Vector3.new(33.5, 2.4, 2.6),
			Position = Vector3.new(0, y + 18.8, gz),
			Color = gColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = gateModel,
		})

		-- Translucent non-blocking ForceField curtain (client locally shatters it on solve!)
		makePart({
			Name = "LaserField",
			Size = Vector3.new(28.5, 16.5, 0.8),
			Position = Vector3.new(0, y + 8.5, gz),
			Color = gColor,
			Material = Enum.Material.ForceField,
			Transparency = 0.25,
			CanCollide = false,
			Parent = gateModel,
		})

		local bGui = Instance.new("BillboardGui")
		bGui.Name = "GateTag"
		bGui.Size = UDim2.fromOffset(220, 56)
		bGui.StudsOffset = Vector3.new(0, 4.5, 0)
		bGui.AlwaysOnTop = false
		bGui.MaxDistance = 260
		bGui.Parent = header

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(12, 16, 34)
		lbl.BackgroundTransparency = 0.25
		lbl.TextColor3 = gColor
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextScaled = true
		lbl.Text = string.format("NEXO GATE %02d", gateIdx)
		lbl.Parent = bGui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = lbl
	end

	-- Victory Astral Sanctuary Arch at the far end
	local finishZ = NexoConfig.TRACK_START_Z - 11.6 * NexoConfig.GATE_SPACING
	local sanctuary = makePart({
		Name = "AstralSanctumPortal",
		Size = Vector3.new(34, 26, 3),
		Position = Vector3.new(0, y + 13, finishZ),
		Color = Color3.fromRGB(220, 145, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		CanCollide = false,
		Parent = runway,
	})
	local finishLight = Instance.new("PointLight")
	finishLight.Color = Color3.fromRGB(235, 180, 255)
	finishLight.Range = 60
	finishLight.Brightness = 3
	finishLight.Parent = sanctuary
end

function WorldBuilder.buildTempleWorld(): Folder
	-- Clear default Studio Baseplate if present so our floating dark neon temple shines cleanly
	local existingBaseplate = Workspace:FindFirstChild("Baseplate")
	if existingBaseplate then
		existingBaseplate:Destroy()
	end

	local existing = Workspace:FindFirstChild("NexoTemple")
	if existing then
		existing:Destroy()
	end

	configureDarkNeonLighting()

	local root = Instance.new("Folder")
	root.Name = "NexoTemple"
	root.Parent = Workspace

	buildLobbySanctuary(root)
	buildTempleRunway(root)
	return root
end

return table.freeze(WorldBuilder)
