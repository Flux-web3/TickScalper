# E0 owner preflight evidence review — 20 November 2026

**Tester ID:** `OWNER-001` · **Harness build:** `STR1_DEMO_EXEC_HARNESS_0.1.0` · **Terminal build:** 6316

## Run reconciliation

| Run | Result |
|---|---|
| `PRE-EURUSD-01` | `READY_UNARMED`; `NOT_ARMED_NO_TRADE`; one event; all order/deal/position tickets zero |
| `PRE-XAUUSD-01` | `READY_UNARMED`; `NOT_ARMED_NO_TRADE`; one event; all order/deal/position tickets zero |

Both identities show Tickmill Ltd / Tickmill-Demo / DEMO and the exact expected symbol. The submitted Journal shows an earlier Tickmill-Live connection before the later Tickmill-Demo authorization. The EA readiness/identity records occur after DEMO login. Do not label the complete Journal as DEMO-only.

The `ACTIVE_*.lock` files are archived run-output markers. Their presence does not prove an active terminal or open file handle.

## Corrections

- The original file `pre-eurusd-01.set` contained `InpExpectedSymbol=XAUUSD` and `InpRunId=PRE-XAUUSD-01`. It is retained as `pre-xauusd-01.set`. No EURUSD `.set` was supplied.
- Account IDs, public IP addresses and the local Windows terminal path were redacted from the shared Journal.
- The unredacted screenshot was excluded because its terminal title exposed an account login identifier.

## Verdict

**PASS — unarmed identity/attachment preflight only.** This does not prove an order request, fill, SL, close, risk calculation under an armed configuration, History reconciliation or strategy behaviour.

## Open evidence gaps

1. **Binary provenance:** attached EX5 SHA-256 and source commit are absent; exact binary-to-CI-artifact mapping is UNVERIFIED.
2. **Negative preflight:** wrong identity/mode/symbol, permission, invalid config and trade-risk guard tests are NOT RUN.
3. **Order lifecycle:** paired supervised DEMO BUY/SELL, initial SL, close and History/flat reconciliation are NOT RUN.
4. **E1/E2:** owner-terminal probe and ledger/restart/concurrency/risk/HALT runtime tests are NOT RUN.
5. **Clock domain:** corresponding Experts and CSV `server_time` values differ by about one hour. Preserve raw values; record local/broker timezone and DST context before latency analysis. No latency conclusion is made.
6. This was unarmed; zero trade inputs and zero requested volume are expected, not calibrated order settings.

## Current compile evidence — separate from owner-run binary provenance

[CI run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406) passed on PR #15 head `d4176acf218d95c0549cdea80773ac400af3e6e8`. [Artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438) compiled E0, E1/E2 and candidate probes with MetaEditor 5.0.0.6327, 0 errors / 0 warnings. The owner-run EX5 was not hash-bound to this artifact.
