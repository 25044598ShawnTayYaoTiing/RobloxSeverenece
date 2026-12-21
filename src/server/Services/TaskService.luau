--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local Validate = require(Shared:WaitForChild("Validate"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerStateService = require("./PlayerStateService")
local ShiftService = require("./ShiftService")
local ProgressionService = require("./ProgressionService")

local LobbyService = require("./LobbyService")
local TaskService = {}

type ActiveTerminal = {
	sessionId: string,
	terminalId: string,
	expectedIndices: { number },
	part: BasePart,
}

type ActiveRepair = {
	puzzle: Types.RepairPuzzle,
	lastSweep: number,
	hits: number,
	part: BasePart,
}

type RecallLogEntry = {
	id: string,
	kind: "Tape" | "Observation",
	label: string,
	speaker: string,
	role: string,
	text: string,
	scripReward: number,
}

type HandbookSyncPayload = {
	unlockedEvidenceIds: { [string]: boolean },
	unlockedRecallIds: { [string]: boolean },
	recallCount: number,
	recallTotal: number,
	phase: string,
	latestEntryId: string?,
}

type RecallLogCallback = (player: Player, recallId: string, scripReward: number, isAllTapesBonus: boolean) -> ()

local RECALL_TAPE_IDS = { "RECALL-01", "RECALL-02", "RECALL-03", "RECALL-04" }
local RECALL_TOTAL_TAPES = 4
local ALL_TAPES_BONUS_SCRIP = 50

local RECALL_LOGS: { [string]: RecallLogEntry } = {
	["RECALL-01"] = {
		id = "RECALL-01",
		kind = "Tape",
		label = "TAPE / 01 — RECALL ARCHIVE",
		speaker = "TAPE / 01 — DR. NADIA KESTREL",
		role = "Recall Ward Archive",
		text = "Baseline continuity audit, Subject M-0601. Partition held through Orientation Shift 01. Subject believes this is their first morning in Annex 06. Attendance ledger adjusted to match.",
		scripReward = 35,
	},
	["RECALL-02"] = {
		id = "RECALL-02",
		kind = "Tape",
		label = "TAPE / 02 — RECALL ARCHIVE",
		speaker = "TAPE / 02 — DIRECTOR V. THORNE",
		role = "Meridian Executive Log",
		text = "Outside-Self correspondence for Annex 06 personnel has been suspended indefinitely. Resignation petitions are to be archived on Level 07 and marked declined by proxy.",
		scripReward = 35,
	},
	["RECALL-03"] = {
		id = "RECALL-03",
		kind = "Tape",
		label = "TAPE / 03 — RECALL ARCHIVE",
		speaker = "TAPE / 03 — DR. NADIA KESTREL",
		role = "Recall Ward Archive",
		text = "Three associates recognized their own handwriting on prior shift dossiers today. Partition bleed is accelerating. If you are listening to this below the lifts, pull the Exterior Override in 04 WATCH.",
		scripReward = 35,
	},
	["RECALL-04"] = {
		id = "RECALL-04",
		kind = "Tape",
		label = "TAPE / 04 — RECALL ARCHIVE",
		speaker = "TAPE / 04 — PROCTOR-06 AUTOMATED LOG",
		role = "Floor Security Record",
		text = "Protocol 06-Omega escalation confirmed. Level 07 magnetic reels now hold 419 consecutive shift iterations. Personnel attempting unscheduled recall are to be escorted to Reconditioning.",
		scripReward = 35,
	},
	["OBS-01"] = {
		id = "OBS-01",
		kind = "Observation",
		label = "OBSERVATION BENCH 01",
		speaker = "OBSERVATION BENCH 01",
		role = "Clinical Intake Log",
		text = "Restraint straps show recent wear. Attached clipboard notes: Subject M-0602 reported smelling ozone and paper in place of domestic memory. Partition re-indexed at 04:12.",
		scripReward = 25,
	},
	["OBS-02"] = {
		id = "OBS-02",
		kind = "Observation",
		label = "OBSERVATION BENCH 02",
		speaker = "OBSERVATION BENCH 02",
		role = "Clinical Intake Log",
		text = "Telemetry strip pinned to the mattress: All four department seats remain filled across iterations. When an associate fails recalibration, the outside ledger records a quiet transfer.",
		scripReward = 25,
	},
}

local activeTerminals: { [Player]: ActiveTerminal } = {}
local activeRepairs: { [Player]: ActiveRepair } = {}
local overrideContributors: { [Player]: boolean } = {}
local shiftEvidenceIds: { [string]: boolean } = {}
local shiftRecallIds: { [string]: boolean } = {}
local allTapesBonusAwarded = false
local activeRemoteMap: Remotes.RemoteMap? = nil
local recallLogCallback: RecallLogCallback? = nil
local sessionCounter = 0

local allowTerminalSubmit, clearTerminalRate = Validate.newRateLimiter(3, 2)
local allowRepairSubmit, clearRepairRate = Validate.newRateLimiter(4, 2)
local allowRecallInteract, clearRecallRate = Validate.newRateLimiter(3, 2)

local MAX_INTERACT_DISTANCE = 14

local function hasProtocolModifier(modifierId: string): boolean
	local raw = workspace:GetAttribute("ActiveProtocolModifiers")
	if typeof(raw) ~= "string" or raw == "" then
		return false
	end
	for token in string.gmatch(raw, "[^,%s;]+") do
		if token == modifierId then
			return true
		end
	end
	return false
end

local function addSuspicionWithModifiers(
	player: Player,
	baseAmount: number,
	reason: string,
	remoteMap: Remotes.RemoteMap
)
	local amount = baseAmount
	local message = reason
	if hasProtocolModifier("strict_security") then
		amount = math.ceil(baseAmount * 1.25)
		message = reason .. " [PV-05 STRICT SECURITY]"
	end
	PlayerStateService.addSuspicion(player, amount, message, remoteMap)
end

local function isRecallEntryId(entryId: string): boolean
	return string.sub(entryId, 1, 7) == "RECALL-" or string.sub(entryId, 1, 4) == "OBS-"
end

local function buildHandbookPayload(player: Player, phase: string, latestEntryId: string?): HandbookSyncPayload
	local unlockedEvidence: { [string]: boolean } = {}
	local unlockedRecall: { [string]: boolean } = {}

	local progress = ProgressionService.get(player)
	for entryId, unlocked in pairs(progress.evidenceUnlocked) do
		if unlocked then
			if isRecallEntryId(entryId) then
				unlockedRecall[entryId] = true
			else
				unlockedEvidence[entryId] = true
			end
		end
	end

	for entryId, unlocked in pairs(shiftEvidenceIds) do
		if unlocked then
			unlockedEvidence[entryId] = true
		end
	end
	for entryId, unlocked in pairs(shiftRecallIds) do
		if unlocked then
			unlockedRecall[entryId] = true
		end
	end

	local recallCount = 0
	for _, tapeId in ipairs(RECALL_TAPE_IDS) do
		if unlockedRecall[tapeId] then
			recallCount += 1
		end
	end

	return {
		unlockedEvidenceIds = unlockedEvidence,
		unlockedRecallIds = unlockedRecall,
		recallCount = recallCount,
		recallTotal = RECALL_TOTAL_TAPES,
		phase = phase,
		latestEntryId = latestEntryId,
	}
end

local function fireHandbookSync(targetPlayer: Player?, phase: string, latestEntryId: string?)
	if not activeRemoteMap then
		return
	end
	local handbookRemote = (activeRemoteMap :: any).HandbookSync
	if typeof(handbookRemote) ~= "Instance" or not handbookRemote:IsA("RemoteEvent") then
		return
	end
	if targetPlayer then
		handbookRemote:FireClient(targetPlayer, buildHandbookPayload(targetPlayer, phase, latestEntryId))
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		handbookRemote:FireClient(player, buildHandbookPayload(player, phase, latestEntryId))
	end
end

function TaskService.setRecallLogCallback(cb: RecallLogCallback)
	recallLogCallback = cb
end

function TaskService.syncHandbookForPlayer(player: Player, phase: string)
	fireHandbookSync(player, phase, nil)
end

function TaskService.resetRecallLogs()
	table.clear(shiftEvidenceIds)
	table.clear(shiftRecallIds)
	allTapesBonusAwarded = false
	fireHandbookSync(nil, ShiftService.getPhase(), nil)
end

local function getAnchorPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		if instance.PrimaryPart then
			return instance.PrimaryPart
		end
		return instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function isPlayerInRange(player: Player, part: BasePart): boolean
	local rec = PlayerStateService.get(player)
	if LobbyService.isPlayerInLobby(player) or not rec or not rec.alive or rec.escaped then
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	return (root.Position - part.Position).Magnitude <= MAX_INTERACT_DISTANCE
end

local function ensurePrompt(
	part: BasePart,
	actionText: string,
	objectText: string,
	holdDuration: number?
): ProximityPrompt
	local existing = part:FindFirstChildOfClass("ProximityPrompt")
	if existing then
		return existing
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = holdDuration or 0.25
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	return prompt
end

local function bindTagged(tag: string, handler: (instance: Instance, part: BasePart) -> ())
	local function onAdded(inst: Instance)
		local part = getAnchorPart(inst)
		if part then
			handler(inst, part)
		end
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(onAdded)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		task.spawn(onAdded, inst)
	end
end

function TaskService.recheckOverride()
	if ShiftService.getPhase() ~= "Lockdown" then
		return
	end
	local aliveCount = 0
	for _, other in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(other.player) and other.alive and not other.escaped then
			aliveCount += 1
		end
	end
	if aliveCount <= 0 then
		return
	end
	local currentContributors = 0
	for contributor in pairs(overrideContributors) do
		local other = PlayerStateService.get(contributor)
		if other and other.alive and not other.escaped and not LobbyService.isPlayerInLobby(contributor) then
			currentContributors += 1
		else
			overrideContributors[contributor] = nil
		end
	end
	if currentContributors <= 0 then
		return
	end
	local met, _required =
		ShiftLogic.canTriggerOverride(currentContributors, aliveCount, ShiftService.getScaling().overrideRequired)
	if met then
		ShiftService.markOverrideComplete()
	end
end

local function pickRecallAnchorPart(model: Model): BasePart?
	if model.PrimaryPart and model.PrimaryPart.Position.Y < -10 then
		return model.PrimaryPart
	end
	local pivotPos = model:GetPivot().Position
	local bestPart: BasePart? = nil
	local bestDist = math.huge
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Position.Y < -10 then
			local sizeMag = desc.Size.Magnitude
			if sizeMag >= 3 then
				local dist = (desc.Position - pivotPos).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestPart = desc
				end
			end
		end
	end
	if bestPart then
		return bestPart
	end
	local fallback = getAnchorPart(model)
	if fallback and fallback.Position.Y < -10 then
		return fallback
	end
	return nil
end

local function extractTapeIndexFromModel(model: Model): number?
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("TextLabel") then
			local gui = desc:FindFirstAncestorOfClass("SurfaceGui")
			if gui then
				local numStr = string.match(desc.Text, "TAPE.-(%d+)")
				if numStr then
					local num = tonumber(numStr)
					if num and num >= 1 and num <= RECALL_TOTAL_TAPES then
						return math.floor(num)
					end
				end
			end
		end
	end
	return nil
end

local function bindRecallPrompt(model: Model, part: BasePart, entry: RecallLogEntry, remoteMap: Remotes.RemoteMap)
	if model:GetAttribute("RecallPromptBound") == true then
		return
	end
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Name == "RecallLogPrompt" then
			model:SetAttribute("RecallPromptBound", true)
			return
		end
	end

	model:SetAttribute("RecallPromptBound", true)
	model:SetAttribute("RecallEntryId", entry.id)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RecallLogPrompt"
	prompt.ActionText = if entry.kind == "Tape" then "Play Tape" else "Inspect Log"
	prompt.ObjectText = entry.label
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	prompt.Triggered:Connect(function(player: Player)
		if not allowRecallInteract(player) then
			return
		end
		if ShiftService.getMode() ~= "Story" then
			return
		end
		local phase = ShiftService.getPhase()
		if phase == "Lobby" or phase == "Victory" or phase == "Failed" then
			return
		end
		if not isPlayerInRange(player, part) then
			return
		end

		local isNewDiscovery = not shiftRecallIds[entry.id]
		if isNewDiscovery then
			shiftRecallIds[entry.id] = true
			ProgressionService.recordEvidenceUnlocked(player, entry.id)
			for _, otherRec in ipairs(PlayerStateService.getAll()) do
				if
					otherRec.player ~= player
					and not LobbyService.isPlayerInLobby(otherRec.player)
					and otherRec.alive
					and not otherRec.escaped
				then
					local otherChar = otherRec.player.Character
					local otherRoot = otherChar and otherChar:FindFirstChild("HumanoidRootPart") :: BasePart?
					if otherRoot and otherRoot.Position.Y < -10 then
						ProgressionService.recordEvidenceUnlocked(otherRec.player, entry.id)
					end
				end
			end
		end

		local dialoguePayload: Types.DialogueCuePayload = {
			speaker = entry.speaker,
			role = entry.role,
			text = entry.text,
			duration = 7.5,
			urgent = false,
		}

		if isNewDiscovery then
			local tapeCount = 0
			for _, tapeId in ipairs(RECALL_TAPE_IDS) do
				if shiftRecallIds[tapeId] then
					tapeCount += 1
				end
			end
			local isAllTapesBonus = false
			local totalReward = entry.scripReward
			if entry.kind == "Tape" and tapeCount >= RECALL_TOTAL_TAPES and not allTapesBonusAwarded then
				allTapesBonusAwarded = true
				isAllTapesBonus = true
				totalReward += ALL_TAPES_BONUS_SCRIP
			end

			for _, rec in ipairs(PlayerStateService.getAll()) do
				if not LobbyService.isPlayerInLobby(rec.player) and rec.alive and not rec.escaped then
					remoteMap.DialogueCue:FireClient(rec.player, dialoguePayload)
					local noteText = if isAllTapesBonus
						then string.format(
							"LEVEL 07 ARCHIVE COMPLETE (%d/%d) — %s LOGGED (+%d SCR)",
							tapeCount,
							RECALL_TOTAL_TAPES,
							entry.id,
							totalReward
						)
						else string.format("LEVEL 07 RECORD LOGGED // %s", entry.label)
					remoteMap.Notification:FireClient(rec.player, noteText, false)
				end
			end

			if recallLogCallback then
				task.spawn(recallLogCallback, player, entry.id, totalReward, isAllTapesBonus)
			end
			fireHandbookSync(nil, phase, entry.id)
		else
			remoteMap.DialogueCue:FireClient(player, dialoguePayload)
			remoteMap.Notification:FireClient(player, entry.label .. " // TRANSCRIPT ALREADY ARCHIVED.", false)
		end
	end)
end

local function discoverLevel07RecallAnchors(remoteMap: Remotes.RemoteMap)
	local annex = workspace:FindFirstChild("AFTERSHIFT")
	if not annex then
		return
	end

	type CandidateModel = {
		model: Model,
		part: BasePart,
		pos: Vector3,
		tapeIndex: number?,
	}

	local recorders: { CandidateModel } = {}
	local observations: { CandidateModel } = {}

	for _, child in ipairs(annex:GetChildren()) do
		if child:IsA("Model") then
			if string.sub(child.Name, 1, 9) == "Recorder " then
				local part = pickRecallAnchorPart(child)
				if part then
					table.insert(recorders, {
						model = child,
						part = part,
						pos = part.Position,
						tapeIndex = extractTapeIndexFromModel(child),
					})
				end
			elseif string.sub(child.Name, 1, 12) == "Observation " then
				local part = pickRecallAnchorPart(child)
				if part then
					table.insert(observations, {
						model = child,
						part = part,
						pos = part.Position,
						tapeIndex = nil,
					})
				end
			end
		end
	end

	-- Deterministically assign RECALL-01..RECALL-04 by SurfaceGui text first, then position
	local usedTapeIndices: { [number]: boolean } = {}
	local unassignedRecorders: { CandidateModel } = {}
	for _, rec in ipairs(recorders) do
		local idx = rec.tapeIndex
		if idx and not usedTapeIndices[idx] then
			usedTapeIndices[idx] = true
			local entry = RECALL_LOGS[RECALL_TAPE_IDS[idx]]
			if entry then
				bindRecallPrompt(rec.model, rec.part, entry, remoteMap)
			end
		else
			table.insert(unassignedRecorders, rec)
		end
	end
	table.sort(unassignedRecorders, function(a, b)
		if math.abs(a.pos.X - b.pos.X) > 0.5 then
			return a.pos.X < b.pos.X
		end
		return a.pos.Z < b.pos.Z
	end)
	for _, rec in ipairs(unassignedRecorders) do
		for idx = 1, RECALL_TOTAL_TAPES do
			if not usedTapeIndices[idx] then
				usedTapeIndices[idx] = true
				local entry = RECALL_LOGS[RECALL_TAPE_IDS[idx]]
				if entry then
					bindRecallPrompt(rec.model, rec.part, entry, remoteMap)
				end
				break
			end
		end
	end

	-- Deterministically assign OBS-01..OBS-02 by position
	table.sort(observations, function(a, b)
		if math.abs(a.pos.X - b.pos.X) > 0.5 then
			return a.pos.X < b.pos.X
		end
		return a.pos.Z < b.pos.Z
	end)
	local obsIds = { "OBS-01", "OBS-02" }
	for i, obs in ipairs(observations) do
		local obsId = obsIds[i]
		if obsId then
			local entry = RECALL_LOGS[obsId]
			if entry then
				bindRecallPrompt(obs.model, obs.part, entry, remoteMap)
			end
		end
	end
end

function TaskService.start(remoteMap: Remotes.RemoteMap)
	activeRemoteMap = remoteMap

	ShiftService.onShiftReset(function()
		table.clear(activeTerminals)
		table.clear(activeRepairs)
		table.clear(overrideContributors)
		TaskService.resetRecallLogs()
	end)
	ShiftService.setOverrideRecheckCallback(TaskService.recheckOverride)
	ShiftService.setHandbookSyncCallback(TaskService.syncHandbookForPlayer)

	for _, player in ipairs(Players:GetPlayers()) do
		task.defer(TaskService.syncHandbookForPlayer, player, ShiftService.getPhase())
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		activeTerminals[player] = nil
		activeRepairs[player] = nil
		overrideContributors[player] = nil
		clearTerminalRate(player)
		clearRepairRate(player)
		clearRecallRate(player)
		task.defer(TaskService.recheckOverride)
	end)

	-- Runtime Level 07 Recall Ward prompt attachment (idempotent)
	discoverLevel07RecallAnchors(remoteMap)
	local existingAnnex = workspace:FindFirstChild("AFTERSHIFT")
	if existingAnnex then
		existingAnnex.ChildAdded:Connect(function(child: Instance)
			if
				child:IsA("Model")
				and (string.sub(child.Name, 1, 9) == "Recorder " or string.sub(child.Name, 1, 12) == "Observation ")
			then
				task.defer(discoverLevel07RecallAnchors, remoteMap)
			end
		end)
	else
		workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == "AFTERSHIFT" then
				task.defer(discoverLevel07RecallAnchors, remoteMap)
			end
		end)
	end

	-- 1. Clock-in kiosk
	bindTagged(Constants.TAGS.ClockIn, function(_inst: Instance, part: BasePart)
		local prompt = ensurePrompt(part, "Clock In", "MERIDIAN TIMECLOCK", 0.3)
		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			if rec.clockedIn then
				remoteMap.Notification:FireClient(
					player,
					"Already clocked in. Please enjoy your allotted hours.",
					false
				)
				return
			end
			rec.clockedIn = true
			remoteMap.Notification:FireClient(
				player,
				"CLOCKED IN // YOUR OUTSIDE-SELF THANKS YOU, " .. rec.employeeId,
				false
			)
			ShiftService.evaluateProgression()
			ShiftService.broadcastSnapshots()
		end)
	end)

	-- 2. Computer Terminals (anomalous numerical cluster refinement)
	bindTagged(Constants.TAGS.Terminal, function(inst: Instance, part: BasePart)
		local terminalId = tostring(inst:GetAttribute("TerminalId") or "TERM-01")
		local department = tostring(inst:GetAttribute("Department") or Constants.DEPARTMENTS.Index)
		local minClearance = tonumber(inst:GetAttribute("MinClearance")) or 1
		local prompt = ensurePrompt(part, "Access Terminal", terminalId .. " // " .. department, 0.2)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			if ShiftService.getPhase() == "ClockIn" then
				remoteMap.Notification:FireClient(player, "Clock in before refining department records.", true)
				return
			end
			if not ShiftLogic.canAccessClearance(rec.clearance, minClearance) then
				addSuspicionWithModifiers(
					player,
					Constants.SUSPICION.RestrictedDoorBump,
					"INSUFFICIENT CLEARANCE FOR " .. terminalId,
					remoteMap
				)
				return
			end
			sessionCounter += 1
			local sessionId = "TERM_" .. tostring(sessionCounter)
			local puzzle: Types.TerminalPuzzle = ShiftLogic.generateTerminalPuzzle(
				sessionId,
				terminalId,
				department,
				ShiftService.getTension(),
				math.floor(os.clock() * 1000) + player.UserId
			)
			activeTerminals[player] = {
				sessionId = sessionId,
				terminalId = terminalId,
				expectedIndices = puzzle.corruptedIndices,
				part = part,
			}
			remoteMap.TaskPrompt:FireClient(player, "Terminal", puzzle)
		end)
	end)

	-- 3. Document Pickup & Drop
	bindTagged(Constants.TAGS.DocumentPickup, function(inst: Instance, part: BasePart)
		local docId = tostring(inst:GetAttribute("DocumentId") or "DOC-01")
		local title = tostring(inst:GetAttribute("Title") or "SEALED COMPLIANCE DOSSIER")
		local prompt = ensurePrompt(part, "Take Dossier", title, 0.25)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			if ShiftService.getPhase() == "ClockIn" then
				remoteMap.Notification:FireClient(player, "Clock in at the South Lift Timekeeper first.", true)
				return
			end
			if rec.carryingDocument then
				remoteMap.Notification:FireClient(player, "Deliver your current sealed dossier first.", false)
				return
			end
			rec.carryingDocument = docId
			remoteMap.Notification:FireClient(player, "PICKED UP " .. title .. " — DELIVER TO 02 AUDIT DROP", false)
			ShiftService.broadcastSnapshots()
		end)
	end)

	bindTagged(Constants.TAGS.DocumentDrop, function(inst: Instance, part: BasePart)
		local department = tostring(inst:GetAttribute("Department") or Constants.DEPARTMENTS.Audit)
		local prompt = ensurePrompt(part, "Deliver Dossier", "COURIER INTAKE // " .. department, 0.3)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec or not rec.carryingDocument then
				remoteMap.Notification:FireClient(player, "No sealed dossier in hand.", false)
				return
			end
			local docId = rec.carryingDocument
			rec.carryingDocument = nil
			ShiftService.markTaskCompleted("Document_" .. docId)
			remoteMap.Notification:FireClient(player, "DOSSIER FILED // HANDBOOK COMPLIANCE CREDITED", false)
		end)
	end)

	-- 4. Malfunctioning Equipment (interactive calibration mini-game)
	bindTagged(Constants.TAGS.Equipment, function(inst: Instance, part: BasePart)
		local equipId = tostring(inst:GetAttribute("EquipmentId") or "EQ-01")
		local department = tostring(inst:GetAttribute("Department") or Constants.DEPARTMENTS.Assay)
		local minClearance = tonumber(inst:GetAttribute("MinClearance")) or 1
		local prompt = ensurePrompt(part, "Calibrate Equipment", equipId .. " // " .. department, 0.25)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			if not ShiftLogic.canAccessClearance(rec.clearance, minClearance) then
				addSuspicionWithModifiers(
					player,
					Constants.SUSPICION.RestrictedDoorBump,
					"L" .. tostring(minClearance) .. " CLEARANCE REQUIRED",
					remoteMap
				)
				return
			end
			sessionCounter += 1
			local sessionId = "REP_" .. tostring(sessionCounter)
			local targetMin = 0.38
			local targetMax = 0.62
			local puzzle: Types.RepairPuzzle = {
				sessionId = sessionId,
				equipmentId = equipId,
				department = department,
				targetMin = targetMin,
				targetMax = targetMax,
				requiredHits = 2,
				startedAt = workspace:GetServerTimeNow() + 0.25,
				speed = 0.95 + ShiftService.getTension() * 0.45,
			}
			activeRepairs[player] = { puzzle = puzzle, part = part, hits = 0, lastSweep = -1 }
			remoteMap.TaskPrompt:FireClient(player, "Repair", puzzle)
		end)
	end)

	-- 5. Inspect Suspicious Machinery
	bindTagged(Constants.TAGS.Machinery, function(inst: Instance, part: BasePart)
		local machId = tostring(inst:GetAttribute("MachineId") or "MACH-01")
		local minClearance = tonumber(inst:GetAttribute("MinClearance")) or 2
		local anomalyNote = tostring(
			inst:GetAttribute("AnomalyNote")
				or "RECONDITIONING CHAIR LOG: CONTINUITY PARTITION ACTIVE WITHOUT VERIFIED OUTSIDE CONSENT."
		)
		local prompt = ensurePrompt(part, "Inspect Unit", machId, 0.6)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			if not ShiftLogic.canAccessClearance(rec.clearance, minClearance) then
				addSuspicionWithModifiers(
					player,
					Constants.SUSPICION.RestrictedDoorBump,
					"RESTRICTED UNIT — L" .. tostring(minClearance) .. " REQUIRED",
					remoteMap
				)
				return
			end
			ShiftService.markTaskCompleted("Inspect_" .. machId)
			remoteMap.Notification:FireClient(player, anomalyNote, true)
		end)
	end)

	-- 6. Experimental Subject Evidence Logs (resolves consciousness inconsistencies!)
	bindTagged(Constants.TAGS.Evidence, function(inst: Instance, part: BasePart)
		local evidenceId = tostring(inst:GetAttribute("EvidenceId") or "EV-01")
		local subjectCode = tostring(inst:GetAttribute("SubjectCode") or "S-0589")
		local logText = tostring(
			inst:GetAttribute("LogText")
				or "Your resignation request was declined by your Outside-Self. Do not trust the handbook—the Exterior Override switch is in 04 WATCH."
		)
		local prompt = ensurePrompt(part, "Examine Log", "SUBJECT " .. subjectCode, 0.35)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			local phase = ShiftService.getPhase()
			if phase == "ClockIn" or phase == "Routine" then
				remoteMap.Notification:FireClient(
					player,
					"Archive sealed. Complete your assigned refinement first.",
					false
				)
				return
			end
			if not rec.resolvedEvidenceIds[evidenceId] then
				rec.resolvedEvidenceIds[evidenceId] = true
				rec.evidenceCount += 1
			end
			-- Reviewing physical evidence clears active consciousness disruption!
			if rec.disrupted then
				rec.disrupted = false
				rec.disruptedUntil = 0
				remoteMap.DisruptionCue:FireClient(player, {
					kind = "Clarity",
					duration = 2,
					headline = "PARTITION BLEED RESOLVED",
					detail = "Tangible transcript from " .. subjectCode .. " contradicts the altered memo.",
				})
			end
			shiftEvidenceIds[evidenceId] = true
			ShiftService.recordEvidence(evidenceId)
			ProgressionService.recordEvidenceUnlocked(player, evidenceId)
			fireHandbookSync(nil, ShiftService.getPhase(), evidenceId)
			remoteMap.Notification:FireClient(player, string.format("[%s] %s", subjectCode, logText), true)
		end)
	end)

	-- 7. Physical Clearance ID Cards
	bindTagged(Constants.TAGS.ClearanceCard, function(inst: Instance, part: BasePart)
		local grantLevel = tonumber(inst:GetAttribute("GrantClearance")) or 2
		local department = tostring(inst:GetAttribute("Department") or "ANNEX 06")
		local prompt =
			ensurePrompt(part, "Take ID Card", string.format("CLEARANCE L%d // %s", grantLevel, department), 0.2)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			if PlayerStateService.grantClearance(player, grantLevel) then
				local cardEntryId = "CARD-L" .. tostring(grantLevel)
				shiftEvidenceIds[cardEntryId] = true
				ProgressionService.recordEvidenceUnlocked(player, cardEntryId)
				fireHandbookSync(nil, ShiftService.getPhase(), cardEntryId)
				remoteMap.Notification:FireClient(
					player,
					"CLEARANCE UPGRADED: " .. (Constants.CLEARANCE_LABELS[grantLevel] or ("L" .. tostring(grantLevel))),
					false
				)
			else
				remoteMap.Notification:FireClient(player, "You already hold equal or higher clearance.", false)
			end
		end)
	end)

	-- 8. Exterior Override Switch (04 WATCH, supports co-op sync)
	bindTagged(Constants.TAGS.OverrideConsole, function(inst: Instance, part: BasePart)
		local requiredClearance = tonumber(inst:GetAttribute("RequiredClearance")) or 3
		local prompt = ensurePrompt(part, "Exterior Override", "EXTERIOR OVERRIDE SWITCH", 0.75)

		prompt.Triggered:Connect(function(player: Player)
			if not isPlayerInRange(player, part) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec then
				return
			end
			if not ShiftLogic.canAccessClearance(rec.clearance, requiredClearance) then
				addSuspicionWithModifiers(
					player,
					Constants.SUSPICION.RestrictedDoorBump,
					"L3 SUPERVISOR CLEARANCE REQUIRED FOR OVERRIDE",
					remoteMap
				)
				return
			end
			if ShiftService.getPhase() ~= "Lockdown" then
				remoteMap.Notification:FireClient(
					player,
					"Exterior Override is only active during Protocol 06-Omega Lockdown.",
					false
				)
				return
			end

			overrideContributors[player] = true
			local aliveCount = 0
			for _, other in ipairs(PlayerStateService.getAll()) do
				if not LobbyService.isPlayerInLobby(other.player) and other.alive and not other.escaped then
					aliveCount += 1
				end
			end
			local currentContributors = 0
			for contributor in pairs(overrideContributors) do
				local other = PlayerStateService.get(contributor)
				if other and other.alive and not other.escaped and not LobbyService.isPlayerInLobby(contributor) then
					currentContributors += 1
				else
					overrideContributors[contributor] = nil
				end
			end
			local met, requiredContributors = ShiftLogic.canTriggerOverride(
				currentContributors,
				aliveCount,
				ShiftService.getScaling().overrideRequired
			)

			PlayerStateService.emitNoise(part.Position, 70, player)

			if met then
				ShiftService.markOverrideComplete()
			else
				ShiftService.notifyAll(
					string.format(
						"EXTERIOR OVERRIDE %d/%d ENGAGED IN 04 WATCH — ADDITIONAL ASSOCIATE REQUIRED",
						currentContributors,
						requiredContributors
					),
					true
				)
			end
		end)
	end)

	-- Remote validation: Terminal submission
	remoteMap.SubmitTerminal.OnServerEvent:Connect(function(player: Player, sessionId: unknown, indices: unknown)
		if not allowTerminalSubmit(player) then
			return
		end
		local active = activeTerminals[player]
		if not active then
			return
		end
		local validSession = Validate.string(sessionId, 40)
		local validIndices = Validate.integerArray(indices, 6, 1, 6)
		if not validSession or validSession ~= active.sessionId or not validIndices then
			return
		end
		if not isPlayerInRange(player, active.part) then
			activeTerminals[player] = nil
			return
		end

		activeTerminals[player] = nil
		if ShiftLogic.validateTerminalSubmission(active.expectedIndices, validIndices) then
			ShiftService.markTaskCompleted("Terminal_" .. active.terminalId)
			remoteMap.Notification:FireClient(player, active.terminalId .. " // ANOMALOUS CLUSTERS REFINED.", false)
		else
			addSuspicionWithModifiers(
				player,
				Constants.SUSPICION.TerminalError,
				"REFINEMENT ERROR — FLOOR SECURITY NOTIFIED",
				remoteMap
			)
			PlayerStateService.emitNoise(active.part.Position, 45, player)
		end
	end)

	-- Remote validation: Repair calibration submission
	remoteMap.SubmitRepair.OnServerEvent:Connect(function(player: Player, sessionId: unknown, tappedAt: unknown)
		if not allowRepairSubmit(player) then
			return
		end
		local active = activeRepairs[player]
		if not active then
			return
		end
		local puzzle = active.puzzle
		if Validate.string(sessionId, 40) ~= puzzle.sessionId then
			return
		end
		local now = workspace:GetServerTimeNow()
		if now - puzzle.startedAt > 45 or not isPlayerInRange(player, active.part) then
			activeRepairs[player] = nil
			return
		end
		local stamp = Validate.number(tappedAt, now - 0.35, now + 0.08)
		if not stamp then
			return
		end
		local pos, sweep = ShiftLogic.repairSample(stamp - puzzle.startedAt, puzzle.speed)
		if sweep <= active.lastSweep then
			return
		end
		active.lastSweep = sweep
		if ShiftLogic.validateRepairAttempt(pos, puzzle.targetMin, puzzle.targetMax, 0.03) then
			active.hits += 1
			if active.hits < puzzle.requiredHits then
				return
			end
			activeRepairs[player] = nil
			ShiftService.markTaskCompleted("Repair_" .. puzzle.equipmentId)
			remoteMap.Notification:FireClient(player, puzzle.equipmentId .. " // CALIBRATION HARMONIZED.", false)
		else
			activeRepairs[player] = nil
			addSuspicionWithModifiers(
				player,
				Constants.SUSPICION.RepairFailureNoise,
				"CALIBRATION VARIANCE LOGGED. FLOOR SECURITY NOTIFIED.",
				remoteMap
			)
			PlayerStateService.emitNoise(active.part.Position, 65, player)
		end
	end)
end

return TaskService
