--!strict
-- Local render meshes only. Server anchors retain prompts, collision, and line of sight.
local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local annex = workspace:WaitForChild("AFTERSHIFT", 30)
if not annex then
	return
end

local colors: { [string]: string } = {
	bone = "D6CFB5",
	paint = "728882",
	brushed = "ACB8AF",
	bakelite = "202827",
	glass = "0A2121",
	felt = "214746",
	walnut = "754832",
	tube = "9DE6C8",
	coated = "214958",
	record = "FF4321",
}
local function vector(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3]) / 100000
end

local function fill(mesh: EditableMesh, data: string, scale: number, front: boolean?)
	local rows = HttpService:JSONDecode(data)

	local palette: { [string]: number } = {}
	local batch = 0
	for _, entry in rows[2] do
		local geometry = rows[1][entry[1]]
		local name = entry[2]
		local offset = vector(entry[3])
		if not palette[name] then
			palette[name] = mesh:AddColor(Color3.fromHex(colors[name]), 1)
		end
		local color = palette[name]
		local ids = {}
		for i, v in geometry[1] do
			local point = (vector(v) + offset) * scale
			if front then
				point = Vector3.new(point.X, point.Y, -point.Z)
			end
			ids[i] = mesh:AddVertex(point)
		end
		for _, tri in geometry[2] do
			local face =
				mesh:AddTriangle(ids[tri[1]], ids[tri[if front then 3 else 2]], ids[tri[if front then 2 else 3]])
			mesh:SetFaceColors(face, { color, color, color })
		end
		batch += #geometry[2]
		if batch > 900 then
			batch = 0
			task.wait()
		end
	end
	local template =
		AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
	template.Anchored = true
	template.CanTouch = false
	template.CanQuery = false
	template.CanCollide = false
	template.Color = Color3.new(1, 1, 1)
	template.Material = Enum.Material.SmoothPlastic
	-- EditableMesh retains the Blender origin. Do not offset by bounds.
	return template
end

-- Each live design owns one mesh, including all its clones. Release a failed bake
-- immediately and release the remaining shared contents at client teardown.
local live: { EditableMesh } = {}
script.Destroying:Once(function()
	for _, asset in live do
		asset:Destroy()
	end
	table.clear(live)
end)
local function bake(data: string, scale: number, front: boolean?): MeshPart
	local mesh = AssetService:CreateEditableMesh()
	assert(mesh, "Editable mesh memory unavailable")
	local ok, result = pcall(fill, mesh, data, scale, front)
	if not ok then
		mesh:Destroy()
		error(tostring(result))
	end
	table.insert(live, mesh)
	return result
end

local function hide(p: BasePart)
	p.LocalTransparencyModifier = 1
	p.CastShadow = false
end

local function desks()
	local template = bake(require("./Index06Mesh"), 4.65, true)
	template.Name = "Index06"
	for _, model in annex:GetChildren() do
		if not model.Name:match("^Reader 06 ") then
			continue
		end
		local top = model:FindFirstChild("Wood")
		if not top or not top:IsA("BasePart") or math.abs(top.Size.X - 8) > 0.01 then
			continue
		end
		local surface = model:FindFirstChildWhichIsA("SurfaceGui", true)
		if not surface then
			continue
		end
		local origin = top.CFrame * CFrame.new(0, top.Size.Y / 2, 0)
		local part = template:Clone()
		part.CFrame = origin
		part.Parent = model
		local display = Instance.new("Part")
		display.Name = "Phosphor"
		display.Anchored = true
		display.CanCollide = false
		display.CanQuery = false
		display.CanTouch = false
		display.Transparency = 1
		display.Size = Vector3.new(1.83, 1.25, 0.025)
		display.CFrame = origin * CFrame.new(0, 1.404, 0.55)
		display.Parent = model
		surface.Adornee = display
		for _, old in model:GetChildren() do
			if old:IsA("BasePart") and old ~= part and old ~= display then
				local pos = origin:PointToObjectSpace(old.Position)
				if old == top or (pos.Y > 0 and pos.X > -1.9) then
					hide(old)
				end
			end
		end
	end
	template:Destroy()
end

local function cameras()
	local template = bake(require("./M06Mesh"), 3.55)
	template.Name = "M06"
	local offset = CFrame.new(0, -0.08 * 3.55, 0)
	local heads: { [BasePart]: MeshPart } = {}
	local function attach(anchor: Instance)
		if not anchor:IsA("BasePart") or heads[anchor] then
			return
		end
		local model = anchor.Parent
		if not model or not model.Name:match("^Sentinel ") then
			return
		end
		if not anchor:GetAttribute("WatchBuilt") then
			anchor:GetAttributeChangedSignal("WatchBuilt"):Once(function()
				task.defer(attach, anchor)
			end)
			return
		end
		local head = template:Clone()
		head.CFrame = anchor.CFrame * offset
		local function conceal(old: Instance)
			if
				old:IsA("BasePart")
				and old ~= head
				and old ~= anchor
				and not old.Name:match("^Fixed")
				and old.Material ~= Enum.Material.Neon
			then
				hide(old)
			end
		end
		for _, old in model:GetChildren() do
			conceal(old)
		end
		model.ChildAdded:Connect(conceal)
		head.Parent = model
		heads[anchor] = head
	end
	local tags = game:GetService("CollectionService")
	tags:GetInstanceAddedSignal("AftershiftCamera"):Connect(attach)
	for _, anchor in tags:GetTagged("AftershiftCamera") do
		attach(anchor)
	end
	RunService.PreRender:Connect(function()
		for anchor, head in heads do
			if anchor.Parent and head.Parent then
				head.CFrame = anchor.CFrame * offset
			else
				heads[anchor] = nil
			end
		end
	end)
end

for _, build in { cameras, desks } do
	local ok, reason = pcall(function()
		build()
		return true
	end)
	if not ok then
		warn("Meridian visual fallback", reason)
	end
end

-- Use original fixtures as collision and interaction proxies. Each design is
-- baked once, then shared across both floors, including the live lift doors.
type Kit = { name: string, data: string, pattern: string, size: Vector3 }
local kits: { Kit } = {
	{
		name = "Intake",
		data = require("./IntakeMesh"),
		pattern = "^ReceptionDesk$",
		size = Vector3.new(16.1, 0.14, 4.1),
	},
	{
		name = "SampleRack",
		data = require("./SampleRackMesh"),
		pattern = "^Assay bench ",
		size = Vector3.new(8, 0.27, 4),
	},
	{
		name = "PhoneTrim",
		data = require("./PhoneTrimMesh"),
		pattern = "^Hotline ",
		size = Vector3.new(3.65, 4.2, 0.26),
	},
	{ name = "Swivel", data = require("./SwivelMesh"), pattern = "^Swivel ", size = Vector3.new(2.55, 0.5, 2.3) },
	{ name = "Grille", data = require("./GrilleMesh"), pattern = "^Troffer ", size = Vector3.new(3.6, 0.25, 5.72) },
	{ name = "Filing", data = require("./FilingMesh"), pattern = "^Storage ", size = Vector3.new(4.8, 7.2, 3) },
	{
		name = "ClockShell",
		data = require("./ClockShellMesh"),
		pattern = "^Timekeeper ",
		size = Vector3.new(3, 4.6, 0.72),
	},
	{ name = "GateTrim", data = require("./GateTrimMesh"), pattern = "^Gate ", size = Vector3.new(7.56, 9.1, 0.32) },
	{
		name = "LiftTrim",
		data = require("./LiftTrimMesh"),
		pattern = "^Lift[67][NS] ",
		size = Vector3.new(12, 2.6, 0.45),
	},
	{ name = "Couch", data = require("./CouchMesh"), pattern = "^Observation ", size = Vector3.new(9, 0.64, 4) },
	{ name = "Cryo", data = require("./CryoMesh"), pattern = "^Cryostat ", size = Vector3.new(4, 2.3, 2.3) },
}

-- Reserve editable meshes for curved silhouettes. These two fixed fittings
-- consist of axis-aligned mouldings and clock fasteners.
local function plate(p: Part, title: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(920, math.floor(920 * p.Size.Y / p.Size.X))
	gui.LightInfluence = 0.18
	gui.MaxDistance = 80
	gui.Parent = p
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.93, 0.78)
	label.Position = UDim2.fromScale(0.035, 0.11)
	label.TextColor3 = Color3.fromRGB(229, 218, 179)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamMedium
	label.Text = title
	label.Parent = gui
end
local function fixedKit(kit: Kit): Model
	local model = Instance.new("Model")
	local data = HttpService:JSONDecode(kit.data)
	for _, entry in data[2] do
		local vertices = data[1][entry[1]][1]
		local size = Vector3.zero
		for _, point in vertices do
			size = size:Max(vector(point):Abs() * 2)
		end
		local pos = vector(entry[3])
		if kit.name == "Grille" and (size.X < 3 or math.abs(pos.Z) > 0.81 or size.Z > 0.1) then
			continue
		end
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Color = Color3.fromHex(colors[entry[2]])
		p.Material = if entry[2] == "brushed" then Enum.Material.Metal else Enum.Material.SmoothPlastic
		p.CFrame = CFrame.new(pos.X, pos.Y, -pos.Z)
		if kit.name == "ClockShell" and #vertices > 30 then
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(size.Z, size.Y, size.X)
			p.CFrame *= CFrame.Angles(0, math.pi / 2, 0)
		else
			p.Size = size
		end
		if kit.name == "Intake" and math.abs(size.X - 6.01) < 0.01 then
			plate(p, "M E R I D I A N")
		elseif kit.name == "Intake" and math.abs(size.X - 1.526) < 0.01 then
			plate(p, "INTAKE")
		end
		p.Parent = model
	end
	model.WorldPivot = CFrame.identity
	return model
end

local function install(kit: Kit)
	local parent = if kit.name == "Intake" then workspace:FindFirstChild("AftershiftLobbyAtrium") else annex
	if not parent then
		return
	end
	-- Only repeated, curved furniture warrants a live mesh. Keep trim and the
	-- occasional cryostat native, and never allocate for missing fixtures.
	local template: PVInstance? = nil
	for _, model in parent:GetChildren() do
		if not model.Name:match(kit.pattern) then
			continue
		end
		local originals = model:GetChildren()
		for _, anchor in originals do
			if not anchor:IsA("BasePart") then
				continue
			end
			if
				(anchor.Size - kit.size).Magnitude > 0.02
				and not (kit.pattern == "^Gate " and (anchor.Size - Vector3.new(7, 9.1, 0.32)).Magnitude < 0.02)
			then
				continue
			end
			local design: PVInstance = template
				or (if kit.name == "Swivel" or kit.name == "Filing" then bake(kit.data, 1, true) else fixedKit(kit))
			design.Name = "Meridian" .. kit.name
			template = design
			local part = design:Clone() :: PVInstance
			if kit.name == "Cryo" then
				local yaw = if anchor.Position.Z > -10 then math.pi else 0
				part:PivotTo(CFrame.new(anchor.Position) * CFrame.Angles(0, yaw, 0))
			else
				part:PivotTo(
					if kit.name == "SampleRack" then anchor.CFrame * CFrame.new(0, 0.135, 0) else anchor.CFrame
				)
			end
			part.Parent = model
			if kit.name == "GateTrim" then
				anchor:GetPropertyChangedSignal("CFrame"):Connect(function()
					part:PivotTo(anchor.CFrame)
				end)
			end
			for _, old in originals do
				if not old:IsA("BasePart") or old:FindFirstChildOfClass("SurfaceGui") then
					continue
				end
				if
					kit.name == "Swivel"
					or kit.name == "Filing"
					or (kit.name == "Couch" and old == anchor)
					or (kit.name == "ClockShell" and old.Size.Y > 4)
					or (
						kit.name == "Cryo"
						and old.Name == "Cylinder"
						and math.abs(old.Position.X - anchor.Position.X) < 0.1
					)
				then
					hide(old)
				end
			end
		end
	end
	if template then
		template:Destroy()
	end
end
for _, kit in kits do
	local ok, reason = pcall(function()
		install(kit)
		return true
	end)
	if not ok then
		warn("Meridian visual fallback", kit.name, reason)
	end
end

-- The client retains the two hero templates and at most two furniture
-- designs. Allocate spare slots in a stable order, never by trying until OOM.
require("./Controllers/NightArt")(bake, math.max(0, 5 - #live))
