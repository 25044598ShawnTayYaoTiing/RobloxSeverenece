--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local ShiftLogic = require(Shared:WaitForChild("ShiftLogic"))
local Validate = require(Shared:WaitForChild("Validate"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local LobbyService = require("./LobbyService")

export type PlayerRecord = {
	player: Player,
	slot: number,
	employeeId: string,
	clearance: number,
	suspicion: number,
	stamina: number,
	exhausted: boolean,
	lastSprintTime: number,
	posture: Types.MovementPosture,
	alive: boolean,
	deathProcessed: boolean,
	clockedIn: boolean,
	escaped: boolean,
	carryingDocument: string?,
	disrupted: boolean,
	disruptedUntil: number,
	evidenceCount: number,
	resolvedEvidenceIds: { [string]: boolean },
}

local PlayerStateService = {}

local records: { [Player]: PlayerRecord } = {}
local nextSlot = 1
local noiseCallback: ((position: Vector3, radius: number, sourcePlayer: Player?) -> ())? = nil
local stateChangedCallback: (() -> ())? = nil
local captureDeathCallback: ((player: Player, killerPos: Vector3?, killerLook: Vector3?) -> ())? = nil

local allowMovementRemote, clearMovementRate = Validate.newRateLimiter(12, 1)

function PlayerStateService.setNoiseCallback(cb: (position: Vector3, radius: number, sourcePlayer: Player?) -> ())
	noiseCallback = cb
end

function PlayerStateService.setStateChangedCallback(cb: () -> ())
	stateChangedCallback = cb
end

function PlayerStateService.setCaptureDeathCallback(cb: (
	player: Player,
	killerPos: Vector3?,
	killerLook: Vector3?
) -> ())
	captureDeathCallback = cb
end

local function isolateDeadCharacter(character: Model)
	character:SetAttribute("DeadIsolated", true)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	end
	if root then
		root.Anchored = true
		character:PivotTo(CFrame.new(0, Constants.DEATH.HiddenVoidY, 0))
	end
end

local function releaseCharacterFromIsolation(character: Model, targetWalkSpeed: number?)
	character:SetAttribute("DeadIsolated", false)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = false
	end
	if humanoid then
		humanoid.WalkSpeed = targetWalkSpeed or Constants.MOVEMENT.WalkSpeed
		humanoid.JumpPower = 50
	end
end

function PlayerStateService.triggerCaptureDeath(player: Player, attackerRoot: BasePart?)
	local rec = records[player]
	if not rec or not rec.alive or rec.escaped or rec.deathProcessed then
		return
	end
	rec.deathProcessed = true
	rec.alive = false
	rec.carryingDocument = nil
	rec.posture = "Walk"

	local killerPos = if attackerRoot then attackerRoot.Position else nil
	local killerLook = if attackerRoot then attackerRoot.CFrame.LookVector else nil

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hum then
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	end
	if root then
		root.Anchored = true
	end

	if captureDeathCallback then
		captureDeathCallback(player, killerPos, killerLook)
	end
	if stateChangedCallback then
		stateChangedCallback()
	end
	-- Apply lethal humanoid state after firing cinematic snapshot so client captures frame cleanly
	if hum and hum.Health > 0 then
		task.delay(0.15, function()
			if hum.Parent and hum.Health > 0 and not rec.alive then
				hum.Health = 0
			end
		end)
	end
end

function PlayerStateService.emitNoise(position: Vector3, radius: number, sourcePlayer: Player?)
	if noiseCallback then
		noiseCallback(position, radius, sourcePlayer)
	end
end

function PlayerStateService.get(player: Player): PlayerRecord?
	return records[player]
end

function PlayerStateService.getAll(): { PlayerRecord }
	local list: { PlayerRecord } = {}
	for _, rec in pairs(records) do
		table.insert(list, rec)
	end
	table.sort(list, function(a, b)
		return a.slot < b.slot
	end)
	return list
end

function PlayerStateService.addSuspicion(
	player: Player,
	amount: number,
	notifyReason: string?,
	remoteMap: Remotes.RemoteMap?
)
	local rec = records[player]
	if not rec or not rec.alive or rec.escaped then
		return
	end
	rec.suspicion = ShiftLogic.updateSuspicion(rec.suspicion, amount, 0)
	if notifyReason and remoteMap then
		remoteMap.Notification:FireClient(player, notifyReason, true)
	end
	if rec.suspicion >= Constants.SUSPICION.ProctorSummonThreshold then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			PlayerStateService.emitNoise(root.Position, 80, player)
		end
	end
	if stateChangedCallback then
		stateChangedCallback()
	end
end

function PlayerStateService.grantClearance(player: Player, level: number): boolean
	local rec = records[player]
	if not rec then
		return false
	end
	if level > rec.clearance then
		rec.clearance = level
		player:SetAttribute("ClearanceLevel", level)
		if stateChangedCallback then
			stateChangedCallback()
		end
		return true
	end
	return false
end

function PlayerStateService.setClearanceExact(player: Player, level: number): boolean
	local rec = records[player]
	if not rec then
		return false
	end
	local clamped = math.clamp(math.floor(level), 1, 3)
	rec.clearance = clamped
	player:SetAttribute("ClearanceLevel", clamped)
	if stateChangedCallback then
		stateChangedCallback()
	end
	return true
end

function PlayerStateService.releaseCharacter(player: Player)
	local rec = records[player]
	if rec then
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
	end
	local char = player.Character
	if char then
		releaseCharacterFromIsolation(char, Constants.MOVEMENT.LobbyWalkSpeed)
	end
end

function PlayerStateService.reinstateInShift(player: Player, spawnCFrame: CFrame): boolean
	local rec = records[player]
	if not rec or rec.escaped then
		return false
	end
	rec.alive = true
	rec.deathProcessed = false
	rec.suspicion = 0
	rec.stamina = Constants.MOVEMENT.MaxStamina
	rec.exhausted = false
	rec.posture = "Walk"
	rec.disrupted = false
	rec.disruptedUntil = 0
	rec.carryingDocument = nil

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not humanoid or humanoid.Health <= 0 then
		player:LoadCharacterAsync()
		char = player.Character
		humanoid = char and char:FindFirstChildOfClass("Humanoid")
	end
	if not char then
		return false
	end
	releaseCharacterFromIsolation(char, Constants.MOVEMENT.WalkSpeed)
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
		humanoid.WalkSpeed = Constants.MOVEMENT.WalkSpeed
		humanoid.JumpPower = 50
	end
	char:PivotTo(spawnCFrame)
	if stateChangedCallback then
		stateChangedCallback()
	end
	return true
end

function PlayerStateService.resetAllForNewShift(spawnCFrame: CFrame?, inLobby: (Player) -> boolean)
	for _, rec in pairs(records) do
		if inLobby(rec.player) then
			continue
		end
		rec.clearance = 1
		rec.suspicion = 0
		rec.stamina = Constants.MOVEMENT.MaxStamina
		rec.exhausted = false
		rec.posture = "Walk"
		rec.alive = true
		rec.deathProcessed = false
		rec.clockedIn = false
		rec.escaped = false
		rec.carryingDocument = nil
		rec.disrupted = false
		rec.disruptedUntil = 0
		rec.evidenceCount = 0
		table.clear(rec.resolvedEvidenceIds)
		rec.player:SetAttribute("ClearanceLevel", 1)

		local char = rec.player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not humanoid or humanoid.Health <= 0 then
			rec.player:LoadCharacterAsync()
			local fresh = rec.player.Character
			if fresh and not inLobby(rec.player) then
				releaseCharacterFromIsolation(fresh)
				if spawnCFrame then
					fresh:PivotTo(spawnCFrame)
				end
			end
		else
			releaseCharacterFromIsolation(char)
			humanoid.Health = humanoid.MaxHealth
			humanoid.WalkSpeed = Constants.MOVEMENT.WalkSpeed
			if spawnCFrame then
				char:PivotTo(spawnCFrame)
			end
		end
	end
end

local function bindCharacter(player: Player, character: Model)
	local rec = records[player]
	if not rec then
		return
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.WalkSpeed = if LobbyService.isPlayerInLobby(player)
		then Constants.MOVEMENT.LobbyWalkSpeed
		else Constants.MOVEMENT.WalkSpeed
	-- An automatic respawn cannot re-enter an active round or bleed into the Recruitment Atrium.
	if not rec.alive then
		isolateDeadCharacter(character)
		task.defer(function()
			if not rec.alive and character.Parent then
				isolateDeadCharacter(character)
			end
		end)
	else
		character:SetAttribute("DeadIsolated", false)
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and root.Anchored then
			root.Anchored = false
		end
	end
	humanoid.Died:Connect(function()
		local current = records[player]
		if not current then
			return
		end
		if current.alive and not current.deathProcessed then
			current.deathProcessed = true
			current.alive = false
			current.carryingDocument = nil
			if captureDeathCallback then
				captureDeathCallback(player, nil, nil)
			end
		else
			current.alive = false
			current.carryingDocument = nil
		end
		if stateChangedCallback then
			stateChangedCallback()
		end
	end)
end

local function onPlayerAdded(player: Player)
	local slot = nextSlot
	nextSlot += 1
	local employeeId = string.format("M-%04d", 600 + slot)
	local rec: PlayerRecord = {
		player = player,
		slot = slot,
		employeeId = employeeId,
		clearance = 1,
		suspicion = 0,
		stamina = Constants.MOVEMENT.MaxStamina,
		exhausted = false,
		lastSprintTime = 0,
		posture = "Walk",
		alive = true,
		deathProcessed = false,
		clockedIn = false,
		escaped = false,
		carryingDocument = nil,
		disrupted = false,
		disruptedUntil = 0,
		evidenceCount = 0,
		resolvedEvidenceIds = {},
	}
	records[player] = rec
	player:SetAttribute("EmployeeId", employeeId)
	player:SetAttribute("ClearanceLevel", 1)

	if player.Character then
		task.spawn(bindCharacter, player, player.Character)
	end
	player.CharacterAdded:Connect(function(character)
		bindCharacter(player, character)
	end)

	if stateChangedCallback then
		stateChangedCallback()
	end
end

local function onPlayerRemoving(player: Player)
	records[player] = nil
	clearMovementRate(player)
	if stateChangedCallback then
		stateChangedCallback()
	end
end

function PlayerStateService.start(remoteMap: Remotes.RemoteMap)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	remoteMap.MovementState.OnServerEvent:Connect(function(player: Player, posture: unknown)
		if not allowMovementRemote(player) then
			return
		end
		local rec = records[player]
		if not rec or not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(player) then
			return
		end
		if posture ~= "Walk" and posture ~= "Sprint" and posture ~= "Crouch" then
			return
		end
		rec.posture = posture :: Types.MovementPosture
	end)

	local noiseAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		noiseAccum += dt
		local shouldEmitNoise = noiseAccum >= 0.45
		if shouldEmitNoise then
			noiseAccum = 0
		end

		for _, rec in pairs(records) do
			if rec.disrupted and now >= rec.disruptedUntil then
				rec.disrupted = false
			end
			if rec.suspicion > 0 then
				rec.suspicion = ShiftLogic.updateSuspicion(rec.suspicion, 0, dt)
			end

			local char = rec.player.Character
			local humanoid = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and root and rec.alive and not rec.escaped and not LobbyService.isPlayerInLobby(rec.player) then
				local horizSpeed =
					Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
				local isMoving = horizSpeed > 1.5

				local effectivePosture = rec.posture
				if effectivePosture == "Sprint" then
					if rec.exhausted or rec.stamina <= 0 then
						effectivePosture = "Walk"
						rec.exhausted = true
					elseif isMoving then
						rec.stamina = math.max(0, rec.stamina - Constants.MOVEMENT.SprintDrainPerSecond * dt)
						rec.lastSprintTime = now
						if rec.stamina <= 0 then
							rec.exhausted = true
							effectivePosture = "Walk"
						end
					end
				end

				if effectivePosture ~= "Sprint" or not isMoving then
					if now - rec.lastSprintTime >= Constants.MOVEMENT.StaminaRegenDelaySeconds then
						rec.stamina = math.min(
							Constants.MOVEMENT.MaxStamina,
							rec.stamina + Constants.MOVEMENT.StaminaRegenPerSecond * dt
						)
						if rec.exhausted and rec.stamina >= Constants.MOVEMENT.ExhaustedThreshold then
							rec.exhausted = false
						end
					end
				end

				local targetSpeed = Constants.MOVEMENT.WalkSpeed
				if effectivePosture == "Sprint" then
					targetSpeed = Constants.MOVEMENT.SprintSpeed
				elseif effectivePosture == "Crouch" then
					targetSpeed = Constants.MOVEMENT.CrouchSpeed
				end
				if math.abs(humanoid.WalkSpeed - targetSpeed) > 0.1 then
					humanoid.WalkSpeed = targetSpeed
				end

				if shouldEmitNoise and isMoving then
					local radius = Constants.MOVEMENT.WalkNoiseRadius
					if effectivePosture == "Sprint" then
						radius = Constants.MOVEMENT.SprintNoiseRadius
					elseif effectivePosture == "Crouch" then
						radius = Constants.MOVEMENT.CrouchNoiseRadius
					end
					PlayerStateService.emitNoise(root.Position, radius, rec.player)
				end
			end
		end
	end)
end

return PlayerStateService
