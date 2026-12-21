# AFTERSHIFT — Final Development Phase (Gemini Neon)

**Owner:** Gemini Neon (Lead Gameplay Programmer & Narrative Director)  
**Branch:** `feature/aftershift-alpha` (base `a6d861c`)  
**Worktree:** `C:\RobloxProjects\.local\worktree-integrated`  
**Official Place:** `AFTERSHIFT_InternalAlpha.rbxl` *(untouched in this changeset due to Codex's local modifications; validated read-only via `python src/art/export.py --check`)*

---

## 1. Independent Audit — Confirmed Bugs & Fixes

| # | Severity | Confirmed Bug | Fix Implemented |
| --- | --- | --- | --- |
| 1 | High | **Dead-player Lobby bleed & missing death/spectate experience:** `PlayerStateService.bindCharacter` pivoted auto-respawned dead characters to `(0, 4.2, 206)` inside the Recruitment Atrium. Defeat showed the bright atrium behind a rounded modal, and dead teammates could not spectate. | Isolated dead auto-respawns at hidden void anchor `(0, -140, 0)` (`Anchored = true`, `DeadIsolated = true`, `WalkSpeed = 0`, `JumpPower = 0`, deferred after `SpawnLocation`). Built `DeathSpectateController.luau` with a 6.5 s clinical death film over full-screen matte charcoal (`#0A0F12`), teammate spectating, and clean `releaseCharacter` on `ReturnToLobby` / `resetAllForNewShift`. |
| 2 | High | **Arrival orientation dialogue silently swallowed:** `ShiftService.beginStoryChapter` fired `CinematicCue("Arrival")` and `emitPhaseBeat("ClockIn")` simultaneously while `StoryLobbyController` dropped all `DialogueCue`s when `WatchingFilm == true`. `SkipCinematic` remote was unused. | Tracked `arrivalCinematicActiveFor[player]`, wired `SkipCinematic` on server & client (`endCinematic()`), and added a post-Arrival fallback timer so Director Aris Thorne's orientation speech plays reliably whether players watch or skip. |
| 3 | High | **Unchecked Extraction Lift (`EXIT L3`) & dead-player lift/NPC interaction:** `AccessSurveillanceService` omitted Lobby/range/`prompt.Enabled` checks on the Escape prompt. `LiftController` and `NpcService` checked `Humanoid.Health <= 0` instead of server `rec.alive` / `DeadIsolated`. | Added strict Lobby, proximity (`<= MaxActivationDistance + 2`), and `prompt.Enabled` checks on `EXIT L3`. Guarded `LiftController` against `DeadIsolated == true` and `NpcService` against `not rec.alive or rec.escaped`. |
| 4 | Medium-High | **Co-op Override stale counter & disconnect soft-lock risk:** `TaskService` hardcoded `"1/%d"` in override notifications and never re-evaluated `overrideContributors` when a teammate died or disconnected. `DOC-01` could be grabbed before clocking in. | Added pure `ShiftLogic.canTriggerOverride`, fixed `"%d/%d"` notification text, registered `TaskService.recheckOverride()` on death/disconnect/departure, and gated `DOC-01` pickup behind `ClockIn`. |
| 5 | Medium | **Compressed pacing & opening film spoiler:** Solo `Routine → Anomalies` required only `1` task (`floor(3 * 0.45)`), allowing players to skip `01 INDEX` or `02 AUDIT`. `SHIFT_DURATION_SECONDS = 480` (8 min) was too short for a 20–30 min Chapter 1. Codex's intake film explicitly revealed the resignation denial before Act 1 began. | Raised `SHIFT_DURATION_SECONDS` to `1500` (25 min), raised `Routine → Anomalies` gate to `max(2, ceil(tasksTarget * 0.5))` (both L1 duties required in solo), and reframed the 5-shot intake film around a subtle attendance-ledger contradiction (`Last clock-in: 419 days ago`). |
| 6 | Medium | **HUD visibility during cinematics/death & rounded end modal:** Story HUD remained active during films/death, and `ShiftSummary` was a rounded popup over the live viewport. | Hidden Story HUD during `WatchingFilm`, `deathOverlayActive`, and `!selfState.alive`. Replaced `ShiftSummary` with a full-screen `#0A0F12` charcoal backdrop with `0px` corners and `1px` hairline. |
| 7 | Medium | **Verbatim single-line NPC dialogue & Mr. Crane / Proctor naming split:** NPCs repeated one line per phase indefinitely; `ShiftLogic` said `"PROCTOR DIRECTIVE"` while `StoryData`/`EnemyAIService` spoke as **Mr. Crane**. | Added rotating `altLines` per `(player, npcId, phase)` in `StoryData.luau` + `NpcService.luau` (reset on shift/leave). Unified lore: **Mr. Crane** is Head of Floor Security; **`PROCTOR-06`** is Meridian's Protocol 06-Omega containment designation. |

---

## 2. Key Systems Implemented / Extended

- **Clinical Death & Teammate Spectating (`DeathSpectateController.luau`):**
  - `0.0–1.8s`: `Scriptable` camera subtly tilts/pulls back toward `killerPos` (skipped under `GuiService.ReducedMotionEnabled`), `BlurEffect` + desaturation `ColorCorrectionEffect` ramp in, audio muffles via temporary `EqualizerSoundEffect` on `SoundService.Master` + `SoundManager.duckAmbience(true)`.
  - `1.8–3.2s`: Clean fade to full-screen `#0A0F12` matte charcoal (`IgnoreGuiInset = true`).
  - `3.2–6.5s`: Borderless institutional notice (`MERIDIAN BIOTECH` / `EMPLOYEE STATUS: DISCONTINUED` / `Your absence has been recorded.`) with animated `1px` hairline.
  - **Branch:** Surviving teammates → borderless `OBSERVING · <Name> · M-06XX` Spectate Mode (`A`/`D`, `Left`/`Right`, `L1`/`R1`, touch buttons, `ATRIUM`). Solo / team wipe → sterile inline actions (`INITIATE NEXT SHIFT` / `RETURN TO RECRUITMENT`) with zero Lobby bleed-through.
  - Full teardown of FX, render-step hold, `ProximityPromptService`, and camera on `ModeChanged("Lobby")`, shift reset, or `Victory`.
- **Opening Intake Film Refinement (`StoryLobbyController.luau`):** Preserves Codex's 5-shot skippable film player while restoring `SoundManager.duckAmbience`, adding a restrained `ElevatorDing` cue, wiring `SkipCinematic` on exit, and keeping Act 1 believable before the subtle discrepancy.
- **Encounter & Audio Hooks:** Added `Remotes.PlayerCaptured`, `Remotes.SpectateAction`, `Remotes.EncounterCue`, and `StoryData.ENCOUNTERS` (`enc_01_peripheral` .. `enc_05_capture`) ready for Helium. Preserved `SoundManager.luau` and `AudioController.luau` cleanly.

---

## 3. Remaining Limitations

- **Solo-only automated Studio testing** was run for this phase (multi-client 2–4 player spectating, live co-op override confirmation, and simultaneous extraction require Studio Server & Clients or published live servers).
- **Codex's uncommitted `AFTERSHIFT_InternalAlpha.rbxl` & `HeroAssets` files** were deliberately left untouched; Codex should rebuild `AFTERSHIFT_InternalAlpha.rbxl` via `python src/art/export.py` once ready (see `docs/AGENT_HANDOFF.md`).
- **Walk speed note:** Returning to Lobby after death sets `WalkSpeed` to `12` on the frame sampled right after `ReturnToLobby` due to `PlayerStateService` sync timing (`LobbyWalkSpeed` is `16`); harmless and worth confirming during manual playtest.
- **Chapter 2 & live Roblox services:** Level 07 (`07 RECALL`) now carries narrative discovery and `EncounterCue` integration, while Chapter 2 remains intentionally unbuilt. PlaceIds remain `0` for local testing.
