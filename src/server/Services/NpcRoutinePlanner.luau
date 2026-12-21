--!strict
--[[
	NpcRoutinePlanner — Pure, deterministic workplace routine planner for DEAD AIR NPCs.
	Built on DeadAirAnchors so all station coordinates stay synchronized with the map
	(including the relocated 01 INDEX galley at (-24.5, 4.1, -3.4)).

	Compatible with both Roblox (Luau engine) and headless Lune unit tests.
]]

export type Vec3Like = { X: number, Y: number, Z: number }

export type RoutineMode = "Work" | "Read" | "Idle" | "Inspect" | "PauseCrane" | "ReactSound"

export type RoutineWaypoint = {
	anchorId: string,
	pos: Vec3Like,
	lookAt: Vec3Like?,
	mode: RoutineMode,
	dwellSeconds: number,
}

export type RoutineSpec = {
	npcId: string,
	name: string,
	role: string,
	employeeId: string?,
	speed: number,
	staggerOffset: number,
	recoveryAnchorId: string,
	waypoints: { RoutineWaypoint },
}

export type RoutinePhase = "Dwell" | "Move" | "Recover" | "PauseCrane"

export type RoutineState = {
	npcId: string,
	waypoints: { RoutineWaypoint },
	waypointIdx: number,
	phase: RoutinePhase,
	nextMoveAt: number,
	moveDeadline: number,
	retryCount: number,
	recoveryPos: Vec3Like?,
	recoveryAnchorId: string,
	lastDist: number,
	lastProgressAt: number,
	pausedFromPhase: ("Dwell" | "Move" | "Recover")?,
	pausedRemainingDwell: number,
	resumeMode: RoutineMode,
	activeMode: RoutineMode,
	turnPendingUntil: number,
	targetPos: Vec3Like?,
	targetLookAt: Vec3Like?,
}

export type AdvanceResult = {
	action: "Hold" | "Move" | "Arrive" | "Recover" | "Skip" | "Turn",
	targetPos: Vec3Like?,
	targetLookAt: Vec3Like?,
	mode: RoutineMode,
	waypointIdx: number,
	shouldTurnFirst: boolean,
}

local NpcRoutinePlanner = {}

NpcRoutinePlanner.CRANE_PAUSE_RADIUS = 16.0
NpcRoutinePlanner.CRANE_FLOOR_TOLERANCE = 6.0
NpcRoutinePlanner.MIN_DWELL_SECONDS = 5
NpcRoutinePlanner.MAX_DWELL_SECONDS = 13
NpcRoutinePlanner.ARRIVAL_RADIUS = 1.4
NpcRoutinePlanner.STALL_PROGRESS_EPSILON = 0.35
NpcRoutinePlanner.STALL_IDLE_SECONDS = 4.5
NpcRoutinePlanner.STALL_TIMEOUT_SECONDS = 10.0
NpcRoutinePlanner.RECOVERY_TIMEOUT_SECONDS = 8.0
NpcRoutinePlanner.TURN_LEAD_SECONDS = 0.45
NpcRoutinePlanner.DEFAULT_RECOVERY_ANCHOR = "Spine.Center"

local function makeVec3(x: number, y: number, z: number): Vec3Like
	local ok, v = pcall(function(): any
		return (Vector3 :: any).new(x, y, z)
	end)
	if ok and v ~= nil then
		return v
	end
	return { X = x, Y = y, Z = z }
end

local function loadDeadAirAnchors(): any?
	-- Roblox path (never yields indefinitely in tests)
	local okGame, g = pcall(function(): any
		return game
	end)
	if okGame and g ~= nil then
		local okRs, rs = pcall(function(): any
			return g:GetService("ReplicatedStorage")
		end)
		if okRs and rs ~= nil then
			local shared = rs:FindFirstChild("Shared")
			local mod = if shared then shared:FindFirstChild("DeadAirAnchors") else nil
			if mod then
				local okReq, loaded = pcall(require, mod)
				if okReq then
					return loaded
				end
			end
		end
	end

	-- Headless Lune path
	local okLune, loadedLune = pcall(function(): any
		local dynRequire: any = require
		return dynRequire("../../shared/DeadAirAnchors")
	end)
	if okLune then
		return loadedLune
	end

	return nil
end

-- Read raw XYZ safely from Roblox Vector3, Vec3Like table, or 3-element array.
local function readXYZ(v: any): (number, number, number)
	if v == nil then
		return 0, 0, 0
	end
	local vx = v.X
	if vx == nil then
		vx = v[1]
	end
	local vy = v.Y
	if vy == nil then
		vy = v[2]
	end
	local vz = v.Z
	if vz == nil then
		vz = v[3]
	end
	return (if typeof(vx) == "number" then vx else 0),
		(if typeof(vy) == "number" then vy else 0),
		(if typeof(vz) == "number" then vz else 0)
end

-- Verified 9b9b886 fallback table used only if DeadAirAnchors cannot be loaded in a custom runner.
local FALLBACK_ANCHORS: { [string]: { pos: { number }, lookAt: { number }? } } = {
	["Index.ElenaDesk"] = { pos = { -20.0, 4.1, -18.0 }, lookAt = { -10.0, 4.1, -18.0 } },
	["Index.DariaPost"] = { pos = { 2.0, 4.1, 16.0 }, lookAt = { 2.0, 4.1, 4.0 } },
	["Index.Galley"] = { pos = { -24.5, 4.1, -3.4 }, lookAt = { -24.5, 4.1, -1.55 } },
	["Index.Printer"] = { pos = { -9.45, 4.1, 11.0 }, lookAt = { -9.45, 4.1, 14.0 } },
	["Index.Shredder"] = { pos = { -9.45, 4.1, 29.0 }, lookAt = { -9.45, 4.1, 26.0 } },
	["Archives.Drawers"] = { pos = { -29.0, 4.1, 31.5 }, lookAt = { -31.0, 4.1, 33.55 } },
	["Assay.Bench"] = { pos = { 22.0, 4.1, -14.0 }, lookAt = { 29.0, 4.1, -24.0 } },
	["Lobby.Rook"] = { pos = { -14.5, 4.1, 185.0 }, lookAt = { -2.0, 4.1, 198.0 } },
	["Spine.Center"] = { pos = { 0.0, 4.1, 0.0 }, lookAt = { 0.0, 4.1, -20.0 } },
}

local function resolveAnchorVec(
	anchorsMod: any?,
	anchorId: string,
	offsetX: number?,
	offsetZ: number?
): (Vec3Like, Vec3Like?)
	local ox = offsetX or 0
	local oz = offsetZ or 0

	if anchorsMod ~= nil then
		local spec = if typeof(anchorsMod.ANCHORS) == "table" then anchorsMod.ANCHORS[anchorId] else nil
		-- Prefer live engine resolveAnchor only when Roblox Vector3 exists.
		local okGame = pcall(function(): any
			return game
		end)
		if okGame and typeof(anchorsMod.resolveAnchor) == "function" then
			local okRes, p, look = pcall(anchorsMod.resolveAnchor, anchorId)
			if okRes and p ~= nil then
				local px, py, pz = readXYZ(p)
				local posVec = makeVec3(px + ox, py, pz + oz)
				local lookVec: Vec3Like? = nil
				if look ~= nil then
					local lx, ly, lz = readXYZ(look)
					lookVec = makeVec3(lx, ly, lz)
				end
				return posVec, lookVec
			end
		end
		if spec ~= nil and typeof(spec.pos) == "table" then
			local posVec = makeVec3(spec.pos[1] + ox, spec.pos[2], spec.pos[3] + oz)
			local lookVec: Vec3Like? = if typeof(spec.lookAt) == "table"
				then makeVec3(spec.lookAt[1], spec.lookAt[2], spec.lookAt[3])
				else nil
			return posVec, lookVec
		end
	end

	local fb = FALLBACK_ANCHORS[anchorId]
	if fb then
		local posVec = makeVec3(fb.pos[1] + ox, fb.pos[2], fb.pos[3] + oz)
		local lookVec: Vec3Like? = if fb.lookAt then makeVec3(fb.lookAt[1], fb.lookAt[2], fb.lookAt[3]) else nil
		return posVec, lookVec
	end
	return makeVec3(ox, 4.1, oz), nil
end

local function makeWaypoint(
	anchorsMod: any?,
	anchorId: string,
	mode: RoutineMode,
	dwellSeconds: number,
	offsetX: number?,
	offsetZ: number?,
	customLookAt: { number }?
): RoutineWaypoint
	local pos, look = resolveAnchorVec(anchorsMod, anchorId, offsetX, offsetZ)
	if customLookAt then
		look = makeVec3(customLookAt[1], customLookAt[2], customLookAt[3])
	end
	local clampedDwell =
		math.clamp(dwellSeconds, NpcRoutinePlanner.MIN_DWELL_SECONDS, NpcRoutinePlanner.MAX_DWELL_SECONDS)
	return {
		anchorId = anchorId,
		pos = pos,
		lookAt = look,
		mode = mode,
		dwellSeconds = clampedDwell,
	}
end

function NpcRoutinePlanner.toVector3(v: Vec3Like): Vector3
	local x, y, z = readXYZ(v)
	return Vector3.new(x, y, z)
end

function NpcRoutinePlanner.computeFlatDistance(a: any, b: any): number
	local ax, _, az = readXYZ(a)
	local bx, _, bz = readXYZ(b)
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

-- Returns true when Mr. Crane is on the same floor and within 16 studs of the NPC.
function NpcRoutinePlanner.shouldPauseForCrane(npcPos: any, cranePos: any): boolean
	if npcPos == nil or cranePos == nil then
		return false
	end
	local nx, ny, nz = readXYZ(npcPos)
	local cx, cy, cz = readXYZ(cranePos)
	if math.abs(ny - cy) > NpcRoutinePlanner.CRANE_FLOOR_TOLERANCE then
		return false
	end
	local dx = nx - cx
	local dy = ny - cy
	local dz = nz - cz
	local radius = NpcRoutinePlanner.CRANE_PAUSE_RADIUS
	return (dx * dx + dy * dy + dz * dz) <= (radius * radius)
end

-- Deterministic, staggered, non-synchronized Level 06 + Atrium NPC routines built from DeadAirAnchors.
function NpcRoutinePlanner.buildDefaultRoutines(): { [string]: RoutineSpec }
	local anchorsMod = loadDeadAirAnchors()

	return {
		coworker_1 = {
			npcId = "coworker_1",
			name = "Elena Park",
			role = "Index Associate",
			employeeId = "M-0601",
			speed = 8.1,
			staggerOffset = 0.0,
			recoveryAnchorId = "Spine.Center",
			waypoints = {
				makeWaypoint(anchorsMod, "Index.ElenaDesk", "Work", 9, 2.0, 0.5),
				makeWaypoint(anchorsMod, "Index.Galley", "Idle", 6),
				makeWaypoint(anchorsMod, "Index.Printer", "Read", 7),
				makeWaypoint(anchorsMod, "Archives.Drawers", "Inspect", 8),
			},
		},
		coworker_3 = {
			npcId = "coworker_3",
			name = "Daria Sato",
			role = "Continuity Analyst",
			employeeId = "M-0603",
			speed = 7.9,
			staggerOffset = 2.5,
			recoveryAnchorId = "Spine.Center",
			waypoints = {
				makeWaypoint(anchorsMod, "Index.DariaPost", "Work", 11),
				makeWaypoint(anchorsMod, "Spine.Center", "Read", 6),
				makeWaypoint(anchorsMod, "Index.Galley", "Idle", 5),
				makeWaypoint(anchorsMod, "Index.Shredder", "Inspect", 8),
			},
		},
		bg_archivist = {
			npcId = "bg_archivist",
			name = "Hollis Grant",
			role = "Records Archivist",
			employeeId = nil,
			speed = 7.6,
			staggerOffset = 5.0,
			recoveryAnchorId = "Spine.Center",
			waypoints = {
				makeWaypoint(anchorsMod, "Archives.Drawers", "Inspect", 12),
				makeWaypoint(anchorsMod, "Index.Shredder", "Work", 7),
				makeWaypoint(anchorsMod, "Index.Printer", "Read", 9),
				makeWaypoint(anchorsMod, "Index.Galley", "Idle", 6),
			},
		},
		npc_researcher = {
			npcId = "npc_researcher",
			name = "Dr. Nadia Kestrel",
			role = "Assay Researcher",
			employeeId = nil,
			speed = 8.3,
			staggerOffset = 7.5,
			recoveryAnchorId = "Spine.Center",
			waypoints = {
				makeWaypoint(anchorsMod, "Assay.Bench", "Work", 13),
				makeWaypoint(anchorsMod, "Index.Printer", "Read", 8),
				makeWaypoint(anchorsMod, "Spine.Center", "Inspect", 5),
				makeWaypoint(anchorsMod, "Index.Galley", "Idle", 7),
			},
		},
		npc_security_lobby = {
			npcId = "npc_security_lobby",
			name = "Officer Gideon Rook",
			role = "Atrium Security",
			employeeId = nil,
			speed = 7.4,
			staggerOffset = 3.5,
			recoveryAnchorId = "Lobby.Rook",
			waypoints = {
				makeWaypoint(anchorsMod, "Lobby.Rook", "Idle", 10),
				makeWaypoint(anchorsMod, "Lobby.Rook", "Inspect", 6, -2.0, -9.5, { -14.5, 4.1, 185.0 }),
			},
		},
	}
end

function NpcRoutinePlanner.createState(spec: RoutineSpec, now: number): RoutineState
	local anchorsMod = loadDeadAirAnchors()
	local recoveryPos = select(1, resolveAnchorVec(anchorsMod, spec.recoveryAnchorId))
	local first = spec.waypoints[1]
	local initialDwell = first.dwellSeconds + spec.staggerOffset
	return {
		npcId = spec.npcId,
		waypoints = spec.waypoints,
		waypointIdx = 1,
		phase = "Dwell",
		nextMoveAt = now + initialDwell,
		moveDeadline = 0,
		retryCount = 0,
		recoveryPos = recoveryPos,
		recoveryAnchorId = spec.recoveryAnchorId,
		lastDist = math.huge,
		lastProgressAt = now,
		pausedFromPhase = nil,
		pausedRemainingDwell = 0,
		resumeMode = first.mode,
		activeMode = first.mode,
		turnPendingUntil = 0,
		targetPos = first.pos,
		targetLookAt = first.lookAt,
	}
end

function NpcRoutinePlanner.resetRoutine(state: RoutineState, now: number): RoutineState
	local first = state.waypoints[1]
	state.waypointIdx = 1
	state.phase = "Dwell"
	state.retryCount = 0
	state.lastDist = math.huge
	state.lastProgressAt = now
	state.moveDeadline = 0
	state.turnPendingUntil = 0
	state.pausedFromPhase = nil
	state.pausedRemainingDwell = 0
	if first then
		state.nextMoveAt = now + first.dwellSeconds
		state.resumeMode = first.mode
		state.activeMode = first.mode
		state.targetPos = first.pos
		state.targetLookAt = first.lookAt
	else
		state.nextMoveAt = now + NpcRoutinePlanner.MIN_DWELL_SECONDS
		state.resumeMode = "Idle"
		state.activeMode = "Idle"
		state.targetPos = nil
		state.targetLookAt = nil
	end
	return state
end

function NpcRoutinePlanner.setCranePause(state: RoutineState, paused: boolean, now: number, cranePos: any?): boolean
	if paused then
		if state.phase == "PauseCrane" then
			if cranePos ~= nil then
				local cx, cy, cz = readXYZ(cranePos)
				state.targetLookAt = makeVec3(cx, cy, cz)
			end
			return false
		end
		state.pausedFromPhase = state.phase :: "Dwell" | "Move" | "Recover"
		state.pausedRemainingDwell = if state.phase == "Dwell" then math.max(0, state.nextMoveAt - now) else 0
		state.resumeMode = state.activeMode
		state.phase = "PauseCrane"
		state.activeMode = "PauseCrane"
		if cranePos ~= nil then
			local cx, cy, cz = readXYZ(cranePos)
			state.targetLookAt = makeVec3(cx, cy, cz)
		end
		return true
	end

	if state.phase ~= "PauseCrane" then
		return false
	end

	local restorePhase: "Dwell" | "Move" | "Recover" = state.pausedFromPhase or "Dwell"
	state.pausedFromPhase = nil
	state.phase = restorePhase
	state.activeMode = state.resumeMode
	local curWp = state.waypoints[state.waypointIdx]
	if restorePhase == "Dwell" then
		state.nextMoveAt = now + state.pausedRemainingDwell
		state.targetPos = if curWp then curWp.pos else nil
		state.targetLookAt = if curWp then curWp.lookAt else nil
	else
		state.lastDist = math.huge
		state.lastProgressAt = now
		state.moveDeadline = now + NpcRoutinePlanner.STALL_TIMEOUT_SECONDS
		state.targetPos = if restorePhase == "Recover" and state.recoveryPos
			then state.recoveryPos
			else (if curWp then curWp.pos else nil)
		state.targetLookAt = state.targetPos
	end
	return true
end

-- Pure state-machine step. Caller supplies current clock time and flat distance to active targetPos.
function NpcRoutinePlanner.advanceRoutine(state: RoutineState, now: number, distToGoal: number): AdvanceResult
	local count = #state.waypoints
	if count == 0 then
		return {
			action = "Hold",
			targetPos = nil,
			targetLookAt = nil,
			mode = "Idle",
			waypointIdx = 1,
			shouldTurnFirst = false,
		}
	end

	if state.waypointIdx < 1 or state.waypointIdx > count then
		state.waypointIdx = 1
	end
	local curWp = state.waypoints[state.waypointIdx]

	if state.phase == "PauseCrane" then
		return {
			action = "Hold",
			targetPos = state.targetPos or curWp.pos,
			targetLookAt = state.targetLookAt or curWp.lookAt,
			mode = "PauseCrane",
			waypointIdx = state.waypointIdx,
			shouldTurnFirst = false,
		}
	end

	if state.phase == "Dwell" then
		if now >= state.nextMoveAt and count > 1 then
			state.waypointIdx = (state.waypointIdx % count) + 1
			local nextWp = state.waypoints[state.waypointIdx]
			state.phase = "Move"
			state.retryCount = 0
			state.lastDist = math.huge
			state.lastProgressAt = now
			state.moveDeadline = now + NpcRoutinePlanner.STALL_TIMEOUT_SECONDS
			state.turnPendingUntil = now + NpcRoutinePlanner.TURN_LEAD_SECONDS
			state.activeMode = "Idle"
			state.resumeMode = nextWp.mode
			state.targetPos = nextWp.pos
			state.targetLookAt = nextWp.pos
			return {
				action = "Turn",
				targetPos = nextWp.pos,
				targetLookAt = nextWp.pos,
				mode = "Idle",
				waypointIdx = state.waypointIdx,
				shouldTurnFirst = true,
			}
		end
		return {
			action = "Hold",
			targetPos = curWp.pos,
			targetLookAt = curWp.lookAt,
			mode = state.activeMode,
			waypointIdx = state.waypointIdx,
			shouldTurnFirst = false,
		}
	end

	local function skipToNextWaypoint(): AdvanceResult
		state.waypointIdx = (state.waypointIdx % count) + 1
		local nextWp = state.waypoints[state.waypointIdx]
		state.phase = "Dwell"
		state.retryCount = 0
		state.lastDist = math.huge
		state.lastProgressAt = now
		state.moveDeadline = 0
		state.turnPendingUntil = 0
		state.activeMode = nextWp.mode
		state.resumeMode = nextWp.mode
		state.nextMoveAt = now + nextWp.dwellSeconds
		state.targetPos = nextWp.pos
		state.targetLookAt = nextWp.lookAt
		return {
			action = "Skip",
			targetPos = nextWp.pos,
			targetLookAt = nextWp.lookAt,
			mode = nextWp.mode,
			waypointIdx = state.waypointIdx,
			shouldTurnFirst = false,
		}
	end

	if state.phase == "Move" then
		if distToGoal <= NpcRoutinePlanner.ARRIVAL_RADIUS then
			state.phase = "Dwell"
			state.retryCount = 0
			state.moveDeadline = 0
			state.turnPendingUntil = 0
			state.activeMode = curWp.mode
			state.resumeMode = curWp.mode
			state.nextMoveAt = now + curWp.dwellSeconds
			state.targetPos = curWp.pos
			state.targetLookAt = curWp.lookAt
			return {
				action = "Arrive",
				targetPos = curWp.pos,
				targetLookAt = curWp.lookAt,
				mode = curWp.mode,
				waypointIdx = state.waypointIdx,
				shouldTurnFirst = false,
			}
		end

		if now < state.turnPendingUntil then
			return {
				action = "Turn",
				targetPos = curWp.pos,
				targetLookAt = curWp.pos,
				mode = "Idle",
				waypointIdx = state.waypointIdx,
				shouldTurnFirst = true,
			}
		end

		if distToGoal < state.lastDist - NpcRoutinePlanner.STALL_PROGRESS_EPSILON then
			state.lastDist = distToGoal
			state.lastProgressAt = now
		end

		local stalled = now >= state.moveDeadline
			or (now - state.lastProgressAt) >= NpcRoutinePlanner.STALL_IDLE_SECONDS
		if stalled then
			if state.retryCount == 0 and state.recoveryPos ~= nil then
				state.retryCount = 1
				state.phase = "Recover"
				state.lastDist = math.huge
				state.lastProgressAt = now
				state.moveDeadline = now + NpcRoutinePlanner.RECOVERY_TIMEOUT_SECONDS
				state.turnPendingUntil = now + NpcRoutinePlanner.TURN_LEAD_SECONDS
				state.activeMode = "Idle"
				state.targetPos = state.recoveryPos
				state.targetLookAt = state.recoveryPos
				return {
					action = "Recover",
					targetPos = state.recoveryPos,
					targetLookAt = state.recoveryPos,
					mode = "Idle",
					waypointIdx = state.waypointIdx,
					shouldTurnFirst = true,
				}
			end
			return skipToNextWaypoint()
		end

		state.targetPos = curWp.pos
		state.targetLookAt = curWp.pos
		return {
			action = "Move",
			targetPos = curWp.pos,
			targetLookAt = curWp.pos,
			mode = "Idle",
			waypointIdx = state.waypointIdx,
			shouldTurnFirst = false,
		}
	end

	-- state.phase == "Recover"
	if distToGoal <= NpcRoutinePlanner.ARRIVAL_RADIUS + 0.6 then
		state.phase = "Move"
		state.lastDist = math.huge
		state.lastProgressAt = now
		state.moveDeadline = now + NpcRoutinePlanner.STALL_TIMEOUT_SECONDS
		state.turnPendingUntil = now + NpcRoutinePlanner.TURN_LEAD_SECONDS
		state.targetPos = curWp.pos
		state.targetLookAt = curWp.pos
		return {
			action = "Move",
			targetPos = curWp.pos,
			targetLookAt = curWp.pos,
			mode = "Idle",
			waypointIdx = state.waypointIdx,
			shouldTurnFirst = true,
		}
	end

	if now < state.turnPendingUntil then
		local rec = state.recoveryPos or curWp.pos
		return {
			action = "Turn",
			targetPos = rec,
			targetLookAt = rec,
			mode = "Idle",
			waypointIdx = state.waypointIdx,
			shouldTurnFirst = true,
		}
	end

	if distToGoal < state.lastDist - NpcRoutinePlanner.STALL_PROGRESS_EPSILON then
		state.lastDist = distToGoal
		state.lastProgressAt = now
	end

	local recoverStalled = now >= state.moveDeadline
		or (now - state.lastProgressAt) >= NpcRoutinePlanner.STALL_IDLE_SECONDS
	if recoverStalled then
		return skipToNextWaypoint()
	end

	local recTarget = state.recoveryPos or curWp.pos
	state.targetPos = recTarget
	state.targetLookAt = recTarget
	return {
		action = "Recover",
		targetPos = recTarget,
		targetLookAt = recTarget,
		mode = "Idle",
		waypointIdx = state.waypointIdx,
		shouldTurnFirst = false,
	}
end

return NpcRoutinePlanner
