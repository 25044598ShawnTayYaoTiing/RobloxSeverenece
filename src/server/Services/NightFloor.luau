--!nonstrict
-- Act-one collision set. Only live server instances are changed.
local V = Vector3.new
local Rig = require("./CharacterRigBuilder")
local Animator = require("./NpcAnimator")
local function build()
	local map = workspace:WaitForChild("AFTERSHIFT")
	local root = Instance.new("Folder")
	root.Name = "NightFloor"
	root.Parent = workspace
	local world: { [string]: any } = { stations = {}, workers = {}, actors = {} }
	local function block(name, pos, size, color, solid, parent)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Position = pos
		p.Color = Color3.fromHex(color or "263C39")
		p.Anchored = true
		p.CanCollide = solid == true
		p.CanTouch = false
		p.CanQuery = solid == true
		p.Material = Enum.Material.Metal
		p.Parent = parent or root
		return p
	end
	local function lettering(p, text)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.LightInfluence = 0.15
			gui.CanvasSize = Vector2.new(480, 146)
			gui.Parent = p
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Size = UDim2.fromScale(1, 1)
			l.Text = text
			l.Font = Enum.Font.Code
			l.TextSize = 37
			l.TextColor3 = Color3.fromHex("D2EACE")
			l.Parent = gui
		end
	end
	local function lamp(p, c)
		p.Material = Enum.Material.Neon
		local l = Instance.new("PointLight")
		l.Color = Color3.fromHex(c)
		l.Range = 13
		l.Brightness = 1
		l.Parent = p
		return l
	end
	local function station(id, title, pos, existing)
		local p = existing
		if not p then
			local base = block(id .. " base", pos - V(0, 1.7, 0), V(2.6, 3.1, 1.56), "51625E", true)
			p = block(id, pos, V(2.85, 1.14, 1.72), "172A29", true)
			base.CastShadow = false
			local relay = id == "Drawer" or id == "Patch" or id == "Field" or id == "Drain" or id == "Shutter"
			p:SetAttribute("Cabinet", if relay then "Relay" else "Terminal")
			if id == "Shelf" then
				base:Destroy()
				p.Transparency = 1
				p.CanCollide = false
				p.CanQuery = false
				p:SetAttribute("Cabinet", nil)
			end
		end
		local q = Instance.new("ProximityPrompt")
		q.ActionText = title
		q.ObjectText = ""
		q.RequiresLineOfSight = false
		q.MaxActivationDistance = 7
		q.HoldDuration = 0.24
		q.Style = Enum.ProximityPromptStyle.Custom
		q.Enabled = false
		q.Parent = p
		world.stations[id] = q
		return p
	end
	world.station = station
	for _, p in map:GetDescendants() do
		if p:IsA("ProximityPrompt") then
			p:Destroy()
		end
	end
	require("./NightLayout")(map, world, block, lettering)
	-- Animate the existing cab doors. A second pair would seal the cross corridor.
	local Tween = game:GetService("TweenService")
	local leaves = {}
	local indicators = {}
	local function trim(leaf, x, y, width, height, color)
		local s = math.sign(leaf.Position.X)
		local p = block("Door detail", V(s * x, y, 72.15), V(width, height, 0.055), color, false, leaf)
		p.CastShadow = false
		leaves[p] = { closed = p.Position, travel = s * leaf.Size.X }
		return p
	end
	for _, part in map["Lift6S 163"]:GetChildren() do
		if part:IsA("BasePart") and part.Name == "Door" then
			leaves[part] = { closed = part.Position, travel = math.sign(part.Position.X) * part.Size.X }
			trim(part, 0.054, 5.8, 0.108, 9.4, "172021")
			trim(part, 0.136, 5.8, 0.042, 9.4, "AB9A7B")
			trim(part, 3.83, 5.8, 0.087, 9.4, "3D4C49")
			trim(part, 2, 1.73, 3.61, 0.91, "73817D")
			for _, y in { 4.48, 4.64 } do
				trim(part, 2, y, 3.6, 0.048, "B5A383")
			end
			local plate = trim(part, 2, 6.3, 2.44, 0.62, "263632")
			lettering(plate, if part.Position.X < 0 then "MERIDIAN" else "LEVEL  06")
			for _, gui in plate:GetChildren() do
				gui.CanvasSize = Vector2.new(480, 122)
				gui.TextLabel.TextSize = 52
			end
			if part.Position.X > 0 then
				for i = 1, 6 do
					local indicator = trim(part, 1.03 + i * 0.28, 6.84, 0.181, 0.065, "33413F")
					indicators[i] = indicator
				end
			end
		end
	end
	world.lift = function(open)
		for leaf, info in leaves do
			local closed, travel = info.closed, info.travel
			Tween:Create(leaf, TweenInfo.new(0.94, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
				Position = if open then closed + V(travel, 0, 0) else closed,
			}):Play()
		end
	end
	local brewer = station("Brew", "Brew coffee", V(-64, 4.5, 62))
	station("Pickup", "Take coffee", nil, brewer)
	local mug = Instance.new("Model")
	mug.Name = "Enamel mug"
	mug.Parent = root
	local rest = CFrame.new(-64.32, 5.055, 61.78)
	local function ceramic(offset, size)
		local part = block("Enamel", rest.Position + offset, size, "EADBBF", false, mug)
		part.Massless = true
		return part
	end
	local cup = ceramic(Vector3.zero, V(0.64, 0.58, 0.58))
	cup.Shape = Enum.PartType.Cylinder
	cup.CFrame = rest * CFrame.Angles(0, 0, math.pi / 2)
	local liquid = ceramic(V(0, 0.321, 0), V(0.014, 0.49, 0.49))
	liquid.Shape = Enum.PartType.Cylinder
	liquid.CFrame = cup.CFrame + V(0, 0.321, 0)
	for _, dy in { -0.15, 0.15 } do
		ceramic(V(-0.37, dy, 0), V(0.22, 0.08, 0.08))
	end
	ceramic(V(-0.475, 0, 0), V(0.08, 0.375, 0.08))
	cup.PivotOffset = CFrame.Angles(0, 0, -math.pi / 2)
	mug.PrimaryPart = cup
	local stream = block("Pour", V(-64.32, 5.52, 61.8), V(0.056, 0.32, 0.056), "63351C")
	local links = {}
	world.coffee = function(step, hand)
		stream.Transparency = if step == "Pour" then 0 else 1
		if step == "Lift" then
			for _, link in links do
				link:Destroy()
			end
			table.clear(links)
			for _, part in mug:GetChildren() do
				part.Anchored = true
			end
			mug:PivotTo(rest)
			liquid.Color = Color3.fromHex("A39C86")
		elseif step == "Pickup" then
			liquid.Color = Color3.fromHex("371E10")
		elseif hand then
			mug:PivotTo(hand.CFrame * CFrame.new(0.12, -hand.Size.Y / 2 + 0.23, -0.68))
			for _, part in mug:GetChildren() do
				local link = Instance.new("WeldConstraint")
				link.Part0 = hand
				link.Part1 = part
				link.Parent = part
				table.insert(links, link)
				part.Anchored = false
			end
		end
	end
	world.coffee("Lift")
	local function strip(name, x, y, z, sx, sy, sz, hex)
		return block(name, V(x, y, z), V(sx, sy, sz), hex, false)
	end
	local function plaque(name, pos, w, title)
		local plate = block(name, pos, V(w, 0.76, 0.1), "172E2E")
		lettering(plate, title)
		for _, surface in plate:GetChildren() do
			surface.CanvasSize = Vector2.new(480, math.round(480 * 0.76 / w))
			surface.MaxDistance = 52
		end
		return plate
	end
	-- INDEX south wall. The Blender counter occupies two bays with a shared splashback.
	block("Oven counter", V(-60.98, 3.62, 62), V(2.85, 4.84, 1.62), "36463F", true).Transparency = 1
	strip("Service back", -62.49, 4.73, 63.1, 6.45, 7.06, 0.18, "586D65")
	for _, x in { -65.64, -59.34 } do
		strip("Galley return", x, 4.73, 61.96, 0.15, 7.06, 2.16, "604635").Material = Enum.Material.Wood
	end
	for i = 0, 5 do
		strip("Ceramic", -62.49, 4.86 + i * 0.45, 62.97, 6.14, 0.426, 0.08, "B6B9A8").Material = Enum.Material.Marble
	end
	strip("Canopy", -62.49, 8.22, 62, 6.5, 0.16, 2.32, "45382D").Material = Enum.Material.Wood
	lamp(strip("Task tube", -62.49, 8.08, 61.16, 5.71, 0.081, 0.1, "FFF1C4"), "FFDFAD").Brightness = 0.36
	local galley = plaque("Galley", V(-62.49, 8.22, 60.75), 4.1, "01   /   GALLEY")
	local ready = strip("Brew lamp", -64.86, 8.22, 60.72, 0.22, 0.22, 0.055, "89948F")
	world.setGalley = function(text)
		local done = text == "COFFEE READY"
		ready.Material = if done then Enum.Material.Neon else Enum.Material.SmoothPlastic
		ready.Color = Color3.fromHex(if done then "B9E8CA" elseif text == "BREWING..." then "DBA755" else "89948F")
		for _, surface in galley:GetChildren() do
			surface.TextLabel.Text = if text:find("GALLEY") then "01   /   GALLEY" else text
		end
	end
	station("Printer", "Collect printout", V(-34, 4.5, 62))
	-- The same printout appears for the whole crew. It leaves the tray on collection.
	local page = block("Attendance", V(-34, 5.5, 61.06), V(1.56, 0.034, 1.7), "EEEAD7", false)
	page.Material = Enum.Material.SmoothPlastic
	page.Transparency = 1
	local ink = Instance.new("SurfaceGui")
	ink.Face = Enum.NormalId.Top
	ink.CanvasSize = Vector2.new(390, 425)
	ink.MaxDistance = 24
	ink.Enabled = false
	ink.Parent = page
	local rows = Instance.new("TextLabel")
	rows.BackgroundTransparency = 1
	rows.Size = UDim2.fromScale(1, 1)
	rows.TextColor3 = Color3.fromHex("293934")
	rows.Font = Enum.Font.Code
	rows.TextSize = 27
	rows.Text =
		"MERIDIAN    /    06\n___________________\n\nATTENDANCE\n\nB. VALE      08:59\nB. VALE      08:59\n\nDUPLICATE   /   02"
	rows.Parent = ink
	local feed = Tween:Create(page, TweenInfo.new(0.64, Enum.EasingStyle.Linear), { Position = V(-34, 5.5, 60.9) })
	local screens = {
		Quota = "CALIBRATE",
		Mail = "1 NEW MAIL",
		Printer = "PRINTING 02",
		Bin = "DUPLICATE",
		Briefing = "MEETING 02",
		Transfer = "TRANSFER",
		Recall = "SIGN IN",
	}
	world.officeState = function(step)
		if step == "Lift" then
			for i, indicator in indicators do
				indicator.Material = Enum.Material.Metal
				indicator.Color = Color3.fromHex("33413F")
				task.delay(2.91 + i * 0.97, function()
					if workspace:GetAttribute("NightPhase") == "Lift" then
						indicator.Material = Enum.Material.Neon
						indicator.Color = Color3.fromHex("FFE2A0")
					end
				end)
			end
		end
		local output = step == "Printer"
		feed:Cancel()
		page.Transparency = if output then 0 else 1
		ink.Enabled = output
		if output then
			page.Position = V(-34, 5.5, 61.84)
			feed:Play()
		end
		for i = 1, 4 do
			local screen = world.stations["CRT" .. i].Parent:FindFirstChildOfClass("SurfaceGui")
			if screen then
				local caption = screens[step]
					or (
						if step == "Lift"
								or step == "Brew"
								or step == "Pour"
								or step == "Pickup"
							then "STANDBY"
							else "OFFLINE"
					)
				screen.CanvasSize = Vector2.new(420, 288)
				screen.TextLabel.Text = string.format("INDEX   /   0%d\n\n> %s", i, caption)
				screen.TextLabel.TextColor3 =
					Color3.fromHex(if step == "Mail" or step == "Bin" then "F6D996" else "ABEDCB")
			end
		end
	end
	station("Bin", "Shred duplicate", V(-22, 4.5, 62))
	station("Drawer", "Search the files", V(-62, 4.5, -13.5)).CFrame *= CFrame.Angles(0, math.pi, 0)
	station("Shelf", "Release the bookcase", V(-50, 4.4, -46))
	world.shelf = block("Rolling archive", V(-50, 5.45, -48), V(6, 8.5, 1.5), "815638", true)
	world.shelf.CFrame *= CFrame.Angles(0, math.pi, 0)
	world.shelf:SetAttribute("Cabinet", "Archive")
	world.shelf:SetAttribute("Closed", world.shelf.CFrame)
	strip("Access", -50, 10.82, -48, 6, 2.24, 0.4, "49372B").CanCollide = true
	local grille = block("Return air", V(-68, 4.48, -60), V(5, 6.6, 0.54), "1E2927", true)
	for i = -3, 3 do
		strip("Louvre", -68, 4.48 + i * 0.84, -59.7, 4.8, 0.29, 0.16, "74867A")
	end
	plaque("Air", V(-68, 8.4, -59.7), 5, "INSPECTION  /  A")
	station("Vent", "Enter service duct", nil, grille)
	station("Patch", "Recover recording", V(43, -3.5, -62)).CFrame *= CFrame.Angles(0, math.pi / 2, 0)
	station("Watch", "Decode recording", V(-41, 4.5, -76)).CFrame *= CFrame.Angles(0, math.pi, 0)
	station("Transit", "Open service stair", nil, world.secret)
	station("Lock", "Tune vault", V(8, -19.7, 46)).CFrame *= CFrame.Angles(0, math.pi, 0)
	world.door = block("B2 isolation", V(0, -17.05, 44), V(12, 11.9, 0.65), "223632", true)
	world.door.CFrame *= CFrame.Angles(0, math.pi, 0)
	world.door:SetAttribute("Closed", world.door.CFrame)
	world.door:SetAttribute("Cabinet", "Vault")
	station("Mix", "Sync sectors", V(-36, -19.7, 30)).CFrame *= CFrame.Angles(0, math.pi, 0)
	station("Field", "Trace cables", V(34, -31.7, -30)).CFrame *= CFrame.Angles(0, math.pi, 0)
	station("Shutter", "Release shutter", V(8, -31.7, -52)).CFrame *= CFrame.Angles(0, math.pi, 0)
	station("Drain", "Unjam hatch", V(22, -31.7, -65)).CFrame *= CFrame.Angles(0, math.pi, 0)
	station("Exit", "Turn release", V(-21, -45.7, 34))
	world.hatch = block("Drain grate", V(15.9, -31, -63), V(0.35, 8, 10), "40514D", true)
	world.hatch.Material = Enum.Material.DiamondPlate
	world.hatch:SetAttribute("Closed", world.hatch.CFrame)
	world.alarm = lamp(block("Beacon", V(0, -24, -46), V(1, 0.5, 1), "AC2A1B"), "FF3013")
	world.alarm.Enabled = false
	world.beam = strip("Rotator", 0, -24, -46, 0.14, 0.11, 0.14, "000000")
	world.beam.Transparency = 1
	world.search = Instance.new("SpotLight")
	world.search.Color = Color3.fromHex("FF3B19")
	world.search.Range = 30
	world.search.Brightness = 5
	world.search.Angle = 55
	world.search.Enabled = false
	world.search.Parent = world.beam
	world.alarm.Parent.Size = V(0.69, 1.08, 1.08)
	world.alarm.Parent.Shape = Enum.PartType.Cylinder
	world.alarm.Parent.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	strip("Beacon mount", 0, -23.15, -46, 0.23, 1.3, 0.23, "282B28")
	for _, id in { "Brew", "Printer", "Bin" } do
		world.stations[id].Parent:SetAttribute("Cabinet", id)
	end
	local staff = Instance.new("Folder")
	staff.Name = "AftershiftNPCs"
	staff.Parent = workspace
	local function person(name, id, pos, mode)
		local r = Rig.buildCorporateR6(name, id, pos, staff)
		r.root.Anchored = true
		Animator.setBaseMode(r.model, mode)
		table.insert(world.actors, r)
		return r
	end
	local pa = Instance.new("Model")
	pa.Name = "Lift intercom"
	pa:SetAttribute("ProfileId", "lift_pa")
	pa.Parent = staff
	block("Head", V(0, 9.7, 75), V(1.86, 0.23, 0.73), "273531", false, pa)
	world.ben = person("Ben Vale", "coworker_2", V(-46, 4.1, 22), "Work")
	for i, x in { -1, 1 } do
		local r = person("Listener " .. i, "coworker_" .. i, V(17 * x, -32, -3), "Work")
		r.model:SetAttribute("WiredDeskWorker", true)
		table.insert(world.workers, r)
	end
	world.guard = Rig.buildSecurityEnforcerR6(V(0, -110, 0), workspace)
	world.guard.root.Anchored = true
	Animator.setBaseMode(world.guard.model, "ProctorPatrol")
	world.spawn = block
	return world
end
return build
