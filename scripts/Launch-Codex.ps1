$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectRoot
$env:PATH = "$env:USERPROFILE\.rokit\bin;$env:LOCALAPPDATA\Programs\GitHub CLI\bin;$env:PATH"
codex .