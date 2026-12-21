--!strict
-- Rebuild the two Studio fixtures only on the running server. Preserve tagged anchors.
local HttpService = game:GetService("HttpService")
local geometry = HttpService:JSONDecode(require("./WatchGeometry"))
local palette: { [string]: string } = {
	bone = "DFD8BB",
	bakelite = "202927",
	felt = "255450",
	brushed = "98A69F",
	walnut = "754832",
	glass = "081716",
	record = "FF4218",
	milk = "E4FFF1",
	tube = "102924",
	paint = "81938B",
}
local unit = 3.55
local function label(part: BasePart, title: string, plaque: boolean)
	local face = Instance.new("SurfaceGui")
	face.Face = Enum.NormalId.Front
	face.CanvasSize = if plaque then Vector2.new(940, 128) else Vector2.new(320, 216)
	face.LightInfluence = 0.15
	face.MaxDistance = 45
	face.Parent = part
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(0.94, 0.94)
	text.Position = UDim2.fromScale(0.03, 0.03)
	text.Font = Enum.Font.Code
	text.TextSize = if plaque then 54 else 36
	text.TextWrapped = true
	text.TextColor3 = Color3.fromHex("F1E9CA")
	text.Text = title
	text.Parent = face
end

local function build(anchor: BasePart, room: boolean)
	local model = anchor.Parent
	if not model or not model:IsA("Model") or anchor:GetAttribute("WatchBuilt") then
		return
	end
	if not model.Name:match(if room then "^Surveillance " else "^Sentinel ") then
		return
	end
	anchor:SetAttribute("WatchBuilt", true)
	if room and model.Parent then
		-- Clear the two generic rear workstations in this bay only.
		for _, item in model.Parent:GetChildren() do
			if item:IsA("Model") then
				local pos = item:GetPivot().Position
				if
					(item.Name:match("^Reader 06 ") or item.Name:match("^Swivel "))
					and math.abs(pos.X - 22) < 9
					and math.abs(pos.Z - 29) < 5
				then
					item:Destroy()
				elseif item.Name:match("^04%s+WATCH ") then
					for _, sign in item:GetChildren() do
						if
							sign:IsA("BasePart")
							and sign.Size.X > 14
							and sign.Position.Y > 8
							and sign:FindFirstChildOfClass("SurfaceGui")
						then
							sign:Destroy()
						end
					end
				end
			end
		end
	end
	local origin = if room
		then anchor.CFrame * CFrame.new(0, -2.28, 6.18) * CFrame.Angles(0, math.pi, 0)
		else anchor.CFrame * CFrame.new(0, -0.15 * unit, 1.35)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= anchor then
			child:Destroy()
		end
	end
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Size = if room then Vector3.new(3, 0.15, 1) else Vector3.one * 0.08
	anchor.CFrame = origin * CFrame.new(0, unit * (if room then 0.832 else 0.15), if room then 0.688 * unit else 0)
	for _, row in (if room then geometry.room else geometry.head) do
		local kind: string = row[1]
		local material: string = row[2]
		local p = Instance.new("Part")
		p.Name = kind
		p.Anchored = true
		p.CanTouch = false
		p.CanCollide = room and row[5] > 0.08 and row[6] > 0.1 and row[7] > 0.1
		p.CanQuery = p.CanCollide
		p.CastShadow = room and row[6] > 0.1
		local cf = origin
			* CFrame.new(unit * Vector3.new(if room then -row[3] else row[3], row[4], row[5]))
			* CFrame.Angles(0, row[9], 0)
		local size = Vector3.new(row[6], row[7], row[8]) * unit
		local axis = kind:gsub("^Fixed", "")
		if axis == "X" or axis == "Y" or axis == "Z" then
			p.Shape = Enum.PartType.Cylinder
			if axis == "Y" then
				size = Vector3.new(size.Y, size.X, size.Z)
				cf *= CFrame.Angles(0, 0, math.pi / 2)
			elseif axis == "Z" then
				size = Vector3.new(size.Z, size.Y, size.X)
				cf *= CFrame.Angles(0, math.pi / 2, 0)
			end
		end
		p.Size = size
		p.CFrame = cf
		p.Color = Color3.fromHex(palette[material])
		p.Material = if material == "record" or material == "milk"
			then Enum.Material.Neon
			elseif material == "walnut" then Enum.Material.Wood
			elseif material == "brushed" then Enum.Material.Metal
			else Enum.Material.SmoothPlastic
		if room and row[4] < 0.01 then
			p.Material = Enum.Material.Fabric
		end
		if kind == "Plaque" then
			label(p, "M E R I D I A N    /    04 WATCH", true)
		elseif kind:match("^Screen") then
			label(p, "CAM 0" .. kind:sub(-1) .. "\nSTANDBY", false)
		elseif material == "milk" and size.X > 3 then
			local light = Instance.new("SurfaceLight")
			light.Face = Enum.NormalId.Bottom
			light.Color = p.Color
			light.Range = 11
			light.Brightness = 0.55
			light.Parent = p
		end
		p.Parent = model
	end
end
return build
