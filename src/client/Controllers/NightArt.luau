--!nonstrict
-- Native fallback and moving fixtures use the same Blender pivots as Service06.
local payload = game:GetService("HttpService"):JSONDecode(require("../NightKit"))
local colors, kits = payload[1], payload[2]
local mats = {
	walnut = Enum.Material.Wood,
	brushed = Enum.Material.Metal,
	iron = Enum.Material.Metal,
	rust = Enum.Material.CorrodedMetal,
	tube = Enum.Material.Neon,
	record = Enum.Material.Neon,
	paper = Enum.Material.SmoothPlastic,
	felt = Enum.Material.Fabric,
	paint = Enum.Material.Metal,
}
local function build(id)
	local model = Instance.new("Model")
	model.Name = "Meridian_" .. id
	for _, row in kits[id] do
		local key, x, y, z, w, h, d, axis = table.unpack(row)
		local p = Instance.new("Part")
		p.Name = key
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = math.min(w, h, d) > 0.1
		p.Color = Color3.fromHex(colors[key])
		p.Material = mats[key] or Enum.Material.SmoothPlastic
		local f = CFrame.new(x, y, z)
		if axis ~= "" then
			p.Shape = Enum.PartType.Cylinder
			if axis == "Y" then
				w, d = d, w
				f *= CFrame.Angles(0, math.pi / 2, 0)
			elseif axis == "Z" then
				w, h = h, w
				f *= CFrame.Angles(0, 0, math.pi / 2)
			end
		end
		p.Size = Vector3.new(w, h, d)
		if key == "glass" and id == "Outfall" then
			p.Reflectance = 0.17
			p.Material = Enum.Material.Glass
		end
		p.CFrame = f
		p.Parent = model
	end
	model.WorldPivot = CFrame.identity
	return model
end
local captions = {
	Lock = "01   02   03\nTUNE SEAL",
	Mix = "WEST    04\nCARRIER",
	Watch = "04 WATCH\nPLAYBACK",
	Transit = "SOUTH LIFT\nB2",
	Exit = "03-B\nRELEASE",
}
local function face(model, anchor)
	local glass = model:FindFirstChild("glass")
	if not glass or not captions[anchor.Name] then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.CanvasSize = Vector2.new(320, 184)
	gui.Face = Enum.NormalId.Front
	gui.MaxDistance = 45
	gui.LightInfluence = 0.08
	gui.Parent = glass
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Code
	text.TextSize = 39
	text.Text = captions[anchor.Name]
	text.Parent = gui
	local q = anchor:FindFirstChildOfClass("ProximityPrompt")
	local function signal()
		text.TextColor3 = Color3.fromHex(if q and q.Enabled then "A2F1C1" else "6A8780")
	end
	if q then
		q:GetPropertyChangedSignal("Enabled"):Connect(signal)
	end
	signal()
end
return function(bake, slots)
	local root = workspace:WaitForChild("NightFloor", 30)
	if not root then
		return
	end
	local templates = {}
	-- NightKit contains native versions of every split Blender asset.
	-- Load a mesh only for a present design with a reserved slot.
	local assets = {
		{ "Brew", script.Parent.Parent.BrewMesh },
		{ "Dictation", script.Parent.Parent.DictationMesh },
		{ "Printer", script.Parent.Parent.PrinterMesh },
		{ "TaskLamp", script.Parent.Parent.TaskLampMesh },
		{ "Bin", script.Parent.Parent.BinMesh },
	}
	for _, asset in assets do
		if slots <= 0 then
			break
		end
		local name = asset[1]
		if root:FindFirstChild(name) then
			local ok, mesh = pcall(bake, require(asset[2]), 1, false)
			if not ok then
				break
			end
			templates[name] = mesh
			slots -= 1
		end
	end
	local function install(anchor)
		local id = anchor:GetAttribute("Cabinet")
		if not id or not kits[id] then
			return
		end
		if templates[id] then
			local detail = templates[id]:Clone()
			detail.Name = "Meridian_" .. id
			detail.CFrame = anchor.CFrame
			detail.Parent = anchor
		else
			local model = build(id)
			model:PivotTo(anchor.CFrame)
			if id == "Terminal" then
				face(model, anchor)
			end
			if id == "Vault" or id == "Archive" then
				anchor:GetPropertyChangedSignal("CFrame"):Connect(function()
					model:PivotTo(anchor.CFrame)
				end)
			end
			model.Parent = anchor
		end
		anchor.LocalTransparencyModifier = 1
		local base = root:FindFirstChild(anchor.Name .. " base")
		if base then
			base.LocalTransparencyModifier = 1
		end
	end
	root.ChildAdded:Connect(install)
	for _, p in root:GetChildren() do
		install(p)
	end
end
