# Tickmill DEMO execution validation

**Status: READY FOR CONTROLLED OWNER DEMO TESTING — no broker execution has yet been recorded.**

Scope is Tickmill-Demo, retail hedging only. The EA is not approved for LIVE use, and neither the historical study nor this build establishes profitability.

## 1. Why the remaining tests are owner-side

The exact v1.1.5 source has passed the repository regression workflow and native MetaEditor compilation. The build environment has no authenticated Tickmill account session, so it cannot validate live quotes, order routing, broker fills, execution latency, commission, slippage or chart-instance behaviour against your account. Those checks must be performed in your MT5 Tickmill-Demo terminal.

## 2. What is ready

- **EA:** Independent-chart DEMO EA v1.1.5. It requires a Tickmill-Demo retail-hedging account and refuses LIVE accounts, netting accounts and Strategy Tester execution.
- **Build:** Official MetaEditor 5.0.0.6411; seven native compile targets passed with 0 errors and 0 warnings. The workflow manifest identifies the exact source commit and includes per-file SHA-256 hashes, compile results and EX5 hashes.
- **Regression:** 250 Python unit tests passed across the E1/E2 core (72), candidate strategy (10), integrated DEMO component (46), dual-strategy EA (117) and licence issuer (5). Windows CryptoAPI RSA interoperability passed.
- **Risk controls:** Per-chart daily, lifetime, per-trade, open-risk, margin and volume settings remain owner-controlled. The EA does not impose a hard-coded 2% percentage ceiling. Actual free margin and broker permissions remain account-wide facts; ledgers, policy, loss accounting and HALT remain chart-local.
- **Execution telemetry:** Per-trade latency and execution CSVs record signal, send, acknowledgement, fill, spread, requested versus filled price, fees and net result. The supplied `latency_report.py` summarises timing percentiles, rejection, partial-fill and slippage statistics.
- **Strategy state:** Every strategy is OFF by default. The master `Allow NEW trades on this chart` input defaults to false.

## 3. Install the exact build

1. Keep MT5 global **Algo Trading OFF** while installing and checking the EA.
2. Confirm the account is Tickmill-Demo and uses retail hedging mode. Do not proceed on LIVE, netting or Strategy Tester.
3. Download the successful `TickScalper-MetaEditor-build` artifact for the exact PR #24 source head. Keep `manifest.json` and `compile-results.json`. Confirm `manifest.json`'s `source_commit` is the commit you intend to test.
4. From the artifact, install only `DualStrategyEA/DualStrategyDemoEA.ex5` into the terminal's `MQL5/Experts/TickScalper/` folder, then refresh the Navigator. The EX5 is self-contained; do not substitute the older v1.1.3 or v1.1.4 binary.
5. Start with one EURUSD M1 chart. Attach v1.1.5 with `Allow NEW trades on this chart = false`. Leave all strategy switches OFF and retain your current reviewed risk inputs.
6. In EA Properties → Common, allow this EA to trade, but keep MT5 global Algo Trading OFF during the initial readiness check.
7. Confirm the Experts log identifies Tickmill-Demo, DEMO mode and hedging, and prints `TICKSCALPER INDEPENDENT CHART EA v1.1.5 INITIALISED state=READY` with protection READY. Stop here if it reports policy maintenance, HALT, failed initialisation, unexpected company/server, or anything other than READY.

## 4. Controlled DEMO acceptance sequence

Follow the detailed sequence in `src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md` §8. In summary:

1. With global Algo Trading OFF and new trades OFF, attach EURUSD and XAUUSD charts and confirm they resolve to different chart-instance IDs and distinct magic numbers. Verify both initialisations are READY.
2. Confirm no legacy reservation, unresolved order, policy mismatch or HALT remains. Do not delete ledgers, force-clear stops or reset baselines to bypass a blocker.
3. Turn global Algo Trading ON only after both charts pass readiness. Enable new entries for one chart and one strategy at a time, using the already-reviewed owner inputs. Record the first naturally occurring entries and exits; do not loosen spread or quote gates or change risk percentages to force trades.
4. Test STR1 and STR2 separately before testing both together. Keep all research modules OFF unless you separately choose to test them. All strategies remain experimental; none has passed the pre-registered profitability criteria.
5. Confirm each entry has a broker-side initial stop-loss. Check partial, rejected, unknown and close outcomes in the Experts log. Any UNKNOWN, unmatched position or HALT requires reconciliation before any retry or further entry.
6. Repeat across EURUSD and XAUUSD only after the first chart's readiness and isolation checks are clean.
7. Manually close one DEMO position and verify the chart's daily PnL panel reflects the realised result and related fees. Do not use a live position for this test.

## 5. Evidence to save

Keep the following for each chart and each test session:

- The exact `manifest.json`, `compile-results.json`, source commit and EX5 SHA-256.
- MT5 terminal build, server name, account mode, symbol, chart-instance ID and magic numbers.
- The EA Inputs screenshot or exported set-file. Do not publish account credentials or login identifiers.
- Experts log, account history, order/deal/position details and the files under `MQL5/Files/Common/TickScalper/`.
- All latency CSVs and the output of `latency_report.py`.

## 6. Results log

_No Tickmill-Demo execution results have been recorded yet. Append dated evidence only after an actual owner-run DEMO session._

## 7. Release boundary

Successful compilation and unit tests establish source/build integrity, not broker runtime correctness or profitability. The v1.1.5 build is ready for controlled DEMO testing only. PR #24 remains Draft, open and unmerged. No LIVE release or automated execution on a real-money account is approved.
