# Release notes — E1 Stop-Limit lifecycle / DEMO harness

## Harness 1.002, lifecycle hardening (2026-12-29), stacked on PR #32
Development build. Draft. **Not** a production release. No broker test has been performed.

- **D1:** reconciliation no longer sends broker requests. A partial-fill remainder is cancelled only through the operator-armed one-shot cancel. (This is a behaviour change from #32; owner decision requested.)
- **D2:** a protected position closed by server SL/TP now reaches verified flat-history release instead of a permanent HALT.
- **D3:** a restart in `SENDING` now recovers through `UNKNOWN_HALTED` from broker evidence. It is never resent.
- **D4:** cancellation requires an exact account/policy binding and an exact active-order identity before `TRADE_ACTION_REMOVE`.
- **D5:** a short journal write is detected and treated as not durable.
- **D6:** bounded local lock-acquisition retry for the journal and ledger (at most 5 × 20 ms). There is no broker retry.
- **D7:** one harness instance per account, enforced by an exclusive lock.
- **D8:** evidence-grade compile verdict (`tools/ci/Invoke-MetaEditorCompile.ps1`), a characterised exit code, a fresh-EX5 check, a packaged-source identity check, test results and `build-manifest.json` in the artifact.
- **Tests:** +39 deterministic lifecycle scenarios (`tests/test_lifecycle_hardening.py`, model bound to the journal source) and +17 source-policy checks (`tests/test_lifecycle_hardening_source_policy.py`).
- **Unchanged:** defaults (`OBSERVE_ONLY`, arm off, login 0, empty phrase), confirmation phrases, source gate, risk limits, policy binding, the v1.1.5 XAUUSD HALT, STR-01/02 not connected, no market/IOC fallback, no position close or modify.
