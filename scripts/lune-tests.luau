local WelcomeMessage = require("../src/shared/WelcomeMessage")
local ShiftLogic = require("../src/shared/ShiftLogic")
local StoryData = require("../src/shared/StoryData")
local CharacterProfiles = require("../src/shared/CharacterProfiles")
local Validate = require("../src/shared/Validate")
local MonetizationConfig = require("../src/shared/MonetizationConfig")

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local DeadAirPuzzles = require("../src/shared/DeadAirPuzzles")
local DeadAirCoopRecovery = require("../src/server/Services/DeadAirCoopRecovery")
local CraneBehavior = require("../src/server/Services/CraneBehavior")
local DialogueCueRegistry = require("../src/shared/DialogueCueRegistry")

local function loadNightConsoleForLune()
	local source = fs.readFile("src/server/Services/NightConsole.luau")
	local fakeShared = {
		DeadAirPuzzles = DeadAirPuzzles,
	}
	local fakeGame = {
		GetService = function(_self, name)
			assert(name == "ReplicatedStorage", "unexpected service: " .. tostring(name))
			return { Shared = fakeShared }
		end,
	}
	local fakeRequire = function(target)
		if target == fakeShared.DeadAirPuzzles then
			return DeadAirPuzzles
		elseif target == "./DeadAirCoopRecovery" then
			return DeadAirCoopRecovery
		end
		error("unexpected require in NightConsole: " .. tostring(target))
	end
	local env = setmetatable({
		game = fakeGame,
		require = fakeRequire,
	}, { __index = _G })
	local chunk = luau.load(source, {
		debugName = "NightConsole",
		environment = env,
	})
	return chunk()
end

local function makeVec3(x, y, z)
	return { X = x, Y = y, Z = z }
end

local function hasDirective(directives, kind, predicate)
	for _, d in ipairs(directives) do
		if d.kind == kind and (predicate == nil or predicate(d)) then
			return true
		end
	end
	return false
end

local function solveWeightMergeDeterministic(seed, opts)
	local state = DeadAirPuzzles.create("WeightMerge", seed, opts)
	for _ = 1, 200 do
		if state.status ~= "Active" then
			break
		end
		local moved = false
		for _, dir in ipairs({ "left", "right" }) do
			local probe = {
				kind = state.kind,
				seed = state.seed,
				rngState = state.rngState,
				status = state.status,
				traySize = state.traySize,
				tray = table.clone(state.tray),
				nextWeight = state.nextWeight,
				targetWeight = state.targetWeight,
				maxWeight = state.maxWeight,
				score = state.score,
				merges = state.merges,
				moves = state.moves,
				moveHistory = table.clone(state.moveHistory),
				completionToken = state.completionToken,
			}
			local res = DeadAirPuzzles.applyInput("WeightMerge", probe, dir)
			if res.changed and probe.merges > state.merges then
				DeadAirPuzzles.applyInput("WeightMerge", state, dir)
				moved = true
				break
			end
		end
		if not moved then
			local leftRes = DeadAirPuzzles.applyInput("WeightMerge", state, "left")
			if not leftRes.changed then
				DeadAirPuzzles.applyInput("WeightMerge", state, "right")
			end
		end
	end
	return state
end

local tests = {
	{
		name = "server acknowledgement stays stable",
		run = function()
			assert(
				WelcomeMessage.response() == "Hello from the server. Client-server communication succeeded.",
				"unexpected response text"
			)
		end,
	},
	{
		name = "shift progression transitions cleanly through full loop and waits for all survivors in Escape",
		run = function()
			local base = {
				phase = "ClockIn",
				clockedInCount = 1,
				aliveCount = 2,
				escapedCount = 0,
				tasksCompleted = 0,
				tasksTarget = 4,
				evidenceFound = 0,
				evidenceTarget = 2,
				overrideComplete = false,
				timeRemaining = 400,
			}
			assert(ShiftLogic.computeNextPhase(base) == "Routine", "ClockIn -> Routine")
			base.phase = "Routine"
			base.tasksCompleted = 2
			assert(ShiftLogic.computeNextPhase(base) == "Anomalies", "Routine -> Anomalies")
			base.phase = "Anomalies"
			base.evidenceFound = 1
			assert(ShiftLogic.computeNextPhase(base) == "Investigation", "Anomalies -> Investigation")
			base.phase = "Investigation"
			base.evidenceFound = 2
			assert(ShiftLogic.computeNextPhase(base) == "Lockdown", "Investigation -> Lockdown")
			base.phase = "Lockdown"
			base.overrideComplete = true
			assert(ShiftLogic.computeNextPhase(base) == "Escape", "Lockdown -> Escape")

			-- Regression test for Defect #1: 1 of 2 escaped must stay in Escape
			base.phase = "Escape"
			base.aliveCount = 1
			base.escapedCount = 1
			assert(ShiftLogic.computeNextPhase(base) == "Escape", "1 of 2 escaped stays in Escape")

			-- Once remaining survivor escapes -> Victory
			base.aliveCount = 0
			base.escapedCount = 2
			assert(ShiftLogic.computeNextPhase(base) == "Victory", "Escape -> Victory")
		end,
	},
	{
		name = "lobby phase never fails with zero active story players",
		run = function()
			local phase = ShiftLogic.computeNextPhase({
				phase = "Lobby",
				clockedInCount = 0,
				aliveCount = 0,
				escapedCount = 0,
				tasksCompleted = 0,
				tasksTarget = 4,
				evidenceFound = 0,
				evidenceTarget = 2,
				overrideComplete = false,
				timeRemaining = 0,
			})
			assert(phase == "Lobby", "Lobby stays Lobby")
		end,
	},
	{
		name = "shift fails when all employees die without escaping",
		run = function()
			local phase = ShiftLogic.computeNextPhase({
				phase = "Lockdown",
				clockedInCount = 2,
				aliveCount = 0,
				escapedCount = 0,
				tasksCompleted = 4,
				tasksTarget = 4,
				evidenceFound = 2,
				evidenceTarget = 2,
				overrideComplete = false,
				timeRemaining = 120,
			})
			assert(phase == "Failed", "expected Failed on wipe")
		end,
	},
	{
		name = "dynamic scaling maintains 4-person department across 1 to 4 human players",
		run = function()
			for humans = 1, 4 do
				local s = ShiftLogic.getScalingForPlayerCount(humans)
				assert(s.humanCount == humans, "humanCount matches")
				assert(s.humanCount + s.aiCount == 4, "department always totals 4")
				assert(s.overrideRequired >= 1 and s.overrideRequired <= humans, "override scales with humans")
			end
			local s1 = ShiftLogic.getScalingForPlayerCount(1)
			local s4 = ShiftLogic.getScalingForPlayerCount(4)
			assert(s4.enemySpeedScale > s1.enemySpeedScale, "enemy pressure increases at 4 players")
			assert(s4.evidenceTarget >= s1.evidenceTarget, "evidence target scales up")
		end,
	},
	{
		name = "Chapter 1 story data covers all shift phases and 3 AI coworkers",
		run = function()
			assert(#StoryData.CHAPTERS >= 1, "Chapter 1 defined")
			assert(#StoryData.AI_COWORKERS == 3, "3 AI coworkers for 1P backfill")
			assert(#StoryData.CORPORATE_NPCS >= 5, "named corporate staff defined")
			for _, phase in ipairs({
				"ClockIn",
				"Routine",
				"Anomalies",
				"Investigation",
				"Lockdown",
				"Escape",
				"Victory",
				"Failed",
			}) do
				assert(StoryData.PHASE_BEATS[phase] ~= nil, "missing beat for " .. phase)
			end
		end,
	},
	{
		name = "all named corporate NPCs and AI coworkers have bespoke character profiles",
		run = function()
			for _, npc in ipairs(StoryData.CORPORATE_NPCS) do
				assert(CharacterProfiles.BY_ID[npc.id] ~= nil, "missing profile for " .. npc.id)
			end
			for idx = 1, #StoryData.AI_COWORKERS do
				assert(CharacterProfiles.BY_ID["coworker_" .. tostring(idx)] ~= nil, "missing coworker profile " .. idx)
			end
		end,
	},
	{
		name = "clearance check enforces departmental levels",
		run = function()
			assert(ShiftLogic.canAccessClearance(1, 1) == true, "L1 accesses L1")
			assert(ShiftLogic.canAccessClearance(1, 2) == false, "L1 blocked from L2")
			assert(ShiftLogic.canAccessClearance(3, 3) == true, "L3 accesses L3")
		end,
	},
	{
		name = "terminal puzzle generation and submission validation",
		run = function()
			local puzzle = ShiftLogic.generateTerminalPuzzle("S-1", "TERM-01", "01 INDEX", 0.55, 9001)
			assert(#puzzle.records == 6, "6 records")
			assert(#puzzle.corruptedIndices == 3, "3 corrupted at high tension")
			assert(
				ShiftLogic.validateTerminalSubmission(puzzle.corruptedIndices, puzzle.corruptedIndices),
				"exact match"
			)
			assert(not ShiftLogic.validateTerminalSubmission(puzzle.corruptedIndices, { 1 }), "partial rejected")
		end,
	},
	{
		name = "repair needle stays synchronized at both crossings",
		run = function()
			for _, speed in { 0.95, 1, 1.4 } do
				for sweep = 0, 7 do
					local t = (0.46 + sweep * 0.92) / speed
					local center, index = ShiftLogic.repairSample(t, speed)
					assert(index == sweep and math.abs(center - 0.5) < 0.001, "needle center aligned on sweep")
					local _, duplicate = ShiftLogic.repairSample(t + 0.05, speed)
					assert(index == duplicate, "duplicate sample shares sweep index")
					local edge = ShiftLogic.repairSample(t + 0.46 / speed, speed)
					assert(not ShiftLogic.validateRepairAttempt(edge, 0.38, 0.62, 0.03), "edge outside zone rejected")
				end
			end
		end,
	},
	{
		name = "repair calibration and contradictory directives work",
		run = function()
			assert(ShiftLogic.validateRepairAttempt(0.5, 0.38, 0.62, 0.03), "inside target zone")
			assert(not ShiftLogic.validateRepairAttempt(0.1, 0.38, 0.62, 0.03), "outside target zone")
			local d1 = ShiftLogic.getContradictoryDirective(1, "Anomalies")
			local d2 = ShiftLogic.getContradictoryDirective(2, "Anomalies")
			assert(d1 ~= nil and d2 ~= nil and d1 ~= d2, "different players receive contradictory memos")
			assert(
				ShiftLogic.getContradictoryDirective(1, "Lockdown"):find("PROCTOR%-06") ~= nil,
				"canonical PROCTOR-06"
			)
			local ok1, req1 = ShiftLogic.canTriggerOverride(1, 1, 2)
			assert(ok1 and req1 == 1, "co-op override scales down when teammate dies")
			local ok2, req2 = ShiftLogic.canTriggerOverride(1, 2, 2)
			assert(not ok2 and req2 == 2, "co-op override requires both alive teammates")
			assert(StoryData.ENCOUNTERS.Capture.duration == 6.5, "capture encounter duration")
			assert(
				StoryData.AI_COWORKERS[1].altLines and #StoryData.AI_COWORKERS[1].altLines.Routine >= 2,
				"multi-line NPCs"
			)
			-- Solo Routine -> Anomalies requires 2 tasks (Index + Audit)
			local soloBase = {
				phase = "Routine",
				clockedInCount = 1,
				aliveCount = 1,
				escapedCount = 0,
				tasksCompleted = 1,
				tasksTarget = 3,
				evidenceFound = 0,
				evidenceTarget = 2,
				overrideComplete = false,
				timeRemaining = 900,
			}
			assert(ShiftLogic.computeNextPhase(soloBase) == "Routine", "solo 1 task stays in Routine")
			soloBase.tasksCompleted = 2
			assert(ShiftLogic.computeNextPhase(soloBase) == "Anomalies", "solo 2 tasks enters Anomalies")
		end,
	},
	{
		name = "validators reject NaN, inf, invalid arrays and enforce rate limits",
		run = function()
			assert(Validate.number(0 / 0, 0, 10) == nil, "NaN rejected")
			assert(Validate.number(math.huge, 0, 10) == nil, "inf rejected")
			assert(Validate.integerArray({ 1, 3, 5 }, 6, 1, 6) ~= nil, "valid int array")
			assert(Validate.integerArray({ 1, 99 }, 6, 1, 6) == nil, "out-of-range array rejected")

			local now = 100
			local allow, clear = Validate.newRateLimiter(2, 10, function()
				return now
			end)
			assert(allow("p1") == true, "token 1")
			assert(allow("p1") == true, "token 2")
			assert(allow("p1") == false, "rate limited")
			now += 10
			assert(allow("p1") == true, "refilled")
			clear("p1")
		end,
	},
	{
		name = "co-op override edge cases across 0 to 4 alive humans and simultaneous triggers",
		run = function()
			-- 0 alive: never triggers even with 0 contributors
			local ok0, req0 = ShiftLogic.canTriggerOverride(0, 0, 2)
			assert(not ok0 and req0 == 1, "0 of 0 alive cannot trigger override")

			-- 1 of 4 alive (3 teammates died/disconnected): scales down to 1
			local s4 = ShiftLogic.getScalingForPlayerCount(4)
			assert(s4.overrideRequired == 3, "4P scaled override is 3")
			local ok1of4, req1of4 = ShiftLogic.canTriggerOverride(1, 1, s4.overrideRequired)
			assert(ok1of4 and req1of4 == 1, "1 of 4 alive triggers override alone")

			-- 2 of 3 alive (1 teammate died/disconnected): still requires 2
			local s3 = ShiftLogic.getScalingForPlayerCount(3)
			assert(s3.overrideRequired == 2, "3P scaled override is 2")
			local ok1of2, req1of2 = ShiftLogic.canTriggerOverride(1, 2, s3.overrideRequired)
			assert(not ok1of2 and req1of2 == 2, "1 contributor with 2 alive waits for 2nd")
			local ok2of2, req2of2 = ShiftLogic.canTriggerOverride(2, 2, s3.overrideRequired)
			assert(ok2of2 and req2of2 == 2, "2 contributors with 2 alive triggers override")

			-- 3 of 4 alive and simultaneous 4th contributor over threshold
			local ok2of3, req2of3 = ShiftLogic.canTriggerOverride(2, 3, s4.overrideRequired)
			assert(not ok2of3 and req2of3 == 3, "2 contributors with 3 alive waits for 3rd")
			local ok3of3, req3of3 = ShiftLogic.canTriggerOverride(3, 3, s4.overrideRequired)
			assert(ok3of3 and req3of3 == 3, "3 contributors with 3 alive triggers override")
			local okSim, reqSim = ShiftLogic.canTriggerOverride(4, 4, s4.overrideRequired)
			assert(okSim and reqSim == 3, "simultaneous 4th contributor still passes cleanly")
		end,
	},
	{
		name = "multiplayer Escape partial extraction vs remaining survivor death",
		run = function()
			local base = {
				phase = "Escape",
				clockedInCount = 4,
				aliveCount = 3,
				escapedCount = 1,
				tasksCompleted = 4,
				tasksTarget = 4,
				evidenceFound = 3,
				evidenceTarget = 3,
				overrideComplete = true,
				timeRemaining = 300,
			}
			assert(ShiftLogic.computeNextPhase(base) == "Escape", "1 of 4 escaped waits for 3 alive")

			base.aliveCount = 2
			base.escapedCount = 2
			assert(ShiftLogic.computeNextPhase(base) == "Escape", "2 of 4 escaped waits for 2 alive")

			-- Remaining survivors die after 1 escaped -> Victory
			base.aliveCount = 0
			base.escapedCount = 1
			assert(ShiftLogic.computeNextPhase(base) == "Victory", "partial extraction with 0 alive -> Victory")

			-- All die in Escape with 0 escaped -> Failed
			base.aliveCount = 0
			base.escapedCount = 0
			assert(ShiftLogic.computeNextPhase(base) == "Failed", "wipe in Escape with 0 escaped -> Failed")
		end,
	},
	{
		name = "computeNextPhase timeout behavior handles escapedCount and active phases",
		run = function()
			for _, phase in ipairs({ "Routine", "Anomalies", "Investigation", "Lockdown", "Escape" }) do
				local timedOutFail = ShiftLogic.computeNextPhase({
					phase = phase,
					clockedInCount = 2,
					aliveCount = 2,
					escapedCount = 0,
					tasksCompleted = 2,
					tasksTarget = 4,
					evidenceFound = 1,
					evidenceTarget = 2,
					overrideComplete = phase == "Escape",
					timeRemaining = 0,
				})
				assert(timedOutFail == "Failed", phase .. " timeout with 0 escaped -> Failed")
			end

			local partialTimeoutWin = ShiftLogic.computeNextPhase({
				phase = "Escape",
				clockedInCount = 4,
				aliveCount = 2,
				escapedCount = 1,
				tasksCompleted = 4,
				tasksTarget = 4,
				evidenceFound = 3,
				evidenceTarget = 3,
				overrideComplete = true,
				timeRemaining = 0,
			})
			assert(partialTimeoutWin == "Victory", "Escape timeout with escapedCount > 0 -> Victory")

			local negativeTimeoutWin = ShiftLogic.computeNextPhase({
				phase = "Escape",
				clockedInCount = 2,
				aliveCount = 1,
				escapedCount = 1,
				tasksCompleted = 4,
				tasksTarget = 4,
				evidenceFound = 2,
				evidenceTarget = 2,
				overrideComplete = true,
				timeRemaining = -5,
			})
			assert(negativeTimeoutWin == "Victory", "negative timeRemaining with escapedCount > 0 -> Victory")

			local clockInTimeout = ShiftLogic.computeNextPhase({
				phase = "ClockIn",
				clockedInCount = 0,
				aliveCount = 2,
				escapedCount = 0,
				tasksCompleted = 0,
				tasksTarget = 4,
				evidenceFound = 0,
				evidenceTarget = 2,
				overrideComplete = false,
				timeRemaining = 0,
			})
			assert(clockInTimeout == "ClockIn", "ClockIn does not fail at timeRemaining == 0")

			for _, terminal in ipairs({ "Lobby", "Victory", "Failed" }) do
				local stayed = ShiftLogic.computeNextPhase({
					phase = terminal,
					clockedInCount = 0,
					aliveCount = 0,
					escapedCount = 0,
					tasksCompleted = 0,
					tasksTarget = 4,
					evidenceFound = 0,
					evidenceTarget = 2,
					overrideComplete = false,
					timeRemaining = 0,
				})
				assert(stayed == terminal, terminal .. " remains unchanged on timeout")
			end
		end,
	},
	{
		name = "MonetizationConfig enforces non-P2W 1-per-shift reinstatement cap and valid gift targets",
		run = function()
			assert(MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT == 1, "cap 1 per shift")
			assert(MonetizationConfig.canPurchaseReinstatement("Lockdown", false, false, 0) == true, "allow once")
			assert(MonetizationConfig.canPurchaseReinstatement("Lockdown", false, false, 1) == false, "block 2nd")
			assert(MonetizationConfig.canPurchaseReinstatement("Victory", false, false, 0) == false, "block Victory")
			assert(MonetizationConfig.canPurchaseReinstatement("Failed", false, false, 0) == false, "block Failed")
			assert(MonetizationConfig.canPurchaseReinstatement("Lockdown", true, false, 0) == false, "block alive")
			assert(MonetizationConfig.isValidGiftTarget(100, 200) == true, "valid gift")
			assert(MonetizationConfig.isValidGiftTarget(100, 100) == false, "block self gift")
			assert(MonetizationConfig.getModifierBonus({ "silent_corridors", "silent_corridors" }) == 0.2, "dedupe")
			assert(MonetizationConfig.getItemById("torch_standard_bakelite") ~= nil, "free base torch exists")
		end,
	},
	{
		name = "flashlight skins enforce non-P2W cosmetic-only invariants",
		run = function()
			local skins = MonetizationConfig.FLASHLIGHT_SKINS
			assert(type(skins) == "table" and #skins == 6, "expected 6 flashlight skins")

			local seenIds = {}
			local forbiddenStatKeys = { "range", "brightness", "angle", "battery" }
			for _, skin in ipairs(skins) do
				assert(type(skin.id) == "string" and #skin.id > 0, "skin id must be non-empty string")
				assert(not seenIds[skin.id], "duplicate flashlight skin id: " .. skin.id)
				seenIds[skin.id] = true

				local rgb = skin.paletteRgb
				assert(type(rgb) == "table" and #rgb == 3, "paletteRgb must have 3 channels for " .. skin.id)
				for c = 1, 3 do
					local channel = rgb[c]
					assert(
						type(channel) == "number" and channel == channel and channel >= 0 and channel <= 255,
						"paletteRgb channel out of 0..255 for " .. skin.id
					)
				end

				for _, statKey in ipairs(forbiddenStatKeys) do
					assert(skin[statKey] == nil, "gameplay stat key forbidden on flashlight skin: " .. statKey)
				end
			end

			local defaultTorch = MonetizationConfig.getItemById("torch_standard_bakelite")
			assert(defaultTorch ~= nil, "default torch_standard_bakelite must exist")
			assert(defaultTorch.robuxPrice == 0, "default torch robuxPrice must be 0")
			assert(defaultTorch.scripPrice == 0, "default torch scripPrice must be 0")
			assert(defaultTorch.isDefault == true, "default torch isDefault must be true")
		end,
	},
	{
		name = "MonetizationConfig enforces reinstatement eligibility, modifier caps, and gift target rules",
		run = function()
			local eligiblePhases = { "Routine", "Anomalies", "Investigation", "Lockdown", "Escape" }
			for _, phase in ipairs(eligiblePhases) do
				assert(
					MonetizationConfig.canPurchaseReinstatement(phase, false, false, 0) == true,
					phase .. " allows first reinstatement when captured"
				)
				assert(
					MonetizationConfig.canPurchaseReinstatement(phase, false, false, 1) == false,
					phase .. " blocks second reinstatement (1-per-shift cap)"
				)
				assert(
					MonetizationConfig.canPurchaseReinstatement(phase, true, false, 0) == false,
					phase .. " blocks reinstatement when alive"
				)
				assert(
					MonetizationConfig.canPurchaseReinstatement(phase, false, true, 0) == false,
					phase .. " blocks reinstatement when escaped"
				)
				assert(
					MonetizationConfig.canPurchaseReinstatement(phase, false, false, -1) == false,
					phase .. " rejects negative used count"
				)
				assert(
					MonetizationConfig.canPurchaseReinstatement(phase, false, false, 0 / 0) == false,
					phase .. " rejects NaN used count"
				)
			end

			for _, blockedPhase in ipairs({ "Lobby", "Victory", "Failed" }) do
				assert(
					MonetizationConfig.canPurchaseReinstatement(blockedPhase, false, false, 0) == false,
					blockedPhase .. " blocks reinstatement"
				)
			end

			local deduped = MonetizationConfig.getModifierBonus({ "silent_corridors", "silent_corridors" })
			assert(math.abs(deduped - 0.20) < 1e-6, "duplicate modifier IDs deduplicated")

			local summed = MonetizationConfig.getModifierBonus({
				"silent_corridors",
				"tighter_clock",
				"nonexistent_modifier",
			})
			assert(math.abs(summed - 0.45) < 1e-6, "modifier bonuses sum accurately and ignore unknown IDs")

			local allIds = {}
			for _, spec in ipairs(MonetizationConfig.SHIFT_MODIFIERS) do
				table.insert(allIds, spec.id)
			end
			table.insert(allIds, "strict_security")
			local capped = MonetizationConfig.getModifierBonus(allIds)
			assert(capped <= MonetizationConfig.MAX_MODIFIER_BONUS, "modifier bonus never exceeds MAX_MODIFIER_BONUS")
			assert(
				math.abs(capped - MonetizationConfig.MAX_MODIFIER_BONUS) < 1e-6,
				"all modifiers reach MAX_MODIFIER_BONUS cap"
			)

			assert(MonetizationConfig.isValidGiftTarget(100, 100) == false, "rejects self-gift")
			assert(MonetizationConfig.isValidGiftTarget(0, 200) == false, "rejects 0 sender")
			assert(MonetizationConfig.isValidGiftTarget(100, 0) == false, "rejects 0 recipient")
			assert(MonetizationConfig.isValidGiftTarget(-1, 200) == false, "rejects negative sender")
			assert(MonetizationConfig.isValidGiftTarget(100, -42) == false, "rejects negative recipient")
			assert(MonetizationConfig.isValidGiftTarget(0 / 0, 200) == false, "rejects NaN sender")
			assert(MonetizationConfig.isValidGiftTarget(100, 0 / 0) == false, "rejects NaN recipient")
			assert(MonetizationConfig.isValidGiftTarget(10.5, 200) == false, "rejects fractional sender")
			assert(MonetizationConfig.isValidGiftTarget(100, 200) == true, "accepts distinct positive integer targets")
		end,
	},
	{
		name = "StoryData defines 9 Founder Tenets, 15 Floor Directory entries, and required archive IDs",
		run = function()
			assert(
				type(StoryData.FOUNDER_TENETS) == "table" and #StoryData.FOUNDER_TENETS == 9,
				"FOUNDER_TENETS must contain 9 entries"
			)

			assert(
				type(StoryData.FLOOR_DIRECTORY) == "table" and #StoryData.FLOOR_DIRECTORY == 15,
				"FLOOR_DIRECTORY must contain 15 entries"
			)
			local expectedPlayable = {
				["FL 01"] = true,
				["FL 06"] = true,
				["FL 07"] = true,
			}
			local seenFloors = {}
			local playableCount = 0
			for _, entry in ipairs(StoryData.FLOOR_DIRECTORY) do
				local code = tostring(entry.code or entry.floor or entry.id or "")
				assert(#code > 0 and not seenFloors[code], "unique floor code required: " .. code)
				seenFloors[code] = true
				if entry.playable == true then
					playableCount += 1
					assert(expectedPlayable[code] == true, "unexpected playable floor: " .. code)
				end
			end
			for i = 1, 15 do
				local floorCode = string.format("FL %02d", i)
				assert(seenFloors[floorCode] == true, "missing floor directory code: " .. floorCode)
			end
			assert(playableCount == 3, "exactly 3 floors must be marked playable = true")

			assert(type(StoryData.ARCHIVE_ENTRIES) == "table", "ARCHIVE_ENTRIES table must exist")
			local archiveIds = {}
			for key, entry in pairs(StoryData.ARCHIVE_ENTRIES) do
				if type(key) == "string" then
					archiveIds[key] = true
				end
				if type(entry) == "table" and type(entry.id) == "string" then
					archiveIds[entry.id] = true
				end
			end
			local requiredArchiveIds = {
				"EV-01",
				"EV-02",
				"CARD-L2",
				"CARD-L3",
				"RECALL-01",
				"RECALL-02",
				"RECALL-03",
				"RECALL-04",
				"OBS-01",
				"OBS-02",
			}
			for _, id in ipairs(requiredArchiveIds) do
				assert(archiveIds[id] == true, "missing required archive entry: " .. id)
			end
		end,
	},
	{
		name = "ShiftLogic.computeShiftDuration applies tighter_clock and enforces 300s floor",
		run = function()
			assert(type(ShiftLogic.computeShiftDuration) == "function", "computeShiftDuration must be defined")
			assert(ShiftLogic.computeShiftDuration(1500, false) == 1500, "default shift duration is 1500")
			assert(ShiftLogic.computeShiftDuration(1500, true) == 1125, "tighter_clock scales 1500 to 1125")
			assert(ShiftLogic.computeShiftDuration(200, true) == 300, "tighter_clock never drops below 300")
			assert(ShiftLogic.computeShiftDuration(100, false) == 300, "low base duration clamped to 300")
		end,
	},
	{
		name = "DeadAirPuzzles RNG determinism and kind-mismatch guards",
		run = function()
			local a = DeadAirPuzzles.newRng(4242)
			local b = DeadAirPuzzles.newRng(4242)
			for _ = 1, 10 do
				assert(a:next() == b:next(), "seeded RNG must be deterministic")
			end
			local s = DeadAirPuzzles.create("SignalStack", 77)
			local badStep = DeadAirPuzzles.step("Polarity", s, 0.1)
			assert(badStep.status == "Failed" and badStep.reason == "state_kind_mismatch", "step mismatch guard")
			local badInput = DeadAirPuzzles.applyInput("VaultLock", s, "lock")
			assert(badInput.status == "Failed" and badInput.reason == "state_kind_mismatch", "input mismatch guard")
			local unknownStep = DeadAirPuzzles.step("NonExistent", s, 0.1)
			assert(unknownStep.status == "Failed" and unknownStep.reason == "unknown_kind", "unknown kind guard")
			assert(not DeadAirPuzzles.verifyCompletion("Polarity", s, "SS-00000000"), "verify mismatch rejected")
		end,
	},
	{
		name = "DeadAirPuzzles SignalStack create, step, invalid input, solve, reset, forged-token rejection",
		run = function()
			local state = DeadAirPuzzles.create("SignalStack", 101, {
				targetLayers = 4,
				initialWidth = 0.49,
				baseSpeed = 0.46,
				speedStep = 0.08,
			})
			assert(state.status == "Active" and state.layersLocked == 0, "initial SignalStack state")
			assert(DeadAirPuzzles.SignalStack.verifySolvable(state), "SignalStack must be solvable")
			local invalidDt = DeadAirPuzzles.step("SignalStack", state, 0)
			assert(not invalidDt.changed and invalidDt.reason == "invalid_dt", "zero dt rejected")
			local invalidDtNan = DeadAirPuzzles.step("SignalStack", state, 0 / 0)
			assert(not invalidDtNan.changed and invalidDtNan.reason == "invalid_dt", "NaN dt rejected")
			local invalidInput = DeadAirPuzzles.applyInput("SignalStack", state, "bogus")
			assert(not invalidInput.changed and invalidInput.reason == "invalid_input", "invalid input rejected")
			assert(not DeadAirPuzzles.verifyCompletion("SignalStack", state), "unsolved cannot verify")

			local prevPhase = state.phase
			local stepped = DeadAirPuzzles.step("SignalStack", state, 0.15)
			assert(stepped.changed and state.phase ~= prevPhase, "step advances SignalStack phase")

			for _ = 1, state.targetLayers do
				local waitSec = DeadAirPuzzles.SignalStack.getPerfectLockTime(state)
				assert(waitSec ~= nil, "perfect lock time available")
				if waitSec > 0 then
					DeadAirPuzzles.step("SignalStack", state, waitSec)
				end
				DeadAirPuzzles.applyInput("SignalStack", state, "lock")
			end
			assert(DeadAirPuzzles.isSolved(state), "SignalStack solved")
			assert(DeadAirPuzzles.verifyCompletion("SignalStack", state, state.completionToken), "real token accepted")
			assert(not DeadAirPuzzles.verifyCompletion("SignalStack", state, "SS-DEADBEEF"), "forged token rejected")
			assert(not DeadAirPuzzles.verifyCompletion("SignalStack", state, ""), "empty token rejected")

			local resetState = DeadAirPuzzles.reset("SignalStack", state)
			assert(resetState.status == "Active" and resetState.layersLocked == 0 and resetState.completionToken == nil)
		end,
	},
	{
		name = "DeadAirPuzzles Polarity create, step, flip, solve, boundary fail, forged-token rejection",
		run = function()
			local opts = { targetGates = 3, gravityAccel = 0.85, scrollSpeed = 0.36, minGapHeight = 0.6 }
			local state = DeadAirPuzzles.create("Polarity", 202, opts)
			assert(state.status == "Active" and DeadAirPuzzles.Polarity.verifySolvable(state), "Polarity solvable")
			assert(state.gravityPolarity == -1, "starts falling downward")
			DeadAirPuzzles.applyInput("Polarity", state, "flip")
			assert(state.gravityPolarity == 1, "flip toggles upward")
			local badInput = DeadAirPuzzles.applyInput("Polarity", state, "nope")
			assert(not badInput.changed and badInput.reason == "invalid_input", "invalid input rejected")

			for _ = 1, 1500 do
				if state.status ~= "Active" then
					break
				end
				local nextWall = nil
				for _, wall in ipairs(state.walls) do
					if not wall.passed then
						nextWall = wall
						break
					end
				end
				local targetY = if nextWall then nextWall.gapCenter else 0.5
				local polarity = if state.playerY < targetY - 0.02 then 1 else -1
				DeadAirPuzzles.applyInput("Polarity", state, { action = "setPolarity", polarity = polarity })
				DeadAirPuzzles.step("Polarity", state, state.fixedDt)
			end
			assert(DeadAirPuzzles.isSolved(state), "Polarity solved deterministically")
			assert(DeadAirPuzzles.verifyCompletion("Polarity", state, state.completionToken), "real token accepted")
			assert(not DeadAirPuzzles.verifyCompletion("Polarity", state, "PL-DEADBEEF"), "forged token rejected")

			local failState = DeadAirPuzzles.create("Polarity", 202, opts)
			for _ = 1, 200 do
				if failState.status ~= "Active" then
					break
				end
				DeadAirPuzzles.step("Polarity", failState, failState.fixedDt)
			end
			assert(failState.status == "Failed", "falling into floor fails Polarity")
			assert(not DeadAirPuzzles.verifyCompletion("Polarity", failState), "failed Polarity rejected")
		end,
	},
	{
		name = "DeadAirPuzzles WeightMerge create, invalid input, deterministic solve, replay, forged-token rejection",
		run = function()
			local opts = { targetWeight = 8 }
			local initial = DeadAirPuzzles.create("WeightMerge", 303, opts)
			assert(initial.status == "Active" and initial.traySize == 6, "initial WeightMerge")
			local unchanged = DeadAirPuzzles.step("WeightMerge", initial, 0.25)
			assert(not unchanged.changed, "WeightMerge step is no-op")
			local bad = DeadAirPuzzles.applyInput("WeightMerge", initial, "up")
			assert(not bad.changed and bad.reason == "invalid_input", "invalid direction rejected")

			local solved = solveWeightMergeDeterministic(303, opts)
			assert(DeadAirPuzzles.isSolved(solved), "WeightMerge solved deterministically")
			assert(DeadAirPuzzles.verifyCompletion("WeightMerge", solved, solved.completionToken), "real token ok")
			assert(not DeadAirPuzzles.verifyCompletion("WeightMerge", solved, "WM-DEADBEEF"), "forged token rejected")

			local replayed = DeadAirPuzzles.WeightMerge.replay(303, solved.moveHistory, opts)
			assert(replayed.status == "Solved" and replayed.completionToken == solved.completionToken, "replay matches")
		end,
	},
	{
		name = "DeadAirPuzzles EchoPattern preview gating, wrong-symbol retry, solve, forged-token rejection",
		run = function()
			local state = DeadAirPuzzles.create("EchoPattern", 404, { roundLengths = { 3, 4 }, symbolDuration = 0.5 })
			assert(state.phase == "Preview", "starts in Preview")
			local blocked = DeadAirPuzzles.applyInput("EchoPattern", state, 1)
			assert(not blocked.changed and blocked.reason == "preview_active", "input blocked during Preview")

			DeadAirPuzzles.step("EchoPattern", state, 2.0)
			assert(state.phase == "Input", "advances to Input after Preview")
			local bad = DeadAirPuzzles.applyInput("EchoPattern", state, 99)
			assert(not bad.changed and bad.reason == "invalid_input", "invalid symbol rejected")

			local round1 = DeadAirPuzzles.EchoPattern.getCurrentRound(state)
			local wrongId = (round1[1].id % 4) + 1
			local retryRes = DeadAirPuzzles.applyInput("EchoPattern", state, wrongId)
			assert(
				retryRes.status == "Active" and retryRes.reason == "wrong_symbol",
				"wrong symbol triggers fair retry"
			)
			assert(state.mistakes == 1 and state.phase == "Preview", "mistake counted and returns to Preview")

			while state.status == "Active" do
				if state.phase == "Preview" then
					DeadAirPuzzles.step("EchoPattern", state, 5.0)
				else
					local curRound = DeadAirPuzzles.EchoPattern.getCurrentRound(state)
					local expected = curRound[state.inputIndex]
					DeadAirPuzzles.applyInput("EchoPattern", state, expected.id)
				end
			end
			assert(DeadAirPuzzles.isSolved(state), "EchoPattern solved")
			assert(DeadAirPuzzles.verifyCompletion("EchoPattern", state, state.completionToken), "real token ok")
			assert(not DeadAirPuzzles.verifyCompletion("EchoPattern", state, "EP-DEADBEEF"), "forged token rejected")
		end,
	},
	{
		name = "DeadAirPuzzles VaultLock create, miss slip recovery, solve, forged-token rejection",
		run = function()
			local state = DeadAirPuzzles.create("VaultLock", 505)
			assert(state.status == "Active" and #state.notches == 3 and state.notchIndex == 1, "initial VaultLock")
			local readout = DeadAirPuzzles.VaultLock.getReadout(state)
			assert(readout.notchCount == 3 and readout.targetMax > readout.targetMin, "valid arc readout")
			local bad = DeadAirPuzzles.applyInput("VaultLock", state, "turn")
			assert(not bad.changed and bad.reason == "invalid_input", "invalid input rejected")

			-- Force a miss at position 0 (targetMin >= 0.07)
			state.phase = 0
			state.visualPosition = 0
			local miss = DeadAirPuzzles.applyInput("VaultLock", state, "lock")
			assert(miss.status == "Active" and miss.reason == "missed_notch" and state.slips == 1, "slip recorded")
			assert(state.notchIndex == 1, "stays on notch 1")

			for _ = 1, #state.notches do
				local waitSec = DeadAirPuzzles.VaultLock.getPerfectLockTime(state)
				assert(waitSec ~= nil, "VaultLock perfect lock time available")
				if waitSec > 0 then
					DeadAirPuzzles.step("VaultLock", state, waitSec)
				end
				DeadAirPuzzles.applyInput("VaultLock", state, "lock")
			end
			assert(DeadAirPuzzles.isSolved(state), "VaultLock solved")
			assert(DeadAirPuzzles.verifyCompletion("VaultLock", state, state.completionToken), "real token accepted")
			assert(not DeadAirPuzzles.verifyCompletion("VaultLock", state, "VL-DEADBEEF"), "forged token rejected")
		end,
	},
	{
		name = "DeadAirPuzzles OperatorSync timestamp validation, desync, field conditions, solve, forged-token rejection",
		run = function()
			local state = DeadAirPuzzles.create("OperatorSync", 606, { syncTolerance = 0.35 })
			assert(state.status == "Active" and state.sectorCount == 4, "initial OperatorSync")
			local badType = DeadAirPuzzles.applyInput("OperatorSync", state, "invalid", 10.0)
			assert(badType.reason == "invalid_input", "non-table rejected")
			local badSector = DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sector", sector = 9 }, 10.0)
			assert(badSector.reason == "invalid_sector", "out-of-range sector rejected")
			local badBtn = DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 3 }, 10.0)
			assert(badBtn.reason == "invalid_button", "invalid button rejected")

			-- Stale / future / NaN timestamps rejected
			local stale =
				DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 5.0 }, 10.0)
			local future = DeadAirPuzzles.applyInput(
				"OperatorSync",
				state,
				{ action = "sync", button = 1, timestamp = 12.0 },
				10.0
			)
			local nanTs = DeadAirPuzzles.applyInput(
				"OperatorSync",
				state,
				{ action = "sync", button = 1, timestamp = 0 / 0 },
				10.0
			)
			assert(
				stale.reason == "bad_timestamp" and future.reason == "bad_timestamp" and nanTs.reason == "bad_timestamp"
			)
			assert(state.rejectedTimestamps == 3, "rejected timestamps counted")

			-- Tolerance exceeded -> desync
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 10.0 }, 10.0)
			local replay = DeadAirPuzzles.applyInput(
				"OperatorSync",
				state,
				{ action = "sync", button = 1, timestamp = 10.0 },
				10.1
			)
			assert(replay.reason == "replayed_timestamp", "replayed timestamp rejected")
			local desync = DeadAirPuzzles.applyInput(
				"OperatorSync",
				state,
				{ action = "sync", button = 2, timestamp = 10.8 },
				10.8
			)
			assert(desync.reason == "tolerance_exceeded", "desync detected")

			local t = 12.0
			for i = 1, 4 do
				DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sector", sector = i }, t)
				DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = t }, t)
				t += 0.1
				DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 2, timestamp = t }, t)
				local fc = DeadAirPuzzles.OperatorSync.getFieldConditions(state)
				assert(fc.unlockedSectors[i] == true and math.abs(fc.fieldPowerBoost - i / 4) < 1e-6)
				t += 0.5
			end
			assert(DeadAirPuzzles.isSolved(state), "OperatorSync solved")
			assert(DeadAirPuzzles.verifyCompletion("OperatorSync", state, state.completionToken), "real token ok")
			assert(not DeadAirPuzzles.verifyCompletion("OperatorSync", state, "OS-DEADBEEF"), "forged token rejected")
		end,
	},
	{
		name = "DeadAirPuzzles FieldCable clue export, wrong link, solve, already_locked, forged-token rejection",
		run = function()
			local state = DeadAirPuzzles.create("FieldCable", 707)
			assert(state.status == "Active" and DeadAirPuzzles.FieldCable.verifySolvable(state), "FieldCable solvable")
			local clue = DeadAirPuzzles.FieldCable.getOperatorClue(state)
			assert(#clue.pairs == 4 and #clue.lines == 4 and #clue.summary > 0, "clue exported")
			local bad = DeadAirPuzzles.applyInput("FieldCable", state, "Z->A")
			assert(not bad.changed and bad.reason == "invalid_input", "invalid port rejected")

			local firstPair = clue.pairs[1]
			local wrongTo = if firstPair.to == "A" then "B" else "A"
			local wrong = DeadAirPuzzles.applyInput("FieldCable", state, { from = firstPair.from, to = wrongTo })
			assert(wrong.reason == "wrong_link" and state.errorCount == 1, "wrong link counted")

			for i, pair in ipairs(clue.pairs) do
				DeadAirPuzzles.applyInput("FieldCable", state, { from = pair.from, to = pair.to })
				if i == 1 then
					local dup = DeadAirPuzzles.applyInput("FieldCable", state, { from = pair.from, to = pair.to })
					assert(dup.reason == "already_locked", "locked port rejects relink")
				end
			end
			assert(DeadAirPuzzles.isSolved(state), "FieldCable solved")
			assert(DeadAirPuzzles.verifyCompletion("FieldCable", state, state.completionToken), "real token accepted")
			assert(not DeadAirPuzzles.verifyCompletion("FieldCable", state, "FC-DEADBEEF"), "forged token rejected")
		end,
	},
	{
		name = "DeadAirPuzzles MemoryRelease preview gate, window expiry retry, wrong retry, solve, forged-token rejection",
		run = function()
			local state = DeadAirPuzzles.create("MemoryRelease", 808, {
				sequenceLength = 4,
				previewDuration = 1.0,
				responseWindow = 5.0,
			})
			assert(state.phase == "Preview" and state.attempt == 1, "initial MemoryRelease")
			local blocked = DeadAirPuzzles.applyInput("MemoryRelease", state, 1)
			assert(blocked.reason == "preview_active", "blocked during preview")

			DeadAirPuzzles.step("MemoryRelease", state, 1.0)
			assert(state.phase == "Input", "window opens after preview")
			local expired = DeadAirPuzzles.step("MemoryRelease", state, 5.5)
			assert(expired.reason == "window_expired" and state.attempt == 2 and state.phase == "Preview")

			DeadAirPuzzles.step("MemoryRelease", state, 1.0)
			local wrongCode = (state.sequence[1] % 4) + 1
			local wrongRes = DeadAirPuzzles.applyInput("MemoryRelease", state, wrongCode)
			assert(wrongRes.reason == "wrong_code" and state.attempt == 3 and state.phase == "Preview")

			local bad = DeadAirPuzzles.applyInput("MemoryRelease", state, 9)
			assert(bad.reason == "preview_active" or bad.reason == "invalid_input")
			DeadAirPuzzles.step("MemoryRelease", state, 1.0)
			local badInput = DeadAirPuzzles.applyInput("MemoryRelease", state, 9)
			assert(badInput.reason == "invalid_input", "out-of-range code rejected")

			for _, code in ipairs(state.sequence) do
				DeadAirPuzzles.applyInput("MemoryRelease", state, code)
			end
			assert(DeadAirPuzzles.isSolved(state), "MemoryRelease solved")
			assert(DeadAirPuzzles.verifyCompletion("MemoryRelease", state, state.completionToken), "real token ok")
			assert(not DeadAirPuzzles.verifyCompletion("MemoryRelease", state, "MR-DEADBEEF"), "forged token rejected")
		end,
	},
	{
		name = "NightConsole lifecycle, 8-channel mapping, reservation lock/release, view redaction, invalid session rejection",
		run = function()
			local Console = loadNightConsoleForLune()
			local coop = DeadAirCoopRecovery.createContext({
				clock = function()
					return 100
				end,
			})
			local p1, p2 = { Name = "P1" }, { Name = "P2" }
			DeadAirCoopRecovery.startRound(coop, { 101, 102 }, "Quota")
			local round = { coop = coop, ids = { [p1] = 101, [p2] = 102 }, sessions = {} }
			local sent = {}
			local wire = {
				FireClient = function(_self, player, action, payload)
					table.insert(sent, { player = player, action = action, payload = payload })
				end,
			}

			local expectedKinds = {
				Stack = "SignalStack",
				Float = "Polarity",
				Merge = "WeightMerge",
				Echo = "EchoPattern",
				Meter = "VaultLock",
				Pulse = "OperatorSync",
				Pairs = "FieldCable",
				Memory = "MemoryRelease",
			}
			for i, kind in ipairs({ "Stack", "Float", "Merge", "Echo", "Meter", "Pulse", "Pairs", "Memory" }) do
				local station = "CRT" .. tostring(i)
				local g = Console.start(round, p1, station, kind, 100 + i)
				assert(g ~= nil, "start succeeded for " .. kind)
				assert(g.state.kind == expectedKinds[kind], "mapped kind for " .. kind)

				-- Duplicate reservation by second player on same station/channel must fail
				assert(Console.start(round, p2, station, kind, 100 + i) == nil, "locked station rejects p2")

				-- View must strip completionToken and moveHistory, and include cursor only for OperatorSync
				Console.view(wire, p1, g, 100 + i)
				local last = sent[#sent]
				assert(last.action == "game" and last.payload.id == g.id and last.payload.kind == kind)
				assert(last.payload.state.completionToken == nil, "completionToken redacted in view")
				assert(last.payload.state.moveHistory == nil, "moveHistory redacted in view")
				if kind == "Pulse" then
					assert(last.payload.state.cursor == 1, "OperatorSync view exposes cursor")
				end

				-- Invalid session ID rejected by Recovery.validateAction
				local okBad, errBad = DeadAirCoopRecovery.validateAction(coop, {
					userId = 101,
					action = "console",
					stationId = station,
					channelId = kind,
					sessionId = "forged-session",
					now = 110 + i,
				})
				assert(not okBad and errBad == "session_mismatch", "invalid session rejected")

				-- Valid key handling smoke check
				if kind == "Pulse" then
					Console.update(g, g.nextTick + 0.05, 4)
					assert(g.cursor == 2, "key 4 advances OperatorSync cursor")
					Console.update(g, g.nextTick + 0.05, 3)
				elseif kind == "Pairs" then
					local clueTarget = g.state.solution[g.state.ports[1]]
					local keyIdx = table.find(g.state.ports, clueTarget)
					Console.update(g, g.nextTick + 0.05, keyIdx)
					assert(g.state.lockedCount == 1, "FieldCable key locked first pair")
				elseif kind == "Float" then
					local prevPol = g.state.gravityPolarity
					Console.update(g, g.nextTick + 0.05, 1)
					assert(g.state.gravityPolarity == -prevPol, "Polarity key flips gravity")
				else
					Console.update(g, g.nextTick + 0.05, 1)
				end

				assert(DeadAirCoopRecovery.releaseStation(coop, 101, station), "release frees station")
				round.sessions[p1] = nil
			end

			-- After release, p2 can reserve CRT1 / Stack
			local g2 = Console.start(round, p2, "CRT1", "Stack", 200)
			assert(g2 ~= nil, "released station available to p2")
		end,
	},
	{
		name = "DeadAirCoopRecovery 1P-4P start, reservations, item drop/pickup distance, reassignment, phase cleanup",
		run = function()
			-- 1P solo dual access
			local c1 = DeadAirCoopRecovery.createContext()
			DeadAirCoopRecovery.startRound(c1, { 1 }, "Lift")
			assert(c1.soloDualAccess == true and DeadAirCoopRecovery.hasRole(c1, 1, "Operator"))
			assert(DeadAirCoopRecovery.hasRole(c1, 1, "BreakerRunner"))

			-- 2P, 3P, 4P + cap at 4
			local c4 = DeadAirCoopRecovery.createContext()
			DeadAirCoopRecovery.startRound(c4, { 11, 12, 13, 14, 15 }, "Quota")
			assert(#c4.memberOrder == 4, "crew capped at 4")
			local canJoin, joinErr = DeadAirCoopRecovery.canJoinActiveRound(c4, 15)
			assert(not canJoin and joinErr == "round_in_progress", "no mid-round join")
			assert(c4.roleAssignments.Operator == 11 and c4.roleAssignments.Field == 12)
			assert(c4.roleAssignments.TraceReader == 13 and c4.roleAssignments.BreakerRunner == 14)

			-- Reservation locks & phase-change cleanup
			local ok1 = DeadAirCoopRecovery.reserveStation(c4, 11, "CRT1", "Stack", "s1", 10)
			assert(ok1, "p1 reserves CRT1/Stack")
			local okDupStation, errS = DeadAirCoopRecovery.reserveStation(c4, 12, "CRT1", "Float", "s2", 10)
			assert(not okDupStation and errS == "station_reserved", "station lock enforced")
			local okDupChan, errC = DeadAirCoopRecovery.reserveStation(c4, 12, "CRT2", "Stack", "s2", 10)
			assert(not okDupChan and errC == "channel_reserved", "channel lock enforced")
			local okMulti, errM = DeadAirCoopRecovery.reserveStation(c4, 11, "CRT2", "Float", "s1b", 10)
			assert(not okMulti and errM == "player_has_station", "single station per player")
			assert(not DeadAirCoopRecovery.releaseStation(c4, 12, "CRT1"), "non-owner cannot release")

			-- Phase change releases reservations and clears exit/elevator flags
			DeadAirCoopRecovery.markExitReached(c4, 11, true)
			DeadAirCoopRecovery.markElevatorReady(c4, 12, true)
			local phaseDirs = DeadAirCoopRecovery.onPhaseChange(c4, "Printer")
			assert(c4.step == "Printer" and hasDirective(phaseDirs, "ReleaseReservations"))
			assert(next(c4.stationLocks) == nil and next(c4.channelLocks) == nil)
			assert(next(c4.checkedExit) == nil and next(c4.elevatorReady) == nil)

			-- Item grant, drop on death, { X, Y, Z } pickup distance, operator reassignment
			assert(DeadAirCoopRecovery.grantItem(c4, 11, "FuseKey", 20))
			DeadAirCoopRecovery.setPlayerPosition(c4, 11, makeVec3(2, 3, 2))
			local lostDirs = DeadAirCoopRecovery.onPlayerLost(c4, 11, "Death", 25)
			assert(hasDirective(lostDirs, "MarkDead"), "MarkDead emitted")
			assert(
				hasDirective(lostDirs, "DropItem", function(d)
					return d.itemName == "FuseKey"
				end),
				"DropItem emitted on death"
			)
			assert(hasDirective(lostDirs, "ReassignOperator"), "ReassignOperator emitted when Operator dies")
			assert(c4.operatorUserId ~= nil and c4.operatorUserId ~= 11, "new Operator assigned")

			local okFar, errFar = DeadAirCoopRecovery.claimPickup(c4, 12, "FuseKey", makeVec3(50, 3, 50), 9, 26)
			assert(not okFar and errFar == "out_of_range", "out-of-range pickup rejected")
			local okNear = DeadAirCoopRecovery.claimPickup(c4, 12, "FuseKey", makeVec3(4, 3, 2), 9, 26)
			assert(okNear, "in-range pickup claimed")
			local okAgain, errAgain = DeadAirCoopRecovery.claimPickup(c4, 13, "FuseKey", makeVec3(4, 3, 2), 9, 26)
			assert(not okAgain and errAgain == "already_claimed", "duplicate pickup rejected")

			-- Out-of-bounds disconnect drop clamps to safe socket & rescue timeout works
			DeadAirCoopRecovery.setPlayerPosition(c4, 12, makeVec3(999, -999, 999))
			DeadAirCoopRecovery.onPlayerLost(c4, 12, "Disconnect", 30)
			assert(c4.disconnected[12] == true and c4.items.FuseKey.dropped == true)
			assert(c4.items.FuseKey.socketId == "Recovery.B2", "negative Y clamps to Recovery.B2")
			local rescueDirs = DeadAirCoopRecovery.checkRescueTimeout(c4, 30 + c4.rescueAfterSec)
			assert(
				hasDirective(rescueDirs, "RescueItem", function(d)
					return d.itemName == "FuseKey"
				end),
				"rescue timeout recovers dropped item"
			)

			-- Remaining players lost -> soloDualAccess on last survivor -> RoundLost on wipe
			DeadAirCoopRecovery.onPlayerLost(c4, 13, "Disconnect", 60)
			assert(c4.soloDualAccess == true and c4.operatorUserId == 14, "last survivor gets solo dual access")
			local wipeDirs = DeadAirCoopRecovery.onPlayerLost(c4, 14, "Death", 61)
			assert(hasDirective(wipeDirs, "RoundLost") and c4.ending == true, "wipe emits RoundLost")

			-- validateAction security checks
			local sec = DeadAirCoopRecovery.createContext()
			DeadAirCoopRecovery.startRound(sec, { 21, 22 }, "Quota")
			assert(DeadAirCoopRecovery.validateAction(sec, {
				userId = 21,
				action = "ping",
				expectedStep = "Quota",
				playerPosition = makeVec3(0, 3, 0),
				targetPosition = makeVec3(4, 3, 0),
				maxDistance = 100,
				now = 10.0,
			}))
			local okSpam, errSpam = DeadAirCoopRecovery.validateAction(sec, {
				userId = 21,
				action = "ping",
				now = 10.01,
			})
			assert(not okSpam and errSpam == "rate_limited", "rate limit enforced")
			local okWide, errWide = DeadAirCoopRecovery.validateAction(sec, {
				userId = 21,
				action = "ping",
				playerPosition = makeVec3(0, 3, 0),
				targetPosition = makeVec3(20, 3, 0),
				maxDistance = 50,
				now = 11.0,
			})
			assert(not okWide and errWide == "out_of_range", "caller cannot widen maxDistance")
		end,
	},
	{
		name = "CraneBehavior FSM transitions, LOS/hearing/capture cooldowns, stuck recovery, B2 worker hysteresis",
		run = function()
			local patrol = {
				CraneBehavior.vec3(0, 0, 0),
				CraneBehavior.vec3(0, 0, 30),
			}
			local mem = CraneBehavior.create("OfficeRoutine", patrol, 0)
			assert(mem.state == "OfficeRoutine", "initial state")

			-- Untrusted VoiceHint radius clamp + cooldown + negative Y B2 hearing
			local heardVh, loudVh = CraneBehavior.registerNoise(mem, CraneBehavior.vec3(0, 0, 0), {
				source = "VoiceHint",
				pos = CraneBehavior.vec3(0, -19, 0),
				baseRadius = 200,
				isClientVoiceHint = true,
				userId = 1,
			}, 1.0)
			assert(not heardVh and loudVh == 0, "clamped VoiceHint > 18 studs is inaudible")
			local heardB2, loudB2 = CraneBehavior.registerNoise(mem, CraneBehavior.vec3(0, -19, 0), {
				source = "Drawer",
				pos = CraneBehavior.vec3(0, -19, 5),
				baseRadius = 28,
			}, 2.0)
			assert(
				heardB2 and loudB2 > 0.5 and mem.state == "InvestigatingNoise",
				"B2 noise transitions to InvestigatingNoise"
			)

			-- LOS gate blocks vision behind walls
			local seenWall = CraneBehavior.canSee(
				CraneBehavior.vec3(0, 0, 0),
				CraneBehavior.vec3(0, 0, 1),
				CraneBehavior.vec3(0, 0, 5),
				false,
				"Stand"
			)
			assert(not seenWall, "hasLos=false blocks vision")

			-- Escalate Observing -> Suspicious -> Questioning -> Pursuing -> Capturing
			-- Start suspicion fresh at distance 22 so gain=28/s steps cleanly through each dwell window.
			mem.suspicion = 0
			local obsBase = {
				pos = CraneBehavior.vec3(0, 0, 0),
				forward = CraneBehavior.vec3(0, 0, 1),
				roomId = "MainOffice",
				players = {
					{
						userId = 1,
						pos = CraneBehavior.vec3(0, 0, 22),
						alive = true,
						hasLos = true,
						posture = "Stand",
					},
				},
			}
			local t = 2.5
			local sawObserving, sawSuspicious, sawQuestioning, sawPursuing, sawCapturing =
				false, false, false, false, false
			for _ = 1, 60 do
				if mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_QUESTIONING then
					obsBase.players[1].pos = CraneBehavior.vec3(0, 0, 10)
				end
				local _, evts = CraneBehavior.step(mem, obsBase, 0.1, t)
				if mem.state == "Observing" then
					sawObserving = true
				elseif mem.state == "Suspicious" then
					sawSuspicious = true
				elseif mem.state == "Questioning" then
					sawQuestioning = true
				elseif mem.state == "Pursuing" then
					sawPursuing = true
				end
				t += 0.1
				if sawPursuing then
					break
				end
				assert(evts ~= nil)
			end
			assert(sawObserving and sawSuspicious and sawQuestioning and sawPursuing, "visual escalation states hit")

			-- Close in for capture & verify cooldown
			obsBase.players[1].pos = CraneBehavior.vec3(0, 0, 3)
			local _, capEvts = CraneBehavior.step(mem, obsBase, 0.1, t)
			sawCapturing = mem.state == "Capturing"
			assert(sawCapturing, "enters Capturing within 4.2 studs + LOS")
			local emittedCap = false
			for _, e in ipairs(capEvts) do
				if e.type == "CraneCaptureRequested" then
					emittedCap = true
				end
			end
			assert(emittedCap, "CraneCaptureRequested emitted")

			-- Hold expires -> Searching (no immediate re-capture because of cooldown)
			t += CraneBehavior.CONFIG.CAPTURE_HOLD_SEC + 0.1
			CraneBehavior.step(mem, {
				pos = CraneBehavior.vec3(0, 0, 0),
				forward = CraneBehavior.vec3(0, 0, 1),
				roomId = "MainOffice",
				players = {},
			}, 0.1, t)
			assert(mem.state == "Searching", "Capturing yields to Searching")
			-- Verify Searching expires cleanly to ReturningToPatrol -> OfficeRoutine when player is gone
			mem.suspicion = 0
			mem.searchExpiresAt = t + 1.0
			t += 1.1
			CraneBehavior.step(mem, {
				pos = CraneBehavior.vec3(0, 0, 10),
				forward = CraneBehavior.vec3(0, 0, 1),
				roomId = "MainOffice",
				players = {},
			}, 0.1, t)
			assert(mem.state == "ReturningToPatrol", "Searching expires to ReturningToPatrol")
			t += 0.5
			CraneBehavior.step(mem, {
				pos = CraneBehavior.vec3(0, 0, 0),
				forward = CraneBehavior.vec3(0, 0, 1),
				roomId = "MainOffice",
				players = {},
			}, 0.1, t)
			assert(mem.state == "OfficeRoutine", "arrival returns to OfficeRoutine")

			-- Verify capture cooldown prevents instant re-capture even at high suspicion & LOS
			mem.state = "Pursuing"
			mem.suspicion = CraneBehavior.CONFIG.SUSPICION_MAX
			obsBase.players[1].pos = CraneBehavior.vec3(0, 0, 3)
			CraneBehavior.step(mem, obsBase, 0.1, t)
			assert(mem.state ~= "Capturing", "capture cooldown prevents instant re-capture")

			-- Stuck recovery: InvestigatingNoise -> Searching -> ReturningToPatrol
			local stuckMem = CraneBehavior.create("InvestigatingNoise", patrol, 0)
			stuckMem.lastHeardPos = CraneBehavior.vec3(0, 0, 40)
			local goal = CraneBehavior.vec3(0, 0, 40)
			CraneBehavior.updateStuckDetector(stuckMem, CraneBehavior.vec3(0, 0, 0), goal, 0)
			local s1, skip1, rec1 =
				CraneBehavior.updateStuckDetector(stuckMem, CraneBehavior.vec3(0, 0, 0.1), goal, 2.1)
			assert(s1 and skip1 and not rec1, "first stuck retry skips waypoint")
			local s2, skip2, rec2 =
				CraneBehavior.updateStuckDetector(stuckMem, CraneBehavior.vec3(0, 0, 0.2), goal, 4.2)
			assert(
				s2 and skip2 and rec2 and stuckMem.state == "Searching",
				"second stuck retry transitions to Searching"
			)

			-- B2 WorkerAttentionState hysteresis
			local wState = CraneBehavior.createWorkerAttentionState("DeskWorkerA", CraneBehavior.vec3(0, 0, 1))
			local wPos = CraneBehavior.vec3(0, -19, 0)
			assert(wState.isTyping == true and wState.targetUserId == nil, "worker starts typing")
			local _, enterEvts = CraneBehavior.updateWorkerAttention(wState, wPos, {
				{ userId = 1, pos = CraneBehavior.vec3(0, -19, 7.5), alive = true },
			}, 10)
			assert(
				wState.targetUserId == 1 and not wState.isTyping and #enterEvts == 2,
				"worker locks onto entering player"
			)
			CraneBehavior.updateWorkerAttention(wState, wPos, {
				{ userId = 1, pos = CraneBehavior.vec3(0, -19, 8.2), alive = true },
				{ userId = 2, pos = CraneBehavior.vec3(0, -19, 8.0), alive = true },
			}, 11)
			assert(wState.targetUserId == 1, "hysteresis retains current target inside exitRange without >0.35 margin")
			CraneBehavior.updateWorkerAttention(wState, wPos, {
				{ userId = 1, pos = CraneBehavior.vec3(0, -19, 8.2), alive = true },
				{ userId = 2, pos = CraneBehavior.vec3(0, -19, 6.0), alive = true },
			}, 12)
			assert(wState.targetUserId == 2, "strictly closer player steals worker focus")
			CraneBehavior.updateWorkerAttention(wState, wPos, {
				{ userId = 2, pos = CraneBehavior.vec3(0, -19, 10.0), alive = true },
			}, 13)
			assert(wState.targetUserId == nil and wState.isTyping == true, "worker resumes typing beyond exitRange")
		end,
	},
	{
		name = "DialogueCueRegistry phase alignment (Mail/Briefing), cue ownership/dedup, and 8-zone acoustics",
		run = function()
			-- Beat phase order covers Mail -> Printer -> Bin -> Briefing -> Transfer -> Drawer
			local phaseToBeat = {}
			for _, beat in ipairs(DialogueCueRegistry.BEATS) do
				for _, phaseName in ipairs(beat.phases) do
					phaseToBeat[phaseName] = beat.beatNumber
				end
			end
			for _, required in ipairs({ "Mail", "Printer", "Bin", "Briefing", "Transfer", "Drawer" }) do
				assert(phaseToBeat[required] ~= nil, "missing beat phase in DialogueCueRegistry: " .. required)
			end
			assert(phaseToBeat.Mail <= phaseToBeat.Printer, "Mail must not follow Printer")
			assert(phaseToBeat.Printer <= phaseToBeat.Bin, "Printer must not follow Bin")
			assert(phaseToBeat.Bin <= phaseToBeat.Briefing, "Bin must not follow Briefing")
			assert(phaseToBeat.Briefing <= phaseToBeat.Transfer, "Briefing must not follow Transfer")
			assert(phaseToBeat.Transfer <= phaseToBeat.Drawer, "Transfer must not follow Drawer")

			-- Canonical cue ownership
			assert(DialogueCueRegistry.getCue("pa.lift_arrival").owner == "DeadAir")
			assert(DialogueCueRegistry.getCue("ben.coffee_intro").owner == "DeadAir")
			assert(DialogueCueRegistry.getCue("pa.transfer_notice").owner == "DeadAir")
			assert(DialogueCueRegistry.getCue("crane.transfer_barge_in").owner == "EnemyAIService")

			-- Dedup & priority preemption
			local played = {}
			assert(not DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Level 06", 10.0, 4.0))
			assert(DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Other", 11.0, 4.0))
			assert(DialogueCueRegistry.shouldSuppressDuplicate(played, "other.cue", "  level   06 ", 12.0, 4.0))
			assert(not DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Level 06", 15.0, 4.0))
			assert(DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Level 06", 0 / 0, 4.0))
			assert(DialogueCueRegistry.shouldCancelActive(2, 4) == true)
			assert(DialogueCueRegistry.shouldCancelActive(4, 2) == false)
			assert(DialogueCueRegistry.shouldCancelActive(3, 3) == false)

			-- All 8 acoustic zones + unknown fallback
			local zones = {
				"Atrium",
				"Elevator",
				"MainOffice",
				"ArchiveRoom",
				"ExecutiveOffice",
				"Stairwell",
				"B2Hall",
				"EscapeTunnel",
			}
			for _, zoneId in ipairs(zones) do
				local preset = DialogueCueRegistry.getZoneAcoustics(zoneId)
				assert(preset.zoneId == zoneId, "zone preset matches " .. zoneId)
				assert(preset.decayTime > 0 and preset.highCutHz > 0 and preset.volumeScale > 0)
				assert(preset.attenuation[0] ~= nil, "attenuation curve starts at 0 for " .. zoneId)
			end
			local fallback = DialogueCueRegistry.getZoneAcoustics("UnknownZone")
			assert(fallback.zoneId == "MainOffice", "unknown zone falls back to MainOffice")
			assert(
				DialogueCueRegistry.getZoneAcoustics(nil).zoneId == "MainOffice",
				"nil zone falls back to MainOffice"
			)
		end,
	},
}

for _, testCase in ipairs(tests) do
	testCase.run()
	print("[PASS] " .. testCase.name)
end

print(string.format("[SUMMARY] %d run, %d passed, 0 failed", #tests, #tests))
