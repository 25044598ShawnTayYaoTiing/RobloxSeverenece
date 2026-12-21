# Project instructions

## Agent roles and source ownership

- Codex is the primary implementation and integration agent. Make persistent code changes in local files under src/, run the checks, and reconcile the resulting Studio state.
- Antigravity is the independent reviewer and secondary development agent. Review the local diff and report findings first. Make code changes only when the user or Codex explicitly assigns implementation work, and coordinate through a separate branch or a clearly separated change set.
- Never let both agents edit the same files concurrently. Git history and the local files are the source of truth.
- Persistent Rojo-managed scripts are edited locally. Use the Roblox Studio MCP server for inspection, hierarchy queries, diagnostics, screenshots, playtesting, and temporary scene operations. Do not use MCP to edit a persistent script that is mapped from src/.
- Roblox Studio owns maps, environments, terrain, and other unmanaged assets. Keep Workspace and service roots unmapped to source. The project file uses $ignoreUnknownInstances on service roots so Studio-owned objects survive Rojo sync.

## Rojo and Studio sync

- Use the Rojo plugin and the local rojo serve process as the only live source sync for src/.
- Do not enable Roblox Script Sync for this project while Rojo is serving. Do not run a second script-sync system against the same folders.
- Do not place hand-authored code inside ServerScriptService.Server, StarterPlayerScripts.Client, ReplicatedStorage.Shared, or the mapped test folders in Studio. Those folders are owned by local source.
- Keep Rojo service roots and Workspace set to preserve unknown instances. Never broaden the $path mappings to an entire service.

## Roblox architecture and security

- Keep gameplay authoritative on the server. Treat every client argument, remote call, attribute, and replicated value as untrusted input.
- Validate type, range, ownership, permissions, and state on the server before acting on remote requests. Add per-player rate limits and clean them up when players leave. Never let the client decide currency, rewards, damage, purchases, or saved progress.
- Prefer small, typed RemoteEvents or RemoteFunctions with documented request and response shapes. Avoid synchronous RemoteFunctions for high-volume or latency-sensitive gameplay.
- Keep shared modules free of server-only secrets and privileged actions. Keep DataStore calls on the server; use schema versions, pcall, bounded exponential backoff, UpdateAsync for concurrent state changes, idempotent writes, and respect request budgets.
- Handle multiplayer joins, leaves, retries, duplicate requests, and concurrent sessions. Key player data by UserId, not display name, and release per-player connections and cached state on PlayerRemoving.

## Quality and supported devices

- Prefer current Roblox APIs and Creator Hub guidance over outdated patterns. Do not add deprecated APIs.
- Keep work efficient for mobile and desktop: avoid unnecessary polling, unbounded loops, large per-frame allocations, excess instances, and oversized network payloads. Use streaming and profiling where they fit the game.
- Make UI responsive to narrow touch screens, desktop mouse and keyboard, and gamepad where relevant. Use readable text, safe-area-aware layouts, clear interaction states, and TextService filtering for user-generated text.
- Do not assume local single-player play is sufficient. Test the server and client path, inspect console output, and capture a Studio screenshot when the change has visible UI.

## Build, test, and review

- Run .\scripts\check.ps1 before handing off implementation changes. It installs the pinned local toolchain, checks formatting and lint, runs Luau type analysis, builds the Rojo project, and executes local Luau tests.
- Engine-dependent tests run in Studio Play mode through the MCP server. Keep test modules under src/tests/; the Studio runner lives under ServerStorage.UnitTest and must remain disabled unless deliberately launched.
- Inspect the Git diff and git status before commits. Keep main stable and use feature/<short-name> branches for game changes. Never force-push, publish an experience, create a remote repository, or expose credentials without explicit user authorization.
- Prefer small changes with a reviewable diff. Report actual test results and any environment limitation; do not describe an unrun check as passing.
## Shared AFTERSHIFT build

Codex and Antigravity use C:\RobloxProjects\.local\worktree-integrated on feature/aftershift-alpha. Open only AFTERSHIFT_InternalAlpha.rbxl there. Check git status before work. Codex owns integration and builds. Antigravity reviews the diff first and reports findings. Coordinate separate edits before writing. Preserve Studio-owned changes before rebuilding. Run scripts\check.ps1 and python src/art/export.py from that worktree. Do not copy the result to alternate play files or resurrect legacy paths.

Use Rojo to iterate in the same official place. For checks use `python src/art/export.py --check`. For multiplayer follow docs/INTERNAL_ALPHA.md in the integrated worktree. Never use Save As, copy builds, or create a new Roblox experience. If the place is locked or changed, preserve it and coordinate with the other agent.
