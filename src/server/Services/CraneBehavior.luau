--!strict
--[[
	CraneBehavior — Pure Luau AI brain for Mr. Crane and B2 wired desk workers.
	ZERO Roblox Instance / Vector3 / CFrame / workspace / os.clock dependencies so
	this module executes identically in headless Lune tests and inside EnemyAIService.

	Design highlights:
	  - 10-state FSM with hysteresis & minimum dwell time to prevent state flicker.
	  - Server-authoritative sound attenuation (distance + wall count + cross-room).
	  - Untrusted client VoiceHint strictly clamped to <= 18 studs & >= 1.0s cooldown.
	  - Directional vision cone (95° / 48 studs) + narrow peripheral (135° / 16 studs),
	    gated strictly by caller-supplied raycast hasLos (zero wallhacks).
	  - No obsolete X ±4 / Z ±35 clamps and no negative-Y (B2) hearing exclusion.
	  - Stuck detection & waypoint recovery helper.
	  - Multi-player-safe B2 wired worker attention coordinator with hysteresis.
]]

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type CraneState =
	"OfficeRoutine"
	| "Supervising"
	| "Observing"
	| "Suspicious"
	| "InvestigatingNoise"
	| "Questioning"
	| "Searching"
	| "Pursuing"
	| "Capturing"
	| "ReturningToPatrol"

export type NoiseKind =
	"Walk"
	| "Sprint"
	| "Crouch"
	| "Drawer"
	| "Printer"
	| "Shredder"
	| "Door"
	| "Drop"
	| "MissionEvent"
	| "VoiceHint"

export type PlayerPosture = "Stand" | "Crouch" | "Sprint"

export type PlayerObservation = {
	userId: number,
	pos: Vec3,
	alive: boolean,
	hasLos: boolean,
	posture: PlayerPosture?,
	roomId: string?,
}

export type NoiseEvent = {
	source: NoiseKind,
	pos: Vec3,
	baseRadius: number,
	wallCount: number?,
	acrossRooms: boolean?,
	isClientVoiceHint: boolean?,
	userId: number?,
	roomId: string?,
}

export type CraneEnteredRoomEvent = {
	type: "CraneEnteredRoom",
	roomId: string,
	position: Vec3,
}

export type CraneObservedPlayerEvent = {
	type: "CraneObservedPlayer",
	userId: number,
	suspicion: number,
	position: Vec3,
}

export type CraneInvestigatingEvent = {
	type: "CraneInvestigating",
	source: string,
	position: Vec3,
	loudness: number,
}

export type CraneLostSightEvent = {
	type: "CraneLostSight",
	lastKnownPosition: Vec3,
}

export type CraneCaptureRequestedEvent = {
	type: "CraneCaptureRequested",
	userId: number,
	cranePosition: Vec3,
}

export type WorkerStoppedTypingEvent = {
	type: "WorkerStoppedTyping",
	workerName: string,
	userId: number,
	position: Vec3,
}

export type WorkerAttentionChangedEvent = {
	type: "WorkerAttentionChanged",
	workerName: string,
	targetUserId: number?,
	position: Vec3,
}

export type HorrorEvent =
	CraneEnteredRoomEvent
	| CraneObservedPlayerEvent
	| CraneInvestigatingEvent
	| CraneLostSightEvent
	| CraneCaptureRequestedEvent
	| WorkerStoppedTypingEvent
	| WorkerAttentionChangedEvent

export type StepInput = {
	pos: Vec3,
	forward: Vec3,
	roomId: string?,
	players: { PlayerObservation },
}

export type CraneMemory = {
	state: CraneState,
	stateEnteredAt: number,
	roomId: string?,
	suspicion: number,
	targetUserId: number?,
	lastKnownPos: Vec3?,
	lastHeardPos: Vec3?,
	lastHeardSource: string?,
	lastHeardLoudness: number,
	hearingCooldown: number,
	voiceHintCooldownByUser: { [number]: number },
	lastGlobalVoiceHintAt: number,
	investigateExpiresAt: number,
	searchExpiresAt: number,
	questionExpiresAt: number,
	captureEndsAt: number,
	captureCooldownUntil: number,
	lastCaptureAt: number?,
	lastObservedEmitAt: number,
	superviseEndsAt: number,
	patrolPoints: { Vec3 },
	patrolIndex: number,
	stuckAnchorPos: Vec3?,
	stuckAnchorAt: number,
	stuckCount: number,
	lastMoveGoal: Vec3?,
}

export type WorkerPlayerSample = {
	userId: number,
	pos: Vec3,
	alive: boolean,
}

export type WorkerAttentionState = {
	workerName: string,
	defaultLookDir: Vec3,
	targetUserId: number?,
	isTyping: boolean,
	lastChangedAt: number,
}

local CraneBehavior = {}

CraneBehavior.CONFIG = {
	VISION_RANGE = 48.0,
	VISION_FOV_DEG = 95.0,
	PERIPHERAL_RANGE = 16.0,
	PERIPHERAL_FOV_DEG = 135.0,
	CROUCH_VISION_SCALE = 0.7,
	CAPTURE_RANGE = 4.2,
	CAPTURE_HOLD_SEC = 0.65,
	CAPTURE_COOLDOWN_SEC = 3.2,
	SEARCH_DURATION_SEC = 10.0,
	INVESTIGATE_DURATION_SEC = 8.5,
	QUESTION_DURATION_SEC = 3.0,
	QUESTION_MAX_RANGE = 14.0,
	SUPERVISE_DURATION_SEC = 2.5,
	PATROL_ARRIVE_RADIUS = 5.0,
	INVESTIGATE_ARRIVE_RADIUS = 4.5,
	SEARCH_ARRIVE_RADIUS = 4.5,
	WALL_ATTENUATION = 0.45,
	CROSS_ROOM_ATTENUATION = 0.6,
	VOICE_HINT_MAX_RADIUS = 18.0,
	VOICE_HINT_COOLDOWN_SEC = 1.0,
	HEARING_COOLDOWN_SEC = 0.5,
	MIN_AUDIBLE_LOUDNESS = 0.05,
	MIN_STATE_DWELL_SEC = 0.35,
	OBSERVED_EMIT_COOLDOWN_SEC = 0.85,
	STUCK_TIME_SEC = 2.0,
	STUCK_MIN_PROGRESS = 0.5,
	STUCK_GOAL_MIN_DIST = 2.5,
	MAX_STUCK_RETRIES = 2,
	SUSPICION_MAX = 100.0,
	SUSPICION_OBSERVING = 10.0,
	SUSPICION_SUSPICIOUS = 35.0,
	SUSPICION_QUESTIONING = 55.0,
	SUSPICION_PURSUING = 70.0,
	SUSPICION_GAIN_BASE = 28.0,
	SUSPICION_GAIN_CLOSE_MULT = 2.2,
	SUSPICION_GAIN_SPRINT_MULT = 1.45,
	SUSPICION_GAIN_PERIPHERAL_MULT = 0.75,
	SUSPICION_NOISE_GAIN = 24.0,
	SUSPICION_DECAY_PER_SEC = 9.0,
	WORKER_ATTENTION_ENTER_RANGE = 8.0,
	WORKER_ATTENTION_EXIT_RANGE = 8.5,
}

CraneBehavior.NOISE_BASE_RADIUS = {
	Crouch = 6.0,
	Walk = 18.0,
	Sprint = 42.0,
	Drawer = 28.0,
	Printer = 34.0,
	Shredder = 36.0,
	Door = 22.0,
	Drop = 26.0,
	MissionEvent = 55.0,
	VoiceHint = 18.0,
}

CraneBehavior.STATE_SPEED = {
	OfficeRoutine = 8.5,
	Supervising = 0.0,
	Observing = 6.0,
	Suspicious = 10.5,
	InvestigatingNoise = 12.2,
	Questioning = 0.0,
	Searching = 11.2,
	Pursuing = 13.2,
	Capturing = 0.0,
	ReturningToPatrol = 9.5,
}

local VALID_NOISE_KINDS: { [string]: boolean } = {
	Walk = true,
	Sprint = true,
	Crouch = true,
	Drawer = true,
	Printer = true,
	Shredder = true,
	Door = true,
	Drop = true,
	MissionEvent = true,
	VoiceHint = true,
}

local COS_HALF_VISION_FOV = math.cos(math.rad(CraneBehavior.CONFIG.VISION_FOV_DEG * 0.5))
local COS_HALF_PERIPHERAL_FOV = math.cos(math.rad(CraneBehavior.CONFIG.PERIPHERAL_FOV_DEG * 0.5))

local function cloneVec3(v: Vec3): Vec3
	return { x = v.x, y = v.y, z = v.z }
end

function CraneBehavior.vec3(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

function CraneBehavior.distance(a: Vec3, b: Vec3): number
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function flatDistance(a: Vec3, b: Vec3): number
	local dx = a.x - b.x
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function dotUnit(fwd: Vec3, dx: number, dy: number, dz: number): number
	local flen = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y + fwd.z * fwd.z)
	local dlen = math.sqrt(dx * dx + dy * dy + dz * dz)
	if flen <= 1e-6 or dlen <= 1e-6 then
		return 1.0
	end
	return (fwd.x * dx + fwd.y * dy + fwd.z * dz) / (flen * dlen)
end

local function clamp(value: number, minVal: number, maxVal: number): number
	if value < minVal then
		return minVal
	end
	if value > maxVal then
		return maxVal
	end
	return value
end

local function clonePoints(points: { Vec3 }?): { Vec3 }
	local out: { Vec3 } = {}
	if points then
		for _, p in ipairs(points) do
			table.insert(out, cloneVec3(p))
		end
	end
	return out
end

local function clearStuckTracker(mem: CraneMemory)
	mem.stuckAnchorPos = nil
	mem.stuckAnchorAt = 0
	mem.stuckCount = 0
	mem.lastMoveGoal = nil
end

local function transitionState(mem: CraneMemory, nextState: CraneState, now: number)
	if mem.state == nextState then
		return
	end
	mem.state = nextState
	mem.stateEnteredAt = now
	clearStuckTracker(mem)
end

function CraneBehavior.create(initialState: CraneState?, patrolPoints: { Vec3 }?, now: number?): CraneMemory
	local t = now or 0
	return {
		state = initialState or "OfficeRoutine",
		stateEnteredAt = t,
		roomId = nil,
		suspicion = 0,
		targetUserId = nil,
		lastKnownPos = nil,
		lastHeardPos = nil,
		lastHeardSource = nil,
		lastHeardLoudness = 0,
		hearingCooldown = 0,
		voiceHintCooldownByUser = {},
		lastGlobalVoiceHintAt = -math.huge,
		investigateExpiresAt = 0,
		searchExpiresAt = 0,
		questionExpiresAt = 0,
		captureEndsAt = 0,
		captureCooldownUntil = 0,
		lastCaptureAt = nil,
		lastObservedEmitAt = -math.huge,
		superviseEndsAt = 0,
		patrolPoints = clonePoints(patrolPoints),
		patrolIndex = 1,
		stuckAnchorPos = nil,
		stuckAnchorAt = t,
		stuckCount = 0,
		lastMoveGoal = nil,
	}
end

function CraneBehavior.reset(mem: CraneMemory, patrolPoints: { Vec3 }?, now: number?): CraneMemory
	local t = now or 0
	local pts = if patrolPoints then clonePoints(patrolPoints) else mem.patrolPoints
	mem.state = "OfficeRoutine"
	mem.stateEnteredAt = t
	mem.roomId = nil
	mem.suspicion = 0
	mem.targetUserId = nil
	mem.lastKnownPos = nil
	mem.lastHeardPos = nil
	mem.lastHeardSource = nil
	mem.lastHeardLoudness = 0
	mem.hearingCooldown = 0
	table.clear(mem.voiceHintCooldownByUser)
	mem.lastGlobalVoiceHintAt = -math.huge
	mem.investigateExpiresAt = 0
	mem.searchExpiresAt = 0
	mem.questionExpiresAt = 0
	mem.captureEndsAt = 0
	mem.captureCooldownUntil = 0
	mem.lastCaptureAt = nil
	mem.lastObservedEmitAt = -math.huge
	mem.superviseEndsAt = 0
	mem.patrolPoints = pts
	mem.patrolIndex = 1
	clearStuckTracker(mem)
	return mem
end

function CraneBehavior.setPatrolPoints(mem: CraneMemory, points: { Vec3 })
	mem.patrolPoints = clonePoints(points)
	if mem.patrolIndex < 1 or mem.patrolIndex > #mem.patrolPoints then
		mem.patrolIndex = 1
	end
end

function CraneBehavior.onPlayerRemoved(mem: CraneMemory, userId: number)
	mem.voiceHintCooldownByUser[userId] = nil
	if mem.targetUserId == userId then
		mem.targetUserId = nil
	end
end

function CraneBehavior.getMoveSpeed(stateName: CraneState): number
	return CraneBehavior.STATE_SPEED[stateName] or 8.5
end

function CraneBehavior.getAnimationMode(stateName: CraneState): string
	if stateName == "Pursuing" then
		return "ProctorPursue"
	elseif stateName == "Capturing" then
		return "ProctorAttack"
	elseif stateName == "Questioning" or stateName == "Supervising" or stateName == "Observing" then
		return "SternIdle"
	end
	return "ProctorPatrol"
end

function CraneBehavior.canSee(
	origin: Vec3,
	forward: Vec3,
	targetPos: Vec3,
	hasLos: boolean,
	posture: PlayerPosture?
): (boolean, boolean, number)
	if not hasLos then
		return false, false, math.huge
	end
	local dx = targetPos.x - origin.x
	local dy = targetPos.y - origin.y
	local dz = targetPos.z - origin.z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist <= 1e-4 then
		return true, false, 0
	end

	local crouchScale = if posture == "Crouch" then CraneBehavior.CONFIG.CROUCH_VISION_SCALE else 1.0
	local mainRange = CraneBehavior.CONFIG.VISION_RANGE * crouchScale
	local peripheralRange = CraneBehavior.CONFIG.PERIPHERAL_RANGE * crouchScale
	if dist > mainRange then
		return false, false, dist
	end

	local cosAngle = dotUnit(forward, dx, dy, dz)
	if cosAngle >= COS_HALF_VISION_FOV then
		return true, false, dist
	end
	if dist <= peripheralRange and cosAngle >= COS_HALF_PERIPHERAL_FOV then
		return true, true, dist
	end
	return false, false, dist
end

function CraneBehavior.computeNoiseLoudness(
	distanceStuds: number,
	effectiveRadius: number,
	wallCount: number?,
	acrossRooms: boolean?
): number
	if effectiveRadius <= 0 or distanceStuds < 0 then
		return 0
	end
	local walls = math.max(0, math.floor(wallCount or 0))
	local attenuation = math.pow(CraneBehavior.CONFIG.WALL_ATTENUATION, walls)
	if acrossRooms then
		attenuation *= CraneBehavior.CONFIG.CROSS_ROOM_ATTENUATION
	end
	local attenuatedRange = effectiveRadius * attenuation
	if attenuatedRange <= 0 or distanceStuds > attenuatedRange then
		return 0
	end
	local linear = 1.0 - (distanceStuds / attenuatedRange)
	return clamp(linear, 0, 1)
end

function CraneBehavior.registerNoise(
	mem: CraneMemory,
	cranePos: Vec3,
	noise: NoiseEvent,
	now: number
): (boolean, number, HorrorEvent?)
	local sourceName = tostring(noise.source)
	if not VALID_NOISE_KINDS[sourceName] then
		return false, 0, nil
	end

	local isVoiceHint = noise.isClientVoiceHint == true or sourceName == "VoiceHint"
	local baseRadius = noise.baseRadius
	if typeof(baseRadius) ~= "number" or baseRadius ~= baseRadius or baseRadius <= 0 then
		baseRadius = CraneBehavior.NOISE_BASE_RADIUS[sourceName] or 0
	end

	if isVoiceHint then
		-- Strict server-side clamp for untrusted client mic hints.
		baseRadius = math.min(baseRadius, CraneBehavior.CONFIG.VOICE_HINT_MAX_RADIUS)
		if noise.userId ~= nil then
			local prevUserAt = mem.voiceHintCooldownByUser[noise.userId] or -math.huge
			if now - prevUserAt < CraneBehavior.CONFIG.VOICE_HINT_COOLDOWN_SEC then
				return false, 0, nil
			end
			mem.voiceHintCooldownByUser[noise.userId] = now
		else
			if now - mem.lastGlobalVoiceHintAt < CraneBehavior.CONFIG.VOICE_HINT_COOLDOWN_SEC then
				return false, 0, nil
			end
			mem.lastGlobalVoiceHintAt = now
		end
	end

	-- NO X/Z corridor clamps and NO negative-Y (B2) hearing exclusion.
	local dist = CraneBehavior.distance(cranePos, noise.pos)
	local loudness = CraneBehavior.computeNoiseLoudness(dist, baseRadius, noise.wallCount, noise.acrossRooms)
	if loudness < CraneBehavior.CONFIG.MIN_AUDIBLE_LOUDNESS then
		return false, loudness, nil
	end

	-- Higher-priority active chase/capture ignores weaker ambient sounds.
	if mem.state == "Pursuing" or mem.state == "Capturing" then
		return false, loudness, nil
	end

	local isStronger = loudness > mem.lastHeardLoudness + 0.15
	if now < mem.hearingCooldown and not isStronger then
		return false, loudness, nil
	end

	mem.lastHeardPos = cloneVec3(noise.pos)
	mem.lastHeardSource = if isVoiceHint then "VoiceHint" else sourceName
	mem.lastHeardLoudness = loudness
	mem.hearingCooldown = now + CraneBehavior.CONFIG.HEARING_COOLDOWN_SEC
	mem.investigateExpiresAt = now + CraneBehavior.CONFIG.INVESTIGATE_DURATION_SEC
	mem.suspicion = clamp(
		mem.suspicion + CraneBehavior.CONFIG.SUSPICION_NOISE_GAIN * loudness,
		0,
		CraneBehavior.CONFIG.SUSPICION_MAX
	)

	local canPreempt = mem.state == "OfficeRoutine"
		or mem.state == "Supervising"
		or mem.state == "ReturningToPatrol"
		or mem.state == "Searching"
		or mem.state == "InvestigatingNoise"
		or (mem.state == "Observing" and loudness >= 0.35)
		or (mem.state == "Suspicious" and loudness >= 0.5)
	if canPreempt then
		transitionState(mem, "InvestigatingNoise", now)
	end

	local evt: CraneInvestigatingEvent = {
		type = "CraneInvestigating",
		source = mem.lastHeardSource :: string,
		position = cloneVec3(noise.pos),
		loudness = loudness,
	}
	return true, loudness, evt
end

function CraneBehavior.updateStuckDetector(
	mem: CraneMemory,
	pos: Vec3,
	goal: Vec3?,
	now: number
): (boolean, boolean, boolean)
	if not goal or flatDistance(pos, goal) <= CraneBehavior.CONFIG.STUCK_GOAL_MIN_DIST then
		clearStuckTracker(mem)
		return false, false, false
	end

	local goalMoved = mem.lastMoveGoal == nil or CraneBehavior.distance(mem.lastMoveGoal :: Vec3, goal) > 3.0
	if not mem.stuckAnchorPos or goalMoved then
		mem.stuckAnchorPos = cloneVec3(pos)
		mem.stuckAnchorAt = now
		mem.lastMoveGoal = cloneVec3(goal)
		return false, false, false
	end

	local progress = CraneBehavior.distance(mem.stuckAnchorPos :: Vec3, pos)
	if progress >= CraneBehavior.CONFIG.STUCK_MIN_PROGRESS then
		mem.stuckAnchorPos = cloneVec3(pos)
		mem.stuckAnchorAt = now
		mem.stuckCount = 0
		return false, false, false
	end

	if now - mem.stuckAnchorAt < CraneBehavior.CONFIG.STUCK_TIME_SEC then
		return false, false, false
	end

	mem.stuckAnchorPos = cloneVec3(pos)
	mem.stuckAnchorAt = now
	mem.stuckCount += 1

	local shouldSkipWaypoint = true
	local recoveryTriggered = false
	if mem.stuckCount >= CraneBehavior.CONFIG.MAX_STUCK_RETRIES then
		recoveryTriggered = true
		mem.stuckCount = 0
		if #mem.patrolPoints > 1 then
			mem.patrolIndex = (mem.patrolIndex % #mem.patrolPoints) + 1
		end
		if mem.state == "InvestigatingNoise" then
			mem.lastHeardPos = nil
			mem.searchExpiresAt = now + CraneBehavior.CONFIG.SEARCH_DURATION_SEC * 0.5
			transitionState(mem, "Searching", now)
		elseif mem.state == "Searching" or mem.state == "Suspicious" then
			mem.lastKnownPos = nil
			transitionState(mem, "ReturningToPatrol", now)
		end
	end

	return true, shouldSkipWaypoint, recoveryTriggered
end

local function pickNearestPatrolIndex(mem: CraneMemory, pos: Vec3): number
	if #mem.patrolPoints == 0 then
		return 1
	end
	local bestIdx = 1
	local bestDist = math.huge
	for i, p in ipairs(mem.patrolPoints) do
		local d = CraneBehavior.distance(pos, p)
		if d < bestDist then
			bestDist = d
			bestIdx = i
		end
	end
	return bestIdx
end

function CraneBehavior.getDesiredGoal(mem: CraneMemory, cranePos: Vec3): Vec3?
	local s = mem.state
	if s == "Supervising" or s == "Questioning" or s == "Capturing" then
		return nil
	elseif s == "Pursuing" or s == "Suspicious" or s == "Observing" then
		return if mem.lastKnownPos then cloneVec3(mem.lastKnownPos) else nil
	elseif s == "InvestigatingNoise" then
		return if mem.lastHeardPos then cloneVec3(mem.lastHeardPos) else nil
	elseif s == "Searching" then
		if mem.lastKnownPos then
			return cloneVec3(mem.lastKnownPos)
		elseif mem.lastHeardPos then
			return cloneVec3(mem.lastHeardPos)
		end
		return nil
	elseif s == "OfficeRoutine" or s == "ReturningToPatrol" then
		if #mem.patrolPoints == 0 then
			return nil
		end
		if mem.patrolIndex < 1 or mem.patrolIndex > #mem.patrolPoints then
			mem.patrolIndex = pickNearestPatrolIndex(mem, cranePos)
		end
		return cloneVec3(mem.patrolPoints[mem.patrolIndex])
	end
	return nil
end

local function canExitState(mem: CraneMemory, now: number): boolean
	return now - mem.stateEnteredAt >= CraneBehavior.CONFIG.MIN_STATE_DWELL_SEC
end

local function pickBestVisiblePlayer(
	origin: Vec3,
	forward: Vec3,
	players: { PlayerObservation }
): (PlayerObservation?, boolean, number)
	local bestObs: PlayerObservation? = nil
	local bestPeripheral = false
	local bestScore = math.huge

	for _, obs in ipairs(players) do
		if not obs.alive then
			continue
		end
		local visible, isPeripheral, dist = CraneBehavior.canSee(origin, forward, obs.pos, obs.hasLos, obs.posture)
		if visible then
			-- Prefer main-cone sightings and closer players.
			local score = if isPeripheral then dist + 8.0 else dist
			if score < bestScore then
				bestScore = score
				bestObs = obs
				bestPeripheral = isPeripheral
			end
		end
	end

	if not bestObs then
		return nil, false, math.huge
	end
	return bestObs, bestPeripheral, CraneBehavior.distance(origin, bestObs.pos)
end

function CraneBehavior.step(mem: CraneMemory, input: StepInput, dt: number, now: number): (CraneMemory, { HorrorEvent })
	local events: { HorrorEvent } = {}
	local stepDt = math.max(0, dt)

	if input.roomId ~= nil and input.roomId ~= "" and input.roomId ~= mem.roomId then
		mem.roomId = input.roomId
		table.insert(events, {
			type = "CraneEnteredRoom",
			roomId = input.roomId,
			position = cloneVec3(input.pos),
		})
	end

	-- Capturing holds briefly then yields into Searching for a fair escape window.
	if mem.state == "Capturing" then
		if now >= mem.captureEndsAt then
			mem.suspicion = math.min(mem.suspicion, CraneBehavior.CONFIG.SUSPICION_SUSPICIOUS)
			mem.searchExpiresAt = now + CraneBehavior.CONFIG.SEARCH_DURATION_SEC
			transitionState(mem, "Searching", now)
		end
		return mem, events
	end

	local seenObs, isPeripheral, seenDist = pickBestVisiblePlayer(input.pos, input.forward, input.players)

	if seenObs then
		local gain = CraneBehavior.CONFIG.SUSPICION_GAIN_BASE
		if seenDist < 16.0 then
			gain *= CraneBehavior.CONFIG.SUSPICION_GAIN_CLOSE_MULT
		end
		if seenObs.posture == "Sprint" then
			gain *= CraneBehavior.CONFIG.SUSPICION_GAIN_SPRINT_MULT
		end
		if isPeripheral then
			gain *= CraneBehavior.CONFIG.SUSPICION_GAIN_PERIPHERAL_MULT
		end
		mem.suspicion = clamp(mem.suspicion + gain * stepDt, 0, CraneBehavior.CONFIG.SUSPICION_MAX)
		mem.targetUserId = seenObs.userId
		mem.lastKnownPos = cloneVec3(seenObs.pos)

		if now - mem.lastObservedEmitAt >= CraneBehavior.CONFIG.OBSERVED_EMIT_COOLDOWN_SEC then
			mem.lastObservedEmitAt = now
			table.insert(events, {
				type = "CraneObservedPlayer",
				userId = seenObs.userId,
				suspicion = mem.suspicion,
				position = cloneVec3(seenObs.pos),
			})
		end

		local isPursuing = mem.state == "Pursuing"
		-- Direct fair capture gate: <= 4.2 studs + raycast-verified LOS + cooldown ready.
		if
			seenObs.hasLos
			and seenDist <= CraneBehavior.CONFIG.CAPTURE_RANGE
			and now >= mem.captureCooldownUntil
			and (isPursuing or mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_PURSUING)
		then
			mem.captureCooldownUntil = now + CraneBehavior.CONFIG.CAPTURE_COOLDOWN_SEC
			mem.captureEndsAt = now + CraneBehavior.CONFIG.CAPTURE_HOLD_SEC
			mem.lastCaptureAt = now
			transitionState(mem, "Capturing", now)
			table.insert(events, {
				type = "CraneCaptureRequested",
				userId = seenObs.userId,
				cranePosition = cloneVec3(input.pos),
			})
			return mem, events
		end

		-- Gradual escalation from visual awareness -> Pursuing.
		if mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_PURSUING or isPursuing then
			transitionState(mem, "Pursuing", now)
		elseif
			mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_QUESTIONING
			and seenDist <= CraneBehavior.CONFIG.QUESTION_MAX_RANGE
			and seenObs.posture ~= "Sprint"
		then
			if mem.state ~= "Questioning" and canExitState(mem, now) then
				mem.questionExpiresAt = now + CraneBehavior.CONFIG.QUESTION_DURATION_SEC
				transitionState(mem, "Questioning", now)
			end
		elseif mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_SUSPICIOUS then
			if mem.state ~= "Suspicious" and mem.state ~= "Questioning" and canExitState(mem, now) then
				transitionState(mem, "Suspicious", now)
			end
		elseif mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_OBSERVING then
			if
				(
					mem.state == "OfficeRoutine"
					or mem.state == "Supervising"
					or mem.state == "ReturningToPatrol"
					or mem.state == "Searching"
					or mem.state == "InvestigatingNoise"
				) and canExitState(mem, now)
			then
				transitionState(mem, "Observing", now)
			end
		end
	else
		mem.suspicion = clamp(
			mem.suspicion - CraneBehavior.CONFIG.SUSPICION_DECAY_PER_SEC * stepDt,
			0,
			CraneBehavior.CONFIG.SUSPICION_MAX
		)

		local activeVisualState = mem.state == "Pursuing"
			or mem.state == "Questioning"
			or mem.state == "Suspicious"
			or mem.state == "Observing"
		if activeVisualState and canExitState(mem, now) then
			if mem.state == "Pursuing" or mem.state == "Questioning" or mem.state == "Suspicious" then
				local lostPos = if mem.lastKnownPos then cloneVec3(mem.lastKnownPos) else cloneVec3(input.pos)
				mem.targetUserId = nil
				mem.searchExpiresAt = now + CraneBehavior.CONFIG.SEARCH_DURATION_SEC
				transitionState(mem, "Searching", now)
				table.insert(events, {
					type = "CraneLostSight",
					lastKnownPosition = lostPos,
				})
			else
				mem.targetUserId = nil
				transitionState(mem, "ReturningToPatrol", now)
			end
		end
	end

	-- Non-visual state progression.
	if mem.state == "Questioning" then
		if now >= mem.questionExpiresAt then
			if seenObs and mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_QUESTIONING then
				mem.suspicion = math.max(mem.suspicion, CraneBehavior.CONFIG.SUSPICION_PURSUING)
				transitionState(mem, "Pursuing", now)
			else
				mem.searchExpiresAt = now + CraneBehavior.CONFIG.SEARCH_DURATION_SEC
				transitionState(mem, "Searching", now)
			end
		end
	elseif mem.state == "InvestigatingNoise" then
		if not mem.lastHeardPos or now >= mem.investigateExpiresAt then
			mem.lastHeardPos = nil
			mem.lastHeardLoudness = 0
			mem.searchExpiresAt = now + CraneBehavior.CONFIG.SEARCH_DURATION_SEC
			transitionState(mem, "Searching", now)
		elseif flatDistance(input.pos, mem.lastHeardPos) <= CraneBehavior.CONFIG.INVESTIGATE_ARRIVE_RADIUS then
			mem.lastKnownPos = cloneVec3(mem.lastHeardPos)
			mem.lastHeardPos = nil
			mem.lastHeardLoudness = 0
			mem.searchExpiresAt = now + CraneBehavior.CONFIG.SEARCH_DURATION_SEC
			transitionState(mem, "Searching", now)
		end
	elseif mem.state == "Searching" then
		if
			mem.lastKnownPos
			and flatDistance(input.pos, mem.lastKnownPos) <= CraneBehavior.CONFIG.SEARCH_ARRIVE_RADIUS
		then
			mem.lastKnownPos = nil
		end
		if
			mem.lastHeardPos
			and flatDistance(input.pos, mem.lastHeardPos) <= CraneBehavior.CONFIG.SEARCH_ARRIVE_RADIUS
		then
			mem.lastHeardPos = nil
		end
		if now >= mem.searchExpiresAt then
			mem.lastKnownPos = nil
			mem.lastHeardPos = nil
			mem.lastHeardLoudness = 0
			transitionState(mem, "ReturningToPatrol", now)
		end
	elseif mem.state == "Supervising" then
		if now >= mem.superviseEndsAt then
			transitionState(mem, "OfficeRoutine", now)
		end
	elseif mem.state == "ReturningToPatrol" then
		if #mem.patrolPoints == 0 then
			transitionState(mem, "OfficeRoutine", now)
		else
			local goal = mem.patrolPoints[mem.patrolIndex] or mem.patrolPoints[1]
			if flatDistance(input.pos, goal) <= CraneBehavior.CONFIG.PATROL_ARRIVE_RADIUS then
				transitionState(mem, "OfficeRoutine", now)
			end
		end
	elseif mem.state == "OfficeRoutine" then
		if #mem.patrolPoints > 0 then
			local goal = mem.patrolPoints[mem.patrolIndex] or mem.patrolPoints[1]
			if flatDistance(input.pos, goal) <= CraneBehavior.CONFIG.PATROL_ARRIVE_RADIUS then
				mem.patrolIndex = (mem.patrolIndex % #mem.patrolPoints) + 1
				mem.superviseEndsAt = now + CraneBehavior.CONFIG.SUPERVISE_DURATION_SEC
				transitionState(mem, "Supervising", now)
			end
		end
	end

	return mem, events
end

-- B2 Wired Desk Worker Attention Coordinator (multi-player-safe, hysteresis).
function CraneBehavior.createWorkerAttentionState(workerName: string, defaultLookDir: Vec3?): WorkerAttentionState
	return {
		workerName = workerName,
		defaultLookDir = if defaultLookDir then cloneVec3(defaultLookDir) else { x = 0, y = 0, z = 1 },
		targetUserId = nil,
		isTyping = true,
		lastChangedAt = -math.huge,
	}
end

function CraneBehavior.updateWorkerAttention(
	workerState: WorkerAttentionState,
	workerPos: Vec3,
	players: { WorkerPlayerSample },
	now: number
): (WorkerAttentionState, { HorrorEvent }, Vec3)
	local events: { HorrorEvent } = {}
	local enterRange = CraneBehavior.CONFIG.WORKER_ATTENTION_ENTER_RANGE
	local exitRange = CraneBehavior.CONFIG.WORKER_ATTENTION_EXIT_RANGE

	local currentTargetId = workerState.targetUserId
	local currentTargetPos: Vec3? = nil
	local currentTargetDist = math.huge

	local closestId: number? = nil
	local closestPos: Vec3? = nil
	local closestDist = math.huge

	for _, sample in ipairs(players) do
		if not sample.alive then
			continue
		end
		local dist = CraneBehavior.distance(workerPos, sample.pos)
		if sample.userId == currentTargetId and dist <= exitRange then
			currentTargetPos = sample.pos
			currentTargetDist = dist
		end
		if dist <= enterRange and dist < closestDist then
			closestDist = dist
			closestId = sample.userId
			closestPos = sample.pos
		end
	end

	-- Keep the existing viewer via hysteresis unless they leave exitRange or a strictly closer player enters.
	local nextTargetId: number? = nil
	local nextTargetPos: Vec3? = nil
	if closestId ~= nil and closestPos ~= nil then
		if currentTargetId ~= nil and currentTargetPos ~= nil and closestId ~= currentTargetId then
			if closestDist + 0.35 < currentTargetDist then
				nextTargetId = closestId
				nextTargetPos = closestPos
			else
				nextTargetId = currentTargetId
				nextTargetPos = currentTargetPos
			end
		else
			nextTargetId = closestId
			nextTargetPos = closestPos
		end
	elseif currentTargetId ~= nil and currentTargetPos ~= nil then
		nextTargetId = currentTargetId
		nextTargetPos = currentTargetPos
	end

	local nextIsTyping = nextTargetId == nil
	if nextTargetId ~= currentTargetId then
		workerState.targetUserId = nextTargetId
		workerState.lastChangedAt = now
		if workerState.isTyping and not nextIsTyping and nextTargetId ~= nil then
			table.insert(events, {
				type = "WorkerStoppedTyping",
				workerName = workerState.workerName,
				userId = nextTargetId,
				position = cloneVec3(workerPos),
			})
		end
		table.insert(events, {
			type = "WorkerAttentionChanged",
			workerName = workerState.workerName,
			targetUserId = nextTargetId,
			position = cloneVec3(workerPos),
		})
	end
	workerState.isTyping = nextIsTyping

	local lookTarget: Vec3
	if nextTargetPos then
		lookTarget = { x = nextTargetPos.x, y = workerPos.y, z = nextTargetPos.z }
	else
		lookTarget = {
			x = workerPos.x + workerState.defaultLookDir.x,
			y = workerPos.y,
			z = workerPos.z + workerState.defaultLookDir.z,
		}
	end

	return workerState, events, lookTarget
end

return CraneBehavior
