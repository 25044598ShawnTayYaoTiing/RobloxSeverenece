# AFTERSHIFT environment handoff

The visual milestone is closed on feature/aftershift. No art expansion, publishing or paid generation is required. [Asset inventory and screenshots](../src/art/README.md) cover the two-floor tour, separate Recruitment Atrium and 47 Blender collections. Preserve the native place, Blender file, Cube source, screenshots and generators together.

## Integration baseline

The verified gameplay branch is feature/aftershift-gameplay at 8e5accd. Its docs/GAMEPLAY_CONTRACT.md matched the working copy byte for byte (Git blob fea941ac8069f030d39434d61f0e33d76bf7e9c7). Use the gameplay branch as the authority for future contract changes.

| Build | Contents and intended use |
| --- | --- |
| AFTERSHIFT.rbxl | Committed offline exploration snapshot. Spawn in Annex 06. Includes Recall 07, lift controls and demo readers. No gameplay doors or lobby. Do not use this map alone with the story scripts. Its clock tag disables the greybox fallback. |
| .local/Recruitment.rbxl | Generated compatibility preview with the lobby, all eight gates, gameplay services, client controllers and environment scripts. This ignored local artifact is reproducible from the two branches. |
| Integrated export | The merged project must use the integrated command below. A plain Rojo build contains scripts and deliberately omits the Studio-owned map. |

## Verified merge procedure

1. Work on a separate integration branch. The merge rehearsal found one conflict in src/client/Bootstrap.client.luau. Keep the complete version from Neon at 8e5accd. The tour version returns early on finding the Annex and would prevent the story HUD, camera, lobby and audio from starting. Keep the environment server modules Annex, CabZone and LiftController alongside Neon’s Services. Do not copy a second set of modules.
2. Keep Workspace and service roots unmapped and preserve unknown instances. Use only the Rojo plugin and one matching serve process for live script sync. Disconnect the standalone tour source before connecting the merged project. Keep Studio Script Sync off. Do not edit mapped scripts in Studio.
3. From the repository root run the checks and export a new file. Keep any Studio-authored edits separately before rebuilding. The exporter constructs a fresh snapshot and does not import changes from an open Studio tab.

Before merge, from the environment checkout with the gameplay worktree present

    .\scripts\check.ps1
    lune run src/tests/CabZone.luau
    python src/art/export.py .local/Recruitment.rbxl .local/worktree-gameplay/default.project.json

After resolving the merge, from the integrated checkout

    .\scripts\check.ps1
    lune run src/tests/CabZone.luau
    python src/art/export.py .local/Integrated.rbxl --integrated

4. Open the newly generated place in Studio. Confirm a single AFTERSHIFT root and no AftershiftGreybox. Test Solo deployment from the atrium, the south kiosk, L1 door access and a round trip to Recall. Keep the Studio runner disabled outside deliberate Play tests. Leave both place IDs at zero for local transitions. Live teleport configuration and publishing are outside this milestone.

## Evidence and boundaries

- The exporter reads the contract tables, reloads the serialized place and validates all 19 tag categories, required fields, optional field types when present, tagged part anchoring, object IDs, clearance assignments, three queue modes, eight named NPC markers, door travel and three cinematic markers. It checks data compatibility. Runtime use of optional camera markers depends on the gameplay controller.
- The pre-merge and isolated merged builds each contained 3,411 environment descendants and 27 prompts before server startup. The gameplay service owns TERM-01 and attaches its prompt. The standalone snapshot has 3,108 descendants and 28 prompts. Service-created prompts can increase counts in Play.
- The isolated merge rehearsal used Neon’s client bootstrap and passed formatting, lint, type analysis, Rojo build and ten local tests. No live branch merge was performed. The environment has ten additional occupancy boundary checks.
- In Studio the standalone geometry passed 17 walking checks. The Index pathfinder can prefer the central route. The suite checks the rear path in two segments. Lifts transfer eligible passengers between stationary cabins after closing the doors. They do not simulate a moving shaft.
- A temporary Phase 2 scene with the gameplay services passed five Studio tests. Solo deployed to Annex 06, the kiosk advanced the shift, Index opened and Assay stayed restricted at L1. The temporary scene was removed. This was not a full playthrough of the final merged binary.
- Unverified scenarios include a full chapter through victory or failure, concurrent lift users, public and private parties, reconnects, multi-user override, NPC navigation during lockdown, persistence and reserved-server teleports. Mobile, gamepad and sustained multiplayer performance need device testing. The Studio console also reported an unresolved asset-type mismatch for 203785492. No authored facility geometry references that asset.
