# TickScalper — DEMO setup and evidence upload

## Current status — 9 December 2026

PR #19 is a private owner-test EA, open, draft and unmerged. Only controlled testing on a dedicated Tickmill-Demo hedging account is in scope. LIVE execution, community testing and the proposed public pilot are not approved.

## 1. Prepare the DEMO account

1. Use one dedicated Tickmill MT5 DEMO hedging account in one terminal.
2. Confirm the server is **Tickmill-Demo** and the margin mode is **Retail Hedging**.
3. Open the exact EURUSD and XAUUSD Market Watch symbols, including any suffix.
4. Do not use a LIVE account, Strategy Tester, unsupported symbol or separate MT5 host.

## 2. Install a build matching the source

Use the latest successful [PR #19 native MetaEditor workflow](https://github.com/Flux-web3/TickScalper/actions/workflows/compile-mt5-native.yml). Before installing the EX5, verify:
- manifest source_commit equals the current PR #19 head;
- the dual EA shows 0 errors and 0 warnings;
- the artifact includes the matching DualStrategyDemoEA.ex5;
- the binary SHA-256 matches the manifest.

Every source change invalidates the previous EX5. Never install an older artifact just because its workflow passed.

After attaching to each symbol, check BROKER SYMBOL PREFLIGHT in Experts. Both charts must report entry_compatible=YES:
- Request/Instant + FOK: configured deviation applies before submission.
- Market + explicit FOK: broker chooses the fill price; deviation is enforced after fill, not guaranteed before it.
- Market without FOK, Exchange and unknown modes: blocked.

If a Market fill breaches post-fill deviation or risk checks, the EA enters UNKNOWN/HALT and does not auto-close that uncertain position. Its server-side SL/TP remains attached. Manually close or let SL/TP close it; keep the EA attached until flat-history reconciliation releases the reservation. Clear HALT only after all reservations are RELEASED.

The position-confirmation timeout is editable (3 seconds default). Expiry creates UNKNOWN/HALT and no automatic retry.

## 3. Capture evidence for each run

Save separately for each chart and run:

1. Complete MT5 Experts log from attach through position management, close and reconciliation.
2. Exact EA Inputs .set file and screenshots of chart/Inputs.
3. MT5 build, exact symbol, DEMO/hedging mode, date/time, Run ID, source commit and EX5 SHA-256.
4. Order/deal/position IDs, side, requested/filled lots, reference/fill prices, SL/TP, exit reason and final state.
5. Commission, swap, fees, spread, quote age and signed slippage.
6. Blocked/rejected intents, ledger state, daily stop and HALT/UNKNOWN events.
7. Evidence reservations were released only after flat position-ID history and complete entry/exit volume reconciliation.

Use a unique Run ID per chart and each test:
evidence/project-owner/runtime-dual-strategy-pr19/OWNER-001/<SYMBOL>/<RUN-ID>/

A successful upload or compile is not a PASS. Runtime evidence must match the source commit, EX5 hash and Inputs.

## 4. Redact before sharing

Keep original machine logs private. Upload only redacted copies. Remove full account numbers, passwords, investor passwords, personal documents, IP addresses and private device paths. Do not alter or combine original machine-generated evidence.

Use the private TickScalper repository, navigate to the run folder, choose Add file → Upload files, and commit with the stage, symbol and Run ID.

## 5. Keep builds separate

PR #18 is a read-only observer and E0 is an older one-shot execution harness. Their builds, CSVs and acceptance results are not PR #19 trading evidence.

**Release decision:** private owner DEMO testing only. LIVE execution, community distribution and profitability claims remain NOT APPROVED.
