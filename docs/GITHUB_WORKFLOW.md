# TickScalper — account onboarding and evidence upload

## Current community status — 8 December 2026

**Community testing is not approved.** PR #19 is a private owner-test EA, not a community release. Do not distribute, install, compile, attach or run it as a community tester.

The project owner may currently perform only the no-trade startup check on a dedicated Tickmill-Demo hedging account. Master trading and MT5 Algo Trading must remain OFF. A separate release notice is required before any community test.

## 1. Tickmill account onboarding

For a new Tickmill registration, use the project's exact Introducing Broker (IB) link:

[Open the project Tickmill registration link](https://my.tickmill.com?utm_campaign=ib_link&utm_content=IB63002520&utm_medium=Open+Account&utm_source=link&lp=https%3a%2f%2fmy.tickmill.com%2fen%2fsign-up)

Keep the complete link unchanged. It may attribute the account to the project's IB partnership. No rebate, discount or other benefit is promised unless Tickmill confirms it.

If you already have a Tickmill account, do not create a duplicate account to obtain referral attribution. Ask Tickmill whether your existing account can be associated with the IB.

You may prepare a DEMO account for a possible future test, subject to Tickmill's rules and availability in your country:

1. Complete registration and any identity checks requested by Tickmill.
2. Create a **MetaTrader 5 DEMO** account. Do not open or fund a LIVE account for this project.
3. Download MT5 through Tickmill's official platform route or MetaTrader's official website.
4. In MT5, choose **File → Login to Trade Account** and select the exact **Tickmill-Demo** server.
5. Confirm that MT5 is connected and the account mode is DEMO.

Tickmill controls account eligibility, verification and account availability for each country and contracting entity.

## 2. Current PR #19 owner startup evidence

Use this section only for the private dual-strategy EA's current no-trade startup check. The install steps and settings are in [the owner test guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

Use the exact verified [build artifact 16089670739](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174/artifacts/16089670739), source commit `bd8313b2b3d44dcd81728431854d5f4fa09236bc`, and EA SHA-256:

`F029B6628FB508A1C7F9D306C37C11C05D90A9E4ED4C4B293D8AD8514E1C01B3`

For each chart/run, save:

1. Complete MT5 **Experts** log covering attachment and removal.
2. Saved EA Inputs file (`.set`).
3. Screenshot showing the exact Market Watch symbol, EA status and Inputs. Hide account details.
4. `test-notes.txt` recording the terminal build, exact symbol including suffix, DEMO/hedging mode, Run ID, date/time, source commit, EX5 SHA-256 and whether the EA displayed its READY message.
5. A note confirming master trading was OFF, MT5 Algo Trading was OFF, **Allow Algo Trading** was unchecked, and no order, deal or position was created.

Use a different Run ID for EURUSD and XAUUSD. Store each chart run separately:

`evidence/project-owner/runtime-dual-strategy-pr19/OWNER-001/<SYMBOL>/<RUN-ID>/`

This is the recommended destination structure for the PR #19 owner evidence. Do not put both charts or multiple runs in the same folder.

**Do not upload E0 harness CSVs or PR #18 observer CSVs as PR #19 evidence.** They are outputs from different programs and cannot prove the dual-strategy EA's behaviour.

## 3. Evidence for a later approved trade test

No trade-entry test is approved yet. If a later test is separately authorised, add to the matching run folder:

- Order, deal and position identifiers.
- Requested and filled volume, fill prices and timestamps.
- Initial broker-side stop-loss/take-profit and final position state.
- Commission, swap, fees and slippage.
- Full Experts log and the exact Inputs file used.

Use a new Run ID for each new chart run. An upload is not a PASS; the project owner must review and reconcile the evidence before accepting it.

## 4. Upload using GitHub

1. Open the private [TickScalper repository](https://github.com/Flux-web3/TickScalper).
2. Navigate to the correct run folder.
3. Choose **Add file → Upload files**.
4. Upload only the files required for that test.
5. Check that no password, investor password, full account number, personal document, IP address or private device path is included.
6. Commit the evidence with the Tester ID, exact symbol and Run ID in the message.

Keep the original full logs private if they contain account identifiers. Upload only a redacted copy, and note that redaction was applied. Never edit, rename or combine original machine-generated evidence files.

## 5. Project-owner evidence folders

- Compile logs: `evidence/project-owner/compilation/`
- Native test results: `evidence/project-owner/native-tests/`
- PR #19 no-trade startup evidence: `evidence/project-owner/runtime-dual-strategy-pr19/`

A successful upload is not a technical PASS. The project owner must check that the build, source, EX5 hash, Inputs and terminal evidence belong to the same run.

## 6. Separate historical builds

PR #18 E3 is a read-only observer. E0 is an older one-shot mechanical order harness. Their CSVs, runbooks, artifacts and acceptance results belong only to those builds. Use their specific evidence instructions only when the owner explicitly requests a test of that separate program.

**Current release decision:** PR #19 remains private owner-test only. Community distribution, community order testing, LIVE execution and the proposed 48-hour pilot are **NOT APPROVED**.