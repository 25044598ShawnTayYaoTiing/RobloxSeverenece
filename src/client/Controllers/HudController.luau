--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerController = require("./PlayerController")
local AudioController = require("./AudioController")
local SoundManager = require("./SoundManager")

local HudController = {}

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local INK = rgb(Constants.PALETTE.Ink)
local TEAL = rgb(Constants.PALETTE.Teal)
local PAPER = rgb(Constants.PALETTE.Paper)
local METAL = rgb(Constants.PALETTE.Metal)
local AMBER = rgb(Constants.PALETTE.Amber)
local MINT = rgb(Constants.PALETTE.Mint)
local ALERT = rgb(Constants.PALETTE.Alert)

local MONO = Enum.Font.Code
local SANS = Enum.Font.GothamMedium
local SANS_BOLD = Enum.Font.GothamBold

-- Matte dark institutional surfaces (0px sharp corners, 1px hairline borders)
local SURFACE_DARK = Color3.fromRGB(14, 22, 26) -- #0E161A
local SURFACE_ELEVATED = Color3.fromRGB(20, 32, 38) -- #142026

-- High-contrast Borderless Typography tokens (Control / Firewatch sterile corporate-thriller)
local TEXT_BRIGHT = Color3.fromRGB(248, 250, 252) -- #F8FAFC
local TEXT_SECONDARY = Color3.fromRGB(226, 232, 240) -- #E2E8F0
local TEXT_EYEBROW = Color3.fromRGB(203, 213, 225) -- #CBD5E1
local TEXT_SCRIM_STROKE = Color3.fromRGB(6, 10, 12)
local WARN_OCHRE = Color3.fromRGB(217, 119, 6) -- #D97706
local DANGER_RED = Color3.fromRGB(220, 38, 38) -- #DC2626
local DANGER_TEXT = Color3.fromRGB(252, 165, 165) -- #FCA5A5

local PHASE_DISPLAY: { [string]: string } = {
	ClockIn = "CLOCK IN",
	Routine = "ROUTINE",
	Anomalies = "ANOMALIES",
	Investigation = "INVESTIGATION",
	Lockdown = "LOCKDOWN",
	Escape = "EXTRACTION",
}

local ROLE_DISPLAY: { [number]: string } = {
	[1] = "Associate (L1)",
	[2] = "Technician (L2)",
	[3] = "Supervisor (L3)",
}

local remotes: Remotes.RemoteMap? = nil

-- HUD labels
local hudGui: ScreenGui? = nil
local badgeScrim: Frame? = nil
local badgeFrame: CanvasGroup? = nil
local badgeHairline: Frame? = nil
local objectivesPanel: Frame? = nil
local crosshairFrame: Frame? = nil
local badgeIdLabel: TextLabel? = nil
local clearanceLabel: TextLabel? = nil
local phaseLabel: TextLabel? = nil
local clockLabel: TextLabel? = nil
local docLabel: TextLabel? = nil
local staminaBar: Frame? = nil
local staminaFill: Frame? = nil
local suspicionBar: Frame? = nil
local suspicionFill: Frame? = nil
local badgeWasVisible = false
local lastAnimatedPhase = ""
local badgeFadeTween: Tween? = nil
local hairlineTween: Tween? = nil
local objectivesContainer: Frame? = nil
local rosterLabel: TextLabel? = nil
local storyBeatLabel: TextLabel? = nil
local toastLabel: TextLabel? = nil
local blackoutOverlay: Frame? = nil
local disruptionBanner: TextLabel? = nil
local lockdownBorder: UIStroke? = nil

-- Modals
local terminalModal: Frame? = nil
local terminalHeader: TextLabel? = nil
local terminalRule: TextLabel? = nil
local terminalAnomaly: TextLabel? = nil
local terminalList: Frame? = nil
local activeTerminalSession: Types.TerminalPuzzle? = nil
local selectedRecordIndices: { [number]: boolean? } = {}

local repairModal: Frame? = nil
local repairHeader: TextLabel? = nil
local repairProgressLabel: TextLabel? = nil
local repairTargetZone: Frame? = nil
local repairNeedle: Frame? = nil
local activeRepairSession: Types.RepairPuzzle? = nil
local repairHits = 0
local repairMarkerPos = 0.1
local repairSweep = -1

local endOverlay: Frame? = nil
local endTitleLabel: TextLabel? = nil
local endDetailLabel: TextLabel? = nil

local mobileControlsFrame: Frame? = nil
local utilityStrip: Frame? = nil
local torchBtn: TextButton? = nil
local torchStroke: UIStroke? = nil
local oversightNoticeGroup: CanvasGroup? = nil
local oversightNoticeLabel: TextLabel? = nil
local oversightNoticeSeq = 0
local oversightNoticeTween: Tween? = nil
local toastSequence = 0
local cctvOverlayActive = false
local deathOverlayActive = false
local lastSelfAlive = true
local lastInStory = false
local lastPhase = "Lobby"

type OversightPingPayload = {
	fromEmployeeId: string?,
	label: string?,
	worldPos: { number }?,
	expiresAt: number?,
}

local function getOptionalRemote(remoteMap: Remotes.RemoteMap?, name: string): RemoteEvent?
	if remoteMap then
		local mapAny = remoteMap :: { [string]: any }
		local ev = mapAny[name]
		if typeof(ev) == "Instance" and ev:IsA("RemoteEvent") then
			return ev
		end
	end
	local folder = ReplicatedStorage:FindFirstChild(Constants.REMOTES.FolderName)
	if folder then
		local found = folder:FindFirstChild(name)
		if found and found:IsA("RemoteEvent") then
			return found
		end
	end
	return nil
end

local function playUiCue(primaryKey: string, fallbackKey: string, volumeScale: number?, pitchOverride: number?)
	if SoundManager.SOUNDS[primaryKey] then
		SoundManager.playUI(primaryKey, volumeScale, pitchOverride)
	else
		SoundManager.playUI(fallbackKey, volumeScale, pitchOverride)
	end
end

local function callSiblingToggle(moduleName: string)
	local parent = script.Parent
	if not parent then
		return
	end
	local mod = parent:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		return
	end
	local ok, ctrl = pcall(require, mod)
	if ok and type(ctrl) == "table" and type(ctrl.toggle) == "function" then
		ctrl.toggle()
	end
end

local function refreshTorchIndicator()
	if not torchBtn then
		return
	end
	local isOn = Players.LocalPlayer:GetAttribute("FlashlightOn") == true
	torchBtn.Text = if isOn then "TORCH [F] · ON" else "TORCH [F] · OFF"
	torchBtn.TextColor3 = if isOn then MINT else PAPER
	torchBtn.BackgroundColor3 = if isOn then SURFACE_ELEVATED else SURFACE_DARK
	if torchStroke then
		torchStroke.Color = if isOn then MINT else METAL
	end
end

local function showOversightPingNotice(payload: OversightPingPayload)
	if not oversightNoticeGroup or not oversightNoticeLabel or (endOverlay and endOverlay.Visible) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local labelText = if type(payload.label) == "string" and payload.label ~= "" then payload.label else "SECTOR SIGNAL"
	local empText = if type(payload.fromEmployeeId) == "string" and payload.fromEmployeeId ~= ""
		then payload.fromEmployeeId
		else "OVERSIGHT"

	oversightNoticeSeq += 1
	local mySeq = oversightNoticeSeq
	if oversightNoticeTween then
		oversightNoticeTween:Cancel()
		oversightNoticeTween = nil
	end

	oversightNoticeLabel.Text = (
		string.gsub(string.format("OVERSIGHT STATIC — %s (%s)", labelText, empText), "%s*//%s*", "  ·  ")
	)
	oversightNoticeGroup.Visible = true
	playUiCue("StaticPing", "AlertChime", 0.72)

	local reduced = GuiService.ReducedMotionEnabled
	if reduced then
		oversightNoticeGroup.GroupTransparency = 0
	else
		oversightNoticeGroup.GroupTransparency = 1
		local fadeIn = TweenService:Create(
			oversightNoticeGroup,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		)
		oversightNoticeTween = fadeIn
		fadeIn:Play()
	end

	task.delay(3.5, function()
		if oversightNoticeSeq ~= mySeq or not oversightNoticeGroup then
			return
		end
		if GuiService.ReducedMotionEnabled then
			oversightNoticeGroup.Visible = false
			oversightNoticeGroup.GroupTransparency = 1
		else
			local fadeOut = TweenService:Create(
				oversightNoticeGroup,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ GroupTransparency = 1 }
			)
			oversightNoticeTween = fadeOut
			fadeOut.Completed:Once(function()
				if oversightNoticeSeq == mySeq and oversightNoticeGroup then
					oversightNoticeGroup.Visible = false
				end
			end)
			fadeOut:Play()
		end
	end)
end

local function makeStroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	if parent:IsA("GuiObject") then
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	stroke.Parent = parent
	return stroke
end

local function cleanInstitutionalText(text: string): string
	return (string.gsub(text, "%s*//%s*", "  ·  "))
end

local function formatClock(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	local mins = math.floor(clamped / 60)
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

function HudController.showToast(message: string, isAlert: boolean?)
	if not toastLabel or (endOverlay and endOverlay.Visible) then
		return
	end
	toastSequence += 1
	local seq = toastSequence
	toastLabel.Text = cleanInstitutionalText(message)
	toastLabel.TextColor3 = if isAlert then AMBER else PAPER
	toastLabel.Visible = true
	toastLabel.BackgroundTransparency = 1
	task.delay(4.5, function()
		if toastSequence == seq and toastLabel then
			toastLabel.Visible = false
		end
	end)
end

local function closeAllModals()
	if terminalModal then
		terminalModal.Visible = false
	end
	if repairModal then
		repairModal.Visible = false
	end
	activeTerminalSession = nil
	activeRepairSession = nil
	table.clear(selectedRecordIndices)
	PlayerController.setModalOpen(false)
end

local function openTerminalModal(puzzle: Types.TerminalPuzzle)
	closeAllModals()
	if not terminalModal or not terminalHeader or not terminalRule or not terminalAnomaly or not terminalList then
		return
	end
	activeTerminalSession = puzzle
	table.clear(selectedRecordIndices)

	terminalHeader.Text = cleanInstitutionalText(puzzle.header)
	terminalRule.Text = cleanInstitutionalText(puzzle.ruleText)
	if puzzle.anomalyBanner then
		terminalAnomaly.Text = cleanInstitutionalText(puzzle.anomalyBanner)
		terminalAnomaly.Visible = true
	else
		terminalAnomaly.Visible = false
	end

	for _, child in ipairs(terminalList:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	for _, rec in ipairs(puzzle.records) do
		local row = Instance.new("TextButton")
		row.Name = "Record_" .. tostring(rec.index)
		row.Size = UDim2.new(1, 0, 0, 40)
		row.BackgroundColor3 = SURFACE_DARK
		row.BackgroundTransparency = 0.05
		row.BorderSizePixel = 0
		row.Font = MONO
		row.TextSize = 15
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = PAPER
		row.Text = string.format("  [ ]  %s    |  DRIFT: %02d", rec.code, rec.metric)
		row.AutoButtonColor = false
		row.Parent = terminalList
		local rowStroke = makeStroke(row, TEAL, 1)
		SoundManager.bindButton(row)

		row.Activated:Connect(function()
			local nextSelected = not (selectedRecordIndices[rec.index] == true)
			selectedRecordIndices[rec.index] = if nextSelected then true else nil
			row.BackgroundColor3 = if nextSelected then TEAL else SURFACE_DARK
			row.TextColor3 = if nextSelected then MINT else PAPER
			rowStroke.Color = if nextSelected then MINT else TEAL
			row.Text =
				string.format("  [%s]  %s    |  DRIFT: %02d", if nextSelected then "X" else " ", rec.code, rec.metric)
		end)
	end

	terminalModal.Visible = true
	PlayerController.setModalOpen(true)
	SoundManager.playUI("OverlayFadeIn")
end

local function openRepairModal(puzzle: Types.RepairPuzzle)
	closeAllModals()
	if not repairModal or not repairHeader or not repairProgressLabel or not repairTargetZone or not repairNeedle then
		return
	end
	activeRepairSession = puzzle
	repairHits = 0
	repairMarkerPos = 0.04
	repairSweep = -1

	repairHeader.Text = string.format("EQUIPMENT CALIBRATION  ·  %s [%s]", puzzle.equipmentId, puzzle.department)
	repairProgressLabel.Text =
		string.format("ALIGNED: 0 / %d  —  PRESS SPACE OR CLICK WHEN NEEDLE IS IN AMBER ZONE", puzzle.requiredHits)
	repairTargetZone.Position = UDim2.fromScale(puzzle.targetMin, 0)
	repairTargetZone.Size = UDim2.fromScale(puzzle.targetMax - puzzle.targetMin, 1)
	repairNeedle.Position = UDim2.fromScale(repairMarkerPos, 0)

	repairModal.Visible = true
	PlayerController.setModalOpen(true)
	SoundManager.playUI("OverlayFadeIn")
end

local function submitRepairHit()
	local puzzle = activeRepairSession
	if not puzzle or not remotes then
		return
	end
	local now = workspace:GetServerTimeNow()
	local pos, sweep = ShiftLogic.repairSample(now - puzzle.startedAt, puzzle.speed)
	if sweep <= repairSweep then
		return
	end
	repairSweep = sweep
	remotes.SubmitRepair:FireServer(puzzle.sessionId, now)
	local inZone = ShiftLogic.validateRepairAttempt(pos, puzzle.targetMin, puzzle.targetMax, 0.03)
	if inZone then
		repairHits += 1
		AudioController.playCue("Click", 0.35, 1.25)
		if repairProgressLabel then
			repairProgressLabel.Text =
				string.format("ALIGNED: %d / %d  —  WAIT FOR THE NEXT PASS", repairHits, puzzle.requiredHits)
		end
		if repairHits >= puzzle.requiredHits then
			closeAllModals()
		end
	else
		SoundManager.playUI("AlertChime")

		closeAllModals()
	end
end

local lastObjectives = ""
local function updateObjectives(objectives: { Types.ObjectiveView })
	if not objectivesContainer then
		return
	end
	local keys = {}
	for _, obj in objectives do
		table.insert(
			keys,
			table.concat({
				obj.id,
				obj.title,
				obj.department,
				tostring(obj.completed),
				tostring(obj.cooperative),
				tostring(obj.distorted),
			}, "|")
		)
	end
	local signature = table.concat(keys, "\n")
	if signature == lastObjectives then
		return
	end
	lastObjectives = signature
	for _, child in ipairs(objectivesContainer:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local shown = 0
	for _, obj in ipairs(objectives) do
		if obj.completed then
			continue
		end
		if shown >= 3 then
			break
		end
		shown += 1
		local label = Instance.new("TextLabel")
		label.Name = "Obj_" .. obj.id
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, 0, 0, 22)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Font = if shown == 1 then SANS_BOLD else SANS
		label.TextSize = if shown == 1 then 15 else 14
		label.TextStrokeTransparency = 0.18
		label.TextXAlignment = Enum.TextXAlignment.Right
		label.TextWrapped = true
		local prefix = if shown == 1 then "▸ " else "  "
		local tag = if obj.cooperative then "  \u{b7}  CO-OP" else ""
		label.Text = prefix .. obj.title .. tag .. "\n" .. string.upper(obj.department)
		if obj.distorted then
			label.TextColor3 = AMBER
		elseif shown == 1 then
			label.TextColor3 = TEXT_BRIGHT
		else
			label.TextColor3 = PAPER
		end
		label.Parent = objectivesContainer
	end
end

local function animateBorderlessReveal(phaseKey: string)
	if badgeFadeTween then
		badgeFadeTween:Cancel()
		badgeFadeTween = nil
	end
	if hairlineTween then
		hairlineTween:Cancel()
		hairlineTween = nil
	end

	local reduced = GuiService.ReducedMotionEnabled
	SoundManager.playUI("TextReveal", 0.55)
	if badgeFrame then
		if reduced then
			badgeFrame.GroupTransparency = 0
		else
			badgeFrame.GroupTransparency = 1
			local tw = TweenService:Create(
				badgeFrame,
				TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ GroupTransparency = 0 }
			)
			badgeFadeTween = tw
			tw:Play()
		end
	end
	if badgeHairline then
		if reduced then
			badgeHairline.Size = UDim2.new(1, 0, 0, 1)
		else
			badgeHairline.Size = UDim2.fromOffset(0, 1)
			local tw = TweenService:Create(
				badgeHairline,
				TweenInfo.new(0.36, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Size = UDim2.new(1, 0, 0, 1) }
			)
			hairlineTween = tw
			tw:Play()
		end
	end
	lastAnimatedPhase = phaseKey
end

local function applyBadgeResponsiveAnchor()
	if not badgeFrame or not hudGui then
		return
	end
	local narrowOrTouch = hudGui.AbsoluteSize.X > 0 and hudGui.AbsoluteSize.X < 700
		or UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if narrowOrTouch then
		-- Lift clear of mobile touch thumbstick while staying inside CoreUISafeInsets
		badgeFrame.AnchorPoint = Vector2.new(0, 0)
		badgeFrame.Position = UDim2.fromOffset(16, 52)
		if objectivesPanel then
			-- Stack below top-left EmployeeBadge on narrow/touch screens to prevent horizontal overlap
			objectivesPanel.AnchorPoint = Vector2.new(0, 0)
			objectivesPanel.Position = UDim2.fromOffset(16, 152)
		end
		if badgeScrim then
			badgeScrim.AnchorPoint = Vector2.new(0, 0)
			badgeScrim.Position = UDim2.fromScale(0, 0)
			local g = badgeScrim:FindFirstChildOfClass("UIGradient")
			if g then
				g.Rotation = -90
			end
		end
		if utilityStrip then
			utilityStrip.AnchorPoint = Vector2.new(1, 0)
			utilityStrip.Position = UDim2.new(1, -16, 0, 52)
		end
	else
		badgeFrame.AnchorPoint = Vector2.new(0, 1)
		badgeFrame.Position = UDim2.new(0, 22, 1, -22)
		if objectivesPanel then
			objectivesPanel.AnchorPoint = Vector2.new(1, 0)
			objectivesPanel.Position = UDim2.new(1, -16, 0, 44)
		end
		if badgeScrim then
			badgeScrim.AnchorPoint = Vector2.new(0, 1)
			badgeScrim.Position = UDim2.fromScale(0, 1)
			local g = badgeScrim:FindFirstChildOfClass("UIGradient")
			if g then
				g.Rotation = 90
			end
		end
		if utilityStrip then
			utilityStrip.AnchorPoint = Vector2.new(1, 1)
			utilityStrip.Position = UDim2.new(1, -22, 1, -22)
		end
	end
end

local function refreshHudVisibility(): boolean
	local watchingFilm = Players.LocalPlayer:GetAttribute("WatchingFilm") == true
	local hudVisible = lastInStory
		and lastSelfAlive
		and not watchingFilm
		and not cctvOverlayActive
		and not deathOverlayActive
		and not ((terminalModal and terminalModal.Visible) or (repairModal and repairModal.Visible))
		and lastPhase ~= "Victory"
		and lastPhase ~= "Failed"
	if badgeFrame then
		badgeFrame.Visible = hudVisible
	end
	if badgeScrim then
		badgeScrim.Visible = hudVisible
	end
	if objectivesPanel then
		objectivesPanel.Visible = hudVisible
	end
	if crosshairFrame then
		crosshairFrame.Visible = hudVisible
	end
	if mobileControlsFrame then
		mobileControlsFrame.Visible = hudVisible and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	if utilityStrip then
		utilityStrip.Visible = hudVisible
	end
	return hudVisible
end

function HudController.setCctvOverlayActive(active: boolean)
	cctvOverlayActive = active
	refreshHudVisibility()
end

function HudController.setDeathOverlayActive(active: boolean)
	deathOverlayActive = active
	refreshHudVisibility()
end

function HudController.applySnapshot(snapshot: Types.ShiftSnapshot)
	local inStory = snapshot.mode == "Story"
	lastInStory = inStory
	lastPhase = snapshot.phase
	lastSelfAlive = snapshot.selfState.alive
	local hudVisible = refreshHudVisibility()
	if not hudVisible then
		badgeWasVisible = false
	elseif not badgeWasVisible or lastAnimatedPhase ~= snapshot.phase then
		badgeWasVisible = true
		animateBorderlessReveal(snapshot.phase)
	end
	if not inStory then
		if endOverlay and endOverlay.Visible then
			endOverlay.Visible = false
			PlayerController.setModalOpen(false)
		end
		return
	end

	local me = snapshot.selfState
	PlayerController.setServerStamina(me.stamina)
	AudioController.setTension(snapshot.tension)

	if storyBeatLabel then
		storyBeatLabel.Text = snapshot.storyBeat
	end
	if rosterLabel then
		local up = 0
		local down = {}
		for _, m in snapshot.roster do
			if m.alive or m.escaped then
				up += 1
			else
				table.insert(down, m.displayName)
			end
		end
		rosterLabel.Text = string.format("TEAM   %d / %d", up, #snapshot.roster)
			.. (if #down > 0 then "     DOWN   " .. table.concat(down, ", ") else "")
	end

	local isLockdown = snapshot.lockdownActive or snapshot.phase == "Lockdown"
	if badgeIdLabel then
		badgeIdLabel.Text = string.format("%s  ·  %s", Constants.CORPORATION_NAME, me.employeeId)
	end
	if phaseLabel then
		phaseLabel.Text = PHASE_DISPLAY[snapshot.phase] or string.upper(snapshot.phase)
		phaseLabel.TextColor3 = if isLockdown then DANGER_TEXT else TEXT_BRIGHT
	end
	if badgeHairline then
		badgeHairline.BackgroundColor3 = if isLockdown then DANGER_RED else TEXT_SECONDARY
		badgeHairline.BackgroundTransparency = if isLockdown then 0.1 else 0.5
	end
	if clearanceLabel then
		local roleText = ROLE_DISPLAY[me.clearance] or ("Clearance L" .. tostring(me.clearance))
		clearanceLabel.Text = string.format("%s  ·  Shift %02d", roleText, snapshot.shiftNumber)
	end
	if clockLabel then
		clockLabel.Text = formatClock(snapshot.timeRemaining)
		clockLabel.TextColor3 = if isLockdown then DANGER_TEXT else TEXT_BRIGHT
	end
	if docLabel then
		if me.carryingDocument then
			docLabel.Visible = true
			docLabel.Text = "CARRYING  " .. me.carryingDocument
		else
			docLabel.Visible = false
		end
	end
	if staminaBar and staminaFill then
		local frac = math.clamp(me.stamina / Constants.MOVEMENT.MaxStamina, 0, 1)
		staminaBar.Visible = frac < 0.98
		staminaFill.Size = UDim2.fromScale(frac, 1)
		staminaFill.BackgroundColor3 = if frac < 0.25 then WARN_OCHRE else TEXT_SECONDARY
	end
	if suspicionBar and suspicionFill then
		suspicionBar.Visible = me.suspicion > 1
		local sFrac = math.clamp(me.suspicion / Constants.SUSPICION.Max, 0, 1)
		suspicionFill.Size = UDim2.fromScale(sFrac, 1)
		suspicionFill.BackgroundColor3 = if sFrac >= 0.65 then DANGER_RED else WARN_OCHRE
	end
	if lockdownBorder then
		lockdownBorder.Transparency = if snapshot.lockdownActive then 0.25 else 1
	end

	updateObjectives(snapshot.objectives)

	if endOverlay and endTitleLabel and endDetailLabel then
		if snapshot.phase == "Victory" or snapshot.phase == "Failed" then
			if toastLabel then
				toastLabel.Visible = false
			end
			if not endOverlay.Visible then
				closeAllModals()
				endOverlay.Visible = true
				PlayerController.setModalOpen(true)
			end
			if snapshot.phase == "Victory" then
				endTitleLabel.Text = "SHIFT TERMINATED — EXTRACTION COMPLETE"
				endTitleLabel.TextColor3 = MINT
				endDetailLabel.Text = string.format(
					"You escaped Annex 06 with %d/%d confidential records. Meridian Biotech has logged a continuity breach.",
					snapshot.evidenceFound,
					snapshot.evidenceTarget
				)
			else
				endTitleLabel.Text = "SHIFT FAILED — CONTINUITY RESTORED"
				endTitleLabel.TextColor3 = ALERT
				endDetailLabel.Text =
					"No associates reached Lift 06 before containment concluded. Memory partition reset pending."
			end
		else
			if endOverlay.Visible then
				endOverlay.Visible = false
				PlayerController.setModalOpen(false)
			end
		end
	end
end

function HudController.handleHorrorCue(payload: Types.HorrorCuePayload)
	if payload.kind == "Flicker" then
		AudioController.playCue("PowerDown", 0.2, 1.3)
	elseif payload.kind == "PowerOutage" then
		AudioController.playCue("PowerDown", 0.45, 0.65)
		HudController.showToast(payload.message or "ANNEX 06 POWER FLUCTUATION DETECTED", true)
	elseif payload.kind == "Footsteps" then
		AudioController.playCue("Footsteps", 0.35, 0.85)
	elseif payload.kind == "Lockdown" then
		AudioController.playCue("Lockdown", 0.5, 0.9)
		HudController.showToast(payload.message or "FACILITY LOCKDOWN ENGAGED — PROCEED TO 04 WATCH OVERRIDE", true)
	elseif payload.kind == "TerminalWhisper" and payload.message then
		HudController.showToast(payload.message, true)
	end
end

function HudController.handleDisruptionCue(payload: Types.DisruptionCuePayload)
	if payload.kind == "Blackout" and blackoutOverlay and disruptionBanner then
		AudioController.playCue("PowerDown", 0.4, 0.5)
		PlayerController.setDisruptionFov(-10)
		blackoutOverlay.Visible = true
		blackoutOverlay.BackgroundTransparency = 1
		disruptionBanner.Text = cleanInstitutionalText(payload.headline .. "\n" .. payload.detail)
		disruptionBanner.Visible = true

		TweenService:Create(blackoutOverlay, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
			BackgroundTransparency = 0.08,
		}):Play()

		task.delay(math.max(1.2, payload.duration), function()
			PlayerController.setDisruptionFov(0)
			if blackoutOverlay then
				TweenService:Create(blackoutOverlay, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {
					BackgroundTransparency = 1,
				}):Play()
				task.delay(0.65, function()
					if blackoutOverlay then
						blackoutOverlay.Visible = false
					end
					if disruptionBanner then
						disruptionBanner.Visible = false
					end
				end)
			end
		end)
	else
		HudController.showToast(payload.headline .. " — " .. payload.detail, payload.kind ~= "Clarity")
	end
end

local function buildUi()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	hudGui = gui
	local function watchFilm()
		gui.Enabled = not Players.LocalPlayer:GetAttribute("WatchingFilm")
	end
	Players.LocalPlayer:GetAttributeChangedSignal("WatchingFilm"):Connect(watchFilm)
	watchFilm()

	-- Fullscreen lockdown edge frame
	local borderFrame = Instance.new("Frame")
	borderFrame.Name = "LockdownFrame"
	borderFrame.Size = UDim2.fromScale(1, 1)
	borderFrame.BackgroundTransparency = 1
	borderFrame.ZIndex = 1
	borderFrame.Parent = gui
	lockdownBorder = makeStroke(borderFrame, ALERT, 4, 1)

	-- Center crosshair
	local crosshair = Instance.new("Frame")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(4, 4)
	crosshair.BackgroundColor3 = PAPER
	crosshair.BackgroundTransparency = 0.25
	crosshair.BorderSizePixel = 0
	crosshair.Visible = false
	crosshair.Parent = gui
	crosshairFrame = crosshair

	-- Seamless full-width bottom-edge vignette scrim (zero visible box or top seam!)
	local scrim = Instance.new("Frame")
	scrim.Name = "EmployeeBadgeScrim"
	scrim.AnchorPoint = Vector2.new(0, 1)
	scrim.Position = UDim2.fromScale(0, 1)
	scrim.Size = UDim2.new(1, 0, 0, 150)
	scrim.BackgroundColor3 = Color3.fromRGB(8, 12, 14)
	scrim.BackgroundTransparency = 0
	scrim.BorderSizePixel = 0
	scrim.Visible = false
	scrim.ZIndex = 2
	scrim.Parent = gui
	local scrimGrad = Instance.new("UIGradient")
	scrimGrad.Rotation = 90
	scrimGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.86),
		NumberSequenceKeypoint.new(0.8, 0.62),
		NumberSequenceKeypoint.new(1, 0.44),
	})
	scrimGrad.Parent = scrim
	badgeScrim = scrim

	-- Borderless Cinematic Typography Overlay (Control / Firewatch — zero card, zero neon, zero dead space)
	local idCard = Instance.new("CanvasGroup")
	idCard.Name = "EmployeeBadge"
	idCard.AnchorPoint = Vector2.new(0, 1)
	idCard.Position = UDim2.new(0, 22, 1, -22)
	idCard.Size = UDim2.fromOffset(288, 0)
	idCard.AutomaticSize = Enum.AutomaticSize.Y
	idCard.BackgroundTransparency = 1
	idCard.BorderSizePixel = 0
	idCard.Visible = false
	idCard.ZIndex = 4
	idCard.Parent = gui
	badgeFrame = idCard

	local idBounds = Instance.new("UISizeConstraint")
	idBounds.MinSize = Vector2.new(236, 0)
	idBounds.MaxSize = Vector2.new(310, 160)
	idBounds.Parent = idCard

	local idLayout = Instance.new("UIListLayout")
	idLayout.SortOrder = Enum.SortOrder.LayoutOrder
	idLayout.Padding = UDim.new(0, 4)
	idLayout.Parent = idCard

	-- Eyebrow: MERIDIAN BIOTECH · M-0602
	local badge = Instance.new("TextLabel")
	badge.Name = "Eyebrow"
	badge.LayoutOrder = 1
	badge.BackgroundTransparency = 1
	badge.Size = UDim2.new(1, 0, 0, 14)
	badge.Font = SANS
	badge.TextSize = 11
	badge.TextColor3 = TEXT_EYEBROW
	badge.TextStrokeColor3 = TEXT_SCRIM_STROKE
	badge.TextStrokeTransparency = 0.86
	badge.TextXAlignment = Enum.TextXAlignment.Left
	badge.Text = "MERIDIAN BIOTECH  ·  M-0601"
	badge.Parent = idCard
	badgeIdLabel = badge

	-- Primary Focal Title: CLOCK IN / ROUTINE / LOCKDOWN
	local phaseLbl = Instance.new("TextLabel")
	phaseLbl.Name = "PhaseTitle"
	phaseLbl.LayoutOrder = 2
	phaseLbl.BackgroundTransparency = 1
	phaseLbl.Size = UDim2.new(1, 0, 0, 24)
	phaseLbl.Font = SANS_BOLD
	phaseLbl.TextSize = 21
	phaseLbl.TextColor3 = TEXT_BRIGHT
	phaseLbl.TextStrokeColor3 = TEXT_SCRIM_STROKE
	phaseLbl.TextStrokeTransparency = 0.82
	phaseLbl.TextXAlignment = Enum.TextXAlignment.Left
	phaseLbl.Text = "CLOCK IN"
	phaseLbl.Parent = idCard
	phaseLabel = phaseLbl

	-- Single 1px animated hairline divider
	local ruleWrap = Instance.new("Frame")
	ruleWrap.Name = "HairlineWrap"
	ruleWrap.LayoutOrder = 3
	ruleWrap.BackgroundTransparency = 1
	ruleWrap.Size = UDim2.new(1, 0, 0, 5)
	ruleWrap.Parent = idCard

	local hairline = Instance.new("Frame")
	hairline.Name = "Hairline"
	hairline.AnchorPoint = Vector2.new(0, 0.5)
	hairline.Position = UDim2.fromScale(0, 0.5)
	hairline.Size = UDim2.new(1, 0, 0, 1)
	hairline.BackgroundColor3 = TEXT_SECONDARY
	hairline.BackgroundTransparency = 0.5
	hairline.BorderSizePixel = 0
	hairline.Parent = ruleWrap
	badgeHairline = hairline

	-- Meta row: Associate (L1) · Shift 01  [left]    08:00  [right]
	local metaRow = Instance.new("Frame")
	metaRow.Name = "MetaRow"
	metaRow.LayoutOrder = 4
	metaRow.BackgroundTransparency = 1
	metaRow.Size = UDim2.new(1, 0, 0, 16)
	metaRow.Parent = idCard

	local clr = Instance.new("TextLabel")
	clr.Name = "RoleMeta"
	clr.BackgroundTransparency = 1
	clr.Size = UDim2.new(1, -56, 1, 0)
	clr.Font = SANS
	clr.TextSize = 12
	clr.TextColor3 = TEXT_SECONDARY
	clr.TextStrokeColor3 = TEXT_SCRIM_STROKE
	clr.TextStrokeTransparency = 0.86
	clr.TextXAlignment = Enum.TextXAlignment.Left
	clr.Text = "Associate (L1)  ·  Shift 01"
	clr.Parent = metaRow
	clearanceLabel = clr

	local clk = Instance.new("TextLabel")
	clk.Name = "ClockReadout"
	clk.AnchorPoint = Vector2.new(1, 0)
	clk.Position = UDim2.fromScale(1, 0)
	clk.Size = UDim2.new(0, 52, 1, 0)
	clk.BackgroundTransparency = 1
	clk.Font = MONO
	clk.TextSize = 13
	clk.TextColor3 = TEXT_BRIGHT
	clk.TextStrokeColor3 = TEXT_SCRIM_STROKE
	clk.TextStrokeTransparency = 0.86
	clk.TextXAlignment = Enum.TextXAlignment.Right
	clk.Text = "08:00"
	clk.Parent = metaRow
	clockLabel = clk

	-- Conditional 2px flat stamina hair-bar (hidden when >= 98%)
	local staminaBg = Instance.new("Frame")
	staminaBg.Name = "StaminaBar"
	staminaBg.LayoutOrder = 5
	staminaBg.Size = UDim2.new(1, 0, 0, 2)
	staminaBg.BackgroundColor3 = TEXT_BRIGHT
	staminaBg.BackgroundTransparency = 0.82
	staminaBg.BorderSizePixel = 0
	staminaBg.Visible = false
	staminaBg.Parent = idCard
	staminaBar = staminaBg

	local sFill = Instance.new("Frame")
	sFill.Size = UDim2.fromScale(1, 1)
	sFill.BackgroundColor3 = TEXT_SECONDARY
	sFill.BorderSizePixel = 0
	sFill.Parent = staminaBg
	staminaFill = sFill

	-- Conditional 2px suspicion bar (hidden when <= 1%)
	local suspBar = Instance.new("Frame")
	suspBar.Name = "SuspicionBar"
	suspBar.LayoutOrder = 6
	suspBar.Size = UDim2.new(1, 0, 0, 2)
	suspBar.BackgroundColor3 = TEXT_BRIGHT
	suspBar.BackgroundTransparency = 0.82
	suspBar.BorderSizePixel = 0
	suspBar.Visible = false
	suspBar.Parent = idCard
	suspicionBar = suspBar

	local suspFill = Instance.new("Frame")
	suspFill.Size = UDim2.fromScale(0, 1)
	suspFill.BackgroundColor3 = WARN_OCHRE
	suspFill.BorderSizePixel = 0
	suspFill.Parent = suspBar
	suspicionFill = suspFill

	local docLbl = Instance.new("TextLabel")
	docLbl.Name = "CarriedDocument"
	docLbl.LayoutOrder = 7
	docLbl.BackgroundTransparency = 1
	docLbl.Size = UDim2.new(1, 0, 0, 15)
	docLbl.Font = SANS_BOLD
	docLbl.TextSize = 11
	docLbl.TextColor3 = Color3.fromRGB(251, 191, 36)
	docLbl.TextStrokeColor3 = TEXT_SCRIM_STROKE
	docLbl.TextStrokeTransparency = 0.85
	docLbl.TextXAlignment = Enum.TextXAlignment.Left
	docLbl.Visible = false
	docLbl.Parent = idCard
	docLabel = docLbl

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyBadgeResponsiveAnchor)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(applyBadgeResponsiveAnchor)
	task.defer(applyBadgeResponsiveAnchor)

	-- Top-right minimalist Objective Panel (clears top-right Oversight keycap)
	local objPanel = Instance.new("Frame")
	objPanel.Name = "ObjectivesPanel"
	objPanel.AnchorPoint = Vector2.new(1, 0)
	objPanel.Position = UDim2.new(1, -16, 0, 44)
	objPanel.Size = UDim2.fromScale(0.93, 0)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(355, 900)
	limit.Parent = objPanel
	objPanel.AutomaticSize = Enum.AutomaticSize.Y
	objPanel.BackgroundColor3 = INK
	objPanel.BackgroundTransparency = 1
	objPanel.BorderSizePixel = 0
	objPanel.Visible = false
	objPanel.Parent = gui

	objectivesPanel = objPanel
	local shade = Instance.new("Frame")
	shade.Name = "DirectiveShade"
	shade.AnchorPoint = Vector2.new(1, 0)
	shade.Position = UDim2.new(1, 48, 0, -95)
	shade.Size = UDim2.fromOffset(540, 315)
	shade.BorderSizePixel = 0
	shade.BackgroundTransparency = 1
	shade.ZIndex = 0
	shade.Parent = gui
	local image = Instance.new("Frame")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundColor3 = INK
	image.BorderSizePixel = 0
	image.ZIndex = 0
	image.Parent = shade
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = -36
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.32, 1),
		NumberSequenceKeypoint.new(0.69, 0.25),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	gradient.Parent = image
	local function syncShade()
		shade.Visible = objPanel.Visible
		shade.Size = UDim2.fromOffset(objPanel.AbsoluteSize.X + 240, objPanel.AbsoluteSize.Y + 340)
	end
	objPanel:GetPropertyChangedSignal("Visible"):Connect(syncShade)
	objPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncShade)
	syncShade()

	local objPad = Instance.new("UIPadding")
	objPad.PaddingLeft, objPad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	objPad.PaddingTop, objPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	objPad.Parent = objPanel

	local objRootLayout = Instance.new("UIListLayout")
	objRootLayout.SortOrder = Enum.SortOrder.LayoutOrder
	objRootLayout.Padding = UDim.new(0, 4)
	objRootLayout.Parent = objPanel

	local objHeader = Instance.new("TextLabel")
	objHeader.LayoutOrder = 1
	objHeader.BackgroundTransparency = 1
	objHeader.Size = UDim2.new(1, 0, 0, 16)
	objHeader.Font = SANS_BOLD
	objHeader.TextSize = 14
	objHeader.TextColor3 = MINT
	objHeader.TextXAlignment = Enum.TextXAlignment.Right
	objHeader.TextStrokeTransparency = 0.15
	objHeader.Text = "> CURRENT DIRECTIVES"
	objHeader.Parent = objPanel
	storyBeatLabel = objHeader

	local objList = Instance.new("Frame")
	objList.Name = "List"
	objList.LayoutOrder = 2
	objList.BackgroundTransparency = 1
	objList.Size = UDim2.fromScale(1, 0)
	objList.AutomaticSize = Enum.AutomaticSize.Y
	objList.Parent = objPanel
	objectivesContainer = objList

	local rLbl = Instance.new("TextLabel")
	rLbl.LayoutOrder = 3
	rLbl.BackgroundTransparency = 1
	rLbl.Size = UDim2.new(1, 0, 0, 14)
	rLbl.AutomaticSize = Enum.AutomaticSize.Y
	rLbl.Font = MONO
	rLbl.TextSize = 13
	rLbl.TextColor3 = PAPER
	rLbl.TextWrapped = true
	rLbl.TextXAlignment = Enum.TextXAlignment.Right
	rLbl.TextStrokeTransparency = 0.15
	rLbl.Text = "DEPT TEAM (4/4)"
	rLbl.Parent = objPanel
	rosterLabel = rLbl

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 3)
	listLayout.Parent = objList

	-- Restrained borderless Oversight Static Ping notice (3.5s, 0px corners, 1px hairline)
	local pingGroup = Instance.new("CanvasGroup")
	pingGroup.Name = "OversightPingNotice"
	pingGroup.AnchorPoint = Vector2.new(0.5, 1)
	pingGroup.Position = UDim2.new(0.5, 0, 1, -188)
	pingGroup.Size = UDim2.new(0.86, 0, 0, 34)
	pingGroup.BackgroundTransparency = 1
	pingGroup.BorderSizePixel = 0
	pingGroup.GroupTransparency = 1
	pingGroup.Visible = false
	pingGroup.ZIndex = 7
	pingGroup.Parent = gui
	oversightNoticeGroup = pingGroup

	local pingLimit = Instance.new("UISizeConstraint")
	pingLimit.MaxSize = Vector2.new(540, 40)
	pingLimit.Parent = pingGroup

	local pingRule = Instance.new("Frame")
	pingRule.Name = "Hairline"
	pingRule.AnchorPoint = Vector2.new(0.5, 1)
	pingRule.Position = UDim2.fromScale(0.5, 1)
	pingRule.Size = UDim2.new(0.7, 0, 0, 1)
	pingRule.BackgroundColor3 = AMBER
	pingRule.BackgroundTransparency = 0.35
	pingRule.BorderSizePixel = 0
	pingRule.Parent = pingGroup

	local pingLbl = Instance.new("TextLabel")
	pingLbl.Name = "Text"
	pingLbl.BackgroundTransparency = 1
	pingLbl.Size = UDim2.new(1, 0, 1, -4)
	pingLbl.Font = MONO
	pingLbl.TextSize = 13
	pingLbl.TextColor3 = AMBER
	pingLbl.TextStrokeColor3 = TEXT_SCRIM_STROKE
	pingLbl.TextStrokeTransparency = 0.25
	pingLbl.TextTruncate = Enum.TextTruncate.AtEnd
	pingLbl.Text = ""
	pingLbl.Parent = pingGroup
	oversightNoticeLabel = pingLbl

	-- Compact minimal utility strip (Handbook + Inspection Torch, 0px corners, >= 40px height)
	local uStrip = Instance.new("Frame")
	uStrip.Name = "UtilityStrip"
	uStrip.AnchorPoint = Vector2.new(1, 1)
	uStrip.Position = UDim2.new(1, -22, 1, -22)
	uStrip.Size = UDim2.fromOffset(0, 40)
	uStrip.AutomaticSize = Enum.AutomaticSize.X
	uStrip.BackgroundTransparency = 1
	uStrip.BorderSizePixel = 0
	uStrip.Visible = false
	uStrip.ZIndex = 5
	uStrip.Parent = gui
	utilityStrip = uStrip

	local uLayout = Instance.new("UIListLayout")
	uLayout.FillDirection = Enum.FillDirection.Horizontal
	uLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	uLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	uLayout.SortOrder = Enum.SortOrder.LayoutOrder
	uLayout.Padding = UDim.new(0, 8)
	uLayout.Parent = uStrip

	local hBtn = Instance.new("TextButton")
	hBtn.Name = "HandbookButton"
	hBtn.LayoutOrder = 1
	hBtn.Size = UDim2.fromOffset(118, 40)
	hBtn.BackgroundColor3 = SURFACE_DARK
	hBtn.BackgroundTransparency = 0.14
	hBtn.BorderSizePixel = 0
	hBtn.AutoButtonColor = false
	hBtn.Font = MONO
	hBtn.TextSize = 12
	hBtn.TextColor3 = PAPER
	hBtn.Text = "HANDBOOK [H]"
	hBtn.Parent = uStrip
	makeStroke(hBtn, TEAL, 1)
	SoundManager.bindButton(hBtn)
	hBtn.Activated:Connect(function()
		callSiblingToggle("HandbookController")
	end)

	local tBtn = Instance.new("TextButton")
	tBtn.Name = "TorchButton"
	tBtn.LayoutOrder = 2
	tBtn.Size = UDim2.fromOffset(132, 40)
	tBtn.BackgroundColor3 = SURFACE_DARK
	tBtn.BackgroundTransparency = 0.14
	tBtn.BorderSizePixel = 0
	tBtn.AutoButtonColor = false
	tBtn.Font = MONO
	tBtn.TextSize = 12
	tBtn.TextColor3 = PAPER
	tBtn.Text = "TORCH [F] · OFF"
	tBtn.Parent = uStrip
	torchStroke = makeStroke(tBtn, METAL, 1)
	SoundManager.bindButton(tBtn)
	tBtn.Activated:Connect(function()
		callSiblingToggle("FlashlightController")
	end)
	torchBtn = tBtn
	refreshTorchIndicator()

	-- Bottom-center Notification Toast (positioned above bottom-left badge to avoid overlap)
	local toast = Instance.new("TextLabel")
	toast.Name = "NotificationToast"
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -138)
	toast.Size = UDim2.new(0.88, 0, 0, 48)
	toast.BackgroundColor3 = INK
	toast.BackgroundTransparency = 1
	toast.TextStrokeTransparency = 0.2
	toast.BorderSizePixel = 0
	toast.Font = MONO
	toast.TextSize = 14
	toast.TextColor3 = PAPER
	toast.TextWrapped = true
	toast.Visible = false
	toast.Parent = gui

	toastLabel = toast

	-- Mobile touch buttons (Sprint / Crouch), lifted clear of Roblox's default Jump button
	local mobileFrame = Instance.new("Frame")
	mobileFrame.Name = "MobileControls"
	mobileFrame.AnchorPoint = Vector2.new(1, 1)
	mobileFrame.Position = UDim2.new(1, -18, 1, -138)
	mobileFrame.Size = UDim2.fromOffset(170, 54)
	mobileFrame.BackgroundTransparency = 1
	mobileFrame.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	mobileFrame.Parent = gui
	mobileControlsFrame = mobileFrame

	local mobileLayout = Instance.new("UIListLayout")
	mobileLayout.FillDirection = Enum.FillDirection.Horizontal
	mobileLayout.Padding = UDim.new(0, 10)
	mobileLayout.Parent = mobileFrame

	local sprintBtn = Instance.new("TextButton")
	sprintBtn.Size = UDim2.fromOffset(78, 50)
	sprintBtn.BackgroundColor3 = SURFACE_ELEVATED
	sprintBtn.BorderSizePixel = 0
	sprintBtn.AutoButtonColor = false
	sprintBtn.TextColor3 = PAPER
	sprintBtn.Font = MONO
	sprintBtn.TextSize = 14
	sprintBtn.Text = "SPRINT"
	sprintBtn.Parent = mobileFrame
	makeStroke(sprintBtn, TEAL, 1)
	SoundManager.bindButton(sprintBtn)
	sprintBtn.MouseButton1Down:Connect(function()
		PlayerController.setSprint(true)
	end)
	sprintBtn.MouseButton1Up:Connect(function()
		PlayerController.setSprint(false)
	end)
	sprintBtn.MouseLeave:Connect(function()
		PlayerController.setSprint(false)
	end)
	sprintBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			PlayerController.setSprint(false)
		end
	end)

	local crouchBtn = Instance.new("TextButton")
	crouchBtn.Size = UDim2.fromOffset(78, 50)
	crouchBtn.BackgroundColor3 = SURFACE_DARK
	crouchBtn.BorderSizePixel = 0
	crouchBtn.AutoButtonColor = false
	crouchBtn.TextColor3 = PAPER
	crouchBtn.Font = MONO
	crouchBtn.TextSize = 14
	crouchBtn.Text = "CROUCH"
	crouchBtn.Parent = mobileFrame
	makeStroke(crouchBtn, METAL, 1)
	SoundManager.bindButton(crouchBtn)
	crouchBtn.Activated:Connect(function()
		PlayerController.toggleCrouch()
	end)

	-- Corporate Terminal Modal
	local tModal = Instance.new("Frame")
	tModal.Name = "TerminalModal"
	tModal.AnchorPoint = Vector2.new(0.5, 0.5)
	tModal.Position = UDim2.fromScale(0.5, 0.5)
	tModal.Size = UDim2.fromOffset(520, 434)
	tModal.BackgroundColor3 = SURFACE_DARK
	tModal.BorderSizePixel = 0
	tModal.Visible = false
	tModal.ZIndex = 10
	local function fitPanel(panel: Frame)
		local scale = Instance.new("UIScale")
		scale.Parent = panel
		local function resize()
			scale.Scale = math.clamp(
				math.min(
					(gui.AbsoluteSize.X - 24) / panel.Size.X.Offset,
					(gui.AbsoluteSize.Y - 18) / panel.Size.Y.Offset
				),
				0.35,
				1
			)
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
		resize()
	end
	tModal.Parent = gui
	fitPanel(tModal)
	makeStroke(tModal, TEAL, 1)
	terminalModal = tModal

	local tPad = Instance.new("UIPadding")
	tPad.PaddingLeft, tPad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	tPad.PaddingTop, tPad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 14)
	tPad.Parent = tModal

	local tHeader = Instance.new("TextLabel")
	tHeader.BackgroundTransparency = 1
	tHeader.Size = UDim2.new(1, 0, 0, 24)
	tHeader.Font = MONO
	tHeader.TextSize = 16
	tHeader.TextColor3 = MINT
	tHeader.TextXAlignment = Enum.TextXAlignment.Left
	tHeader.Parent = tModal
	terminalHeader = tHeader

	local tRule = Instance.new("TextLabel")
	tRule.BackgroundTransparency = 1
	tRule.Position = UDim2.fromOffset(0, 28)
	tRule.Size = UDim2.new(1, 0, 0, 22)
	tRule.Font = MONO
	tRule.TextSize = 13
	tRule.TextColor3 = PAPER
	tRule.TextXAlignment = Enum.TextXAlignment.Left
	tRule.TextWrapped = true
	tRule.Parent = tModal
	terminalRule = tRule

	local tAnom = Instance.new("TextLabel")
	tAnom.BackgroundTransparency = 1
	tAnom.Position = UDim2.fromOffset(0, 52)
	tAnom.Size = UDim2.new(1, 0, 0, 20)
	tAnom.Font = MONO
	tAnom.TextSize = 12
	tAnom.TextColor3 = AMBER
	tAnom.TextXAlignment = Enum.TextXAlignment.Left
	tAnom.Visible = false
	tAnom.Parent = tModal
	terminalAnomaly = tAnom

	local tList = Instance.new("Frame")
	tList.BackgroundTransparency = 1
	tList.Position = UDim2.fromOffset(0, 80)
	tList.Size = UDim2.new(1, 0, 0, 270)
	tList.Parent = tModal
	terminalList = tList

	local tListLayout = Instance.new("UIListLayout")
	tListLayout.Padding = UDim.new(0, 6)
	tListLayout.Parent = tList

	local submitBtn = Instance.new("TextButton")
	submitBtn.AnchorPoint = Vector2.new(0, 1)
	submitBtn.Position = UDim2.fromScale(0, 1)
	submitBtn.Size = UDim2.new(0.64, 0, 0, 40)
	submitBtn.BackgroundColor3 = SURFACE_ELEVATED
	submitBtn.BorderSizePixel = 0
	submitBtn.AutoButtonColor = false
	submitBtn.TextColor3 = MINT
	submitBtn.Font = MONO
	submitBtn.TextSize = 15
	submitBtn.Text = "QUARANTINE SELECTED"
	submitBtn.Parent = tModal
	makeStroke(submitBtn, TEAL, 1)
	SoundManager.bindButton(submitBtn)

	submitBtn.Activated:Connect(function()
		local puzzle = activeTerminalSession
		if not puzzle or not remotes then
			return
		end
		local chosen: { number } = {}
		for idx, isChosen in pairs(selectedRecordIndices) do
			if isChosen then
				table.insert(chosen, idx)
			end
		end
		table.sort(chosen)
		remotes.SubmitTerminal:FireServer(puzzle.sessionId, chosen)
		closeAllModals()
	end)

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.AnchorPoint = Vector2.new(1, 1)
	cancelBtn.Position = UDim2.fromScale(1, 1)
	cancelBtn.Size = UDim2.new(0.32, 0, 0, 40)
	cancelBtn.BackgroundColor3 = SURFACE_DARK
	cancelBtn.BorderSizePixel = 0
	cancelBtn.AutoButtonColor = false
	cancelBtn.TextColor3 = PAPER
	cancelBtn.Font = MONO
	cancelBtn.TextSize = 15
	cancelBtn.Text = "DISCONNECT"
	cancelBtn.Parent = tModal
	makeStroke(cancelBtn, METAL, 1)
	SoundManager.bindButton(cancelBtn)
	cancelBtn.Activated:Connect(closeAllModals)

	-- Equipment Repair Modal
	local rModal = Instance.new("Frame")
	rModal.Name = "RepairModal"
	rModal.AnchorPoint = Vector2.new(0.5, 0.5)
	rModal.Position = UDim2.fromScale(0.5, 0.5)
	rModal.Size = UDim2.fromOffset(480, 220)
	rModal.BackgroundColor3 = SURFACE_DARK
	rModal.BorderSizePixel = 0
	rModal.Visible = false
	rModal.ZIndex = 10
	rModal.Parent = gui
	fitPanel(rModal)
	makeStroke(rModal, METAL, 1)
	repairModal = rModal

	local rPad = Instance.new("UIPadding")
	rPad.PaddingLeft, rPad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	rPad.PaddingTop, rPad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 14)
	rPad.Parent = rModal

	local rHeader = Instance.new("TextLabel")
	rHeader.BackgroundTransparency = 1
	rHeader.Size = UDim2.new(1, 0, 0, 24)
	rHeader.Font = MONO
	rHeader.TextSize = 15
	rHeader.TextColor3 = AMBER
	rHeader.TextXAlignment = Enum.TextXAlignment.Left
	rHeader.Parent = rModal
	repairHeader = rHeader

	local rProg = Instance.new("TextLabel")
	rProg.BackgroundTransparency = 1
	rProg.Position = UDim2.fromOffset(0, 30)
	rProg.Size = UDim2.new(1, 0, 0, 32)
	rProg.Font = MONO
	rProg.TextSize = 12
	rProg.TextColor3 = PAPER
	rProg.TextWrapped = true
	rProg.TextXAlignment = Enum.TextXAlignment.Left
	rProg.Parent = rModal
	repairProgressLabel = rProg

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(0, 80)
	track.Size = UDim2.new(1, 0, 0, 34)
	track.BackgroundColor3 = SURFACE_ELEVATED
	track.BorderSizePixel = 0
	track.Parent = rModal
	makeStroke(track, METAL, 1)

	local rZone = Instance.new("Frame")
	rZone.BackgroundColor3 = AMBER
	rZone.BackgroundTransparency = 0.45
	rZone.BorderSizePixel = 0
	rZone.Parent = track
	repairTargetZone = rZone

	local rNeedle = Instance.new("Frame")
	rNeedle.AnchorPoint = Vector2.new(0.5, 0)
	rNeedle.Size = UDim2.new(0, 6, 1, 0)
	rNeedle.BackgroundColor3 = MINT
	rNeedle.BorderSizePixel = 0
	rNeedle.Parent = track
	repairNeedle = rNeedle

	local calibrateBtn = Instance.new("TextButton")
	calibrateBtn.AnchorPoint = Vector2.new(0, 1)
	calibrateBtn.Position = UDim2.fromScale(0, 1)
	calibrateBtn.Size = UDim2.new(0.65, 0, 0, 42)
	calibrateBtn.BackgroundColor3 = SURFACE_ELEVATED
	calibrateBtn.BorderSizePixel = 0
	calibrateBtn.AutoButtonColor = false
	calibrateBtn.TextColor3 = MINT
	calibrateBtn.Font = MONO
	calibrateBtn.TextSize = 15
	calibrateBtn.Text = "CALIBRATE [SPACE]"
	calibrateBtn.Parent = rModal
	makeStroke(calibrateBtn, TEAL, 1)
	SoundManager.bindButton(calibrateBtn)
	calibrateBtn.Activated:Connect(submitRepairHit)

	local abortRepairBtn = Instance.new("TextButton")
	abortRepairBtn.AnchorPoint = Vector2.new(1, 1)
	abortRepairBtn.Position = UDim2.fromScale(1, 1)
	abortRepairBtn.Size = UDim2.new(0.3, 0, 0, 42)
	abortRepairBtn.BackgroundColor3 = SURFACE_DARK
	abortRepairBtn.BorderSizePixel = 0
	abortRepairBtn.AutoButtonColor = false
	abortRepairBtn.TextColor3 = PAPER
	abortRepairBtn.Font = MONO
	abortRepairBtn.TextSize = 14
	abortRepairBtn.Text = "ABORT"
	abortRepairBtn.Parent = rModal
	makeStroke(abortRepairBtn, METAL, 1)
	SoundManager.bindButton(abortRepairBtn)
	abortRepairBtn.Activated:Connect(closeAllModals)

	-- Consciousness Blackout Overlay
	local bOverlay = Instance.new("Frame")
	bOverlay.Name = "BlackoutOverlay"
	bOverlay.Size = UDim2.fromScale(1, 1)
	bOverlay.BackgroundColor3 = Color3.fromRGB(6, 11, 14)
	bOverlay.BackgroundTransparency = 1
	bOverlay.Visible = false
	bOverlay.ZIndex = 20
	bOverlay.Parent = gui
	blackoutOverlay = bOverlay

	local dBanner = Instance.new("TextLabel")
	dBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	dBanner.Position = UDim2.fromScale(0.5, 0.5)
	dBanner.Size = UDim2.new(0.7, 0, 0, 110)
	dBanner.BackgroundTransparency = 1
	dBanner.Font = MONO
	dBanner.TextSize = 20
	dBanner.TextColor3 = MINT
	dBanner.TextWrapped = true
	dBanner.Visible = false
	dBanner.ZIndex = 21
	dBanner.Parent = bOverlay
	disruptionBanner = dBanner

	-- Victory / Failed full-screen sterile backdrop (prevents Lobby bleed-through behind defeat)
	local eOverlay = Instance.new("Frame")
	eOverlay.Name = "ShiftSummary"
	eOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	eOverlay.Position = UDim2.fromScale(0.5, 0.5)
	eOverlay.Size = UDim2.fromScale(1, 1)
	eOverlay.BackgroundColor3 = Color3.fromRGB(10, 15, 18)
	eOverlay.BorderSizePixel = 0
	eOverlay.Visible = false
	eOverlay.ZIndex = 15
	eOverlay.Parent = gui
	endOverlay = eOverlay

	local eCard = Instance.new("Frame")
	eCard.Name = "SummaryContent"
	eCard.AnchorPoint = Vector2.new(0.5, 0.5)
	eCard.Position = UDim2.fromScale(0.5, 0.5)
	eCard.Size = UDim2.fromOffset(520, 230)
	eCard.BackgroundTransparency = 1
	eCard.BorderSizePixel = 0
	eCard.ZIndex = 16
	eCard.Parent = eOverlay
	fitPanel(eCard)

	local eRule = Instance.new("Frame")
	eRule.AnchorPoint = Vector2.new(0.5, 0)
	eRule.Position = UDim2.new(0.5, 0, 0, 62)
	eRule.Size = UDim2.fromOffset(260, 1)
	eRule.BackgroundColor3 = TEAL
	eRule.BorderSizePixel = 0
	eRule.ZIndex = 16
	eRule.Parent = eCard

	local eTitle = Instance.new("TextLabel")
	eTitle.BackgroundTransparency = 1
	eTitle.Position = UDim2.fromOffset(20, 20)
	eTitle.Size = UDim2.new(1, -40, 0, 34)
	eTitle.Font = MONO
	eTitle.TextSize = 20
	eTitle.TextWrapped = true
	eTitle.ZIndex = 16
	eTitle.Parent = eCard
	endTitleLabel = eTitle

	local eDetail = Instance.new("TextLabel")
	eDetail.BackgroundTransparency = 1
	eDetail.Position = UDim2.fromOffset(20, 78)
	eDetail.Size = UDim2.new(1, -40, 0, 74)
	eDetail.Font = SANS
	eDetail.TextSize = 15
	eDetail.TextColor3 = PAPER
	eDetail.TextWrapped = true
	eDetail.ZIndex = 16
	eDetail.Parent = eCard
	endDetailLabel = eDetail

	local resetBtn = Instance.new("TextButton")
	resetBtn.AnchorPoint = Vector2.new(0, 1)
	resetBtn.Position = UDim2.new(0, 20, 1, -18)
	resetBtn.Size = UDim2.fromOffset(220, 42)
	resetBtn.BackgroundColor3 = SURFACE_ELEVATED
	resetBtn.BorderSizePixel = 0
	resetBtn.AutoButtonColor = false
	resetBtn.TextColor3 = MINT
	resetBtn.Font = MONO
	resetBtn.TextSize = 13
	resetBtn.Text = "INITIATE NEXT SHIFT"
	resetBtn.ZIndex = 16
	resetBtn.Parent = eCard
	makeStroke(resetBtn, TEAL, 1)
	SoundManager.bindButton(resetBtn)
	resetBtn.Activated:Connect(function()
		if remotes then
			remotes.RequestReset:FireServer()
		end
	end)

	local lobbyBtn = Instance.new("TextButton")
	lobbyBtn.AnchorPoint = Vector2.new(1, 1)
	lobbyBtn.Position = UDim2.new(1, -20, 1, -18)
	lobbyBtn.Size = UDim2.fromOffset(220, 42)
	lobbyBtn.BackgroundColor3 = SURFACE_DARK
	lobbyBtn.BorderSizePixel = 0
	lobbyBtn.AutoButtonColor = false
	lobbyBtn.TextColor3 = PAPER
	lobbyBtn.Font = MONO
	lobbyBtn.TextSize = 13
	lobbyBtn.Text = "RETURN TO RECRUITMENT"
	lobbyBtn.ZIndex = 16
	lobbyBtn.Parent = eCard
	makeStroke(lobbyBtn, METAL, 1)
	SoundManager.bindButton(lobbyBtn)
	lobbyBtn.Activated:Connect(function()
		if remotes then
			remotes.ReturnToLobby:FireServer()
		end
	end)

	gui.Parent = playerGui
end

function HudController.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	buildUi()

	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		refreshHudVisibility()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if activeRepairSession and input.KeyCode == Enum.KeyCode.Space then
			submitRepairHit()
		elseif (activeTerminalSession or activeRepairSession) and input.KeyCode == Enum.KeyCode.Escape then
			closeAllModals()
		elseif not gameProcessed and input.KeyCode == Enum.KeyCode.E then
			PlayerController.triggerInteractionKick(0.3)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local puzzle = activeRepairSession
		if puzzle and repairNeedle then
			local elapsed = workspace:GetServerTimeNow() - puzzle.startedAt
			if elapsed > 45 then
				closeAllModals()
				return
			end
			repairMarkerPos = ShiftLogic.repairSample(elapsed, puzzle.speed)
			repairNeedle.Position = UDim2.fromScale(repairMarkerPos, 0)
		end
	end)

	remoteMap.ShiftSnapshot.OnClientEvent:Connect(function(snapshot: Types.ShiftSnapshot)
		HudController.applySnapshot(snapshot)
	end)

	Players.LocalPlayer:GetAttributeChangedSignal("WatchingFilm"):Connect(function()
		refreshHudVisibility()
	end)

	Players.LocalPlayer:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
		refreshTorchIndicator()
	end)

	local oversightPing = getOptionalRemote(remoteMap, "OversightPing")
	if oversightPing then
		oversightPing.OnClientEvent:Connect(function(payload: OversightPingPayload)
			showOversightPingNotice(payload)
		end)
	end

	remoteMap.TaskPrompt.OnClientEvent:Connect(function(kind: string, payload: any)
		PlayerController.triggerInteractionKick(0.4)
		if kind == "Terminal" then
			openTerminalModal(payload :: Types.TerminalPuzzle)
		elseif kind == "Repair" then
			openRepairModal(payload :: Types.RepairPuzzle)
		end
	end)

	remoteMap.HorrorCue.OnClientEvent:Connect(function(payload: Types.HorrorCuePayload)
		HudController.handleHorrorCue(payload)
	end)

	remoteMap.DisruptionCue.OnClientEvent:Connect(function(payload: Types.DisruptionCuePayload)
		HudController.handleDisruptionCue(payload)
	end)

	remoteMap.Notification.OnClientEvent:Connect(function(message: string, isAlert: boolean?)
		AudioController.playCue(if isAlert then "Alert" else "Click", 0.3, 1)
		HudController.showToast(message, isAlert)
	end)

	remoteMap.SurveillanceAlert.OnClientEvent:Connect(function(cameraId: string)
		SoundManager.playUI("AlertChime")
		HudController.showToast("SURVEILLANCE TRACKING — " .. cameraId, true)
	end)
end

return HudController
