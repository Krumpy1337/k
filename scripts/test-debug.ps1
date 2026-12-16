$ErrorActionPreference = 'Continue'

$root = Split-Path -Parent $PSScriptRoot
$k = Join-Path $root 'dist\k.exe'
if (-not (Test-Path $k)) {
    $k = 'k'
}

$outDir = Join-Path $root 'target\debug-tests'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$passed = 0
$failed = 0

function Check($name, $cond, $detail) {
    if ($cond) {
        Write-Host "PASS: $name" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "FAIL: $name ($detail)" -ForegroundColor Red
        $script:failed++
    }
}

Push-Location $root
try {
    # 1. Level 1: k debug tokens
    $tokOut = (& $k debug tokens tests/debug/trace_calls.k 2>&1) -join "`n"
    Check 'Level 1 (tokens) header & struct token' ($LASTEXITCODE -eq 0 -and $tokOut -match 'K DEBUG LEVEL 1: TOKENS' -and $tokOut -match 'identifier\(Vec2\)') $tokOut

    # 2. Level 2: k debug ast
    $astOut = (& $k debug ast tests/debug/trace_calls.k 2>&1) -join "`n"
    Check 'Level 2 (ast) struct layout & frames' ($LASTEXITCODE -eq 0 -and $astOut -match 'struct Vec2 \(size=16, align=8\)' -and $astOut -match 'fn clamp' -and $astOut -match '\[rbp-8\]') $astOut

    # 3. Level 3: k debug asm
    $asmOut = (& $k debug asm tests/debug/trace_calls.k x86_64-windows 2>&1) -join "`n"
    Check 'Level 3 (asm) code map & assembly' ($LASTEXITCODE -eq 0 -and $asmOut -match 'K DEBUG LEVEL 3: ASSEMBLY' -and $asmOut -match '\.text bytes:' -and $asmOut -match '\.globl clamp') $asmOut

    # 4. Level 4 (DEFAULT): k debug <src> -o <exe> (nested call trace + return value)
    $traceExe = Join-Path $outDir 'trace_calls.exe'
    & $k debug tests/debug/trace_calls.k -o $traceExe x86_64-windows
    $traceOut = (& $traceExe 2>&1) -join "`n"
    $traceExit = $LASTEXITCODE
    $expectedTrace = ($traceOut -match '-> main') -and ($traceOut -match '-> compute') -and ($traceOut -match '-> scale') -and ($traceOut -match '-> clamp') -and ($traceOut -match '<- clamp') -and ($traceOut -match '<- main') -and ($traceOut -match 'trace_calls ok')
    Check 'Level 4 (default trace) nested calls & exit=42' ($traceExit -eq 42 -and $expectedTrace) "exit=$traceExit out=$traceOut"

    # 5. Level 4 (DEFAULT): assert failure with call trace + exact file:line + exit=101
    $failExe = Join-Path $outDir 'assert_fail.exe'
    & $k debug tests/debug/assert_fail.k -o $failExe x86_64-windows
    $failOut = (& $failExe 2>&1) -join "`n"
    $failExit = $LASTEXITCODE
    $expectedFail = ($failOut -match '-> main') -and ($failOut -match '-> check_budget') -and ($failOut -match 'assertion failed at tests/debug/assert_fail\.k:3')
    Check 'Level 4 (default trace) assert failure at line 3 & exit=101' ($failExit -eq 101 -and $expectedFail) "exit=$failExit out=$failOut"

    # 6. Level 4 (explicit trace): loop call tracing
    $loopExe = Join-Path $outDir 'loop_trace.exe'
    & $k debug trace tests/debug/loop_trace.k -o $loopExe x86_64-windows
    $loopOut = (& $loopExe 2>&1) -join "`n"
    $loopExit = $LASTEXITCODE
    $stepCount = ([regex]::Matches($loopOut, '-> step_accum')).Count
    Check 'Level 4 (loop trace) 5x step_accum & exit=15' ($loopExit -eq 15 -and $stepCount -eq 5) "exit=$loopExit steps=$stepCount out=$loopOut"

    # 7. NASA Rule 5 lint rejection
    $lintOut = (& $k lint tests/debug/rule5_fail.k 2>&1) -join "`n"
    $lintExit = $LASTEXITCODE
    Check 'NASA Rule 5 lint catches unguarded function' ($lintExit -eq 1 -and $lintOut -match 'Rule 5') "exit=$lintExit out=$lintOut"
} finally {
    Pop-Location
}

Write-Host ""
Write-Host "Summary: $passed passed, $failed failed"
if ($failed -gt 0) {
    exit 1
}
