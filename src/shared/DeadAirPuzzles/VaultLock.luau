--!strict
-- VaultLock: 3 calibration notches with oscillating needle, hook events, and silent-play arc readout.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local VaultLock = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type Notch = {
	center: number,
	width: number,
	targetMin: number,
	targetMax: number,
	speed: number,
	locked: boolean,
}

export type ArcReadout = {
	visualPosition: number,
	targetMin: number,
	targetMax: number,
	notchIndex: number,
	notchCount: number,
	tension: number,
}

export type State = {
	kind: "VaultLock",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	notches: { Notch },
	notchIndex: number,
	phase: number,
	visualPosition: number,
	lastTickBucket: number,
	tension: number,
	slips: number,
	resetAllOnMiss: boolean,
	targetMin: number,
	targetMax: number,
	completionToken: string?,
}

local DEFAULT_NOTCH_SPECS = {
	{ width = 0.22, speed = 0.58 },
	{ width = 0.16, speed = 0.80 },
	{ width = 0.11, speed = 1.05 },
}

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

local function computeToken(seed: number, notchCount: number, slips: number): string
	local h = 0x811C9DC5
	local values = { 0x5641554C, normalizeSeed(seed), notchCount, slips }
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("VL-%08X", h)
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function phaseToPos(phase: number): number
	return 1 - math.abs((phase % 2) - 1)
end

local function syncActiveNotchReadout(state: State)
	local idx = math.min(state.notchIndex, #state.notches)
	local notch = state.notches[idx]
	if notch then
		state.targetMin = notch.targetMin
		state.targetMax = notch.targetMax
	end
end

function VaultLock.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local rngState = s
	local notches: { Notch } = {}
	for _, spec in ipairs(DEFAULT_NOTCH_SPECS) do
		local r: number
		rngState, r = nextRng(rngState)
		local halfW = spec.width * 0.5
		local minCenter = math.max(0.18, halfW + 0.04)
		local maxCenter = math.min(0.82, 1 - halfW - 0.04)
		local center = minCenter + (maxCenter - minCenter) * r
		table.insert(notches, {
			center = center,
			width = spec.width,
			targetMin = center - halfW,
			targetMax = center + halfW,
			speed = spec.speed,
			locked = false,
		})
	end

	local startR: number
	rngState, startR = nextRng(rngState)
	local startPhase = startR * 2
	local visualPos = phaseToPos(startPhase)
	local resetAllOnMiss = if opts and opts.resetAllOnMiss == true then true else false

	local state: State = {
		kind = "VaultLock",
		seed = s,
		rngState = rngState,
		status = "Active",
		notches = notches,
		notchIndex = 1,
		phase = startPhase,
		visualPosition = visualPos,
		lastTickBucket = math.floor(visualPos * 10),
		tension = 0,
		slips = 0,
		resetAllOnMiss = resetAllOnMiss,
		targetMin = notches[1].targetMin,
		targetMax = notches[1].targetMax,
		completionToken = nil,
	}
	return state
end

function VaultLock.reset(state: State): State
	return VaultLock.create(state.seed, { resetAllOnMiss = state.resetAllOnMiss })
end

function VaultLock.getReadout(state: State): ArcReadout
	return {
		visualPosition = state.visualPosition,
		targetMin = state.targetMin,
		targetMax = state.targetMax,
		notchIndex = state.notchIndex,
		notchCount = #state.notches,
		tension = state.tension,
	}
end

function VaultLock.getPerfectLockTime(state: State): number?
	if state.status ~= "Active" then
		return nil
	end
	local notch = state.notches[state.notchIndex]
	if not notch or notch.speed <= 0 then
		return nil
	end
	local p = state.phase % 2
	local pUp = notch.center
	local pDown = 2 - notch.center
	local bestDelta = math.huge
	for _, candidate in ipairs({ pUp, pDown, pUp + 2, pDown + 2 }) do
		local delta = candidate - p
		if delta >= 0 and delta < bestDelta then
			bestDelta = delta
		end
	end
	return bestDelta / notch.speed
end

function VaultLock.step(state: State, dt: number): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if not isFiniteNumber(dt) or dt <= 0 then
		return { status = state.status, changed = false, events = {}, reason = "invalid_dt" }
	end
	local notch = state.notches[state.notchIndex]
	if not notch then
		return { status = state.status, changed = false, events = {} }
	end

	local prevInZone = state.visualPosition >= notch.targetMin and state.visualPosition <= notch.targetMax
	local safeDt = math.min(dt, 10.0)
	state.phase = (state.phase + notch.speed * safeDt) % 2
	state.visualPosition = phaseToPos(state.phase)

	local events: { string } = {}
	local bucket = math.floor(state.visualPosition * 10)
	if bucket ~= state.lastTickBucket then
		state.lastTickBucket = bucket
		table.insert(events, "Tick")
	end

	local inZone = state.visualPosition >= notch.targetMin and state.visualPosition <= notch.targetMax
	if inZone and not prevInZone then
		state.tension = math.min(1, state.tension + 0.15)
		table.insert(events, "TensionUp")
	end

	return { status = "Active", changed = true, events = events }
end

function VaultLock.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	local isLock = input == "lock"
		or input == true
		or (type(input) == "table" and (input.action == "lock" or input.key == 1))
	if not isLock then
		return { status = state.status, changed = false, events = {}, reason = "invalid_input" }
	end

	local notch = state.notches[state.notchIndex]
	if not notch then
		return { status = state.status, changed = false, events = {} }
	end

	if state.visualPosition >= notch.targetMin and state.visualPosition <= notch.targetMax then
		notch.locked = true
		state.notchIndex += 1
		state.tension = math.max(0, state.tension - 0.1)
		local events = { "NotchLocked" }

		if state.notchIndex > #state.notches then
			state.status = "Solved"
			state.tension = 0
			state.completionToken = computeToken(state.seed, #state.notches, state.slips)
			table.insert(events, "VaultOpen")
			return { status = "Solved", changed = true, events = events }
		end

		syncActiveNotchReadout(state)
		state.phase = 0
		state.visualPosition = 0
		state.lastTickBucket = 0
		return { status = "Active", changed = true, events = events }
	end

	-- Fair single-notch recovery by default (unless resetAllOnMiss is configured true).
	state.slips += 1
	state.tension = math.min(1, state.tension + 0.35)
	if state.resetAllOnMiss then
		for _, n in ipairs(state.notches) do
			n.locked = false
		end
		state.notchIndex = 1
		syncActiveNotchReadout(state)
	end
	state.phase = 0
	state.visualPosition = 0
	state.lastTickBucket = 0
	return { status = "Active", changed = true, events = { "Slip", "TensionUp" }, reason = "missed_notch" }
end

function VaultLock.isSolved(state: State): boolean
	return state.status == "Solved"
end

function VaultLock.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.notchIndex <= #state.notches then
		return false
	end
	for _, n in ipairs(state.notches) do
		if not n.locked then
			return false
		end
	end
	local expected = computeToken(state.seed, #state.notches, state.slips)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return VaultLock
