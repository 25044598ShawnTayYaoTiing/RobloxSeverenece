# AFTERSHIFT — Gameplay & Environment Integration Contract

This document defines the shared `CollectionService` tags, `Instance` attributes, NPC spawn hooks, lobby requirements, and naming conventions so Astra's Annex 06 and Recruitment Atrium environment assets connect directly to the server-authoritative gameplay systems without modifying core code.

## Workspace Ownership & Test Harness

- Gameplay systems never hardcode paths to Astra's environment models.
- All interactive world objects are discovered dynamically via `CollectionService` tags.
- If no tagged Annex 06 objects (`AftershiftClockIn`) exist in `Workspace` when the server starts, `GreyboxHarness` spawns a temporary functional Annex 06 + Recruitment Atrium test layout inside `Workspace.AftershiftGreybox`. Once Astra's tagged environment is present, the greybox harness automatically stands down.

## Departments & Clearance Levels

| Level | Code | Access |
| --- | --- | --- |
| `1` | `L1 — ASSOCIATE` | Central Corridor, `01 INDEX`, `02 AUDIT` |
| `2` | `L2 — TECHNICIAN` | Adds `03 ASSAY` |
| `3` | `L3 — SUPERVISOR` | Adds `04 WATCH`, Lockdown Override, Escape Lift |

## Phase 1 CollectionService Tags & Attributes (Annex 06 Core)

Attach tags to either a `Model` (with `PrimaryPart` set) or a `BasePart`. Server services automatically attach `ProximityPrompt`s where needed if none are present.

| Tag | Required Attributes | Optional Attributes | Behavior |
| --- | --- | --- | --- |
| `AftershiftClockIn` | — | `Department: string` | Starts the shift when employees clock in. |
| `AftershiftTerminal` | `TerminalId: string`, `Department: string` | `MinClearance: number` | Interactive corrupted-record terminal puzzle; displays escalating horror/contradictory messages. |
| `AftershiftDocumentPickup` | `DocumentId: string`, `Department: string` | `Title: string` | Pick up classified dossier for delivery task. |
| `AftershiftDocumentDrop` | `DropId: string`, `Department: string` | — | Deliver carried classified dossier. |
| `AftershiftEquipment` | `EquipmentId: string`, `Department: string` | `MinClearance: number` | Interactive timing/calibration repair mini-game; failures emit noise. |
| `AftershiftMachinery` | `MachineId: string`, `Department: string` | `MinClearance: number`, `AnomalyNote: string` | Inspect suspicious bio-containment machinery for anomalies. |
| `AftershiftEvidence` | `EvidenceId: string`, `SubjectCode: string`, `LogText: string` | `Department: string` | Subject logs that resolve consciousness disruption inconsistencies. |
| `AftershiftClearanceCard` | `CardId: string`, `GrantClearance: number` | `Department: string` | Physical keycard pickup upgrading employee clearance (`2` or `3`). |
| `AftershiftDoor` | `DoorId: string`, `RequiredClearance: number` | `Department: string`, `OpenOffset: Vector3` | Clearance-gated sliding door; seals automatically during Lockdown. |
| `AftershiftElevator` | `ElevatorId: string`, `Role: "Entry" \| "Escape"` | `RequiredClearance: number` | Entry arrival lift or Escape extraction lift. |
| `AftershiftOverrideConsole` | `ConsoleId: string`, `RequiredClearance: number` | `Department: string` | Lifts facility lockdown and unlocks Escape Lift (scales co-op contributors by human player count). |
| `AftershiftCctvConsole` | `ConsoleId: string`, `Department: string` | — | Interactive CCTV surveillance terminal in 04 WATCH; live camera feeds, pan, camera loop, and threat ping. |
| `AftershiftCamera` | `CameraId: string`, `Department: string` | `Range: number`, `FovDegrees: number`, `SweepAngle: number` | Sweeping security camera; raises suspicion, alerts Mr. Crane, and supports interactive CCTV viewing and looping. |
| `AftershiftLight` | — | `Department: string` | Controlled by HorrorService for flickers and temporary blackouts. |
| `AftershiftAnomalyProp` | `PropId: string` | `AltOffset: Vector3` | Relocates subtly when players are absent/not looking. |
| `AftershiftPatrolNode` | `Order: number` | `Department: string` | Patrol waypoints for The Proctor AI. |

## Phase 2 CollectionService Tags & Attributes (Lobby, NPCs & Cinematics)

| Tag | Required Attributes | Optional Attributes | Behavior |
| --- | --- | --- | --- |
| `AftershiftLobbySpawn` | — | — | Primary spawn pad inside the Public Recruitment Atrium (third-person camera). |
| `AftershiftLobbyQueuePod` | `QueueMode: "Solo" \| "Public" \| "Private"` | — | Legacy binding retained for compatibility. LobbyService owns four walk-in bays for groups of one to four. |
| `AftershiftNpcSpawn` | `NpcId: string` | `Department: string` | Overrides default spawn position for named corporate NPCs and AI coworkers. |
| `AftershiftCinematicCamera` | `CinematicId: string`, `ShotIndex: number` | `LookAt: Vector3` | Optional authored camera markers for Arrival / Victory cinematics. |

### Named `NpcId` Values

- Lobby Staff: `npc_receptionist` (Clara Vance), `npc_security_lobby` (Officer Gideon Rook), `npc_applicant_bg` (Toby Mercer)
- Annex 06 Staff: `npc_supervisor` (Director Aris Thorne), `npc_researcher` (Dr. Nadia Kestrel)
- AI Department Coworkers (dynamic 4-person backfill): `coworker_1` (Elena Park, `M-0602`), `coworker_2` (Marcus Bell, `M-0603`), `coworker_3` (Daria Sato, `M-0604`)

### Integrated alpha runtime

- Use the local place with both place IDs at zero. One group occupies the facility. Other queues wait until that shift empties. Reserved-server delivery is unverified. The optional outbound path uses `TeleportOptions.ShouldReserveServer` and `TeleportAsync`.
- Door IDs ending in `-R` denote lockdown bulkheads. Keep a main corridor badge door accessible to every department. Actors use the non-self-colliding `MeridianActors` group. Keep walls, floors and lift cabins in the default group.
- Ship server and client together. Each relay puzzle includes `startedAt` in server time. Send `SubmitRepair(sessionId, tappedAt)` once per crossing. The server checks range, session, rate and timing, then recomputes the needle position. Two distinct in-zone sweeps are required. A session expires after 45 seconds.
- The first routine assignment opens evidence access. Both records count toward the shared investigation goal. AI coworkers fill vacant department slots but cannot supply human override confirmations.

## Retro-Corporate Palette (Synced with `src/art/annex.py`)

- Ink: `#182831`
- Teal: `#236168`
- Terminal Screen: `#103A39`
- Paper: `#E6E1CE`
- Metal: `#768586`
- Amber Accent: `#F3A331`
- Mint Highlight: `#87FFE3`
