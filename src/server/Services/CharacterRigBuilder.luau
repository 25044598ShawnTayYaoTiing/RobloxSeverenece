--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local bindActor = require("./ActorCollision")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterProfiles = require(Shared:WaitForChild("CharacterProfiles"))

local CharacterRigBuilder = {}

export type R15Joints = {
	Root: Motor6D,
	Waist: Motor6D,
	Neck: Motor6D,
	LeftShoulder: Motor6D,
	LeftElbow: Motor6D,
	LeftWrist: Motor6D,
	RightShoulder: Motor6D,
	RightElbow: Motor6D,
	RightWrist: Motor6D,
	LeftHip: Motor6D,
	LeftKnee: Motor6D,
	LeftAnkle: Motor6D,
	RightHip: Motor6D,
	RightKnee: Motor6D,
	RightAnkle: Motor6D,
}

export type R6Joints = {
	RootJoint: Motor6D,
	Neck: Motor6D,
	LeftShoulder: Motor6D,
	RightShoulder: Motor6D,
	LeftHip: Motor6D,
	RightHip: Motor6D,
}

export type BuiltR6Character = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	joints: R6Joints,
}

export type BuiltProctor = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	joints: R15Joints,
	visorPart: BasePart,
	visorLight: PointLight,
	corePart: BasePart,
}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function makeLimb(
	model: Model,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = if canCollide == nil then false else canCollide
	p.Massless = name ~= "HumanoidRootPart"
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function makeMotor(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	return m
end

local function attachDetail(
	parentPart: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local d = Instance.new("Part")
	d.Name = name
	d.Size = size
	d.Color = color
	d.Material = material or Enum.Material.SmoothPlastic
	if shape then
		d.Shape = shape
	end
	d.CanCollide = false
	d.CanQuery = false
	d.CanTouch = false
	d.Massless = true
	d.TopSurface = Enum.SurfaceType.Smooth
	d.BottomSurface = Enum.SurfaceType.Smooth
	d.CFrame = parentPart.CFrame * offset
	d.Parent = parentPart.Parent

	local w = Instance.new("WeldConstraint")
	w.Part0 = parentPart
	w.Part1 = d
	w.Parent = d
	return d
end

-- The humanoid retains the standard navigation hull. All visible joints have
-- local X hinges, including the independently articulated knee and elbow.
local V, F, A = Vector3.new, CFrame.new, CFrame.Angles
local ink = Color3.fromRGB(29, 32, 34)
local brass = Color3.fromRGB(202, 164, 94)
local ivory = Color3.fromRGB(232, 226, 202)

local function oval(parent: BasePart, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = attachDetail(parent, name, size, cf, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.CastShadow = false
	return p
end

-- Leave color headroom under the bright reception lights.
local function complexion(prof: CharacterProfiles.CharacterAppearance): Color3
	local base = rgb(prof.skin)
	return Color3.new(base.R * 0.84, base.G * 0.8, base.B * 0.77)
end

local function portrait(head: BasePart, id: string, prof: CharacterProfiles.CharacterAppearance)
	local skin, hair = complexion(prof), rgb(prof.hairColor)
	local stern = prof.expression == "Stern"
	local style = prof.hairStyle
	local glasses = id == "npc_receptionist" or id == "npc_researcher" or id == "bg_archivist"
	local warm = prof.expression == "Warm"
	local anxious = prof.expression == "Anxious"
	-- A cylindrical face with rounded ends keeps the graphic features flush.
	head.Transparency = 1
	local radius = if stern then 0.601 else 0.578
	local diameter = radius * 2
	local face =
		attachDetail(head, "Face", V(0.86, diameter, diameter), A(0, 0, math.pi / 2), skin, nil, Enum.PartType.Cylinder)
	face.CastShadow = false
	for _, y in { -0.43, 0.43 } do
		oval(head, "Contour", V(diameter, 0.36, diameter), F(0, y, 0), skin)
	end
	local browTilt = if stern then 0.21 elseif anxious then -0.23 else 0.035
	for _, side in { -1, 1 } do
		local x = side * 0.153
		local cf = F(x, 0.07, -math.sqrt(radius * radius - x * x)) * A(0, -side * 0.268, 0)
		oval(head, "Eye", V(0.094, if stern then 0.136 else 0.158, 0.033), cf, ink)
		oval(head, "Brow", V(0.218, 0.038, 0.042), cf * F(0, 0.13, 0) * A(0, 0, side * browTilt), hair:Lerp(ink, 0.44))
		if stern then
			oval(head, "Lid", V(0.143, 0.021, 0.038), cf * F(0, 0.059, -0.005), ink)
		end
		if glasses then
			local frame = F(side * 0.211, 0.064, -radius - 0.011) * A(0, -side * 0.14, 0)
			for _, k in { -1, 1 } do
				attachDetail(head, "Rim", V(0.379, 0.025, 0.035), frame * F(0, k * 0.124, 0), ink)
				attachDetail(head, "Rim", V(0.024, 0.25, 0.034), frame * F(k * 0.18, 0, 0), ink)
			end
			attachDetail(
				head,
				"Temple",
				V(0.033, 0.033, 0.69),
				F(side * 0.51, 0.106, -0.26) * A(0, side * 0.39, 0),
				ink
			)
		end
		if style == "Bun" or style == "Bob" then
			oval(head, "Stud", V(0.081, 0.081, 0.081), F(side * 0.577, -0.146, -0.074), brass)
		end
	end
	if glasses then
		attachDetail(head, "Bridge", V(0.108, 0.034, 0.04), F(0, 0.106, -radius - 0.045), ink)
	end
	oval(
		head,
		"Mouth",
		V(if warm then 0.34 else 0.302, 0.035, 0.042),
		F(0, -0.298, -radius) * A(0, 0, if anxious then -0.085 else 0),
		ink
	)
	oval(head, "Lip shadow", V(0.113, 0.019, 0.021), F(0, -0.363, -radius), skin:Lerp(hair, 0.28))
	if id == "npc_security_lobby" then
		oval(head, "Moustache", V(0.43, 0.089, 0.075), F(0, -0.217, -radius), hair)
	end
	local tint = hair:Lerp(ivory, 0.082)
	local long = style == "Shoulder" or style == "Bob"
	local swept = style == "SweptSilver"
	local short = style == "ShortParted"
	local closeCrop = style == "CloseCrop"
	local part = if id == "coworker_2" or id == "coworker_3" then -1 else 1
	if closeCrop then
		-- Neat close-cropped hair hugging the head silhouette
		oval(head, "Crown", V(1.24, 0.34, 1.24), F(0, 0.44, 0.01), hair)
		oval(head, "Nape", V(1.22, 0.72, 0.72), F(0, 0.14, 0.28), hair)
		for _, side in { -1, 1 } do
			oval(head, "Temple", V(0.12, 0.38, 0.56), F(side * 0.54, 0.24, -0.02), hair)
		end
	else
		oval(head, "Crown", V(1.32, 0.65, 1.33), F(0, 0.483, 0.02), hair)
		oval(head, "Nape", V(1.29, if long then 1.57 else 1.03, 0.86), F(0, if long then -0.032 else 0.16, 0.315), hair)
		for _, side in { -1, 1 } do
			local length = if style == "Shoulder" then 1.67 elseif long then 1.26 elseif short then 0.59 else 0.8
			oval(
				head,
				"Side sweep",
				V(0.296, length, 0.932),
				F(side * 0.525, 0.55 - length * 0.48, 0.035) * A(-0.17, 0, side * 0.084),
				hair
			)
			oval(
				head,
				"Temple",
				V(0.169, length * 0.74, 0.375),
				F(side * 0.516, 0.505 - length * 0.39, -0.304) * A(-0.31, side * 0.49, side * 0.16),
				hair
			)
		end
		if style ~= "Bun" then
			for i = 0, 1 do
				oval(
					head,
					"Fringe",
					V(0.62, 0.081, 0.121),
					F(-part * (0.23 + i * 0.034), 0.429 + i * 0.079, -0.592 + i * 0.014)
						* A(0.1, part * 0.39, part * (if short then 0.238 else 0.391)),
					hair:Lerp(ivory, 0.045 + i * 0.044)
				)
			end
		end
		local lift = if swept then 0.094 elseif short then -0.042 else 0
		for i = 0, 2 do
			local y = 0.469 + lift + i * 0.099
			local z = -0.495 + i * 0.081
			oval(
				head,
				"Wave",
				V(0.914 - i * 0.045, 0.305, 0.414),
				F(-part * (0.179 - i * 0.023), y, z) * A(0.18, part * 0.31, part * (if short then 0.157 else 0.304)),
				if i == 1 then tint else hair
			)
			oval(
				head,
				"Part",
				V(0.575, 0.327, 0.47),
				F(part * 0.366, y - 0.021, z + 0.094) * A(0.18, -part * 0.61, -part * 0.423),
				if i == 1 then tint else hair
			)
		end
		if style == "Bun" then
			oval(head, "Chignon", V(0.73, 0.72, 0.64), F(0, 0.25, 0.671), hair)
			attachDetail(head, "Hairpin", V(0.78, 0.043, 0.045), F(0, 0.27, 0.899) * A(0, 0, 0.22), brass)
		elseif swept then
			for _, s in { -1, 1 } do
				oval(head, "Temple grey", V(0.13, 0.39, 0.38), F(s * 0.5, 0.18, -0.113), tint:Lerp(ivory, 0.32))
			end
		end
	end
end

function CharacterRigBuilder.buildCorporateR6(
	name: string,
	profileId: string,
	spawnPos: Vector3,
	parentFolder: Instance
): BuiltR6Character
	local prof = CharacterProfiles.BY_ID[profileId] or CharacterProfiles.BY_ID.npc_security_lobby
	local skin, suit, pants, shirt = complexion(prof), rgb(prof.suitColor), rgb(prof.pantsColor), rgb(prof.shirtColor)
	local security = profileId == "npc_security_lobby"
	local securityEnforcer = profileId == "security_enforcer"
	local lab = profileId == "npc_researcher"
	local director = profileId == "npc_supervisor"
	local width = if securityEnforcer
		then 2.02
		elseif security then 1.98
		elseif director then 1.92
		elseif prof.gender == "Female" then 1.72
		else 1.84
	if lab then
		suit = Color3.fromRGB(213, 220, 210)
	end
	local model = Instance.new("Model")
	model.Name = "NPC_" .. name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("ProfileId", profileId)
	model:SetAttribute("Posture", prof.idlePose)
	local root = makeLimb(model, "HumanoidRootPart", V(1.65, 2, 0.84), ink, nil, true)
	root.Transparency = 1
	root.CFrame = F(spawnPos)
	model.PrimaryPart = root
	local function bone(
		base: BasePart,
		key: string,
		joint: string,
		size: Vector3,
		color: Color3,
		anchor: CFrame,
		pivot: CFrame
	): (Part, Motor6D)
		local limb = makeLimb(model, key, size, color)
		limb.CFrame = base.CFrame * anchor * pivot:Inverse()
		return limb, makeMotor(joint, base, limb, anchor, pivot)
	end
	local torso, bodyMotor = bone(root, "Torso", "RootJoint", V(width, 1.84, 0.94), suit, F(0, 0.04, 0), F())
	local head, neck = bone(torso, "Head", "Neck", V(1, 1, 1), skin, F(0, 1.04, 0), F(0, -0.52, 0))
	portrait(head, profileId, prof)
	local linen = if lab then shirt else Color3.fromRGB(241, 239, 232)
	local trim = suit:Lerp(ivory, 0.081)
	local seam = suit:Lerp(Color3.fromRGB(8, 12, 17), 0.48)
	local sleeve = width * 0.47
	local legWidth = width * 0.49
	attachDetail(torso, "Collar", V(0.81, 0.143, 0.8), F(0, 0.908, 0), linen)
	local tie = prof.tieColor
	if tie then
		attachDetail(torso, "Woven tie", V(0.154, 0.67, 0.028), F(0, 0.364, -0.507), rgb(tie))
		attachDetail(
			torso,
			"Knot",
			V(0.166, 0.166, 0.041),
			F(0, 0.743, -0.525) * A(0, 0, 0.785),
			rgb(tie):Lerp(ivory, 0.085)
		)
	end
	local function pair(s: number, side: string): (Motor6D, Motor6D)
		local arm, shoulder = bone(
			torso,
			side .. " Arm",
			side .. " Shoulder",
			V(sleeve, 1.02, 0.936),
			suit,
			F(s * (width / 2 + sleeve / 2 + 0.015), 0.74, 0),
			F(0, 0.32, 0)
		)
		local fore = bone(
			arm,
			side .. "Forearm",
			side .. "Elbow",
			V(sleeve - 0.016, 0.734, 0.92),
			suit,
			F(0, -0.49, 0),
			F(0, 0.344, 0)
		)
		attachDetail(fore, "Cuff", V(sleeve - 0.023, 0.066, 0.916), F(0, -0.389, 0), linen)
		attachDetail(fore, "Hand", V(sleeve - 0.042, 0.203, 0.891), F(0, -0.514, 0), skin)
		local leg, hip = bone(
			torso,
			side .. " Leg",
			side .. " Hip",
			V(0.58, 2, 0.64),
			pants,
			F(s * width * 0.25, -0.78, 0),
			F(0, 1, 0)
		)
		leg.Transparency = 1
		attachDetail(leg, "Trouser", V(legWidth, 1.13, 0.924), F(0, 0.53, 0), pants)
		local shin = bone(
			leg,
			side .. "Shin",
			side .. "Knee",
			V(legWidth - 0.012, 1.045, 0.914),
			pants,
			F(0, -0.024, 0),
			F(0, 0.49, 0)
		)
		local shoe = bone(
			shin,
			side .. "Oxford",
			side .. "Ankle",
			V(legWidth - 0.02, 0.265, 0.96),
			ink,
			F(0, -0.486, 0),
			F(0, 0.123, 0.094)
		)
		oval(shoe, "Toe", V(legWidth - 0.022, 0.264, 0.546), F(0, -0.002, -0.371), ink)
		attachDetail(shoe, "Sole", V(legWidth - 0.014, 0.084, 1.09), F(0, -0.1, -0.076), Color3.fromRGB(18, 20, 22))
		local function panel(detailName: string, w: number, h: number, x: number, y: number, z: number, c: Color3)
			local cf = CFrame.fromMatrix(V(s * x, y, z), V(0, 0, s), V(s, 0, 0), V(0, 1, 0))
			attachDetail(torso, detailName, V(0.018, h, w), cf, c, nil, Enum.PartType.Wedge)
		end
		panel("Shirt", 1.064, 0.382, 0.191, 0.387, -0.481, linen)
		local function stripe(
			detailName: string,
			x: number,
			y: number,
			z: number,
			w: number,
			h: number,
			angle: number,
			c: Color3
		)
			attachDetail(torso, detailName, V(w, h, 0.019), F(s * x, y, z) * A(0, 0, s * angle), c)
		end
		stripe("Lapel edge", 0.319, 0.316, -0.497, 0.206, 1.177, -0.395, seam)
		stripe("Lapel", 0.319, 0.321, -0.509, 0.174, 1.16, -0.395, trim)
		stripe("Notch", 0.493, 0.748, -0.524, 0.238, 0.041, 0.52, suit)
		stripe("Collar fold", 0.193, 0.768, -0.507, 0.192, 0.248, -0.518, linen:Lerp(ink, 0.23))
		stripe("Collar point", 0.195, 0.784, -0.521, 0.173, 0.243, -0.518, linen)
		stripe("Lanyard", 0.188, 0.478, -0.548, 0.033, 0.957, -0.35, ink)
		stripe("Pocket seam", width * 0.357, -0.512, -0.482, 0.399, 0.109, 0.032, seam)
		stripe("Pocket flap", width * 0.357, -0.501, -0.495, 0.377, 0.088, 0.032, trim)
		if security then
			attachDetail(arm, "Epaulette", V(sleeve, 0.062, 0.73), F(0, 0.535, 0), brass)
		end
		if lab then
			attachDetail(leg, "Coattail", V(0.867, 0.73, 0.951), F(0, 0.553, 0), suit)
		end
		return shoulder, hip
	end
	local ls, lh = pair(-1, "Left")
	local rs, rh = pair(1, "Right")
	local badge = if security then brass else rgb(prof.cardColor)
	attachDetail(torso, "Credential", V(0.287, 0.407, 0.041), F(0, -0.133, -0.563), Color3.fromRGB(237, 235, 227))
	attachDetail(torso, "Credential strip", V(0.252, 0.054, 0.012), F(0, -0.267, -0.591), badge)
	attachDetail(torso, "Clip", V(0.067, 0.107, 0.032), F(0, 0.066, -0.593), brass)
	attachDetail(torso, "Jacket seam", V(0.021, 0.651, 0.016), F(0, -0.587, -0.478), seam)
	for i = 1, 2 do
		oval(torso, "Button", V(0.069, 0.069, 0.043), F(0, -0.221 - i * 0.236, -0.505), if director then brass else ink)
	end
	if security then
		attachDetail(torso, "Radio", V(0.32, 0.535, 0.26), F(-0.773, -0.554, -0.45), ink)
		attachDetail(torso, "Aerial", V(0.037, 0.35, 0.035), F(-0.861, -0.15, -0.44), ink)
	elseif lab then
		attachDetail(torso, "Pocket", V(0.37, 0.32, 0.06), F(-0.61, 0.193, -0.495), ivory)
		attachDetail(torso, "Pen", V(0.049, 0.24, 0.045), F(-0.68, 0.39, -0.533), ink)
	elseif director then
		attachDetail(torso, "Pocket square", V(0.24, 0.155, 0.052), F(-0.626, 0.286, -0.496) * A(0, 0, 0.21), ivory)
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.MaxHealth = 200
	humanoid.Health = 200
	humanoid.WalkSpeed = 8.5
	humanoid.Parent = model
	bindActor(model)
	model.Parent = parentFolder
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	return {
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		joints = {
			RootJoint = bodyMotor,
			Neck = neck,
			LeftShoulder = ls,
			RightShoulder = rs,
			LeftHip = lh,
			RightHip = rh,
		},
	}
end

-- Grounded Severance-style Head of Floor Security ("Mr. Crane" / Malcolm Crane) in a classic blocky R6 corporate suit
function CharacterRigBuilder.buildSecurityEnforcerR6(spawnPos: Vector3, parent: Instance): BuiltR6Character
	local built = CharacterRigBuilder.buildCorporateR6("Mr. Crane", "security_enforcer", spawnPos, parent)
	built.model.Name = "MrCrane"
	built.humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	built.humanoid.MaxHealth = 1000
	built.humanoid.Health = 1000
	return built
end

-- Original Tall Retro-Corporate Horror R15 Model for THE PROCTOR (preserved from Phase 3)
function CharacterRigBuilder.buildProctorR15(spawnPos: Vector3, parentFolder: Instance): BuiltProctor
	local hs = 1.24
	local ws = 1.06

	local obsidian = Color3.fromRGB(16, 22, 27)
	local coatDark = Color3.fromRGB(22, 32, 39)
	local chrome = Color3.fromRGB(122, 136, 140)
	local porcelain = Color3.fromRGB(224, 220, 204)
	local visorAmber = Color3.fromRGB(243, 163, 49)

	local model = Instance.new("Model")
	model.Name = "TheProctor"

	local root =
		makeLimb(model, "HumanoidRootPart", Vector3.new(2.0, 2.2, 1.2), obsidian, Enum.Material.SmoothPlastic, true)
	root.Transparency = 1
	root.CFrame = CFrame.new(spawnPos)

	local lowerTorso = makeLimb(model, "LowerTorso", Vector3.new(1.8 * ws, 0.65 * hs, 1.05), obsidian)
	local upperTorso = makeLimb(model, "UpperTorso", Vector3.new(2.15 * ws, 1.65 * hs, 1.15), coatDark)
	local head = makeLimb(model, "Head", Vector3.new(1.18, 1.48, 1.26), porcelain)

	local lUpperArm = makeLimb(model, "LeftUpperArm", Vector3.new(0.54, 1.22 * hs, 0.54), coatDark)
	local lLowerArm = makeLimb(model, "LeftLowerArm", Vector3.new(0.44, 1.18 * hs, 0.44), obsidian)
	local lHand = makeLimb(model, "LeftHand", Vector3.new(0.38, 0.58, 0.34), obsidian, Enum.Material.Metal)

	local rUpperArm = makeLimb(model, "RightUpperArm", Vector3.new(0.54, 1.22 * hs, 0.54), coatDark)
	local rLowerArm = makeLimb(model, "RightLowerArm", Vector3.new(0.44, 1.18 * hs, 0.44), obsidian)
	local rHand = makeLimb(model, "RightHand", Vector3.new(0.38, 0.58, 0.34), obsidian, Enum.Material.Metal)

	local lUpperLeg = makeLimb(model, "LeftUpperLeg", Vector3.new(0.74, 1.12 * hs, 0.74), obsidian)
	local lLowerLeg = makeLimb(model, "LeftLowerLeg", Vector3.new(0.62, 1.12 * hs, 0.62), obsidian, Enum.Material.Metal)
	local lFoot = makeLimb(model, "LeftFoot", Vector3.new(0.66, 0.36, 1.12), obsidian, Enum.Material.Metal)

	local rUpperLeg = makeLimb(model, "RightUpperLeg", Vector3.new(0.74, 1.12 * hs, 0.74), obsidian)
	local rLowerLeg =
		makeLimb(model, "RightLowerLeg", Vector3.new(0.62, 1.12 * hs, 0.62), obsidian, Enum.Material.Metal)
	local rFoot = makeLimb(model, "RightFoot", Vector3.new(0.66, 0.36, 1.12), obsidian, Enum.Material.Metal)

	local function makeR15Motor(name: string, p0: BasePart, p1: BasePart, c0: CFrame, c1: CFrame): Motor6D
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = p1
		return m
	end

	local joints: R15Joints = {
		Root = makeR15Motor("Root", root, lowerTorso, CFrame.new(0, -0.5 * hs, 0), CFrame.new(0, 0, 0)),
		Waist = makeR15Motor(
			"Waist",
			lowerTorso,
			upperTorso,
			CFrame.new(0, 0.32 * hs, 0),
			CFrame.new(0, -0.82 * hs, 0)
		),
		Neck = makeR15Motor("Neck", upperTorso, head, CFrame.new(0, 0.88 * hs, -0.05), CFrame.new(0, -0.72, 0)),

		LeftShoulder = makeR15Motor(
			"LeftShoulder",
			upperTorso,
			lUpperArm,
			CFrame.new(-1.35 * ws, 0.54 * hs, 0),
			CFrame.new(0, 0.52 * hs, 0)
		),
		LeftElbow = makeR15Motor(
			"LeftElbow",
			lUpperArm,
			lLowerArm,
			CFrame.new(0, -0.58 * hs, 0),
			CFrame.new(0, 0.55 * hs, 0)
		),
		LeftWrist = makeR15Motor("LeftWrist", lLowerArm, lHand, CFrame.new(0, -0.56 * hs, 0), CFrame.new(0, 0.25, 0)),

		RightShoulder = makeR15Motor(
			"RightShoulder",
			upperTorso,
			rUpperArm,
			CFrame.new(1.35 * ws, 0.54 * hs, 0),
			CFrame.new(0, 0.52 * hs, 0)
		),
		RightElbow = makeR15Motor(
			"RightElbow",
			rUpperArm,
			rLowerArm,
			CFrame.new(0, -0.58 * hs, 0),
			CFrame.new(0, 0.55 * hs, 0)
		),
		RightWrist = makeR15Motor("RightWrist", rLowerArm, rHand, CFrame.new(0, -0.56 * hs, 0), CFrame.new(0, 0.25, 0)),

		LeftHip = makeR15Motor(
			"LeftHip",
			lowerTorso,
			lUpperLeg,
			CFrame.new(-0.5 * ws, -0.32 * hs, 0),
			CFrame.new(0, 0.54 * hs, 0)
		),
		LeftKnee = makeR15Motor(
			"LeftKnee",
			lUpperLeg,
			lLowerLeg,
			CFrame.new(0, -0.54 * hs, 0),
			CFrame.new(0, 0.54 * hs, 0)
		),
		LeftAnkle = makeR15Motor(
			"LeftAnkle",
			lLowerLeg,
			lFoot,
			CFrame.new(0, -0.54 * hs, 0),
			CFrame.new(0, 0.18, 0.14)
		),

		RightHip = makeR15Motor(
			"RightHip",
			lowerTorso,
			rUpperLeg,
			CFrame.new(0.5 * ws, -0.32 * hs, 0),
			CFrame.new(0, 0.54 * hs, 0)
		),
		RightKnee = makeR15Motor(
			"RightKnee",
			rUpperLeg,
			rLowerLeg,
			CFrame.new(0, -0.54 * hs, 0),
			CFrame.new(0, 0.54 * hs, 0)
		),
		RightAnkle = makeR15Motor(
			"RightAnkle",
			rLowerLeg,
			rFoot,
			CFrame.new(0, -0.54 * hs, 0),
			CFrame.new(0, 0.18, 0.14)
		),
	}

	lowerTorso.CFrame = root.CFrame * joints.Root.C0 * joints.Root.C1:Inverse()
	upperTorso.CFrame = lowerTorso.CFrame * joints.Waist.C0 * joints.Waist.C1:Inverse()
	head.CFrame = upperTorso.CFrame * joints.Neck.C0 * joints.Neck.C1:Inverse()
	lUpperArm.CFrame = upperTorso.CFrame * joints.LeftShoulder.C0 * joints.LeftShoulder.C1:Inverse()
	lLowerArm.CFrame = lUpperArm.CFrame * joints.LeftElbow.C0 * joints.LeftElbow.C1:Inverse()
	lHand.CFrame = lLowerArm.CFrame * joints.LeftWrist.C0 * joints.LeftWrist.C1:Inverse()
	rUpperArm.CFrame = upperTorso.CFrame * joints.RightShoulder.C0 * joints.RightShoulder.C1:Inverse()
	rLowerArm.CFrame = rUpperArm.CFrame * joints.RightElbow.C0 * joints.RightElbow.C1:Inverse()
	rHand.CFrame = rLowerArm.CFrame * joints.RightWrist.C0 * joints.RightWrist.C1:Inverse()
	lUpperLeg.CFrame = lowerTorso.CFrame * joints.LeftHip.C0 * joints.LeftHip.C1:Inverse()
	lLowerLeg.CFrame = lUpperLeg.CFrame * joints.LeftKnee.C0 * joints.LeftKnee.C1:Inverse()
	lFoot.CFrame = lLowerLeg.CFrame * joints.LeftAnkle.C0 * joints.LeftAnkle.C1:Inverse()
	rUpperLeg.CFrame = lowerTorso.CFrame * joints.RightHip.C0 * joints.RightHip.C1:Inverse()
	rLowerLeg.CFrame = rUpperLeg.CFrame * joints.RightKnee.C0 * joints.RightKnee.C1:Inverse()
	rFoot.CFrame = rLowerLeg.CFrame * joints.RightAnkle.C0 * joints.RightAnkle.C1:Inverse()

	-- An expressionless ceramic scanner with the same card slot as the time clock.
	head.Transparency = 1
	oval(head, "Hood", V(1.48, 1.86, 1.34), F(0, 0.04, 0.23), obsidian)
	oval(head, "Ceramic", V(1.22, 1.71, 0.85), F(0, 0.03, -0.28), porcelain)
	attachDetail(head, "VisorHousing", V(1.03, 0.204, 0.158), F(0, 0.16, -0.68), obsidian)
	for i = -2, 2 do
		attachDetail(
			head,
			"Filter",
			V(0.033, 0.21 - 0.023 * math.abs(i), 0.05),
			F(i * 0.091, -0.403, -0.642 + i * i * 0.005),
			obsidian
		)
	end
	for _, side in { -1, 1 } do
		attachDetail(
			head,
			"Temple fastener",
			V(0.11, 0.43, 0.4),
			F(side * 0.695, 0.045, 0.13),
			chrome,
			Enum.Material.Metal
		)
		attachDetail(
			upperTorso,
			"Coat fold",
			V(0.34, 1.7, 0.105),
			F(side * 0.295, 0.2, -0.63) * A(0, 0, -side * 0.26),
			obsidian
		)
	end
	local visorPart = attachDetail(
		head,
		"Visor",
		Vector3.new(0.84, 0.058, 0.045),
		CFrame.new(0, 0.16, -0.768),
		visorAmber,
		Enum.Material.Neon
	)

	local visorLight = Instance.new("PointLight")
	visorLight.Color = visorAmber
	visorLight.Range = 7
	visorLight.Brightness = 0.45
	visorLight.Parent = visorPart

	attachDetail(upperTorso, "HighCollarBack", Vector3.new(1.6, 0.72, 0.24), CFrame.new(0, 1.05 * hs, 0.56), obsidian)
	for _, s in ipairs({ -1, 1 }) do
		attachDetail(
			upperTorso,
			"HighCollarSide",
			Vector3.new(0.2, 0.68, 1.05),
			CFrame.new(s * 0.82, 1.02 * hs, 0.1),
			obsidian
		)
		attachDetail(
			upperTorso,
			"Epaulette",
			Vector3.new(0.72, 0.11, 1.24),
			CFrame.new(s * 0.96, 0.82 * hs, 0),
			chrome,
			Enum.Material.Metal
		)
		attachDetail(
			upperTorso,
			"HarnessStrap",
			Vector3.new(0.082, 1.55 * hs, 1.26),
			CFrame.new(s * 0.46, 0, 0),
			chrome,
			Enum.Material.Metal
		)
		attachDetail(lowerTorso, "CoatTail", Vector3.new(1.02, 1.65, 1.22), CFrame.new(s * 0.56, -0.65, 0.06), coatDark)
	end

	local corePart = attachDetail(
		upperTorso,
		"ComplianceCore",
		Vector3.new(0.46, 0.2, 0.12),
		CFrame.new(0, 0.22 * hs, -0.62),
		visorAmber,
		Enum.Material.Neon
	)

	for _, hand in ipairs({ lHand, rHand }) do
		for _, fx in ipairs({ -0.11, 0, 0.11 }) do
			attachDetail(
				hand,
				"Finger",
				Vector3.new(0.07, 0.42, 0.08),
				CFrame.new(fx, -0.34, -0.04) * CFrame.Angles(math.rad(-14), 0, 0),
				obsidian,
				Enum.Material.Metal
			)
		end
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.MaxHealth = 1000
	humanoid.Health = 1000
	humanoid.WalkSpeed = 10
	humanoid.HipHeight = 2.45 * hs
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	model.PrimaryPart = root
	bindActor(model)
	model.Parent = parentFolder

	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	return {
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		joints = joints,
		visorPart = visorPart,
		visorLight = visorLight,
		corePart = corePart,
	}
end

return CharacterRigBuilder
