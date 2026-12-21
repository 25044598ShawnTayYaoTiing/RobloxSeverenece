--!strict
--[[
	DialogueCueRegistry — Canonical narrative beat map, cue ownership/dedup registry,
	and 8-zone acoustic presets for DEAD AIR.

	Pure Luau module: zero Roblox Instance/Service dependencies so Lune unit tests
	can require and validate it directly.
]]

export type AcousticZoneId =
	"Atrium"
	| "Elevator"
	| "MainOffice"
	| "ArchiveRoom"
	| "ExecutiveOffice"
	| "Stairwell"
	| "B2Hall"
	| "EscapeTunnel"

export type CueOwner = "DeadAir" | "NpcService" | "EnemyAIService"

export type CueSpec = {
	cueId: string,
	owner: CueOwner,
	priority: number, -- 1 = ambient, 2 = prompt/banter, 3 = story/briefing, 4 = urgent/threat
	cooldownSec: number,
	cancelLowerPriority: boolean,
	subtitleFallback: string,
}

export type AcousticPreset = {
	zoneId: AcousticZoneId,
	wetLevel: number, -- dB
	dryLevel: number, -- dB
	decayTime: number, -- seconds
	earlyDelay: number, -- seconds
	lateDelay: number, -- seconds
	highCutHz: number, -- Hz
	volumeScale: number, -- non-ASMR multiplier (clear without headphones)
	attenuation: { [number]: number }, -- distance (studs) -> linear gain
}

export type NarrativeBeat = {
	beatNumber: number,
	id: string,
	title: string,
	phases: { string },
	belief: string,
	discovery: string,
	nextObjectiveRationale: string,
	reactingCast: { string },
	essentialCues: { string },
	optionalCues: { string },
	soloNote: string,
	coopNote: string,
}

local DialogueCueRegistry = {}

DialogueCueRegistry.DEFAULT_DEDUP_WINDOW_SEC = 4.0

-- Priority constants matching the cue specification.
DialogueCueRegistry.PRIORITY = {
	Ambient = 1,
	Prompt = 2,
	Story = 3,
	Urgent = 4,
}

-- Ordered 7-Beat Meridian Narrative Map aligned with docs/HANK_MIGRATION_PLAN.md.
local BEAT_LIST: { NarrativeBeat } = {
	{
		beatNumber = 1,
		id = "Attendance",
		title = "Attendance",
		phases = { "Lobby", "Lift", "Brew", "Pour", "Pickup" },
		belief = "This is a routine morning orientation on Annex 06 before anyone touches a terminal.",
		discovery = "A fifth cup is already warm, and the atrium speaker clicks as if it recorded your breath before you stepped inside.",
		nextObjectiveRationale = "Start the galley brewer and carry a mug into 01 INDEX so morning calibration can unlock every desk.",
		reactingCast = { "Clara Vance", "Officer Gideon Rook", "Toby Mercer", "Mina Cho", "Ben Vale", "Elena Park" },
		essentialCues = { "pa.lift_arrival", "ben.coffee_intro" },
		optionalCues = { "pa.arrival_followup", "office.coffee_smalltalk", "npc.prompt" },
		soloNote = "One brew unlocks every calibration desk so a solo arrival stays brisk and readable.",
		coopNote = "Doors seal only after all living crew leave the cab threshold; one player brews while others inspect the galley and desks.",
	},
	{
		beatNumber = 2,
		id = "Calibration",
		title = "Calibration",
		phases = { "Quota" },
		belief = "The green phosphor terminals are harmless signal-hygiene checks to clear morning intake.",
		discovery = "Each channel echoes back vocal cadences before the crew speaks, and the mailbox quietly logs tomorrow's attendance sheet.",
		nextObjectiveRationale = "Complete all four shared calibration channels to trigger the mail discrepancy and open the evidence chain.",
		reactingCast = { "Ben Vale", "Elena Park", "Daria Sato", "Hollis Grant", "Mr. Crane" },
		essentialCues = { "pa.quota_briefing", "crane.briefing" },
		optionalCues = { "npc.prompt" },
		soloNote = "One player clears all four deterministic channels sequentially without timers punishing exploration.",
		coopNote = "Up to four players run distinct assigned stations in parallel; releasing a station frees it immediately if someone disconnects.",
	},
	{
		beatNumber = 3,
		id = "TheDuplicate",
		title = "The Duplicate",
		phases = { "Mail", "Printer", "Bin", "Briefing", "Transfer" },
		belief = "Ben Vale received a standard reassignment to Night Records after a minor clerical mismatch.",
		discovery = "The 02 AUDIT printout lists a crew member's own voice twice—timestamped ahead of the room—and Ben's desk remains logged in after he vanishes.",
		nextObjectiveRationale = "Pull the misrouted transcript and pulp the duplicate before Mr. Crane logs the mismatch against the shift.",
		reactingCast = { "Mr. Crane", "Ben Vale", "Elena Park", "Daria Sato", "Dr. Nadia Kestrel" },
		essentialCues = { "crane.transfer_barge_in", "pa.transfer_notice" },
		optionalCues = { "crane.warning_1", "npc.prompt" },
		soloNote = "Solo player always receives the discrepancy mail and gets generous shredder margin before the first strike.",
		coopNote = "One living player receives the private mail cue while teammates retrieve the printout and guard the pulp bin approach.",
	},
	{
		beatNumber = 4,
		id = "MissingMinutes",
		title = "Missing Minutes",
		phases = { "Fuse", "Drawer", "Shelf", "Vent", "Patch", "Recall" },
		belief = "Cutting the return line behind the archive shelf will silence the echo and restore normal attendance.",
		discovery = "Someone is still seated behind the Executive desk, and the attendance system has started calling roll across desks that should be empty.",
		nextObjectiveRationale = "Open the rolling shelf, send one runner through the inspection duct to cut the patch, and check back in at 01 INDEX.",
		reactingCast = { "Hollis Grant", "Elena Park", "Daria Sato", "Dr. Nadia Kestrel", "Mr. Crane" },
		essentialCues = { "crane.warning_1", "crane.warning_2" },
		optionalCues = { "crane.escort", "npc.prompt" },
		soloNote = "Shutters hold automatically during the conduit run; a late return triggers one recoverable warning rather than an instant wipe.",
		coopNote = "Field runner enters the duct while teammates hold exterior shutters and mark the safe return; roll call reassigns automatically on loss.",
	},
	{
		beatNumber = 5,
		id = "Playback",
		title = "Playback",
		phases = { "Rack", "Watch", "Transit" },
		belief = "Annex 06 is the only active floor and the duplicate voice is a local wiring fault.",
		discovery = "The time-shifted 04 WATCH recording shows the previous crew—including the current witness—entering behind the South wall toward B2.",
		nextObjectiveRationale = "Inspect the master reel and camera feed, align the B2 route, and descend together below Floor Security.",
		reactingCast = { "Dr. Nadia Kestrel", "Daria Sato", "Hollis Grant", "Sera Lin" },
		essentialCues = { "b2.sera_bench" },
		optionalCues = { "crane.warning_2", "npc.prompt" },
		soloNote = "Visual camera-seam indicator confirms the B2 route even if audio is muted or TTS falls back to subtitles.",
		coopNote = "Everyone confirms the unlocked descent physically; no survivor is stranded upstairs on transition.",
	},
	{
		beatNumber = 6,
		id = "Recall",
		title = "Recall",
		phases = { "Lock", "Split" },
		belief = "The Recall Ward is retired tape storage holding archived orientation mistakes.",
		discovery = "Wired listeners repeat the crew's cadence in real time, proving the attendance system stitches old shifts into a standing broadcast.",
		nextObjectiveRationale = "Release the slit vault notches, energize the rows, and synchronize both sides of the cable trace to isolate the duplicate voice.",
		reactingCast = { "Sera Lin", "Mr. Crane" },
		essentialCues = { "b2.sera_bench" },
		optionalCues = { "crane.warning_3" },
		soloNote = "Solo player latches one side of the synchronization circuit and walks across to complete the second side with persistent progress.",
		coopNote = "Duo splits balcony operator and floor trace; 3-4 players add a dedicated trace reader and breaker runner.",
	},
	{
		beatNumber = 7,
		id = "DeadAir",
		title = "Dead Air",
		phases = { "Shutter", "Drain", "Exit", "Won", "Lost" },
		belief = "Severing the final B2 carrier line ends the recording and opens the surface exit.",
		discovery = "Dead air leaves the crew's breathing live on the PA—and after silence settles, attendance still counts one extra person.",
		nextObjectiveRationale = "Hold the shutter sequence under the rotating beam, slip through the outfall grate, and clear the escape tunnel together.",
		reactingCast = { "Mr. Crane", "Sera Lin", "Ben Vale" },
		essentialCues = { "crane.escort", "crane.warning_3" },
		optionalCues = { "b2.sera_bench" },
		soloNote = "Retryable 5-second shutter memory check gives a single survivor room to recover under pressure without an unfair reset.",
		coopNote = "All living survivors must clear the outfall extraction volume together; losing a teammate re-evaluates readiness immediately.",
	},
}

local BEATS_BY_ID: { [string]: NarrativeBeat } = {}
local BEAT_IDS: { string } = {}
for _, beat in ipairs(BEAT_LIST) do
	BEATS_BY_ID[beat.id] = beat
	table.insert(BEAT_IDS, beat.id)
end

-- Canonical Cue Ownership & Dedup Registry.
-- Prevents overlapping PA, coffee banter, and Crane speech across DeadAir, NpcService, and EnemyAIService.
local CUES: { [string]: CueSpec } = {
	["pa.lift_arrival"] = {
		cueId = "pa.lift_arrival",
		owner = "DeadAir",
		priority = 3,
		cooldownSec = 12.0,
		cancelLowerPriority = true,
		subtitleFallback = "Level 06 arrival logged. Proceed calmly to the galley.",
	},
	["pa.arrival_followup"] = {
		cueId = "pa.arrival_followup",
		owner = "NpcService",
		priority = 2,
		cooldownSec = 15.0,
		cancelLowerPriority = false,
		subtitleFallback = "Enjoy a cup from the galley before reporting to 01 INDEX.",
	},
	["pa.transfer_notice"] = {
		cueId = "pa.transfer_notice",
		owner = "DeadAir",
		priority = 4,
		cooldownSec = 8.0,
		cancelLowerPriority = true,
		subtitleFallback = "Attendance update: Ben Vale reassigned to Night Records.",
	},
	["pa.quota_briefing"] = {
		cueId = "pa.quota_briefing",
		owner = "DeadAir",
		priority = 3,
		cooldownSec = 12.0,
		cancelLowerPriority = true,
		subtitleFallback = "Four terminals are live in 01 INDEX. Complete morning intake.",
	},
	["ben.coffee_intro"] = {
		cueId = "ben.coffee_intro",
		owner = "DeadAir",
		priority = 3,
		cooldownSec = 10.0,
		cancelLowerPriority = true,
		subtitleFallback = "Brewer switch sticks a little. Go ahead and start the pot.",
	},
	["office.coffee_smalltalk"] = {
		cueId = "office.coffee_smalltalk",
		owner = "NpcService",
		priority = 1,
		cooldownSec = 14.0,
		cancelLowerPriority = false,
		subtitleFallback = "Smells like burnt paper when the morning pot runs.",
	},
	["crane.briefing"] = {
		cueId = "crane.briefing",
		owner = "EnemyAIService",
		priority = 3,
		cooldownSec = 18.0,
		cancelLowerPriority = true,
		subtitleFallback = "Maintain a measured pace and remain at your assigned desk.",
	},
	["crane.transfer_barge_in"] = {
		cueId = "crane.transfer_barge_in",
		owner = "EnemyAIService",
		priority = 4,
		cooldownSec = 8.0,
		cancelLowerPriority = true,
		subtitleFallback = "Remain seated. Ben Vale has been reassigned to Night Records.",
	},
	["crane.escort"] = {
		cueId = "crane.escort",
		owner = "EnemyAIService",
		priority = 4,
		cooldownSec = 6.0,
		cancelLowerPriority = true,
		subtitleFallback = "Step calmly beside me. We will resolve this in private.",
	},
	["crane.warning_1"] = {
		cueId = "crane.warning_1",
		owner = "EnemyAIService",
		priority = 4,
		cooldownSec = 5.0,
		cancelLowerPriority = true,
		subtitleFallback = "First courtesy reminder. Mind the floor boundary.",
	},
	["crane.warning_2"] = {
		cueId = "crane.warning_2",
		owner = "EnemyAIService",
		priority = 4,
		cooldownSec = 5.0,
		cancelLowerPriority = true,
		subtitleFallback = "Second notice. This is logged against your shift.",
	},
	["crane.warning_3"] = {
		cueId = "crane.warning_3",
		owner = "EnemyAIService",
		priority = 4,
		cooldownSec = 4.0,
		cancelLowerPriority = true,
		subtitleFallback = "Final notice. Your shift has concluded.",
	},
	["b2.sera_bench"] = {
		cueId = "b2.sera_bench",
		owner = "NpcService",
		priority = 2,
		cooldownSec = 10.0,
		cancelLowerPriority = false,
		subtitleFallback = "Keep your voice down. Check the west monitor and east panel.",
	},
	["npc.prompt"] = {
		cueId = "npc.prompt",
		owner = "NpcService",
		priority = 2,
		cooldownSec = 0.5,
		cancelLowerPriority = false,
		subtitleFallback = "...",
	},
}

local CUE_IDS: { string } = {}
for id in pairs(CUES) do
	table.insert(CUE_IDS, id)
end
table.sort(CUE_IDS)

-- All 8 Acoustic Zone Reverb & Attenuation Presets keyed by DeadAirAnchors.AcousticZoneId.
-- Tuned for non-ASMR clarity without headphones: restrained wet levels, high intelligibility.
local DEFAULT_ACOUSTIC_PRESET: AcousticPreset = {
	zoneId = "MainOffice",
	wetLevel = -22,
	dryLevel = 0,
	decayTime = 0.62,
	earlyDelay = 0.018,
	lateDelay = 0.032,
	highCutHz = 5200,
	volumeScale = 0.95,
	attenuation = { [0] = 0.46, [4] = 0.50, [10] = 0.40, [20] = 0.18, [32] = 0.04, [44] = 0 },
}

local ZONE_ACOUSTICS: { [string]: AcousticPreset } = {
	Atrium = {
		zoneId = "Atrium",
		wetLevel = -18,
		dryLevel = 0,
		decayTime = 1.15,
		earlyDelay = 0.026,
		lateDelay = 0.048,
		highCutHz = 5400,
		volumeScale = 0.92,
		attenuation = { [0] = 0.42, [6] = 0.46, [14] = 0.36, [26] = 0.16, [40] = 0.04, [54] = 0 },
	},
	Elevator = {
		zoneId = "Elevator",
		wetLevel = -15,
		dryLevel = 0,
		decayTime = 0.95,
		earlyDelay = 0.014,
		lateDelay = 0.028,
		highCutHz = 4600,
		volumeScale = 0.88,
		attenuation = { [0] = 0.44, [4] = 0.48, [10] = 0.38, [18] = 0.18, [28] = 0.04, [38] = 0 },
	},
	MainOffice = DEFAULT_ACOUSTIC_PRESET,
	ArchiveRoom = {
		zoneId = "ArchiveRoom",
		wetLevel = -25,
		dryLevel = 0,
		decayTime = 0.48,
		earlyDelay = 0.012,
		lateDelay = 0.024,
		highCutHz = 4900,
		volumeScale = 0.90,
		attenuation = { [0] = 0.44, [4] = 0.48, [9] = 0.36, [17] = 0.14, [28] = 0.03, [38] = 0 },
	},
	ExecutiveOffice = {
		zoneId = "ExecutiveOffice",
		wetLevel = -20,
		dryLevel = 0,
		decayTime = 0.72,
		earlyDelay = 0.020,
		lateDelay = 0.036,
		highCutHz = 4700,
		volumeScale = 0.94,
		attenuation = { [0] = 0.45, [4] = 0.49, [10] = 0.38, [20] = 0.16, [30] = 0.03, [42] = 0 },
	},
	Stairwell = {
		zoneId = "Stairwell",
		wetLevel = -11,
		dryLevel = -1,
		decayTime = 1.65,
		earlyDelay = 0.032,
		lateDelay = 0.064,
		highCutHz = 4100,
		volumeScale = 0.85,
		attenuation = { [0] = 0.42, [5] = 0.46, [12] = 0.36, [24] = 0.18, [38] = 0.05, [52] = 0 },
	},
	B2Hall = {
		zoneId = "B2Hall",
		wetLevel = -13,
		dryLevel = -0.5,
		decayTime = 1.42,
		earlyDelay = 0.028,
		lateDelay = 0.056,
		highCutHz = 4300,
		volumeScale = 0.86,
		attenuation = { [0] = 0.44, [5] = 0.48, [12] = 0.38, [24] = 0.20, [38] = 0.05, [52] = 0 },
	},
	EscapeTunnel = {
		zoneId = "EscapeTunnel",
		wetLevel = -10,
		dryLevel = -1.5,
		decayTime = 1.85,
		earlyDelay = 0.016,
		lateDelay = 0.044,
		highCutHz = 3600,
		volumeScale = 0.82,
		attenuation = { [0] = 0.42, [4] = 0.46, [10] = 0.34, [20] = 0.15, [32] = 0.04, [44] = 0 },
	},
}

DialogueCueRegistry.BEATS = BEAT_LIST
DialogueCueRegistry.CUES = CUES
DialogueCueRegistry.ZONE_ACOUSTICS = ZONE_ACOUSTICS

function DialogueCueRegistry.getCue(cueId: string?): CueSpec?
	if typeof(cueId) ~= "string" or cueId == "" then
		return nil
	end
	return CUES[cueId]
end

function DialogueCueRegistry.getZoneAcoustics(zoneId: string?): AcousticPreset
	if typeof(zoneId) == "string" then
		local preset = ZONE_ACOUSTICS[zoneId]
		if preset then
			return preset
		end
	end
	return DEFAULT_ACOUSTIC_PRESET
end

function DialogueCueRegistry.getBeat(beatId: string?): NarrativeBeat?
	if typeof(beatId) ~= "string" or beatId == "" then
		return nil
	end
	return BEATS_BY_ID[beatId]
end

function DialogueCueRegistry.listBeatIds(): { string }
	local copy: { string } = {}
	for _, id in ipairs(BEAT_IDS) do
		table.insert(copy, id)
	end
	return copy
end

function DialogueCueRegistry.listCueIds(): { string }
	local copy: { string } = {}
	for _, id in ipairs(CUE_IDS) do
		table.insert(copy, id)
	end
	return copy
end

local function normalizeDedupText(raw: string): string
	local lowered = string.lower(raw)
	local collapsed = string.gsub(lowered, "%s+", " ")
	local trimmed = string.gsub(collapsed, "^%s*(.-)%s*$", "%1")
	return trimmed
end

--[[
	Returns true if the cueId or normalized textKey was already played within windowSec.
	When not suppressed, records nowSec in lastPlayedMap under namespaced keys so future
	duplicate calls within the window are suppressed cleanly.
]]
function DialogueCueRegistry.shouldSuppressDuplicate(
	lastPlayedMap: { [string]: number },
	cueId: string?,
	textKey: string,
	nowSec: number,
	windowSec: number?
): boolean
	if nowSec ~= nowSec then
		return true
	end

	local effectiveWindow = if typeof(windowSec) == "number"
			and windowSec == windowSec
			and windowSec >= 0
		then windowSec
		else DialogueCueRegistry.DEFAULT_DEDUP_WINDOW_SEC

	local cueKey: string? = nil
	if typeof(cueId) == "string" and cueId ~= "" then
		cueKey = "cue:" .. cueId
	end

	local normalizedText = normalizeDedupText(textKey)
	local txtKey: string? = if normalizedText ~= "" then ("txt:" .. normalizedText) else nil

	if cueKey then
		local prevCue = lastPlayedMap[cueKey]
		if typeof(prevCue) == "number" and (nowSec - prevCue) >= 0 and (nowSec - prevCue) < effectiveWindow then
			return true
		end
	end

	if txtKey then
		local prevTxt = lastPlayedMap[txtKey]
		if typeof(prevTxt) == "number" and (nowSec - prevTxt) >= 0 and (nowSec - prevTxt) < effectiveWindow then
			return true
		end
	end

	if cueKey then
		lastPlayedMap[cueKey] = nowSec
	end
	if txtKey then
		lastPlayedMap[txtKey] = nowSec
	end
	return false
end

--[[
	Returns true when an incoming cue has strictly higher priority than the active cue
	and should cancel/preempt it immediately.
]]
function DialogueCueRegistry.shouldCancelActive(activePriority: number?, incomingPriority: number?): boolean
	if typeof(activePriority) ~= "number" or activePriority ~= activePriority then
		return false
	end
	local incoming = if typeof(incomingPriority) == "number" and incomingPriority == incomingPriority
		then incomingPriority
		else DialogueCueRegistry.PRIORITY.Prompt
	return incoming > activePriority
end

return DialogueCueRegistry
