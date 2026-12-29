#!/bin/bash
# Native MetaEditor compile of the E1 Stop-Limit lifecycle probe and DEMO harness
# under Wine. Evidence only: it compiles; it never runs or attaches the EA and
# never connects to a trading account. Mirrors the staging in
# .github/workflows/tickscalper-e1-stop-limit-lifecycle.yml.
# Usage: WINEPREFIX=... MT5_DIR=".../MetaTrader 5" DISPLAY=:99 \
#        tools/native_compile_e1_stoplimit_wine.sh <outdir>
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?output dir}"; mkdir -p "$OUT"
: "${WINEPREFIX:?}"; : "${MT5_DIR:?}"
export WINEDEBUG=-all
SRC="$REPO/src/TickScalper_E1E2_Core/MQL5"
ROOT="$WINEPREFIX/drive_c/tsbuild_e1/MQL5"
rm -rf "$WINEPREFIX/drive_c/tsbuild_e1"
mkdir -p "$ROOT/Include/STR1/Execution" "$ROOT/Scripts/TickScalper" "$ROOT/Experts/TickScalper"
cp "$SRC"/Include/STR1/Execution/*.mqh "$ROOT/Include/STR1/Execution/"
cp "$SRC/Scripts/STR1_StopLimitLifecycle_CompileProbe.mq5" "$ROOT/Scripts/TickScalper/"
cp "$SRC/Experts/TickScalper_E1_StopLimit_DemoHarness.mq5" "$ROOT/Experts/TickScalper/"
cp "$SRC/Scripts/STR1_ReleaseProtocol_FaultInjectionTests.mq5" "$ROOT/Scripts/TickScalper/"
compile() { # $1 = path relative to MQL5 root (backslashes)
  local rel="$1" base="${1%.mq5}"; base="${base//\\//}"
  local name; name="$(basename "$base")"; local unixlog="$ROOT/$base.log"
  rm -f "$unixlog" "$ROOT/$base.ex5"            # never accept a pre-existing EX5
  set +e
  timeout 300 wine "$MT5_DIR/MetaEditor64.exe" "/compile:C:\\tsbuild_e1\\MQL5\\$rel" "/include:C:\\tsbuild_e1\\MQL5" /log
  local rc=$?; set -e
  for i in $(seq 1 60); do [ -f "$unixlog" ] && iconv -f UTF-16 -t UTF-8 "$unixlog" | grep -q "Result:" && break; sleep 2; done
  iconv -f UTF-16 -t UTF-8 "$unixlog" > "$OUT/$name.log"
  echo "$name metaeditor_exit_code=$rc (recorded; compiler verdict comes from the transcript)" | tee -a "$OUT/exit_codes.txt"
  grep "Result:" "$OUT/$name.log" || echo "NO RESULT LINE"
  sha256sum "$ROOT/$base.mq5" | sed "s#  .*#  $name.mq5#" >> "$OUT/source_sha256.txt"
  if [ -f "$ROOT/$base.ex5" ]; then cp "$ROOT/$base.ex5" "$OUT/"; sha256sum "$OUT/$name.ex5"; else echo "NO EX5 for $name"; fi
}
compile 'Scripts\TickScalper\STR1_StopLimitLifecycle_CompileProbe.mq5'
compile 'Experts\TickScalper\TickScalper_E1_StopLimit_DemoHarness.mq5'
compile 'Scripts\TickScalper\STR1_ReleaseProtocol_FaultInjectionTests.mq5'
( cd "$SRC/Include/STR1/Execution" && sha256sum *.mqh ) >> "$OUT/source_sha256.txt"
echo "source_commit=$(git -C "$REPO" rev-parse HEAD) dirty_files=$(git -C "$REPO" status --porcelain | grep -v __pycache__ | wc -l)" | tee "$OUT/provenance.txt"
