#!/usr/bin/env bash
set -euo pipefail

DIR=${1:-$(cd "$(dirname "$0")/.." && pwd)/src/compiler}

imports=$(tr -d '\r' <"$DIR/main.k" | sed -n 's|^import "\(.*\)";$|src/compiler/\1|p')
other=$(tr -d '\r' <"$DIR/main.k" | grep -vE '^(import ".*";|//.*|)$' || true)
sources=$(tr -d '\r' <"$DIR/sources.txt" | grep -v '^$')

if [ -n "$other" ]; then
    echo "check-sources: main.k may hold only imports, found: $(head -n 1 <<<"$other")" >&2
    exit 1
fi
if ! diff <(echo "$sources") <(echo "$imports") >&2; then
    echo "check-sources: the imports in main.k (>) differ from sources.txt (<)" >&2
    exit 1
fi
echo "check-sources: $(wc -l <<<"$sources") modules match"
