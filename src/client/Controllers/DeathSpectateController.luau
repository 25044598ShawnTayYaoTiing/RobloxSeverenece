--!strict
--[[
	DeathSpectateController — Clinical Meridian Capture, Death Sequence & Teammate Spectating
	Owned by Gemini Neon (AFTERSHIFT Final Phase).

	Sequence (~6.5s, honors GuiService.ReducedMotionEnabled):
	  0.0–1.8s: Camera gently tilts/pulls toward Mr. Crane (PROCTOR-06), Blur + desaturation ramp, audio muffles.
	  1.8–3.2s: Clean fade to matte dark charcoal (#0A0F12) covering full screen (no Lobby bleed-through).
	  3.2–6.5s: Borderless institutional typography reveals with animated 1px hairline:
	              MERIDIAN BIOTECH
	              EMPLOYEE STATUS: DISCONTINUED
	              Your absence has been recorded.
	  Post:     If teammates survive -> minimal borderless Spectate Mode (A/D, L1/R1, touch buttons).
	            If solo or team wipe -> sterile Victory/Failure actions over dark full-screen backdrop.
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerController = require("./PlayerController")
local HudController = require("./HudController")
local SoundManager = require("./SoundManager")

local DeathSpectateController = {}

local localPlayer = Players.LocalPlayer
local remotes: Remotes.RemoteMap? = nil

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local CHARCOAL = Color3.fromRGB(10, 15, 18)
local PAPER = rgb(Constants.PALETTE.Paper)
local MINT = rgb(Constants.PALETTE.Mint)
local MINT_MUTED = Color3.fromRGB(154, 188, 182)
local SUB_MUTED = Color3.fromRGB(168, 174, 170)
local TEAL_LINE = rgb(Constants.PALETTE.Teal)
local METAL_LINE = rgb(Constants.PALETTE.Metal)
local AMBER = rgb(Constants.PALETTE.Amber)
local DANGER_MUTED = rgb(Constants.PALETTE.Alert)
local BTN_BG = Color3.fromRGB(20, 28, 33)
local BTN_DISABLED_BG = Color3.fromRGB(14, 19, 22)
local MONO = Enum.Font.Code
local SANS = Enum.Font.GothamMedium

local OVERSIGHT_CCTV_STEP = "AftershiftOversightCctv"
local OVERSIGHT_GRADE_NAME = "AftershiftOversightCctvGrade"
local STATIC_PING_COOLDOWN = 15

type PassiveCameraEntry = {
	cameraId: string,
	department: string,
	part: BasePart,
}

type MonetizationSnapshotPayload = {
	hasOversightPass: boolean?,
	reinstatementsUsed: number?,
	maxReinstatements: number?,
	reinstatementVouchers: number?,
}

local deathGui: ScreenGui? = nil
local backdrop: Frame? = nil
local textGroup: CanvasGroup? = nil
local statusHairline: Frame? = nil
local headerLbl: TextLabel? = nil
local titleLbl: TextLabel? = nil
local subLbl: TextLabel? = nil
local endActionsRow: Frame? = nil

local spectateBar: Frame? = nil
local spectateNameLbl: TextLabel? = nil
local spectateIndexLbl: TextLabel? = nil
local cctvPeekBtn: TextButton? = nil
local cctvPeekStroke: UIStroke? = nil
local staticPingBtn: TextButton? = nil
local staticPingStroke: UIStroke? = nil
local reinstateBtn: TextButton? = nil
local reinstateStroke: UIStroke? = nil
local cctvScanlineOverlay: Frame? = nil

local blurFx: BlurEffect? = nil
local gradeFx: ColorCorrectionEffect? = nil
local muffleFx: EqualizerSoundEffect? = nil
local cctvGradeFx: ColorCorrectionEffect? = nil

local activeMode: "None" | "DeathFilm" | "Spectate" | "EndScreen" = "None"
local feedMode: "Teammate" | "Cctv" = "Teammate"
local sequenceId = 0
local savedPromptsEnabled = true
local holdBound = false
local cctvRenderBound = false
local spectateList: { Types.SpectateTeammate } = {}
local spectateIdx = 1
local passiveCameras: { PassiveCameraEntry } = {}
local passiveCameraIdx = 1
local lastPhase: Types.ShiftPhase = "Lobby"
local lastTeamWiped = false

local snapshotHasOversightPass = false
local reinstatementsUsed = 0
local maxReinstatements = 1
local reinstatementVouchers = 0
local lastStaticPingAt = -999
local pingCooldownToken = 0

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

local function hasOversightPass(): boolean
	return localPlayer:GetAttribute("HasOversightPass") == true or snapshotHasOversightPass
end

local function extractCameraPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function refreshPassiveCameras()
	table.clear(passiveCameras)
	local seen: { [string]: boolean } = {}
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.Camera)) do
		local part = extractCameraPart(inst)
		if not part then
			continue
		end
		local rawId = inst:GetAttribute("CameraId")
		local camId = if typeof(rawId) == "string" and rawId ~= "" then rawId else inst.Name
		if seen[camId] then
			continue
		end
		seen[camId] = true
		local rawDept = inst:GetAttribute("Department") or inst:GetAttribute("Zone")
		local dept = if typeof(rawDept) == "string" and rawDept ~= "" then rawDept else "ANNEX 06"
		table.insert(passiveCameras, {
			cameraId = camId,
			department = dept,
			part = part,
		})
	end
	table.sort(passiveCameras, function(a: PassiveCameraEntry, b: PassiveCameraEntry)
		return a.cameraId < b.cameraId
	end)
end

local function removeCctvGrade()
	if cctvGradeFx then
		cctvGradeFx:Destroy()
		cctvGradeFx = nil
	end
	local leftover = Lighting:FindFirstChild(OVERSIGHT_GRADE_NAME)
	if leftover and leftover:IsA("ColorCorrectionEffect") then
		leftover:Destroy()
	end
	if cctvScanlineOverlay then
		cctvScanlineOverlay.Visible = false
	end
end

local function applyCctvGrade()
	local existing = Lighting:FindFirstChild(OVERSIGHT_GRADE_NAME)
	local cc: ColorCorrectionEffect
	if existing and existing:IsA("ColorCorrectionEffect") then
		cc = existing
	else
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = OVERSIGHT_GRADE_NAME
		cc.Parent = Lighting
	end
	cc.Saturation = -0.82
	cc.Contrast = 0.18
	cc.Brightness = -0.02
	cc.TintColor = Color3.fromRGB(204, 224, 220)
	cctvGradeFx = cc
	if cctvScanlineOverlay then
		cctvScanlineOverlay.Visible = true
	end
end

local function setCctvRenderBound(enabled: boolean)
	if enabled and not cctvRenderBound then
		cctvRenderBound = true
		RunService:BindToRenderStep(OVERSIGHT_CCTV_STEP, Enum.RenderPriority.Camera.Value + 1, function()
			if activeMode ~= "Spectate" or feedMode ~= "Cctv" then
				return
			end
			local entry = passiveCameras[passiveCameraIdx]
			local cam = workspace.CurrentCamera
			if cam and entry and entry.part.Parent then
				cam.CameraType = Enum.CameraType.Scriptable
				cam.FieldOfView = 76
				cam.CFrame = entry.part.CFrame * CFrame.new(0, 0, -0.73) * CFrame.Angles(math.rad(-16), 0, 0)
			end
		end)
	elseif not enabled and cctvRenderBound then
		cctvRenderBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(OVERSIGHT_CCTV_STEP)
		end)
	end
end

local function ensureMuffle(): EqualizerSoundEffect
	if muffleFx and muffleFx.Parent then
		return muffleFx
	end
	local master = SoundService:FindFirstChild("Master")
	local parent: Instance = if master and master:IsA("SoundGroup") then master else SoundService
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Name = "DeathMuffle"
	eq.LowGain = 0
	eq.MidGain = 0
	eq.HighGain = 0
	eq.Parent = parent
	muffleFx = eq
	return eq
end

local function ensurePostFx(): (BlurEffect, ColorCorrectionEffect)
	if not blurFx or not blurFx.Parent then
		local b = Instance.new("BlurEffect")
		b.Name = "DeathBlur"
		b.Size = 0
		b.Parent = Lighting
		blurFx = b
	end
	if not gradeFx or not gradeFx.Parent then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "DeathGrade"
		cc.Saturation = 0
		cc.Contrast = 0
		cc.Brightness = 0
		cc.Parent = Lighting
		gradeFx = cc
	end
	return blurFx :: BlurEffect, gradeFx :: ColorCorrectionEffect
end

local function destroyEffects()
	if blurFx then
		blurFx:Destroy()
		blurFx = nil
	end
	if gradeFx then
		gradeFx:Destroy()
		gradeFx = nil
	end
	if muffleFx then
		muffleFx:Destroy()
		muffleFx = nil
	end
	removeCctvGrade()
	SoundManager.duckAmbience(false, 0.5)
end

local function setHoldMovement(enabled: boolean)
	if enabled and not holdBound then
		holdBound = true
		RunService:BindToRenderStep("AftershiftDeathHold", Enum.RenderPriority.Input.Value + 2, function()
			local char = localPlayer.Character
			if char and char:FindFirstChildOfClass("Humanoid") then
				localPlayer:Move(Vector3.zero)
			end
		end)
	elseif not enabled and holdBound then
		holdBound = false
		pcall(function()
			RunService:UnbindFromRenderStep("AftershiftDeathHold")
		end)
	end
end

local function getStaticPingRemaining(): number
	local elapsed = os.clock() - lastStaticPingAt
	return math.max(0, math.ceil(STATIC_PING_COOLDOWN - elapsed))
end

local function updateSpectateActionButtons()
	local oversight = hasOversightPass()
	if cctvPeekBtn then
		cctvPeekBtn.Visible = oversight
		if feedMode == "Cctv" then
			cctvPeekBtn.Text = "TEAM FEED [V]"
			cctvPeekBtn.TextColor3 = MINT
			cctvPeekBtn.BackgroundColor3 = BTN_BG
			if cctvPeekStroke then
				cctvPeekStroke.Color = MINT
			end
		else
			cctvPeekBtn.Text = "CCTV PEEK [V]"
			cctvPeekBtn.TextColor3 = PAPER
			cctvPeekBtn.BackgroundColor3 = CHARCOAL
			if cctvPeekStroke then
				cctvPeekStroke.Color = TEAL_LINE
			end
		end
	end

	if staticPingBtn then
		staticPingBtn.Visible = oversight
		local cdLeft = getStaticPingRemaining()
		if cdLeft > 0 then
			staticPingBtn.Text = string.format("PING %ds", cdLeft)
			staticPingBtn.TextColor3 = SUB_MUTED
			staticPingBtn.BackgroundColor3 = BTN_DISABLED_BG
			staticPingBtn.Active = false
			if staticPingStroke then
				staticPingStroke.Color = METAL_LINE
			end
		else
			staticPingBtn.Text = "STATIC PING [Q]"
			staticPingBtn.TextColor3 = AMBER
			staticPingBtn.BackgroundColor3 = CHARCOAL
			staticPingBtn.Active = true
			if staticPingStroke then
				staticPingStroke.Color = AMBER
			end
		end
	end

	if reinstateBtn then
		local shiftEnded = lastTeamWiped or lastPhase == "Victory" or lastPhase == "Failed" or lastPhase == "Lobby"
		local canShow = activeMode == "Spectate" and not shiftEnded and maxReinstatements > 0
		reinstateBtn.Visible = canShow
		if canShow then
			if reinstatementsUsed < maxReinstatements then
				reinstateBtn.Active = true
				reinstateBtn.Text = if reinstatementVouchers > 0
					then string.format("REINSTATE (%d)", reinstatementVouchers)
					else "REINSTATE (2ND LIFE)"
				reinstateBtn.TextColor3 = MINT
				reinstateBtn.BackgroundColor3 = BTN_BG
				if reinstateStroke then
					reinstateStroke.Color = MINT
				end
			else
				reinstateBtn.Active = false
				reinstateBtn.Text = string.format("%d/%d USED", reinstatementsUsed, maxReinstatements)
				reinstateBtn.TextColor3 = SUB_MUTED
				reinstateBtn.BackgroundColor3 = BTN_DISABLED_BG
				if reinstateStroke then
					reinstateStroke.Color = METAL_LINE
				end
			end
		end
	end
end

local function startPingCooldownTicker()
	pingCooldownToken += 1
	local myToken = pingCooldownToken
	task.spawn(function()
		while pingCooldownToken == myToken and activeMode == "Spectate" do
			updateSpectateActionButtons()
			if getStaticPingRemaining() <= 0 then
				break
			end
			task.wait(0.25)
		end
	end)
end

local function refreshSpectateCamera()
	if activeMode ~= "Spectate" then
		return
	end
	updateSpectateActionButtons()

	if feedMode == "Cctv" and hasOversightPass() then
		refreshPassiveCameras()
		if #passiveCameras > 0 then
			passiveCameraIdx = ((passiveCameraIdx - 1) % #passiveCameras) + 1
			local entry = passiveCameras[passiveCameraIdx]
			applyCctvGrade()
			setCctvRenderBound(true)
			if spectateNameLbl then
				spectateNameLbl.Text = string.format("OVERSIGHT CCTV  ·  %s  ·  %s", entry.cameraId, entry.department)
			end
			if spectateIndexLbl then
				spectateIndexLbl.Text = string.format("%d / %d", passiveCameraIdx, #passiveCameras)
			end
			return
		end
		-- Fallback to teammate feed if no tagged cameras exist
		feedMode = "Teammate"
		updateSpectateActionButtons()
	end

	setCctvRenderBound(false)
	removeCctvGrade()

	if #spectateList == 0 then
		return
	end
	spectateIdx = ((spectateIdx - 1) % #spectateList) + 1
	local entry = spectateList[spectateIdx]
	local targetPlayer = Players:GetPlayerByUserId(entry.userId)
	local targetHum = targetPlayer
		and targetPlayer.Character
		and targetPlayer.Character:FindFirstChildOfClass("Humanoid")
	local cam = workspace.CurrentCamera
	if cam and targetHum then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
		cam.CameraSubject = targetHum
		localPlayer.CameraMode = Enum.CameraMode.Classic
		localPlayer.CameraMinZoomDistance = 8
		localPlayer.CameraMaxZoomDistance = 12
	end
	if spectateNameLbl then
		spectateNameLbl.Text = string.format("TEAMMATE FEED  ·  %s  ·  %s", entry.displayName, entry.employeeId)
	end
	if spectateIndexLbl then
		spectateIndexLbl.Text = string.format("%d / %d", spectateIdx, #spectateList)
	end
end

local function cycleSpectate(delta: number)
	if activeMode ~= "Spectate" then
		return
	end
	if feedMode == "Cctv" and hasOversightPass() then
		refreshPassiveCameras()
		if #passiveCameras == 0 then
			return
		end
		passiveCameraIdx = ((passiveCameraIdx - 1 + delta) % #passiveCameras) + 1
		refreshSpectateCamera()
		SoundManager.playUI("CctvSwitch", 0.7)
		return
	end
	if #spectateList == 0 then
		return
	end
	spectateIdx = ((spectateIdx - 1 + delta) % #spectateList) + 1
	refreshSpectateCamera()
	if remotes then
		remotes.SpectateAction:FireServer({
			action = if delta >= 0 then "Next" else "Prev",
		})
	end
	SoundManager.playUI("CctvSwitch", 0.7)
end

local function toggleFeedMode()
	if activeMode ~= "Spectate" or not hasOversightPass() then
		return
	end
	if feedMode == "Teammate" then
		refreshPassiveCameras()
		if #passiveCameras == 0 then
			return
		end
		feedMode = "Cctv"
	else
		feedMode = "Teammate"
	end
	SoundManager.playUI("CctvSwitch", 0.8)
	refreshSpectateCamera()
end

local function fireStaticPing()
	if activeMode ~= "Spectate" or not hasOversightPass() then
		return
	end
	if getStaticPingRemaining() > 0 then
		return
	end
	local pingRemote = getOptionalRemote(remotes, "OversightPing")
	if not pingRemote then
		return
	end

	local cameraId: string? = nil
	local worldPos: { number }? = nil

	if feedMode == "Cctv" then
		local entry = passiveCameras[passiveCameraIdx]
		if entry and entry.part.Parent then
			cameraId = entry.cameraId
			local p = entry.part.Position
			worldPos = { p.X, p.Y, p.Z }
		end
	else
		local entry = spectateList[spectateIdx]
		local targetPlayer = if entry then Players:GetPlayerByUserId(entry.userId) else nil
		local hrp = targetPlayer
			and targetPlayer.Character
			and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local p = hrp.Position
			worldPos = { p.X, p.Y, p.Z }
		end
	end

	if not worldPos then
		local cam = workspace.CurrentCamera
		if cam then
			local p = cam.CFrame.Position
			worldPos = { p.X, p.Y, p.Z }
		end
	end

	lastStaticPingAt = os.clock()
	pingRemote:FireServer({
		cameraId = cameraId,
		worldPos = worldPos,
	})
	playUiCue("StaticPing", "AlertChime", 0.75)
	startPingCooldownTicker()
end

local function requestReinstatement()
	if activeMode ~= "Spectate" then
		return
	end
	local shiftEnded = lastTeamWiped or lastPhase == "Victory" or lastPhase == "Failed" or lastPhase == "Lobby"
	if shiftEnded or reinstatementsUsed >= maxReinstatements then
		return
	end
	local monRemote = getOptionalRemote(remotes, "MonetizationAction")
	if monRemote then
		monRemote:FireServer({ action = "RequestReinstatement" })
	end
end

local function stopAll()
	sequenceId += 1
	pingCooldownToken += 1
	setCctvRenderBound(false)
	removeCctvGrade()
	feedMode = "Teammate"
	if activeMode == "None" then
		return
	end
	activeMode = "None"
	table.clear(spectateList)
	setHoldMovement(false)
	destroyEffects()
	if deathGui then
		deathGui.Enabled = false
	end
	if backdrop then
		backdrop.BackgroundTransparency = 1
		backdrop.Visible = false
	end
	if textGroup then
		textGroup.GroupTransparency = 1
		textGroup.Visible = false
	end
	if endActionsRow then
		endActionsRow.Visible = false
	end
	if spectateBar then
		spectateBar.Visible = false
	end
	ProximityPromptService.Enabled = savedPromptsEnabled
	local cam = workspace.CurrentCamera
	local myHum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
		if myHum then
			cam.CameraSubject = myHum
		end
	end
	HudController.setDeathOverlayActive(false)
	PlayerController.setDeathOrSpectateActive(false)
end

local function enterEndScreen(teamWiped: boolean)
	activeMode = "EndScreen"
	lastTeamWiped = teamWiped
	feedMode = "Teammate"
	setCctvRenderBound(false)
	removeCctvGrade()
	if spectateBar then
		spectateBar.Visible = false
	end
	if backdrop then
		backdrop.Visible = true
		backdrop.BackgroundTransparency = 0
	end
	if textGroup then
		textGroup.Visible = true
		textGroup.GroupTransparency = 0
	end
	if headerLbl then
		headerLbl.Text = Constants.CORPORATION_NAME
	end
	if titleLbl then
		titleLbl.Text = if teamWiped then "EMPLOYEE STATUS: DISCONTINUED" else "CONTINUITY RESTORED"
		titleLbl.TextColor3 = PAPER
	end
	if subLbl then
		subLbl.Text = if teamWiped
			then "Your absence has been recorded. No associates reached Lift 06."
			else "The unpleasantness has been folded away."
	end
	if statusHairline then
		statusHairline.BackgroundColor3 = DANGER_MUTED
		statusHairline.Size = UDim2.fromOffset(280, 1)
	end
	if endActionsRow then
		endActionsRow.Visible = true
	end
end

local function enterSpectateMode(survivors: { Types.SpectateTeammate })
	spectateList = table.clone(survivors)
	if #spectateList == 0 then
		enterEndScreen(true)
		return
	end
	activeMode = "Spectate"
	feedMode = "Teammate"
	destroyEffects()
	if endActionsRow then
		endActionsRow.Visible = false
	end
	if textGroup then
		textGroup.Visible = false
		textGroup.GroupTransparency = 1
	end
	if backdrop then
		if GuiService.ReducedMotionEnabled then
			backdrop.BackgroundTransparency = 1
			backdrop.Visible = false
		else
			local tw = TweenService:Create(
				backdrop,
				TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			)
			tw.Completed:Once(function()
				if activeMode == "Spectate" and backdrop then
					backdrop.Visible = false
				end
			end)
			tw:Play()
		end
	end
	if spectateBar then
		spectateBar.Visible = true
	end
	spectateIdx = 1
	passiveCameraIdx = 1
	refreshSpectateCamera()
	if getStaticPingRemaining() > 0 then
		startPingCooldownTicker()
	end
end

local function playDeathSequence(payload: Types.CaptureDeathPayload)
	if not deathGui or not backdrop or not textGroup or not statusHairline then
		return
	end
	sequenceId += 1
	local mySeq = sequenceId
	if activeMode == "None" then
		savedPromptsEnabled = ProximityPromptService.Enabled
	end
	activeMode = "DeathFilm"
	lastTeamWiped = payload.teamWiped
	feedMode = "Teammate"
	spectateList = table.clone(payload.survivingTeammates)

	ProximityPromptService.Enabled = false
	setHoldMovement(true)
	HudController.setDeathOverlayActive(true)
	PlayerController.setDeathOrSpectateActive(true)

	deathGui.Enabled = true
	backdrop.Visible = true
	backdrop.BackgroundTransparency = 1
	textGroup.Visible = false
	textGroup.GroupTransparency = 1
	if endActionsRow then
		endActionsRow.Visible = false
	end
	if spectateBar then
		spectateBar.Visible = false
	end
	if headerLbl then
		headerLbl.Text = string.format("%s   ·   %s", Constants.CORPORATION_NAME, payload.employeeId)
	end
	if titleLbl then
		titleLbl.Text = "EMPLOYEE STATUS: DISCONTINUED"
		titleLbl.TextColor3 = PAPER
	end
	if subLbl then
		subLbl.Text = "Your absence has been recorded."
	end
	statusHairline.BackgroundColor3 = TEAL_LINE
	statusHairline.Size = UDim2.fromOffset(0, 1)

	local blur, grade = ensurePostFx()
	local eq = ensureMuffle()
	SoundManager.duckAmbience(true, 0.35)
	SoundManager.play2D("PowerOutage", 0.65, 0.52)

	local reduced = GuiService.ReducedMotionEnabled
	local cam = workspace.CurrentCamera
	local startCf = if cam then cam.CFrame else CFrame.identity
	local targetCf = startCf
	if cam and payload.killerPos and not reduced then
		local kPos = Vector3.new(payload.killerPos[1], payload.killerPos[2] + 1.5, payload.killerPos[3])
		local pullBack = startCf.Position - startCf.LookVector * 1.4 - Vector3.new(0, 0.6, 0)
		targetCf = CFrame.lookAt(pullBack, kPos) * CFrame.Angles(0, 0, math.rad(-7))
	end

	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end

	TweenService:Create(eq, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		LowGain = 2,
		MidGain = -10,
		HighGain = -24,
	}):Play()

	task.spawn(function()
		local t0 = os.clock()
		-- Phase 1 (0.0 -> 1.8s): subtle tilt/recoil, blur & desaturation ramp
		while os.clock() - t0 < 1.8 do
			if sequenceId ~= mySeq then
				return
			end
			local a = math.clamp((os.clock() - t0) / 1.8, 0, 1)
			local ease = a * a * (3 - 2 * a)
			if cam and not reduced then
				cam.CFrame = startCf:Lerp(targetCf, ease)
			end
			blur.Size = if reduced then 8 * ease else 20 * ease
			grade.Saturation = -0.85 * ease
			grade.Brightness = -0.18 * ease
			grade.Contrast = 0.2 * ease
			RunService.RenderStepped:Wait()
		end

		-- Phase 2 (1.8 -> 3.2s): fade cleanly into deep matte charcoal (#0A0F12)
		if sequenceId ~= mySeq then
			return
		end
		TweenService:Create(
			backdrop,
			TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
			{ BackgroundTransparency = 0 }
		):Play()
		task.wait(1.4)

		-- Phase 3 (3.2 -> 6.5s): borderless clinical Meridian status notification
		if sequenceId ~= mySeq then
			return
		end
		SoundManager.playUI("OverlayFadeIn", 0.5, 0.85)
		textGroup.Visible = true
		TweenService:Create(
			textGroup,
			TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		):Play()
		TweenService:Create(
			statusHairline,
			TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(280, 1) }
		):Play()
		task.wait(3.3)

		if sequenceId ~= mySeq then
			return
		end

		if payload.teamWiped or lastPhase == "Failed" then
			enterEndScreen(true)
		elseif #spectateList > 0 then
			enterSpectateMode(spectateList)
		else
			-- Partial extraction in progress while remaining survivors are extracting: keep dark veil cleanly until Victory/Failed snapshot
			activeMode = "EndScreen"
			if headerLbl then
				headerLbl.Text = Constants.CORPORATION_NAME
			end
			if titleLbl then
				titleLbl.Text = "AWAITING LIFT 06 STATUS"
			end
			if subLbl then
				subLbl.Text = "Your shift record is pending remaining associates."
			end
		end
	end)
end

local function buildUi()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftDeathGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 60
	gui.Enabled = false
	deathGui = gui

	local bg = Instance.new("Frame")
	bg.Name = "CharcoalBackdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = CHARCOAL
	bg.BackgroundTransparency = 1
	bg.BorderSizePixel = 0
	bg.Visible = false
	bg.Parent = gui
	backdrop = bg

	local grp = Instance.new("CanvasGroup")
	grp.Name = "DiscontinuedNotice"
	grp.AnchorPoint = Vector2.new(0.5, 0.5)
	grp.Position = UDim2.fromScale(0.5, 0.5)
	grp.Size = UDim2.new(0.86, 0, 0, 220)
	grp.BackgroundTransparency = 1
	grp.GroupTransparency = 1
	grp.Visible = false
	grp.Parent = gui
	textGroup = grp

	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(520, 260)
	lim.Parent = grp

	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = grp

	local hdr = Instance.new("TextLabel")
	hdr.LayoutOrder = 1
	hdr.BackgroundTransparency = 1
	hdr.Size = UDim2.new(1, 0, 0, 18)
	hdr.Font = MONO
	hdr.TextSize = 12
	hdr.TextColor3 = MINT_MUTED
	hdr.Text = Constants.CORPORATION_NAME
	hdr.Parent = grp
	headerLbl = hdr

	local ttl = Instance.new("TextLabel")
	ttl.LayoutOrder = 2
	ttl.BackgroundTransparency = 1
	ttl.Size = UDim2.new(1, 0, 0, 34)
	ttl.Font = SANS
	ttl.TextSize = 24
	ttl.TextColor3 = PAPER
	ttl.TextWrapped = true
	ttl.Text = "EMPLOYEE STATUS: DISCONTINUED"
	ttl.Parent = grp
	titleLbl = ttl

	local rule = Instance.new("Frame")
	rule.LayoutOrder = 3
	rule.BorderSizePixel = 0
	rule.BackgroundColor3 = TEAL_LINE
	rule.Size = UDim2.fromOffset(0, 1)
	rule.Parent = grp
	statusHairline = rule

	local sub = Instance.new("TextLabel")
	sub.LayoutOrder = 4
	sub.BackgroundTransparency = 1
	sub.Size = UDim2.new(1, 0, 0, 26)
	sub.Font = SANS
	sub.TextSize = 15
	sub.TextColor3 = SUB_MUTED
	sub.TextWrapped = true
	sub.Text = "Your absence has been recorded."
	sub.Parent = grp
	subLbl = sub

	local actions = Instance.new("Frame")
	actions.LayoutOrder = 5
	actions.BackgroundTransparency = 1
	actions.Size = UDim2.new(1, 0, 0, 56)
	actions.Visible = false
	actions.Parent = grp
	endActionsRow = actions

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	actLayout.Wraps = true
	actLayout.Padding = UDim.new(0, 10)
	actLayout.Parent = actions

	local function makeActionBtn(text: string, borderColor: Color3, onClick: () -> ()): TextButton
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(200, 42)
		btn.BackgroundColor3 = BTN_BG
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Font = MONO
		btn.TextSize = 12
		btn.TextColor3 = PAPER
		btn.Text = text
		btn.Parent = actions
		local st = Instance.new("UIStroke")
		st.Color = borderColor
		st.Thickness = 1
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = btn
		SoundManager.bindButton(btn)
		btn.Activated:Connect(onClick)
		return btn
	end

	makeActionBtn("INITIATE NEXT SHIFT", TEAL_LINE, function()
		if remotes then
			remotes.RequestReset:FireServer()
		end
	end)

	makeActionBtn("RETURN TO RECRUITMENT", Color3.fromRGB(72, 82, 88), function()
		if remotes then
			remotes.ReturnToLobby:FireServer()
		end
	end)

	-- Minimal Borderless Spectate Bar (separate ScreenGui with CoreUISafeInsets for mobile gesture-bar safety)
	local sGui = Instance.new("ScreenGui")
	sGui.Name = "AftershiftSpectateGui"
	sGui.ResetOnSpawn = false
	sGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	sGui.DisplayOrder = 61
	sGui.Enabled = true
	sGui.Parent = playerGui

	-- Subtle non-blocking monochrome CRT scanline veil for Passive CCTV Peek
	local scanOverlay = Instance.new("Frame")
	scanOverlay.Name = "OversightCctvScanlines"
	scanOverlay.Size = UDim2.fromScale(1, 1)
	scanOverlay.BackgroundTransparency = 1
	scanOverlay.BorderSizePixel = 0
	scanOverlay.Active = false
	scanOverlay.Visible = false
	scanOverlay.ZIndex = 1
	scanOverlay.Parent = sGui
	cctvScanlineOverlay = scanOverlay

	local scanCount = 48
	for i = 0, scanCount - 1 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.fromScale(0, i / scanCount)
		line.BackgroundColor3 = CHARCOAL
		line.BackgroundTransparency = if i % 2 == 0 then 0.92 else 0.96
		line.BorderSizePixel = 0
		line.Active = false
		line.Parent = scanOverlay
	end

	local sBar = Instance.new("Frame")
	sBar.Name = "SpectateBar"
	sBar.AnchorPoint = Vector2.new(0.5, 1)
	sBar.Position = UDim2.new(0.5, 0, 1, -18)
	sBar.Size = UDim2.fromScale(0.96, 0)
	sBar.AutomaticSize = Enum.AutomaticSize.Y
	sBar.BackgroundTransparency = 1
	sBar.Visible = false
	sBar.ZIndex = 5
	sBar.Parent = sGui
	spectateBar = sBar

	local sLim = Instance.new("UISizeConstraint")
	sLim.MaxSize = Vector2.new(780, 180)
	sLim.Parent = sBar

	local sBarLayout = Instance.new("UIListLayout")
	sBarLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	sBarLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	sBarLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sBarLayout.Padding = UDim.new(0, 8)
	sBarLayout.Parent = sBar

	local sName = Instance.new("TextLabel")
	sName.LayoutOrder = 1
	sName.BackgroundTransparency = 1
	sName.Size = UDim2.new(1, 0, 0, 22)
	sName.Font = MONO
	sName.TextSize = 13
	sName.TextColor3 = PAPER
	sName.TextStrokeTransparency = 0.4
	sName.TextTruncate = Enum.TextTruncate.AtEnd
	sName.Text = "TEAMMATE FEED"
	sName.Parent = sBar
	spectateNameLbl = sName

	local sRow = Instance.new("Frame")
	sRow.LayoutOrder = 2
	sRow.BackgroundTransparency = 1
	sRow.Size = UDim2.fromScale(1, 0)
	sRow.AutomaticSize = Enum.AutomaticSize.Y
	sRow.Parent = sBar

	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	sLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	sLayout.Wraps = true
	sLayout.Padding = UDim.new(0, 8)
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Parent = sRow

	local function makeSpecBtn(
		text: string,
		width: number,
		layoutOrder: number,
		borderColor: Color3,
		onClick: () -> ()
	): (TextButton, UIStroke)
		local b = Instance.new("TextButton")
		b.LayoutOrder = layoutOrder
		b.Size = UDim2.fromOffset(width, 40)
		b.BackgroundColor3 = CHARCOAL
		b.BackgroundTransparency = 0.2
		b.BorderSizePixel = 0
		b.AutoButtonColor = false
		b.Font = MONO
		b.TextSize = 12
		b.TextColor3 = PAPER
		b.Text = text
		b.Parent = sRow
		local st = Instance.new("UIStroke")
		st.Color = borderColor
		st.Thickness = 1
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = b
		SoundManager.bindButton(b)
		b.Activated:Connect(onClick)
		return b, st
	end

	makeSpecBtn("< PREV [A]", 96, 1, TEAL_LINE, function()
		cycleSpectate(-1)
	end)

	local idxLbl = Instance.new("TextLabel")
	idxLbl.LayoutOrder = 2
	idxLbl.BackgroundTransparency = 1
	idxLbl.Size = UDim2.fromOffset(50, 40)
	idxLbl.Font = MONO
	idxLbl.TextSize = 12
	idxLbl.TextColor3 = MINT_MUTED
	idxLbl.Text = "1 / 1"
	idxLbl.Parent = sRow
	spectateIndexLbl = idxLbl

	makeSpecBtn("NEXT [D] >", 96, 3, TEAL_LINE, function()
		cycleSpectate(1)
	end)

	local peekBtn, peekSt = makeSpecBtn("CCTV PEEK [V]", 122, 4, TEAL_LINE, toggleFeedMode)
	peekBtn.Visible = false
	cctvPeekBtn = peekBtn
	cctvPeekStroke = peekSt

	local pingBtn, pingSt = makeSpecBtn("STATIC PING [Q]", 130, 5, AMBER, fireStaticPing)
	pingBtn.TextColor3 = AMBER
	pingBtn.Visible = false
	staticPingBtn = pingBtn
	staticPingStroke = pingSt

	local reinBtn, reinSt = makeSpecBtn("REINSTATE (2ND LIFE)", 168, 6, MINT, requestReinstatement)
	reinBtn.TextColor3 = MINT
	reinBtn.Visible = false
	reinstateBtn = reinBtn
	reinstateStroke = reinSt

	makeSpecBtn("ATRIUM", 84, 7, METAL_LINE, function()
		if remotes then
			remotes.ReturnToLobby:FireServer()
		end
	end)

	gui.Parent = playerGui
end

function DeathSpectateController.isActive(): boolean
	return activeMode ~= "None"
end

function DeathSpectateController.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	buildUi()

	remoteMap.PlayerCaptured.OnClientEvent:Connect(function(payload: Types.CaptureDeathPayload)
		playDeathSequence(payload)
	end)

	remoteMap.ModeChanged.OnClientEvent:Connect(function(mode: string)
		if mode == "Lobby" then
			stopAll()
		end
	end)

	local monSnap = getOptionalRemote(remoteMap, "MonetizationSnapshot")
	if monSnap then
		monSnap.OnClientEvent:Connect(function(payload: MonetizationSnapshotPayload)
			if type(payload) ~= "table" then
				return
			end
			if payload.hasOversightPass ~= nil then
				snapshotHasOversightPass = payload.hasOversightPass == true
			end
			if type(payload.reinstatementsUsed) == "number" then
				reinstatementsUsed = payload.reinstatementsUsed
			end
			if type(payload.maxReinstatements) == "number" then
				maxReinstatements = payload.maxReinstatements
			end
			if type(payload.reinstatementVouchers) == "number" then
				reinstatementVouchers = payload.reinstatementVouchers
			end
			updateSpectateActionButtons()
		end)
	end

	localPlayer:GetAttributeChangedSignal("HasOversightPass"):Connect(function()
		updateSpectateActionButtons()
	end)

	remoteMap.ShiftSnapshot.OnClientEvent:Connect(function(snapshot: Types.ShiftSnapshot)
		lastPhase = snapshot.phase
		if snapshot.mode == "Lobby" then
			lastTeamWiped = false
			if activeMode ~= "None" then
				stopAll()
			end
			return
		end
		if snapshot.selfState.alive and activeMode ~= "None" then
			local wasDeadInStory = snapshot.mode == "Story"
			stopAll()
			if wasDeadInStory then
				playUiCue("ReinstatementChime", "AlertChime", 0.9)
			end
			return
		end
		local curMode: string = activeMode
		if curMode == "Spectate" then
			if snapshot.phase == "Failed" or snapshot.phase == "Victory" then
				lastTeamWiped = snapshot.phase == "Failed"
				stopAll()
				return
			end
			-- Rebuild surviving teammate list from live snapshot roster (matched by unique EmployeeId attribute)
			local alivePlayers: { Types.SpectateTeammate } = {}
			for _, member in ipairs(snapshot.roster) do
				if not member.isAi and member.alive and not member.escaped then
					for _, plr in ipairs(Players:GetPlayers()) do
						if plr ~= localPlayer and plr:GetAttribute("EmployeeId") == member.employeeId then
							table.insert(alivePlayers, {
								userId = plr.UserId,
								displayName = plr.DisplayName,
								employeeId = member.employeeId,
							})
							break
						end
					end
				end
			end
			spectateList = alivePlayers
			if #spectateList == 0 then
				-- Wait for ShiftService to emit Victory or Failed cleanly instead of flashing defeat over extraction
				spectateList = {}
				if feedMode ~= "Cctv" and spectateBar then
					spectateBar.Visible = false
				end
			else
				refreshSpectateCamera()
			end
		elseif curMode == "DeathFilm" and snapshot.phase == "Failed" then
			-- Wait for film text to complete naturally before enabling action buttons
			lastTeamWiped = true
			return
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or activeMode ~= "Spectate" then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.A
			or input.KeyCode == Enum.KeyCode.Left
			or input.KeyCode == Enum.KeyCode.ButtonL1
		then
			cycleSpectate(-1)
		elseif
			input.KeyCode == Enum.KeyCode.D
			or input.KeyCode == Enum.KeyCode.Right
			or input.KeyCode == Enum.KeyCode.ButtonR1
		then
			cycleSpectate(1)
		elseif input.KeyCode == Enum.KeyCode.V then
			toggleFeedMode()
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonX then
			fireStaticPing()
		end
	end)
end

return DeathSpectateController
