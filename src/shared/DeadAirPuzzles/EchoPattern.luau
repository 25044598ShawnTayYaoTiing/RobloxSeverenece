--!strict
-- EchoPattern: Minigame D — Seeded escalating memory patterns (3 -> 4 -> 5) with dual glyph + tone Hz metadata.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local EchoPattern = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"
export type Glyph = "CIRCLE" | "SQUARE" | "TRIANGLE" | "DIAMOND"

export type SymbolSpec = {
	id: number,
	glyph: Glyph,
	freqHz: number,
	label: string,
}

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type State = {
	kind: "EchoPattern",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	phase: "Preview" | "Input" | "Solved",
	roundLengths: { number },
	rounds: { { SymbolSpec } },
	roundIndex: number,
	previewIndex: number,
	previewTimer: number,
	symbolDuration: number,
	inputIndex: number,
	mistakes: number,
	completionToken: string?,
}

local SYMBOLS: { SymbolSpec } = {
	{ id = 1, glyph = "CIRCLE", freqHz = 330, label = "E4" },
	{ id = 2, glyph = "SQUARE", freqHz = 440, label = "A4" },
	{ id = 3, glyph = "TRIANGLE", freqHz = 554, label = "C#5" },
	{ id = 4, glyph = "DIAMOND", freqHz = 659, label = "E5" },
}

local GLYPH_TO_ID: { [string]: number } = {
	CIRCLE = 1,
	SQUARE = 2,
	TRIANGLE = 3,
	DIAMOND = 4,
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

local function computeToken(seed: number, roundCount: number, totalSymbols: number): string
	local h = 0x811C9DC5
	local values = { 0x4543484F, normalizeSeed(seed), roundCount, totalSymbols }
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("EP-%08X", h)
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function cloneSymbol(spec: SymbolSpec): SymbolSpec
	return { id = spec.id, glyph = spec.glyph, freqHz = spec.freqHz, label = spec.label }
end

local function totalPatternSymbols(rounds: { { SymbolSpec } }): number
	local total = 0
	for _, seq in ipairs(rounds) do
		total += #seq
	end
	return total
end

function EchoPattern.getSymbols(): { SymbolSpec }
	local list: { SymbolSpec } = {}
	for _, s in ipairs(SYMBOLS) do
		table.insert(list, cloneSymbol(s))
	end
	return list
end

function EchoPattern.getCurrentRound(state: State): { SymbolSpec }
	return state.rounds[math.min(state.roundIndex, #state.rounds)] or {}
end

function EchoPattern.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local roundLengths = { 3, 4, 5 }
	if opts and type(opts.roundLengths) == "table" and #opts.roundLengths > 0 then
		local custom: { number } = {}
		for _, len in ipairs(opts.roundLengths) do
			if isFiniteNumber(len) and len >= 1 then
				table.insert(custom, math.min(10, math.floor(len)))
			end
		end
		if #custom > 0 then
			roundLengths = custom
		end
	end
	local symbolDuration = if opts and isFiniteNumber(opts.symbolDuration)
		then math.clamp(opts.symbolDuration, 0.15, 2.0)
		else 0.55

	local rounds: { { SymbolSpec } } = {}
	local rngState = s
	for _, len in ipairs(roundLengths) do
		local seq: { SymbolSpec } = {}
		for _ = 1, len do
			local r: number
			rngState, r = nextRng(rngState)
			local id = 1 + math.floor(r * #SYMBOLS) % #SYMBOLS
			table.insert(seq, cloneSymbol(SYMBOLS[id]))
		end
		table.insert(rounds, seq)
	end

	return {
		kind = "EchoPattern",
		seed = s,
		rngState = rngState,
		status = "Active",
		phase = "Preview",
		roundLengths = roundLengths,
		rounds = rounds,
		roundIndex = 1,
		previewIndex = 1,
		previewTimer = 0,
		symbolDuration = symbolDuration,
		inputIndex = 1,
		mistakes = 0,
		completionToken = nil,
	}
end

function EchoPattern.reset(state: State): State
	return EchoPattern.create(state.seed, {
		roundLengths = state.roundLengths,
		symbolDuration = state.symbolDuration,
	})
end

function EchoPattern.step(state: State, dt: number): StepResult
	if state.status ~= "Active" or state.phase ~= "Preview" then
		return { status = state.status, changed = false, events = {} }
	end
	if not isFiniteNumber(dt) or dt <= 0 then
		return { status = state.status, changed = false, events = {}, reason = "invalid_dt" }
	end

	local round = state.rounds[state.roundIndex]
	local events: { string } = {}
	state.previewTimer += math.min(dt, 5.0)
	local changed = false

	while state.phase == "Preview" and state.previewTimer >= state.symbolDuration do
		state.previewTimer -= state.symbolDuration
		changed = true
		local sym = round[state.previewIndex]
		if sym then
			table.insert(events, "PreviewSymbol:" .. sym.glyph)
		end
		if state.previewIndex >= #round then
			state.phase = "Input"
			state.previewTimer = 0
			state.previewIndex = 1
			state.inputIndex = 1
			table.insert(events, "PreviewComplete")
		else
			state.previewIndex += 1
		end
	end

	return { status = state.status, changed = changed, events = events }
end

local function parseSymbolId(input: any): number?
	if type(input) == "number" and input == input and math.floor(input) == input then
		if input >= 1 and input <= #SYMBOLS then
			return input
		end
	elseif type(input) == "string" then
		return GLYPH_TO_ID[string.upper(input)]
	elseif type(input) == "table" then
		if input.id ~= nil then
			return parseSymbolId(input.id)
		elseif input.symbol ~= nil then
			return parseSymbolId(input.symbol)
		elseif input.glyph ~= nil then
			return parseSymbolId(input.glyph)
		end
	end
	return nil
end

function EchoPattern.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if input == "retry" or (type(input) == "table" and input.action == "retry") then
		state.phase = "Preview"
		state.previewIndex = 1
		state.previewTimer = 0
		state.inputIndex = 1
		return { status = "Active", changed = true, events = { "RoundReset" } }
	end
	if state.phase ~= "Input" then
		return { status = "Active", changed = false, events = { "PreviewActive" }, reason = "preview_active" }
	end

	local symbolId = parseSymbolId(input)
	if symbolId == nil then
		return { status = "Active", changed = false, events = {}, reason = "invalid_input" }
	end

	local round = state.rounds[state.roundIndex]
	local expected = round[state.inputIndex]
	if expected and expected.id == symbolId then
		local events = { "SymbolMatched:" .. expected.glyph }
		state.inputIndex += 1
		if state.inputIndex > #round then
			if state.roundIndex >= #state.rounds then
				state.status = "Solved"
				state.phase = "Solved"
				state.completionToken = computeToken(state.seed, #state.rounds, totalPatternSymbols(state.rounds))
				table.insert(events, "Solved")
				return { status = "Solved", changed = true, events = events }
			end
			state.roundIndex += 1
			state.phase = "Preview"
			state.previewIndex = 1
			state.previewTimer = 0
			state.inputIndex = 1
			table.insert(events, "RoundCleared")
		end
		return { status = "Active", changed = true, events = events }
	end

	-- Fair retry: reset ONLY the current round, never permanently soft-lock.
	state.mistakes += 1
	state.phase = "Preview"
	state.previewIndex = 1
	state.previewTimer = 0
	state.inputIndex = 1
	return { status = "Active", changed = true, events = { "WrongSymbol", "RoundReset" }, reason = "wrong_symbol" }
end

function EchoPattern.isSolved(state: State): boolean
	return state.status == "Solved"
end

function EchoPattern.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.phase ~= "Solved" or state.roundIndex < #state.rounds then
		return false
	end
	local expected = computeToken(state.seed, #state.rounds, totalPatternSymbols(state.rounds))
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return EchoPattern
