--!nonstrict
-- Finish the openings on the existing partition lines, outside the clear path.
local M = Enum.Material
local steel, walnut, brass = "334340", "84563C", "C2A875"
return function(part, sign, light, fixture)
	local function entrance(side, z, name, width)
		local x = 8 * side
		part("Transom", x, 12.22, z, 0.53, 3.95, width, "C9CCB8")
		part("Soffit", x, 10.24, z, 1.06, 0.28, width + 0.83, steel, M.Metal)
		part("Veneer", x, 11.46, z, 0.68, 2.19, width + 0.82, walnut, M.Wood)
		for _, s in { -1, 1 } do
			local endZ = z + s * (width / 2 + 0.19)
			part("Jamb", x, 5.72, endZ, 0.86, 9.01, 0.63, walnut, M.Wood)
			part("Reveal", x, 5.72, endZ - s * 0.31, 0.68, 9.01, 0.12, steel, M.Metal)
			part("Shoe", x, 1.87, endZ, 0.9, 1.34, 0.65, "737E76", M.Metal)
			sign(x + s * 0.42, 11.45, z, width - 1.1, name, 90)
		end
		part("Threshold", x, 1.246, z, 0.83, 0.034, width - 0.2, brass, M.Metal)
		local lamp = part("Downlight", x, 10.085, z, 0.36, 0.055, width * 0.58, "F9ECCA", M.Neon)
		local wash = Instance.new("SurfaceLight")
		wash.Face = Enum.NormalId.Bottom
		wash.Range = 12
		wash.Angle = 115
		wash.Brightness = 0.72
		wash.Color = lamp.Color
		wash.Parent = lamp
	end
	for _, d in
		{
			{ -1, 50, "01    INDEX     /     COFFEE" },
			{ -1, 16, "01    INDEX     /     CRT" },
			{ 1, 50, "03    ASSAY" },
			{ 1, 16, "02    BRIEFING" },
			{ 1, -16, "DISTRIBUTION" },
			{ -1, -16, "ARCHIVES" },
			{ -1, -40, "04    RECORDS" },
			{ 1, -40, "EXECUTIVE" },
		}
	do
		entrance(d[1], d[2], d[3], 12)
	end
	entrance(-1, 0, "INDEX    /    FILES", 10)

	for _, s in { -1, 1 } do
		for _, z in { -58, 33 } do
			part("Service door", 7.62 * s, 5.8, z, 0.34, 9.2, 6, "486360", M.Metal, true)
			for _, k in { -1, 1 } do
				part("Lining", 7.55 * s, 5.94, z + k * 3.07, 0.64, 9.47, 0.24, steel, M.Metal)
			end
			part("Head", 7.55 * s, 10.55, z, 0.64, 0.27, 6.38, steel, M.Metal)
			part("Kick", 7.43 * s, 1.94, z, 0.08, 1.26, 5.83, "84928C", M.Metal)
			part("Escutcheon", 7.36 * s, 4.9, z + 2.4, 0.2, 1.22, 0.45, brass, M.Metal)
			part("Lever", 7.2 * s, 5, z + 1.98, 0.22, 0.17, 1.07, "D4C5A8", M.Metal)
			part("Light frame", 7.39 * s, 8.03, z, 0.17, 2.2, 3.22, steel, M.Metal)
			part("Reeded glass", 7.285 * s, 8.03, z, 0.06, 1.94, 2.96, "809895", M.Glass)
			for i = -3, 3 do
				part("Reed", 7.24 * s, 8.03, z + i * 0.39, 0.04, 1.91, 0.04, "A4AEA1", M.Metal)
			end
			sign(7.36 * s, 5.93, z, 3.72, "STAFF ONLY", 90)
		end
		for _, z in { 40, -28 } do
			local direction = if z > 0
				then (if s < 0 then "INDEX" else "ASSAY")
				else (if s < 0 then "ARCHIVES" else "EXECUTIVE")
			sign(s * 7.68, 7.14, z, 6.4, direction, 90)
			part("Index bar", s * 7.67, 6.37, z, 0.14, 0.1, 6.4, brass, M.Metal)
		end
	end
	-- End wall. One stopped office clock, also visible down the axis of camera 01.
	part("Feature wall", 0, 7.73, -83.48, 15, 12.92, 0.55, walnut, M.Wood)
	for i = -9, 9 do
		part("Reeded oak", i * 0.78, 7.73, -83.11, 0.22, 12.92, 0.21, "543F33", M.Wood)
	end
	sign(0, 5.55, -82.89, 13, "M E R I D I A N     /     06")
	for i, v in { { 2.9, steel }, { 2.52, "E8E4CC" } } do
		local p = part("Clock", 0, 9, -83.01 + i * 0.14, 0.15, v[1], v[1], v[2])
		p.Shape = Enum.PartType.Cylinder
		p.CFrame *= CFrame.Angles(0, math.pi / 2, 0)
	end
	part("Minute", 0.45, 9, -82.6, 1, 0.082, 0.082, steel)
	part("Hour", 0, 8.68, -82.6, 0.108, 0.73, 0.07, steel)
	light(0, 13.77, -79, 3, "E3D9BC", 15)

	-- Frosted clerestory glazing with mullions and overhanging sills.
	for _, bay in { { -83.47, 31, 6, 1 }, { 45.54, 25, 4, -1 }, { 83.52, -16, 3, -1 }, { 83.52, -66, 3, -1 } } do
		local x, z, n, s = table.unpack(bay)
		local span = n * 8
		part("Light well", x, 8.67, z, 0.18, 6.94, span, "A7BFB4", M.Neon)
		for j = 0, n do
			part("Mullion", x + s * 0.16, 8.67, z - span / 2 + j * 8, 0.22, 7, 0.18, steel, M.Metal)
		end
		for _, y in { 5.18, 10.21, 12.11 } do
			part("Rail", x + s * 0.18, y, z, 0.35, 0.18, span + 0.26, steel, M.Metal)
		end
		part("Sill", x + s * 0.3, 5, z, 0.91, 0.18, span + 0.62, walnut, M.Wood)
		for j = 1, 6 do
			part("Louvres", x + s * 0.32, 12 - j * 0.46, z, 0.43, 0.22, span, "B8C1B4", M.Metal).CFrame *= CFrame.Angles(
				0,
				0,
				-0.34 * s
			)
		end
	end
	for _, z in { 20, 38 } do
		for _, x in { -52, -32 } do
			fixture("InTray", x - 2.98, 4.16, z - 0.61, 180)
			part("Baffle", x, 4.94, z - 2.34, 8.4, 2.12, 0.16, "537671", M.Fabric)
			part("Binding", x, 6.02, z - 2.34, 8.46, 0.085, 0.21, "A8B2A5", M.Metal)
			for _, side in { -1, 1 } do
				part("Clamp", x + side * 3.61, 4.01, z - 2.15, 0.22, 0.63, 0.65, steel, M.Metal)
			end
		end
	end
	for _, x in { -43, -33, -23 } do
		fixture("Sorter", x, 1.235, 1.64, 180)
		part("Case", x, 2.8, 1.64, 8.68, 3.11, 2.38, steel, M.Metal, true).Transparency = 1
	end
	for _, x in { 23, 32, 41, 50 } do
		fixture("Sorter", x, 1.2, -28.4, 180)
		part("Case", x, 2.76, -28.4, 8.68, 3.11, 2.38, steel, M.Metal, true).Transparency = 1
	end
	sign(36, 9.12, -29.54, 24, "INTERNAL POST    /    RETURN TO SENDER")
	fixture("Register", -46, 7, 63.55)
	sign(-46, 9.58, 63.59, 8, "ATTENDANCE")
	fixture("Register", 26, 7, -2.48)
	fixture("Register", 28, 7, 45.58)
	fixture("Visitor", 60, 1.235, -58.56, 180)
	fixture("InTray", 54, 4.19, -55, 180)
	for _, x in { -65, -37, 40 } do
		light(x, 13.77, if x < 0 then 6 else -25, 3.2, "F6E6BF", 17)
	end
	for _, z in { 17, 31 } do
		for _, x in { 25, 31 } do
			part("Drop", x, 12.16, z, 0.068, 4, 0.068, steel, M.Metal)
		end
		part("Pendant", 28, 10.17, z, 7, 0.47, 1.49, steel, M.Metal)
		part("Opal", 28, 9.9, z, 6.78, 0.12, 1.3, "FFF1CA", M.Neon)
	end
	part("Riser", -68, 7.72, -61.71, 5.72, 12.96, 2.92, "455655", M.Metal, true)
	for _, y in { 1.5, 8.99, 11.94 } do
		part("Clamp", -68, y, -61.71, 5.88, 0.19, 3.16, "909C93", M.Metal)
	end
	for _, x in { -70.59, -65.41 } do
		part("Inspection frame", x, 4.51, -59.96, 0.26, 6.61, 0.62, brass, M.Metal)
	end
end
