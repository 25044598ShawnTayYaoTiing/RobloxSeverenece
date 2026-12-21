**AFTERSHIFT internal alpha** — Open [AFTERSHIFT_InternalAlpha.rbxl](AFTERSHIFT_InternalAlpha.rbxl). See the [integration and test notes](docs/INTERNAL_ALPHA.md).

# Roblox Studio starter

This is a partially Rojo-managed local project at C:\RobloxProjects.

src/server, src/client, and src/shared hold persistent code. The project maps only those code folders into dedicated Studio folders. Workspace and service roots preserve unknown Studio objects, so maps, environments, terrain, and other unmanaged assets remain Studio-owned.

## Daily startup

Run .\Start-RobloxDev.ps1 from PowerShell. It starts the local Rojo server, checks the toolchain, opens Roblox Studio if it is not already open, opens this folder in Antigravity, and launches Codex CLI in its own terminal.

On first use after installing the Rojo plugin, use the Rojo toolbar to connect to 127.0.0.1:34872. Keep Roblox Script Sync off for this project. The script does not alter or close an already open Studio place.

## Development workflow

1. Edit persistent scripts under src/ locally.
2. Keep maps, environments, and other unmanaged assets in Roblox Studio.
3. Use the Rojo plugin to sync the project into Studio.
4. Run .\scripts\check.ps1 for package install, format checks, lint, type analysis, Rojo build, Luau execution, and local tests.
5. Use Studio Play mode for engine-dependent tests. The unit test module is under ServerStorage.UnitTest; UnitTestRunner is disabled by default.
6. Review git diff and git status before committing. The repository starts local-only and has no remote configured.

## Toolchain

rokit.toml pins official stable releases for Rojo, Wally, Selene, StyLua, Luau LSP, Lune, and the Luau CLI. Wally dependencies belong in wally.toml; commit wally.lock, keep downloaded Packages/ ignored, and map Packages in default.project.json only when the project adds packages.

Use .\scripts\format.ps1 to apply StyLua formatting. Use .\Stop-RobloxDev.ps1 to stop the Rojo server started by the daily startup script.