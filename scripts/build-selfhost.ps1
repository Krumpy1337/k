$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$build = Join-Path $root "target\selfhost"
New-Item -ItemType Directory -Force $build | Out-Null

$kBin = $null
if (Get-Command k -ErrorAction SilentlyContinue) {
    $kBin = (Get-Command k).Source
} elseif (Test-Path (Join-Path $root "dist\k.exe")) {
    $kBin = (Join-Path $root "dist\k.exe")
} elseif (Test-Path (Join-Path $env:LOCALAPPDATA "Programs\K\bin\k.exe")) {
    $kBin = (Join-Path $env:LOCALAPPDATA "Programs\K\bin\k.exe")
} else {
    throw "No installed 'k.exe' found. Install dist\k-0.1.0-x64.msi or bootstrap from ..\k-bootstrap."
}

$sources = Get-Content (Join-Path $root "src\compiler\sources.txt") | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }

Write-Host "=== Host -> Stage 1 (using $kBin) ==="
& $kBin build @sources -o (Join-Path $build "k-stage1.exe") x86_64-windows
if ($LASTEXITCODE -ne 0) { throw "Stage 1 build failed" }

Write-Host "=== Stage 1 -> Stage 2 ==="
& (Join-Path $build "k-stage1.exe") build @sources -o (Join-Path $build "k-stage2.exe") x86_64-windows
if ($LASTEXITCODE -ne 0) { throw "Stage 2 build failed" }

Write-Host "=== Stage 2 -> Stage 3 (zero external tools) ==="
& (Join-Path $build "k-stage2.exe") build @sources -o (Join-Path $build "k-stage3.exe") x86_64-windows
if ($LASTEXITCODE -ne 0) { throw "Stage 3 build failed" }

$h2 = (Get-FileHash (Join-Path $build "k-stage2.exe") -Algorithm SHA256).Hash
$h3 = (Get-FileHash (Join-Path $build "k-stage3.exe") -Algorithm SHA256).Hash
if ($h2 -ne $h3) {
    throw "Fixpoint mismatch! Stage 2=$h2 vs Stage 3=$h3"
}
Write-Host "PASS: byte-for-byte identical Windows PE32+ Stage 2 == Stage 3 ($h3)"

Write-Host "=== Self-hosted Power-of-10 lint (28+ modules) ==="
& (Join-Path $build "k-stage3.exe") lint @sources
if ($LASTEXITCODE -ne 0) { throw "Self-hosted lint failed" }

Write-Host "=== Cross-compile Linux ELF64, macOS ARM64 & copy dist outputs ==="
$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force $dist | Out-Null
& (Join-Path $build "k-stage3.exe") build @sources -o (Join-Path $dist "k-linux-x86_64") x86_64-unknown-linux-gnu
if ($LASTEXITCODE -ne 0) { throw "Linux ELF64 cross-compile failed" }
& (Join-Path $build "k-stage3.exe") build @sources -o (Join-Path $dist "k-macos-arm64") aarch64-apple-darwin
if ($LASTEXITCODE -ne 0) { throw "macOS ARM64 cross-compile failed" }
& (Join-Path $build "k-stage3.exe") build @sources -o (Join-Path $dist "k-linux-arm64") aarch64-unknown-linux-gnu
if ($LASTEXITCODE -ne 0) { throw "Linux ARM64 cross-compile failed" }
Copy-Item -Force (Join-Path $dist "k-linux-x86_64") (Join-Path $dist "k")
Copy-Item -Force (Join-Path $build "k-stage3.exe") (Join-Path $dist "k.exe")
Write-Host "Done: $(Join-Path $dist 'k'), $(Join-Path $dist 'k-linux-x86_64'), $(Join-Path $dist 'k-macos-arm64'), $(Join-Path $dist 'k-linux-arm64'), and $(Join-Path $dist 'k.exe')"
