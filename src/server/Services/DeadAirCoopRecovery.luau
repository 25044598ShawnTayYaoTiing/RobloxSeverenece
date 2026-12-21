--!strict
--[[
	DeadAirCoopRecovery — Pure-Luau co-op recovery, reservation, item safety,
	and server-authoritative action validation module for DEAD AIR.

	Zero hard Roblox Instance dependencies: runs identically in Roblox Server
	AND headlessly in Lune for exhaustive 1P-4P recovery matrix testing.
]]

export type Vec3 = {
	X: number,
	Y: number,
	Z: number,
}

export type RoleName = "Operator" | "Field" | "TraceReader" | "BreakerRunner"

export type RoleFlags = {
	Operator: boolean,
	Field: boolean,
	TraceReader: boolean,
	BreakerRunner: boolean,
}

export type LossReason = "Death" | "Disconnect" | "LobbyReturn" | "Timeout"

export type DirectiveKind =
	"ResetVent"
	| "RecomputeElevator"
	| "RecomputeExit"
	| "RoundLost"
	| "ReassignOperator"
	| "DropItem"
	| "RescueItem"
	| "ReleaseReservations"
	| "MarkDead"

export type Directive = {
	kind: DirectiveKind,
	userId: number?,
	role: RoleName?,
	itemName: string?,
	socketId: string?,
	position: Vec3?,
	zone: string?,
	reason: string?,
}

export type StationReservation = {
	stationId: string,
	userId: number,
	channelId: string?,
	sessionId: string?,
	reservedAt: number,
}

export type ChannelReservation = {
	channelId: string,
	userId: number,
	stationId: string,
	sessionId: string?,
	reservedAt: number,
}

export type ItemRecord = {
	itemName: string,
	ownerUserId: number?,
	dropped: boolean,
	droppedAt: number?,
	rescueAt: number?,
	rescued: boolean,
	socketId: string?,
	zone: string?,
	position: Vec3?,
	pickupLockedBy: number?,
	pickupLockAt: number?,
	claimVersion: number,
}

export type RateBucket = {
	tokens: number,
	updatedAt: number,
	lastActionAt: number,
}

export type BoundsBox = {
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
	minZ: number,
	maxZ: number,
}

export type AnchorsAdapter = {
	ANCHORS: { [string]: any }?,
	getSpec: ((string) -> any?)?,
	getRecoverySocketForPosition: ((any) -> string)?,
	resolveAnchor: ((string) -> (any, any?))?,
}

export type ActionRequest = {
	userId: any,
	action: any,
	expectedStep: any?,
	stationId: any?,
	channelId: any?,
	requiredItem: any?,
	sessionId: any?,
	playerPosition: any?,
	targetPosition: any?,
	maxDistance: any?,
	integerValue: any?,
	minInt: any?,
	maxInt: any?,
	numberValue: any?,
	minNum: any?,
	maxNum: any?,
	now: any?,
}

export type ContextOptions = {
	rescueAfterSec: number?,
	maxDistance: number?,
	minActionInterval: number?,
	rateCapacity: number?,
	rateRefillPerSec: number?,
	anchors: AnchorsAdapter?,
	clock: (() -> number)?,
}

export type RecoveryContext = {
	roundId: number,
	active: boolean,
	ending: boolean,
	step: string,
	rescueAfterSec: number,
	maxDistance: number,
	minActionInterval: number,
	rateCapacity: number,
	rateRefillPerSec: number,
	-- Roster
	members: { [number]: boolean },
	memberOrder: { number },
	alive: { [number]: boolean },
	disconnected: { [number]: boolean },
	-- Roles
	roles: { [number]: RoleFlags },
	roleAssignments: { [string]: number? },
	soloDualAccess: boolean,
	-- Reservations
	stationLocks: { [string]: StationReservation },
	channelLocks: { [string]: ChannelReservation },
	playerStations: { [number]: { [string]: boolean } },
	playerChannels: { [number]: { [string]: boolean } },
	-- Key items
	items: { [string]: ItemRecord },
	-- Checkpoint & encounter state
	runnerUserId: number?,
	operatorUserId: number?,
	checkedExit: { [number]: boolean },
	elevatorReady: { [number]: boolean },
	voiceFlags: { [number]: number },
	micFlags: { [number]: boolean },
	lastPositions: { [number]: Vec3 },
	sessions: { [number]: string },
	-- Security rate limits
	rateLimits: { [number]: RateBucket },
	-- Recomputed aggregate flags
	allSurvivorsAtExit: boolean,
	elevatorReadyAll: boolean,
	-- Environment adapters
	anchors: AnchorsAdapter?,
	clock: () -> number,
	playBoundsUpper: BoundsBox,
	playBoundsLower: BoundsBox,
	playBoundsExecutive: BoundsBox,
}

local DeadAirCoopRecovery = {}

DeadAirCoopRecovery.DEFAULT_RESCUE_AFTER_SEC = 25
DeadAirCoopRecovery.DEFAULT_MAX_DISTANCE = 9
DeadAirCoopRecovery.DEFAULT_MIN_ACTION_INTERVAL = 0.09
DeadAirCoopRecovery.DEFAULT_RATE_CAPACITY = 8
DeadAirCoopRecovery.DEFAULT_RATE_REFILL_PER_SEC = 8
DeadAirCoopRecovery.MAX_CREW_SIZE = 4

local ALL_ROLES: { RoleName } = { "Operator", "Field", "TraceReader", "BreakerRunner" }

local ROLE_COUNT_PRIORITY: { RoleName } = { "Operator", "Field", "TraceReader", "BreakerRunner" }

-- Canonical fallback coordinates matching DeadAirAnchors.ANCHORS (9b9b886).
local FALLBACK_RECOVERY_SOCKETS: { [string]: { zone: string, pos: { number } } } = {
	["Recovery.Central"] = { zone = "MainOffice", pos = { 0.0, 2.8, 24.0 } },
	["Recovery.Index"] = { zone = "MainOffice", pos = { -16.0, 2.8, -14.0 } },
	["Recovery.Audit"] = { zone = "ArchiveRoom", pos = { -16.0, 2.8, 20.0 } },
	["Recovery.Assay"] = { zone = "MainOffice", pos = { 18.0, 2.8, -20.0 } },
	["Recovery.Watch"] = { zone = "MainOffice", pos = { 16.0, 2.8, 22.0 } },
	["Recovery.B2"] = { zone = "B2Hall", pos = { 0.0, -19.0, 0.0 } },
}

local DEFAULT_BOUNDS_UPPER: BoundsBox = {
	minX = -36,
	maxX = 36,
	minY = 2.75, -- Prevents sunk Y=2.65 floor-clipping drops.
	maxY = 16,
	minZ = -44,
	maxZ = 44,
}

local DEFAULT_BOUNDS_EXECUTIVE: BoundsBox = {
	minX = 48,
	maxX = 84,
	minY = 2.75,
	maxY = 16,
	minZ = -34,
	maxZ = 2,
}

local DEFAULT_BOUNDS_LOWER: BoundsBox = {
	minX = -36,
	maxX = 36,
	minY = -23,
	maxY = -10,
	minZ = -44,
	maxZ = 44,
}

local function tryLoadDefaultAnchors(): AnchorsAdapter?
	local ok, mod = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local shared = rs:FindFirstChild("Shared")
		local scriptInst = shared and shared:FindFirstChild("DeadAirAnchors")
		if scriptInst and scriptInst:IsA("ModuleScript") then
			return (require :: any)(scriptInst)
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		return mod :: AnchorsAdapter
	end
	return nil
end

local function defaultClock(): number
	local ok, t = pcall(function()
		return workspace:GetServerTimeNow()
	end)
	if ok and type(t) == "number" and t == t then
		return t
	end
	return os.clock()
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isValidUserId(v: any): boolean
	return isFiniteNumber(v) and v > 0 and v == math.floor(v)
end

local function isValidIdString(v: any, maxLen: number?): boolean
	local limit = maxLen or 64
	return type(v) == "string" and #v > 0 and #v <= limit
end

local function copyVec(v: Vec3): Vec3
	return { X = v.X, Y = v.Y, Z = v.Z }
end

local function extractVec3(raw: any): Vec3?
	if raw == nil then
		return nil
	end
	local t = type(raw)
	if t ~= "table" and t ~= "userdata" then
		return nil
	end
	local ok, x, y, z = pcall(function()
		return raw.X, raw.Y, raw.Z
	end)
	if not ok then
		return nil
	end
	if not (isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z)) then
		return nil
	end
	return { X = x :: number, Y = y :: number, Z = z :: number }
end

local function distanceBetween(a: Vec3, b: Vec3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function inBox(pos: Vec3, box: BoundsBox): boolean
	return pos.X >= box.minX
		and pos.X <= box.maxX
		and pos.Y >= box.minY
		and pos.Y <= box.maxY
		and pos.Z >= box.minZ
		and pos.Z <= box.maxZ
end

local function isLowerStep(step: string): boolean
	return step == "Lock" or step == "Split" or step == "Shutter" or step == "Drain" or step == "Exit"
end

local function fallbackSocketIdForPosition(pos: Vec3): string
	if pos.Y <= -10 then
		return "Recovery.B2"
	end
	if math.abs(pos.X) < 6 then
		return "Recovery.Central"
	elseif pos.X < 0 then
		return if pos.Z < 0 then "Recovery.Index" else "Recovery.Audit"
	else
		return if pos.Z < 0 then "Recovery.Assay" else "Recovery.Watch"
	end
end

local function getSocketId(ctx: RecoveryContext, pos: Vec3): string
	local anchors = ctx.anchors
	if anchors and type(anchors.getRecoverySocketForPosition) == "function" then
		local ok, id = pcall(anchors.getRecoverySocketForPosition, pos)
		if ok and isValidIdString(id, 64) then
			return id :: string
		end
	end
	return fallbackSocketIdForPosition(pos)
end

local function resolveSocketData(ctx: RecoveryContext, socketId: string): (Vec3, string)
	local anchors = ctx.anchors
	local fallback = FALLBACK_RECOVERY_SOCKETS[socketId] or FALLBACK_RECOVERY_SOCKETS["Recovery.Central"]
	local zone = fallback.zone
	local pos: Vec3 = { X = fallback.pos[1], Y = fallback.pos[2], Z = fallback.pos[3] }

	if anchors then
		local spec: any = nil
		if type(anchors.getSpec) == "function" then
			local okSpec, s = pcall(anchors.getSpec, socketId)
			if okSpec and type(s) == "table" then
				spec = s
			end
		elseif type(anchors.ANCHORS) == "table" then
			spec = anchors.ANCHORS[socketId]
		end

		if type(spec) == "table" then
			if type(spec.zone) == "string" and #spec.zone > 0 then
				zone = spec.zone
			end
			if type(spec.pos) == "table" then
				local sx, sy, sz = spec.pos[1], spec.pos[2], spec.pos[3]
				if isFiniteNumber(sx) and isFiniteNumber(sy) and isFiniteNumber(sz) then
					pos = { X = sx, Y = sy, Z = sz }
				end
			end
		end

		if type(anchors.resolveAnchor) == "function" then
			local okRes, resolved = pcall(anchors.resolveAnchor, socketId)
			if okRes then
				local rVec = extractVec3(resolved)
				if rVec then
					pos = rVec
				end
			end
		end
	end

	return pos, zone
end

local function isPositionReachable(ctx: RecoveryContext, pos: Vec3): boolean
	return inBox(pos, ctx.playBoundsUpper) or inBox(pos, ctx.playBoundsLower) or inBox(pos, ctx.playBoundsExecutive)
end

local function emptyRoleFlags(): RoleFlags
	return {
		Operator = false,
		Field = false,
		TraceReader = false,
		BreakerRunner = false,
	}
end

local function allRoleFlags(): RoleFlags
	return {
		Operator = true,
		Field = true,
		TraceReader = true,
		BreakerRunner = true,
	}
end

local function copyRoleFlags(src: RoleFlags): RoleFlags
	return {
		Operator = src.Operator,
		Field = src.Field,
		TraceReader = src.TraceReader,
		BreakerRunner = src.BreakerRunner,
	}
end

local function isAliveInternal(ctx: RecoveryContext, userId: number): boolean
	return ctx.members[userId] == true and ctx.alive[userId] == true and ctx.disconnected[userId] ~= true
end

local function getLivingList(ctx: RecoveryContext, overrideList: { number }?): { number }
	local out: { number } = {}
	local seen: { [number]: boolean } = {}
	local source = overrideList or ctx.memberOrder
	for _, uid in ipairs(source) do
		if isValidUserId(uid) and not seen[uid] and isAliveInternal(ctx, uid) then
			seen[uid] = true
			table.insert(out, uid)
		end
	end
	if overrideList == nil then
		-- Include any alive member added outside memberOrder.
		for uid, flag in pairs(ctx.members) do
			if flag and not seen[uid] and isAliveInternal(ctx, uid) then
				seen[uid] = true
				table.insert(out, uid)
			end
		end
	end
	return out
end

local function computeAllFlagged(living: { number }, flags: { [number]: boolean }): boolean
	if #living == 0 then
		return false
	end
	for _, uid in ipairs(living) do
		if flags[uid] ~= true then
			return false
		end
	end
	return true
end

local function sortedItemNames(items: { [string]: ItemRecord }): { string }
	local names: { string } = {}
	for name in pairs(items) do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

local function nowOf(ctx: RecoveryContext, overrideNow: any?): number
	if isFiniteNumber(overrideNow) then
		return overrideNow :: number
	end
	local t = ctx.clock()
	if isFiniteNumber(t) then
		return t
	end
	return 0
end

local function getRoleCountForCrew(crewSize: number): { RoleName }
	if crewSize <= 0 then
		return {}
	elseif crewSize == 1 then
		return ALL_ROLES
	elseif crewSize == 2 then
		return { "Operator", "Field" }
	elseif crewSize == 3 then
		return { "Operator", "Field", "TraceReader" }
	end
	return ROLE_COUNT_PRIORITY
end

-- ============================================================================
-- Context lifecycle
-- ============================================================================

function DeadAirCoopRecovery.createContext(options: ContextOptions?): RecoveryContext
	local opts: ContextOptions = if options ~= nil then options else {} :: ContextOptions
	local minInterval = if isFiniteNumber(opts.minActionInterval)
		then math.max(DeadAirCoopRecovery.DEFAULT_MIN_ACTION_INTERVAL, opts.minActionInterval :: number)
		else DeadAirCoopRecovery.DEFAULT_MIN_ACTION_INTERVAL
	local rescueSec = if isFiniteNumber(opts.rescueAfterSec) and (opts.rescueAfterSec :: number) > 0
		then opts.rescueAfterSec :: number
		else DeadAirCoopRecovery.DEFAULT_RESCUE_AFTER_SEC
	local maxDist = if isFiniteNumber(opts.maxDistance) and (opts.maxDistance :: number) > 0
		then opts.maxDistance :: number
		else DeadAirCoopRecovery.DEFAULT_MAX_DISTANCE
	local rateCap = if isFiniteNumber(opts.rateCapacity) and (opts.rateCapacity :: number) >= 1
		then opts.rateCapacity :: number
		else DeadAirCoopRecovery.DEFAULT_RATE_CAPACITY
	local rateRefill = if isFiniteNumber(opts.rateRefillPerSec) and (opts.rateRefillPerSec :: number) > 0
		then opts.rateRefillPerSec :: number
		else DeadAirCoopRecovery.DEFAULT_RATE_REFILL_PER_SEC

	return {
		roundId = 0,
		active = false,
		ending = false,
		step = "Lobby",
		rescueAfterSec = rescueSec,
		maxDistance = maxDist,
		minActionInterval = minInterval,
		rateCapacity = rateCap,
		rateRefillPerSec = rateRefill,
		members = {},
		memberOrder = {},
		alive = {},
		disconnected = {},
		roles = {},
		roleAssignments = {},
		soloDualAccess = false,
		stationLocks = {},
		channelLocks = {},
		playerStations = {},
		playerChannels = {},
		items = {},
		runnerUserId = nil,
		operatorUserId = nil,
		checkedExit = {},
		elevatorReady = {},
		voiceFlags = {},
		micFlags = {},
		lastPositions = {},
		sessions = {},
		rateLimits = {},
		allSurvivorsAtExit = false,
		elevatorReadyAll = false,
		anchors = if opts.anchors ~= nil then opts.anchors else tryLoadDefaultAnchors(),
		clock = if type(opts.clock) == "function" then opts.clock else defaultClock,
		playBoundsUpper = DEFAULT_BOUNDS_UPPER,
		playBoundsLower = DEFAULT_BOUNDS_LOWER,
		playBoundsExecutive = DEFAULT_BOUNDS_EXECUTIVE,
	}
end

function DeadAirCoopRecovery.setAnchors(ctx: RecoveryContext, anchors: AnchorsAdapter?): ()
	ctx.anchors = anchors
end

function DeadAirCoopRecovery.resetRound(ctx: RecoveryContext): ()
	ctx.roundId += 1
	ctx.active = false
	ctx.ending = false
	ctx.step = "Lobby"
	ctx.members = {}
	ctx.memberOrder = {}
	ctx.alive = {}
	ctx.disconnected = {}
	ctx.roles = {}
	ctx.roleAssignments = {}
	ctx.soloDualAccess = false
	ctx.stationLocks = {}
	ctx.channelLocks = {}
	ctx.playerStations = {}
	ctx.playerChannels = {}
	ctx.items = {}
	ctx.runnerUserId = nil
	ctx.operatorUserId = nil
	ctx.checkedExit = {}
	ctx.elevatorReady = {}
	ctx.voiceFlags = {}
	ctx.micFlags = {}
	ctx.lastPositions = {}
	ctx.sessions = {}
	ctx.rateLimits = {}
	ctx.allSurvivorsAtExit = false
	ctx.elevatorReadyAll = false
end

function DeadAirCoopRecovery.startRound(
	ctx: RecoveryContext,
	userIds: { number },
	initialStep: string?
): RecoveryContext
	DeadAirCoopRecovery.resetRound(ctx)
	local seen: { [number]: boolean } = {}
	for _, uid in ipairs(userIds) do
		if isValidUserId(uid) and not seen[uid] and #ctx.memberOrder < DeadAirCoopRecovery.MAX_CREW_SIZE then
			seen[uid] = true
			ctx.members[uid] = true
			ctx.alive[uid] = true
			ctx.disconnected[uid] = false
			table.insert(ctx.memberOrder, uid)
		end
	end
	if #ctx.memberOrder > 0 then
		ctx.active = true
		ctx.ending = false
		ctx.step = if isValidIdString(initialStep, 64) then initialStep :: string else "Lift"
		DeadAirCoopRecovery.assignRoles(ctx)
		ctx.operatorUserId = ctx.roleAssignments.Operator
	end
	return ctx
end

function DeadAirCoopRecovery.canJoinActiveRound(ctx: RecoveryContext, _userId: number?): (boolean, string?)
	if type(ctx) ~= "table" then
		return false, "invalid_context"
	end
	if ctx.ending then
		return false, "round_ending"
	end
	if ctx.active then
		return false, "round_in_progress"
	end
	return false, "no_active_round"
end

function DeadAirCoopRecovery.getLivingUserIds(ctx: RecoveryContext): { number }
	return getLivingList(ctx, nil)
end

function DeadAirCoopRecovery.isPlayerAlive(ctx: RecoveryContext, userId: number): boolean
	if not isValidUserId(userId) then
		return false
	end
	return isAliveInternal(ctx, userId)
end

-- ============================================================================
-- 1. Role assignment & interchangeability (1P-4P)
-- ============================================================================

function DeadAirCoopRecovery.assignRoles(ctx: RecoveryContext, livingUserIds: { number }?): { [number]: RoleFlags }
	local living = getLivingList(ctx, livingUserIds)
	ctx.roles = {}
	ctx.roleAssignments = {}

	if #living == 0 then
		ctx.soloDualAccess = false
		ctx.operatorUserId = nil
		return {}
	end

	if #living == 1 then
		local solo = living[1]
		ctx.soloDualAccess = true
		ctx.roles[solo] = allRoleFlags()
		for _, role in ipairs(ALL_ROLES) do
			ctx.roleAssignments[role] = solo
		end
		ctx.operatorUserId = solo
		return { [solo] = copyRoleFlags(ctx.roles[solo]) }
	end

	ctx.soloDualAccess = false
	for _, uid in ipairs(living) do
		ctx.roles[uid] = emptyRoleFlags()
	end

	local activeRoles = getRoleCountForCrew(#living)
	for i, role in ipairs(activeRoles) do
		local uid = living[i]
		if uid ~= nil then
			ctx.roles[uid][role] = true
			ctx.roleAssignments[role] = uid
		end
	end

	ctx.operatorUserId = ctx.roleAssignments.Operator

	local snapshot: { [number]: RoleFlags } = {}
	for uid, flags in pairs(ctx.roles) do
		snapshot[uid] = copyRoleFlags(flags)
	end
	return snapshot
end

function DeadAirCoopRecovery.reassignOnChange(ctx: RecoveryContext, livingUserIds: { number }?): { [number]: RoleFlags }
	local living = getLivingList(ctx, livingUserIds)
	if #living <= 1 then
		return DeadAirCoopRecovery.assignRoles(ctx, living)
	end

	-- Preserve the current living Operator so active monitor work isn't disrupted.
	local preferredOp = ctx.operatorUserId or ctx.roleAssignments.Operator
	if preferredOp ~= nil and isAliveInternal(ctx, preferredOp) then
		local ordered: { number } = { preferredOp }
		for _, uid in ipairs(living) do
			if uid ~= preferredOp then
				table.insert(ordered, uid)
			end
		end
		return DeadAirCoopRecovery.assignRoles(ctx, ordered)
	end

	return DeadAirCoopRecovery.assignRoles(ctx, living)
end

function DeadAirCoopRecovery.hasRole(ctx: RecoveryContext, userId: number, role: RoleName): boolean
	if not isValidUserId(userId) or not isAliveInternal(ctx, userId) then
		return false
	end
	if ctx.soloDualAccess then
		return true
	end
	local flags = ctx.roles[userId]
	return flags ~= nil and flags[role] == true
end

function DeadAirCoopRecovery.swapRoles(ctx: RecoveryContext, userIdA: number, userIdB: number): (boolean, string?)
	if not ctx.active or ctx.ending then
		return false, "round_inactive"
	end
	if not (isValidUserId(userIdA) and isValidUserId(userIdB)) then
		return false, "invalid_user_id"
	end
	if userIdA == userIdB then
		return true, nil
	end
	if not (isAliveInternal(ctx, userIdA) and isAliveInternal(ctx, userIdB)) then
		return false, "player_not_alive"
	end
	local flagsA = ctx.roles[userIdA]
	local flagsB = ctx.roles[userIdB]
	if not flagsA or not flagsB then
		return false, "roles_unassigned"
	end
	ctx.roles[userIdA] = flagsB
	ctx.roles[userIdB] = flagsA
	for role, holder in pairs(ctx.roleAssignments) do
		if holder == userIdA then
			ctx.roleAssignments[role] = userIdB
		elseif holder == userIdB then
			ctx.roleAssignments[role] = userIdA
		end
	end
	ctx.operatorUserId = ctx.roleAssignments.Operator
	return true, nil
end

-- ============================================================================
-- 2. Atomic physical station & channel reservation
-- ============================================================================

local function removePlayerStationIndex(ctx: RecoveryContext, userId: number, stationId: string): ()
	local map = ctx.playerStations[userId]
	if map then
		map[stationId] = nil
		if next(map) == nil then
			ctx.playerStations[userId] = nil
		end
	end
end

local function removePlayerChannelIndex(ctx: RecoveryContext, userId: number, channelId: string): ()
	local map = ctx.playerChannels[userId]
	if map then
		map[channelId] = nil
		if next(map) == nil then
			ctx.playerChannels[userId] = nil
		end
	end
end

function DeadAirCoopRecovery.reserveStation(
	ctx: RecoveryContext,
	userId: number,
	stationId: string,
	channelId: string?,
	sessionId: string?,
	now: number?
): (boolean, string?)
	if not ctx.active or ctx.ending then
		return false, "round_inactive"
	end
	if not isValidUserId(userId) or not isAliveInternal(ctx, userId) then
		return false, "player_not_alive"
	end
	if not isValidIdString(stationId, 64) then
		return false, "invalid_station"
	end
	if channelId ~= nil and not isValidIdString(channelId, 64) then
		return false, "invalid_channel"
	end
	if sessionId ~= nil and not isValidIdString(sessionId, 128) then
		return false, "invalid_session"
	end

	local t = nowOf(ctx, now)
	local existingStation = ctx.stationLocks[stationId]
	if existingStation and existingStation.userId ~= userId then
		return false, "station_reserved"
	end

	if channelId ~= nil then
		local existingChannel = ctx.channelLocks[channelId]
		if existingChannel and existingChannel.userId ~= userId then
			return false, "channel_reserved"
		end
	end

	-- Prevent a single player from locking multiple distinct physical stations.
	local ownedStations = ctx.playerStations[userId]
	if ownedStations then
		for otherStation in pairs(ownedStations) do
			if otherStation ~= stationId then
				return false, "player_has_station"
			end
		end
	end

	-- If re-reserving the same station with a new channel, release the previous channel atomically.
	if existingStation and existingStation.channelId ~= nil and existingStation.channelId ~= channelId then
		local oldCh = existingStation.channelId
		if ctx.channelLocks[oldCh] and ctx.channelLocks[oldCh].userId == userId then
			ctx.channelLocks[oldCh] = nil
		end
		removePlayerChannelIndex(ctx, userId, oldCh)
	end

	local reservation: StationReservation = {
		stationId = stationId,
		userId = userId,
		channelId = channelId,
		sessionId = sessionId,
		reservedAt = t,
	}
	ctx.stationLocks[stationId] = reservation
	if not ctx.playerStations[userId] then
		ctx.playerStations[userId] = {}
	end
	ctx.playerStations[userId][stationId] = true

	if channelId ~= nil then
		ctx.channelLocks[channelId] = {
			channelId = channelId,
			userId = userId,
			stationId = stationId,
			sessionId = sessionId,
			reservedAt = t,
		}
		if not ctx.playerChannels[userId] then
			ctx.playerChannels[userId] = {}
		end
		ctx.playerChannels[userId][channelId] = true
	end

	if sessionId ~= nil then
		ctx.sessions[userId] = sessionId
	end

	return true, nil
end

function DeadAirCoopRecovery.releaseStation(ctx: RecoveryContext, userId: number, stationId: string?): boolean
	if not isValidUserId(userId) then
		return false
	end
	if stationId == nil then
		return DeadAirCoopRecovery.releasePlayerReservations(ctx, userId) > 0
	end
	if not isValidIdString(stationId, 64) then
		return false
	end
	local lock = ctx.stationLocks[stationId]
	if not lock or lock.userId ~= userId then
		return false
	end
	ctx.stationLocks[stationId] = nil
	removePlayerStationIndex(ctx, userId, stationId)

	if lock.channelId ~= nil then
		local chLock = ctx.channelLocks[lock.channelId]
		if chLock and chLock.userId == userId then
			ctx.channelLocks[lock.channelId] = nil
		end
		removePlayerChannelIndex(ctx, userId, lock.channelId)
	end

	if (lock.sessionId ~= nil and ctx.sessions[userId] == lock.sessionId) or not ctx.playerStations[userId] then
		ctx.sessions[userId] = nil
	end

	return true
end

function DeadAirCoopRecovery.releasePlayerReservations(ctx: RecoveryContext, userId: number): number
	if not isValidUserId(userId) then
		return 0
	end
	local released = 0
	local stations = ctx.playerStations[userId]
	if stations then
		for stationId in pairs(stations) do
			local lock = ctx.stationLocks[stationId]
			if lock and lock.userId == userId then
				ctx.stationLocks[stationId] = nil
				released += 1
			end
		end
		ctx.playerStations[userId] = nil
	end
	local channels = ctx.playerChannels[userId]
	if channels then
		for channelId in pairs(channels) do
			local lock = ctx.channelLocks[channelId]
			if lock and lock.userId == userId then
				ctx.channelLocks[channelId] = nil
				released += 1
			end
		end
		ctx.playerChannels[userId] = nil
	end
	-- Defensive sweep in case a lock table was mutated directly.
	for stationId, lock in pairs(ctx.stationLocks) do
		if lock.userId == userId then
			ctx.stationLocks[stationId] = nil
			released += 1
		end
	end
	for channelId, lock in pairs(ctx.channelLocks) do
		if lock.userId == userId then
			ctx.channelLocks[channelId] = nil
			released += 1
		end
	end
	ctx.sessions[userId] = nil
	return released
end

function DeadAirCoopRecovery.releaseAllReservations(ctx: RecoveryContext): number
	local count = 0
	for _ in pairs(ctx.stationLocks) do
		count += 1
	end
	for _ in pairs(ctx.channelLocks) do
		count += 1
	end
	ctx.stationLocks = {}
	ctx.channelLocks = {}
	ctx.playerStations = {}
	ctx.playerChannels = {}
	ctx.sessions = {}
	return count
end

function DeadAirCoopRecovery.onPhaseChange(ctx: RecoveryContext, newStep: string): { Directive }
	local directives: { Directive } = {}
	if not isValidIdString(newStep, 64) then
		return directives
	end
	ctx.step = newStep
	local released = DeadAirCoopRecovery.releaseAllReservations(ctx)
	if released > 0 then
		table.insert(directives, {
			kind = "ReleaseReservations",
			reason = "phase_change",
		})
	end
	ctx.checkedExit = {}
	ctx.elevatorReady = {}
	ctx.allSurvivorsAtExit = false
	ctx.elevatorReadyAll = false
	return directives
end

-- ============================================================================
-- 3. Key-item ownership & reachable recovery system
-- ============================================================================

function DeadAirCoopRecovery.resolveSafeDropLocation(
	ctx: RecoveryContext,
	rawPosition: any?
): (string, Vec3, string, boolean)
	local parsed = extractVec3(rawPosition)
	if not parsed then
		local fallbackId = if isLowerStep(ctx.step) then "Recovery.B2" else "Recovery.Central"
		local pos, zone = resolveSocketData(ctx, fallbackId)
		return fallbackId, pos, zone, true
	end

	local socketId = getSocketId(ctx, parsed)
	local socketPos, zone = resolveSocketData(ctx, socketId)

	if not isPositionReachable(ctx, parsed) then
		return socketId, socketPos, zone, true
	end

	-- Keep valid floor drops at or above the canonical safe socket height.
	local safeY = math.max(parsed.Y, socketPos.Y)
	return socketId, { X = parsed.X, Y = safeY, Z = parsed.Z }, zone, (safeY ~= parsed.Y)
end

function DeadAirCoopRecovery.grantItem(
	ctx: RecoveryContext,
	userId: number,
	itemName: string,
	now: number?
): (boolean, string?)
	if not ctx.active or ctx.ending then
		return false, "round_inactive"
	end
	if not isValidUserId(userId) or not isAliveInternal(ctx, userId) then
		return false, "player_not_alive"
	end
	if not isValidIdString(itemName, 64) then
		return false, "invalid_item"
	end
	local existing = ctx.items[itemName]
	if existing then
		if existing.ownerUserId == userId then
			return true, nil
		end
		if existing.ownerUserId ~= nil then
			return false, "item_owned"
		end
		if existing.dropped then
			return false, "item_dropped"
		end
	end
	local _ = nowOf(ctx, now)
	ctx.items[itemName] = {
		itemName = itemName,
		ownerUserId = userId,
		dropped = false,
		droppedAt = nil,
		rescueAt = nil,
		rescued = false,
		socketId = nil,
		zone = nil,
		position = nil,
		pickupLockedBy = nil,
		pickupLockAt = nil,
		claimVersion = if existing then existing.claimVersion + 1 else 1,
	}
	return true, nil
end

function DeadAirCoopRecovery.dropItem(
	ctx: RecoveryContext,
	itemName: string,
	rawPosition: any?,
	now: number?,
	sourceUserId: number?
): (ItemRecord?, string?)
	if not isValidIdString(itemName, 64) then
		return nil, "invalid_item"
	end
	local existing = ctx.items[itemName]
	if sourceUserId ~= nil then
		if not isValidUserId(sourceUserId) then
			return nil, "invalid_user_id"
		end
		if existing and existing.ownerUserId ~= nil and existing.ownerUserId ~= sourceUserId then
			return nil, "not_owner"
		end
	end

	local fallbackSourcePos = if sourceUserId ~= nil then ctx.lastPositions[sourceUserId] else nil
	local targetRaw = if rawPosition ~= nil then rawPosition else fallbackSourcePos
	local socketId, safePos, zone = DeadAirCoopRecovery.resolveSafeDropLocation(ctx, targetRaw)
	local t = nowOf(ctx, now)

	local record: ItemRecord = {
		itemName = itemName,
		ownerUserId = nil,
		dropped = true,
		droppedAt = t,
		rescueAt = t + ctx.rescueAfterSec,
		rescued = false,
		socketId = socketId,
		zone = zone,
		position = safePos,
		pickupLockedBy = nil,
		pickupLockAt = nil,
		claimVersion = if existing then existing.claimVersion + 1 else 1,
	}
	ctx.items[itemName] = record
	return record, nil
end

function DeadAirCoopRecovery.claimPickup(
	ctx: RecoveryContext,
	userId: number,
	itemName: string,
	playerPosition: any?,
	maxDistance: number?,
	now: number?
): (boolean, string?)
	if not ctx.active or ctx.ending then
		return false, "round_inactive"
	end
	if not isValidUserId(userId) or not isAliveInternal(ctx, userId) then
		return false, "player_not_alive"
	end
	if not isValidIdString(itemName, 64) then
		return false, "invalid_item"
	end

	local record = ctx.items[itemName]
	if not record then
		return false, "item_not_found"
	end
	if not record.dropped or record.ownerUserId ~= nil then
		return false, "already_claimed"
	end
	if record.pickupLockedBy ~= nil and record.pickupLockedBy ~= userId then
		return false, "pickup_locked"
	end

	if playerPosition ~= nil then
		local pVec = extractVec3(playerPosition)
		if not pVec then
			return false, "invalid_position"
		end
		if record.position then
			local allowedDist = if isFiniteNumber(maxDistance) and (maxDistance :: number) > 0
				then math.min(maxDistance :: number, ctx.maxDistance)
				else ctx.maxDistance
			if distanceBetween(pVec, record.position) > allowedDist then
				return false, "out_of_range"
			end
		end
	end

	-- Atomic synchronous lock + ownership commit (no yield between check and write).
	local t = nowOf(ctx, now)
	record.pickupLockedBy = userId
	record.pickupLockAt = t
	record.ownerUserId = userId
	record.dropped = false
	record.droppedAt = nil
	record.rescueAt = nil
	record.rescued = false
	record.socketId = nil
	record.zone = nil
	record.position = nil
	record.claimVersion += 1
	record.pickupLockedBy = nil
	record.pickupLockAt = nil
	return true, nil
end

function DeadAirCoopRecovery.checkRescueTimeout(ctx: RecoveryContext, now: number?): { Directive }
	local directives: { Directive } = {}
	if not ctx.active or ctx.ending then
		return directives
	end
	local t = nowOf(ctx, now)
	for _, itemName in ipairs(sortedItemNames(ctx.items)) do
		local record = ctx.items[itemName]
		if record.dropped and record.ownerUserId == nil and record.rescueAt ~= nil and t >= record.rescueAt then
			local socketId = if isValidIdString(record.socketId, 64)
				then record.socketId :: string
				elseif record.position then getSocketId(ctx, record.position)
				elseif isLowerStep(ctx.step) then "Recovery.B2"
				else "Recovery.Central"
			local socketPos, zone = resolveSocketData(ctx, socketId)
			record.socketId = socketId
			record.zone = zone
			record.position = copyVec(socketPos)
			record.droppedAt = t
			record.rescueAt = nil
			record.rescued = true
			record.pickupLockedBy = nil
			record.pickupLockAt = nil
			record.claimVersion += 1
			table.insert(directives, {
				kind = "RescueItem",
				itemName = itemName,
				socketId = socketId,
				position = copyVec(socketPos),
				zone = zone,
				reason = "rescue_timeout",
			})
		end
	end
	return directives
end

function DeadAirCoopRecovery.clearItem(ctx: RecoveryContext, itemName: string): boolean
	if not isValidIdString(itemName, 64) then
		return false
	end
	if ctx.items[itemName] == nil then
		return false
	end
	ctx.items[itemName] = nil
	return true
end

-- ============================================================================
-- 4. Full multiplayer recovery matrix
-- ============================================================================

function DeadAirCoopRecovery.setPlayerPosition(ctx: RecoveryContext, userId: number, rawPosition: any): boolean
	if not isValidUserId(userId) or not ctx.members[userId] then
		return false
	end
	local parsed = extractVec3(rawPosition)
	if not parsed then
		return false
	end
	ctx.lastPositions[userId] = parsed
	return true
end

function DeadAirCoopRecovery.markElevatorReady(ctx: RecoveryContext, userId: number, ready: boolean): boolean
	if not ctx.active or ctx.ending or not isValidUserId(userId) or not isAliveInternal(ctx, userId) then
		return false
	end
	if ready then
		ctx.elevatorReady[userId] = true
	else
		ctx.elevatorReady[userId] = nil
	end
	ctx.elevatorReadyAll = computeAllFlagged(getLivingList(ctx, nil), ctx.elevatorReady)
	return ctx.elevatorReadyAll
end

function DeadAirCoopRecovery.markExitReached(ctx: RecoveryContext, userId: number, reached: boolean): boolean
	if not ctx.active or ctx.ending or not isValidUserId(userId) or not isAliveInternal(ctx, userId) then
		return false
	end
	if reached then
		ctx.checkedExit[userId] = true
	else
		ctx.checkedExit[userId] = nil
	end
	ctx.allSurvivorsAtExit = computeAllFlagged(getLivingList(ctx, nil), ctx.checkedExit)
	return ctx.allSurvivorsAtExit
end

function DeadAirCoopRecovery.onPlayerLost(
	ctx: RecoveryContext,
	userId: number,
	reason: LossReason?,
	now: number?
): { Directive }
	local directives: { Directive } = {}
	if type(ctx) ~= "table" or not isValidUserId(userId) or not ctx.active or ctx.ending then
		return directives
	end
	if ctx.members[userId] ~= true then
		return directives
	end

	local lossReason: string = if type(reason) == "string" and #reason > 0 then reason else "Disconnect"
	local t = nowOf(ctx, now)
	local lastPos = ctx.lastPositions[userId]

	-- Mark dead / departed and clear volatile per-player flags.
	ctx.alive[userId] = false
	if lossReason == "Disconnect" or lossReason == "LobbyReturn" then
		ctx.disconnected[userId] = true
		ctx.rateLimits[userId] = nil
		ctx.lastPositions[userId] = nil
	else
		table.insert(directives, {
			kind = "MarkDead",
			userId = userId,
			reason = lossReason,
		})
	end

	ctx.voiceFlags[userId] = nil
	ctx.micFlags[userId] = nil
	ctx.checkedExit[userId] = nil
	ctx.elevatorReady[userId] = nil

	-- Release any active station/channel/puzzle reservations.
	local released = DeadAirCoopRecovery.releasePlayerReservations(ctx, userId)
	if released > 0 then
		table.insert(directives, {
			kind = "ReleaseReservations",
			userId = userId,
			reason = lossReason,
		})
	end

	-- Drop every key item owned by this player at a reachable recovery socket.
	for _, itemName in ipairs(sortedItemNames(ctx.items)) do
		local record = ctx.items[itemName]
		if record.ownerUserId == userId then
			local dropped = DeadAirCoopRecovery.dropItem(ctx, itemName, lastPos, t, userId)
			if dropped then
				table.insert(directives, {
					kind = "DropItem",
					userId = userId,
					itemName = itemName,
					socketId = dropped.socketId,
					position = if dropped.position then copyVec(dropped.position) else nil,
					zone = dropped.zone,
					reason = lossReason,
				})
			end
		end
	end

	-- Vent / witness runner leaving resets runner state cleanly.
	if ctx.runnerUserId == userId then
		ctx.runnerUserId = nil
		table.insert(directives, {
			kind = "ResetVent",
			userId = userId,
			reason = lossReason,
		})
	end

	local previousOperator = ctx.operatorUserId or ctx.roleAssignments.Operator
	local living = getLivingList(ctx, nil)

	-- Wipe check: all survivors dead or disconnected.
	if #living == 0 then
		ctx.allSurvivorsAtExit = false
		ctx.elevatorReadyAll = false
		ctx.operatorUserId = nil
		ctx.soloDualAccess = false
		ctx.roles = {}
		ctx.roleAssignments = {}
		ctx.ending = true
		table.insert(directives, {
			kind = "RoundLost",
			userId = userId,
			reason = "all_survivors_lost",
		})
		return directives
	end

	-- Recompute 1P-4P roles (automatically grants solo dual-access when #living == 1).
	DeadAirCoopRecovery.reassignOnChange(ctx, living)
	if previousOperator == userId and ctx.operatorUserId ~= nil then
		table.insert(directives, {
			kind = "ReassignOperator",
			userId = ctx.operatorUserId,
			role = "Operator",
			reason = if ctx.soloDualAccess then "solo_dual_access" else "operator_lost",
		})
	end

	-- Recompute elevator transition readiness.
	ctx.elevatorReadyAll = computeAllFlagged(living, ctx.elevatorReady)
	if ctx.step == "Lift" or ctx.step == "Transit" or ctx.step == "Elevator" then
		table.insert(directives, {
			kind = "RecomputeElevator",
			userId = userId,
			reason = if ctx.elevatorReadyAll then "ready" else "waiting",
		})
	end

	-- Recompute final exit / roll call readiness.
	ctx.allSurvivorsAtExit = computeAllFlagged(living, ctx.checkedExit)
	if ctx.step == "Exit" or ctx.step == "Recall" then
		table.insert(directives, {
			kind = "RecomputeExit",
			userId = userId,
			reason = if ctx.allSurvivorsAtExit then "all_at_exit" else "waiting",
		})
	end

	return directives
end

-- ============================================================================
-- 5. Server-authoritative action security validator
-- ============================================================================

local function safeRead(tbl: any, key: string): (boolean, any)
	local ok, val = pcall(function()
		return tbl[key]
	end)
	return ok, val
end

function DeadAirCoopRecovery.validateAction(ctx: RecoveryContext, req: ActionRequest): (boolean, string?)
	if type(ctx) ~= "table" or type(req) ~= "table" then
		return false, "malformed_request"
	end

	local okAction, action = safeRead(req, "action")
	if not okAction or not isValidIdString(action, 64) then
		return false, "invalid_action"
	end

	local okUid, userId = safeRead(req, "userId")
	if not okUid or not isValidUserId(userId) then
		return false, "invalid_user_id"
	end

	if ctx.active ~= true then
		return false, "round_inactive"
	end
	if ctx.ending == true then
		return false, "round_ending"
	end
	if ctx.members[userId] ~= true then
		return false, "not_round_member"
	end
	if ctx.disconnected[userId] == true or ctx.alive[userId] ~= true then
		return false, "player_not_alive"
	end

	local okNow, reqNow = safeRead(req, "now")
	if not okNow then
		return false, "malformed_request"
	end
	local t: number
	if reqNow ~= nil then
		if not isFiniteNumber(reqNow) then
			return false, "invalid_timestamp"
		end
		t = reqNow :: number
	else
		local ct = ctx.clock()
		if not isFiniteNumber(ct) then
			return false, "invalid_timestamp"
		end
		t = ct
	end

	-- Per-player cooldown + token bucket rate limit (minimum 0.09s interval).
	local minInterval = math.max(DeadAirCoopRecovery.DEFAULT_MIN_ACTION_INTERVAL, ctx.minActionInterval)
	local bucket = ctx.rateLimits[userId]
	if bucket then
		local elapsed = t - bucket.lastActionAt
		if elapsed < minInterval then
			return false, "rate_limited"
		end
		local dt = math.max(0, t - bucket.updatedAt)
		bucket.tokens = math.min(ctx.rateCapacity, bucket.tokens + dt * ctx.rateRefillPerSec)
		bucket.updatedAt = t
		if bucket.tokens < 1 then
			return false, "rate_limited"
		end
		bucket.tokens -= 1
		bucket.lastActionAt = t
	else
		ctx.rateLimits[userId] = {
			tokens = math.max(0, ctx.rateCapacity - 1),
			updatedAt = t,
			lastActionAt = t,
		}
	end

	-- Expected phase/step check.
	local okStep, expectedStep = safeRead(req, "expectedStep")
	if not okStep then
		return false, "malformed_request"
	end
	if expectedStep ~= nil then
		if not isValidIdString(expectedStep, 64) then
			return false, "invalid_step"
		end
		if ctx.step ~= expectedStep then
			return false, "wrong_phase"
		end
	end

	-- Station & channel eligibility check.
	local okStation, stationId = safeRead(req, "stationId")
	if not okStation then
		return false, "malformed_request"
	end
	if stationId ~= nil then
		if not isValidIdString(stationId, 64) then
			return false, "invalid_station"
		end
		local sLock = ctx.stationLocks[stationId]
		if sLock and sLock.userId ~= userId then
			return false, "station_reserved"
		end
	end

	local okChannel, channelId = safeRead(req, "channelId")
	if not okChannel then
		return false, "malformed_request"
	end
	if channelId ~= nil then
		if not isValidIdString(channelId, 64) then
			return false, "invalid_channel"
		end
		local cLock = ctx.channelLocks[channelId]
		if cLock and cLock.userId ~= userId then
			return false, "channel_reserved"
		end
	end

	-- Required item ownership check.
	local okItem, requiredItem = safeRead(req, "requiredItem")
	if not okItem then
		return false, "malformed_request"
	end
	if requiredItem ~= nil then
		if not isValidIdString(requiredItem, 64) then
			return false, "invalid_item"
		end
		local record = ctx.items[requiredItem]
		if not record or record.dropped or record.ownerUserId ~= userId then
			return false, "missing_required_item"
		end
	end

	-- Matching puzzle sessionId check.
	local okSession, sessionId = safeRead(req, "sessionId")
	if not okSession then
		return false, "malformed_request"
	end
	if sessionId ~= nil then
		if not isValidIdString(sessionId, 128) then
			return false, "invalid_session"
		end
		if ctx.sessions[userId] ~= sessionId then
			return false, "session_mismatch"
		end
		if stationId ~= nil then
			local sLock = ctx.stationLocks[stationId]
			if sLock and sLock.sessionId ~= nil and sLock.sessionId ~= sessionId then
				return false, "session_mismatch"
			end
		end
	end

	-- Finite position & distance validation.
	local okPPos, playerPosRaw = safeRead(req, "playerPosition")
	local okTPos, targetPosRaw = safeRead(req, "targetPosition")
	local okMaxD, reqMaxDist = safeRead(req, "maxDistance")
	if not okPPos or not okTPos or not okMaxD then
		return false, "malformed_request"
	end

	local pVec: Vec3? = nil
	if playerPosRaw ~= nil then
		pVec = extractVec3(playerPosRaw)
		if not pVec then
			return false, "invalid_position"
		end
	end
	local tVec: Vec3? = nil
	if targetPosRaw ~= nil then
		tVec = extractVec3(targetPosRaw)
		if not tVec then
			return false, "invalid_target_position"
		end
	end
	if pVec and tVec then
		local allowedDist = ctx.maxDistance
		if reqMaxDist ~= nil then
			if not isFiniteNumber(reqMaxDist) or (reqMaxDist :: number) <= 0 then
				return false, "invalid_distance"
			end
			-- Never allow caller input to widen the server-configured maximum.
			allowedDist = math.min(reqMaxDist :: number, ctx.maxDistance)
		end
		if distanceBetween(pVec, tVec) > allowedDist then
			return false, "out_of_range"
		end
	end

	-- Finite integer range validation.
	local okInt, intVal = safeRead(req, "integerValue")
	local okMinI, minInt = safeRead(req, "minInt")
	local okMaxI, maxInt = safeRead(req, "maxInt")
	if not okInt or not okMinI or not okMaxI then
		return false, "malformed_request"
	end
	if intVal ~= nil then
		if not isFiniteNumber(intVal) or intVal ~= math.floor(intVal) then
			return false, "invalid_integer"
		end
		if minInt ~= nil then
			if not isFiniteNumber(minInt) or intVal < (minInt :: number) then
				return false, "integer_out_of_bounds"
			end
		end
		if maxInt ~= nil then
			if not isFiniteNumber(maxInt) or intVal > (maxInt :: number) then
				return false, "integer_out_of_bounds"
			end
		end
	end

	-- Finite number range validation.
	local okNum, numVal = safeRead(req, "numberValue")
	local okMinN, minNum = safeRead(req, "minNum")
	local okMaxN, maxNum = safeRead(req, "maxNum")
	if not okNum or not okMinN or not okMaxN then
		return false, "malformed_request"
	end
	if numVal ~= nil then
		if not isFiniteNumber(numVal) then
			return false, "invalid_number"
		end
		if minNum ~= nil then
			if not isFiniteNumber(minNum) or numVal < (minNum :: number) then
				return false, "number_out_of_bounds"
			end
		end
		if maxNum ~= nil then
			if not isFiniteNumber(maxNum) or numVal > (maxNum :: number) then
				return false, "number_out_of_bounds"
			end
		end
	end

	return true, nil
end

return DeadAirCoopRecovery
