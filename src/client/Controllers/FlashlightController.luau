--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))

local SoundManager = require("./SoundManager")

export type FlashlightRemoteMap = {
	FlashlightToggle: RemoteEvent,
	ModeChanged: RemoteEvent?,
}

type SkinVisual = {
	id: string,
	name: string,
	housingColor: Color3,
	housingMaterial: Enum.Material,
	trimColor: Color3,
	trimMaterial: Enum.Material,
	beamColor: Color3,
}

type TeammateRig = {
	player: Player,
	isOn: boolean,
	skinId: string,
	model: Model?,
	bodyPart: BasePart?,
	trimPart: BasePart?,
	lensPart: BasePart?,
	spotLight: SpotLight?,
	connections: { RBXScriptConnection },
}

-- Strictly identical optical stats across all skins (zero pay-to-win).
local SPOT_RANGE = 54
local SPOT_ANGLE = 46
local SPOT_BRIGHTNESS = 2.4
local FILL_RANGE = 10
local FILL_BRIGHTNESS = 0.35

local DEFAULT_TORCH_SKIN = "torch_standard_bakelite"
local LEVEL07_Y_THRESHOLD = -10
local TOGGLE_CLIENT_DEBOUNCE = 0.12

-- Institutional HUD palette (0px corners, 1px hairline borders).
local SURFACE_DARK = Color3.fromRGB(14, 22, 26)
local SURFACE_ELEVATED = Color3.fromRGB(20, 32, 38)
local TEXT_BRIGHT = Color3.fromRGB(248, 250, 252)
local TEXT_MUTED = Color3.fromRGB(165, 180, 188)
local BORDER_IDLE = Color3.fromRGB(68, 86, 92)
local ACCENT_MINT = Color3.fromRGB(Constants.PALETTE.Mint[1], Constants.PALETTE.Mint[2], Constants.PALETTE.Mint[3])

local SKIN_MATERIAL_PRESETS: {
	[string]: {
		housingMaterial: Enum.Material,
		trimColor: Color3,
		trimMaterial: Enum.Material,
		beamColor: Color3,
	},
} =
	{
		torch_standard_bakelite = {
			housingMaterial = Enum.Material.SmoothPlastic,
			trimColor = Color3.fromRGB(62, 74, 80),
			trimMaterial = Enum.Material.Metal,
			beamColor = Color3.fromRGB(255, 249, 238),
		},
		torch_brushed_steel = {
			housingMaterial = Enum.Material.Metal,
			trimColor = Color3.fromRGB(178, 190, 194),
			trimMaterial = Enum.Material.Metal,
			beamColor = Color3.fromRGB(242, 248, 255),
		},
		torch_phosphor_teal = {
			housingMaterial = Enum.Material.SmoothPlastic,
			trimColor = Color3.fromRGB(96, 178, 172),
			trimMaterial = Enum.Material.Metal,
			beamColor = Color3.fromRGB(236, 255, 250),
		},
		torch_audit_ivory = {
			housingMaterial = Enum.Material.SmoothPlastic,
			trimColor = Color3.fromRGB(140, 134, 120),
			trimMaterial = Enum.Material.Metal,
			beamColor = Color3.fromRGB(255, 251, 240),
		},
		torch_executive_walnut = {
			housingMaterial = Enum.Material.Wood,
			trimColor = Color3.fromRGB(192, 162, 92),
			trimMaterial = Enum.Material.Metal,
			beamColor = Color3.fromRGB(255, 246, 230),
		},
		torch_recall_amber = {
			housingMaterial = Enum.Material.Metal,
			trimColor = Color3.fromRGB(36, 40, 44),
			trimMaterial = Enum.Material.SmoothPlastic,
			beamColor = Color3.fromRGB(255, 243, 224),
		},
	}

local SKIN_VISUALS: { [string]: SkinVisual } = {}

local function rgbFromCatalog(tuple: { number }?): Color3
	if tuple and #tuple >= 3 then
		return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
	end
	return Color3.fromRGB(Constants.PALETTE.Ink[1], Constants.PALETTE.Ink[2], Constants.PALETTE.Ink[3])
end

for _, item in ipairs(MonetizationConfig.FLASHLIGHT_SKINS) do
	local preset = SKIN_MATERIAL_PRESETS[item.id] or SKIN_MATERIAL_PRESETS[DEFAULT_TORCH_SKIN]
	SKIN_VISUALS[item.id] = {
		id = item.id,
		name = item.name,
		housingColor = rgbFromCatalog(item.paletteRgb),
		housingMaterial = preset.housingMaterial,
		trimColor = preset.trimColor,
		trimMaterial = preset.trimMaterial,
		beamColor = preset.beamColor,
	}
end

local function resolveSkinVisual(skinId: unknown): SkinVisual
	if typeof(skinId) == "string" then
		local found = SKIN_VISUALS[skinId]
		if found then
			return found
		end
	end
	return SKIN_VISUALS[DEFAULT_TORCH_SKIN]
end

local FlashlightController = {}

local localPlayer = Players.LocalPlayer
local activeRemotes: FlashlightRemoteMap? = nil
local started = false

local localTorchOn = false
local localSkinId = DEFAULT_TORCH_SKIN
local lastToggleSentAt = 0

-- Local beam rig state
local localRigPart: Part? = nil
local localSpotLight: SpotLight? = nil
local localFillLight: PointLight? = nil
local smoothedRigCFrame: CFrame? = nil
local flickerPhase = 0

-- Teammate rigs keyed by Player
local teammateRigs: { [Player]: TeammateRig } = {}

-- UI references
local torchGui: ScreenGui? = nil
local toggleButton: TextButton? = nil
local buttonStroke: UIStroke? = nil
local statusIndicator: Frame? = nil
local statusLabel: TextLabel? = nil
local keyHintLabel: TextLabel? = nil

local function ensureTorchClickSound()
	if not SoundManager.SOUNDS.TorchClick then
		SoundManager.registerSound("TorchClick", {
			id = "rbxassetid://135388655505998",
			fallbackId = "rbxasset://sounds/switch.wav",
			bus = "UI",
			volume = 0.24,
			pitch = 1.18,
			pitchJitter = 0.05,
			spatial = false,
			minInterval = 0.08,
			maxDuration = 0.25,
		})
	end
end

local function playTorchClick()
	ensureTorchClickSound()
	pcall(function()
		SoundManager.playUI("TorchClick")
	end)
end

local function isLocalPlayerSuppressed(): boolean
	local camera = workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		return true
	end
	local char = localPlayer.Character
	if not char or not char.Parent then
		return true
	end
	if char:GetAttribute("DeadIsolated") == true then
		return true
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return true
	end
	return false
end

local function destroyLocalBeamRig()
	if localRigPart then
		localRigPart:Destroy()
		localRigPart = nil
	end
	localSpotLight = nil
	localFillLight = nil
	smoothedRigCFrame = nil
end

local function ensureLocalBeamRig()
	if localRigPart and localRigPart.Parent then
		return
	end
	destroyLocalBeamRig()

	local part = Instance.new("Part")
	part.Name = "AftershiftLocalTorchRig"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true

	local spot = Instance.new("SpotLight")
	spot.Name = "TorchBeam"
	spot.Face = Enum.NormalId.Front
	spot.Range = SPOT_RANGE
	spot.Angle = SPOT_ANGLE
	spot.Brightness = SPOT_BRIGHTNESS
	spot.Shadows = true
	spot.Enabled = false
	spot.Parent = part

	local fill = Instance.new("PointLight")
	fill.Name = "TorchFill"
	fill.Range = FILL_RANGE
	fill.Brightness = FILL_BRIGHTNESS
	fill.Shadows = false
	fill.Enabled = false
	fill.Parent = part

	part.Parent = workspace
	localRigPart = part
	localSpotLight = spot
	localFillLight = fill
end

local function applyLocalBeamSkin()
	local visual = resolveSkinVisual(localSkinId)
	if localSpotLight then
		localSpotLight.Color = visual.beamColor
		localSpotLight.Range = SPOT_RANGE
		localSpotLight.Angle = SPOT_ANGLE
	end
	if localFillLight then
		localFillLight.Color = visual.beamColor
		localFillLight.Range = FILL_RANGE
	end
end

local function updateHudVisuals()
	local suppressed = isLocalPlayerSuppressed()
	if torchGui then
		torchGui.Enabled = not suppressed
	end
	if not toggleButton or not buttonStroke or not statusIndicator or not statusLabel then
		return
	end

	local visual = resolveSkinVisual(localSkinId)
	if localTorchOn then
		toggleButton.BackgroundColor3 = SURFACE_ELEVATED
		buttonStroke.Color = if localSkinId == DEFAULT_TORCH_SKIN then ACCENT_MINT else visual.housingColor
		statusIndicator.BackgroundColor3 = ACCENT_MINT
		statusLabel.Text = "TORCH ON"
		statusLabel.TextColor3 = TEXT_BRIGHT
	else
		toggleButton.BackgroundColor3 = SURFACE_DARK
		buttonStroke.Color = BORDER_IDLE
		statusIndicator.BackgroundColor3 = Color3.fromRGB(58, 72, 78)
		statusLabel.Text = "TORCH OFF"
		statusLabel.TextColor3 = TEXT_MUTED
	end

	if keyHintLabel then
		if UserInputService.TouchEnabled then
			keyHintLabel.Text = "TAP"
		elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
			keyHintLabel.Text = "D-UP"
		else
			keyHintLabel.Text = "[F]"
		end
	end
end

local function buildTorchHud()
	if torchGui and torchGui.Parent then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("AftershiftTorchGui")
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftTorchGui"
	gui.DisplayOrder = 15
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local isTouch = UserInputService.TouchEnabled
	local btn = Instance.new("TextButton")
	btn.Name = "TorchToggleButton"
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Size = if isTouch then UDim2.fromOffset(124, 48) else UDim2.fromOffset(118, 44)
	btn.Position = if isTouch then UDim2.new(1, -32, 1, -128) else UDim2.new(1, -32, 1, -28)
	btn.BackgroundColor3 = SURFACE_DARK
	btn.BackgroundTransparency = 0.16
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Thickness = 1
	stroke.Color = BORDER_IDLE
	stroke.Transparency = 0.15
	stroke.Parent = btn

	local indicator = Instance.new("Frame")
	indicator.Name = "StatusIndicator"
	indicator.AnchorPoint = Vector2.new(0, 0.5)
	indicator.Size = UDim2.fromOffset(2, 22)
	indicator.Position = UDim2.new(0, 10, 0.5, 0)
	indicator.BackgroundColor3 = Color3.fromRGB(58, 72, 78)
	indicator.BorderSizePixel = 0
	indicator.Parent = btn

	local hint = Instance.new("TextLabel")
	hint.Name = "KeyHint"
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromOffset(24, 6)
	hint.Size = UDim2.new(1, -30, 0, 13)
	hint.Font = Enum.Font.Code
	hint.TextSize = 11
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextColor3 = TEXT_MUTED
	hint.Text = if isTouch then "TAP" else "[F]"
	hint.Parent = btn

	local status = Instance.new("TextLabel")
	status.Name = "StatusLabel"
	status.BackgroundTransparency = 1
	status.Position = UDim2.fromOffset(24, 20)
	status.Size = UDim2.new(1, -30, 0, 18)
	status.Font = Enum.Font.GothamBold
	status.TextSize = 12
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextColor3 = TEXT_MUTED
	status.Text = "TORCH OFF"
	status.Parent = btn

	btn.Activated:Connect(function()
		FlashlightController.toggle()
	end)

	gui.Parent = playerGui

	torchGui = gui
	toggleButton = btn
	buttonStroke = stroke
	statusIndicator = indicator
	statusLabel = status
	keyHintLabel = hint

	updateHudVisuals()
end

-- =============================================================================
-- Teammate Torch Housing & Beam Rendering
-- =============================================================================

local function destroyTeammateModel(rig: TeammateRig)
	if rig.model then
		rig.model:Destroy()
		rig.model = nil
	end
	rig.bodyPart = nil
	rig.trimPart = nil
	rig.lensPart = nil
	rig.spotLight = nil
end

local function updateTeammateRigAppearance(rig: TeammateRig)
	local visual = resolveSkinVisual(rig.skinId)
	local char = rig.player.Character
	local deadOrHidden = not char or not char.Parent or char:GetAttribute("DeadIsolated") == true
	local isVisibleOn = rig.isOn and not deadOrHidden

	if rig.bodyPart then
		rig.bodyPart.Color = visual.housingColor
		rig.bodyPart.Material = visual.housingMaterial
	end
	if rig.trimPart then
		rig.trimPart.Color = visual.trimColor
		rig.trimPart.Material = visual.trimMaterial
	end
	if rig.lensPart then
		if isVisibleOn then
			rig.lensPart.Color = visual.beamColor
			rig.lensPart.Material = Enum.Material.Neon
		else
			rig.lensPart.Color = Color3.fromRGB(36, 44, 48)
			rig.lensPart.Material = Enum.Material.SmoothPlastic
		end
	end
	if rig.spotLight then
		rig.spotLight.Color = visual.beamColor
		rig.spotLight.Range = SPOT_RANGE
		rig.spotLight.Angle = SPOT_ANGLE
		rig.spotLight.Brightness = SPOT_BRIGHTNESS
		rig.spotLight.Enabled = isVisibleOn
	end
end

local function findAttachPart(character: Model): BasePart?
	for _, name in ipairs({ "UpperTorso", "Torso", "Head", "HumanoidRootPart" }) do
		local found = character:FindFirstChild(name)
		if found and found:IsA("BasePart") then
			return found
		end
	end
	return nil
end

local function attachTeammateTorch(rig: TeammateRig, character: Model)
	destroyTeammateModel(rig)
	if not character.Parent then
		return
	end

	local attachPart = findAttachPart(character)
	if not attachPart then
		local waited = character:WaitForChild("HumanoidRootPart", 5)
		if waited and waited:IsA("BasePart") then
			attachPart = findAttachPart(character) or waited
		end
	end
	if not attachPart or not character.Parent or teammateRigs[rig.player] ~= rig then
		return
	end

	local model = Instance.new("Model")
	model.Name = "AftershiftTeammateTorch"

	local baseCFrame = attachPart.CFrame * CFrame.new(0.68, 0.14, -0.42)

	local body = Instance.new("Part")
	body.Name = "Housing"
	body.Shape = Enum.PartType.Cylinder
	body.Size = Vector3.new(0.82, 0.22, 0.22)
	body.CFrame = baseCFrame * CFrame.Angles(0, math.rad(90), 0)
	body.CanCollide = false
	body.CanTouch = false
	body.CanQuery = false
	body.CastShadow = false
	body.Massless = true
	body.Parent = model

	local trim = Instance.new("Part")
	trim.Name = "Bezel"
	trim.Shape = Enum.PartType.Cylinder
	trim.Size = Vector3.new(0.16, 0.28, 0.28)
	trim.CFrame = baseCFrame * CFrame.new(0, 0, -0.38) * CFrame.Angles(0, math.rad(90), 0)
	trim.CanCollide = false
	trim.CanTouch = false
	trim.CanQuery = false
	trim.CastShadow = false
	trim.Massless = true
	trim.Parent = model

	local lens = Instance.new("Part")
	lens.Name = "Lens"
	lens.Shape = Enum.PartType.Block
	lens.Size = Vector3.new(0.18, 0.18, 0.05)
	lens.CFrame = baseCFrame * CFrame.new(0, 0, -0.47)
	lens.CanCollide = false
	lens.CanTouch = false
	lens.CanQuery = false
	lens.CastShadow = false
	lens.Massless = true
	lens.Parent = model

	local spot = Instance.new("SpotLight")
	spot.Name = "TeammateBeam"
	spot.Face = Enum.NormalId.Front
	spot.Range = SPOT_RANGE
	spot.Angle = SPOT_ANGLE
	spot.Brightness = SPOT_BRIGHTNESS
	spot.Shadows = false
	spot.Enabled = false
	spot.Parent = lens

	local function weldTo(partA: BasePart, partB: BasePart)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = partA
		weld.Part1 = partB
		weld.Parent = partB
	end

	weldTo(attachPart, body)
	weldTo(body, trim)
	weldTo(body, lens)

	model.Parent = character

	rig.model = model
	rig.bodyPart = body
	rig.trimPart = trim
	rig.lensPart = lens
	rig.spotLight = spot

	updateTeammateRigAppearance(rig)
end

local function cleanupTeammate(player: Player)
	local rig = teammateRigs[player]
	if not rig then
		return
	end
	for _, conn in ipairs(rig.connections) do
		conn:Disconnect()
	end
	destroyTeammateModel(rig)
	teammateRigs[player] = nil
end

local function registerTeammate(player: Player)
	if player == localPlayer then
		return
	end
	cleanupTeammate(player)

	local initialOn = player:GetAttribute("FlashlightOn") == true
	local initialSkinAttr = player:GetAttribute("EquippedTorchSkin")
	local initialSkin = if typeof(initialSkinAttr) == "string" and SKIN_VISUALS[initialSkinAttr]
		then initialSkinAttr
		else DEFAULT_TORCH_SKIN

	local rig: TeammateRig = {
		player = player,
		isOn = initialOn,
		skinId = initialSkin,
		model = nil,
		bodyPart = nil,
		trimPart = nil,
		lensPart = nil,
		spotLight = nil,
		connections = {},
	}
	teammateRigs[player] = rig

	table.insert(
		rig.connections,
		player:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
			rig.isOn = player:GetAttribute("FlashlightOn") == true
			updateTeammateRigAppearance(rig)
		end)
	)

	table.insert(
		rig.connections,
		player:GetAttributeChangedSignal("EquippedTorchSkin"):Connect(function()
			local attr = player:GetAttribute("EquippedTorchSkin")
			rig.skinId = resolveSkinVisual(attr).id
			updateTeammateRigAppearance(rig)
		end)
	)

	table.insert(
		rig.connections,
		player.CharacterAdded:Connect(function(character: Model)
			task.spawn(attachTeammateTorch, rig, character)
		end)
	)

	table.insert(
		rig.connections,
		player.CharacterRemoving:Connect(function()
			destroyTeammateModel(rig)
		end)
	)

	if player.Character then
		task.spawn(attachTeammateTorch, rig, player.Character)
	end
end

-- =============================================================================
-- RenderStepped Update (Smooth Camera Sway + Atmospheric Flicker)
-- =============================================================================

local function computeAtmosphereMultiplier(dt: number): number
	local powerOutage = workspace:GetAttribute("PowerOutageActive") == true
	local inLevel07 = false
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and root.Position.Y < LEVEL07_Y_THRESHOLD then
		inLevel07 = true
	end

	if not powerOutage and not inLevel07 then
		return 1.0
	end

	-- Honor ReducedMotion: steady gentle dim instead of rapid flicker.
	if GuiService.ReducedMotionEnabled then
		return 0.86
	end

	flickerPhase += dt
	local waveA = math.sin(flickerPhase * 17.0)
	local waveB = math.sin(flickerPhase * 31.7 + 1.3)
	local waveC = math.sin(flickerPhase * 5.3)
	local dip = 0
	if waveA * waveB > 0.72 then
		dip = 0.22
	elseif waveC < -0.75 then
		dip = 0.08
	end
	return math.clamp(1.0 - dip - (waveB * 0.03), 0.74, 1.0)
end

local function onRenderStepped(dt: number)
	local suppressed = isLocalPlayerSuppressed()
	if torchGui then
		torchGui.Enabled = not suppressed
	end

	if not localTorchOn or suppressed then
		if localSpotLight then
			localSpotLight.Enabled = false
		end
		if localFillLight then
			localFillLight.Enabled = false
		end
		return
	end

	local camera = workspace.CurrentCamera
	if not camera then
		return
	end

	ensureLocalBeamRig()
	applyLocalBeamSkin()

	local targetCFrame = camera.CFrame * CFrame.new(0.45, -0.34, -0.5)
	local reducedMotion = GuiService.ReducedMotionEnabled
	if reducedMotion or not smoothedRigCFrame then
		smoothedRigCFrame = targetCFrame
	else
		local alpha = 1 - math.exp(-18 * math.min(dt, 0.1))
		smoothedRigCFrame = smoothedRigCFrame:Lerp(targetCFrame, alpha)
	end

	if localRigPart and smoothedRigCFrame then
		localRigPart.CFrame = smoothedRigCFrame
	end

	local mult = computeAtmosphereMultiplier(dt)
	if localSpotLight then
		localSpotLight.Brightness = SPOT_BRIGHTNESS * mult
		localSpotLight.Enabled = true
	end
	if localFillLight then
		localFillLight.Brightness = FILL_BRIGHTNESS * mult
		localFillLight.Enabled = true
	end
end

-- =============================================================================
-- Public API
-- =============================================================================

function FlashlightController.isOn(): boolean
	return localTorchOn
end

function FlashlightController.getEquippedSkinId(): string
	return localSkinId
end

function FlashlightController.toggle()
	if not activeRemotes then
		return
	end
	if isLocalPlayerSuppressed() then
		return
	end
	local now = os.clock()
	if now - lastToggleSentAt < TOGGLE_CLIENT_DEBOUNCE then
		return
	end
	lastToggleSentAt = now

	playTorchClick()
	activeRemotes.FlashlightToggle:FireServer(not localTorchOn)
end

function FlashlightController.start(remoteMap: FlashlightRemoteMap)
	if started then
		return
	end
	started = true
	activeRemotes = remoteMap

	ensureTorchClickSound()

	localTorchOn = localPlayer:GetAttribute("FlashlightOn") == true
	localSkinId = resolveSkinVisual(localPlayer:GetAttribute("EquippedTorchSkin")).id

	buildTorchHud()

	-- Local attribute sync
	localPlayer:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
		localTorchOn = localPlayer:GetAttribute("FlashlightOn") == true
		if not localTorchOn then
			if localSpotLight then
				localSpotLight.Enabled = false
			end
			if localFillLight then
				localFillLight.Enabled = false
			end
		end
		updateHudVisuals()
	end)

	localPlayer:GetAttributeChangedSignal("EquippedTorchSkin"):Connect(function()
		localSkinId = resolveSkinVisual(localPlayer:GetAttribute("EquippedTorchSkin")).id
		applyLocalBeamSkin()
		updateHudVisuals()
	end)

	localPlayer.CharacterRemoving:Connect(function()
		destroyLocalBeamRig()
		updateHudVisuals()
	end)

	localPlayer.CharacterAdded:Connect(function()
		smoothedRigCFrame = nil
		updateHudVisuals()
	end)

	-- Optional ModeChanged cleanup
	if remoteMap.ModeChanged then
		remoteMap.ModeChanged.OnClientEvent:Connect(function()
			destroyLocalBeamRig()
			updateHudVisuals()
		end)
	end

	-- Server authoritative broadcast
	remoteMap.FlashlightToggle.OnClientEvent:Connect(function(userId: number, isOn: boolean, skinId: string)
		if typeof(userId) ~= "number" or typeof(isOn) ~= "boolean" then
			return
		end
		local resolvedSkin = resolveSkinVisual(skinId).id

		if userId == localPlayer.UserId then
			localTorchOn = isOn
			localSkinId = resolvedSkin
			applyLocalBeamSkin()
			updateHudVisuals()
			return
		end

		local targetPlayer = Players:GetPlayerByUserId(userId)
		if not targetPlayer then
			return
		end
		local rig = teammateRigs[targetPlayer]
		if not rig then
			registerTeammate(targetPlayer)
			rig = teammateRigs[targetPlayer]
		end
		if rig then
			rig.isOn = isOn
			rig.skinId = resolvedSkin
			updateTeammateRigAppearance(rig)
		end
	end)

	-- Track teammates
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer then
			registerTeammate(player)
		end
	end
	Players.PlayerAdded:Connect(registerTeammate)
	Players.PlayerRemoving:Connect(cleanupTeammate)

	-- Input bindings: F key + Gamepad DPadUp
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if gameProcessedEvent then
			return
		end
		if UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.DPadUp then
			FlashlightController.toggle()
		end
	end)

	RunService.RenderStepped:Connect(onRenderStepped)
end

return FlashlightController
