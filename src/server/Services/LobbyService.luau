--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local StoryData = require(Shared:WaitForChild("StoryData"))
local Validate = require(Shared:WaitForChild("Validate"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ProgressionService = require("./ProgressionService")

type QueueBox = {
	id: string,
	label: string,
	queueMode: string, -- "Solo" | "Duo" | "Trio" | "Squad"
	maxPlayers: number,
	center: Vector3,
	halfSize: number,
	exitPos: Vector3,
	members: { Player },
	ready: { [Player]: boolean },
	countdown: number?,
	signLabel: TextLabel?,
	trimParts: { BasePart },
}

type Party = {
	id: string,
	chapterId: string,
	queueMode: string,
	maxPlayers: number,
	code: string?,
	leader: Player,
	members: { Player },
	ready: { [Player]: boolean },
	countdown: number?,
}

local LobbyService = {}

local remotes: Remotes.RemoteMap? = nil
local boxes: { QueueBox } = {}
local playerBox: { [Player]: QueueBox } = {}
local leaveGraceUntil: { [Player]: number } = {}

local parties: { [string]: Party } = {}
local playerParty: { [Player]: Party } = {}
local inLobbyPlayers: { [Player]: boolean } = {}
local launchCallback: ((players: { Player }, chapterId: string) -> ())? = nil
local returnCallback: ((player: Player) -> ())? = nil
local partyCounter = 0

local allowLobbyAction, clearLobbyRate = Validate.newRateLimiter(8, 2)
local allowReturnAction, clearReturnRate = Validate.newRateLimiter(2, 3)

local FLOOR_Y = 1.1
local ATRIUM_CEIL_Y = 43.1
local NEON_IDLE = Color3.fromRGB(205, 224, 228)
local NEON_ACTIVE = Color3.fromRGB(168, 226, 232)

local BOX_SPECS = {
	{
		id = "Box_1P",
		label = "1P",
		queueMode = "Solo",
		maxPlayers = 1,
		x = -24.0,
		z = 147.2,
	},
	{
		id = "Box_2P",
		label = "2P",
		queueMode = "Duo",
		maxPlayers = 2,
		x = -8.0,
		z = 147.2,
	},
	{
		id = "Box_3P",
		label = "3P",
		queueMode = "Trio",
		maxPlayers = 3,
		x = 8.0,
		z = 147.2,
	},
	{
		id = "Box_4P",
		label = "4P",
		queueMode = "Squad",
		maxPlayers = 4,
		x = 24.0,
		z = 147.2,
	},
}

local function generatePartyCode(): string
	local alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	local chars = {}
	for _ = 1, 4 do
		local idx = math.random(1, #alphabet)
		table.insert(chars, string.sub(alphabet, idx, idx))
	end
	return table.concat(chars)
end

local function isValidChapter(chapterId: string): boolean
	for _, ch in ipairs(StoryData.CHAPTERS) do
		if ch.id == chapterId then
			return true
		end
	end
	return false
end

local function getLobbySpawnCFrame(): CFrame
	-- Face north (-Z) across the wide terrazzo floor toward the dark-slate reception desk and 4 recessed elevator bays
	return CFrame.lookAt(Vector3.new(0, FLOOR_Y + 3.2, 206), Vector3.new(0, FLOOR_Y + 3.2, 144))
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	transparency: number?,
	reflectance: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CanCollide = canCollide
	p.Transparency = transparency or 0
	p.Reflectance = reflectance or 0
	p.CastShadow = (transparency or 0) < 0.5 and material ~= Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Hide legacy wood-paneled Recruitment Atrium geometry (Z > 120) under Workspace.AFTERSHIFT
-- without removing tagged instances so GAMEPLAY_CONTRACT.md counts remain intact.
local function suppressLegacyAtrium()
	local annex = workspace:FindFirstChild("AFTERSHIFT")
	if not annex then
		return
	end
	for _, child in ipairs(annex:GetChildren()) do
		local sampleZ: number? = nil
		if child:IsA("BasePart") then
			sampleZ = child.Position.Z
		elseif child:IsA("Model") then
			local ok, pivot = pcall(function()
				return child:GetPivot()
			end)
			if ok and pivot then
				sampleZ = pivot.Position.Z
			else
				local p = child:FindFirstChildWhichIsA("BasePart", true)
				if p then
					sampleZ = p.Position.Z
				end
			end
		end

		if sampleZ and sampleZ > 120 then
			if child:IsA("BasePart") then
				child.Transparency = 1
				child.CanCollide = false
				child.CanTouch = false
				child.CanQuery = false
				child.CastShadow = false
			end
			for _, desc in ipairs(child:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Transparency = 1
					desc.CanCollide = false
					desc.CanTouch = false
					desc.CanQuery = false
					desc.CastShadow = false
				elseif
					desc:IsA("Light")
					or desc:IsA("SurfaceGui")
					or desc:IsA("BillboardGui")
					or desc:IsA("ProximityPrompt")
				then
					(desc :: any).Enabled = false
				end
			end
		end
	end
end

-- Cold dark-glass night mood with Future lighting, subtle exterior fog, and toned-down Bloom
local function applyAtriumLighting()
	Lighting.ClockTime = 0
	Lighting.Brightness = 1.45
	Lighting.ExposureCompensation = 0.0
	Lighting.Ambient = Color3.fromRGB(102, 118, 124)
	Lighting.OutdoorAmbient = Color3.fromRGB(56, 76, 86)
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.65
	Lighting.FogStart = 95
	Lighting.FogEnd = 240
	Lighting.FogColor = Color3.fromRGB(12, 20, 26)

	local atmo = Lighting:FindFirstChild("AftershiftAtriumAtmosphere") :: Atmosphere?
	if not atmo then
		local createdAtmo = Instance.new("Atmosphere")
		createdAtmo.Name = "AftershiftAtriumAtmosphere"
		createdAtmo.Parent = Lighting
		atmo = createdAtmo
	end
	if atmo then
		atmo.Density = 0.28
		atmo.Offset = 0.1
		atmo.Color = Color3.fromRGB(24, 38, 46)
		atmo.Decay = Color3.fromRGB(10, 16, 22)
		atmo.Glare = 0
		atmo.Haze = 1.35
	end

	local bloom = Lighting:FindFirstChild("AftershiftAtriumBloom") :: BloomEffect?
	if not bloom then
		local createdBloom = Instance.new("BloomEffect")
		createdBloom.Name = "AftershiftAtriumBloom"
		createdBloom.Parent = Lighting
		bloom = createdBloom
	end
	if bloom then
		bloom.Enabled = true
		bloom.Intensity = 0.18
		bloom.Size = 18
		bloom.Threshold = 1.18
	end
end

-- Build soaring Open Glass Horror Atrium (Bell Works symmetrical scale + cold dark-glass night mood)
local function buildOpenGlassAtrium()
	local existing = workspace:FindFirstChild("AftershiftLobbyAtrium")
	if existing then
		existing:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "AftershiftLobbyAtrium"
	root.Parent = workspace

	local minX, maxX = -48, 48
	local minZ, maxZ = 140, 228
	local width = maxX - minX -- 96
	local depth = maxZ - minZ -- 88
	local centerX = (minX + maxX) * 0.5 -- 0
	local centerZ = (minZ + maxZ) * 0.5 -- 184
	local wallH = ATRIUM_CEIL_Y - FLOOR_Y -- 42

	local terrazzoColor = Color3.fromRGB(140, 152, 147)
	local groutColor = Color3.fromRGB(128, 139, 134)
	local mullionColor = Color3.fromRGB(24, 30, 34)
	local slateDark = Color3.fromRGB(32, 39, 45)
	local slateTrim = Color3.fromRGB(48, 56, 62)
	local ceilingColor = Color3.fromRGB(184, 193, 191)
	local ceilingGrid = Color3.fromRGB(142, 151, 150)
	local glassTint = Color3.fromRGB(28, 46, 56)
	local voidDark = Color3.fromRGB(20, 34, 42)
	local fluoroNeon = Color3.fromRGB(228, 240, 238)

	-- 1. Wide Pale Gray-Green Terrazzo Floor + Subtle Tile Grid
	makePart(
		root,
		"TerrazzoFloor",
		Vector3.new(width + 4, 1.0, depth + 4),
		CFrame.new(centerX, FLOOR_Y - 0.5, centerZ),
		terrazzoColor,
		Enum.Material.SmoothPlastic,
		true,
		0,
		0.14
	)

	local gridFolder = Instance.new("Folder")
	gridFolder.Name = "TerrazzoGrid"
	gridFolder.Parent = root
	for gx = minX + 8, maxX - 8, 8 do
		makePart(
			gridFolder,
			"GridX",
			Vector3.new(0.08, 0.02, depth),
			CFrame.new(gx, FLOOR_Y + 0.01, centerZ),
			groutColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	for gz = minZ + 8, maxZ - 8, 8 do
		makePart(
			gridFolder,
			"GridZ",
			Vector3.new(width, 0.02, 0.08),
			CFrame.new(centerX, FLOOR_Y + 0.01, gz),
			groutColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	-- 2. High Ceiling with Symmetrical Grid of Recessed Cold Pale-White Fluorescent Panels
	local ceilFolder = Instance.new("Folder")
	ceilFolder.Name = "CeilingGrid"
	ceilFolder.Parent = root

	makePart(
		ceilFolder,
		"CeilingDeck",
		Vector3.new(width + 4, 1.0, depth + 4),
		CFrame.new(centerX, ATRIUM_CEIL_Y + 0.5, centerZ),
		ceilingColor,
		Enum.Material.SmoothPlastic,
		true
	)

	for cx = minX + 12, maxX - 12, 12 do
		makePart(
			ceilFolder,
			"CeilRibX",
			Vector3.new(0.28, 0.16, depth),
			CFrame.new(cx, ATRIUM_CEIL_Y - 0.06, centerZ),
			ceilingGrid,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	for cz = minZ + 12, maxZ - 12, 12 do
		makePart(
			ceilFolder,
			"CeilRibZ",
			Vector3.new(width, 0.16, 0.28),
			CFrame.new(centerX, ATRIUM_CEIL_Y - 0.06, cz),
			ceilingGrid,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	-- Symmetrical 5x5 recessed fluorescent panels
	for ix = -2, 2 do
		for iz = -2, 2 do
			local lx = ix * 16
			local lz = centerZ + iz * 15
			makePart(
				ceilFolder,
				"TrofferFrame",
				Vector3.new(4.2, 0.18, 7.6),
				CFrame.new(lx, ATRIUM_CEIL_Y - 0.06, lz),
				slateTrim,
				Enum.Material.Metal,
				false
			)
			local panel = makePart(
				ceilFolder,
				"FluorescentPanel",
				Vector3.new(3.5, 0.12, 6.9),
				CFrame.new(lx, ATRIUM_CEIL_Y - 0.12, lz),
				fluoroNeon,
				Enum.Material.Neon,
				false
			)
			if (ix + iz) % 2 == 0 then
				local pl = Instance.new("PointLight")
				pl.Color = Color3.fromRGB(214, 228, 232)
				pl.Brightness = 1.03
				pl.Range = 54
				pl.Shadows = false
				pl.Parent = panel
			end
		end
	end

	-- 3. Towering Floor-to-Ceiling Tinted Glass Curtain Walls (SmoothPlastic, NOT Glass, so Neon renders cleanly!)
	local wallsFolder = Instance.new("Folder")
	wallsFolder.Name = "GlassCurtainWalls"
	wallsFolder.Parent = root

	local function buildCurtainWall(isNorthSouth: boolean, fixedCoord: number, spanMin: number, spanMax: number)
		local span = spanMax - spanMin
		local mid = (spanMin + spanMax) * 0.5
		local midY = FLOOR_Y + wallH * 0.5

		-- Tinted transparent SmoothPlastic pane (never Enum.Material.Glass!)
		local paneSize = if isNorthSouth then Vector3.new(span, wallH, 0.35) else Vector3.new(0.35, wallH, span)
		local paneCf = if isNorthSouth then CFrame.new(mid, midY, fixedCoord) else CFrame.new(fixedCoord, midY, mid)
		makePart(
			wallsFolder,
			"TintedGlassPane",
			paneSize,
			paneCf,
			glassTint,
			Enum.Material.SmoothPlastic,
			true,
			0.74,
			0.18
		)

		-- Horizontal transoms
		for _, ty in ipairs({ FLOOR_Y + 0.3, FLOOR_Y + 14.0, FLOOR_Y + 28.0, ATRIUM_CEIL_Y - 0.3 }) do
			local tSize = if isNorthSouth then Vector3.new(span, 0.65, 0.9) else Vector3.new(0.9, 0.65, span)
			local tCf = if isNorthSouth then CFrame.new(mid, ty, fixedCoord) else CFrame.new(fixedCoord, ty, mid)
			makePart(wallsFolder, "Transom", tSize, tCf, mullionColor, Enum.Material.Metal, false)
		end

		-- Secondary thin horizontal glazing bars
		for _, ty in ipairs({ FLOOR_Y + 7.0, FLOOR_Y + 21.0, FLOOR_Y + 35.0 }) do
			local tSize = if isNorthSouth then Vector3.new(span, 0.24, 0.55) else Vector3.new(0.55, 0.24, span)
			local tCf = if isNorthSouth then CFrame.new(mid, ty, fixedCoord) else CFrame.new(fixedCoord, ty, mid)
			makePart(wallsFolder, "SubTransom", tSize, tCf, mullionColor, Enum.Material.Metal, false)
		end

		-- Vertical mullions (major every 16 studs, minor every 4 studs)
		local step = 4
		for s = spanMin, spanMax, step do
			local isMajor = ((s - spanMin) % 16 == 0)
			local thick = if isMajor then 0.9 else 0.26
			local depthM = if isMajor then 1.35 else 0.6
			local mSize = if isNorthSouth then Vector3.new(thick, wallH, depthM) else Vector3.new(depthM, wallH, thick)
			local mCf = if isNorthSouth then CFrame.new(s, midY, fixedCoord) else CFrame.new(fixedCoord, midY, s)
			makePart(wallsFolder, "Mullion", mSize, mCf, mullionColor, Enum.Material.Metal, false)
		end
	end

	buildCurtainWall(true, minZ, minX, maxX) -- North glass curtain wall behind elevators
	buildCurtainWall(true, maxZ, minX, maxX) -- South glass curtain wall behind spawn
	buildCurtainWall(false, minX, minZ, maxZ) -- West glass curtain wall
	buildCurtainWall(false, maxX, minZ, maxZ) -- East glass curtain wall

	-- Monumental dark-slate corner columns & subtle side mezzanine piers for Bell Works scale
	for _, cx in ipairs({ minX + 1.2, maxX - 1.2 }) do
		for _, cz in ipairs({ minZ + 1.2, centerZ, maxZ - 1.2 }) do
			makePart(
				wallsFolder,
				"StructuralPier",
				Vector3.new(2.8, wallH, 2.8),
				CFrame.new(cx, FLOOR_Y + wallH * 0.5, cz),
				slateDark,
				Enum.Material.Concrete,
				true
			)
		end
	end

	-- 4. Dark Fog/Void Exterior Shell outside the glass walls
	local voidFolder = Instance.new("Folder")
	voidFolder.Name = "ExteriorVoid"
	voidFolder.Parent = root
	local voidPad = 26
	makePart(
		voidFolder,
		"VoidFloor",
		Vector3.new(width + voidPad * 2, 1, depth + voidPad * 2),
		CFrame.new(centerX, FLOOR_Y - 1.2, centerZ),
		voidDark,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		voidFolder,
		"VoidNorth",
		Vector3.new(width + voidPad * 2, wallH + 24, 1),
		CFrame.new(centerX, FLOOR_Y + wallH * 0.5, minZ - voidPad),
		voidDark,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		voidFolder,
		"VoidSouth",
		Vector3.new(width + voidPad * 2, wallH + 24, 1),
		CFrame.new(centerX, FLOOR_Y + wallH * 0.5, maxZ + voidPad),
		voidDark,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		voidFolder,
		"VoidWest",
		Vector3.new(1, wallH + 24, depth + voidPad * 2),
		CFrame.new(minX - voidPad, FLOOR_Y + wallH * 0.5, centerZ),
		voidDark,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		voidFolder,
		"VoidEast",
		Vector3.new(1, wallH + 24, depth + voidPad * 2),
		CFrame.new(maxX + voidPad, FLOOR_Y + wallH * 0.5, centerZ),
		voidDark,
		Enum.Material.SmoothPlastic,
		false
	)

	-- 5. Minimal Wall Mark "MERIDIAN" on the North Curtain Wall Fascia (zero // or subtitles)
	local signBacking = makePart(
		root,
		"MeridianWallMark",
		Vector3.new(20, 2.6, 0.35),
		CFrame.new(0, FLOOR_Y + 15.6, minZ + 0.8),
		mullionColor,
		Enum.Material.SmoothPlastic,
		false
	)
	local wallGui = Instance.new("SurfaceGui")
	wallGui.Face = Enum.NormalId.Back -- faces +Z into the atrium
	wallGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	wallGui.PixelsPerStud = 42
	wallGui.LightInfluence = 0.6
	wallGui.MaxDistance = 120
	wallGui.Parent = signBacking

	local wallLbl = Instance.new("TextLabel")
	wallLbl.Size = UDim2.fromScale(1, 1)
	wallLbl.BackgroundTransparency = 1
	wallLbl.Font = Enum.Font.GothamMedium
	wallLbl.TextColor3 = Color3.fromRGB(194, 206, 210)
	wallLbl.TextScaled = true
	wallLbl.Text = "M E R I D I A N"
	wallLbl.Parent = wallGui

	-- 6. One Stark Minimalist Dark-Slate Reception Desk
	local desk = Instance.new("Model")
	desk.Name = "ReceptionDesk"
	desk.Parent = root

	local deskZ = 180.5
	-- Recessed dark plinth
	makePart(
		desk,
		"DeskPlinth",
		Vector3.new(15.4, 0.45, 3.6),
		CFrame.new(0, FLOOR_Y + 0.225, deskZ),
		Color3.fromRGB(16, 20, 24),
		Enum.Material.SmoothPlastic,
		true
	)
	-- Main monolithic dark-slate desk body
	makePart(
		desk,
		"DeskBody",
		Vector3.new(16.0, 2.65, 4.0),
		CFrame.new(0, FLOOR_Y + 1.77, deskZ),
		slateDark,
		Enum.Material.SmoothPlastic,
		true,
		0,
		0.05
	)
	-- Crisp slate top cap (top surface at FLOOR_Y + 3.23)
	makePart(
		desk,
		"DeskTop",
		Vector3.new(16.1, 0.14, 4.1),
		CFrame.new(0, FLOOR_Y + 3.16, deskZ),
		slateTrim,
		Enum.Material.SmoothPlastic,
		true
	)

	-- Minimalist reception workstation squared cleanly with the desk, facing Clara Vance (-Z side)
	local deskTopY = FLOOR_Y + 3.23
	local monX = 2.65
	local monZ = deskZ - 0.97
	local monPivot = CFrame.new(monX, deskTopY, monZ)
	local chassisColor = Color3.fromRGB(28, 34, 40)
	local standMetal = Color3.fromRGB(44, 52, 58)

	-- Flat weighted base plate flush on the desk surface
	makePart(
		desk,
		"DeskMonitorBase",
		Vector3.new(1.05, 0.06, 0.75),
		monPivot * CFrame.new(0, 0.03, 0.12),
		standMetal,
		Enum.Material.Metal,
		false
	)
	-- Straight vertical rear neck column behind the screen housing
	makePart(
		desk,
		"DeskMonitorStand",
		Vector3.new(0.22, 0.78, 0.1),
		monPivot * CFrame.new(0, 0.42, 0.28),
		standMetal,
		Enum.Material.Metal,
		false
	)
	-- Upright monitor housing / bezel squared with the desk
	local monCf = monPivot * CFrame.new(0, 1.04, 0.16)
	makePart(desk, "DeskMonitor", Vector3.new(2.1, 1.24, 0.1), monCf, chassisColor, Enum.Material.SmoothPlastic, false)
	-- Subtle dim cold-teal display face pointing straight toward Clara (-Z)
	local monScreen = makePart(
		desk,
		"DeskMonitorScreen",
		Vector3.new(1.94, 1.08, 0.02),
		monCf * CFrame.new(0, 0, -0.055),
		Color3.fromRGB(22, 38, 44),
		Enum.Material.SmoothPlastic,
		false
	)
	local monGui = Instance.new("SurfaceGui")
	monGui.Face = Enum.NormalId.Front
	monGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	monGui.PixelsPerStud = 64
	monGui.LightInfluence = 0.5
	monGui.MaxDistance = 30
	monGui.Parent = monScreen

	local monFrame = Instance.new("Frame")
	monFrame.Size = UDim2.fromScale(1, 1)
	monFrame.BackgroundColor3 = Color3.fromRGB(18, 32, 38)
	monFrame.BorderSizePixel = 0
	monFrame.Parent = monGui

	local monLbl = Instance.new("TextLabel")
	monLbl.BackgroundTransparency = 1
	monLbl.Position = UDim2.fromScale(0.08, 0.1)
	monLbl.Size = UDim2.fromScale(0.84, 0.8)
	monLbl.Font = Enum.Font.GothamMedium
	monLbl.TextSize = 8
	monLbl.TextColor3 = Color3.fromRGB(132, 168, 174)
	monLbl.TextXAlignment = Enum.TextXAlignment.Left
	monLbl.TextYAlignment = Enum.TextYAlignment.Top
	monLbl.TextWrapped = true
	monLbl.Text = "MERIDIAN INTAKE\n\n1P · READY\n2P · READY\n3P · READY\n4P · READY"
	monLbl.Parent = monFrame

	-- Low-profile keyboard & right-hand mouse aligned cleanly on Clara's side
	makePart(
		desk,
		"DeskKeyboard",
		Vector3.new(1.35, 0.05, 0.44),
		monPivot * CFrame.new(0, 0.025, -0.62),
		chassisColor,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		desk,
		"DeskMouse",
		Vector3.new(0.22, 0.05, 0.34),
		monPivot * CFrame.new(-0.92, 0.025, -0.62),
		chassisColor,
		Enum.Material.SmoothPlastic,
		false
	)
	-- Paired waiting benches, outside both the departure path and Rook's patrol.
	for _, side in { -1, 1 } do
		local x = side * 25.8
		local fabric = Color3.fromRGB(47, 89, 80)
		for z = 184, 192, 4 do
			makePart(
				desk,
				"Seat",
				Vector3.new(2.4, 0.44, 3.9),
				CFrame.new(x, 2.27, z),
				fabric,
				Enum.Material.Fabric,
				false
			)
			makePart(
				desk,
				"Backrest",
				Vector3.new(0.35, 2.35, 3.9),
				CFrame.new(x + side * 1.22, 3.21, z),
				fabric,
				Enum.Material.Fabric,
				true
			)
			makePart(
				desk,
				"Foot",
				Vector3.new(1.75, 0.95, 2.8),
				CFrame.new(x, 1.575, z),
				slateDark,
				Enum.Material.Metal,
				false
			)
		end
	end
	local walnut = Color3.fromRGB(108, 69, 49)
	local bronze = Color3.fromRGB(186, 155, 99)
	for i = -19, 19 do
		makePart(
			desk,
			"Tambour",
			Vector3.new(0.37, 2.6, 0.12),
			CFrame.new(i * 0.403, FLOOR_Y + 1.77, deskZ + 2.05),
			walnut,
			Enum.Material.Wood,
			false
		)
	end
	makePart(
		desk,
		"Inlay",
		Vector3.new(16, 0.075, 0.16),
		CFrame.new(0, FLOOR_Y + 3.06, deskZ + 2.06),
		bronze,
		Enum.Material.Metal,
		false
	)
	for _, x in { -5, 5 } do
		makePart(
			desk,
			"Drop",
			Vector3.new(0.055, ATRIUM_CEIL_Y - 10, 0.055),
			CFrame.new(x, (ATRIUM_CEIL_Y + 10) / 2, 179),
			bronze,
			Enum.Material.Metal,
			false
		)
	end
	makePart(desk, "Valance", Vector3.new(12, 0.48, 1.3), CFrame.new(0, 10, 179), bronze, Enum.Material.Metal, false)
	local lens = makePart(
		desk,
		"Opal",
		Vector3.new(11.8, 0.12, 1.18),
		CFrame.new(0, 9.7, 179),
		Color3.fromRGB(255, 236, 194),
		Enum.Material.Neon,
		false
	)
	local light = Instance.new("PointLight")
	light.Color = lens.Color
	light.Range = 19
	light.Brightness = 0.65
	light.Parent = lens

	-- A quiet arrivals lane and reading lights in the two waiting areas.
	local function fitting(name: string, at: CFrame, size: Vector3, finish: Color3, mat: Enum.Material)
		local p = makePart(root, name, size, at, finish, mat, false)
		p.CanQuery = false
		p.CanTouch = false
		return p
	end
	local function pool(p: Part)
		local glow = Instance.new("PointLight")
		glow.Color = p.Color
		glow.Range = 13
		glow.Brightness = 1.15
		glow.Parent = p
	end
	local F, V, M = CFrame.new, Vector3.new, Enum.Material
	local opal = Color3.fromRGB(253, 226, 177)
	fitting("Runner", F(0, FLOOR_Y + 0.035, 200), V(13, 0.056, 33), Color3.fromHex("35534E"), M.Fabric)
	for _, s in { -1, 1 } do
		fitting("Binding", F(s * 6.21, FLOOR_Y + 0.073, 200), V(0.092, 0.023, 33), bronze, M.Metal)
		for _, z in { 181.94, 185.94, 189.94, 194.06 } do
			fitting("Arm rest", F(s * 25.8, 3.06, z), V(2.58, 0.18, 0.19), walnut, M.Wood)
			fitting("Upright", F(s * 24.71, 2.49, z), V(0.11, 1.11, 0.12), bronze, M.Metal)
		end
		local x = s * 25.8
		fitting("Journal table", F(x, 2.94, 178.8), V(3.7, 0.19, 4), walnut, M.Wood)
		fitting("Table base", F(x, 2, 178.8), V(2.91, 1.75, 3.25), slateDark, M.Metal)
		for i = 0, 2 do
			fitting(
				"Circular",
				F(x - s * 0.38, 3.1 + i * 0.102, 179.42) * CFrame.Angles(0, 0.17 * i, 0),
				V(1.53, 0.1, 1.98),
				if i == 2 then bronze else ceilingColor,
				M.SmoothPlastic
			)
		end
		fitting("Standard", F(x, 5.17, 177.56), V(0.115, 4.41, 0.115), bronze, M.Metal)
		pool(fitting("Reading light", F(x, 7.18, 177.56), V(2.77, 0.74, 1.2), opal, M.Neon))
		fitting("Shade", F(x, 7.63, 177.56), V(2.89, 0.18, 1.31), slateTrim, M.Metal)
	end
	for i = -2, 2 do
		local x = i * 16
		fitting("Lift pier", F(x, 6.8, 141.49), V(5.74, 11.39, 1.61), walnut, M.Wood)
		for j = -3, 3 do
			fitting("Reveal", F(x + j * 0.74, 6.8, 142.32), V(0.07, 11.39, 0.1), slateDark, M.Metal)
		end
		fitting("Socket", F(x, 7, 142.47), V(0.86, 4.68, 0.29), bronze, M.Metal)
		pool(fitting("Arrival light", F(x, 7, 142.66), V(0.44, 4.17, 0.18), opal, M.Neon))
	end
	fitting("Fascia", F(0, 12.68, 141.59), V(69.76, 0.38, 1.94), bronze, M.Metal)
end

-- This place has one shared facility and a single authoritative shift.
local function facilityOccupied(): boolean
	if Constants.STORY_PLACE_ID > 0 and not RunService:IsStudio() then
		return false
	end
	for _, waiting in inLobbyPlayers do
		if not waiting then
			return true
		end
	end
	return false
end

local function updateBoxVisuals(box: QueueBox)
	local count = #box.members
	if box.signLabel then
		if count > 0 and facilityOccupied() then
			box.signLabel.Text = "IN USE  /  WAIT"
		elseif box.countdown ~= nil and count > 0 then
			box.signLabel.Text =
				string.format("%s · %d/%d · %ds", box.label, count, box.maxPlayers, math.max(0, box.countdown))
			box.signLabel.TextColor3 = Color3.fromRGB(224, 242, 244)
		else
			box.signLabel.Text = string.format("%s · %d/%d", box.label, count, box.maxPlayers)
			box.signLabel.TextColor3 = Color3.fromRGB(196, 210, 214)
		end
	end
	local stripColor = if count > 0 then NEON_ACTIVE else NEON_IDLE
	for _, trim in ipairs(box.trimParts) do
		trim.Color = stripColor
	end
end

-- Build 4 recessed dark-elevator queue bays along the north back wall with thin cool-white Neon floor outlines
local function buildElevatorQueueBays()
	local existing = workspace:FindFirstChild("AftershiftLobbyBoxes")
	if existing then
		existing:Destroy()
	end
	table.clear(boxes)

	local folder = Instance.new("Folder")
	folder.Name = "AftershiftLobbyBoxes"
	folder.Parent = workspace

	local surroundColor = Color3.fromRGB(76, 86, 90)
	local recessColor = Color3.fromRGB(18, 24, 28)
	local doorColor = Color3.fromRGB(88, 104, 105)
	local labelBgColor = Color3.fromRGB(34, 42, 48)

	for _, spec in ipairs(BOX_SPECS) do
		local model = Instance.new("Model")
		model.Name = spec.id
		model.Parent = folder

		local cx = spec.x
		local padZ = spec.z -- 147.2
		local wallZ = 141.4
		local half = 4.1

		-- 1. Recessed Dark-Elevator Portal Surround along the North Wall
		-- Left & Right surround jambs
		makePart(
			model,
			"PortalLeft",
			Vector3.new(1.5, 11.4, 2.2),
			CFrame.new(cx - 4.35, FLOOR_Y + 5.7, wallZ),
			surroundColor,
			Enum.Material.SmoothPlastic,
			true
		)
		makePart(
			model,
			"PortalRight",
			Vector3.new(1.5, 11.4, 2.2),
			CFrame.new(cx + 4.35, FLOOR_Y + 5.7, wallZ),
			surroundColor,
			Enum.Material.SmoothPlastic,
			true
		)
		-- Top surround header
		makePart(
			model,
			"PortalHeader",
			Vector3.new(10.2, 2.2, 2.2),
			CFrame.new(cx, FLOOR_Y + 10.3, wallZ),
			surroundColor,
			Enum.Material.SmoothPlastic,
			true
		)
		-- Recessed dark backing & twin dark brushed-metal elevator doors
		makePart(
			model,
			"ElevatorRecess",
			Vector3.new(7.2, 9.2, 0.5),
			CFrame.new(cx, FLOOR_Y + 4.6, wallZ - 0.8),
			recessColor,
			Enum.Material.Metal,
			true
		)
		makePart(
			model,
			"DoorLeft",
			Vector3.new(3.45, 9.0, 0.25),
			CFrame.new(cx - 1.78, FLOOR_Y + 4.5, wallZ - 0.35),
			doorColor,
			Enum.Material.Metal,
			true,
			0,
			0.12
		)
		makePart(
			model,
			"DoorRight",
			Vector3.new(3.45, 9.0, 0.25),
			CFrame.new(cx + 1.78, FLOOR_Y + 4.5, wallZ - 0.35),
			doorColor,
			Enum.Material.Metal,
			true,
			0,
			0.12
		)

		local lintel = makePart(
			model,
			"LiftLight",
			Vector3.new(6.95, 0.12, 1.5),
			CFrame.new(cx, FLOOR_Y + 9.09, wallZ + 0.43),
			NEON_IDLE,
			Enum.Material.Neon,
			false
		)
		local down = Instance.new("SurfaceLight")
		down.Face = Enum.NormalId.Bottom
		down.Range = 12
		down.Angle = 128
		down.Color = NEON_IDLE
		down.Brightness = 1.28
		down.Parent = lintel
		for _, s in { -1, 1 } do
			makePart(
				model,
				"Strike",
				Vector3.new(0.13, 8.94, 0.06),
				CFrame.new(cx + s * 0.124, FLOOR_Y + 4.5, wallZ - 0.181),
				surroundColor,
				Enum.Material.Metal,
				false
			)
		end
		-- 2. Thin Desaturated Cool-White Neon Floor Outline (flush on terrazzo floor)
		local trims: { BasePart } = {}
		local stripY = FLOOR_Y + 0.04
		local stripW = 0.14
		local stripH = 0.06
		table.insert(
			trims,
			makePart(
				model,
				"BorderFront",
				Vector3.new(half * 2 + stripW, stripH, stripW),
				CFrame.new(cx, stripY, padZ + half),
				NEON_IDLE,
				Enum.Material.Neon,
				false
			)
		)
		table.insert(
			trims,
			makePart(
				model,
				"BorderBack",
				Vector3.new(half * 2 + stripW, stripH, stripW),
				CFrame.new(cx, stripY, padZ - half),
				NEON_IDLE,
				Enum.Material.Neon,
				false
			)
		)
		table.insert(
			trims,
			makePart(
				model,
				"BorderLeft",
				Vector3.new(stripW, stripH, half * 2),
				CFrame.new(cx - half, stripY, padZ),
				NEON_IDLE,
				Enum.Material.Neon,
				false
			)
		)
		table.insert(
			trims,
			makePart(
				model,
				"BorderRight",
				Vector3.new(stripW, stripH, half * 2),
				CFrame.new(cx + half, stripY, padZ),
				NEON_IDLE,
				Enum.Material.Neon,
				false
			)
		)

		-- 3. Small Matte/Frosted SurfaceGui Label above each Elevator Bay (LightInfluence = 0.4)
		local signBox = makePart(
			model,
			"SignBoard",
			Vector3.new(8.6, 1.62, 0.16),
			CFrame.new(cx, FLOOR_Y + 10.3, wallZ + 1.16),
			labelBgColor,
			Enum.Material.SmoothPlastic,
			false,
			0.12
		)

		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back -- +Z face points into the atrium
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 64
		gui.LightInfluence = 0.4
		gui.MaxDistance = 95
		gui.Parent = signBox

		local signLbl = Instance.new("TextLabel")
		signLbl.Size = UDim2.fromScale(1, 1)
		signLbl.BackgroundTransparency = 1
		signLbl.Font = Enum.Font.GothamMedium
		signLbl.TextScaled = true
		signLbl.TextColor3 = Color3.fromRGB(196, 210, 214)
		signLbl.Text = string.format("%s · 0/%d", spec.label, spec.maxPlayers)
		signLbl.Parent = gui

		local padGui = Instance.new("UIPadding")
		padGui.PaddingLeft, padGui.PaddingRight = UDim.new(0.08, 0), UDim.new(0.08, 0)
		padGui.PaddingTop, padGui.PaddingBottom = UDim.new(0.14, 0), UDim.new(0.14, 0)
		padGui.Parent = signLbl

		local box: QueueBox = {
			id = spec.id,
			label = spec.label,
			queueMode = spec.queueMode,
			maxPlayers = spec.maxPlayers,
			center = Vector3.new(cx, FLOOR_Y + 1.5, padZ),
			halfSize = half,
			exitPos = Vector3.new(cx, FLOOR_Y + 3.2, padZ + 7.2),
			members = {},
			ready = {},
			countdown = nil,
			signLabel = signLbl,
			trimParts = trims,
		}
		updateBoxVisuals(box)
		table.insert(boxes, box)
	end
end

function LobbyService.setLaunchCallback(cb: (players: { Player }, chapterId: string) -> ())
	launchCallback = cb
end

function LobbyService.setReturnCallback(cb: (player: Player) -> ())
	returnCallback = cb
end

function LobbyService.isPlayerInLobby(player: Player): boolean
	-- Only explicitly launched players belong to the shift.
	return inLobbyPlayers[player] ~= false
end

function LobbyService.broadcastForPlayer(player: Player)
	if not remotes then
		return
	end
	local box = playerBox[player]
	local party = playerParty[player]
	local progress = ProgressionService.get(player)
	local membersView: { Types.LobbyPartyMember } = {}

	local queueMode = "None"
	local activeBoxLabel: string? = nil
	local maxPlayers = 4
	local partyCode: string? = nil
	local countdown: number? = nil

	if box then
		queueMode = box.queueMode
		activeBoxLabel = box.label
		maxPlayers = box.maxPlayers
		countdown = box.countdown
		for i, member in ipairs(box.members) do
			table.insert(membersView, {
				userId = member.UserId,
				name = member.DisplayName,
				ready = box.ready[member] == true,
				isLeader = i == 1,
			})
		end
	elseif party then
		queueMode = party.queueMode
		activeBoxLabel = "PRIVATE"
		maxPlayers = party.maxPlayers
		partyCode = party.code
		countdown = party.countdown
		for _, member in ipairs(party.members) do
			table.insert(membersView, {
				userId = member.UserId,
				name = member.DisplayName,
				ready = party.ready[member] == true,
				isLeader = party.leader == member,
			})
		end
	end

	local snapshot: Types.LobbySnapshot = {
		inLobby = inLobbyPlayers[player] == true,
		selectedChapterId = if party then party.chapterId else "ch1_orientation",
		queueMode = queueMode,
		activeBoxLabel = activeBoxLabel,
		maxPlayers = maxPlayers,
		partyCode = partyCode,
		countdown = countdown,
		members = membersView,
		preferUniform = progress.preferUniform,
		subtitlesEnabled = progress.subtitlesEnabled,
		chaptersCompleted = progress.chaptersCompleted,
		shiftsCompleted = progress.shiftsCompleted,
		shiftsFailed = progress.shiftsFailed,
	}
	remotes.LobbySnapshot:FireClient(player, snapshot)
end

local function broadcastBox(box: QueueBox)
	updateBoxVisuals(box)
	for _, member in ipairs(box.members) do
		LobbyService.broadcastForPlayer(member)
	end
end

local function broadcastParty(party: Party)
	for _, member in ipairs(party.members) do
		LobbyService.broadcastForPlayer(member)
	end
end

local function leaveCurrentParty(player: Player)
	local party = playerParty[player]
	if not party then
		return
	end
	playerParty[player] = nil
	party.ready[player] = nil
	for i, member in ipairs(party.members) do
		if member == player then
			table.remove(party.members, i)
			break
		end
	end
	if #party.members == 0 then
		parties[party.id] = nil
	else
		if party.leader == player then
			party.leader = party.members[1]
		end
		party.countdown = nil
		broadcastParty(party)
	end
	LobbyService.broadcastForPlayer(player)
end

local function leaveCurrentBox(player: Player, stepOut: boolean?)
	local box = playerBox[player]
	if not box then
		return
	end
	playerBox[player] = nil
	box.ready[player] = nil
	for i, member in ipairs(box.members) do
		if member == player then
			table.remove(box.members, i)
			break
		end
	end
	if #box.members == 0 then
		box.countdown = nil
	end
	leaveGraceUntil[player] = os.clock() + 1.8

	if stepOut then
		local char = player.Character
		if char then
			char:PivotTo(CFrame.lookAt(box.exitPos, box.center))
		end
	end

	broadcastBox(box)
	LobbyService.broadcastForPlayer(player)
end

local function recalculateBoxCountdown(box: QueueBox)
	local count = #box.members
	if count == 0 then
		box.countdown = nil
		return
	end
	local allReady = true
	for _, m in ipairs(box.members) do
		if not box.ready[m] then
			allReady = false
			break
		end
	end
	if count >= box.maxPlayers or allReady then
		local fast = 4
		if box.countdown == nil or box.countdown > fast then
			box.countdown = fast
		end
	elseif box.countdown == nil then
		box.countdown = 12
	end
end

local function joinQueueBox(player: Player, box: QueueBox, teleportInside: boolean?)
	if not inLobbyPlayers[player] then
		return
	end
	if playerBox[player] == box then
		return
	end
	if #box.members >= box.maxPlayers then
		if remotes then
			remotes.Notification:FireClient(
				player,
				box.label .. " full (" .. tostring(box.maxPlayers) .. "/" .. tostring(box.maxPlayers) .. ")",
				true
			)
		end
		return
	end

	leaveCurrentParty(player)
	leaveCurrentBox(player, false)

	table.insert(box.members, player)
	box.ready[player] = box.maxPlayers == 1
	playerBox[player] = box
	recalculateBoxCountdown(box)

	if teleportInside then
		local char = player.Character
		if char then
			local slotOffset = (#box.members - 1) * 1.4 - ((#box.members - 1) * 0.7)
			char:PivotTo(
				CFrame.lookAt(
					Vector3.new(box.center.X + slotOffset, FLOOR_Y + 3.2, box.center.Z),
					Vector3.new(box.center.X, FLOOR_Y + 3.2, box.center.Z + 12)
				)
			)
		end
	end

	broadcastBox(box)
end

local function launchGroup(departing: { Player }, chapterId: string, partyCode: string?)
	if #departing == 0 then
		return
	end

	if workspace:GetAttribute("NightOccupied") and (Constants.STORY_PLACE_ID == 0 or RunService:IsStudio()) then
		for _, member in departing do
			LobbyService.sendPlayerToLobby(member)
			if remotes then
				remotes.Notification:FireClient(member, "Line in use. Wait for the next shift.", false)
			end
		end
		return
	end
	if Constants.STORY_PLACE_ID > 0 and not RunService:IsStudio() then
		local ok, err = pcall(function()
			local options: any = Instance.new("TeleportOptions")
			options.ShouldReserveServer = true
			options:SetTeleportData({
				chapterId = chapterId,
				humanCount = #departing,
				partyCode = partyCode,
			})
			TeleportService:TeleportAsync(Constants.STORY_PLACE_ID, departing, options)
		end)
		if ok then
			return
		end
		warn("[LobbyService] ReservedServer teleport failed:", err)
		for _, member in departing do
			if remotes then
				remotes.Notification:FireClient(member, "Lift unavailable. Please rejoin the queue.", true)
			end
		end
		return
	end

	for _, member in ipairs(departing) do
		inLobbyPlayers[member] = false
		if remotes then
			remotes.ModeChanged:FireClient(member, "Story")
		end
		LobbyService.broadcastForPlayer(member)
	end

	if launchCallback then
		launchCallback(departing, chapterId)
	end
end

local function launchBox(box: QueueBox)
	local departing: { Player } = {}
	for _, member in ipairs(box.members) do
		if member.Parent == Players then
			table.insert(departing, member)
		end
		playerBox[member] = nil
	end
	table.clear(box.members)
	table.clear(box.ready)
	box.countdown = nil
	updateBoxVisuals(box)
	launchGroup(departing, "ch1_orientation", nil)
end

local function launchParty(party: Party)
	local departing: { Player } = {}
	for _, member in ipairs(party.members) do
		if member.Parent == Players then
			table.insert(departing, member)
		end
		playerParty[member] = nil
	end
	parties[party.id] = nil
	launchGroup(departing, party.chapterId, party.code)
end

local function createOrJoinPrivateParty(player: Player, joinCode: string?)
	if not inLobbyPlayers[player] then
		return
	end
	leaveCurrentBox(player, true)
	leaveCurrentParty(player)

	if joinCode and #joinCode > 0 then
		local upperCode = string.upper(joinCode)
		for _, existing in pairs(parties) do
			if existing.code == upperCode and #existing.members < Constants.MAX_PLAYERS then
				table.insert(existing.members, player)
				existing.ready[player] = false
				playerParty[player] = existing
				broadcastParty(existing)
				return
			end
		end
		if remotes then
			remotes.Notification:FireClient(player, "Code not found: " .. upperCode, true)
		end
		return
	end

	partyCounter += 1
	local partyId = "PTY_" .. tostring(partyCounter)
	local party: Party = {
		id = partyId,
		chapterId = "ch1_orientation",
		queueMode = "Private",
		maxPlayers = Constants.MAX_PLAYERS,
		code = generatePartyCode(),
		leader = player,
		members = { player },
		ready = { [player] = false },
		countdown = nil,
	}
	parties[partyId] = party
	playerParty[player] = party
	broadcastParty(party)
end

local function checkPartyReady(party: Party)
	if #party.members == 0 then
		party.countdown = nil
		return
	end
	local allReady = true
	for _, member in ipairs(party.members) do
		if not party.ready[member] then
			allReady = false
			break
		end
	end
	if allReady then
		if party.countdown == nil then
			party.countdown = Constants.LOBBY_COUNTDOWN_SECONDS
		end
	else
		party.countdown = nil
	end
end

function LobbyService.sendPlayerToLobby(player: Player)
	if Constants.LOBBY_PLACE_ID > 0 and not RunService:IsStudio() then
		local ok = pcall(function()
			TeleportService:TeleportAsync(Constants.LOBBY_PLACE_ID, { player })
		end)
		if ok then
			return
		end
	end

	inLobbyPlayers[player] = true
	leaveCurrentBox(player, false)
	leaveCurrentParty(player)

	local char = player.Character
	local spawnCf = getLobbySpawnCFrame()
	if char then
		char:PivotTo(spawnCf)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = Constants.MOVEMENT.LobbyWalkSpeed
			hum.Health = hum.MaxHealth
		end
	end

	if remotes then
		remotes.ModeChanged:FireClient(player, "Lobby")
	end
	LobbyService.broadcastForPlayer(player)
	if returnCallback then
		returnCallback(player)
	end
end

function LobbyService.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	suppressLegacyAtrium()
	applyAtriumLighting()
	buildOpenGlassAtrium()
	buildElevatorQueueBays()

	local function onPlayerAdded(player: Player)
		inLobbyPlayers[player] = true
		player.CharacterAdded:Connect(function(char: Model)
			if inLobbyPlayers[player] then
				task.defer(function()
					char:PivotTo(getLobbySpawnCFrame())
					local hum = char:FindFirstChildOfClass("Humanoid")
					if hum then
						hum.WalkSpeed = Constants.MOVEMENT.LobbyWalkSpeed
					end
				end)
			end
		end)
		task.defer(function()
			if player.Parent == Players then
				remoteMap.ModeChanged:FireClient(player, "Lobby")
				LobbyService.broadcastForPlayer(player)
			end
		end)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		leaveCurrentBox(player, false)
		leaveCurrentParty(player)
		inLobbyPlayers[player] = nil
		leaveGraceUntil[player] = nil
		clearLobbyRate(player)
		clearReturnRate(player)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, p)
	end

	-- Keep legacy tag listener dormant (legacy prompts are hidden with legacy atrium)
	local function bindQueuePod(inst: Instance)
		local part = if inst:IsA("BasePart")
			then inst
			elseif inst:IsA("Model") then (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true))
			else nil
		if not part then
			return
		end
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Enabled = false
		end
	end

	CollectionService:GetInstanceAddedSignal(Constants.TAGS.LobbyQueuePod):Connect(bindQueuePod)
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.LobbyQueuePod)) do
		task.spawn(bindQueuePod, inst)
	end

	-- Client Lobby UI actions
	remoteMap.LobbyAction.OnServerEvent:Connect(function(player: Player, action: unknown, payload: unknown)
		if not allowLobbyAction(player) then
			return
		end
		local validAction = Validate.string(action, 32)
		if not validAction then
			return
		end

		if validAction == "JoinSolo" and boxes[1] then
			joinQueueBox(player, boxes[1], true)
		elseif validAction == "JoinBox" then
			local sizeIdx = Validate.integer(payload, 1, 4)
			if sizeIdx and boxes[sizeIdx] then
				joinQueueBox(player, boxes[sizeIdx], true)
			end
		elseif validAction == "JoinPublic" and boxes[4] then
			joinQueueBox(player, boxes[4], true)
		elseif validAction == "CreatePrivate" then
			createOrJoinPrivateParty(player, nil)
		elseif validAction == "JoinPrivate" then
			local code = Validate.string(payload, 8)
			if code then
				createOrJoinPrivateParty(player, code)
			end
		elseif validAction == "ToggleReady" then
			local box = playerBox[player]
			if box then
				box.ready[player] = not (box.ready[player] == true)
				recalculateBoxCountdown(box)
				broadcastBox(box)
			else
				local party = playerParty[player]
				if party then
					party.ready[player] = not (party.ready[player] == true)
					checkPartyReady(party)
					broadcastParty(party)
				end
			end
		elseif validAction == "LeaveQueue" or validAction == "LeaveBox" then
			leaveCurrentBox(player, true)
			leaveCurrentParty(player)
		elseif validAction == "SelectChapter" then
			local party = playerParty[player]
			local ch = Validate.string(payload, 40)
			if party and party.leader == player and ch and isValidChapter(ch) then
				party.chapterId = ch
				broadcastParty(party)
			end
		elseif validAction == "ToggleSubtitles" then
			local data = ProgressionService.get(player)
			ProgressionService.setSubtitlesEnabled(player, not data.subtitlesEnabled)
			LobbyService.broadcastForPlayer(player)
		end
	end)

	remoteMap.ReturnToLobby.OnServerEvent:Connect(function(player: Player)
		if not allowReturnAction(player) or LobbyService.isPlayerInLobby(player) then
			return
		end
		LobbyService.sendPlayerToLobby(player)
	end)

	-- Server-authoritative Walk-In Elevator Bay detection (5 Hz) + Countdown ticker (1 Hz)
	local zoneAccum = 0
	local tickAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		zoneAccum += dt
		if zoneAccum >= 0.2 then
			zoneAccum = 0
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				if not inLobbyPlayers[player] then
					continue
				end
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root then
					continue
				end
				local pos = root.Position
				local currentBox = playerBox[player]

				if currentBox then
					local dx = math.abs(pos.X - currentBox.center.X)
					local dz = math.abs(pos.Z - currentBox.center.Z)
					if dx > (currentBox.halfSize + 0.85) or dz > (currentBox.halfSize + 0.85) then
						leaveCurrentBox(player, false)
					end
				elseif now >= (leaveGraceUntil[player] or 0) and playerParty[player] == nil then
					for _, box in ipairs(boxes) do
						local dx = math.abs(pos.X - box.center.X)
						local dz = math.abs(pos.Z - box.center.Z)
						if dx <= box.halfSize and dz <= box.halfSize and pos.Y > -2 then
							joinQueueBox(player, box, false)
							break
						end
					end
				end
			end
		end

		tickAccum += dt
		if tickAccum < 1 then
			return
		end
		tickAccum = 0

		for _, box in ipairs(boxes) do
			if box.countdown ~= nil then
				if facilityOccupied() then
					updateBoxVisuals(box)
					continue
				end
				box.countdown -= 1
				if box.countdown <= 0 then
					launchBox(box)
				else
					broadcastBox(box)
				end
			end
		end

		local toLaunch: { Party } = {}
		for _, party in pairs(parties) do
			if party.countdown ~= nil then
				if facilityOccupied() then
					continue
				end
				party.countdown -= 1
				if party.countdown <= 0 then
					table.insert(toLaunch, party)
				else
					broadcastParty(party)
				end
			end
		end
		for _, party in ipairs(toLaunch) do
			if not facilityOccupied() then
				launchParty(party)
			end
		end
	end)
end

return LobbyService
