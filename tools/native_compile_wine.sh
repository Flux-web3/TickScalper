#!/bin/bash
# Native MetaEditor compile of the dual-strategy EA (and E1/E2 probe) under Wine.
# Usage: WINEPREFIX=... MT5_DIR=".../MetaTrader 5" tools/native_compile_wine.sh <outdir>
# Mirrors the staging of .github/workflows/compile-mt5-native.yml. Evidence only;
# it does not run or attach the EA and never connects to a trading account.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?output dir}"; mkdir -p "$OUT"
: "${WINEPREFIX:?}"; : "${MT5_DIR:?}"
export WINEDEBUG=-all
ROOT="$WINEPREFIX/drive_c/tsbuild/MQL5"
rm -rf "$WINEPREFIX/drive_c/tsbuild"
mkdir -p "$ROOT/Experts/TickScalper" "$ROOT/Scripts" "$ROOT/Include/STR1/Access" "$ROOT/Include/STR1/Execution" \
         "$ROOT/Include/TickScalper"
cp "$REPO/src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Experts/DualStrategyDemoEA.mq5" "$ROOT/Experts/TickScalper/"
cp "$REPO/src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Include/STR1/Access/STR1_LocalLicense.mqh" "$ROOT/Include/STR1/Access/"
cp "$REPO"/src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/*.mqh "$ROOT/Include/STR1/Execution/"
cp -r "$REPO"/src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Include/TickScalper/* "$ROOT/Include/TickScalper/"
mkdir -p "$ROOT/Include/TickScalperModules" && cp "$REPO"/src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Include/TickScalperModules/*.mqh "$ROOT/Include/TickScalperModules/"
for p in "$REPO"/src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Scripts/*.mq5; do [ -f "$p" ] && cp "$p" "$ROOT/Scripts/"; done
compile() { # $1 = path relative to MQL5 root (backslashes)
  local rel="$1" base="${1%.mq5}"
  base="${base//\\//}"; local name; name="$(basename "$base")"
  local unixlog="$ROOT/$base.log"
  rm -f "$unixlog" "$ROOT/$base.ex5"
  timeout 300 wine "$MT5_DIR/MetaEditor64.exe" "/compile:C:\\tsbuild\\MQL5\\$rel" "/include:C:\\tsbuild\\MQL5" /log || true
  for i in $(seq 1 60); do [ -f "$unixlog" ] && iconv -f UTF-16 -t UTF-8 "$unixlog" | grep -q "Result:" && break; sleep 2; done
  iconv -f UTF-16 -t UTF-8 "$unixlog" > "$OUT/$name.log"
  grep "Result:" "$OUT/$name.log" || echo "NO RESULT LINE"
  if [ -f "$ROOT/$base.ex5" ]; then cp "$ROOT/$base.ex5" "$OUT/"; sha256sum "$OUT/$name.ex5"; else echo "NO EX5 for $name"; fi
}
compile 'Experts\TickScalper\DualStrategyDemoEA.mq5'
for p in "$ROOT"/Scripts/*.mq5; do [ -f "$p" ] && compile "Scripts\\$(basename "$p")"; done
echo "source_commit=$(git -C "$REPO" rev-parse HEAD) dirty=$(git -C "$REPO" status --porcelain | grep -v __pycache__ | wc -l)"
