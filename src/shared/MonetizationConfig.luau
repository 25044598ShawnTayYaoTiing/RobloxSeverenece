--!strict

local Constants = require("./Constants")

export type CatalogCategory = "FlashlightSkin" | "SuitLanyardSkin" | "DeveloperProduct" | "GamePass" | "ShiftModifier"

export type CatalogItem = {
	id: string,
	name: string,
	description: string,
	category: CatalogCategory,
	robuxPrice: number, -- 0 when free/default or soft-currency only
	scripPrice: number?, -- Optional soft-currency (Meridian Scrip) unlock price
	productId: number, -- Placeholder 0 until created on Creator Dashboard
	gamePassId: number, -- Placeholder 0 until created on Creator Dashboard
	isDefault: boolean?,
	isGiftProduct: boolean?,
	giftTargetItemId: string?,
	cosmeticGroup: string?, -- "Flashlight" | "Lanyard" | "Suit" | "Badge" | "Spectate"
	paletteRgb: { number }?, -- Retro-corporate RGB accent synced with Constants.PALETTE
}

export type ModifierSpec = {
	id: string,
	name: string,
	code: string,
	description: string,
	scripBonus: number, -- Additive bonus fraction over base 1.0x payout (e.g. 0.25 = +25%)
	category: "Audio" | "Clock" | "Anomaly" | "Lighting" | "Security",
	conflictsWith: { string }?,
	freeToJoin: boolean,
}

local MonetizationConfig = {}

-- Strict server-authoritative cap on Continuity Reinstatement (2nd life) per shift.
MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT = 1
MonetizationConfig.REINSTATEMENT_WINDOW_SECONDS = 90
MonetizationConfig.MAX_MODIFIER_BONUS = 1.5
MonetizationConfig.RECEIPT_RING_BUFFER_SIZE = 200
MonetizationConfig.SOFT_CURRENCY_NAME = "Meridian Scrip"
MonetizationConfig.SOFT_CURRENCY_SHORT = "SCR"
MonetizationConfig.DEFAULT_TORCH_SKIN = "torch_standard_bakelite"
MonetizationConfig.DEFAULT_LANYARD_SKIN = "lanyard_meridian_teal"
MonetizationConfig.DEFAULT_SUIT_SKIN = ""

-- Phases where an eligible captured associate may purchase a Continuity Reinstatement.
-- Explicitly excludes Lobby, Victory, and Failed (including post-wipe / post-extraction end states).
local REINSTATEMENT_ELIGIBLE_PHASES: { [string]: boolean } = {
	[Constants.PHASES.ClockIn] = true,
	[Constants.PHASES.Routine] = true,
	[Constants.PHASES.Anomalies] = true,
	[Constants.PHASES.Investigation] = true,
	[Constants.PHASES.Lockdown] = true,
	[Constants.PHASES.Escape] = true,
}

-- Base Inspection Torch (free to every associate) + 5 retro-corporate cosmetic skins.
-- Purely visual housings/beam tint cosmetics; identical range, brightness, and gameplay utility.
MonetizationConfig.FLASHLIGHT_SKINS = {
	{
		id = "torch_standard_bakelite",
		name = "Standard Issue Bakelite",
		description = "Default Meridian Inspection Torch issued at the south lift kiosk. Free to every associate.",
		category = "FlashlightSkin",
		robuxPrice = 0,
		scripPrice = 0,
		productId = 0,
		gamePassId = 0,
		isDefault = true,
		cosmeticGroup = "Flashlight",
		paletteRgb = Constants.PALETTE.Ink,
	},
	{
		id = "torch_brushed_steel",
		name = "Brushed Steel Annex",
		description = "Anodized steel casing stamped for Annex 06 maintenance crews.",
		category = "FlashlightSkin",
		robuxPrice = 49,
		scripPrice = 350,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Flashlight",
		paletteRgb = Constants.PALETTE.Metal,
	},
	{
		id = "torch_phosphor_teal",
		name = "Phosphor-Teal Survey",
		description = "CRT-phosphor teal lacquer matching 01 INDEX terminal bezels.",
		category = "FlashlightSkin",
		robuxPrice = 75,
		scripPrice = 550,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Flashlight",
		paletteRgb = Constants.PALETTE.Teal,
	},
	{
		id = "torch_audit_ivory",
		name = "Audit Desk Ivory",
		description = "Cream enamel housing modeled after archived 02 AUDIT desk lamps.",
		category = "FlashlightSkin",
		robuxPrice = 75,
		scripPrice = 550,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Flashlight",
		paletteRgb = Constants.PALETTE.Paper,
	},
	{
		id = "torch_executive_walnut",
		name = "Executive Walnut Trim",
		description = "Faux-walnut veneer and brass switch toggle requisitioned from Director Thorne's office.",
		category = "FlashlightSkin",
		robuxPrice = 99,
		scripPrice = 800,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Flashlight",
		paletteRgb = { 104, 68, 46 },
	},
	{
		id = "torch_recall_amber",
		name = "Recall Ward Amber",
		description = "Hazard-striped amber inspection torch recovered from sealed Level 07 intake.",
		category = "FlashlightSkin",
		robuxPrice = 125,
		scripPrice = 1000,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Flashlight",
		paletteRgb = Constants.PALETTE.Amber,
	},
} :: { CatalogItem }

-- Corporate lanyard/badge finishes and classic R6 suit colorways.
-- Designed to layer cleanly inside AftershiftAttire while preserving players' personal Roblox avatars.
MonetizationConfig.SUIT_AND_LANYARD_SKINS = {
	{
		id = "lanyard_meridian_teal",
		name = "Meridian Teal Lanyard",
		description = "Standard woven teal lanyard with matte ink badge holder.",
		category = "SuitLanyardSkin",
		robuxPrice = 0,
		scripPrice = 0,
		productId = 0,
		gamePassId = 0,
		isDefault = true,
		cosmeticGroup = "Lanyard",
		paletteRgb = Constants.PALETTE.Teal,
	},
	{
		id = "lanyard_brushed_clip",
		name = "Brushed Steel Retractor",
		description = "Industrial steel clip badge reel with reinforced corner rivets.",
		category = "SuitLanyardSkin",
		robuxPrice = 49,
		scripPrice = 300,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Lanyard",
		paletteRgb = Constants.PALETTE.Metal,
	},
	{
		id = "lanyard_mint_clearance",
		name = "Mint Oversight Lanyard",
		description = "Phosphor-mint trim lanyard issued to night-shift continuity auditors.",
		category = "SuitLanyardSkin",
		robuxPrice = 75,
		scripPrice = 500,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Lanyard",
		paletteRgb = Constants.PALETTE.Mint,
	},
	{
		id = "lanyard_recall_hazard",
		name = "Recall Protocol Lanyard",
		description = "High-visibility amber-on-ink strap marked ANNEX 06 / LEVEL 07.",
		category = "SuitLanyardSkin",
		robuxPrice = 99,
		scripPrice = 700,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Lanyard",
		paletteRgb = Constants.PALETTE.Amber,
	},
	{
		id = "suit_charcoal_classic",
		name = "Annex Charcoal Suit",
		description = "Classic R6 two-button charcoal lapel overlay that preserves your head, hair, and accessories.",
		category = "SuitLanyardSkin",
		robuxPrice = 99,
		scripPrice = 750,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Suit",
		paletteRgb = { 34, 42, 54 },
	},
	{
		id = "suit_slate_knit",
		name = "Teal-Slate Intake Knit",
		description = "Muted fitted turtleneck collar trim inspired by Recruitment Atrium staff.",
		category = "SuitLanyardSkin",
		robuxPrice = 99,
		scripPrice = 750,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Suit",
		paletteRgb = { 46, 78, 84 },
	},
	{
		id = "suit_executive_ivory",
		name = "Assay Clinical Coat",
		description = "Crisp off-white lab lapel accent matching 03 ASSAY research attire.",
		category = "SuitLanyardSkin",
		robuxPrice = 125,
		scripPrice = 950,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = "Suit",
		paletteRgb = Constants.PALETTE.Paper,
	},
} :: { CatalogItem }

-- Consumable Developer Products (1-per-shift reinstatement, cosmetics-only Scrip, and HR Gift Slips).
MonetizationConfig.DEVELOPER_PRODUCTS = {
	{
		id = "continuity_reinstatement",
		name = "Continuity Reinstatement",
		description = "Emergency 2nd life during an active shift. Strictly capped at 1 per shift; unavailable after Victory, Failed, team wipe, or extraction.",
		category = "DeveloperProduct",
		robuxPrice = 45,
		productId = 0,
		gamePassId = 0,
		cosmeticGroup = nil,
		paletteRgb = Constants.PALETTE.Mint,
	},
	{
		id = "gift_continuity_reinstatement",
		name = "HR Gift Slip: Reinstatement",
		description = "Gift a single Continuity Reinstatement voucher to a fellow associate.",
		category = "DeveloperProduct",
		robuxPrice = 45,
		productId = 0,
		gamePassId = 0,
		isGiftProduct = true,
		giftTargetItemId = "continuity_reinstatement",
		paletteRgb = Constants.PALETTE.Mint,
	},
	{
		id = "gift_post_mortem_oversight",
		name = "HR Gift Slip: Post-Mortem Oversight",
		description = "Gift permanent Post-Mortem Oversight pass entitlements to a fellow associate.",
		category = "DeveloperProduct",
		robuxPrice = 199,
		productId = 0,
		gamePassId = 0,
		isGiftProduct = true,
		giftTargetItemId = "post_mortem_oversight",
		paletteRgb = Constants.PALETTE.Teal,
	},
	{
		id = "gift_torch_supply_pack",
		name = "HR Gift Slip: Annex Lighting Pack",
		description = "Gift the complete retro-corporate Inspection Torch cosmetic skin collection.",
		category = "DeveloperProduct",
		robuxPrice = 149,
		productId = 0,
		gamePassId = 0,
		isGiftProduct = true,
		giftTargetItemId = "pass_annex_lighting_pack",
		paletteRgb = Constants.PALETTE.Amber,
	},
	{
		id = "gift_executive_wardrobe",
		name = "HR Gift Slip: Executive Wardrobe",
		description = "Gift the complete Meridian lanyard and classic R6 suit trim collection.",
		category = "DeveloperProduct",
		robuxPrice = 249,
		productId = 0,
		gamePassId = 0,
		isGiftProduct = true,
		giftTargetItemId = "pass_executive_wardrobe",
		paletteRgb = Constants.PALETTE.Paper,
	},
	{
		id = "scrip_stipend_300",
		name = "Meridian Scrip Stipend (300 SCR)",
		description = "Cosmetics-only Meridian Scrip stipend for torch housings, lanyards, and classic suit trims.",
		category = "DeveloperProduct",
		robuxPrice = 49,
		productId = 0,
		gamePassId = 0,
		paletteRgb = Constants.PALETTE.Paper,
	},
	{
		id = "scrip_stipend_750",
		name = "Meridian Scrip Stipend (750 SCR)",
		description = "Cosmetics-only Meridian Scrip stipend for torch housings, lanyards, and classic suit trims.",
		category = "DeveloperProduct",
		robuxPrice = 99,
		productId = 0,
		gamePassId = 0,
		paletteRgb = Constants.PALETTE.Paper,
	},
} :: { CatalogItem }

-- Permanent Game Passes. Strictly zero pay-to-win power, radar, or enemy wallhacks.
MonetizationConfig.GAME_PASSES = {
	{
		id = "post_mortem_oversight",
		name = "Post-Mortem Oversight",
		description = "Fair anti-ghosting spectate perks: CRT/monochrome camera filters, photo-free employee dossier view, and Atrium wardrobe rack access. No enemy wallhacks or extra gameplay intel.",
		category = "GamePass",
		robuxPrice = 199,
		gamePassId = 0,
		productId = 0,
		cosmeticGroup = "Spectate",
		paletteRgb = Constants.PALETTE.Screen,
	},
	{
		id = "pass_annex_lighting_pack",
		name = "Annex Lighting Supply Pack",
		description = "Unlocks all 5 retro-corporate Inspection Torch cosmetic skins (purely visual).",
		category = "GamePass",
		robuxPrice = 149,
		gamePassId = 0,
		productId = 0,
		cosmeticGroup = "Flashlight",
		paletteRgb = Constants.PALETTE.Amber,
	},
	{
		id = "pass_executive_wardrobe",
		name = "Executive Wardrobe Requisition",
		description = "Unlocks all corporate lanyard finishes and classic R6 suit lapel trims (layers over your Roblox avatar).",
		category = "GamePass",
		robuxPrice = 249,
		gamePassId = 0,
		productId = 0,
		cosmeticGroup = "Suit",
		paletteRgb = Constants.PALETTE.Paper,
	},
	{
		id = "pass_meridian_patron",
		name = "Meridian Continuity Patron",
		description = "Supporter lapel pin and Atrium roster seal honoring early Annex 06 associates. Purely cosmetic.",
		category = "GamePass",
		robuxPrice = 99,
		gamePassId = 0,
		productId = 0,
		cosmeticGroup = "Badge",
		paletteRgb = Constants.PALETTE.Mint,
	},
} :: { CatalogItem }

-- Host-selectable Protocol Variants (shift modifiers).
-- Anyone can join a friend's modified shift for free. Rewards scale Meridian Scrip payouts only.
MonetizationConfig.SHIFT_MODIFIERS = {
	{
		id = "silent_corridors",
		name = "Silent Corridors",
		code = "PV-01",
		description = "Facility PA hints and ambient footstep cues are attenuated across Annex 06.",
		scripBonus = 0.20,
		category = "Audio",
		freeToJoin = true,
	},
	{
		id = "tighter_clock",
		name = "Tighter Clock",
		code = "PV-02",
		description = "Shortens the shift clock by 25%, tightening route planning and terminal cadence.",
		scripBonus = 0.25,
		category = "Clock",
		freeToJoin = true,
	},
	{
		id = "double_drift",
		name = "Double Drift",
		code = "PV-03",
		description = "Increases terminal corruption frequency and contradictory memo anomalies.",
		scripBonus = 0.30,
		category = "Anomaly",
		freeToJoin = true,
	},
	{
		id = "blackout_mandate",
		name = "Blackout Mandate",
		code = "PV-04",
		description = "Ceiling fluorescents operate on emergency reserve; rely on your free Inspection Torch.",
		scripBonus = 0.35,
		category = "Lighting",
		freeToJoin = true,
	},
	{
		id = "strict_security",
		name = "Strict Security",
		code = "PV-05",
		description = "Floor Security cameras sweep faster and PROCTOR-06 suspicion decays more slowly.",
		scripBonus = 0.40,
		category = "Security",
		freeToJoin = true,
	},
} :: { ModifierSpec }

-- Precomputed lookups for O(1) validation.
local ITEM_BY_ID: { [string]: CatalogItem } = {}
local MODIFIER_BY_ID: { [string]: ModifierSpec } = {}

local function registerItems(list: { CatalogItem })
	for _, item in ipairs(list) do
		ITEM_BY_ID[item.id] = item
	end
end

registerItems(MonetizationConfig.FLASHLIGHT_SKINS)
registerItems(MonetizationConfig.SUIT_AND_LANYARD_SKINS)
registerItems(MonetizationConfig.DEVELOPER_PRODUCTS)
registerItems(MonetizationConfig.GAME_PASSES)

for _, mod in ipairs(MonetizationConfig.SHIFT_MODIFIERS) do
	MODIFIER_BY_ID[mod.id] = mod
end

local function isPositiveInteger(value: number): boolean
	if typeof(value) ~= "number" then
		return false
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return false
	end
	return value > 0 and value == math.floor(value)
end

function MonetizationConfig.getItemById(id: string): CatalogItem?
	if typeof(id) ~= "string" or #id == 0 then
		return nil
	end
	return ITEM_BY_ID[id]
end

function MonetizationConfig.canPurchaseReinstatement(
	phase: string,
	alive: boolean,
	escaped: boolean,
	usedThisShift: number
): boolean
	if typeof(phase) ~= "string" or not REINSTATEMENT_ELIGIBLE_PHASES[phase] then
		return false
	end
	if alive or escaped then
		return false
	end
	if typeof(usedThisShift) ~= "number" or usedThisShift ~= usedThisShift then
		return false
	end
	return usedThisShift >= 0 and usedThisShift < MonetizationConfig.MAX_REINSTATEMENTS_PER_SHIFT
end

function MonetizationConfig.getModifierBonus(modifierIds: { string }): number
	if typeof(modifierIds) ~= "table" then
		return 0
	end
	local seen: { [string]: boolean } = {}
	local bonus = 0
	for _, id in ipairs(modifierIds) do
		if typeof(id) == "string" and not seen[id] then
			seen[id] = true
			local spec = MODIFIER_BY_ID[id]
			if spec then
				bonus += spec.scripBonus
			end
		end
	end
	return math.min(bonus, MonetizationConfig.MAX_MODIFIER_BONUS)
end

function MonetizationConfig.isValidGiftTarget(senderUserId: number, recipientUserId: number): boolean
	if not isPositiveInteger(senderUserId) or not isPositiveInteger(recipientUserId) then
		return false
	end
	return senderUserId ~= recipientUserId
end

local SCRIP_GRANT_BY_PRODUCT: { [string]: number } = {
	scrip_stipend_300 = 300,
	scrip_stipend_750 = 750,
}

function MonetizationConfig.getScripGrantForProduct(itemId: string): number
	if typeof(itemId) ~= "string" then
		return 0
	end
	return SCRIP_GRANT_BY_PRODUCT[itemId] or 0
end

function MonetizationConfig.getSkinUnlockPassId(itemId: string): string?
	local item = MonetizationConfig.getItemById(itemId)
	if not item or item.isDefault then
		return nil
	end
	if item.category == "FlashlightSkin" then
		return "pass_annex_lighting_pack"
	elseif item.category == "SuitLanyardSkin" then
		return "pass_executive_wardrobe"
	end
	return nil
end

function MonetizationConfig.isSkinUnlockedByPass(itemId: string, ownedIds: { [string]: boolean }): boolean
	if typeof(ownedIds) ~= "table" then
		return false
	end
	local passId = MonetizationConfig.getSkinUnlockPassId(itemId)
	if not passId then
		return false
	end
	return ownedIds[passId] == true
end

function MonetizationConfig.getModifierById(id: string): ModifierSpec?
	if typeof(id) ~= "string" or #id == 0 then
		return nil
	end
	return MODIFIER_BY_ID[id]
end

function MonetizationConfig.getItemByProductId(productId: number): CatalogItem?
	if not isPositiveInteger(productId) then
		return nil
	end
	for _, item in pairs(ITEM_BY_ID) do
		if item.productId == productId then
			return item
		end
	end
	return nil
end

function MonetizationConfig.getItemByGamePassId(gamePassId: number): CatalogItem?
	if not isPositiveInteger(gamePassId) then
		return nil
	end
	for _, item in pairs(ITEM_BY_ID) do
		if item.gamePassId == gamePassId then
			return item
		end
	end
	return nil
end

return MonetizationConfig
