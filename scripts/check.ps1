param(
	[switch]$RefreshRobloxDefinitions
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectRoot

$RokitBin = Join-Path $env:USERPROFILE ".rokit\bin"
$GitHubCliBin = Join-Path $env:LOCALAPPDATA "Programs\GitHub CLI\bin"
$env:PATH = "$RokitBin;$GitHubCliBin;$env:PATH"

function Invoke-Checked {
	param(
		[string]$Name,
		[string]$Command,
		[string[]]$Arguments
	)

	Write-Host "== $Name =="
	& $Command @Arguments
	if ($LASTEXITCODE -ne 0) {
		throw "$Name failed with exit code $LASTEXITCODE"
	}
}

$requiredCommands = @("git", "gh", "rokit", "rojo", "wally", "selene", "stylua", "luau-lsp", "lune")
foreach ($name in $requiredCommands) {
	if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
		throw "Required command is not available on PATH: $name"
	}
}
foreach ($name in $requiredCommands) {
	Invoke-Checked "$name version" $name @("--version")
}

Invoke-Checked "Install pinned toolchain" "rokit" @("install")
Invoke-Checked "Install Wally dependencies" "wally" @("install")

$LocalDir = Join-Path $ProjectRoot ".local"
New-Item -ItemType Directory -Force -Path $LocalDir | Out-Null
$Definitions = Join-Path $LocalDir "globalTypes.PluginSecurity.d.luau"
if ($RefreshRobloxDefinitions -or -not (Test-Path -LiteralPath $Definitions)) {
	Write-Host "Download current Roblox Luau definitions"
	Invoke-WebRequest -Uri "https://luau-lsp.pages.dev/type-definitions/globalTypes.PluginSecurity.d.luau" -OutFile $Definitions -UseBasicParsing
	if ((Get-Item -LiteralPath $Definitions).Length -lt 100000) {
		throw "The Roblox type definitions download was unexpectedly small."
	}
}
$SourceMap = Join-Path $LocalDir "sourcemap.json"
Invoke-Checked "Generate Rojo sourcemap" "rojo" @("sourcemap", "default.project.json", "--output", $SourceMap)
Invoke-Checked "Check StyLua formatting" "stylua" @("--check", "src")
Invoke-Checked "Run Selene static analysis" "selene" @("src")
Invoke-Checked "Run Roblox Luau type analysis" "luau-lsp" @(
	"analyze",
	"--platform",
	"roblox",
	"--sourcemap",
	$SourceMap,
	"--definitions",
	"@roblox=$Definitions",
	"src"
)
Invoke-Checked "Run local Luau tests" "lune" @("run", "scripts/lune-tests.luau")

$BuildPath = Join-Path $LocalDir ("verify-" + [Guid]::NewGuid().ToString("N") + ".rbxlx")
try {
	Invoke-Checked "Build Rojo place" "rojo" @("build", "default.project.json", "--output", $BuildPath)
	if (-not (Test-Path -LiteralPath $BuildPath) -or (Get-Item -LiteralPath $BuildPath).Length -lt 1000) {
		throw "Rojo reported a build but the output file is missing or too small."
	}
	Write-Host "Build artifact verified ($((Get-Item -LiteralPath $BuildPath).Length) bytes)."
}
finally {
	$FullBuildPath = [System.IO.Path]::GetFullPath($BuildPath)
	$FullLocalPath = [System.IO.Path]::GetFullPath($LocalDir) + [System.IO.Path]::DirectorySeparatorChar
	if ($FullBuildPath.StartsWith($FullLocalPath, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $FullBuildPath)) {
		Remove-Item -LiteralPath $FullBuildPath -Force
	}
}

Write-Host "All local checks passed."