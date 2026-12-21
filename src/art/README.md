# AFTERSHIFT · Annex 06

Open the root AFTERSHIFT.rbxl in Studio. This is an offline place snapshot. Use Play and hold E near a green terminal, sample reader or lift panel. Call either lift, walk to the back panel and hold E to travel between 06 and 07. The doors use server-side tweens. Travel transfers riders between stationary cabins after the doors close. A blocked doorway or occupied destination prevents transfer. The surveillance bank shows lost feeds by design.

## Art direction

An employee loses two minutes in a corridor between two clocks. Each clock is plausible alone. Together they disagree. Repeated amber paths mark the only route that never leaves the building. Tobacco veneer, putty enamel and teal fabric separate administrative space from the colder instrument wing. For a corridor shot, stand at (0, 6, 4) looking toward negative Z. Keep the horizon level. Move off the central axis in offices to let chair backs partially hide the next desk.

[Jeremy Hindle on scale and sparse desks](https://www.filmindependent.org/blog/creating-the-singular-disquieting-aesthetic-of-severance-with-emmy-winning-production-designer-jeremy-hindle/) informed the space between workstations. [Hindle on architectural influences](https://www.motionpictures.org/2022/06/severance-production-designer-jeremy-hindle/) informed the repeated bays. [Jessica Lee Gagné on overhead sources](https://www.panavision.com/highlights/highlights-detail/in-lieu-of-lumon) informed the luminous ceiling grid.

## Kit inventory

The two levels occupy an 80 by 116 stud footprint. Level 07 is 24 studs below 06. The main spine connects two return corridors. Departments have eight-stud main entrances and seven-stud rear openings. The floor sits at approximately Y 1.1. The authored scene contains 2,403 anchored parts, 48 point lights, 195 text surfaces and 28 prompts in 239 groups. Duplicate groups in Studio for new rooms. Keep the Annex attribute set to 6 on the root. Server prompt binding runs once on startup.

| Zone | Contents | Studio capture |
| --- | --- | --- |
| Spine | Two chronometers, route signs, wood baffles, suspended troffers and two lift lobbies | [Concourse](Concourse.jpg) |
| 01 Index | Four CRT workstations, keyboards, paper stacks, cups, swivel chairs and file banks | [Index](Index.jpg) |
| 02 Audit | Four workstations with asymmetric fabric dividers and pinned sheets | [Audit](Audit.jpg) |
| 03 Assay | Four instrument benches, twenty vials and two banks of specimen cylinders | [Assay](Assay.jpg) |
| 04 Watch | Four operator stations and ten offline camera displays | [Watch](Control.jpg) |
| Personnel lifts | Paired cabins, side rails, light strips and sliding doors | [Open cab](Lift.jpg) |
| 07 Recall | Observation bays, pulse monitors, infusion stands, tape racks and laboratory stations | [Observation ward](Telemetry.jpg) |

Annex.blend contains 47 asset collections generated from the same dimensions. One Blender unit represents one stud. The collections use beveled geometry and flat color swatches. Roblox supplies surface lettering, lights, materials and interactions. No mesh uploads or paid services are required. Blender MCP arranged and verified the asset collections. The Blender library contains the original Cube phone and a separate native proxy. Meshy was skipped by request. The milestone requires no further prop generation.

## Rebuild

Run from the Git root with a writable .local directory. Run scripts/check.ps1 first. Use python src/art/export.py to regenerate the snapshot from the Rojo build and annex.py. This overwrites AFTERSHIFT.rbxl. To preserve a working map, supply a different output path such as python src/art/export.py .local/preview.rbxl. The export checks the serialized descendant count and prompt count. Run Blender in background with --factory-startup --python src/art/library.py to recreate the asset file. install.txt is the scene construction body used by the offline exporter and the initial Studio import. Keep art outside Rojo mappings.

Run lune run src/tests/CabZone.luau for ten occupancy boundary cases. The project check script and Studio runner cover the existing greeting. Manual Studio testing confirmed the terminal response on server and client. Studio also passed 17 non-jumping route tests, a round trip with the north lift and an interrupted departure through the south doorway. These tests used one player. Multiplayer load, mobile rendering and gamepad navigation have not been profiled. An asset-type warning referencing 203785492 appeared during testing. No facility geometry references that ID.


## New assets and provenance

[Clock station](ClockIn.jpg) sits on the east wall beside the south lift. The main spine also contains two ceiling cameras. Seven labelled plinths, a calibration unit and an extraction panel provide targets for the gameplay systems.

[Extension 000](Receiver.jpg) appears in Watch and the [north telephone alcove](Alcove.jpg). Receiver.glb is a free, anonymous generation from the [official Roblox Cube demo](https://huggingface.co/spaces/Roblox/cube3d-interactive). Prompt used: "A single vintage office desk telephone with a curved handset on top of a low rectangular push button base, 1970s industrial design". The original has 19,061 vertices and 38,216 triangles. The Blender asset has a non-destructive decimation modifier. The Roblox version traces its silhouette with 23 native parts per phone and a four-part wall station. It is decorative.

## Gameplay integration

See [the milestone handoff](../../docs/ENVIRONMENT_HANDOFF.md) for the verified contract, merge resolution and release limitations.

The environment branch provides the default exploration place. Interactive tasks belong to the separate gameplay project. To build a local compatibility preview, pass the gameplay project as the second argument after the output path.

    python src/art/export.py .local/Recruitment.rbxl .local/worktree-gameplay/default.project.json

The command expects Neon?s gameplay checkout at .local/worktree-gameplay, including docs/GAMEPLAY_CONTRACT.md. The reviewed revision is 8e5accd. No gameplay files were changed. The exporter uses that project's server and client, copies the Annex and elevator scripts, removes the demo prompt from TERM-01 and places eight sliding doors. Both the main and rear openings are covered. The preview passed tag counts after serialization for all 19 categories. The Solo transition and the first shift objective were tested with the Phase 2 services. Full completion and multiplayer remain unverified. Check the separate gameplay branch contract before applying this to future revisions.

## Studio measurements

SurfaceGui.MaxDistance follows label width, from 14 to 65 studs. In the same one-client test before adding the two phones, with the player at (0,4,40), SceneAnalysisService reported the following snapshots. Counts vary by view, avatar visibility and frame. These samples are not mobile or multiplayer benchmarks.

| View | Total draw calls before / after | UI draw calls before / after |
| --- | --- | --- |
| Concourse | 75 / 38 | 53 / 13 |
| Index | 36 / 17 | 24 / 3 |
| Watch | 53 / 44 | 25 / 14 |
| Recall | 38 / 27 | 17 / 3 |

The final standalone scene passed 17 path queries with jumping disabled. Studio reported 3,108 descendants under AFTERSHIFT, including 48 tagged lights and one clock-in station.


## Recruitment Atrium

[Studio Play screenshot](Atrium.jpg). The gameplay preview includes this 62 by 52 stud hall. It is omitted from the standalone Annex tour. A ribbed reception counter and lounge flank the public route. The three queue pods have individual number, color and mode cues. The spawn marker is at X 0, Z 186.

The preview includes eight staff and coworker markers, three cinematic markers and three queue pads. The exporter checks queue mode uniqueness, staff IDs and door travel after loading the serialized place. A Studio geometry test confirmed the spawn and all three paths from it without jumping. A separate temporary scene test with the Phase 2 gameplay services verified Solo deployment to the south lift. Clocking in advanced the client HUD to Routine. At L1 the Index door opened while the Assay door remained closed. All five Studio tests passed. The temporary map was removed after testing. This test did not exercise multiplayer, end-to-end victory, or the separate local preview file itself.

An archive of the gameplay branch must include default.project.json, src and docs/GAMEPLAY_CONTRACT.md. Pass the extracted project file as the second argument.


## Route checks

The [rear directory and cabinet](Return.jpg) sit along an eight-stud service passage. In Studio Play mode, run the existing server test runner with the AnnexRoutes filter to exercise 17 routes in the standalone place. The case skips maps with access-controlled doors. Each sector has a main entrance, corridor, rear threshold and lower-floor test. A final test covers the lower spine.

The Index pathfinder sometimes selects the main approach from the north lift. The suite checks the passage and rear doorway as separate segments with distance limits so an alternate path through the main corridor cannot hide a blocked entrance. For scripted patrols requiring this specific route, include a waypoint at (-33, 4, -44).
