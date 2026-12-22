#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
K_BIN="${1:-$(command -v k || true)}"
[ -n "$K_BIN" ] && [ -x "$K_BIN" ] || { echo "usage: $0 <path-to-k-binary>" >&2; exit 2; }
K_BIN=$(cd "$(dirname "$K_BIN")" && pwd)/$(basename "$K_BIN")

SCRATCH=$(mktemp -d "${TMPDIR:-/tmp}/k-bench-c.XXXXXX")
trap 'rm -rf "$SCRATCH"' EXIT

cd "$ROOT"

echo "=== NASA Power-of-10 Lint Check ==="
SRCS=()
while IFS= read -r line; do
    line="${line%$'\r'}"
    [ -n "$line" ] && SRCS+=("$line")
done < src/compiler/sources.txt
"$K_BIN" lint "${SRCS[@]}" | tail -n 5
echo "PASS: all ${#SRCS[@]} compiler modules passed k lint"

cat > "$SCRATCH/sum10m.k" << 'EOF'
int main() {
    let i = 0;
    let sum = 0;
    while (i < 10000000) {
        sum = sum + i;
        i = i + 1;
    }
    return sum & 255;
}
EOF

cat > "$SCRATCH/sum10m.c" << 'EOF'
#include <stdint.h>
int main(void) {
    int64_t i = 0, sum = 0;
    while (i < 10000000) {
        sum = sum + i;
        i = i + 1;
    }
    return (int)(sum & 255);
}
EOF

cat > "$SCRATCH/fib35.k" << 'EOF'
int fib(int n) {
    if (n <= 1) { return n; }
    return fib(n - 1) + fib(n - 2);
}

int main() {
    return fib(35) & 255;
}
EOF

cat > "$SCRATCH/fib35.c" << 'EOF'
#include <stdint.h>
int64_t fib(int64_t n) {
    if (n <= 1) { return n; }
    return fib(n - 1) + fib(n - 2);
}

int main(void) {
    return (int)(fib(35) & 255);
}
EOF

python3 - "$K_BIN" "$ROOT" "$SCRATCH" << 'PYEOF'
import os, pathlib, statistics, subprocess, sys, time

K = sys.argv[1]
ROOT = pathlib.Path(sys.argv[2])
S = pathlib.Path(sys.argv[3])
RUNS = 5

def macho_text_bytes(path):
    r = subprocess.run(["otool", "-l", str(path)], capture_output=True, text=True, check=True)
    lines = r.stdout.splitlines()
    for i, line in enumerate(lines):
        if "sectname __text" in line:
            for sub in lines[i:i+10]:
                if sub.strip().startswith("size "):
                    return int(sub.strip().split()[1], 16)
    return 0

def bench_one(label, cmd_build, bin_path, check_stdout=True):
    t0 = time.perf_counter()
    subprocess.run(cmd_build, check=True, cwd=str(ROOT))
    compile_ms = (time.perf_counter() - t0) * 1000.0
    os.chmod(bin_path, 0o755)
    times = []
    ref = None
    for _ in range(RUNS):
        t0 = time.perf_counter()
        r = subprocess.run([str(bin_path)], capture_output=True, text=True)
        times.append((time.perf_counter() - t0) * 1000.0)
        sig = (r.returncode, r.stdout.strip() if check_stdout else "")
        if ref is None:
            ref = sig
        elif sig != ref:
            raise RuntimeError(f"{label} unstable output: {sig} != {ref}")
    return {
        "label": label,
        "compile_ms": compile_ms,
        "text_b": macho_text_bytes(bin_path),
        "file_b": bin_path.stat().st_size,
        "med_ms": statistics.median(times),
        "sig": ref,
    }

suites = [
    ("bench/loop (4096 x 10,000 buffer+checksum)", ROOT / "bench/loop.k", ROOT / "bench/loop.c", True),
    ("sum10m (10M integer loop)", S / "sum10m.k", S / "sum10m.c", False),
    ("fib35 (recursive fib(35))", S / "fib35.k", S / "fib35.c", False),
]

for title, k_src, c_src, check_out in suites:
    print(f"\n=== {title} ({RUNS} runs, median wall ms) ===")
    rows = [
        bench_one("K arm64",   [K, "build", str(k_src), "-o", str(S / (k_src.stem + "_k")), "aarch64-apple-darwin"], S / (k_src.stem + "_k"), check_out),
        bench_one("clang -O0", ["clang", "-O0", str(c_src), "-o", str(S / (c_src.stem + "_c0"))], S / (c_src.stem + "_c0"), check_out),
        bench_one("clang -O1", ["clang", "-O1", str(c_src), "-o", str(S / (c_src.stem + "_c1"))], S / (c_src.stem + "_c1"), check_out),
        bench_one("clang -O2", ["clang", "-O2", str(c_src), "-o", str(S / (c_src.stem + "_c2"))], S / (c_src.stem + "_c2"), check_out),
    ]
    ref_sig = rows[0]["sig"]
    for row in rows[1:]:
        if row["sig"] != ref_sig:
            raise RuntimeError(f"MISMATCH in {title}: K={ref_sig} vs {row['label']}={row['sig']}")
    c0_ms = rows[1]["med_ms"]
    print(f"{'Target':<12} {'Compile':>9} {'.text':>7} {'File':>7} {'Median':>9} {'vs -O0':>8}  Check")
    for row in rows:
        sp = c0_ms / row["med_ms"] if row["med_ms"] > 0 else 0.0
        chk = row["sig"][1] if check_out else f"rc={row['sig'][0]}"
        print(f"{row['label']:<12} {row['compile_ms']:>7.2f}ms {row['text_b']:>6d}B {row['file_b']:>6d}B {row['med_ms']:>7.2f}ms {sp:>7.2f}x  {chk}")
PYEOF
