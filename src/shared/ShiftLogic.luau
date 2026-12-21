--!strict

local Constants = require("./Constants")
local Types = require("./Types")

local ShiftLogic = {}

export type ProgressInput = {
	phase: Types.ShiftPhase,
	clockedInCount: number,
	aliveCount: number,
	escapedCount: number,
	tasksCompleted: number,
	tasksTarget: number,
	evidenceFound: number,
	evidenceTarget: number,
	overrideComplete: boolean,
	timeRemaining: number,
}

function ShiftLogic.canAccessClearance(playerClearance: number, requiredClearance: number): boolean
	return playerClearance >= requiredClearance
end

function ShiftLogic.getScalingForPlayerCount(humanCount: number): Types.ScalingProfile
	local clamped = math.clamp(math.floor(humanCount), 1, Constants.MAX_PLAYERS)
	local aiCount = math.max(0, Constants.DEPARTMENT_SIZE - clamped)

	if clamped == 1 then
		return {
			humanCount = 1,
			aiCount = aiCount,
			tasksTarget = 3,
			evidenceTarget = 2,
			overrideRequired = 1,
			enemySpeedScale = 0.92,
			enemyDetectionScale = 0.85,
		}
	elseif clamped == 2 then
		return {
			humanCount = 2,
			aiCount = aiCount,
			tasksTarget = 4,
			evidenceTarget = 2,
			overrideRequired = 2,
			enemySpeedScale = 1.0,
			enemyDetectionScale = 1.0,
		}
	elseif clamped == 3 then
		return {
			humanCount = 3,
			aiCount = aiCount,
			tasksTarget = 4,
			evidenceTarget = 3,
			overrideRequired = 2,
			enemySpeedScale = 1.06,
			enemyDetectionScale = 1.1,
		}
	else
		return {
			humanCount = 4,
			aiCount = 0,
			tasksTarget = 4,
			evidenceTarget = 3,
			overrideRequired = 3,
			enemySpeedScale = 1.12,
			enemyDetectionScale = 1.2,
		}
	end
end

function ShiftLogic.computeNextPhase(input: ProgressInput): Types.ShiftPhase
	if input.phase == "Lobby" or input.phase == "Victory" or input.phase == "Failed" then
		return input.phase
	end

	if input.aliveCount <= 0 and input.escapedCount <= 0 and input.phase ~= "ClockIn" then
		return "Failed"
	end

	if input.timeRemaining <= 0 and input.phase ~= "ClockIn" then
		if input.escapedCount > 0 then
			return "Victory"
		end
		return "Failed"
	end

	if input.phase == "ClockIn" then
		if input.clockedInCount > 0 then
			return "Routine"
		end
		return "ClockIn"
	end

	if input.phase == "Routine" then
		-- Require both core L1 duties (Index refinement + Audit dossier) in solo before anomalies begin.
		if input.tasksCompleted >= math.max(2, math.ceil(input.tasksTarget * 0.5)) then
			return "Anomalies"
		end
		return "Routine"
	end

	if input.phase == "Anomalies" then
		if input.tasksCompleted >= input.tasksTarget or input.evidenceFound >= 1 then
			return "Investigation"
		end
		return "Anomalies"
	end

	if input.phase == "Investigation" then
		if input.evidenceFound >= input.evidenceTarget then
			return "Lockdown"
		end
		return "Investigation"
	end

	if input.phase == "Lockdown" then
		if input.overrideComplete then
			return "Escape"
		end
		return "Lockdown"
	end

	-- Defect #1 fix: In multiplayer, wait until all surviving players have extracted
	-- (or until timeRemaining <= 0 above) before ending the shift in Victory.
	if input.phase == "Escape" then
		if input.escapedCount > 0 and input.aliveCount == 0 then
			return "Victory"
		end
		return "Escape"
	end

	return input.phase
end

function ShiftLogic.computeTension(phase: Types.ShiftPhase, maxSuspicion: number, progressRatio: number): number
	local baseByPhase: { [string]: number } = {
		Lobby = 0.0,
		ClockIn = 0.05,
		Routine = 0.18,
		Anomalies = 0.45,
		Investigation = 0.68,
		Lockdown = 0.9,
		Escape = 1.0,
		Victory = 0.1,
		Failed = 1.0,
	}
	local base = baseByPhase[phase] or 0.1
	local suspicionBoost = math.clamp(maxSuspicion / Constants.SUSPICION.Max, 0, 1) * 0.25
	local progressBoost = math.clamp(progressRatio, 0, 1) * 0.12
	return math.clamp(base + suspicionBoost + progressBoost, 0, 1)
end

function ShiftLogic.updateSuspicion(current: number, delta: number, dt: number): number
	local nextValue = current + delta
	if delta <= 0 and dt > 0 then
		nextValue -= Constants.SUSPICION.DecayPerSecond * dt
	end
	return math.clamp(nextValue, 0, Constants.SUSPICION.Max)
end

function ShiftLogic.generateTerminalPuzzle(
	sessionId: string,
	terminalId: string,
	department: string,
	tension: number,
	seed: number
): Types.TerminalPuzzle
	local state = math.abs(math.floor(seed)) % 2147483647
	if state == 0 then
		state = 1337
	end
	local function nextInt(minVal: number, maxVal: number): number
		state = (state * 48271) % 2147483647
		return minVal + (state % (maxVal - minVal + 1))
	end

	local prefixes = { "IDX", "AUD", "ASY", "WTC", "MEM" }
	local records = {}
	local corruptedIndices = {}
	local targetCorrupted = if tension >= 0.5 then 3 else 2

	local chosen: { [number]: boolean } = {}
	local picked = 0
	while picked < targetCorrupted do
		local idx = nextInt(1, 6)
		if not chosen[idx] then
			chosen[idx] = true
			picked += 1
			table.insert(corruptedIndices, idx)
		end
	end
	table.sort(corruptedIndices)

	for i = 1, 6 do
		local prefix = prefixes[nextInt(1, #prefixes)]
		local serial = nextInt(100, 999)
		local isCorrupted = chosen[i] == true
		local metric = if isCorrupted then nextInt(82, 99) else nextInt(12, 48)
		local code = string.format("%s-%03d%s", prefix, serial, if isCorrupted then "*" else "")
		table.insert(records, {
			index = i,
			code = code,
			metric = metric,
			corrupted = isCorrupted,
		})
	end

	local anomalyBanner: string? = nil
	if tension >= 0.75 then
		anomalyBanner = "PROTOCOL 06-OMEGA // DO NOT DISCUSS PARTITION VARIANCE WITH ASSOCIATES"
	elseif tension >= 0.4 then
		anomalyBanner = "NOTICE: EMPLOYEE ATTENDANCE LEDGER MISMATCH (LAST CLOCK-IN: 419 DAYS AGO)"
	end

	return {
		sessionId = sessionId,
		terminalId = terminalId,
		department = department,
		header = string.format("MERIDIAN TERMINAL // %s [%s]", terminalId, department),
		ruleText = "QUARANTINE ALL CORRUPTED RECORDS (DRIFT >= 80 OR MARKED '*').",
		records = records,
		corruptedIndices = corruptedIndices,
		anomalyBanner = anomalyBanner,
	}
end

function ShiftLogic.validateTerminalSubmission(expectedIndices: { number }, submittedIndices: { number }): boolean
	if #expectedIndices ~= #submittedIndices then
		return false
	end
	local seen: { [number]: boolean } = {}
	for _, value in ipairs(expectedIndices) do
		seen[value] = true
	end
	local matched: { [number]: boolean } = {}
	for _, value in ipairs(submittedIndices) do
		if not seen[value] or matched[value] then
			return false
		end
		matched[value] = true
	end
	return true
end

-- Reflect a synchronized needle between 4% and 96%. One alignment per crossing.
function ShiftLogic.repairSample(elapsed: number, speed: number): (number, number)
	local distance = math.max(0, elapsed) * speed
	return 0.96 - math.abs(distance % 1.84 - 0.92), math.floor(distance / 0.92)
end

function ShiftLogic.validateRepairAttempt(
	markerPosition: number,
	targetMin: number,
	targetMax: number,
	tolerance: number?
): boolean
	local pad = tolerance or 0.03
	return markerPosition >= (targetMin - pad) and markerPosition <= (targetMax + pad)
end

function ShiftLogic.getContradictoryDirective(playerSlot: number, phase: Types.ShiftPhase): string?
	if phase == "Anomalies" then
		if playerSlot % 2 == 1 then
			return "MEMO 06-A: Inspect 03 ASSAY alone. Your colleagues have already been reassigned."
		else
			return "MEMO 06-B: Remain in 01 INDEX. 03 ASSAY was sealed last quarter."
		end
	elseif phase == "Investigation" then
		if playerSlot % 2 == 1 then
			return "NOTICE: Subject M-0602 has failed continuity audit. Do not share clearance credentials."
		else
			return "NOTICE: You already completed this shift yesterday. Check the archived subject logs."
		end
	elseif phase == "Lockdown" then
		if playerSlot % 2 == 1 then
			return "FLOOR SECURITY (PROCTOR-06): Proceed to 04 WATCH to verify lockdown seal."
		else
			return "AUTOMATED PA: 04 WATCH is offline. Wait at your desk for cognitive recalibration."
		end
	end
	return nil
end

-- Only seal perimeter shortcuts. Every department needs an exit to the spine
-- after evidence collection, including routes back to an uncollected badge.
function ShiftLogic.isLockdownBulkhead(doorId: string): boolean
	return string.sub(doorId, -2) == "-R"
end

-- Soft-lock-proof co-op override calculation: scales required confirmations down
-- to surviving human count whenever teammates die or disconnect.
function ShiftLogic.canTriggerOverride(
	currentContributors: number,
	aliveHumans: number,
	scaledRequired: number
): (boolean, number)
	local required = math.min(math.max(1, scaledRequired), math.max(1, aliveHumans))
	return currentContributors >= required, required
end

function ShiftLogic.computeShiftDuration(
	baseOrModifiers: number | { string },
	hasTighterClockOrBase: (boolean | number)?
): number
	local baseDuration = Constants.SHIFT_DURATION_SECONDS
	local hasTighterClock = false

	if type(baseOrModifiers) == "table" then
		if type(hasTighterClockOrBase) == "number" then
			baseDuration = hasTighterClockOrBase
		end
		for _, modId in ipairs(baseOrModifiers) do
			if modId == "tighter_clock" then
				hasTighterClock = true
				break
			end
		end
	elseif type(baseOrModifiers) == "number" then
		baseDuration = baseOrModifiers
		hasTighterClock = hasTighterClockOrBase == true
	end

	if hasTighterClock then
		return math.max(300, math.floor(baseDuration * 0.75))
	end
	return math.max(300, math.floor(baseDuration))
end

return ShiftLogic
