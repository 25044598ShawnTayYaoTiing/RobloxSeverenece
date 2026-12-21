--!strict

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local Validate = require(Shared:WaitForChild("Validate"))

local LobbyService = require("./LobbyService")
local PlayerStateService = require("./PlayerStateService")

export type MonetizationData = {
	version: number,
	scrip: number,
	ownedIds: { [string]: boolean },
	equippedTorch: string,
	equippedLanyard: string,
	equippedSuit: string,
	reinstatementVouchers: number,
	processedReceipts: { string },
}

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

type PendingGift = {
	itemId: string,
	targetUserId: number,
	createdAt: number,
}

type MonetizationRemotes = {
	MonetizationAction: RemoteEvent?,
	MonetizationSnapshot: RemoteEvent?,
	OversightPing: RemoteEvent?,
	Notification: RemoteEvent?,
}

local CURRENT_VERSION = 1
local STORE_NAME = "AftershiftMonetization_v1"
local MAX_RETRIES = 3
local MAX_RECEIPTS = 100
local OVERSIGHT_PING_COOLDOWN_SECONDS = 15
local OVERSIGHT_PING_DURATION_SECONDS = 4
local WORLD_POS_BOUND = 2000
local PENDING_GIFT_TTL_SECONDS = 180

local MonetizationService = {}

local cache: { [number]: MonetizationData } = {}
local dirty: { [number]: boolean } = {}
local gamePassCache: { [number]: { [number]: boolean } } = {}
local reinstatementsUsed: { [number]: number } = {}
local pendingGifts: { [number]: PendingGift } = {}
local lastOversightPingAt: { [number]: number } = {}
local activeModifiers: { string } = {}

local dataStore: DataStore? = nil
local useMemoryFallback = false
local remotes: MonetizationRemotes? = nil
local started = false

local reinstatementCallback: ((Player) -> (boolean, string?))? = nil
local phaseProvider: (() -> (string, boolean))? = nil

local allowActionRemote, clearActionRate = Validate.newRateLimiter(10, 2)
local allowPingRemote, clearPingRate = Validate.newRateLimiter(3, 15)

local function defaultData(): MonetizationData
	return {
		version = CURRENT_VERSION,
		scrip = 0,
		ownedIds = {
			[MonetizationConfig.DEFAULT_TORCH_SKIN] = true,
			[MonetizationConfig.DEFAULT_LANYARD_SKIN] = true,
		},
		equippedTorch = MonetizationConfig.DEFAULT_TORCH_SKIN,
		equippedLanyard = MonetizationConfig.DEFAULT_LANYARD_SKIN,
		equippedSuit = MonetizationConfig.DEFAULT_SUIT_SKIN,
		reinstatementVouchers = 0,
		processedReceipts = {},
	}
end

local function hasOwnedItem(data: MonetizationData, itemId: string): boolean
	local item = MonetizationConfig.getItemById(itemId)
	if not item then
		return false
	end
	if item.isDefault then
		return true
	end
	if data.ownedIds[itemId] == true then
		return true
	end
	return MonetizationConfig.isSkinUnlockedByPass(itemId, data.ownedIds)
end

local function appendReceipt(list: { string }, receiptId: string)
	for _, existing in ipairs(list) do
		if existing == receiptId then
			return
		end
	end
	table.insert(list, receiptId)
	while #list > MAX_RECEIPTS do
		table.remove(list, 1)
	end
end

local function hasReceipt(list: { string }, receiptId: string): boolean
	for _, existing in ipairs(list) do
		if existing == receiptId then
			return true
		end
	end
	return false
end

local function reconcile(raw: any): MonetizationData
	local base = defaultData()
	if typeof(raw) ~= "table" then
		return base
	end
	base.version = CURRENT_VERSION

	if typeof(raw.scrip) == "number" and raw.scrip == raw.scrip and raw.scrip >= 0 and raw.scrip < math.huge then
		base.scrip = math.floor(raw.scrip)
	end

	if typeof(raw.ownedIds) == "table" then
		for k, v in pairs(raw.ownedIds) do
			if typeof(k) == "string" and v == true and MonetizationConfig.getItemById(k) ~= nil then
				base.ownedIds[k] = true
			end
		end
	end

	if typeof(raw.equippedTorch) == "string" then
		local item = MonetizationConfig.getItemById(raw.equippedTorch)
		if item and item.cosmeticGroup == "Flashlight" and hasOwnedItem(base, raw.equippedTorch) then
			base.equippedTorch = raw.equippedTorch
		end
	end

	if typeof(raw.equippedLanyard) == "string" then
		local item = MonetizationConfig.getItemById(raw.equippedLanyard)
		if item and item.cosmeticGroup == "Lanyard" and hasOwnedItem(base, raw.equippedLanyard) then
			base.equippedLanyard = raw.equippedLanyard
		end
	end

	if typeof(raw.equippedSuit) == "string" then
		if raw.equippedSuit == "" then
			base.equippedSuit = ""
		else
			local item = MonetizationConfig.getItemById(raw.equippedSuit)
			if item and item.cosmeticGroup == "Suit" and hasOwnedItem(base, raw.equippedSuit) then
				base.equippedSuit = raw.equippedSuit
			end
		end
	end

	if
		typeof(raw.reinstatementVouchers) == "number"
		and raw.reinstatementVouchers == raw.reinstatementVouchers
		and raw.reinstatementVouchers >= 0
		and raw.reinstatementVouchers < math.huge
	then
		base.reinstatementVouchers = math.floor(raw.reinstatementVouchers)
	end

	if typeof(raw.processedReceipts) == "table" then
		for _, receiptId in ipairs(raw.processedReceipts) do
			if typeof(receiptId) == "string" and #receiptId > 0 and #receiptId <= 128 then
				appendReceipt(base.processedReceipts, receiptId)
			end
		end
	end

	return base
end

local function retryWithBackoff(fn: () -> (boolean, any)): (boolean, any)
	local lastErr: any = nil
	for attempt = 1, MAX_RETRIES do
		local ok, result = fn()
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < MAX_RETRIES then
			local delaySeconds = (0.5 * (2 ^ (attempt - 1))) + (math.random() * 0.25)
			task.wait(delaySeconds)
		end
	end
	return false, lastErr
end

local function getStore(): DataStore?
	if useMemoryFallback then
		return nil
	end
	if dataStore then
		return dataStore
	end
	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and storeOrErr then
		dataStore = storeOrErr
		return storeOrErr
	end
	useMemoryFallback = true
	return nil
end

local function getData(player: Player): MonetizationData
	local existing = cache[player.UserId]
	if existing then
		return existing
	end
	local created = defaultData()
	cache[player.UserId] = created
	return created
end

local function syncPlayerAttributes(player: Player)
	local data = getData(player)
	local used = reinstatementsUsed[player.UserId] or 0
	player:SetAttribute("EquippedTorchSkin", data.equippedTorch)
	player:SetAttribute("EquippedLanyardSkin", data.equippedLanyard)
	player:SetAttribute("EquippedSuitSkin", data.equippedSuit)
	player:SetAttribute("HasOversightPass", data.ownedIds["post_mortem_oversight"] == true)
	player:SetAttribute("ReinstatementsUsed", used)
	player:SetAttribute("MeridianScrip", data.scrip)
end

local function syncWorkspaceModifiersAttribute()
	workspace:SetAttribute("ActiveProtocolModifiers", table.concat(activeModifiers, ","))
end

local function notifyPlayer(player: Player, message: string, isAlert: boolean?)
	if remotes and remotes.Notification then
		remotes.Notification:FireClient(player, message, isAlert == true)
	end
end

local function buildSnapshot(player: Player, lastNotice: string?): MonetizationSnapshot
	local data = getData(player)
	local ownedCopy: { [string]: boolean } = {}
	for id, owned in pairs(data.ownedIds) do
		if owned then
			ownedCopy[id] = true
		end
	end

	local modsCopy: { string } = table.clone(activeModifiers)
	return {
		scrip = data.scrip,
		ownedIds = ownedCopy,
		equippedTorch = data.equippedTorch,
		equippedLanyard = data.equippedLanyard,
		equippedSuit = data.equippedSuit,
		hasOversightPass = data.ownedIds["post_mortem_oversight"] == true,
		reinstatementsUsed = reinstatementsUsed[player.UserId] or 0,
		maxReinstatements = MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT,
		reinstatementVouchers = data.reinstatementVouchers,
		activeModifiers = modsCopy,
		modifierBonus = MonetizationConfig.getModifierBonus(modsCopy),
		studioMockEnabled = RunService:IsStudio(),
		lastNotice = lastNotice,
	}
end

local function sendSnapshot(player: Player, lastNotice: string?)
	if not remotes or not remotes.MonetizationSnapshot then
		return
	end
	if player.Parent ~= Players then
		return
	end
	remotes.MonetizationSnapshot:FireClient(player, buildSnapshot(player, lastNotice))
end

local function broadcastSnapshots(lastNotice: string?)
	for _, player in ipairs(Players:GetPlayers()) do
		sendSnapshot(player, lastNotice)
	end
end

local function savePlayer(player: Player, forceSave: boolean?): boolean
	local userId = player.UserId
	local data = cache[userId]
	if not data or userId <= 0 then
		return true
	end
	if not forceSave and not dirty[userId] then
		return true
	end

	local store = getStore()
	if not store then
		dirty[userId] = false
		return true
	end

	local key = "User_" .. tostring(userId)
	local snapshot = reconcile(data)
	local ok, _err = retryWithBackoff(function()
		return pcall(function()
			store:UpdateAsync(key, function(oldValue: any)
				local merged = reconcile(oldValue)
				merged.scrip = snapshot.scrip
				merged.reinstatementVouchers = snapshot.reinstatementVouchers
				for id, owned in pairs(snapshot.ownedIds) do
					if owned then
						merged.ownedIds[id] = true
					end
				end
				merged.equippedTorch = snapshot.equippedTorch
				merged.equippedLanyard = snapshot.equippedLanyard
				merged.equippedSuit = snapshot.equippedSuit
				for _, receiptId in ipairs(snapshot.processedReceipts) do
					appendReceipt(merged.processedReceipts, receiptId)
				end
				return merged, { userId }
			end)
		end)
	end)

	if ok then
		dirty[userId] = false
		return true
	end
	return false
end

local function refreshGamePasses(player: Player)
	local userId = player.UserId
	if userId <= 0 then
		return
	end
	local passMap = gamePassCache[userId]
	if not passMap then
		passMap = {}
		gamePassCache[userId] = passMap
	end

	local data = getData(player)
	local changed = false
	for _, passItem in ipairs(MonetizationConfig.GAME_PASSES) do
		local passId = passItem.gamePassId
		if passId > 0 then
			local owns = passMap[passId]
			if owns == nil then
				local ok, result = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
				end)
				if ok then
					owns = result == true
					passMap[passId] = owns
				end
			end
			if owns and not data.ownedIds[passItem.id] then
				data.ownedIds[passItem.id] = true
				dirty[userId] = true
				changed = true
			end
		end
	end

	if changed then
		syncPlayerAttributes(player)
		sendSnapshot(player, nil)
		task.spawn(savePlayer, player, false)
	end
end

local function loadPlayer(player: Player)
	local userId = player.UserId
	reinstatementsUsed[userId] = reinstatementsUsed[userId] or 0

	if userId <= 0 then
		cache[userId] = defaultData()
		syncPlayerAttributes(player)
		sendSnapshot(player, nil)
		return
	end

	local store = getStore()
	if not store then
		cache[userId] = cache[userId] or defaultData()
		syncPlayerAttributes(player)
		sendSnapshot(player, nil)
		return
	end

	local key = "User_" .. tostring(userId)
	local ok, loaded = retryWithBackoff(function()
		return pcall(function()
			return store:GetAsync(key)
		end)
	end)

	if not ok then
		if RunService:IsStudio() then
			useMemoryFallback = true
		end
		cache[userId] = cache[userId] or defaultData()
	else
		cache[userId] = reconcile(loaded)
		dirty[userId] = false
	end

	if player.Parent ~= Players then
		return
	end

	syncPlayerAttributes(player)
	refreshGamePasses(player)
	sendSnapshot(player, nil)
end

local function canToggleModifiers(player: Player): boolean
	if not LobbyService.isPlayerInLobby(player) then
		return false
	end
	local lobbyAny: any = LobbyService
	if typeof(lobbyAny.isPartyLeader) == "function" then
		local ok, isLeader = pcall(lobbyAny.isPartyLeader, player)
		if ok and typeof(isLeader) == "boolean" then
			return isLeader
		end
	end
	return true
end

local function applyCosmeticEquip(player: Player, itemId: string): (boolean, string)
	local data = getData(player)
	if itemId == "" or itemId == "suit_none" then
		data.equippedSuit = ""
		dirty[player.UserId] = true
		syncPlayerAttributes(player)
		sendSnapshot(player, "Suit trim cleared.")
		task.spawn(savePlayer, player, false)
		return true, "Suit trim cleared."
	end

	local item = MonetizationConfig.getItemById(itemId)
	if not item then
		return false, "Unknown requisition item."
	end

	if item.category ~= "FlashlightSkin" and item.category ~= "SuitLanyardSkin" then
		return false, "Item cannot be equipped."
	end

	if not hasOwnedItem(data, item.id) then
		return false, "Item not owned."
	end

	if item.cosmeticGroup == "Flashlight" then
		data.equippedTorch = item.id
	elseif item.cosmeticGroup == "Lanyard" then
		data.equippedLanyard = item.id
	elseif item.cosmeticGroup == "Suit" then
		data.equippedSuit = item.id
	else
		return false, "Item has no equip slot."
	end

	dirty[player.UserId] = true
	syncPlayerAttributes(player)
	local notice = "Equipped " .. item.name .. "."
	sendSnapshot(player, notice)
	task.spawn(savePlayer, player, false)
	return true, notice
end

local function buyWithScrip(player: Player, itemId: string): (boolean, string)
	local item = MonetizationConfig.getItemById(itemId)
	if not item then
		return false, "Unknown requisition item."
	end
	local price = item.scripPrice
	if typeof(price) ~= "number" or price <= 0 or price ~= math.floor(price) then
		return false, "Item cannot be requisitioned with Meridian Scrip."
	end

	local data = getData(player)
	if hasOwnedItem(data, item.id) then
		return false, "Already requisitioned."
	end
	if data.scrip < price then
		return false, string.format("Insufficient Meridian Scrip (%d / %d SCR).", data.scrip, price)
	end

	data.scrip -= price
	data.ownedIds[item.id] = true
	if item.cosmeticGroup == "Flashlight" then
		data.equippedTorch = item.id
	elseif item.cosmeticGroup == "Lanyard" then
		data.equippedLanyard = item.id
	elseif item.cosmeticGroup == "Suit" then
		data.equippedSuit = item.id
	end
	dirty[player.UserId] = true
	syncPlayerAttributes(player)

	local notice = string.format("Requisitioned %s (-%d SCR).", item.name, price)
	sendSnapshot(player, notice)
	notifyPlayer(player, notice, false)
	task.spawn(savePlayer, player, false)
	return true, notice
end

local function deliverGiftToRecipient(
	sender: Player,
	recipient: Player,
	giftItem: MonetizationConfig.CatalogItem
): (boolean, string)
	local targetItemId = giftItem.giftTargetItemId
	if not targetItemId then
		return false, "Invalid gift configuration."
	end
	local targetItem = MonetizationConfig.getItemById(targetItemId)
	if not targetItem then
		return false, "Invalid gift target item."
	end

	local recipientData = getData(recipient)
	if targetItemId == "continuity_reinstatement" then
		recipientData.reinstatementVouchers += 1
	else
		if recipientData.ownedIds[targetItemId] then
			return false, recipient.DisplayName .. " already owns " .. targetItem.name .. "."
		end
		recipientData.ownedIds[targetItemId] = true
	end

	dirty[recipient.UserId] = true
	syncPlayerAttributes(recipient)
	task.spawn(savePlayer, recipient, false)

	local recipientNotice = string.format("HR Gift Slip from %s: %s granted.", sender.DisplayName, targetItem.name)
	local senderNotice = string.format("HR Gift Slip delivered to %s: %s.", recipient.DisplayName, targetItem.name)
	sendSnapshot(recipient, recipientNotice)
	notifyPlayer(recipient, recipientNotice, false)
	sendSnapshot(sender, senderNotice)
	notifyPlayer(sender, senderNotice, false)
	return true, senderNotice
end

local function executeReinstatement(player: Player, consumeVoucher: boolean, isStudioMock: boolean): (boolean, string)
	local phase = Constants.PHASES.Lobby
	local isEnded = false
	if phaseProvider then
		phase, isEnded = phaseProvider()
	end
	if isEnded then
		return false, "Shift has already concluded."
	end

	local rec = PlayerStateService.get(player)
	if not rec then
		return false, "Associate record unavailable."
	end

	local used = reinstatementsUsed[player.UserId] or 0
	if not MonetizationConfig.canPurchaseReinstatement(phase, rec.alive, rec.escaped, used) then
		if used >= MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT then
			return false, "Continuity Reinstatement limit reached (1 per shift)."
		end
		return false, "Continuity Reinstatement is unavailable right now."
	end

	local data = getData(player)
	if consumeVoucher then
		if data.reinstatementVouchers <= 0 then
			return false, "No reinstatement voucher available."
		end
		data.reinstatementVouchers -= 1
	end

	reinstatementsUsed[player.UserId] = used + 1
	syncPlayerAttributes(player)

	if reinstatementCallback then
		local ok, errMsg = reinstatementCallback(player)
		if not ok then
			reinstatementsUsed[player.UserId] = used
			if consumeVoucher then
				data.reinstatementVouchers += 1
			end
			syncPlayerAttributes(player)
			local reason = errMsg or "Continuity Reinstatement could not be completed."
			sendSnapshot(player, reason)
			notifyPlayer(player, reason, true)
			return false, reason
		end
	end

	if consumeVoucher then
		dirty[player.UserId] = true
		task.spawn(savePlayer, player, false)
	end

	local notice = if isStudioMock
		then "Continuity Reinstatement approved (Studio mock)."
		else "Continuity Reinstatement approved."
	sendSnapshot(player, notice)
	notifyPlayer(player, notice, false)
	return true, notice
end

local function handleRequestReinstatement(player: Player)
	local phase = Constants.PHASES.Lobby
	local isEnded = false
	if phaseProvider then
		phase, isEnded = phaseProvider()
	end
	if isEnded then
		local msg = "Shift has already concluded."
		sendSnapshot(player, msg)
		notifyPlayer(player, msg, true)
		return
	end

	local rec = PlayerStateService.get(player)
	if not rec then
		return
	end

	local used = reinstatementsUsed[player.UserId] or 0
	if not MonetizationConfig.canPurchaseReinstatement(phase, rec.alive, rec.escaped, used) then
		local msg = if used >= MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT
			then "Continuity Reinstatement limit reached (1 per shift)."
			else "Continuity Reinstatement is unavailable right now."
		sendSnapshot(player, msg)
		notifyPlayer(player, msg, true)
		return
	end

	local data = getData(player)
	if data.reinstatementVouchers > 0 then
		executeReinstatement(player, true, false)
		return
	end

	local item = MonetizationConfig.getItemById("continuity_reinstatement")
	if item and item.productId > 0 and not RunService:IsStudio() then
		local ok = pcall(function()
			MarketplaceService:PromptProductPurchase(player, item.productId)
		end)
		if not ok then
			local msg = "Purchase prompt unavailable."
			sendSnapshot(player, msg)
			notifyPlayer(player, msg, true)
		end
		return
	end

	if RunService:IsStudio() then
		executeReinstatement(player, false, true)
		return
	end

	local msg = "Continuity Reinstatement product is not yet published."
	sendSnapshot(player, msg)
	notifyPlayer(player, msg, true)
end

local function grantItemInternal(player: Player, itemId: string, targetUserId: number?): (boolean, string)
	local item = MonetizationConfig.getItemById(itemId)
	if not item then
		return false, "Unknown catalog item."
	end

	if item.isGiftProduct then
		if targetUserId == nil or not MonetizationConfig.isValidGiftTarget(player.UserId, targetUserId) then
			return false, "Select a valid associate to gift."
		end
		local recipient = Players:GetPlayerByUserId(targetUserId)
		if not recipient then
			return false, "Selected associate is no longer in this Atrium."
		end
		return deliverGiftToRecipient(player, recipient, item)
	end

	local data = getData(player)
	local scripGrant = MonetizationConfig.getScripGrantForProduct(item.id)
	if scripGrant > 0 then
		data.scrip += scripGrant
		dirty[player.UserId] = true
		syncPlayerAttributes(player)
		local notice = string.format("Credited +%d SCR (%s).", scripGrant, item.name)
		sendSnapshot(player, notice)
		notifyPlayer(player, notice, false)
		task.spawn(savePlayer, player, false)
		return true, notice
	end

	if item.id == "continuity_reinstatement" then
		data.reinstatementVouchers += 1
		dirty[player.UserId] = true
		syncPlayerAttributes(player)
		local notice = "Continuity Reinstatement voucher granted (+1)."
		sendSnapshot(player, notice)
		notifyPlayer(player, notice, false)
		task.spawn(savePlayer, player, false)
		return true, notice
	end

	if data.ownedIds[item.id] then
		return false, "Already owned: " .. item.name .. "."
	end

	data.ownedIds[item.id] = true
	dirty[player.UserId] = true
	syncPlayerAttributes(player)
	local notice = "Unlocked " .. item.name .. "."
	sendSnapshot(player, notice)
	notifyPlayer(player, notice, false)
	task.spawn(savePlayer, player, false)
	return true, notice
end

local function handlePromptPurchase(player: Player, itemId: string, targetUserId: number?)
	local item = MonetizationConfig.getItemById(itemId)
	if not item then
		sendSnapshot(player, "Unknown catalog item.")
		return
	end

	if item.isGiftProduct then
		if targetUserId == nil or not MonetizationConfig.isValidGiftTarget(player.UserId, targetUserId) then
			sendSnapshot(player, "Select a valid associate to receive this HR Gift Slip.")
			return
		end
		local recipient = Players:GetPlayerByUserId(targetUserId)
		if not recipient then
			sendSnapshot(player, "Selected associate is not in this server.")
			return
		end
		local targetItemId = item.giftTargetItemId
		if targetItemId and targetItemId ~= "continuity_reinstatement" then
			local recipientData = getData(recipient)
			if recipientData.ownedIds[targetItemId] then
				sendSnapshot(player, recipient.DisplayName .. " already owns that entitlement.")
				return
			end
		end
		if item.productId > 0 then
			pendingGifts[player.UserId] = {
				itemId = item.id,
				targetUserId = targetUserId,
				createdAt = os.clock(),
			}
			local ok = pcall(function()
				MarketplaceService:PromptProductPurchase(player, item.productId)
			end)
			if not ok then
				pendingGifts[player.UserId] = nil
				sendSnapshot(player, "Unable to open purchase prompt.")
			end
			return
		end
	end

	if item.gamePassId > 0 then
		local ok = pcall(function()
			MarketplaceService:PromptGamePassPurchase(player, item.gamePassId)
		end)
		if not ok then
			sendSnapshot(player, "Unable to open pass prompt.")
		end
		return
	end

	if item.productId > 0 then
		local ok = pcall(function()
			MarketplaceService:PromptProductPurchase(player, item.productId)
		end)
		if not ok then
			sendSnapshot(player, "Unable to open purchase prompt.")
		end
		return
	end

	local msg = if RunService:IsStudio()
		then "Creator Dashboard ID is 0; use Mock Acquire in Studio."
		else "Store ID not yet published."
	sendSnapshot(player, msg)
	notifyPlayer(player, msg, true)
end

local function handleToggleModifier(player: Player, modifierId: string)
	local spec = MonetizationConfig.getModifierById(modifierId)
	if not spec then
		sendSnapshot(player, "Unknown Protocol Variant.")
		return
	end
	if not canToggleModifiers(player) then
		local msg = "Only the Atrium party host may change Protocol Variants in the Lobby."
		sendSnapshot(player, msg)
		notifyPlayer(player, msg, true)
		return
	end

	local existingIndex: number? = nil
	for i, id in ipairs(activeModifiers) do
		if id == modifierId then
			existingIndex = i
			break
		end
	end

	local actionLabel: string
	if existingIndex then
		table.remove(activeModifiers, existingIndex)
		actionLabel = "Disabled " .. spec.code .. " " .. spec.name .. "."
	else
		if spec.conflictsWith then
			local conflictSet: { [string]: boolean } = {}
			for _, cid in ipairs(spec.conflictsWith) do
				conflictSet[cid] = true
			end
			for i = #activeModifiers, 1, -1 do
				if conflictSet[activeModifiers[i]] then
					table.remove(activeModifiers, i)
				end
			end
		end
		table.insert(activeModifiers, modifierId)
		-- Keep deterministic catalog order
		local order: { [string]: number } = {}
		for idx, modSpec in ipairs(MonetizationConfig.SHIFT_MODIFIERS) do
			order[modSpec.id] = idx
		end
		table.sort(activeModifiers, function(a, b)
			return (order[a] or 999) < (order[b] or 999)
		end)
		actionLabel = "Enabled " .. spec.code .. " " .. spec.name .. "."
	end

	syncWorkspaceModifiersAttribute()
	broadcastSnapshots(actionLabel)
end

local function handleOversightPing(player: Player, rawPayload: unknown)
	if not allowPingRemote(player) then
		return
	end
	if LobbyService.isPlayerInLobby(player) then
		return
	end
	if not MonetizationService.hasOversightPass(player) then
		return
	end

	local rec = PlayerStateService.get(player)
	if not rec or rec.alive or rec.escaped then
		return
	end

	local now = os.clock()
	local lastAt = lastOversightPingAt[player.UserId] or 0
	if now - lastAt < OVERSIGHT_PING_COOLDOWN_SECONDS then
		return
	end

	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: { [string]: unknown }
	local rawPos = payload.worldPos
	if typeof(rawPos) ~= "table" then
		return
	end
	local posTable = rawPos :: { [number]: unknown }
	local x = Validate.number(posTable[1], -WORLD_POS_BOUND, WORLD_POS_BOUND)
	local y = Validate.number(posTable[2], -WORLD_POS_BOUND, WORLD_POS_BOUND)
	local z = Validate.number(posTable[3], -WORLD_POS_BOUND, WORLD_POS_BOUND)
	if x == nil or y == nil or z == nil then
		return
	end

	local cameraId = Validate.string(payload.cameraId, 32)
	local label = if cameraId then ("OVERSIGHT · " .. string.upper(cameraId)) else "OVERSIGHT PING"

	lastOversightPingAt[player.UserId] = now

	if not remotes or not remotes.OversightPing then
		return
	end

	local broadcastPayload = {
		fromEmployeeId = rec.employeeId,
		label = label,
		worldPos = { x, y, z },
		expiresAt = os.time() + OVERSIGHT_PING_DURATION_SECONDS,
	}

	for _, otherRec in ipairs(PlayerStateService.getAll()) do
		if otherRec.alive and not otherRec.escaped and not LobbyService.isPlayerInLobby(otherRec.player) then
			remotes.OversightPing:FireClient(otherRec.player, broadcastPayload)
		end
	end
end

local function processReceipt(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	local playerId = receiptInfo.PlayerId
	local productId = receiptInfo.ProductId
	local purchaseId = receiptInfo.PurchaseId

	if typeof(playerId) ~= "number" or typeof(productId) ~= "number" or typeof(purchaseId) ~= "string" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local player = Players:GetPlayerByUserId(playerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local data = getData(player)
	if hasReceipt(data.processedReceipts, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local item = MonetizationConfig.getItemByProductId(productId)
	if not item then
		warn("[MonetizationService] Unknown ProductId in ProcessReceipt:", productId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local targetUserId: number? = nil
	if item.isGiftProduct then
		local pending = pendingGifts[player.UserId]
		if pending and pending.itemId == item.id and (os.clock() - pending.createdAt) <= PENDING_GIFT_TTL_SECONDS then
			targetUserId = pending.targetUserId
			pendingGifts[player.UserId] = nil
		end
	end

	local ok, _msg = grantItemInternal(player, item.id, targetUserId)
	if not ok then
		-- If a gift recipient left mid-purchase, fallback to crediting the sender a voucher/pass or retry later
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- If continuity_reinstatement was purchased while dead & eligible, immediately consume the granted voucher
	if item.id == "continuity_reinstatement" then
		local rec = PlayerStateService.get(player)
		local phase = Constants.PHASES.Lobby
		local isEnded = false
		if phaseProvider then
			phase, isEnded = phaseProvider()
		end
		local used = reinstatementsUsed[player.UserId] or 0
		if rec and not isEnded and MonetizationConfig.canPurchaseReinstatement(phase, rec.alive, rec.escaped, used) then
			executeReinstatement(player, true, false)
		end
	end

	appendReceipt(data.processedReceipts, purchaseId)
	dirty[player.UserId] = true
	local saved = savePlayer(player, true)
	if not saved and not useMemoryFallback then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.awardScrip(player: Player, amount: number, reason: string?)
	if typeof(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return
	end
	local grant = math.floor(amount)
	if grant <= 0 then
		return
	end

	local data = getData(player)
	data.scrip += grant
	dirty[player.UserId] = true
	syncPlayerAttributes(player)

	local suffix = if reason and #reason > 0 then (" — " .. reason) else ""
	local notice = string.format("+%d SCR%s", grant, suffix)
	sendSnapshot(player, notice)
	notifyPlayer(player, notice, false)
	task.spawn(savePlayer, player, false)
end

function MonetizationService.resetShiftCounters()
	table.clear(reinstatementsUsed)
	table.clear(lastOversightPingAt)
	for _, player in ipairs(Players:GetPlayers()) do
		reinstatementsUsed[player.UserId] = 0
		syncPlayerAttributes(player)
		sendSnapshot(player, nil)
	end
end

function MonetizationService.getActiveModifiers(): { string }
	return table.clone(activeModifiers)
end

function MonetizationService.hasModifier(id: string): boolean
	for _, activeId in ipairs(activeModifiers) do
		if activeId == id then
			return true
		end
	end
	return false
end

function MonetizationService.hasOversightPass(player: Player): boolean
	local data = cache[player.UserId]
	if data and data.ownedIds["post_mortem_oversight"] == true then
		return true
	end
	return player:GetAttribute("HasOversightPass") == true
end

function MonetizationService.setReinstatementCallback(cb: (Player) -> (boolean, string?))
	reinstatementCallback = cb
end

function MonetizationService.setPhaseProvider(cb: () -> (string, boolean))
	phaseProvider = cb
end

function MonetizationService.getPlayerSnapshot(player: Player): MonetizationSnapshot
	return buildSnapshot(player, nil)
end

function MonetizationService.mockPurchaseForTest(
	player: Player,
	itemId: string,
	targetUserId: number?
): (boolean, string)
	if not RunService:IsStudio() then
		warn("[MonetizationService] Rejected MockPurchase in live server from", player.UserId)
		local msg = "Mock purchases are disabled on live servers."
		sendSnapshot(player, msg)
		notifyPlayer(player, msg, true)
		return false, msg
	end
	local ok, msg = grantItemInternal(player, itemId, targetUserId)
	if not ok then
		sendSnapshot(player, msg)
		notifyPlayer(player, msg, true)
	end
	return ok, msg
end

function MonetizationService.start(remoteMap: any)
	if started then
		return
	end
	started = true
	remotes = remoteMap :: MonetizationRemotes

	syncWorkspaceModifiersAttribute()

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(loadPlayer, player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		savePlayer(player, false)
		local userId = player.UserId
		cache[userId] = nil
		dirty[userId] = nil
		gamePassCache[userId] = nil
		reinstatementsUsed[userId] = nil
		pendingGifts[userId] = nil
		lastOversightPingAt[userId] = nil
		clearActionRate(player)
		clearPingRate(player)
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadPlayer, player)
	end

	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			savePlayer(player, false)
		end
	end)

	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, gamePassId: number, wasPurchased: boolean)
			if not wasPurchased then
				return
			end
			local passItem = MonetizationConfig.getItemByGamePassId(gamePassId)
			if not passItem then
				return
			end
			local passMap = gamePassCache[player.UserId]
			if not passMap then
				passMap = {}
				gamePassCache[player.UserId] = passMap
			end
			passMap[gamePassId] = true

			local data = getData(player)
			if not data.ownedIds[passItem.id] then
				data.ownedIds[passItem.id] = true
				dirty[player.UserId] = true
				syncPlayerAttributes(player)
				local notice = "Pass unlocked: " .. passItem.name .. "."
				sendSnapshot(player, notice)
				notifyPlayer(player, notice, false)
				task.spawn(savePlayer, player, true)
			end
		end
	)

	if remotes and remotes.MonetizationAction then
		remotes.MonetizationAction.OnServerEvent:Connect(function(player: Player, rawPayload: unknown)
			if not allowActionRemote(player) then
				return
			end
			if typeof(rawPayload) ~= "table" then
				return
			end
			local payload = rawPayload :: { [string]: unknown }
			local action = Validate.string(payload.action, 32)
			if not action then
				return
			end

			if action == "RequestSnapshot" then
				sendSnapshot(player, nil)
			elseif action == "Equip" then
				local itemId = if payload.itemId == "" then "" else Validate.string(payload.itemId, 64)
				if itemId == nil then
					return
				end
				local ok, msg = applyCosmeticEquip(player, itemId)
				if not ok then
					sendSnapshot(player, msg)
					notifyPlayer(player, msg, true)
				end
			elseif action == "BuyScrip" then
				local itemId = Validate.string(payload.itemId, 64)
				if not itemId then
					return
				end
				local ok, msg = buyWithScrip(player, itemId)
				if not ok then
					sendSnapshot(player, msg)
					notifyPlayer(player, msg, true)
				end
			elseif action == "MockPurchase" then
				local itemId = Validate.string(payload.itemId, 64)
				if not itemId then
					return
				end
				local targetUserId = if payload.targetUserId ~= nil
					then Validate.integer(payload.targetUserId, 1, 9007199254740991)
					else nil
				MonetizationService.mockPurchaseForTest(player, itemId, targetUserId)
			elseif action == "PromptPurchase" then
				local itemId = Validate.string(payload.itemId, 64)
				if not itemId then
					return
				end
				local targetUserId = if payload.targetUserId ~= nil
					then Validate.integer(payload.targetUserId, 1, 9007199254740991)
					else nil
				handlePromptPurchase(player, itemId, targetUserId)
			elseif action == "RequestReinstatement" then
				handleRequestReinstatement(player)
			elseif action == "ToggleModifier" then
				local modifierId = Validate.string(payload.modifierId, 64)
				if not modifierId then
					return
				end
				handleToggleModifier(player, modifierId)
			elseif action == "SendGift" then
				local itemId = Validate.string(payload.itemId, 64)
				if not itemId then
					return
				end
				local targetUserId = Validate.integer(payload.targetUserId, 1, 9007199254740991)
				if not targetUserId then
					sendSnapshot(player, "Select an associate to receive the HR Gift Slip.")
					return
				end
				local item = MonetizationConfig.getItemById(itemId)
				if not item or not item.isGiftProduct then
					sendSnapshot(player, "Invalid HR Gift Slip item.")
					return
				end
				if item.productId > 0 and not RunService:IsStudio() then
					handlePromptPurchase(player, itemId, targetUserId)
				elseif RunService:IsStudio() then
					MonetizationService.mockPurchaseForTest(player, itemId, targetUserId)
				else
					local msg = "HR Gift Slip product ID is not yet published."
					sendSnapshot(player, msg)
					notifyPlayer(player, msg, true)
				end
			end
		end)
	end

	if remotes and remotes.OversightPing then
		remotes.OversightPing.OnServerEvent:Connect(handleOversightPing)
	end
end

return MonetizationService
