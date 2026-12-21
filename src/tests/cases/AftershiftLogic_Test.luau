--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ServerServices = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local Constants = require(Shared:WaitForChild("Constants"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local StoryData = require(Shared:WaitForChild("StoryData"))
local Validate = require(Shared:WaitForChild("Validate"))
local DeadAirPuzzles: any = require(Shared:WaitForChild("DeadAirPuzzles"))
local DialogueCueRegistry: any = require(Shared:WaitForChild("DialogueCueRegistry"))
local DeadAirCoopRecovery: any = require(ServerServices:WaitForChild("DeadAirCoopRecovery"))
local NightConsole: any = require(ServerServices:WaitForChild("NightConsole"))
local CraneBehavior: any = require(ServerServices:WaitForChild("CraneBehavior"))

local function makeVec3(x: number, y: number, z: number): { X: number, Y: number, Z: number }
	return { X = x, Y = y, Z = z }
end

local function hasDirective(directives: { any }, kind: string, predicate: ((any) -> boolean)?): boolean
	for _, d in ipairs(directives) do
		if d.kind == kind and (predicate == nil or predicate(d)) then
			return true
		end
	end
	return false
end

local function solveWeightMergeDeterministic(seed: number, opts: { [string]: any }): any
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

return function(t: any)
	t.test("shift phases progress from ClockIn to Victory", function()
		local p1 = ShiftLogic.computeNextPhase({
			phase = "ClockIn",
			clockedInCount = 1,
			aliveCount = 1,
			escapedCount = 0,
			tasksCompleted = 0,
			tasksTarget = 4,
			evidenceFound = 0,
			evidenceTarget = 2,
			overrideComplete = false,
			timeRemaining = 400,
		})
		t.expect.equal(p1, "Routine")

		local p2 = ShiftLogic.computeNextPhase({
			phase = "Routine",
			clockedInCount = 1,
			aliveCount = 1,
			escapedCount = 0,
			tasksCompleted = 2,
			tasksTarget = 4,
			evidenceFound = 0,
			evidenceTarget = 2,
			overrideComplete = false,
			timeRemaining = 360,
		})
		t.expect.equal(p2, "Anomalies")

		local p3 = ShiftLogic.computeNextPhase({
			phase = "Investigation",
			clockedInCount = 1,
			aliveCount = 1,
			escapedCount = 0,
			tasksCompleted = 4,
			tasksTarget = 4,
			evidenceFound = 2,
			evidenceTarget = 2,
			overrideComplete = false,
			timeRemaining = 240,
		})
		t.expect.equal(p3, "Lockdown")

		local p4 = ShiftLogic.computeNextPhase({
			phase = "Lockdown",
			clockedInCount = 1,
			aliveCount = 1,
			escapedCount = 0,
			tasksCompleted = 4,
			tasksTarget = 4,
			evidenceFound = 2,
			evidenceTarget = 2,
			overrideComplete = true,
			timeRemaining = 180,
		})
		t.expect.equal(p4, "Escape")

		local p5 = ShiftLogic.computeNextPhase({
			phase = "Escape",
			clockedInCount = 1,
			aliveCount = 0,
			escapedCount = 1,
			tasksCompleted = 4,
			tasksTarget = 4,
			evidenceFound = 2,
			evidenceTarget = 2,
			overrideComplete = true,
			timeRemaining = 120,
		})
		t.expect.equal(p5, "Victory")
	end)

	t.test("terminal puzzle validates exact corrupted indices", function()
		local puzzle = ShiftLogic.generateTerminalPuzzle("S1", "TERM-01", "01 INDEX", 0.6, 42)
		t.expect.truthy(#puzzle.corruptedIndices >= 2)
		t.expect.truthy(ShiftLogic.validateTerminalSubmission(puzzle.corruptedIndices, puzzle.corruptedIndices))
		t.expect.falsy(ShiftLogic.validateTerminalSubmission(puzzle.corruptedIndices, {}))
	end)

	t.test("validators reject NaN and out-of-range values", function()
		t.expect.falsy(Validate.number(0 / 0, 0, 1))
		t.expect.falsy(Validate.number(math.huge, 0, 100))
		t.expect.equal(Validate.integer(3, 1, 6), 3)
		t.expect.falsy(Validate.integer(3.5, 1, 6))
	end)

	t.test("dynamic scaling preserves 4-person department for 1-4 humans", function()
		for humans = 1, 4 do
			local s = ShiftLogic.getScalingForPlayerCount(humans)
			t.expect.equal(s.humanCount + s.aiCount, 4)
		end
	end)

	t.test("CCTV constants define valid tags, remotes, and cooldown invariants", function()
		t.expect.equal(Constants.TAGS.CctvConsole, "AftershiftCctvConsole")
		t.expect.equal(Constants.REMOTES.CctvAction, "CctvAction")
		t.expect.equal(Constants.REMOTES.CctvState, "CctvState")

		local cctv = Constants.CCTV
		t.expect.truthy(cctv.LoopDurationSeconds > 0)
		t.expect.truthy(cctv.LoopCooldownSeconds > cctv.LoopDurationSeconds)
		t.expect.truthy(cctv.PingCooldownSeconds > 0)
		t.expect.truthy(cctv.ConsoleRange > 0)
		t.expect.truthy(cctv.MaxOperatorRange >= cctv.ConsoleRange)
	end)

	t.test("death constants, co-op override scaling, and solo Routine gate hold", function()
		t.expect.truthy(Constants.DEATH.CinematicDurationSeconds >= 5 and Constants.DEATH.CinematicDurationSeconds <= 8)
		t.expect.truthy(Constants.DEATH.HiddenVoidY < -50)
		t.expect.equal(Constants.REMOTES.PlayerCaptured, "PlayerCaptured")
		t.expect.equal(Constants.REMOTES.SpectateAction, "SpectateAction")
		t.expect.equal(Constants.REMOTES.EncounterCue, "EncounterCue")

		local ok1, req1 = ShiftLogic.canTriggerOverride(1, 1, 2)
		t.expect.truthy(ok1)
		t.expect.equal(req1, 1)

		local ok2, req2 = ShiftLogic.canTriggerOverride(1, 2, 2)
		t.expect.falsy(ok2)
		t.expect.equal(req2, 2)
	end)

	t.test("co-op override edge cases across 0 to 4 alive humans and simultaneous triggers", function()
		local ok0, req0 = ShiftLogic.canTriggerOverride(0, 0, 2)
		t.expect.falsy(ok0)
		t.expect.equal(req0, 1)

		local s4 = ShiftLogic.getScalingForPlayerCount(4)
		t.expect.equal(s4.overrideRequired, 3)
		local ok1of4, req1of4 = ShiftLogic.canTriggerOverride(1, 1, s4.overrideRequired)
		t.expect.truthy(ok1of4)
		t.expect.equal(req1of4, 1)

		local s3 = ShiftLogic.getScalingForPlayerCount(3)
		t.expect.equal(s3.overrideRequired, 2)
		local ok1of2, req1of2 = ShiftLogic.canTriggerOverride(1, 2, s3.overrideRequired)
		t.expect.falsy(ok1of2)
		t.expect.equal(req1of2, 2)
		local ok2of2, req2of2 = ShiftLogic.canTriggerOverride(2, 2, s3.overrideRequired)
		t.expect.truthy(ok2of2)
		t.expect.equal(req2of2, 2)

		local ok2of3, req2of3 = ShiftLogic.canTriggerOverride(2, 3, s4.overrideRequired)
		t.expect.falsy(ok2of3)
		t.expect.equal(req2of3, 3)
		local okSim, reqSim = ShiftLogic.canTriggerOverride(4, 4, s4.overrideRequired)
		t.expect.truthy(okSim)
		t.expect.equal(reqSim, 3)
	end)

	t.test("multiplayer Escape partial extraction vs remaining survivor death", function()
		local waiting = ShiftLogic.computeNextPhase({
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
		})
		t.expect.equal(waiting, "Escape")

		local partialWin = ShiftLogic.computeNextPhase({
			phase = "Escape",
			clockedInCount = 4,
			aliveCount = 0,
			escapedCount = 1,
			tasksCompleted = 4,
			tasksTarget = 4,
			evidenceFound = 3,
			evidenceTarget = 3,
			overrideComplete = true,
			timeRemaining = 300,
		})
		t.expect.equal(partialWin, "Victory")

		local wipeFail = ShiftLogic.computeNextPhase({
			phase = "Escape",
			clockedInCount = 4,
			aliveCount = 0,
			escapedCount = 0,
			tasksCompleted = 4,
			tasksTarget = 4,
			evidenceFound = 3,
			evidenceTarget = 3,
			overrideComplete = true,
			timeRemaining = 300,
		})
		t.expect.equal(wipeFail, "Failed")
	end)

	t.test("computeNextPhase timeout behavior distinguishes escapedCount > 0 vs == 0", function()
		for _, phase in ipairs({ "Routine", "Anomalies", "Investigation", "Lockdown", "Escape" }) do
			local failPhase = ShiftLogic.computeNextPhase({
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
			t.expect.equal(failPhase, "Failed")
		end

		local winAtZero = ShiftLogic.computeNextPhase({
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
		t.expect.equal(winAtZero, "Victory")

		local winNegative = ShiftLogic.computeNextPhase({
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
		t.expect.equal(winNegative, "Victory")

		local clockInStays = ShiftLogic.computeNextPhase({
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
		t.expect.equal(clockInStays, "ClockIn")
	end)

	t.test("flashlight skins enforce non-P2W cosmetic-only invariants", function()
		local skins = MonetizationConfig.FLASHLIGHT_SKINS
		t.expect.equal(#skins, 6)

		local seenIds: { [string]: boolean } = {}
		local forbiddenStatKeys = { "range", "brightness", "angle", "battery" }
		for _, skin in ipairs(skins) do
			t.expect.truthy(typeof(skin.id) == "string" and #skin.id > 0)
			t.expect.falsy(seenIds[skin.id])
			seenIds[skin.id] = true

			local rgb = skin.paletteRgb
			t.expect.truthy(rgb ~= nil and #rgb == 3)
			if rgb then
				for c = 1, 3 do
					local channel = rgb[c]
					t.expect.truthy(
						typeof(channel) == "number" and channel == channel and channel >= 0 and channel <= 255
					)
				end
			end

			local skinAny: any = skin
			for _, statKey in ipairs(forbiddenStatKeys) do
				t.expect.equal(skinAny[statKey], nil)
			end
		end

		local defaultTorch = MonetizationConfig.getItemById("torch_standard_bakelite")
		t.expect.truthy(defaultTorch ~= nil)
		if defaultTorch then
			t.expect.equal(defaultTorch.robuxPrice, 0)
			t.expect.equal(defaultTorch.scripPrice, 0)
			t.expect.equal(defaultTorch.isDefault, true)
		end
	end)

	t.test("MonetizationConfig enforces reinstatement caps, modifier bonuses, and gift validation", function()
		t.expect.equal(MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT, 1)

		for _, phase in ipairs({ "Routine", "Anomalies", "Investigation", "Lockdown", "Escape" }) do
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(phase, false, false, 0), true)
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(phase, false, false, 1), false)
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(phase, true, false, 0), false)
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(phase, false, true, 0), false)
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(phase, false, false, -1), false)
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(phase, false, false, 0 / 0), false)
		end

		for _, blockedPhase in ipairs({ "Lobby", "Victory", "Failed" }) do
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement(blockedPhase, false, false, 0), false)
		end

		local deduped = MonetizationConfig.getModifierBonus({ "silent_corridors", "silent_corridors" })
		t.expect.truthy(math.abs(deduped - 0.20) < 1e-6)

		local summed = MonetizationConfig.getModifierBonus({
			"silent_corridors",
			"tighter_clock",
			"unknown_modifier",
		})
		t.expect.truthy(math.abs(summed - 0.45) < 1e-6)

		local allIds: { string } = {}
		for _, spec in ipairs(MonetizationConfig.SHIFT_MODIFIERS) do
			table.insert(allIds, spec.id)
		end
		table.insert(allIds, "strict_security")
		local capped = MonetizationConfig.getModifierBonus(allIds)
		t.expect.truthy(capped <= MonetizationConfig.MAX_MODIFIER_BONUS)
		t.expect.truthy(math.abs(capped - MonetizationConfig.MAX_MODIFIER_BONUS) < 1e-6)

		t.expect.equal(MonetizationConfig.isValidGiftTarget(100, 100), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(0, 200), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(100, 0), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(-1, 200), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(100, -5), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(0 / 0, 200), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(100, 0 / 0), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(12.5, 200), false)
		t.expect.equal(MonetizationConfig.isValidGiftTarget(100, 200), true)
	end)

	t.test("StoryData defines 9 Founder Tenets, 15 Floor Directory entries, and required archive IDs", function()
		local storyAny: any = StoryData

		local tenets = storyAny.FOUNDER_TENETS
		t.expect.truthy(typeof(tenets) == "table" and #tenets == 9)

		local floors = storyAny.FLOOR_DIRECTORY
		t.expect.truthy(typeof(floors) == "table" and #floors == 15)
		local expectedPlayable: { [string]: boolean } = {
			["FL 01"] = true,
			["FL 06"] = true,
			["FL 07"] = true,
		}
		local seenFloors: { [string]: boolean } = {}
		local playableCount = 0
		if typeof(floors) == "table" then
			for _, entry in ipairs(floors) do
				local code = tostring(entry.code or entry.floor or entry.id or "")
				t.expect.truthy(#code > 0 and not seenFloors[code])
				seenFloors[code] = true
				if entry.playable == true then
					playableCount += 1
					t.expect.truthy(expectedPlayable[code] == true)
				end
			end
		end
		for i = 1, 15 do
			t.expect.truthy(seenFloors[string.format("FL %02d", i)] == true)
		end
		t.expect.equal(playableCount, 3)

		local archiveEntries = storyAny.ARCHIVE_ENTRIES
		t.expect.truthy(typeof(archiveEntries) == "table")
		local archiveIds: { [string]: boolean } = {}
		if typeof(archiveEntries) == "table" then
			for key, entry in pairs(archiveEntries) do
				if typeof(key) == "string" then
					archiveIds[key] = true
				end
				if typeof(entry) == "table" and typeof(entry.id) == "string" then
					archiveIds[entry.id] = true
				end
			end
		end
		for _, id in ipairs({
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
		}) do
			t.expect.truthy(archiveIds[id] == true)
		end
	end)

	t.test("ShiftLogic.computeShiftDuration applies tighter_clock and enforces 300s floor", function()
		local shiftLogicAny: any = ShiftLogic
		t.expect.truthy(typeof(shiftLogicAny.computeShiftDuration) == "function")
		t.expect.equal(shiftLogicAny.computeShiftDuration(1500, false), 1500)
		t.expect.equal(shiftLogicAny.computeShiftDuration(1500, true), 1125)
		t.expect.equal(shiftLogicAny.computeShiftDuration(200, true), 300)
		t.expect.equal(shiftLogicAny.computeShiftDuration(100, false), 300)
	end)

	t.test("1-4 player scaling and anti-softlock override guards hold across disconnects and wipes", function()
		for humans = 1, 4 do
			local s = ShiftLogic.getScalingForPlayerCount(humans)
			t.expect.equal(s.humanCount, humans)
			t.expect.equal(s.humanCount + s.aiCount, 4)
			t.expect.truthy(s.tasksTarget >= 3)
			t.expect.truthy(s.evidenceTarget >= 2)
			t.expect.truthy(s.overrideRequired >= 1 and s.overrideRequired <= humans)

			local okZero, reqZero = ShiftLogic.canTriggerOverride(0, 0, s.overrideRequired)
			t.expect.falsy(okZero)
			t.expect.equal(reqZero, 1)

			for alive = 1, humans do
				local okAllAlive, reqAlive = ShiftLogic.canTriggerOverride(alive, alive, s.overrideRequired)
				t.expect.truthy(okAllAlive)
				t.expect.truthy(reqAlive >= 1 and reqAlive <= alive)
			end
		end

		local s1 = ShiftLogic.getScalingForPlayerCount(1)
		local s4 = ShiftLogic.getScalingForPlayerCount(4)
		t.expect.truthy(s4.enemySpeedScale > s1.enemySpeedScale)
		t.expect.truthy(s4.enemyDetectionScale > s1.enemyDetectionScale)
		t.expect.truthy(s4.evidenceTarget >= s1.evidenceTarget)
	end)

	t.test(
		"StoryData.DEAD_AIR_DIALOGUE covers lobby, office, coffee talk, Mr. Crane warnings, and B2 injured",
		function()
			local dialogue: any = (StoryData :: any).DEAD_AIR_DIALOGUE
			t.expect.truthy(typeof(dialogue) == "table")

			local lobby = dialogue and dialogue.lobby
			t.expect.truthy(typeof(lobby) == "table")
			for _, id in ipairs({ "npc_receptionist", "npc_security_lobby", "npc_applicant_bg", "bg_applicant_2" }) do
				local lines = lobby and lobby[id]
				t.expect.truthy(typeof(lines) == "table" and #lines >= 1)
				if typeof(lines) == "table" then
					t.expect.truthy(typeof(lines[1]) == "string" and #lines[1] > 0)
				end
			end

			local office = dialogue and dialogue.office
			t.expect.truthy(typeof(office) == "table")
			for _, id in ipairs({ "coworker_1", "coworker_2", "coworker_3", "bg_archivist", "npc_researcher" }) do
				local entry = office and office[id]
				t.expect.truthy(typeof(entry) == "table")
				local defaults = entry and entry.default
				t.expect.truthy(typeof(defaults) == "table" and #defaults >= 1)
				if typeof(defaults) == "table" then
					t.expect.truthy(typeof(defaults[1]) == "string" and #defaults[1] > 0)
				end
			end

			local intercom = dialogue and dialogue.intercom
			t.expect.truthy(
				typeof(intercom) == "table"
					and typeof(intercom.arrivalFollowup) == "string"
					and #intercom.arrivalFollowup > 0
			)

			local coffeeSmallTalk = dialogue and dialogue.coffeeSmallTalk
			t.expect.truthy(typeof(coffeeSmallTalk) == "table" and #coffeeSmallTalk >= 2)

			local crane = dialogue and dialogue.crane
			t.expect.truthy(typeof(crane) == "table")
			t.expect.truthy(typeof(crane.briefing) == "string" and #crane.briefing > 0)
			t.expect.truthy(typeof(crane.transferBargeIn) == "string" and #crane.transferBargeIn > 0)
			t.expect.truthy(typeof(crane.warnings) == "table")
			for tier = 1, 3 do
				local tierLines = crane.warnings and crane.warnings[tier]
				t.expect.truthy(typeof(tierLines) == "table" and #tierLines >= 1)
				if typeof(tierLines) == "table" then
					t.expect.truthy(typeof(tierLines[1]) == "string" and #tierLines[1] > 0)
				end
			end

			local b2Injured = dialogue and dialogue.b2Injured
			t.expect.truthy(typeof(b2Injured) == "table")
			t.expect.truthy(typeof(b2Injured.name) == "string" and #b2Injured.name > 0)
			t.expect.truthy(typeof(b2Injured.lines) == "table" and #b2Injured.lines >= 1)
		end
	)

	t.test("DeadAirPuzzles RNG determinism and kind-mismatch guards", function()
		local a = DeadAirPuzzles.newRng(4242)
		local b = DeadAirPuzzles.newRng(4242)
		for _ = 1, 10 do
			t.expect.equal(a:next(), b:next())
		end
		local s = DeadAirPuzzles.create("SignalStack", 77)
		local badStep = DeadAirPuzzles.step("Polarity", s, 0.1)
		t.expect.equal(badStep.status, "Failed")
		t.expect.equal(badStep.reason, "state_kind_mismatch")
		local badInput = DeadAirPuzzles.applyInput("VaultLock", s, "lock")
		t.expect.equal(badInput.status, "Failed")
		t.expect.equal(badInput.reason, "state_kind_mismatch")
		local unknownStep = DeadAirPuzzles.step("NonExistent", s, 0.1)
		t.expect.equal(unknownStep.status, "Failed")
		t.expect.equal(unknownStep.reason, "unknown_kind")
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("Polarity", s, "SS-00000000"))
	end)

	t.test("DeadAirPuzzles SignalStack lifecycle, solve, reset, and forged-token rejection", function()
		local state = DeadAirPuzzles.create("SignalStack", 101, {
			targetLayers = 4,
			initialWidth = 0.49,
			baseSpeed = 0.46,
			speedStep = 0.08,
		})
		t.expect.equal(state.status, "Active")
		t.expect.truthy(DeadAirPuzzles.SignalStack.verifySolvable(state))
		t.expect.falsy(DeadAirPuzzles.step("SignalStack", state, 0).changed)
		t.expect.equal(DeadAirPuzzles.step("SignalStack", state, 0 / 0).reason, "invalid_dt")
		t.expect.equal(DeadAirPuzzles.applyInput("SignalStack", state, "bogus").reason, "invalid_input")
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("SignalStack", state))

		local prevPhase = state.phase
		t.expect.truthy(DeadAirPuzzles.step("SignalStack", state, 0.15).changed)
		t.expect.truthy(state.phase ~= prevPhase)

		for _ = 1, state.targetLayers do
			local waitSec = DeadAirPuzzles.SignalStack.getPerfectLockTime(state)
			t.expect.truthy(waitSec ~= nil)
			if waitSec and waitSec > 0 then
				DeadAirPuzzles.step("SignalStack", state, waitSec)
			end
			DeadAirPuzzles.applyInput("SignalStack", state, "lock")
		end
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("SignalStack", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("SignalStack", state, "SS-DEADBEEF"))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("SignalStack", state, ""))

		local resetState = DeadAirPuzzles.reset("SignalStack", state)
		t.expect.equal(resetState.status, "Active")
		t.expect.equal(resetState.layersLocked, 0)
		t.expect.equal(resetState.completionToken, nil)
	end)

	t.test("DeadAirPuzzles Polarity lifecycle, flip, solve, boundary fail, and forged-token rejection", function()
		local opts = { targetGates = 3, gravityAccel = 0.85, scrollSpeed = 0.36, minGapHeight = 0.6 }
		local state = DeadAirPuzzles.create("Polarity", 202, opts)
		t.expect.equal(state.status, "Active")
		t.expect.truthy(DeadAirPuzzles.Polarity.verifySolvable(state))
		t.expect.equal(state.gravityPolarity, -1)
		DeadAirPuzzles.applyInput("Polarity", state, "flip")
		t.expect.equal(state.gravityPolarity, 1)
		t.expect.equal(DeadAirPuzzles.applyInput("Polarity", state, "nope").reason, "invalid_input")

		for _ = 1, 1500 do
			if state.status ~= "Active" then
				break
			end
			local nextWall: any = nil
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
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("Polarity", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("Polarity", state, "PL-DEADBEEF"))

		local failState = DeadAirPuzzles.create("Polarity", 202, opts)
		for _ = 1, 200 do
			if failState.status ~= "Active" then
				break
			end
			DeadAirPuzzles.step("Polarity", failState, failState.fixedDt)
		end
		t.expect.equal(failState.status, "Failed")
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("Polarity", failState))
	end)

	t.test("DeadAirPuzzles WeightMerge lifecycle, solve, replay, and forged-token rejection", function()
		local opts = { targetWeight = 8 }
		local initial = DeadAirPuzzles.create("WeightMerge", 303, opts)
		t.expect.equal(initial.status, "Active")
		t.expect.equal(initial.traySize, 6)
		t.expect.falsy(DeadAirPuzzles.step("WeightMerge", initial, 0.25).changed)
		t.expect.equal(DeadAirPuzzles.applyInput("WeightMerge", initial, "up").reason, "invalid_input")

		local solved = solveWeightMergeDeterministic(303, opts)
		t.expect.truthy(DeadAirPuzzles.isSolved(solved))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("WeightMerge", solved, solved.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("WeightMerge", solved, "WM-DEADBEEF"))

		local replayed = DeadAirPuzzles.WeightMerge.replay(303, solved.moveHistory, opts)
		t.expect.equal(replayed.status, "Solved")
		t.expect.equal(replayed.completionToken, solved.completionToken)
	end)

	t.test("DeadAirPuzzles EchoPattern preview gate, retry, solve, and forged-token rejection", function()
		local state = DeadAirPuzzles.create("EchoPattern", 404, { roundLengths = { 3, 4 }, symbolDuration = 0.5 })
		t.expect.equal(state.phase, "Preview")
		t.expect.equal(DeadAirPuzzles.applyInput("EchoPattern", state, 1).reason, "preview_active")

		DeadAirPuzzles.step("EchoPattern", state, 2.0)
		t.expect.equal(state.phase, "Input")
		t.expect.equal(DeadAirPuzzles.applyInput("EchoPattern", state, 99).reason, "invalid_input")

		local round1 = DeadAirPuzzles.EchoPattern.getCurrentRound(state)
		local wrongId = (round1[1].id % 4) + 1
		local retryRes = DeadAirPuzzles.applyInput("EchoPattern", state, wrongId)
		t.expect.equal(retryRes.status, "Active")
		t.expect.equal(retryRes.reason, "wrong_symbol")
		t.expect.equal(state.mistakes, 1)
		t.expect.equal(state.phase, "Preview")

		while state.status == "Active" do
			if state.phase == "Preview" then
				DeadAirPuzzles.step("EchoPattern", state, 5.0)
			else
				local curRound = DeadAirPuzzles.EchoPattern.getCurrentRound(state)
				DeadAirPuzzles.applyInput("EchoPattern", state, curRound[state.inputIndex].id)
			end
		end
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("EchoPattern", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("EchoPattern", state, "EP-DEADBEEF"))
	end)

	t.test("DeadAirPuzzles VaultLock miss recovery, solve, and forged-token rejection", function()
		local state = DeadAirPuzzles.create("VaultLock", 505)
		t.expect.equal(state.status, "Active")
		t.expect.equal(#state.notches, 3)
		t.expect.equal(state.notchIndex, 1)
		t.expect.equal(DeadAirPuzzles.applyInput("VaultLock", state, "turn").reason, "invalid_input")

		state.phase = 0
		state.visualPosition = 0
		local miss = DeadAirPuzzles.applyInput("VaultLock", state, "lock")
		t.expect.equal(miss.status, "Active")
		t.expect.equal(miss.reason, "missed_notch")
		t.expect.equal(state.slips, 1)
		t.expect.equal(state.notchIndex, 1)

		for _ = 1, #state.notches do
			local waitSec = DeadAirPuzzles.VaultLock.getPerfectLockTime(state)
			t.expect.truthy(waitSec ~= nil)
			if waitSec and waitSec > 0 then
				DeadAirPuzzles.step("VaultLock", state, waitSec)
			end
			DeadAirPuzzles.applyInput("VaultLock", state, "lock")
		end
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("VaultLock", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("VaultLock", state, "VL-DEADBEEF"))
	end)

	t.test("DeadAirPuzzles OperatorSync timestamps, desync, solve, and forged-token rejection", function()
		local state = DeadAirPuzzles.create("OperatorSync", 606, { syncTolerance = 0.35 })
		t.expect.equal(DeadAirPuzzles.applyInput("OperatorSync", state, "invalid", 10.0).reason, "invalid_input")
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sector", sector = 9 }, 10.0).reason,
			"invalid_sector"
		)
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 3 }, 10.0).reason,
			"invalid_button"
		)
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 5.0 }, 10.0).reason,
			"bad_timestamp"
		)
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 12.0 }, 10.0).reason,
			"bad_timestamp"
		)
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 0 / 0 }, 10.0).reason,
			"bad_timestamp"
		)
		t.expect.equal(state.rejectedTimestamps, 3)

		DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 10.0 }, 10.0)
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 1, timestamp = 10.0 }, 10.1).reason,
			"replayed_timestamp"
		)
		t.expect.equal(
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sync", button = 2, timestamp = 10.8 }, 10.8).reason,
			"tolerance_exceeded"
		)

		local nowSec = 12.0
		for i = 1, 4 do
			DeadAirPuzzles.applyInput("OperatorSync", state, { action = "sector", sector = i }, nowSec)
			DeadAirPuzzles.applyInput(
				"OperatorSync",
				state,
				{ action = "sync", button = 1, timestamp = nowSec },
				nowSec
			)
			nowSec += 0.1
			DeadAirPuzzles.applyInput(
				"OperatorSync",
				state,
				{ action = "sync", button = 2, timestamp = nowSec },
				nowSec
			)
			local fc = DeadAirPuzzles.OperatorSync.getFieldConditions(state)
			t.expect.equal(fc.unlockedSectors[i], true)
			t.expect.truthy(math.abs(fc.fieldPowerBoost - i / 4) < 1e-6)
			nowSec += 0.5
		end
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("OperatorSync", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("OperatorSync", state, "OS-DEADBEEF"))
	end)

	t.test("DeadAirPuzzles FieldCable clue export, wrong link, solve, and forged-token rejection", function()
		local state = DeadAirPuzzles.create("FieldCable", 707)
		t.expect.truthy(DeadAirPuzzles.FieldCable.verifySolvable(state))
		local clue = DeadAirPuzzles.FieldCable.getOperatorClue(state)
		t.expect.equal(#clue.pairs, 4)
		t.expect.equal(DeadAirPuzzles.applyInput("FieldCable", state, "Z->A").reason, "invalid_input")

		local firstPair = clue.pairs[1]
		local wrongTo = if firstPair.to == "A" then "B" else "A"
		t.expect.equal(
			DeadAirPuzzles.applyInput("FieldCable", state, { from = firstPair.from, to = wrongTo }).reason,
			"wrong_link"
		)
		t.expect.equal(state.errorCount, 1)

		for i, pair in ipairs(clue.pairs) do
			DeadAirPuzzles.applyInput("FieldCable", state, { from = pair.from, to = pair.to })
			if i == 1 then
				t.expect.equal(
					DeadAirPuzzles.applyInput("FieldCable", state, { from = pair.from, to = pair.to }).reason,
					"already_locked"
				)
			end
		end
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("FieldCable", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("FieldCable", state, "FC-DEADBEEF"))
	end)

	t.test("DeadAirPuzzles MemoryRelease preview gate, retries, solve, and forged-token rejection", function()
		local state = DeadAirPuzzles.create("MemoryRelease", 808, {
			sequenceLength = 4,
			previewDuration = 1.0,
			responseWindow = 5.0,
		})
		t.expect.equal(state.phase, "Preview")
		t.expect.equal(DeadAirPuzzles.applyInput("MemoryRelease", state, 1).reason, "preview_active")

		DeadAirPuzzles.step("MemoryRelease", state, 1.0)
		t.expect.equal(state.phase, "Input")
		t.expect.equal(DeadAirPuzzles.step("MemoryRelease", state, 5.5).reason, "window_expired")
		t.expect.equal(state.attempt, 2)

		DeadAirPuzzles.step("MemoryRelease", state, 1.0)
		local wrongCode = (state.sequence[1] % 4) + 1
		t.expect.equal(DeadAirPuzzles.applyInput("MemoryRelease", state, wrongCode).reason, "wrong_code")
		t.expect.equal(state.attempt, 3)

		DeadAirPuzzles.step("MemoryRelease", state, 1.0)
		t.expect.equal(DeadAirPuzzles.applyInput("MemoryRelease", state, 9).reason, "invalid_input")
		for _, code in ipairs(state.sequence) do
			DeadAirPuzzles.applyInput("MemoryRelease", state, code)
		end
		t.expect.truthy(DeadAirPuzzles.isSolved(state))
		t.expect.truthy(DeadAirPuzzles.verifyCompletion("MemoryRelease", state, state.completionToken))
		t.expect.falsy(DeadAirPuzzles.verifyCompletion("MemoryRelease", state, "MR-DEADBEEF"))
	end)

	t.test("NightConsole lifecycle, 8-channel mapping, view redaction, and invalid session rejection", function()
		local coop = DeadAirCoopRecovery.createContext({
			clock = function(): number
				return 100
			end,
		})
		local p1 = { Name = "P1" }
		local p2 = { Name = "P2" }
		DeadAirCoopRecovery.startRound(coop, { 101, 102 }, "Quota")
		local round = { coop = coop, ids = { [p1] = 101, [p2] = 102 }, sessions = {} }
		local sent: { any } = {}
		local wire = {
			FireClient = function(_self: any, player: any, action: string, payload: any)
				table.insert(sent, { player = player, action = action, payload = payload })
			end,
		}

		local expectedKinds: { [string]: string } = {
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
			local g = NightConsole.start(round, p1, station, kind, 100 + i)
			t.expect.truthy(g ~= nil)
			t.expect.equal(g.state.kind, expectedKinds[kind])
			t.expect.equal(NightConsole.start(round, p2, station, kind, 100 + i), nil)

			NightConsole.view(wire, p1, g, 100 + i)
			local last = sent[#sent]
			t.expect.equal(last.action, "game")
			t.expect.equal(last.payload.id, g.id)
			t.expect.equal(last.payload.kind, kind)
			t.expect.equal(last.payload.state.completionToken, nil)
			t.expect.equal(last.payload.state.moveHistory, nil)
			if kind == "Pulse" then
				t.expect.equal(last.payload.state.cursor, 1)
			end

			local okBad, errBad = DeadAirCoopRecovery.validateAction(coop, {
				userId = 101,
				action = "console",
				stationId = station,
				channelId = kind,
				sessionId = "forged-session",
				now = 110 + i,
			})
			t.expect.falsy(okBad)
			t.expect.equal(errBad, "session_mismatch")

			if kind == "Pulse" then
				NightConsole.update(g, g.nextTick + 0.05, 4)
				t.expect.equal(g.cursor, 2)
				NightConsole.update(g, g.nextTick + 0.05, 3)
			elseif kind == "Pairs" then
				local clueTarget = g.state.solution[g.state.ports[1]]
				local keyIdx = table.find(g.state.ports, clueTarget)
				NightConsole.update(g, g.nextTick + 0.05, keyIdx)
				t.expect.equal(g.state.lockedCount, 1)
			elseif kind == "Float" then
				local prevPol = g.state.gravityPolarity
				NightConsole.update(g, g.nextTick + 0.05, 1)
				t.expect.equal(g.state.gravityPolarity, -prevPol)
			else
				NightConsole.update(g, g.nextTick + 0.05, 1)
			end

			t.expect.truthy(DeadAirCoopRecovery.releaseStation(coop, 101, station))
			round.sessions[p1] = nil
		end

		t.expect.truthy(NightConsole.start(round, p2, "CRT1", "Stack", 200) ~= nil)
	end)

	t.test("DeadAirCoopRecovery 1P-4P lifecycle, items, distance checks, reassignment, phase cleanup", function()
		local c1 = DeadAirCoopRecovery.createContext()
		DeadAirCoopRecovery.startRound(c1, { 1 }, "Lift")
		t.expect.equal(c1.soloDualAccess, true)
		t.expect.truthy(DeadAirCoopRecovery.hasRole(c1, 1, "Operator"))
		t.expect.truthy(DeadAirCoopRecovery.hasRole(c1, 1, "BreakerRunner"))

		local c4 = DeadAirCoopRecovery.createContext()
		DeadAirCoopRecovery.startRound(c4, { 11, 12, 13, 14, 15 }, "Quota")
		t.expect.equal(#c4.memberOrder, 4)
		local canJoin, joinErr = DeadAirCoopRecovery.canJoinActiveRound(c4, 15)
		t.expect.falsy(canJoin)
		t.expect.equal(joinErr, "round_in_progress")

		t.expect.truthy(DeadAirCoopRecovery.reserveStation(c4, 11, "CRT1", "Stack", "s1", 10))
		local okDupS, errS = DeadAirCoopRecovery.reserveStation(c4, 12, "CRT1", "Float", "s2", 10)
		t.expect.falsy(okDupS)
		t.expect.equal(errS, "station_reserved")
		local okDupC, errC = DeadAirCoopRecovery.reserveStation(c4, 12, "CRT2", "Stack", "s2", 10)
		t.expect.falsy(okDupC)
		t.expect.equal(errC, "channel_reserved")
		t.expect.falsy(DeadAirCoopRecovery.releaseStation(c4, 12, "CRT1"))

		DeadAirCoopRecovery.markExitReached(c4, 11, true)
		local phaseDirs = DeadAirCoopRecovery.onPhaseChange(c4, "Printer")
		t.expect.equal(c4.step, "Printer")
		t.expect.truthy(hasDirective(phaseDirs, "ReleaseReservations"))
		t.expect.equal(next(c4.stationLocks), nil)
		t.expect.equal(next(c4.checkedExit), nil)

		t.expect.truthy(DeadAirCoopRecovery.grantItem(c4, 11, "FuseKey", 20))
		DeadAirCoopRecovery.setPlayerPosition(c4, 11, makeVec3(2, 3, 2))
		local lostDirs = DeadAirCoopRecovery.onPlayerLost(c4, 11, "Death", 25)
		t.expect.truthy(hasDirective(lostDirs, "MarkDead"))
		t.expect.truthy(hasDirective(lostDirs, "DropItem", function(d: any): boolean
			return d.itemName == "FuseKey"
		end))
		t.expect.truthy(hasDirective(lostDirs, "ReassignOperator"))
		t.expect.truthy(c4.operatorUserId ~= nil and c4.operatorUserId ~= 11)

		local okFar, errFar = DeadAirCoopRecovery.claimPickup(c4, 12, "FuseKey", makeVec3(50, 3, 50), 9, 26)
		t.expect.falsy(okFar)
		t.expect.equal(errFar, "out_of_range")
		t.expect.truthy(DeadAirCoopRecovery.claimPickup(c4, 12, "FuseKey", makeVec3(4, 3, 2), 9, 26))
		local okAgain, errAgain = DeadAirCoopRecovery.claimPickup(c4, 13, "FuseKey", makeVec3(4, 3, 2), 9, 26)
		t.expect.falsy(okAgain)
		t.expect.equal(errAgain, "already_claimed")

		DeadAirCoopRecovery.setPlayerPosition(c4, 12, makeVec3(999, -999, 999))
		DeadAirCoopRecovery.onPlayerLost(c4, 12, "Disconnect", 30)
		t.expect.equal(c4.items.FuseKey.socketId, "Recovery.B2")
		local rescueDirs = DeadAirCoopRecovery.checkRescueTimeout(c4, 30 + c4.rescueAfterSec)
		t.expect.truthy(hasDirective(rescueDirs, "RescueItem", function(d: any): boolean
			return d.itemName == "FuseKey"
		end))

		DeadAirCoopRecovery.onPlayerLost(c4, 13, "Disconnect", 60)
		t.expect.equal(c4.soloDualAccess, true)
		local wipeDirs = DeadAirCoopRecovery.onPlayerLost(c4, 14, "Death", 61)
		t.expect.truthy(hasDirective(wipeDirs, "RoundLost"))
		t.expect.equal(c4.ending, true)
	end)

	t.test("CraneBehavior FSM transitions, LOS/hearing/cooldowns, stuck recovery, B2 worker hysteresis", function()
		local patrol = { CraneBehavior.vec3(0, 0, 0), CraneBehavior.vec3(0, 0, 30) }
		local mem = CraneBehavior.create("OfficeRoutine", patrol, 0)
		t.expect.equal(mem.state, "OfficeRoutine")

		local heardVh, loudVh = CraneBehavior.registerNoise(mem, CraneBehavior.vec3(0, 0, 0), {
			source = "VoiceHint",
			pos = CraneBehavior.vec3(0, -19, 0),
			baseRadius = 200,
			isClientVoiceHint = true,
			userId = 1,
		}, 1.0)
		t.expect.falsy(heardVh)
		t.expect.equal(loudVh, 0)

		local heardB2, loudB2 = CraneBehavior.registerNoise(mem, CraneBehavior.vec3(0, -19, 0), {
			source = "Drawer",
			pos = CraneBehavior.vec3(0, -19, 5),
			baseRadius = 28,
		}, 2.0)
		t.expect.truthy(heardB2 and loudB2 > 0.5)
		t.expect.equal(mem.state, "InvestigatingNoise")

		t.expect.falsy(
			CraneBehavior.canSee(
				CraneBehavior.vec3(0, 0, 0),
				CraneBehavior.vec3(0, 0, 1),
				CraneBehavior.vec3(0, 0, 5),
				false,
				"Stand"
			)
		)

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
		local nowSec = 2.5
		local sawObserving, sawSuspicious, sawQuestioning, sawPursuing = false, false, false, false
		for _ = 1, 60 do
			if mem.suspicion >= CraneBehavior.CONFIG.SUSPICION_QUESTIONING then
				obsBase.players[1].pos = CraneBehavior.vec3(0, 0, 10)
			end
			CraneBehavior.step(mem, obsBase, 0.1, nowSec)
			if mem.state == "Observing" then
				sawObserving = true
			elseif mem.state == "Suspicious" then
				sawSuspicious = true
			elseif mem.state == "Questioning" then
				sawQuestioning = true
			elseif mem.state == "Pursuing" then
				sawPursuing = true
			end
			nowSec += 0.1
			if sawPursuing then
				break
			end
		end
		t.expect.truthy(sawObserving and sawSuspicious and sawQuestioning and sawPursuing)

		obsBase.players[1].pos = CraneBehavior.vec3(0, 0, 3)
		local _, capEvts = CraneBehavior.step(mem, obsBase, 0.1, nowSec)
		t.expect.equal(mem.state, "Capturing")
		local emittedCap = false
		for _, e in ipairs(capEvts) do
			if e.type == "CraneCaptureRequested" then
				emittedCap = true
			end
		end
		t.expect.truthy(emittedCap)

		nowSec += CraneBehavior.CONFIG.CAPTURE_HOLD_SEC + 0.1
		CraneBehavior.step(mem, {
			pos = CraneBehavior.vec3(0, 0, 0),
			forward = CraneBehavior.vec3(0, 0, 1),
			roomId = "MainOffice",
			players = {},
		}, 0.1, nowSec)
		t.expect.equal(mem.state, "Searching")

		mem.suspicion = 0
		mem.searchExpiresAt = nowSec + 1.0
		nowSec += 1.1
		CraneBehavior.step(mem, {
			pos = CraneBehavior.vec3(0, 0, 10),
			forward = CraneBehavior.vec3(0, 0, 1),
			roomId = "MainOffice",
			players = {},
		}, 0.1, nowSec)
		t.expect.equal(mem.state, "ReturningToPatrol")

		nowSec += 0.5
		CraneBehavior.step(mem, {
			pos = CraneBehavior.vec3(0, 0, 0),
			forward = CraneBehavior.vec3(0, 0, 1),
			roomId = "MainOffice",
			players = {},
		}, 0.1, nowSec)
		t.expect.equal(mem.state, "OfficeRoutine")

		mem.state = "Pursuing"
		mem.suspicion = CraneBehavior.CONFIG.SUSPICION_MAX
		obsBase.players[1].pos = CraneBehavior.vec3(0, 0, 3)
		CraneBehavior.step(mem, obsBase, 0.1, nowSec)
		t.expect.truthy(mem.state ~= "Capturing")

		local stuckMem = CraneBehavior.create("InvestigatingNoise", patrol, 0)
		stuckMem.lastHeardPos = CraneBehavior.vec3(0, 0, 40)
		local goal = CraneBehavior.vec3(0, 0, 40)
		CraneBehavior.updateStuckDetector(stuckMem, CraneBehavior.vec3(0, 0, 0), goal, 0)
		local s1, skip1, rec1 = CraneBehavior.updateStuckDetector(stuckMem, CraneBehavior.vec3(0, 0, 0.1), goal, 2.1)
		t.expect.truthy(s1 and skip1 and not rec1)
		local s2, skip2, rec2 = CraneBehavior.updateStuckDetector(stuckMem, CraneBehavior.vec3(0, 0, 0.2), goal, 4.2)
		t.expect.truthy(s2 and skip2 and rec2)
		t.expect.equal(stuckMem.state, "Searching")

		local wState = CraneBehavior.createWorkerAttentionState("DeskWorkerA", CraneBehavior.vec3(0, 0, 1))
		local wPos = CraneBehavior.vec3(0, -19, 0)
		local _, enterEvts = CraneBehavior.updateWorkerAttention(wState, wPos, {
			{ userId = 1, pos = CraneBehavior.vec3(0, -19, 7.5), alive = true },
		}, 10)
		t.expect.equal(wState.targetUserId, 1)
		t.expect.equal(wState.isTyping, false)
		t.expect.equal(#enterEvts, 2)
		CraneBehavior.updateWorkerAttention(wState, wPos, {
			{ userId = 1, pos = CraneBehavior.vec3(0, -19, 8.2), alive = true },
			{ userId = 2, pos = CraneBehavior.vec3(0, -19, 8.0), alive = true },
		}, 11)
		t.expect.equal(wState.targetUserId, 1)
		CraneBehavior.updateWorkerAttention(wState, wPos, {
			{ userId = 1, pos = CraneBehavior.vec3(0, -19, 8.2), alive = true },
			{ userId = 2, pos = CraneBehavior.vec3(0, -19, 6.0), alive = true },
		}, 12)
		t.expect.equal(wState.targetUserId, 2)
		CraneBehavior.updateWorkerAttention(wState, wPos, {
			{ userId = 2, pos = CraneBehavior.vec3(0, -19, 10.0), alive = true },
		}, 13)
		t.expect.equal(wState.targetUserId, nil)
		t.expect.equal(wState.isTyping, true)
	end)

	t.test("DialogueCueRegistry phase alignment, cue ownership/dedup, and 8-zone acoustics", function()
		local phaseToBeat: { [string]: number } = {}
		for _, beat in ipairs(DialogueCueRegistry.BEATS) do
			for _, phaseName in ipairs(beat.phases) do
				phaseToBeat[phaseName] = beat.beatNumber
			end
		end
		for _, required in ipairs({ "Mail", "Printer", "Bin", "Briefing", "Transfer", "Drawer" }) do
			t.expect.truthy(phaseToBeat[required] ~= nil)
		end
		t.expect.truthy(phaseToBeat.Mail <= phaseToBeat.Printer)
		t.expect.truthy(phaseToBeat.Printer <= phaseToBeat.Bin)
		t.expect.truthy(phaseToBeat.Bin <= phaseToBeat.Briefing)
		t.expect.truthy(phaseToBeat.Briefing <= phaseToBeat.Transfer)
		t.expect.truthy(phaseToBeat.Transfer <= phaseToBeat.Drawer)

		t.expect.equal(DialogueCueRegistry.getCue("pa.lift_arrival").owner, "DeadAir")
		t.expect.equal(DialogueCueRegistry.getCue("ben.coffee_intro").owner, "DeadAir")
		t.expect.equal(DialogueCueRegistry.getCue("pa.transfer_notice").owner, "DeadAir")
		t.expect.equal(DialogueCueRegistry.getCue("crane.transfer_barge_in").owner, "EnemyAIService")

		local played: { [string]: number } = {}
		t.expect.falsy(DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Level 06", 10.0, 4.0))
		t.expect.truthy(DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Other", 11.0, 4.0))
		t.expect.truthy(DialogueCueRegistry.shouldSuppressDuplicate(played, "other.cue", "  level   06 ", 12.0, 4.0))
		t.expect.falsy(DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Level 06", 15.0, 4.0))
		t.expect.truthy(DialogueCueRegistry.shouldSuppressDuplicate(played, "pa.lift_arrival", "Level 06", 0 / 0, 4.0))
		t.expect.equal(DialogueCueRegistry.shouldCancelActive(2, 4), true)
		t.expect.equal(DialogueCueRegistry.shouldCancelActive(4, 2), false)
		t.expect.equal(DialogueCueRegistry.shouldCancelActive(3, 3), false)

		for _, zoneId in ipairs({
			"Atrium",
			"Elevator",
			"MainOffice",
			"ArchiveRoom",
			"ExecutiveOffice",
			"Stairwell",
			"B2Hall",
			"EscapeTunnel",
		}) do
			local preset = DialogueCueRegistry.getZoneAcoustics(zoneId)
			t.expect.equal(preset.zoneId, zoneId)
			t.expect.truthy(preset.decayTime > 0 and preset.highCutHz > 0 and preset.volumeScale > 0)
			t.expect.truthy(preset.attenuation[0] ~= nil)
		end
		t.expect.equal(DialogueCueRegistry.getZoneAcoustics("UnknownZone").zoneId, "MainOffice")
		t.expect.equal(DialogueCueRegistry.getZoneAcoustics(nil).zoneId, "MainOffice")
	end)
end
