--!strict
-- SignalStack: Minigame A — Horizontal layer oscillation & exact overlap trimming.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local SignalStack = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type State = {
	kind: "SignalStack",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	baseLeft: number,
	baseWidth: number,
	layerPos: number,
	layerWidth: number,
	phase: number,
	baseSpeed: number,
	speedStep: number,
	speed: number,
	snapTolerance: number,
	targetLayers: number,
	layersLocked: number,
	perfectCount: number,
	score: number,
	completionToken: string?,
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

local function computeToken(seed: number, layersLocked: number, targetLayers: number, score: number): string
	local h = 0x811C9DC5
	local values = { 0x5349474E, normalizeSeed(seed), layersLocked, targetLayers, score }
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("SS-%08X", h)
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

local function computeLayerPos(phase: number, layerWidth: number): number
	local travelSpan = math.max(0, 1 - layerWidth)
	local triangle = 1 - math.abs((phase % 2) - 1)
	return triangle * travelSpan
end

function SignalStack.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local rngState, r = nextRng(s)
	local targetLayers = if opts and isFiniteNumber(opts.targetLayers)
		then math.max(1, math.floor(opts.targetLayers))
		else 5
	local initialWidth = if opts and isFiniteNumber(opts.initialWidth)
		then clamp(opts.initialWidth, 0.12, 0.75)
		else 0.40
	local baseSpeed = if opts and isFiniteNumber(opts.baseSpeed) then clamp(opts.baseSpeed, 0.2, 4.0) else 0.72
	local speedStep = if opts and isFiniteNumber(opts.speedStep) then clamp(opts.speedStep, 0, 1.5) else 0.16
	local snapTolerance = if opts and isFiniteNumber(opts.snapTolerance)
		then clamp(opts.snapTolerance, 0.005, 0.1)
		else 0.025

	local baseLeft = (1 - initialWidth) * 0.5
	local initialPhase = r * 2

	return {
		kind = "SignalStack",
		seed = s,
		rngState = rngState,
		status = "Active",
		baseLeft = baseLeft,
		baseWidth = initialWidth,
		layerPos = computeLayerPos(initialPhase, initialWidth),
		layerWidth = initialWidth,
		phase = initialPhase,
		baseSpeed = baseSpeed,
		speedStep = speedStep,
		speed = baseSpeed,
		snapTolerance = snapTolerance,
		targetLayers = targetLayers,
		layersLocked = 0,
		perfectCount = 0,
		score = 0,
		completionToken = nil,
	}
end

function SignalStack.reset(state: State): State
	return SignalStack.create(state.seed, {
		targetLayers = state.targetLayers,
		baseSpeed = state.baseSpeed,
		speedStep = state.speedStep,
		snapTolerance = state.snapTolerance,
	})
end

function SignalStack.step(state: State, dt: number): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if not isFiniteNumber(dt) or dt <= 0 then
		return { status = state.status, changed = false, events = {}, reason = "invalid_dt" }
	end
	local safeDt = math.min(dt, 10.0)
	state.phase = (state.phase + state.speed * safeDt) % 2
	state.layerPos = computeLayerPos(state.phase, state.layerWidth)
	return { status = "Active", changed = true, events = {} }
end

function SignalStack.getPerfectLockTime(state: State): number?
	if state.status ~= "Active" or state.speed <= 0 then
		return nil
	end
	local travelSpan = math.max(0, 1 - state.layerWidth)
	if travelSpan <= 1e-6 then
		return 0
	end
	local tTarget = clamp(state.baseLeft / travelSpan, 0, 1)
	local p = state.phase % 2
	local pUp = tTarget
	local pDown = 2 - tTarget
	local bestDelta = math.huge
	for _, candidate in ipairs({ pUp, pDown, pUp + 2, pDown + 2 }) do
		local delta = candidate - p
		if delta >= 0 and delta < bestDelta then
			bestDelta = delta
		end
	end
	return bestDelta / state.speed
end

function SignalStack.verifySolvable(state: State): boolean
	if state.baseWidth <= 0 or state.layerWidth <= 0 then
		return false
	end
	if state.baseLeft < 0 or state.baseLeft + state.baseWidth > 1 + 1e-6 then
		return false
	end
	return SignalStack.getPerfectLockTime(state) ~= nil
end

function SignalStack.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	local isLock = input == "lock"
		or input == true
		or (type(input) == "table" and (input.action == "lock" or input.key == 1))
	if not isLock then
		return { status = state.status, changed = false, events = {}, reason = "invalid_input" }
	end

	local baseRight = state.baseLeft + state.baseWidth
	local layerRight = state.layerPos + state.layerWidth
	local baseCenter = state.baseLeft + state.baseWidth * 0.5
	local layerCenter = state.layerPos + state.layerWidth * 0.5
	local centerError = math.abs(layerCenter - baseCenter)

	local overlapLeft = math.max(state.baseLeft, state.layerPos)
	local overlapRight = math.min(baseRight, layerRight)
	local overlap = overlapRight - overlapLeft

	local events: { string } = {}

	if overlap <= 0 then
		state.status = "Failed"
		table.insert(events, "Missed")
		return { status = "Failed", changed = true, events = events, reason = "no_overlap" }
	end

	if centerError <= state.snapTolerance then
		state.perfectCount += 1
		state.score += 2
		table.insert(events, "PerfectSnap")
	else
		state.baseLeft = overlapLeft
		state.baseWidth = overlap
		state.layerWidth = overlap
		state.score += 1
		table.insert(events, "LayerLocked")
	end

	state.layersLocked += 1
	state.speed = state.baseSpeed + state.speedStep * state.layersLocked
	state.layerPos = computeLayerPos(state.phase, state.layerWidth)

	if state.layersLocked >= state.targetLayers then
		state.status = "Solved"
		state.completionToken = computeToken(state.seed, state.layersLocked, state.targetLayers, state.score)
		table.insert(events, "Solved")
		return { status = "Solved", changed = true, events = events }
	end

	return { status = "Active", changed = true, events = events }
end

function SignalStack.isSolved(state: State): boolean
	return state.status == "Solved"
end

function SignalStack.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" then
		return false
	end
	if state.layersLocked < state.targetLayers or state.baseWidth <= 0 then
		return false
	end
	local expected = computeToken(state.seed, state.layersLocked, state.targetLayers, state.score)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return SignalStack
