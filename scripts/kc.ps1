param(
    [Parameter(Mandatory=$true)][string]$InputC,
    [string]$Out = "a.out",
    [ValidateSet("linux", "windows")][string]$Target = "linux"
)
$ErrorActionPreference = "Stop"
$kRoot = Split-Path -Parent $PSScriptRoot
$kcExe = Join-Path $kRoot "dist\kc.exe"
$kExe  = Join-Path $kRoot "dist\k.exe"
$tmpK  = "$Out.k"

& $kcExe $InputC -o $tmpK
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($Target -eq "windows") {
    & $kExe build $tmpK -o $Out windows-x86_64
} else {
    & $kExe build $tmpK -o $Out linux-x86_64
}
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "kc: compiled $InputC -> $tmpK -> $Out ($Target)"
