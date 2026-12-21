 # AFTERSHIFT — Project summary through internal alpha

**Current milestone** · Chapter 1 is playable locally in Roblox Studio. The solo route passed from clock-in through extraction. Two Studio clients passed a separate matchmaking and roster test. A full co-op chapter run remains open.

| Item | Location |
| --- | --- |
| Playable build | [AFTERSHIFT_InternalAlpha.rbxl](../AFTERSHIFT_InternalAlpha.rbxl) |
| Worktree | `C:\RobloxProjects\.local\worktree-integrated` |
| Branch and build checkpoint | `feature/aftershift-alpha` at `a044dc5` |
| Runtime source revision | `ab65a76` |
| Integration references | [Gameplay contract](GAMEPLAY_CONTRACT.md) · [Alpha test notes](INTERNAL_ALPHA.md) |
| Preserved history | [Environment handoff](ENVIRONMENT_HANDOFF.md) · [Earlier integration report](INTEGRATION_STATUS.md) |

Open the internal-alpha file and press **Play**. Walk into the leftmost lift bay for solo. Hold **E** at prompts. Use **C** to crouch and **Left Shift** to sprint. The build remains unpublished. No paid generation credits were used.

## 1. Environment and original art direction

Astra built the original facility and a reusable library of 47 Blender collections. The visual research drew on *Severance* for corporate architecture, controlled lighting, negative space and restrained framing. AFTERSHIFT uses its own Meridian Biotech identity, departments, staff and continuity experiments.

- The recruitment atrium introduces a glass facade, pale floor grid, dark elevator bays, a walnut reception desk, suspended lighting, workstation and upholstered waiting benches.
- Annex 06 connects **01 Index**, **02 Audit**, **03 Assay** and **04 Watch** through the central corridor and perimeter routes. Furnishings include retro terminals, desks, storage, sample equipment, surveillance displays and badge readers.
- Level 07, the Recall Ward, contains observation areas, monitors and numbered recording banks. Two personnel lifts serve both floors. Server-controlled doors close before riders transfer between stationary cabins. Doorway obstruction and destination occupancy are checked.
- The palette combines ink, teal, paper, metal, amber and mint. Signs, department numbers and clearance colors support navigation. Contradictory instructions and records shift the workplace toward psychological horror.
- [Art sources](../src/art) include Annex.blend, the lobby queue studies, Receiver.glb, procedural generators and reference screenshots. Existing assets were retained. Meshy generation was skipped. Integrated export removed 258 redundant instances while retaining compatibility markers.

[Reception](alpha/finalDesk.jpg) · [Waiting area](alpha/finalSeat.jpg) · [Index terminal](alpha/finalTerminal.jpg) · [Assay](alpha/assayCheck.jpg) · [Recall Ward](alpha/recall.jpg)

## 2. Gameplay integration

Gemini Neon integrated the environment with the Chapter 1 story, department roster, NPC routines, dialogue, spatial speech, fallback audio and early animation controllers. The integrated baseline reached `b21a6ae`. The alpha work continued on a separate branch, preserving `feature/aftershift` and `feature/aftershift-integrated`.

The runtime supports four walk-in bays for one to four humans. AI coworkers fill a four-person department. Three older queue markers remain for compatibility. In the local build one group occupies the facility at a time. Other groups wait rather than resetting the active shift.

### A verified solo route

1. Enter the solo bay, watch or skip orientation and clock in near the south lift.
2. Pick up the dossier in Index and deliver it to Audit. Completing an assignment unlocks evidence access. Other activities include identifying corrupted records, calibrating a relay and inspecting containment equipment.
3. Recover the Audit record and L2 badge. Enter Assay for L3 and the second record. Both records count toward the shared investigation.
4. During lockdown, use the main badge doors. The four perimeter shortcuts seal. Reach Watch and activate the override. Larger groups require multiple human confirmations.
5. Extract at the north lift with both records. The results screen offers another shift or a return to reception.

The chapter includes clearance checks, surveillance, suspicion, stamina, noise, altered directives, power failures, pursuit, failure and retry. Not every optional activity is required for victory.

![Successful extraction with both records](alpha/extraction.jpg)

## 3. Character, audio and presentation work

- Rebuilt Meridian employees with distinctive hair, modeled facial features, glasses, clothing, badges and role-specific accessories. The cast includes Clara Vance, Officer Rook, Director Thorne, Dr. Kestrel, applicants and three AI coworkers.
- Kept an R6-compatible humanoid base for staff movement and added articulated limbs, knees, ankles, shoes and elbows. The Proctor uses a separate tall R15 rig with a hood, scanner mask and illuminated visor.
- Consolidated animation into one client pose controller. The server communicates posture and temporary gestures. Movement drives stride and weight transfer, with additional sitting, working, blinking, breathing and speaking poses. An ankle correction addressed a shoe clipping through the floor.
- Created spatial voice graphs on demand. The client limits requests to three per second and six per minute, cancels overlapping lines and keeps captions visible during playback. Unavailable voices use a local sound. Mouth motion is approximate.
- Revised reception lighting, monitor placement, queue controls, objective display, responsive puzzle panels, subtitle sizing and cinematic framing. Fixed first-person pointer capture that prevented terminal selection.

## 4. Technical fixes found through playtesting

| Finding | Change |
| --- | --- |
| The last record could trap players inside a sealed department | Only rear doors ending in `-R` seal. Each department retains a central exit. |
| A new departure could overwrite an active shift | Queues wait for the facility to empty. Lobby players cannot reset another group. |
| Departures left stale AI counts | Reconcile the roster on return and disconnect. Release the facility when the last participant leaves. |
| Early evidence collection bypassed story progression | Restrict records until the first assignment is completed. |
| Relay success depended on a client completion flag | Server validates the session, range, rate and tap time, calculates needle position and requires two distinct crossings. |
| Characters could pin players against cabinets | The MeridianActors collision group lets actors pass one another while preserving scenery collisions. |
| Proctor damage arrived before the visible strike | Added a 420 ms windup, rechecked target, range and sight at contact, then required recovery and reacquisition. |
| Lighting and animation had competing writers | Separated standalone lighting from integrated lighting and centralized pose updates. |

## 5. Verification evidence

| Check | Observed result |
| --- | --- |
| Formatting, lint, Luau analysis and Rojo build | Passed |
| Local tests | 12/12 passed |
| Studio tests | 13/13 passed |
| Map export | 19 contract categories validated, 3,153 descendants under AFTERSHIFT |
| Lift occupancy | 10 boundary cases passed. A Studio round trip between 06 and 07 also succeeded. |
| Solo Chapter 1 | On the final revision, the avatar took damage, recovered 2/2 records, cleared lockdown, extracted and returned to reception. |
| Two-client Studio test | Duo launch, replicated coworkers, return, replacement AI, queue isolation, disconnect and solo relaunch passed. |
| Audio | Clara's 4.61-second line played with subtitles. Peak listener RMS reached 0.119. Fallback playback was measured separately. |
| Animation | A 100-frame walking sample confirmed the ankle adjustment kept the sampled sole above the floor. |
| Desktop performance | A 420-frame reception sample averaged 60 FPS with 17.9 ms p95 frame time. An earlier 120-frame investigation sample also averaged about 60 FPS. |

The solo walkthrough used automated positioning for queue entry, then humanoid movement, prompt inputs and mouse controls. Earlier diagnostic runs also used station repositioning and temporary Proctor isolation. The final successful walkthrough kept the Proctor active. The two-client test used a disposable place copy and ended at clock-in. Both test scripts were excluded from the playable file.

## 6. Source ownership and rebuild

Git and local source are authoritative for code. Studio owns unmanaged environment assets. Keep Workspace unmapped, preserve unknown instances and use only the correct worktree's Rojo connection. Avoid running Roblox Script Sync alongside Rojo. Save manual map edits separately before rebuilding.

From the integrated worktree, run these commands in PowerShell.

```powershell
.\scripts\check.ps1
lune run src/tests/CabZone.luau
python src/art/export.py AFTERSHIFT_InternalAlpha.rbxl --integrated
```

A plain Rojo build omits the generated map. The integrated exporter combines the scripts and procedural facility. Older AFTERSHIFT, Integrated and LobbyBoxes builds are historical snapshots. For multiplayer reproduction, see [the two-client procedure](INTERNAL_ALPHA.md#multiplayer-regression).

## 7. Remaining internal-alpha work

1. Run the entire chapter with two, three and four humans. Check simultaneous overrides, deaths, reconnects, private parties and extraction under latency.
2. Test touch layouts, gamepad navigation, narrow captions, streaming and sustained performance on lower-end devices.
3. Assess voice clarity and perceived lip timing by ear. Check prolonged TTS use and the recurring Studio asset-type warning for ID 203785492. No matching runtime source reference was found.
4. Observe first-time players in Assay and Audit. The cabinet approach is narrow, automated paths can need intermediate points and the Proctor remains dangerous. Auto-respawn can show reception behind the defeat screen.
5. Verify persistence across sessions and reserved-server travel separately before any public release. Production services and publishing were outside this local milestone.

## 8. Git checkpoints

| Revision | Milestone |
| --- | --- |
| b21a6ae | Integrated baseline before the alpha branch |
| 9c7cbfa | Employee and Proctor models, centralized animation |
| 6a3e6b2 | Voice, captions and reception lighting |
| e5f0d15 | Shift isolation, terminal input, lobby and HUD |
| c13f318 | Lockdown exits and regression coverage |
| de073b0 | Encounter recovery, restricted records and retries |
| 70c0737 | First alpha build and screenshot handoff |
| c76f5be | Server-verified relay and roster reconciliation |
| db14841 | Actor collisions and two-client regression test |
| ab65a76 | Timed Proctor strikes and contact validation |
| a044dc5 | Verified playable build and updated integration notes |
