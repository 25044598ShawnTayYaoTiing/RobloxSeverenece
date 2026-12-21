--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))

local SoundManager = require("./SoundManager")

export type MonetizationSnapshot = {
	scrip: number,
	ownedIds: { [string]: boolean },
	equippedTorch: string,
	equippedLanyard: string,
	equippedSuit: string,
	hasOversightPass: boolean,
	reinstatementsUsed: number,
	maxReinstatements: number,
	reinstatementVouchers: number,
	activeModifiers: { string },
	modifierBonus: number,
	studioMockEnabled: boolean,
	lastNotice: string?,
}

type CosmeticsRemotes = {
	MonetizationAction: RemoteEvent?,
	MonetizationSnapshot: RemoteEvent?,
	ModeChanged: RemoteEvent?,
}

local CosmeticsController = {}

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local COLOR_INK = rgb(Constants.PALETTE.Ink) -- #182831
local COLOR_SCREEN = rgb(Constants.PALETTE.Screen) -- #103A39
local COLOR_PAPER = rgb(Constants.PALETTE.Paper) -- #E6E1CE
local COLOR_TEAL = rgb(Constants.PALETTE.Teal) -- #236168
local COLOR_MINT = rgb(Constants.PALETTE.Mint) -- #87FFE3
local COLOR_AMBER = rgb(Constants.PALETTE.Amber) -- #F3A331
local COLOR_ALERT = rgb(Constants.PALETTE.Alert) -- #D64933
local COLOR_METAL = rgb(Constants.PALETTE.Metal)
local COLOR_SURFACE = Color3.fromRGB(18, 31, 38)
local COLOR_CARD = Color3.fromRGB(22, 37, 45)
local COLOR_CARD_ACTIVE = Color3.fromRGB(20, 50, 50)

local FONT_BOLD = Enum.Font.GothamBold
local FONT_REG = Enum.Font.Gotham
local FONT_MONO = Enum.Font.Code

local TABS = {
	"TORCHES",
	"ATTIRE",
	"PASSES & GIFTS",
	"PROTOCOL VARIANTS",
}

local remotes: CosmeticsRemotes? = nil
local started = false
local inLobby = true
local panelOpen = false
local activeTab = "TORCHES"
local selectedGiftUserId: number? = nil

local latestSnapshot: MonetizationSnapshot = {
	scrip = 0,
	ownedIds = {
		[MonetizationConfig.DEFAULT_TORCH_SKIN] = true,
		[MonetizationConfig.DEFAULT_LANYARD_SKIN] = true,
	},
	equippedTorch = MonetizationConfig.DEFAULT_TORCH_SKIN,
	equippedLanyard = MonetizationConfig.DEFAULT_LANYARD_SKIN,
	equippedSuit = MonetizationConfig.DEFAULT_SUIT_SKIN,
	hasOversightPass = false,
	reinstatementsUsed = 0,
	maxReinstatements = MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT,
	reinstatementVouchers = 0,
	activeModifiers = {},
	modifierBonus = 0,
	studioMockEnabled = RunService:IsStudio(),
	lastNotice = nil,
}

local screenGui: ScreenGui? = nil
local backdrop: Frame? = nil
local scripLabel: TextLabel? = nil
local mockBadge: TextLabel? = nil
local footerLabel: TextLabel? = nil
local contentScroll: ScrollingFrame? = nil
local tabButtons: { [string]: { button: TextButton, bar: Frame } } = {}

local function fireAction(payload: {
	action: string,
	itemId: string?,
	targetUserId: number?,
	modifierId: string?,
})
	if remotes and remotes.MonetizationAction then
		remotes.MonetizationAction:FireServer(payload)
	end
end

local function addHairline(parent: Instance, color: Color3, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Color = color
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Parent = parent
	return stroke
end

local function addPadding(parent: Instance, px: number, py: number?): UIPadding
	local pad = Instance.new("UIPadding")
	local y = py or px
	pad.PaddingLeft = UDim.new(0, px)
	pad.PaddingRight = UDim.new(0, px)
	pad.PaddingTop = UDim.new(0, y)
	pad.PaddingBottom = UDim.new(0, y)
	pad.Parent = parent
	return pad
end

local function makeActionButton(
	parent: Instance,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	strokeColor: Color3,
	widthPx: number,
	onClick: (() -> ())?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(widthPx, 40)
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = onClick ~= nil
	btn.Selectable = onClick ~= nil
	btn.Active = onClick ~= nil
	btn.Font = FONT_MONO
	btn.TextSize = 12
	btn.TextColor3 = textColor
	btn.Text = text
	btn.Parent = parent
	addHairline(btn, strokeColor, 0.15)

	if onClick then
		btn.MouseEnter:Connect(function()
			SoundManager.playUI("ButtonHover")
		end)
		btn.Activated:Connect(function()
			SoundManager.playUI("ButtonClick")
			onClick()
		end)
	end
	return btn
end

local function isItemOwned(item: MonetizationConfig.CatalogItem): boolean
	if item.isDefault then
		return true
	end
	if latestSnapshot.ownedIds[item.id] == true then
		return true
	end
	return MonetizationConfig.isSkinUnlockedByPass(item.id, latestSnapshot.ownedIds)
end

local function isItemEquipped(item: MonetizationConfig.CatalogItem): boolean
	if item.cosmeticGroup == "Flashlight" then
		return latestSnapshot.equippedTorch == item.id
	elseif item.cosmeticGroup == "Lanyard" then
		return latestSnapshot.equippedLanyard == item.id
	elseif item.cosmeticGroup == "Suit" then
		return latestSnapshot.equippedSuit == item.id
	end
	return false
end

local function isModifierActive(modId: string): boolean
	for _, id in ipairs(latestSnapshot.activeModifiers) do
		if id == modId then
			return true
		end
	end
	return false
end

local function getOtherPlayers(): { Player }
	local localPlayer = Players.LocalPlayer
	local others: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= localPlayer then
			table.insert(others, plr)
		end
	end
	table.sort(others, function(a, b)
		return a.DisplayName < b.DisplayName
	end)
	return others
end

local function clearContent()
	local scroll = contentScroll
	if not scroll then
		return
	end
	for _, child in ipairs(scroll:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function addSectionHeader(scroll: ScrollingFrame, title: string, rightText: string?, order: number)
	local header = Instance.new("Frame")
	header.Name = "Section_" .. tostring(order)
	header.LayoutOrder = order
	header.Size = UDim2.new(1, 0, 0, 28)
	header.BackgroundColor3 = COLOR_SCREEN
	header.BorderSizePixel = 0
	header.Parent = scroll
	addHairline(header, COLOR_TEAL, 0.2)
	addPadding(header, 10, 0)

	local left = Instance.new("TextLabel")
	left.Size = UDim2.fromScale(0.65, 1)
	left.BackgroundTransparency = 1
	left.Font = FONT_MONO
	left.TextSize = 12
	left.TextColor3 = COLOR_MINT
	left.TextXAlignment = Enum.TextXAlignment.Left
	left.Text = title
	left.Parent = header

	if rightText then
		local right = Instance.new("TextLabel")
		right.Size = UDim2.fromScale(0.35, 1)
		right.Position = UDim2.fromScale(0.65, 0)
		right.BackgroundTransparency = 1
		right.Font = FONT_MONO
		right.TextSize = 12
		right.TextColor3 = COLOR_AMBER
		right.TextXAlignment = Enum.TextXAlignment.Right
		right.Text = rightText
		right.Parent = header
	end
end

local function renderCosmeticCard(scroll: ScrollingFrame, item: MonetizationConfig.CatalogItem, order: number)
	local owned = isItemOwned(item)
	local equipped = isItemEquipped(item)

	local card = Instance.new("Frame")
	card.Name = "Item_" .. item.id
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = if equipped then COLOR_CARD_ACTIVE else COLOR_CARD
	card.BorderSizePixel = 0
	card.Parent = scroll
	addHairline(card, if equipped then COLOR_MINT else COLOR_TEAL, if equipped then 0.1 else 0.4)
	addPadding(card, 12, 10)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.FillDirection = Enum.FillDirection.Vertical
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Padding = UDim.new(0, 8)
	cardLayout.Parent = card

	-- Top row: swatch + title + group tag
	local topRow = Instance.new("Frame")
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, 22)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local swatch = Instance.new("Frame")
	swatch.Size = UDim2.fromOffset(14, 14)
	swatch.Position = UDim2.new(0, 0, 0.5, -7)
	swatch.BackgroundColor3 = if item.paletteRgb then rgb(item.paletteRgb) else COLOR_TEAL
	swatch.BorderSizePixel = 0
	swatch.Parent = topRow
	addHairline(swatch, COLOR_PAPER, 0.45)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -120, 1, 0)
	title.Position = UDim2.fromOffset(22, 0)
	title.BackgroundTransparency = 1
	title.Font = FONT_BOLD
	title.TextSize = 14
	title.TextColor3 = COLOR_PAPER
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = item.name
	title.Parent = topRow

	local tag = Instance.new("TextLabel")
	tag.Size = UDim2.new(0, 96, 1, 0)
	tag.Position = UDim2.new(1, -96, 0, 0)
	tag.BackgroundTransparency = 1
	tag.Font = FONT_MONO
	tag.TextSize = 11
	tag.TextColor3 = if equipped then COLOR_MINT else COLOR_METAL
	tag.TextXAlignment = Enum.TextXAlignment.Right
	tag.Text = if equipped then "EQUIPPED" else string.upper(item.cosmeticGroup or "COSMETIC")
	tag.Parent = topRow

	-- Description
	local desc = Instance.new("TextLabel")
	desc.LayoutOrder = 2
	desc.Size = UDim2.fromScale(1, 0)
	desc.AutomaticSize = Enum.AutomaticSize.Y
	desc.BackgroundTransparency = 1
	desc.Font = FONT_REG
	desc.TextSize = 12
	desc.TextColor3 = COLOR_METAL
	desc.TextWrapped = true
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.Text = item.description
	desc.Parent = card

	-- Actions row
	local actions = Instance.new("Frame")
	actions.LayoutOrder = 3
	actions.Size = UDim2.new(1, 0, 0, 40)
	actions.BackgroundTransparency = 1
	actions.Parent = card

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	actLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actLayout.Padding = UDim.new(0, 8)
	actLayout.Parent = actions

	if owned then
		if equipped then
			makeActionButton(actions, "EQUIPPED", COLOR_SCREEN, COLOR_MINT, COLOR_MINT, 120, nil)
		else
			makeActionButton(actions, "EQUIP", COLOR_TEAL, COLOR_PAPER, COLOR_MINT, 120, function()
				fireAction({ action = "Equip", itemId = item.id })
			end)
		end
	else
		local scripPrice = item.scripPrice
		if typeof(scripPrice) == "number" and scripPrice > 0 then
			local canAfford = latestSnapshot.scrip >= scripPrice
			makeActionButton(
				actions,
				string.format("BUY %d SCR", scripPrice),
				if canAfford then COLOR_SCREEN else COLOR_SURFACE,
				if canAfford then COLOR_AMBER else COLOR_METAL,
				if canAfford then COLOR_AMBER else COLOR_TEAL,
				126,
				function()
					fireAction({ action = "BuyScrip", itemId = item.id })
				end
			)
		end

		if item.robuxPrice > 0 and item.productId > 0 then
			makeActionButton(
				actions,
				string.format("R$ %d", item.robuxPrice),
				COLOR_TEAL,
				COLOR_PAPER,
				COLOR_PAPER,
				96,
				function()
					fireAction({ action = "PromptPurchase", itemId = item.id })
				end
			)
		end

		if latestSnapshot.studioMockEnabled then
			makeActionButton(actions, "MOCK ACQUIRE", COLOR_INK, COLOR_MINT, COLOR_MINT, 126, function()
				fireAction({ action = "MockPurchase", itemId = item.id })
			end)
		end
	end
end

local function renderCatalogCard(
	scroll: ScrollingFrame,
	item: MonetizationConfig.CatalogItem,
	order: number,
	extraStatus: string?,
	isGift: boolean?
)
	local owned = not item.isGiftProduct and item.category == "GamePass" and (latestSnapshot.ownedIds[item.id] == true)

	local card = Instance.new("Frame")
	card.Name = "Item_" .. item.id
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = if owned then COLOR_CARD_ACTIVE else COLOR_CARD
	card.BorderSizePixel = 0
	card.Parent = scroll
	addHairline(card, if owned then COLOR_MINT else COLOR_TEAL, 0.3)
	addPadding(card, 12, 10)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.FillDirection = Enum.FillDirection.Vertical
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Padding = UDim.new(0, 8)
	cardLayout.Parent = card

	local topRow = Instance.new("Frame")
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, 22)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -130, 1, 0)
	title.BackgroundTransparency = 1
	title.Font = FONT_BOLD
	title.TextSize = 14
	title.TextColor3 = COLOR_PAPER
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = item.name
	title.Parent = topRow

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(0, 126, 1, 0)
	status.Position = UDim2.new(1, -126, 0, 0)
	status.BackgroundTransparency = 1
	status.Font = FONT_MONO
	status.TextSize = 11
	status.TextColor3 = if owned then COLOR_MINT else COLOR_AMBER
	status.TextXAlignment = Enum.TextXAlignment.Right
	status.Text = extraStatus or (if owned then "OWNED" else string.format("R$ %d", item.robuxPrice))
	status.Parent = topRow

	local desc = Instance.new("TextLabel")
	desc.LayoutOrder = 2
	desc.Size = UDim2.fromScale(1, 0)
	desc.AutomaticSize = Enum.AutomaticSize.Y
	desc.BackgroundTransparency = 1
	desc.Font = FONT_REG
	desc.TextSize = 12
	desc.TextColor3 = COLOR_METAL
	desc.TextWrapped = true
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.Text = item.description
	desc.Parent = card

	local actions = Instance.new("Frame")
	actions.LayoutOrder = 3
	actions.Size = UDim2.new(1, 0, 0, 40)
	actions.BackgroundTransparency = 1
	actions.Parent = card

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	actLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actLayout.Padding = UDim.new(0, 8)
	actLayout.Parent = actions

	if isGift then
		local canSend = selectedGiftUserId ~= nil
		makeActionButton(
			actions,
			if latestSnapshot.studioMockEnabled
				then "SEND GIFT (MOCK)"
				else string.format("GIFT R$ %d", item.robuxPrice),
			if canSend then COLOR_TEAL else COLOR_SURFACE,
			if canSend then COLOR_PAPER else COLOR_METAL,
			if canSend then COLOR_MINT else COLOR_TEAL,
			164,
			if canSend
				then function()
					fireAction({
						action = "SendGift",
						itemId = item.id,
						targetUserId = selectedGiftUserId,
					})
				end
				else nil
		)
	elseif owned then
		makeActionButton(actions, "ENTITLEMENT ACTIVE", COLOR_SCREEN, COLOR_MINT, COLOR_MINT, 164, nil)
	else
		makeActionButton(
			actions,
			string.format("REQUISITION R$ %d", item.robuxPrice),
			COLOR_TEAL,
			COLOR_PAPER,
			COLOR_PAPER,
			156,
			function()
				fireAction({ action = "PromptPurchase", itemId = item.id })
			end
		)
		if latestSnapshot.studioMockEnabled then
			makeActionButton(actions, "MOCK ACQUIRE", COLOR_INK, COLOR_MINT, COLOR_MINT, 126, function()
				fireAction({ action = "MockPurchase", itemId = item.id })
			end)
		end
	end
end

local function renderModifierCard(scroll: ScrollingFrame, spec: MonetizationConfig.ModifierSpec, order: number)
	local active = isModifierActive(spec.id)

	local card = Instance.new("Frame")
	card.Name = "Mod_" .. spec.id
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = if active then COLOR_CARD_ACTIVE else COLOR_CARD
	card.BorderSizePixel = 0
	card.Parent = scroll
	addHairline(card, if active then COLOR_AMBER else COLOR_TEAL, if active then 0.05 else 0.4)
	addPadding(card, 12, 10)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.FillDirection = Enum.FillDirection.Vertical
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Padding = UDim.new(0, 8)
	cardLayout.Parent = card

	local topRow = Instance.new("Frame")
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, 22)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -130, 1, 0)
	title.BackgroundTransparency = 1
	title.Font = FONT_BOLD
	title.TextSize = 14
	title.TextColor3 = COLOR_PAPER
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = string.format("%s · %s", spec.code, spec.name)
	title.Parent = topRow

	local bonus = Instance.new("TextLabel")
	bonus.Size = UDim2.new(0, 126, 1, 0)
	bonus.Position = UDim2.new(1, -126, 0, 0)
	bonus.BackgroundTransparency = 1
	bonus.Font = FONT_MONO
	bonus.TextSize = 12
	bonus.TextColor3 = COLOR_AMBER
	bonus.TextXAlignment = Enum.TextXAlignment.Right
	bonus.Text = string.format("+%d%% SCR · %s", math.floor(spec.scripBonus * 100 + 0.5), string.upper(spec.category))
	bonus.Parent = topRow

	local desc = Instance.new("TextLabel")
	desc.LayoutOrder = 2
	desc.Size = UDim2.fromScale(1, 0)
	desc.AutomaticSize = Enum.AutomaticSize.Y
	desc.BackgroundTransparency = 1
	desc.Font = FONT_REG
	desc.TextSize = 12
	desc.TextColor3 = COLOR_METAL
	desc.TextWrapped = true
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.Text = spec.description
	desc.Parent = card

	local actions = Instance.new("Frame")
	actions.LayoutOrder = 3
	actions.Size = UDim2.new(1, 0, 0, 40)
	actions.BackgroundTransparency = 1
	actions.Parent = card

	makeActionButton(
		actions,
		if active then "ACTIVE — DISABLE" else "ENABLE VARIANT",
		if active then COLOR_AMBER else COLOR_TEAL,
		if active then COLOR_INK else COLOR_PAPER,
		if active then COLOR_AMBER else COLOR_MINT,
		168,
		function()
			fireAction({ action = "ToggleModifier", modifierId = spec.id })
		end
	)
end

local function refreshTabStyles()
	for _, tabName in ipairs(TABS) do
		local entry = tabButtons[tabName]
		if entry then
			local isSelected = tabName == activeTab
			entry.button.BackgroundColor3 = if isSelected then COLOR_SCREEN else COLOR_SURFACE
			entry.button.TextColor3 = if isSelected then COLOR_MINT else COLOR_PAPER
			entry.bar.Visible = isSelected
		end
	end
end

local function renderContent()
	local scroll = contentScroll
	if not scroll then
		return
	end

	if scripLabel then
		scripLabel.Text = string.format("%d %s", latestSnapshot.scrip, MonetizationConfig.SOFT_CURRENCY_SHORT)
	end
	if mockBadge then
		mockBadge.Visible = latestSnapshot.studioMockEnabled
	end
	if footerLabel then
		footerLabel.Text = latestSnapshot.lastNotice
			or "PRESS [B] IN ATRIUM TO TOGGLE  ·  [ESC] / [B] TO CLOSE  ·  COSMETICS & VARIANTS ONLY"
	end

	refreshTabStyles()
	clearContent()

	local order = 1
	if activeTab == "TORCHES" then
		addSectionHeader(scroll, "INSPECTION TORCH HOUSINGS", "VISUAL COSMETICS ONLY", order)
		order += 1
		for _, item in ipairs(MonetizationConfig.FLASHLIGHT_SKINS) do
			renderCosmeticCard(scroll, item, order)
			order += 1
		end
	elseif activeTab == "ATTIRE" then
		addSectionHeader(scroll, "MERIDIAN LANYARDS & CLASSIC R6 SUIT TRIMS", "PRESERVES YOUR AVATAR", order)
		order += 1

		if latestSnapshot.equippedSuit ~= "" then
			local clearBar = Instance.new("Frame")
			clearBar.LayoutOrder = order
			clearBar.Size = UDim2.new(1, 0, 0, 48)
			clearBar.BackgroundColor3 = COLOR_SURFACE
			clearBar.BorderSizePixel = 0
			clearBar.Parent = scroll
			addHairline(clearBar, COLOR_TEAL, 0.35)
			addPadding(clearBar, 10, 4)

			makeActionButton(clearBar, "CLEAR SUIT TRIM", COLOR_INK, COLOR_PAPER, COLOR_ALERT, 160, function()
				fireAction({ action = "Equip", itemId = "" })
			end)
			order += 1
		end

		for _, item in ipairs(MonetizationConfig.SUIT_AND_LANYARD_SKINS) do
			renderCosmeticCard(scroll, item, order)
			order += 1
		end
	elseif activeTab == "PASSES & GIFTS" then
		addSectionHeader(scroll, "PERMANENT ENTITLEMENTS", "ZERO PAY-TO-WIN", order)
		order += 1
		for _, passItem in ipairs(MonetizationConfig.GAME_PASSES) do
			renderCatalogCard(scroll, passItem, order, nil, false)
			order += 1
		end

		addSectionHeader(
			scroll,
			"SCRIP STIPENDS & REINSTATEMENT VOUCHERS",
			string.format("VOUCHERS: %d", latestSnapshot.reinstatementVouchers),
			order
		)
		order += 1
		for _, prod in ipairs(MonetizationConfig.DEVELOPER_PRODUCTS) do
			if not prod.isGiftProduct then
				local extra = if prod.id == "continuity_reinstatement"
					then string.format("VOUCHERS: %d · R$ %d", latestSnapshot.reinstatementVouchers, prod.robuxPrice)
					else nil
				renderCatalogCard(scroll, prod, order, extra, false)
				order += 1
			end
		end

		addSectionHeader(scroll, "HR GIFT SLIPS — SELECT RECIPIENT", "IN-SERVER ASSOCIATES", order)
		order += 1

		local others = getOtherPlayers()
		local stillPresent = false
		for _, plr in ipairs(others) do
			if plr.UserId == selectedGiftUserId then
				stillPresent = true
				break
			end
		end
		if not stillPresent then
			selectedGiftUserId = if #others > 0 then others[1].UserId else nil
		end

		local pickerFrame = Instance.new("Frame")
		pickerFrame.LayoutOrder = order
		pickerFrame.Size = UDim2.fromScale(1, 0)
		pickerFrame.AutomaticSize = Enum.AutomaticSize.Y
		pickerFrame.BackgroundColor3 = COLOR_SURFACE
		pickerFrame.BorderSizePixel = 0
		pickerFrame.Parent = scroll
		addHairline(pickerFrame, COLOR_TEAL, 0.35)
		addPadding(pickerFrame, 10, 8)

		local pickerLayout = Instance.new("UIListLayout")
		pickerLayout.FillDirection = Enum.FillDirection.Horizontal
		pickerLayout.Wraps = true
		pickerLayout.Padding = UDim.new(0, 8)
		pickerLayout.Parent = pickerFrame

		if #others == 0 then
			local emptyLbl = Instance.new("TextLabel")
			emptyLbl.Size = UDim2.new(1, 0, 0, 32)
			emptyLbl.BackgroundTransparency = 1
			emptyLbl.Font = FONT_MONO
			emptyLbl.TextSize = 12
			emptyLbl.TextColor3 = COLOR_METAL
			emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
			emptyLbl.Text = "NO OTHER ASSOCIATES IN THIS ATRIUM — INVITE A FRIEND TO SEND HR GIFT SLIPS."
			emptyLbl.Parent = pickerFrame
		else
			for _, plr in ipairs(others) do
				local isPicked = plr.UserId == selectedGiftUserId
				makeActionButton(
					pickerFrame,
					string.upper(plr.DisplayName),
					if isPicked then COLOR_SCREEN else COLOR_CARD,
					if isPicked then COLOR_MINT else COLOR_PAPER,
					if isPicked then COLOR_MINT else COLOR_TEAL,
					156,
					function()
						selectedGiftUserId = plr.UserId
						renderContent()
					end
				)
			end
		end
		order += 1

		for _, prod in ipairs(MonetizationConfig.DEVELOPER_PRODUCTS) do
			if prod.isGiftProduct then
				renderCatalogCard(scroll, prod, order, string.format("GIFT · R$ %d", prod.robuxPrice), true)
				order += 1
			end
		end
	elseif activeTab == "PROTOCOL VARIANTS" then
		local bonusPct = math.floor(latestSnapshot.modifierBonus * 100 + 0.5)
		local bonusText = if bonusPct > 0
			then string.format("+%d%% SCR PAYOUT BONUS", bonusPct)
			else "BASE 1.00x PAYOUT"
		addSectionHeader(scroll, "SHIFT PROTOCOL VARIANTS — FREE FOR ALL TEAMMATES", bonusText, order)
		order += 1

		for _, modSpec in ipairs(MonetizationConfig.SHIFT_MODIFIERS) do
			renderModifierCard(scroll, modSpec, order)
			order += 1
		end
	end
end

local function buildUi()
	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("AftershiftRequisitionGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AftershiftRequisitionGui"
	gui.DisplayOrder = 30
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Enabled = false
	gui.Parent = playerGui
	screenGui = gui

	local overlay = Instance.new("Frame")
	overlay.Name = "Backdrop"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = COLOR_INK
	overlay.BackgroundTransparency = 0.35
	overlay.BorderSizePixel = 0
	overlay.Active = true
	overlay.Parent = gui
	backdrop = overlay

	local modal = Instance.new("Frame")
	modal.Name = "RequisitionPanel"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromScale(0.92, 0.88)
	modal.BackgroundColor3 = COLOR_INK
	modal.BorderSizePixel = 0
	modal.Parent = overlay
	addHairline(modal, COLOR_TEAL, 0)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(310, 360)
	sizeConstraint.MaxSize = Vector2.new(920, 640)
	sizeConstraint.Parent = modal

	-- Top accent bar (2px Mint hairline)
	local topRule = Instance.new("Frame")
	topRule.Size = UDim2.new(1, 0, 0, 2)
	topRule.BackgroundColor3 = COLOR_MINT
	topRule.BorderSizePixel = 0
	topRule.Parent = modal

	-- Header bar (64px)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Position = UDim2.fromOffset(0, 2)
	header.Size = UDim2.new(1, 0, 0, 62)
	header.BackgroundColor3 = COLOR_SURFACE
	header.BorderSizePixel = 0
	header.Parent = modal
	addPadding(header, 14, 8)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(0.6, 0, 0, 24)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = FONT_BOLD
	titleLbl.TextSize = 18
	titleLbl.TextColor3 = COLOR_PAPER
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Text = "HR REQUISITION"
	titleLbl.Parent = header

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(0, 25)
	subLbl.Size = UDim2.new(0.62, 0, 0, 18)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = FONT_MONO
	subLbl.TextSize = 11
	subLbl.TextColor3 = COLOR_MINT
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd
	subLbl.Text = "ZERO PAY-TO-WIN — COSMETICS & VARIANTS ONLY"
	subLbl.Parent = header

	local rightGroup = Instance.new("Frame")
	rightGroup.AnchorPoint = Vector2.new(1, 0.5)
	rightGroup.Position = UDim2.fromScale(1, 0.5)
	rightGroup.Size = UDim2.new(0.45, 0, 0, 42)
	rightGroup.BackgroundTransparency = 1
	rightGroup.Parent = header

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.Padding = UDim.new(0, 8)
	rightLayout.Parent = rightGroup

	local mockLbl = Instance.new("TextLabel")
	mockLbl.Size = UDim2.fromOffset(92, 32)
	mockLbl.BackgroundColor3 = COLOR_SCREEN
	mockLbl.BorderSizePixel = 0
	mockLbl.Font = FONT_MONO
	mockLbl.TextSize = 11
	mockLbl.TextColor3 = COLOR_MINT
	mockLbl.Text = "STUDIO MOCK"
	mockLbl.Visible = latestSnapshot.studioMockEnabled
	mockLbl.Parent = rightGroup
	addHairline(mockLbl, COLOR_MINT, 0.3)
	mockBadge = mockLbl

	local balBox = Instance.new("Frame")
	balBox.Size = UDim2.fromOffset(108, 40)
	balBox.BackgroundColor3 = COLOR_INK
	balBox.BorderSizePixel = 0
	balBox.Parent = rightGroup
	addHairline(balBox, COLOR_AMBER, 0.25)

	local balLbl = Instance.new("TextLabel")
	balLbl.Size = UDim2.fromScale(1, 1)
	balLbl.BackgroundTransparency = 1
	balLbl.Font = FONT_MONO
	balLbl.TextSize = 14
	balLbl.TextColor3 = COLOR_AMBER
	balLbl.Text = "0 SCR"
	balLbl.Parent = balBox
	scripLabel = balLbl

	makeActionButton(rightGroup, "CLOSE", COLOR_INK, COLOR_PAPER, COLOR_ALERT, 76, function()
		CosmeticsController.close()
	end)

	-- Tab bar (44px)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Position = UDim2.fromOffset(0, 64)
	tabBar.Size = UDim2.new(1, 0, 0, 44)
	tabBar.BackgroundColor3 = COLOR_SURFACE
	tabBar.BorderSizePixel = 0
	tabBar.Parent = modal
	addHairline(tabBar, COLOR_TEAL, 0.35)

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	table.clear(tabButtons)
	for i, tabName in ipairs(TABS) do
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. tabName
		btn.LayoutOrder = i
		btn.Size = UDim2.fromScale(1 / #TABS, 1)
		btn.BackgroundColor3 = COLOR_SURFACE
		btn.BorderSizePixel = 0
		btn.Font = FONT_MONO
		btn.TextSize = 12
		btn.TextColor3 = COLOR_PAPER
		btn.TextWrapped = true
		btn.Text = tabName
		btn.Selectable = true
		btn.Parent = tabBar
		addHairline(btn, COLOR_TEAL, 0.5)

		local activeBar = Instance.new("Frame")
		activeBar.AnchorPoint = Vector2.new(0, 1)
		activeBar.Position = UDim2.fromScale(0, 1)
		activeBar.Size = UDim2.new(1, 0, 0, 3)
		activeBar.BackgroundColor3 = COLOR_MINT
		activeBar.BorderSizePixel = 0
		activeBar.Visible = tabName == activeTab
		activeBar.Parent = btn

		btn.MouseEnter:Connect(function()
			SoundManager.playUI("ButtonHover")
		end)
		btn.Activated:Connect(function()
			if activeTab ~= tabName then
				activeTab = tabName
				SoundManager.playUI("HandbookPage")
				renderContent()
			else
				SoundManager.playUI("ButtonClick")
			end
		end)

		tabButtons[tabName] = { button = btn, bar = activeBar }
	end

	-- Scrollable content body
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.Position = UDim2.fromOffset(0, 108)
	scroll.Size = UDim2.new(1, 0, 1, -140)
	scroll.BackgroundColor3 = COLOR_INK
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = COLOR_TEAL
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = modal
	addPadding(scroll, 14, 12)

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = scroll
	contentScroll = scroll

	-- Footer status bar (32px)
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 32)
	footer.BackgroundColor3 = COLOR_SURFACE
	footer.BorderSizePixel = 0
	footer.Parent = modal
	addHairline(footer, COLOR_TEAL, 0.35)
	addPadding(footer, 14, 0)

	local footLbl = Instance.new("TextLabel")
	footLbl.Size = UDim2.fromScale(1, 1)
	footLbl.BackgroundTransparency = 1
	footLbl.Font = FONT_MONO
	footLbl.TextSize = 11
	footLbl.TextColor3 = COLOR_PAPER
	footLbl.TextXAlignment = Enum.TextXAlignment.Left
	footLbl.TextTruncate = Enum.TextTruncate.AtEnd
	footLbl.Text = "PRESS [B] IN ATRIUM TO TOGGLE  ·  [ESC] TO CLOSE"
	footLbl.Parent = footer
	footerLabel = footLbl
end

function CosmeticsController.open(tab: string?)
	if not inLobby then
		return
	end
	if tab then
		for _, t in ipairs(TABS) do
			if t == tab then
				activeTab = tab
				break
			end
		end
	end
	if not screenGui then
		buildUi()
	end
	panelOpen = true
	if screenGui then
		screenGui.Enabled = true
	end
	if backdrop then
		backdrop.Visible = true
	end
	SoundManager.playUI("HandbookPage")
	fireAction({ action = "RequestSnapshot" })
	renderContent()

	if UserInputService.GamepadEnabled then
		local entry = tabButtons[activeTab]
		if entry then
			GuiService.SelectedObject = entry.button
		end
	end
end

function CosmeticsController.close()
	if not panelOpen then
		return
	end
	panelOpen = false
	if screenGui then
		screenGui.Enabled = false
	end
	if GuiService.SelectedObject and screenGui and GuiService.SelectedObject:IsDescendantOf(screenGui) then
		GuiService.SelectedObject = nil
	end
	SoundManager.playUI("ButtonClick")
end

function CosmeticsController.toggle()
	if panelOpen then
		CosmeticsController.close()
	else
		CosmeticsController.open()
	end
end

function CosmeticsController.isOpen(): boolean
	return panelOpen
end

function CosmeticsController.requestReinstatement()
	SoundManager.playUI("ReinstatementChime")
	fireAction({ action = "RequestReinstatement" })
end

function CosmeticsController.getSnapshot(): MonetizationSnapshot
	return latestSnapshot
end

function CosmeticsController.start(remoteMap: any)
	if started then
		return
	end
	started = true
	remotes = remoteMap :: CosmeticsRemotes

	buildUi()

	if remotes and remotes.MonetizationSnapshot then
		remotes.MonetizationSnapshot.OnClientEvent:Connect(function(snapshot: unknown)
			if typeof(snapshot) ~= "table" then
				return
			end
			latestSnapshot = snapshot :: MonetizationSnapshot
			if
				typeof(latestSnapshot.lastNotice) == "string"
				and string.find(latestSnapshot.lastNotice, "Reinstatement approved", 1, true) ~= nil
			then
				SoundManager.playUI("ReinstatementChime")
			end
			if panelOpen then
				renderContent()
			end
		end)
	end

	if remotes and remotes.ModeChanged then
		remotes.ModeChanged.OnClientEvent:Connect(function(mode: unknown)
			if typeof(mode) ~= "string" then
				return
			end
			inLobby = mode == "Lobby"
			if not inLobby and panelOpen then
				CosmeticsController.close()
			end
		end)
	end

	Players.PlayerAdded:Connect(function()
		if panelOpen and activeTab == "PASSES & GIFTS" then
			renderContent()
		end
	end)

	Players.PlayerRemoving:Connect(function()
		if panelOpen and activeTab == "PASSES & GIFTS" then
			task.defer(renderContent)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if panelOpen and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
			CosmeticsController.close()
			return
		end
		if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.B and inLobby then
			CosmeticsController.toggle()
		end
	end)

	fireAction({ action = "RequestSnapshot" })
end

return CosmeticsController
