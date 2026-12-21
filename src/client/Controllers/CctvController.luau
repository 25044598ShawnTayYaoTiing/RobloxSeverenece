--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerController = require("./PlayerController")
local HudController = require("./HudController")
local AudioController = require("./AudioController")

local CctvController = {}

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local INK = rgb(Constants.PALETTE.Ink)
local TEAL = rgb(Constants.PALETTE.Teal)
local SCREEN = rgb(Constants.PALETTE.Screen)
local PAPER = rgb(Constants.PALETTE.Paper)
local METAL = rgb(Constants.PALETTE.Metal)
local AMBER = rgb(Constants.PALETTE.Amber)
local MINT = rgb(Constants.PALETTE.Mint)
local ALERT = rgb(Constants.PALETTE.Alert)
local WEAK_AMBER = Color3.fromRGB(201, 155, 88)

local MONO = Enum.Font.Code
local RENDER_STEP_NAME = "AftershiftCctv"
local GRADE_NAME = "AftershiftCctvGrade"

local PAN_SPEED = 1.35
local PAN_SEND_INTERVAL = 0.12
local STATIC_FLASH_DURATION = 0.22
local NARROW_BREAKPOINT = 800

local NUMBER_KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
}

type RosterRow = {
	frame: Frame,
	nameLabel: TextLabel,
	zoneLabel: TextLabel,
	statusLabel: TextLabel,
}

type CameraButtonEntry = {
	cameraId: string,
	button: TextButton,
	dot: Frame,
}

local localPlayer = Players.LocalPlayer
local remotes: Remotes.RemoteMap? = nil

local active = false
local enhanced = false
local renderBound = false
local selectedCameraId = ""
local consoleId = "CCTV"
local localPanRatio = 0
local lastSentPanRatio = 0
local lastPanSentAt = 0

local panKeyLeft = false
local panKeyRight = false
local panBtnLeft = false
local panBtnRight = false

local stateReceivedAt = 0
local pingCooldownBase = 0
local camerasList: { Types.CctvCameraSnapshot } = {}
local camerasById: { [string]: Types.CctvCameraSnapshot } = {}
local cameraPartsById: { [string]: BasePart } = {}

local staticFlashAlpha = 0
local blinkTime = 0
local weakNoiseTime = 0
local lastClockText = ""

local gradeEffect: ColorCorrectionEffect? = nil

-- UI refs
local cctvGui: ScreenGui? = nil
local scanlineHolder: Frame? = nil
local staticFlashFrame: Frame? = nil
local staticBandA: Frame? = nil
local staticBandB: Frame? = nil

local recDot: Frame? = nil
local recTimeLabel: TextLabel? = nil
local cameraTitleLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local enhancedTagLabel: TextLabel? = nil
local panMeterTick: Frame? = nil

local enhanceBtn: TextButton? = nil
local rosterPanel: Frame? = nil
local rosterRows: { RosterRow } = {}

local bottomBar: Frame? = nil
local bottomLayout: UIListLayout? = nil
local cameraStrip: Frame? = nil
local cameraButtons: { CameraButtonEntry } = {}
local lastCameraButtonSignature = ""

local loopBtn: TextButton? = nil
local pingBtn: TextButton? = nil

local function extractPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function registerCameraInstance(inst: Instance)
	local camId = inst:GetAttribute("CameraId")
	if typeof(camId) ~= "string" or camId == "" then
		return
	end
	local part = extractPart(inst)
	if part then
		cameraPartsById[camId] = part
	end
end

local function unregisterCameraInstance(inst: Instance)
	local camId = inst:GetAttribute("CameraId")
	if typeof(camId) ~= "string" or camId == "" then
		return
	end
	local part = extractPart(inst)
	if cameraPartsById[camId] == part then
		cameraPartsById[camId] = nil
	end
end

local function refreshCameraTagCache()
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.Camera)) do
		registerCameraInstance(inst)
	end
end

local function shortCameraLabel(camId: string, fallbackIndex: number): string
	local digits = string.match(camId, "(%d+)$")
	if digits then
		return digits
	end
	return string.format("%02d", fallbackIndex)
end

local function getRemaining(baseSeconds: number): number
	local elapsed = math.max(0, os.clock() - stateReceivedAt)
	return math.max(0, math.ceil(baseSeconds - elapsed))
end

local function applyGrade()
	if not active then
		return
	end
	local existing = Lighting:FindFirstChild(GRADE_NAME)
	local effect: ColorCorrectionEffect
	if existing and existing:IsA("ColorCorrectionEffect") then
		effect = existing
	else
		effect = Instance.new("ColorCorrectionEffect")
		effect.Name = GRADE_NAME
		effect.Parent = Lighting
	end
	gradeEffect = effect

	if enhanced then
		effect.Saturation = -0.85
		effect.Contrast = 0.45
		effect.Brightness = 0.28
		effect.TintColor = Color3.fromRGB(165, 255, 224)
	else
		effect.Saturation = -0.65
		effect.Contrast = 0.22
		effect.Brightness = -0.02
		effect.TintColor = Color3.fromRGB(205, 232, 226)
	end

	if enhanceBtn then
		enhanceBtn.BackgroundColor3 = if enhanced then SCREEN else INK
		enhanceBtn.TextColor3 = if enhanced then MINT else PAPER
	end
	if enhancedTagLabel then
		enhancedTagLabel.Visible = enhanced
	end
end

local function removeGrade()
	if gradeEffect and gradeEffect.Parent then
		gradeEffect:Destroy()
	end
	gradeEffect = nil
	local leftover = Lighting:FindFirstChild(GRADE_NAME)
	if leftover and leftover:IsA("ColorCorrectionEffect") then
		leftover:Destroy()
	end
end

local function sendAction(payload: Types.CctvActionPayload)
	if remotes then
		remotes.CctvAction:FireServer(payload)
	end
end

local function triggerStaticFlash(amount: number?)
	staticFlashAlpha = math.max(staticFlashAlpha, amount or 1)
end

local function applyResponsiveLayout()
	if not cctvGui or not bottomBar or not bottomLayout or not rosterPanel then
		return
	end
	local width = cctvGui.AbsoluteSize.X
	local narrow = width > 0 and width < NARROW_BREAKPOINT

	rosterPanel.Visible = false

	if narrow then
		bottomLayout.FillDirection = Enum.FillDirection.Vertical
		bottomLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		bottomLayout.Padding = UDim.new(0, 6)
		bottomBar.Size = UDim2.new(1, -16, 0, 0)
	else
		bottomLayout.FillDirection = Enum.FillDirection.Horizontal
		bottomLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		bottomLayout.Padding = UDim.new(0, 10)
		bottomBar.Size = UDim2.new(0, 0, 0, 0)
	end
end

local function updateCameraButtonStates()
	for _, entry in ipairs(cameraButtons) do
		local cam = camerasById[entry.cameraId]
		local isSelected = entry.cameraId == selectedCameraId
		entry.button.BackgroundColor3 = PAPER
		entry.button.BackgroundTransparency = if isSelected then 0 else 1
		entry.button.TextColor3 = if isSelected then INK else PAPER
		entry.button.TextStrokeTransparency = if isSelected then 1 else 0.5
		entry.dot.Visible = cam ~= nil and (cam.status == "Looped" or cam.status == "Motion" or cam.weakSignal == true)
		if cam then
			if cam.status == "Looped" then
				entry.dot.BackgroundColor3 = AMBER
			elseif cam.status == "Motion" then
				entry.dot.BackgroundColor3 = ALERT
			elseif cam.status == "Viewed" or isSelected then
				entry.dot.BackgroundColor3 = MINT
			elseif cam.weakSignal then
				entry.dot.BackgroundColor3 = WEAK_AMBER
			else
				entry.dot.BackgroundColor3 = TEAL
			end
		else
			entry.dot.BackgroundColor3 = METAL
		end
	end
end

local function selectCamera(cameraId: string)
	if not active or cameraId == "" or not camerasById[cameraId] then
		return
	end
	if cameraId == selectedCameraId then
		return
	end
	selectedCameraId = cameraId
	local cam = camerasById[cameraId]
	localPanRatio = if cam then math.clamp(cam.panRatio, -1, 1) else 0
	lastSentPanRatio = localPanRatio
	triggerStaticFlash(1)
	AudioController.playCue("Click", 0.22, 1.15)
	updateCameraButtonStates()
	sendAction({ action = "Select", cameraId = cameraId })
end

local function stepCamera(delta: number)
	if not active or #camerasList == 0 then
		return
	end
	local currentIdx = 1
	for i, cam in ipairs(camerasList) do
		if cam.cameraId == selectedCameraId then
			currentIdx = i
			break
		end
	end
	local nextIdx = ((currentIdx - 1 + delta) % #camerasList) + 1
	selectCamera(camerasList[nextIdx].cameraId)
end

local function rebuildCameraButtonsIfNeeded()
	if not cameraStrip then
		return
	end
	local ids = {}
	for _, cam in ipairs(camerasList) do
		table.insert(ids, cam.cameraId)
	end
	local sig = table.concat(ids, "|")
	if sig == lastCameraButtonSignature then
		updateCameraButtonStates()
		return
	end
	lastCameraButtonSignature = sig

	for _, child in ipairs(cameraStrip:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	table.clear(cameraButtons)

	for i, cam in ipairs(camerasList) do
		local camId = cam.cameraId
		local btn = Instance.new("TextButton")
		btn.Name = "CamBtn_" .. camId
		btn.LayoutOrder = i
		btn.Size = UDim2.fromOffset(40, 42)
		btn.BackgroundColor3 = INK
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Font = MONO
		btn.TextSize = 16
		btn.TextColor3 = PAPER
		btn.Text = shortCameraLabel(camId, i)
		btn.Parent = cameraStrip

		local dot = Instance.new("Frame")
		dot.Name = "StatusDot"
		dot.AnchorPoint = Vector2.new(1, 0)
		dot.Position = UDim2.new(1, -3, 0, 3)
		dot.Size = UDim2.fromOffset(6, 6)
		dot.BackgroundColor3 = TEAL
		dot.BorderSizePixel = 0
		dot.Parent = btn

		btn.Activated:Connect(function()
			selectCamera(camId)
		end)

		table.insert(cameraButtons, {
			cameraId = camId,
			button = btn,
			dot = dot,
		})
	end

	updateCameraButtonStates()
end

local function statusColorForRoster(status: string): Color3
	local upper = string.upper(status)
	if upper == "ACTIVE" or upper == "EXTRACTED" then
		return MINT
	elseif upper == "CARRYING" then
		return AMBER
	elseif upper == "DOWN" then
		return ALERT
	end
	return METAL
end

local function updateRoster(roster: { Types.CctvRosterEntry }?)
	local entries = roster or {}
	for i, row in ipairs(rosterRows) do
		local entry = entries[i]
		if entry then
			row.frame.Visible = true
			row.nameLabel.Text = entry.name
			row.zoneLabel.Text = entry.zone
			row.statusLabel.Text = string.upper(entry.status)
			row.statusLabel.TextColor3 = statusColorForRoster(entry.status)
		else
			row.frame.Visible = false
		end
	end
end

local function updateTelemetryAndControls()
	local cam = camerasById[selectedCameraId]

	if cameraTitleLabel then
		if cam then
			cameraTitleLabel.Text = string.format("%s   %s", cam.cameraId, cam.department)
		else
			cameraTitleLabel.Text =
				string.format("%s   SIGNAL PENDING", if selectedCameraId ~= "" then selectedCameraId else "CAM-00")
		end
	end

	if statusLabel then
		if cam then
			local loopLeft = getRemaining(cam.loopRemaining)
			if cam.status == "Looped" and loopLeft > 0 then
				statusLabel.Text = if cam.weakSignal
					then string.format("LOOPED %ds   WEAK SIGNAL", loopLeft)
					else string.format("LOOPED %ds", loopLeft)
				statusLabel.TextColor3 = AMBER
			elseif cam.status == "Motion" then
				statusLabel.Text = if cam.weakSignal then "MOTION   WEAK SIGNAL" else "MOTION"
				statusLabel.TextColor3 = ALERT
			elseif cam.weakSignal then
				statusLabel.Text = "WEAK SIGNAL"
				statusLabel.TextColor3 = WEAK_AMBER
			else
				statusLabel.Text = "ONLINE"
				statusLabel.TextColor3 = MINT
			end
		else
			statusLabel.Text = "NO SIGNAL"
			statusLabel.TextColor3 = METAL
		end
	end

	if panMeterTick then
		-- Map +1 (left) -> 0.05, 0 (center) -> 0.5, -1 (right) -> 0.95
		local normalized = 0.5 - localPanRatio * 0.45
		panMeterTick.Position = UDim2.fromScale(normalized, 0.5)
	end

	if loopBtn then
		if cam then
			local loopLeft = getRemaining(cam.loopRemaining)
			local cdLeft = getRemaining(cam.cooldownRemaining)
			if loopLeft > 0 then
				loopBtn.Text = string.format("LOOPED %ds", loopLeft)
				loopBtn.TextColor3 = AMBER
				loopBtn.BackgroundColor3 = INK
			elseif cdLeft > 0 then
				loopBtn.Text = string.format("WAIT %ds", cdLeft)
				loopBtn.TextColor3 = METAL
				loopBtn.BackgroundColor3 = INK
			else
				loopBtn.Text = "LOOP 20s [SPACE]"
				loopBtn.TextColor3 = MINT
				loopBtn.BackgroundColor3 = SCREEN
			end
		else
			loopBtn.Text = "LOOP 20s [SPACE]"
			loopBtn.TextColor3 = METAL
			loopBtn.BackgroundColor3 = INK
		end
	end

	if pingBtn then
		local pingLeft = getRemaining(pingCooldownBase)
		if pingLeft > 0 then
			pingBtn.Text = string.format("WAIT %ds", pingLeft)
			pingBtn.TextColor3 = METAL
			pingBtn.BackgroundColor3 = INK
		else
			pingBtn.Text = "PING [F]"
			pingBtn.TextColor3 = AMBER
			pingBtn.BackgroundColor3 = INK
		end
	end
end

local prompts = game:GetService("ProximityPromptService")
local restorePrompts = false
local function closeLocal(notifyServer: boolean)
	local wasActive = active
	active = false
	panKeyLeft = false
	panKeyRight = false
	panBtnLeft = false
	panBtnRight = false
	staticFlashAlpha = 0

	if renderBound then
		renderBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
		end)
	end

	removeGrade()

	if cctvGui then
		cctvGui.Enabled = false
	end

	if wasActive then
		AudioController.playCue("Click", 0.2, 0.85)
		if restorePrompts then
			prompts.Enabled = true
		end
		restorePrompts = false
		localPlayer:SetAttribute("ViewingCctv", false)
		PlayerController.setCctvActive(false)
		HudController.setCctvOverlayActive(false)
	end

	if notifyServer and wasActive then
		sendAction({ action = "Exit" })
	end
end

local function triggerLoop()
	if not active then
		return
	end
	local cam = camerasById[selectedCameraId]
	if not cam then
		return
	end
	if getRemaining(cam.loopRemaining) > 0 or getRemaining(cam.cooldownRemaining) > 0 then
		return
	end
	AudioController.playCue("Alert", 0.2, 1.25)
	triggerStaticFlash(0.65)
	sendAction({ action = "Loop", cameraId = selectedCameraId })
end

local function triggerPing()
	if not active then
		return
	end
	if getRemaining(pingCooldownBase) > 0 then
		return
	end
	AudioController.playCue("Alert", 0.22, 1.45)
	sendAction({ action = "Ping", cameraId = selectedCameraId })
end

local function toggleEnhance()
	if not active then
		return
	end
	enhanced = not enhanced
	AudioController.playCue("Click", 0.2, if enhanced then 1.35 else 0.9)
	applyGrade()
end

local function renderStep(dt: number)
	if not active then
		return
	end

	-- Manual pan (Q / < PAN = left = +panRatio; E / PAN > = right = -panRatio)
	local panDir = 0
	if panKeyLeft or panBtnLeft then
		panDir += 1
	end
	if panKeyRight or panBtnRight then
		panDir -= 1
	end
	if panDir ~= 0 then
		localPanRatio = math.clamp(localPanRatio + panDir * dt * PAN_SPEED, -1, 1)
		local now = os.clock()
		if math.abs(localPanRatio - lastSentPanRatio) > 0.005 and (now - lastPanSentAt >= PAN_SEND_INTERVAL) then
			lastPanSentAt = now
			lastSentPanRatio = localPanRatio
			sendAction({ action = "Pan", panRatio = localPanRatio })
		end
	end

	-- Feed camera positioning
	local camera = workspace.CurrentCamera
	local camPart = cameraPartsById[selectedCameraId]
	if camera and camPart and camPart.Parent then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 78
		camera.CFrame = camPart.CFrame * CFrame.new(0, 0, -0.73) * CFrame.Angles(math.rad(-16), 0, 0)
	end

	-- Blinking REC indicator & live clock
	blinkTime += dt
	if recDot then
		recDot.BackgroundTransparency = if math.sin(blinkTime * 5.2) > -0.15 then 0 else 0.78
	end
	local nowText = os.date("%H:%M:%S") :: string
	if nowText ~= lastClockText then
		lastClockText = nowText
		if recTimeLabel then
			recTimeLabel.Text = string.format("%s   %s", nowText, consoleId)
		end
		updateTelemetryAndControls()
	elseif panDir ~= 0 and panMeterTick then
		local normalized = 0.5 - localPanRatio * 0.45
		panMeterTick.Position = UDim2.fromScale(normalized, 0.5)
	end

	-- Static flash decay & weak/looped signal shimmer
	local cam = camerasById[selectedCameraId]
	local isDegraded = cam ~= nil and (cam.weakSignal or cam.status == "Looped")

	if staticFlashAlpha > 0 then
		staticFlashAlpha = math.max(0, staticFlashAlpha - dt / STATIC_FLASH_DURATION)
	end

	weakNoiseTime += dt
	local baseNoiseAlpha = 0
	if isDegraded then
		local pulse = 0.5 + 0.5 * math.sin(weakNoiseTime * 11.5)
		baseNoiseAlpha = if cam and cam.status == "Looped" then 0.08 + pulse * 0.1 else 0.05 + pulse * 0.07
	end

	if staticFlashFrame then
		local totalAlpha = math.clamp(staticFlashAlpha * 0.58 + baseNoiseAlpha, 0, 0.75)
		staticFlashFrame.BackgroundTransparency = 1 - totalAlpha
	end

	if scanlineHolder then
		local jitterY = if isDegraded then math.round(math.sin(weakNoiseTime * 37) * 2) else 0
		scanlineHolder.Position = UDim2.fromOffset(0, jitterY)
	end

	if staticBandA and staticBandB then
		if isDegraded or staticFlashAlpha > 0.05 then
			staticBandA.Visible = true
			staticBandB.Visible = true
			local pA = (weakNoiseTime * 0.75) % 1
			local pB = (weakNoiseTime * 1.45 + 0.42) % 1
			staticBandA.Position = UDim2.fromScale(0, pA)
			staticBandB.Position = UDim2.fromScale(0, pB)
			local bandAlpha = if staticFlashAlpha > 0.05 then 0.62 else 0.84
			staticBandA.BackgroundTransparency = bandAlpha
			staticBandB.BackgroundTransparency = bandAlpha + 0.05
		else
			staticBandA.Visible = false
			staticBandB.Visible = false
		end
	end
end

local function openLocal()
	refreshCameraTagCache()
	local wasActive = active
	active = true

	if cctvGui then
		cctvGui.Enabled = true
	end
	applyResponsiveLayout()
	applyGrade()

	if not wasActive then
		if rosterPanel then
			rosterPanel.Visible = false
		end
		restorePrompts = prompts.Enabled
		prompts.Enabled = false
		localPlayer:SetAttribute("ViewingCctv", true)
		PlayerController.setCctvActive(true)
		HudController.setCctvOverlayActive(true)
		AudioController.playCue("Click", 0.24, 1.05)
		triggerStaticFlash(1)
	end

	if not renderBound then
		renderBound = true
		RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, renderStep)
	end
end

local function bindHoldButton(btn: TextButton, onChanged: (held: boolean) -> ())
	btn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			onChanged(true)
		end
	end)
	btn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			onChanged(false)
		end
	end)
	btn.MouseLeave:Connect(function()
		onChanged(false)
	end)
end

local function buildUi()
	if cctvGui then
		return
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftCctvGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.Enabled = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Parent = playerGui
	cctvGui = gui

	-- Subtle scanline overlay (0px corners, non-blocking)
	local overlay = Instance.new("ScreenGui")
	overlay.Name = "AftershiftCctvOptics"
	overlay.DisplayOrder = gui.DisplayOrder - 1
	overlay.ResetOnSpawn = false
	overlay.ScreenInsets = Enum.ScreenInsets.None
	overlay.Enabled = gui.Enabled
	overlay.Parent = playerGui
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		overlay.Enabled = gui.Enabled
	end)
	gui.Destroying:Connect(function()
		overlay:Destroy()
	end)
	local scanlines = Instance.new("Frame")
	scanlines.Name = "Scanlines"
	scanlines.Size = UDim2.new(1, 0, 1, 6)
	scanlines.BackgroundTransparency = 1
	scanlines.BorderSizePixel = 0
	scanlines.Active = false
	scanlines.ZIndex = 1
	scanlines.Parent = overlay
	scanlineHolder = scanlines

	local lineCount = 64
	for i = 0, lineCount - 1 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, if i % 2 == 0 then 2 else 1)
		line.Position = UDim2.fromScale(0, i / lineCount)
		line.BackgroundColor3 = if i % 4 == 0 then INK else SCREEN
		line.BackgroundTransparency = if i % 4 == 0 then 0.95 else 0.97
		line.BorderSizePixel = 0
		line.Active = false
		line.ZIndex = 1
		line.Parent = scanlines
	end

	-- Static flash & noise bands
	local flash = Instance.new("Frame")
	flash.Name = "StaticFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(16, 26, 30)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Active = false
	flash.ZIndex = 3
	flash.Parent = overlay
	staticFlashFrame = flash

	local bandA = Instance.new("Frame")
	bandA.Name = "NoiseBandA"
	bandA.Size = UDim2.new(1, 0, 0, 20)
	bandA.BackgroundColor3 = PAPER
	bandA.BackgroundTransparency = 0.86
	bandA.BorderSizePixel = 0
	bandA.Active = false
	bandA.Visible = false
	bandA.ZIndex = 4
	bandA.Parent = overlay
	staticBandA = bandA

	local bandB = Instance.new("Frame")
	bandB.Name = "NoiseBandB"
	bandB.Size = UDim2.new(1, 0, 0, 8)
	bandB.BackgroundColor3 = MINT
	bandB.BackgroundTransparency = 0.9
	bandB.BorderSizePixel = 0
	bandB.Active = false
	bandB.Visible = false
	bandB.ZIndex = 4
	bandB.Parent = overlay
	staticBandB = bandB

	for _, bottom in { false, true } do
		local shade = Instance.new("Frame")
		shade.Size = UDim2.fromScale(1, 0.29)
		shade.Position = UDim2.fromScale(0, if bottom then 0.71 else 0)
		shade.BorderSizePixel = 0
		shade.BackgroundColor3 = Color3.fromRGB(3, 10, 8)
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new(0.1, 1)
		gradient.Rotation = if bottom then -90 else 90
		gradient.Parent = shade
		shade.Parent = overlay
	end
	-- Top-left telemetry block
	local telemetry = Instance.new("Frame")
	telemetry.Name = "TelemetryBlock"
	telemetry.Position = UDim2.fromOffset(14, 14)
	telemetry.Size = UDim2.fromOffset(296, 0)
	telemetry.AutomaticSize = Enum.AutomaticSize.Y
	telemetry.BackgroundColor3 = INK
	telemetry.BackgroundTransparency = 1
	telemetry.BorderSizePixel = 0
	telemetry.ZIndex = 10
	telemetry.Parent = gui

	local tPad = Instance.new("UIPadding")
	tPad.PaddingLeft, tPad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	tPad.PaddingTop, tPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	tPad.Parent = telemetry

	local tLayout = Instance.new("UIListLayout")
	tLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tLayout.Padding = UDim.new(0, 4)
	tLayout.Parent = telemetry

	local recRow = Instance.new("Frame")
	recRow.LayoutOrder = 1
	recRow.BackgroundTransparency = 1
	recRow.Size = UDim2.new(1, 0, 0, 16)
	recRow.Parent = telemetry

	local rDot = Instance.new("Frame")
	rDot.AnchorPoint = Vector2.new(0, 0.5)
	rDot.Position = UDim2.fromScale(0, 0.5)
	rDot.Size = UDim2.fromOffset(8, 8)
	rDot.BackgroundColor3 = ALERT
	rDot.BorderSizePixel = 0
	rDot.Parent = recRow
	recDot = rDot

	local rLbl = Instance.new("TextLabel")
	rLbl.BackgroundTransparency = 1
	rLbl.Position = UDim2.fromOffset(14, 0)
	rLbl.Size = UDim2.fromOffset(36, 16)
	rLbl.Font = MONO
	rLbl.TextSize = 14
	rLbl.TextColor3 = ALERT
	rLbl.TextXAlignment = Enum.TextXAlignment.Left
	rLbl.Text = "REC"
	rLbl.Parent = recRow

	local tLbl = Instance.new("TextLabel")
	tLbl.BackgroundTransparency = 1
	tLbl.Position = UDim2.fromOffset(52, 0)
	tLbl.Size = UDim2.new(1, -110, 1, 0)
	tLbl.Font = MONO
	tLbl.TextSize = 14
	tLbl.TextColor3 = PAPER
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Text = "00:00:00   CCTV"
	tLbl.Parent = recRow
	recTimeLabel = tLbl

	local eTag = Instance.new("TextLabel")
	eTag.BackgroundTransparency = 1
	eTag.AnchorPoint = Vector2.new(1, 0.5)
	eTag.Position = UDim2.fromScale(1, 0.5)
	eTag.Size = UDim2.fromOffset(56, 14)
	eTag.Font = MONO
	eTag.TextSize = 10
	eTag.TextColor3 = MINT
	eTag.TextXAlignment = Enum.TextXAlignment.Right
	eTag.Text = "NVG ON"
	eTag.Visible = false
	eTag.Parent = recRow
	enhancedTagLabel = eTag

	local divider = Instance.new("Frame")
	divider.LayoutOrder = 2
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = TEAL
	divider.BackgroundTransparency = 0.45
	divider.BorderSizePixel = 0
	divider.Visible = false
	divider.Parent = telemetry

	local camTitle = Instance.new("TextLabel")
	camTitle.LayoutOrder = 3
	camTitle.BackgroundTransparency = 1
	camTitle.Size = UDim2.new(1, 0, 0, 18)
	camTitle.Font = MONO
	camTitle.TextSize = 18
	camTitle.TextColor3 = PAPER
	camTitle.TextXAlignment = Enum.TextXAlignment.Left
	camTitle.TextTruncate = Enum.TextTruncate.AtEnd
	camTitle.Text = "CAM-01   CENTRAL CORRIDOR"
	camTitle.Parent = telemetry
	cameraTitleLabel = camTitle

	local statusRow = Instance.new("Frame")
	statusRow.LayoutOrder = 4
	statusRow.BackgroundTransparency = 1
	statusRow.Size = UDim2.new(1, 0, 0, 16)
	statusRow.Parent = telemetry

	local sLbl = Instance.new("TextLabel")
	sLbl.BackgroundTransparency = 1
	sLbl.Size = UDim2.fromScale(0.68, 1)
	sLbl.Font = MONO
	sLbl.TextSize = 14
	sLbl.TextColor3 = MINT
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Text = "ONLINE"
	sLbl.Parent = statusRow
	statusLabel = sLbl

	-- Compact pan indicator bar
	local panTrack = Instance.new("Frame")
	panTrack.AnchorPoint = Vector2.new(1, 0.5)
	panTrack.Position = UDim2.fromScale(1, 0.5)
	panTrack.Size = UDim2.new(0.28, 0, 0, 4)
	panTrack.BackgroundColor3 = SCREEN
	panTrack.BorderSizePixel = 0
	panTrack.Visible = false
	panTrack.Parent = statusRow

	local panTick = Instance.new("Frame")
	panTick.AnchorPoint = Vector2.new(0.5, 0.5)
	panTick.Position = UDim2.fromScale(0.5, 0.5)
	panTick.Size = UDim2.fromOffset(4, 10)
	panTick.BackgroundColor3 = MINT
	panTick.BorderSizePixel = 0
	panTick.Parent = panTrack
	panMeterTick = panTick

	-- Top-right utility buttons
	local utilBar = Instance.new("Frame")
	utilBar.Name = "UtilityButtons"
	utilBar.AnchorPoint = Vector2.new(1, 0)
	utilBar.Position = UDim2.new(1, -14, 0, 48)
	utilBar.Size = UDim2.fromOffset(0, 42)
	utilBar.AutomaticSize = Enum.AutomaticSize.X
	utilBar.BackgroundTransparency = 1
	utilBar.ZIndex = 10
	utilBar.Parent = gui

	local utilLayout = Instance.new("UIListLayout")
	utilLayout.FillDirection = Enum.FillDirection.Horizontal
	utilLayout.Padding = UDim.new(0, 8)
	utilLayout.SortOrder = Enum.SortOrder.LayoutOrder
	utilLayout.Parent = utilBar

	local enhBtn = Instance.new("TextButton")
	enhBtn.Name = "EnhanceButton"
	enhBtn.LayoutOrder = 1
	enhBtn.Size = UDim2.fromOffset(114, 42)
	enhBtn.BackgroundColor3 = INK
	enhBtn.BackgroundTransparency = 1
	enhBtn.BorderSizePixel = 0
	enhBtn.AutoButtonColor = false
	enhBtn.Font = MONO
	enhBtn.TextSize = 14
	enhBtn.TextColor3 = PAPER
	enhBtn.Text = "ENHANCE [N]"
	enhBtn.Parent = utilBar
	enhanceBtn = enhBtn
	enhBtn.Activated:Connect(toggleEnhance)

	local exitBtn = Instance.new("TextButton")
	exitBtn.Name = "ExitButton"
	exitBtn.LayoutOrder = 2
	exitBtn.Size = UDim2.fromOffset(88, 42)
	exitBtn.BackgroundColor3 = INK
	exitBtn.BackgroundTransparency = 1
	exitBtn.BorderSizePixel = 0
	exitBtn.AutoButtonColor = false
	exitBtn.Font = MONO
	exitBtn.TextSize = 14
	exitBtn.TextColor3 = PAPER
	exitBtn.Text = "EXIT [X]"
	exitBtn.Parent = utilBar
	exitBtn.Activated:Connect(function()
		closeLocal(true)
	end)

	-- Right-side compact DEPARTMENT ROSTER panel
	local rPanel = Instance.new("Frame")
	rPanel.Name = "DepartmentRoster"
	rPanel.AnchorPoint = Vector2.new(1, 0)
	rPanel.Position = UDim2.new(1, -14, 0, 90)
	rPanel.Size = UDim2.fromOffset(224, 0)
	rPanel.AutomaticSize = Enum.AutomaticSize.Y
	rPanel.BackgroundColor3 = INK
	rPanel.BackgroundTransparency = 0.24
	rPanel.BorderSizePixel = 0
	rPanel.ZIndex = 10
	rPanel.Parent = gui
	rosterPanel = rPanel

	local rPad = Instance.new("UIPadding")
	rPad.PaddingLeft, rPad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	rPad.PaddingTop, rPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	rPad.Parent = rPanel

	local rLayout = Instance.new("UIListLayout")
	rLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rLayout.Padding = UDim.new(0, 5)
	rLayout.Parent = rPanel

	local rHeader = Instance.new("TextLabel")
	rHeader.LayoutOrder = 1
	rHeader.BackgroundTransparency = 1
	rHeader.Size = UDim2.new(1, 0, 0, 14)
	rHeader.Font = MONO
	rHeader.TextSize = 11
	rHeader.TextColor3 = MINT
	rHeader.TextXAlignment = Enum.TextXAlignment.Left
	rHeader.Text = "DEPARTMENT ROSTER"
	rHeader.Parent = rPanel

	local rDiv = Instance.new("Frame")
	rDiv.LayoutOrder = 2
	rDiv.Size = UDim2.new(1, 0, 0, 1)
	rDiv.BackgroundColor3 = TEAL
	rDiv.BackgroundTransparency = 0.5
	rDiv.BorderSizePixel = 0
	rDiv.Parent = rPanel

	table.clear(rosterRows)
	for i = 1, 4 do
		local row = Instance.new("Frame")
		row.Name = "Row_" .. tostring(i)
		row.LayoutOrder = 2 + i
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, 28)
		row.Visible = false
		row.Parent = rPanel

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Size = UDim2.new(0.62, 0, 0, 14)
		nameLbl.Font = MONO
		nameLbl.TextSize = 14
		nameLbl.TextColor3 = PAPER
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = row

		local stLbl = Instance.new("TextLabel")
		stLbl.BackgroundTransparency = 1
		stLbl.AnchorPoint = Vector2.new(1, 0)
		stLbl.Position = UDim2.fromScale(1, 0)
		stLbl.Size = UDim2.new(0.38, 0, 0, 14)
		stLbl.Font = MONO
		stLbl.TextSize = 10
		stLbl.TextColor3 = MINT
		stLbl.TextXAlignment = Enum.TextXAlignment.Right
		stLbl.Parent = row

		local zoneLbl = Instance.new("TextLabel")
		zoneLbl.BackgroundTransparency = 1
		zoneLbl.Position = UDim2.fromOffset(0, 14)
		zoneLbl.Size = UDim2.new(1, 0, 0, 12)
		zoneLbl.Font = MONO
		zoneLbl.TextSize = 10
		zoneLbl.TextColor3 = METAL
		zoneLbl.TextXAlignment = Enum.TextXAlignment.Left
		zoneLbl.TextTruncate = Enum.TextTruncate.AtEnd
		zoneLbl.Parent = row

		table.insert(rosterRows, {
			frame = row,
			nameLabel = nameLbl,
			zoneLabel = zoneLbl,
			statusLabel = stLbl,
		})
	end

	-- Bottom control bar (responsive: horizontal desktop, stacked narrow mobile)
	local bBar = Instance.new("Frame")
	bBar.Name = "ControlBar"
	bBar.AnchorPoint = Vector2.new(0.5, 1)
	bBar.Position = UDim2.new(0.5, 0, 1, -12)
	bBar.Size = UDim2.fromOffset(0, 0)
	bBar.AutomaticSize = Enum.AutomaticSize.XY
	bBar.BackgroundColor3 = INK
	bBar.BackgroundTransparency = 1
	bBar.BorderSizePixel = 0
	bBar.ZIndex = 10
	bBar.Parent = gui
	bottomBar = bBar

	local bPad = Instance.new("UIPadding")
	bPad.PaddingLeft, bPad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	bPad.PaddingTop, bPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	bPad.Parent = bBar

	local bLayout = Instance.new("UIListLayout")
	bLayout.FillDirection = Enum.FillDirection.Horizontal
	bLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	bLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bLayout.Padding = UDim.new(0, 10)
	bLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bLayout.Parent = bBar
	bottomLayout = bLayout

	local cStrip = Instance.new("Frame")
	cStrip.Name = "CameraStrip"
	cStrip.LayoutOrder = 1
	cStrip.Size = UDim2.fromOffset(0, 42)
	cStrip.AutomaticSize = Enum.AutomaticSize.X
	cStrip.BackgroundTransparency = 1
	cStrip.Parent = bBar
	cameraStrip = cStrip

	local cLayout = Instance.new("UIListLayout")
	cLayout.FillDirection = Enum.FillDirection.Horizontal
	cLayout.Padding = UDim.new(0, 4)
	cLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cLayout.Parent = cStrip

	local aStrip = Instance.new("Frame")
	aStrip.Name = "ActionStrip"
	aStrip.LayoutOrder = 2
	aStrip.Size = UDim2.fromOffset(0, 42)
	aStrip.AutomaticSize = Enum.AutomaticSize.X
	aStrip.BackgroundTransparency = 1
	aStrip.Parent = bBar

	local aLayout = Instance.new("UIListLayout")
	aLayout.FillDirection = Enum.FillDirection.Horizontal
	aLayout.Padding = UDim.new(0, 6)
	aLayout.SortOrder = Enum.SortOrder.LayoutOrder
	aLayout.Parent = aStrip

	local panLeftBtn = Instance.new("TextButton")
	panLeftBtn.Name = "PanLeftButton"
	panLeftBtn.LayoutOrder = 1
	panLeftBtn.Size = UDim2.fromOffset(68, 42)
	panLeftBtn.BackgroundColor3 = INK
	panLeftBtn.BorderSizePixel = 0
	panLeftBtn.AutoButtonColor = false
	panLeftBtn.Font = MONO
	panLeftBtn.TextSize = 14
	panLeftBtn.TextColor3 = PAPER
	panLeftBtn.Text = "Q PAN"
	panLeftBtn.Parent = aStrip
	bindHoldButton(panLeftBtn, function(held: boolean)
		panBtnLeft = held
	end)

	local panRightBtn = Instance.new("TextButton")
	panRightBtn.Name = "PanRightButton"
	panRightBtn.LayoutOrder = 2
	panRightBtn.Size = UDim2.fromOffset(68, 42)
	panRightBtn.BackgroundColor3 = INK
	panRightBtn.BorderSizePixel = 0
	panRightBtn.AutoButtonColor = false
	panRightBtn.Font = MONO
	panRightBtn.TextSize = 14
	panRightBtn.TextColor3 = PAPER
	panRightBtn.Text = "PAN E"
	panRightBtn.Parent = aStrip
	bindHoldButton(panRightBtn, function(held: boolean)
		panBtnRight = held
	end)

	local lBtn = Instance.new("TextButton")
	lBtn.Name = "LoopButton"
	lBtn.LayoutOrder = 3
	lBtn.Size = UDim2.fromOffset(132, 42)
	lBtn.BackgroundColor3 = SCREEN
	lBtn.BorderSizePixel = 0
	lBtn.AutoButtonColor = false
	lBtn.Font = MONO
	lBtn.TextSize = 14
	lBtn.TextColor3 = MINT
	lBtn.Text = "LOOP 20s [SPACE]"
	lBtn.Parent = aStrip
	loopBtn = lBtn
	lBtn.Activated:Connect(triggerLoop)

	local pBtn = Instance.new("TextButton")
	pBtn.Name = "PingButton"
	pBtn.LayoutOrder = 4
	pBtn.Size = UDim2.fromOffset(82, 42)
	pBtn.BackgroundColor3 = INK
	pBtn.BorderSizePixel = 0
	pBtn.AutoButtonColor = false
	pBtn.Font = MONO
	pBtn.TextSize = 14
	pBtn.TextColor3 = AMBER
	pBtn.Text = "PING [F]"
	pBtn.Parent = aStrip
	pingBtn = pBtn
	pBtn.Activated:Connect(triggerPing)

	-- Fit narrow viewports cleanly
	local barScale = Instance.new("UIScale")
	barScale.Parent = bBar
	local roster = Instance.new("TextButton")
	roster.Text = "TEAM"
	roster.Size = UDim2.fromOffset(58, 42)
	roster.LayoutOrder = 3
	roster.Font = MONO
	roster.TextColor3 = PAPER
	roster.TextSize = 14
	roster.Parent = utilBar
	roster.Activated:Connect(function()
		rPanel.Visible = not rPanel.Visible
	end)
	local brand = Instance.new("TextLabel")
	brand.Text = "MERIDIAN   /   ANNEX 06"
	brand.Font = MONO
	brand.TextSize = 14
	brand.TextColor3 = PAPER
	brand.TextXAlignment = Enum.TextXAlignment.Left
	brand.BackgroundTransparency = 1
	brand.Size = UDim2.new(1, 0, 0, 16)
	brand.LayoutOrder = -1
	brand.Parent = telemetry
	for _, obj in gui:GetDescendants() do
		if obj:IsA("TextButton") then
			obj.BackgroundTransparency = 1
			obj.TextStrokeTransparency = 0.45
		elseif obj:IsA("TextLabel") then
			obj.TextStrokeTransparency = 0.52
		end
	end
	local function updateScale()
		applyResponsiveLayout()
		local w = gui.AbsoluteSize.X
		local compact = w < 600
		utilBar.Parent = if w >= 1080 then bBar else gui
		utilBar.LayoutOrder = 3
		utilBar.Size = UDim2.fromOffset(0, 42)
		recRow.Parent = if compact then telemetry else gui
		recRow.Size = if compact then UDim2.new(1, 0, 0, 16) else UDim2.fromOffset(256, 16)
		recRow.Position = UDim2.new(1, -275, 0, 22)
		recRow.ZIndex = 10
		utilBar.Position = UDim2.new(1, -14, 0, if compact then 114 else 45)
		rPanel.Position = UDim2.new(1, -14, 0, if compact then 158 else 90)
		if w > 0 and w < 420 then
			barScale.Scale = math.clamp((w - 16) / 410, 0.72, 1)
		else
			barScale.Scale = 1
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	task.defer(updateScale)
end

local function applyState(payload: Types.CctvStatePayload)
	if not payload.active then
		closeLocal(false)
		return
	end

	stateReceivedAt = os.clock()
	pingCooldownBase = payload.pingCooldownRemaining or 0
	if payload.consoleId and payload.consoleId ~= "" then
		consoleId = payload.consoleId
	end

	local prevCamId = selectedCameraId
	local newCameras = payload.cameras or {}
	table.clear(camerasById)
	camerasList = newCameras
	for _, cam in ipairs(newCameras) do
		camerasById[cam.cameraId] = cam
	end

	if payload.selectedCameraId and camerasById[payload.selectedCameraId] then
		selectedCameraId = payload.selectedCameraId
	elseif selectedCameraId == "" or not camerasById[selectedCameraId] then
		selectedCameraId = if newCameras[1] then newCameras[1].cameraId else ""
	end

	local camChanged = prevCamId ~= selectedCameraId
	local selectedCam = camerasById[selectedCameraId]
	local holdingPan = panKeyLeft or panKeyRight or panBtnLeft or panBtnRight
	if selectedCam and (camChanged or not active or not holdingPan) then
		localPanRatio = math.clamp(selectedCam.panRatio, -1, 1)
		lastSentPanRatio = localPanRatio
	end

	if not active then
		openLocal()
	elseif camChanged then
		triggerStaticFlash(1)
	end

	rebuildCameraButtonsIfNeeded()
	updateRoster(payload.roster)
	updateTelemetryAndControls()
	if recTimeLabel then
		local clockText = os.date("%H:%M:%S") :: string
		lastClockText = clockText
		recTimeLabel.Text = string.format("%s   %s", clockText, consoleId)
	end
end

function CctvController.isActive(): boolean
	return active
end

function CctvController.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	buildUi()
	refreshCameraTagCache()

	CollectionService:GetInstanceAddedSignal(Constants.TAGS.Camera):Connect(registerCameraInstance)
	CollectionService:GetInstanceRemovedSignal(Constants.TAGS.Camera):Connect(unregisterCameraInstance)

	remoteMap.CctvState.OnClientEvent:Connect(function(payload: Types.CctvStatePayload)
		applyState(payload)
	end)

	remoteMap.ModeChanged.OnClientEvent:Connect(function(mode: string)
		if mode == "Lobby" and active then
			closeLocal(false)
		end
	end)

	localPlayer.CharacterAdded:Connect(function()
		if active then
			closeLocal(false)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not active then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local key = input.KeyCode
		if gameProcessed and key ~= Enum.KeyCode.Escape and key ~= Enum.KeyCode.Space and key ~= Enum.KeyCode.Tab then
			return
		end

		local slot = NUMBER_KEYS[key]
		if slot then
			local target = camerasList[slot]
			if target then
				selectCamera(target.cameraId)
			end
			return
		end

		if key == Enum.KeyCode.A or key == Enum.KeyCode.Left or key == Enum.KeyCode.ButtonL1 then
			stepCamera(-1)
		elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right or key == Enum.KeyCode.ButtonR1 then
			stepCamera(1)
		elseif key == Enum.KeyCode.Q then
			panKeyLeft = true
		elseif key == Enum.KeyCode.E then
			panKeyRight = true
		elseif key == Enum.KeyCode.Space then
			triggerLoop()
		elseif key == Enum.KeyCode.F then
			triggerPing()
		elseif key == Enum.KeyCode.N then
			toggleEnhance()
		elseif
			key == Enum.KeyCode.Escape
			or key == Enum.KeyCode.X
			or key == Enum.KeyCode.Tab
			or key == Enum.KeyCode.Backspace
			or key == Enum.KeyCode.ButtonB
		then
			closeLocal(true)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		local key = input.KeyCode
		if key == Enum.KeyCode.Q then
			panKeyLeft = false
		elseif key == Enum.KeyCode.E then
			panKeyRight = false
		end
	end)
end

return CctvController
