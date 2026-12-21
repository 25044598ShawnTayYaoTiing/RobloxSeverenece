$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectRoot
$env:PATH = "$env:USERPROFILE\.rokit\bin;$env:PATH"
stylua src
if ($LASTEXITCODE -ne 0) {
	throw "StyLua formatting failed with exit code $LASTEXITCODE"
}
Write-Host "Luau sources formatted."