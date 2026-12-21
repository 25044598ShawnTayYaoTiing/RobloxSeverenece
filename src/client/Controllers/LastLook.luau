--!nonstrict
-- The receiver sees a recording. Never reposition the server patrol or another player's camera.
local F = CFrame.new
local A = CFrame.Angles
local V = Vector3.new
local function recording()
	local room = workspace:FindFirstChild("NightFloor")
	local panel = room and room:FindFirstChild("Service panel")
	local staff = workspace:FindFirstChild("AftershiftNPCs")
	local ben = staff and staff:FindFirstChild("NPC_Ben Vale")
	if not (panel and ben and ben.Archivable) then
		return nil
	end
	local shot = Instance.new("Model")
	shot.Name = "RecordedEntry"
	local copy = ben:Clone()
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.LocalTransparencyModifier = 0
		elseif
			item:IsA("Humanoid")
			or item:IsA("BaseScript")
			or item:IsA("ProximityPrompt")
			or item:IsA("BillboardGui")
			or item:IsA("Sound")
		then
			item:Destroy()
		end
	end
	copy.Parent = shot
	local door = panel:Clone()
	door:ClearAllChildren()
	door.CanCollide = false
	door.CanQuery = false
	door.Parent = shot
	local closed = panel.CFrame
	local prior = panel.LocalTransparencyModifier
	panel.LocalTransparencyModifier = 1
	shot.Destroying:Once(function()
		if panel.Parent then
			panel.LocalTransparencyModifier = prior
		end
	end)
	shot.Parent = workspace.CurrentCamera
	local lens = CFrame.lookAt(V(16, 10, 61), V(16, 5.1, 72))
	return {
		model = shot,
		frame = function(dt)
			local open = math.clamp(math.min((dt - 0.35) / 1.1, (3.8 - dt) / 0.68), 0, 1)
			door.CFrame = closed + V(4.25 * (1 - math.cos(math.pi * open)), 0, 0)
			-- The employee is waiting on the far side, facing the recording lens.
			local position = V(16, 4.15, 75.2)
			copy:PivotTo(CFrame.lookAt(position, V(16, 4.15, 61)))
			return lens
		end,
	}
end
local function start(death, playback)
	if playback then
		return recording()
	end
	local source = workspace:FindFirstChild("MrCrane")
	if not source then
		return nil
	end
	local shot = Instance.new("Model")
	shot.Name = "ReceiverNegative"
	local copy = source:Clone()
	copy.Name = "Inspection"
	copy.Parent = shot
	local head = copy:FindFirstChild("Head")
	local arm = copy:FindFirstChild("Right Arm")
	if not head or not arm then
		shot:Destroy()
		return nil
	end
	local headGroup = Instance.new("Model")
	headGroup.Parent = shot
	local handGroup = Instance.new("Model")
	handGroup.Parent = shot
	for _, obj in copy:GetDescendants() do
		if obj:IsA("BasePart") then
			obj.Anchored = true
			obj.CanCollide = false
			obj.CanQuery = false
			obj.CanTouch = false
			obj.LocalTransparencyModifier = 0
		elseif
			obj:IsA("JointInstance")
			or obj:IsA("WeldConstraint")
			or obj:IsA("Humanoid")
			or obj:IsA("BaseScript")
		then
			obj:Destroy()
		end
	end
	for _, part in copy:GetChildren() do
		if part == head then
			part.Parent = headGroup
		elseif part == arm or part.Name == "RightForearm" then
			part.Parent = handGroup
		end
	end
	headGroup.WorldPivot = head.CFrame
	local shoulder = arm.CFrame * F(0, 0.36, 0)
	handGroup.WorldPivot = shoulder
	local function prop(parent, cf, size, hex)
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = cf
		p.Color = Color3.fromHex(hex)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.Metal
		p.Parent = parent
		return p
	end
	if death then
		local grip = shoulder * F(0, -1.87, -0.47)
		for _, sign in { -1, 1 } do
			local hinge = grip * A(0, 0, 0.11 * sign)
			prop(handGroup, hinge * F(0, -0.64, 0), V(0.078, 1.37, 0.042), "C0CBC4")
			prop(handGroup, hinge * F(0, 0.21, 0), V(0.15, 0.39, 0.11), "5C2523")
		end
		prop(handGroup, grip, V(0.18, 0.18, 0.09), "DAB777")
	end
	local eye = head.CFrame
	local set = F(102, 5.69, -20.45) * A(0, math.pi, 0)
	local offset = eye:ToObjectSpace(shoulder)
	copy:PivotTo(set * eye:ToObjectSpace(copy:GetPivot()))
	prop(shot, set * F(0, 0, 4), V(24, 18, 0.3), "0D1514")
	local key = prop(shot, set * F(0.96, 1.47, -1.49), V(0.1, 0.1, 0.1), "FFFFFF")
	key.Transparency = 1
	local l = Instance.new("PointLight")
	l.Range = 6
	l.Brightness = 2.8
	l.Color = Color3.fromHex(if death then "FF915E" else "BCD8CB")
	l.Parent = key
	shot.Parent = workspace.CurrentCamera
	return {
		model = shot,
		frame = function(dt)
			-- Hold the profile in silhouette, then snap into focus and settle.
			local snap = 1 - (1 - math.clamp((dt - 0.195) / 0.112, 0, 1)) ^ 3
			local thrust = 1 - (1 - math.clamp((dt - 0.27) / 0.32, 0, 1)) ^ 2
			headGroup:PivotTo(set * A(-0.06, (1 - snap) * 1.38, 0.04 * snap))
			handGroup:PivotTo(
				set * offset * A(if death then thrust * 2.01 else 0, 0, if death then -0.42 * thrust else 0)
			)
			local range = if death then 4.32 - snap * 0.55 - thrust * 0.93 else 4.32 - snap * 1.38 - thrust * 1.28
			local hit = math.max(0, dt - 0.36)
			local kick = math.sin(hit * 30) * math.exp(-hit * 10)
			return CFrame.lookAt((set * F(0.14, -0.16, -range - 0.11 * kick)).Position, set.Position)
				* A(0.018 * kick, 0, 0.043 * thrust + 0.04 * kick)
		end,
	}
end
return start
