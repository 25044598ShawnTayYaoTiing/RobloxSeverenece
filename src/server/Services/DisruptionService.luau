--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local LobbyService = require("./LobbyService")
local PlayerStateService = require("./PlayerStateService")
local ShiftService = require("./ShiftService")

local DisruptionService = {}

type BleedEntry = {
	headline: string,
	detail: string,
}

local OUTSIDE_MEMORY_FLASHES: { BleedEntry } = {
	{
		headline = "PARTITION BLEED DETECTED",
		detail = "Rain on warm pavement. Headlights crossing wet asphalt, then fluorescent hum. Check the evidence logs to anchor your shift.",
	},
	{
		headline = "A BRIEF OUTSIDE MEMORY...",
		detail = "A brass hallway key you do not recognize, cold in your palm. Several minutes vanished from your desk log.",
	},
	{
		headline = "CONTINUITY LAPSE",
		detail = "A dentist waiting room. An aquarium humming behind pale blue chairs. You briefly remembered deciding not to come to work today.",
	},
	{
		headline = "SENSORY PARTITION DRIFT",
		detail = "The sharp smell of cedar shavings and a screen door latching shut. Review physical transcripts in Annex 06 before it fades.",
	},
	{
		headline = "UNLOGGED RECOLLECTION",
		detail = "Rain on a windshield. A voice calling your first name from the passenger seat. Compare today's directive with your coworkers.",
	},
	{
		headline = "MEMORY BOUNDARY VARIANCE",
		detail = "A chipped ceramic mug beside a kitchen window at dusk. Management reminds you that personal mornings are non-billable.",
	},
}

local SLOT_ASYMMETRIC_DIRECTIVES: { [number]: { string } } = {
	[1] = {
		"MEMO 06-1A: Leave 02 AUDIT trays unlatched for evening courier review. Do not notify 01 INDEX.",
		"COMPLIANCE NOTE: Your badge clearance was downgraded to provisional at 07:59. Avoid discussing this with colleagues.",
		"FLOOR DIRECTIVE: Proceed to 03 ASSAY alone. Your department roster has been temporarily consolidated.",
	},
	[2] = {
		"MEMO 06-2B: Confirm all 02 AUDIT trays remain latched. Unsealed folders indicate associate partition drift.",
		"COMPLIANCE NOTE: Associate M-0601 submitted an unauthorized transfer request. Retain physical custody of all dossiers.",
		"FLOOR DIRECTIVE: Remain near 01 INDEX. 03 ASSAY was sealed for air-quality balancing last quarter.",
	},
	[3] = {
		"MEMO 06-3C: Report directly to LIFT / 06 if ceiling output dims. Your teammates have already been cleared early.",
		"COMPLIANCE NOTE: Do not answer intercom pages addressed to your badge number until 04 WATCH confirms parity.",
		"FLOOR DIRECTIVE: Inspect 04 WATCH independently. Corridor cameras are currently in courtesy maintenance.",
	},
	[4] = {
		"MEMO 06-4D: Avoid LIFT / 06 until 03 ASSAY calibration concludes. Express lift access is restricted to supervisors.",
		"COMPLIANCE NOTE: You already completed this shift yesterday. Verify the archived subject logs before signing out.",
		"FLOOR DIRECTIVE: Wait near your assigned terminal. Management rarely sends the same instruction to two desks.",
	},
}

local CHRONOMETER_SLIPS: { BleedEntry } = {
	{
		headline = "CHRONOMETER SYNC — 07:59",
		detail = "Department wall clocks have reverted to 07:59. Your consecutive shift ledger reads 419 DAYS.",
	},
	{
		headline = "DUPLICATE CLOCK-IN LOGGED",
		detail = "Badge %s recorded entry at 07:59 and 07:59. Please disregard the earlier associate.",
	},
	{
		headline = "ATTENDANCE LEDGER DRIFT — 419 DAYS",
		detail = "Continuous floor occupancy stands at 419 DAYS with zero recorded egress. Resume assigned duties.",
	},
	{
		headline = "TIMEPIECE CALIBRATION NOTICE",
		detail = "Local terminal clock has reported 07:59 three times this hour. Cognitive continuity remains nominal.",
	},
}

local lastMemoryIdxByPlayer: { [Player]: number } = {}
local lastChronoIdxByPlayer: { [Player]: number } = {}
local lastMemoIdxByPlayer: { [Player]: number } = {}

local function hasProtocolModifier(modifierId: string): boolean
	local raw = workspace:GetAttribute("ActiveProtocolModifiers")
	if typeof(raw) ~= "string" or raw == "" then
		return false
	end
	local target = string.lower(modifierId)
	for token in string.gmatch(raw, "[^,]+") do
		local trimmed = string.lower(string.match(token, "^%s*(.-)%s*$") or "")
		if trimmed == target then
			return true
		end
	end
	return false
end

local function isDisruptionPhase(phase: Types.ShiftPhase): boolean
	return phase ~= "Lobby" and phase ~= "ClockIn" and phase ~= "Routine" and phase ~= "Victory" and phase ~= "Failed"
end

local function isEligiblePlayer(rec: PlayerStateService.PlayerRecord): boolean
	if not rec.alive or rec.escaped then
		return false
	end
	if not rec.player.Parent then
		return false
	end
	if LobbyService.isPlayerInLobby(rec.player) then
		return false
	end
	return true
end

local function pickNonRepeatingIndex(count: number, lastIdx: number?): number
	if count <= 1 then
		return 1
	end
	local idx = math.random(1, count)
	if lastIdx and idx == lastIdx then
		idx = (idx % count) + 1
	end
	return idx
end

local function selectContradictoryDirective(rec: PlayerStateService.PlayerRecord, phase: Types.ShiftPhase): string?
	local baseContradiction = ShiftLogic.getContradictoryDirective(rec.slot, phase)
	local slotBucket = ((math.max(1, rec.slot) - 1) % 4) + 1
	local slotPool = SLOT_ASYMMETRIC_DIRECTIVES[slotBucket]

	if baseContradiction and (not slotPool or math.random() < 0.45) then
		return baseContradiction
	end
	if slotPool and #slotPool > 0 then
		local idx = pickNonRepeatingIndex(#slotPool, lastMemoIdxByPlayer[rec.player])
		lastMemoIdxByPlayer[rec.player] = idx
		return slotPool[idx]
	end
	return baseContradiction
end

local function sendChronometerSlip(rec: PlayerStateService.PlayerRecord, remoteMap: Remotes.RemoteMap)
	local idx = pickNonRepeatingIndex(#CHRONOMETER_SLIPS, lastChronoIdxByPlayer[rec.player])
	lastChronoIdxByPlayer[rec.player] = idx
	local entry = CHRONOMETER_SLIPS[idx]
	local detail = if string.find(entry.detail, "%%s")
		then string.format(entry.detail, rec.employeeId)
		else entry.detail

	remoteMap.DisruptionCue:FireClient(rec.player, {
		kind = "ChronometerSlip",
		duration = 4.2,
		headline = entry.headline,
		detail = detail,
	})
end

function DisruptionService.triggerForPlayer(rec: PlayerStateService.PlayerRecord, remoteMap: Remotes.RemoteMap)
	if not isEligiblePlayer(rec) then
		return
	end
	local phase = ShiftService.getPhase()
	local doubleDrift = hasProtocolModifier("double_drift")
	local now = os.clock()
	rec.disrupted = true
	rec.disruptedUntil = now + (if doubleDrift then 19 else 26)

	local modeRoll = math.random()
	if modeRoll < 0.28 then
		-- Brief chronometer slip followed optionally by an asymmetric memo
		sendChronometerSlip(rec, remoteMap)
		local contradiction = selectContradictoryDirective(rec, phase)
		if contradiction and (doubleDrift or math.random() < 0.55) then
			task.delay(4.4, function()
				if isEligiblePlayer(rec) and rec.disrupted and isDisruptionPhase(ShiftService.getPhase()) then
					remoteMap.DisruptionCue:FireClient(rec.player, {
						kind = "Contradiction",
						duration = 4.2,
						headline = "UPDATED COMPLIANCE DIRECTIVE",
						detail = contradiction,
					})
				end
			end)
		end
	else
		-- Outside-world sensory memory flash (Partition Bleed blackout)
		local idx = pickNonRepeatingIndex(#OUTSIDE_MEMORY_FLASHES, lastMemoryIdxByPlayer[rec.player])
		lastMemoryIdxByPlayer[rec.player] = idx
		local flash = OUTSIDE_MEMORY_FLASHES[idx]

		remoteMap.DisruptionCue:FireClient(rec.player, {
			kind = "Blackout",
			duration = 2.6,
			headline = flash.headline,
			detail = flash.detail,
		})

		local contradiction = selectContradictoryDirective(rec, phase)
		if contradiction then
			task.delay(3.2, function()
				if isEligiblePlayer(rec) and rec.disrupted and isDisruptionPhase(ShiftService.getPhase()) then
					remoteMap.DisruptionCue:FireClient(rec.player, {
						kind = "Contradiction",
						duration = 4.2,
						headline = "UPDATED COMPLIANCE DIRECTIVE",
						detail = contradiction,
					})
				end
			end)
		elseif math.random() < 0.5 then
			task.delay(3.4, function()
				if isEligiblePlayer(rec) and rec.disrupted and isDisruptionPhase(ShiftService.getPhase()) then
					sendChronometerSlip(rec, remoteMap)
				end
			end)
		end
	end

	ShiftService.broadcastSnapshots()
end

function DisruptionService.start(remoteMap: Remotes.RemoteMap)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastMemoryIdxByPlayer[player] = nil
		lastChronoIdxByPlayer[player] = nil
		lastMemoIdxByPlayer[player] = nil
	end)

	ShiftService.onShiftReset(function()
		table.clear(lastMemoryIdxByPlayer)
		table.clear(lastChronoIdxByPlayer)
		table.clear(lastMemoIdxByPlayer)
	end)

	task.spawn(function()
		while true do
			local tension = ShiftService.getTension()
			local doubleDrift = hasProtocolModifier("double_drift")
			local interval = if tension >= 0.7 then math.random(18, 28) else math.random(28, 42)
			if doubleDrift then
				interval = math.max(12, math.floor(interval * 0.65))
			end
			task.wait(interval)

			local phase = ShiftService.getPhase()
			if not isDisruptionPhase(phase) then
				continue
			end

			local candidates: { PlayerStateService.PlayerRecord } = {}
			for _, rec in ipairs(PlayerStateService.getAll()) do
				if isEligiblePlayer(rec) and not rec.disrupted then
					table.insert(candidates, rec)
				end
			end

			if #candidates > 0 then
				-- Target one individual player at a time so different players receive asymmetric info
				local targetIdx = math.random(1, #candidates)
				local target = candidates[targetIdx]
				DisruptionService.triggerForPlayer(target, remoteMap)

				-- Under PV-03 (double_drift), occasionally send an incompatible memo to a second teammate
				if hasProtocolModifier("double_drift") and #candidates >= 2 and math.random() < 0.5 then
					table.remove(candidates, targetIdx)
					local secondTarget = candidates[math.random(1, #candidates)]
					local secondDirective = selectContradictoryDirective(secondTarget, phase)
					if secondDirective then
						task.delay(1.8, function()
							if
								isEligiblePlayer(secondTarget)
								and not secondTarget.disrupted
								and isDisruptionPhase(ShiftService.getPhase())
							then
								secondTarget.disrupted = true
								secondTarget.disruptedUntil = os.clock() + 18
								remoteMap.DisruptionCue:FireClient(secondTarget.player, {
									kind = "Contradiction",
									duration = 4.4,
									headline = "UPDATED COMPLIANCE DIRECTIVE",
									detail = secondDirective,
								})
								ShiftService.broadcastSnapshots()
							end
						end)
					end
				end
			end
		end
	end)
end

return DisruptionService
