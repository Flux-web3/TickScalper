# TickScalper — DEMO setup and evidence workflow

> **Superseded for the independent-chart EA v1.1.0 (PR #24).** Sections that mention the shared account-wide ledger, policy `TS_DUAL_DEMO_V012`, "Allow DEMO Trading" or separate maintenance checkboxes describe the PR #22 build. For v1.1.0 use [OWNER_TEST_GUIDE.md](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md): the switch is *Allow NEW trades on this chart* and maintenance is a single *One-time maintenance action* list.

## Current status

PR #22 is a private owner-test EA, open, draft and unmerged. Use only a dedicated Tickmill-Demo retail-hedging account in one MT5 terminal/host. LIVE, Strategy Tester, community execution and profitability claims are not approved.

## 1. Prepare the terminal

1. Confirm **Tickmill-Demo** and **Retail Hedging**.
2. Open the exact EURUSD and XAUUSD Market Watch symbols, including broker suffixes.
3. Reconcile old positions, working orders and EA reservations before replacing binaries.
4. Remove old EA instances; never run the previous dual EA and v0.1.6 together.
5. Keep global Algo Trading OFF while installing and configuring.

## 2. Install a source-matched build

Use the latest successful [PR #22 native MetaEditor workflow](https://github.com/Flux-web3/TickScalper/actions/workflows/compile-mt5-native.yml). Verify the manifest `source_commit` exactly equals the PR #22 head, all seven targets have zero compile errors/warnings, manifest hashes verify, and the dual EA EX5 SHA-256 matches. Any later commit supersedes that artifact and requires a new manifest-matched build.

Install the matching `DualStrategyDemoEA.ex5` under `MQL5/Experts/TickScalper/`. Attach one instance to EURUSD and one to XAUUSD in the same terminal. Do not reuse old .set files.

## 3. Set chart-local stop and exit parameters

On each chart independently:
- `Initial Stop Ticks=0`: EURUSD AUTO=10 trade ticks; XAUUSD AUTO=100 trade ticks.
- Enter a positive `Initial Stop Ticks` value to test a different distance on that chart.
- Units are broker `SYMBOL_TRADE_TICK_SIZE`, not pips.
- Reversal exit is enabled by default. Its lookback, adverse displacement, persistence, adverse velocity, spread quality, inter-tick gap, feature horizon and retry interval are independently editable.
- Trailing defaults: activation 12, distance 8, step 2 trade ticks; maximum hold 60 seconds.

Do not confuse the entry deviation guard or initial stop with a guaranteed execution price. Market Execution is broker-priced and deviation is checked after fill. Broker stop/freeze rules may affect valid stop placement. The EA calculates planned loss to the effective initial SL and denies a trade if exact requested volume exceeds chart/account risk.

## 4. Broker compatibility and protection

At attach, both charts must report `BROKER SYMBOL PREFLIGHT: entry_compatible=YES`.

- Request/Instant: FOK; configured deviation is checked before and after submission.
- Market: FOK preferred; if unavailable, IOC is used only when explicitly advertised by the symbol. The broker chooses fill price.
- Market with neither FOK nor IOC, Exchange and unknown modes: blocked.
- IOC partial entries/closes become UNKNOWN/HALTED and require operator reconciliation; no remainder order or duplicate retry is sent.
- New positions require the expected server-side SL and TP=0. If the actual SL is missing or wrong, inspect and manually intervene immediately.
- A reversal close is allowed only for a matching EA-owned position with a durable VISIBLE reservation. The close is submitted through the adapter's one-shot path; its latch persists until flat-history reconciliation releases the reservation.

The position-confirmation timeout is 3 seconds; the management timer defaults to 100 ms. Trailing and other risk-reducing management continue for identified positions when permitted. UNKNOWN/CLOSING outcomes require manual reconciliation.

## 5. Recover unresolved reservations/HALT

If restart/removal occurs after SUBMITTED but before the position ID is stored, the reservation remains. Do not delete ledger files or remove reservations.

With global Algo Trading OFF and both chart Allow DEMO Trading switches OFF, wait the configured grace period (60 seconds default), inspect positions, working orders and broker history, then run **Reconcile Unconfirmed Submissions** on the affected symbol only. Read the detailed result; ACTION_COMPLETE indicates the scan ran, not necessarily that the reservation was released.

Clear shared HALT only after the cause is resolved, account flat, no working orders and all reservations RELEASED. Policy V011→V012 rebind is separate: same flat/no-order/no-reservation prerequisites, global Algo Trading OFF, chart entry switch OFF, apply on one chart, disable, then reinitialize both charts with the same shared cost reserve.

## 6. Capture evidence

For each chart/run preserve:
1. Complete Experts logs from attach through close/reconciliation.
2. Exact EA .set file and Inputs screenshot.
3. Exact symbol/specification, DEMO/hedging mode, MT5 build, source commit, manifest and EX5 SHA-256.
4. Order/deal/position IDs, side, requested/filled lots, entry quote/fill, server SL/TP, close reason and final ledger state.
5. Commission, swap, fees, spread, quote age and signed slippage.
6. Reversal detector values/thresholds and `TICK_REVERSAL_CONFIRMED` log where applicable.
7. Evidence of flat position-ID history and reservation release.

Use a unique run folder:
`evidence/project-owner/runtime-dual-strategy-pr22/OWNER-001/<SYMBOL>/<RUN-ID>/`

## 7. Redact and retain separate builds

Remove account numbers, passwords, identity documents, IP addresses and private device paths from shared evidence. Do not alter original machine logs. PR #18 remains a separate read-only observer; E0 is a historical one-shot harness. Their builds and evidence are not PR #22 trading acceptance.

A compile, unit test or successful upload is not a broker-terminal runtime PASS. Private owner DEMO testing only; LIVE execution, community distribution and profitability claims remain **NOT APPROVED**.
