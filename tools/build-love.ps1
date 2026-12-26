# Builds LÖVE 12 from its source for this computer; 12 isn't released yet. Needs git and Visual
# Studio 2022 with C++. The first time takes about ten minutes.
#   tools\build-love.ps1            into the folder "love" next to this repository
# To move to a newer LÖVE, change the two commits. Take one where their own tests passed:
#   https://github.com/love2d/love/actions?query=branch%3Amain
param([string]$Folder = (Join-Path (Split-Path (Split-Path $PSScriptRoot)) "love"))
$ErrorActionPreference = "Stop"
$love, $libraries = "cd273035e", "14937cda16712142223af85301d261153a35719b"

function Get-Source($url, $to, $commit) {
    if (-not (Test-Path $to)) { git clone -q $url $to }
    git -C $to fetch -q
    git -C $to checkout -q $commit
    if ($LASTEXITCODE) { throw "no commit $commit in $url" }
}
Get-Source "https://github.com/love2d/megasource.git" $Folder $libraries
Get-Source "https://github.com/love2d/love.git" (Join-Path $Folder "libs\love") $love

$cmake = (Get-Command cmake -ErrorAction SilentlyContinue).Source
$studio = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -property installationPath
$its = Join-Path $studio "Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
if (Test-Path $its) { $cmake = $its }
Remove-Item Env:NoDefaultCurrentDirectoryInExePath -ErrorAction SilentlyContinue      # LuaJIT's build needs it unset
& $cmake -S $Folder -B "$Folder\build" -G "Visual Studio 17 2022" -A x64 --install-prefix "$Folder\install"
if ($LASTEXITCODE) { throw "configuring failed" }
& $cmake --build "$Folder\build" --config Release --target install --parallel
if ($LASTEXITCODE) { throw "building failed" }
& "$Folder\install\lovec.exe" --version