--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerController = {}

local localPlayer = Players.LocalPlayer
local remotes: Remotes.RemoteMap? = nil

local gameMode: Types.GameMode = "Lobby"
local cinematicActive = false
local cctvActive = false
local deathSpectateActive = false
local sprintHeld = false
local crouchToggled = false
local modalOpen = false
local currentPosture: Types.MovementPosture = "Walk"
local lastSentPosture: Types.MovementPosture? = nil
local serverStamina = Constants.MOVEMENT.MaxStamina
local bobTime = 0
local cameraKick = 0
local disruptionFovDelta = 0
local currentCameraOffsetY = Constants.MOVEMENT.StandCameraOffsetY
local mutedDiedSounds: { [Sound]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local diedSoundConns: { RBXScriptConnection } = {}

local function isDefaultDiedSound(inst: Instance): boolean
	if not inst:IsA("Sound") then
		return false
	end
	if inst.Name == "Died" then
		return true
	end
	return string.find(string.lower(inst.SoundId), "uuhhh%.mp3") ~= nil
end

local function silenceDiedSound(sound: Sound)
	if sound.IsPlaying then
		sound:Stop()
	end
	if sound.Volume ~= 0 then
		sound.Volume = 0
	end
	if sound.SoundId ~= "" then
		sound.SoundId = ""
	end
end

local function hookDiedSound(inst: Instance)
	if not isDefaultDiedSound(inst) then
		return
	end
	local sound = inst :: Sound
	silenceDiedSound(sound)
	if mutedDiedSounds[sound] then
		return
	end
	mutedDiedSounds[sound] = true

	local volConn = sound:GetPropertyChangedSignal("Volume"):Connect(function()
		if sound.Volume ~= 0 then
			sound.Volume = 0
		end
	end)
	local idConn = sound:GetPropertyChangedSignal("SoundId"):Connect(function()
		if sound.SoundId ~= "" then
			sound.SoundId = ""
		end
	end)
	local playConn = sound:GetPropertyChangedSignal("IsPlaying"):Connect(function()
		if sound.IsPlaying then
			sound:Stop()
		end
	end)
	sound.Destroying:Once(function()
		volConn:Disconnect()
		idConn:Disconnect()
		playConn:Disconnect()
		mutedDiedSounds[sound] = nil
	end)
end

local function clearDiedSoundWatchers()
	for _, conn in ipairs(diedSoundConns) do
		conn:Disconnect()
	end
	table.clear(diedSoundConns)
end

-- Suppresses Roblox's default RbxCharacterSounds "Died" (uuhhh.mp3) sound across spawns & late insertions.
local function suppressDefaultDiedSound(character: Model)
	clearDiedSoundWatchers()

	local function scanAndSilence(container: Instance)
		for _, desc in ipairs(container:GetDescendants()) do
			hookDiedSound(desc)
		end
	end

	local function watchRoot(root: Instance)
		for _, child in ipairs(root:GetChildren()) do
			hookDiedSound(child)
		end
		table.insert(diedSoundConns, root.ChildAdded:Connect(hookDiedSound))
	end

	local function watchHumanoid(humanoid: Humanoid)
		table.insert(
			diedSoundConns,
			humanoid.Died:Connect(function()
				scanAndSilence(character)
			end)
		)
	end

	scanAndSilence(character)

	local existingRoot = character:FindFirstChild("HumanoidRootPart")
	if existingRoot then
		watchRoot(existingRoot)
	end
	local existingHumanoid = character:FindFirstChildOfClass("Humanoid")
	if existingHumanoid then
		watchHumanoid(existingHumanoid)
	end

	table.insert(
		diedSoundConns,
		character.ChildAdded:Connect(function(child: Instance)
			hookDiedSound(child)
			if child.Name == "HumanoidRootPart" then
				watchRoot(child)
			elseif child:IsA("Humanoid") then
				watchHumanoid(child)
			end
		end)
	)
end

local function computeDesiredPosture(): Types.MovementPosture
	if gameMode == "Lobby" or modalOpen or cinematicActive or cctvActive or deathSpectateActive then
		return "Walk"
	end
	if crouchToggled then
		return "Crouch"
	end
	if sprintHeld and serverStamina > 2 then
		return "Sprint"
	end
	return "Walk"
end

local function pushPostureIfChanged()
	local desired = computeDesiredPosture()
	currentPosture = desired
	if desired ~= lastSentPosture and remotes then
		lastSentPosture = desired
		remotes.MovementState:FireServer(desired)
	end
end

local function applyCameraMode()
	if cinematicActive or cctvActive or deathSpectateActive then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		return
	end

	local camera = workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end

	if gameMode == "Lobby" then
		-- Third-person movement in the Recruitment Lobby so players see their Roblox avatar
		localPlayer.CameraMode = Enum.CameraMode.Classic
		localPlayer.CameraMaxZoomDistance = 16
		localPlayer.CameraMinZoomDistance = 8
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	elseif modalOpen then
		localPlayer.CameraMode = Enum.CameraMode.Classic
		localPlayer.CameraMinZoomDistance = 0.5
		localPlayer.CameraMaxZoomDistance = 0.5
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		-- First-person controller during Annex 06 story gameplay
		localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
		localPlayer.CameraMinZoomDistance = 0.5
		localPlayer.CameraMaxZoomDistance = 0.5
		UserInputService.MouseIconEnabled = false
	end
end

function PlayerController.setGameMode(mode: Types.GameMode)
	gameMode = mode
	if mode == "Lobby" then
		sprintHeld = false
		crouchToggled = false
	end
	applyCameraMode()
	pushPostureIfChanged()
end

function PlayerController.setCinematicActive(active: boolean)
	cinematicActive = active
	if active then
		sprintHeld = false
	end
	applyCameraMode()
	pushPostureIfChanged()
end

function PlayerController.setCctvActive(active: boolean)
	cctvActive = active
	if active then
		sprintHeld = false
	end
	applyCameraMode()
	pushPostureIfChanged()
end

function PlayerController.setDeathOrSpectateActive(active: boolean)
	deathSpectateActive = active
	if active then
		sprintHeld = false
		crouchToggled = false
	end
	applyCameraMode()
	pushPostureIfChanged()
end

function PlayerController.setModalOpen(isOpen: boolean)
	modalOpen = isOpen
	if isOpen then
		sprintHeld = false
	end
	applyCameraMode()
	pushPostureIfChanged()
end

function PlayerController.setServerStamina(stamina: number)
	serverStamina = stamina
	if stamina <= 1 and sprintHeld then
		sprintHeld = false
		pushPostureIfChanged()
	end
end

function PlayerController.triggerInteractionKick(strength: number?)
	if gameMode ~= "Story" then
		return
	end
	cameraKick = math.min(1, cameraKick + (strength or 0.45))
end

function PlayerController.setDisruptionFov(delta: number)
	disruptionFovDelta = delta
end

function PlayerController.toggleCrouch()
	if gameMode ~= "Story" then
		return
	end
	crouchToggled = not crouchToggled
	if crouchToggled then
		sprintHeld = false
	end
	pushPostureIfChanged()
end

function PlayerController.setSprint(active: boolean)
	if gameMode ~= "Story" then
		return
	end
	sprintHeld = active
	if active then
		crouchToggled = false
	end
	pushPostureIfChanged()
end

function PlayerController.getPosture(): Types.MovementPosture
	return currentPosture
end

function PlayerController.start(remoteMap: Remotes.RemoteMap)
	-- The default camera locks the pointer again each frame at first-person zoom.
	RunService:BindToRenderStep("AftershiftCursor", Enum.RenderPriority.Camera.Value + 1, function()
		if modalOpen or cinematicActive or cctvActive or deathSpectateActive then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end
	end)
	remotes = remoteMap
	applyCameraMode()

	remoteMap.ModeChanged.OnClientEvent:Connect(function(mode: string)
		PlayerController.setGameMode(mode)
	end)

	local existingCharacter = localPlayer.Character
	if existingCharacter then
		suppressDefaultDiedSound(existingCharacter)
	end

	localPlayer.CharacterAdded:Connect(function(character: Model)
		crouchToggled = false
		sprintHeld = false
		lastSentPosture = nil
		suppressDefaultDiedSound(character)
		applyCameraMode()
		pushPostureIfChanged()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if
			gameProcessed
			or modalOpen
			or cinematicActive
			or cctvActive
			or deathSpectateActive
			or gameMode ~= "Story"
		then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			PlayerController.setSprint(true)
		elseif
			input.KeyCode == Enum.KeyCode.C
			or input.KeyCode == Enum.KeyCode.LeftControl
			or input.KeyCode == Enum.KeyCode.ButtonB
		then
			PlayerController.toggleCrouch()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			PlayerController.setSprint(false)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		if cinematicActive or cctvActive or deathSpectateActive or gameMode ~= "Story" then
			return
		end
		local character = localPlayer.Character
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not humanoid or not root then
			return
		end

		local targetY = if currentPosture == "Crouch"
			then Constants.MOVEMENT.CrouchCameraOffsetY
			else Constants.MOVEMENT.StandCameraOffsetY
		currentCameraOffsetY += (targetY - currentCameraOffsetY) * math.min(1, dt * 10)

		local horizontalSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
		local bobOffsetY = 0
		local bobOffsetX = 0
		if horizontalSpeed > 1.2 and humanoid.FloorMaterial ~= Enum.Material.Air then
			local freq = if currentPosture == "Sprint" then 11 else (if currentPosture == "Crouch" then 5 else 7.5)
			local amp = if currentPosture == "Sprint" then 0.14 else (if currentPosture == "Crouch" then 0.04 else 0.08)
			bobTime += dt * freq
			bobOffsetY = math.sin(bobTime) * amp
			bobOffsetX = math.cos(bobTime * 0.5) * amp * 0.45
		else
			bobTime += dt * 1.4
			bobOffsetY = math.sin(bobTime) * 0.015
		end

		cameraKick = math.max(0, cameraKick - dt * 3.5)
		local kickY = math.sin(cameraKick * math.pi) * 0.12

		humanoid.CameraOffset = Vector3.new(bobOffsetX, currentCameraOffsetY + bobOffsetY - kickY, 0)

		local camera = workspace.CurrentCamera
		if camera then
			local baseFov = if currentPosture == "Sprint" and horizontalSpeed > 8 then 76 else 70
			local targetFov = math.clamp(baseFov + disruptionFovDelta, 58, 86)
			camera.FieldOfView += (targetFov - camera.FieldOfView) * math.min(1, dt * 6)
		end
	end)
end

return PlayerController
