--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local LobbyService = require("./LobbyService")
local PlayerStateService = require("./PlayerStateService")
local ShiftService = require("./ShiftService")
local AccessSurveillanceService = require("./AccessSurveillanceService")

local HorrorService = {}

type PropState = {
	part: BasePart,
	originCFrame: CFrame,
	altCFrame: CFrame,
	moved: boolean,
}

type LightBaseline = {
	brightness: number,
	color: Color3,
}

local anomalyProps: { PropState } = {}
local lightBaselines: { [Light]: LightBaseline } = {}
local nextCraneCueAt: { [Player]: number } = {}
local outageToken = 0
local lastPaReminderAt = 0
local lastPaLine = ""

local RESERVE_LIGHT_COLOR = Color3.fromRGB(168, 186, 178)
local CRANE_PROXIMITY_MIN_STUDS = 18
local CRANE_PROXIMITY_MAX_STUDS = 42
local LEVEL_07_Y_THRESHOLD = -10
local LOBBY_Z_THRESHOLD = 100

local TERMINAL_WHISPERS = {
	"> NOTICE\n  YOU ALREADY CLOCKED\n  IN TODAY",
	"> HR RESPONSE\n  YOUR OUTSIDE SELF\n  DECLINED YOUR RESIGNATION",
	"> WELLNESS REMINDER\n  PLEASE ENJOY ALL\n  DEPARTMENTS EQUALLY",
	"> FLOOR SECURITY\n  MR. CRANE IS IN\n  THE CORRIDOR",
	"> ARCHIVE 04\n  EXTERIOR OVERRIDE\n  REMEMBERS YOUR NAME",
}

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

local function scaleAudioIntensity(baseIntensity: number): number
	if hasProtocolModifier("silent_corridors") then
		return math.clamp(baseIntensity * 0.45, 0.12, 1)
	end
	return math.clamp(baseIntensity, 0, 1)
end

local function isActiveAnnexPhase(phase: Types.ShiftPhase): boolean
	return phase ~= "Lobby" and phase ~= "ClockIn" and phase ~= "Victory" and phase ~= "Failed"
end

local function applyLightMood(light: Light, enabled: boolean, blackoutMandate: boolean)
	local baseline = lightBaselines[light]
	if not baseline then
		baseline = {
			brightness = light.Brightness,
			color = light.Color,
		}
		lightBaselines[light] = baseline
	end

	light.Enabled = enabled
	if enabled then
		if blackoutMandate then
			light.Brightness = math.max(0.18, baseline.brightness * 0.35)
			light.Color = baseline.color:Lerp(RESERVE_LIGHT_COLOR, 0.35)
		else
			light.Brightness = baseline.brightness
			light.Color = baseline.color
		end
	end
end

local function setFacilityLightsEnabled(enabled: boolean)
	local blackoutMandate = hasProtocolModifier("blackout_mandate")
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.Light)) do
		-- Only affect Annex 06 / Level 07 lights (Z < 100); keep Recruitment Atrium bright
		if inst:IsA("BasePart") then
			if inst.Position.Z >= LOBBY_Z_THRESHOLD then
				continue
			end
			if not enabled then
				inst.Material = Enum.Material.SmoothPlastic
			elseif blackoutMandate then
				inst.Material = Enum.Material.Glass
			else
				inst.Material = Enum.Material.Neon
			end
			for _, child in ipairs(inst:GetDescendants()) do
				if child:IsA("Light") then
					applyLightMood(child, enabled, blackoutMandate)
				end
			end
		elseif inst:IsA("Light") then
			local parent = inst.Parent
			if parent and parent:IsA("BasePart") and parent.Position.Z >= LOBBY_Z_THRESHOLD then
				continue
			end
			applyLightMood(inst, enabled, blackoutMandate)
		end
	end
end

local function sendToShift(remote: RemoteEvent, ...: any)
	for _, rec in PlayerStateService.getAll() do
		if not LobbyService.isPlayerInLobby(rec.player) then
			remote:FireClient(rec.player, ...)
		end
	end
end

local function flickerLights(remoteMap: Remotes.RemoteMap)
	if workspace:GetAttribute("PowerOutageActive") == true then
		return
	end
	sendToShift(remoteMap.HorrorCue, {
		kind = "Flicker",
		intensity = scaleAudioIntensity(0.5),
	})
	for _ = 1, 3 do
		if workspace:GetAttribute("PowerOutageActive") == true then
			return
		end
		setFacilityLightsEnabled(false)
		task.wait(0.11)
		if workspace:GetAttribute("PowerOutageActive") == true then
			return
		end
		setFacilityLightsEnabled(true)
		task.wait(0.14)
	end
end

local function temporaryPowerFailure(remoteMap: Remotes.RemoteMap)
	outageToken += 1
	local myToken = outageToken
	workspace:SetAttribute("PowerOutageActive", true)

	local message = if hasProtocolModifier("blackout_mandate")
		then "EMERGENCY RESERVE CYCLE — ENGAGE INSPECTION TORCH AND REMAIN CALM"
		else "COURTESY LIGHTING PAUSE — PLEASE REMAIN CALM AT YOUR DESK"

	sendToShift(remoteMap.HorrorCue, {
		kind = "PowerOutage",
		intensity = scaleAudioIntensity(0.9),
		message = message,
	})
	setFacilityLightsEnabled(false)
	task.wait(4.5)

	if outageToken == myToken then
		workspace:SetAttribute("PowerOutageActive", false)
		setFacilityLightsEnabled(true)
	end
end

local function mutateTerminalScreens(remoteMap: Remotes.RemoteMap)
	local msg = TERMINAL_WHISPERS[math.random(1, #TERMINAL_WHISPERS)]
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.Terminal)) do
		for _, desc in ipairs(inst:GetDescendants()) do
			if desc:IsA("TextLabel") then
				desc.Text = msg
			end
		end
	end
	sendToShift(remoteMap.HorrorCue, {
		kind = "TerminalWhisper",
		intensity = scaleAudioIntensity(0.6),
		message = "A NEW COMPLIANCE NOTICE HAS APPEARED ON YOUR TERMINAL",
	})
end

local function emitUncannyPaReminder(remoteMap: Remotes.RemoteMap): boolean
	local now = os.clock()
	local minCooldown = if hasProtocolModifier("silent_corridors") then 52 else 38
	if (now - lastPaReminderAt) < minCooldown then
		return false
	end

	local phase = ShiftService.getPhase()
	local aliveStoryCount = 0
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) and rec.alive and not rec.escaped then
			aliveStoryCount += 1
		end
	end

	local candidates: { string } = {}
	if aliveStoryCount < Constants.DEPARTMENT_SIZE then
		table.insert(
			candidates,
			"ATTENDANCE VERIFICATION COMPLETE. ALL FOUR ASSOCIATES REMAIN ACCOUNTED FOR AT THEIR ASSIGNED STATIONS."
		)
	end
	if
		not ShiftService.isOverrideComplete()
		and (phase == "Routine" or phase == "Anomalies" or phase == "Investigation")
	then
		table.insert(
			candidates,
			"CONGRATULATIONS TO ANNEX 06. TODAY'S REFINEMENT QUOTA HAS BEEN COMPLETED AHEAD OF SCHEDULE. PLEASE REMAIN AT YOUR DESK."
		)
		table.insert(
			candidates,
			"THE EXPRESS LIFT TO LEVEL 01 HAS ARRIVED AT LIFT / 06. DO NOT BOARD WITHOUT SUPERVISOR ESCORT."
		)
	end
	if ShiftService.isLockdownActive() or phase == "Lockdown" or phase == "Escape" then
		table.insert(
			candidates,
			"THANK YOU FOR MAINTAINING COURTEOUS CORRIDOR SILENCE DURING THIS ROUTINE VENTILATION CHECK."
		)
		table.insert(candidates, "ALL BULKHEADS ARE OPERATING NORMALLY. THERE IS NO NEED TO PROCEED TO 04 WATCH.")
	end

	table.insert(
		candidates,
		"THANK YOU FOR YOUR CONTINUED SILENCE DURING THIS MINOR POWER FAULT. FLUORESCENT OUTPUT REMAINS WITHIN OPTIMAL PARAMETERS."
	)
	table.insert(candidates, "FLOOR SECURITY COURTESY NOTICE: MR. CRANE HAS CONCLUDED HIS ROUNDS FOR THE EVENING.")
	table.insert(
		candidates,
		"WELLNESS REMINDER: YOUR OUTSIDE SELF HAS SIGNED TODAY'S OVERTIME EXTENSION. PLEASE ENJOY THE REMAINDER OF YOUR SHIFT."
	)

	-- Avoid repeating the exact same PA line back-to-back
	local filtered: { string } = {}
	for _, line in ipairs(candidates) do
		if line ~= lastPaLine then
			table.insert(filtered, line)
		end
	end
	local pool = if #filtered > 0 then filtered else candidates
	local chosen = pool[math.random(1, #pool)]

	lastPaReminderAt = now
	lastPaLine = chosen

	local dialoguePayload: Types.DialogueCuePayload = {
		speaker = "ANNEX 06 PA",
		role = "COMPLIANCE INTERCOM",
		text = chosen,
		duration = 5.4,
		urgent = false,
	}
	sendToShift(remoteMap.DialogueCue, dialoguePayload)
	sendToShift(remoteMap.HorrorCue, {
		kind = "IntercomNotice",
		intensity = scaleAudioIntensity(0.28),
		message = chosen,
	})
	return true
end

local function pollCraneProximityCues(remoteMap: Remotes.RemoteMap)
	local phase = ShiftService.getPhase()
	if not isActiveAnnexPhase(phase) then
		return
	end

	local crane = workspace:FindFirstChild("MrCrane")
	if not crane or not crane:IsA("Model") then
		return
	end
	local craneRoot = (crane:FindFirstChild("HumanoidRootPart") or crane.PrimaryPart) :: BasePart?
	if not craneRoot or craneRoot.Position.Y < LEVEL_07_Y_THRESHOLD then
		return
	end

	local now = os.clock()
	local silentCorridors = hasProtocolModifier("silent_corridors")
	local cranePos = craneRoot.Position
	local origin = { cranePos.X, cranePos.Y, cranePos.Z }

	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(rec.player) then
			continue
		end
		local char = rec.player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end
		if root.Position.Y < LEVEL_07_Y_THRESHOLD or root.Position.Z >= LOBBY_Z_THRESHOLD then
			continue
		end

		local dist = (root.Position - cranePos).Magnitude
		if dist < CRANE_PROXIMITY_MIN_STUDS or dist > CRANE_PROXIMITY_MAX_STUDS then
			continue
		end

		local cooldownUntil = nextCraneCueAt[rec.player] or 0
		if now < cooldownUntil then
			continue
		end

		local cooldown = if silentCorridors then math.random(12, 16) else math.random(9, 14)
		nextCraneCueAt[rec.player] = now + cooldown

		local closeness = math.clamp(
			1 - ((dist - CRANE_PROXIMITY_MIN_STUDS) / (CRANE_PROXIMITY_MAX_STUDS - CRANE_PROXIMITY_MIN_STUDS)),
			0,
			1
		)
		local intensity = scaleAudioIntensity(0.22 + closeness * 0.32)

		local cueRoll = math.random()
		if cueRoll < 0.5 then
			remoteMap.HorrorCue:FireClient(rec.player, {
				kind = "Footsteps",
				intensity = intensity,
				origin = origin,
			})
		elseif cueRoll < 0.8 then
			remoteMap.HorrorCue:FireClient(rec.player, {
				kind = "TensionPulse",
				intensity = intensity,
				origin = origin,
			})
		else
			remoteMap.HorrorCue:FireClient(rec.player, {
				kind = "MonitorGlitch",
				intensity = intensity,
				origin = origin,
			})
		end
	end
end

local function relocateUnobservedProps()
	local players = PlayerStateService.getAll()
	for _, prop in ipairs(anomalyProps) do
		if not prop.part.Parent then
			continue
		end
		local observed = false
		for _, rec in ipairs(players) do
			local char = rec.player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - prop.part.Position).Magnitude < 26 then
				observed = true
				break
			end
		end
		if not observed then
			prop.moved = not prop.moved
			prop.part.CFrame = if prop.moved then prop.altCFrame else prop.originCFrame
		end
	end
end

function HorrorService.start(remoteMap: Remotes.RemoteMap)
	workspace:SetAttribute("PowerOutageActive", false)

	local function registerProp(inst: Instance)
		local part = if inst:IsA("BasePart")
			then inst
			elseif inst:IsA("Model") then (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true))
			else nil
		if not part then
			return
		end
		local offsetAttr = inst:GetAttribute("AltOffset")
		local altOffset = if typeof(offsetAttr) == "Vector3" then offsetAttr else Vector3.new(3.5, 0, -2.5)
		table.insert(anomalyProps, {
			part = part,
			originCFrame = part.CFrame,
			altCFrame = part.CFrame * CFrame.new(altOffset) * CFrame.Angles(0, math.rad(28), 0),
			moved = false,
		})
	end

	CollectionService:GetInstanceAddedSignal(Constants.TAGS.AnomalyProp):Connect(registerProp)
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.AnomalyProp)) do
		task.spawn(registerProp, inst)
	end

	workspace:GetAttributeChangedSignal("ActiveProtocolModifiers"):Connect(function()
		if workspace:GetAttribute("PowerOutageActive") ~= true then
			setFacilityLightsEnabled(true)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		nextCraneCueAt[player] = nil
	end)

	ShiftService.onShiftReset(function()
		outageToken += 1
		workspace:SetAttribute("PowerOutageActive", false)
		table.clear(nextCraneCueAt)
		lastPaReminderAt = 0
		lastPaLine = ""
		setFacilityLightsEnabled(true)
		for _, prop in ipairs(anomalyProps) do
			if prop.part.Parent then
				prop.moved = false
				prop.part.CFrame = prop.originCFrame
			end
		end
	end)

	-- Subtle Mr. Crane (PROCTOR-06) proximity tension loop
	task.spawn(function()
		while true do
			task.wait(1.25)
			pollCraneProximityCues(remoteMap)
		end
	end)

	-- Paced horror director loop (preserves quiet periods to build tension)
	task.spawn(function()
		while true do
			local phase = ShiftService.getPhase()
			local tension = ShiftService.getTension()
			local waitSeconds = if phase == "ClockIn"
					or phase == "Victory"
					or phase == "Failed"
				then 6
				elseif tension < 0.35 then math.random(22, 34)
				elseif tension < 0.7 then math.random(14, 22)
				else math.random(9, 15)

			if hasProtocolModifier("blackout_mandate") and waitSeconds > 8 then
				waitSeconds = math.max(8, math.floor(waitSeconds * 0.85))
			end

			task.wait(waitSeconds)

			phase = ShiftService.getPhase()
			tension = ShiftService.getTension()
			if not isActiveAnnexPhase(phase) then
				continue
			end

			relocateUnobservedProps()

			local blackoutMandate = hasProtocolModifier("blackout_mandate")
			local roll = math.random()
			if tension < 0.35 then
				if blackoutMandate and roll < 0.22 then
					temporaryPowerFailure(remoteMap)
				elseif roll < 0.5 then
					flickerLights(remoteMap)
				elseif roll < 0.78 then
					sendToShift(remoteMap.HorrorCue, {
						kind = "Footsteps",
						intensity = scaleAudioIntensity(0.35),
					})
				else
					if not emitUncannyPaReminder(remoteMap) then
						flickerLights(remoteMap)
					end
				end
			elseif tension < 0.75 then
				local outageThreshold = if blackoutMandate then 0.26 else 0.15
				if roll < outageThreshold then
					temporaryPowerFailure(remoteMap)
				elseif roll < 0.48 then
					flickerLights(remoteMap)
				elseif roll < 0.7 then
					mutateTerminalScreens(remoteMap)
				elseif roll < 0.86 then
					if not emitUncannyPaReminder(remoteMap) then
						sendToShift(remoteMap.HorrorCue, {
							kind = "Footsteps",
							intensity = scaleAudioIntensity(0.55),
						})
					end
				else
					sendToShift(remoteMap.HorrorCue, {
						kind = "Footsteps",
						intensity = scaleAudioIntensity(0.6),
					})
				end
			else
				local outageThreshold = if blackoutMandate then 0.42 else 0.32
				if roll < outageThreshold then
					temporaryPowerFailure(remoteMap)
				elseif roll < 0.62 then
					AccessSurveillanceService.triggerBriefDoorLock(6)
					sendToShift(
						remoteMap.Notification,
						"UNSCHEDULED BULKHEAD SEAL — FOR YOUR CONTINUED HARMONY",
						true
					)
				elseif roll < 0.78 then
					mutateTerminalScreens(remoteMap)
				elseif roll < 0.9 then
					if not emitUncannyPaReminder(remoteMap) then
						flickerLights(remoteMap)
					end
				else
					flickerLights(remoteMap)
				end
			end
		end
	end)
end

return HorrorService
