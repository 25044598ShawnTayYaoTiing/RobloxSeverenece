--!nonstrict
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Prompts = game:GetService("ProximityPromptService")
local Tags = game:GetService("CollectionService")
local Player = require("./PlayerController")
local Sound = require("./SoundManager")
local lastLook = require("./LastLook")
local me = Players.LocalPlayer
local function clock()
	return workspace:GetServerTimeNow()
end
local function start(remotes)
	local wire = remotes.NightWire
	local gui = Instance.new("ScreenGui")
	gui.Name = "DeadAir"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 25
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Parent = me:WaitForChild("PlayerGui")
	local paper = Color3.fromHex("F1EFDA")
	local green = Color3.fromHex("99E6A3")
	local function label(parent, text, x, y, w, h, size, button)
		local l = Instance.new(if button then "TextButton" else "TextLabel")
		l.Name = if button then "Input" else "Copy"
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(x, y)
		l.Size = UDim2.new(w, 0, 0, h)
		l.Text = text
		l.TextSize = size
		l.TextColor3 = paper
		l.Font = Enum.Font.Code
		l.TextWrapped = true
		l.BackgroundTransparency = 1
		l.BorderSizePixel = 0
		l.TextStrokeTransparency = 0.45
		l.Parent = parent
		return l
	end
	local function sheet(parent)
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromHex("041009")
		f.Visible = false
		f.Parent = parent
		return f
	end
	-- Scale the authored offsets on high-resolution displays. The safe area stays in pixels.
	local function canvasFor(screen)
		local content = sheet(screen)
		content.Visible = true
		content.BackgroundTransparency = 1
		local scale = Instance.new("UIScale")
		scale.Parent = content
		local function resize()
			local size = screen.AbsoluteSize
			local k = math.clamp(math.min(size.X / 1660, size.Y / 920), 1, 1.75)
			scale.Scale = k
			content.Size = UDim2.fromScale(1 / k, 1 / k)
		end
		screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
		resize()
		return content
	end
	local canvas = canvasFor(gui)
	local lobby = sheet(canvas)
	lobby.BackgroundTransparency = 1
	lobby.Visible = true
	local effects = require("./NightEffects")(gui, lobby, label)
	local fall = sheet(lobby)
	fall.ZIndex = 0
	fall.BackgroundColor3 = Color3.fromHex("080E0D")
	fall.Size = UDim2.new(1, 0, 0, 166)
	fall.Visible = true
	local shadow = Instance.new("UIGradient")
	shadow.Rotation = 90
	shadow.Transparency = NumberSequence.new(0.32, 1)
	shadow.Parent = fall
	local dispatch = label(lobby, "", 0.5, 0.8, 0.95, 50, 17)
	dispatch.Font = Enum.Font.GothamMedium
	dispatch.AnchorPoint = Vector2.new(0.5, 1)
	dispatch.Position = UDim2.new(0.5, 0, 1, -25)
	local leave = label(lobby, "LEAVE LIFT", 0.5, 0.9, 0.34, 44, 16, true)
	leave.Visible = false
	leave.Activated:Connect(function()
		remotes.LobbyAction:FireServer("LeaveBox")
	end)
	local notice = label(canvas, "", 0.5, 0.73, 0.85, 66, 18)
	local untilMessage = 0
	local function message(text)
		untilMessage = clock() + 5
		notice.Text = text
	end
	local hud = sheet(canvas)
	hud.BackgroundTransparency = 1
	-- Keep the sightline to overhead wayfinding clear. Touch reserves the bottom corners.
	local title = label(hud, "", 0, 0, 1, 20, 14)
	title.TextColor3 = Color3.fromHex("C3D8CA")
	local objective = label(hud, "", 0, 0, 1, 48, 17)
	objective.Font = Enum.Font.GothamMedium
	for _, l in { title, objective } do
		l.AnchorPoint = Vector2.zero
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.TextStrokeTransparency = 0.67
	end
	local interact = label(canvas, "", 0.5, 0.61, 0.86, 52, 18, true)
	local dot = label(hud, "", 0.5, 0.5, 0, 3, 1)
	dot.Size = UDim2.fromOffset(3, 3)
	dot.BackgroundColor3 = paper
	dot.BackgroundTransparency = 0
	local terminal = sheet(canvas)
	local header = label(terminal, "", 0.5, 0.12, 0.94, 50, 18)
	local line = label(terminal, "", 0.5, 0.45, 0.98, 156, 22)
	local hint = label(terminal, "", 0.5, 0.686, 0.94, 38, 15)
	for _, l in { header, line, hint } do
		l.TextColor3 = green
	end
	local keys = {}

	local gameState = nil
	local state = nil
	local dead = false
	local cut = nil
	local live = false
	dispatch.Text = "DEAD AIR   /   Enter a lift for 1-4 staff"
	local view = 1
	local last = 0
	local selected = nil
	local mic = false
	local analyzer = nil
	local lastVoice = 0
	local micToggle = label(lobby, "NO MIC", 0.85, 0.1, 0.24, 44, 14, true)
	local function frame(button)
		local ink = Color3.fromHex("182623")
		local ivory = Color3.fromHex("F3F0DD")
		button.BackgroundColor3 = ink
		button.BackgroundTransparency = 0
		button.TextColor3 = ivory
		button.TextStrokeTransparency = 1
		button.AutoButtonColor = false
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		stroke.LineJoinMode = Enum.LineJoinMode.Miter
		stroke.Thickness = 1
		stroke.Color = Color3.fromHex("9EAFA4")
		stroke.Parent = button
		local function highlight(on)
			button.BackgroundColor3 = if on then ivory else ink
			button.TextColor3 = if on then ink else ivory
		end
		button.MouseEnter:Connect(function()
			highlight(true)
		end)
		button.MouseLeave:Connect(function()
			highlight(false)
		end)
		button.SelectionGained:Connect(function()
			highlight(true)
		end)
		button.SelectionLost:Connect(function()
			highlight(false)
		end)
		button.Activated:Connect(function()
			Sound.playUI("ButtonClick", 0.64)
		end)
	end
	local function row(button, key, y)
		button.AnchorPoint = Vector2.new(1, 0)
		button.Position = UDim2.new(1, -24, 0, y)
		button.Size = UDim2.fromOffset(104, 42)
		button.TextSize = 15
		frame(button)
		local caption = label(button, key, 0, 0.5, 0, 42, 14)
		caption.AnchorPoint = Vector2.new(1, 0.5)
		caption.Position = UDim2.new(0, -12, 0.5, 0)
		caption.Size = UDim2.fromOffset(98, 42)
		caption.TextXAlignment = Enum.TextXAlignment.Right
		caption.TextStrokeTransparency = 0.08
	end
	row(micToggle, "VOICE", 14)
	row(lobby.GoreIntensity, "GORE", 62)
	frame(leave)
	micToggle.Activated:Connect(function()
		if mic then
			mic = false
			micToggle.Text = "NO MIC"
			return
		end
		local source = me:FindFirstChildWhichIsA("AudioDeviceInput", true)
		if not source then
			message("Voice input unavailable. Footsteps and drawers remain audible.")
			return
		end
		if not analyzer then
			analyzer = Instance.new("AudioAnalyzer")
			analyzer.SpectrumEnabled = false
			analyzer.Parent = gui
			local link = Instance.new("Wire")
			link.SourceInstance = source
			link.TargetInstance = analyzer
			link.Parent = analyzer
		end
		mic = true
		micToggle.Text = "VOICE NOISE"
	end)
	local function key(i)
		if gameState then
			if gameState.kind == "Stack" or gameState.kind == "Float" or gameState.kind == "Meter" then
				i = 1
			end
			wire:FireServer("key", i, gameState.id)
		elseif dead then
			view = (view + (if i == 1 then -2 else 0)) % 8 + 1
		end
	end
	for i = 1, 4 do
		local k = label(terminal, "", 0.5 + (i - 2) * 0.27, 0.81, 0.265, 48, 20, true)
		k.TextColor3 = green
		k.Activated:Connect(function()
			key(i)
		end)
		frame(k)
		keys[i] = k
	end
	local cancel = label(terminal, "X   /   LOG OFF", 0.5, 0.935, 0.55, 42, 14, true)
	cancel.Activated:Connect(function()
		if gameState then
			wire:FireServer("cancel", nil, gameState.id)
		end
	end)
	local prev = label(canvas, "<  PREV", 0.17, 0.9, 0.24, 44, 16, true)
	local nextView = label(canvas, "NEXT  >", 0.83, 0.9, 0.24, 44, 16, true)
	frame(prev)
	frame(nextView)
	frame(cancel)
	frame(interact)
	interact.Size = UDim2.new(0.88, 0, 0, 42)
	interact.TextSize = 15
	local widthLimit = Instance.new("UISizeConstraint")
	widthLimit.MaxSize = Vector2.new(346, 54)
	widthLimit.Parent = interact
	local display = require("./NightDisplay")(terminal, label, header, line, hint, keys, cancel)
	prev.Visible = false
	nextView.Visible = false
	prev.Activated:Connect(function()
		key(1)
	end)
	nextView.Activated:Connect(function()
		key(2)
	end)
	local full = Instance.new("ScreenGui")
	full.Name = "NightMatte"
	full.ScreenInsets = Enum.ScreenInsets.None
	full.ResetOnSpawn = false
	full.DisplayOrder = gui.DisplayOrder - 2
	full.Parent = gui.Parent
	-- Bleed the gradient through the device insets but keep type in the safe area.
	local falloff = Instance.new("ScreenGui")
	falloff.Name = "NightLegibility"
	falloff.ScreenInsets = Enum.ScreenInsets.None
	falloff.ResetOnSpawn = false
	-- Under the torch (15), above the game viewport. Matte still covers both.
	falloff.DisplayOrder = 14
	falloff.Parent = gui.Parent
	local shadeCanvas = canvasFor(falloff)
	fall.Parent = shadeCanvas
	local scrim = sheet(shadeCanvas)
	local veil = Instance.new("UIGradient")
	veil.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.38, 0.32),
		NumberSequenceKeypoint.new(1, 1),
	})
	veil.Parent = scrim
	local function layoutGoal()
		local compact = gui.AbsoluteSize.X < 625 or Input.PreferredInput == Enum.PreferredInput.Touch
		local inset = if compact then 16 else 28
		local y = if compact then UDim.new(0, 8) else UDim.new(1, -84)
		local width = UDim.new(1, -2 * inset - (if compact then 0 else 160))
		title.Size = UDim2.new(width, UDim.new(0, 19))
		title.Position = UDim2.new(UDim.new(0, inset), y)
		title.TextSize = if compact then 12 else 14
		objective.Size = UDim2.new(width, UDim.new(0, 55))
		objective.Position = title.Position + UDim2.fromOffset(0, if compact then 19 else 23)
		objective.TextSize = if compact then 15 else 17
		compact = compact and not lobby.Visible
		veil.Rotation = if compact then 90 else -90
		scrim.AnchorPoint = Vector2.new(0, if compact then 0 else 1)
		scrim.Position = UDim2.fromScale(0, scrim.AnchorPoint.Y)
		scrim.Size = UDim2.new(1, 0, 0, if compact then 202 else 164)
	end
	lobby:GetPropertyChangedSignal("Visible"):Connect(layoutGoal)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutGoal)
	Input:GetPropertyChangedSignal("PreferredInput"):Connect(layoutGoal)
	layoutGoal()
	local backdrop = sheet(full)
	backdrop.BackgroundColor3 = terminal.BackgroundColor3
	local film = sheet(canvasFor(full))
	local skip = label(canvas, "SKIP", 1, 1, 0, 42, 14, true)
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -20, 1, -18)
	skip.Size = UDim2.fromOffset(108, 42)
	skip.Visible = false
	skip.Modal = true
	frame(skip)
	film.BackgroundColor3 = Color3.fromRGB(3, 5, 4)
	local credits = label(film, "", 0.5, 0.55, 0.9, 52, 17)
	local phones = label(film, "", 0.5, 0.435, 0, 29, 1)
	phones.Size = UDim2.fromOffset(31, 29)
	local arc = Instance.new("UICorner")
	arc.CornerRadius = UDim.new(0.5, 0)
	arc.Parent = phones
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Color = paper
	ring.Thickness = 2
	ring.Parent = phones
	local mask = sheet(phones)
	mask.BackgroundColor3 = film.BackgroundColor3
	mask.Position = UDim2.new(0, -3, 0.56, 0)
	mask.Size = UDim2.new(1, 6, 0.6, 0)
	mask.Visible = true
	local cups = {}
	for i = 0, 1 do
		local pad = sheet(phones)
		pad.BackgroundColor3 = paper
		pad.Visible = true
		pad.Position = UDim2.new(i, if i == 0 then -1 else -5, 0.5, 0)
		pad.Size = UDim2.fromOffset(6, 12)
		table.insert(cups, pad)
	end
	local byline = label(film, "M E R I D I A N    /    P R E S E N T S", 0.064, 0.76, 0.89, 38, 13)
	local logo = label(film, "DEAD AIR", 0.064, 0.83, 0.89, 46, 35)
	logo.Font = Enum.Font.GothamBold
	for _, item in { byline, logo } do
		item.AnchorPoint = Vector2.new(0, 0.5)
		item.TextXAlignment = Enum.TextXAlignment.Left
		item.TextStrokeTransparency = 1
	end
	-- Use the full display for the light falloff, but keep speech within Core UI insets.
	local wash = Instance.new("ScreenGui")
	wash.Name = "SpeechFalloff"
	wash.ScreenInsets = Enum.ScreenInsets.None
	wash.ResetOnSpawn = false
	wash.DisplayOrder = gui.DisplayOrder - 1
	wash.Enabled = false
	wash.Parent = gui.Parent
	local shade = sheet(wash)
	shade.Visible = true
	local speechGradient = Instance.new("UIGradient")
	speechGradient.Rotation = 90
	speechGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.17),
		NumberSequenceKeypoint.new(0.52, 0.26),
		NumberSequenceKeypoint.new(1, 1),
	})
	speechGradient.Parent = shade
	local speech = sheet(canvas)
	speech.Name = "Speech"
	speech.BackgroundTransparency = 1
	local speaker = label(speech, "", 0.5, 0, 0.94, 20, 14)
	speaker.Name = "Speaker"
	speaker.Position = UDim2.new(0.5, 0, 0, 16)
	speaker.Font = Enum.Font.GothamMedium
	speaker.TextColor3 = Color3.fromHex("ADDBCA")
	local subtitle = label(speech, "", 0.5, 0, 0.92, 0, 20)
	subtitle.Name = "Line"
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.TextColor3 = Color3.fromHex("FFFCF3")
	subtitle.AnchorPoint = Vector2.new(0.5, 0)
	subtitle.Position = UDim2.new(0.5, 0, 0, 31)
	subtitle.AutomaticSize = Enum.AutomaticSize.Y
	local width = Instance.new("UISizeConstraint")
	width.MaxSize = Vector2.new(660, 1000)
	width.Parent = subtitle
	local function layoutSpeech()
		subtitle.TextSize = if gui.AbsoluteSize.X < 540 then 16 else 20
		shade.Size = UDim2.new(
			1,
			0,
			0,
			math.max(160, (game:GetService("GuiService"):GetGuiInset().Y + 31 + subtitle.AbsoluteSize.Y) * 1.64)
		)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutSpeech)
	subtitle:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutSpeech)
	layoutSpeech()
	local endSlate = sheet(canvasFor(full))
	endSlate.ZIndex = 8
	local stamp = label(endSlate, "", 0.5, 0.43, 0.92, 32, 15)
	stamp.TextColor3 = Color3.fromHex("9BB8A8")
	local closing = label(endSlate, "", 0.5, 0.52, 0.89, 86, 22)
	closing.Font = Enum.Font.GothamMedium
	local endedAt = nil
	local subEnd = 0
	local function refresh()
		local watching = me:GetAttribute("ViewingCctv") == true
		hud.Visible = live
			and not endedAt
			and not watching
			and not gameState
			and not dead
			and not cut
			and (not state or state.step ~= "Lift")
		lobby.Visible = not live
		terminal.Visible = gameState ~= nil
		backdrop.Visible = terminal.Visible
		prev.Visible = dead and not cut and not endedAt
		nextView.Visible = dead and not cut and not endedAt
		dot.Visible = not state or not state.done
		interact.Visible = selected ~= nil and (hud.Visible or lobby.Visible)
	end
	local function finishShot()
		if cut and cut.shot then
			cut.shot.model:Destroy()
		end
		cut = nil
		skip.Visible = false
		film.Visible = false
	end
	local function returnControl()
		finishShot()
		Player.setCinematicActive(false)
		if not dead and workspace.CurrentCamera then
			workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		end
		refresh()
	end
	skip.Activated:Connect(function()
		if skip.Visible then
			returnControl()
		end
	end)
	local function resetUI()
		subEnd = 0
		untilMessage = 0
		endedAt = nil
		endSlate.Visible = false
		effects.reset()
		finishShot()
		dead = false
		gameState = nil
		state = nil
		selected = nil
		film.Visible = false
		Player.setModalOpen(false)
		Player.setDeathOrSpectateActive(false)
		Player.setCinematicActive(false)
		local cam = workspace.CurrentCamera
		if cam then
			cam.CameraType = Enum.CameraType.Custom
		end
		refresh()
	end
	local function operate()
		local q = selected
		if q and q.Parent and q.Enabled then
			q:InputHoldBegin()
			task.delay(q.HoldDuration + 0.08, function()
				if q.Parent then
					q:InputHoldEnd()
				end
			end)
		end
	end
	interact.Activated:Connect(operate)
	local showing = {}
	local changed = nil
	local function choose()
		local best = math.huge
		selected = nil
		local char = me.Character
		if char then
			for q in showing do
				if q.Parent and q.Enabled and q.Parent:IsA("BasePart") then
					local d = (q.Parent.Position - char:GetPivot().Position).Magnitude
					if d < best then
						selected = q
						best = d
					end
				else
					showing[q] = nil
				end
			end
		end
		if changed then
			changed:Disconnect()
			changed = nil
		end
		if selected then
			changed = selected:GetPropertyChangedSignal("ActionText"):Connect(choose)
			interact.Text = (
				if Input.PreferredInput == Enum.PreferredInput.Touch
					then ""
					elseif Input.PreferredInput == Enum.PreferredInput.Gamepad then "X   "
					else "E   "
			)
				.. selected.ActionText
				.. (if selected.ObjectText ~= "" then "   /   " .. selected.ObjectText else "")
		end
		interact.Visible = selected ~= nil and (hud.Visible or lobby.Visible)
	end
	Prompts.PromptShown:Connect(function(q)
		if q.Style == Enum.ProximityPromptStyle.Custom then
			showing[q] = true
			choose()
		end
	end)
	Prompts.PromptHidden:Connect(function(q)
		showing[q] = nil
		choose()
	end)
	Input.InputBegan:Connect(function(input, used)
		if used or not live then
			return
		end
		local k = input.KeyCode
		if skip.Visible and (k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonB) then
			returnControl()
		elseif gameState or dead then
			if k == Enum.KeyCode.One or k == Enum.KeyCode.Left or k == Enum.KeyCode.ButtonX then
				key(1)
			elseif k == Enum.KeyCode.Two or k == Enum.KeyCode.Right or k == Enum.KeyCode.ButtonY then
				key(2)
			elseif k == Enum.KeyCode.Three or k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA then
				key(3)
			elseif k == Enum.KeyCode.Four or k == Enum.KeyCode.ButtonR1 then
				key(4)
			elseif gameState and (k == Enum.KeyCode.X or k == Enum.KeyCode.ButtonB) then
				if gameState then
					wire:FireServer("cancel", nil, gameState.id)
				end
			end
		end
	end)
	remotes.ModeChanged.OnClientEvent:Connect(function(mode)
		live = mode == "Story"
		layoutGoal()
		resetUI()
	end)
	remotes.LobbySnapshot.OnClientEvent:Connect(function(s)
		if not s.inLobby then
			return
		end
		leave.Visible = s.queueMode ~= "None"
		dispatch.Text = if leave.Visible
			then string.format(
				"%s   %d/%d    %02d",
				s.activeBoxLabel or "LIFT",
				#s.members,
				s.maxPlayers,
				s.countdown or 0
			)
			else "DEAD AIR   /   Enter a lift for 1–4 staff"
	end)
	remotes.Notification.OnClientEvent:Connect(function(t)
		message(t)
	end)
	remotes.DialogueCue.OnClientEvent:Connect(function(d)
		speaker.Text = string.upper(d.speaker)
		subtitle.Text = d.text
		subEnd = clock() + (d.duration or 4)
	end)
	me:GetAttributeChangedSignal("ViewingCctv"):Connect(refresh)
	wire.OnClientEvent:Connect(function(action, data)
		if action == "state" then
			effects.phase(data.step)
			live = true
			state = data
			objective.Text = data.goal
			if data.done and not endedAt then
				endedAt = clock()
				stamp.Text = if data.step == "Won" then "06     /     SHIFT CLOSED" else "06     /     ABSENT"
				closing.Text = data.goal
			end
		elseif action == "message" then
			message(data)
		elseif action == "slam" then
			Sound.playSpatial("Bolt", Vector3.new(8, 5, 16), 0.8)
		elseif action == "seal" then
			Sound.playSpatial("Bolt", Vector3.new(0, 5, 72), 0.63)
		elseif action == "dead" then
			dead = true
			gameState = nil
			finishShot()
			cut = { kind = "Disconnect", began = clock(), shot = lastLook(true) }
			film.Visible = true
			Player.setModalOpen(false)
			Player.setDeathOrSpectateActive(true)
			effects.impact(true)
			message("LINE DISCONNECTED   /   04 WATCH")
		elseif action == "cut" then
			finishShot()
			cut = { kind = data, began = clock() }
			film.Visible = true
			Player.setCinematicActive(true)
			if data == "Playback" then
				cut.shot = lastLook(false, true)
			elseif data == "Signal" then
				cut.shot = lastLook(false)
				effects.impact(false)
			end
		elseif action == "game" then
			if not gameState then
				Player.setModalOpen(true)
				keys[1].Modal = true
			end
			gameState = data
			display(data, clock())
		elseif action == "close" then
			gameState = nil
			Player.setModalOpen(false)
		end
		refresh()
	end)
	local cameras = {}
	local function cache(p)
		if p:IsA("BasePart") then
			cameras[p:GetAttribute("CameraId") or ""] = p
		end
	end
	for _, p in Tags:GetTagged("AftershiftCamera") do
		cache(p)
	end
	Tags:GetInstanceAddedSignal("AftershiftCamera"):Connect(cache)
	Run:BindToRenderStep("NightDesk", Enum.RenderPriority.Camera.Value + 12, function()
		local t = clock()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		if cut then
			local dt = t - cut.began
			local lift = cut.kind == "Lift"
			local duration = ({ Lift = 10.1, Transfer = 5.9, Balcony = 4.8, Playback = 4.4 })[cut.kind] or 1.15
			local function fade(a, b)
				return 1 - math.clamp(math.min(dt - a, b - dt) * 1.55, 0, 1)
			end
			film.BackgroundTransparency = if lift
				then math.clamp((dt - 2.6) / 1.45, 0, 1)
				else math.clamp(math.min(dt, duration - dt) * (if duration < 2 then 10 else 2.5), 0, 1)
			skip.Visible = duration > 3 and dt > 0.35 and dt < duration - 0.25
			skip.Text = if Input.PreferredInput == Enum.PreferredInput.Touch
				then "SKIP"
				elseif Input.PreferredInput == Enum.PreferredInput.Gamepad then "SKIP   B"
				else "SKIP  SPACE"
			phones.Visible = lift and dt < 2.6
			ring.Transparency = fade(0.12, 2.56)
			for _, pad in cups do
				pad.BackgroundTransparency = ring.Transparency
			end
			credits.Text = if lift then "Best experienced with headphones" else ""
			credits.TextTransparency = ring.Transparency
			credits.TextStrokeTransparency = 1
			byline.Text = if lift
				then "M E R I D I A N    /    P R E S E N T S"
				elseif cut.kind == "Transfer" then "PERSONNEL   /   BEN VALE     ·     NIGHT RECORDS"
				else "08   /   YESTERDAY      18.04     ·     SERVICE ACCESS"
			byline.TextStrokeTransparency = if lift then 1 else 0.18
			byline.TextTransparency = if lift
				then fade(4.27, 7.84)
				elseif cut.kind == "Transfer" then fade(0.25, 5.45)
				elseif cut.kind == "Playback" then fade(0.2, 4.3)
				else 1
			logo.TextTransparency = if lift then fade(5.13, 8.46) else 1
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = if lift
				then CFrame.lookAt(
					Vector3.new(-0.26, 6.18 + math.min(dt, 9) * 0.027, 75.16 - math.min(dt, 9) * 0.036),
					Vector3.new(0, 6, 72)
				)
				elseif cut.kind == "Balcony" then CFrame.lookAt(
					Vector3.new(0, -16, 39 - dt * 1.7),
					Vector3.new(0, -30, -14)
				)
				elseif cut.kind == "Transfer" then CFrame.lookAt(
					Vector3.new(18.6, 6.23, 19.1 - math.min(dt, 3.25) * 0.56),
					Vector3.new(5, 5.36, 16)
				)
				elseif cut.kind == "Playback" and not cut.shot then CFrame.lookAt(
					Vector3.new(16, 10, 61),
					Vector3.new(16, 6, 72)
				)
				elseif cut.shot then cut.shot.frame(dt)
				else cam.CFrame
			if dt >= duration then
				returnControl()
			end
		elseif dead then
			local p = cameras[string.format("CAM-%02d", view)]
			if p and p.Parent then
				cam.CameraType = Enum.CameraType.Scriptable
				cam.CFrame = p.CFrame * CFrame.new(0, 0, -0.75) * CFrame.Angles(math.rad(-17), 0, 0)
			end
		end
		if t - last < 0.05 then
			return
		end
		last = t
		if live then
			effects.walk(t)
		end
		if endedAt then
			local dt = t - endedAt
			endSlate.Visible = not cut and dt > 1.25
			endSlate.BackgroundTransparency = 1 - math.clamp((dt - 1.25) / 0.85, 0, 1)
			stamp.TextTransparency = 1 - math.clamp(math.min(dt - 2, 6.5 - dt) * 2, 0, 1)
			closing.TextTransparency = 1 - math.clamp(math.min(dt - 2.65, 6.5 - dt) * 1.7, 0, 1)
			stamp.TextStrokeTransparency = 1
			closing.TextStrokeTransparency = 1
		end
		local speaking = t < subEnd and not gameState and not dead and not endedAt
		speech.Visible = speaking
		wash.Enabled = speaking
		scrim.Visible = (hud.Visible or lobby.Visible) and not speaking
		fall.Visible = lobby.Visible and not speaking
		title.Visible = not speaking
		objective.Visible = not speaking
		micToggle.Visible = not speaking
		lobby.GoreIntensity.Visible = not speaking
		local chat = selected and selected.ActionText == "Speak"
		dispatch.Position = if leave.Visible then UDim2.fromScale(0.5, 0.85) else UDim2.new(0.5, 0, 1, -25)
		dispatch.Visible = leave.Visible or (not speaking and not chat)
		interact.Position = UDim2.fromScale(0.5, if live then 0.68 elseif leave.Visible then 0.62 else 0.81)
		interact.Visible = selected ~= nil and (hud.Visible or lobby.Visible) and not (chat and speaking)
		notice.Visible = not endedAt and t < untilMessage and not gameState and not cut and not speaking
		notice.Position = UDim2.fromScale(0.5, if selected then 0.38 else 0.66)
		if state then
			title.Text = string.format(
				"%s   /   %d OF 4    STRIKES %d/3%s",
				if state.lower then "B2" else "06",
				state.quota,
				state.warnings,
				if state.untilAt then string.format("     %02d", math.max(0, math.ceil(state.untilAt - t))) else ""
			)
		end
		if gameState and state then
			display(gameState, t)
		end
		if mic and analyzer and analyzer.RmsLevel > 0.1 and live and not dead and t - lastVoice > 1 then
			lastVoice = t
			wire:FireServer("voice")
		end
	end)
end
return { start = start }
