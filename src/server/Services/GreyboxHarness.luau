--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local GreyboxHarness = {}

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local INK = rgb(Constants.PALETTE.Ink)
local TEAL = rgb(Constants.PALETTE.Teal)
local SCREEN = rgb(Constants.PALETTE.Screen)
local PAPER = rgb(Constants.PALETTE.Paper)
local METAL = rgb(Constants.PALETTE.Metal)
local AMBER = rgb(Constants.PALETTE.Amber)
local MINT = rgb(Constants.PALETTE.Mint)

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = if canCollide == nil then true else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function addSign(part: BasePart, text: string, face: Enum.NormalId, textColor: Color3?, bgColor: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = bgColor or INK
	label.BackgroundTransparency = if bgColor then 0 else 1
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = textColor or PAPER
	label.Text = text
	label.Parent = gui
end

function GreyboxHarness.ensureTestFacility()
	-- Stand down automatically if Astra's tagged environment is already in Workspace
	if #CollectionService:GetTagged(Constants.TAGS.ClockIn) > 0 then
		return
	end

	local existing = workspace:FindFirstChild("AftershiftGreybox")
	if existing then
		existing:Destroy()
	end

	-- Atmospheric retro-corporate lighting (balanced fluorescent sterile tone)
	Lighting.ClockTime = 0
	Lighting.Brightness = 0.55
	Lighting.ExposureCompensation = -0.35
	Lighting.Ambient = Color3.fromRGB(28, 38, 42)
	Lighting.OutdoorAmbient = Color3.fromRGB(12, 18, 22)
	Lighting.FogEnd = 160
	Lighting.FogColor = Color3.fromRGB(14, 24, 29)

	local root = Instance.new("Folder")
	root.Name = "AftershiftGreybox"
	root.Parent = workspace

	-- Floor & Ceiling (80x100 matching src/art/annex.py)
	makePart(
		root,
		"Floor",
		Vector3.new(80, 1, 100),
		CFrame.new(0, -0.5, 0),
		Color3.fromRGB(83, 95, 98),
		Enum.Material.Concrete
	)
	makePart(root, "Ceiling", Vector3.new(80, 0.8, 100), CFrame.new(0, 12.4, 0), Color3.fromRGB(187, 196, 187))
	makePart(
		root,
		"CorridorFloor",
		Vector3.new(12, 0.08, 98),
		CFrame.new(0, 0.04, 0),
		Color3.fromRGB(155, 175, 170),
		Enum.Material.Marble
	)

	-- Outer perimeter walls
	makePart(root, "WestWall", Vector3.new(1, 12, 100), CFrame.new(-39.5, 6, 0), Color3.fromRGB(215, 217, 204))
	makePart(root, "EastWall", Vector3.new(1, 12, 100), CFrame.new(39.5, 6, 0), Color3.fromRGB(215, 217, 204))
	makePart(root, "NorthWall", Vector3.new(80, 12, 1), CFrame.new(0, 6, -49.5), Color3.fromRGB(215, 217, 204))
	makePart(root, "SouthWall", Vector3.new(80, 12, 1), CFrame.new(0, 6, 49.5), Color3.fromRGB(215, 217, 204))

	-- Room divider walls (North/South split at Z=0)
	makePart(root, "WestSplitWall", Vector3.new(33, 12, 0.8), CFrame.new(-22.5, 6, 0), Color3.fromRGB(215, 217, 204))
	makePart(root, "EastSplitWall", Vector3.new(33, 12, 0.8), CFrame.new(22.5, 6, 0), Color3.fromRGB(215, 217, 204))

	-- Corridor walls with 8-stud doorways at Z = -20 and Z = +20
	for _, side in ipairs({ -1, 1 }) do
		local x = side * 6
		makePart(root, "CorrWallA", Vector3.new(0.6, 12, 16), CFrame.new(x, 6, -32), Color3.fromRGB(215, 217, 204))
		makePart(root, "CorrWallB", Vector3.new(0.6, 12, 16), CFrame.new(x, 6, -8), Color3.fromRGB(215, 217, 204))
		makePart(root, "CorrWallC", Vector3.new(0.6, 12, 16), CFrame.new(x, 6, 8), Color3.fromRGB(215, 217, 204))
		makePart(root, "CorrWallD", Vector3.new(0.6, 12, 16), CFrame.new(x, 6, 32), Color3.fromRGB(215, 217, 204))
		makePart(root, "CorrWallN", Vector3.new(0.6, 12, 10), CFrame.new(x, 6, -45), Color3.fromRGB(215, 217, 204))
		makePart(root, "CorrWallS", Vector3.new(0.6, 12, 10), CFrame.new(x, 6, 45), Color3.fromRGB(215, 217, 204))
	end

	-- Ceiling troffer lights (tagged AftershiftLight)
	for _, x in ipairs({ -22, 0, 22 }) do
		for z = -36, 36, 24 do
			local lamp = makePart(
				root,
				"Troffer",
				Vector3.new(3.2, 0.2, 5.2),
				CFrame.new(x, 11.7, z),
				Color3.fromRGB(255, 250, 223),
				Enum.Material.Neon,
				false
			)
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(224, 240, 232)
			pl.Range = 28
			pl.Brightness = 0.45
			pl.Parent = lamp
			CollectionService:AddTag(lamp, Constants.TAGS.Light)
		end
	end

	-- Department Doors (Clearance L1/L1/L2/L3)
	local doorSpecs = {
		{ id = "DOOR-01", dept = Constants.DEPARTMENTS.Index, clr = 1, pos = Vector3.new(-6, 4.5, -20) },
		{ id = "DOOR-02", dept = Constants.DEPARTMENTS.Audit, clr = 1, pos = Vector3.new(-6, 4.5, 20) },
		{ id = "DOOR-03", dept = Constants.DEPARTMENTS.Assay, clr = 2, pos = Vector3.new(6, 4.5, -20) },
		{ id = "DOOR-04", dept = Constants.DEPARTMENTS.Watch, clr = 3, pos = Vector3.new(6, 4.5, 20) },
	}
	for _, d in ipairs(doorSpecs) do
		local color = if d.clr == 3 then AMBER elseif d.clr == 2 then TEAL else METAL
		local panel = makePart(root, d.id, Vector3.new(0.5, 9, 8), CFrame.new(d.pos), color, Enum.Material.Metal)
		panel:SetAttribute("DoorId", d.id)
		panel:SetAttribute("Department", d.dept)
		panel:SetAttribute("RequiredClearance", d.clr)
		panel:SetAttribute("OpenOffset", Vector3.new(0, 8.6, 0))
		addSign(panel, d.dept .. "\nL" .. tostring(d.clr), Enum.NormalId.Right, PAPER, INK)
		addSign(panel, d.dept .. "\nL" .. tostring(d.clr), Enum.NormalId.Left, PAPER, INK)
		CollectionService:AddTag(panel, Constants.TAGS.Door)
	end

	-- Annex arrival pad (disabled as default spawn so players arrive in Recruitment Lobby first)
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "AnnexSpawn"
	spawnLoc.Anchored = true
	spawnLoc.Enabled = false
	spawnLoc.Size = Vector3.new(8, 0.4, 8)
	spawnLoc.CFrame = CFrame.new(0, 0.2, 42)
	spawnLoc.Color = TEAL
	spawnLoc.Neutral = true
	spawnLoc.Parent = root

	-- Clock-in Kiosk (Central Corridor near South Lift)
	local clockIn =
		makePart(root, "ClockInKiosk", Vector3.new(2.2, 5.2, 1.4), CFrame.new(3.8, 2.6, 36), INK, Enum.Material.Metal)
	addSign(clockIn, "MERIDIAN BIOTECH\nCLOCK IN", Enum.NormalId.Front, MINT, SCREEN)
	CollectionService:AddTag(clockIn, Constants.TAGS.ClockIn)

	-- North Escape Lift
	local escapeLift =
		makePart(root, "NorthEscapeLift", Vector3.new(8, 9, 1.2), CFrame.new(0, 4.5, -48.2), TEAL, Enum.Material.Metal)
	escapeLift:SetAttribute("ElevatorId", "LIFT-NORTH")
	escapeLift:SetAttribute("Role", "Escape")
	escapeLift:SetAttribute("RequiredClearance", 3)
	addSign(escapeLift, "LIFT / 06\nEXTRACTION", Enum.NormalId.Back, MINT, INK)
	CollectionService:AddTag(escapeLift, Constants.TAGS.Elevator)

	-- 01 INDEX: Terminal + Evidence Log 1 + Anomaly Prop
	local term1 = makePart(
		root,
		"Terminal_Index",
		Vector3.new(3.4, 3.6, 2.2),
		CFrame.new(-22, 1.8, -22),
		SCREEN,
		Enum.Material.Metal
	)
	term1:SetAttribute("TerminalId", "TERM-01")
	term1:SetAttribute("Department", Constants.DEPARTMENTS.Index)
	term1:SetAttribute("MinClearance", 1)
	addSign(term1, "> SHIFT 06\n  01 INDEX\n  AWAITING _", Enum.NormalId.Front, MINT, SCREEN)
	CollectionService:AddTag(term1, Constants.TAGS.Terminal)

	local docPickup = makePart(root, "DossierPickup", Vector3.new(1.8, 0.5, 2.2), CFrame.new(-16, 2.8, -14), AMBER)
	docPickup:SetAttribute("DocumentId", "DOC-01")
	docPickup:SetAttribute("Title", "ANNEX-06 CONTINUITY DOSSIER")
	docPickup:SetAttribute("Department", Constants.DEPARTMENTS.Index)
	CollectionService:AddTag(docPickup, Constants.TAGS.DocumentPickup)
	makePart(
		root,
		"PickupDesk",
		Vector3.new(6, 2.5, 3.2),
		CFrame.new(-16, 1.25, -14),
		Color3.fromRGB(137, 84, 56),
		Enum.Material.Wood
	)

	local chairProp = makePart(
		root,
		"SwivelAnomaly",
		Vector3.new(2.4, 3.2, 2.4),
		CFrame.new(-28, 1.6, -12),
		TEAL,
		Enum.Material.Fabric
	)
	chairProp:SetAttribute("PropId", "CHAIR-01")
	chairProp:SetAttribute("AltOffset", Vector3.new(4, 0, 5))
	CollectionService:AddTag(chairProp, Constants.TAGS.AnomalyProp)

	-- 02 AUDIT: Document Drop + L2 Clearance Card + Evidence Log 1
	local docDrop =
		makePart(root, "AuditDropBox", Vector3.new(3, 3.4, 2), CFrame.new(-22, 1.7, 22), INK, Enum.Material.Metal)
	docDrop:SetAttribute("DropId", "DROP-01")
	docDrop:SetAttribute("Department", Constants.DEPARTMENTS.Audit)
	addSign(docDrop, "02 AUDIT\nDOSSIER INTAKE", Enum.NormalId.Front, PAPER, TEAL)
	CollectionService:AddTag(docDrop, Constants.TAGS.DocumentDrop)

	local cardL2 =
		makePart(root, "CardL2", Vector3.new(1.4, 0.25, 2.0), CFrame.new(-30, 2.7, 26), AMBER, Enum.Material.Neon)
	cardL2:SetAttribute("CardId", "CARD-L2")
	cardL2:SetAttribute("GrantClearance", 2)
	cardL2:SetAttribute("Department", Constants.DEPARTMENTS.Assay)
	CollectionService:AddTag(cardL2, Constants.TAGS.ClearanceCard)
	makePart(root, "CardL2Desk", Vector3.new(5, 2.5, 3), CFrame.new(-30, 1.25, 26), PAPER)

	local ev1 =
		makePart(root, "Evidence_01", Vector3.new(1.8, 0.4, 1.4), CFrame.new(-14, 2.7, 30), MINT, Enum.Material.Neon)
	ev1:SetAttribute("EvidenceId", "EV-01")
	ev1:SetAttribute("SubjectCode", "S-0589")
	ev1:SetAttribute("LogText", "They altered our terminal memos in 01 INDEX. The L3 badge is hidden inside 03 ASSAY.")
	ev1:SetAttribute("Department", Constants.DEPARTMENTS.Audit)
	CollectionService:AddTag(ev1, Constants.TAGS.Evidence)
	makePart(root, "Ev1Desk", Vector3.new(4.5, 2.5, 2.8), CFrame.new(-14, 1.25, 30), PAPER)

	-- 03 ASSAY: Malfunctioning Relay + Bio-Containment Machinery + L3 Card + Evidence Log 2
	local equip =
		makePart(root, "RelayEquipment", Vector3.new(3.2, 4.4, 2), CFrame.new(18, 2.2, -28), AMBER, Enum.Material.Metal)
	equip:SetAttribute("EquipmentId", "EQ-01")
	equip:SetAttribute("Department", Constants.DEPARTMENTS.Assay)
	equip:SetAttribute("MinClearance", 2)
	addSign(equip, "RELAY EQ-01\nFAULT", Enum.NormalId.Front, INK, AMBER)
	CollectionService:AddTag(equip, Constants.TAGS.Equipment)

	local mach = makePart(
		root,
		"BioContainmentUnit",
		Vector3.new(5, 6.5, 4),
		CFrame.new(28, 3.25, -18),
		TEAL,
		Enum.Material.Metal
	)
	mach:SetAttribute("MachineId", "MACH-01")
	mach:SetAttribute("Department", Constants.DEPARTMENTS.Assay)
	mach:SetAttribute("MinClearance", 2)
	mach:SetAttribute(
		"AnomalyNote",
		"ASSAY LOG: SUBJECTS M-0601..M-0604 ARE REGISTERED AS PERMANENT RESIDENTS OF ANNEX 06."
	)
	addSign(mach, "ASSAY UNIT 03\n+03.6 C", Enum.NormalId.Left, MINT, INK)
	CollectionService:AddTag(mach, Constants.TAGS.Machinery)

	local cardL3 =
		makePart(root, "CardL3", Vector3.new(1.4, 0.25, 2.0), CFrame.new(32, 2.7, -30), MINT, Enum.Material.Neon)
	cardL3:SetAttribute("CardId", "CARD-L3")
	cardL3:SetAttribute("GrantClearance", 3)
	cardL3:SetAttribute("Department", Constants.DEPARTMENTS.Watch)
	CollectionService:AddTag(cardL3, Constants.TAGS.ClearanceCard)
	makePart(root, "CardL3Bench", Vector3.new(5, 2.5, 3), CFrame.new(32, 1.25, -30), PAPER)

	local ev2 =
		makePart(root, "Evidence_02", Vector3.new(1.8, 0.4, 1.4), CFrame.new(20, 2.7, -10), MINT, Enum.Material.Neon)
	ev2:SetAttribute("EvidenceId", "EV-02")
	ev2:SetAttribute("SubjectCode", "S-0594")
	ev2:SetAttribute(
		"LogText",
		"Lockdown triggers automatically once evidence is logged. Override console is inside 04 WATCH."
	)
	ev2:SetAttribute("Department", Constants.DEPARTMENTS.Assay)
	CollectionService:AddTag(ev2, Constants.TAGS.Evidence)
	makePart(root, "Ev2Bench", Vector3.new(4.5, 2.5, 2.8), CFrame.new(20, 1.25, -10), PAPER)

	-- 04 WATCH: Lockdown Override Console
	local override = makePart(
		root,
		"LockdownOverride",
		Vector3.new(4.5, 4.2, 2.2),
		CFrame.new(24, 2.1, 32),
		INK,
		Enum.Material.Metal
	)
	override:SetAttribute("ConsoleId", "OVR-04")
	override:SetAttribute("Department", Constants.DEPARTMENTS.Watch)
	override:SetAttribute("RequiredClearance", 3)
	addSign(override, "04 WATCH\nLOCKDOWN OVERRIDE", Enum.NormalId.Back, AMBER, SCREEN)
	CollectionService:AddTag(override, Constants.TAGS.OverrideConsole)

	-- 04 WATCH: Interactive CCTV Console
	local cctvConsole =
		makePart(root, "CctvConsole", Vector3.new(8, 3.2, 2.2), CFrame.new(24, 1.6, 44), INK, Enum.Material.Metal)
	cctvConsole:SetAttribute("ConsoleId", "CCTV-04")
	cctvConsole:SetAttribute("Department", Constants.DEPARTMENTS.Watch)
	addSign(cctvConsole, "04 WATCH\nCCTV CONSOLE", Enum.NormalId.Front, MINT, SCREEN)
	CollectionService:AddTag(cctvConsole, Constants.TAGS.CctvConsole)

	-- Security Cameras in Central Corridor
	local cam1 = makePart(
		root,
		"Camera_North",
		Vector3.new(1.2, 0.8, 1.8),
		CFrame.new(0, 10.2, -32) * CFrame.Angles(math.rad(-18), math.rad(180), 0),
		INK,
		Enum.Material.Metal,
		false
	)
	cam1:SetAttribute("CameraId", "CAM-01")
	cam1:SetAttribute("Department", Constants.DEPARTMENTS.Corridor)
	cam1:SetAttribute("Range", 38)
	CollectionService:AddTag(cam1, Constants.TAGS.Camera)

	local cam2 = makePart(
		root,
		"Camera_South",
		Vector3.new(1.2, 0.8, 1.8),
		CFrame.new(0, 10.2, 12) * CFrame.Angles(math.rad(-18), 0, 0),
		INK,
		Enum.Material.Metal,
		false
	)
	cam2:SetAttribute("CameraId", "CAM-02")
	cam2:SetAttribute("Department", Constants.DEPARTMENTS.Corridor)
	cam2:SetAttribute("Range", 38)
	CollectionService:AddTag(cam2, Constants.TAGS.Camera)

	-- Patrol Nodes for Mr. Crane (PROCTOR-06)
	local patrolCoords = {
		Vector3.new(0, 1, -36),
		Vector3.new(0, 1, -18),
		Vector3.new(0, 1, 0),
		Vector3.new(0, 1, 20),
		Vector3.new(0, 1, 34),
		Vector3.new(-16, 1, -20),
		Vector3.new(16, 1, -20),
		Vector3.new(16, 1, 20),
	}
	for i, pos in ipairs(patrolCoords) do
		local node = makePart(
			root,
			"PatrolNode_" .. tostring(i),
			Vector3.new(1, 0.2, 1),
			CFrame.new(pos),
			METAL,
			Enum.Material.SmoothPlastic,
			false
		)
		node.Transparency = 1
		node:SetAttribute("Order", i)
		CollectionService:AddTag(node, Constants.TAGS.PatrolNode)
	end

	-- 3rd Subject Evidence Log (for 3-4 player scaling)
	local ev3 =
		makePart(root, "Evidence_03", Vector3.new(1.8, 0.4, 1.4), CFrame.new(-30, 2.7, -30), MINT, Enum.Material.Neon)
	ev3:SetAttribute("EvidenceId", "EV-03")
	ev3:SetAttribute("SubjectCode", "S-0600")
	ev3:SetAttribute(
		"LogText",
		"Department roster is always held at four. If someone disappears, Meridian replaces them by morning."
	)
	ev3:SetAttribute("Department", Constants.DEPARTMENTS.Index)
	CollectionService:AddTag(ev3, Constants.TAGS.Evidence)
	makePart(root, "Ev3Desk", Vector3.new(4.5, 2.5, 2.8), CFrame.new(-30, 1.25, -30), PAPER)

	-- Recruitment Atrium (Public Lobby Zone at Z = +155..+195)
	local lobbyFolder = Instance.new("Folder")
	lobbyFolder.Name = "RecruitmentLobby"
	lobbyFolder.Parent = root

	makePart(
		lobbyFolder,
		"LobbyFloor",
		Vector3.new(44, 1, 40),
		CFrame.new(0, -0.5, 175),
		Color3.fromRGB(155, 175, 170),
		Enum.Material.Marble
	)
	makePart(
		lobbyFolder,
		"LobbyCeiling",
		Vector3.new(44, 0.8, 40),
		CFrame.new(0, 14, 175),
		Color3.fromRGB(187, 196, 187)
	)
	makePart(lobbyFolder, "LobbyWallN", Vector3.new(44, 14, 1), CFrame.new(0, 7, 155), Color3.fromRGB(215, 217, 204))
	makePart(lobbyFolder, "LobbyWallS", Vector3.new(44, 14, 1), CFrame.new(0, 7, 195), Color3.fromRGB(215, 217, 204))
	makePart(lobbyFolder, "LobbyWallW", Vector3.new(1, 14, 40), CFrame.new(-22, 7, 175), Color3.fromRGB(215, 217, 204))
	makePart(lobbyFolder, "LobbyWallE", Vector3.new(1, 14, 40), CFrame.new(22, 7, 175), Color3.fromRGB(215, 217, 204))

	local lobbySign = makePart(
		lobbyFolder,
		"AtriumHeader",
		Vector3.new(18, 3.2, 0.3),
		CFrame.new(0, 10.5, 155.8),
		INK,
		Enum.Material.Metal
	)
	addSign(lobbySign, "MERIDIAN BIOTECH\nRECRUITMENT ATRIUM", Enum.NormalId.Back, MINT, INK)

	local receptionDesk = makePart(
		lobbyFolder,
		"ReceptionDesk",
		Vector3.new(10, 3.2, 3),
		CFrame.new(0, 1.6, 165),
		Color3.fromRGB(137, 84, 56),
		Enum.Material.Wood
	)
	addSign(receptionDesk, "INTAKE DESK // CLARA VANCE", Enum.NormalId.Back, PAPER, INK)

	local lobbyLight = makePart(
		lobbyFolder,
		"LobbyLight",
		Vector3.new(8, 0.2, 8),
		CFrame.new(0, 13.4, 175),
		Color3.fromRGB(255, 250, 223),
		Enum.Material.Neon,
		false
	)
	local lpl = Instance.new("PointLight")
	lpl.Color = Color3.fromRGB(232, 244, 238)
	lpl.Range = 46
	lpl.Brightness = 0.75
	lpl.Parent = lobbyLight

	local lobbySpawn = Instance.new("SpawnLocation")
	lobbySpawn.Name = "LobbySpawn"
	lobbySpawn.Anchored = true
	lobbySpawn.Size = Vector3.new(8, 0.4, 8)
	lobbySpawn.CFrame = CFrame.new(0, 0.2, 184)
	lobbySpawn.Color = TEAL
	lobbySpawn.Neutral = true
	lobbySpawn.Parent = lobbyFolder
	CollectionService:AddTag(lobbySpawn, Constants.TAGS.LobbySpawn)

	local podSpecs = {
		{ name = "Pod_Solo", mode = "Solo", pos = Vector3.new(-12, 0.3, 166), color = MINT },
		{ name = "Pod_Public", mode = "Public", pos = Vector3.new(0, 0.3, 172), color = TEAL },
		{ name = "Pod_Private", mode = "Private", pos = Vector3.new(12, 0.3, 166), color = AMBER },
	}
	for _, pod in ipairs(podSpecs) do
		local pad = makePart(
			lobbyFolder,
			pod.name,
			Vector3.new(5.5, 0.6, 5.5),
			CFrame.new(pod.pos),
			pod.color,
			Enum.Material.Metal
		)
		pad:SetAttribute("QueueMode", pod.mode)
		addSign(pad, string.upper(pod.mode) .. "\nPOD", Enum.NormalId.Top, INK, pod.color)
		CollectionService:AddTag(pad, Constants.TAGS.LobbyQueuePod)
	end
end

return GreyboxHarness
