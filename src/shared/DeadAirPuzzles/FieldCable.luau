--!strict
-- FieldCable: Solvable 4-port (A-D) cable routing puzzle with Operator clue export.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local FieldCable = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type OperatorClue = {
	pairs: { { from: string, to: string } },
	lines: { string },
	summary: string,
}

export type State = {
	kind: "FieldCable",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	ports: { string },
	solution: { [string]: string },
	connections: { [string]: string },
	lockedCount: number,
	errorCount: number,
	lastWrongLink: string?,
	completionToken: string?,
}

local PORTS = { "A", "B", "C", "D" }
local VALID_PORT: { [string]: boolean } = { A = true, B = true, C = true, D = true }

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

local function computeToken(
	seed: number,
	lockedCount: number,
	errorCount: number,
	solution: { [string]: string }
): string
	local h = 0x811C9DC5
	local values = { 0x4341424C, normalizeSeed(seed), lockedCount, errorCount }
	for _, p in ipairs(PORTS) do
		local target = solution[p] or ""
		table.insert(values, string.byte(target, 1) or 0)
	end
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("FC-%08X", h)
end

local function buildPermutation(rngState: number): (number, { [string]: string })
	local targets = { "A", "B", "C", "D" }
	local s = rngState
	for i = #targets, 2, -1 do
		local r: number
		s, r = nextRng(s)
		local j = 1 + math.floor(r * i) % i
		targets[i], targets[j] = targets[j], targets[i]
	end
	-- Avoid trivial identity mapping so routing always requires at least one cross-link.
	local isIdentity = true
	for i = 1, #PORTS do
		if targets[i] ~= PORTS[i] then
			isIdentity = false
			break
		end
	end
	if isIdentity then
		targets[1], targets[2] = targets[2], targets[1]
	end
	local solution: { [string]: string } = {}
	for i, port in ipairs(PORTS) do
		solution[port] = targets[i]
	end
	return s, solution
end

function FieldCable.create(seed: number, _opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local rngState, solution = buildPermutation(s)
	return {
		kind = "FieldCable",
		seed = s,
		rngState = rngState,
		status = "Active",
		ports = { "A", "B", "C", "D" },
		solution = solution,
		connections = {},
		lockedCount = 0,
		errorCount = 0,
		lastWrongLink = nil,
		completionToken = nil,
	}
end

function FieldCable.reset(state: State): State
	return FieldCable.create(state.seed)
end

function FieldCable.getOperatorClue(state: State): OperatorClue
	local pairsList: { { from: string, to: string } } = {}
	local lines: { string } = {}
	for _, port in ipairs(PORTS) do
		local target = state.solution[port]
		table.insert(pairsList, { from = port, to = target })
		table.insert(lines, port .. " -> " .. target)
	end
	return {
		pairs = pairsList,
		lines = lines,
		summary = table.concat(lines, " | "),
	}
end

function FieldCable.verifySolvable(state: State): boolean
	local seen: { [string]: boolean } = {}
	for _, port in ipairs(PORTS) do
		local target = state.solution[port]
		if not target or not VALID_PORT[target] or seen[target] then
			return false
		end
		seen[target] = true
	end
	return true
end

function FieldCable.step(state: State, _dt: number): StepResult
	return { status = state.status, changed = false, events = {} }
end

local function parseLinkInput(input: any): (string?, string?)
	if type(input) == "table" then
		if type(input.from) == "string" and type(input.to) == "string" then
			return string.upper(input.from), string.upper(input.to)
		end
	elseif type(input) == "string" then
		local fromPort, toPort = string.match(string.upper(input), "^([A-D])%s*%->?%s*([A-D])$")
		if fromPort and toPort then
			return fromPort, toPort
		end
	end
	return nil, nil
end

function FieldCable.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end

	local fromPort, toPort = parseLinkInput(input)
	if not fromPort or not toPort or not VALID_PORT[fromPort] or not VALID_PORT[toPort] then
		return { status = "Active", changed = false, events = {}, reason = "invalid_input" }
	end

	if state.connections[fromPort] == state.solution[fromPort] then
		return { status = "Active", changed = false, events = {}, reason = "already_locked" }
	end

	if state.solution[fromPort] == toPort then
		state.connections[fromPort] = toPort
		state.lockedCount += 1
		state.lastWrongLink = nil
		local events = { "CableLocked:" .. fromPort .. "->" .. toPort }
		if state.lockedCount >= #PORTS then
			state.status = "Solved"
			state.completionToken = computeToken(state.seed, state.lockedCount, state.errorCount, state.solution)
			table.insert(events, "Solved")
			return { status = "Solved", changed = true, events = events }
		end
		return { status = "Active", changed = true, events = events }
	end

	state.errorCount += 1
	state.lastWrongLink = fromPort .. "->" .. toPort
	return { status = "Active", changed = true, events = { "WrongLink" }, reason = "wrong_link" }
end

function FieldCable.isSolved(state: State): boolean
	return state.status == "Solved"
end

function FieldCable.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.lockedCount < #PORTS then
		return false
	end
	for _, port in ipairs(PORTS) do
		if state.connections[port] ~= state.solution[port] then
			return false
		end
	end
	local expected = computeToken(state.seed, state.lockedCount, state.errorCount, state.solution)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return FieldCable
