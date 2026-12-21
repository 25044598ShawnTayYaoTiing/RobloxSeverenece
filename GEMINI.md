Read AGENTS.md before any AFTERSHIFT work.
## Shared AFTERSHIFT build

Codex and Antigravity use C:\RobloxProjects\.local\worktree-integrated on feature/aftershift-alpha. Open only AFTERSHIFT_InternalAlpha.rbxl there. Check git status before work. Codex owns integration and builds. Antigravity reviews the diff first and reports findings. Coordinate separate edits before writing. Preserve Studio-owned changes before rebuilding. Run scripts\check.ps1 and python src/art/export.py from that worktree. Do not copy the result to alternate play files or resurrect legacy paths.

Use Rojo to iterate in the same official place. For checks use `python src/art/export.py --check`. For multiplayer follow docs/INTERNAL_ALPHA.md in the integrated worktree. Never use Save As, copy builds, or create a new Roblox experience. If the place is locked or changed, preserve it and coordinate with the other agent.
