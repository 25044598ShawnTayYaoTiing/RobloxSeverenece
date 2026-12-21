--!strict
-- One local writer per motor, after Animator evaluation and before physics.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local A, F = CFrame.Angles, CFrame.new
local function mix(a: number, b: number, w: number): number
	return a + (b - a) * w
end

local function wrapAngle(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

local function getRootYaw(root: BasePart): number
	local look = root.CFrame.LookVector
	return math.atan2(-look.X, -look.Z)
end

type GlanceState = "Idle" | "Glance" | "Cooldown"

type Actor = {
	root: BasePart,
	joints: { [string]: Motor6D },
	monster: boolean,
	enforcer: boolean,
	position: Vector3,
	prevRootYaw: number,
	yawLag: number,
	cycle: number,
	seed: number,
	weight: number,
	elapsed: number,
	look: number,
	bodyYaw: number,
	pitch: number,
	staring: boolean,
	glanceState: GlanceState,
	glanceTimer: number,
	glanceLimit: number,
	mouth: SpecialMesh?,
	eyes: { SpecialMesh },
	pose: string,
}
local actors: { [Model]: Actor } = {}
local watchedFolders: { [Instance]: { RBXScriptConnection } } = {}
local started = false

local function register(model: Model)
	if actors[model] then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local motors: { [string]: Motor6D } = {}
	local eyes: { SpecialMesh } = {}
	local mouth: SpecialMesh? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("Motor6D") then
			motors[part.Name:gsub(" ", "")] = part
		elseif part:IsA("SpecialMesh") and part.Parent then
			if part.Parent.Name == "Eye" then
				table.insert(eyes, part)
			elseif part.Parent.Name == "Mouth" then
				mouth = part
			end
		end
	end
	if not motors.LeftKnee or not motors.Neck then
		return
	end
	local seed = math.random() * 8
	actors[model] = {
		root = root,
		joints = motors,
		monster = model.Name == "TheProctor",
		enforcer = model.Name == "MrCrane",
		position = root.Position,
		prevRootYaw = getRootYaw(root),
		yawLag = 0,
		cycle = 0,
		seed = seed,
		weight = 0,
		elapsed = 0,
		look = 0,
		bodyYaw = 0,
		pitch = 0,
		staring = false,
		glanceState = "Idle",
		glanceTimer = 0,
		glanceLimit = 2.5 + (seed % 2.0),
		mouth = mouth,
		eyes = eyes,
		pose = tostring(model:GetAttribute("Posture") or "Idle"),
	}
end

local function pose(e: Actor, key: string, target: CFrame, alpha: number)
	local m = e.joints[key]
	if m then
		m.Transform = m.Transform:Lerp(target, alpha)
	end
end

-- One half-cycle of constant ground-relative speed, then a lifted return.
local function legs(
	e: Actor,
	side: string,
	phase: number,
	stride: number,
	strideScale: number,
	sit: boolean,
	alpha: number
)
	local stance = phase < 0.5
	local f = if stance then phase * 2 else (phase - 0.5) * 2
	local z = if stance then 2 * f - 1 else math.cos(math.pi * f)
	local lift = if stance then 0 else math.sin(math.pi * f) ^ 2
	local effWeight = e.weight * strideScale
	local reach = z * stride * effWeight
	local height = 2 - 0.18 * effWeight - 0.39 * lift * effWeight
	local bend = math.acos(math.clamp(math.sqrt(height * height + reach * reach) * 0.5, 0, 1))
	local hip = math.atan2(-reach, height) + bend
	if sit then
		hip = 1.51
		bend = 0.74
	end
	pose(e, side .. "Hip", A(hip, 0, 0), alpha)
	pose(e, side .. "Knee", A(-2 * bend, 0, 0), alpha)
	pose(e, side .. "Ankle", A(2 * bend - hip, 0, 0), alpha)
end

local function step(model: Model, e: Actor, dt: number, now: number, playerRoot: BasePart?, playerEyePos: Vector3?)
	-- Refresh Posture every frame so runtime NpcAnimator.setBaseMode transitions apply immediately.
	e.pose = tostring(model:GetAttribute("Posture") or "Idle")

	local rootCf = e.root.CFrame
	local curRootYaw = math.atan2(-rootCf.LookVector.X, -rootCf.LookVector.Z)
	local rootYawJump = wrapAngle(e.prevRootYaw - curRootYaw)
	e.prevRootYaw = curRootYaw
	-- Absorb sudden server yaw steps into visual lag and decay smoothly so NPCs never snap 180°.
	if math.abs(rootYawJump) > 0.02 then
		e.yawLag = math.clamp(wrapAngle(e.yawLag + rootYawJump), -math.pi * 0.95, math.pi * 0.95)
	end
	e.yawLag = mix(e.yawLag, 0, 1 - math.exp(-dt * 8.5))

	local pos = rootCf.Position
	local delta = pos - e.position
	e.position = pos
	local flatDelta = Vector3.new(delta.X, 0, delta.Z)
	local travel = flatDelta.Magnitude
	if travel > math.max(4, dt * 28) then
		travel = 0
		flatDelta = Vector3.zero
	end
	local speed = travel / math.max(0.001, dt)
	local chase = (e.monster or e.enforcer) and e.pose == "ProctorPursue"
	local stride = if e.monster
		then (if chase then 1.05 else 0.87)
		elseif e.enforcer then (if chase then 0.92 else 0.79)
		else 0.79

	-- Prevent moonwalking by tracking travel heading relative to root facing.
	local cycleDir = 1
	local strideScale = 1
	if travel > 0.001 then
		local localMove = rootCf:VectorToObjectSpace(flatDelta)
		local moveYawErr = math.atan2(-localMove.X, -localMove.Z)
		if localMove.Z > 0.01 and math.abs(localMove.Z) > math.abs(localMove.X) * 0.5 then
			cycleDir = -1
			strideScale = math.clamp(-math.cos(moveYawErr), 0.25, 1.0)
		else
			strideScale = math.clamp(math.cos(moveYawErr), 0.15, 1.0)
		end
	end

	e.cycle = (e.cycle + (cycleDir * travel) / (4 * stride)) % 1
	e.weight = mix(e.weight, math.clamp(speed / 3, 0, 1), 1 - math.exp(-dt * 12))
	local w = e.weight
	local t = now + e.seed
	local gesture = if (model:GetAttribute("GestureUntil") or 0) > now then model:GetAttribute("Gesture") else nil
	local source = model:FindFirstChild("Head")
	local voice = source and source:FindFirstChild("NpcVoiceTTS")
	local talk = gesture == "Talk" or (voice ~= nil and voice:IsA("AudioTextToSpeech") and voice.IsPlaying)
	local attack = gesture == "ProctorAttack"
	local injured = e.pose == "Injured" and w < 0.1
	local sit = (e.pose == "Sit" or injured) and w < 0.1
	local stern = e.pose == "SternIdle"
	local pauseCrane = e.pose == "PauseCrane"
	local reactSound = e.pose == "ReactSound"
	local reading = e.pose == "Read" and not talk and not pauseCrane and not reactSound and w < 0.25
	local inspecting = e.pose == "Inspect" and not talk and not pauseCrane and not reactSound and w < 0.25
	local turning = model:GetAttribute("Turning") == true
	local turnTargetAttr = model:GetAttribute("TurnTarget")

	local isWired = model:GetAttribute("WiredDeskWorker") == true
		or string.find(model.Name, "Listener ", 1, true) ~= nil
	local sameFloorDist: number? = nil
	local sameFloorDy: number? = nil
	if playerRoot then
		local offset = playerRoot.Position - pos
		sameFloorDy = math.abs(offset.Y)
		sameFloorDist = offset.Magnitude
	end

	-- Wired desk workers freeze typing and silently stare when the player steps within 2 tiles.
	if isWired then
		local threshold = if e.staring then 8.5 else 8.0
		if sameFloorDy ~= nil and sameFloorDist ~= nil and sameFloorDy < 5 and sameFloorDist <= threshold then
			e.staring = true
		else
			e.staring = false
		end
	else
		e.staring = false
	end

	local staring = e.staring
	local work = e.pose == "Work" and not talk and not staring and not pauseCrane and not reactSound
	local activeTalk = talk and not staring and not pauseCrane
	local swing = if staring or pauseCrane then 0 else math.cos(e.cycle * math.pi * 2) * w * strideScale
	local alpha = 1 - math.exp(-dt * 16)

	-- Periodic look-away cycle so normal staff glance briefly (2.5-4.5s) instead of staring permanently.
	local playerInGlanceRange = not isWired
		and not activeTalk
		and not pauseCrane
		and not reactSound
		and playerEyePos ~= nil
		and sameFloorDy ~= nil
		and sameFloorDist ~= nil
		and sameFloorDy < 6
		and sameFloorDist <= 10.5
	if playerInGlanceRange then
		e.glanceTimer += dt
		if e.glanceState == "Idle" then
			e.glanceState = "Glance"
			e.glanceTimer = 0
			e.glanceLimit = 2.5 + ((e.seed * 1.73 + now * 0.19) % 2.0)
		elseif e.glanceState == "Glance" and e.glanceTimer >= e.glanceLimit then
			e.glanceState = "Cooldown"
			e.glanceTimer = 0
			e.glanceLimit = 3.8 + ((e.seed * 2.17 + now * 0.29) % 3.2)
		elseif e.glanceState == "Cooldown" and e.glanceTimer >= e.glanceLimit then
			e.glanceState = "Glance"
			e.glanceTimer = 0
			e.glanceLimit = 2.5 + ((e.seed * 1.31 + now * 0.23) % 2.0)
		end
	else
		e.glanceState = "Idle"
		e.glanceTimer = 0
	end

	local gaze = model:GetAttribute("LookAt")
	local lookTarget: Vector3? = nil
	if staring and playerEyePos then
		lookTarget = playerEyePos
	elseif not isWired then
		local gazeVec: Vector3? = if typeof(gaze) == "Vector3" then gaze else nil
		if gazeVec and (pauseCrane or reactSound or activeTalk) then
			lookTarget = gazeVec
		elseif turning and typeof(turnTargetAttr) == "Vector3" then
			lookTarget = turnTargetAttr
		elseif e.glanceState == "Glance" and playerEyePos then
			lookTarget = playerEyePos
		end
		if not lookTarget and gazeVec and (reading or inspecting or (not work and w < 0.15)) then
			lookTarget = gazeVec
		end
	end

	local targetYaw = if reading
		then 0.11 * math.sin(t * 0.85)
		elseif inspecting then 0.22 * math.sin(t * 0.68)
		else math.sin(t * 0.54) * (if stern then 0.22 else 0.12)
	local targetPitch = 0
	local targetBodyYaw = 0
	if lookTarget then
		local p = rootCf:PointToObjectSpace(lookTarget)
		local rawYaw = math.atan2(-p.X, -p.Z)
		local maxYaw = if pauseCrane or reactSound or turning then 1.05 else 0.72
		local yaw = math.clamp(rawYaw, -maxYaw, maxYaw)
		local flat = math.sqrt(p.X * p.X + p.Z * p.Z)
		local pitch = math.clamp(math.atan2(p.Y - 1.5, math.max(0.5, flat)), -0.26, 0.26)
		targetYaw = yaw
		targetPitch = pitch
		if staring or pauseCrane or reactSound or turning or (w < 0.2 and not sit and not injured) then
			local bodyScale = if turning then 0.58 elseif pauseCrane or reactSound then 0.42 else 0.34
			local bodyMax = if turning then 0.55 elseif pauseCrane or reactSound then 0.36 else 0.24
			targetBodyYaw = math.clamp(yaw * bodyScale, -bodyMax, bodyMax)
		end
	end

	local lookRate = if staring then 9 elseif reactSound or pauseCrane then 11 elseif turning then 6.5 else 5
	local bodyRate = if staring then 7 elseif pauseCrane or reactSound then 8 elseif turning then 5.5 else 4.5
	e.look = mix(e.look, targetYaw, 1 - math.exp(-dt * lookRate))
	e.bodyYaw = mix(e.bodyYaw, targetBodyYaw, 1 - math.exp(-dt * bodyRate))
	e.pitch = mix(e.pitch, targetPitch, 1 - math.exp(-dt * lookRate))

	local breathRate = 1.65 + (e.seed % 0.45)
	local breath = if staring
		then 0
		elseif pauseCrane then 0.003 * math.sin(t * 1.4)
		elseif injured then math.sin(t * 1.15) * 0.024
		else 0.014 * math.sin(t * breathRate)
	local idleWeightShift = if (not sit and not injured and not staring and not pauseCrane and w < 0.1)
		then 0.018 * math.sin(t * 0.43)
		else 0
	local drop = if injured then -0.90 + breath * 0.5 elseif sit then -0.83 else -0.14 * w + breath
	-- Negative X pitches the upward torso/head forward in this rig (matching attack -0.36, work -0.085).
	local lean = if attack
		then -0.36
		elseif chase then -0.22
		elseif injured then -0.22
		elseif inspecting then -0.14
		elseif reading then -0.075
		elseif work or staring then -0.085
		elseif pauseCrane then -0.02
		else -0.035 * w
	pose(
		e,
		if e.monster then "Root" else "RootJoint",
		F(idleWeightShift, drop, 0) * A(lean, e.yawLag + e.bodyYaw + 0.07 * swing, 0.023 * swing),
		alpha
	)
	if e.monster then
		pose(e, "Waist", A(-0.08, if attack then 0.28 else 0, 0), alpha)
	end
	local tilt = if staring
		then 0
		elseif pauseCrane then 0.02
		elseif e.monster then 0.26 * math.sin(t * 0.72)
		elseif activeTalk then 0.06
		else breath
	local neckPitch = if staring
		then e.pitch - lean * 0.6
		elseif pauseCrane or reactSound then e.pitch - lean * 0.4
		elseif reading and not (e.glanceState == "Glance") then -0.22
		elseif inspecting and not (e.glanceState == "Glance") then -0.1 + 0.05 * math.sin(t * 1.1)
		elseif work and not lookTarget then -0.18
		elseif injured then e.pitch - lean * 0.35 + (if activeTalk then 0.04 * math.sin(t * 5) else 0)
		else -lean * 0.6 + e.pitch + (if activeTalk then 0.057 * math.sin(t * 6) else 0)
	local neckYaw = math.clamp(e.look - e.bodyYaw - 0.07 * swing, -0.82, 0.82)
	pose(e, "Neck", A(neckPitch, neckYaw, tilt), alpha)
	legs(e, "Left", e.cycle, stride, strideScale, sit, alpha)
	legs(e, "Right", (e.cycle + 0.5) % 1, stride, strideScale, sit, alpha)

	if injured then
		-- Left arm tucked across ribs/torso, right arm resting forward on knee.
		pose(e, "LeftShoulder", A(0.55, 0.35, 0.28), alpha)
		pose(e, "LeftElbow", A(1.45, 0, 0), alpha)
		pose(e, "RightShoulder", A(0.62, 0, 0.08), alpha)
		pose(e, "RightElbow", A(0.85, 0, 0), alpha)
	elseif staring then
		-- Completely frozen hands flat on the desk, zero typing or breathing lift.
		pose(e, "LeftShoulder", A(0.39, 0, -0.065), alpha)
		pose(e, "RightShoulder", A(0.39, 0, 0.065), alpha)
		pose(e, "LeftElbow", A(1.1, 0, 0), alpha)
		pose(e, "RightElbow", A(1.1, 0, 0), alpha)
	elseif pauseCrane then
		-- Stiff, alerted posture while Mr. Crane passes nearby.
		pose(e, "LeftShoulder", A(0.06, 0, -0.095), alpha)
		pose(e, "RightShoulder", A(0.06, 0, 0.095), alpha)
		pose(e, "LeftElbow", A(0.24, 0, 0), alpha)
		pose(e, "RightElbow", A(0.24, 0, 0), alpha)
	elseif reading then
		-- Holding paperwork subtly at chest height with gentle line-scan shift.
		local pageLift = 0.015 * math.sin(t * 1.2)
		pose(e, "LeftShoulder", A(0.46 + pageLift, 0.14, -0.09), alpha)
		pose(e, "RightShoulder", A(0.48 - pageLift, -0.14, 0.09), alpha)
		pose(e, "LeftElbow", A(1.06, 0, 0), alpha)
		pose(e, "RightElbow", A(1.02, 0, 0), alpha)
	elseif inspecting then
		-- Reaching gently to check a filing cabinet / drawer while bracing left arm.
		local reachWave = 0.08 * math.sin(t * 1.6)
		pose(e, "LeftShoulder", A(0.38, 0.1, -0.08), alpha)
		pose(e, "RightShoulder", A(0.58 + reachWave, -0.05, 0.06), alpha)
		pose(e, "LeftElbow", A(1.15, 0, 0), alpha)
		pose(e, "RightElbow", A(0.76 - reachWave * 0.5, 0, 0), alpha)
	elseif reactSound then
		-- Brief paused hands while head snaps toward a nearby noise.
		pose(e, "LeftShoulder", A(0.14, 0, -0.075), alpha)
		pose(e, "RightShoulder", A(0.14, 0, 0.075), alpha)
		pose(e, "LeftElbow", A(0.42, 0, 0), alpha)
		pose(e, "RightElbow", A(0.42, 0, 0), alpha)
	else
		local reach = if attack
			then 1.43
			elseif chase then 0.74
			elseif e.monster then -0.12
			elseif work then 0.39
			elseif sit then 0.46
			else 0.02
		local elbow = if work then 1.1 elseif sit then 0.58 else 0.16
		local gestureLift = if activeTalk then 0.41 + 0.17 * math.sin(t * 3) else 0
		local lift = if work then 0.055 * math.sin(t * 8) * (1 - w) else breath
		local rest = if e.monster then reach else reach * (1 - w)
		pose(e, "LeftShoulder", A(rest - 0.35 * swing + lift, 0, -0.065), alpha)
		pose(e, "RightShoulder", A(rest + 0.35 * swing - lift + gestureLift, 0, 0.065), alpha)
		pose(e, "LeftElbow", A(mix(elbow, 0.35, w), 0, 0), alpha)
		pose(e, "RightElbow", A(mix(elbow, 0.35, w) + gestureLift, 0, 0), alpha)
	end

	local mouth = e.mouth
	if mouth then
		mouth.Scale = Vector3.new(1, if activeTalk then 1 + 1.6 * math.abs(math.sin(t * 11)) else 1, 1)
	end
	local blink = if staring
		then (if t % 9.5 < 0.09 then 0.14 else 1)
		elseif pauseCrane then (if t % 6.8 < 0.1 then 0.14 else 1)
		else (if t % 4.17 < 0.113 then 0.12 else 1)
	for _, eye in e.eyes do
		eye.Scale = Vector3.new(1, blink, 1)
	end
end

local function watch(item: Instance)
	if (item.Name == "TheProctor" or item.Name == "MrCrane") and item:IsA("Model") then
		register(item)
	elseif item.Name == "AftershiftNPCs" then
		if watchedFolders[item] then
			return
		end
		local function add(child: Instance)
			if child:IsA("Model") then
				register(child)
			end
		end
		local conns: { RBXScriptConnection } = {}
		table.insert(conns, item.ChildAdded:Connect(add))
		table.insert(
			conns,
			item.Destroying:Connect(function()
				local existing = watchedFolders[item]
				if existing then
					for _, conn in ipairs(existing) do
						conn:Disconnect()
					end
					watchedFolders[item] = nil
				end
			end)
		)
		watchedFolders[item] = conns
		for _, child in item:GetChildren() do
			add(child)
		end
	end
end

local NpcAnimatorClient = {}
function NpcAnimatorClient.start()
	if started then
		return
	end
	started = true
	workspace.ChildAdded:Connect(watch)
	for _, item in workspace:GetChildren() do
		watch(item)
	end
	local localPlayer = Players.LocalPlayer
	RunService.PreSimulation:Connect(function(dt)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local playerChar = if localPlayer then localPlayer.Character else nil
		local playerRootInst = if playerChar then playerChar:FindFirstChild("HumanoidRootPart") else nil
		local playerRoot: BasePart? = if playerRootInst and playerRootInst:IsA("BasePart") then playerRootInst else nil
		local playerHeadInst = if playerChar then playerChar:FindFirstChild("Head") else nil
		local playerEyePos: Vector3? = if playerHeadInst and playerHeadInst:IsA("BasePart")
			then playerHeadInst.Position
			elseif playerRoot then playerRoot.Position + Vector3.new(0, 1.5, 0)
			else nil

		local now = workspace:GetServerTimeNow()
		for model, e in actors do
			if not model.Parent or not e.root.Parent then
				actors[model] = nil
				continue
			end
			local dist = (cam.CFrame.Position - e.root.Position).Magnitude
			e.elapsed += dt
			if dist > 125 then
				e.position = e.root.Position
				e.prevRootYaw = getRootYaw(e.root)
				e.yawLag = 0
				e.elapsed = 0
				continue
			end
			if dist > 55 and e.elapsed < 1 / 20 then
				continue
			end
			step(model, e, e.elapsed, now, playerRoot, playerEyePos)
			e.elapsed = 0
		end
	end)
end
return NpcAnimatorClient
