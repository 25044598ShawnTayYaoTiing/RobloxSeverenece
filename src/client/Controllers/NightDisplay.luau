--!nonstrict
-- Client projection only. Server owns timing, reservations and awards.
local input = game:GetService("UserInputService")
local pads = { "X", "Y", "A", "RB" }
local Sim = require(game.ReplicatedStorage.Shared.DeadAirPuzzles)
local ink = Color3.fromHex("091914")
local mint = Color3.fromHex("B8ECC1")
local dim = Color3.fromHex("466F5E")
local gold = Color3.fromHex("E9C181")
local symbols = { "O", "X", "/", "+" }
local ports = { "A", "B", "C", "D" }
local descriptions = {
	Stack = { "01   OFFSET", { "LOCK" } },
	Float = { "02   POLARITY", { "FLIP" } },
	Merge = { "03   MASS", { "LEFT", "RIGHT" } },
	Echo = { "04   ECHO", symbols },
	Meter = { "07   VAULT", { "LOCK" } },
	Pairs = { "B   PATCH", ports },
	Pulse = { "A   SECTOR", { "I", "II", "TUNE", "NEXT" } },
	Memory = { "03B   RELEASE", symbols },
}
return function(parent, label, header, line, hint, keys, cancel)
	parent.BackgroundColor3 = ink
	local screen = Instance.new("Frame")
	screen.Size = UDim2.fromScale(0.86, 0.41)
	screen.AnchorPoint = Vector2.new(0.5, 0.5)
	screen.Position = UDim2.fromScale(0.5, 0.376)
	screen.BackgroundTransparency = 1
	screen.ClipsDescendants = true
	screen.Parent = parent
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(700, 320)
	bounds.Parent = screen
	header.Position = UDim2.fromScale(0.5, 0.09)
	line.Visible = false
	hint.Position = UDim2.fromScale(0.5, 0.65)
	hint.TextColor3 = mint
	header.TextColor3 = mint
	cancel.Text = "X    SIGN OUT"
	local cells = {}
	for i = 1, 16 do
		local cell = label(screen, "", 0.5, 0.5, 1, 20, 20)
		cell.Font = Enum.Font.Code
		cell.TextStrokeTransparency = 1
		cell.Visible = false
		cells[i] = cell
	end
	local function rect(i, x, y, w, h, color, text)
		local v = cells[i]
		v.Position = UDim2.fromScale(x, y)
		v.Size = UDim2.fromScale(w, h)
		v.BackgroundTransparency = if color then 0 else 1
		v.BackgroundColor3 = color or ink
		v.TextColor3 = if color == mint or color == gold then ink else mint
		v.Text = text or ""
		v.Visible = true
	end
	local function resize()
		local small = parent.AbsoluteSize.Y < 440
		header.TextSize = if small then 14 else 18
		hint.TextSize = if small then 13 else 16
		cancel.Size = UDim2.fromOffset(148, if small then 31 else 42)
		cancel.Position = UDim2.new(0.5, 0, 1, if small then -17 else -30)
		for _, cell in cells do
			cell.TextSize = math.clamp(math.floor(screen.AbsoluteSize.X / 22), 13, 24)
		end
		for _, button in keys do
			button.TextSize = if small or parent.AbsoluteSize.X < 520 then 12 else 16
		end
	end
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
	local lastId, lastInput
	return function(g, now)
		local s = g.state
		if g.tickAt < now and s.status == "Active" then
			Sim.step(s.kind, s, math.min(now - g.tickAt, 0.25))
			g.tickAt = now
		end
		local desc = descriptions[g.kind]
		if lastId ~= g.id or lastInput ~= input.PreferredInput then
			lastInput = input.PreferredInput
			local touch = lastInput == Enum.PreferredInput.Touch
			local pad = lastInput == Enum.PreferredInput.Gamepad
			cancel.Text = if touch then "SIGN OUT" elseif pad then "B    SIGN OUT" else "X    SIGN OUT"
			lastId = g.id
			resize()
			header.Text = "MERIDIAN   /   " .. desc[1]
			local compact = parent.AbsoluteSize.Y < 440
			local n = #desc[2]
			for i, b in keys do
				b.Visible = i <= n
				if i <= n then
					local width = math.min(0.86 / n, 0.26)
					b.Position = UDim2.fromScale(0.5 + (i - (n + 1) / 2) * width, if compact then 0.787 else 0.804)
					b.Size = UDim2.new(width, -6, 0, if compact then 36 else 48)
					local prefix = if touch then "" else (if pad then pads[i] else tostring(i)) .. "  "
					b.Text = prefix .. desc[2][i]
				end
			end
		end
		for _, v in cells do
			v.Visible = false
		end
		rect(15, 0.5, 0.01, 1, 0.009, dim)
		rect(16, 0.5, 0.99, 1, 0.009, dim)
		if g.kind == "Stack" then
			for i = 0, s.layersLocked do
				rect(i + 1, s.baseLeft + s.baseWidth / 2, 0.86 - i * 0.156, s.baseWidth, 0.133, dim)
			end
			rect(9, s.layerPos + s.layerWidth / 2, 0.704 - s.layersLocked * 0.156, s.layerWidth, 0.133, mint)
			hint.Text = string.format("Align the moving plate     %d / %d", s.layersLocked, s.targetLayers)
		elseif g.kind == "Float" then
			for i, w in s.walls do
				if i > 6 then
					break
				end
				local low = w.gapCenter - w.gapHeight / 2
				local high = 1 - w.gapCenter - w.gapHeight / 2
				rect(i * 2, w.x, 1 - low / 2, w.width, low, dim)
				rect(i * 2 + 1, w.x, high / 2, w.width, high, dim)
			end
			rect(1, s.playerX, 1 - s.playerY, s.playerWidth, s.playerHeight, gold)
			hint.Text = string.format("Reverse gravity    %d / %d", s.gatesPassed, s.targetGates)
		elseif g.kind == "Merge" then
			for i, v in s.tray do
				rect(
					i,
					(i - 0.5) / s.traySize,
					0.55,
					0.92 / s.traySize,
					0.38,
					if v > 0 then mint else dim,
					if v > 0 then tostring(v) else ""
				)
			end
			hint.Text = "Slide equal weights together    /    Target " .. s.targetWeight
		elseif g.kind == "Meter" then
			rect(1, 0.5, 0.5, 1, 0.036, dim)
			rect(2, (s.targetMin + s.targetMax) / 2, 0.5, s.targetMax - s.targetMin, 0.28, mint)
			rect(3, s.visualPosition, 0.5, 0.012, 0.58, gold)
			hint.Text = "Lock on the band    /    " .. s.notchIndex .. " of 3"
		elseif g.kind == "Pulse" then
			for i = 1, 4 do
				local ready = s.currentSectors[i] == s.targetSectors[i]
				local status = if s.unlockedSectors[i] then "LINKED" elseif ready then "SYNC" else "TUNE"
				rect(
					i,
					0.25 + ((i - 1) % 2) * 0.5,
					if i <= 2 then 0.25 else 0.75,
					0.47,
					0.41,
					if i == s.cursor then gold else dim,
					"0" .. i .. "  " .. status
				)
			end
			hint.Text = "Tune, then tap I and II in quick succession"
		elseif g.kind == "Pairs" then
			for i, port in ports do
				rect(
					i,
					0.5,
					0.14 + (i - 1) * 0.24,
					0.68,
					0.2,
					if i == s.lockedCount + 1 then gold elseif s.connections[port] then dim else nil,
					port .. "  ─────────  " .. s.solution[port]
				)
			end
			hint.Text = "Select the far end of the marked wire"
		else
			local memory = g.kind == "Memory"
			local seq = if memory then s.sequence else s.rounds[s.roundIndex]
			if not seq then
				return
			end
			local preview = s.phase == "Preview"
			for i, sym in seq do
				local visible = (preview and (memory or i == s.previewIndex)) or i < s.inputIndex
				rect(
					i,
					(i - 0.5) / #seq,
					0.5,
					0.84 / #seq,
					0.36,
					if visible then mint else dim,
					if visible then symbols[if memory then sym else sym.id] else "·"
				)
			end
			hint.Text = if preview
				then "Watch"
				elseif memory then string.format("Repeat    /    %.1f", s.remainingWindow)
				else "Repeat the pattern"
		end
		if g.retry and now < g.retry then
			hint.Text = "Resetting signal"
		end
	end
end
