--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local StoryData = require(Shared:WaitForChild("StoryData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerStateService = require("./PlayerStateService")
local ShiftService = require("./ShiftService")
local LobbyService = require("./LobbyService")

local buildFixture = require("./WatchFixtures")
local AccessSurveillanceService = {}

type DoorRecord = {
	instance: Instance,
	panel: BasePart,
	closedCFrame: CFrame,
	openOffset: Vector3,
	requiredClearance: number,
	department: string,
	isOpen: boolean,
	lockedDown: boolean,
	revision: number,
}

type HeadPartEntry = {
	part: BasePart,
	offset: CFrame,
}

type CameraRecord = {
	part: BasePart,
	baseCFrame: CFrame,
	headParts: { HeadPartEntry },
	losFilter: { Instance },
	ledPart: BasePart?,
	ledBaseColor: Color3,
	cameraId: string,
	department: string,
	range: number,
	cosHalfFov: number,
	sweepAngle: number,
	phaseOffset: number,
	currentYaw: number,
	currentPitch: number,
	manualPanRatio: number,
	loopedUntil: number,
	loopCooldownUntil: number,
	lastMotionAt: number,
	lastAlertAt: { [Player]: number },
}

type ConsoleRecord = {
	part: BasePart,
	consoleId: string,
}

type OperatorSession = {
	cameraId: string,
	consolePart: BasePart,
	consoleId: string,
}

local COLOR_LED_IDLE = Color3.fromHex("F3552D")
local COLOR_LED_LOOPED = Color3.fromHex("182831")
local COLOR_LED_VIEWED = Color3.fromHex("87FFE3")
local COLOR_LED_MOTION_HI = Color3.fromHex("FF3322")
local COLOR_LED_MOTION_LO = Color3.fromHex("6B1610")

local COLOR_SCREEN_IDLE = Color3.fromHex("CFE8E2")
local COLOR_SCREEN_WEAK = Color3.fromHex("C99B58")
local COLOR_SCREEN_VIEWED = Color3.fromHex("87FFE3")
local COLOR_SCREEN_MOTION = Color3.fromHex("F3552D")
local COLOR_SCREEN_LOOPED = Color3.fromHex("F3A331")

local MOTION_ACTIVE_WINDOW = 2.5
local WALL_SYNC_INTERVAL = 0.5
local MR_CRANE_SPOT_RANGE = 40
local NAV_RATE_SECONDS = 0.10
local CONTROL_RATE_SECONDS = 0.40

local doors: { DoorRecord } = {}
local cameras: { CameraRecord } = {}
local camerasById: { [string]: CameraRecord } = {}
local registeredCameraParts: { [BasePart]: boolean } = {}
local consoles: { ConsoleRecord } = {}
local registeredConsoleParts: { [BasePart]: boolean } = {}

local activeOperators: { [Player]: OperatorSession } = {}
local lastActionAt: { [Player]: { [string]: number } } = {}
local lastPingAt: { [Player]: number } = {}
local wallScreenLabels: { [string]: { TextLabel } } = {}
local wallScreenCachePopulated = false

local coworkerNameSet: { [string]: boolean } = {}
for _, spec in ipairs(StoryData.AI_COWORKERS) do
	coworkerNameSet[spec.name] = true
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function getPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function setDoorOpen(door: DoorRecord, open: boolean)
	if door.isOpen == open then
		return
	end
	door.revision += 1
	door.isOpen = open
	local target = if open then door.closedCFrame * CFrame.new(door.openOffset) else door.closedCFrame
	TweenService:Create(door.panel, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = target,
	}):Play()
	door.panel.CanCollide = not open
end

function AccessSurveillanceService.sealAllDoorsForLockdown(sealed: boolean)
	for _, door in ipairs(doors) do
		door.lockedDown = sealed and ShiftLogic.isLockdownBulkhead(tostring(door.instance:GetAttribute("DoorId")))
		if door.lockedDown then
			setDoorOpen(door, false)
		end
	end
end

function AccessSurveillanceService.triggerBriefDoorLock(duration: number)
	if #doors == 0 then
		return
	end
	local chosen = doors[math.random(1, #doors)]
	chosen.lockedDown = true
	setDoorOpen(chosen, false)
	task.delay(duration, function()
		if not ShiftService.isLockdownActive() then
			chosen.lockedDown = false
		end
	end)
end

local function deriveZoneLabel(pos: Vector3): string
	if pos.Y < -10 then
		return "07 RECALL"
	end
	if pos.Z > 100 then
		return "LOBBY"
	end
	if pos.Z <= -30 then
		return "LIFT / 06"
	end
	if pos.X < -10 and pos.Z < 0 then
		return "01 INDEX"
	end
	if pos.X < -10 and pos.Z >= 0 then
		return "02 AUDIT"
	end
	if pos.X > 10 and pos.Z < 0 then
		return "03 ASSAY"
	end
	if pos.X > 10 and pos.Z >= 0 then
		return "04 WATCH"
	end
	return "CORRIDOR"
end

local function getViewedCameraSet(): { [string]: boolean }
	local viewed: { [string]: boolean } = {}
	for _, session in pairs(activeOperators) do
		viewed[session.cameraId] = true
	end
	return viewed
end

local function buildCameraSnapshots(now: number, viewed: { [string]: boolean }): { Types.CctvCameraSnapshot }
	local list: { Types.CctvCameraSnapshot } = {}
	for _, cam in ipairs(cameras) do
		local loopRemaining = math.max(0, cam.loopedUntil - now)
		local cooldownRemaining = math.max(0, cam.loopCooldownUntil - now)
		local status: Types.CctvCameraStatus = "Online"
		if loopRemaining > 0 then
			status = "Looped"
		elseif viewed[cam.cameraId] then
			status = "Viewed"
		elseif now - cam.lastMotionAt < MOTION_ACTIVE_WINDOW then
			status = "Motion"
		end

		table.insert(list, {
			cameraId = cam.cameraId,
			department = cam.department,
			status = status,
			loopRemaining = loopRemaining,
			cooldownRemaining = cooldownRemaining,
			panRatio = cam.manualPanRatio,
			weakSignal = cam.cameraId == "CAM-08",
		})
	end
	return list
end

local function buildCctvRoster(): { Types.CctvRosterEntry }
	local roster: { Types.CctvRosterEntry } = {}
	local phase = ShiftService.getPhase()

	for _, rec in ipairs(PlayerStateService.getAll()) do
		if LobbyService.isPlayerInLobby(rec.player) then
			continue
		end
		local char = rec.player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local zone = if root then deriveZoneLabel(root.Position) else "OFFLINE"
		local status = "ACTIVE"
		if rec.escaped then
			status = "ESCAPED"
		elseif not rec.alive then
			status = "DOWN"
		elseif rec.posture == "Sprint" then
			status = "SPRINTING"
		elseif rec.posture == "Crouch" then
			status = "CROUCHED"
		end
		table.insert(roster, {
			name = rec.player.DisplayName,
			zone = zone,
			status = status,
			isAi = false,
		})
	end

	local npcFolder = workspace:FindFirstChild("AftershiftNPCs")
	if npcFolder then
		for _, child in ipairs(npcFolder:GetChildren()) do
			if child:IsA("Model") and coworkerNameSet[child.Name] then
				local root = (child:FindFirstChild("HumanoidRootPart") or child.PrimaryPart) :: BasePart?
				local hum = child:FindFirstChildOfClass("Humanoid")
				local zone = if root then deriveZoneLabel(root.Position) else "OFFLINE"
				local status = "ACTIVE"
				if hum and hum.Health <= 0 then
					status = "DOWN"
				elseif phase == "Victory" then
					status = "ESCAPED"
				end
				table.insert(roster, {
					name = child.Name,
					zone = zone,
					status = status,
					isAi = true,
				})
			end
		end
	end

	return roster
end

local function buildStatePayload(
	player: Player,
	session: OperatorSession,
	now: number,
	cameraSnapshots: { Types.CctvCameraSnapshot },
	roster: { Types.CctvRosterEntry }
): Types.CctvStatePayload
	local pingCooldownRemaining =
		math.max(0, (lastPingAt[player] or -math.huge) + Constants.CCTV.PingCooldownSeconds - now)
	return {
		active = true,
		consoleId = session.consoleId,
		selectedCameraId = session.cameraId,
		cameras = cameraSnapshots,
		roster = roster,
		pingCooldownRemaining = pingCooldownRemaining,
		serverTime = workspace:GetServerTimeNow(),
	}
end

local function pushStateToPlayer(remoteMap: Remotes.RemoteMap, player: Player, now: number)
	local session = activeOperators[player]
	if not session then
		remoteMap.CctvState:FireClient(player, { active = false })
		return
	end
	local viewed = getViewedCameraSet()
	local snapshots = buildCameraSnapshots(now, viewed)
	local roster = buildCctvRoster()
	remoteMap.CctvState:FireClient(player, buildStatePayload(player, session, now, snapshots, roster))
end

local function pushStateToAllOperators(remoteMap: Remotes.RemoteMap, now: number)
	if next(activeOperators) == nil then
		return
	end
	local viewed = getViewedCameraSet()
	local snapshots = buildCameraSnapshots(now, viewed)
	local roster = buildCctvRoster()
	for player, session in pairs(activeOperators) do
		remoteMap.CctvState:FireClient(player, buildStatePayload(player, session, now, snapshots, roster))
	end
end

local function exitCctv(remoteMap: Remotes.RemoteMap, player: Player)
	if activeOperators[player] == nil then
		remoteMap.CctvState:FireClient(player, { active = false })
		return
	end
	activeOperators[player] = nil
	remoteMap.CctvState:FireClient(player, { active = false })
end

local function canOperateConsole(player: Player, consolePart: BasePart, maxRange: number): boolean
	local rec = PlayerStateService.get(player)
	if not rec or not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(player) then
		return false
	end
	if not consolePart.Parent then
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	return (root.Position - consolePart.Position).Magnitude <= maxRange
end

local function findNearestConsole(player: Player, maxRange: number): ConsoleRecord?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local best: ConsoleRecord? = nil
	local bestDist = maxRange
	for _, entry in ipairs(consoles) do
		if entry.part.Parent then
			local dist = (root.Position - entry.part.Position).Magnitude
			if dist <= bestDist then
				bestDist = dist
				best = entry
			end
		end
	end
	return best
end

local function checkRateLimit(player: Player, actionClass: string, cooldown: number, now: number): boolean
	local buckets = lastActionAt[player]
	if not buckets then
		buckets = {}
		lastActionAt[player] = buckets
	end
	local prev = buckets[actionClass] or -math.huge
	if now - prev < cooldown then
		return false
	end
	buckets[actionClass] = now
	return true
end

local function enterCctv(remoteMap: Remotes.RemoteMap, player: Player, consolePart: BasePart, consoleId: string)
	if not canOperateConsole(player, consolePart, Constants.CCTV.ConsoleRange) then
		return
	end
	if #cameras == 0 then
		remoteMap.Notification:FireClient(player, "NO SURVEILLANCE FEEDS AVAILABLE", true)
		return
	end
	local existing = activeOperators[player]
	local defaultCamId = if existing and camerasById[existing.cameraId] then existing.cameraId else cameras[1].cameraId

	activeOperators[player] = {
		cameraId = defaultCamId,
		consolePart = consolePart,
		consoleId = consoleId,
	}
	pushStateToPlayer(remoteMap, player, os.clock())
end

local function scanWallScreenLabels()
	table.clear(wallScreenLabels)
	local found = 0

	local function collectFrom(container: Instance)
		for _, desc in ipairs(container:GetDescendants()) do
			if desc:IsA("TextLabel") then
				local camNum = desc.Text:match("^CAM%s+(%d%d)")
				if camNum then
					local list = wallScreenLabels[camNum]
					if not list then
						list = {}
						wallScreenLabels[camNum] = list
					end
					table.insert(list, desc)
					found += 1
				end
			end
		end
	end

	local aftershift = workspace:FindFirstChild("AFTERSHIFT")
	if aftershift then
		for _, child in ipairs(aftershift:GetChildren()) do
			if child.Name == "Surveillance" or child.Name:match("^Surveillance ") then
				collectFrom(child)
			end
		end
	end

	if found == 0 then
		for _, child in ipairs(workspace:GetChildren()) do
			if child.Name == "Surveillance" or child.Name:match("^Surveillance ") then
				collectFrom(child)
			end
		end
	end

	wallScreenCachePopulated = found > 0
end

local function syncWallScreens(now: number, viewed: { [string]: boolean })
	if not wallScreenCachePopulated then
		scanWallScreenLabels()
	end
	if not wallScreenCachePopulated then
		return
	end

	for _, cam in ipairs(cameras) do
		local camNum = cam.cameraId:match("(%d%d)$")
		local labels = if camNum then wallScreenLabels[camNum] else nil
		if not labels then
			continue
		end

		local loopRemaining = math.max(0, cam.loopedUntil - now)
		local displayText: string
		local displayColor: Color3

		if loopRemaining > 0 then
			displayText = string.format("CAM %s\nLOOPED %ds", camNum :: string, math.ceil(loopRemaining))
			displayColor = COLOR_SCREEN_LOOPED
		elseif viewed[cam.cameraId] then
			displayText = string.format("CAM %s\nVIEWED", camNum :: string)
			displayColor = COLOR_SCREEN_VIEWED
		elseif now - cam.lastMotionAt < MOTION_ACTIVE_WINDOW then
			displayText = string.format("CAM %s\nMOTION", camNum :: string)
			displayColor = COLOR_SCREEN_MOTION
		elseif cam.cameraId == "CAM-08" then
			displayText = string.format("CAM %s\nWEAK SIGNAL", camNum :: string)
			displayColor = COLOR_SCREEN_WEAK
		else
			displayText = string.format("CAM %s\nONLINE", camNum :: string)
			displayColor = COLOR_SCREEN_IDLE
		end

		for _, label in ipairs(labels) do
			if label.Parent then
				label.Text = displayText
				label.TextColor3 = displayColor
			end
		end
	end
end

function AccessSurveillanceService.start(remoteMap: Remotes.RemoteMap)
	ShiftService.onPhaseChanged(function(newPhase)
		if newPhase == "Lockdown" then
			AccessSurveillanceService.sealAllDoorsForLockdown(true)
		elseif newPhase == "Escape" or newPhase == "ClockIn" then
			AccessSurveillanceService.sealAllDoorsForLockdown(false)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		activeOperators[player] = nil
		lastActionAt[player] = nil
		lastPingAt[player] = nil
		for _, cam in ipairs(cameras) do
			cam.lastAlertAt[player] = nil
		end
	end)

	-- Bind Doors
	local function registerDoor(inst: Instance)
		local panel = getPart(inst)
		if not panel then
			return
		end
		local required = 1
		local dept = tostring(inst:GetAttribute("Department") or "ANNEX 06")
		local offsetAttr = inst:GetAttribute("OpenOffset")
		local openOffset = if typeof(offsetAttr) == "Vector3" then offsetAttr else Vector3.new(0, 8.5, 0)

		local doorRec: DoorRecord = {
			instance = inst,
			panel = panel,
			closedCFrame = panel.CFrame,
			openOffset = openOffset,
			requiredClearance = required,
			department = dept,
			isOpen = false,
			lockedDown = false,
			revision = 0,
		}
		table.insert(doors, doorRec)

		local prompt: ProximityPrompt
		local existingPrompt = panel:FindFirstChildOfClass("ProximityPrompt")
		if existingPrompt then
			prompt = existingPrompt
		else
			local created = Instance.new("ProximityPrompt")
			created.ActionText = "Slide door"
			created.ObjectText = dept
			created.HoldDuration = 0.15
			created.MaxActivationDistance = 10
			created.RequiresLineOfSight = false
			created.Parent = panel
			prompt = created
		end

		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.Triggered:Connect(function(player: Player)
			local rec = PlayerStateService.get(player)
			local root = player.Character and player.Character.PrimaryPart
			if
				not rec
				or not rec.alive
				or rec.escaped
				or LobbyService.isPlayerInLobby(player)
				or not root
				or not prompt.Enabled
				or (root.Position - panel.Position).Magnitude > prompt.MaxActivationDistance + 1
			then
				return
			end
			if doorRec.lockedDown then
				remoteMap.Notification:FireClient(player, dept .. " SEALED — FACILITY LOCKDOWN ACTIVE", true)
				return
			end
			if not ShiftLogic.canAccessClearance(rec.clearance, doorRec.requiredClearance) then
				PlayerStateService.addSuspicion(
					player,
					Constants.SUSPICION.RestrictedDoorBump,
					string.format("ACCESS DENIED // L%d CLEARANCE REQUIRED FOR %s", doorRec.requiredClearance, dept),
					remoteMap
				)
				return
			end
			setDoorOpen(doorRec, not doorRec.isOpen)
			if doorRec.isOpen then
				local revision = doorRec.revision
				task.delay(6, function()
					if doorRec.revision == revision and doorRec.isOpen then
						setDoorOpen(doorRec, false)
					end
				end)
			end
		end)
	end

	CollectionService:GetInstanceAddedSignal(Constants.TAGS.Door):Connect(registerDoor)
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.Door)) do
		task.spawn(registerDoor, inst)
	end

	-- Bind Elevators (Entry / Escape)
	-- Bind CCTV Consoles
	local function registerConsole(inst: Instance)
		local part = getPart(inst)
		if not part or registeredConsoleParts[part] then
			return
		end
		registeredConsoleParts[part] = true
		buildFixture(part, true)
		local consoleId = tostring(inst:GetAttribute("ConsoleId") or string.format("CCTV-%02d", #consoles + 1))
		table.insert(consoles, {
			part = part,
			consoleId = consoleId,
		})

		local prompt: ProximityPrompt
		local existingPrompt = part:FindFirstChildOfClass("ProximityPrompt")
		if existingPrompt then
			prompt = existingPrompt
		else
			local created = Instance.new("ProximityPrompt")
			created.ActionText = "Operate CCTV"
			created.ObjectText = "04 WATCH — SURVEILLANCE"
			created.HoldDuration = 0.2
			created.MaxActivationDistance = 10
			created.RequiresLineOfSight = false
			created.Parent = part
			prompt = created
		end

		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.Triggered:Connect(function(player: Player)
			enterCctv(remoteMap, player, part, consoleId)
		end)
	end

	CollectionService:GetInstanceAddedSignal(Constants.TAGS.CctvConsole):Connect(registerConsole)
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.CctvConsole)) do
		task.spawn(registerConsole, inst)
	end

	-- Bind Security Cameras (with articulated head rigging)
	local function registerCamera(inst: Instance)
		local part = getPart(inst)
		if not part or registeredCameraParts[part] then
			return
		end
		registeredCameraParts[part] = true
		buildFixture(part, false)

		local baseCFrame = part.CFrame
		local headParts: { HeadPartEntry } = {}
		local ledPart: BasePart? = nil
		local ledBaseColor = COLOR_LED_IDLE

		local assemblyModel: Model? = nil
		if inst:IsA("Model") then
			assemblyModel = inst
		elseif part.Parent and part.Parent:IsA("Model") and part.Parent ~= workspace then
			local parentModel = part.Parent
			local descCount = 0
			for _, desc in ipairs(parentModel:GetDescendants()) do
				if desc:IsA("BasePart") then
					descCount += 1
				end
			end
			if
				descCount <= 16
				or parentModel.Name:match("Sentinel")
				or parentModel.Name:match("Cam")
				or parentModel.Name:match("Camera")
			then
				assemblyModel = parentModel
			end
		end

		if assemblyModel then
			for _, desc in ipairs(assemblyModel:GetDescendants()) do
				if desc:IsA("BasePart") then
					local isStem = desc.Name:match("^Fixed") or (desc.Size.Y > 1.5 and desc.Size.X < 0.5)
					if not isStem then
						table.insert(headParts, {
							part = desc,
							offset = baseCFrame:ToObjectSpace(desc.CFrame),
						})
						if desc.Material == Enum.Material.Neon and desc ~= part and not ledPart then
							ledPart = desc
						end
					end
				end
			end
		end

		if #headParts == 0 then
			table.insert(headParts, {
				part = part,
				offset = CFrame.identity,
			})
		end

		local losFilter: { Instance } = {}
		for _, entry in ipairs(headParts) do
			table.insert(losFilter, entry.part)
		end

		local fov = tonumber(inst:GetAttribute("FovDegrees")) or 65
		local cameraId = tostring(inst:GetAttribute("CameraId") or "CAM-01")
		local camRec: CameraRecord = {
			part = part,
			baseCFrame = baseCFrame,
			headParts = headParts,
			losFilter = losFilter,
			ledPart = ledPart,
			ledBaseColor = ledBaseColor,
			cameraId = cameraId,
			department = tostring(inst:GetAttribute("Department") or "CORRIDOR"),
			range = tonumber(inst:GetAttribute("Range")) or 36,
			cosHalfFov = math.cos(math.rad(fov * 0.5)),
			sweepAngle = math.rad(tonumber(inst:GetAttribute("SweepAngle")) or 38),
			phaseOffset = #cameras * 1.3,
			currentYaw = 0,
			currentPitch = 0,
			manualPanRatio = 0,
			loopedUntil = 0,
			loopCooldownUntil = 0,
			lastMotionAt = -math.huge,
			lastAlertAt = {},
		}
		table.insert(cameras, camRec)
		camerasById[cameraId] = camRec
		table.sort(cameras, function(a, b)
			return a.cameraId < b.cameraId
		end)
	end

	CollectionService:GetInstanceAddedSignal(Constants.TAGS.Camera):Connect(registerCamera)
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.Camera)) do
		task.spawn(registerCamera, inst)
	end

	-- Handle interactive CCTV actions (strict server authority)
	remoteMap.CctvAction.OnServerEvent:Connect(function(player: Player, rawPayload: unknown)
		if typeof(rawPayload) ~= "table" then
			return
		end
		local payload = rawPayload :: { [string]: unknown }
		local action = payload.action
		if typeof(action) ~= "string" then
			return
		end

		local now = os.clock()
		if action == "Enter" then
			if not checkRateLimit(player, "control", CONTROL_RATE_SECONDS, now) then
				return
			end
			local rec = PlayerStateService.get(player)
			if not rec or not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(player) then
				return
			end
			local nearest = findNearestConsole(player, Constants.CCTV.ConsoleRange)
			if not nearest then
				return
			end
			enterCctv(remoteMap, player, nearest.part, nearest.consoleId)
			return
		end

		if action == "Exit" then
			if not checkRateLimit(player, "control", CONTROL_RATE_SECONDS, now) then
				return
			end
			exitCctv(remoteMap, player)
			return
		end

		local session = activeOperators[player]
		if not session then
			return
		end
		if not canOperateConsole(player, session.consolePart, Constants.CCTV.MaxOperatorRange) then
			exitCctv(remoteMap, player)
			return
		end

		if action == "Select" then
			if not checkRateLimit(player, "nav", NAV_RATE_SECONDS, now) then
				return
			end
			local cameraId = payload.cameraId
			if typeof(cameraId) ~= "string" or not camerasById[cameraId] then
				return
			end
			session.cameraId = cameraId
			pushStateToPlayer(remoteMap, player, now)
			return
		end

		if action == "Pan" then
			if not checkRateLimit(player, "nav", NAV_RATE_SECONDS, now) then
				return
			end
			local panRatio = payload.panRatio
			if typeof(panRatio) ~= "number" or panRatio ~= panRatio or math.abs(panRatio) >= math.huge then
				return
			end
			local cam = camerasById[session.cameraId]
			if not cam then
				return
			end
			cam.manualPanRatio = math.clamp(panRatio, -1, 1)
			return
		end

		if action == "Loop" then
			if not checkRateLimit(player, "control", CONTROL_RATE_SECONDS, now) then
				return
			end
			local cam = camerasById[session.cameraId]
			if not cam then
				return
			end
			if now < cam.loopedUntil or now < cam.loopCooldownUntil then
				return
			end
			cam.loopedUntil = now + Constants.CCTV.LoopDurationSeconds
			cam.loopCooldownUntil = now + Constants.CCTV.LoopCooldownSeconds
			remoteMap.Notification:FireClient(
				player,
				string.format(
					"LOOP ACTIVE — %s (%s) BLINDED FOR %ds",
					cam.cameraId,
					cam.department,
					Constants.CCTV.LoopDurationSeconds
				),
				false
			)
			pushStateToAllOperators(remoteMap, now)
			return
		end

		if action == "Ping" then
			local prevPing = lastPingAt[player] or -math.huge
			if now < prevPing + Constants.CCTV.PingCooldownSeconds then
				return
			end
			local cam = camerasById[session.cameraId]
			if not cam or not cam.part.Parent then
				return
			end
			lastPingAt[player] = now

			local crane = workspace:FindFirstChild("MrCrane")
			local craneRoot = if crane and crane:IsA("Model")
				then (crane:FindFirstChild("HumanoidRootPart") or crane.PrimaryPart) :: BasePart?
				else nil
			local craneNearby = craneRoot ~= nil
				and (craneRoot.Position - cam.part.Position).Magnitude <= MR_CRANE_SPOT_RANGE

			local message = if craneNearby
				then string.format("MR. CRANE SPOTTED ON %s (%s)!", cam.cameraId, cam.department)
				else string.format("CCTV PING — %s (%s) — WATCH YOUR CORNERS", cam.cameraId, cam.department)

			for _, rec in ipairs(PlayerStateService.getAll()) do
				if not LobbyService.isPlayerInLobby(rec.player) then
					remoteMap.Notification:FireClient(rec.player, message, true)
				end
			end
			pushStateToPlayer(remoteMap, player, now)
			return
		end
	end)

	-- Sweep cameras (every frame), detect & validate operators (5 Hz), sync wall screens & push state (2 Hz)
	local detectAccum = 0
	local wallSyncAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local t = os.clock()
		local viewed = getViewedCameraSet()
		local lerpAlpha = math.clamp(dt * 8, 0, 1)
		local returnAlpha = math.clamp(dt * 2, 0, 1)

		for _, cam in ipairs(cameras) do
			if not cam.part.Parent then
				continue
			end
			local isLooped = t < cam.loopedUntil
			local isViewed = viewed[cam.cameraId] == true
			local isMotion = not isLooped and (t - cam.lastMotionAt < MOTION_ACTIVE_WINDOW)

			if isLooped then
				cam.currentPitch += (math.rad(-22) - cam.currentPitch) * lerpAlpha
			elseif isViewed then
				local targetYaw = cam.manualPanRatio * cam.sweepAngle
				cam.currentYaw += (targetYaw - cam.currentYaw) * lerpAlpha
				cam.currentPitch += (0 - cam.currentPitch) * lerpAlpha
			else
				local autoYaw = math.sin(t * 0.65 + cam.phaseOffset) * cam.sweepAngle
				cam.manualPanRatio += (0 - cam.manualPanRatio) * returnAlpha
				cam.currentYaw += (autoYaw - cam.currentYaw) * lerpAlpha
				cam.currentPitch += (0 - cam.currentPitch) * lerpAlpha
			end

			local headCFrame = cam.baseCFrame
				* CFrame.Angles(0, cam.currentYaw, 0)
				* CFrame.Angles(cam.currentPitch, 0, 0)
			for _, entry in ipairs(cam.headParts) do
				if entry.part.Parent then
					entry.part.CFrame = headCFrame * entry.offset
				end
			end

			if cam.ledPart and cam.ledPart.Parent then
				if isLooped then
					cam.ledPart.Color = COLOR_LED_LOOPED
					cam.ledPart.Material = Enum.Material.SmoothPlastic
				elseif isViewed then
					cam.ledPart.Color = COLOR_LED_VIEWED
					cam.ledPart.Material = Enum.Material.Neon
				elseif isMotion then
					cam.ledPart.Color = if math.sin(t * 14) > 0 then COLOR_LED_MOTION_HI else COLOR_LED_MOTION_LO
					cam.ledPart.Material = Enum.Material.Neon
				else
					cam.ledPart.Color = cam.ledBaseColor
					cam.ledPart.Material = Enum.Material.Neon
				end
			end
		end

		detectAccum += dt
		wallSyncAccum += dt

		if detectAccum >= 0.2 then
			local stepDt = detectAccum
			detectAccum = 0

			-- Auto-exit invalid or out-of-range operators
			for player, session in pairs(activeOperators) do
				if
					player.Parent ~= Players
					or not canOperateConsole(player, session.consolePart, Constants.CCTV.MaxOperatorRange)
				then
					exitCctv(remoteMap, player)
				end
			end

			local phase = ShiftService.getPhase()
			if phase ~= "Lobby" and phase ~= "ClockIn" and phase ~= "Victory" and phase ~= "Failed" then
				for _, cam in ipairs(cameras) do
					if not cam.part.Parent or t < cam.loopedUntil then
						continue
					end
					local origin = cam.part.Position
					local look = cam.part.CFrame.LookVector

					for _, rec in ipairs(PlayerStateService.getAll()) do
						if not rec.alive or rec.escaped then
							continue
						end
						local char = rec.player.Character
						local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
						if not char or not root then
							continue
						end
						local offset = root.Position - origin
						local dist = offset.Magnitude
						if dist > cam.range or dist < 0.5 then
							continue
						end
						if look:Dot(offset.Unit) < cam.cosHalfFov then
							continue
						end

						-- Check line of sight
						losParams.FilterDescendantsInstances = cam.losFilter
						local hit = workspace:Raycast(origin, offset, losParams)
						if hit and hit.Instance:IsDescendantOf(char) then
							-- Violating corporate rules: sprinting, lockdown movement, or carrying dossier in corridor
							local suspiciousActivity = rec.posture == "Sprint"
								or ShiftService.isLockdownActive()
								or (rec.carryingDocument ~= nil and phase ~= "Routine")

							if suspiciousActivity then
								cam.lastMotionAt = t
								PlayerStateService.addSuspicion(
									rec.player,
									Constants.SUSPICION.CameraSightPerSecond * stepDt,
									nil,
									nil
								)
								local lastAlert = cam.lastAlertAt[rec.player] or 0
								if t - lastAlert >= 3.5 then
									cam.lastAlertAt[rec.player] = t
									remoteMap.SurveillanceAlert:FireClient(rec.player, cam.cameraId)
									PlayerStateService.emitNoise(root.Position, 65, rec.player)
								end
							end
						end
					end
				end
			end
		end

		if wallSyncAccum >= WALL_SYNC_INTERVAL then
			wallSyncAccum = 0
			local currentViewed = getViewedCameraSet()
			syncWallScreens(t, currentViewed)
			pushStateToAllOperators(remoteMap, t)
		end
	end)
end

function AccessSurveillanceService.viewing(p: Player): string?
	local current = activeOperators[p]
	return if current then current.cameraId else nil
end
return AccessSurveillanceService
