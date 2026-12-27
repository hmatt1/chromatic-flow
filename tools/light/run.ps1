# tools\light\run.ps1 shots <folder> [scenes] | bench <folder> | watch [scene] [method]: see main.lua
$root = Split-Path (Split-Path $PSScriptRoot)
$love = Join-Path (Split-Path $root) "love\install\lovec.exe"
Push-Location $root
& $love tools/light @args | Out-Host
Pop-Location
