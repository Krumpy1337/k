$ErrorActionPreference = 'Continue'

$root = Split-Path -Parent $PSScriptRoot
$k = Join-Path $root 'dist\k.exe'
$outDir = Join-Path $root 'target\kernel-tests'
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
    # 1. Host execution test: hex/bin literals, const, sizeof, packed structs, align(4096) static arrays, scalar globals
    $featExe = Join-Path $outDir 'kernel_features.exe'
    & $k build tests/kernel/kernel_features.k -o $featExe x86_64-windows
    $featOut = (& $featExe 2>&1) -join "`n"
    $featExit = $LASTEXITCODE
    Check 'Host runtime: hex/bin, const, sizeof, packed, align(4096) static arrays' ($featExit -eq 7 -and $featOut -match 'kernel_features ok') "exit=$featExit out=$featOut"

    # 2. Level 2 AST layout check for packed struct Idtr (size=10, +2 base)
    $astOut = (& $k debug ast tests/kernel/kernel_features.k 2>&1) -join "`n"
    Check 'AST layout: packed struct Idtr (size=10, +2 base)' ($LASTEXITCODE -eq 0 -and $astOut -match 'struct Idtr \(size=10, align=1\)' -and $astOut -match '\+2 base') $astOut

    # 3. Freestanding x86_64-krumpyos assembly check (interrupt iretq, lgdt, lidt, .bss)
    $asmOut = (& $k compile tests/kernel/krumpyos_kernel.k -o "$outDir\krumpyos.s" x86_64-krumpyos 2>&1) -join "`n"
    $asmTxt = Get-Content -Raw "$outDir\krumpyos.s"
    Check 'Freestanding .s: interrupt iretq, lgdt, lidt, .balign 4096 .bss' ($LASTEXITCODE -eq 0 -and $asmTxt -match 'iretq' -and $asmTxt -match 'lgdt \[rax\]' -and $asmTxt -match 'lidt \[rax\]' -and $asmTxt -match '\.balign 4096') $asmOut

    # 4. Freestanding x86_64-krumpyos direct native ELF64 kernel build (zero Linux syscalls!)
    $elfPath = Join-Path $outDir 'krumpyos.elf'
    & $k build tests/kernel/krumpyos_kernel.k -o $elfPath x86_64-krumpyos
    $elfExit = $LASTEXITCODE
    $bytes = [System.IO.File]::ReadAllBytes($elfPath)
    $hex = ($bytes | ForEach-Object { $_.ToString('X2') }) -join ''
    $isElf = ($bytes[0] -eq 0x7F -and $bytes[1] -eq 0x45 -and $bytes[2] -eq 0x4C -and $bytes[3] -eq 0x46)
    $hasIretq = $hex.Contains('48CF')
    $hasLgdt = $hex.Contains('0F0110')
    $hasLidt = $hex.Contains('0F0118')
    $hasCom1 = $hex.Contains('66BAF803') -and $hex.Contains('66BAFD03')
    Check 'Freestanding ELF64 kernel: magic, iretq, lgdt, lidt, COM1 serial runtime' ($elfExit -eq 0 -and $isElf -and $hasIretq -and $hasLgdt -and $hasLidt -and $hasCom1) "exit=$elfExit elf=$isElf iretq=$hasIretq lgdt=$hasLgdt lidt=$hasLidt com1=$hasCom1"

    # 5. Freestanding x86_64-krumpyos k debug (default = COM1 serial call trace + assert panic!)
    $dbgElf = Join-Path $outDir 'krumpyos-dbg.elf'
    & $k debug tests/kernel/krumpyos_kernel.k -o $dbgElf x86_64-krumpyos
    $dbgExit = $LASTEXITCODE
    $dbgStr = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($dbgElf))
    $hasTrace = $dbgStr.Contains('-> kmain') -and $dbgStr.Contains('-> irq_timer') -and $dbgStr.Contains('assertion failed at tests/kernel/krumpyos_kernel.k:')
    Check 'Freestanding k debug (default): COM1 serial trace + assert panic strings' ($dbgExit -eq 0 -and $hasTrace) "exit=$dbgExit trace=$hasTrace"

    # 6. Host execution test: %, !, short-circuit &&/||, break, continue, enum, rdtsc, fences, cpuid, xchg64, cmpxchg64
    $opsExe = Join-Path $outDir 'ops_and_smp.exe'
    & $k build tests/kernel/ops_and_smp.k -o $opsExe x86_64-windows
    $opsOut = (& $opsExe 2>&1) -join "`n"
    $opsExit = $LASTEXITCODE
    Check 'Host runtime: %, !, &&, ||, break/continue, enum, rdtsc/fences/cpuid/atomics' ($opsExit -eq 25 -and $opsOut -match 'ops_and_smp ok') "exit=$opsExit out=$opsOut"

    # 7. Live QEMU x86-64 Long Mode kernel boot test (release + k debug COM1 trace)
    $qemu = 'C:\Program Files\qemu\qemu-system-x86_64.exe'
    if (Test-Path $qemu) {
        $qElf = Join-Path $outDir 'qemu_boot.elf'
        & $k build tests/kernel/qemu_boot.k -o $qElf x86_64-krumpyos
        $qOut = (& $qemu -kernel $qElf -serial stdio -display none -no-reboot -device isa-debug-exit,iobase=0xf4,iosize=0x04 2>&1) -join "`n"
        $qExit = $LASTEXITCODE
        Check 'QEMU live boot (release): 64-bit Long Mode + COM1 + SMP checks' ($qExit -eq 33 -and $qOut -match 'ALL KERNEL CHECKS PASSED!') "exit=$qExit out=$qOut"

        $qDbg = Join-Path $outDir 'qemu_boot_dbg.elf'
        & $k debug tests/kernel/qemu_boot.k -o $qDbg x86_64-krumpyos
        $qdOut = (& $qemu -kernel $qDbg -serial stdio -display none -no-reboot -device isa-debug-exit,iobase=0xf4,iosize=0x04 2>&1) -join "`n"
        $qdExit = $LASTEXITCODE
        Check 'QEMU live boot (k debug): live COM1 call trace (-> kmain / -> run_kernel_checks)' ($qdExit -eq 33 -and $qdOut -match '-> kmain' -and $qdOut -match '-> run_kernel_checks' -and $qdOut -match 'ALL KERNEL CHECKS PASSED!') "exit=$qdExit out=$qdOut"
    }
} finally {
    Pop-Location
}

Write-Host ""
Write-Host "Summary: $passed passed, $failed failed"
if ($failed -gt 0) {
    exit 1
}
