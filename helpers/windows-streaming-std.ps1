#Requires -Version 7.3
# Build the Windows streaming std separately. Nothing is installed into the compiler.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $BuildRoot
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (-not $IsWindows) { throw 'Use this helper on Windows.' }
$base = '41b020de0f8213cccfbd1d538d937ca0eb4b9c1a'
$change = '7352f74b360e84a7307298e9c6a71286a68d8a65'
if ((blood --version) -notmatch '^blood 0\.0\.24\b' -or
    (Get-Content -Raw -LiteralPath "$PSScriptRoot/../package.blood") -notmatch 'toolchain: "0\.0\.24"') {
    throw 'Recheck the streaming patch against the new Blood toolchain first.'
}

# Use a fresh directory, so no switches, files or caches in the user's checkout change.
$root = (New-Item -ItemType Directory -Path $BuildRoot).FullName
$source = Join-Path $root 'source'
$patch = Join-Path $root 'streaming.patch'
$store = Join-Path $root 'std-store'
git init --quiet $source
git -C $source config core.autocrlf false
git -C $source fetch --no-tags --depth=1 https://github.com/anomalyco/blood.git $base
git -C $source fetch --no-tags --depth=2 https://github.com/rippe77/blood.git $change
git -C $source restore --source=$base --worktree -- std
# The patch's drain-race fixture only exists on the newer Blood branch.
# Import just the process implementation and the matching streaming tests.
git -C $source diff --binary "--output=$patch" "$change^" $change -- std/sys/win_process.blood std/sys/win_process
git -C $source apply --exclude=std/sys/win_process/drain_race_tests.blood $patch
Set-Content -LiteralPath "$source/workspace.blood" -Value 'Workspace { members: ["std"] }' -Encoding utf8NoBOM

$previous = $env:BLOOD_STD_STORE
Push-Location -LiteralPath $source
try {
    Remove-Item Env:BLOOD_STD_STORE -ErrorAction SilentlyContinue
    blood test std/sys/win_process/pipes_tests.blood -k 'Windows streaming pipes preserve bytes'
    blood build --std-store $store
} finally {
    $env:BLOOD_STD_STORE = $previous
    Pop-Location
}
Write-Host "Built the Windows streaming standard library in $store"
