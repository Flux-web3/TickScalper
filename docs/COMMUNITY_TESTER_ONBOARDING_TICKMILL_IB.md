# Tickmill Community Tester Onboarding — IB Registration & DEMO Setup

## Current release status — 20 November 2026

**Community execution remains NOT APPROVED.** The 20 November owner E0 run was an unarmed identity/attachment check only; it did not execute orders. PR #15 is a strategy candidate, not an integrated EA. E1/E2 terminal runtime and STR-01 calibration/integration remain incomplete.

Do not distribute, compile or attach development builds for community execution. A separate continuous integrated DEMO EA, owner-side end-to-end validation, approved risk controls, exact binary/source hashes, tester-facing release package and explicit owner approval are required before the proposed 48-hour experiment can begin.

**Priority: VERY HIGH — mandatory registration entry point for all newly registering community testers.**  
**Status: onboarding procedure only. Community execution testing remains closed until the owner approves a compiled build and release package.**

## 1. Start registration through the project IB link

New community testers who do not already have a Tickmill account must begin registration through the project's Introducing Broker (IB) link:

**[Register with Tickmill through the project's IB link](https://my.tickmill.com?utm_campaign=ib_link&utm_content=IB63002520&utm_medium=Open+Account&utm_source=link&lp=https%3a%2f%2fmy.tickmill.com%2fen%2fsign-up)**

This is the owner's IB-tracked registration link. Use it as the first registration step so the registration is attributed through the supplied IB link. Do not replace it with a generic Tickmill homepage or an untracked link in community instructions.

The link is a referral/IB link; it must be presented transparently as such. Tickmill controls account approval, the contracting entity, verification and account availability. The link does not guarantee acceptance, a particular legal entity, trading conditions or an account type.

**Existing Tickmill clients:** do not create duplicate identities or accounts just to try to change referral attribution. Ask Tickmill through the official Client Area/support whether an existing account can be associated with the IB relationship before taking any action.

## 2. Complete Tickmill registration

1. Open the IB link above.
2. Complete Tickmill's registration flow using your own accurate personal details.
3. Select the correct individual account type and follow Tickmill's on-screen verification process. Tickmill may require proof of identity and proof of address.
4. Review the contracting Tickmill legal entity and client agreement shown for your country of residence. Do not assume all Tickmill entities or account products have identical eligibility or terms.
5. Never send identity documents, passwords, account login numbers or private account credentials to the project owner or another tester. Submit personal documents only through Tickmill's official website/Client Area.

Official references: [Tickmill account registration requirements](https://www.tickmill.com/about/faq/what-are-the-requirements-to-register-with-tickmill) and [Tickmill account-registration FAQ](https://www.tickmill.com/about/faq/topics/account-registration).

## 3. Open a DEMO MT5 account — no deposit or LIVE trading

The community project uses Tickmill MT5 DEMO for execution testing. A LIVE account, deposit or live trade is not required or authorised by this community test procedure.

1. Use Tickmill's official [MT5 Demo Account page](https://www.tickmill.com/trading/demo-account) or the Client Area's demo-account workflow after registration.
2. Select **MetaTrader 5 (MT5)** and a DEMO account. Select an account type appropriate to the test round (Raw/Classic) and record which one was created.
3. Choose the demo-account currency and leverage settings as available to your country/account. Do not choose leverage to maximise exposure; the harness will use broker-calculated margin and a strict test cap.
4. Submit the demo-account form and retrieve the demo login and server details using Tickmill's official delivery channel.
5. Download/install MT5 from Tickmill's official platform page or use the official MT5 application.
6. In MT5, select **File → Login to Trade Account**, enter the DEMO credentials and select the exact Tickmill DEMO server supplied for that account.
7. Confirm the terminal is connected to a DEMO account. The execution harness must reject LIVE, CONTEST, wrong-company and wrong-server environments.

Tickmill's published demo workflow is: complete the demo form, download the platform, connect to the Demo server, log in and then use the account for practice/testing. See [Tickmill's demo-account instructions](https://www.tickmill.com/trading/demo-account) and [How to create an MT4/MT5 demo account](https://www.tickmill.com/about/faq/how-do-i-create-an-mt4mt5-demo-account).

## 4. Prepare both test instruments

The project tests **EURUSD and gold (XAUUSD) in parallel**, not one instrument as a later afterthought.

1. In MT5 Market Watch, use **Show All** if needed and locate EURUSD and XAUUSD.
2. Open each instrument's Specification and record the exact symbol name (including any suffix), digits, point, trade tick size/value, contract size, minimum/maximum/step volume, stops level, freeze level, execution mode, permitted filling mode, sessions and current commission/spread conditions.
3. Tickmill's published canonical gold symbol is **XAUUSD**. The user typo "ZAUUSD" is not the standard Tickmill gold symbol. If the connected account displays a different gold alias, stop and have the owner review it rather than renaming or guessing.
4. Open one EURUSD chart and one XAUUSD chart. The approved build will use one separately configured EA instance per chart.
5. Each instance must use the tester's pseudonymous Tester ID, a different Run ID and Magic Number. InpTesterId must match the tester's evidence directory; each instrument must have separate settings (.set), event CSV, summary CSV and terminal logs.
6. Both instances run independently. They are intended to be active in the same test window, but different symbols may receive their next eligible tick at different times; they are not an atomic pair order.

## 4A. First attach — metadata-only preflight (no order)

For the initial unarmed inspection on EURUSD and XAUUSD:
1. Set the pseudonymous Tester ID, unique Run ID, exact Tickmill company/server and exact Market Watch symbol.
2. Keep `InpArmExecution=false` and leave `InpArmToken` blank.
3. `InpMagicNumber=0` is allowed for this unarmed metadata-only attach. Do not invent or reuse a Magic Number for the preflight.
4. The risk budget, stop distance, spread limit, commission/fee/slippage reserves and FOK compatibility are not needed for this read-only metadata capture. No order can be submitted while unarmed.
5. Attach one instance to EURUSD and one to XAUUSD, then preserve each summary and symbol specification. Use the exact suffix shown by Market Watch.
6. The owner uses these snapshots to calculate instrument-specific stop, spread, commission/fee/slippage and risk settings. A non-zero unique Magic Number and all armed trade inputs become mandatory only in a later owner-approved order test.

Do not change `InpArmExecution` to true during this preflight. The metadata capture is not an execution test and does not authorise an order.

## 5. Risk and account-isolation rules for paired tests

- Maximum harness volume is 0.01 lot per order in v0.1.0; actual volume is rounded down to the broker step.
- Every event is recorded with Tester ID, Run ID, event ID/sequence, server time and local monotonic microseconds. Preserve event files unchanged. If minimum volume cannot fit the risk and margin budget, no trade is allowed.
- Each instance has a maximum projected margin use of **2.0% of free margin**. With one EURUSD and one XAUUSD instance, the combined target ceiling is **4.0%**, leaving headroom below 5%.
- The initial harness requires **Fill-or-Kill (FOK)** for market entry. Request/Instant execution modes permit FOK by mode; Market/Exchange modes must advertise FOK in the Symbol Specification. If FOK is unavailable, do not switch to IOC or RETURN; stop and send the exact Symbol Specification and execution mode to the owner for review.
- Split the owner-approved combined DEMO test loss budget between the two instruments, allocating no more than 50% to either instance. The owner supplies/approves the actual account-currency limits per test round.
- No unrelated manual trades, pending orders or other EAs should be active on the dedicated test account during paired execution runs.
- Each symbol has different contract and price properties. Do not copy EURUSD stop distance, spread limit, commission reserve, slippage reserve or volume assumptions into XAUUSD.
- Do not increase volume, risk, stop exposure or margin ceilings to force a test through. A risk/margin rejection is a valid fail-closed outcome.
- No grid, martingale, averaging, scale-in, auto re-entry or LIVE order is part of this test.

## 6. What the tester must submit to the project

Before a test run, submit the following non-secret setup metadata:

- Pseudonymous Tester ID (not a real name).
- Exact Tickmill company and DEMO server names as shown in MT5.
- Exact InpTesterId pseudonym that will be entered into both instrument instances.
- Account product label (Raw Demo or Classic Demo), base currency and leverage.
- Exact EURUSD and XAUUSD Market Watch symbol names.
- Terminal build and MetaEditor build.
- Symbol Specification details/screenshots for both instruments, with account login identifiers redacted.
- Confirmation that no unrelated positions/pending orders/other EAs are active on the test account.

For each instrument/run, preserve:
- source/build ID, source commit, EX5 hash and exact .set inputs;
- unique Run ID and Magic Number;
- full Experts and Journal logs;
- harness event and summary CSV files;
- MT5 History export/screenshots showing request, deals, position and closure;
- symbol, spread, quote-age, margin, fill, commission, swap, P&L and latency-related evidence.

Upload files to the private repository using [the GitHub evidence workflow](GITHUB_WORKFLOW.md). Do not upload passwords, investor passwords, personal identity documents, account login IDs or unredacted screenshots.

## 6A. Output folders and final close-state acceptance

Each tester's Common Files output is segregated under:

`Terminal\Common\Files\TickScalper\STR1_DEMO_EXECUTION\T_<TesterId>\`

The project uses one folder per pseudonymous Tester ID, with a separate Run ID bundle for each instrument and direction. Do not merge EURUSD and XAUUSD event files.

A run cannot be called PASS merely because the chart shows no open position. The review must confirm:
- no pending order of **any Magic Number** remains on the tested symbol;
- MT5 position history for the stable POSITION_IDENTIFIER/DEAL_POSITION_ID contains the full entry and exit deal set;
- entry and exit direction, ownership, exit reason and total volume reconcile;
- total entry volume equals total exit volume within the broker's volume-step tolerance;
- weighted entry and exit prices, commission, swap, fees and realised P&L match the History export;
- OrderCheck, entry and close return codes are recorded independently.

A pending order, partial fill/remainder, unexpected close reason, missing history deal, volume mismatch or unknown ownership is REVIEW/MANUAL_INTERVENTION_REQUIRED, not PASS.

The summary also captures the pre-entry Bid/Ask/spread, quote time and age, free margin, equity, balance, OrderCheck's reported margin figures and the full input cost/risk configuration. Preserve these fields for execution-cost analysis.

## 7. Community release gate

Community testers must **not** download, compile, attach or arm the current source draft. The harness has CI compile evidence, but community release is not approved.

The owner will announce the approved release and provide the exact compiled ZIP, EX5 SHA-256, matching source revision, test settings and the release-specific procedure. The first community run starts unarmed and must be explicitly approved by the owner before any DEMO order is enabled.

A tester must stop immediately and notify the owner if:
- MT5 does not show the exact Tickmill DEMO server/account mode;
- the EA reports identity, risk, symbol or margin mismatch;
- an open position or pending order remains after a run;
- the EA reports MANUAL_INTERVENTION_REQUIRED;
- the requested stop is missing or altered;
- any account credentials or personal data may have been exposed.

## 8. Important interpretation

Tickmill states that demo accounts use simulated funds and may not reproduce live slippage; price updates may differ from live. DEMO execution validates software/broker-demo mechanics, not live liquidity, live slippage, profitability or permission for high-frequency activity. Any eventual LIVE pilot is a separate approval stage.

References:
- [Tickmill demo account](https://www.tickmill.com/trading/demo-account)
- [Tickmill demo/live account differences](https://www.tickmill.com/about/faq/topics/trading-accounts)
- [Tickmill account-registration requirements](https://www.tickmill.com/about/faq/what-are-the-requirements-to-register-with-tickmill)
- [Tickmill XAUUSD instrument and trading information](https://www.tickmill.com/instruments/commodities)
