--!strict
-- OperatorSync: 4 sector-state inputs + 2-button synchronization with strict timestamp validation.
-- Outputs Field condition mutations (unlockedSectors, fieldPowerBoost) on each synced lock.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local OperatorSync = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type FieldConditions = {
	unlockedSectors: { boolean },
	fieldPowerBoost: number,
}

export type State = {
	kind: "OperatorSync",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	sectorCount: number,
	targetSectors: { boolean },
	currentSectors: { boolean },
	unlockedSectors: { boolean },
	syncsCompleted: number,
	syncTolerance: number,
	button1Time: number?,
	button2Time: number?,
	lastAcceptedTime: number,
	maxFutureSkew: number,
	maxStaleAge: number,
	rejectedTimestamps: number,
	fieldConditions: FieldConditions,
	completionToken: string?,
}

local DEFAULT_SYNC_TOLERANCE = 0.35
local MIN_TOLERANCE = 0.15
local MAX_TOLERANCE = 0.75

local function normalizeSeed(seed: number): number
	if type(seed) ~= "number" or seed ~= seed or math.abs(seed) == math.huge then
		return 0x6D2B79F5
	end
	local s = bit32.band(math.floor(math.abs(seed)), 0xFFFFFFFF)
	return if s == 0 then 0x6D2B79F5 else s
end

local function nextRng(rngState: number): (number, number)
	local x = normalizeSeed(rngState)
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	x = bit32.band(x, 0xFFFFFFFF)
	return x, x / 4294967296
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function clamp(x: number, minVal: number, maxVal: number): number
	if x < minVal then
		return minVal
	elseif x > maxVal then
		return maxVal
	end
	return x
end

local function computeToken(seed: number, syncsCompleted: number, fieldPowerBoost: number): string
	local h = 0x811C9DC5
	local boostInt = math.floor(fieldPowerBoost * 1000 + 0.5)
	local values = { 0x4F505359, normalizeSeed(seed), syncsCompleted, boostInt }
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("OS-%08X", h)
end

function OperatorSync.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local rngState = s
	local sectorCount = 4
	local targetSectors: { boolean } = {}
	local currentSectors: { boolean } = {}
	local unlockedSectors: { boolean } = {}

	local trueCount = 0
	for i = 1, sectorCount do
		local r: number
		rngState, r = nextRng(rngState)
		local target = r >= 0.5
		if target then
			trueCount += 1
		end
		targetSectors[i] = target
		currentSectors[i] = not target
		unlockedSectors[i] = false
	end
	if trueCount == 0 then
		targetSectors[1] = true
		currentSectors[1] = false
	elseif trueCount == sectorCount then
		targetSectors[sectorCount] = false
		currentSectors[sectorCount] = true
	end

	local rawTol = if opts and isFiniteNumber(opts.syncTolerance) then opts.syncTolerance else DEFAULT_SYNC_TOLERANCE
	local syncTolerance = clamp(rawTol, MIN_TOLERANCE, MAX_TOLERANCE)

	return {
		kind = "OperatorSync",
		seed = s,
		rngState = rngState,
		status = "Active",
		sectorCount = sectorCount,
		targetSectors = targetSectors,
		currentSectors = currentSectors,
		unlockedSectors = unlockedSectors,
		syncsCompleted = 0,
		syncTolerance = syncTolerance,
		button1Time = nil,
		button2Time = nil,
		lastAcceptedTime = 0,
		maxFutureSkew = 0.5,
		maxStaleAge = 2.0,
		rejectedTimestamps = 0,
		fieldConditions = {
			unlockedSectors = { false, false, false, false },
			fieldPowerBoost = 0,
		},
		completionToken = nil,
	}
end

function OperatorSync.reset(state: State): State
	return OperatorSync.create(state.seed, { syncTolerance = state.syncTolerance })
end

function OperatorSync.getFieldConditions(state: State): FieldConditions
	local copy: { boolean } = {}
	for i = 1, state.sectorCount do
		copy[i] = state.fieldConditions.unlockedSectors[i] == true
	end
	return {
		unlockedSectors = copy,
		fieldPowerBoost = state.fieldConditions.fieldPowerBoost,
	}
end

function OperatorSync.step(state: State, _dt: number): StepResult
	return { status = state.status, changed = false, events = {} }
end

local function validateTimestamp(state: State, claimed: any, serverNow: number?): number?
	if not isFiniteNumber(claimed) or claimed < 0 then
		return nil
	end
	if serverNow ~= nil then
		if not isFiniteNumber(serverNow) or serverNow < 0 then
			return nil
		end
		if claimed > serverNow + state.maxFutureSkew then
			return nil
		end
		if claimed < serverNow - state.maxStaleAge then
			return nil
		end
	elseif state.lastAcceptedTime > 0 and claimed < state.lastAcceptedTime - state.maxStaleAge then
		return nil
	end
	return claimed
end

local function findNextReadySector(state: State): number?
	for i = 1, state.sectorCount do
		if not state.unlockedSectors[i] and state.currentSectors[i] == state.targetSectors[i] then
			return i
		end
	end
	return nil
end

function OperatorSync.applyInput(state: State, input: any, nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if type(input) ~= "table" then
		return { status = "Active", changed = false, events = {}, reason = "invalid_input" }
	end

	if input.action == "sector" then
		local sector = input.sector
		if not isFiniteNumber(sector) or math.floor(sector) ~= sector or sector < 1 or sector > state.sectorCount then
			return { status = "Active", changed = false, events = {}, reason = "invalid_sector" }
		end
		if state.unlockedSectors[sector] then
			return { status = "Active", changed = false, events = {}, reason = "sector_locked" }
		end
		if type(input.value) == "boolean" then
			state.currentSectors[sector] = input.value
		else
			state.currentSectors[sector] = not state.currentSectors[sector]
		end
		return { status = "Active", changed = true, events = { "SectorUpdated:" .. tostring(sector) } }
	end

	if input.action == "sync" then
		local button = input.button
		if button ~= 1 and button ~= 2 then
			return { status = "Active", changed = false, events = {}, reason = "invalid_button" }
		end
		local rawTs = if input.timestamp ~= nil then input.timestamp else nowSec
		local ts = validateTimestamp(state, rawTs, nowSec)
		if ts == nil then
			state.rejectedTimestamps += 1
			return { status = "Active", changed = false, events = { "RejectedTimestamp" }, reason = "bad_timestamp" }
		end

		if button == 1 then
			if state.button1Time ~= nil and ts <= state.button1Time then
				state.rejectedTimestamps += 1
				return {
					status = "Active",
					changed = false,
					events = { "RejectedTimestamp" },
					reason = "replayed_timestamp",
				}
			end
			state.button1Time = ts
		else
			if state.button2Time ~= nil and ts <= state.button2Time then
				state.rejectedTimestamps += 1
				return {
					status = "Active",
					changed = false,
					events = { "RejectedTimestamp" },
					reason = "replayed_timestamp",
				}
			end
			state.button2Time = ts
		end
		state.lastAcceptedTime = math.max(state.lastAcceptedTime, ts)

		local t1 = state.button1Time
		local t2 = state.button2Time
		if t1 == nil or t2 == nil then
			return { status = "Active", changed = true, events = { "SyncArmed:" .. tostring(button) } }
		end

		local delta = math.abs(t1 - t2)
		state.button1Time = nil
		state.button2Time = nil

		if delta > state.syncTolerance then
			return { status = "Active", changed = true, events = { "SyncDesync" }, reason = "tolerance_exceeded" }
		end

		local readySector = findNextReadySector(state)
		if readySector == nil then
			return { status = "Active", changed = true, events = { "NoReadySector" }, reason = "sector_mismatch" }
		end

		state.unlockedSectors[readySector] = true
		state.syncsCompleted += 1
		state.fieldConditions.unlockedSectors[readySector] = true
		state.fieldConditions.fieldPowerBoost = math.min(1.0, state.syncsCompleted / state.sectorCount)

		local events = { "SyncedLock:" .. tostring(readySector), "FieldBoostUpdated" }
		if state.syncsCompleted >= state.sectorCount then
			state.status = "Solved"
			state.completionToken =
				computeToken(state.seed, state.syncsCompleted, state.fieldConditions.fieldPowerBoost)
			table.insert(events, "Solved")
			return { status = "Solved", changed = true, events = events }
		end
		return { status = "Active", changed = true, events = events }
	end

	return { status = "Active", changed = false, events = {}, reason = "invalid_input" }
end

function OperatorSync.isSolved(state: State): boolean
	return state.status == "Solved"
end

function OperatorSync.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.syncsCompleted < state.sectorCount then
		return false
	end
	for i = 1, state.sectorCount do
		if not state.unlockedSectors[i] then
			return false
		end
	end
	local expected = computeToken(state.seed, state.syncsCompleted, state.fieldConditions.fieldPowerBoost)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return OperatorSync
