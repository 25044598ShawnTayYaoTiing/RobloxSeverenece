**Historical integration report.** See [Internal alpha](INTERNAL_ALPHA.md) for the current build, rig architecture and verification.

# AFTERSHIFT — Final Integration Status

## Branch Preservation & Integration Branch

- `feature/aftershift` (environment milestone): preserved untouched at `7f2cd5c`.
- `feature/aftershift-gameplay` (Phase 1–2 gameplay): preserved untouched at `8e5accd`.
- `feature/aftershift-integrated` (final integration branch): combines both branches cleanly, keeping the full gameplay `src/client/Bootstrap.client.luau` alongside Astra's `Annex.server.luau`, `CabZone.luau`, `LiftController.luau`, and environment generators.

## Playable Integrated Build

- Generated artifact: `.local/AFTERSHIFT_Integrated.rbxl` (reproducible from `feature/aftershift-integrated` via):

```powershell
.\scripts\check.ps1
lune run src/tests/CabZone.luau
python src/art/export.py .local/AFTERSHIFT_Integrated.rbxl --integrated
```

## Integration Enhancements Completed

1. **Authored Cinematic Camera Markers**: `ShiftService` now reads Astra's tagged `AftershiftCinematicCamera` markers (`Arrival` Shots 1–2 and `Victory` Shot 1) with `LookAt` attributes before falling back to defaults.
2. **Evidence Clamping for 1–4 Players**: Clamps `evidenceTarget` to available tagged `AftershiftEvidence` instances on the active map (preventing 3–4 player softlocks when the map contains 2 evidence logs).
3. **Level 07 (Recall Ward) Discovery & Elevator Integration**: Two-way personnel lift travel (`Lift6N/7N`, `Lift6S/7S`) between Annex 06 and Recall 07 works alongside the `EXIT L3` extraction panel; descending into Recall 07 triggers a Chapter 1 narrative discovery beat, and The Proctor stays confined to Annex 06 so Recall 07 acts as a tactical refuge/route.
4. **Lighting-Safe Horror & Atrium Isolation**: `HorrorService` saves and restores Astra's calibrated live `Lighting.Brightness` (`0.35`) and restricts flickers/power outages to Annex 06 / Level 07 (`Z < 100`), keeping the Recruitment Atrium undisturbed.
5. **Door-Safe NPC & Proctor Navigation**: Raised spawn Y-offsets for Astra's `Y = 1.1` floor height, scoped room-safe local waypoints around `AftershiftNpcSpawn` markers, separated Lobby NPC nameplates, and skipped unreachable patrol waypoints behind closed doors in `EnemyAIService`.
6. **HUD Polish**: Repositioned `NotificationToast` cleanly above the bottom-left `EmployeeBadge` to prevent overlap during simultaneous consciousness disruption alerts.
7. **Articulated R15 Corporate Cast & Original Horror Model for The Proctor**:
   - Added `CharacterProfiles.luau`, `CharacterRigBuilder.luau`, and `NpcAnimator.luau` to generate full 15-part `Motor6D` R15 rigs with bespoke mid-century retro-corporate uniforms, hairstyles, facial expressions, accessories, Meridian Biotech ID badges, and procedural animations (`Idle`, `SternIdle`, `Walk`, `Work`/typing, `Sit`, `Talk`, `Flee`, `ProctorPatrol`, `ProctorPursue`, `ProctorAttack`).
   - Built all 8 named NPCs (**Clara Vance**, **Officer Gideon Rook**, **Toby Mercer**, **Director Aris Thorne**, **Dr. Nadia Kestrel**, **Elena Park**, **Marcus Bell**, **Daria Sato**), 2 background employees (**Mina Cho** in Recruitment Atrium lounge, **Hollis Grant** in `02 AUDIT`), and the 7.2-stud looming R15 horror rig for **The Proctor** (porcelain oval mask, dark metallic cowl, dynamic state-colored neon visor slit & compliance core, high coat collar, steel shoulder harness, elongated articulated hands).
   - Preserved players' personal Roblox avatars with optional Meridian ID badge & uniform lapel accent (`AvatarService.luau`).

## Verified vs. Live-Roblox Limitations

**Verified in Local Toolchain & Roblox Studio Play Mode (`AFTERSHIFT_Integrated.rbxl`):**
- `.\scripts\check.ps1` (StyLua, Selene `0/0`, `luau-lsp` strict Roblox `0` errors / `0` deprecated APIs, `10/10` Lune tests, Rojo build).
- `lune run src/tests/CabZone.luau` (`10/10` lift occupancy boundary checks).
- `python src/art/export.py ... --integrated` (`3,411` environment descendants, `27` pre-startup prompts, all `19` contract tag categories validated).
- Studio `RunUnitTest`: `8/8` passed (including `AftershiftIntegrated_Test` asserting single `AFTERSHIFT` root, no `AftershiftGreybox`, all 19 tags, and all 4 Level 06/07 lift cabins).
- End-to-end Play playthrough: Recruitment Atrium spawn (`Z = 186`, third-person preserved avatar + `MeridianBadge`) -> Solo deployment (`Z = 42`, first-person, 3 AI coworkers backfilled for 4/4 team) -> Clock-In (`Routine`) -> `DOOR-01` L1 open (`+9.3` studs) / `DOOR-03` L2 denied -> `TERM-01` interactive CRT modal -> `DOC-01` / `DROP-01` (`Anomalies`) -> `CARD-L2` -> `DOOR-03` open -> `MACH-01` -> Level 07 Recall Ward two-way lift round-trip (`Y = -20.7` -> `Y = 3.3`) -> `EV-01` (`Investigation`) -> `EV-02` (`Lockdown`) -> `CARD-L3` -> `OVR-04` (`Escape`) -> `EXIT L3` (`Victory`) -> `ReturnToLobby` (`CHAPTER 01: COMPLETED | SHIFTS CLEARED: 1`).

**Requires Live Published Roblox Testing (Not Verifiable in Single-Client Studio):**
- Multi-place `TeleportService` reserved servers (`Constants.LOBBY_PLACE_ID` and `Constants.STORY_PLACE_ID` remain `0` for local transitions until published).
- Live cloud `DataStoreService` reads/writes across separate servers (Studio uses automatic in-memory fallback when Studio API access is off).
- True 2–4 concurrent human client playtests (public/private party join codes, concurrent multi-player lift occupancy, multi-user `04 WATCH` override sync, mid-shift disconnects, and mobile/gamepad device profiling).
- Built-in Studio engine asset warning `ContentId: rbxassetid://203785492` (not referenced by any AFTERSHIFT script or environment asset).
