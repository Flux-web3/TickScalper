# TickScalper — account onboarding and evidence upload

## Current status — 8 December 2026

**Community testing is not approved.** PR #19 remains a private owner-test EA. Do not distribute, install or run it as a community tester.

The project owner may perform controlled algorithmic trading tests on a dedicated Tickmill-Demo hedging account only. LIVE execution and community order testing are not approved.

## 1. Tickmill account onboarding

For a new Tickmill registration, use the project's exact Introducing Broker (IB) link:

[Open the project Tickmill registration link](https://my.tickmill.com?utm_campaign=ib_link&utm_content=IB63002520&utm_medium=Open+Account&utm_source=link&lp=https%3a%2f%2fmy.tickmill.com%2fen%2fsign-up)

Keep the complete link unchanged. It may attribute the account to the project's IB partnership. No rebate, discount or other benefit is promised unless Tickmill confirms it.

If you already have a Tickmill account, do not create a duplicate account to obtain referral attribution. Ask Tickmill whether your existing account can be associated with the IB.

To prepare a DEMO account, subject to Tickmill's rules and availability in your country:

1. Complete registration and any identity checks requested by Tickmill.
2. Create a **MetaTrader 5 DEMO** account. Do not open or fund a LIVE account for this project.
3. Download MT5 through Tickmill's official platform route or MetaTrader's official website.
4. In MT5, choose **File → Login to Trade Account** and select the exact **Tickmill-Demo** server.
5. Confirm that MT5 is connected and the account mode is DEMO.

Tickmill controls account eligibility, verification and account availability for each country and contracting entity.

## 2. PR #19 owner DEMO trade evidence

Follow the [owner trading test guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md). Use [CI run 48033453053](https://github.com/Flux-web3/TickScalper/actions/runs/48033453053) and [artifact 16156245794](https://github.com/Flux-web3/TickScalper/actions/runs/48033453053/artifacts/16156245794), source commit `17b506f3e93f31f8e20a02fbac12dbb877a3fb30`, dual EA SHA-256 `C6D06578F322B6D9F72BEB7E6D2CD4426F4BE326BE7B5A6DE7B46C8532C1E4F9`. Do not use artifact 16089670739 or any earlier EX5.

For each chart/run, save:

1. Complete MT5 **Experts** log covering attachment, entries, position management and removal.
2. Saved EA Inputs file (.set) from both chart instances.
3. Screenshot of each chart and its Inputs, with the exact Market Watch symbol visible. Hide account details.
4. test-notes.txt recording terminal build, exact symbol including suffix, DEMO/hedging mode, Run ID, date/time, source commit `17b506f3e93f31f8e20a02fbac12dbb877a3fb30`, EX5 SHA-256 `C6D06578F322B6D9F72BEB7E6D2CD4426F4BE326BE7B5A6DE7B46C8532C1E4F9`, the selected daily-loss percentage and whether both EA/terminal Algo Trading permissions were enabled.
5. For every order, order/deal/position IDs, side, requested and filled volume, request and fill prices/timestamps, broker-side SL/TP, exit reason and final position state.
6. Commission, swap, fees, spread and slippage evidence. Record rejected/blocked order decisions and their reasons.
7. Daily-loss ledger evidence and any HALT/UNKNOWN/manual-reconciliation events.

Use a different Run ID for EURUSD and XAUUSD and a new Run ID for each new test run. Store each chart run separately:

evidence/project-owner/runtime-dual-strategy-pr19/OWNER-001/<SYMBOL>/<RUN-ID>/

Do not put both charts or multiple runs in the same folder. An upload is not a PASS; the project owner must review and reconcile the evidence against the source commit, EX5 hash and Inputs.

## 3. Upload using GitHub

1. Open the private [TickScalper repository](https://github.com/Flux-web3/TickScalper).
2. Navigate to the correct run folder.
3. Choose **Add file → Upload files**.
4. Upload only the files required for that test.
5. Check that no password, investor password, full account number, personal document, IP address or private device path is included.
6. Commit the evidence with the test stage, exact symbol and Run ID in the message.

Keep original full logs private if they contain account identifiers. Upload only a redacted copy and note that redaction was applied. Never edit, rename or combine original machine-generated evidence files.

## 4. Project-owner evidence folders

- Compile logs: evidence/project-owner/compilation/
- Native test results: evidence/project-owner/native-tests/
- PR #19 DEMO trade evidence: evidence/project-owner/runtime-dual-strategy-pr19/

Keep CI/source-policy results, terminal order evidence and strategy research evidence distinguishable. A successful upload or compile is not proof of a successful broker order, safe trading or profitability.

## 5. Separate historical builds

PR #18 E3 is a read-only observer. E0 is an older one-shot mechanical order harness. Their CSVs, runbooks, artifacts and acceptance results belong only to those builds. Do not use them as PR #19 trade evidence.

**Release decision:** PR #19 is private owner-test only. Community distribution, community order testing, LIVE execution and the proposed 48-hour pilot are **NOT APPROVED**.