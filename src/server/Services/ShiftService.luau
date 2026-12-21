--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local StoryData = require(Shared:WaitForChild("StoryData"))
local Validate = require(Shared:WaitForChild("Validate"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerStateService = require("./PlayerStateService")
local ProgressionService = require("./ProgressionService")
local LobbyService = require("./LobbyService")

local ShiftService = {}

local remotes: Remotes.RemoteMap? = nil
local currentMode: Types.GameMode = "Lobby"
local currentChapterId = "ch1_orientation"
local currentChapterTitle = "THE ORIENTATION SHIFT"
local currentStoryBeat = "00 — RECRUITMENT ATRIUM"
local currentPhase: Types.ShiftPhase = "Lobby"
local shiftNumber = 1
local timeRemaining = Constants.SHIFT_DURATION_SECONDS
local tension = 0.0
local lockdownActive = false
local overrideComplete = false
local tasksCompleted = 0
local tasksTarget = 4
local evidenceFound = 0
local evidenceTarget = 2
local enemyStateLabel = "Dormant"
local resetPending = false
local recallDiscovered = false
local arrivalCinematicActiveFor: { [Player]: boolean } = {}
local overrideRecheckCallback: (() -> ())? = nil
local allowSkipCinematic, clearSkipRate = Validate.newRateLimiter(2, 2)
local allowSpectateRemote, clearSpectateRate = Validate.newRateLimiter(6, 2)
local spectateIndexByPlayer: { [Player]: number } = {}

local completedTaskFlags: { [string]: boolean } = {}
local phaseCallbacks: { (newPhase: Types.ShiftPhase, oldPhase: Types.ShiftPhase) -> () } = {}
local rosterChanged: (() -> ())? = nil
function ShiftService.onRosterChanged(cb: () -> ())
	rosterChanged = cb
end
function ShiftService.setOverrideRecheckCallback(cb: () -> ())
	overrideRecheckCallback = cb
end
function ShiftService.emitEncounterCue(payload: Types.EncounterCuePayload, targetPlayer: Player?)
	if not remotes then
		return
	end
	if targetPlayer then
		if not LobbyService.isPlayerInLobby(targetPlayer) then
			remotes.EncounterCue:FireClient(targetPlayer, payload)
		end
		return
	end
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) then
			remotes.EncounterCue:FireClient(rec.player, payload)
		end
	end
end
local resetCallbacks: { () -> () } = {}
local shiftResetCallback: (() -> ())? = nil
local handbookSyncCallback: ((player: Player, phase: string) -> ())? = nil
local reinstatePlayerStateCallback: ((player: Player, safeCFrame: CFrame) -> boolean)? = nil
local rosterProvider: (() -> { Types.DepartmentMemberView })? = nil
local allowResetRemote, clearResetRate = Validate.newRateLimiter(1, 3)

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

function ShiftService.setRosterProvider(cb: () -> { Types.DepartmentMemberView })
	rosterProvider = cb
end

function ShiftService.onPhaseChanged(cb: (newPhase: Types.ShiftPhase, oldPhase: Types.ShiftPhase) -> ())
	table.insert(phaseCallbacks, cb)
end

function ShiftService.onShiftReset(cb: () -> ())
	table.insert(resetCallbacks, cb)
end

function ShiftService.setShiftResetCallback(cb: () -> ())
	shiftResetCallback = cb
end

function ShiftService.setHandbookSyncCallback(cb: (player: Player, phase: string) -> ())
	handbookSyncCallback = cb
end

function ShiftService.setReinstatePlayerStateCallback(cb: (player: Player, safeCFrame: CFrame) -> boolean)
	reinstatePlayerStateCallback = cb
end

function ShiftService.getPhaseState(): (string, boolean)
	if currentPhase == "Victory" or currentPhase == "Failed" or currentPhase == "Lobby" then
		return currentPhase, true
	end
	local aliveUnescaped = 0
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) and rec.alive and not rec.escaped then
			aliveUnescaped += 1
		end
	end
	return currentPhase, aliveUnescaped <= 0
end

local function computeSafeReinstatementCFrame(): CFrame
	local candidates: { Vector3 } = {
		Vector3.new(0, 4.6, 42),
		Vector3.new(0, 4.6, 26),
		Vector3.new(0, 4.6, 6),
		Vector3.new(0, 4.6, -18),
	}

	local cranePos: Vector3? = nil
	local crane = workspace:FindFirstChild("MrCrane")
	if crane and crane:IsA("Model") then
		local craneRoot = crane:FindFirstChild("HumanoidRootPart") :: BasePart?
		if craneRoot then
			cranePos = craneRoot.Position
		else
			cranePos = crane:GetPivot().Position
		end
	end

	local chosen = candidates[1]
	if cranePos then
		local defaultDist = (Vector3.new(chosen.X - cranePos.X, 0, chosen.Z - cranePos.Z)).Magnitude
		if defaultDist < 28 then
			local bestDist = defaultDist
			for _, pos in ipairs(candidates) do
				local dist = (Vector3.new(pos.X - cranePos.X, 0, pos.Z - cranePos.Z)).Magnitude
				if dist > bestDist then
					bestDist = dist
					chosen = pos
				end
			end
		end
	end

	local lookTarget = if math.abs(chosen.Z) < 6 then Vector3.new(0, 4.6, -20) else Vector3.new(0, 4.6, 0)
	return CFrame.lookAt(chosen, lookTarget)
end

function ShiftService.reinstatePlayer(player: Player): (boolean, string?)
	if currentMode ~= "Story" then
		return false, "Reinstatement is only available during an active shift."
	end
	if currentPhase == "Lobby" or currentPhase == "Victory" or currentPhase == "Failed" then
		return false, "Shift has already concluded."
	end
	if LobbyService.isPlayerInLobby(player) then
		return false, "Associate is currently in the lobby."
	end
	local rec = PlayerStateService.get(player)
	if not rec then
		return false, "Associate record unavailable."
	end
	if rec.alive then
		return false, "Associate is already active on shift."
	end
	if rec.escaped then
		return false, "Associate has already extracted."
	end

	local safeCFrame = computeSafeReinstatementCFrame()
	if reinstatePlayerStateCallback then
		local ok = reinstatePlayerStateCallback(player, safeCFrame)
		if not ok then
			return false, "Unable to reinstate associate character."
		end
	else
		rec.alive = true
		rec.deathProcessed = false
		rec.escaped = false
		rec.carryingDocument = nil
		rec.suspicion = 0
		rec.stamina = Constants.MOVEMENT.MaxStamina
		rec.exhausted = false
		rec.posture = "Walk"
		rec.disrupted = false
		rec.disruptedUntil = 0

		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hum or hum.Health <= 0 then
			player:LoadCharacterAsync()
			char = player.Character or player.CharacterAdded:Wait()
			hum = char and char:FindFirstChildOfClass("Humanoid")
		end
		if char then
			char:SetAttribute("DeadIsolated", false)
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.Anchored = false
			end
			char:PivotTo(safeCFrame)
			if hum then
				hum.Health = hum.MaxHealth
				hum.WalkSpeed = Constants.MOVEMENT.WalkSpeed
				hum.JumpPower = 50
			end
		end
	end

	spectateIndexByPlayer[player] = nil
	if overrideRecheckCallback then
		overrideRecheckCallback()
	end
	ShiftService.evaluateProgression()
	ShiftService.broadcastSnapshots()

	if remotes then
		remotes.Notification:FireClient(player, "CONTINUITY REINSTATEMENT COMPLETE. RESUME SHIFT.", false)
		for _, other in ipairs(PlayerStateService.getAll()) do
			if other.player ~= player and not LobbyService.isPlayerInLobby(other.player) then
				remotes.Notification:FireClient(
					other.player,
					string.format("%s (%s) REINSTATED TO ANNEX 06.", player.DisplayName, rec.employeeId),
					false
				)
			end
		end
	end

	return true, nil
end

function ShiftService.getMode(): Types.GameMode
	return currentMode
end

function ShiftService.getPhase(): Types.ShiftPhase
	return currentPhase
end

function ShiftService.getTension(): number
	return tension
end

function ShiftService.isLockdownActive(): boolean
	return lockdownActive
end

function ShiftService.isOverrideComplete(): boolean
	return overrideComplete
end

function ShiftService.setEnemyStateLabel(stateName: string)
	enemyStateLabel = stateName
end

function ShiftService.getActiveHumanCount(): number
	local count = 0
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) then
			count += 1
		end
	end
	return count
end

function ShiftService.getScaling(): Types.ScalingProfile
	local humans = math.max(1, ShiftService.getActiveHumanCount())
	return ShiftLogic.getScalingForPlayerCount(humans)
end

function ShiftService.emitDialogue(speaker: string, role: string, text: string, duration: number?, urgent: boolean?)
	if not remotes then
		return
	end
	local payload: Types.DialogueCuePayload = {
		speaker = speaker,
		role = role,
		text = text,
		duration = duration or 5.5,
		urgent = urgent,
	}
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) then
			remotes.DialogueCue:FireClient(rec.player, payload)
		end
	end
end

function ShiftService.playCinematicForStoryPlayers(cinematicKey: string, fallback: Types.CinematicCuePayload)
	if not remotes then
		return
	end
	local markers: { { index: number, pos: { number }, lookAt: { number } } } = {}
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.CinematicCamera)) do
		if inst:IsA("BasePart") and tostring(inst:GetAttribute("CinematicId") or "") == cinematicKey then
			local shotIdx = tonumber(inst:GetAttribute("ShotIndex")) or (#markers + 1)
			local lookAttr = inst:GetAttribute("LookAt")
			local lookPos = if typeof(lookAttr) == "Vector3"
				then { lookAttr.X, lookAttr.Y, lookAttr.Z }
				else { inst.Position.X, inst.Position.Y, inst.Position.Z - 20 }
			table.insert(markers, {
				index = shotIdx,
				pos = { inst.Position.X, inst.Position.Y, inst.Position.Z },
				lookAt = lookPos,
			})
		end
	end
	table.sort(markers, function(a, b)
		return a.index < b.index
	end)

	local resolvedShots: { Types.CinematicShot } = {}
	for i, shot in ipairs(fallback.shots) do
		local marker = markers[i]
		table.insert(resolvedShots, {
			title = shot.title,
			subtitle = shot.subtitle,
			duration = shot.duration,
			cameraPos = if marker then marker.pos else shot.cameraPos,
			lookAt = if marker then marker.lookAt else shot.lookAt,
		})
	end

	local payload: Types.CinematicCuePayload = {
		cinematicId = fallback.cinematicId,
		skippable = fallback.skippable,
		shots = resolvedShots,
	}

	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) then
			remotes.CinematicCue:FireClient(rec.player, payload)
		end
	end
end

function ShiftService.markTaskCompleted(taskKey: string): boolean
	if currentPhase == "Lobby" or completedTaskFlags[taskKey] then
		return false
	end
	completedTaskFlags[taskKey] = true
	tasksCompleted += 1
	ShiftService.evaluateProgression()
	ShiftService.broadcastSnapshots()
	return true
end

function ShiftService.recordEvidence(evidenceId: string): boolean
	local key = "Evidence_" .. evidenceId
	if currentPhase == "Lobby" or completedTaskFlags[key] then
		return false
	end
	completedTaskFlags[key] = true
	evidenceFound += 1
	ShiftService.evaluateProgression()
	ShiftService.broadcastSnapshots()
	return true
end

function ShiftService.markOverrideComplete()
	if overrideComplete or currentPhase == "Lobby" then
		return
	end
	overrideComplete = true
	lockdownActive = false
	ShiftService.evaluateProgression()
	ShiftService.broadcastSnapshots()
end

function ShiftService.notifyAll(message: string, isAlert: boolean?)
	if not remotes then
		return
	end
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) then
			remotes.Notification:FireClient(rec.player, message, isAlert)
		end
	end
end

local function emitPhaseBeat(phase: Types.ShiftPhase)
	local beatData = StoryData.PHASE_BEATS[phase]
	if beatData then
		currentStoryBeat = beatData.beat
		ShiftService.emitDialogue(beatData.speaker, beatData.role, beatData.text, 6.2, beatData.urgent)
	end
end

function ShiftService.evaluateProgression()
	if currentMode == "Lobby" or currentPhase == "Lobby" then
		return
	end

	local scaling = ShiftService.getScaling()
	local availableEvidence = #CollectionService:GetTagged(Constants.TAGS.Evidence)
	tasksTarget = scaling.tasksTarget
	evidenceTarget = math.min(scaling.evidenceTarget, math.max(1, availableEvidence))

	local allPlayers = PlayerStateService.getAll()
	local clockedIn = 0
	local alive = 0
	local escaped = 0
	local maxSuspicion = 0

	for _, rec in ipairs(allPlayers) do
		if LobbyService.isPlayerInLobby(rec.player) then
			continue
		end
		if rec.clockedIn then
			clockedIn += 1
		end
		if rec.alive and not rec.escaped then
			alive += 1
		end
		if rec.escaped then
			escaped += 1
		end
		if rec.suspicion > maxSuspicion then
			maxSuspicion = rec.suspicion
		end
	end

	local nextPhase = ShiftLogic.computeNextPhase({
		phase = currentPhase,
		clockedInCount = clockedIn,
		aliveCount = alive,
		escapedCount = escaped,
		tasksCompleted = tasksCompleted,
		tasksTarget = tasksTarget,
		evidenceFound = evidenceFound,
		evidenceTarget = evidenceTarget,
		overrideComplete = overrideComplete,
		timeRemaining = timeRemaining,
	})

	local progressRatio = math.clamp((tasksCompleted + evidenceFound) / math.max(1, tasksTarget + evidenceTarget), 0, 1)
	tension = ShiftLogic.computeTension(nextPhase, maxSuspicion, progressRatio)

	if nextPhase ~= currentPhase then
		local oldPhase = currentPhase
		currentPhase = nextPhase

		if nextPhase == "Routine" then
			ShiftService.notifyAll("SHIFT STARTED — COMPLETE ASSIGNMENTS IN 01 INDEX & 02 AUDIT", false)
		elseif nextPhase == "Anomalies" then
			ShiftService.notifyAll("MEMO: IRREGULARITIES LOGGED IN 03 ASSAY. LOCATE L2 CLEARANCE.", true)
		elseif nextPhase == "Investigation" then
			ShiftService.notifyAll("CONTINUITY ALERT: RECOVER SUBJECT EVIDENCE LOGS IN ANNEX 06.", true)
		elseif nextPhase == "Lockdown" then
			lockdownActive = true
			if remotes then
				for _, member in allPlayers do
					if LobbyService.isPlayerInLobby(member.player) then
						continue
					end
					remotes.HorrorCue:FireClient(member.player, {
						kind = "Lockdown",
						intensity = 1,
						message = "ANNEX 06 LOCKDOWN ENGAGED — OVERRIDE CONSOLE IN 04 WATCH (L3 REQUIRED)",
					})
				end
			end
		elseif nextPhase == "Escape" then
			lockdownActive = false
			ShiftService.notifyAll("LOCKDOWN LIFTED — REACH NORTH LIFT / 06 TO ESCAPE!", true)
		elseif nextPhase == "Victory" then
			lockdownActive = false
			for _, rec in ipairs(allPlayers) do
				if not LobbyService.isPlayerInLobby(rec.player) then
					ProgressionService.recordChapterVictory(rec.player, currentChapterId)
				end
			end
			ShiftService.playCinematicForStoryPlayers("Victory", StoryData.CINEMATICS.Victory)
		elseif nextPhase == "Failed" then
			lockdownActive = false
			for _, rec in ipairs(allPlayers) do
				if not LobbyService.isPlayerInLobby(rec.player) then
					ProgressionService.recordShiftFailure(rec.player)
				end
			end
		end

		emitPhaseBeat(nextPhase)

		for _, cb in ipairs(phaseCallbacks) do
			task.spawn(cb, nextPhase, oldPhase)
		end
	end
end

local function buildObjectivesForPlayer(rec: PlayerStateService.PlayerRecord): { Types.ObjectiveView }
	local list: { Types.ObjectiveView } = {}

	if currentPhase == "Lobby" then
		return list
	end

	if currentPhase == "ClockIn" then
		table.insert(list, {
			id = "clock_in",
			kind = "ClockIn",
			title = "Clock in at South Lift Kiosk",
			department = Constants.DEPARTMENTS.Corridor,
			completed = rec.clockedIn,
			cooperative = false,
		})
		return list
	end

	if currentPhase == "Routine" or currentPhase == "Anomalies" then
		table.insert(list, {
			id = "terminal_index",
			kind = "Terminal",
			title = "Quarantine corrupted records",
			department = Constants.DEPARTMENTS.Index,
			completed = completedTaskFlags["Terminal_TERM-01"] == true,
			cooperative = false,
		})
		table.insert(list, {
			id = "document_audit",
			kind = "Document",
			title = "Deliver classified dossier",
			department = Constants.DEPARTMENTS.Audit,
			completed = completedTaskFlags["Document_DOC-01"] == true,
			cooperative = false,
		})
		table.insert(list, {
			id = "repair_equip",
			kind = "Repair",
			title = "Calibrate malfunctioning relay",
			department = Constants.DEPARTMENTS.Assay,
			completed = completedTaskFlags["Repair_EQ-01"] == true,
			cooperative = false,
		})
		table.insert(list, {
			id = "inspect_machinery",
			kind = "Inspect",
			title = "Inspect bio-containment unit",
			department = Constants.DEPARTMENTS.Assay,
			completed = completedTaskFlags["Inspect_MACH-01"] == true,
			cooperative = false,
		})
	end

	if currentPhase == "Anomalies" or currentPhase == "Investigation" then
		table.insert(list, {
			id = "recover_evidence",
			kind = "Evidence",
			title = string.format("Recover logs in Audit and Assay (%d/%d)", evidenceFound, evidenceTarget),
			department = "ANNEX 06",
			completed = evidenceFound >= evidenceTarget,
			cooperative = true,
		})
		if currentPhase == "Investigation" and not recallDiscovered then
			table.insert(list, {
				id = "inspect_recall",
				kind = "Inspect",
				title = "Optional: Ride lift down to Level 07",
				department = "07 RECALL",
				completed = false,
				cooperative = false,
			})
		end
	end

	if currentPhase == "Lockdown" then
		local req = ShiftService.getScaling().overrideRequired
		table.insert(list, {
			id = "override_watch",
			kind = "Override",
			title = if rec.clearance < 2
				then "Collect L2 in Audit, then L3 in Assay"
				elseif rec.clearance < 3 then "Collect L3 in Assay"
				else string.format("Activate override (%d required)", req),
			department = if rec.clearance < 3 then "MAIN CORRIDOR" else Constants.DEPARTMENTS.Watch,
			completed = overrideComplete,
			cooperative = req > 1,
		})
	end

	if currentPhase == "Escape" then
		table.insert(list, {
			id = "escape_lift",
			kind = "Escape",
			title = "Extract via North Lift / 06",
			department = Constants.DEPARTMENTS.Lift,
			completed = rec.escaped,
			cooperative = true,
		})
	end

	if rec.disrupted then
		local contradiction = ShiftLogic.getContradictoryDirective(rec.slot, currentPhase)
		if contradiction then
			table.insert(list, 1, {
				id = "disrupted_memo",
				kind = "Inspect",
				title = contradiction,
				department = "PRIORITY",
				completed = false,
				cooperative = false,
				distorted = true,
			})
		end
	end

	return list
end

function ShiftService.broadcastSnapshots()
	if not remotes then
		return
	end
	local allPlayers = PlayerStateService.getAll()
	local scaling = ShiftService.getScaling()
	local roster: { Types.DepartmentMemberView } = {}

	if rosterProvider then
		roster = rosterProvider()
	else
		for _, rec in ipairs(allPlayers) do
			if not LobbyService.isPlayerInLobby(rec.player) then
				table.insert(roster, {
					employeeId = rec.employeeId,
					displayName = rec.player.DisplayName,
					clearance = rec.clearance,
					alive = rec.alive,
					escaped = rec.escaped,
					isAi = false,
				})
			end
		end
	end

	for _, rec in ipairs(allPlayers) do
		local inLobby = LobbyService.isPlayerInLobby(rec.player)
		local snapshot: Types.ShiftSnapshot = {
			mode = if inLobby then "Lobby" else currentMode,
			chapterId = currentChapterId,
			chapterTitle = currentChapterTitle,
			storyBeat = currentStoryBeat,
			phase = if inLobby then "Lobby" else currentPhase,
			shiftNumber = shiftNumber,
			timeRemaining = timeRemaining,
			tension = tension,
			lockdownActive = lockdownActive,
			overrideComplete = overrideComplete,
			tasksCompleted = tasksCompleted,
			tasksTarget = tasksTarget,
			evidenceFound = evidenceFound,
			evidenceTarget = evidenceTarget,
			enemyState = enemyStateLabel,
			humanCount = scaling.humanCount,
			aiCount = scaling.aiCount,
			selfState = {
				userId = rec.player.UserId,
				employeeId = rec.employeeId,
				clearance = rec.clearance,
				suspicion = rec.suspicion,
				stamina = rec.stamina,
				alive = rec.alive,
				carryingDocument = rec.carryingDocument,
				escaped = rec.escaped,
				disrupted = rec.disrupted,
				evidenceCount = rec.evidenceCount,
			},
			objectives = if inLobby then {} else buildObjectivesForPlayer(rec),
			roster = roster,
			recallDiscovered = recallDiscovered,
		}
		remotes.ShiftSnapshot:FireClient(rec.player, snapshot)
	end
end

function ShiftService.beginStoryChapter(players: { Player }, chapterId: string)
	currentMode = "Story"
	currentChapterId = chapterId
	for _, ch in ipairs(StoryData.CHAPTERS) do
		if ch.id == chapterId then
			currentChapterTitle = ch.title
			break
		end
	end

	local oldPhase = currentPhase
	currentPhase = "ClockIn"
	timeRemaining =
		ShiftLogic.computeShiftDuration(Constants.SHIFT_DURATION_SECONDS, hasProtocolModifier("tighter_clock"))
	tension = 0.05
	lockdownActive = false
	overrideComplete = false
	tasksCompleted = 0
	evidenceFound = 0
	table.clear(completedTaskFlags)

	local scaling = ShiftService.getScaling()
	local availableEvidence = #CollectionService:GetTagged(Constants.TAGS.Evidence)
	tasksTarget = scaling.tasksTarget
	evidenceTarget = math.min(scaling.evidenceTarget, math.max(1, availableEvidence))
	recallDiscovered = false

	for i, p in ipairs(players) do
		local rec = PlayerStateService.get(p)
		if rec then
			rec.clearance = 1
			rec.suspicion = 0
			rec.stamina = Constants.MOVEMENT.MaxStamina
			rec.exhausted = false
			rec.alive = true
			rec.deathProcessed = false
			rec.clockedIn = false
			rec.escaped = false
			rec.carryingDocument = nil
			rec.disrupted = false
			p:SetAttribute("ClearanceLevel", 1)
			local char = p.Character
			if char then
				char:SetAttribute("DeadIsolated", false)
				local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and root.Anchored then
					root.Anchored = false
				end
				char:PivotTo(CFrame.lookAt(Vector3.new((i - 1) * 2.2 - 2.2, 4.6, 42), Vector3.new(0, 4.6, 0)))
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Health = hum.MaxHealth
					hum.WalkSpeed = Constants.MOVEMENT.WalkSpeed
					hum.JumpPower = 50
				end
			end
		end
	end

	for _, cb in ipairs(resetCallbacks) do
		task.spawn(cb)
	end
	if shiftResetCallback then
		task.spawn(shiftResetCallback)
	end
	for _, cb in ipairs(phaseCallbacks) do
		task.spawn(cb, currentPhase, oldPhase)
	end

	table.clear(arrivalCinematicActiveFor)
	table.clear(spectateIndexByPlayer)
	for _, p in ipairs(players) do
		arrivalCinematicActiveFor[p] = true
	end
	ShiftService.playCinematicForStoryPlayers("Arrival", StoryData.CINEMATICS.Arrival)
	-- Fallback delivery if player watches the full Arrival film without skipping
	local arrivalTotal = 0
	for _, shot in ipairs(StoryData.CINEMATICS.Arrival.shots) do
		arrivalTotal += shot.duration
	end
	task.delay(arrivalTotal + 0.6, function()
		if currentPhase ~= "ClockIn" then
			return
		end
		for _, p in ipairs(players) do
			if arrivalCinematicActiveFor[p] then
				arrivalCinematicActiveFor[p] = nil
				if p.Parent == Players and not LobbyService.isPlayerInLobby(p) and remotes then
					local beatData = StoryData.PHASE_BEATS.ClockIn
					if beatData then
						currentStoryBeat = beatData.beat
						remotes.DialogueCue:FireClient(p, {
							speaker = beatData.speaker,
							role = beatData.role,
							text = beatData.text,
							duration = 6.2,
							urgent = beatData.urgent,
							npcId = "npc_supervisor",
							lineKey = "ClockIn",
						})
					end
				end
			end
		end
	end)
	ShiftService.broadcastSnapshots()
end

function ShiftService.adminForcePhase(targetPhase: Types.ShiftPhase): boolean
	local oldPhase = currentPhase
	currentMode = if targetPhase == "Lobby" then "Lobby" else "Story"
	currentPhase = targetPhase
	lockdownActive = targetPhase == "Lockdown"
	overrideComplete = targetPhase == "Escape" or targetPhase == "Victory"
	if targetPhase == "Anomalies" then
		tension = math.max(tension, 0.45)
	elseif targetPhase == "Investigation" then
		tension = math.max(tension, 0.65)
	elseif targetPhase == "Lockdown" or targetPhase == "Escape" then
		tension = math.max(tension, 0.9)
	elseif targetPhase == "ClockIn" or targetPhase == "Routine" then
		tension = 0.1
	end
	for _, cb in ipairs(phaseCallbacks) do
		task.spawn(cb, currentPhase, oldPhase)
	end
	emitPhaseBeat(currentPhase)
	ShiftService.broadcastSnapshots()
	return true
end

function ShiftService.resetShift()
	if resetPending then
		return
	end
	resetPending = true
	shiftNumber += 1
	local oldPhase = currentPhase
	currentPhase = "ClockIn"
	timeRemaining =
		ShiftLogic.computeShiftDuration(Constants.SHIFT_DURATION_SECONDS, hasProtocolModifier("tighter_clock"))
	tension = 0.05
	lockdownActive = false
	overrideComplete = false
	tasksCompleted = 0
	evidenceFound = 0
	table.clear(completedTaskFlags)

	local scaling = ShiftService.getScaling()
	local availableEvidence = #CollectionService:GetTagged(Constants.TAGS.Evidence)
	tasksTarget = scaling.tasksTarget
	evidenceTarget = math.min(scaling.evidenceTarget, math.max(1, availableEvidence))
	recallDiscovered = false

	PlayerStateService.resetAllForNewShift(
		CFrame.lookAt(Vector3.new(0, 4.6, 42), Vector3.new(0, 4.6, 0)),
		LobbyService.isPlayerInLobby
	)
	for _, cb in ipairs(resetCallbacks) do
		task.spawn(cb)
	end
	if shiftResetCallback then
		task.spawn(shiftResetCallback)
	end
	for _, cb in ipairs(phaseCallbacks) do
		task.spawn(cb, currentPhase, oldPhase)
	end
	emitPhaseBeat("ClockIn")
	table.clear(arrivalCinematicActiveFor)
	table.clear(spectateIndexByPlayer)
	ShiftService.notifyAll(string.format("SHIFT %02d INITIALIZED — CLOCK IN TO BEGIN", shiftNumber), false)
	ShiftService.broadcastSnapshots()
	resetPending = false
end

function ShiftService.handleDeparture()
	if currentMode ~= "Story" then
		return
	end
	if ShiftService.getActiveHumanCount() == 0 then
		local oldPhase = currentPhase
		currentMode = "Lobby"
		currentPhase = "Lobby"
		currentStoryBeat = "00 — RECRUITMENT ATRIUM"
		lockdownActive = false
		tension = 0
		for _, cb in phaseCallbacks do
			task.spawn(cb, "Lobby", oldPhase)
		end
	else
		if overrideRecheckCallback then
			overrideRecheckCallback()
		end
		ShiftService.evaluateProgression()
	end
	if rosterChanged then
		rosterChanged()
	end
	ShiftService.broadcastSnapshots()
end

function ShiftService.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap

	LobbyService.setLaunchCallback(function(departingPlayers: { Player }, chapterId: string)
		ShiftService.beginStoryChapter(departingPlayers, chapterId)
	end)

	LobbyService.setReturnCallback(function(player: Player)
		PlayerStateService.releaseCharacter(player)
		ShiftService.handleDeparture()
	end)

	PlayerStateService.setStateChangedCallback(function()
		if overrideRecheckCallback then
			overrideRecheckCallback()
		end
		ShiftService.evaluateProgression()
		ShiftService.broadcastSnapshots()
	end)

	PlayerStateService.setCaptureDeathCallback(function(player: Player, killerPos: Vector3?, killerLook: Vector3?)
		if not remotes or LobbyService.isPlayerInLobby(player) then
			return
		end
		local rec = PlayerStateService.get(player)
		if not rec then
			return
		end
		local survivors: { Types.SpectateTeammate } = {}
		local escapedCount = 0
		for _, other in ipairs(PlayerStateService.getAll()) do
			if other.player == player or LobbyService.isPlayerInLobby(other.player) then
				continue
			end
			if other.escaped then
				escapedCount += 1
			elseif other.alive then
				table.insert(survivors, {
					userId = other.player.UserId,
					displayName = other.player.DisplayName,
					employeeId = other.employeeId,
				})
			end
		end
		local teamWiped = #survivors == 0 and escapedCount == 0
		local payload: Types.CaptureDeathPayload = {
			employeeId = rec.employeeId,
			killerName = "Mr. Crane (PROCTOR-06)",
			killerPos = if killerPos then { killerPos.X, killerPos.Y, killerPos.Z } else nil,
			killerLook = if killerLook then { killerLook.X, killerLook.Y, killerLook.Z } else nil,
			canSpectate = #survivors > 0,
			survivingTeammates = survivors,
			teamWiped = teamWiped,
		}
		remotes.PlayerCaptured:FireClient(player, payload)
		if overrideRecheckCallback then
			overrideRecheckCallback()
		end
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		task.delay(0.5, function()
			if player.Parent == Players and handbookSyncCallback then
				handbookSyncCallback(player, currentPhase)
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		clearResetRate(player)
		clearSkipRate(player)
		clearSpectateRate(player)
		arrivalCinematicActiveFor[player] = nil
		spectateIndexByPlayer[player] = nil
		task.defer(ShiftService.handleDeparture)
	end)

	remoteMap.SkipCinematic.OnServerEvent:Connect(function(player: Player)
		if not allowSkipCinematic(player) or LobbyService.isPlayerInLobby(player) then
			return
		end
		if arrivalCinematicActiveFor[player] then
			arrivalCinematicActiveFor[player] = nil
			if currentPhase == "ClockIn" then
				local beatData = StoryData.PHASE_BEATS.ClockIn
				if beatData then
					currentStoryBeat = beatData.beat
					remoteMap.DialogueCue:FireClient(player, {
						speaker = beatData.speaker,
						role = beatData.role,
						text = beatData.text,
						duration = 6.2,
						urgent = beatData.urgent,
						npcId = "npc_supervisor",
						lineKey = "ClockIn",
					})
				end
			end
		end
	end)

	remoteMap.SpectateAction.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if not allowSpectateRemote(player) or LobbyService.isPlayerInLobby(player) then
			return
		end
		local rec = PlayerStateService.get(player)
		if not rec or rec.alive or typeof(payload) ~= "table" then
			return
		end
		local action = (payload :: any).action
		if action ~= "Next" and action ~= "Prev" and action ~= "Stop" then
			return
		end
		if action == "Stop" then
			spectateIndexByPlayer[player] = nil
			return
		end
		local targets: { PlayerStateService.PlayerRecord } = {}
		for _, other in ipairs(PlayerStateService.getAll()) do
			if not LobbyService.isPlayerInLobby(other.player) and other.alive and not other.escaped then
				table.insert(targets, other)
			end
		end
		if #targets == 0 then
			return
		end
		local cur = spectateIndexByPlayer[player] or 1
		local delta = if action == "Next" then 1 else -1
		local nxt = ((cur - 1 + delta) % #targets) + 1
		spectateIndexByPlayer[player] = nxt
		local chosen = targets[nxt]
		if chosen and remotes then
			remotes.Notification:FireClient(
				player,
				string.format("SPECTATING %s (%s)", chosen.player.DisplayName, chosen.employeeId),
				false
			)
		end
	end)

	remoteMap.RequestReset.OnServerEvent:Connect(function(player: Player)
		if not allowResetRemote(player) or LobbyService.isPlayerInLobby(player) then
			return
		end
		if currentPhase == "Victory" or currentPhase == "Failed" then
			ShiftService.resetShift()
		end
	end)

	local broadcastAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		if
			currentPhase ~= "Lobby"
			and currentPhase ~= "ClockIn"
			and currentPhase ~= "Victory"
			and currentPhase ~= "Failed"
		then
			timeRemaining = math.max(0, timeRemaining - dt)
			if timeRemaining <= 0 then
				ShiftService.evaluateProgression()
			end
		end

		broadcastAccum += dt
		if broadcastAccum >= 0.25 then
			broadcastAccum = 0
			if not recallDiscovered and currentMode == "Story" then
				for _, rec in ipairs(PlayerStateService.getAll()) do
					if not LobbyService.isPlayerInLobby(rec.player) then
						local char = rec.player.Character
						local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
						if root and root.Position.Y < -10 then
							recallDiscovered = true
							ShiftService.emitDialogue(
								"Dr. Nadia Kestrel",
								"Assay Researcher",
								"You made it down to Level 07 — the Recall Ward. Those tape banks aren't backups of data. They're backups of us.",
								6.8,
								true
							)
							local enc = StoryData.ENCOUNTERS.PeripheralDisturbance
							ShiftService.emitEncounterCue({
								encounterId = enc.id,
								stage = enc.stage,
								kind = enc.kind,
								headline = enc.headline,
								detail = enc.detail,
								origin = { root.Position.X, root.Position.Y, root.Position.Z },
								duration = enc.duration,
							})
							break
						end
					end
				end
			end
			ShiftService.broadcastSnapshots()
		end
	end)
end

return ShiftService
