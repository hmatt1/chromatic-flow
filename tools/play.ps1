# Plays a script of tools/play/scripts.lua in the real game and puts the pictures on one sheet.
#   tools\play.ps1 controls              on a big iPhone
#   tools\play.ps1 controls -Small       on a small one
# Needs LÖVE 12 (build-love.ps1) and Python with Pillow. Prints where the sheet is.
param([string]$Script = "?", [switch]$Small, [int]$Columns = 6, [double]$Scale = 0.8, [string]$Love)
$root = Split-Path $PSScriptRoot
if (-not $Love) {             # the one from build-love.ps1, or else the installed one
    $Love = Join-Path (Split-Path $root) "love\install\lovec.exe"
    if (-not (Test-Path $Love)) { $Love = "C:\Program Files\LOVE\lovec.exe" }
}
# Every copy of the repo has its own pictures and its own save, so several can play at once
$env:PLAY_NAME = "$(Split-Path $root -Leaf)-play"
$out = Join-Path ([IO.Path]::GetTempPath()) $env:PLAY_NAME
Remove-Item -Recurse -Force $out -ErrorAction SilentlyContinue
New-Item -ItemType Directory $out | Out-Null
$env:PLAY_W, $env:PLAY_H = $(if ($Small) { 375, 667 } else { 390, 844 })
Push-Location $root
& $Love tools/play $Script $out | Out-Host
Pop-Location
if (Get-ChildItem $out -Filter *.png) { python (Join-Path $PSScriptRoot "sheet.py") $out $Columns $Scale }