#!/bin/bash
# Run locally the same checks that .github/workflows/* run in GitHub Actions.
# Use it while hosted CI is unavailable (e.g. the account's Actions billing block).
# Results are LOCAL evidence: report them as "local", never as CI results.
#
# Usage: tools/run_ci_locally.sh [outdir]
#   PYTHON      interpreter to use (default python3). For licence tests it must
#               satisfy tools/tickscalper_license/requirements.txt.
#   WINEPREFIX + MT5_DIR (+ DISPLAY)  enable the native MetaEditor compile step
#               (tools/native_compile_wine.sh); skipped and reported otherwise.
# Not reproducible here: the Windows CryptoAPI interop step (PowerShell on Windows).
set -uo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$REPO/.ci-local}"; mkdir -p "$OUT"
PY="${PYTHON:-python3}"
SUMMARY="$OUT/summary.txt"; : > "$SUMMARY"
fail=0
step() { # name, then command
  local name="$1"; shift
  local log="$OUT/$(echo "$name" | tr ' /' '__').log"
  if (cd "$REPO" && "$@") > "$log" 2>&1; then
    echo "PASS  $name  ($(grep -Eo 'Ran [0-9]+ tests' "$log" | tail -1))" | tee -a "$SUMMARY"
  else
    echo "FAIL  $name  (see $log)" | tee -a "$SUMMARY"; fail=1
  fi
}
skip() { echo "SKIP  $1  ($2)" | tee -a "$SUMMARY"; }

suite() { # source-policy style suite in a component folder
  local dir="$1"
  [ -d "$REPO/$dir/tests" ] || { skip "$dir" "no tests folder"; return; }
  step "$dir compileall" bash -c "cd '$dir' && '$PY' -m compileall -q tests"
  step "$dir unittest" bash -c "cd '$dir' && '$PY' -m unittest discover -s tests -v"
}

# compile-mt5-native.yml (metaeditor-build) + test-str01-*.yml (source-policy)
suite src/STR1_EXECUTION_CORE_E1_E2_v0.1.0
suite src/STR1_STRATEGY_CANDIDATE_v0.1.0
suite src/STR1_INTEGRATED_DEMO_EA_v0.1.0
suite src/DUAL_STRATEGY_DEMO_EA_v0.1.0
suite src/STR1_DEMO_EXEC_HARNESS_v0.1.0
if "$PY" - <<'EOF' 2>/dev/null
import cryptography, sys
major = int(cryptography.__version__.split(".")[0])
sys.exit(0 if 42 <= major < 47 else 1)
EOF
then
  step "licence issuer tests" "$PY" -m unittest discover -s tools/tickscalper_license/tests -p "test_license_issuer.py" -v
else
  skip "licence issuer tests" "PYTHON lacks cryptography>=42,<47 (requirements.txt pin)"
fi
skip "CryptoAPI RSA interop" "Windows-only PowerShell step; not reproducible on Linux"

# str03-research.yml (offline-research)
step "research compileall" "$PY" -m compileall -q research/src research/tests
step "research unittest" env PYTHONPATH=research/src "$PY" -m unittest discover -s research/tests -v

# compile-mt5-native.yml native compile (0 errors / 0 warnings required)
if [ -n "${WINEPREFIX:-}" ] && [ -n "${MT5_DIR:-}" ]; then
  if (cd "$REPO" && bash tools/native_compile_wine.sh "$OUT/native") > "$OUT/native_compile.log" 2>&1 \
     && ! grep -q "NO RESULT LINE\|NO EX5" "$OUT/native_compile.log" \
     && ! grep "Result:" "$OUT/native_compile.log" | grep -vq " 0 errors, 0 warnings"; then
    echo "PASS  native MetaEditor compile  ($(grep -c 'Result:' "$OUT/native_compile.log") targets, 0 errors / 0 warnings)" | tee -a "$SUMMARY"
  else
    echo "FAIL  native MetaEditor compile  (see $OUT/native_compile.log)" | tee -a "$SUMMARY"; fail=1
  fi
else
  skip "native MetaEditor compile" "WINEPREFIX/MT5_DIR not set"
fi

{ echo "commit=$(git -C "$REPO" rev-parse HEAD)"
  echo "dirty_files=$(git -C "$REPO" status --porcelain | grep -v '__pycache__\|\.ci-local' | wc -l)"
  echo "python=$("$PY" --version 2>&1)"
  echo "label=LOCAL (not GitHub Actions)"; } | tee -a "$SUMMARY"
exit $fail
