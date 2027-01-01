# The pictures for the App Store, played by the real game, as large as an iPhone Pro Max: tools\store.ps1 <folder>
param([Parameter(Mandatory)][string]$Out)
$root = Split-Path $PSScriptRoot; $love = Join-Path (Split-Path $root) "love\install\lovec.exe"
New-Item -ItemType Directory -Force $Out | Out-Null; Remove-Item (Join-Path $Out "*.png") -ErrorAction SilentlyContinue
$set = @{ PLAY_NAME = "chromatic-flow-store"; PLAY_SCALE = 3; PLAY_W = 1320; PLAY_H = 2868; PLAY_TOP = 62; PLAY_BOTTOM = 34 }
foreach ($k in $set.Keys) { Set-Item "Env:$k" $set[$k] }
Push-Location $root; & $love tools/play store (Resolve-Path $Out).Path | Out-Host; Pop-Location
foreach ($k in $set.Keys) { Remove-Item "Env:$k" }
# Apple takes none with an alpha channel
python -c "import sys,glob; from PIL import Image; [Image.open(f).convert('RGB').save(f) for f in glob.glob(sys.argv[1] + '/*.png')]" (Resolve-Path $Out).Path
