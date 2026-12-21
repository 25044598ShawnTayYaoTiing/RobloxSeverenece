--!nonstrict
-- One local mix per listener. No camera, overlays or volume preferences replicate.
local Players = game:GetService("Players")
local Tween = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Audio = require("./SoundManager")
local V = Vector3.new
local F = CFrame.new
local function tween(obj, seconds, values)
	Tween:Create(obj, TweenInfo.new(seconds), values):Play()
end
local function sample(name, file, vol, pitch, length)
	Audio.registerSound(name, {
		id = "rbxasset://sounds/" .. file,
		bus = "SFX",
		volume = vol,
		pitch = pitch,
		spatial = false,
		maxDuration = length,
		rollOffMin = 5,
		rollOffMax = 32,
	})
end
local function init(gui, lobby, label)
	sample("Hoist", "action_falling.ogg", 0.21, 0.57, 9)
	sample("Heel", "action_jump_land.mp3", 0.18, 1, 0.33)
	sample("Runoff", "impact_water.mp3", 0.085, 1.45, 0.32)
	sample("Drop", "impact_explosion_03.mp3", 0.26, 1, 1.1)
	sample("Bolt", "action_jump_land.mp3", 0.65, 0.52, 0.55)
	sample("DrainAir", "action_falling.ogg", 0.12, 0.74, 4.5)
	local function bass()
		local s = Audio.play2D("Drop")
		if s then
			-- The source peaks at 35.2 Hz. Strip the crack above the impact.
			local eq = Instance.new("EqualizerSoundEffect")
			eq.HighGain = -48
			eq.MidGain = -32
			eq.LowGain = -2
			eq.Parent = s
		end
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "MeridianPrint"
	grade.Parent = Lighting
	local intensity = 2
	local choices = { "OFF", "LOW", "HIGH" }
	local toggle = label(lobby, "HIGH", 0.834, 0.195, 0.309, 44, 15, true)
	toggle.Name = "GoreIntensity"
	toggle.Activated:Connect(function()
		intensity = (intensity + 1) % 3
		toggle.Text = choices[intensity + 1]
	end)
	local layer = Instance.new("ScreenGui")
	layer.Name = "Emulsion"
	layer.ScreenInsets = Enum.ScreenInsets.None
	layer.DisplayOrder = gui.DisplayOrder + 1
	layer.ResetOnSpawn = false
	layer.Parent = gui.Parent
	local stains = Instance.new("Folder")
	stains.Name = "ContactPrints"
	stains.Parent = workspace
	local rng = Random.new(602)
	local function blot(x, y, z, w, h, d, cf)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = V(w, h, d)
		p.Color = Color3.fromRGB(rng:NextInteger(61, 105), 9, 17)
		p.CFrame = cf * F(x, y, z)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = stains
		return p
	end
	local function marks(cf)
		if intensity == 0 then
			return
		end
		for i = 1, (if intensity == 2 then 24 else 6) do
			local k = 1 / i ^ 0.73
			blot(rng:NextNumber(-1, 1), 0.008 + i * 0.00048, rng:NextNumber(-1.5, 1.5), k * 1.7, 0.027, k * 2.1, cf)
		end
	end
	local function spray()
		if intensity == 0 then
			return
		end
		local cam = workspace.CurrentCamera
		local anchor = Instance.new("Part")
		anchor.Transparency = 1
		anchor.Size = V(0.1, 0.1, 0.1)
		anchor.CFrame = cam.CFrame * F(0.43, -0.33, -1)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.Parent = workspace
		local jet = Instance.new("ParticleEmitter")
		jet.Enabled = false
		jet.Texture = "rbxasset://textures/particles/smoke_main.dds"
		jet.Color = ColorSequence.new(Color3.fromRGB(103, 4, 12))
		jet.Lifetime = NumberRange.new(0.14, 0.39)
		jet.EmissionDirection = Enum.NormalId.Left
		jet.SpreadAngle = Vector2.new(51, 28)
		jet.Acceleration = V(0, -9, 0)
		jet.Speed = NumberRange.new(3, 7)
		jet.Size = NumberSequence.new(0.17, 0.025)
		jet.Parent = anchor
		jet:Emit(14 * intensity)
		game:GetService("Debris"):AddItem(anchor, 0.6)
		for _ = 1, (if intensity == 2 then 43 else 9) do
			local d = Instance.new("Frame")
			local x = rng:NextNumber()
			local y = 0.12 + x * 0.7 + rng:NextNumber(-0.25, 0.25)
			d.BackgroundColor3 = Color3.fromRGB(rng:NextInteger(62, 104), 7, 14)
			d.BorderSizePixel = 0
			d.BackgroundTransparency = rng:NextNumber(0.05, 0.32)
			local size = 3 + rng:NextNumber() ^ 4 * 17 * intensity
			d.Size = UDim2.fromOffset(size, size * 1.3)
			d.Position = UDim2.fromScale(x, y)
			d.Rotation = -32
			local shape = Instance.new("UICorner")
			shape.CornerRadius = UDim.new(1, 0)
			shape.Parent = d
			d.Parent = layer
			tween(d, 1.6, { Position = UDim2.fromScale(x, y + 0.06), BackgroundTransparency = 1 })
			game:GetService("Debris"):AddItem(d, 1.7)
		end
	end
	local phase = nil
	local previous = game:GetService("SoundService").AmbientReverb
	local under = false
	local generation = 0
	local function after(seconds, fn)
		local id = generation
		task.delay(seconds, function()
			if generation == id and phase then
				fn()
			end
		end)
	end
	local foot = {}
	local muted = {}
	local function reset()
		generation += 1
		phase = nil
		under = false
		for sound, v in muted do
			if sound.Parent then
				sound.Volume = v
			end
		end
		table.clear(muted)
		table.clear(foot)
		stains:ClearAllChildren()
		layer:ClearAllChildren()
		game:GetService("SoundService").AmbientReverb = previous
		Audio.setTension(0)
		Audio.duckAmbience(false, 0.25)
		tween(grade, 0.4, { TintColor = Color3.new(1, 1, 1), Contrast = 0, Brightness = 0, Saturation = 0 })
	end
	local function phaseChange(id)
		if phase == id then
			return
		end
		phase = id
		if id == "Lift" then
			local hum = Audio.play2D("Hoist", 0.75, 0.57)
			if hum then
				tween(hum, 8.7, { Volume = 0 })
			end
			Audio.setAmbienceZone("Annex", 1)
			tween(
				grade,
				1,
				{ Saturation = -0.12, Contrast = 0.012, Brightness = 0.022, TintColor = Color3.fromRGB(252, 255, 249) }
			)
		elseif id == "Brew" then
			Audio.play2D("ElevatorDing", 0.71, 1.08)
			Audio.playSpatial("DoorUnlock", V(0, 5, 72), 0.5)
		elseif id == "Pour" then
			Audio.playSpatial("CameraServo", V(-64, 5, 62), 0.42, 0.68)
			for j = 0, 8 do
				after(0.38 * j, function()
					if phase == "Pour" then
						Audio.playSpatial("Runoff", V(-64, 5, 62), 0.78, 0.86 + 0.045 * j)
					end
				end)
			end
		elseif id == "Pickup" then
			Audio.playSpatial("StaticPing", V(-64, 5, 62), 0.92, 1.25)
		elseif id == "Quota" then
			Audio.playSpatial("TorchClick", V(-64, 5, 62), 0.46, 1.17)
		elseif id == "Mail" then
			Audio.play2D("AlertChime", 0.36, 0.93)
		elseif id == "Printer" then
			Audio.playSpatial("CameraServo", V(-34, 5, 62), 0.68, 0.68)
			after(0.55, function()
				if phase == "Printer" then
					Audio.playSpatial("StaticPing", V(-34, 5, 62), 0.48, 1.21)
				end
			end)
		elseif id == "Transfer" then
			Audio.play2D("AlertChime", 0.49)
		elseif id == "Drawer" then
			Audio.setTension(0.42)
			Audio.playSpatial("Bolt", V(12, 5, 16))
			Audio.play2D("PowerOutage", 0.39)
			tween(grade, 1.4, { Saturation = -0.28, Contrast = 0.086, TintColor = Color3.fromRGB(229, 249, 241) })
		elseif id == "Bin" or id == "Briefing" or id == "Shelf" or id == "Vent" then
			local pos = ({
				Bin = V(-34, 5, 62),
				Briefing = V(-22, 5, 62),
				Shelf = V(-62, 5, -13),
				Vent = V(-50, 5, -48),
			})[id]
			Audio.playSpatial("CameraServo", pos, 0.88, if id == "Vent" then 0.51 else 1.1)
			after(0.28, function()
				Audio.playSpatial("Bolt", pos, 0.54, 0.86)
			end)
		elseif id == "Recall" then
			Audio.setTension(0.82)
		elseif id == "Lock" then
			under = true
			game:GetService("SoundService").AmbientReverb = Enum.ReverbType.StoneRoom
			Audio.setAmbienceZone("Recall", 0.8)
			tween(
				grade,
				1.1,
				{ TintColor = Color3.fromRGB(190, 223, 227), Contrast = 0.13, Saturation = -0.35, Brightness = -0.026 }
			)
			marks(F(-28, -22.99, 54))
			local people = workspace:FindFirstChild("AftershiftNPCs")
			local ben = people and people:FindFirstChild("NPC_Ben Vale")
			local torso = ben and ben:FindFirstChild("Torso")
			if torso and intensity > 0 then
				for i = 1, 8 * intensity do
					local p = blot(
						0.44 + rng:NextNumber(-0.39, 0.39),
						0.67 - i * 0.086,
						-0.565,
						0.25,
						0.35,
						0.12,
						torso.CFrame
					)
					local joint = Instance.new("WeldConstraint")
					joint.Part0 = torso
					joint.Part1 = p
					p.Anchored = false
					p.Massless = true
					joint.Parent = p
				end
			end
		elseif id == "Split" then
			bass()
			for j = 1, 6 do
				after(1 + j * 0.44, function()
					Audio.playSpatial("TorchClick", V(0, -12, 30 - 12 * j), 1.2, 0.74)
				end)
			end
		elseif id == "Drain" then
			Audio.play2D("Bolt")
			bass()
		elseif id == "Shutter" then
			Audio.setTension(1)
			Audio.play2D("LockdownTone")
			tween(grade, 0.55, { TintColor = Color3.fromRGB(255, 182, 169) })
		elseif id == "Exit" then
			game:GetService("SoundService").AmbientReverb = Enum.ReverbType.SewerPipe
			tween(grade, 0.83, { TintColor = Color3.fromRGB(200, 221, 200), Saturation = -0.41 })
			Audio.play2D("DrainAir")
			after(1.12, function()
				Audio.playSpatial("Bolt", V(20, -32, -63), 1.21, 0.59)
				Audio.playSpatial("Runoff", V(15, -36, -63), 0.72, 0.54)
			end)
			after(1.81, function()
				Audio.playSpatial("Runoff", V(-21, -47, -45), 0.85, 0.81)
			end)
			for i = 0, 3 do
				marks(F(-21 + math.sin(i), -48.94, -47 + i * 3))
			end
		elseif id == "Won" or id == "Lost" then
			Audio.setAmbienceZone("Silence", 0.7)
		end
	end
	local function impact(death)
		Audio.duckAmbience(true, 0.055)
		after(0.17, function()
			Audio.play2D("CaptureSting", 1.15)
			bass()
		end)
		if death then
			after(0.45, function()
				Audio.play2D("Bolt", 0.91, 1.37)
				spray()
			end)
		end
		after(1.23, function()
			Audio.duckAmbience(false, 0.6)
		end)
	end
	local function walk(t)
		if not phase then
			return
		end
		for _, p in Players:GetPlayers() do
			local c = p.Character
			local hr = c and c:FindFirstChild("HumanoidRootPart")
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			if not hr or not hum or hum.Health <= 0 or hr.Position.Y < -54 or hr.Position.Z > 90 then
				continue
			end
			local running = hr:FindFirstChild("Running")
			if running and running:IsA("Sound") and muted[running] == nil then
				muted[running] = running.Volume
				running.Volume = 0
			end
			local speed = (hr.AssemblyLinearVelocity * V(1, 0, 1)).Magnitude
			if speed > 2 and hum.FloorMaterial ~= Enum.Material.Air and t > (foot[p] or 0) then
				foot[p] = t + math.clamp(5.4 / speed, 0.28, 0.57)
				local soft = hum.FloorMaterial == Enum.Material.Carpet or hum.FloorMaterial == Enum.Material.Fabric
				local wet = under and hr.Position.Y < -41
				Audio.playSpatial(
					"Heel",
					hr,
					if soft then 0.36 else 0.68,
					if soft then 0.77 else rng:NextNumber(1.1, 1.27)
				)
				if wet then
					Audio.playSpatial("Runoff", hr, 0.71)
				end
			end
		end
	end
	Players.PlayerRemoving:Connect(function(p)
		foot[p] = nil
	end)
	return { reset = reset, phase = phaseChange, impact = impact, walk = walk }
end
return init
