--!nonstrict
-- Runtime assembly. Original Studio-owned models remain in the saved place.
local V, F, M = Vector3.new, CFrame.new, Enum.Material
local yaw = function(a)
	return CFrame.Angles(0, math.rad(a), 0)
end
local function build(map, w, block, lettering)
	local function piece(name, x, y, z, a, b, c, color, material, solid)
		local p = block(name, V(x, y, z), V(a, b, c), color, solid == true)
		p.Material = material or M.SmoothPlastic
		if not solid then
			p.CastShadow = false
		end
		return p
	end
	local function slab(x1, x2, z1, z2, y, material, color)
		return piece("Finish", (x1 + x2) / 2, y - 0.32, (z1 + z2) / 2, x2 - x1, 0.64, z2 - z1, color, material, true)
	end
	local function sign(x, y, z, width, title, angle)
		local p = piece("Directory", x, y, z, width, 1.38, 0.12, "193235", M.Metal)
		p.CFrame *= yaw(angle or 0)
		lettering(p, title)
		for _, gui in p:GetChildren() do
			gui.CanvasSize = Vector2.new(width * 56, 78)
			gui.MaxDistance = 72
			local l = gui.TextLabel
			l.Font = Enum.Font.GothamMedium
			l.TextSize = math.min(39, math.floor(width * 86 / #title))
			l.TextColor3 = Color3.fromHex("E9E3CC")
		end
		-- Hang the freestanding wayfinding blades from the nearest ceiling.
		if y < 0 and width >= 5 and z ~= -53.5 then
			local ceiling = if y < -9 then -9.64 elseif y < -5 then -6.8 else 0.54
			if z == 62 or z == 74 then
				ceiling = y + 3.75
			end
			for _, s in { -1, 1 } do
				local drop = ceiling - y - 0.69
				if drop > 0 then
					local pos = p.CFrame * V(s * width * 0.38, 0.69 + drop / 2, 0)
					piece("Hanger", pos.X, pos.Y, pos.Z, 0.067, drop, 0.067, "909588", M.Metal)
				end
			end
		end
		return p
	end
	local function light(x, y, z, length, tint, range)
		piece("Recess", x, y + 0.13, z, 3.7, 0.28, length + 0.4, "364340", M.Metal)
		local p = piece("Diffuser", x, y - 0.04, z, 3.36, 0.11, length, tint, M.Neon)
		local l = Instance.new("SurfaceLight")
		l.Face = Enum.NormalId.Bottom
		l.Range = range or 26
		l.Angle = 136
		l.Brightness = 1.45
		l.Color = p.Color
		l.Parent = p
		return l
	end
	local function wall(x1, z1, x2, z2, y, h, color, mat)
		return piece(
			"Partition",
			(x1 + x2) / 2,
			y + h / 2,
			(z1 + z2) / 2,
			math.max(0.4, math.abs(x1 - x2)),
			h,
			math.max(0.4, math.abs(z1 - z2)),
			color or "495653",
			mat or M.Concrete,
			true
		)
	end
	local function office(x, z, X, Z, panel)
		wall(x, z, X, Z, 1.2, 13, panel and "775440" or "D5D3BC", panel and M.Wood or M.SmoothPlastic)
		for _, band in
			{ { 3.0, 3.6, "728D83" }, { 1.48, 0.56, "203331" }, { 4.87, 0.14, "324744" }, { 13.9, 0.48, "2A3936" } }
		do
			piece(
				"Dado",
				(x + X) / 2,
				band[1],
				(z + Z) / 2,
				math.abs(x - X) + (if band[1] == 1.48 then 0.53 else 0.47),
				band[2],
				math.abs(z - Z) + (if band[1] == 1.48 then 0.53 else 0.47),
				band[3],
				M.Metal
			)
		end
	end
	local function fixture(id, x, y, z, angle)
		local p = piece(id, x, y, z, 0.15, 0.15, 0.15, "000000")
		p.Transparency = 1
		p.CFrame *= yaw(angle or 0)
		p:SetAttribute("Cabinet", id)
		return p
	end
	local function place(m, p)
		local old = m:GetBoundingBox()
		m:PivotTo(m:GetPivot() + p - old.Position)
	end
	local function align(m, part, cf)
		m:PivotTo(cf * part.CFrame:Inverse() * m:GetPivot())
	end
	local spare = Instance.new("Folder")
	spare.Name = "OriginalAnnex"
	spare.Parent = game.ServerStorage
	local cab = map["Lift6S 163"]
	local watch = map["Surveillance 139"]
	local cameras = {}
	for _, a in game.CollectionService:GetTagged("AftershiftCamera") do
		cameras[a:GetAttribute("CameraId")] = a
	end
	local desks, chairs, storage, benches = {}, {}, {}, {}
	for _, m in map:GetChildren() do
		if not m:IsA("Model") then
			continue
		end
		local name = m.Name
		local pos = m:GetBoundingBox().Position
		if pos.Z > 120 or m == cab or m == watch or name:match("^Sentinel ") then
			continue
		end
		if name:match("^Reader 06 ") and m:FindFirstChild("Wood") then
			table.insert(desks, m)
		elseif name:match("^Swivel ") then
			table.insert(chairs, m)
		elseif name:match("^Storage ") then
			table.insert(storage, m)
		elseif pos.Y > 0 and (name:match("^Assay bench ") or name:match("^Cryostat ")) then
			table.insert(benches, m)
		else
			m.Parent = spare
		end
	end
	-- Preserve the furnished ASSAY island as a group.
	for _, m in benches do
		local cf, size = m:GetBoundingBox()
		place(m, V(cf.X + 41, 1.2 + size.Y / 2, cf.Z + 40))
	end
	local function byName(a, b)
		return a.Name < b.Name
	end
	table.sort(desks, byName)
	table.sort(chairs, byName)
	table.sort(storage, byName)
	local dy = 23.55
	cab:PivotTo(cab:GetPivot() + V(0, 0, dy))
	local console = watch:FindFirstChildWhichIsA("BasePart")
	for _, part in watch:GetDescendants() do
		if part:HasTag("AftershiftCctvConsole") then
			console = part
		end
	end
	-- WatchFixtures builds toward local +Z. Face the entrance, with the back against the north wall.
	watch:PivotTo(F(-50, 4.12, -80.8) * yaw(180) * F(-console.Position) * watch:GetPivot())
	local shots = {
		{ 0, 12, 61, 0 },
		{ 0, 12, -33, 180 },
		{ -17, 12, 10, 225 },
		{ -38, 12, -13, 45 },
		{ 21, 12, 39, -20 },
		{ -40, 12, -58, 28 },
		{ 40, 12, -49, 0 },
		{ 16, 11.5, 58, 180 },
	}
	for i, a in shots do
		local p = cameras[string.format("CAM-%02d", i)]
		if p then
			align(p.Parent, p, F(a[1], a[2], a[3]) * yaw(a[4]))
		end
	end
	for i, m in desks do
		local x = ({ -52, -32, -52, -32, 44, 62, 32, 63, 38, -68, 68 })[i]
		local z = ({ 20, 20, 38, 38, -66, -66, 31, 38, 31, 18, -10 })[i]
		if i == 7 or i == 8 or i == 9 or not x then
			m.Parent = spare
			continue
		end
		align(m, m.Wood, F(x, 4, z))
		if i <= 4 then
			w.station("CRT" .. i, "Sign in  /  0" .. i, nil, m:FindFirstChild("Reader") or m.Wood)
			local screen = m:FindFirstChild("Reader")
			if screen then
				local gui = screen:FindFirstChildOfClass("SurfaceGui")
				if gui then
					gui.MaxDistance = 51
					gui.Brightness = 1.6
				end
			end
			local deskLamp = fixture("TaskLamp", x + 3, 4.16, z - 0.85, 180)
			local socket = Instance.new("Attachment")
			socket.Position = V(0, 1.46, -0.65)
			socket.Parent = deskLamp
			local pool = Instance.new("PointLight")
			pool.Color = Color3.fromHex("FFE8B6")
			pool.Range = 6
			pool.Brightness = 0.7
			pool.Parent = socket
		end
	end
	for i, m in chairs do
		local desk = desks[i]
		if not desk or desk.Parent ~= map then
			m.Parent = spare
			continue
		end
		local _, size = m:GetBoundingBox()
		place(m, desk.Wood.Position + V(0, 1.2 + size.Y / 2 - 4, 3.8))
	end
	-- The drawers face local +Z. The original bays faced across X.
	for i, m in storage do
		local x, z = -76 + (i - 1) * 5.1, -9
		if i > 12 then
			x, z = 32 + (i - 13) * 5.2, -81
		elseif i > 7 then
			x, z = -74 + (i - 8) * 5.2, 2.1
		end
		for _, case in m:GetChildren() do
			if case:IsA("BasePart") and (case.Size - V(4.8, 7.2, 3)).Magnitude < 0.02 then
				align(m, case, F(x, 4.835, z) * yaw(if i <= 7 then 180 else 0))
				break
			end
		end
	end

	-- Clear widths leave the service stairs entirely outside the occupied floor.
	slab(-84, 84, -84, 54, 1.2, M.Concrete, "ACAFA4")
	slab(-84, 20, 54, 84, 1.2, M.Concrete, "ACAFA4")
	slab(52, 84, 54, 84, 1.2, M.Concrete, "ACAFA4")
	slab(-84, 84, -84, 84, 14.84, M.SmoothPlastic, "BCC4B9")
	for _, rect in { { -83, -8, 0, 64 }, { -83, -28, -82, -6 }, { 28, 83, -82, -48 }, { 10, 46, 4, 46 } } do
		slab(rect[1], rect[2], rect[3], rect[4], 1.235, M.Fabric, "486965")
	end
	for _, s in { -1, 1 } do
		office(84 * s, -84, 84 * s, 84)
		office(-84, 84 * s, 84, 84 * s)
		for _, z in { { -84, -46 }, { -34, -22 }, { -10, 10 }, { 22, 44 }, { 56, 72 } } do
			if s == -1 and z[1] == -10 then
				office(-8, -10, -8, -5)
				office(-8, 5, -8, 10)
			else
				office(8 * s, z[1], 8 * s, z[2])
			end
		end
		piece("Brass inlay", s * 5.8, 1.224, -4, 0.13, 0.024, 150, "BDA16D", M.Metal)
	end
	-- Leave a full turn for staff crossing between Archives and INDEX.
	office(-84, 0, -15, 0, true)
	office(-84, 64, -8, 64, true)
	office(-84, -48, -53, -48, true)
	office(-47, -48, -28, -48, true)
	office(-28, -84, -28, -48)
	office(-28, -32, -28, -6)
	office(8, 4, 46, 4, true)
	office(46, 4, 46, 46)
	office(8, 46, 46, 46, true)
	office(52, 4, 84, 4)
	office(52, 46, 84, 46)
	office(8, -48, 41, -48, true)
	office(51, -48, 84, -48, true)
	office(28, -84, 28, -48)
	office(8, -30, 84, -30)
	office(8, -2, 84, -2)
	office(20, 54, 84, 54)
	office(-84, 72, -6, 72, true)
	office(6, 72, 12, 72, true)
	office(20, 72, 52, 72, true)
	office(12, 72, 12, 84)
	office(20, 54, 20, 72)
	office(52, 54, 52, 84)
	require("./NightInteriors")(piece, sign, light, fixture)
	sign(46, 10.8, -48, 10, "M.  CRANE")
	sign(-50, 11, -48, 11, "04    RECORDS")
	sign(-62, 9.36, -10.5, 11, "ARCHIVES    /    A–F")
	sign(-29, 8.5, 63.5, 14, "COPY   /   DISPOSAL")
	sign(63, 10, 4.39, 10, "03    ASSAY")
	for x = -78, 78, 12 do
		piece("Grid", x, 14.14, 0, 0.075, 0.1, 168, "616861", M.Metal)
	end
	for z = -78, 78, 12 do
		piece("Grid", 0, 14.14, z, 168, 0.1, 0.075, "616861", M.Metal)
	end
	for z = -72, 72, 16 do
		light(0, 13.78, z, 7, "E6F4E9")
	end
	for _, x in { -68, -46, -23, 24, 44, 66 } do
		for _, z in { -68, -40, -16, 14, 34, 54 } do
			if not (x > 18 and z == 54) then
				light(x, 13.78, z, 6, x < 0 and z < 0 and "ABC4BF" or "FFEAC8")
			end
		end
	end
	light(16, 13.78, 67, 4, "C2D3CB", 18)
	light(16, 13.78, 77, 4, "FFDBA6", 20)
	light(-50, 13.78, -74, 4, "DDE6CD", 22)
	light(-63, 13.78, 58, 4, "FFEDC9", 20)
	light(-35, 13.78, 59, 4, "FFF2D1", 20)
	light(-60, 13.78, -16, 4, "D2EBDE", 22)
	sign(-41, 9.3, -80.8, 5.2, "B2    /    DECODE")
	-- Boardroom table, evidence tray and Crane's listening bay.
	local function tableAt(x, z, width, depth)
		piece("Veneer", x, 4.02, z, width, 0.34, depth, "754D38", M.Wood, true)
		piece("Shadow line", x, 3.77, z, width - 0.2, 0.17, depth - 0.2, "262D2D", M.Metal)
		for _, s in { -1, 1 } do
			piece("Pedestal", x + s * (width / 2 - 1.75), 2.55, z, 1.2, 2.7, depth - 0.7, "323C39", M.Metal, true)
		end
	end
	tableAt(28, 24, 10, 21)
	for i = 1, 5 do
		for _, s in { -1, 1 } do
			local z = 12 + i * 4
			local x = 28 + s * 6.35
			piece("Chair", x, 2.24, z, 2, 2, 2.25, "214040", M.Fabric, true).Transparency = 1
			fixture("Visitor", x, 1.235, z, s * 90)
			piece("Agenda", 28 + s * 3.2, 4.21, z, 1.8, 0.03, 1.36, "D5CEB1")
		end
	end
	w.station("Briefing", "Play announcement", nil, fixture("Dictation", 28, 4.2, 24, 90))
	tableAt(60, -55, 17, 4)
	fixture("Dictation", 60, 4.2, -55, 180)
	fixture("TaskLamp", 66, 4.2, -55, 180)
	for i = 0, 15 do
		piece("Fluting", 72 + i * 0.65, 7.6, -82, 0.33, 12.8, 1, "764F3C", M.Wood)
	end
	w.briefingDoor = piece("Briefing pocket door", 8, 6.24, 28, 0.32, 10, 12, "574033", M.Wood)
	w.briefingDoor:SetAttribute("Closed", w.briefingDoor.CFrame)
	sign(28, 8, 4.45, 19, "ATTENDANCE    /    05 PRESENT")
	w.secret = piece("Service panel", 16, 7.7, 72, 8, 13, 0.46, "775440", M.Wood, true)
	w.secret:SetAttribute("Closed", w.secret.CFrame)
	local function movable(p)
		local path = Instance.new("PathfindingModifier")
		path.PassThrough = true
		path.Parent = p
	end
	movable(w.secret)
	w.slide = function(p, delta, time)
		local start = p:GetAttribute("Closed") or p.CFrame
		p:SetAttribute("Closed", start)
		game.TweenService
			:Create(
				p,
				TweenInfo.new(time or 1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{ CFrame = start + delta }
			)
			:Play()
	end

	-- Each stair uses one continuous walk surface and non-colliding concrete nosings.
	local function stairs(x1, z1, y1, x2, z2, y2, width)
		local a, b = V(x1, y1, z1), V(x2, y2, z2)
		local cf = CFrame.lookAt((a + b) / 2, b)
		local ramp = piece("Stair", 0, 0, 0, width, 0.4, (a - b).Magnitude, "576460", M.Concrete, true)
		ramp.CFrame = cf * F(0, -0.2, 0)
		for i = 0, 15 do
			local pos = a:Lerp(b, i / 16)
			local step = piece("Tread", pos.X, pos.Y - 0.21, pos.Z, width, 0.42, 1.4, "83857A", M.Concrete)
			step.CFrame = CFrame.lookAt(pos, V(x2, pos.Y, z2)) * F(0, -0.21, -0.68)
		end
		for _, side in { -1, 1 } do
			local rail = piece("Handrail", 0, 0, 0, 0.18, 0.18, (a - b).Magnitude, "CCAB73", M.Metal)
			rail.CFrame = cf * F(side * (width / 2 - 0.25), 0, 0) + V(0, 3.2, 0)
			for i = 0, 4 do
				local pos = a:Lerp(b, i / 4) + cf.RightVector * side * (width / 2 - 0.25)
				piece("Stanchion", pos.X, pos.Y + 1.6, pos.Z, 0.13, 3.2, 0.13, "334441", M.Metal)
			end
		end
	end
	stairs(20, 78, 1.2, 44, 78, -6.8, 8)
	slab(44, 52, 66, 82, -6.8, M.Concrete, "657270")
	stairs(44, 70, -6.8, 20, 70, -14.9, 8)
	slab(12, 20, 58, 74, -14.9, M.Concrete, "657270")
	stairs(20, 62, -14.9, 44, 62, -23, 8)
	slab(44, 52, 50, 66, -23, M.Concrete, "657270")
	for _, z in { 66, 74 } do
		wall(20, z, 44, z, -23, 24, "445250")
	end
	for _, z in { 58, 82 } do
		wall(12, z, z == 58 and 44 or 52, z, -23, 24, "445250")
	end
	for _, x in { 12, 52 } do
		wall(x, 58, x, 82, -23, 24, "445250")
	end
	wall(12, 74, 20, 74, -14.9, 15)
	wall(12, 58, 12, 72, -23, 14)
	wall(12, 54, 12, 72, 1.2, 13)
	wall(20, 54, 52, 54, -9, 10)

	sign(48, -1.4, 74, 6, "STAIR   1", 90)
	sign(16, -9.3, 62, 6, "STAIR   2", 90)
	light(46, 1, 77, 3, "F8C685", 19)
	light(16, -3, 67, 4, "B3D8D0", 21)
	light(38, -4, 62, 4, "8BABA4", 24)
	-- A slotted inspection run under the floor. Entry and exit are one-way hatches.
	slab(-56, 48, -65, -59, -6.8, M.DiamondPlate, "333D3C")
	for _, z in { -65, -59 } do
		wall(-56, z, 48, z, -6.8, 7, "435252", M.Metal)
	end
	for _, x in { -56, 48 } do
		wall(x, -65, x, -59, -6.8, 7)
	end
	for i = -6, 5 do
		piece("Service seam", i * 8, -0.36, -62, 0.16, 0.3, 6, "222926", M.Metal)
		if i % 3 == 0 then
			light(i * 8, -0.6, -62, 1.5, "B7D2B1", 15)
		end
	end
	sign(43, -2, -62, 5, "M.C.  /  REC", 90)

	-- Lower hall. North is negative Z. Lower empty volume isolates the outfall.
	slab(-48, 48, -72, 56, -9, M.Concrete, "293736")
	slab(-48, 12, 56, 72, -9, M.Concrete, "293736")
	slab(-48, 48, 44, 58, -23, M.Concrete, "626E68")
	slab(-48, 12, 58, 72, -23, M.Concrete, "626E68")
	slab(-48, 48, 28, 44, -23, M.DiamondPlate, "475758")
	slab(-48, 48, -56, 28, -35, M.Concrete, "3F514F")
	slab(-48, -26, -72, -56, -35, M.Concrete, "435451")
	slab(16, 48, -72, -56, -35, M.Concrete, "435451")
	slab(-26, 16, -72, -68, -35, M.Concrete, "435451")
	slab(-26, 16, -58, -56, -35, M.Concrete, "435451")
	for _, x in { -48, 48 } do
		wall(x, -72, x, 56, -35, 26)
	end
	wall(-48, 56, -48, 72, -23, 14)
	wall(-48, 72, 12, 72, -23, 14)
	wall(-48, -72, 48, -72, -35, 26)
	for _, s in { -1, 1 } do
		wall(6 * s, 44, 48 * s, 44, -23, 14)
		wall(6 * s, -54, 48 * s, -54, -35, 26)
		stairs(40 * s, 28, -23, 40 * s, 2, -35, 10)
		piece("Guard rail", 19.6 * s, -19.7, 28, 30, 0.19, 0.19, "CFB477", M.Metal, true)
		piece("Guard mesh", 19.6 * s, -21.45, 28, 30, 3, 0.17, "435553", M.DiamondPlate, true)
	end
	piece("Guard", 0, -21.38, 28, 10, 3.24, 0.18, "435553", M.Metal, true)
	wall(-6, 44, 6, 44, -11.1, 2.1)
	wall(-6, -54, 6, -54, -24, 15)
	w.shutter = piece("Isolation shutter", 0, -29.5, -54, 12, 11, 0.54, "606864", M.DiamondPlate, true)
	w.shutter:SetAttribute("Closed", w.shutter.CFrame)
	piece("Seat", -28, -21.95, 58, 10, 2.1, 3.6, "455B56", M.Fabric, true)
	piece("Seat back", -28, -20.6, 59.8, 10, 4.8, 0.45, "364B48", M.Fabric)
	sign(-28, -16, 60, 12, "RECALL  /  WAIT HERE")
	sign(0, -12, 44.58, 10, "07    RECALL")
	sign(-28, -15, 36, 12, "A   /   CONTROL")
	sign(33, -26, -35, 10, "B   /   FIELD")
	sign(0, -24, -53.5, 12, "OUTFALL    3B")
	light(-28, -10, 55, 5, "E5C7A2")
	light(0, -10, 51, 6, "A9C8BD")
	light(35, -10, 52, 6, "B5D2CA")
	light(-35, -10, 34, 6, "C9E0DB")
	light(36, -10, 34, 6, "C9E0DB")
	-- A dim perimeter independent of the sequential desk lights. Players can
	-- follow the wall from the gallery stairs even when the rows go dark.
	for _, s in { -1, 1 } do
		for _, z in { 19, -5, -29, -49 } do
			local x = s * 47.26
			piece("Cable chase", x, -22.35, z, 1.07, 25.3, 1.57, "495957", M.Metal)
			piece("Guard", x - s * 0.63, -27.4, z, 0.33, 4.31, 1.72, "273632", M.Metal)
			local lamp = piece("Marker", x - s * 0.87, -27.4, z, 0.19, 3.72, 0.49, "EDD4A2", M.Neon)
			local spill = Instance.new("PointLight")
			spill.Color = lamp.Color
			spill.Range = 18
			spill.Brightness = 0.95
			spill.Parent = lamp
		end
		piece("Guide", s * 37, -34.973, -26, 0.15, 0.032, 52, "D4AE70", M.Metal)
		piece("Service trunk", s * 46.73, -22, -13, 0.78, 1.42, 80, "485853", M.Metal)
		piece("Guide", s * 4.37, -34.97, -17, 0.12, 0.034, 73, "B29867", M.Metal)
	end
	light(0, -12, -50, 3.2, "E2B88D", 31).Brightness = 1.11
	w.banks = {}
	for r = 1, 6 do
		local z = 30 - 12 * r
		local bank = {}
		for _, x in { -24, 0, 24 } do
			local l = light(x, -12, z, 7, "B9E5DC", 35)
			l.Enabled = false
			l.Parent.Material = M.Metal
			table.insert(bank, l)
			do
				piece("Drop rod", x, -10.4, z, 0.24, 2.9, 0.24, "485653", M.Metal)
			end
		end
		for c, x in { -27, -17, -7, 7, 17, 27 } do
			local label = string.char(64 + r) .. c
			piece("Bench " .. label, x, -33.32, z, 7, 3.36, 3, "263730", M.Metal, true).Transparency = 1
			piece("Monitor", x, -30.52, z - 0.25, 3.1, 2.19, 2, "747E72", M.Metal, true).Transparency = 1
			fixture("RecallDeck", x, -35, z, 180)
			local panel = sign(x, -30.52, z + 0.91, 2.64, label)
			panel.Color = Color3.fromHex("102420")
			for _, g in panel:GetChildren() do
				g.Enabled = false
				table.insert(bank, g)
			end
			piece("Spine", x, -19.59, z - 0.45, 0.16, 19.94, 0.16, "181E1E", M.Metal)
		end
		table.insert(w.banks, bank)
	end
	w.setBank = function(i, on)
		for _, l in w.banks[i] do
			l.Enabled = on
			if l:IsA("SurfaceGui") then
				continue
			end
			l.Parent.Material = if on then M.Neon else M.Metal
			l.Parent.Color = Color3.fromHex(if on then "B9E5DC" else "253433")
		end
	end
	stairs(16, -63, -35, -16, -63, -49, 10)
	slab(-26, -16, -68, -58, -49, M.Concrete, "364846")
	slab(-26, -16, -58, 38, -49, M.Concrete, "364846")
	slab(-26, -16, -58, 38, -41, M.Concrete, "293738")
	for _, x in { -26, -16 } do
		wall(x, -58, x, 38, -49, 8)
	end
	wall(-26, -68, -26, -58, -49, 14)
	wall(-26, -68, 16, -68, -49, 14)
	wall(-26, 38, -16, 38, -49, 8)
	for i = 0, 11 do
		fixture("Outfall", -21, -49, -54 + i * 8)
		if i % 3 == 0 then
			light(-21, -41.83, -54 + i * 8, 1.8, "EDB37F", 19)
		end
	end
	light(19, -15, -62, 6, "FFC981", 34)
	light(-12, -29, -63, 4, "DB8755", 28)
	for i = 1, 2 do
		local p = piece(
			"Access ring",
			-21,
			-44.4,
			37.6 - i * 0.25,
			0.3,
			6.7 - i,
			6.7 - i,
			i == 1 and "8D8167" or "182523",
			M.Metal
		)
		p.Shape = Enum.PartType.Cylinder
		p.CFrame *= yaw(90)
	end
	for i = -2, 2 do
		piece("Rung", -21, -44.45 + i * 0.85, 36.8, 2.2, 0.12, 0.23, "B7A176", M.Metal)
	end
	-- Anchors refer to actor stand positions, not the centre of cabinets.
	local anchors = Instance.new("Folder")
	anchors.Name = "NightLayout"
	anchors.Parent = workspace
	local function mark(id, x, y, z, tx, tz, zone)
		local p = block(id, V(x, y, z), V(0.1, 0.1, 0.1), "000000", false, anchors)
		p.Transparency = 1
		p.CFrame = CFrame.lookAt(p.Position, V(tx, y, tz))
		p:SetAttribute("AnchorId", id)
		p:SetAttribute("AcousticZone", zone or (y < 0 and "B2Hall" or "MainOffice"))
		p:AddTag("AftershiftAnchor")
	end
	for _, a in
		{
			{ "Index.BenDesk", -46, 4.1, 22, -52, 20 },
			{ "Index.ElenaDesk", -26, 4.1, 22, -32, 20 },
			{ "Index.DariaPost", -4, 4.1, 34, 4, 34 },
			{ "Index.Galley", -61, 4.1, 57, -64, 62 },
			{ "Index.Printer", -35, 4.1, 57, -34, 62 },
			{ "Index.Shredder", -21, 4.1, 57, -22, 62 },
			{ "Briefing.Entrance", 12, 4.1, 16, 28, 24 },
			{ "Archives.Drawers", -62, 4.1, -18, -62, -12, "ArchiveRoom" },
			{ "Archives.Shelf", -50, 4.1, -44, -50, -48, "ArchiveRoom" },
			{ "Assay.Bench", 56, 4.1, 10, 63, 15 },
			{ "Watch.Console", -50, 4.1, -73, -50, -78, "ArchiveRoom" },
			{ "Executive.Desk", 52, 4.1, -65, 44, -66, "ExecutiveOffice" },
			{ "Executive.Threshold", 46, 4.1, -50, 46, -40, "ExecutiveOffice" },
			{ "Spine.North", 0, 4.1, -40, 0, 40 },
			{ "Spine.Center", 0, 4.1, 4, 0, -40 },
			{ "Spine.South", 0, 4.1, 55, 0, -40 },
			{ "Recall.SeraBench", -28, -18.98, 57.6, -28, 44 },
			{ "Recall.Vault", 0, -20, 50, 0, 44 },
			{ "Recall.Balcony", 0, -20, 33, 0, -20 },
			{ "Recall.Drain", 21, -32, -63, -20, -63, "EscapeTunnel" },
			{ "Recall.Workstation.1", -17, -32, -3, -17, -6 },
			{ "Recall.Workstation.2", 17, -32, -3, 17, -6 },
			{ "Recovery.Central", 0, 2, 24, 0, 0 },
			{ "Recovery.Index", -23, 2, 36, -22, 32 },
			{ "Recovery.Audit", -38, 2, -22, -38, -23, "ArchiveRoom" },
			{ "Recovery.Assay", 55, 2, 10, 55, 15 },
			{ "Recovery.Watch", -48, 2, -58, -48, -60 },
			{ "Recovery.B2", 0, -22, 50, 0, 48 },
		}
	do
		mark(table.unpack(a))
	end
	for i = 1, 3 do
		local node = anchors[({ "Spine.North", "Spine.Center", "Spine.South" })[i]]
		node:SetAttribute("Order", i)
		node:AddTag("AftershiftPatrolNode")
	end
	-- Keep the authoring contract in the source place. Retire only the old floor pins in play.
	for _, pin in game.CollectionService:GetTagged("AftershiftPatrolNode") do
		if
			pin:IsA("BasePart")
			and pin:IsDescendantOf(map)
			and pin.Material == M.SmoothPlastic
			and math.abs(pin.Position.Y - 1.42) < 0.02
		then
			pin:Destroy()
		end
	end
end
return build
