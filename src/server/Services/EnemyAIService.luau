--!strict

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local DeadAirAnchors = require(Shared:WaitForChild("DeadAirAnchors"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local StoryData = require(Shared:WaitForChild("StoryData"))

local PlayerStateService = require("./PlayerStateService")
local LobbyService = require("./LobbyService")
local ShiftService = require("./ShiftService")
local CharacterRigBuilder = require("./CharacterRigBuilder")
local NpcAnimator = require("./NpcAnimator")
local CraneBehavior = require("./CraneBehavior")

local EnemyAIService = {}

type EnemyState = "Dormant" | "Patrol" | "Investigate" | "Pursue" | "Search"

local enforcerModel: Model? = nil
local enforcerHumanoid: Humanoid? = nil
local enforcerRoot: BasePart? = nil
local activeRemoteMap: Remotes.RemoteMap? = nil
local lastDialogueAt = -math.huge
local investigateLineIdx = 0
local pursueLineIdx = 0

local DIALOGUE_COOLDOWN_SEC = 7.5
local INVESTIGATE_LINES = {
	"Associate, you are outside your assigned department.",
	"Please step into the corridor where I can see your badge.",
}
local PURSUE_LINES = {
	"Please return to your workstation immediately.",
	"Your outside self has already signed off on recalibration.",
	"Running is a compliance violation, associate.",
}

local state: EnemyState = "Dormant"
local patrolPoints: { Vector3 } = {}
local patrolIndex = 1
local investigateTarget: Vector3? = nil
local pursueTarget: Player? = nil
local lastKnownPosition: Vector3? = nil
local searchEndsAt = 0
local lastAttackAt = -math.huge
local detectionMeter = 0
local adminFrozen = false
local shiftStarted = false

function EnemyAIService.isAdminFrozen(): boolean
	return adminFrozen
end

function EnemyAIService.setAdminFrozen(frozen: boolean)
	adminFrozen = frozen
	if frozen then
		lastAttackAt = -math.huge
		pursueTarget = nil
		investigateTarget = nil
		detectionMeter = 0
		if enforcerHumanoid and enforcerRoot then
			enforcerHumanoid:MoveTo(enforcerRoot.Position)
		end
		local crane = workspace:FindFirstChild("MrCrane")
		local craneHum = if crane then crane:FindFirstChildOfClass("Humanoid") else nil
		local craneRoot = if crane then crane:FindFirstChild("HumanoidRootPart") else nil
		if craneHum and craneRoot and craneRoot:IsA("BasePart") and not craneRoot.Anchored then
			craneHum:MoveTo(craneRoot.Position)
		end
	end
end

local path = PathfindingService:CreatePath({
	AgentRadius = 2.2,
	AgentHeight = 6,
	AgentCanJump = false,
	AgentCanClimb = false,
	WaypointSpacing = 5,
})
local currentWaypoints: { PathWaypoint } = {}
local waypointIndex = 1
local lastPathComputeAt = 0
local computingPath = false

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function collectPatrolNodes()
	patrolIndex = 1
	table.clear(patrolPoints)
	local tagged = CollectionService:GetTagged(Constants.TAGS.PatrolNode)
	table.sort(tagged, function(a, b)
		local oa = tonumber(a:GetAttribute("Order")) or 0
		local ob = tonumber(b:GetAttribute("Order")) or 0
		return oa < ob
	end)
	for _, inst in ipairs(tagged) do
		if inst:IsA("BasePart") then
			table.insert(patrolPoints, inst.Position + Vector3.new(0, 2.5, 0))
		end
	end
	if #patrolPoints == 0 then
		patrolPoints = {
			Vector3.new(0, 4.6, -36),
			Vector3.new(0, 4.6, -18),
			Vector3.new(0, 4.6, 0),
			Vector3.new(0, 4.6, 20),
			Vector3.new(0, 4.6, 34),
		}
	end
end

local function emitSecurityLine(kind: "Investigate" | "Pursue", targetPlayer: Player?)
	local remoteMap = activeRemoteMap
	if not remoteMap then
		return
	end
	local now = os.clock()
	if now - lastDialogueAt < DIALOGUE_COOLDOWN_SEC then
		return
	end
	local text: string
	if kind == "Pursue" then
		pursueLineIdx = (pursueLineIdx % #PURSUE_LINES) + 1
		text = PURSUE_LINES[pursueLineIdx]
	else
		investigateLineIdx = (investigateLineIdx % #INVESTIGATE_LINES) + 1
		text = INVESTIGATE_LINES[investigateLineIdx]
	end
	local payload = {
		speaker = "Mr. Crane",
		role = "Floor Security",
		npcId = "security_enforcer",
		text = text,
		duration = 4.2,
		urgent = kind == "Pursue",
	}
	local sent = false
	if targetPlayer and not LobbyService.isPlayerInLobby(targetPlayer) then
		remoteMap.DialogueCue:FireClient(targetPlayer, payload)
		sent = true
	else
		for _, rec in ipairs(PlayerStateService.getAll()) do
			if not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(rec.player) then
				continue
			end
			remoteMap.DialogueCue:FireClient(rec.player, payload)
			sent = true
		end
	end
	if sent then
		lastDialogueAt = now
	end
end

local function spawnEnforcer(spawnPos: Vector3)
	if enforcerModel then
		if enforcerModel.Parent then
			enforcerModel:Destroy()
		end
	end

	local built = CharacterRigBuilder.buildSecurityEnforcerR6(spawnPos, workspace)
	-- Face +Z down the Annex 06 spine toward incoming associates
	built.model:PivotTo(CFrame.lookAt(spawnPos, Vector3.new(spawnPos.X, spawnPos.Y, spawnPos.Z + 20)))
	enforcerModel = built.model
	enforcerHumanoid = built.humanoid
	enforcerRoot = built.root

	NpcAnimator.setBaseMode(built.model, "SternIdle")
end

local function hasLineOfSight(fromPos: Vector3, targetPart: BasePart, targetChar: Model): boolean
	if not enforcerModel then
		return false
	end
	losParams.FilterDescendantsInstances = { enforcerModel }
	local hit = workspace:Raycast(fromPos, targetPart.Position - fromPos, losParams)
	return hit == nil or hit.Instance:IsDescendantOf(targetChar)
end

local function findVisiblePlayer(): (Player?, BasePart?)
	if not enforcerRoot then
		return nil, nil
	end
	local origin = enforcerRoot.Position + Vector3.new(0, 2, 0)
	local look = enforcerRoot.CFrame.LookVector
	local cosHalfFov = math.cos(math.rad(Constants.ENEMY.VisionFovDegrees * 0.5))

	local bestPlayer: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = Constants.ENEMY.VisionRange

	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(rec.player) then
			continue
		end
		local char = rec.player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or root.Position.Z > 100 or root.Position.Y < -10 then
			continue
		end
		local offset = root.Position - origin
		local dist = offset.Magnitude
		-- Crouching reduces effective detection range
		local effectiveMax = if rec.posture == "Crouch" then Constants.ENEMY.VisionRange * 0.7 else bestDist
		if dist < bestDist and dist < effectiveMax and dist > 0.5 then
			if look:Dot(offset.Unit) >= cosHalfFov or dist < 9 then
				if hasLineOfSight(origin, root, char :: Model) then
					bestDist = dist
					bestPlayer = rec.player
					bestRoot = root
				end
			end
		end
	end

	return bestPlayer, bestRoot
end

local function moveToward(goal: Vector3, hasDirectLos: boolean)
	if not enforcerHumanoid or not enforcerRoot then
		return
	end
	if hasDirectLos or (enforcerRoot.Position - goal).Magnitude < 12 then
		enforcerHumanoid:MoveTo(goal)
		return
	end

	local now = os.clock()
	if not computingPath and (now - lastPathComputeAt >= 0.85 or waypointIndex > #currentWaypoints) then
		computingPath = true
		lastPathComputeAt = now
		local startPos = enforcerRoot.Position
		local actor = enforcerRoot
		local requestedState = state
		task.spawn(function()
			local ok = pcall(function()
				path:ComputeAsync(startPos, goal)
			end)
			if actor ~= enforcerRoot or requestedState ~= state or adminFrozen then
				computingPath = false
				return
			end
			if ok and path.Status == Enum.PathStatus.Success then
				currentWaypoints = path:GetWaypoints()
				waypointIndex = 2
			else
				table.clear(currentWaypoints)
				waypointIndex = 1
				-- Skip blocked patrol waypoints (e.g. behind closed department doors)
				if state == "Patrol" and #patrolPoints > 1 then
					patrolIndex = (patrolIndex % #patrolPoints) + 1
				end
			end
			computingPath = false
		end)
	end

	if waypointIndex <= #currentWaypoints then
		local wp = currentWaypoints[waypointIndex]
		if (enforcerRoot.Position - wp.Position).Magnitude < 4.5 then
			waypointIndex += 1
		end
		if waypointIndex <= #currentWaypoints then
			enforcerHumanoid:MoveTo(currentWaypoints[waypointIndex].Position)
		else
			enforcerHumanoid:MoveTo(goal)
		end
	else
		enforcerHumanoid:MoveTo(goal)
	end
end

local function setState(newState: EnemyState)
	if state == newState then
		return
	end
	table.clear(currentWaypoints)
	waypointIndex = 1
	state = newState
	ShiftService.setEnemyStateLabel(newState)
	if enforcerHumanoid then
		local speedScale = ShiftService.getScaling().enemySpeedScale
		if newState == "Patrol" then
			enforcerHumanoid.WalkSpeed = Constants.ENEMY.PatrolSpeed * speedScale
		elseif newState == "Investigate" then
			enforcerHumanoid.WalkSpeed = Constants.ENEMY.InvestigateSpeed * speedScale
		elseif newState == "Pursue" then
			enforcerHumanoid.WalkSpeed = Constants.ENEMY.PursueSpeed * speedScale
		elseif newState == "Search" then
			enforcerHumanoid.WalkSpeed = Constants.ENEMY.SearchSpeed * speedScale
		end
	end
	if enforcerModel then
		if newState == "Pursue" then
			NpcAnimator.setBaseMode(enforcerModel, "ProctorPursue")
		elseif newState == "Dormant" then
			NpcAnimator.setBaseMode(enforcerModel, "SternIdle")
		else
			NpcAnimator.setBaseMode(enforcerModel, "ProctorPatrol")
		end
	end
end

local function strike(player: Player, character: Model, root: BasePart, attacker: BasePart, started: number)
	-- Resolve the hit at contact. A sprint, a closing door or a replacement
	-- character can invalidate the target during the windup.
	task.delay(0.42, function()
		if
			adminFrozen
			or started ~= lastAttackAt
			or attacker ~= enforcerRoot
			or not attacker.Parent
			or state == "Dormant"
		then
			return
		end
		local rec = PlayerStateService.get(player)
		if
			not rec
			or not rec.alive
			or rec.escaped
			or LobbyService.isPlayerInLobby(player)
			or player.Character ~= character
			or root.Parent ~= character
		then
			return
		end
		if (root.Position - attacker.Position).Magnitude > Constants.ENEMY.AttackRange then
			return
		end
		if not hasLineOfSight(attacker.Position + Vector3.new(0, 2, 0), root, character) then
			return
		end
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			if hum.Health - Constants.ENEMY.AttackDamage <= 0 then
				PlayerStateService.triggerCaptureDeath(player, attacker)
			else
				hum:TakeDamage(Constants.ENEMY.AttackDamage)
			end
		end
	end)
end

local function retireEnforcer()
	lastAttackAt = -math.huge
	pursueTarget = nil
	investigateTarget = nil
	lastKnownPosition = nil
	detectionMeter = 0
	searchEndsAt = 0
	setState("Dormant")
	if enforcerModel then
		enforcerModel:Destroy()
	end
	enforcerModel = nil
	enforcerRoot = nil
	enforcerHumanoid = nil
	losParams.FilterDescendantsInstances = {}
end

local function syncPhase(phase: string)
	workspace:SetAttribute("ProctorPhase", phase)
	if phase == "Anomalies" or phase == "Investigation" or phase == "Lockdown" or phase == "Escape" then
		if not enforcerModel then
			collectPatrolNodes()
			spawnEnforcer(Vector3.new(0, 4.6, -38))
			setState("Patrol")
		end
	else
		retireEnforcer()
	end
end

function EnemyAIService.start(remoteMap: Remotes.RemoteMap)
	activeRemoteMap = remoteMap
	if shiftStarted then
		return
	end
	shiftStarted = true
	syncPhase(ShiftService.getPhase())
	PlayerStateService.setNoiseCallback(function(position: Vector3, radius: number, sourcePlayer: Player?)
		local sourceKind = if sourcePlayer then (if radius >= 30 then "Sprint" else "Walk") else "MissionEvent"
		EnemyAIService.reportNoise(
			sourceKind,
			position,
			radius,
			false,
			if sourcePlayer then sourcePlayer.UserId else nil
		)
		if state == "Dormant" or state == "Pursue" or not enforcerRoot then
			return
		end
		if position.Z > 100 then
			return
		end
		local dist = (enforcerRoot.Position - position).Magnitude
		if dist <= radius * Constants.ENEMY.HearingMultiplier then
			investigateTarget = position
			local wasInvestigating = state == "Investigate"
			setState("Investigate")
			if not wasInvestigating then
				emitSecurityLine("Investigate", sourcePlayer)
			end
		end
	end)

	ShiftService.onPhaseChanged(syncPhase)
	ShiftService.onShiftReset(retireEnforcer)

	local thinkAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		thinkAccum += dt
		if thinkAccum < 0.2 then
			return
		end
		local stepDt = thinkAccum
		thinkAccum = 0

		if not enforcerRoot or not enforcerHumanoid or not enforcerModel or not enforcerModel.Parent then
			return
		end
		if adminFrozen then
			enforcerHumanoid:MoveTo(enforcerRoot.Position)
			return
		end

		-- Commit to the strike and leave time for the target to break line of sight.
		if os.clock() - lastAttackAt < Constants.ENEMY.AttackRecovery then
			enforcerHumanoid:MoveTo(enforcerRoot.Position)
			return
		end
		local seenPlayer, seenRoot = findVisiblePlayer()
		if seenPlayer and seenRoot then
			local dist = (seenRoot.Position - enforcerRoot.Position).Magnitude
			local detScale = ShiftService.getScaling().enemyDetectionScale
			local gainRate = Constants.ENEMY.DetectionGainPerSecond * detScale * (if dist < 16 then 2.2 else 1.0)
			detectionMeter = math.min(1, detectionMeter + gainRate * stepDt)
			lastKnownPosition = seenRoot.Position
			if detectionMeter >= 0.65 or state == "Pursue" then
				local wasPursuing = state == "Pursue"
				pursueTarget = seenPlayer
				setState("Pursue")
				if not wasPursuing then
					emitSecurityLine("Pursue", seenPlayer)
				end
			end
		else
			detectionMeter = math.max(0, detectionMeter - Constants.ENEMY.DetectionDecayPerSecond * stepDt)
		end

		if state == "Patrol" then
			if #patrolPoints > 0 then
				local targetPoint = patrolPoints[patrolIndex]
				if (enforcerRoot.Position - targetPoint).Magnitude < 5 then
					patrolIndex = (patrolIndex % #patrolPoints) + 1
					targetPoint = patrolPoints[patrolIndex]
				end
				moveToward(targetPoint, false)
			end
		elseif state == "Investigate" then
			if investigateTarget then
				moveToward(investigateTarget, false)
				if (enforcerRoot.Position - investigateTarget).Magnitude < 5.5 then
					investigateTarget = nil
					searchEndsAt = os.clock() + 4.5
					setState("Search")
				end
			else
				setState("Patrol")
			end
		elseif state == "Pursue" then
			local targetRec = if pursueTarget then PlayerStateService.get(pursueTarget) else nil
			local targetChar = if pursueTarget then pursueTarget.Character else nil
			local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				not pursueTarget
				or LobbyService.isPlayerInLobby(pursueTarget)
				or not targetRec
				or not targetRec.alive
				or targetRec.escaped
				or not targetRoot
			then
				pursueTarget = nil
				searchEndsAt = os.clock() + Constants.ENEMY.SearchDurationSeconds
				setState("Search")
				return
			end

			local los = hasLineOfSight(enforcerRoot.Position + Vector3.new(0, 2, 0), targetRoot, targetChar :: Model)
			if los then
				lastKnownPosition = targetRoot.Position
				local dist = (targetRoot.Position - enforcerRoot.Position).Magnitude
				if dist <= Constants.ENEMY.AttackRange then
					local now = os.clock()
					if now - lastAttackAt >= Constants.ENEMY.AttackCooldown then
						lastAttackAt = now
						-- An attempted strike ends the chase. Reacquire using the normal
						-- vision cone after recovery instead of tracking through a turn.
						detectionMeter = 0
						pursueTarget = nil
						searchEndsAt = now + Constants.ENEMY.SearchDurationSeconds
						setState("Search")
						enforcerHumanoid:MoveTo(enforcerRoot.Position)
						if enforcerModel then
							NpcAnimator.triggerTemporaryMode(enforcerModel, "ProctorAttack", 0.55)
						end
						remoteMap.HorrorCue:FireClient(targetRec.player, { kind = "Footsteps", intensity = 1 })
						strike(targetRec.player, targetChar :: Model, targetRoot, enforcerRoot, now)
					end
				else
					moveToward(targetRoot.Position, true)
				end
			else
				pursueTarget = nil
				searchEndsAt = os.clock() + Constants.ENEMY.SearchDurationSeconds
				setState("Search")
			end
		elseif state == "Search" then
			if lastKnownPosition then
				moveToward(lastKnownPosition, false)
				if (enforcerRoot.Position - lastKnownPosition).Magnitude < 5 then
					lastKnownPosition = nil
				end
			end
			if os.clock() >= searchEndsAt then
				setState("Patrol")
			end
		end
	end)
end

-- Dead Air presence & AI layer: integrates pure CraneBehavior FSM, DeadAirAnchors,
-- server-authoritative sound attenuation, horror event hooks, B2 wired worker attention,
-- and a single movement-authority toggle so we never fight DeadAir.luau's r.hunt PivotTo.
local DEAD_AIR_RESET_PHASES: { [string]: boolean } = {
	Lobby = true,
	Lift = true,
	Won = true,
	Lost = true,
}

local DEAD_AIR_ESCORT_PHASES: { [string]: boolean } = {
	Fuse = true,
	Drawer = true,
	Shelf = true,
	Vent = true,
	Patch = true,
	Recall = true,
	Rack = true,
	Watch = true,
	Lock = true,
	Split = true,
	Shutter = true,
	Drain = true,
	Exit = true,
}

local DEAD_AIR_CRANE_FALLBACK = {
	briefing = "Good evening, associates. Floor Security maintains a calm, unhurried corridor. Stay inside your assigned bays, complete your quota, and allow our staff to escort you if you lose your way.",
	transferBargeIn = "Excuse me, Mr. Vale. This dossier has been transferred to Floor Security review. Everyone remain seated—there is no need to make this awkward.",
	warnings = {
		"Excuse me, associate. You are slightly outside your assigned boundary. Please step back inside the bay.",
		"Second courtesy reminder, associate. Continuing past this corridor is a compliance violation. Return to your station immediately.",
		"Final notice. Floor Security is now assuming polite containment under Protocol 06-Omega. Do not step away.",
	},
}

local DEAD_AIR_PATROL_ANCHOR_IDS: { string } = {
	"Spine.North",
	"Briefing.Entrance",
	"Spine.Center",
	"Executive.Threshold",
	"Spine.South",
}

local DEAD_AIR_B2_PATROL_POINTS: { CraneBehavior.Vec3 } = {
	CraneBehavior.vec3(0, -32, 16),
	CraneBehavior.vec3(0, -32, -12),
	CraneBehavior.vec3(0, -32, -48),
	CraneBehavior.vec3(-20, -32, -48),
	CraneBehavior.vec3(20, -32, -48),
}

local VOID_PARK_Y = -100
local WORKER_SCAN_INTERVAL_SEC = 2.0
local WORKER_B2_ACTIVE_RADIUS = 16.0
local DEAD_AIR_PATH_RECOMPUTE_SEC = 0.85

local deadAirStarted = false
local deadAirMovementAuthority = false
local deadAirPatrolFromLayout = false
local deadAirLayoutConn: RBXScriptConnection? = nil
local briefingSent = false
local transferSent = false
local phaseToken = 0
local warningTier: { [Player]: number } = {}
local lastWarnAt: { [Player]: number } = {}

type HorrorListener = (payload: any) -> ()
local horrorListeners: { [string]: { HorrorListener } } = {}

local deadAirCraneMem: CraneBehavior.CraneMemory = CraneBehavior.create("OfficeRoutine", {}, 0)
local deadAirPath = PathfindingService:CreatePath({
	AgentRadius = 2.2,
	AgentHeight = 6,
	AgentCanJump = false,
	AgentCanClimb = false,
	WaypointSpacing = 5,
})
local deadAirWaypoints: { PathWaypoint } = {}
local deadAirWaypointIndex = 1
local deadAirLastPathAt = 0
local deadAirComputingPath = false
local deadAirPathToken = 0

local wallRayParams = RaycastParams.new()
wallRayParams.FilterType = Enum.RaycastFilterType.Exclude

local workerAttentionByModel: { [Model]: CraneBehavior.WorkerAttentionState } = {}
local cachedWiredWorkers: { Model } = {}
local lastWorkerScanAt = -math.huge

local function toPlainVec3(v: Vector3): CraneBehavior.Vec3
	return CraneBehavior.vec3(v.X, v.Y, v.Z)
end

local function toVector3(v: CraneBehavior.Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function isFiniteVector3(v: any): boolean
	return typeof(v) == "Vector3"
		and v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and math.abs(v.X) < 1e6
		and math.abs(v.Y) < 1e6
		and math.abs(v.Z) < 1e6
end

local function isCharacterPart(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= workspace do
		if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") ~= nil then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function countWallsBetween(fromPos: Vector3, toPos: Vector3, ignoreModel: Instance?): number
	local delta = toPos - fromPos
	local totalDist = delta.Magnitude
	if totalDist < 0.5 then
		return 0
	end
	local dir = delta.Unit
	local filterList: { Instance } = {}
	if ignoreModel then
		table.insert(filterList, ignoreModel)
	end
	local walls = 0
	local cursor = fromPos
	local remaining = totalDist
	for _ = 1, 6 do
		if remaining < 0.5 then
			break
		end
		wallRayParams.FilterDescendantsInstances = filterList
		local hit = workspace:Raycast(cursor, dir * remaining, wallRayParams)
		if not hit then
			break
		end
		local hitInst = hit.Instance
		table.insert(filterList, hitInst)
		if hitInst.CanCollide and not isCharacterPart(hitInst) then
			walls += 1
		end
		local step = (hit.Position - cursor).Magnitude + 0.05
		cursor += dir * step
		remaining -= step
	end
	return walls
end

local function hasRayLosToCharacter(
	fromPos: Vector3,
	targetPart: BasePart,
	targetChar: Model,
	ignoreModel: Instance?
): boolean
	local delta = targetPart.Position - fromPos
	local totalDist = delta.Magnitude
	if totalDist < 0.5 then
		return true
	end
	local dir = delta.Unit
	local filterList: { Instance } = {}
	if ignoreModel then
		table.insert(filterList, ignoreModel)
	end
	local cursor = fromPos
	local remaining = totalDist
	for _ = 1, 4 do
		if remaining < 0.5 then
			return true
		end
		wallRayParams.FilterDescendantsInstances = filterList
		local hit = workspace:Raycast(cursor, dir * remaining, wallRayParams)
		if not hit then
			return true
		end
		local hitInst = hit.Instance
		if hitInst:IsDescendantOf(targetChar) then
			return true
		end
		if hitInst.CanCollide and not isCharacterPart(hitInst) then
			return false
		end
		table.insert(filterList, hitInst)
		local step = (hit.Position - cursor).Magnitude + 0.05
		cursor += dir * step
		remaining -= step
	end
	return true
end

local function dispatchHorrorEvent(evt: CraneBehavior.HorrorEvent)
	local list = horrorListeners[evt.type]
	if not list or #list == 0 then
		return
	end

	local payload: { [string]: any }
	if evt.type == "CraneEnteredRoom" then
		payload = { roomId = evt.roomId, position = toVector3(evt.position) }
	elseif evt.type == "CraneObservedPlayer" then
		payload = { userId = evt.userId, suspicion = evt.suspicion, position = toVector3(evt.position) }
	elseif evt.type == "CraneInvestigating" then
		payload = { source = evt.source, position = toVector3(evt.position), loudness = evt.loudness }
	elseif evt.type == "CraneLostSight" then
		payload = { lastKnownPosition = toVector3(evt.lastKnownPosition) }
	elseif evt.type == "CraneCaptureRequested" then
		payload = { userId = evt.userId, cranePosition = toVector3(evt.cranePosition) }
	elseif evt.type == "WorkerStoppedTyping" then
		payload = { workerName = evt.workerName, userId = evt.userId, position = toVector3(evt.position) }
	elseif evt.type == "WorkerAttentionChanged" then
		payload = { workerName = evt.workerName, targetUserId = evt.targetUserId, position = toVector3(evt.position) }
	else
		return
	end

	local snapshot = table.clone(list)
	for _, cb in ipairs(snapshot) do
		task.spawn(function()
			local ok, err = pcall(cb :: any, payload)
			if not ok then
				warn("[EnemyAIService] Horror event listener error (" .. evt.type .. "): " .. tostring(err))
			end
		end)
	end
end

function EnemyAIService.onHorrorEvent(eventName: string, cb: (payload: any) -> ()): () -> ()
	if typeof(eventName) ~= "string" or typeof(cb) ~= "function" then
		return function() end
	end
	local list = horrorListeners[eventName]
	if not list then
		list = {}
		horrorListeners[eventName] = list
	end
	table.insert(list, cb)

	local unsubscribed = false
	return function()
		if unsubscribed then
			return
		end
		unsubscribed = true
		local bucket = horrorListeners[eventName]
		if not bucket then
			return
		end
		for i, fn in ipairs(bucket) do
			if fn == cb then
				table.remove(bucket, i)
				break
			end
		end
	end
end

local function clearDeadAirPath()
	deadAirPathToken += 1
	table.clear(deadAirWaypoints)
	deadAirWaypointIndex = 1
	deadAirComputingPath = false
end

function EnemyAIService.hasDeadAirMovementAuthority(): boolean
	return deadAirMovementAuthority
end

function EnemyAIService.setDeadAirMovementAuthority(enabled: boolean)
	local nextEnabled = enabled == true
	if deadAirMovementAuthority == nextEnabled then
		return
	end
	deadAirMovementAuthority = nextEnabled
	clearDeadAirPath()
	if not nextEnabled then
		local crane = workspace:FindFirstChild("MrCrane")
		local hum = if crane then crane:FindFirstChildOfClass("Humanoid") else nil
		local root = if crane then crane:FindFirstChild("HumanoidRootPart") else nil
		if hum and root and root:IsA("BasePart") and not root.Anchored then
			hum:MoveTo(root.Position)
		end
	end
end

local function collectDeadAirPatrolPoints(): ({ CraneBehavior.Vec3 }, boolean)
	local points: { CraneBehavior.Vec3 } = {}
	local includedAnchorIds: { [string]: boolean } = {}
	local layout = workspace:FindFirstChild("NightLayout")
	local hasLayoutAnchors = false
	for _, anchorId in ipairs(DEAD_AIR_PATROL_ANCHOR_IDS) do
		local pos = DeadAirAnchors.resolveAnchor(anchorId)
		table.insert(points, toPlainVec3(pos))
		includedAnchorIds[anchorId] = true
		if layout and layout:FindFirstChild(anchorId, true) ~= nil then
			hasLayoutAnchors = true
		end
	end
	local tagged = CollectionService:GetTagged(Constants.TAGS.PatrolNode)
	table.sort(tagged, function(a, b)
		local oa = tonumber(a:GetAttribute("Order")) or 0
		local ob = tonumber(b:GetAttribute("Order")) or 0
		return oa < ob
	end)
	for _, inst in ipairs(tagged) do
		if inst:IsA("BasePart") then
			local inLayout = layout ~= nil and inst:IsDescendantOf(layout)
			-- Once NightLayout anchors are present, ignore stale pre-relocation patrol nodes outside NightLayout.
			if hasLayoutAnchors and not inLayout then
				continue
			end
			local anchorId = inst:GetAttribute(DeadAirAnchors.ANCHOR_ATTR)
			if typeof(anchorId) == "string" and includedAnchorIds[anchorId] then
				hasLayoutAnchors = true
				continue
			end
			-- AftershiftAnchor parts are already at actor stand height; legacy markers sit on the floor.
			local offset = if typeof(anchorId) == "string" then Vector3.zero else Vector3.new(0, 2.5, 0)
			table.insert(points, toPlainVec3(inst.Position + offset))
			if inLayout then
				hasLayoutAnchors = true
			end
		end
	end
	return points, hasLayoutAnchors
end

local function refreshDeadAirPatrolPoints(force: boolean?)
	if not force and deadAirPatrolFromLayout then
		return
	end
	local points, hasLayoutAnchors = collectDeadAirPatrolPoints()
	if force or hasLayoutAnchors then
		CraneBehavior.setPatrolPoints(deadAirCraneMem, points)
		deadAirPatrolFromLayout = hasLayoutAnchors
		if hasLayoutAnchors and deadAirLayoutConn then
			deadAirLayoutConn:Disconnect()
			deadAirLayoutConn = nil
		end
	end
end

function EnemyAIService.reportNoise(
	source: string,
	position: Vector3,
	baseRadius: number,
	isClientVoiceHint: boolean?,
	userId: number?
): boolean
	if typeof(source) ~= "string" or not isFiniteVector3(position) then
		return false
	end
	if typeof(baseRadius) ~= "number" or baseRadius ~= baseRadius or baseRadius <= 0 then
		return false
	end
	local crane = workspace:FindFirstChild("MrCrane")
	local craneRoot = if crane and crane:IsA("Model") then crane:FindFirstChild("HumanoidRootPart") else nil
	if not craneRoot or not craneRoot:IsA("BasePart") or craneRoot.Position.Y <= VOID_PARK_Y then
		return false
	end

	local wallCount = countWallsBetween(craneRoot.Position + Vector3.new(0, 1.5, 0), position, crane)
	local craneZone = DeadAirAnchors.resolveZone(craneRoot.Position, crane)
	local noiseZone = DeadAirAnchors.resolveZone(position, nil)
	local acrossRooms = craneZone ~= noiseZone

	local normalizedSource: CraneBehavior.NoiseKind = if isClientVoiceHint
		then "VoiceHint"
		elseif CraneBehavior.NOISE_BASE_RADIUS[source] ~= nil then source :: CraneBehavior.NoiseKind
		else "MissionEvent"

	local accepted, _, evt = CraneBehavior.registerNoise(deadAirCraneMem, toPlainVec3(craneRoot.Position), {
		source = normalizedSource,
		pos = toPlainVec3(position),
		baseRadius = baseRadius,
		wallCount = wallCount,
		acrossRooms = acrossRooms,
		isClientVoiceHint = isClientVoiceHint == true,
		userId = userId,
		roomId = noiseZone,
	}, os.clock())

	if accepted and evt then
		dispatchHorrorEvent(evt)
		return true
	end
	return false
end

local function getDeadAirCraneData(): any
	local dialogue = (StoryData :: any).DEAD_AIR_DIALOGUE
	if typeof(dialogue) == "table" and typeof(dialogue.crane) == "table" then
		return dialogue.crane
	end
	return nil
end

local function getCraneBriefing(): string
	local craneData = getDeadAirCraneData()
	if craneData and typeof(craneData.briefing) == "string" and craneData.briefing ~= "" then
		return craneData.briefing
	end
	return DEAD_AIR_CRANE_FALLBACK.briefing
end

local function getCraneTransferLine(): string
	local craneData = getDeadAirCraneData()
	if craneData and typeof(craneData.transferBargeIn) == "string" and craneData.transferBargeIn ~= "" then
		return craneData.transferBargeIn
	end
	return DEAD_AIR_CRANE_FALLBACK.transferBargeIn
end

local function getCraneWarning(tier: number): string
	local idx = math.clamp(tier, 1, 3)
	local craneData = getDeadAirCraneData()
	if craneData and typeof(craneData.warnings) == "table" then
		local line = craneData.warnings[idx]
		if typeof(line) == "string" and line ~= "" then
			return line
		end
	end
	return DEAD_AIR_CRANE_FALLBACK.warnings[idx]
end

local function isLivingStoryPlayer(player: Player): boolean
	local rec = PlayerStateService.get(player)
	return rec ~= nil and rec.alive and not rec.escaped and not LobbyService.isPlayerInLobby(player)
end

local function sendCraneLine(
	target: Player?,
	text: string,
	duration: number,
	urgent: boolean,
	lineKey: string,
	cueId: string
)
	local remoteMap = activeRemoteMap
	if not remoteMap or text == "" then
		return
	end
	local payload = {
		speaker = "Mr. Crane",
		role = "Floor Security",
		npcId = "security_enforcer",
		text = text,
		duration = duration,
		urgent = urgent,
		lineKey = lineKey,
		cueId = cueId,
	}
	if target then
		if isLivingStoryPlayer(target) then
			remoteMap.DialogueCue:FireClient(target, payload)
		end
	else
		for _, rec in ipairs(PlayerStateService.getAll()) do
			if rec.alive and not rec.escaped and not LobbyService.isPlayerInLobby(rec.player) then
				remoteMap.DialogueCue:FireClient(rec.player, payload)
			end
		end
	end
end

local function resetDeadAirState()
	phaseToken += 1
	briefingSent = false
	transferSent = false
	table.clear(warningTier)
	table.clear(lastWarnAt)
	table.clear(workerAttentionByModel)
	table.clear(cachedWiredWorkers)
	lastWorkerScanAt = -math.huge
	clearDeadAirPath()
	local patrolPts, hasLayoutAnchors = collectDeadAirPatrolPoints()
	deadAirPatrolFromLayout = hasLayoutAnchors
	if hasLayoutAnchors and deadAirLayoutConn then
		deadAirLayoutConn:Disconnect()
		deadAirLayoutConn = nil
	end
	CraneBehavior.reset(deadAirCraneMem, patrolPts, os.clock())
end

local function handleDeadAirPhase(phase: string)
	if DEAD_AIR_RESET_PHASES[phase] then
		resetDeadAirState()
		return
	end

	phaseToken += 1
	local token = phaseToken

	if phase == "Quota" and not briefingSent then
		task.delay(6.5, function()
			if token ~= phaseToken or briefingSent then
				return
			end
			if tostring(workspace:GetAttribute("NightPhase") or "") ~= "Quota" then
				return
			end
			briefingSent = true
			sendCraneLine(nil, getCraneBriefing(), 5.8, false, "crane_briefing", "crane.briefing")
		end)
	elseif phase == "Drawer" then
		-- DeadAir owns MrCrane during the 6s Transfer cutscene (and keeps him parked until Drawer).
		-- When Drawer starts, DeadAir has pivoted MrCrane to (0, 4, -32) and enabled r.hunt.
		if not transferSent then
			transferSent = true
			clearDeadAirPath()
			local patrolPts, hasLayoutAnchors = collectDeadAirPatrolPoints()
			deadAirPatrolFromLayout = hasLayoutAnchors
			if hasLayoutAnchors and deadAirLayoutConn then
				deadAirLayoutConn:Disconnect()
				deadAirLayoutConn = nil
			end
			CraneBehavior.reset(deadAirCraneMem, patrolPts, os.clock())
			local crane = workspace:FindFirstChild("MrCrane")
			if crane and crane:IsA("Model") and not adminFrozen then
				NpcAnimator.setBaseMode(crane, "SternIdle")
				NpcAnimator.triggerTemporaryMode(crane, "Talk", 3.8)
			end
			sendCraneLine(nil, getCraneTransferLine(), 4.2, true, "crane_transfer", "crane.transfer_barge_in")
		else
			refreshDeadAirPatrolPoints(false)
		end
	elseif phase == "Shutter" then
		-- DeadAir moves MrCrane to B2 (0, -32, 8) for Shutter; switch patrol loop onto open B2 aisles.
		clearDeadAirPath()
		CraneBehavior.reset(deadAirCraneMem, DEAD_AIR_B2_PATROL_POINTS, os.clock())
	end
end

local function driveDeadAirCraneMovement(
	crane: Model,
	craneRoot: BasePart,
	craneHum: Humanoid?,
	goal: Vector3,
	speed: number,
	dt: number,
	now: number
)
	if speed <= 0 then
		if craneHum and not craneRoot.Anchored then
			craneHum:MoveTo(craneRoot.Position)
		end
		return
	end

	local hasDirectLos = (craneRoot.Position - goal).Magnitude < 10.0
		and countWallsBetween(craneRoot.Position + Vector3.new(0, 1.5, 0), goal, crane) == 0

	local moveTarget = goal
	if not hasDirectLos then
		if
			not deadAirComputingPath
			and (now - deadAirLastPathAt >= DEAD_AIR_PATH_RECOMPUTE_SEC or deadAirWaypointIndex > #deadAirWaypoints)
		then
			deadAirComputingPath = true
			deadAirLastPathAt = now
			local startPos = craneRoot.Position
			local requestToken = deadAirPathToken
			task.spawn(function()
				local ok = pcall(function()
					deadAirPath:ComputeAsync(startPos, goal)
				end)
				if requestToken ~= deadAirPathToken or not deadAirMovementAuthority or adminFrozen then
					deadAirComputingPath = false
					return
				end
				if ok and deadAirPath.Status == Enum.PathStatus.Success then
					deadAirWaypoints = deadAirPath:GetWaypoints()
					deadAirWaypointIndex = 2
				else
					table.clear(deadAirWaypoints)
					deadAirWaypointIndex = 1
				end
				deadAirComputingPath = false
			end)
		end

		if deadAirWaypointIndex <= #deadAirWaypoints then
			local wp = deadAirWaypoints[deadAirWaypointIndex]
			if (craneRoot.Position - wp.Position).Magnitude < 4.2 then
				deadAirWaypointIndex += 1
			end
			if deadAirWaypointIndex <= #deadAirWaypoints then
				moveTarget = deadAirWaypoints[deadAirWaypointIndex].Position
			end
		end
	end

	local isStuck, shouldSkip, recoveryTriggered =
		CraneBehavior.updateStuckDetector(deadAirCraneMem, toPlainVec3(craneRoot.Position), toPlainVec3(goal), now)
	if isStuck and shouldSkip then
		if deadAirWaypointIndex <= #deadAirWaypoints then
			deadAirWaypointIndex += 1
		end
		deadAirLastPathAt = 0
		if recoveryTriggered then
			clearDeadAirPath()
		end
	end

	if craneRoot.Anchored then
		local here = craneRoot.Position
		local flatTarget = Vector3.new(moveTarget.X, here.Y, moveTarget.Z)
		local delta = flatTarget - here
		if delta.Magnitude > 0.25 then
			local step = math.min(delta.Magnitude, speed * dt)
			local nextPos = here + delta.Unit * step
			crane:PivotTo(CFrame.lookAt(nextPos, flatTarget))
		end
	elseif craneHum then
		craneHum.WalkSpeed = speed
		craneHum:MoveTo(moveTarget)
	end
end

local function refreshWiredWorkerCache(now: number)
	if now - lastWorkerScanAt < WORKER_SCAN_INTERVAL_SEC then
		return
	end
	lastWorkerScanAt = now
	table.clear(cachedWiredWorkers)
	local aliveSet: { [Model]: boolean } = {}
	local function scanContainer(container: Instance)
		for _, child in ipairs(container:GetChildren()) do
			if
				child:IsA("Model")
				and (
					child:GetAttribute("WiredDeskWorker") == true
					or string.find(child.Name, "Listener ", 1, true) ~= nil
				)
			then
				table.insert(cachedWiredWorkers, child)
				aliveSet[child] = true
			end
		end
	end
	local npcFolder = workspace:FindFirstChild("AftershiftNPCs")
	if npcFolder then
		scanContainer(npcFolder)
	end
	scanContainer(workspace)
	for model in pairs(workerAttentionByModel) do
		if not aliveSet[model] or not model.Parent then
			workerAttentionByModel[model] = nil
		end
	end
end

local function stepB2WiredWorkers(now: number)
	local ws1 = DeadAirAnchors.resolveAnchor("Recall.Workstation.1")
	local ws2 = DeadAirAnchors.resolveAnchor("Recall.Workstation.2")

	local samples: { CraneBehavior.WorkerPlayerSample } = {}
	local anyNearB2 = false
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(rec.player) then
			continue
		end
		local char = rec.player.Character
		local pRoot = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if not pRoot or not pRoot:IsA("BasePart") then
			continue
		end
		local pPos = pRoot.Position
		if
			pPos.Y <= -10
			or (pPos - ws1).Magnitude <= WORKER_B2_ACTIVE_RADIUS
			or (pPos - ws2).Magnitude <= WORKER_B2_ACTIVE_RADIUS
		then
			anyNearB2 = true
			table.insert(samples, {
				userId = rec.player.UserId,
				pos = toPlainVec3(pPos),
				alive = true,
			})
		end
	end

	if not anyNearB2 then
		local hasActiveStare = false
		for _, wState in pairs(workerAttentionByModel) do
			if not wState.isTyping or wState.targetUserId ~= nil then
				hasActiveStare = true
				break
			end
		end
		if not hasActiveStare then
			return
		end
	end

	refreshWiredWorkerCache(now)
	for _, worker in ipairs(cachedWiredWorkers) do
		local wRoot = worker:FindFirstChild("HumanoidRootPart")
		if not wRoot or not wRoot:IsA("BasePart") then
			continue
		end
		local wState = workerAttentionByModel[worker]
		if not wState then
			local initLook = wRoot.CFrame.LookVector
			local flatLook = Vector3.new(initLook.X, 0, initLook.Z)
			local defaultDir = if flatLook.Magnitude > 0.05
				then CraneBehavior.vec3(flatLook.Unit.X, 0, flatLook.Unit.Z)
				else CraneBehavior.vec3(0, 0, -1)
			wState = CraneBehavior.createWorkerAttentionState(worker.Name, defaultDir)
			workerAttentionByModel[worker] = wState
		end
		local _, events, lookTarget =
			CraneBehavior.updateWorkerAttention(wState, toPlainVec3(wRoot.Position), samples, now)
		for _, evt in ipairs(events) do
			dispatchHorrorEvent(evt)
		end
		worker:SetAttribute("IsTyping", wState.isTyping)
		worker:SetAttribute("AttentionUserId", wState.targetUserId)

		if deadAirMovementAuthority then
			local lookVec = toVector3(lookTarget)
			local pos = wRoot.Position
			if (pos - lookVec).Magnitude > 0.05 then
				worker:PivotTo(CFrame.lookAt(pos, Vector3.new(lookVec.X, pos.Y, lookVec.Z)))
			end
			NpcAnimator.setBaseMode(worker, if wState.isTyping then "Work" else "SternIdle")
		end
	end
end

function EnemyAIService.startDeadAirPresence(remoteMap: Remotes.RemoteMap)
	activeRemoteMap = remoteMap
	if deadAirStarted then
		return
	end
	deadAirStarted = true

	refreshDeadAirPatrolPoints(true)
	if not deadAirPatrolFromLayout and not deadAirLayoutConn then
		local existingLayout = workspace:FindFirstChild("NightLayout")
		if existingLayout then
			deadAirLayoutConn = existingLayout.ChildAdded:Connect(function()
				task.defer(function()
					refreshDeadAirPatrolPoints(true)
				end)
			end)
		else
			deadAirLayoutConn = workspace.ChildAdded:Connect(function(child: Instance)
				if child.Name == "NightLayout" then
					-- Defer one tick so synchronous child anchors/tags finish populating before re-resolving.
					task.defer(function()
						refreshDeadAirPatrolPoints(true)
					end)
				end
			end)
		end
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		warningTier[player] = nil
		lastWarnAt[player] = nil
		CraneBehavior.onPlayerRemoved(deadAirCraneMem, player.UserId)
	end)

	workspace:GetAttributeChangedSignal("NightPhase"):Connect(function()
		handleDeadAirPhase(tostring(workspace:GetAttribute("NightPhase") or ""))
	end)
	handleDeadAirPhase(tostring(workspace:GetAttribute("NightPhase") or ""))

	local checkAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		checkAccum += dt
		if checkAccum < 0.2 then
			return
		end
		local stepDt = checkAccum
		checkAccum = 0

		if adminFrozen then
			return
		end
		local phase = tostring(workspace:GetAttribute("NightPhase") or "")
		if DEAD_AIR_RESET_PHASES[phase] then
			return
		end

		local now = os.clock()
		stepB2WiredWorkers(now)

		if not DEAD_AIR_ESCORT_PHASES[phase] then
			return
		end

		local crane = workspace:FindFirstChild("MrCrane")
		if not crane or not crane:IsA("Model") then
			return
		end
		local craneRoot = crane:FindFirstChild("HumanoidRootPart")
		if not craneRoot or not craneRoot:IsA("BasePart") then
			return
		end
		if craneRoot.Position.Y <= VOID_PARK_Y or craneRoot.Position.Z >= 100 then
			return
		end

		local craneOrigin = craneRoot.Position + Vector3.new(0, 2, 0)
		local craneHum = crane:FindFirstChildOfClass("Humanoid")
		local observations: { CraneBehavior.PlayerObservation } = {}
		local activePlayers: { { player: Player, root: BasePart } } = {}

		for _, rec in ipairs(PlayerStateService.getAll()) do
			local player = rec.player
			if not rec.alive or rec.escaped or LobbyService.isPlayerInLobby(player) then
				continue
			end
			local char = player.Character
			local pRoot = char and char:FindFirstChild("HumanoidRootPart")
			if not pRoot or not pRoot:IsA("BasePart") then
				continue
			end
			if pRoot.Position.Y <= VOID_PARK_Y or pRoot.Position.Z >= 100 then
				continue
			end
			table.insert(activePlayers, { player = player, root = pRoot })

			local dist = (pRoot.Position - craneRoot.Position).Magnitude
			local hasLos = false
			if dist <= CraneBehavior.CONFIG.VISION_RANGE then
				hasLos = hasRayLosToCharacter(craneOrigin, pRoot, char :: Model, crane)
			end
			local posture: CraneBehavior.PlayerPosture = if rec.posture == "Crouch"
				then "Crouch"
				elseif rec.posture == "Sprint" then "Sprint"
				else "Stand"
			table.insert(observations, {
				userId = player.UserId,
				pos = toPlainVec3(pRoot.Position),
				alive = true,
				hasLos = hasLos,
				posture = posture,
				roomId = DeadAirAnchors.resolveZone(pRoot.Position, nil) :: string?,
			})
		end

		-- Step pure CraneBehavior FSM (read-only when DeadAir.luau holds movement authority).
		local craneZone = DeadAirAnchors.resolveZone(craneRoot.Position, crane)
		local _, events = CraneBehavior.step(deadAirCraneMem, {
			pos = toPlainVec3(craneRoot.Position),
			forward = toPlainVec3(craneRoot.CFrame.LookVector),
			roomId = craneZone,
			players = observations,
		}, stepDt, now)

		for _, evt in ipairs(events) do
			dispatchHorrorEvent(evt)
		end

		-- Single movement authority: drive MrCrane only when explicitly enabled.
		if deadAirMovementAuthority then
			local desiredGoal = CraneBehavior.getDesiredGoal(deadAirCraneMem, toPlainVec3(craneRoot.Position))
			local moveSpeed = CraneBehavior.getMoveSpeed(deadAirCraneMem.state)
			local animMode = CraneBehavior.getAnimationMode(deadAirCraneMem.state)
			NpcAnimator.setBaseMode(crane, animMode)
			if desiredGoal then
				local goalVec = toVector3(desiredGoal)
				crane:SetAttribute("LookAt", goalVec)
				driveDeadAirCraneMovement(crane, craneRoot, craneHum, goalVec, moveSpeed, stepDt, now)
			elseif craneHum and not craneRoot.Anchored then
				craneHum:MoveTo(craneRoot.Position)
			end
		end

		-- Calm corporate escort warnings (tier 1 -> 3) with canonical cueId.
		for _, entry in ipairs(activePlayers) do
			local player = entry.player
			local pRoot = entry.root
			local dist = (pRoot.Position - craneRoot.Position).Magnitude
			if dist <= 12.0 then
				local cooldown = if dist < 4.2 then 5.5 else 9.0
				local prevWarn = lastWarnAt[player] or -math.huge
				if now - prevWarn >= cooldown then
					local tier = math.min(3, (warningTier[player] or 0) + 1)
					warningTier[player] = tier
					lastWarnAt[player] = now
					if not deadAirMovementAuthority then
						crane:SetAttribute("LookAt", pRoot.Position)
					end
					NpcAnimator.triggerTemporaryMode(crane, "Talk", 3.4)
					sendCraneLine(
						player,
						getCraneWarning(tier),
						4.2,
						tier >= 2,
						"crane_warn_" .. tostring(tier),
						"crane.warning_" .. tostring(tier)
					)
				end
			end
		end
	end)
end

return EnemyAIService
