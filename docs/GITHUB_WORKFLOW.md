# TickScalper — DEMO setup and evidence upload

## Current status — 8 December 2026

PR #19 is a private owner-test EA, open, draft and unmerged. Only controlled testing on a dedicated Tickmill-Demo hedging account is in scope. LIVE execution, community testing and the proposed 48-hour pilot are not approved.

## 1. Prepare the DEMO account

1. Use one dedicated Tickmill MT5 DEMO hedging account in one terminal.
2. Confirm the exact server is **Tickmill-Demo** and the account margin mode is **Retail Hedging**.
3. Open the exact EURUSD and XAUUSD Market Watch symbols, including any broker suffix.
4. Do not use a LIVE account, Strategy Tester, separate MT5 host or unsupported symbol.

## 2. Install only a build bound to the current source

Always use the latest successful [PR #19 native MetaEditor workflow](https://github.com/Flux-web3/TickScalper/actions/workflows/compile-mt5-native.yml) and its uploaded **TickScalper-MetaEditor-build** artifact.

Before copying the EX5 into MT5, verify that:
- the manifest source_commit equals the current PR #19 head commit;
- the compile results show the dual-strategy EA built with **0 errors and 0 warnings**;
- the artifact includes the matching DualStrategyDemoEA.ex5, owner guide and manifest;
- the EX5 SHA-256 matches the manifest/package record.

Do not use a previous build or the stale artifact/hash IDs from earlier instructions. Every source correction invalidates the prior EX5 for testing.

After attaching to EURUSD and XAUUSD, read each chart's Experts log. Confirm BROKER SYMBOL PREFLIGHT reports entry_compatible=YES on both symbols. This version accepts price-bounded Request/Instant execution with FOK. Market/Exchange entry execution is deliberately blocked; do not bypass this guard.

## 3. Capture evidence for each run

For each chart and test run, save:

1. Complete MT5 Experts log from attach through position management, exit, reconciliation and removal.
2. The exact EA Inputs .set file and screenshots of Inputs/chart; keep account details hidden.
3. Notes with terminal build, exact symbol, DEMO/hedging mode, date/time, Run ID, current source commit and EX5 SHA-256.
4. Every order/deal/position ID, side, requested and filled volume, reference and fill prices, attached SL/TP, exit reason and final state.
5. Commission, swap, fees, spread, quote age and signed slippage.
6. Blocked/rejected intents and reasons, plus ledger state, daily-stop and HALT/UNKNOWN events.
7. Evidence that reservations were released only after flat position-ID history and full entry/exit volume reconciliation.

Use a unique Run ID per chart and a new Run ID for each test. Keep separate folders:

evidence/project-owner/runtime-dual-strategy-pr19/OWNER-001/<SYMBOL>/<RUN-ID>/

A successful upload is not a PASS. Runtime evidence must match the source commit, EX5 hash and configured Inputs. A successful CI build is not broker execution proof.

## 4. Redact before sharing

Keep original machine logs private. Upload only redacted copies. Remove full account numbers, passwords, investor passwords, personal documents, IP addresses and private device paths. Never alter or combine the original machine-generated evidence file; record that a separate redacted copy was created.

Use the private [TickScalper repository](https://github.com/Flux-web3/TickScalper), navigate to the matching evidence folder, choose **Add file → Upload files**, and commit the evidence with the test stage, symbol and Run ID.

## 5. Keep builds separate

PR #18 is a read-only observer and E0 is a previous one-shot execution harness. Their builds, CSVs, evidence, runbooks and acceptance results are not evidence for PR #19.

**Release decision:** private owner DEMO testing only. LIVE execution, community distribution, a 48-hour public pilot and profitability claims remain **NOT APPROVED**.
