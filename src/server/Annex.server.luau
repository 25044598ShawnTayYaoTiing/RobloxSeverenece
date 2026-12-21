--!strict

local annex = workspace:FindFirstChild("AFTERSHIFT")
if not annex or annex:GetAttribute("Annex") ~= 6 then
	return
end
-- The two existing boards face the junction. Repeat each destination on
-- the opposite board for arrivals from either lift, preserving handedness.
local boards: { SurfaceGui } = {}
for _, model in annex:GetChildren() do
	if model.Name:match("^Direction %d+$") then
		local face = model:FindFirstChildWhichIsA("SurfaceGui", true)
		if face and face.Face == Enum.NormalId.Back then
			table.insert(boards, face)
		end
	end
end
if #boards == 2 then
	for i, board in boards do
		local panel = board.Parent
		if panel and not panel:FindFirstChild("LiftApproach") then
			local other = boards[3 - i]:Clone()
			other.Name = "LiftApproach"
			other.Face = Enum.NormalId.Front
			other.Parent = panel
		end
	end
end
local lighting = game:GetService("Lighting")
lighting.GlobalShadows = true
if not script.Parent:FindFirstChild("Services") then
	lighting.OutdoorAmbient = Color3.fromRGB(45, 54, 66)
	lighting.ExposureCompensation = -0.92
	lighting.Brightness = 0.35
end
