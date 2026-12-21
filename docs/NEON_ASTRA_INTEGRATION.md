# DEAD AIR — Neon ↔ Astra Integration Contract

- **Branch:** `feature/hank-coop-migration` (base `9b9b886`)
- **Shared Modules Owned by Neon / Helium:** `DeadAirAnchors.luau`, `DialogueCueRegistry.luau`, `DeadAirPuzzles/*`, `CraneBehavior.luau`, `NpcRoutinePlanner.luau`, `DeadAirCoopRecovery.luau`, `NpcService.luau`, `EnemyAIService.luau`, `NpcAnimatorClient.luau`, `NpcVoiceController.luau`, `StoryData.luau`.
- **Astra-Owned Files Left Untouched:** `DeadAir.luau`, `NightFloor.luau`, `NightDesk.luau`, `NightEffects.luau`, `NightArt.luau`, `LastLook.luau`, `NightRules.luau`, `AccessSurveillanceService.luau`, `HeroAssets.client.luau`, `Bootstrap.*.luau`, `src/art/*`, `AFTERSHIFT_InternalAlpha.rbxl`.

---

## 1. Map Anchor Names (`src/shared/DeadAirAnchors.luau`)
Tag physical `Attachment`/`BasePart` markers with CollectionService tag **`AftershiftAnchor`** and string attribute **`AnchorId`** (or place under `workspace.NightLayout`). Until placed, every system automatically uses verified `9b9b886` fallbacks.

- **Atrium:** `Lobby.Clara`, `Lobby.Rook`, `Lobby.Toby`, `Lobby.Mina`
- **Level 06:** `Index.BenDesk`, `Index.ElenaDesk`, `Index.DariaPost`, `Index.Galley`, `Index.Printer`, `Index.Shredder`, `Briefing.Entrance`, `Archives.Drawers`, `Archives.Shelf`, `Assay.Bench`, `Watch.Console`, `Executive.Desk`, `Executive.Threshold`, `Spine.North`, `Spine.Center`, `Spine.South`
- **B2 / Escape:** `Recall.SeraBench`, `Recall.Workstation.1`, `Recall.Workstation.2`, `Recall.Vault`, `Recall.Balcony`, `Recall.Drain`
- **Key-Item Recovery Sockets:** `Recovery.Central`, `Recovery.Index`, `Recovery.Audit`, `Recovery.Assay`, `Recovery.Watch`, `Recovery.B2`

## 2. NPC Placement Anchors & Rig Attributes
- Attach `AcousticZone` string attribute on room folders/regions or NPC anchors: `"Atrium" | "Elevator" | "MainOffice" | "ArchiveRoom" | "ExecutiveOffice" | "Stairwell" | "B2Hall" | "EscapeTunnel"`.
- Wired B2 desk workers (`Listener 1`, `Listener 2`): attribute `WiredDeskWorker = true`.
- Injured B2 bench coworker (`NPC_Sera Lin`): attribute `Posture = "Injured"` anchored on `Recall.SeraBench`.

## 3. Navigation Nodes & Doorway Pass-Throughs
- Place `PathfindingModifier` on swinging/sliding doors with `PassThrough = true` so `CraneBehavior` and `NpcRoutinePlanner` traverse open doorways without colliding on bounding boxes.
- Use `AftershiftPatrolNode` (`Order` attribute) or `Spine.North` / `Spine.Center` / `Spine.South` + room entry nodes for enlarged Level 06 layouts.

## 4. Interaction Stations & Reservation IDs
- All interactive prompts visible to `NightDesk.luau` must use `Enum.ProximityPromptStyle.Custom`.
- Pass physical station IDs (`CRT1..CRT4`, `Brew`, `Pickup`, `Printer`, `Bin`, `Drawer`, `Shelf`, `Vent`, `Patch`, `Rack`, `Watch`, `Transit`, `Lock`, `Mix`, `Field`, `Shutter`, `Drain`, `Exit`) to `DeadAirCoopRecovery` so station + channel reservations remain atomic across 1–4 players.

## 5. Seven-Beat Story Event IDs (`DialogueCueRegistry.luau`)
| Beat | ID | Current `NightPhase` Bridge |
| --- | --- | --- |
| 1 | `Attendance` | `Lift`, `Brew`, `Pour`, `Pickup` |
| 2 | `Calibration` | `Quota` |
| 3 | `TheDuplicate` | `Transfer`, `Printer`, `Bin` |
| 4 | `MissingMinutes` | `Fuse`, `Drawer`, `Shelf`, `Vent`, `Patch`, `Recall` |
| 5 | `Playback` | `Rack`, `Watch`, `Transit` |
| 6 | `Recall` | `Lock`, `Split` |
| 7 | `DeadAir` | `Shutter`, `Drain`, `Exit`, `Won`, `Lost` |

## 6. Dialogue Cue IDs & Single-Emitter Ownership
- **Optional `cueId` field on `DialogueCue` payload** (backward-compatible): `NpcVoiceController` deduplicates matching `cueId` (or normalized `speaker|text`) within 4.0 s and cancels lower-priority cues.
- **Single-owner rule:** `DeadAir.luau` owns `pa.lift_arrival`, `ben.coffee_intro`, and `pa.transfer_notice`; `NpcService.luau` owns delayed non-overlapping `pa.arrival_followup`, `office.coffee_smalltalk`, and all `ProximityPrompt` conversations; `EnemyAIService.luau` owns `crane.briefing`, `crane.transfer_barge_in`, and `crane.warning_1..3`.

## 7. Puzzle Module Interfaces (`src/shared/DeadAirPuzzles/`)
Pure `--!strict` Luau simulations (zero `Instance` deps, deterministic seeded RNG, server-authoritative validation):
- `init.luau`: `create(kind, seed, opts?)`, `applyInput(state, input, nowSec)`, `verifyCompletion(state)`
- Kinds: `"SignalStack"`, `"Polarity"`, `"WeightMerge"`, `"EchoPattern"`, `"VaultLock"`, `"FieldCable"`, `"OperatorSync"`, `"MemoryRelease"`.
- Astra's `NightDesk.luau` renders `state` snapshots and forwards raw user intents only (`{ action = ..., key = ..., clientTime = ... }`).

## 8. Horror Event Hooks (`EnemyAIService.onHorrorEvent(name, cb)`)
Subscribe in `DeadAir.luau` / `NightEffects.luau` for VFX, camera, and audio stings without duplicating AI logic:
- `CraneEnteredRoom`: `{ roomId: string, position: Vector3 }`
- `CraneObservedPlayer`: `{ userId: number, suspicion: number, position: Vector3 }`
- `CraneInvestigating`: `{ source: string, position: Vector3, loudness: number }`
- `CraneLostSight`: `{ lastKnownPosition: Vector3 }`
- `CraneCaptureRequested`: `{ userId: number, cranePosition: Vector3 }`
- `WorkerStoppedTyping`: `{ workerName: string, userId: number, position: Vector3 }`
- `WorkerAttentionChanged`: `{ workerName: string, targetUserId: number?, position: Vector3 }`

## 9. Minimal Call Sites Inside Astra-Owned Files
1. **`DeadAir.luau`:**
   - Attach `cueId` to `say()` calls matching Section 6.
   - Replace inline `r.drop` / role / vent / exit recovery checks with `DeadAirCoopRecovery` methods (`assignRoles`, `recordDrop`, `claimPickup`, `onPlayerRemoved`, `validateAction`).
   - When ready to hand off Crane's `PivotTo` hunt loop: call `EnemyAIService.setDeadAirMovementAuthority(true)` and subscribe to `EnemyAIService.onHorrorEvent("CraneCaptureRequested", ...)` instead of moving `w.guard` inside `DeadAir.update()`.
   - Replace inline `NightRules` minigames with `DeadAirPuzzles.create(...)` when wiring the new CRT views.
2. **`NightFloor.luau`:**
   - Emit `AftershiftAnchor` markers with `AnchorId` + `AcousticZone` attributes as rooms expand.
   - Set `WiredDeskWorker = true` on `Listener *` workers at creation time (already defensively tagged by `NpcService`).
3. **`NightEffects.luau` / `NightDesk.luau`:**
   - Connect optional visual/audio reactions to the 7 horror event hooks (Section 8) and render `DeadAirPuzzles` state snapshots cleanly.

## 10. Known Integration Blockers (Pending Astra Pass)
- **Dual Crane movement authority:** Until Astra disables `DeadAir.luau`'s `r.hunt` `PivotTo`, `EnemyAIService` runs in passive presence/warning mode (`deadAirMovementAuthority = false`) to avoid fighting transforms.
- **Obsolete hunt clamps:** `DeadAir.luau` still clamps `X ±4, Z ±35` and `±32` patrol endpoints; `CraneBehavior.luau` removes those bounds once movement authority transfers.
- **Coordinate drift during map expansion:** `Recall.SeraBench` is currently `(-14, -19.8, 0)` (proposed `(-28, 58)` in `HANK_MIGRATION_PLAN.md`), and `Index.Galley` moved to `(-24.5, 4.1, -3.4)` in `9b9b886`. Placing `AftershiftAnchor` markers resolves all shifts automatically.
- **Ben Vale vs. legacy Marcus Bell:** Both map to `coworker_2`; `StoryData.luau` preserves legacy `AI_COWORKERS` tests while treating **Ben Vale** as the canonical Dead Air identity.
