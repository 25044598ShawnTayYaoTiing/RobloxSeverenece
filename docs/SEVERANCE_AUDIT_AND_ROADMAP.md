# AFTERSHIFT — *Severance* Authenticity Audit & Roadmap

**Role:** Helium Sub-Agent 1 — *Severance* Authenticity Auditor  
**Worktree:** `C:\RobloxProjects\.local\worktree-integrated`  
**Branch / Base Commit:** `feature/aftershift-alpha` @ `fb42cb5`  
**Audit Scope:** Read-only code & docs inspection across `src/` and `docs/` + *Severance* visual/corporate identity reference check. No source or Codex-owned files were modified.

---

## Executive Summary

AFTERSHIFT already captures the **emotional skeleton** of *Severance*—sterile teal/paper/walnut palette, quiet corporate dread, unhurried Floor Security antagonist (**Mr. Crane** / **`PROCTOR-06`**), an eerie intake discrepancy (`419 days ago`), and clinical death framing (`EMPLOYEE STATUS: DISCONTINUED`).

The remaining gap to **100% playability** is primarily **co-op/device verification**, **fixing the 8 un-freed `EditableMesh` buffers in `HeroAssets.client.luau`**, and **rebuilding `AFTERSHIFT_InternalAlpha.rbxl`**. The remaining gap to feeling **unmistakably like *Severance*** is **graphic discipline** (eliminating remaining rounded corners & default monospace spacing), **negative-space/lighting austerity**, **audio restraint**, **corporate ritual props** (Meridian equivalents of the Waffle Party / MDE / Perpetuity Wing), and **removing legacy `"The Proctor"` identifiers**.

---

## Section 1: Done & Verified

Everything below is verified in the codebase, local checks (`.\scripts\check.ps1`), `python src/art/export.py --check`, and documented Studio Play tests as of `fb42cb5`:

| Domain | Verified Capabilities | Key Files / Evidence |
| --- | --- | --- |
| **Environment & Dual-Floor Map** | Recruitment Atrium (`Z > 100`), **Annex 06** (`01 INDEX`, `02 AUDIT`, `03 ASSAY`, `04 WATCH`), and **Level 07 — Recall Ward** (`Y ≈ -20`) with `20/20` contract tag categories, `3,196` descendants, `27` static prompts, and validated two-way personnel lifts (`Lift6N/7N`, `Lift6S/7S`, `CabZone` 10/10 boundary tests). | `src/art/annex.py`, `src/server/LiftController.luau`, `src/server/CabZone.luau`, `docs/GAMEPLAY_CONTRACT.md`, `docs/GAMEPLAY_TEST_RESULTS.md` |
| **Visual Grading & Hero Assets** | Zone-aware local film grading (`Atrium` warm neutral, `Annex` cool teal-green, `Recall` desaturated slate) in `FacilityGrade.client.luau`. Procedural Blender-authored fixtures wired via `HeroAssets.client.luau` (5 Part-based `fixedKit`s + 8 `EditableMesh` silhouettes). | `src/client/FacilityGrade.client.luau`, `src/client/HeroAssets.client.luau`, `src/art/bake_hero.py` |
| **Lobby, Matchmaking & Roster** | Four walk-in departure bays (`1P`–`4P`), active-shift isolation (waiting queues never reset an active shift), AI coworker backfill to 4/4 (`M-0602` Elena Park, `M-0603` Marcus Bell, `M-0604` Daria Sato), and roster reconciliation on return/disconnect. | `src/server/Services/LobbyService.luau`, `src/shared/StoryData.luau`, `docs/INTERNAL_ALPHA.md` |
| **Opening Intake Film & Story Arc** | Skippable 24 s 5-shot intake film with non-spoiler `419 days ago` ledger discrepancy, `SkipCinematic` server/client wiring, post-Arrival orientation speech fallback, 25-min Chapter 1 timer (`SHIFT_DURATION_SECONDS = 1500`), and `Routine → Anomalies` solo gate requiring both L1 duties (`TERM-01` + `DOC-01`/`DROP-01`). | `src/client/Controllers/StoryLobbyController.luau`, `src/shared/Constants.luau`, `src/shared/ShiftLogic.luau`, `docs/CHAPTER_1_STORY.md` |
| **Core Gameplay & Security** | Server-authoritative terminals (`TERM-01`), dossier delivery (`DOC-01`/`DROP-01`), two-crossing server-validated relay calibration (`EQ-01`), bio-containment inspection (`MACH-01`), evidence records (`EV-01`/`EV-02`), L2/L3 clearance doors with `-R` lockdown bulkheads preserving central exits, co-op-scaled `OVR-04` override, and guarded `EXIT L3` extraction. Non-self-colliding `MeridianActors` group. | `src/server/Services/TaskService.luau`, `src/server/Services/AccessSurveillanceService.luau`, `src/server/Services/ActorCollision.luau` |
| **CCTV (`04 WATCH`)** | Interactive 8-camera surveillance system with live feeds, pan, camera loop, and Mr. Crane spotting/ping (`MR_CRANE_SPOT_RANGE = 40`). Rebuilt `04 WATCH` console fixtures with `0px` Swiss-grid framing. | `src/client/Controllers/CctvController.luau`, `src/server/Services/WatchFixtures.luau`, `src/server/Services/WatchGeometry.luau` |
| **AI Antagonist (Mr. Crane)** | Grounded R6 suit rig (`MrCrane`) with `420 ms` strike windup, sight/range/target recheck at contact, recovery/reacquisition loop, and Level 07 safe-zone confinement. | `src/server/Services/EnemyAIService.luau`, `src/server/Services/CharacterRigBuilder.luau`, `src/shared/CharacterProfiles.luau` |
| **Audio & Spatial Voice** | Bus hierarchy (`Master → UI / SFX / Ambience → AmbienceDuck`), fluorescent grid hum & server bank bed, dry mechanical clicks with pitch jitter, on-demand spatial voice graphs (3/s, 6/min cap), unique `voiceId` assignments across cast, and fallback chimes. | `src/client/Controllers/SoundManager.luau`, `src/client/Controllers/AudioController.luau`, `src/client/Controllers/NpcVoiceController.luau`, `src/shared/NpcVoiceProfiles.luau` |
| **Animation & Cast** | Unified client pose controller (`NpcAnimatorClient.luau`) driving posture/gesture intent, blinking, breathing, sitting, typing, gait, ankle floor-clearance fix, and approximate speaking motion across 10 speaking NPCs with rotating non-repeating `altLines`. | `src/client/Controllers/NpcAnimatorClient.luau`, `src/server/Services/NpcAnimator.luau`, `src/server/Services/NpcService.luau` |
| **Clinical Death & Spectate** | Hidden void auto-respawn isolation `(0, -140, 0)` with `DeadIsolated = true`, 6.5 s clinical death film (`#0A0F12`, `0px` corners, `1px` hairline, blur/grade/muffle, Reduced Motion respected), teammate spectate scaffolding, full teardown on `ReturnToLobby` / `Victory`. | `src/client/Controllers/DeathSpectateController.luau`, `src/server/Services/PlayerStateService.luau`, `docs/GAMEPLAY_TEST_RESULTS.md` |
| **Admin Console & QA Suite** | Borderless Swiss-grid Admin Panel (`AdminPanelController.luau`) + server validation/audit (`AdminService.luau`). Toolchain: StyLua `0` diffs, Selene `0/0`, `luau-lsp` `0` errors, `12/12` local Lune tests, `10/10` `CabZone` tests, `17/17` Studio `RunUnitTest`, Rojo build verified. | `src/client/Controllers/AdminPanelController.luau`, `src/server/Services/AdminService.luau`, `src/tests/` |

---

## Section 2: Left for 100% Playability

Exact blockers and unverified QA gaps separating current alpha (`fb42cb5`) from a ship-ready Chapter 1:

### A. Critical Technical / Build Blockers
1. **`EditableMesh` memory leak in `src/client/HeroAssets.client.luau` (High):**
   - `bake()` (lines 27–70) allocates an `EditableMesh` via `AssetService:CreateEditableMesh()` and passes it to `AssetService:CreateMeshPartAsync(Content.fromObject(mesh), ...)`, but **never calls `mesh:Destroy()`** before returning `template`.
   - **8 live `EditableMesh` instances** remain pinned simultaneously (`Index06Mesh` line 78, `M06Mesh` line 119, plus 6 kits via `bake()` at line 292: `SwivelMesh`, `GrilleMesh`, `FilingMesh`, `GateTrimMesh`, `CouchMesh`, `CryoMesh`), triggering Studio's `"Failed to create empty EditableMesh that was requested due to reaching memory budget limits."` warning (and causing fallback warnings on lower-memory devices).
   - **Fix (Codex):** Call `mesh:Destroy()` immediately after `CreateMeshPartAsync` succeeds (or publish static `MeshPart` assets for mobile headroom).
2. **Official Place Rebuild (`AFTERSHIFT_InternalAlpha.rbxl`) (High):**
   - `fb42cb5` commits Neon's `DeathSpectateController`, `StoryData`, `ShiftService`, `TaskService`, `PlayerStateService`, `LiftController`, and `SoundManager`, while Codex's local `AFTERSHIFT_InternalAlpha.rbxl` + `HeroAssets` edits remain uncommitted.
   - **Action:** Reconcile Codex's worktree edits, fix `mesh:Destroy()`, run `.\scripts\check.ps1`, then `python src/art/export.py` (and `python src/art/export.py --check`).
3. **Unexplained `rbxassetid://203785492` Warning (Low-Medium):**
   - Studio logs 3× `Asset type does not match requested type` with no match in `src/`. Likely embedded in base place geometry or a Studio default asset; strip during rebuild audit.
4. **Post-Return `WalkSpeed = 12` Timing Glitch (Low):**
   - Immediately after `ReturnToLobby` from death, `WalkSpeed` sampled `12` instead of `LobbyWalkSpeed` (`16`) due to `PlayerStateService` sync order. Confirm and clamp on `releaseCharacter()`.

### B. Unverified Core Playability & Co-op Matrix
5. **Uninterrupted 20–30 min Manual Playthrough (High):**
   - No human has yet completed a single uninterrupted run touching *every* interactive beat (`Intake Film → Arrival Speech → ClockIn → TERM-01 → DOC-01/DROP-01 → CARD-L2 → EQ-01 → MACH-01 → EV-01 → EV-02 → Level 07 visual inspection → CARD-L3 → CCTV-04 → OVR-04 → LIFT / 06 Victory`).
   - Check the narrow **Assay record (`EV-02`) cabinet approach** where pathfinding may clip or stall beside the sample table.
   - Verify first-time player lethality/fairness of Mr. Crane's pursuit and `EQ-01` timing calibration without dev familiarity.
6. **2–4 Human Client Co-op Verification (High):**
   - Existing Duo test ended at `ClockIn`. Still unverified: **3–4 concurrent humans**, live teammate spectate cycling (`A`/`D`, `L1`/`R1`, touch), dynamic spectate auto-switch on teammate death/escape, multi-human `OVR-04` override confirmations + disconnect auto-recheck, simultaneous extraction, private party codes, reconnects, and high-latency behavior.
7. **Encounter 2 (`CCTV-04`) Synergy Hook (Medium):**
   - Wire `ShiftService.emitEncounterCue(StoryData.ENCOUNTERS.SurveillanceAnomaly, operator)` when an operator switches onto a camera currently seeing Mr. Crane (`PROCTOR-06`) or an unlogged corridor movement.

### C. Device, Accessibility & Publishing Pipeline
8. **Touch, Gamepad & Narrow-Screen Matrix (Medium-High):**
   - Verify touch button hit targets & safe areas across `StoryLobbyController`, `HudController` (terminal/relay modals), `CctvController`, and `DeathSpectateController` (spectate arrows + `ATRIUM`).
   - Verify gamepad focus traversal (`GuiService.SelectedObject` / `L1`/`R1`), narrow caption wrapping, and `GuiService.ReducedMotionEnabled` visually on device emulator / hardware.
9. **Sustained Mobile / Low-End Profiling & Audio QA (Medium):**
   - Current FPS samples (`60 FPS`, `17.9 ms p95`) are short desktop snapshots. Need sustained 10–15 min profiling with Annex 06 lights + 8 cameras + `HeroAssets` + TTS active. Assess perceived voice clarity & lip-motion timing by ear.
10. **Live Roblox Publishing Services (Release Gate):**
    - `Constants.LOBBY_PLACE_ID` and `Constants.STORY_PLACE_ID` are still `0`. Verify `TeleportAsync` reserved-server handoff, cross-server `DataStoreService` persistence, and production `AudioTextToSpeech` quotas in a private test universe before public release.

---

## Section 3: Left to Feel Truly Like *Severance*

Research benchmark: *Severance* fuses **Swiss International Typographic Style** (strict grid, mathematical alignment, zero decorative radii, restrained sans-serif + tabular mono), **Dieter Rams / Braun industrial functionalism** (Vitsœ modular grids, recessed dials, "as little design as possible" weaponized into cold utility), **Eero Saarinen / Bell Works monumental negative space** (symmetrical white/pale corridors that feel serene yet subtly labyrinthine), and **secular corporate hagiography** (Kier Eagan oil portraits, handbook scripture, uncanny employee perks).

Here are the highest-leverage, codebase-specific polish actions:

### 1. Typography & Swiss Corporate Grid Discipline
- **Remove the last rounded corners in `src/client/Controllers/HudController.luau`:**
  - `HudController.luau` is the **only** client controller still calling `Instance.new("UICorner")` (9 occurrences: `crosshair` line 659 `2px`, `sprintBtn` line 998 `6px`, `crouchBtn` line 1014 `6px`, `tModal` line 1047 `6px`, `submitBtn` line 1110 `4px`, `cancelBtn` line 1138 `4px`, `rModal` line 1153 `6px`, `calibrateBtn` line 1216 `4px`, `abortRepairBtn` line 1229 `4px`).
  - Meanwhile, `DeathSpectateController`, `CctvController`, `AdminPanelController`, and `StoryLobbyController` already use **`0px` sharp corners + `1px` hairlines**. Unifying `HudController` to `0px` immediately snaps the entire game onto one austere Swiss corporate grid.
- **Add ruled grid lines & tabular alignment on diegetic forms:**
  - Give `TERM-01` (`tModal`) and `EQ-01` (`rModal`) crisp `#182831`/`#87FFE3` `1px` cell dividers, form revision codes (e.g., `FORM M-06-419B · REV. 4`), and right-aligned tabular numbers (`Enum.Font.Code`) instead of generic centered modal layouts.
- **Introduce a unified `MeridianType` token module** so fonts (`Gotham` / `GothamMedium` / `GothamBold` + `Code`), letter-tracking (`0.14em` caps headers), and line-heights stay mathematically identical across HUD, CCTV, lobby, and in-world `SurfaceGui` signs. *(Note: consider replacing `Enum.Font.Gotham` selectively with `BuilderSans` or `FontFace` bold/light contrast where crisp Swiss neo-grotesque weight hierarchy helps legibility.)*

### 2. Lighting, Architecture & Negative Space
- **Amplify sterile-vs-uncanny contrast on Annex 06:**
  - *Severance*'s hallways look *pleasantly bright and impeccably clean*, which makes a single flickering troffer or misplaced shadow terrifying. Avoid pushing Annex 06 into generic dark horror—keep troffer bounce luminous and evenly spaced, and let **negative space** + **long symmetrical sightlines** (central spine vanishing point) carry the dread.
- **Dieter Rams / Braun hardware detailing:**
  - Emphasize matte bone/off-white housings, recessed indicator slits (single amber or mint LED, never rainbow neon), knurled dials, and hairline panel seams on `Timekeeper`, `OVR-04`, and `CCTV-04`.
- **Add subtle architectural disorientation cues:**
  - Matching floor-tile grid rhythm leading into `01 INDEX` / `02 AUDIT` / `03 ASSAY` / `04 WATCH`, numbered ceiling plenum tiles, and identical wall sconces that make returning down the spine feel slightly uncanny when an `AftershiftAnomalyProp` shifts by 2–3 inches.

### 3. Uncanny Audio Restraint
- **Bind `SoundManager.bindButton(btn)` consistently** across `CctvController`, `AdminPanelController`, `StoryLobbyController`, and `HudController` so every UI press has a dry, close-mic IBM Model M / Braun switch click rather than silent clicks or inconsistent feedback.
- **Enforce "silence as pressure":**
  - Drop fluorescent hum pitch subtly (or cut ballast completely for 2–4 seconds) right before `enc_01_peripheral` / `enc_03_first_contact`—let **Mr. Crane's slow, unhurried dress-shoe footsteps on tile** own the room instead of loud sting chords.
- **Elevators & department thresholds:**
  - Add a warm, overly polite two-note marimba/bell chime when entering lifts or finishing tasks (making Meridian sound like a spa while trapping people inside), contrasted against cold relay clunks during Protocol 06-Omega lockdown.

### 4. Corporate Rituals & Perks (Meridian Equivalents)
*Severance* achieves its signature tonal dissonance through infantilizing corporate rewards paired with absolute surveillance. Add **non-blocking environmental props / micro-interactions** (zero bloat to core loop):
- **The Founder's Tenets Plaque / Bust alcove** (Meridian's Kier Eagan / Perpetuity Wing equivalent): We already reference *"The Founder's Nine Tenets"* in `StoryData.luau:230` and `CHAPTER_1_STORY.md:13`. Placing a framed portrait/plaque wall or bronze wall relief with 3–4 absurdly serene tenets in the Atrium & Annex spine makes the mythology *physical*.
- **Meridian "Wellness / Incentive" Ritual Props:**
  - **Tea & Mineral Lozenge Tray** (*Melon Bar / Waffle Party* equivalent): A pristine walnut credenza in `02 AUDIT` or Atrium with tiny numbered porcelain cups and a laminated note: *"COMPLIMENTARY REFRESHMENT — ONE (1) UNIT PER QUARTER."*
  - **The "Quiet Appreciation" Turntable / Chime Kiosk** (*Music Dance Experience* equivalent): A minimalist Dieter Rams-style deck in `01 INDEX` or lounge with a printed checklist of approved moods (*"Serene"*, *"Reflective"*, *"Compliant"*).
  - **Framed "Associate of the Cycle" Portrait Wall:** Empty/identical silhouette frames bearing `M-0601` through `M-0604` with dates logged *419 days before Shift 01*, reinforcing the loop horror visually without text dumps.

### 5. Character Stillness & Weaponized Politeness
- **Dial back fidgeting on corporate staff:** Director Thorne and Mr. Crane are scariest when **eerily still**—hands folded or resting neatly at their sides, eye contact held slightly too long, measured head turns rather than frantic animation.
- **Polite bureaucratic failure feedback:** Replace any exclamation-mark urgency left in `TaskService.luau:567` (`"CALIBRATION FAULT — FLOOR SECURITY HEARD THAT!"`) and `AccessSurveillanceService.luau:905` (`"MR. CRANE SPOTTED ON %s (%s)!"`) with ice-cold corporate phrasing: `"CALIBRATION VARIANCE LOGGED. FLOOR SECURITY NOTIFIED."` and `"PROCTOR-06 OBSERVED — %s (%s)."` *(Punctuation restraint is half of the *Severance* voice!)*

---

## Section 4: 15+ Corporate Floor Directory — Meridian Biotech

Cleanly maps **Meridian Biotech's 15-floor corporate hierarchy** across our **3 playable tiers** plus **lore-consistent restricted directory levels** for elevator plates, lobby directory boards, terminal BIOS screens, and future chapters.

> **Directory Convention:** Levels use two-digit padded Swiss notation (`FL 01`–`FL 15`, descending subterranean numbering below the Surface Atrium mirroring Annex 06 → Recall 07). **Only 3 tiers are physically playable in Chapter 1.**

| Code | Designation | Depth / Zone | Status | Playable / Lore Role |
| --- | --- | --- | --- | --- |
| **FL 01** | **Public Recruitment Atrium & Lobby** | Surface (`Z > 100`) | **PLAYABLE** | Glass facade, Intake Desk (Clara Vance), Officer Rook, 24 s Intake Film, `1P`–`4P` elevator bays. |
| **FL 02** | **Executive Reception & Donor Relations** | Upper Tower | Directory / BIOS Only | Surface corporate veneer; press tours, investor briefings, sanitized PR brochures. |
| **FL 03** | **Human Continuity & Legal Waivers** | Upper Tower | Directory / BIOS Only | Outside-Self consent filings, nondisclosure covenants, resignation review board (auto-denials). |
| **FL 04** | **Architectural Facilities & Hospitality** | Mid / Grade | Directory / BIOS Only | Catering ("Quarterly Lozenge Service"), uniform tailoring, walnut/tile procurement, lighting spec. |
| **FL 05** | **Threshold Transit & Medical Screening** | Sub-Grade Transition | Directory / BIOS Only | Pre-partition orientation clinic, elevator chime calibration, badge issuance hub. |
| **FL 06** | **Annex 06 — Continuity Partition Division** | Subterranean (`Y ≈ 1.1`) | **PLAYABLE** | **Primary Chapter 1 floor.** Contains `01 INDEX`, `02 AUDIT`, `03 ASSAY`, `04 WATCH`, Timekeeper, Mr. Crane (`PROCTOR-06`), and North `LIFT / 06`. |
| **FL 07** | **Level 07 — Recall Ward** | Subterranean (`Y ≈ -20`) | **PLAYABLE** | **Secondary Chapter 1 floor.** Tape banks (`S-0589` / `S-0594` backup archives), observation benches, safe refuge from Mr. Crane. |
| **FL 08** | **Optical & Acoustic Calibration** | Deep Restricted | Directory / BIOS Only | Troffer ballast tuning, room-tone acoustics, camera optics workshop, badge reader maintenance. |
| **FL 09** | **Reconditioning Suite (Wellness & Compliance)** | Deep Restricted | Referenced in Dialogue | Mentioned by Thorne & Hollis (`StoryData.luau:86, 222`). Disciplinary read-back rooms where partition drift is corrected. |
| **FL 10** | **Foundational Archives (The Perpetuity Vault)** | Deep Restricted | Directory / BIOS Only | Original Founder notebooks, *"Nine Tenets"* master plates, pre-Meridian experimental logs. |
| **FL 11** | **Biometric Ledger & Attendance Core** | Deep Restricted | Directory / BIOS Only | Source of the `419 days ago` discrepancy; automated memo generator & `PROCTOR-06` protocol BIOS. |
| **FL 12** | **Behavioral Habituation Wing** | Deep Restricted | Directory / BIOS Only | Controlled domestic mockups used to test whether Work-Selves retain Outside-Self habits or preferences. |
| **FL 13** | **Cognitive Synthesis & Split-Index Lab** | Deep Restricted | Directory / BIOS Only | Next-gen partitioning prototypes; origin of the "anomalous clusters" employees refine in `01 INDEX`. |
| **FL 14** | **Cold Storage & Retired Associates** | Deep Restricted | Directory / BIOS Only | Decommissioned `M-0xxx` hardware, uncollected Outside-Self belongings, sealed resignation dossiers. |
| **FL 15** | **Sub-Basement Telemetry & Override Core** | Deepest Restricted | Directory / BIOS Only | Physical failsafe relays beneath `OVR-04`, emergency power bus, and off-grid black-box ledger uplink. |

*(Optional bonus directory slot for elevator plaques: **`FL B0 — External Grounds / Service Culvert`** — unlabelled maintenance freight exit for future escape chapters.)*

---

## Section 5: Mr. Crane vs. `PROCTOR-06` Consistency Audit Table

**Canonical Lore (`src/shared/StoryData.luau:8-10`, `docs/CHAPTER_1_STORY.md:15-17`):**
- **Mr. Crane** (Malcolm Crane) = the **human Head of Floor Security** on Annex 06 (grounded R6 suit rig `MrCrane`).
- **`PROCTOR-06`** = Meridian's **Protocol 06-Omega containment designation** logged on terminals, automated memos, and incident reports when Mr. Crane assumes recalibration authority.
- **Not canonical:** `"The Proctor"` (old Phase 3 R15 sci-fi monster name) and uncontextualized `"PROCTOR"` labels used in player/admin-facing UI or comments.

### A. Every `src/` Reference (Exact File + Line Audit)

| File | Line(s) | Exact Hit / Snippet | Status | Recommended Cleanup Action (Wave 2) |
| --- | --- | --- | --- | --- |
| `src/shared/StoryData.luau` | 8–10 | Canon header comment defining `Mr. Crane` & `PROCTOR-06` | ✅ **Canonical** | Keep as single source of truth. |
| `src/shared/StoryData.luau` | 58, 78, 114, 117, 188, 222, 256, 268, 301, 349, 397–398 | Dialogue & incident copy cleanly distinguishing **Mr. Crane** (person) and **`PROCTOR-06`** / **Floor Security** (designation/role) | ✅ **Canonical** | No change needed. |
| `src/shared/CharacterProfiles.luau` | 52, 62 | `Mr. Crane, Head of Floor Security` / `promptName = "Mr. Crane"` | ✅ **Canonical** | No change needed. |
| `src/shared/NpcVoiceProfiles.luau` | 39, 167–168 | `voiceId = "3"` comment + `["Mr. Crane"]` / `["Malcolm Crane"]` lookup | ✅ **Canonical** | No change needed. |
| `src/shared/ShiftLogic.luau` | 277 | `"FLOOR SECURITY (PROCTOR-06): Proceed to 04 WATCH to verify lockdown seal."` | ✅ **Canonical** | No change needed. |
| `src/shared/Constants.luau` | **125** | `ProctorSummonThreshold = 75,` | ⚠️ **Stray Identifier** | Rename to `SecurityAlertThreshold` (or `CraneAlertThreshold`) atomically with `PlayerStateService.luau:163`. |
| `src/shared/AdminConfig.luau` | **43, 94** | `proctorFrozen: boolean`, `ToggleProctorFreeze = 50` | ⚠️ **Legacy Identifier** | Rename to `securityFrozen` / `ToggleSecurityFreeze` (with optional backward alias only if needed). |
| `src/client/Controllers/DeathSpectateController.luau` | 7 | Comment: `Mr. Crane (PROCTOR-06)` | ✅ **Canonical** | No change needed. |
| `src/client/Controllers/NpcVoiceController.luau` | 398–400 | `Mr. Crane` / `malcolm crane` / `workspace:FindFirstChild("MrCrane")` | ✅ **Canonical** | No change needed. |
| `src/client/Controllers/AdminPanelController.luau` | **58, 275, 278, 282–284, 625, 627, 632** | UI text: `PROCTOR: %s`, `FREEZE PROCTOR AI`, `UNFREEZE PROCTOR AI`, plus `proctorFreezeBtn` / `snap.proctorFrozen` / `ToggleProctorFreeze` | ⚠️ **Stray UI Copy & ID** | Change visible UI text to **`PROCTOR-06: %s`** and **`FREEZE MR. CRANE AI`** / **`UNFREEZE MR. CRANE AI`**. Update internal identifiers together with `AdminConfig` + `AdminService`. |
| `src/client/Controllers/NpcAnimatorClient.luau` | 56, 176 (`MrCrane`) | `enforcer = model.Name == "MrCrane"` | ✅ **Canonical** | Keep. |
| `src/client/Controllers/NpcAnimatorClient.luau` | **55, 104, 117, 176** | `monster = model.Name == "TheProctor"`, `"ProctorPursue"`, `"ProctorAttack"` | ⚠️ **Stray / Legacy** | Rename postures/gestures to `"SecurityPursue"` / `"SecurityAttack"` (atomic with `EnemyAIService`). Delete `TheProctor` branch once `buildProctorR15` is retired. |
| `src/server/Services/AccessSurveillanceService.luau` | 87, 897–905 | `MR_CRANE_SPOT_RANGE`, `MrCrane`, `"MR. CRANE SPOTTED ON %s (%s)!"` | ✅ **Canonical** (tone polish optional) | Lore-accurate; optionally soften `!` to `"PROCTOR-06 OBSERVED — %s (%s)."` for *Severance* restraint. |
| `src/server/Services/HorrorService.luau` | 30 | `"> FLOOR SECURITY\n  MR. CRANE IS IN\n  THE CORRIDOR"` | ✅ **Canonical** | No change needed. |
| `src/server/Services/ShiftService.luau` | 770 | `killerName = "Mr. Crane (PROCTOR-06)"` | ✅ **Canonical** | No change needed. |
| `src/server/Services/TaskService.luau` | 520, 567 | `"REFINEMENT ERROR — FLOOR SECURITY NOTIFIED"` / `"CALIBRATION FAULT — FLOOR SECURITY HEARD THAT!"` | ✅ **Canonical** (tone polish optional) | Drop `!` on line 567 (`"CALIBRATION VARIANCE LOGGED — FLOOR SECURITY NOTIFIED."`). |
| `src/server/Services/ActorCollision.luau` | **2** | `-- The Proctor attacks through range/visibility checks, never physical contact.` | ⚠️ **Stray Comment** | Update comment to `Mr. Crane (PROCTOR-06)`. |
| `src/server/Services/AdminService.luau` | **253, 328, 509, 512–513, 642–643** | `proctorFrozen`, `ToggleProctorFreeze`, `"ProctorFreeze"`, `"Proctor AI frozen"`, `verb == "proctor"` | ⚠️ **Stray Copy & ID** | Update user-facing strings to `"Mr. Crane (PROCTOR-06) AI frozen/active"`; add `verb == "crane"` alias (optionally keeping `"proctor"`). |
| `src/server/Services/CharacterRigBuilder.luau` | 476–479 | `buildSecurityEnforcerR6` / `"Mr. Crane"` / `built.model.Name = "MrCrane"` | ✅ **Canonical** | Keep. |
| `src/server/Services/CharacterRigBuilder.luau` | **46, 486–487, 498** | `export type BuiltProctor`, `-- Original Tall Retro-Corporate Horror R15 Model for THE PROCTOR`, `buildProctorR15`, `model.Name = "TheProctor"` | ❌ **Dead / Legacy Rig** | Unused by active gameplay; mark deprecated or archive/remove in Wave 2 so no agent re-spawns the old R15 sci-fi monster by mistake. |
| `src/server/Services/EnemyAIService.luau` | 127–128 | `speaker = "Mr. Crane"`, `role = "Floor Security"` | ✅ **Canonical** | Keep. |
| `src/server/Services/EnemyAIService.luau` | **293, 297, 361, 492** | `"ProctorPursue"`, `"ProctorPatrol"`, `workspace:SetAttribute("ProctorPhase", phase)`, `"ProctorAttack"` | ⚠️ **Stray IDs (High Confusion)** | Rename animations to `SecurityPatrol`/`SecurityPursue`/`SecurityAttack`. **`ProctorPhase`** especially misleads readers because it tracks the **shift phase**, not Mr. Crane—rename to `ShiftPhase` atomically with `AftershiftIntegrated_Test.luau:111` (and any external test harnesses). |
| `src/server/Services/GreyboxHarness.luau` | **361** | `-- Patrol Nodes for The Proctor` | ⚠️ **Stray Comment** | Update comment to `-- Patrol Nodes for Mr. Crane (PROCTOR-06)`. |
| `src/server/Services/PlayerStateService.luau` | **163** | `Constants.SUSPICION.ProctorSummonThreshold` | ⚠️ **Stray Identifier** | Update alongside `Constants.luau:125`. |
| `src/tests/cases/AftershiftIntegrated_Test.luau` | 110, 116, 121–130 | `"only active encounters have one R6 Mr. Crane"`, `MrCrane` checks | ✅ **Canonical** | Keep. |
| `src/tests/cases/AftershiftIntegrated_Test.luau` | **111** | `workspace:GetAttribute("ProctorPhase")` | ⚠️ **Coupled to Stray Attr** | Update alongside `EnemyAIService.luau:361` if renamed to `ShiftPhase`. |

### B. Secondary Stray References in `docs/` (Quick Hygiene)
These are historical/living doc mentions worth updating during the Wave 2 cleanup pass:
- `docs/GAMEPLAY_CONTRACT.md:40` — `"Patrol waypoints for The Proctor AI."` → `"Mr. Crane (PROCTOR-06) AI."`
- `docs/INTERNAL_ALPHA.md:10, 18, 19` — Still references `"The Proctor retains its separate R15 rig"` (superseded by R6 `MrCrane` in `AftershiftIntegrated_Test.luau:110–130`).
- `docs/PROJECT_SUMMARY.md:49, 64, 82, 103` — Historical snapshot describing `"The Proctor"`; add a clarifying note pointing to `CHAPTER_1_STORY.md` canon.
- `docs/INTEGRATION_STATUS.md:25, 27, 29–31` — Already tagged as historical report; leave intact or note R15 rig retired.
- `docs/CHAPTER_1_STORY.md:17` — Parenthetical `("The Proctor")` is acceptable if kept strictly to explain the legacy nickname.

---

## Wave 2 Priority Checklist (Recommended Order)
1. **Codex:** Add `CreateDataModelContentAsync` + `mesh:Destroy()` in `src/client/HeroAssets.client.luau` (resolves `EditableMesh` memory budget limit), clear `03 ASSAY` `Storage 113`, commit hero assets, run `.\scripts\check.ps1` + `python src/art/export.py` to rebuild `AFTERSHIFT_InternalAlpha.rbxl`.
2. **Polish / Cleanup (DONE in Neon Medium Swarm on top of `b25bd68`):**
   - `0` `UICorner` instances verified across all **11** `Aftershift*` `ScreenGui`s; `0` visible buttons `< 40px` (incl. `CctvController` `EnhanceButton`/`ExitButton` bumped `32px -> 42px`, `StoryLobbyController` `Ready`/`Leave` bumped to `40px`).
   - Added free base **Inspection Torch** (`F` / `DPadUp` / mobile) + 6 non-P2W cosmetic skins (`range=54, angle=46, brightness=2.4` identical across skins).
   - Added server-authoritative **`MonetizationService`** + sharp `0px` **HR Requisition** (`B`) panel (Meridian Scrip, 1-per-shift `Continuity Reinstatement`, `Post-Mortem Oversight`, `Protocol Variants`, `HR Gift Slip`, Studio mock mode).
   - Added **`HandbookController`** (`H`) with **9 Founder Tenets**, **15-Floor Directory** (`FL 01`–`FL 15`, 3 playable), and live-synced **Incident Archive**.
   - Added dynamic runtime **Level 07 Recall prompts** (`6/6`: `TAPE / 01–04` + `Observation Bench 01–02`) with `+35/+25/+50 SCR` bonus stipends & `HandbookSync`.
   - Expanded **`HorrorService`** (`PowerOutageActive`, `PV-01`/`PV-04`, uncanny PA reminders, Mr. Crane proximity cues) & **`DisruptionService`** (outside-world memory flashes, contradictory directives, chronometer slips, `PV-03`).
   - Expanded **`NpcService`** phase-reactive coworker micro-banter and replaced legacy exclamation-mark copy (`TaskService`).
   - **Live Audio QA (23/23 PASS):** Verified all 23 `SoundManager` sounds + 3 ambience loops (`0` broken ContentIds, `0` fallbacks), `Died` (`uuhhh.mp3`) suppression across live death/respawn, and spatial `AudioTextToSpeech -> AudioReverb -> AudioEmitter` + `AmbienceDuck` (`0.35 -> 1.00`); see `docs/AUDIO_TEST_RESULTS.md`.
   - **Verified:** `.\scripts\check.ps1` (`20/20` Lune tests, `0` StyLua/Selene/Luau errors, Rojo build `1,108,413` bytes), `python src/art/export.py --check` (`20/20` contract categories, `3,196` descendants, `27` static prompts), Studio `RunUnitTest` (`30/30` passed).
3. **Identifier Hygiene (Atomic Rename, Future PR):** Rename `ProctorSummonThreshold` → `SecurityAlertThreshold`, `ProctorPhase` → `ShiftPhase`, and `ProctorPatrol`/`ProctorPursue`/`ProctorAttack` → `Security*`; retire or archive unused `buildProctorR15` (`TheProctor`).
4. **QA Gate:** Full 20–30 min human solo run (checking Assay cabinet path & Level 07 visuals) → 2–4P co-op test (including live `Continuity Reinstatement` revive while a teammate survives, spectating, `OVR-04`, disconnect recheck) → touch/gamepad/mobile profiling → `LOBBY_PLACE_ID` / `STORY_PLACE_ID` live test.
