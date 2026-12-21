--!strict
-- Polarity: Minigame B — Fixed-dt continuous vertical motion with reversible gravity polarity.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local Polarity = {}

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type Wall = {
	x: number,
	width: number,
	gapCenter: number,
	gapHeight: number,
	passed: boolean,
}

export type State = {
	kind: "Polarity",
	seed: number,
	rngState: number,
	status: PuzzleStatus,
	fixedDt: number,
	accumulator: number,
	playerX: number,
	playerY: number,
	playerWidth: number,
	playerHeight: number,
	velocityY: number,
	gravityAccel: number,
	gravityPolarity: number, -- -1 down (toward 0), +1 up (toward 1)
	maxSpeed: number,
	scrollSpeed: number,
	wallSpacing: number,
	targetGates: number,
	gatesPassed: number,
	walls: { Wall },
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

local function computeToken(seed: number, gatesPassed: number, targetGates: number, playerY: number): string
	local h = 0x811C9DC5
	local yInt = math.floor(playerY * 10000 + 0.5)
	local values = { 0x504F4C41, normalizeSeed(seed), gatesPassed, targetGates, yInt }
	for _, v in ipairs(values) do
		h = bit32.bxor(h, bit32.band(math.floor(v), 0xFFFFFFFF))
		local lo = bit32.band(h, 0xFFFF) * 0x01000193
		local hi = bit32.rshift(h, 16) * 0x01000193
		h = bit32.band(lo + bit32.lshift(bit32.band(hi, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return string.format("PL-%08X", h)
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

local function spawnWalls(
	rngState: number,
	count: number,
	startX: number,
	spacing: number,
	minGapHeight: number,
	maxGapHeight: number
): (number, { Wall })
	local walls: { Wall } = {}
	local s = rngState
	for i = 1, count do
		local r1: number
		local r2: number
		s, r1 = nextRng(s)
		s, r2 = nextRng(s)
		local gapHeight = minGapHeight + (maxGapHeight - minGapHeight) * r1
		local margin = gapHeight * 0.5 + 0.08
		local low = math.min(0.5, margin)
		local high = math.max(0.5, 1 - margin)
		local gapCenter = low + (high - low) * r2
		table.insert(walls, {
			x = startX + (i - 1) * spacing,
			width = 0.06,
			gapCenter = gapCenter,
			gapHeight = gapHeight,
			passed = false,
		})
	end
	return s, walls
end

local function overlapsAABB(
	ax1: number,
	ay1: number,
	ax2: number,
	ay2: number,
	bx1: number,
	by1: number,
	bx2: number,
	by2: number
): boolean
	return ax1 < bx2 and ax2 > bx1 and ay1 < by2 and ay2 > by1
end

function Polarity.create(seed: number, opts: { [string]: any }?): State
	local s = normalizeSeed(seed)
	local targetGates = if opts and isFiniteNumber(opts.targetGates)
		then math.max(1, math.floor(opts.targetGates))
		else 5
	local playerHeight = if opts and isFiniteNumber(opts.playerHeight)
		then clamp(opts.playerHeight, 0.04, 0.14)
		else 0.08
	local playerWidth = if opts and isFiniteNumber(opts.playerWidth) then clamp(opts.playerWidth, 0.03, 0.12) else 0.05
	local guaranteedMinGap = playerHeight * 2.4
	local minGapHeight = if opts and isFiniteNumber(opts.minGapHeight)
		then math.max(guaranteedMinGap, clamp(opts.minGapHeight, guaranteedMinGap, 0.65))
		else math.max(guaranteedMinGap, 0.28)
	local maxGapHeight = math.max(minGapHeight, minGapHeight + 0.10)
	local gravityAccel = if opts and isFiniteNumber(opts.gravityAccel) then clamp(opts.gravityAccel, 0.8, 5.0) else 2.2
	local maxSpeed = if opts and isFiniteNumber(opts.maxSpeed) then clamp(opts.maxSpeed, 0.4, 3.0) else 1.1
	local scrollSpeed = if opts and isFiniteNumber(opts.scrollSpeed) then clamp(opts.scrollSpeed, 0.15, 1.5) else 0.42
	local wallSpacing = if opts and isFiniteNumber(opts.wallSpacing) then clamp(opts.wallSpacing, 0.35, 1.2) else 0.58

	local rngState, walls = spawnWalls(s, targetGates, 0.95, wallSpacing, minGapHeight, maxGapHeight)

	return {
		kind = "Polarity",
		seed = s,
		rngState = rngState,
		status = "Active",
		fixedDt = 1 / 60,
		accumulator = 0,
		playerX = 0.20,
		playerY = 0.50,
		playerWidth = playerWidth,
		playerHeight = playerHeight,
		velocityY = 0,
		gravityAccel = gravityAccel,
		gravityPolarity = -1,
		maxSpeed = maxSpeed,
		scrollSpeed = scrollSpeed,
		wallSpacing = wallSpacing,
		targetGates = targetGates,
		gatesPassed = 0,
		walls = walls,
		completionToken = nil,
	}
end

function Polarity.reset(state: State): State
	return Polarity.create(state.seed, {
		targetGates = state.targetGates,
		playerWidth = state.playerWidth,
		playerHeight = state.playerHeight,
		gravityAccel = state.gravityAccel,
		maxSpeed = state.maxSpeed,
		scrollSpeed = state.scrollSpeed,
		wallSpacing = state.wallSpacing,
	})
end

function Polarity.verifySolvable(state: State): boolean
	local minRequired = state.playerHeight * 2.4
	if #state.walls < state.targetGates then
		return false
	end
	for _, wall in ipairs(state.walls) do
		if wall.gapHeight + 1e-6 < minRequired then
			return false
		end
		local gapBottom = wall.gapCenter - wall.gapHeight * 0.5
		local gapTop = wall.gapCenter + wall.gapHeight * 0.5
		if gapBottom < 0 or gapTop > 1 then
			return false
		end
	end
	return true
end

local function fixedTick(state: State, events: { string }): string?
	local dt = state.fixedDt
	state.velocityY =
		clamp(state.velocityY + state.gravityPolarity * state.gravityAccel * dt, -state.maxSpeed, state.maxSpeed)
	state.playerY += state.velocityY * dt

	local halfW = state.playerWidth * 0.5
	local halfH = state.playerHeight * 0.5
	local px1 = state.playerX - halfW
	local px2 = state.playerX + halfW
	local py1 = state.playerY - halfH
	local py2 = state.playerY + halfH

	if py1 < 0 or py2 > 1 then
		state.playerY = clamp(state.playerY, halfH, 1 - halfH)
		state.status = "Failed"
		table.insert(events, "Collision")
		return "boundary_hit"
	end

	for _, wall in ipairs(state.walls) do
		wall.x -= state.scrollSpeed * dt
		local wx1 = wall.x - wall.width * 0.5
		local wx2 = wall.x + wall.width * 0.5
		local gapBottom = wall.gapCenter - wall.gapHeight * 0.5
		local gapTop = wall.gapCenter + wall.gapHeight * 0.5

		if
			overlapsAABB(px1, py1, px2, py2, wx1, 0, wx2, gapBottom)
			or overlapsAABB(px1, py1, px2, py2, wx1, gapTop, wx2, 1)
		then
			state.status = "Failed"
			table.insert(events, "Collision")
			return "wall_hit"
		end

		if not wall.passed and wx2 < px1 then
			wall.passed = true
			state.gatesPassed += 1
			table.insert(events, "GatePassed")
			if state.gatesPassed >= state.targetGates then
				state.status = "Solved"
				state.completionToken = computeToken(state.seed, state.gatesPassed, state.targetGates, state.playerY)
				table.insert(events, "Solved")
				return nil
			end
		end
	end

	return nil
end

function Polarity.step(state: State, dt: number): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if not isFiniteNumber(dt) or dt <= 0 then
		return { status = state.status, changed = false, events = {}, reason = "invalid_dt" }
	end

	state.accumulator += math.min(dt, 0.25)
	local events: { string } = {}
	local changed = false
	local reason: string? = nil

	while state.accumulator + 1e-9 >= state.fixedDt and state.status == "Active" do
		state.accumulator -= state.fixedDt
		changed = true
		reason = fixedTick(state, events)
	end

	return {
		status = state.status,
		changed = changed,
		events = events,
		reason = reason,
	}
end

function Polarity.applyInput(state: State, input: any, _nowSec: number?): StepResult
	if state.status ~= "Active" then
		return { status = state.status, changed = false, events = {}, reason = "inactive" }
	end
	if input == "flip" or input == true or (type(input) == "table" and (input.action == "flip" or input.key == 1)) then
		state.gravityPolarity = -state.gravityPolarity
		return { status = "Active", changed = true, events = { "PolarityFlipped" } }
	end
	if type(input) == "table" and input.action == "setPolarity" then
		if input.polarity == 1 or input.polarity == -1 then
			local changed = state.gravityPolarity ~= input.polarity
			state.gravityPolarity = input.polarity
			return { status = "Active", changed = changed, events = if changed then { "PolarityFlipped" } else {} }
		end
	end
	return { status = state.status, changed = false, events = {}, reason = "invalid_input" }
end

function Polarity.isSolved(state: State): boolean
	return state.status == "Solved"
end

function Polarity.verifyCompletion(state: State, claimedToken: string?): boolean
	if state.status ~= "Solved" or state.gatesPassed < state.targetGates then
		return false
	end
	local expected = computeToken(state.seed, state.gatesPassed, state.targetGates, state.playerY)
	if state.completionToken ~= expected then
		return false
	end
	if claimedToken ~= nil then
		return type(claimedToken) == "string" and claimedToken == expected
	end
	return true
end

return Polarity
