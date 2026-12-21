# AFTERSHIFT internal alpha

Open [the integrated place](../AFTERSHIFT_InternalAlpha.rbxl) in Studio and press Play. Use the leftmost lift for solo. This is an unpublished local build on `feature/aftershift-alpha`, branched from `feature/aftershift-integrated` at b21a6ae. Earlier LobbyBoxes, Integrated and standalone places are historical snapshots. Do not save an older open Studio tab over this file.

## Rebuild

From the integrated worktree run `.\scripts\check.ps1`, then `python src/art/export.py`. The export combines Rojo source with the generated Annex map. A plain Rojo build omits that map. Keep Workspace unmapped. Close Studio and reconcile any manual place edits before rebuilding. Use `python src/art/export.py --check` for validation without replacing the place. Use one Rojo connection to the correct worktree for code iteration.

- [Art sources](../src/art) retain the original Blender library and queue studies. `annex.py` and `install.txt` define native scenery. Integrated export omits redundant lobby geometry but keeps three legacy queue markers. LobbyService builds four walk-in bays for groups of one to four. One group uses the shared facility at a time.
- CharacterProfiles and CharacterRigBuilder define staff. A humanoid with an R6-compatible movement base drives custom jointed limbs. The Proctor retains its separate R15 rig. Server posture and gesture intent feed one client pose controller. Local motion and mouth movement are approximate, without phoneme alignment or foot IK on slopes.
- Speech uses local spatial graphs on demand. Limits are three requests per second and six per minute per client. Missing speakers and unavailable speech use a local sound. Check listener output and subtitles in the target Roblox client.
- During lockdown only the four perimeter doors with IDs ending in `-R` seal. Keep one main badge door per department available. The two physical records cap the evidence target. A late solo player needs L2 from Audit and L3 from Assay before entering Watch.

## Verification

Source `ab65a76` passed formatting, lint, Luau analysis, Rojo build and 12 local tests. The exported place passed 19 contract categories and 13 Studio tests. Ten lift boundary cases passed separately. The place SHA-256 is `53C062ABD3F091384666055DB384CF84AEE1A2BDC61CE9E8B2567AAD6C6D3B38`.

- **Chapter 1** — Studio solo with three AI coworkers. The automated run placed the player in the solo queue, then used humanoid walking and sprinting from clock-in to extraction with the Proctor active. The player filed the dossier, collected both badges and both records, took damage, activated the override, extracted with 2/2 and returned to reception. No progress flags were injected. The terminal was dismissed on this route.
- **Encounters** — Characters can pass each other while still colliding with architecture. A Proctor strike now has a 420 ms windup. The server checks proximity, line of sight and target validity at contact. Earlier runs confirmed pursuit, failure and retry. Check difficulty with first-time players.
- **Presentation** — Clara's 4.61-second line played with subtitles and measured a peak RMS of 0.119 at the character listener. A 420-frame reception sample averaged 60 FPS with 17.9 ms p95. These are short desktop observations. Earlier runs covered the fallback sound, a 100-frame gait sample, terminal submission, timed two-pass relay calibration and a round trip to Level 07.

## Multiplayer regression

Run `lune run src/tests/multiplayer/build.luau` to generate a temporary Rojo mapping. Stop normal Rojo, serve `rojo serve .local/duo.project.json` and connect the same InternalAlpha place. Keep probes out of saved files. From a Studio plugin in Edit mode call `game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "Duo")`. The test ends automatically and returns a report. After testing, stop the test server, reconnect default Rojo and verify both DuoProbe scripts are gone before saving.

Two simulated clients joined one local server. Both clients reported the same four-person department with two AI models. When one player returned to reception the remaining client saw three AI coworkers. The second queue held until the active client disconnected, then launched solo.

## Remaining alpha coverage

- Test 3–4 clients, co-op override and extraction, private party codes, reconnects and high latency. The two-client test ends at clock-in.
- Test touch, gamepad, low-end devices and sustained audio. Verify perceived clarity and lip timing. Studio logged an asset-type mismatch for 203785492 with no matching runtime source reference.
- Auto-respawned players can see reception behind the defeat screen. Check the narrow approach to the Assay record near the cabinets. The pathfinder may need an intermediate waypoint beside the sample table.
- Reserved-server teleports, persistence across sessions and production TTS quotas were not exercised. No publishing or paid generation.

Screenshots from successive passes show [reception](alpha/finalDesk.jpg), [waiting area](alpha/finalSeat.jpg), [terminal](alpha/finalTerminal.jpg), [Assay](alpha/assayCheck.jpg), [Level 07](alpha/recall.jpg) and [final extraction](alpha/extraction.jpg).
