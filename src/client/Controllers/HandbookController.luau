--!strict
--[[
	HandbookController — Meridian Biotech Compliance Handbook & Incident Log
	Sharp 0px-corner matte Swiss-corporate binder (AftershiftHandbookGui, DisplayOrder = 28).
	Tabs:
	  1. NINE TENETS         — The Founder's Nine Tenets (StoryData.FOUNDER_TENETS)
	  2. 15-FLOOR DIRECTORY  — Meridian Biotech FL 01–FL 15 hierarchy (StoryData.FLOOR_DIRECTORY)
	  3. INCIDENT ARCHIVE    — Live-synced Evidence, Clearance, Level 07 Recall & Observation logs
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local StoryData = require(Shared:WaitForChild("StoryData"))

local SoundManager = require("./SoundManager")

export type HandbookSyncPayload = {
	unlockedEvidenceIds: { [string]: boolean },
	unlockedRecallIds: { [string]: boolean },
	recallCount: number,
	recallTotal: number,
	phase: string,
	latestEntryId: string?,
}

type TabKey = "TENETS" | "DIRECTORY" | "ARCHIVE"

local HandbookController = {}

local localPlayer = Players.LocalPlayer

-- Palette derived directly from Constants.PALETTE (strict 0px Swiss corporate aesthetic)
local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local C_INK = rgb(Constants.PALETTE.Ink)
local C_TEAL = rgb(Constants.PALETTE.Teal)
local C_SCREEN = rgb(Constants.PALETTE.Screen)
local C_PAPER = rgb(Constants.PALETTE.Paper)
local C_METAL = rgb(Constants.PALETTE.Metal)
local C_AMBER = rgb(Constants.PALETTE.Amber)
local C_MINT = rgb(Constants.PALETTE.Mint)
local C_ALERT = rgb(Constants.PALETTE.Alert)

local C_BACKDROP = Color3.fromRGB(9, 14, 17)
local C_SURFACE = Color3.fromRGB(16, 25, 30)
local C_CARD = Color3.fromRGB(20, 32, 38)
local C_CARD_LOCKED = Color3.fromRGB(14, 21, 25)
local C_RULE = Color3.fromRGB(46, 68, 76)
local C_MUTED_TEXT = Color3.fromRGB(154, 168, 170)

local FONT_REG = Enum.Font.Gotham
local FONT_MED = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamBold
local FONT_MONO = Enum.Font.Code

local TAB_ORDER: { TabKey } = { "TENETS" :: TabKey, "DIRECTORY" :: TabKey, "ARCHIVE" :: TabKey }
local TAB_LABELS: { [string]: string } = {
	TENETS = "NINE TENETS",
	DIRECTORY = "15-FLOOR DIRECTORY",
	ARCHIVE = "INCIDENT ARCHIVE",
}

local started = false
local openState = false
local activeTab: TabKey = "TENETS"
local hasUnreadArchive = false
local selectedArchiveId: string? = nil

local syncState: HandbookSyncPayload = {
	unlockedEvidenceIds = {},
	unlockedRecallIds = {},
	recallCount = 0,
	recallTotal = 4,
	phase = "ClockIn",
	latestEntryId = nil,
}

-- UI references
local screenGui: ScreenGui? = nil
local rootShade: Frame? = nil
local binderGroup: CanvasGroup? = nil
local phaseMetaLbl: TextLabel? = nil
local recallMetaLbl: TextLabel? = nil
local tabButtons: { [string]: TextButton } = {}
local tabPages: { [string]: ScrollingFrame } = {}
local archiveUnreadDot: Frame? = nil
local archiveUnreadBadge: TextLabel? = nil
local archiveCountLbl: TextLabel? = nil
local archiveListContainer: Frame? = nil

-- Toast UI references
local toastBtn: TextButton? = nil
local toastTitleLbl: TextLabel? = nil
local toastSubLbl: TextLabel? = nil
local toastSeq = 0

local function playPageSound()
	if not SoundManager.playUI("HandbookPage") then
		SoundManager.playUI("TextReveal")
	end
end

local function addHairline(parent: Instance, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function makeHorizontalRule(parent: Instance, layoutOrder: number?, color: Color3?): Frame
	local rule = Instance.new("Frame")
	rule.Name = "HairlineRule"
	rule.Size = UDim2.new(1, 0, 0, 1)
	rule.BackgroundColor3 = color or C_RULE
	rule.BorderSizePixel = 0
	if layoutOrder then
		rule.LayoutOrder = layoutOrder
	end
	rule.Parent = parent
	return rule
end

local function normalizeTab(tab: string?): TabKey?
	if not tab then
		return nil
	end
	local upper = string.upper(tab)
	if upper == "TENETS" or upper == "NINE TENETS" or upper == "FOUNDER" then
		return "TENETS"
	elseif upper == "DIRECTORY" or upper == "15-FLOOR DIRECTORY" or upper == "FLOORS" then
		return "DIRECTORY"
	elseif upper == "ARCHIVE" or upper == "INCIDENT ARCHIVE" or upper == "INCIDENTS" or upper == "LOG" then
		return "ARCHIVE"
	end
	return nil
end

local function isEntryUnlocked(entry: StoryData.ArchiveEntry): boolean
	if syncState.unlockedEvidenceIds[entry.id] or syncState.unlockedRecallIds[entry.id] then
		return true
	end
	return false
end

local function findArchiveEntry(entryId: string?): StoryData.ArchiveEntry?
	if not entryId then
		return nil
	end
	for _, entry in ipairs(StoryData.ARCHIVE_ENTRIES) do
		if entry.id == entryId then
			return entry
		end
	end
	return nil
end

local function updateUnreadIndicator()
	if archiveUnreadDot then
		archiveUnreadDot.Visible = hasUnreadArchive
	end
	if archiveUnreadBadge then
		archiveUnreadBadge.Visible = hasUnreadArchive
	end
end

local function updateHeaderMeta()
	if phaseMetaLbl then
		local phaseText = syncState.phase or "SHIFT 01"
		phaseMetaLbl.Text = "PHASE: " .. string.upper(phaseText)
		phaseMetaLbl.TextColor3 = if phaseText == "Lockdown" or phaseText == "Escape" then C_ALERT else C_MUTED_TEXT
	end
	if recallMetaLbl then
		recallMetaLbl.Text =
			string.format("RECALLS: %d / %d", syncState.recallCount, math.max(1, syncState.recallTotal))
	end
end

local function showArchiveToast(entryId: string)
	if openState and activeTab == "ARCHIVE" then
		return
	end
	local btn = toastBtn
	if not btn then
		return
	end
	local entry = findArchiveEntry(entryId)
	if toastTitleLbl then
		toastTitleLbl.Text = "NEW ARCHIVE ENTRY"
	end
	if toastSubLbl then
		if entry then
			toastSubLbl.Text = string.format("%s · %s  [H]", entry.code, string.upper(entry.title))
		else
			toastSubLbl.Text = string.format("%s LOGGED  [H]", entryId)
		end
	end

	toastSeq += 1
	local mySeq = toastSeq
	btn.Visible = true

	if GuiService.ReducedMotionEnabled then
		btn.BackgroundTransparency = 0.04
	else
		btn.Position = UDim2.new(1, -24, 0, 12)
		TweenService:Create(
			btn,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.new(1, -24, 0, 22) }
		):Play()
	end

	task.delay(4.4, function()
		if toastSeq ~= mySeq then
			return
		end
		if toastBtn then
			toastBtn.Visible = false
		end
	end)
end

local function rebuildArchiveList()
	local container = archiveListContainer
	if not container then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end

	local unlockedTotal = 0
	for _, entry in ipairs(StoryData.ARCHIVE_ENTRIES) do
		if isEntryUnlocked(entry) then
			unlockedTotal += 1
		end
	end

	if archiveCountLbl then
		archiveCountLbl.Text = string.format(
			"LOGGED RECORDS: %02d / %02d   ·   LEVEL 07 RECALLS: %d / %d",
			unlockedTotal,
			#StoryData.ARCHIVE_ENTRIES,
			syncState.recallCount,
			math.max(1, syncState.recallTotal)
		)
	end

	for idx, entry in ipairs(StoryData.ARCHIVE_ENTRIES) do
		local unlocked = isEntryUnlocked(entry)
		local isLatest = syncState.latestEntryId == entry.id
		local expanded = unlocked and (selectedArchiveId == entry.id)

		local card = Instance.new("Frame")
		card.Name = "Archive_" .. entry.id
		card.LayoutOrder = idx
		card.Size = UDim2.fromScale(1, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = if unlocked then C_CARD else C_CARD_LOCKED
		card.BorderSizePixel = 0
		card.Parent = container
		addHairline(card, if isLatest and unlocked then C_MINT else C_RULE, 1)

		local cardLayout = Instance.new("UIListLayout")
		cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cardLayout.Padding = UDim.new(0, 0)
		cardLayout.Parent = card

		local headerBtn = Instance.new("TextButton")
		headerBtn.Name = "HeaderBtn"
		headerBtn.LayoutOrder = 1
		headerBtn.Size = UDim2.new(1, 0, 0, 48)
		headerBtn.BackgroundColor3 = if expanded then C_SCREEN else (if unlocked then C_CARD else C_CARD_LOCKED)
		headerBtn.AutoButtonColor = false
		headerBtn.BorderSizePixel = 0
		headerBtn.Text = ""
		headerBtn.Selectable = true
		headerBtn.Active = true
		headerBtn.Parent = card

		local hPad = Instance.new("UIPadding")
		hPad.PaddingLeft = UDim.new(0, 14)
		hPad.PaddingRight = UDim.new(0, 14)
		hPad.Parent = headerBtn

		local codeLbl = Instance.new("TextLabel")
		codeLbl.Size = UDim2.new(0, 88, 1, 0)
		codeLbl.BackgroundTransparency = 1
		codeLbl.Font = FONT_MONO
		codeLbl.TextSize = 13
		codeLbl.TextXAlignment = Enum.TextXAlignment.Left
		codeLbl.TextColor3 = if unlocked
			then (if entry.category == "Clearance"
				then C_AMBER
				elseif entry.category == "Recall" then C_MINT
				else C_PAPER)
			else C_METAL
		codeLbl.Text = entry.code
		codeLbl.Parent = headerBtn

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Position = UDim2.fromOffset(96, 0)
		titleLbl.Size = UDim2.new(1, -240, 1, 0)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = if unlocked then FONT_MED else FONT_REG
		titleLbl.TextSize = 14
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.TextColor3 = if unlocked then C_PAPER else C_MUTED_TEXT
		titleLbl.Text = if unlocked then entry.title else "[ SEALED — UNLOGGED RECORD ]"
		titleLbl.Parent = headerBtn

		local statusLbl = Instance.new("TextLabel")
		statusLbl.AnchorPoint = Vector2.new(1, 0)
		statusLbl.Position = UDim2.fromScale(1, 0)
		statusLbl.Size = UDim2.new(0, 136, 1, 0)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = FONT_MONO
		statusLbl.TextSize = 11
		statusLbl.TextXAlignment = Enum.TextXAlignment.Right
		statusLbl.TextColor3 = if not unlocked then C_METAL elseif isLatest then C_MINT else C_MUTED_TEXT
		if not unlocked then
			statusLbl.Text = "LOCKED · " .. string.upper(entry.category)
		elseif expanded then
			statusLbl.Text = "OPEN [-]"
		else
			statusLbl.Text = if isLatest then "NEW · READ [+]" else "LOGGED [+]"
		end
		statusLbl.Parent = headerBtn

		SoundManager.bindButton(headerBtn)
		headerBtn.Activated:Connect(function()
			if not unlocked then
				return
			end
			if selectedArchiveId == entry.id then
				selectedArchiveId = nil
			else
				selectedArchiveId = entry.id
			end
			playPageSound()
			rebuildArchiveList()
		end)

		if expanded then
			makeHorizontalRule(card, 2, C_RULE)

			local bodyFrame = Instance.new("Frame")
			bodyFrame.Name = "Body"
			bodyFrame.LayoutOrder = 3
			bodyFrame.Size = UDim2.fromScale(1, 0)
			bodyFrame.AutomaticSize = Enum.AutomaticSize.Y
			bodyFrame.BackgroundColor3 = C_SURFACE
			bodyFrame.BorderSizePixel = 0
			bodyFrame.Parent = card

			local bPad = Instance.new("UIPadding")
			bPad.PaddingTop = UDim.new(0, 12)
			bPad.PaddingBottom = UDim.new(0, 14)
			bPad.PaddingLeft = UDim.new(0, 16)
			bPad.PaddingRight = UDim.new(0, 16)
			bPad.Parent = bodyFrame

			local bLayout = Instance.new("UIListLayout")
			bLayout.SortOrder = Enum.SortOrder.LayoutOrder
			bLayout.Padding = UDim.new(0, 8)
			bLayout.Parent = bodyFrame

			local metaRow = Instance.new("TextLabel")
			metaRow.LayoutOrder = 1
			metaRow.Size = UDim2.new(1, 0, 0, 16)
			metaRow.BackgroundTransparency = 1
			metaRow.Font = FONT_MONO
			metaRow.TextSize = 11
			metaRow.TextXAlignment = Enum.TextXAlignment.Left
			metaRow.TextColor3 = C_AMBER
			metaRow.Text = string.format(
				"CATEGORY: %s   |   STAMP: %s   |   ID: %s",
				string.upper(entry.category),
				entry.dateLogged,
				entry.id
			)
			metaRow.Parent = bodyFrame

			local summaryLbl = Instance.new("TextLabel")
			summaryLbl.LayoutOrder = 2
			summaryLbl.Size = UDim2.fromScale(1, 0)
			summaryLbl.AutomaticSize = Enum.AutomaticSize.Y
			summaryLbl.BackgroundTransparency = 1
			summaryLbl.Font = FONT_MED
			summaryLbl.TextSize = 13
			summaryLbl.TextWrapped = true
			summaryLbl.TextXAlignment = Enum.TextXAlignment.Left
			summaryLbl.TextColor3 = C_PAPER
			summaryLbl.Text = entry.summary
			summaryLbl.Parent = bodyFrame

			local transcriptBox = Instance.new("Frame")
			transcriptBox.LayoutOrder = 3
			transcriptBox.Size = UDim2.fromScale(1, 0)
			transcriptBox.AutomaticSize = Enum.AutomaticSize.Y
			transcriptBox.BackgroundColor3 = C_INK
			transcriptBox.BorderSizePixel = 0
			transcriptBox.Parent = bodyFrame
			addHairline(transcriptBox, C_TEAL, 1)

			local tPad = Instance.new("UIPadding")
			tPad.PaddingTop = UDim.new(0, 10)
			tPad.PaddingBottom = UDim.new(0, 10)
			tPad.PaddingLeft = UDim.new(0, 12)
			tPad.PaddingRight = UDim.new(0, 12)
			tPad.Parent = transcriptBox

			local transcriptLbl = Instance.new("TextLabel")
			transcriptLbl.Size = UDim2.fromScale(1, 0)
			transcriptLbl.AutomaticSize = Enum.AutomaticSize.Y
			transcriptLbl.BackgroundTransparency = 1
			transcriptLbl.Font = FONT_MONO
			transcriptLbl.TextSize = 13
			transcriptLbl.TextWrapped = true
			transcriptLbl.TextXAlignment = Enum.TextXAlignment.Left
			transcriptLbl.TextYAlignment = Enum.TextYAlignment.Top
			transcriptLbl.TextColor3 = C_PAPER
			transcriptLbl.Text = entry.transcript
			transcriptLbl.Parent = transcriptBox
		end
	end
end

local function switchTab(nextTab: TabKey, silent: boolean?)
	activeTab = nextTab
	for _, key in ipairs(TAB_ORDER) do
		local btn = tabButtons[key]
		local page = tabPages[key]
		local isSelected = key == nextTab
		if btn then
			btn.BackgroundColor3 = if isSelected then C_SCREEN else C_SURFACE
			btn.TextColor3 = if isSelected then C_MINT else C_MUTED_TEXT
			local stroke = btn:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if isSelected then C_MINT else C_RULE
			end
		end
		if page then
			page.Visible = isSelected
		end
	end

	if nextTab == "ARCHIVE" then
		hasUnreadArchive = false
		updateUnreadIndicator()
		if toastBtn then
			toastBtn.Visible = false
		end
		rebuildArchiveList()
	end

	if not silent then
		playPageSound()
	end
end

local function buildTenetsPage(page: ScrollingFrame)
	local intro = Instance.new("TextLabel")
	intro.LayoutOrder = 0
	intro.Size = UDim2.fromScale(1, 0)
	intro.AutomaticSize = Enum.AutomaticSize.Y
	intro.BackgroundTransparency = 1
	intro.Font = FONT_MONO
	intro.TextSize = 12
	intro.TextWrapped = true
	intro.TextXAlignment = Enum.TextXAlignment.Left
	intro.TextColor3 = C_MUTED_TEXT
	intro.Text =
		"OFFICE OF THE FOUNDER · COMPLIANCE SCRIPTURE (ANNEX 06 EDITION). PLEASE RECITE INTERNALLY PRIOR TO CLOCK-IN."
	intro.Parent = page

	for _, tenet in ipairs(StoryData.FOUNDER_TENETS) do
		local row = Instance.new("Frame")
		row.Name = "Tenet_" .. tostring(tenet.index)
		row.LayoutOrder = tenet.index
		row.Size = UDim2.fromScale(1, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = C_CARD
		row.BorderSizePixel = 0
		row.Parent = page
		addHairline(row, C_RULE, 1)

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 12)
		pad.PaddingBottom = UDim.new(0, 12)
		pad.PaddingLeft = UDim.new(0, 14)
		pad.PaddingRight = UDim.new(0, 14)
		pad.Parent = row

		local numeral = Instance.new("TextLabel")
		numeral.Size = UDim2.fromOffset(44, 22)
		numeral.BackgroundTransparency = 1
		numeral.Font = FONT_MONO
		numeral.TextSize = 14
		numeral.TextXAlignment = Enum.TextXAlignment.Right
		numeral.TextColor3 = C_MINT
		numeral.Text = tenet.roman .. "."
		numeral.Parent = row

		local content = Instance.new("Frame")
		content.Position = UDim2.fromOffset(58, 0)
		content.Size = UDim2.new(1, -58, 0, 0)
		content.AutomaticSize = Enum.AutomaticSize.Y
		content.BackgroundTransparency = 1
		content.Parent = row

		local cLayout = Instance.new("UIListLayout")
		cLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cLayout.Padding = UDim.new(0, 4)
		cLayout.Parent = content

		local title = Instance.new("TextLabel")
		title.LayoutOrder = 1
		title.Size = UDim2.new(1, 0, 0, 20)
		title.BackgroundTransparency = 1
		title.Font = FONT_BOLD
		title.TextSize = 13
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C_PAPER
		title.Text = tenet.title
		title.Parent = content

		local body = Instance.new("TextLabel")
		body.LayoutOrder = 2
		body.Size = UDim2.fromScale(1, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.BackgroundTransparency = 1
		body.Font = FONT_REG
		body.TextSize = 14
		body.TextWrapped = true
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextColor3 = C_MUTED_TEXT
		body.Text = tenet.text
		body.Parent = content
	end
end

local function buildDirectoryPage(page: ScrollingFrame)
	local header = Instance.new("TextLabel")
	header.LayoutOrder = 0
	header.Size = UDim2.fromScale(1, 0)
	header.AutomaticSize = Enum.AutomaticSize.Y
	header.BackgroundTransparency = 1
	header.Font = FONT_MONO
	header.TextSize = 12
	header.TextWrapped = true
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = C_MUTED_TEXT
	header.Text =
		"MERIDIAN BIOTECH VERTICAL DIRECTORY (15 TIERS). ONLY FL 01, FL 06, AND FL 07 ARE ACCESSIBLE DURING CHAPTER 01."
	header.Parent = page

	for idx, floor in ipairs(StoryData.FLOOR_DIRECTORY) do
		local row = Instance.new("Frame")
		row.Name = "Floor_" .. floor.code
		row.LayoutOrder = idx
		row.Size = UDim2.fromScale(1, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = if floor.playable then C_CARD else C_CARD_LOCKED
		row.BorderSizePixel = 0
		row.Parent = page
		addHairline(row, if floor.playable then C_TEAL else C_RULE, 1)

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 10)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.PaddingLeft = UDim.new(0, 14)
		pad.PaddingRight = UDim.new(0, 14)
		pad.Parent = row

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.Padding = UDim.new(0, 4)
		rowLayout.Parent = row

		local topLine = Instance.new("Frame")
		topLine.LayoutOrder = 1
		topLine.Size = UDim2.new(1, 0, 0, 22)
		topLine.BackgroundTransparency = 1
		topLine.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -210, 1, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = if floor.playable then FONT_BOLD else FONT_MED
		nameLbl.TextSize = 14
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.TextColor3 = if floor.playable then C_PAPER else C_MUTED_TEXT
		nameLbl.Text = floor.name
		nameLbl.Parent = topLine

		local statusTag = Instance.new("TextLabel")
		statusTag.AnchorPoint = Vector2.new(1, 0)
		statusTag.Position = UDim2.new(1, -76, 0, 0)
		statusTag.Size = UDim2.new(0, 126, 1, 0)
		statusTag.BackgroundTransparency = 1
		statusTag.Font = FONT_MONO
		statusTag.TextSize = 11
		statusTag.TextXAlignment = Enum.TextXAlignment.Right
		statusTag.TextColor3 = if floor.playable then C_MINT else C_METAL
		statusTag.Text = if floor.playable then "ACCESSIBLE" else string.upper(floor.zone)
		statusTag.Parent = topLine

		-- Right-aligned tabular floor code (FL 01 .. FL 15)
		local codeLbl = Instance.new("TextLabel")
		codeLbl.AnchorPoint = Vector2.new(1, 0)
		codeLbl.Position = UDim2.fromScale(1, 0)
		codeLbl.Size = UDim2.new(0, 64, 1, 0)
		codeLbl.BackgroundTransparency = 1
		codeLbl.Font = FONT_MONO
		codeLbl.TextSize = 13
		codeLbl.TextXAlignment = Enum.TextXAlignment.Right
		codeLbl.TextColor3 = if floor.playable then C_AMBER else C_METAL
		codeLbl.Text = floor.code
		codeLbl.Parent = topLine

		local summaryLbl = Instance.new("TextLabel")
		summaryLbl.LayoutOrder = 2
		summaryLbl.Size = UDim2.fromScale(1, 0)
		summaryLbl.AutomaticSize = Enum.AutomaticSize.Y
		summaryLbl.BackgroundTransparency = 1
		summaryLbl.Font = FONT_REG
		summaryLbl.TextSize = 13
		summaryLbl.TextWrapped = true
		summaryLbl.TextXAlignment = Enum.TextXAlignment.Left
		summaryLbl.TextColor3 = C_MUTED_TEXT
		summaryLbl.Text = floor.summary
		summaryLbl.Parent = row
	end
end

local function buildArchivePage(page: ScrollingFrame)
	local countLbl = Instance.new("TextLabel")
	countLbl.Name = "ArchiveCount"
	countLbl.LayoutOrder = 0
	countLbl.Size = UDim2.new(1, 0, 0, 20)
	countLbl.BackgroundTransparency = 1
	countLbl.Font = FONT_MONO
	countLbl.TextSize = 12
	countLbl.TextXAlignment = Enum.TextXAlignment.Left
	countLbl.TextColor3 = C_MINT
	countLbl.Text = "LOGGED RECORDS: 00 / 10   ·   LEVEL 07 RECALLS: 0 / 4"
	countLbl.Parent = page
	archiveCountLbl = countLbl

	local listHolder = Instance.new("Frame")
	listHolder.Name = "ArchiveList"
	listHolder.LayoutOrder = 1
	listHolder.Size = UDim2.fromScale(1, 0)
	listHolder.AutomaticSize = Enum.AutomaticSize.Y
	listHolder.BackgroundTransparency = 1
	listHolder.Parent = page

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = listHolder

	archiveListContainer = listHolder
	rebuildArchiveList()
end

local function makeScrollPage(parent: Instance, name: string): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = C_TEAL
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Visible = false
	scroll.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 14)
	pad.PaddingBottom = UDim.new(0, 18)
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = scroll

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = scroll

	return scroll
end

local function buildGui()
	if screenGui and screenGui.Parent then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftHandbookGui"
	gui.DisplayOrder = 28
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	screenGui = gui

	-- Full-screen subtle matte shade behind binder
	local shade = Instance.new("Frame")
	shade.Name = "BackdropShade"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = C_BACKDROP
	shade.BackgroundTransparency = 0.32
	shade.BorderSizePixel = 0
	shade.Visible = false
	shade.Parent = gui
	rootShade = shade

	-- Centered Swiss-corporate binder (0px corners, 1px hairlines)
	local group = Instance.new("CanvasGroup")
	group.Name = "HandbookBinder"
	group.AnchorPoint = Vector2.new(0.5, 0.5)
	group.Position = UDim2.fromScale(0.5, 0.5)
	group.Size = UDim2.fromScale(0.88, 0.84)
	group.BackgroundColor3 = C_SURFACE
	group.BorderSizePixel = 0
	group.Visible = false
	group.Parent = gui
	addHairline(group, C_TEAL, 1)
	binderGroup = group

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MinSize = Vector2.new(320, 360)
	sizeLimit.MaxSize = Vector2.new(920, 680)
	sizeLimit.Parent = group

	-- Top institutional header bar
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 68)
	header.BackgroundColor3 = C_INK
	header.BorderSizePixel = 0
	header.Parent = group

	local hPad = Instance.new("UIPadding")
	hPad.PaddingLeft = UDim.new(0, 18)
	hPad.PaddingRight = UDim.new(0, 14)
	hPad.PaddingTop = UDim.new(0, 10)
	hPad.PaddingBottom = UDim.new(0, 10)
	hPad.Parent = header

	local formCode = Instance.new("TextLabel")
	formCode.Size = UDim2.new(1, -180, 0, 16)
	formCode.BackgroundTransparency = 1
	formCode.Font = FONT_MONO
	formCode.TextSize = 11
	formCode.TextXAlignment = Enum.TextXAlignment.Left
	formCode.TextColor3 = C_MINT
	formCode.Text = "FORM M-06-HB · REV. 9   /   " .. Constants.CORPORATION_NAME
	formCode.Parent = header

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 18)
	title.Size = UDim2.new(1, -210, 0, 28)
	title.BackgroundTransparency = 1
	title.Font = FONT_BOLD
	title.TextSize = 17
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextColor3 = C_PAPER
	title.Text = "COMPLIANCE HANDBOOK & INCIDENT LOG"
	title.Parent = header

	local metaBox = Instance.new("Frame")
	metaBox.AnchorPoint = Vector2.new(1, 0.5)
	metaBox.Position = UDim2.new(1, -96, 0.5, 0)
	metaBox.Size = UDim2.fromOffset(160, 36)
	metaBox.BackgroundTransparency = 1
	metaBox.Parent = header

	local pMeta = Instance.new("TextLabel")
	pMeta.Size = UDim2.new(1, 0, 0, 16)
	pMeta.BackgroundTransparency = 1
	pMeta.Font = FONT_MONO
	pMeta.TextSize = 11
	pMeta.TextXAlignment = Enum.TextXAlignment.Right
	pMeta.TextColor3 = C_MUTED_TEXT
	pMeta.Text = "PHASE: CLOCKIN"
	pMeta.Parent = metaBox
	phaseMetaLbl = pMeta

	local rMeta = Instance.new("TextLabel")
	rMeta.Position = UDim2.fromOffset(0, 18)
	rMeta.Size = UDim2.new(1, 0, 0, 16)
	rMeta.BackgroundTransparency = 1
	rMeta.Font = FONT_MONO
	rMeta.TextSize = 11
	rMeta.TextXAlignment = Enum.TextXAlignment.Right
	rMeta.TextColor3 = C_AMBER
	rMeta.Text = "RECALLS: 0 / 4"
	rMeta.Parent = metaBox
	recallMetaLbl = rMeta

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.fromScale(1, 0.5)
	closeBtn.Size = UDim2.fromOffset(84, 42)
	closeBtn.BackgroundColor3 = C_SURFACE
	closeBtn.AutoButtonColor = false
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = FONT_MONO
	closeBtn.TextSize = 12
	closeBtn.TextColor3 = C_PAPER
	closeBtn.Text = "CLOSE [H]"
	closeBtn.Selectable = true
	closeBtn.Parent = header
	addHairline(closeBtn, C_RULE, 1)
	SoundManager.bindButton(closeBtn)
	closeBtn.Activated:Connect(function()
		HandbookController.close()
	end)

	local headerRule = Instance.new("Frame")
	headerRule.Position = UDim2.fromOffset(0, 68)
	headerRule.Size = UDim2.new(1, 0, 0, 1)
	headerRule.BackgroundColor3 = C_TEAL
	headerRule.BorderSizePixel = 0
	headerRule.Parent = group

	-- Tab bar (44px tall buttons, 0px corners, 1px hairline separation)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Position = UDim2.fromOffset(0, 69)
	tabBar.Size = UDim2.new(1, 0, 0, 44)
	tabBar.BackgroundColor3 = C_INK
	tabBar.BorderSizePixel = 0
	tabBar.Parent = group

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 0)
	tabLayout.Parent = tabBar

	for idx, key in ipairs(TAB_ORDER) do
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. key
		btn.LayoutOrder = idx
		btn.Size = UDim2.fromScale(1 / #TAB_ORDER, 1)
		btn.BackgroundColor3 = C_SURFACE
		btn.AutoButtonColor = false
		btn.BorderSizePixel = 0
		btn.Font = FONT_BOLD
		btn.TextSize = 12
		btn.TextColor3 = C_MUTED_TEXT
		btn.Text = TAB_LABELS[key]
		btn.Selectable = true
		btn.Parent = tabBar
		addHairline(btn, C_RULE, 1)
		SoundManager.bindButton(btn)

		if key == "ARCHIVE" then
			local dot = Instance.new("Frame")
			dot.Name = "UnreadDot"
			dot.AnchorPoint = Vector2.new(1, 0.5)
			dot.Position = UDim2.new(1, -12, 0.5, 0)
			dot.Size = UDim2.fromOffset(6, 6)
			dot.BackgroundColor3 = C_MINT
			dot.BorderSizePixel = 0
			dot.Visible = false
			dot.Parent = btn
			archiveUnreadDot = dot

			local badge = Instance.new("TextLabel")
			badge.Name = "UnreadBadge"
			badge.AnchorPoint = Vector2.new(1, 0.5)
			badge.Position = UDim2.new(1, -24, 0.5, 0)
			badge.Size = UDim2.fromOffset(38, 16)
			badge.BackgroundTransparency = 1
			badge.Font = FONT_MONO
			badge.TextSize = 10
			badge.TextXAlignment = Enum.TextXAlignment.Right
			badge.TextColor3 = C_MINT
			badge.Text = "NEW"
			badge.Visible = false
			badge.Parent = btn
			archiveUnreadBadge = badge
		end

		local tabKey: TabKey = key :: TabKey
		btn.Activated:Connect(function()
			switchTab(tabKey, false)
		end)
		tabButtons[key] = btn
	end

	-- Content area
	local contentHost = Instance.new("Frame")
	contentHost.Name = "ContentHost"
	contentHost.Position = UDim2.fromOffset(0, 114)
	contentHost.Size = UDim2.new(1, 0, 1, -146)
	contentHost.BackgroundColor3 = C_SURFACE
	contentHost.BorderSizePixel = 0
	contentHost.ClipsDescendants = true
	contentHost.Parent = group

	local tenetsPage = makeScrollPage(contentHost, "Page_TENETS")
	local directoryPage = makeScrollPage(contentHost, "Page_DIRECTORY")
	local archivePage = makeScrollPage(contentHost, "Page_ARCHIVE")

	tabPages.TENETS = tenetsPage
	tabPages.DIRECTORY = directoryPage
	tabPages.ARCHIVE = archivePage

	buildTenetsPage(tenetsPage)
	buildDirectoryPage(directoryPage)
	buildArchivePage(archivePage)

	-- Bottom Swiss footer bar
	local footerRule = Instance.new("Frame")
	footerRule.AnchorPoint = Vector2.new(0, 1)
	footerRule.Position = UDim2.new(0, 0, 1, -32)
	footerRule.Size = UDim2.new(1, 0, 0, 1)
	footerRule.BackgroundColor3 = C_RULE
	footerRule.BorderSizePixel = 0
	footerRule.Parent = group

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 31)
	footer.BackgroundColor3 = C_INK
	footer.BorderSizePixel = 0
	footer.Parent = group

	local footerLbl = Instance.new("TextLabel")
	footerLbl.Position = UDim2.fromOffset(16, 0)
	footerLbl.Size = UDim2.new(1, -32, 1, 0)
	footerLbl.BackgroundTransparency = 1
	footerLbl.Font = FONT_MONO
	footerLbl.TextSize = 11
	footerLbl.TextXAlignment = Enum.TextXAlignment.Left
	footerLbl.TextColor3 = C_MUTED_TEXT
	footerLbl.Text = "[H] TOGGLE   ·   [ESC / B] CLOSE   ·   [L1 / R1] SWITCH TAB   ·   PROPERTY OF MERIDIAN BIOTECH"
	footerLbl.Parent = footer

	-- Subtle top-right toast for newly logged archive entries
	local toast = Instance.new("TextButton")
	toast.Name = "ArchiveToast"
	toast.AnchorPoint = Vector2.new(1, 0)
	toast.Position = UDim2.new(1, -24, 0, 22)
	toast.Size = UDim2.fromOffset(310, 48)
	toast.BackgroundColor3 = C_INK
	toast.BackgroundTransparency = 0.04
	toast.AutoButtonColor = false
	toast.BorderSizePixel = 0
	toast.Text = ""
	toast.Visible = false
	toast.Selectable = false
	toast.Parent = gui
	addHairline(toast, C_MINT, 1)
	SoundManager.bindButton(toast)

	local toastAccent = Instance.new("Frame")
	toastAccent.Size = UDim2.new(0, 3, 1, 0)
	toastAccent.BackgroundColor3 = C_MINT
	toastAccent.BorderSizePixel = 0
	toastAccent.Parent = toast

	local tTitle = Instance.new("TextLabel")
	tTitle.Position = UDim2.fromOffset(14, 6)
	tTitle.Size = UDim2.new(1, -22, 0, 16)
	tTitle.BackgroundTransparency = 1
	tTitle.Font = FONT_MONO
	tTitle.TextSize = 11
	tTitle.TextXAlignment = Enum.TextXAlignment.Left
	tTitle.TextColor3 = C_MINT
	tTitle.Text = "NEW ARCHIVE ENTRY"
	tTitle.Parent = toast
	toastTitleLbl = tTitle

	local tSub = Instance.new("TextLabel")
	tSub.Position = UDim2.fromOffset(14, 23)
	tSub.Size = UDim2.new(1, -22, 0, 18)
	tSub.BackgroundTransparency = 1
	tSub.Font = FONT_MED
	tSub.TextSize = 12
	tSub.TextXAlignment = Enum.TextXAlignment.Left
	tSub.TextTruncate = Enum.TextTruncate.AtEnd
	tSub.TextColor3 = C_PAPER
	tSub.Text = "PRESS [H] TO INSPECT"
	tSub.Parent = toast
	toastSubLbl = tSub

	toast.Activated:Connect(function()
		HandbookController.open("ARCHIVE")
	end)
	toastBtn = toast

	switchTab("TENETS", true)
	updateHeaderMeta()
	updateUnreadIndicator()
end

local function applySyncPayload(rawPayload: any)
	if type(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: HandbookSyncPayload
	local prevLatest = syncState.latestEntryId

	syncState = {
		unlockedEvidenceIds = if type(payload.unlockedEvidenceIds) == "table" then payload.unlockedEvidenceIds else {},
		unlockedRecallIds = if type(payload.unlockedRecallIds) == "table" then payload.unlockedRecallIds else {},
		recallCount = if type(payload.recallCount) == "number" then payload.recallCount else 0,
		recallTotal = if type(payload.recallTotal) == "number" then payload.recallTotal else 4,
		phase = if type(payload.phase) == "string" then payload.phase else syncState.phase,
		latestEntryId = if type(payload.latestEntryId) == "string" then payload.latestEntryId else nil,
	}

	updateHeaderMeta()

	if syncState.latestEntryId and syncState.latestEntryId ~= prevLatest then
		selectedArchiveId = syncState.latestEntryId
		if not (openState and activeTab == "ARCHIVE") then
			hasUnreadArchive = true
			updateUnreadIndicator()
			showArchiveToast(syncState.latestEntryId)
		end
	end

	rebuildArchiveList()
end

function HandbookController.isOpen(): boolean
	return openState
end

function HandbookController.open(tab: string?)
	buildGui()
	local targetTab: TabKey = (normalizeTab(tab) or activeTab) :: TabKey
	openState = true
	switchTab(targetTab, true)
	playPageSound()

	if toastBtn then
		toastBtn.Visible = false
	end
	if rootShade then
		rootShade.Visible = true
	end
	if binderGroup then
		binderGroup.Visible = true
		if GuiService.ReducedMotionEnabled then
			binderGroup.GroupTransparency = 0
			binderGroup.Position = UDim2.fromScale(0.5, 0.5)
		else
			binderGroup.GroupTransparency = 1
			binderGroup.Position = UDim2.new(0.5, 0, 0.5, 10)
			TweenService:Create(
				binderGroup,
				TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) }
			):Play()
		end
	end

	if UserInputService.GamepadEnabled and UserInputService:GetLastInputType() == Enum.UserInputType.Gamepad1 then
		local focusBtn = tabButtons[activeTab]
		if focusBtn then
			GuiService.SelectedObject = focusBtn
		end
	end
end

function HandbookController.close()
	if not openState then
		return
	end
	openState = false
	if GuiService.SelectedObject and screenGui and GuiService.SelectedObject:IsDescendantOf(screenGui) then
		GuiService.SelectedObject = nil
	end
	if rootShade then
		rootShade.Visible = false
	end
	if binderGroup then
		if GuiService.ReducedMotionEnabled then
			binderGroup.Visible = false
		else
			local tw = TweenService:Create(
				binderGroup,
				TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, 8) }
			)
			tw.Completed:Connect(function()
				if not openState and binderGroup then
					binderGroup.Visible = false
				end
			end)
			tw:Play()
		end
	end
end

function HandbookController.toggle()
	if openState then
		HandbookController.close()
	else
		HandbookController.open()
	end
end

local function bindHandbookSync(remoteMap: Remotes.RemoteMap)
	local dynamicMap: any = remoteMap
	local syncEvent = dynamicMap and dynamicMap.HandbookSync
	if typeof(syncEvent) == "Instance" and syncEvent:IsA("RemoteEvent") then
		syncEvent.OnClientEvent:Connect(applySyncPayload)
		return
	end

	-- Wave 2 readiness: if HandbookSync is created in AftershiftRemotes asynchronously, attach cleanly
	local folder = ReplicatedStorage:FindFirstChild(Constants.REMOTES.FolderName)
	if folder then
		local existing = folder:FindFirstChild("HandbookSync")
		if existing and existing:IsA("RemoteEvent") then
			existing.OnClientEvent:Connect(applySyncPayload)
		else
			folder.ChildAdded:Connect(function(child: Instance)
				if child.Name == "HandbookSync" and child:IsA("RemoteEvent") then
					child.OnClientEvent:Connect(applySyncPayload)
				end
			end)
		end
	end
end

function HandbookController.start(remoteMap: Remotes.RemoteMap)
	if started then
		return
	end
	started = true
	buildGui()
	bindHandbookSync(remoteMap)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if UserInputService:GetFocusedTextBox() ~= nil then
			return
		end

		if input.KeyCode == Enum.KeyCode.H and not gameProcessed then
			HandbookController.toggle()
			return
		end

		if not openState then
			return
		end

		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
			HandbookController.close()
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			local idx = table.find(TAB_ORDER, activeTab) or 1
			local prevIdx = ((idx - 2) % #TAB_ORDER) + 1
			switchTab(TAB_ORDER[prevIdx], false)
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
			local idx = table.find(TAB_ORDER, activeTab) or 1
			local nextIdx = (idx % #TAB_ORDER) + 1
			switchTab(TAB_ORDER[nextIdx], false)
		end
	end)
end

return HandbookController
