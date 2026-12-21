# AFTERSHIFT — Cross-Agent Handoff (Neon → Helium & Codex)

**From:** Gemini Neon (Lead Gameplay & Narrative Director)  
**Branch:** `feature/aftershift-alpha`  
**Worktree:** `C:\RobloxProjects\.local\worktree-integrated`

---

## 1. Handoff to Helium (AI, Encounters & Jumpscare Director)

### Integration Hooks Ready to Consume
1. **Canonical Designation:**
   - **Mr. Crane** = human Head of Floor Security (`security_enforcer`).
   - **`PROCTOR-06`** = Protocol 06-Omega containment designation logged on terminals, memos, and incident notices.
2. **Capture Death Hook (already wired in `EnemyAIService.strike()`):**
   - Fatal strikes call `PlayerStateService.triggerCaptureDeath(player, attacker)` before applying lethal damage so `DeathSpectateController` receives `killerPos` & `killerLook` and fires the 6.5 s clinical death film server-authoritatively.
   - Do **not** trigger death cinematics from client state. Keep all capture calls server-side via `PlayerStateService.triggerCaptureDeath`.
3. **Encounter Staging Contract (`Remotes.EncounterCue` & `ShiftService.emitEncounterCue`):**
   - Definitions live in `StoryData.ENCOUNTERS` (`PeripheralDisturbance`, `SurveillanceAnomaly`, `FirstDirectScare`, `ActivePursuit`, `Capture`).
   - Server API:
     ```lua
     ShiftService.emitEncounterCue({
         encounterId = enc.id,
         stage = enc.stage,
         kind = enc.kind,
         headline = enc.headline,
         detail = enc.detail,
         origin = { x, y, z },
         duration = enc.duration,
     }, targetPlayer?) -- omit targetPlayer to broadcast to active Story players only
     ```
   - `EncounterCue` is already registered in `Constants.REMOTES` and `Remotes.luau` (`25` remotes total).
   - Requirements for Helium triggers: avoid full-screen random images, honor `GuiService.ReducedMotionEnabled`, enforce per-player anti-repeat cooldowns, and ensure dead/isolated players (`not rec.alive` or `DeadIsolated == true`) never trigger encounters.
4. **NPC Navigation:**
   - Neon only added `rec.alive` gating and non-repeating `altLines` dialogue rotation in `NpcService.luau`. Your waypoint/movement loop is completely untouched.

---

## 2. Handoff to Codex (Environment, Lighting, CCTV & Final Build Owner)

### Files Untouched by Gemini Neon
All Codex-owned and uncommitted files were strictly left alone:
- `AFTERSHIFT_InternalAlpha.rbxl`
- `src/art/*` (`hero_study.py`, `bake_hero.py`, etc.)
- `src/client/HeroAssets.client.luau`, `src/client/Index06Mesh.luau`, `src/client/M06Mesh.luau`
- `src/client/Controllers/CctvController.luau`
- `src/server/Services/WatchFixtures.luau`, `src/server/Services/WatchGeometry.luau`
- `docs/PROJECT_SUMMARY.md`, `wally.lock`

### Action Items for Codex
1. **Rebuild Official Place After Committing Hero-Mesh Work:**
   - Once your local `AFTERSHIFT_InternalAlpha.rbxl` / `src/art` edits are reconciled and committed, run:
     ```powershell
     .\scripts\check.ps1
     python src/art/export.py
     ```
   - This bakes Neon's new `DeathSpectateController`, updated `StoryData`, `ShiftService`, `TaskService`, `PlayerStateService`, `ShiftLogic`, `NpcService`, `LiftController`, `AccessSurveillanceService`, and `SoundManager`/`AudioController` cleanly into `AFTERSHIFT_InternalAlpha.rbxl`.
2. **Studio Diagnostic to Investigate (`EditableMesh` Memory Limit):**
   - During Studio Play mode on this commit, Output logged:
     > `Failed to create empty EditableMesh that was requested due to reaching memory budget limits.`
   - Likely caused by uncommitted `HeroAssets.client.luau` / `Index06Mesh.luau` / `M06Mesh.luau` creating multiple live `EditableMesh` instances simultaneously. Consider pooling/freezing or converting hero meshes to static MeshParts/published assets if memory headroom is tight on mobile.
3. **Optional `04 WATCH` CCTV Synergy (Encounter 2):**
   - When ready, wire `ShiftService.emitEncounterCue(StoryData.ENCOUNTERS.SurveillanceAnomaly, operator)` when an operator switches onto a camera containing unlogged movement / **Mr. Crane (`PROCTOR-06`)**.
4. **Audio Integration Follow-Up:**
   - `src/client/Controllers/SoundManager.luau` and updated `src/client/Controllers/AudioController.luau` are included cleanly in this changeset so `DeathSpectateController` and `StoryLobbyController` compile with zero missing dependencies. Once your UI files settle, `SoundManager.bindButton(btn)` can be wired onto `CctvController`, `AdminPanelController`, and `StoryLobbyController` buttons.

---

## 3. Verified Diagnostics & Exact Codex Fix Specs (Helium Sub-Agent 2)

All findings below are verified against `C:\RobloxProjects\.local\worktree-integrated` (`feature/aftershift-alpha`, base `fb42cb5`). Unowned Codex files were **not** modified.

### 3.1 `rbxassetid://203785492` Warning Trace
- **Lune scan of `AFTERSHIFT_InternalAlpha.rbxl`:**
  - Scanned **3,316 instances** across 26 asset/source properties (`SoundId`, `Texture`, `TextureId`, `TextureID`, `MeshId`, `AnimationId`, `ShirtTemplate`, `PantsTemplate`, `Graphic`, `Image`, `Source`, skybox/moon/sun/cursor/hover/pressed/PBR maps) and all `Instance` attributes.
  - Matches for `203785492`: **0**.
  - Raw binary match for `"203785492"`: **`false`**.
  - Non-script `rbxassetid://` properties in the place: **0**.
  - Asset-referencing instance classes (`Sound`, `MeshPart`, `SpecialMesh`, `Decal`, `Texture`, `Animation`, `Shirt`, `Pants`, `ShirtGraphic`, `Accessory`, `ImageLabel`, `ImageButton`, `Sky`, `SurfaceAppearance`, `VideoFrame`): **0**.
- **`src/` search:** **0** matches for `203785492` (all `rbxassetid://` strings in `src/` live in `SoundManager.luau` and none match `203785492`).
- **Origin & resolution:** External tooling/plugin warning — `rbxassetid://203785492` is a known older **Rojo Studio plugin** asset-type mismatch (`Asset type does not match requested type`). It is **not** caused by AFTERSHIFT place geometry or code. Fix locally by updating the installed Rojo Studio plugin (no project file change required).

### 3.2 `03 ASSAY` Cabinet Approach & `EV-02` Clearance Audit
Measured directly from `.local/annex.json` world-space AABBs (`x > 6, z < 0, y ∈ [0, 10]`, floor 06 only). Compare against **R6 torso width `2.0` studs** (`4.0` with arms), **`EnemyAIService` `AgentRadius = 2.2` (`4.4` stud navmesh diameter)** (`src/server/Services/EnemyAIService.luau:70`), and **`ProximityPrompt.MaxActivationDistance = 10` studs** (`src/server/Services/TaskService.luau:84`).

| Object | X range (studs) | Z range (studs) | Y range (studs) |
|---|---|---|---|
| `Plinth EV-02 230` | `[28.04, 29.96]` | `[-36.20, -33.80]` | `[0.00, 3.19]` |
| `Cryostat 159` | `[17.60, 26.40]` | `[-35.40, -32.60]` | `[0.00, 7.10]` |
| `Assay bench 108` | `[25.00, 33.00]` | `[-31.00, -27.00]` | `[0.00, 5.00]` |
| `Assay bench 106` | `[11.00, 19.00]` | `[-31.00, -27.00]` | `[0.00, 5.00]` |
| `Storage 113` (northernmost east cabinet) | `[34.15, 37.50]` | `[-29.40, -24.60]` | `[0.00, 7.20]` |
| `Storage 110` (southernmost east cabinet) | `[34.15, 37.50]` | `[-14.40, -9.60]` | `[0.00, 7.20]` |
| `Dado 096` (north wall) | `[6.00, 30.00]` | `[-40.26, -39.74]` | `[0.00, 12.00]` |
| `Dado 094` (east wall) | `[38.74, 39.26]` | `[-48.00, 48.00]` | `[0.00, 12.00]` |
| `Gate 246` (`DOOR-03-R`) | `[30.00, 37.00]` | `[-40.16, -39.84]` | `[0.00, 9.10]` |

| Clearance gap | Width (studs) | R6 player (`2.0`) | AI (`AgentRadius = 2.2`, `Ø = 4.4`) |
|---|---:|---|---|
| `Cryostat 159` E (`26.40`) → `Plinth EV-02` W (`28.04`) | **1.64** | **Blocked** | **Blocked** |
| `Cryostat 159` S (`-32.60`) → `Assay bench 106/108` N (`-31.00`) | **1.60** | **Blocked** | **Blocked** |
| `Assay bench 108` E (`33.00`) → `Storage 113` W (`34.15`) | **1.15** | **Blocked** | **Blocked** |
| `Assay bench 109` E (`33.00`) → `Storage 110` W (`34.15`) | **1.15** | **Blocked** | **Blocked** |
| `Plinth EV-02` S (`-33.80`) → `Assay bench 108` N (`-31.00`) | **2.80** | Passable (tight) | **Blocked** |
| `Dado 096` S (`-39.74`) → `Plinth EV-02` N (`-36.20`) | **3.54** | Passable | **Blocked** |
| `Dado 096` S (`-39.74`) → `Cryostat 159` N (`-35.40`) | **4.34** | Passable | **Marginal** (`< 4.4`) |
| `Assay bench 106` E (`19.00`) → `Assay bench 108` W (`25.00`) | **6.00** | Passable | Passable |
| `Assay bench 108` S (`-27.00`) → `Assay bench 109` N (`-13.00`) | **14.00** | Passable | Passable |
| NE corner diag: `Plinth EV-02` `(29.96, -33.80)` → `Storage 113` `(34.15, -29.40)` | **6.08** | Passable | Passable |
| `Plinth EV-02` center `(29, -35)` → `Gate 246` center `(33.5, -40)` | **6.73** | Within prompt `10` | Open until Lockdown |

- **Additional tight adjacencies spotted in `03 ASSAY`:**
  - `Plinth CARD-L3 228` E (`10.96`) → `Assay bench 106` W (`11.00`): **`0.04` studs** (virtually flush).
  - `Calibration 232` E (`11.00`) → `Assay bench 107` W (`11.00`): **`0.00` studs** (touching).
  - Note: `annex.py:366–367` labels `CARD-L2` at `(-10, 29)` with `dept=assay` (physically in `02 AUDIT`) and `CARD-L3` at `(10, -29)` with `dept=watch` (physically in `03 ASSAY`) — intentional cross-department progression, noted here for clarity.
- **Exact Codex Fix Spec (`src/art/annex.py`):**
  1. Remove or relocate the northernmost east-wall cabinet `Storage 113` (`s=1, t=-1, i=3` at `x=36, z=-27`) in `03 ASSAY` — e.g. guard line 123–129 with `if not (s > 0 and t < 0 and i == 3):`. This opens the entire east aisle `Z ∈ [-39.74, -24.40]` (`15.34` studs deep, `5.74` studs east of `Assay bench 108` to `Dado 094` at `38.74` → **> `4.4` stud AI diameter**), giving both players and Mr. Crane a clean route between `Assay bench 108`, `EV-02`, and `Gate 246` even when Lockdown seals `DOOR-03-R`.
  2. Shift `Plinth EV-02` (`annex.py:369`) from `(29, -35)` to `(34, -34.5)` (or keep at `(29, -35)` once `Storage 113` is removed; at `(34, -34.5)` the gap to `Dado 094` is `3.78` studs E, `4.24` studs N, `6.64` studs W to `Cryostat 159`, and `3.5+` studs S to `Assay bench 108`? With `EV-02` at `(34, -35)` the gap to `Cryostat 159` E (`26.40`) is `6.64` studs and to `Assay bench 108` N (`-31.00`) is `2.80` studs).
  3. Rebuild with `python src/art/export.py` after updating `annex.py`.

### 3.3 `OVERSIGHT [F2]` vs CCTV Top-Right Spacing Audit
Both `AftershiftAdminPanel` (`src/client/Controllers/AdminPanelController.luau:367`) and `AftershiftCctvGui` (`src/client/Controllers/CctvController.luau:715`) use `ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets`.

| Element | File & Line | `X` range | `Y` range | Visibility |
|---|---|---|---|---|
| `AdminToggleBtn` (`OVERSIGHT [F2]`) | `AdminPanelController.luau:372–382` | `[W - 130, W - 12]` | **`[12, 38]`** | Hidden while `ViewingCctv == true` or `WatchingFilm == true` (`lines 182–186, 393–402`) |
| `recRow` (`w >= 600`) | `CctvController.luau:1237–1239` | `[W - 275, W - 19]` | **`[22, 38]`** | Only when CCTV active (`ViewingCctv == true`) |
| `utilBar` (`w >= 1080`) | `CctvController.luau:1234–1241` | Docked inside bottom `ControlBar` (`bBar`) | Bottom bar | Only when CCTV active |
| `utilBar` (`600 <= w < 1080`) | `CctvController.luau:1234–1241` | Right-anchored at `W - 14` | **`[45, 87]`** (`42px` tall) | `7px` below `y=38`; `3px` above `rPanel` (`y=90`) |
| `utilBar` (`w < 600`, compact) | `CctvController.luau:1234–1241` | Right-anchored at `W - 14` | **`[114, 156]`** (`42px` tall) | `76px` below `y=38`; `2px` above `rPanel` (`y=158`) |
| `rPanel` (`DepartmentRoster`) | `CctvController.luau:990, 1242` | `[W - 238, W - 14]` | **`y = 90`** (or `158` compact) | Toggled via `TEAM` button |

- **Verdict:** **No live runtime overlap today** because `CctvController.luau:668` sets `localPlayer:SetAttribute("ViewingCctv", true)` on open (cleared at line `513` on close), which causes `AdminPanelController` to hide `OVERSIGHT [F2]`.
- **Optional hardening for Codex (`CctvController.luau:1239–1242`):** If `OVERSIGHT [F2]` is ever allowed to stay visible during CCTV, `recRow` (`y ∈ [22, 38]`, `x ∈ [W - 275, W - 19]`) **would** collide with `AdminToggleBtn` (`y ∈ [12, 38]`, `x ∈ [W - 130, W - 12]`). Fix if needed by shifting `recRow.Position = UDim2.new(1, -275, 0, 44)` (or anchoring `recRow` left of `W - 140`), and adding `+6px` breathing room below `utilBar` for `rPanel` (`y = if compact then 164 else 94`).

### 3.4 `EditableMesh` Memory Budget Diagnosis & Exact Codex Fix Spec
All 13 `src/client/*Mesh.luau` files total **`218,168` bytes** (`213.1 KB`). **8 of the 13** call `bake()` → `AssetService:CreateEditableMesh()` (**`190,741` bytes / `87.4%`** of payload); the other 5 already use `fixedKit()` (plain `Part`s, zero `EditableMesh` cost).

| Module | Bytes | Path in `HeroAssets.client.luau` |
|---|---:|---|
| `M06Mesh.luau` | 74,854 | `bake()` via `cameras()` (line 119) |
| `Index06Mesh.luau` | 42,049 | `bake()` via `desks()` (line 78) |
| `SwivelMesh.luau` | 29,281 | `bake()` via `install()` (line 292) |
| `CryoMesh.luau` | 17,694 | `bake()` via `install()` (line 292) |
| `IntakeMesh.luau` | 10,885 | `fixedKit()` (line 288) |
| `FilingMesh.luau` | 8,459 | `bake()` via `install()` (line 292) |
| `ClockShellMesh.luau` | 7,244 | `fixedKit()` (line 287) |
| `CouchMesh.luau` | 7,239 | `bake()` via `install()` (line 292) |
| `GateTrimMesh.luau` | 6,494 | `bake()` via `install()` (line 292) |
| `LiftTrimMesh.luau` | 6,277 | `fixedKit()` (line 286) |
| `SampleRackMesh.luau` | 6,198 | `fixedKit()` (line 289) |
| `GrilleMesh.luau` | 5,171 | `bake()` via `install()` (line 292) |
| `PhoneTrimMesh.luau` | 2,224 | `fixedKit()` (line 290) |

**Root Causes in `src/client/HeroAssets.client.luau`:**
1. **Primary leak (`lines 29, 60–69`):** `bake()` creates an `EditableMesh` and passes `Content.fromObject(mesh)` directly to `AssetService:CreateMeshPartAsync(...)` **without** baking it to opaque `DataModel` content or calling `mesh:Destroy()`. All **8** mutable `EditableMesh` buffers stay alive simultaneously for the entire client session, tripping Roblox's client `EditableMesh` memory budget.
2. **Error-path leak (`lines 29–59`):** If `AddVertex`/`AddTriangle`/`SetFaceColors` throws mid-loop, the partially constructed `mesh` is never destroyed.
3. **Important API trap:** Do **not** call `mesh:Destroy()` on an `EditableMesh` directly referenced by `CreateMeshPartAsync(Content.fromObject(mesh))` — the `MeshPart` will lose its geometry. You **must** first convert it to opaque static content via `AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))`, pass `staticContent` to `CreateMeshPartAsync`, and **then** call `mesh:Destroy()`.

**Copy-Paste Fix Spec for `bake()` in `src/client/HeroAssets.client.luau` (lines 27–70):**
```lua
local function bake(data: string, scale: number, front: boolean?): MeshPart
	local rows = HttpService:JSONDecode(data)
	local okCreate, meshOrErr = pcall(function()
		return AssetService:CreateEditableMesh()
	end)
	assert(okCreate and meshOrErr, "Editable mesh memory unavailable: " .. tostring(meshOrErr))
	local mesh = meshOrErr :: EditableMesh

	local okBuild, templateOrErr = pcall(function()
		local palette: { [string]: number } = {}
		local batch = 0
		for _, entry in rows[2] do
			local geometry = rows[1][entry[1]]
			local name = entry[2]
			local offset = vector(entry[3])
			if not palette[name] then
				palette[name] = mesh:AddColor(Color3.fromHex(colors[name]), 1)
			end
			local color = palette[name]
			local ids = {}
			for i, v in geometry[1] do
				local point = (vector(v) + offset) * scale
				if front then
					point = Vector3.new(point.X, point.Y, -point.Z)
				end
				ids[i] = mesh:AddVertex(point)
			end
			for _, tri in geometry[2] do
				local face = mesh:AddTriangle(
					ids[tri[1]],
					ids[tri[if front then 3 else 2]],
					ids[tri[if front then 2 else 3]]
				)
				mesh:SetFaceColors(face, { color, color, color })
			end
			batch += #geometry[2]
			if batch > 900 then
				batch = 0
				task.wait()
			end
		end

		-- Convert to opaque DataModel-scoped Content so the mutable EditableMesh can be destroyed immediately.
		local okStatic, result, staticContent = pcall(function()
			return AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
		end)
		if okStatic and result == Enum.CreateContentResult.Success and staticContent then
			local part = AssetService:CreateMeshPartAsync(
				staticContent,
				{ CollisionFidelity = Enum.CollisionFidelity.Box }
			)
			mesh:Destroy()
			return part
		end

		-- Fallback for older Studio builds without CreateDataModelContentAsync (keep mesh alive in this branch).
		return AssetService:CreateMeshPartAsync(
			Content.fromObject(mesh),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
	end)

	if not okBuild then
		pcall(function()
			mesh:Destroy()
		end)
		error(templateOrErr, 0)
	end

	local template = templateOrErr :: MeshPart
	template.Anchored = true
	template.CanTouch = false
	template.CanQuery = false
	template.CanCollide = false
	template.Color = Color3.new(1, 1, 1)
	template.Material = Enum.Material.SmoothPlastic
	-- EditableMesh retains the Blender origin. Do not offset by bounds.
	return template
end
```
- **Long-term mobile optimization:** Publish the three largest meshes (`M06Mesh` 74.9 KB, `Index06Mesh` 42.0 KB, `SwivelMesh` 29.3 KB = **67% of all mesh data**) as static `MeshPart` assets (or move boxy kits like `Grille`, `Filing`, and `GateTrim` to `fixedKit()`), dropping runtime `EditableMesh` usage to near zero.

### 3.5 `ReturnToLobby` WalkSpeed Timing Fix (Applied by Helium Sub-Agent 2)
- Fixed in `src/server/Services/PlayerStateService.luau` (`LobbyService.isPlayerInLobby`, zero circular require):
  - `releaseCharacterFromIsolation(character, targetWalkSpeed?)` now accepts an explicit target WalkSpeed; `releaseCharacter()` passes `Constants.MOVEMENT.LobbyWalkSpeed` (`16`) directly instead of setting `12` first, and resets `posture = "Walk"`, `stamina = MaxStamina`, `exhausted = false`, `disruptedUntil = 0`.
  - `bindCharacter()` respects `LobbyService.isPlayerInLobby(player)` on spawn (`16` in Lobby, `12` in Annex).
  - `MovementState.OnServerEvent` and `RunService.Heartbeat` skip posture updates, `WalkSpeed` overrides, stamina drain/regen, and Annex noise emission while the player is in the Lobby (while still clearing `disrupted` and decaying `suspicion`).


---

## 4. Co-op, Mobile/Gamepad & Live Publishing QA Summary (Helium Sub-Agent 3)

### Fixed in Wave 2 (Neon-Owned Files)
- **Duplicate `DisplayName` spectate collision:** `DeathSpectateController.luau` now matches surviving teammates by unique `EmployeeId` attribute (`plr:GetAttribute("EmployeeId") == member.employeeId`).
- **False `DISCONTINUED` defeat over partial-extraction `Victory`:** `DeathSpectateController.luau` now waits cleanly on `"AWAITING LIFT 06 STATUS"` when `teamWiped == false` and `#spectateList == 0`.
- **Mobile safe-area & narrow `< 700px` layout:** Split `SpectateBar` into a dedicated `CoreUISafeInsets` `ScreenGui` with wrapped buttons; stacked `ObjectivesPanel` below `EmployeeBadge` on narrow/touch screens; lifted `MobileControls` clear of default Jump button; added `MouseLeave`/`InputEnded` touch-cancel release on `sprintBtn`.
- **`PowerOutage` fallback audio:** Replaced legacy `rbxasset://sounds/uuhhh.mp3` fallback in `SoundManager.luau` with `rbxasset://sounds/switch.wav`.
- **Canonical comments:** Updated stray `"The Proctor"` comments in `ActorCollision.luau` and `GreyboxHarness.luau` to `"Mr. Crane (PROCTOR-06)"`.

### Open Items for Publish / Coordinated Rename
1. **Live Multi-Place Travel:** Set `Constants.LOBBY_PLACE_ID` & `STORY_PLACE_ID` (`> 0`) and add `GetJoinData()` / `TeleportData` reserved-server auto-launch handling in `LobbyService.onPlayerAdded`.
2. **DataStore Hardening:** Add `GetRequestBudgetForRequestType`, parallel `BindToClose`, periodic autosave, and GDPR RTBF `RemoveAsync` runbook in `ProgressionService.luau`; add rollback-on-failure and `userIds` metadata in `AdminService.luau`; prevent permanent `StudioMemory` pinning on transient startup errors.
3. **Coordinated Internal Identifier Rename (Neon + Codex + Helium):** Rename dead R15 `buildProctorR15` / `"TheProctor"` in `CharacterRigBuilder.luau` / `NpcAnimatorClient.luau`, `workspace:GetAttribute("ProctorPhase")` → `"ShiftPhase"`, `ProctorPatrol`/`ProctorPursue`/`ProctorAttack` → `Security*`, and `AdminConfig`/`AdminService`/`AdminPanelController` `PROCTOR` labels in one atomic PR.
4. **Audio Ownership & `StreamingEnabled`:** Replace external 64-bit Creator Store audio IDs in `SoundManager.luau` with group/experience-owned CC0 audio before public launch. If enabling `Workspace.StreamingEnabled`, add `RequestStreamAroundAsync` to `CctvController.luau` and `DeathSpectateController.luau` and `ChildAdded` support to `HeroAssets.client.luau`.
5. **Remaining Device & Gamepad Polish:** Add `GuiService.SelectedObject` focus + `ButtonA`/`ButtonB` bindings inside `TerminalModal`/`RepairModal`, add `ButtonL1`/`ButtonR1`/etc. labels on Spectate/CCTV when using gamepad, and finish `ReducedMotionEnabled` checks on `HudController` blackout tweens, `CctvController` static/jitter, and `StoryLobbyController` slide/push-in.
6. **External `CctvController` minor:** **FIXED** in Neon Medium Swarm (`EnhanceButton`, `ExitButton`, and initial `UtilityButtons` height updated `32px -> 42px`, preserving all other CCTV behavior).

---

## 5. Neon Medium Swarm Additions & Verified Results (on top of `b25bd68`)

### New Modules & Wiring
- **Remotes (30 total):** Added `FlashlightToggle`, `MonetizationAction`, `MonetizationSnapshot`, `HandbookSync`, `OversightPing` in `Constants.luau`, `Remotes.luau`, and `Types.luau`.
- **Inspection Torch (zero P2W):** `src/server/Services/FlashlightService.luau` & `src/client/Controllers/FlashlightController.luau` (`F` / `DPadUp` / `>= 44px` mobile button, 6 skins with identical `Range = 54`, `Angle = 46`, `Brightness = 2.4`, atmospheric outage/Level 07 response honoring `ReducedMotionEnabled`).
- **Monetization & HR Requisition:** `src/server/Services/MonetizationService.luau`, `src/client/Controllers/CosmeticsController.luau` (`B` in Lobby, `0px` corners), `AvatarService.luau` lanyard/suit cosmetic accents (preserving personal Roblox avatars), `PlayerStateService.reinstateInShift`, `ShiftService.reinstatePlayer`.
- **Compliance Handbook & Immersion:** `src/client/Controllers/HandbookController.luau` (`H`, `0px` corners), `StoryData.luau` (9 Founder Tenets, 15-Floor Directory `FL 01`–`FL 15`, 10 archive entries, 7 PA notices), `NpcService.luau` phase-reactive coworker micro-banter.
- **Horror & Disruption:** `HorrorService.luau` (`PowerOutageActive`, `PV-01`/`PV-04`, uncanny PA reminders, Mr. Crane proximity cues) & `DisruptionService.luau` (outside-world memory flashes, contradictory directives, chronometer slips, `PV-03`).
- **Level 07 Recall Logs:** `TaskService.luau` dynamically discovers 6 runtime `RecallLogPrompt`s (`TAPE / 01–04` + `Observation Bench 01–02`) at `Y < -10` without altering `src/art/annex.py` or the 27 static prompts; awards `+35`/`+25` SCR (`+50` all-tapes bonus) and broadcasts `HandbookSync`.
- **Audio QA & `Died` Suppression:** Added `TorchClick`, `HandbookPage`, `ReinstatementChime`, `StaticPing`, `CaptureSting` + async load fallback & `getDiagnostics()` in `SoundManager.luau`; token-guarded `AmbienceDuck` & `getAudioStatus()` in `NpcVoiceController.luau`; full default `Died` (`uuhhh.mp3`) suppression in `PlayerController.luau`. Full live report: `docs/AUDIO_TEST_RESULTS.md`.
- **Tests:** Expanded `scripts/lune-tests.luau` (`20/20` PASS), `AftershiftLogic_Test.luau`, and `AftershiftIntegrated_Test.luau` (Studio `RunUnitTest`: `30/30` PASS).

### Verification Summary (All Green)
- `.\scripts\check.ps1`: **PASS** (`0` StyLua diffs, `0` Selene errors/warnings, `0` Luau strict errors, `20/20` Lune tests, Rojo build `1,108,413` bytes).
- `python src/art/export.py --check`: **PASS** (`20` contract categories, `3,196` descendants, `27` static prompts).
- Studio `RunUnitTest`: **30/30 PASS** (`0.012s`).
- Live Studio Audio QA: **23/23 PASS** (`0` broken ContentIds, `0` fallbacks, `uuhhh.mp3` blocked across 50 samples, spatial TTS + `AudioReverb` + `AmbienceDuck` `0.35 -> 1.00`).
- Live Studio UI Audit: **11 `Aftershift*` `ScreenGui`s**, **`0` `UICorner`s**, **`0` visible buttons `< 40px`**.
- Live Studio Feature Smoke: Torch ON/OFF & non-P2W optics identical, `MockPurchase` + `Equip`, `ToggleModifier` (Lobby-only enforced), Level 07 `TAPE / 01` `+35 SCR` + `HandbookSync`, `RequestReinstatement` properly blocked when Solo shift already ended (`Failed`).
- **Remaining Codex / Live Note:** `HeroAssets.client.luau` `EditableMesh` fix spec (Section 3.4), `03 ASSAY` `Storage 113` clearance (Section 3.2), official `.rbxl` rebuild via `export.py`, live 2–4P co-op `Continuity Reinstatement` test (while a teammate remains alive), and optional Solo 2nd-life grace window before declaring `Failed` if desired.

---

## 6. DEAD AIR Backend Synthesis & Live Studio Smoke Test (`feature/hank-coop-migration`, `HEAD = 9b9b886`)

All backend static fixes, phase alignment, and regression tests are complete in Neon/Helium-owned files with **zero** edits to Codex-owned UI/UX, layout, camera, art, or `.rbxl` files (and no commit or `.rbxl` rebuild was performed).

### Static & Test Gate
- `.\scripts\check.ps1`: **PASS (exit 0)** — StyLua clean, Selene `0 errors / 0 warnings`, `luau-lsp` `0 errors`, Lune `35/35 PASS`, Rojo build OK (`1,750,080` bytes).
- `python src/art/export.py --check`: **PASS (exit 0)** — `20/20` contract categories validated.
- Studio `AftershiftLogic_Test` (live post-sync): **`28/28 PASS, 0 failed`**.

### Live Post-Sync Studio Play Mode Verification (Rojo-Synced)
- **Verified Live After Rojo Sync:**
  - **Atrium NPCs:** All `4` spawned with zero duplicates (`Clara` facing `+Z`, `Rook`, `Toby`, `Mina`), prompts enabled.
  - **Level 06 Coworkers & Look-At:** `Elena`, `Daria`, `Hollis`, `Nadia` walk live routines cleanly (`19.5` / `16.6` / `18.8` / `1.9` studs traveled), `NpcAnimatorClient` updates `Neck.Transform` cleanly on approach.
  - **`Transfer -> Drawer` & `Shutter` Mr. Crane Handoff:** Crane stays parked at `(0, -110, 0)` across `Mail -> Printer -> Bin -> Briefing -> Transfer` (never fights `DeadAir`'s `Transfer` cutscene), then on `Drawer` acquires `NightLayout`'s `Spine.North` anchor, sets `Talk`, fires `crane.transfer_barge_in`, and moves smoothly; on `Shutter`, patrols open B2 aisles at `Y = -32` (`yDrift = 0.00`).
  - **B2 `Sera Lin` & `Listener 1/2` Stare/Recovery:** `Sera Lin` seated at `Recall.SeraBench` (`Injured`, prompt active); `Listener 1` freezes typing (`IsTyping=false`, `SternIdle`) and turns toward approaching player, then cleanly resets (`IsTyping=true`, `Work`, facing `-Z` desk monitor) when players leave B2.
  - **Spatial Voice & Reverb:** Verified live across `Atrium` (`Clara`, `wet=-18.0, decay=1.15`), `Elevator` (`Lift intercom`, `wet=-15.0, decay=0.95`), `MainOffice` (`MrCrane`, `wet=-22.0, decay=0.62`), and `B2Hall` (`Sera Lin`, `wet=-13.0, decay=1.42`) with `0` TTS fallbacks and `0` backend console errors.
- **Additional Backend Bugs Caught & Fixed During Final Audit:**
  1. `EnemyAIService.luau`: B2 wired desk workers now reset cleanly when all players leave B2 and capture their initial desk-facing `LookVector` (`-Z`) instead of rotating `180°` backwards to `+Z`; `Shutter` now switches Crane onto open B2 aisle patrol points (`Y = -32`) instead of Level 06 anchors; existing `NightLayout` folder now hooks `ChildAdded` if still populating; stale pre-relocation `AftershiftPatrolNode` (`Y = 1.42`) parts outside `NightLayout` are ignored.
  2. `NpcService.luau`: `cleanupDuplicateModels` now strips `"NPC_"` prefixes so orphaned `NPC_*` models are properly deduplicated on rebind.
  3. `NpcAnimatorClient.luau`: `isWired` fallback now matches `"Listener "` substring (`"NPC_Listener 1/2"`) consistently with server services.
  4. `NpcVoiceController.luau`: Added `crane_warn_1..3` legacy lineKey mappings and cleared `activePriority` on debounce / Blip / AudioSheet-fallback returns.

### Codex Handoff Checklist (Off-Limits Files — Action Needed by Codex)
1. **`EditableMesh` memory budget (3× runtime errors):** Studio console logged `Failed to create empty EditableMesh that was requested due to reaching memory budget limits.` (likely from the 5 split `*Mesh.luau` meshes in `NightArt` / `HeroAssets`).
2. **Legacy `rbxassetid://203785492` warning (4×):** Asset-type mismatch in Studio Output (known older Rojo Studio plugin warning; `0` matches in `src/` or place properties).
3. **`NightLayout.luau` — `Recovery.Audit` acoustic zone:** Line `552` omits the 7th zone argument so `Recovery.Audit` defaults to `"MainOffice"` instead of `"ArchiveRoom"`. (`NpcVoiceController` currently skips `Recovery.*` anchors as a client-side guard.)
4. **`NightLayout.luau` — Doorway corner clearance (`NPC_Hollis Grant`):** Observed `NPC_Hollis Grant` clipping the west end of `Partition@(-46, 7.7, 0)` at `(-9.3, 4.2, -0.7)` near the `X = -8` doorway edge while routing between `Archives.Drawers` and `Index.Shredder`. Consider widening doorway/corner clearance or nudging route offset.
5. **Legacy `AftershiftPatrolNode` cleanup in map:** `8` old `SmoothPlastic` `AftershiftPatrolNode` parts at `Y = 1.42` still sit inside `workspace.AFTERSHIFT` alongside the `3` `NightLayout` `Spine.*` nodes. (`EnemyAIService` now ignores them when `NightLayout` is present.)
6. **Optional `DeadAir.luau` polish:**
   - `pa.transfer_notice` is registered in `DialogueCueRegistry` but `say(r, true, ...)` is not yet called during `Briefing`/`Transfer` (`EnemyAIService` defers `crane.transfer_barge_in` to `Drawer` so there will be no overlap when wired).
   - `DeadAir.luau:298` passes `"Movement"` as `source` to `Enemy.reportNoise` (mapped to `"MissionEvent"` with caller's radius; `"Walk"` / `"Sprint"` / `"Crouch"` preserve distinct loudness metadata if desired).
7. **Orphaned legacy file cleanup sign-off:** Confirm whether to delete `src/client/Service06Mesh.luau` (`73.8 KB`) and `src/shared/NightRules.luau` (plus its 2 legacy tests in `scripts/lune-tests.luau`), since neither has remaining references in `src/`.
8. **Final integration & commit:** Rebuild `AFTERSHIFT_InternalAlpha.rbxl` with `python src/art/export.py` so the latest Rojo-synced backend edits are baked into the place file, and create the clean Git commit(s).
9. *(Optional)* Update `DeadAirAnchors.luau` pre-layout fallback coordinates/envelopes to match `NightLayout.luau` (`ArchiveRoom` at negative Z, `EscapeTunnel` at `(21, -32, -63)`, `Briefing.Entrance` at `(12, 4.1, 16)`), and add `Mail`/`Briefing` entries to `StoryData.DeadAirOfficeLines` if phase-specific banter is desired.
