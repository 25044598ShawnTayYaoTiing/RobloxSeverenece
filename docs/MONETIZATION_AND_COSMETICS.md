# AFTERSHIFT — Monetization & Cosmetics Design Spec

> **Status:** Design & Config Blueprint (placeholder `0` IDs pending Creator Dashboard creation)
> **Source of Truth Config:** [`src/shared/MonetizationConfig.luau`](../src/shared/MonetizationConfig.luau)
> **Framing:** Meridian Biotech HR / Supply Requisition (`ANNEX 06 — COGNITIVE CONTINUITY`)

---

## 1. Design Pillars

1. **Zero Pay-to-Win (Hard Rule):**
   - No paid speed boosts, stamina upgrades, extra HP, stealth cloaks, clearance skips, camera hacks, or entity wallhacks.
   - The base **Inspection Torch** is free to every associate. Skins never alter beam range, cone angle, brightness, battery, or AI detection.
   - All shift modifiers (**Protocol Variants**) are free to join when hosted by a friend.
2. **In-Universe Meridian HR / Supply-Requisition Framing:**
   - Every storefront surface reads like an austere, retro-corporate **Meridian Supply Requisition** terminal or **HR Memo Slip**—using the established Annex 06 palette (`#182831` Ink, `#236168` Teal, `#103A39` CRT Screen, `#E6E1CE` Paper, `#768586` Metal, `#F3A331` Amber, `#87FFE3` Mint).
   - No neon pop-ups, blinking "SALE!" badges, countdown FOMO timers, or aggressive death-screen guilt traps.
3. **Preserve Personal Roblox Avatars:**
   - Cosmetics layer cleanly through the existing `AftershiftAttire` folder pattern in `AvatarService.luau` (`MeridianBadge`, `MeridianLanyard`, `MeridianCollarTrim`).
   - Players keep their own head, hair, face, accessories, and personal avatar identity unless they opt into classic suit collar/lapel trim via `preferUniform`.
4. **Play-to-Earn Parity:**
   - Cosmetic torch skins, lanyard finishes, and suit colorways are unlockable both via soft currency (**Meridian Scrip / `SCR`** earned through completed shifts, anomalies investigated, and Protocol Variant multipliers) and optional Robux shortcuts.

---

## 2. Market Benchmarks (Non-P2W Roblox Horror)

| Experience | Revive Model | Cosmetics & Skins | Passes / Perks | Modifiers & Social Gifting | Key Takeaway for AFTERSHIFT |
| --- | --- | --- | --- | --- | --- |
| **DOORS** *(LSPLASH)* | **1 per run** (~40 R$ instant death-screen Developer Product; bulk packs ~145 R$ for 5). Disabled near final endgame doors and when restricted modifiers are active. | Achievement, badge, and event-driven skins plus lobby currency (**Knobs**) for cosmetics and pre-run items. | Convenience/sandbox passes (e.g., Admin Panel at 499 R$ that **disables achievements & progression**). | Elevator **Modifiers** free to toggle and reward bonus Knobs; in-lobby **Gifting** for passes/revives/Knobs with recipient ownership checks. | Keep revives strictly **1 per shift** and block them in end-states. Reward harder modifiers with soft currency only. |
| **Pressure** *(Urbanshade)* | **Ferryman Tokens** (1st often obtainable via earned **Kroner**, subsequent emergency revive via Robux; up to 2/run). | Locker customization for flashlights, badges, documents, and themed packs (e.g., skin pack 149 R$, keycharm pack 75 R$). | **Post-Mortem Haunting** (199 R$) gives fun post-death utility without ruining balance; Kroner packs (49 R$–1,099 R$). | Mutators/modifiers unlocked via achievements; giftable passes in the lobby. | **199 R$** is a proven sweet spot for a fair post-death pass. Cosmetic skin packs perform well at **75–149 R$**. |
| **Evade** *(Backwoods Studios)* | Round-based teammate revives; avoids aggressive mid-round Robux revive spam. | Core economy built on **cosmetic theme sets** (~400–500 R$), accessories, emotes, and rotating daily shop items. | Utility/expression passes (extra emote slots, boombox/audio packs). | Custom/private servers with host-selectable mutators so friend groups replay together. | Group cosmetics into cohesive **themed sets** alongside single-item unlocks; let friends join modded sessions effortlessly. |

**AFTERSHIFT Price Anchoring:**
- Emergency 2nd Life (`Continuity Reinstatement`): **45 R$** (aligned with DOORS' ~40 R$ single-revive benchmark, strictly 1/shift).
- Individual Cosmetic Skins (Torch / Lanyard / Suit): **49–125 R$** (or **300–1,000 SCR** earned in play).
- Cosmetic Bundles (Game Passes): **149–249 R$** (matching Pressure's 149 R$ pack tier and undercutting Evade's 400–500 R$ bundles for tighter scope).
- `Post-Mortem Oversight` Pass: **199 R$** (matching Pressure's Post-Mortem benchmark, stripped of any gameplay-affecting ghost abilities).
- Patron / Supporter Badge Pass: **99 R$**.
- Optional Cosmetics-Only Scrip Stipends: **49 R$ (300 SCR)** and **99 R$ (750 SCR)** — mirrors Pressure's entry Kroner tiers while strictly banning gameplay-power spending.

---

## 3. Base Utility Tool (Free) + Inspection Torch Skins

Every associate receives the **Inspection Torch** free upon clocking into Annex 06. Skins swap only mesh trim, casing material, and subtle visual label accents—never spotlight range, brightness, or battery behavior.

| Item ID | Name | Framing / Material | Robux | Meridian Scrip | Creator ID |
| --- | --- | --- | ---: | ---: | --- |
| `torch_standard_bakelite` | **Standard Issue Bakelite** *(Base)* | Default matte-ink bakelite issued at south lift kiosk | **Free** | **Free** | Default |
| `torch_brushed_steel` | Brushed Steel Annex | Anodized steel casing for maintenance crews | 49 R$ | 350 SCR | `0` (placeholder) |
| `torch_phosphor_teal` | Phosphor-Teal Survey | CRT-phosphor teal lacquer matching `01 INDEX` bezels | 75 R$ | 550 SCR | `0` (placeholder) |
| `torch_audit_ivory` | Audit Desk Ivory | Cream enamel modeled after `02 AUDIT` desk lamps | 75 R$ | 550 SCR | `0` (placeholder) |
| `torch_executive_walnut` | Executive Walnut Trim | Faux-walnut veneer & brass switch from Thorne's office | 99 R$ | 800 SCR | `0` (placeholder) |
| `torch_recall_amber` | Recall Ward Amber | Hazard-striped amber unit from sealed Level 07 intake | 125 R$ | 1,000 SCR | `0` (placeholder) |

> **Bundle Option:** `pass_annex_lighting_pack` (**149 R$**) unlocks all 5 paid torch housings permanently.

---

## 4. 1-per-Shift 2nd Life: `Continuity Reinstatement`

A single, calm HR-styled Developer Product allowing a captured associate to return once during an active shift.

- **Product ID:** `continuity_reinstatement` (`productId = 0` placeholder)
- **Suggested Price:** **45 R$**
- **In-Universe Framing:** *"HR FORM 06-R: Emergency Continuity Reinstatement — One (1) clerical recall permitted per shift."*
- **Hard Server Rules (`MonetizationConfig.canPurchaseReinstatement`):**
  - `MAX_REINSTATEMENTS_PER_SHIFT = 1` (enforced strictly on server per `(shiftNumber, userId)`).
  - **Allowed Phases:** `ClockIn`, `Routine`, `Anomalies`, `Investigation`, `Lockdown`, `Escape`.
  - **Blocked States:**
    - `Lobby`, `Victory`, `Failed` (including team wipe).
    - `alive == true` (cannot pre-buy/stack mid-life during an active prompt).
    - `escaped == true` (already extracted via `LIFT / 06`).
    - `usedThisShift >= 1` or window expired (`REINSTATEMENT_WINDOW_SECONDS = 90`).
- **Pre-Prompt Guard & Receipt Safety:**
  - Before calling `MarketplaceService:PromptProductPurchase`, the client requests permission via remote; the server verifies eligibility.
  - Because a player might purchase during a race condition (e.g., teammate dies and triggers `Failed` while the Roblox purchase dialog is open), **`ProcessReceipt` converts an ineligible-at-receipt purchase into 1 banked `reinstatementVoucher` credit** rather than silently dropping paid Robux, and never revives the player in a finished shift.
  - Receipt IDs are recorded idempotently inside the player's `UpdateAsync` transaction so retries never double-grant.
- **Respawn Behavior:** Reinstated associates respawn at the safest department checkpoint away from Mr. Crane / `PROCTOR-06` with brief 3-second spawn protection, preserving carried clearance level and team progress.

---

## 5. Lanyard / Keycard & Classic R6 Suit Skins

Layered through `AftershiftAttire` on the torso so players' personal Roblox avatars remain intact.

| Item ID | Name | Group | Visual Accent | Robux | Meridian Scrip |
| --- | --- | --- | --- | ---: | ---: |
| `lanyard_meridian_teal` | **Meridian Teal Lanyard** *(Default)* | Lanyard | Standard woven teal strap + matte ink badge holder | **Free** | **Free** |
| `lanyard_brushed_clip` | Brushed Steel Retractor | Lanyard | Steel clip badge reel with corner rivets | 49 R$ | 300 SCR |
| `lanyard_mint_clearance` | Mint Oversight Lanyard | Lanyard | Phosphor-mint trim for night-shift auditors | 75 R$ | 500 SCR |
| `lanyard_recall_hazard` | Recall Protocol Lanyard | Lanyard | Amber-on-ink strap (`ANNEX 06 / LEVEL 07`) | 99 R$ | 700 SCR |
| `suit_charcoal_classic` | Annex Charcoal Suit | Suit | Classic R6 two-button charcoal lapel/collar trim | 99 R$ | 750 SCR |
| `suit_slate_knit` | Teal-Slate Intake Knit | Suit | Muted teal-slate turtleneck collar trim | 99 R$ | 750 SCR |
| `suit_executive_ivory` | Assay Clinical Coat | Suit | Crisp off-white lab lapel accent | 125 R$ | 950 SCR |

> **Bundle Option:** `pass_executive_wardrobe` (**249 R$**) unlocks all lanyards and classic suit lapel trims.
> **Note:** Keycard *clearance tier colors* (`L1` Paper, `L2` Amber, `L3` Mint) remain legible on the badge readout regardless of lanyard skin so teammates can read clearance at a glance.

---

## 6. `Post-Mortem Oversight` Game Pass (Anti-Ghosting)

- **Pass ID:** `post_mortem_oversight` (`gamePassId = 0` placeholder)
- **Suggested Price:** **199 R$**
- **Included Perks (Cosmetic / UX Only):**
  1. **CRT & Monochrome Spectate Filters:** Toggle clean scanline, green-phosphor, or monochrome security-monitor overlays while spectating living associates.
  2. **Photo-Free Corporate Employee Dossier View:** Inspect clean typographic HR dossiers (Employee ID, Clearance, Department, Shift Role, lore notes) of teammates without exposing Roblox avatar headshots or spoiler info.
  3. **Recruitment Atrium Wardrobe Rack Access:** Access the Atrium requisition mirror/rack to preview and swap owned torch, lanyard, and suit cosmetics between shifts.
- **Explicit Anti-Ghosting Guardrails:**
  - **NO** freecam roaming outside surviving teammate cameras.
  - **NO** enemy wallhacks, outlines, suspicion gauges, or Mr. Crane / `PROCTOR-06` distance indicators.
  - **NO** post-mortem voice/chat ping bypasses or map telemetry denied to free spectators.
  - Free players retain standard teammate-cycle spectating (`SpectateAction` in `Remotes.luau`).

---

## 7. Shift Modifiers (`Protocol Variants`)

Host-selectable replay modifiers picked in the **Recruitment Atrium** departure bay before boarding Lift 06.

- **Access Rule:** **100% free to join.** Only the lobby party host toggles variants; squadmates never pay to join a modified shift.
- **Economy Rule:** Modifiers multiply **`Meridian Scrip` (`SCR`)** payout on completed shifts (`1.0 + min(sum(scripBonus), 1.5)` → up to **2.5× SCR**). Modifiers never gate story ending unlocks.

| Code | ID | Name | Effect Summary | Scrip Bonus |
| --- | --- | --- | --- | ---: |
| `PV-01` | `silent_corridors` | Silent Corridors | Attenuates PA hints and ambient footstep cues across Annex 06 | `+20%` |
| `PV-02` | `tighter_clock` | Tighter Clock | Shortens shift clock by 25% | `+25%` |
| `PV-03` | `double_drift` | Double Drift | More terminal corruption and contradictory memo anomalies | `+30%` |
| `PV-04` | `blackout_mandate` | Blackout Mandate | Emergency reserve lighting only; rely on free Inspection Torch | `+35%` |
| `PV-05` | `strict_security` | Strict Security | Faster camera sweeps and slower suspicion decay | `+40%` |

*(Combined cap: `+150%` bonus via `MonetizationConfig.MAX_MODIFIER_BONUS = 1.5`.)*

---

## 8. Social Gifting (`HR Gift Slip`)

In-lobby gifting allows associates to gift passes or reinstatement vouchers via dedicated **Gift Developer Products** (never sharing raw Game Pass IDs for someone else's account).

| Gift Product ID | Target Item | Price |
| --- | --- | ---: |
| `gift_continuity_reinstatement` | 1× Continuity Reinstatement Voucher | 45 R$ |
| `gift_post_mortem_oversight` | `post_mortem_oversight` Entitlement | 199 R$ |
| `gift_torch_supply_pack` | `pass_annex_lighting_pack` Entitlement | 149 R$ |
| `gift_executive_wardrobe` | `pass_executive_wardrobe` Entitlement | 249 R$ |

**Gifting Flow & Safety Rules:**
1. Sender picks an **eligible recipient** in the Atrium UI. Server validates:
   - `MonetizationConfig.isValidGiftTarget(sender.UserId, recipientUserId)` (positive integer IDs, no self-gifting).
   - Recipient does **not** already own the target entitlement (check both cached DataStore `ownedEntitlements` and `MarketplaceService:UserOwnsGamePassAsync` inside `pcall` for pass gifts).
   - Per-sender rate limit (`Validate.newRateLimiter(3, 10)`).
2. Server stores a **short-lived pending gift intent** keyed by `sender.UserId` (`{ recipientUserId, targetItemId, createdAt }`) with a 120-second TTL, then prompts the dedicated gift Developer Product.
3. Inside `ProcessReceipt`:
   - Re-verify the pending gift intent and `PurchaseId` idempotency.
   - **Online Recipient:** Atomically grant entitlement/voucher to recipient's DataStore via `UpdateAsync` (recording the sender's receipt ID in a gift ledger) and notify both players in-server with a quiet HR Memo toast.
   - **Offline Recipient (disconnect mid-checkout):** Safely write directly to the recipient's `User_<recipientUserId>` DataStore key using `UpdateAsync` so the gift arrives automatically on next join. Never drop a paid gift because the target left the server.
   - **Duplicate Ownership Race:** If the recipient bought the pass themselves mid-checkout, convert the gift into a **Scrip equivalent grant** (or banked gift credit) and log the outcome in the HR Memo toast.

---

## 9. Server-Authoritative Implementation Blueprint

### 9.1 Receipt Idempotency & DataStore Schema Extension

Extend `ProgressionService` (currently `AftershiftProgress_v1`, `version = 1`) with schema version `2`:

```luau
-- Additive migration fields for schema v2 (never discard v1 fields)
ownedCosmetics: { [string]: boolean },
equippedFlashlight: string,
equippedLanyard: string,
equippedSuit: string?,
meridianScrip: number,
reinstatementVouchers: number,
ownedEntitlements: { [string]: boolean }, -- Gifted pass equivalents
processedReceipts: { string }, -- Ring buffer capped at RECEIPT_RING_BUFFER_SIZE (200)
```

### 9.2 `MarketplaceService.ProcessReceipt` Flow

```luau
-- Server-only MonetizationService outline (do NOT run in shared/client modules)
MarketplaceService.ProcessReceipt = function(receiptInfo)
	local purchaseId = tostring(receiptInfo.PurchaseId)
	local buyerUserId = receiptInfo.PlayerId
	local productId = receiptInfo.ProductId

	local buyer = Players:GetPlayerByUserId(buyerUserId)
	if not buyer then
		-- Defer safely until player rejoins; Roblox retries ProcessReceipt.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local product = findDeveloperProductByRobloxId(productId)
	if not product then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- 1. Perform idempotent DataStore UpdateAsync BEFORE returning PurchaseGranted.
	local committed = false
	local alreadyProcessed = false

	local ok = pcall(function()
		store:UpdateAsync("User_" .. tostring(buyerUserId), function(oldValue)
			local data = reconcileV2(oldValue)
			if table.find(data.processedReceipts, purchaseId) then
				alreadyProcessed = true
				return nil -- Abort write; already granted
			end

			-- Apply product effect cleanly (voucher/scrip/gift receipt record)
			applyReceiptMutation(data, product, buyerUserId)

			-- Append to bounded ring buffer
			table.insert(data.processedReceipts, purchaseId)
			while #data.processedReceipts > MonetizationConfig.RECEIPT_RING_BUFFER_SIZE do
				table.remove(data.processedReceipts, 1)
			end
			return data, { buyerUserId }
		end)
		committed = true
	end)

	if alreadyProcessed then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if not ok or not committed then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- 2. Sync live in-memory state (e.g., execute immediate reinstatement if eligible).
	syncLiveGrant(buyer, product)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end
```

### 9.3 Security & Rate Limiting

- **Never trust the client** for prices, ownership, equipped skins, modifier bonuses, or reinstatement eligibility.
- All purchase-intent and cosmetic-equip remotes pass through `Validate.newRateLimiter`:
  - Equip cosmetic: `6` requests / `3s`
  - Request reinstatement prompt: `2` requests / `5s`
  - Request gift prompt: `3` requests / `10s`
  - Clear limiter entries on `Players.PlayerRemoving` (per project security rules).
- Validate every `itemId` against `MonetizationConfig.getItemById(id)` and verify `ownedCosmetics[id]` (or `isDefault == true` or owning the corresponding Game Pass) before mutating `AftershiftAttire`.
- Store **zero** Robux math or entitlement decisions in client scripts.

### 9.4 PolicyService & Regional Compliance

- **No Paid Random Items / Loot Boxes:** All cosmetics, bundles, and Scrip stipends are **direct, fixed-price, known-outcome** purchases. No spinning crates or odds tables exist, avoiding paid-random-item restrictions under `PolicyService:GetPolicyInfoForPlayerAsync`.
- **PolicyService Check (Defense-in-Depth):** Call `PolicyService:GetPolicyInfoForPlayerAsync(player)` on join inside `pcall` and cache per `UserId` (cleaned on `PlayerRemoving`) so future features (e.g., Discord/external links or trading) automatically respect `IsSubjectToChinaPolicies` and regional rules.
- **No Unfiltered User Text:** HR Gift Slips use **pre-authored corporate memo templates** (no free-text gift notes required). If custom notes are ever added later, filter server-side via `TextService:FilterStringAsync`.
- **Creator Dashboard Setup Checklist:**
  1. Create Developer Products & Game Passes in Creator Dashboard.
  2. Fill the real numeric IDs into `src/shared/MonetizationConfig.luau` (replacing `0` placeholders).
  3. Enable **Studio API Access** in test place settings only when verifying real DataStore transactions; test `NotProcessedYet` retry paths in a sandboxed staging server.
  4. Verify `ProcessReceipt` returns `PurchaseGranted` **only** after DataStore `UpdateAsync` succeeds or confirms duplicate `purchaseId`.
  5. Keep `AvatarService` clearance badge coloring legible on every skin tier.
