--!strict
-- MemoryRelease: Short seeded sequence (1..4) with 5.0s response window and unlimited deterministic retries.
-- Input-agnostic across keyboard, touch, and gamepad. Pure Luau, zero Roblox Instance dependencies.

local MemoryRelease = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type State = {
	kind: "MemoryRelease",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	phase: "Preview" | "Input" | "Solved",
	sequenceLength: number,
	sequence: { number },
	inputIndex: number,
	previewDuration: number,
	previewRemaining: number,
	responseWindow: number,
	remainingWindow: number,
	attempt: number,
	completionToken: string?,
}

local DEFAULT_LENGTH = 4
local DEFAULT_PREVIEW_DURATION = 1.5
local DEFAULT_RESPONSE_WINDOW = 5.0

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

local function generateSequence(rngState: number, length: number): (number, { number })
	local seq: { number } = {}
	local s = rngState
	for _ = 1, length do
		local r: number
		s, r = nextRng(s)
		table.insert(seq, 1 + math.floor(r * 4) % 4)
	end
	return s, seq
end

local function computeToken(seed: number, attempt: number, sequence: { number }): string
	local h = 0x811C9DC5
	local values = { 0x4D454D52, normalizeSeed(seed), attempt, #sequence }
	for _, code in ipairs(sequence) do
		table.insert(values, code)
	end
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("MR-%08X", h)
end

local function rollFreshAttempt(state: State)
	state.attempt += 1
	state.rngState, state.sequence = generateSequence(state.rngState, state.sequenceLength)
	state.phase = "Preview"
	state.inputIndex = 1
	state.previewRemaining = state.previewDuration
	state.remainingWindow = state.responseWindow
	state.status = "Active"
end

function MemoryRelease.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local sequenceLength = if opts and isFiniteNumber(opts.sequenceLength)
		then math.clamp(math.floor(opts.sequenceLength), 3, 8)
		else DEFAULT_LENGTH
	local previewDuration = if opts and isFiniteNumber(opts.previewDuration)
		then math.clamp(opts.previewDuration, 0.25, 5.0)
		else DEFAULT_PREVIEW_DURATION
	local responseWindow = if opts and isFiniteNumber(opts.responseWindow)
		then math.clamp(opts.responseWindow, 1.0, 15.0)
		else DEFAULT_RESPONSE_WINDOW

	local rngState, seq = generateSequence(s, sequenceLength)
	return {
		kind = "MemoryRelease",
		seed = s,
		rngState = rngState,
		status = "Active",
		phase = "Preview",
		sequenceLength = sequenceLength,
		sequence = seq,
		inputIndex = 1,
		previewDuration = previewDuration,
		previewRemaining = previewDuration,
		responseWindow = responseWindow,
		remainingWindow = responseWindow,
		attempt = 1,
		completionToken = nil,
	}
end

function MemoryRelease.reset(state: State): State
	return MemoryRelease.create(state.seed, {
		sequenceLength = state.sequenceLength,
		previewDuration = state.previewDuration,
		responseWindow = state.responseWindow,
	})
end

function MemoryRelease.step(state: State, dt: number): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {} }
	end
	if not isFiniteNumber(dt) or dt <= 0 then
		return { status = "Active", changed = false, events = {}, reason = "invalid_dt" }
	end

	local remainingDt = math.min(dt, 10.0)
	local events: { string } = {}

	if state.phase == "Preview" then
		if remainingDt >= state.previewRemaining then
			remainingDt -= state.previewRemaining
			state.previewRemaining = 0
			state.phase = "Input"
			state.remainingWindow = state.responseWindow
			table.insert(events, "WindowOpen")
		else
			state.previewRemaining -= remainingDt
			return { status = "Active", changed = true, events = events }
		end
	end

	if state.phase == "Input" and remainingDt > 0 then
		state.remainingWindow -= remainingDt
		if state.remainingWindow <= 0 then
			rollFreshAttempt(state)
			table.insert(events, "WindowExpired")
			table.insert(events, "NewSequence")
			return { status = "Active", changed = true, events = events, reason = "window_expired" }
		end
		return { status = "Active", changed = true, events = events }
	end

	return { status = "Active", changed = #events > 0, events = events }
end

local function parseCodeInput(input: any): number?
	if type(input) == "number" and input == input and math.floor(input) == input then
		if input >= 1 and input <= 4 then
			return input
		end
	elseif type(input) == "string" then
		local n = tonumber(input)
		if n and math.floor(n) == n and n >= 1 and n <= 4 then
			return n
		end
	elseif type(input) == "table" then
		if input.code ~= nil then
			return parseCodeInput(input.code)
		elseif input.key ~= nil then
			return parseCodeInput(input.key)
		elseif input.value ~= nil then
			return parseCodeInput(input.value)
		end
	end
	return nil
end

function MemoryRelease.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if state.phase ~= "Input" then
		return { status = "Active", changed = false, events = { "PreviewActive" }, reason = "preview_active" }
	end

	local code = parseCodeInput(input)
	if code == nil then
		return { status = "Active", changed = false, events = {}, reason = "invalid_input" }
	end

	local expected = state.sequence[state.inputIndex]
	if expected == code then
		local events = { "CodeMatched" }
		state.inputIndex += 1
		if state.inputIndex > #state.sequence then
			state.status = "Solved"
			state.phase = "Solved"
			state.completionToken = computeToken(state.seed, state.attempt, state.sequence)
			table.insert(events, "Solved")
			return { status = "Solved", changed = true, events = events }
		end
		return { status = "Active", changed = true, events = events }
	end

	-- Unlimited deterministic retry with a fresh sequence — never permanently fails or soft-locks.
	rollFreshAttempt(state)
	return { status = "Active", changed = true, events = { "WrongInput", "NewSequence" }, reason = "wrong_code" }
end

function MemoryRelease.isSolved(state: State): boolean
	return state.status == "Solved"
end

function MemoryRelease.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.phase ~= "Solved" or state.inputIndex <= #state.sequence then
		return false
	end
	local expected = computeToken(state.seed, state.attempt, state.sequence)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return MemoryRelease
