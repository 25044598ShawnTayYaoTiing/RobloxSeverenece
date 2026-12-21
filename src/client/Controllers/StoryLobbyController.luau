--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerController = require("./PlayerController")
local AudioController = require("./AudioController")
local SoundManager = require("./SoundManager")

local StoryLobbyController = {}

-- Cold Severance-inspired industrial palette (brushed slate, dark iron, cold fluorescent phosphor)
local HOUSING_BG = Color3.fromRGB(17, 23, 27)
local HOUSING_STROKE = Color3.fromRGB(58, 72, 80)
local TOP_BEVEL = Color3.fromRGB(92, 110, 120)
local ETCH_RULE = Color3.fromRGB(40, 52, 60)
local RECESS_BG = Color3.fromRGB(11, 16, 19)

local SLOT_EMPTY_BG = Color3.fromRGB(14, 20, 24)
local SLOT_EMPTY_BORDER = Color3.fromRGB(42, 54, 62)
local SLOT_OCCUPIED_BG = Color3.fromRGB(34, 46, 54)
local SLOT_OCCUPIED_BAR = Color3.fromRGB(154, 176, 184)
local SLOT_READY_BG = Color3.fromRGB(28, 50, 48)
local SLOT_READY_BAR = Color3.fromRGB(190, 230, 220)

local LED_LIT = Color3.fromRGB(186, 214, 218)
local LED_URGENT = Color3.fromRGB(206, 158, 88)
local LED_DARK = Color3.fromRGB(24, 32, 37)

local KEY_BG = Color3.fromRGB(30, 40, 46)
local KEY_HOVER = Color3.fromRGB(40, 52, 60)
local KEY_READY_ON = Color3.fromRGB(24, 45, 44)
local KEY_READY_STROKE = Color3.fromRGB(92, 134, 126)
local KEY_LEAVE_BG = Color3.fromRGB(25, 32, 36)
local KEY_LEAVE_HOVER = Color3.fromRGB(42, 34, 36)
local OXIDE_ACCENT = Color3.fromRGB(128, 66, 62)

local TEXT_PRIMARY = Color3.fromRGB(214, 224, 228)
local TEXT_MUTED = Color3.fromRGB(124, 140, 148)
local TEXT_READY = Color3.fromRGB(216, 242, 234)
local TEXT_URGENT = Color3.fromRGB(214, 168, 112)

local SANS_REG = Enum.Font.Gotham
local SANS_MED = Enum.Font.GothamMedium
local SANS_BOLD = Enum.Font.GothamBold
local MONO = Enum.Font.Code

local SEGMENT_COUNT = 12
local BOOT_SEGMENT_COUNT = 16
local MAX_SLOTS = 4
local REST_POS = UDim2.fromScale(0.5, 0.87)
local HIDDEN_POS = UDim2.new(0.5, 0, 0.87, 16)

local CRT_BG = Color3.fromRGB(10, 15, 18) -- #0A0F12 matte charcoal
local CRT_PANEL_BG = Color3.fromRGB(13, 19, 23)
local CRT_TEAL = Color3.fromRGB(162, 231, 213)
local CRT_PAPER = Color3.fromRGB(214, 224, 228)
local CRT_RULE_DIM = Color3.fromRGB(48, 66, 72)
local CRT_SEG_DARK = Color3.fromRGB(20, 29, 34)
local BOOT_LINES = {
	"MERIDIAN BIOTECH  ·  CONTINUITY OS v4.06",
	"FLOOR DIRECTORY: 15 LEVELS INDEXED",
	"ACTIVE ASSIGNMENT: ANNEX 06  ·  LEVEL 06",
	"PARTITION CHECK: NOMINAL",
}
local BOOT_LINE_TIMES = { 0.25, 0.85, 1.45, 2.05 }
local BOOT_TOTAL_DURATION = 2.6

type SlotCell = {
	frame: Frame,
	stroke: UIStroke,
	topBar: Frame,
	indexLbl: TextLabel,
	stateLbl: TextLabel,
}

local remotes: Remotes.RemoteMap? = nil
local subtitlesEnabled = true

-- Elevator Dispatch Console Plate refs
local dispatchPlate: CanvasGroup? = nil
local modeLabel: TextLabel? = nil
local countLabel: TextLabel? = nil
local timerLabel: TextLabel? = nil
local timerPip: Frame? = nil
local slotCells: { SlotCell } = {}
local progressSegments: { Frame } = {}
local readyBtn: TextButton? = nil
local readyBtnStroke: UIStroke? = nil
local readyLed: Frame? = nil
local readyText: TextLabel? = nil

-- Console animation & countdown state
local plateVisible = false
local activeTween: Tween? = nil
local currentBayKey = ""
local trackedMaxCountdown = 12
local localReadyState = false
local pipPulseToggle = false

-- Dialogue / Subtitle UI refs
local dialogueBox: Frame? = nil
local dialogueSpeaker: TextLabel? = nil
local dialogueText: TextLabel? = nil
local dialogueSeq = 0
local pendingDialogue: Types.DialogueCuePayload? = nil

-- CRT Boot / Loading Screen refs
local bootGui: ScreenGui? = nil
local bootRoot: CanvasGroup? = nil
local bootLines: { TextLabel } = {}
local bootSegments: { Frame } = {}
local bootStatusLabel: TextLabel? = nil
local bootPercentLabel: TextLabel? = nil
local bootSkipButton: TextButton? = nil
local bootScanlineLayer: Frame? = nil
local bootSweepBar: Frame? = nil
local bootActive = false
local bootRunId = 0
local bootFadeTween: Tween? = nil
local currentGameMode = "Lobby"
local isInQueue = false
local bootOnComplete: (() -> ())? = nil

-- Lobby Utility Bar refs (Requisition + Protocol Variants)
local lobbyUtilityBar: Frame? = nil
local variantsBadgeLabel: TextLabel? = nil
local lobbyGuiRef: ScreenGui? = nil

-- Cinematic UI refs
local cinematicOverlay: Frame? = nil
local cinematicTitle: TextLabel? = nil
local cinematicSub: TextLabel? = nil
local cinematicSkipFlag = false
local cinematicRunId = 0

local function makeStroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function makeRivet(parent: Instance, pos: UDim2, anchor: Vector2)
	local r = Instance.new("Frame")
	r.Name = "Rivet"
	r.AnchorPoint = anchor
	r.Position = pos
	r.Size = UDim2.fromOffset(3, 3)
	r.BackgroundColor3 = Color3.fromRGB(10, 14, 16)
	r.BorderSizePixel = 0
	r.ZIndex = 6
	r.Parent = parent
	makeStroke(r, Color3.fromRGB(54, 68, 76), 1)
end

local function callCosmeticsToggle()
	local parent = script.Parent
	if not parent then
		return
	end
	local mod = parent:FindFirstChild("CosmeticsController")
	if not mod or not mod:IsA("ModuleScript") then
		return
	end
	local ok, ctrl = pcall(require, mod)
	if ok and type(ctrl) == "table" and type(ctrl.toggle) == "function" then
		ctrl.toggle()
	end
end

local function parseActiveVariantCount(raw: any): number
	if type(raw) == "number" then
		return math.max(0, math.floor(raw))
	end
	if type(raw) == "string" then
		local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
		if trimmed == "" or string.lower(trimmed) == "none" or trimmed == "0" then
			return 0
		end
		local asNum = tonumber(trimmed)
		if asNum then
			return math.max(0, math.floor(asNum))
		end
		local count = 0
		for token in string.gmatch(trimmed, "[^,;]+") do
			if string.match(token, "%S") then
				count += 1
			end
		end
		return count
	end
	return 0
end

local function refreshVariantsReadout()
	if not variantsBadgeLabel then
		return
	end
	local count = parseActiveVariantCount(workspace:GetAttribute("ActiveProtocolModifiers"))
	if count > 0 then
		variantsBadgeLabel.Text = string.format("VARIANTS: %d ACTIVE", count)
		variantsBadgeLabel.Visible = true
	else
		variantsBadgeLabel.Visible = false
	end
end

local function refreshLobbyUtilityVisibility()
	if not lobbyUtilityBar then
		return
	end
	local watchingFilm = Players.LocalPlayer:GetAttribute("WatchingFilm") == true
	lobbyUtilityBar.Visible = currentGameMode == "Lobby" and not bootActive and not watchingFilm
end

local function applyLobbyUtilityResponsiveAnchor()
	if not lobbyUtilityBar or not lobbyGuiRef then
		return
	end
	local narrowOrTouch = (lobbyGuiRef.AbsoluteSize.X > 0 and lobbyGuiRef.AbsoluteSize.X < 700)
		or UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if narrowOrTouch then
		lobbyUtilityBar.AnchorPoint = Vector2.new(0, 0)
		lobbyUtilityBar.Position = UDim2.fromOffset(16, 52)
	else
		lobbyUtilityBar.AnchorPoint = Vector2.new(0, 1)
		lobbyUtilityBar.Position = UDim2.new(0, 18, 1, -18)
	end
end

local function setPlateVisible(show: boolean)
	local plate = dispatchPlate
	if not plate or plateVisible == show then
		return
	end
	plateVisible = show

	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end

	if show then
		plate.Visible = true
		plate.Position = HIDDEN_POS
		plate.GroupTransparency = 1
		local tw = TweenService:Create(
			plate,
			TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Position = REST_POS, GroupTransparency = 0 }
		)
		activeTween = tw
		tw:Play()
		AudioController.playCue("Click", 0.16, 0.92)
	else
		local tw = TweenService:Create(
			plate,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = HIDDEN_POS, GroupTransparency = 1 }
		)
		activeTween = tw
		tw.Completed:Connect(function(playbackState: Enum.PlaybackState)
			if playbackState == Enum.PlaybackState.Completed and not plateVisible and dispatchPlate then
				dispatchPlate.Visible = false
			end
		end)
		tw:Play()
	end
end

local RunService = game:GetService("RunService")
local Actions = game:GetService("ContextActionService")
local player = Players.LocalPlayer
local opening: Types.CinematicCuePayload = {
	cinematicId = "intake",
	skippable = true,
	shots = {
		{
			title = "MERIDIAN BIOTECH    /    INTAKE",
			subtitle = "Thank you for choosing Continuity Partitioning.",
			duration = 4.2,
			cameraPos = { -8, 8, 199 },
			lookAt = { 0, 5, 176 },
		},
		{
			title = "EMPLOYEE ONBOARDING    /    M-0601",
			subtitle = "Personal belongings and outside memories remain above ground.",
			duration = 4.8,
			cameraPos = { 0, 5.6, 184 },
			lookAt = { 0, 5.4, 177 },
		},
		{
			title = "ANNEX 06    /    09:00",
			subtitle = "Down here, your work is quiet, purposeful, and confidential.",
			duration = 5.4,
			cameraPos = { 0, 6, 39 },
			lookAt = { 0, 4.6, -20 },
		},
		{
			title = "ATTENDANCE LEDGER    /    DISCREPANCY",
			subtitle = "Orientation record logged: Shift 01 — Last clock-in: 419 days ago.",
			duration = 5.2,
			cameraPos = { -4, 5.5, 24 },
			lookAt = { 4, 4, 36 },
		},
		{
			title = "MERIDIAN BIOTECH    /    WELCOME",
			subtitle = "Please report to reception. Your department is waiting.",
			duration = 4.4,
			cameraPos = { 0, 5.1, -27 },
			lookAt = { 0, 5, -45 },
		},
	},
}
local oldFov = 70
local oldPose = CFrame.identity
local oldFocus = CFrame.identity
local prompts = game:GetService("ProximityPromptService")
local promptsEnabled = true
local canSkip = false
local skipButton: TextButton? = nil
local bottomSkipHit: TextButton? = nil
local progress: Frame? = nil
local fade: Frame? = nil
local activeCinematicId = ""

local function formatSkipHint(): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Touch
		then "Tap to skip"
		elseif input == Enum.PreferredInput.Gamepad then "Skip   [A]"
		else "Skip   [Space]"
end

local function isReducedMotion(): boolean
	return GuiService.ReducedMotionEnabled
end

local showDialogue: (payload: Types.DialogueCuePayload) -> ()

local function flushPendingDialogue()
	local queued = pendingDialogue
	if not queued then
		return
	end
	pendingDialogue = nil
	local seqAtFlush = dialogueSeq
	task.delay(0.25, function()
		if dialogueSeq ~= seqAtFlush then
			return
		end
		if player:GetAttribute("WatchingFilm") == true or bootActive then
			if not pendingDialogue then
				pendingDialogue = queued
			end
			return
		end
		showDialogue(queued)
	end)
end

local function finishBootScreen(skipped: boolean, allowCallback: boolean, keepWatchingFlag: boolean?)
	if not bootActive then
		return
	end
	bootActive = false
	bootRunId += 1
	local myStopId = bootRunId
	local callback = bootOnComplete
	bootOnComplete = nil

	if bootFadeTween then
		bootFadeTween:Cancel()
		bootFadeTween = nil
	end
	Actions:UnbindAction("MeridianBoot")

	if skipped then
		SoundManager.playUI("ButtonClick")
	end

	local willRunCallback = allowCallback and callback ~= nil and not isInQueue and currentGameMode == "Lobby"

	local function hideBootGui()
		if bootRunId ~= myStopId then
			return
		end
		if bootRoot then
			bootRoot.Visible = false
			bootRoot.GroupTransparency = 0
		end
		if bootGui then
			bootGui.Enabled = false
		end
	end

	if bootRoot and not skipped and allowCallback and not isReducedMotion() then
		local tw = TweenService:Create(
			bootRoot,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ GroupTransparency = 1 }
		)
		bootFadeTween = tw
		tw.Completed:Once(function()
			bootFadeTween = nil
			hideBootGui()
		end)
		tw:Play()
	else
		hideBootGui()
	end

	if willRunCallback and callback then
		callback()
	end
	local cinematicShowing = cinematicOverlay ~= nil and cinematicOverlay.Visible
	if not keepWatchingFlag and not cinematicShowing then
		SoundManager.duckAmbience(false, 0.45)
		player:SetAttribute("WatchingFilm", false)
		flushPendingDialogue()
	end
	refreshLobbyUtilityVisibility()
end

local function skipBoot()
	if bootActive then
		finishBootScreen(true, true)
	end
end

local function playBootScreen(onComplete: () -> ())
	if bootActive or not bootGui or not bootRoot then
		onComplete()
		return
	end
	if bootFadeTween then
		bootFadeTween:Cancel()
		bootFadeTween = nil
	end

	bootActive = true
	bootRunId += 1
	local myRun = bootRunId
	bootOnComplete = onComplete

	local reduced = isReducedMotion()
	for _, line in ipairs(bootLines) do
		line.Visible = false
		line.TextTransparency = if reduced then 0 else 0.15
	end
	for _, seg in ipairs(bootSegments) do
		seg.BackgroundColor3 = CRT_SEG_DARK
	end
	if bootStatusLabel then
		bootStatusLabel.Text = "INITIALIZING PARTITION..."
		bootStatusLabel.TextColor3 = TEXT_MUTED
	end
	if bootPercentLabel then
		bootPercentLabel.Text = "000%"
	end
	if bootSweepBar then
		bootSweepBar.Visible = not reduced
		bootSweepBar.Position = UDim2.fromScale(0, -0.08)
	end
	if bootScanlineLayer then
		bootScanlineLayer.Position = UDim2.fromOffset(0, 0)
	end

	bootRoot.GroupTransparency = 0
	bootRoot.Visible = true
	bootGui.Enabled = true

	if dialogueBox then
		dialogueBox.Visible = false
	end
	player:SetAttribute("WatchingFilm", true)
	refreshLobbyUtilityVisibility()
	SoundManager.duckAmbience(true, 0.25)
	SoundManager.playUI("CrtBoot")

	Actions:BindActionAtPriority(
		"MeridianBoot",
		function(_, state, input)
			if
				state == Enum.UserInputState.Begin
				and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA)
				and not UserInputService:GetFocusedTextBox()
			then
				task.defer(skipBoot)
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		3100,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA,
		Enum.PlayerActions.CharacterForward,
		Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight,
		Enum.PlayerActions.CharacterJump
	)

	task.spawn(function()
		local start = os.clock()
		local nextLineIdx = 1
		local lastLit = 0
		local lastJitterAt = 0

		while bootActive and bootRunId == myRun do
			local elapsed = os.clock() - start
			local ratio = math.clamp(elapsed / BOOT_TOTAL_DURATION, 0, 1)

			if nextLineIdx <= #BOOT_LINE_TIMES and elapsed >= BOOT_LINE_TIMES[nextLineIdx] then
				local lbl = bootLines[nextLineIdx]
				if lbl then
					lbl.Visible = true
					lbl.TextTransparency = 0
				end
				SoundManager.playUI("TextReveal", 0.55)
				nextLineIdx += 1
			end

			local litCount = math.clamp(math.floor(ratio * BOOT_SEGMENT_COUNT + 0.001), 0, BOOT_SEGMENT_COUNT)
			if litCount ~= lastLit then
				lastLit = litCount
				for idx, seg in ipairs(bootSegments) do
					seg.BackgroundColor3 = if idx <= litCount then CRT_TEAL else CRT_SEG_DARK
				end
			end

			if bootPercentLabel then
				bootPercentLabel.Text = string.format("%03d%%", math.floor(ratio * 100))
			end
			if ratio >= 0.82 and bootStatusLabel then
				bootStatusLabel.Text = "NOMINAL  ·  ENTERING LOBBY"
				bootStatusLabel.TextColor3 = CRT_TEAL
			end

			if not reduced then
				if bootSweepBar then
					local sweepY = ((elapsed * 0.42) % 1.16) - 0.08
					bootSweepBar.Position = UDim2.fromScale(0, sweepY)
				end
				if bootScanlineLayer and elapsed - lastJitterAt >= 0.09 then
					lastJitterAt = elapsed
					local jitterY = if math.floor(elapsed * 11) % 7 == 0 then 1 else 0
					bootScanlineLayer.Position = UDim2.fromOffset(0, jitterY)
				end
			end

			if elapsed >= BOOT_TOTAL_DURATION then
				break
			end
			RunService.RenderStepped:Wait()
		end

		if bootActive and bootRunId == myRun then
			finishBootScreen(false, true)
		end
	end)
end

local function endCinematic()
	if not cinematicOverlay or not cinematicOverlay.Visible then
		return
	end
	local finishedId = activeCinematicId
	activeCinematicId = ""
	cinematicSkipFlag = true
	cinematicOverlay.Visible = false
	Actions:UnbindAction("MeridianFilm")
	RunService:UnbindFromRenderStep("FilmMovement")
	prompts.Enabled = promptsEnabled
	SoundManager.duckAmbience(false, 0.6)
	local cam = workspace.CurrentCamera
	if cam then
		cam.FieldOfView = oldFov
		cam.CFrame = oldPose
		cam.Focus = oldFocus

		cam.CameraType = Enum.CameraType.Custom
	end
	player:SetAttribute("WatchingFilm", false)
	refreshLobbyUtilityVisibility()
	PlayerController.setCinematicActive(false)
	if remotes and finishedId == "ch1_arrival" then
		remotes.SkipCinematic:FireServer()
	end
	flushPendingDialogue()
end

local function skip()
	if canSkip and cinematicOverlay and cinematicOverlay.Visible then
		SoundManager.playUI("ButtonClick")
		endCinematic()
	end
end

local function playCinematic(payload: Types.CinematicCuePayload)
	if bootActive then
		finishBootScreen(false, false, true)
	end
	local cam = workspace.CurrentCamera
	if not cam or not cinematicOverlay or not cinematicTitle or not cinematicSub then
		return
	end
	if not cinematicOverlay.Visible then
		oldFov = cam.FieldOfView
		oldPose = cam.CFrame
		oldFocus = cam.Focus
		promptsEnabled = prompts.Enabled
		prompts.Enabled = false
		RunService:BindToRenderStep("FilmMovement", Enum.RenderPriority.Input.Value + 1, function()
			player:Move(Vector3.zero)
		end)
	end
	cinematicRunId += 1
	local myRun = cinematicRunId
	activeCinematicId = payload.cinematicId
	cinematicSkipFlag = false
	canSkip = payload.skippable
	SoundManager.duckAmbience(true, 0.35)
	if payload.cinematicId == "intake" or payload.cinematicId == "ch1_arrival" then
		SoundManager.play2D("ElevatorDing", 0.5, 0.94)
	end
	if skipButton then
		skipButton.Visible = canSkip
	end
	if bottomSkipHit then
		bottomSkipHit.Visible = canSkip
	end
	if dialogueBox then
		dialogueBox.Visible = false
	end
	cinematicOverlay.Visible = true
	player:SetAttribute("WatchingFilm", true)
	refreshLobbyUtilityVisibility()
	PlayerController.setCinematicActive(true)
	cam.CameraType = Enum.CameraType.Scriptable
	Actions:BindActionAtPriority(
		"MeridianFilm",
		function(_, state, input)
			if
				state == Enum.UserInputState.Begin
				and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA)
				and not UserInputService:GetFocusedTextBox()
			then
				task.defer(skip)
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		3000,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA,
		Enum.PlayerActions.CharacterForward,
		Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight,
		Enum.PlayerActions.CharacterJump
	)
	task.spawn(function()
		local total = 0
		for _, shot in payload.shots do
			total += shot.duration
		end
		local start = os.clock()
		local offset = 0
		for _, shot in payload.shots do
			if cinematicSkipFlag or cinematicRunId ~= myRun then
				return
			end
			local pos = Vector3.new(shot.cameraPos[1], shot.cameraPos[2], shot.cameraPos[3])
			local target = Vector3.new(shot.lookAt[1], shot.lookAt[2], shot.lookAt[3])
			local view = CFrame.lookAt(pos, target)
			if cinematicTitle then
				cinematicTitle.Text = shot.title
			end
			if cinematicSub then
				cinematicSub.Text = if subtitlesEnabled or payload.cinematicId == "intake" then shot.subtitle else ""
			end
			SoundManager.playUI("TextReveal", 0.65)
			while not cinematicSkipFlag and cinematicRunId == myRun do
				local elapsed = os.clock() - start
				local t = math.clamp((elapsed - offset) / shot.duration, 0, 1)
				if t >= 1 then
					break
				end
				local ease = t * t * (3 - 2 * t)
				cam.FieldOfView = 56 - 3 * ease
				cam.CFrame = view * CFrame.new(0, 0, -ease * 0.85)
				cam.Focus = CFrame.new(target)
				if fade then
					fade.BackgroundTransparency = math.clamp(math.min(t, 1 - t) * 11, 0, 1)
				end
				if progress then
					progress.Size = UDim2.fromScale(math.clamp(elapsed / math.max(total, 0.001), 0, 1), 1)
				end
				RunService.RenderStepped:Wait()
			end
			offset += shot.duration
		end
		if cinematicRunId == myRun then
			endCinematic()
		end
	end)
end

local Voice = require(script.Parent.NpcVoiceController)
showDialogue = function(payload: Types.DialogueCuePayload)
	if player:GetAttribute("WatchingFilm") == true or bootActive then
		pendingDialogue = payload
		return
	end
	if not subtitlesEnabled or not dialogueBox or not dialogueSpeaker or not dialogueText then
		return
	end
	dialogueSeq += 1
	local seq = dialogueSeq
	dialogueSpeaker.Text = payload.speaker
	dialogueSpeaker.TextColor3 = if payload.urgent then TEXT_URGENT else TEXT_PRIMARY
	dialogueText.Text = payload.text
	dialogueBox.Visible = true
	AudioController.playCue("Click", 0.18, 1.02)

	task.delay(math.max(2.5, payload.duration), function()
		local deadline = os.clock() + 25
		while dialogueSeq == seq and Voice.busy() and os.clock() < deadline do
			task.wait(0.1)
		end
		if dialogueSeq == seq and dialogueBox then
			dialogueBox.Visible = false
		end
	end)
end

local function formatModeHeader(snap: Types.LobbySnapshot): string
	local cap = math.clamp(snap.maxPlayers or 4, 1, 4)
	if snap.queueMode == "Private" then
		return if snap.partyCode then ("PRIVATE  ·  " .. snap.partyCode) else "PRIVATE"
	end
	local modeNames = {
		[1] = "BAY 01  ·  1P",
		[2] = "BAY 02  ·  2P",
		[3] = "BAY 03  ·  3P",
		[4] = "BAY 04  ·  4P",
	}
	return modeNames[cap] or (snap.activeBoxLabel or string.upper(snap.queueMode))
end

local function updateReadyButtonVisual(isReady: boolean)
	localReadyState = isReady
	if readyBtn then
		readyBtn.BackgroundColor3 = if isReady then KEY_READY_ON else KEY_BG
	end
	if readyBtnStroke then
		readyBtnStroke.Color = if isReady then KEY_READY_STROKE else HOUSING_STROKE
	end
	if readyLed then
		readyLed.BackgroundColor3 = if isReady then SLOT_READY_BAR else Color3.fromRGB(56, 72, 80)
	end
	if readyText then
		readyText.Text = if isReady then "READY  [ON]" else "READY"
		readyText.TextColor3 = if isReady then TEXT_READY else TEXT_PRIMARY
	end
end

local function applyLobbySnapshot(snap: Types.LobbySnapshot)
	subtitlesEnabled = snap.subtitlesEnabled

	local inQueue = snap.inLobby and #snap.members > 0
	isInQueue = inQueue
	if inQueue then
		finishBootScreen(false, false)
		endCinematic()
	end
	setPlateVisible(inQueue)
	if not inQueue then
		currentBayKey = ""
		trackedMaxCountdown = 12
		updateReadyButtonVisual(false)
		return
	end

	local cap = math.clamp(snap.maxPlayers or 4, 1, 4)
	local bayKey = (snap.activeBoxLabel or snap.queueMode) .. "_" .. tostring(cap)
	if bayKey ~= currentBayKey then
		currentBayKey = bayKey
		trackedMaxCountdown = if snap.countdown and snap.countdown > 0
			then snap.countdown
			else (if cap == 1 then 4 else 12)
	elseif snap.countdown and snap.countdown > trackedMaxCountdown then
		trackedMaxCountdown = snap.countdown
	end

	if modeLabel then
		modeLabel.Text = formatModeHeader(snap)
	end
	if countLabel then
		countLabel.Text = string.format("%d/%d", #snap.members, cap)
	end

	-- Update dynamic player slots (only show 1..cap slots!)
	local localUserId = Players.LocalPlayer.UserId
	local isLocalReady = false
	for i = 1, MAX_SLOTS do
		local cell = slotCells[i]
		if not cell then
			continue
		end
		cell.frame.Visible = i <= cap
		local member = snap.members[i]
		if member then
			if member.userId == localUserId then
				isLocalReady = member.ready
			end
			if member.ready then
				cell.frame.BackgroundColor3 = SLOT_READY_BG
				cell.stroke.Color = KEY_READY_STROKE
				cell.topBar.BackgroundColor3 = SLOT_READY_BAR
				cell.indexLbl.TextColor3 = TEXT_READY
				cell.stateLbl.Text = "READY"
				cell.stateLbl.TextColor3 = TEXT_READY
			else
				cell.frame.BackgroundColor3 = SLOT_OCCUPIED_BG
				cell.stroke.Color = HOUSING_STROKE
				cell.topBar.BackgroundColor3 = SLOT_OCCUPIED_BAR
				cell.indexLbl.TextColor3 = TEXT_PRIMARY
				cell.stateLbl.Text = "IN BAY"
				cell.stateLbl.TextColor3 = TEXT_PRIMARY
			end
		else
			cell.frame.BackgroundColor3 = SLOT_EMPTY_BG
			cell.stroke.Color = SLOT_EMPTY_BORDER
			cell.topBar.BackgroundColor3 = SLOT_EMPTY_BORDER
			cell.indexLbl.TextColor3 = TEXT_MUTED
			cell.stateLbl.Text = "OPEN"
			cell.stateLbl.TextColor3 = TEXT_MUTED
		end
	end

	updateReadyButtonVisual(isLocalReady)

	-- Update countdown readout & 12-segment stepped LED progress bar
	local cd = snap.countdown
	local urgent = cd ~= nil and cd <= 3
	pipPulseToggle = not pipPulseToggle

	if timerLabel then
		if cd ~= nil then
			timerLabel.Text = string.format("00:%02d", math.max(0, cd))
			timerLabel.TextColor3 = if urgent then TEXT_URGENT else TEXT_PRIMARY
		else
			timerLabel.Text = "HOLD"
			timerLabel.TextColor3 = TEXT_MUTED
		end
	end

	if timerPip then
		if cd ~= nil then
			timerPip.BackgroundColor3 = if urgent then LED_URGENT else SLOT_READY_BAR
			timerPip.BackgroundTransparency = if pipPulseToggle then 0 else 0.45
		else
			timerPip.BackgroundColor3 = SLOT_EMPTY_BORDER
			timerPip.BackgroundTransparency = 0
		end
	end

	local litCount = 0
	if cd ~= nil and trackedMaxCountdown > 0 then
		local ratio = math.clamp(cd / trackedMaxCountdown, 0, 1)
		litCount = math.clamp(math.ceil(ratio * SEGMENT_COUNT), 0, SEGMENT_COUNT)
	end
	local litColor = if urgent then LED_URGENT else LED_LIT
	for idx, seg in ipairs(progressSegments) do
		if idx <= litCount then
			seg.BackgroundColor3 = litColor
		else
			seg.BackgroundColor3 = LED_DARK
		end
	end
end

local function buildDispatchConsole(gui: ScreenGui)
	-- Handcrafted Brushed-Steel Elevator Dispatch Console Plate (sharp 0px machined edges)
	local plate = Instance.new("CanvasGroup")
	plate.Name = "ActiveQueueBar"
	plate.AnchorPoint = Vector2.new(0.5, 1)
	plate.Position = HIDDEN_POS
	plate.Size = UDim2.fromOffset(436, 124)
	local scale = Instance.new("UIScale")
	scale.Parent = plate
	local function fit()
		scale.Scale = math.clamp((gui.AbsoluteSize.X - 20) / 436, 0.45, 1)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	plate.BackgroundColor3 = HOUSING_BG
	plate.BorderSizePixel = 0
	plate.GroupTransparency = 1
	plate.Visible = false
	plate.ZIndex = 14
	plate.Parent = gui
	makeStroke(plate, HOUSING_STROKE, 1)
	dispatchPlate = plate

	-- Dedicated brushed-steel backplate (UIGradient on CanvasGroup itself darkens child text!)
	local backplate = Instance.new("Frame")
	backplate.Name = "Backplate"
	backplate.Size = UDim2.fromScale(1, 1)
	backplate.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	backplate.BorderSizePixel = 0
	backplate.ZIndex = 1
	backplate.Parent = plate

	local sheen = Instance.new("UIGradient")
	sheen.Rotation = 90
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 37, 43)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(19, 26, 31)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 19, 23)),
	})
	sheen.Parent = backplate

	-- Top machined highlight lip & bottom shadow edge
	local topLip = Instance.new("Frame")
	topLip.Size = UDim2.new(1, 0, 0, 1)
	topLip.BackgroundColor3 = TOP_BEVEL
	topLip.BackgroundTransparency = 0.4
	topLip.BorderSizePixel = 0
	topLip.ZIndex = 5
	topLip.Parent = plate

	local botEdge = Instance.new("Frame")
	botEdge.AnchorPoint = Vector2.new(0, 1)
	botEdge.Position = UDim2.fromScale(0, 1)
	botEdge.Size = UDim2.new(1, 0, 0, 2)
	botEdge.BackgroundColor3 = Color3.fromRGB(6, 9, 11)
	botEdge.BorderSizePixel = 0
	botEdge.ZIndex = 5
	botEdge.Parent = plate

	-- Four machined corner rivets
	makeRivet(plate, UDim2.fromOffset(5, 5), Vector2.new(0, 0))
	makeRivet(plate, UDim2.new(1, -5, 0, 5), Vector2.new(1, 0))
	makeRivet(plate, UDim2.new(0, 5, 1, -6), Vector2.new(0, 1))
	makeRivet(plate, UDim2.new(1, -5, 1, -6), Vector2.new(1, 1))

	-- Top Telemetry Header Strip (Y = 7..27)
	local mLbl = Instance.new("TextLabel")
	mLbl.BackgroundTransparency = 1
	mLbl.Position = UDim2.fromOffset(14, 7)
	mLbl.Size = UDim2.fromOffset(195, 18)
	mLbl.Font = SANS_BOLD
	mLbl.TextSize = 11
	mLbl.TextColor3 = TEXT_PRIMARY
	mLbl.TextXAlignment = Enum.TextXAlignment.Left
	mLbl.Text = "BAY 01  ·  1P"
	mLbl.Parent = plate
	modeLabel = mLbl

	local cLbl = Instance.new("TextLabel")
	cLbl.BackgroundTransparency = 1
	cLbl.Position = UDim2.fromOffset(214, 7)
	cLbl.Size = UDim2.fromOffset(52, 18)
	cLbl.Font = MONO
	cLbl.TextSize = 12
	cLbl.TextColor3 = TEXT_MUTED
	cLbl.TextXAlignment = Enum.TextXAlignment.Right
	cLbl.Text = "1/1"
	cLbl.Parent = plate
	countLabel = cLbl

	local tPip = Instance.new("Frame")
	tPip.AnchorPoint = Vector2.new(1, 0.5)
	tPip.Position = UDim2.new(1, -68, 0, 16)
	tPip.Size = UDim2.fromOffset(6, 6)
	tPip.BackgroundColor3 = SLOT_READY_BAR
	tPip.BorderSizePixel = 0
	tPip.Parent = plate
	timerPip = tPip

	local tLbl = Instance.new("TextLabel")
	tLbl.BackgroundTransparency = 1
	tLbl.AnchorPoint = Vector2.new(1, 0)
	tLbl.Position = UDim2.new(1, -14, 0, 6)
	tLbl.Size = UDim2.fromOffset(50, 20)
	tLbl.Font = MONO
	tLbl.TextSize = 14
	tLbl.TextColor3 = TEXT_PRIMARY
	tLbl.TextXAlignment = Enum.TextXAlignment.Right
	tLbl.Text = "00:04"
	tLbl.Parent = plate
	timerLabel = tLbl

	-- Horizontal etched divider below header
	local hRule = Instance.new("Frame")
	hRule.Position = UDim2.fromOffset(12, 28)
	hRule.Size = UDim2.new(1, -24, 0, 1)
	hRule.BackgroundColor3 = ETCH_RULE
	hRule.BorderSizePixel = 0
	hRule.Parent = plate

	-- Vertical etched divider separating telemetry & physical push-switches
	local vRule = Instance.new("Frame")
	vRule.Position = UDim2.fromOffset(280, 34)
	vRule.Size = UDim2.fromOffset(1, 84)
	vRule.BackgroundColor3 = ETCH_RULE
	vRule.BorderSizePixel = 0
	vRule.Parent = plate

	-- LEFT: Dynamic Recessed Player Slots (1..4)
	local slotRow = Instance.new("Frame")
	slotRow.Name = "SlotRail"
	slotRow.BackgroundTransparency = 1
	slotRow.Position = UDim2.fromOffset(14, 36)
	slotRow.Size = UDim2.fromOffset(254, 44)
	slotRow.Parent = plate

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	slotLayout.Padding = UDim.new(0, 5)
	slotLayout.Parent = slotRow

	table.clear(slotCells)
	for i = 1, MAX_SLOTS do
		local cell = Instance.new("Frame")
		cell.Name = "Slot_" .. tostring(i)
		cell.LayoutOrder = i
		cell.Size = UDim2.fromScale(0, 1)
		cell.BackgroundColor3 = SLOT_EMPTY_BG
		cell.BorderSizePixel = 0
		cell.Parent = slotRow
		local cellStroke = makeStroke(cell, SLOT_EMPTY_BORDER, 1)

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, 0, 0, 2)
		topBar.BackgroundColor3 = SLOT_EMPTY_BORDER
		topBar.BorderSizePixel = 0
		topBar.Parent = cell

		local idxLbl = Instance.new("TextLabel")
		idxLbl.BackgroundTransparency = 1
		idxLbl.Position = UDim2.fromOffset(5, 3)
		idxLbl.Size = UDim2.new(1, -10, 0, 11)
		idxLbl.Font = MONO
		idxLbl.TextSize = 9
		idxLbl.TextColor3 = TEXT_MUTED
		idxLbl.TextXAlignment = Enum.TextXAlignment.Left
		idxLbl.Text = string.format("0%d", i)
		idxLbl.Parent = cell

		local stLbl = Instance.new("TextLabel")
		stLbl.BackgroundTransparency = 1
		stLbl.Position = UDim2.fromOffset(5, 14)
		stLbl.Size = UDim2.new(1, -10, 0, 12)
		stLbl.Font = SANS_BOLD
		stLbl.TextSize = 9
		stLbl.TextColor3 = TEXT_MUTED
		stLbl.TextXAlignment = Enum.TextXAlignment.Left
		stLbl.Text = "OPEN"
		stLbl.Parent = cell

		table.insert(slotCells, {
			frame = cell,
			stroke = cellStroke,
			topBar = topBar,
			indexLbl = idxLbl,
			stateLbl = stLbl,
		})
	end

	-- LEFT BOTTOM: 12-Segment Stepped LED Countdown Channel
	local progChannel = Instance.new("Frame")
	progChannel.Name = "SteppedProgress"
	progChannel.Position = UDim2.fromOffset(14, 90)
	progChannel.Size = UDim2.fromOffset(254, 20)
	progChannel.BackgroundColor3 = RECESS_BG
	progChannel.BorderSizePixel = 0
	progChannel.Parent = plate
	makeStroke(progChannel, ETCH_RULE, 1)

	local progPad = Instance.new("UIPadding")
	progPad.PaddingLeft, progPad.PaddingRight = UDim.new(0, 3), UDim.new(0, 3)
	progPad.PaddingTop, progPad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3)
	progPad.Parent = progChannel

	local progLayout = Instance.new("UIListLayout")
	progLayout.FillDirection = Enum.FillDirection.Horizontal
	progLayout.SortOrder = Enum.SortOrder.LayoutOrder
	progLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	progLayout.Padding = UDim.new(0, 2)
	progLayout.Parent = progChannel

	table.clear(progressSegments)
	for i = 1, SEGMENT_COUNT do
		local seg = Instance.new("Frame")
		seg.Name = "Seg_" .. tostring(i)
		seg.LayoutOrder = i
		seg.Size = UDim2.fromScale(0, 1)
		seg.BackgroundColor3 = LED_DARK
		seg.BorderSizePixel = 0
		seg.Parent = progChannel
		table.insert(progressSegments, seg)
	end

	-- RIGHT: Tactile Mechanical Push-Switches (READY toggle + LEAVE, >= 40px touch targets)
	local rBtn = Instance.new("TextButton")
	rBtn.Name = "ReadySwitch"
	rBtn.Position = UDim2.fromOffset(292, 35)
	rBtn.Size = UDim2.fromOffset(130, 40)
	rBtn.BackgroundColor3 = KEY_BG
	rBtn.AutoButtonColor = false
	rBtn.Text = ""
	rBtn.BorderSizePixel = 0
	rBtn.Parent = plate
	local rStroke = makeStroke(rBtn, HOUSING_STROKE, 1)
	readyBtn = rBtn
	readyBtnStroke = rStroke

	local rTopLip = Instance.new("Frame")
	rTopLip.Size = UDim2.new(1, 0, 0, 1)
	rTopLip.BackgroundColor3 = TOP_BEVEL
	rTopLip.BackgroundTransparency = 0.55
	rTopLip.BorderSizePixel = 0
	rTopLip.Parent = rBtn

	local rBotEdge = Instance.new("Frame")
	rBotEdge.AnchorPoint = Vector2.new(0, 1)
	rBotEdge.Position = UDim2.fromScale(0, 1)
	rBotEdge.Size = UDim2.new(1, 0, 0, 2)
	rBotEdge.BackgroundColor3 = Color3.fromRGB(9, 13, 16)
	rBotEdge.BorderSizePixel = 0
	rBotEdge.Parent = rBtn

	local rLed = Instance.new("Frame")
	rLed.Position = UDim2.fromOffset(4, 4)
	rLed.Size = UDim2.new(0, 4, 1, -9)
	rLed.BackgroundColor3 = Color3.fromRGB(56, 72, 80)
	rLed.BorderSizePixel = 0
	rLed.Parent = rBtn
	readyLed = rLed

	local rTxt = Instance.new("TextLabel")
	rTxt.BackgroundTransparency = 1
	rTxt.Position = UDim2.fromOffset(14, 0)
	rTxt.Size = UDim2.new(1, -18, 1, -1)
	rTxt.Font = SANS_BOLD
	rTxt.TextSize = 11
	rTxt.TextColor3 = TEXT_PRIMARY
	rTxt.TextXAlignment = Enum.TextXAlignment.Left
	rTxt.Text = "READY"
	rTxt.Parent = rBtn
	readyText = rTxt

	SoundManager.bindButton(rBtn)
	rBtn.MouseEnter:Connect(function()
		if not localReadyState then
			rBtn.BackgroundColor3 = KEY_HOVER
		end
	end)
	rBtn.MouseLeave:Connect(function()
		rBtn.BackgroundColor3 = if localReadyState then KEY_READY_ON else KEY_BG
	end)
	rBtn.Activated:Connect(function()
		if remotes then
			remotes.LobbyAction:FireServer("ToggleReady")
		end
	end)

	local lBtn = Instance.new("TextButton")
	lBtn.Name = "LeaveSwitch"
	lBtn.Position = UDim2.fromOffset(292, 79)
	lBtn.Size = UDim2.fromOffset(130, 40)
	lBtn.BackgroundColor3 = KEY_LEAVE_BG
	lBtn.AutoButtonColor = false
	lBtn.Text = ""
	lBtn.BorderSizePixel = 0
	lBtn.Parent = plate
	makeStroke(lBtn, ETCH_RULE, 1)

	local lTopLip = Instance.new("Frame")
	lTopLip.Size = UDim2.new(1, 0, 0, 1)
	lTopLip.BackgroundColor3 = Color3.fromRGB(64, 76, 84)
	lTopLip.BackgroundTransparency = 0.65
	lTopLip.BorderSizePixel = 0
	lTopLip.Parent = lBtn

	local lBotEdge = Instance.new("Frame")
	lBotEdge.AnchorPoint = Vector2.new(0, 1)
	lBotEdge.Position = UDim2.fromScale(0, 1)
	lBotEdge.Size = UDim2.new(1, 0, 0, 2)
	lBotEdge.BackgroundColor3 = Color3.fromRGB(8, 11, 13)
	lBotEdge.BorderSizePixel = 0
	lBotEdge.Parent = lBtn

	local lAccent = Instance.new("Frame")
	lAccent.Position = UDim2.fromOffset(4, 4)
	lAccent.Size = UDim2.new(0, 3, 1, -9)
	lAccent.BackgroundColor3 = OXIDE_ACCENT
	lAccent.BorderSizePixel = 0
	lAccent.Parent = lBtn

	local lTxt = Instance.new("TextLabel")
	lTxt.BackgroundTransparency = 1
	lTxt.Position = UDim2.fromOffset(14, 0)
	lTxt.Size = UDim2.new(1, -18, 1, -1)
	lTxt.Font = SANS_MED
	lTxt.TextSize = 11
	lTxt.TextColor3 = TEXT_MUTED
	lTxt.TextXAlignment = Enum.TextXAlignment.Left
	lTxt.Text = "LEAVE BAY"
	lTxt.Parent = lBtn

	SoundManager.bindButton(lBtn)
	lBtn.MouseEnter:Connect(function()
		lBtn.BackgroundColor3 = KEY_LEAVE_HOVER
		lTxt.TextColor3 = TEXT_PRIMARY
	end)
	lBtn.MouseLeave:Connect(function()
		lBtn.BackgroundColor3 = KEY_LEAVE_BG
		lTxt.TextColor3 = TEXT_MUTED
	end)
	lBtn.Activated:Connect(function()
		if remotes then
			remotes.LobbyAction:FireServer("LeaveBox")
		end
	end)
end

local function buildBootUi(playerGui: Instance)
	-- Dedicated 0px-corner Retro CRT Boot / Loading Screen (DisplayOrder = 70, IgnoreGuiInset = true)
	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftCrtBoot"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 70
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	bootGui = gui

	local root = Instance.new("CanvasGroup")
	root.Name = "CrtBootRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = CRT_BG
	root.BorderSizePixel = 0
	root.Active = true
	root.Visible = false
	root.Parent = gui
	bootRoot = root

	-- Full-screen click/tap-to-skip catcher
	local tapCatcher = Instance.new("TextButton")
	tapCatcher.Name = "BootTapCatcher"
	tapCatcher.Size = UDim2.fromScale(1, 1)
	tapCatcher.BackgroundTransparency = 1
	tapCatcher.AutoButtonColor = false
	tapCatcher.Text = ""
	tapCatcher.ZIndex = 1
	tapCatcher.Parent = root
	tapCatcher.Activated:Connect(skipBoot)

	-- Subtle horizontal scanline overlay (lightweight fixed pool)
	local scanLayer = Instance.new("Frame")
	scanLayer.Name = "Scanlines"
	scanLayer.Size = UDim2.fromScale(1, 1)
	scanLayer.BackgroundTransparency = 1
	scanLayer.ClipsDescendants = true
	scanLayer.ZIndex = 2
	scanLayer.Parent = root
	bootScanlineLayer = scanLayer

	local scanCount = 42
	for i = 0, scanCount - 1 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.fromScale(0, i / scanCount)
		line.BackgroundColor3 = Color3.fromRGB(162, 231, 213)
		line.BackgroundTransparency = 0.945
		line.BorderSizePixel = 0
		line.ZIndex = 2
		line.Parent = scanLayer
	end

	-- Slow vertical phosphor sweep bar (hidden when ReducedMotionEnabled)
	local sweep = Instance.new("Frame")
	sweep.Name = "PhosphorSweep"
	sweep.Size = UDim2.fromScale(1, 0.08)
	sweep.Position = UDim2.fromScale(0, -0.08)
	sweep.BackgroundColor3 = CRT_TEAL
	sweep.BackgroundTransparency = 0.955
	sweep.BorderSizePixel = 0
	sweep.ZIndex = 2
	sweep.Parent = root
	bootSweepBar = sweep

	-- Center terminal frame (sharp 0px corners, 1px teal/paper rule)
	local panel = Instance.new("Frame")
	panel.Name = "BootPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.new(1, -24, 0, 238)
	panel.BackgroundColor3 = CRT_PANEL_BG
	panel.BorderSizePixel = 0
	panel.ZIndex = 4
	panel.Parent = root
	makeStroke(panel, CRT_RULE_DIM, 1)

	local panelBounds = Instance.new("UISizeConstraint")
	panelBounds.MaxSize = Vector2.new(560, 260)
	panelBounds.MinSize = Vector2.new(280, 224)
	panelBounds.Parent = panel

	-- Top 1px phosphor teal rule
	local topRule = Instance.new("Frame")
	topRule.Size = UDim2.new(1, 0, 0, 1)
	topRule.BackgroundColor3 = CRT_TEAL
	topRule.BackgroundTransparency = 0.25
	topRule.BorderSizePixel = 0
	topRule.ZIndex = 5
	topRule.Parent = panel

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 18)
	pad.PaddingTop = UDim.new(0, 16)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.Parent = panel

	local hdr = Instance.new("TextLabel")
	hdr.Name = "BootHeader"
	hdr.BackgroundTransparency = 1
	hdr.Size = UDim2.new(1, 0, 0, 16)
	hdr.Font = MONO
	hdr.TextSize = 11
	hdr.TextColor3 = TEXT_MUTED
	hdr.TextXAlignment = Enum.TextXAlignment.Left
	hdr.Text = "CONTINUITY PARTITION  ·  TERMINAL INIT"
	hdr.ZIndex = 5
	hdr.Parent = panel

	local hdrRule = Instance.new("Frame")
	hdrRule.Position = UDim2.fromOffset(0, 22)
	hdrRule.Size = UDim2.new(1, 0, 0, 1)
	hdrRule.BackgroundColor3 = CRT_RULE_DIM
	hdrRule.BorderSizePixel = 0
	hdrRule.ZIndex = 5
	hdrRule.Parent = panel

	-- Sequential BIOS lines
	table.clear(bootLines)
	for i, text in ipairs(BOOT_LINES) do
		local line = Instance.new("TextLabel")
		line.Name = "BiosLine_" .. tostring(i)
		line.BackgroundTransparency = 1
		line.Position = UDim2.fromOffset(0, 34 + (i - 1) * 24)
		line.Size = UDim2.new(1, 0, 0, 20)
		line.Font = MONO
		line.TextSize = 13
		line.TextColor3 = if i == 1 or i == 4 then CRT_TEAL else CRT_PAPER
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextTruncate = Enum.TextTruncate.AtEnd
		line.Text = text
		line.Visible = false
		line.ZIndex = 5
		line.Parent = panel
		table.insert(bootLines, line)
	end

	-- Bottom rule above segmented bar
	local midRule = Instance.new("Frame")
	midRule.AnchorPoint = Vector2.new(0, 1)
	midRule.Position = UDim2.new(0, 0, 1, -68)
	midRule.Size = UDim2.new(1, 0, 0, 1)
	midRule.BackgroundColor3 = CRT_PAPER
	midRule.BackgroundTransparency = 0.78
	midRule.BorderSizePixel = 0
	midRule.ZIndex = 5
	midRule.Parent = panel

	-- 0px stepped segmented progress bar
	local barChannel = Instance.new("Frame")
	barChannel.Name = "BootProgress"
	barChannel.AnchorPoint = Vector2.new(0, 1)
	barChannel.Position = UDim2.new(0, 0, 1, -46)
	barChannel.Size = UDim2.new(1, 0, 0, 14)
	barChannel.BackgroundColor3 = CRT_BG
	barChannel.BorderSizePixel = 0
	barChannel.ZIndex = 5
	barChannel.Parent = panel
	makeStroke(barChannel, CRT_RULE_DIM, 1)

	local barPad = Instance.new("UIPadding")
	barPad.PaddingLeft, barPad.PaddingRight = UDim.new(0, 3), UDim.new(0, 3)
	barPad.PaddingTop, barPad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3)
	barPad.Parent = barChannel

	local barLayout = Instance.new("UIListLayout")
	barLayout.FillDirection = Enum.FillDirection.Horizontal
	barLayout.SortOrder = Enum.SortOrder.LayoutOrder
	barLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	barLayout.Padding = UDim.new(0, 3)
	barLayout.Parent = barChannel

	table.clear(bootSegments)
	for i = 1, BOOT_SEGMENT_COUNT do
		local seg = Instance.new("Frame")
		seg.Name = "BootSeg_" .. tostring(i)
		seg.LayoutOrder = i
		seg.Size = UDim2.fromScale(0, 1)
		seg.BackgroundColor3 = CRT_SEG_DARK
		seg.BorderSizePixel = 0
		seg.ZIndex = 6
		seg.Parent = barChannel
		table.insert(bootSegments, seg)
	end

	-- Footer status + >=44px skip button
	local statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "BootStatus"
	statusLbl.BackgroundTransparency = 1
	statusLbl.AnchorPoint = Vector2.new(0, 1)
	statusLbl.Position = UDim2.new(0, 0, 1, -18)
	statusLbl.Size = UDim2.new(1, -154, 0, 16)
	statusLbl.Font = MONO
	statusLbl.TextSize = 11
	statusLbl.TextColor3 = TEXT_MUTED
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
	statusLbl.Text = "INITIALIZING PARTITION..."
	statusLbl.ZIndex = 5
	statusLbl.Parent = panel
	bootStatusLabel = statusLbl

	local pctLbl = Instance.new("TextLabel")
	pctLbl.Name = "BootPercent"
	pctLbl.BackgroundTransparency = 1
	pctLbl.AnchorPoint = Vector2.new(0, 1)
	pctLbl.Position = UDim2.new(0, 0, 1, -2)
	pctLbl.Size = UDim2.fromOffset(80, 14)
	pctLbl.Font = MONO
	pctLbl.TextSize = 11
	pctLbl.TextColor3 = CRT_PAPER
	pctLbl.TextXAlignment = Enum.TextXAlignment.Left
	pctLbl.Text = "000%"
	pctLbl.ZIndex = 5
	pctLbl.Parent = panel
	bootPercentLabel = pctLbl

	local sBtn = Instance.new("TextButton")
	sBtn.Name = "BootSkip"
	sBtn.AnchorPoint = Vector2.new(1, 1)
	sBtn.Position = UDim2.new(1, 0, 1, 2)
	sBtn.Size = UDim2.fromOffset(142, 44)
	sBtn.BackgroundColor3 = CRT_BG
	sBtn.AutoButtonColor = false
	sBtn.Font = MONO
	sBtn.TextSize = 12
	sBtn.TextColor3 = CRT_PAPER
	sBtn.BorderSizePixel = 0
	sBtn.ZIndex = 6
	sBtn.Parent = panel
	makeStroke(sBtn, CRT_RULE_DIM, 1)
	SoundManager.bindButton(sBtn)
	sBtn.MouseEnter:Connect(function()
		sBtn.BackgroundColor3 = KEY_BG
	end)
	sBtn.MouseLeave:Connect(function()
		sBtn.BackgroundColor3 = CRT_BG
	end)
	sBtn.Activated:Connect(skipBoot)
	bootSkipButton = sBtn

	local function fitBootText()
		local w = gui.AbsoluteSize.X
		local lineSize = if w >= 460 then 13 elseif w >= 360 then 11 else 10
		for _, line in ipairs(bootLines) do
			line.TextSize = lineSize
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBootText)
	fitBootText()

	gui.Parent = playerGui
end

local function buildUi()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftStoryLobby"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	lobbyGuiRef = gui

	buildDispatchConsole(gui)

	-- Lobby Utility Bar: REQUISITION [B] button + Active Protocol Variants readout (0px corners, >= 40px height)
	local uBar = Instance.new("Frame")
	uBar.Name = "LobbyUtilityBar"
	uBar.AnchorPoint = Vector2.new(0, 1)
	uBar.Position = UDim2.new(0, 18, 1, -18)
	uBar.Size = UDim2.fromOffset(0, 42)
	uBar.AutomaticSize = Enum.AutomaticSize.X
	uBar.BackgroundTransparency = 1
	uBar.BorderSizePixel = 0
	uBar.Visible = false
	uBar.ZIndex = 13
	uBar.Parent = gui
	lobbyUtilityBar = uBar

	local uLayout = Instance.new("UIListLayout")
	uLayout.FillDirection = Enum.FillDirection.Horizontal
	uLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	uLayout.SortOrder = Enum.SortOrder.LayoutOrder
	uLayout.Padding = UDim.new(0, 10)
	uLayout.Parent = uBar

	local reqBtn = Instance.new("TextButton")
	reqBtn.Name = "RequisitionButton"
	reqBtn.LayoutOrder = 1
	reqBtn.Size = UDim2.fromOffset(146, 42)
	reqBtn.BackgroundColor3 = HOUSING_BG
	reqBtn.BackgroundTransparency = 0.08
	reqBtn.BorderSizePixel = 0
	reqBtn.AutoButtonColor = false
	reqBtn.Font = MONO
	reqBtn.TextSize = 12
	reqBtn.TextColor3 = TEXT_PRIMARY
	reqBtn.Text = "REQUISITION [B]"
	reqBtn.Parent = uBar
	local reqStroke = makeStroke(reqBtn, HOUSING_STROKE, 1)
	SoundManager.bindButton(reqBtn)
	reqBtn.MouseEnter:Connect(function()
		reqBtn.BackgroundColor3 = KEY_HOVER
		reqStroke.Color = CRT_TEAL
	end)
	reqBtn.MouseLeave:Connect(function()
		reqBtn.BackgroundColor3 = HOUSING_BG
		reqStroke.Color = HOUSING_STROKE
	end)
	reqBtn.Activated:Connect(callCosmeticsToggle)

	local varLbl = Instance.new("TextLabel")
	varLbl.Name = "ProtocolVariantsReadout"
	varLbl.LayoutOrder = 2
	varLbl.Size = UDim2.fromOffset(0, 24)
	varLbl.AutomaticSize = Enum.AutomaticSize.X
	varLbl.BackgroundTransparency = 1
	varLbl.Font = MONO
	varLbl.TextSize = 11
	varLbl.TextColor3 = TEXT_URGENT
	varLbl.TextStrokeTransparency = 0.35
	varLbl.TextXAlignment = Enum.TextXAlignment.Left
	varLbl.Text = ""
	varLbl.Visible = false
	varLbl.Parent = uBar
	variantsBadgeLabel = varLbl

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLobbyUtilityResponsiveAnchor)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(applyLobbyUtilityResponsiveAnchor)
	task.defer(applyLobbyUtilityResponsiveAnchor)
	refreshVariantsReadout()
	refreshLobbyUtilityVisibility()

	-- Dialogue & Subtitle Box (lower-center, sharp institutional framing)
	local dBox = Instance.new("Frame")
	dBox.Name = "DialogueBox"
	dBox.AnchorPoint = Vector2.new(0.5, 1)
	dBox.Position = UDim2.new(0.5, 0, 1, -24)
	dBox.Size = UDim2.new(1, -36, 0, 74)
	dBox.AutomaticSize = Enum.AutomaticSize.Y
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(640, 1000)
	bounds.Parent = dBox
	dBox.BackgroundColor3 = HOUSING_BG
	dBox.BackgroundTransparency = 1
	dBox.BorderSizePixel = 0
	dBox.Visible = false
	dBox.ZIndex = 12
	dBox.Parent = gui

	dialogueBox = dBox

	local dPad = Instance.new("UIPadding")
	dPad.PaddingLeft, dPad.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
	dPad.PaddingTop, dPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	dPad.Parent = dBox

	local dSpk = Instance.new("TextLabel")
	dSpk.BackgroundTransparency = 1
	dSpk.Size = UDim2.new(1, 0, 0, 18)
	dSpk.Font = SANS_BOLD
	dSpk.TextSize = 13
	dSpk.TextColor3 = TEXT_PRIMARY
	dSpk.TextXAlignment = Enum.TextXAlignment.Left
	dSpk.TextStrokeTransparency = 0.24
	dSpk.TextXAlignment = Enum.TextXAlignment.Center
	dSpk.Parent = dBox
	dialogueSpeaker = dSpk

	local dTxt = Instance.new("TextLabel")
	dTxt.BackgroundTransparency = 1
	dTxt.Position = UDim2.fromOffset(0, 22)
	dTxt.Size = UDim2.new(1, 0, 0, 34)
	dTxt.AutomaticSize = Enum.AutomaticSize.Y
	dTxt.Font = SANS_REG
	dTxt.TextSize = 17
	dTxt.TextColor3 = TEXT_PRIMARY
	dTxt.TextWrapped = true
	dTxt.TextXAlignment = Enum.TextXAlignment.Left
	dTxt.TextYAlignment = Enum.TextYAlignment.Top
	dTxt.TextStrokeTransparency = 0.18
	dTxt.TextXAlignment = Enum.TextXAlignment.Center
	dTxt.Parent = dBox
	dialogueText = dTxt

	-- Skippable Cinematic Overlay
	local cOver = Instance.new("Frame")
	cOver.Name = "CinematicOverlay"
	cOver.Size = UDim2.fromScale(1, 1)
	cOver.BackgroundTransparency = 1
	cOver.Visible = false
	cOver.ZIndex = 30
	cOver.Parent = gui
	cinematicOverlay = cOver
	local wash = Instance.new("Frame")
	wash.Size = UDim2.new(1, 160, 1, 200)
	wash.Position = UDim2.fromOffset(-80, -120)
	wash.BorderSizePixel = 0
	wash.BackgroundColor3 = Color3.new()
	wash.Parent = cOver
	fade = wash
	local base = Instance.new("Frame")
	base.BackgroundTransparency = 1
	base.Size = UDim2.new(1, 0, 0, 136)
	base.Position = UDim2.new(0, 0, 1, -136)
	base.ZIndex = 3
	base.Parent = cOver
	local scrim = Instance.new("Frame")
	scrim.BackgroundColor3 = Color3.fromRGB(4, 10, 13)
	scrim.Size = UDim2.new(1, 160, 0, 284)
	scrim.Position = UDim2.fromOffset(-80, -86)
	scrim.BorderSizePixel = 0
	scrim.Parent = base
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.48, 0.22),
		NumberSequenceKeypoint.new(1, 0.03),
	})
	g.Parent = scrim
	local function caption(y: number, h: number, size: number): TextLabel
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0)
		t.Position = UDim2.new(0.5, 0, 0, y)
		t.Size = UDim2.new(1, -32, 0, h)
		t.TextSize = size
		t.Font = SANS_MED
		t.TextColor3 = TEXT_PRIMARY
		t.TextWrapped = true
		t.TextStrokeTransparency = 0.6
		t.ZIndex = 2
		t.Parent = base
		return t
	end
	local title = caption(0, 31, 13)
	title.TextColor3 = Color3.fromRGB(162, 231, 213)
	title.Font = SANS_BOLD
	cinematicTitle = title
	cinematicSub = caption(29, 55, 18)
	local rail = Instance.new("Frame")
	rail.BackgroundColor3 = TEXT_MUTED
	rail.BackgroundTransparency = 0.6
	rail.BorderSizePixel = 0
	rail.Size = UDim2.new(1, -190, 0, 2)
	rail.Position = UDim2.fromOffset(20, 109)
	rail.ZIndex = 2
	rail.Parent = base
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = title.TextColor3
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = rail
	progress = fill
	local btn = Instance.new("TextButton")
	btn.Name = "Skip"
	btn.Position = UDim2.new(1, -158, 0, 84)
	btn.Size = UDim2.fromOffset(146, 46)
	btn.BackgroundColor3 = CRT_BG
	btn.BackgroundTransparency = 0.25
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Font = SANS_MED
	btn.TextSize = 14
	btn.TextColor3 = TEXT_PRIMARY
	btn.ZIndex = 4
	btn.Parent = base
	makeStroke(btn, HOUSING_STROKE, 1)

	-- Allow tapping/clicking anywhere along the bottom caption bar to skip
	local barSkip = Instance.new("TextButton")
	barSkip.Name = "BottomSkipHit"
	barSkip.Size = UDim2.fromScale(1, 1)
	barSkip.BackgroundTransparency = 1
	barSkip.AutoButtonColor = false
	barSkip.Text = ""
	barSkip.ZIndex = 2
	barSkip.Parent = base
	barSkip.Activated:Connect(skip)
	bottomSkipHit = barSkip

	local function inputHint()
		local hint = formatSkipHint()
		btn.Text = hint
		if bootSkipButton then
			bootSkipButton.Text = hint
		end
	end
	SoundManager.bindButton(btn)
	btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = KEY_BG
	end)
	btn.MouseLeave:Connect(function()
		btn.BackgroundColor3 = CRT_BG
	end)
	btn.Activated:Connect(skip)
	skipButton = btn

	gui.Parent = playerGui
	buildBootUi(playerGui)
	inputHint()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(inputHint)
end

function StoryLobbyController.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	buildUi()

	local pending = true
	player.CharacterRemoving:Connect(function()
		finishBootScreen(false, false)
		endCinematic()
	end)
	remoteMap.ModeChanged.OnClientEvent:Connect(function(mode: string)
		currentGameMode = mode
		refreshLobbyUtilityVisibility()
		if mode ~= "Lobby" then
			pending = false
			finishBootScreen(false, false)
			if activeCinematicId == "intake" then
				endCinematic()
			end
		end
	end)
	workspace:GetAttributeChangedSignal("ActiveProtocolModifiers"):Connect(refreshVariantsReadout)
	player:GetAttributeChangedSignal("WatchingFilm"):Connect(refreshLobbyUtilityVisibility)
	remoteMap.ShiftSnapshot.OnClientEvent:Connect(function(snap: Types.ShiftSnapshot)
		currentGameMode = snap.mode
		refreshLobbyUtilityVisibility()
		if not pending then
			return
		end
		if snap.mode ~= "Lobby" or plateVisible or isInQueue or cinematicRunId > 0 or bootActive then
			pending = false
			return
		end
		local char = player.Character
		if not char or not char:FindFirstChild("HumanoidRootPart") or not workspace.CurrentCamera then
			return
		end
		pending = false
		playBootScreen(function()
			if currentGameMode ~= "Lobby" or plateVisible or isInQueue or cinematicRunId > 0 then
				return
			end
			local activeChar = player.Character
			if activeChar and activeChar:FindFirstChild("HumanoidRootPart") and workspace.CurrentCamera then
				playCinematic(opening)
			end
		end)
	end)

	remoteMap.LobbySnapshot.OnClientEvent:Connect(function(snap: Types.LobbySnapshot)
		applyLobbySnapshot(snap)
	end)

	remoteMap.DialogueCue.OnClientEvent:Connect(function(payload: Types.DialogueCuePayload)
		showDialogue(payload)
	end)

	remoteMap.CinematicCue.OnClientEvent:Connect(function(payload: Types.CinematicCuePayload)
		playCinematic(payload)
	end)
end

return StoryLobbyController
