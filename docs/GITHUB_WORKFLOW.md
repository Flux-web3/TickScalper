# TickScalper — DEMO setup and evidence upload

## Current status

PR #19 is a private owner-test EA, open, draft and unmerged. Test only on one dedicated Tickmill-Demo retail-hedging account in one MT5 terminal. LIVE, Strategy Tester, community testing and profitability claims are not approved.

## 1. Prepare the DEMO account

1. Use one dedicated Tickmill MT5 DEMO hedging account in one terminal.
2. Confirm the server is **Tickmill-Demo** and margin mode is **Retail Hedging**.
3. Open the exact EURUSD and XAUUSD Market Watch symbols, including suffixes.
4. Reconcile any prior positions, orders and EA reservations before replacing old binaries.
5. Do not use LIVE, Strategy Tester, unsupported symbols or separate MT5 hosts.

## 2. Install a build matching the source

Use the latest successful [PR #19 native MetaEditor workflow](https://github.com/Flux-web3/TickScalper/actions/workflows/compile-mt5-native.yml). Before installing the EX5, verify:
- manifest `source_commit` exactly equals current PR #19 head;
- the dual EA has 0 compile errors and 0 warnings;
- the package contains the matching DualStrategyDemoEA.ex5;
- the binary SHA-256 matches the manifest.

Every source change invalidates all earlier EX5 files. Never install an artifact from an older successful run.

Remove every old `TickScalper-DualStrategyDemoEA` instance, including duplicate charts. Install the matching `DualStrategyDemoEA.ex5` under `MQL5/Experts/TickScalper/`; attach one instance to EURUSD and one to XAUUSD in the same terminal/account. Do not load old `.set` files.

## 3. Verify broker compatibility and protection

At attach, read **BROKER SYMBOL PREFLIGHT** on both charts. Both must report `entry_compatible=YES`:
- Request/Instant + FOK: configured deviation is checked before submission and after fill.
- Market + explicit FOK: broker chooses the fill; pre-fill deviation cannot be guaranteed, so actual deviation is checked after execution.
- Market without FOK, Exchange and unknown modes: blocked.

Market close requests omit price/deviation because Market Execution does not use those fields. Request/Instant closes use the current opposite-side quote and configured deviation. All closes still require FOK, a fresh quote and permissions. Entry spread is not applied to a risk-reducing close.

The EA confirms each strategy's broker position asynchronously, without blocking chart processing. The confirmation timeout is editable (3 seconds default); the position/strategy management timer is editable (500 ms default, 100 ms minimum).

The governor checks actual Magic Number, symbol, side, stable position ID, filled lots, fill deviation, stop risk and both broker-side SL and TP. If it reports a server SL/TP mismatch, do not assume the position is protected: inspect the live position and manually close it if either level is absent or wrong. Other post-fill integrity/risk failures also become UNKNOWN and HALT. The EA does not auto-liquidate uncertain positions.

## 4. Recover unconfirmed submissions

If a terminal restart occurs after SUBMITTED but before a position ID is recorded, the manager automatically persists the shared account HALT. This blocks both strategies on both charts. Do not remove the reservation or delete Common Files.

With global Algo Trading and both Allow DEMO Trading switches OFF, wait the configured grace period (60 seconds default), review the broker's active positions/orders and history for the affected symbol/Magic Number, then enable **Reconcile Unconfirmed Submissions** on that symbol chart and reinitialise.

The recovery checks positions, working orders, deal history and historical order state/remaining volume. Any found position/deal is bound to its stable position ID and remains reserved until flat-history reconciliation. It only releases a no-fill intent after the grace and explicit history review, or a rejected/cancelled/expired order with unchanged remaining volume. Ambiguous, partial or unavailable history remains reserved. `ACTION_COMPLETE` means the scan ran; always read the detailed reason.

The recovery checkbox does not clear HALT. After every reservation is RELEASED, the account is flat and no orders remain, clear persistent HALT separately using the owner guide.

## 5. Capture evidence for each run

Save separately for each chart and run:

1. Complete MT5 Experts log from attach through position management, close and final reconciliation.
2. Exact EA Inputs `.set` file and screenshots of chart/Inputs.
3. MT5 build, exact symbol, DEMO/hedging mode, date/time, Run ID, source commit and EX5 SHA-256.
4. Order/deal/position IDs, side, requested/filled lots, reference/fill prices, attached SL/TP, exit reason and final state.
5. Commission, swap, fees, spread, quote age and signed slippage.
6. Blocked/rejected intents, account policy, daily stop, ledger state and HALT/UNKNOWN events.
7. Evidence that reservations were released only after flat position-ID history and equal aggregate entry/exit volume.

Use a unique Run ID per chart/test:
`evidence/project-owner/runtime-dual-strategy-pr19/OWNER-001/<SYMBOL>/<RUN-ID>/`

A successful upload, unit test or compile is not a runtime PASS. Terminal evidence must match the exact source commit, EX5 hash and Inputs.

## 6. Redact before sharing

Keep original machine logs private. Upload only redacted copies. Remove full account numbers, passwords, investor passwords, personal documents, IP addresses and private device paths. Do not alter or combine original machine-generated evidence.

Use the private TickScalper repository, navigate to the run folder, choose **Add file → Upload files**, and commit with the stage, symbol and Run ID.

## 7. Keep builds separate

PR #18 is a read-only observer and E0 is an older one-shot execution harness. Their builds, CSVs and acceptance results are not PR #19 trading evidence.

The shared ledger has no fixed intent-count cutoff; it grows dynamically and fails closed on allocation/file/integrity errors. Full append-only replay can use increasing RAM and processing time, so archival/compaction must be tested before sustained high-volume use. FILE_COMMON locking is same-host only.

**Release decision:** private owner DEMO testing only. LIVE execution, community distribution and profitability claims remain **NOT APPROVED**.
