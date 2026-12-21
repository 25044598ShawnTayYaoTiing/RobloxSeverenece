--!strict
-- Local-only film response. Never change facility light switches or server lighting.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "MeridianFilm"
grade.Parent = Lighting
local current = ""
local elapsed = 0
local transition = TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local function update(dt: number)
	elapsed += dt
	if elapsed < 0.25 then
		return
	end
	elapsed = 0
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local pos = camera.CFrame.Position
	local zone = if pos.Z > 100 then "Atrium" elseif pos.Y < -6 then "Recall" else "Annex"
	if current == zone then
		return
	end
	current = zone
	local recall = zone == "Recall"
	local atrium = zone == "Atrium"
	TweenService:Create(grade, transition, {
		Brightness = if atrium then 0 else -0.045,
		Contrast = if atrium then 0.025 else 0.075,
		Saturation = if atrium then -0.075 elseif recall then -0.35 else -0.23,
		TintColor = if atrium
			then Color3.fromRGB(255, 252, 243)
			elseif recall then Color3.fromRGB(191, 222, 219)
			else Color3.fromRGB(231, 241, 226),
	}):Play()
end
RunService.Heartbeat:Connect(update)
