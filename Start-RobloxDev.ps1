param(
	[switch]$ServerOnly,
	[switch]$SkipStudio,
	[switch]$SkipAntigravity,
	[switch]$SkipCodex
)

$ErrorActionPreference = "Stop"
$ProjectRoot = $PSScriptRoot
$LocalDir = Join-Path $ProjectRoot ".local"
New-Item -ItemType Directory -Force -Path $LocalDir | Out-Null

$RokitBin = Join-Path $env:USERPROFILE ".rokit\bin"
$GitHubCliBin = Join-Path $env:LOCALAPPDATA "Programs\GitHub CLI\bin"
$env:PATH = "$RokitBin;$GitHubCliBin;$env:PATH"

$requiredCommands = @("git", "gh", "rokit", "rojo", "wally", "selene", "stylua", "luau-lsp", "lune")
foreach ($name in $requiredCommands) {
	if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
		throw "Missing required command: $name. Run .\scripts\check.ps1 after installing the toolchain."
	}
}

$RojoPort = 34872
$PidFile = Join-Path $LocalDir "rojo-serve.pid"
$LogSuffix = Get-Date -Format "yyyyMMdd-HHmmss"
$StdoutLog = Join-Path $LocalDir "rojo-serve-$LogSuffix.log"
$StderrLog = Join-Path $LocalDir "rojo-serve-$LogSuffix.err.log"

function Get-RojoListener {
	return Get-NetTCPConnection -LocalPort $RojoPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
}

$listener = Get-RojoListener
if ($listener) {
	$storedPid = 0
	if (Test-Path -LiteralPath $PidFile) {
		$pidText = (Get-Content -Raw -LiteralPath $PidFile).Trim()
		[void][int]::TryParse($pidText, [ref]$storedPid)
	}
	$owner = Get-CimInstance Win32_Process -Filter "ProcessId = $($listener.OwningProcess)" -ErrorAction SilentlyContinue
	if ($storedPid -eq $listener.OwningProcess -and $owner -and $owner.CommandLine -match '(?i)rojo(?:\.exe)?"?\s+serve') {
		Write-Host "Rojo already serves this project on 127.0.0.1:$RojoPort (PID $storedPid)."
	} else {
		throw "Port $RojoPort is already owned by another process. It was left untouched."
	}
} else {
	$rojoManifest = Select-String -Path (Join-Path $ProjectRoot "rokit.toml") -Pattern '^\s*rojo\s*=\s*"([^/]+)/([^@"]+)@([^"]+)"' | Select-Object -First 1
	if (-not $rojoManifest) {
		throw "The Rojo tool pin was not found in rokit.toml."
	}
	$rojoGroups = $rojoManifest.Matches[0].Groups
	$rojoOwner = $rojoGroups[1].Value
	$rojoRepo = $rojoGroups[2].Value
	$rojoVersion = $rojoGroups[3].Value
	$RojoCommand = Join-Path $env:USERPROFILE ".rokit\tool-storage\$rojoOwner\$rojoRepo\$rojoVersion\rojo.exe"
	if (-not (Test-Path -LiteralPath $RojoCommand)) {
		throw "Pinned Rojo executable was not found at $RojoCommand. Run .\scripts\check.ps1 first."
	}
	$server = Start-Process -FilePath $RojoCommand -ArgumentList @("serve", "default.project.json") -WorkingDirectory $ProjectRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput $StdoutLog -RedirectStandardError $StderrLog
	Set-Content -LiteralPath $PidFile -Value $server.Id -NoNewline
	for ($attempt = 0; $attempt -lt 30; $attempt++) {
		Start-Sleep -Milliseconds 500
		$listener = Get-RojoListener
		if ($listener -and $listener.OwningProcess -eq $server.Id) {
			break
		}
		if ($server.HasExited) {
			break
		}
	}
	if (-not $listener -or $listener.OwningProcess -ne $server.Id) {
		$stdout = if (Test-Path $StdoutLog) { Get-Content -Raw $StdoutLog } else { "" }
		$stderr = if (Test-Path $StderrLog) { Get-Content -Raw $StderrLog } else { "" }
		if (-not $server.HasExited) {
			Stop-Process -Id $server.Id -ErrorAction SilentlyContinue
		}
		throw "Rojo did not start on 127.0.0.1:$RojoPort. $stdout $stderr"
	}
	Write-Host "Started Rojo on 127.0.0.1:$RojoPort (PID $($server.Id))."
}

if (-not $ServerOnly) {
	if (-not $SkipStudio -and -not (Get-Process -Name RobloxStudioBeta -ErrorAction SilentlyContinue)) {
		$Studio = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxStudioBeta.exe" -ErrorAction SilentlyContinue |
			Sort-Object LastWriteTime -Descending |
			Select-Object -First 1
		if ($Studio) {
			Start-Process -FilePath $Studio.FullName
			Write-Host "Started Roblox Studio."
		} else {
			Write-Warning "Roblox Studio executable was not found."
		}
	}
	if (-not $SkipAntigravity) {
		$AntigravityExe = Join-Path $env:LOCALAPPDATA "Programs\antigravity\Antigravity.exe"
		if (Test-Path -LiteralPath $AntigravityExe) {
			Start-Process -FilePath $AntigravityExe -ArgumentList @($ProjectRoot) -WorkingDirectory $ProjectRoot
			Write-Host "Opened the project in Google Antigravity."
		} else {
			Write-Warning "Google Antigravity executable was not found."
		}
	}
	if (-not $SkipCodex) {
		$CodexPidFile = Join-Path $LocalDir "codex-cli-terminal.pid"
		$CodexPid = 0
		if (Test-Path -LiteralPath $CodexPidFile) {
			[void][int]::TryParse((Get-Content -Raw -LiteralPath $CodexPidFile).Trim(), [ref]$CodexPid)
		}
		$CodexTerminal = if ($CodexPid -gt 0) {
			Get-CimInstance Win32_Process -Filter "ProcessId = $CodexPid" -ErrorAction SilentlyContinue
		} else {
			$null
		}
		if (-not $CodexTerminal -or $CodexTerminal.CommandLine -notmatch "Launch-Codex\.ps1") {
			$terminal = Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList @("-NoExit", "-File", (Join-Path $ProjectRoot "scripts\Launch-Codex.ps1")) -WorkingDirectory $ProjectRoot -PassThru
			Set-Content -LiteralPath $CodexPidFile -Value $terminal.Id -NoNewline
			Write-Host "Started Codex CLI in a separate PowerShell window."
		} else {
			Write-Host "Codex CLI terminal is already open for this workspace."
		}
	}
}

Write-Host "Tool commands: $($requiredCommands -join ', ')"
Write-Host "Rojo endpoint: 127.0.0.1:$RojoPort"
Write-Host "If needed, connect the Rojo Studio plugin to 127.0.0.1:$RojoPort."
Write-Host "Studio MCP requires an open place and its Studio MCP setting enabled."
