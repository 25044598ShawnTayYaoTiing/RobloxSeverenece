$ErrorActionPreference = "Stop"
$ProjectRoot = $PSScriptRoot
$PidFile = Join-Path $ProjectRoot ".local\rojo-serve.pid"
if (-not (Test-Path -LiteralPath $PidFile)) {
	Write-Host "No Rojo server PID is recorded for this workspace."
	exit 0
}

$ServerPid = 0
[void][int]::TryParse((Get-Content -Raw -LiteralPath $PidFile).Trim(), [ref]$ServerPid)
if ($ServerPid -le 0) {
	throw "The recorded Rojo PID is invalid; no process was stopped."
}
$listener = Get-NetTCPConnection -LocalPort 34872 -State Listen -ErrorAction SilentlyContinue |
	Where-Object { $_.OwningProcess -eq $ServerPid } |
	Select-Object -First 1
$processInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $ServerPid" -ErrorAction SilentlyContinue
if (-not $listener -or -not $processInfo -or $processInfo.CommandLine -notmatch '(?i)rojo(?:\.exe)?"?\s+serve') {
	throw "PID $ServerPid is not the Rojo server recorded for this project; no process was stopped."
}

Stop-Process -Id $ServerPid
Remove-Item -LiteralPath $PidFile -Force
Write-Host "Stopped this workspace's Rojo server (PID $ServerPid)."
