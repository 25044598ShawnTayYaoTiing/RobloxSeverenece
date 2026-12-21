# AFTERSHIFT — Gameplay Test Results (Gemini Neon Final Phase)

**Date:** December 19, 2026  
**Branch:** `feature/aftershift-alpha` (base `a6d861c`)  
**Environment:** Windows PowerShell + Local Toolchain (`rokit`, `rojo 7.7.1`, `selene 0.33.0`, `stylua 2.6.0`, `luau-lsp 1.70.1`, `lune 0.11.2`) + Live Roblox Studio Play Mode (Rojo live-synced)

---

## 1. Automated Verification Results

| Check | Result | Details |
| --- | --- | --- |
| `.\scripts\check.ps1` | **PASS** | `0` StyLua diffs · `0` Selene errors/warnings · `0` Luau strict type errors · **`12/12`** local Lune tests · Rojo build verified (`813,630` bytes). |
| `python src/art/export.py --check` | **PASS** | Validated **20/20 contract categories and attributes**, `3,196` workspace descendants, `27` static prompts. Place file was **not** overwritten (Codex's local `AFTERSHIFT_InternalAlpha.rbxl` preserved). |
| Studio `RunUnitTest` (Server) | **PASS (`17/17`)** | All integrated, CCTV, AdminConfig, voice uniqueness, lockdown exit, actor collision, Level 06/07 lift, Mr. Crane lifecycle, and new Neon death/override/solo-gate tests passed in `0.004s`. |

---

## 2. Live Roblox Studio Playtest Results

| Scenario | Verified? | Observed Evidence |
| --- | --- | --- |
| Fresh join & opening intake film | **PASS** | Verified live frame: `ANNEX 06 / 09:00` — *"Down here, your work is quiet, purposeful, and confidential."* Crisp `0px` progress rail, `Skip [Space]`, non-spoiler framing. |
| Skipping opening film (`Space`) | **PASS** | `WatchingFilm = false`, `CameraType = Enum.CameraType.Custom`, smooth restoration to Lobby atrium. |
| Solo launch (`JoinSolo` → Story `ClockIn`) | **PASS** | Transitions cleanly via queue countdown (`ProctorPhase = "ClockIn"`). |
| Arrival orientation dialogue (`SkipCinematic`) | **PASS** | Bug #2 confirmed fixed: Director Aris Thorne's welcome line fired live (`dlgCount = 1`) instead of being swallowed by `WatchingFilm`. |
| Level 07 (`07 RECALL`) access & position | **PASS** | Moved to `(0, -19.9, -18)` with `deadIsolated = false` and intact Phase state. *(Note: full visual playthrough of `07 RECALL` tape banks remains recommended for manual pass.)* |
| Fatal death & 6.5 s clinical cinematic | **PASS** | `hum:TakeDamage(200)` fired `PlayerCaptured` → `DeathSpectateController` enabled (`AftershiftDeathGui.Enabled = true`, `DeathBlur`, `DeathGrade`, `DeathMuffle` all active). Live screenshot verified full-screen `#0A0F12` backdrop reading `MERIDIAN BIOTECH / EMPLOYEE STATUS: DISCONTINUED / Your absence has been recorded. No associates reached Lift 06.` with `[INITIATE NEXT SHIFT]` and `[RETURN TO RECRUITMENT]` — **zero Lobby bleed-through**. |
| Dead auto-respawn isolation | **PASS** | After fixing `task.defer` inside `PlayerStateService.bindCharacter`, dead auto-respawn pinned cleanly to `(0, -140, 0)` with `deadIsolated = true`, `deadAnchored = true`. |
| `RETURN TO RECRUITMENT` cleanup | **PASS** | After fixing `PlayerStateService.releaseCharacter`, returning to Lobby cleared `deathGuiEnabled = false`, `deadIsolated = false`, `rootAnchored = false`, `hasBlur = false`, `hasGrade = false`, `hasMuffle = false`, `CameraType = Custom`, and placed player back at `(-5.66, 4.10, 186.88)`. |
| Console cleanliness (Neon scripts) | **PASS** | Zero errors and zero `Player:Move` warnings after adding the humanoid guard in `AftershiftDeathHold`. |

### Pre-Existing / Cross-Agent Console Diagnostics Observed
- `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` (3× — pre-existing base-place asset reference, unrelated to Neon code).
- `Failed to create empty EditableMesh that was requested due to reaching memory budget limits.` (observed on the first run — attributable to Codex's uncommitted `HeroAssets.client.luau` / `Index06Mesh.luau` / `M06Mesh.luau`; handed off in `docs/AGENT_HANDOFF.md`, untouched).
- Minor note: `walkSpeed` sampled `12` immediately after `ReturnToLobby` during the death recovery probe (`LobbyWalkSpeed` is `16`). Worth double-checking during manual movement QA.

---

## 3. Not Yet Tested / Honest Unverified Scenarios

- **2–4 concurrent human clients:** Teammate spectate cycling (`A`/`D`, `L1`/`R1`, touch), dynamic spectate auto-switch on teammate death/escape, and live multi-player `04 WATCH` Exterior Override + disconnect auto-recheck require a multi-client Studio Server & Clients session or published test server.
- **Full uninterrupted manual 20–30 min walkthrough:** Automated Studio tests exercised opening film, skip, ClockIn, Level 07 coordinates, death cinematic, void isolation, and Lobby return. A human playtest covering every puzzle (`TERM-01`, `DOC-01`, `EQ-01`, `MACH-01`, `EV-01`, `EV-02`, `CCTV-04`, `OVR-04`, `LIFT / 06`) and pacing feel is still recommended before widening alpha.
- **Device & accessibility matrix:** Touch buttons on Spectate/Death/Opening Film, gamepad focus traversal, and `GuiService.ReducedMotionEnabled` visual feel need device-emulator or hardware checks.
- **Live Roblox services:** `TeleportAsync` reserved servers (`LOBBY_PLACE_ID = 0`, `STORY_PLACE_ID = 0`), cross-session `DataStoreService` persistence, and production `AudioTextToSpeech` quotas remain untested until published.
