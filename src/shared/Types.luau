--!strict

export type ShiftPhase = string
export type MovementPosture = string
export type TaskKind = string
export type GameMode = string -- "Lobby" | "Story"

export type ObjectiveView = {
	id: string,
	kind: TaskKind,
	title: string,
	department: string,
	completed: boolean,
	cooperative: boolean,
	distorted: boolean?,
}

export type PlayerSnapshot = {
	userId: number,
	employeeId: string,
	clearance: number,
	suspicion: number,
	stamina: number,
	alive: boolean,
	carryingDocument: string?,
	escaped: boolean,
	disrupted: boolean,
	evidenceCount: number,
}

export type DepartmentMemberView = {
	employeeId: string,
	displayName: string,
	clearance: number,
	alive: boolean,
	escaped: boolean,
	isAi: boolean,
}

export type ShiftSnapshot = {
	mode: GameMode,
	chapterId: string,
	chapterTitle: string,
	storyBeat: string,
	phase: ShiftPhase,
	shiftNumber: number,
	timeRemaining: number,
	tension: number,
	lockdownActive: boolean,
	overrideComplete: boolean,
	tasksCompleted: number,
	tasksTarget: number,
	evidenceFound: number,
	evidenceTarget: number,
	enemyState: string,
	humanCount: number,
	aiCount: number,
	selfState: PlayerSnapshot,
	objectives: { ObjectiveView },
	roster: { DepartmentMemberView },
	recallDiscovered: boolean?,
}

export type TerminalPuzzle = {
	sessionId: string,
	terminalId: string,
	department: string,
	header: string,
	ruleText: string,
	records: { { index: number, code: string, metric: number, corrupted: boolean } },
	corruptedIndices: { number },
	anomalyBanner: string?,
}

export type RepairPuzzle = {
	sessionId: string,
	equipmentId: string,
	department: string,
	targetMin: number,
	targetMax: number,
	requiredHits: number,
	startedAt: number,
	speed: number,
}

export type HorrorCuePayload = {
	kind: string,
	intensity: number,
	message: string?,
	origin: { number }?,
}

export type DisruptionCuePayload = {
	kind: string,
	duration: number,
	headline: string,
	detail: string,
}

export type DialogueCuePayload = {
	speaker: string,
	role: string,
	text: string,
	duration: number,
	urgent: boolean?,
	npcId: string?,
	lineKey: string?,
}

export type CinematicShot = {
	title: string,
	subtitle: string,
	duration: number,
	cameraPos: { number },
	lookAt: { number },
}

export type CinematicCuePayload = {
	cinematicId: string,
	skippable: boolean,
	shots: { CinematicShot },
}

export type LobbyPartyMember = {
	userId: number,
	name: string,
	ready: boolean,
	isLeader: boolean,
}

export type LobbySnapshot = {
	inLobby: boolean,
	selectedChapterId: string,
	queueMode: string, -- "Solo" | "Duo" | "Trio" | "Squad" | "Public" | "Private"
	activeBoxLabel: string?,
	maxPlayers: number,
	partyCode: string?,
	countdown: number?,
	members: { LobbyPartyMember },
	preferUniform: boolean,
	subtitlesEnabled: boolean,
	chaptersCompleted: { [string]: boolean },
	shiftsCompleted: number,
	shiftsFailed: number,
}

export type ScalingProfile = {
	humanCount: number,
	aiCount: number,
	tasksTarget: number,
	evidenceTarget: number,
	overrideRequired: number,
	enemySpeedScale: number,
	enemyDetectionScale: number,
}

export type CctvCameraStatus = "Online" | "Motion" | "Viewed" | "Looped"

export type CctvCameraSnapshot = {
	cameraId: string,
	department: string,
	status: CctvCameraStatus,
	loopRemaining: number,
	cooldownRemaining: number,
	panRatio: number,
	weakSignal: boolean,
}

export type CctvRosterEntry = {
	name: string,
	zone: string,
	status: string,
	isAi: boolean,
}

export type CctvStatePayload = {
	active: boolean,
	consoleId: string?,
	selectedCameraId: string?,
	cameras: { CctvCameraSnapshot }?,
	roster: { CctvRosterEntry }?,
	pingCooldownRemaining: number?,
	serverTime: number?,
}

export type CctvActionPayload = {
	action: "Enter" | "Exit" | "Select" | "Pan" | "Loop" | "Ping",
	cameraId: string?,
	panRatio: number?,
}

export type SpectateTeammate = {
	userId: number,
	displayName: string,
	employeeId: string,
}

export type CaptureDeathPayload = {
	employeeId: string,
	killerName: string,
	killerPos: { number }?,
	killerLook: { number }?,
	canSpectate: boolean,
	survivingTeammates: { SpectateTeammate },
	teamWiped: boolean,
}

export type EncounterCuePayload = {
	encounterId: string,
	stage: number,
	kind: string,
	headline: string?,
	detail: string?,
	origin: { number }?,
	duration: number,
}

export type SpectateActionPayload = {
	action: "Next" | "Prev" | "Stop",
}

export type SpectateUpdatePayload = {
	active: boolean,
	targetUserId: number?,
	targetName: string?,
	targetEmployeeId: string?,
	index: number?,
	total: number?,
}

export type MonetizationActionPayload = {
	action: string,
	itemId: string?,
	targetUserId: number?,
	modifierId: string?,
}

export type MonetizationSnapshot = {
	scrip: number,
	ownedIds: { [string]: boolean },
	equippedTorch: string,
	equippedLanyard: string,
	equippedSuit: string,
	hasOversightPass: boolean,
	reinstatementsUsed: number,
	maxReinstatements: number,
	reinstatementVouchers: number,
	activeModifiers: { string },
	modifierBonus: number,
	studioMockEnabled: boolean,
	lastNotice: string?,
}

export type HandbookSyncPayload = {
	unlockedEvidenceIds: { [string]: boolean },
	unlockedRecallIds: { [string]: boolean },
	recallCount: number,
	recallTotal: number,
	phase: string,
	latestEntryId: string?,
}

export type OversightPingPayload = {
	cameraId: string?,
	worldPos: { number }?,
}

export type OversightPingBroadcast = {
	fromEmployeeId: string,
	label: string,
	worldPos: { number },
	expiresAt: number,
}

return {}
