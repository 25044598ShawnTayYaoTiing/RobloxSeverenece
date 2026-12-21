--!strict

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AdminConfig = require(Shared:WaitForChild("AdminConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local AudioController = require("./AudioController")

local AdminPanelController = {}

-- Cold Meridian Biotech brushed-steel industrial palette (sharp 0px machined edges)
local HOUSING_BG = Color3.fromRGB(16, 22, 26)
local BACKPLATE_TOP = Color3.fromRGB(26, 35, 41)
local BACKPLATE_BOT = Color3.fromRGB(13, 18, 22)
local BORDER_MAIN = Color3.fromRGB(58, 72, 80)
local ETCH_RULE = Color3.fromRGB(38, 49, 56)
local RECESS_BG = Color3.fromRGB(11, 16, 19)

local KEY_BG = Color3.fromRGB(28, 38, 44)
local KEY_ACTIVE = Color3.fromRGB(24, 46, 45)
local KEY_ACTIVE_BORDER = Color3.fromRGB(92, 134, 126)
local KEY_DANGER = Color3.fromRGB(46, 26, 28)
local KEY_DANGER_BORDER = Color3.fromRGB(132, 66, 62)

local TEXT_PRIMARY = Color3.fromRGB(214, 224, 228)
local TEXT_MUTED = Color3.fromRGB(126, 142, 150)
local TEXT_MINT = Color3.fromRGB(190, 230, 220)
local TEXT_AMBER = Color3.fromRGB(214, 168, 112)
local TEXT_OXIDE = Color3.fromRGB(214, 118, 114)

local SANS_BOLD = Enum.Font.GothamBold
local MONO = Enum.Font.Code

local remotes: Remotes.RemoteMap? = nil
local lastSnapshot: AdminConfig.AdminSnapshot? = nil
local isAuthorized = false
local isPanelOpen = false
local selectedUserId: number? = nil
local selectedGrantRole = "Moderator"

-- UI refs
local screenGui: ScreenGui? = nil
local toggleBtn: TextButton? = nil
local panelGroup: CanvasGroup? = nil
local roleBadgeLbl: TextLabel? = nil
local tabButtons: { [string]: TextButton } = {}
local tabPages: { [string]: Frame } = {}

-- Dynamic content containers
local playerListFrame: ScrollingFrame? = nil
local selectedInfoLbl: TextLabel? = nil
local shiftStatusLbl: TextLabel? = nil
local proctorFreezeBtn: TextButton? = nil
local roleListFrame: ScrollingFrame? = nil
local grantRoleButtons: { [string]: TextButton } = {}
local auditListFrame: ScrollingFrame? = nil
local diagLabel: TextLabel? = nil

local function makeStroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function makeRivet(parent: Instance, pos: UDim2, anchor: Vector2)
	local r = Instance.new("Frame")
	r.AnchorPoint = anchor
	r.Position = pos
	r.Size = UDim2.fromOffset(3, 3)
	r.BackgroundColor3 = Color3.fromRGB(10, 14, 16)
	r.BorderSizePixel = 0
	r.ZIndex = 6
	r.Parent = parent
	makeStroke(r, Color3.fromRGB(54, 68, 76), 1)
end

local function fireAdmin(command: string, payload: any?)
	if not remotes or not isAuthorized then
		return
	end
	AudioController.playCue("Click", 0.16, 1.0)
	remotes.AdminAction:FireServer(command, payload or {})
end

local function makeSwitch(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	danger: boolean?,
	onClick: () -> ()
): TextButton
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = if danger then KEY_DANGER else KEY_BG
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	b.Font = SANS_BOLD
	b.TextSize = 11
	b.TextColor3 = if danger then TEXT_OXIDE else TEXT_PRIMARY
	b.Text = text
	b.Parent = parent
	makeStroke(b, if danger then KEY_DANGER_BORDER else BORDER_MAIN, 1)

	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = if danger then Color3.fromRGB(62, 32, 34) else Color3.fromRGB(38, 50, 58)
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = if danger then KEY_DANGER else KEY_BG
	end)
	b.Activated:Connect(onClick)
	return b
end

local function setPanelOpen(open: boolean)
	if not isAuthorized or not panelGroup then
		return
	end
	isPanelOpen = open
	if open then
		panelGroup.Visible = true
		panelGroup.GroupTransparency = 1
		panelGroup.Position = UDim2.new(0.5, 0, 0.5, 12)
		TweenService:Create(
			panelGroup,
			TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) }
		):Play()
		fireAdmin("RequestState", {})
	else
		local tw = TweenService:Create(
			panelGroup,
			TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, 10) }
		)
		tw.Completed:Connect(function()
			if not isPanelOpen and panelGroup then
				panelGroup.Visible = false
			end
		end)
		tw:Play()
	end
end

local function switchTab(tabName: string)
	for name, btn in pairs(tabButtons) do
		local active = name == tabName
		btn.BackgroundColor3 = if active then KEY_ACTIVE else KEY_BG
		btn.TextColor3 = if active then TEXT_MINT else TEXT_MUTED
	end
	for name, page in pairs(tabPages) do
		page.Visible = name == tabName
	end
end

local function refreshGrantRoleButtons(selfRank: number)
	for roleName, btn in pairs(grantRoleButtons) do
		local canGrant = AdminConfig.canAssignRole(selfRank, roleName)
		local isSel = selectedGrantRole == roleName
		btn.Visible = canGrant
		btn.BackgroundColor3 = if isSel then KEY_ACTIVE else KEY_BG
		btn.TextColor3 = if isSel then TEXT_MINT else TEXT_MUTED
	end
end

local function renderSnapshot(snap: AdminConfig.AdminSnapshot)
	lastSnapshot = snap
	isAuthorized = snap.authorized and snap.selfRank >= AdminConfig.ROLE_RANKS.Moderator

	if screenGui then
		screenGui.Enabled = isAuthorized
	end
	if toggleBtn then
		toggleBtn.Visible = isAuthorized
			and not Players.LocalPlayer:GetAttribute("WatchingFilm")
			and not Players.LocalPlayer:GetAttribute("ViewingCctv")
	end
	if not isAuthorized then
		isPanelOpen = false
		if panelGroup then
			panelGroup.Visible = false
		end
		return
	end

	if roleBadgeLbl then
		roleBadgeLbl.Text = string.upper(snap.selfRole)
		roleBadgeLbl.TextColor3 = if snap.selfRole == "Owner"
			then TEXT_AMBER
			elseif snap.selfRank >= 75 then TEXT_MINT
			else TEXT_PRIMARY
	end

	-- Ensure selectedUserId points to an online player
	local foundSelected: AdminConfig.AdminPlayerRow? = nil
	for _, row in ipairs(snap.players) do
		if row.userId == selectedUserId then
			foundSelected = row
			break
		end
	end
	if not foundSelected and #snap.players > 0 then
		local first = snap.players[1]
		foundSelected = first
		selectedUserId = first.userId
	end

	-- 1. Render Players List
	if playerListFrame then
		for _, child in ipairs(playerListFrame:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		for idx, row in ipairs(snap.players) do
			local isSel = row.userId == selectedUserId
			local item = Instance.new("TextButton")
			item.LayoutOrder = idx
			item.Size = UDim2.new(1, -4, 0, 32)
			item.BackgroundColor3 = if isSel then KEY_ACTIVE else RECESS_BG
			item.BorderSizePixel = 0
			item.AutoButtonColor = false
			item.Font = MONO
			item.TextSize = 11
			item.TextColor3 = if isSel then TEXT_MINT else TEXT_PRIMARY
			item.TextXAlignment = Enum.TextXAlignment.Left
			item.Text = string.format(
				"  [%s] %s (%s)",
				string.upper(string.sub(row.role, 1, 3)),
				row.username,
				if row.inLobby then "LOBBY" else "STORY"
			)
			item.Parent = playerListFrame
			makeStroke(item, if isSel then KEY_ACTIVE_BORDER else ETCH_RULE, 1)
			item.Activated:Connect(function()
				selectedUserId = row.userId
				if lastSnapshot then
					renderSnapshot(lastSnapshot)
				end
			end)
		end
	end

	if selectedInfoLbl then
		if foundSelected then
			selectedInfoLbl.Text = string.format(
				"TARGET: %s  (ID: %d)\nROLE: %s (RANK %d)  ·  MODE: %s\nCLEARANCE: L%d  ·  SUSPICION: %d%%  ·  HP: %d/%d",
				foundSelected.username,
				foundSelected.userId,
				string.upper(foundSelected.role),
				foundSelected.rank,
				if foundSelected.inLobby then "LOBBY" else "ANNEX 06",
				foundSelected.clearance,
				foundSelected.suspicion,
				foundSelected.health,
				foundSelected.maxHealth
			)
		else
			selectedInfoLbl.Text = "NO ONLINE TARGET SELECTED"
		end
	end

	-- 2. Render Shift & AI status
	if shiftStatusLbl then
		shiftStatusLbl.Text = string.format(
			"MODE: %s   ·   PHASE: %s   ·   PROCTOR: %s   ·   NPCS: %d",
			string.upper(snap.currentMode),
			string.upper(snap.currentPhase),
			if snap.proctorFrozen then "FROZEN" else "ACTIVE",
			snap.npcCount
		)
	end
	if proctorFreezeBtn then
		proctorFreezeBtn.Text = if snap.proctorFrozen then "UNFREEZE PROCTOR AI" else "FREEZE PROCTOR AI"
		proctorFreezeBtn.BackgroundColor3 = if snap.proctorFrozen then KEY_ACTIVE else KEY_BG
	end

	-- 3. Render Persistent Roles
	refreshGrantRoleButtons(snap.selfRank)
	if roleListFrame then
		for _, child in ipairs(roleListFrame:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for idx, rec in ipairs(snap.persistentRoles) do
			local row = Instance.new("Frame")
			row.LayoutOrder = idx
			row.Size = UDim2.new(1, -4, 0, 28)
			row.BackgroundColor3 = RECESS_BG
			row.BorderSizePixel = 0
			row.Parent = roleListFrame
			makeStroke(row, ETCH_RULE, 1)

			local lbl = Instance.new("TextLabel")
			lbl.BackgroundTransparency = 1
			lbl.Position = UDim2.fromOffset(8, 0)
			lbl.Size = UDim2.new(1, -92, 1, 0)
			lbl.Font = MONO
			lbl.TextSize = 11
			lbl.TextColor3 = if rec.permanent then TEXT_AMBER else TEXT_PRIMARY
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Text = string.format(
				"%s (%d)  ·  %s%s",
				rec.username,
				rec.userId,
				string.upper(rec.role),
				if rec.permanent then " [PERMANENT]" else ""
			)
			lbl.Parent = row

			local recRank = AdminConfig.getRank(rec.role)
			if not rec.permanent and snap.selfRank >= 75 and snap.selfRank > recRank then
				makeSwitch(row, "REVOKE", UDim2.fromOffset(74, 20), UDim2.new(1, -78, 0, 4), true, function()
					fireAdmin("RevokeRole", { targetUserId = rec.userId })
				end)
			end
		end
	end

	-- 4. Render Console Diagnostics & Audit Log
	if diagLabel then
		diagLabel.Text = string.format(
			"STORAGE: %s  ·  ONLINE: %d  ·  NPCS: %d  ·  PHASE: %s",
			string.upper(snap.storageMode),
			#snap.players,
			snap.npcCount,
			string.upper(snap.currentPhase)
		)
	end
	if auditListFrame then
		for _, child in ipairs(auditListFrame:GetChildren()) do
			if child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		for idx, entry in ipairs(snap.auditLog) do
			local line = Instance.new("TextLabel")
			line.LayoutOrder = idx
			line.BackgroundTransparency = 1
			line.Size = UDim2.new(1, -8, 0, 18)
			line.Font = MONO
			line.TextSize = 11
			line.TextColor3 = if entry.ok then TEXT_PRIMARY else TEXT_OXIDE
			line.TextXAlignment = Enum.TextXAlignment.Left
			line.Text = string.format("[%s] %s · %s · %s", entry.timeText, entry.actor, entry.action, entry.detail)
			line.Parent = auditListFrame
		end
	end
end

local function buildUi()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftAdminPanel"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Enabled = false
	screenGui = gui

	-- Subtle top-right toggle keycap (authorized admins only)
	local tBtn = makeSwitch(
		gui,
		"OVERSIGHT [F2]",
		UDim2.fromOffset(118, 26),
		UDim2.new(1, -130, 0, 12),
		false,
		function()
			setPanelOpen(not isPanelOpen)
		end
	)
	tBtn.Name = "AdminToggleBtn"
	tBtn.Visible = false
	tBtn.ZIndex = 20
	tBtn.BackgroundTransparency = 1
	tBtn.TextStrokeTransparency = 0.14
	tBtn.TextColor3 = Color3.fromRGB(222, 235, 232)
	tBtn.TextSize = 12
	local edge = tBtn:FindFirstChildOfClass("UIStroke")
	if edge then
		edge:Destroy()
	end
	local function updateToggle()
		local watching = Players.LocalPlayer:GetAttribute("WatchingFilm")
			or Players.LocalPlayer:GetAttribute("ViewingCctv")
		tBtn.Visible = isAuthorized and not watching
		if watching and isPanelOpen then
			setPanelOpen(false)
		end
	end
	Players.LocalPlayer:GetAttributeChangedSignal("WatchingFilm"):Connect(updateToggle)
	Players.LocalPlayer:GetAttributeChangedSignal("ViewingCctv"):Connect(updateToggle)
	toggleBtn = tBtn

	-- Main Machined Console Window
	local plate = Instance.new("CanvasGroup")
	plate.Name = "AdminConsoleWindow"
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	plate.Position = UDim2.fromScale(0.5, 0.5)
	plate.Size = UDim2.fromOffset(632, 412)
	plate.BackgroundColor3 = HOUSING_BG
	plate.BorderSizePixel = 0
	plate.Visible = false
	plate.ZIndex = 25
	plate.Parent = gui
	makeStroke(plate, BORDER_MAIN, 1)
	panelGroup = plate

	-- Dedicated brushed-steel backplate (never attach UIGradient directly to CanvasGroup!)
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	back.BorderSizePixel = 0
	back.ZIndex = 1
	back.Parent = plate
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, BACKPLATE_TOP),
		ColorSequenceKeypoint.new(1, BACKPLATE_BOT),
	})
	grad.Parent = back

	makeRivet(plate, UDim2.fromOffset(6, 6), Vector2.new(0, 0))
	makeRivet(plate, UDim2.new(1, -6, 0, 6), Vector2.new(1, 0))
	makeRivet(plate, UDim2.new(0, 6, 1, -6), Vector2.new(0, 1))
	makeRivet(plate, UDim2.new(1, -6, 1, -6), Vector2.new(1, 1))

	-- Header Bar
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(18, 10)
	title.Size = UDim2.fromOffset(240, 20)
	title.Font = SANS_BOLD
	title.TextSize = 13
	title.TextColor3 = TEXT_PRIMARY
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "MERIDIAN OVERSIGHT CONSOLE"
	title.Parent = plate

	local badge = Instance.new("TextLabel")
	badge.BackgroundTransparency = 1
	badge.Position = UDim2.fromOffset(265, 10)
	badge.Size = UDim2.fromOffset(140, 20)
	badge.Font = MONO
	badge.TextSize = 12
	badge.TextColor3 = TEXT_AMBER
	badge.TextXAlignment = Enum.TextXAlignment.Left
	badge.Text = "OWNER"
	badge.Parent = plate
	roleBadgeLbl = badge

	makeSwitch(plate, "CLOSE [F2]", UDim2.fromOffset(88, 22), UDim2.new(1, -104, 0, 9), false, function()
		setPanelOpen(false)
	end)

	local hRule = Instance.new("Frame")
	hRule.Position = UDim2.fromOffset(14, 38)
	hRule.Size = UDim2.new(1, -28, 0, 1)
	hRule.BackgroundColor3 = ETCH_RULE
	hRule.BorderSizePixel = 0
	hRule.Parent = plate

	-- Tab Strip
	local tabBar = Instance.new("Frame")
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(14, 46)
	tabBar.Size = UDim2.new(1, -28, 0, 26)
	tabBar.Parent = plate
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	local tabNames = { "PLAYERS", "SHIFT & AI", "ROLES", "CONSOLE" }
	for i, name in ipairs(tabNames) do
		local tb = Instance.new("TextButton")
		tb.LayoutOrder = i
		tb.Size = UDim2.fromScale(0, 1)
		tb.BackgroundColor3 = KEY_BG
		tb.AutoButtonColor = false
		tb.BorderSizePixel = 0
		tb.Font = SANS_BOLD
		tb.TextSize = 11
		tb.TextColor3 = TEXT_MUTED
		tb.Text = name
		tb.Parent = tabBar
		makeStroke(tb, BORDER_MAIN, 1)
		tb.Activated:Connect(function()
			AudioController.playCue("Click", 0.14, 1.05)
			switchTab(name)
		end)
		tabButtons[name] = tb

		local page = Instance.new("Frame")
		page.Name = "Page_" .. name
		page.BackgroundTransparency = 1
		page.Position = UDim2.fromOffset(14, 80)
		page.Size = UDim2.new(1, -28, 1, -94)
		page.Visible = false
		page.Parent = plate
		tabPages[name] = page
	end

	-- PAGE 1: PLAYERS
	do
		local pPage = tabPages["PLAYERS"]
		local pScroll = Instance.new("ScrollingFrame")
		pScroll.Size = UDim2.new(0, 236, 1, 0)
		pScroll.BackgroundColor3 = RECESS_BG
		pScroll.BorderSizePixel = 0
		pScroll.CanvasSize = UDim2.fromOffset(0, 0)
		pScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		pScroll.ScrollBarThickness = 4
		pScroll.Parent = pPage
		makeStroke(pScroll, ETCH_RULE, 1)
		local pList = Instance.new("UIListLayout")
		pList.SortOrder = Enum.SortOrder.LayoutOrder
		pList.Padding = UDim.new(0, 4)
		pList.Parent = pScroll
		local pPad = Instance.new("UIPadding")
		pPad.PaddingLeft, pPad.PaddingTop = UDim.new(0, 4), UDim.new(0, 4)
		pPad.Parent = pScroll
		playerListFrame = pScroll

		local right = Instance.new("Frame")
		right.BackgroundTransparency = 1
		right.Position = UDim2.fromOffset(248, 0)
		right.Size = UDim2.new(1, -248, 1, 0)
		right.Parent = pPage

		local info = Instance.new("TextLabel")
		info.Size = UDim2.new(1, 0, 0, 68)
		info.BackgroundColor3 = RECESS_BG
		info.BorderSizePixel = 0
		info.Font = MONO
		info.TextSize = 11
		info.TextColor3 = TEXT_PRIMARY
		info.TextXAlignment = Enum.TextXAlignment.Left
		info.TextYAlignment = Enum.TextYAlignment.Top
		info.TextWrapped = true
		info.Text = "SELECT A PLAYER"
		info.Parent = right
		makeStroke(info, ETCH_RULE, 1)
		local iPad = Instance.new("UIPadding")
		iPad.PaddingLeft, iPad.PaddingTop = UDim.new(0, 8), UDim.new(0, 8)
		iPad.Parent = info
		selectedInfoLbl = info

		local function tgt()
			return { targetUserId = selectedUserId }
		end

		makeSwitch(right, "HEAL", UDim2.fromOffset(112, 28), UDim2.fromOffset(0, 78), false, function()
			fireAdmin("Heal", tgt())
		end)
		makeSwitch(right, "BRING", UDim2.fromOffset(112, 28), UDim2.fromOffset(120, 78), false, function()
			fireAdmin("Bring", tgt())
		end)
		makeSwitch(right, "GOTO", UDim2.fromOffset(112, 28), UDim2.fromOffset(240, 78), false, function()
			fireAdmin("Goto", tgt())
		end)

		makeSwitch(right, "CLEARANCE L1", UDim2.fromOffset(112, 28), UDim2.fromOffset(0, 114), false, function()
			fireAdmin("SetClearance", { targetUserId = selectedUserId, level = 1 })
		end)
		makeSwitch(right, "CLEARANCE L2", UDim2.fromOffset(112, 28), UDim2.fromOffset(120, 114), false, function()
			fireAdmin("SetClearance", { targetUserId = selectedUserId, level = 2 })
		end)
		makeSwitch(right, "CLEARANCE L3", UDim2.fromOffset(112, 28), UDim2.fromOffset(240, 114), false, function()
			fireAdmin("SetClearance", { targetUserId = selectedUserId, level = 3 })
		end)

		makeSwitch(right, "CLR SUSPICION", UDim2.fromOffset(112, 28), UDim2.fromOffset(0, 150), false, function()
			fireAdmin("ResetSuspicion", tgt())
		end)
		makeSwitch(right, "SPEED 28", UDim2.fromOffset(112, 28), UDim2.fromOffset(120, 150), false, function()
			fireAdmin("SetWalkSpeed", { targetUserId = selectedUserId, speed = 28 })
		end)
		makeSwitch(right, "SPEED 16", UDim2.fromOffset(112, 28), UDim2.fromOffset(240, 150), false, function()
			fireAdmin("SetWalkSpeed", { targetUserId = selectedUserId, speed = 16 })
		end)

		makeSwitch(right, "SEND TO LOBBY", UDim2.fromOffset(172, 28), UDim2.fromOffset(0, 192), false, function()
			fireAdmin("SendToLobby", tgt())
		end)
		makeSwitch(right, "KICK TARGET", UDim2.fromOffset(172, 28), UDim2.fromOffset(180, 192), true, function()
			fireAdmin("Kick", { targetUserId = selectedUserId, reason = "Removed by Meridian Oversight." })
		end)
	end

	-- PAGE 2: SHIFT & AI
	do
		local sPage = tabPages["SHIFT & AI"]
		local sLbl = Instance.new("TextLabel")
		sLbl.Size = UDim2.new(1, 0, 0, 28)
		sLbl.BackgroundColor3 = RECESS_BG
		sLbl.BorderSizePixel = 0
		sLbl.Font = MONO
		sLbl.TextSize = 11
		sLbl.TextColor3 = TEXT_MINT
		sLbl.Text = "MODE: LOBBY · PHASE: LOBBY"
		sLbl.Parent = sPage
		makeStroke(sLbl, ETCH_RULE, 1)
		shiftStatusLbl = sLbl

		makeSwitch(sPage, "START STORY SHIFT", UDim2.fromOffset(194, 30), UDim2.fromOffset(0, 38), false, function()
			fireAdmin("StartStory", {})
		end)
		makeSwitch(sPage, "RESET SHIFT", UDim2.fromOffset(194, 30), UDim2.fromOffset(204, 38), false, function()
			fireAdmin("ResetShift", {})
		end)
		proctorFreezeBtn = makeSwitch(
			sPage,
			"FREEZE PROCTOR AI",
			UDim2.fromOffset(196, 30),
			UDim2.fromOffset(408, 38),
			false,
			function()
				fireAdmin("ToggleProctorFreeze", {})
			end
		)

		local pHdr = Instance.new("TextLabel")
		pHdr.BackgroundTransparency = 1
		pHdr.Position = UDim2.fromOffset(0, 80)
		pHdr.Size = UDim2.new(1, 0, 0, 18)
		pHdr.Font = SANS_BOLD
		pHdr.TextSize = 11
		pHdr.TextColor3 = TEXT_MUTED
		pHdr.TextXAlignment = Enum.TextXAlignment.Left
		pHdr.Text = "FORCE SHIFT PHASE"
		pHdr.Parent = sPage

		for idx, phase in ipairs(AdminConfig.VALID_PHASES) do
			local col = (idx - 1) % 4
			local row = math.floor((idx - 1) / 4)
			makeSwitch(
				sPage,
				string.upper(phase),
				UDim2.fromOffset(146, 28),
				UDim2.fromOffset(col * 152, 102 + row * 34),
				phase == "Lockdown" or phase == "Failed",
				function()
					fireAdmin("ForcePhase", { phase = phase })
				end
			)
		end

		local hHdr = Instance.new("TextLabel")
		hHdr.BackgroundTransparency = 1
		hHdr.Position = UDim2.fromOffset(0, 182)
		hHdr.Size = UDim2.new(1, 0, 0, 18)
		hHdr.Font = SANS_BOLD
		hHdr.TextSize = 11
		hHdr.TextColor3 = TEXT_MUTED
		hHdr.TextXAlignment = Enum.TextXAlignment.Left
		hHdr.Text = "TRIGGER HORROR CUE"
		hHdr.Parent = sPage

		for idx, kind in ipairs({ "Flicker", "PowerOutage", "Footsteps" }) do
			makeSwitch(
				sPage,
				string.upper(kind),
				UDim2.fromOffset(194, 28),
				UDim2.fromOffset((idx - 1) * 204, 204),
				false,
				function()
					fireAdmin("TriggerHorror", { kind = kind })
				end
			)
		end
	end

	-- PAGE 3: ROLES & PERSISTENT PERMISSIONS
	do
		local rPage = tabPages["ROLES"]
		local userBox = Instance.new("TextBox")
		userBox.Position = UDim2.fromOffset(0, 0)
		userBox.Size = UDim2.fromOffset(210, 28)
		userBox.BackgroundColor3 = RECESS_BG
		userBox.TextColor3 = TEXT_PRIMARY
		userBox.PlaceholderText = "Username or UserId..."
		userBox.PlaceholderColor3 = TEXT_MUTED
		userBox.Font = MONO
		userBox.TextSize = 11
		userBox.Text = ""
		userBox.ClearTextOnFocus = false
		userBox.BorderSizePixel = 0
		userBox.Parent = rPage
		makeStroke(userBox, BORDER_MAIN, 1)

		for idx, roleName in ipairs(AdminConfig.ASSIGNABLE_ROLES) do
			local rb = makeSwitch(
				rPage,
				string.upper(roleName),
				UDim2.fromOffset(92, 28),
				UDim2.fromOffset(218 + (idx - 1) * 96, 0),
				false,
				function()
					selectedGrantRole = roleName
					if lastSnapshot then
						refreshGrantRoleButtons(lastSnapshot.selfRank)
					end
				end
			)
			grantRoleButtons[roleName] = rb
		end

		makeSwitch(rPage, "GRANT", UDim2.fromOffset(94, 28), UDim2.fromOffset(510, 0), false, function()
			if #userBox.Text > 0 then
				fireAdmin("GrantRole", { target = userBox.Text, role = selectedGrantRole })
				userBox.Text = ""
			end
		end)

		local rScroll = Instance.new("ScrollingFrame")
		rScroll.Position = UDim2.fromOffset(0, 38)
		rScroll.Size = UDim2.new(1, 0, 1, -38)
		rScroll.BackgroundColor3 = RECESS_BG
		rScroll.BorderSizePixel = 0
		rScroll.CanvasSize = UDim2.fromOffset(0, 0)
		rScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		rScroll.ScrollBarThickness = 4
		rScroll.Parent = rPage
		makeStroke(rScroll, ETCH_RULE, 1)
		local rList = Instance.new("UIListLayout")
		rList.SortOrder = Enum.SortOrder.LayoutOrder
		rList.Padding = UDim.new(0, 4)
		rList.Parent = rScroll
		local rPad = Instance.new("UIPadding")
		rPad.PaddingLeft, rPad.PaddingTop = UDim.new(0, 4), UDim.new(0, 4)
		rPad.Parent = rScroll
		roleListFrame = rScroll
	end

	-- PAGE 4: CONSOLE & AUDIT LOG
	do
		local cPage = tabPages["CONSOLE"]
		local diag = Instance.new("TextLabel")
		diag.Size = UDim2.new(1, 0, 0, 24)
		diag.BackgroundColor3 = RECESS_BG
		diag.BorderSizePixel = 0
		diag.Font = MONO
		diag.TextSize = 11
		diag.TextColor3 = TEXT_AMBER
		diag.Text = "STORAGE: ---"
		diag.Parent = cPage
		makeStroke(diag, ETCH_RULE, 1)
		diagLabel = diag

		local cmdBox = Instance.new("TextBox")
		cmdBox.Position = UDim2.fromOffset(0, 32)
		cmdBox.Size = UDim2.new(1, -96, 0, 28)
		cmdBox.BackgroundColor3 = RECESS_BG
		cmdBox.TextColor3 = TEXT_PRIMARY
		cmdBox.PlaceholderText = "/phase Lockdown | /clearance 3 | /speed 28 | /grant <user> Admin | /revoke <user>"
		cmdBox.PlaceholderColor3 = TEXT_MUTED
		cmdBox.Font = MONO
		cmdBox.TextSize = 11
		cmdBox.Text = ""
		cmdBox.ClearTextOnFocus = false
		cmdBox.BorderSizePixel = 0
		cmdBox.TextXAlignment = Enum.TextXAlignment.Left
		cmdBox.Parent = cPage
		makeStroke(cmdBox, BORDER_MAIN, 1)
		local cPad = Instance.new("UIPadding")
		cPad.PaddingLeft = UDim.new(0, 8)
		cPad.Parent = cmdBox

		local function runCmd()
			if #cmdBox.Text > 0 then
				fireAdmin("RunSlash", { line = cmdBox.Text })
				cmdBox.Text = ""
			end
		end
		cmdBox.FocusLost:Connect(function(enterPressed: boolean)
			if enterPressed then
				runCmd()
			end
		end)
		makeSwitch(cPage, "EXECUTE", UDim2.fromOffset(88, 28), UDim2.new(1, -88, 0, 32), false, runCmd)

		local aScroll = Instance.new("ScrollingFrame")
		aScroll.Position = UDim2.fromOffset(0, 68)
		aScroll.Size = UDim2.new(1, 0, 1, -68)
		aScroll.BackgroundColor3 = RECESS_BG
		aScroll.BorderSizePixel = 0
		aScroll.CanvasSize = UDim2.fromOffset(0, 0)
		aScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		aScroll.ScrollBarThickness = 4
		aScroll.Parent = cPage
		makeStroke(aScroll, ETCH_RULE, 1)
		local aList = Instance.new("UIListLayout")
		aList.SortOrder = Enum.SortOrder.LayoutOrder
		aList.Padding = UDim.new(0, 2)
		aList.Parent = aScroll
		local aPad = Instance.new("UIPadding")
		aPad.PaddingLeft, aPad.PaddingTop = UDim.new(0, 6), UDim.new(0, 6)
		aPad.Parent = aScroll
		auditListFrame = aScroll
	end

	switchTab("PLAYERS")
	gui.Parent = playerGui
end

function AdminPanelController.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	buildUi()

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if
			not gameProcessed
			and isAuthorized
			and not Players.LocalPlayer:GetAttribute("WatchingFilm")
			and input.KeyCode == Enum.KeyCode.F2
		then
			setPanelOpen(not isPanelOpen)
		end
	end)

	remoteMap.AdminSnapshot.OnClientEvent:Connect(function(snap: AdminConfig.AdminSnapshot)
		renderSnapshot(snap)
	end)
end

-- Helper for Studio visual verification
AdminPanelController.setPanelOpen = setPanelOpen

return AdminPanelController
