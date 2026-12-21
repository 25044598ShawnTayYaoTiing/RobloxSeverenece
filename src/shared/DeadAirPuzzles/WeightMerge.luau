--!strict
-- WeightMerge: Minigame C — Deterministic rolling 1D lane tray of numbered weights.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local WeightMerge = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type State = {
	kind: "WeightMerge",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	traySize: number,
	tray: { number },
	nextWeight: number,
	targetWeight: number,
	maxWeight: number,
	score: number,
	merges: number,
	moves: number,
	moveHistory: { string },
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

local function computeToken(seed: number, maxWeight: number, targetWeight: number, moves: number, score: number): string
	local h = 0x811C9DC5
	local values = { 0x574D5247, normalizeSeed(seed), maxWeight, targetWeight, moves, score }
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("WM-%08X", h)
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function nextPowerOfTwo(n: number): number
	local p = 8
	while p < n and p < 1024 do
		p *= 2
	end
	return p
end

local function rollSpawnWeight(rngState: number): (number, number)
	local s, r = nextRng(rngState)
	if r < 0.72 then
		return s, 1
	elseif r < 0.94 then
		return s, 2
	end
	return s, 4
end

local function computeMaxWeight(tray: { number }): number
	local best = 0
	for _, v in ipairs(tray) do
		if v > best then
			best = v
		end
	end
	return best
end

function WeightMerge.hasValidMove(state: State): boolean
	for i = 1, state.traySize do
		if state.tray[i] == 0 then
			return true
		end
		if i < state.traySize and state.tray[i] == state.tray[i + 1] then
			return true
		end
	end
	return false
end

local function slideAndMerge(tray: { number }, dir: string): ({ number }, boolean, number, number)
	local n = #tray
	local packed: { number } = {}
	if dir == "left" then
		for i = 1, n do
			if tray[i] > 0 then
				table.insert(packed, tray[i])
			end
		end
	else
		for i = n, 1, -1 do
			if tray[i] > 0 then
				table.insert(packed, tray[i])
			end
		end
	end

	local merged: { number } = {}
	local mergeCount = 0
	local gained = 0
	local i = 1
	while i <= #packed do
		if i < #packed and packed[i] == packed[i + 1] then
			local newVal = packed[i] * 2
			table.insert(merged, newVal)
			mergeCount += 1
			gained += newVal
			i += 2
		else
			table.insert(merged, packed[i])
			i += 1
		end
	end

	local result: { number } = table.create(n, 0)
	if dir == "left" then
		for idx, val in ipairs(merged) do
			result[idx] = val
		end
	else
		for idx, val in ipairs(merged) do
			result[n - idx + 1] = val
		end
	end

	local changed = false
	for idx = 1, n do
		if result[idx] ~= tray[idx] then
			changed = true
			break
		end
	end
	return result, changed, mergeCount, gained
end

local function finalizeBoard(state: State, events: { string }): StepResult
	state.maxWeight = computeMaxWeight(state.tray)
	if state.maxWeight >= state.targetWeight then
		state.status = "Solved"
		state.completionToken = computeToken(state.seed, state.maxWeight, state.targetWeight, state.moves, state.score)
		table.insert(events, "Solved")
		return { status = "Solved", changed = true, events = events }
	end
	if not WeightMerge.hasValidMove(state) then
		state.status = "Failed"
		table.insert(events, "Overflow")
		return { status = "Failed", changed = true, events = events, reason = "tray_overflow" }
	end
	return { status = "Active", changed = true, events = events }
end

function WeightMerge.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local traySize = if opts and isFiniteNumber(opts.traySize) then math.clamp(math.floor(opts.traySize), 4, 12) else 6
	local targetWeight = if opts and isFiniteNumber(opts.targetWeight)
		then nextPowerOfTwo(math.floor(opts.targetWeight))
		else 16
	local tray: { number } = table.create(traySize, 0)

	local w1: number
	local w2: number
	local nextW: number
	local r: number
	s, w1 = rollSpawnWeight(s)
	s, w2 = rollSpawnWeight(s)
	s, r = nextRng(s)
	local slot1 = 1 + math.floor(r * traySize) % traySize
	local slot2 = (slot1 % traySize) + 1
	tray[slot1] = math.min(w1, targetWeight // 2)
	tray[slot2] = math.min(w2, targetWeight // 2)
	s, nextW = rollSpawnWeight(s)

	return {
		kind = "WeightMerge",
		seed = normalizeSeed(seed),
		rngState = s,
		status = "Active",
		traySize = traySize,
		tray = tray,
		nextWeight = nextW,
		targetWeight = targetWeight,
		maxWeight = computeMaxWeight(tray),
		score = 0,
		merges = 0,
		moves = 0,
		moveHistory = {},
		completionToken = nil,
	}
end

function WeightMerge.reset(state: State): State
	return WeightMerge.create(state.seed, {
		traySize = state.traySize,
		targetWeight = state.targetWeight,
	})
end

function WeightMerge.step(state: State, _dt: number): StepResult
	return { status = state.status, changed = false, events = {} }
end

function WeightMerge.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end

	local dir: string? = nil
	local dropSlot: number? = nil
	local isDrop = false

	if input == "left" or input == "L" or (type(input) == "table" and (input.dir == "left" or input.key == 1)) then
		dir = "left"
	elseif
		input == "right"
		or input == "R"
		or (type(input) == "table" and (input.dir == "right" or input.key == 2))
	then
		dir = "right"
	elseif input == "drop" or (type(input) == "table" and input.action == "drop") then
		isDrop = true
		if type(input) == "table" and isFiniteNumber(input.slot) then
			dropSlot = math.floor(input.slot)
		end
	end

	local events: { string } = {}

	if dir ~= nil then
		local newTray, changed, mergeCount, gained = slideAndMerge(state.tray, dir)
		if not changed then
			return { status = "Active", changed = false, events = {}, reason = "no_change" }
		end
		state.tray = newTray
		state.moves += 1
		state.merges += mergeCount
		state.score += gained
		table.insert(state.moveHistory, if dir == "left" then "L" else "R")
		table.insert(events, "Slide")
		if mergeCount > 0 then
			table.insert(events, "Merge")
		end

		local spawnIndex: number? = nil
		if dir == "left" then
			for i = state.traySize, 1, -1 do
				if state.tray[i] == 0 then
					spawnIndex = i
					break
				end
			end
		else
			for i = 1, state.traySize do
				if state.tray[i] == 0 then
					spawnIndex = i
					break
				end
			end
		end
		if spawnIndex ~= nil then
			state.tray[spawnIndex] = state.nextWeight
			state.rngState, state.nextWeight = rollSpawnWeight(state.rngState)
			table.insert(events, "Spawn")
		end
		return finalizeBoard(state, events)
	end

	if isDrop then
		local targetIndex = dropSlot
		if targetIndex == nil then
			for i = 1, state.traySize do
				if state.tray[i] == 0 then
					targetIndex = i
					break
				end
			end
		end
		if targetIndex == nil or targetIndex < 1 or targetIndex > state.traySize or state.tray[targetIndex] ~= 0 then
			return { status = "Active", changed = false, events = {}, reason = "slot_blocked" }
		end
		state.tray[targetIndex] = state.nextWeight
		state.rngState, state.nextWeight = rollSpawnWeight(state.rngState)
		state.moves += 1
		table.insert(state.moveHistory, "D:" .. tostring(targetIndex))
		table.insert(events, "Spawn")
		return finalizeBoard(state, events)
	end

	return { status = "Active", changed = false, events = {}, reason = "invalid_input" }
end

function WeightMerge.replay(seed: number, moves: { any }, opts: { [string]: any }?): State
	local state = WeightMerge.create(seed, opts)
	for _, move in ipairs(moves) do
		if state.status ~= "Active" then
			break
		end
		if type(move) == "string" and string.sub(move, 1, 2) == "D:" then
			local slot = tonumber(string.sub(move, 3))
			WeightMerge.applyInput(state, { action = "drop", slot = slot })
		else
			WeightMerge.applyInput(state, move)
		end
	end
	return state
end

function WeightMerge.isSolved(state: State): boolean
	return state.status == "Solved"
end

function WeightMerge.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.maxWeight < state.targetWeight then
		return false
	end
	local expected = computeToken(state.seed, state.maxWeight, state.targetWeight, state.moves, state.score)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return WeightMerge
