--!strict

local Constants = {}

Constants.CORPORATION_NAME = "MERIDIAN BIOTECH"
Constants.FACILITY_NAME = "ANNEX 06 — COGNITIVE CONTINUITY"
Constants.SECURITY_LEAD = "Mr. Crane"
Constants.SECURITY_DESIGNATION = "PROCTOR-06"

-- Configure these PlaceIds when publishing multi-place experiences on Roblox.
-- Leaving at 0 enables seamless in-place Lobby <-> Annex 06 transitions in Studio.
Constants.LOBBY_PLACE_ID = 0
Constants.STORY_PLACE_ID = 0

Constants.MAX_PLAYERS = 4
Constants.DEPARTMENT_SIZE = 4
Constants.SHIFT_DURATION_SECONDS = 1500
Constants.ROUND_RESET_DELAY_SECONDS = 8
Constants.LOBBY_COUNTDOWN_SECONDS = 6

Constants.TAGS = {
	ClockIn = "AftershiftClockIn",
	Terminal = "AftershiftTerminal",
	DocumentPickup = "AftershiftDocumentPickup",
	DocumentDrop = "AftershiftDocumentDrop",
	Equipment = "AftershiftEquipment",
	Machinery = "AftershiftMachinery",
	Evidence = "AftershiftEvidence",
	ClearanceCard = "AftershiftClearanceCard",
	Door = "AftershiftDoor",
	Elevator = "AftershiftElevator",
	OverrideConsole = "AftershiftOverrideConsole",
	CctvConsole = "AftershiftCctvConsole",
	Camera = "AftershiftCamera",
	Light = "AftershiftLight",
	AnomalyProp = "AftershiftAnomalyProp",
	PatrolNode = "AftershiftPatrolNode",
	-- Phase 2 environment tags
	LobbySpawn = "AftershiftLobbySpawn",
	LobbyQueuePod = "AftershiftLobbyQueuePod",
	NpcSpawn = "AftershiftNpcSpawn",
	CinematicCamera = "AftershiftCinematicCamera",
}

Constants.REMOTES = {
	FolderName = "AftershiftRemotes",
	-- Client -> Server
	MovementState = "MovementState",
	SubmitTerminal = "SubmitTerminal",
	SubmitRepair = "SubmitRepair",
	RequestReset = "RequestReset",
	LobbyAction = "LobbyAction",
	AvatarOption = "AvatarOption",
	SkipCinematic = "SkipCinematic",
	ReturnToLobby = "ReturnToLobby",
	CctvAction = "CctvAction",
	SpectateAction = "SpectateAction",
	FlashlightToggle = "FlashlightToggle",
	MonetizationAction = "MonetizationAction",
	OversightPing = "OversightPing",
	-- Server -> Client
	ShiftSnapshot = "ShiftSnapshot",
	TaskPrompt = "TaskPrompt",
	HorrorCue = "HorrorCue",
	DisruptionCue = "DisruptionCue",
	Notification = "Notification",
	SurveillanceAlert = "SurveillanceAlert",
	LobbySnapshot = "LobbySnapshot",
	DialogueCue = "DialogueCue",
	CinematicCue = "CinematicCue",
	ModeChanged = "ModeChanged",
	CctvState = "CctvState",
	PlayerCaptured = "PlayerCaptured",
	EncounterCue = "EncounterCue",
	MonetizationSnapshot = "MonetizationSnapshot",
	HandbookSync = "HandbookSync",
}

Constants.PHASES = {
	Lobby = "Lobby",
	ClockIn = "ClockIn",
	Routine = "Routine",
	Anomalies = "Anomalies",
	Investigation = "Investigation",
	Lockdown = "Lockdown",
	Escape = "Escape",
	Victory = "Victory",
	Failed = "Failed",
}

Constants.CLEARANCE_LABELS = {
	[1] = "L1 — ASSOCIATE",
	[2] = "L2 — TECHNICIAN",
	[3] = "L3 — SUPERVISOR",
}

Constants.DEPARTMENTS = {
	Index = "01 INDEX",
	Audit = "02 AUDIT",
	Assay = "03 ASSAY",
	Watch = "04 WATCH",
	Corridor = "CENTRAL CORRIDOR",
	Lift = "LIFT / 06",
	Lobby = "RECRUITMENT ATRIUM",
}

Constants.MOVEMENT = {
	WalkSpeed = 12,
	SprintSpeed = 19,
	CrouchSpeed = 7,
	LobbyWalkSpeed = 16,
	MaxStamina = 100,
	SprintDrainPerSecond = 22,
	StaminaRegenPerSecond = 16,
	StaminaRegenDelaySeconds = 1.2,
	ExhaustedThreshold = 15,
	StandCameraOffsetY = 0,
	CrouchCameraOffsetY = -1.6,
	WalkNoiseRadius = 18,
	SprintNoiseRadius = 42,
	CrouchNoiseRadius = 6,
}

Constants.SUSPICION = {
	Max = 100,
	DecayPerSecond = 1.2,
	CameraSightPerSecond = 16,
	RestrictedDoorBump = 12,
	RepairFailureNoise = 14,
	TerminalError = 8,
	AlertThreshold = 45,
	-- Mr. Crane (PROCTOR-06) alert threshold; identifier retained for compatibility
	ProctorSummonThreshold = 75,
}

Constants.DEATH = {
	CinematicDurationSeconds = 6.5,
	HiddenVoidY = -140,
}

Constants.ENEMY = {
	PatrolSpeed = 10,
	InvestigateSpeed = 13,
	PursueSpeed = 13.2,
	SearchSpeed = 11.5,
	VisionRange = 48,
	VisionFovDegrees = 95,
	HearingMultiplier = 1.0,
	AttackRange = 4.25,
	AttackDamage = 36,
	AttackCooldown = 3.2,
	AttackRecovery = 2.9,
	SearchDurationSeconds = 10,
	DetectionGainPerSecond = 0.78,
	DetectionDecayPerSecond = 0.65,
}

Constants.CCTV = {
	LoopDurationSeconds = 20,
	LoopCooldownSeconds = 45,
	PingCooldownSeconds = 6,
	ConsoleRange = 14,
	MaxOperatorRange = 18,
}

Constants.PALETTE = {
	Ink = { 24, 40, 49 },
	Teal = { 35, 97, 104 },
	Screen = { 16, 58, 57 },
	Paper = { 230, 225, 206 },
	Metal = { 118, 133, 134 },
	Amber = { 243, 163, 49 },
	Mint = { 135, 255, 227 },
	Alert = { 214, 73, 51 },
}

return Constants
