# DEMO acceptance programme (owner-operated)

**DEFERRED by the owner on 2026-12-30: T12 and every other terminal, broker, DEMO and power-loss test. Status of each: NOT RUN. Do not start any of them until the owner says so.**

For harness **1.007**, Tickmill **DEMO** only, 0.01 lot. **None of these tests has been run.** Only the owner logs in and operates the terminal. This file gives permission for nothing. **Work from `OWNER_ACCEPTANCE_CHECKLIST.md`**, the one list in test order with inputs, commands and approvals; this file has the full fields and the recovery of each test; the rules behind them are in `OPERATING_SAFETY.md` (below: OS).

## 1. Rules for every test

1. One test at a time, in the order of section 3. A failed test stops the programme until it has been reviewed.
2. Where approval is needed, the owner gives it in writing for that one test and that one account, before the inputs are typed.
3. Do not edit, move or delete any file in the two `TickScalper` folders (`Common\Files` and `MQL5\Files`). Copy them.
4. Never use a LIVE account. Never touch the separate v1.1.5 XAUUSD HALT.
5. Never write a login, password or full account number into evidence that leaves your computer. File names contain an account hash; treat them as private too.
6. An empty History tab does not prove that nothing happened. Set History to "All" and wait until the terminal has loaded it.

**Stop at once, change nothing, copy both folders and ask for a review if:**

- the log says `COULD NOT BE WRITTEN TO EITHER MARKER FILE`;
- an order, deal or position appears that you did not approve, or there is a second one;
- HALT appears where the test does not expect it, or disappears;
- the terminal, Windows or the power failed during a test with an order or a position.

**The standard evidence set ("ES" below),** before and after each test:

- screenshots of the Experts, Journal, Trade and History tabs, with time;
- the harness inputs (saved as a `.set` file; remove the login before sharing);
- copies of both `TickScalper` folders and a SHA-256 list of the files. PowerShell: `Get-ChildItem -Recurse -File | Get-FileHash -Algorithm SHA256`.

**If something is open and the program does not help:** the stop loss at the broker keeps working. Close exactly that position, or cancel exactly that order, by hand in the Trade tab. Then OS section 7.

## 2. Preparation

### 2.1 Clean the terminal (removing old senders)

No code can stop an old compiled file from trading. This step is therefore a condition for every test from T4 on.

1. Use one designated DEMO terminal with its own installation folder, not the one that holds v1.1.5.
2. Turn **Algo Trading** off.
3. Check that every chart and every saved profile and template has no Expert Advisor attached. Leave the terminal that holds v1.1.5 as it is, closed, and never log in to a test account with it.
4. List every `.ex5` and `.mq5` under `MQL5\Experts` and `MQL5\Scripts`, with SHA-256. Save the list.
5. Move out of the `MQL5` folder: E0 (`TickScalper_E0_ExecutionProbe`, above all 1.000), every harness before 1.007, `DualStrategyDemoEA`, `STR1_DemoExecutionHarness`, the older `TickScalper_STR1`, and any other EA. Keep the moved files as an archive; do not destroy them.
6. Copy in the harness and the setup script from **one** build package. Compare their SHA-256 with `manifest-sha256.txt` in the same package.
7. Restart the terminal. Check that the Navigator shows only the harness and the setup script, and that no chart loads an EA.
8. Make sure no other terminal, VPS, mobile app or signal service trades on the same account.

Evidence: both lists, the hash comparison, a screenshot of the Navigator.

### 2.2 Accounts

One account allows **one submitting start** (OS section 6). Changing an input, the chart period or restarting the terminal is a new start. If a start was refused before a reservation and without HALT, the account can be used again (`UNUSED`).

| Account | Tests |
|---|---|
| any account older builds used | T12 only |
| A | setup, T1, T2, T2b, T3, T15, then T4, T5, T9 (working), T13, T11 |
| B | setup, T6 |
| C | setup, T7, T8, T9 (activated, protected), T13, T14 |
| D | setup, T17 |
| E (optional) | setup, T16 |
| F, G, H | setup, power-loss tests P0, P2, P3. P1 uses account D |

Every account must be new and never used, Tickmill-Demo, USD, hedging. T10, T11 and T18 use whichever account they occur on.

### 2.3 Risk limits: the owner's own numbers

The project proposes **no** value. Decide and write down each of these before setup. They are bound once, and must then be typed exactly the same in the harness, where the names begin with `InpPolicy…` (table in the checklist, part 4). The harness also needs `InpRiskMasterEnabled=true`, which setup does not ask for.

| Setup field | Meaning | Your value |
|---|---|---|
| `InpPolicyId` | Your name for this policy | |
| `InpMaxTradeRiskCurrency` | Most one trade may lose | |
| `InpMaxOrderVolumeLots` | Largest order. The harness accepts at most 0.01 | |
| `InpMaxTotalOpenRiskCurrency` | Open risk of the whole account | |
| `InpMaxSymbolOpenRiskCurrency` | Open risk per symbol | |
| `InpMaxStrategyOpenRiskCurrency` | Open risk per strategy | |
| `InpMaxMarginUsePercentEquity` | Margin. The harness accepts at most 4 | |
| `InpMaxDailyLossCurrency` | Loss of the broker-server day that stops the account | |
| `InpMaxOpenPositions` | Positions at the same time | |
| `InpCommissionReservePerLot` | Commission to plan with | |
| `InpSwapReservePerLot` | Swap to plan with | |
| `InpSlippageReservePerLot` | Slippage to plan with | |
| `InpOtherFeeReservePerLot` | Other fees to plan with | |
| `InpMaxEntryDeviationPoints` | Allowed price difference; **also used for the one closing request at the loss cap**. Must be above 0. Too small and that request can be refused, and it is not repeated | |

Per trade 2% is the default (`InpRiskPerTradePercent`) and may be edited. The 20% cap per chart is fixed. The strictest limit wins.

### 2.4 Setup of one account

`PERSISTENCE_INTEGRITY.md` section 7. Needs your approval per account. It sends nothing to the broker.

1. Log in to the fresh account in the designated terminal.
2. Run `STR1_PolicyBinding_Setup` with `InpMode=PREVIEW` and your numbers. Compare every line with your list.
3. Run it again with `COMMIT`, the fingerprint from the preview, the phrase and the declaration that the account was never used. Answer Yes only if the dialog shows your numbers. Enter means No.
4. Expected: `STR1 POLICY SETUP COMMITTED`. If it says `NOT COMPLETED`: stop, use another account, keep the files.

## 3. Order and approval

| Step | Tests | Can it send? | Approval |
|---|---|---|---|
| 1 | Clean the terminal | No | Owner decides |
| 2 | T12 | No | Once for "reading tests" |
| 3 | Setup of account A | No | **Yes, per account** |
| 4 | T1, T2, T2b, T3, T15 | No | Once for "reading tests" |
| 5 | T4 with T9 (working) and T14, T5, T13 | **Yes** | **Yes, per order** |
| 6 | T6 on B | **Yes** | **Yes, order and cancel** |
| 7 | T7, T9 (activated, protected), T8, T13, T14 on C | **Yes** | **Yes, per order** |
| 8 | T17 on D | **Yes** | **Yes, order, close by hand and release** |
| 9 | T10, T11, T18, T16 | see there | see there |
| 10 | Power-loss tests P0 to P3 | P2, P3 yes | **Yes, per test** |

After step 4 stop and review the evidence before the first order.

## 4. Tests that send nothing

### T12 — Accounts used by older builds

| Field | |
|---|---|
| **Objective** | Find out what old files say, without changing them |
| **Preconditions** | 2.1 done. Files copied and hashed first |
| **Terminal and account state** | Logged in to a DEMO account an older build used. Algo Trading off |
| **Owner action** | Attach with `OBSERVE_ONLY`, exact login, an instance id. Wait 1 minute. Remove. Repeat for each such account |
| **Expected result** | A refused start with a class from `PERSISTENCE_INTEGRITY.md` section 4 (for example `LEGACY_TIMESTAMP:`), or a clean start with a non-empty ledger. A HALT marker (`.kill`, `.halt`) may be added if the order journal is lost or damaged; that is intended |
| **Evidence** | ES; the first refusal line |
| **Fails if** | The hash of a file that existed before changed, or one is gone. `MISSING:` or `EMPTY_UNPROVEN:` is not a failure of the program, but means history may be lost |
| **Recovery** | Keep the files. Do not use the account again for orders |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only |

### T1 — Attach and observe

| Field | |
|---|---|
| **Objective** | Setup, start checks and reporting work in a real terminal |
| **Preconditions** | Account A set up (2.4) |
| **Terminal and account state** | Flat. Algo Trading off is enough |
| **Owner action** | `OBSERVE_ONLY`, periodic reconciliation **on** (5 s; the default is off), all policy inputs as bound, `InpRiskMasterEnabled=true` (the default is false; then reconciliation only says `PAUSED`). Leave it for 5 minutes |
| **Expected result** | `PERSISTENCE halt_active=false halt_sources=NONE consistency=CONSISTENT orphaned_reservations=0 setup_evidence=VALID journal_witness=VALID`, `RUN NEW_ORDER_POSSIBLE_IN_THIS_START`, `CHART_RISK charts=0`. Then `RECONCILIATION ok=true` |
| **Evidence** | ES |
| **Fails if** | Any other status, the login in the log, anything in Trade or History |
| **Recovery** | None needed. Remove the harness from the chart, keep the files, review |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only |

### T2 — Second instance

| Field | |
|---|---|
| **Objective** | Two harnesses cannot run on one account |
| **Preconditions** | T1 running |
| **Terminal and account state** | As T1 |
| **Owner action** | Attach a second harness with the same inputs on another chart **of the same symbol** (otherwise it is refused for the symbol, which proves nothing) |
| **Expected result** | The second one: `ANOTHER_INSTANCE_ACTIVE_FOR_THIS_ACCOUNT` and it is not started. The first continues |
| **Evidence** | ES |
| **Fails if** | Both run |
| **Recovery** | Remove both, then T1 again |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only |

### T3 — Preflight

| Field | |
|---|---|
| **Objective** | Input checks work and create nothing |
| **Preconditions** | T1 passed |
| **Terminal and account state** | Flat, market open so that a quote is fresh |
| **Owner action** | `PREFLIGHT_ONLY`, arm off, approval inputs empty, inputs of T1, `InpChartRiskId`, magic number and all order inputs set (checklist, part 5). For a Buy: trigger above limit above stop loss; for a Sell the reverse. (a) valid prices; (b) stop loss on the wrong side of the protected limit; (c) as (a) with `InpPolicyMaxEntryDeviationPoints=0` |
| **Expected result** | (a) every line `VALID` or `READY`, `PREFLIGHT_COMPLETE result=VALID`. (b) `static_geometry=REJECTED reason=STATIC_GEOMETRY_STOP_LOSS_ON_WRONG_SIDE_OF_LIMIT`. (c) `closing_deviation=REJECTED`; the policy line is also rejected unless 0 was bound. Always `reservation_created=false journal_written=false ordercheck_called=false ordersend_called=false` |
| **Evidence** | ES; ledger and journal hashes before and after |
| **Fails if** | A hash changed, or anything in Trade or History |
| **Recovery** | None needed. Remove the harness from the chart |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only |

### T15 — Another terminal folder

| Field | |
|---|---|
| **Objective** | Records moved to another installation are not trusted for new orders |
| **Preconditions** | Account A set up in terminal 1. Harness removed there |
| **Terminal and account state** | Account A logged in in a second, equally cleaned installation, same computer and Windows user, same harness file, Algo Trading off |
| **Owner action** | `OBSERVE_ONLY` in terminal 2. Remove it and close terminal 2. Then T1 again in terminal 1 |
| **Expected result** | Terminal 2: `RUN NO_NEW_ORDER …` or a `journal_witness` other than `VALID`, and no HALT. Terminal 1 afterwards: as in T1 |
| **Evidence** | ES from both terminals |
| **Fails if** | `NEW_ORDER_POSSIBLE_IN_THIS_START` in terminal 2, or HALT |
| **Recovery** | Remove both, keep files, review |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only |

### T2b — Alerts, dialogs and timer

| Field | |
|---|---|
| **Objective** | The parts the simulated tests replace work in the real terminal |
| **Preconditions** | T1 passed. Account A |
| **Terminal and account state** | Flat. **Algo Trading off**, so that a Yes by mistake still sends nothing |
| **Owner action** | (a) In `OBSERVE_ONLY`, look at the time between two `RECONCILIATION` lines. (b) Disconnect the network, attach the harness. (c) Reconnect and attach again. (d) `PROTECT_CHART`, arm on, phrase typed, valid deviation: when the dialog appears press **Enter** |
| **Expected result** | (a) Reconciliation lines keep coming (they are logged less often than they run). (b) The start is refused, with an alert that the terminal is not connected. (c) Normal start. (d) The dialog shows the chart status and the allowed price difference; Enter means No: `PROTECTION DECLINED BY OPERATOR` |
| **Evidence** | ES; screenshots of the alert and the dialog |
| **Fails if** | No alert, no dialog, or Enter confirms |
| **Recovery** | Remove the harness. Do not go on to T4: without alerts and dialogs the protection depends on the log alone |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only |

MetaQuotes documents that [a refused start unloads the program](https://www.mql5.com/en/docs/event_handlers/oninit). So after a terminal restart without connection the harness must be attached again by hand. T2b (b) shows this.

## 5. Tests that send a DEMO request

Common conditions for every submit (T4 to T8, T16, T17):

- Steps 1 to 4 passed and reviewed. The account is fresh, set up, flat and has no pending order. Algo Trading on.
- `SUBMIT_ONE_PENDING`; `InpArmedTestCase` = `T4` to `T9` (T16, T17 and P3 use `T7`, P2 uses `T4`); `InpArmedTestApproval` = `OWNER_APPROVES_<case>_<instance id>`; arm on; phrase typed; reconciliation on, 2 to 5 s.
- First run the same inputs as `PREFLIGHT_ONLY`; it must say `result=VALID`.
- Read every line of the dialog. **Yes also allows this start to close the position at the 20% cap.** Enter means No.
- Stay at the terminal until the order or position has ended and is reconciled.

### T4 — Placement and working

| Field | |
|---|---|
| **Objective** | One order is placed once and recognised |
| **Preconditions** | Common conditions. Account A |
| **Terminal and account state** | Fresh account, flat, Algo Trading on |
| **Owner action** | Submit with a trigger far from the price, so that it does not fill |
| **Expected result** | `SUBMIT RESULT submitted=true`; journal `ACKNOWLEDGED`, then `WORKING`. Trade tab: exactly one Stop-Limit order with stop loss and a 300 s expiry |
| **Evidence** | ES; order number, `ORDER_COMMENT`, setup and expiry time |
| **Fails if** | Two orders, no stop loss, another expiry, HALT, or `UNKNOWN` |
| **Recovery** | If the outcome is unclear, do not submit again. Wait for the 300 s expiry, look at Trade and History, copy the files, review |
| **Can it send, change or cancel a broker order?** | **Yes, sends one order** |
| **Separate approval** | **Yes, this order** |

### T5 — Expiry

| Field | |
|---|---|
| **Objective** | The broker ends the order by itself, and what volume it then reports |
| **Preconditions** | T4 working |
| **Terminal and account state** | Account A, harness running with reconciliation on, also after a restart for T9 |
| **Owner action** | Do nothing for 6 minutes |
| **Expected result** | History: state Expired, remaining volume = initial volume. Journal `CANCELLED_NO_FILL`, ledger `RELEASE_PENDING`, no HALT |
| **Evidence** | ES; **time the order left the Trade tab; initial and remaining volume in History** |
| **Fails if** | The order is still there 60 s after its expiry (HALT and `…OPERATOR_CANCEL_REQUIRED`) |
| **Recovery** | If remaining volume is 0, HALT is expected: Tickmill reports it differently. Stop and report, no further submits. If the order is still active: `CANCEL_ONE_PENDING` with its own approval, or cancel it by hand |
| **Can it send, change or cancel a broker order?** | No new request. A recovery cancel would be one |
| **Separate approval** | Covered by T4. **A recovery cancel: yes** |

### T6 — Operator cancel

| Field | |
|---|---|
| **Objective** | One cancel request, one proof |
| **Preconditions** | Common conditions. Account B. Order placed as in T4 |
| **Terminal and account state** | Fresh account B with one working order. Prepare the inputs before you submit: the order lives 300 s |
| **Owner action** | Change the action to `CANCEL_ONE_PENDING`, arm on, cancel phrase, exact intent id from the log. Yes. When it is finished, start the same action once more |
| **Expected result** | One remove request. `CANCEL_REQUESTED`, `CANCEL_ACKNOWLEDGED`, `CANCELLED_NO_FILL`; remaining volume as in T5. At the second try the dialog appears again; after Yes the log says `CANCEL BLOCKED` (or `CANCEL STATUS` if the first is not finished) and nothing is sent |
| **Evidence** | ES; remaining volume in History |
| **Fails if** | A second remove request in the Journal tab, or a release before History shows the end |
| **Recovery** | If the first answer is missing, the log says so and nothing is repeated by itself. If the broker still shows the order, you may start the action again; it asks you again. Otherwise wait for expiry |
| **Can it send, change or cancel a broker order?** | **Yes, one order and one removal** |
| **Separate approval** | **Yes, the order and the cancel** |

### T7 — Activation and full fill

| Field | |
|---|---|
| **Objective** | The order becomes a Limit order, fills, and is protected |
| **Preconditions** | Common conditions. Account C. T4 to T6 passed |
| **Terminal and account state** | Fresh account, flat, Algo Trading on, liquid hours, no major news |
| **Owner action** | Submit with the trigger near the price. Watch |
| **Expected result** | The same order number becomes a Limit order. The fill is not worse than the protected limit. Position with a stop loss at the broker. Journal `PROTECTED` |
| **Evidence** | ES; `ORDER_TICKET`, `DEAL_ORDER`, `DEAL_POSITION_ID`, `POSITION_IDENTIFIER`, fill price, magic, comment |
| **Fails if** | No stop loss at the broker, a second order or position, HALT |
| **Recovery** | No stop loss: close the position by hand at once, then T17 (b) to (e). Not activated, or activated but the price did not come back to the limit: it expires. That is no result, not a failure. The account has had its run; use a fresh one with a new approval |
| **Can it send, change or cancel a broker order?** | **Yes, sends one order that can lose money (DEMO)** |
| **Separate approval** | **Yes, this order** |

### T8 — Close by stop loss or take profit

| Field | |
|---|---|
| **Objective** | A server-side close is recognised and released by itself |
| **Preconditions** | T7 with an open position |
| **Terminal and account state** | Account C, harness running with permission to close at the cap |
| **Owner action** | Wait until the stop loss or take profit is hit. Do not close by hand |
| **Expected result** | Journal `CLOSED_CONFIRMED`, one ledger `RELEASE`, no HALT |
| **Evidence** | ES; exit deal: reason, magic, comment, price against the stop loss (slippage), commission, swap |
| **Fails if** | HALT, or a release before the closing deal is in History |
| **Recovery** | Keep the files. If the reservation stays, see T17 |
| **Can it send, change or cancel a broker order?** | The broker closes it. The harness sends nothing below the 20% cap |
| **Separate approval** | Covered by T7 |

### T9 — Restart

| Field | |
|---|---|
| **Objective** | A restart recognises the state, repeats nothing and may not trade again |
| **Preconditions** | An order working (A), or activated or filled (C) |
| **Terminal and account state** | As T4 or T7. A working order lives 300 s: prepare the steps first |
| **Owner action** | In each state: (a) remove and attach again in `OBSERVE_ONLY`; (b) change the chart period; (c) close and start the terminal normally. With a position: then start `PROTECT_CHART` |
| **Expected result** | Same journal state. `RUN NO_NEW_ORDER … ACCOUNT_ALREADY_HAD_ITS_RUN`. No request in the Journal tab. With a position: an alert that this start may not close at the cap, until `PROTECT_CHART` is confirmed. If the terminal starts without connection: refused start with alert; attach again |
| **Evidence** | ES for each restart |
| **Fails if** | A new order or removal, another state, a cleared HALT |
| **Recovery** | The broker's stop loss protects a position meanwhile. Attach again, `PROTECT_CHART` |
| **Can it send, change or cancel a broker order?** | No request below the cap. `PROTECT_CHART` allows one closing request at the cap |
| **Separate approval** | Covered by T4 and T7. `PROTECT_CHART`: its own arm and dialog |

### T13 — Release records

| Field | |
|---|---|
| **Objective** | One release per finished trade, never repeated |
| **Preconditions** | T5 and T8 finished |
| **Terminal and account state** | Accounts A and C |
| **Owner action** | Remove, attach in `OBSERVE_ONLY`, wait 1 minute. Twice |
| **Expected result** | Exactly one `RELEASE_PENDING` or `RELEASE` line per intent. Ledger hash the same after each attach |
| **Evidence** | ES; hashes |
| **Fails if** | A second line or a changed earlier line |
| **Recovery** | Keep the files, review |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No |

### T14 — Ownership numbers and comment

| Field | |
|---|---|
| **Objective** | Which numbers and texts Tickmill keeps |
| **Preconditions** | Done during T4 and T7 |
| **Terminal and account state** | As T4 and T7 |
| **Owner action** | Write down number, magic and comment before and after activation and in the deal |
| **Expected result** | Same order number before and after. `DEAL_ORDER` = order number. Comment `S1_` + 24 characters kept |
| **Evidence** | The table in section 7 |
| **Fails if** | Order number changes: then the harness raises HALT, which is right, and the design must be reviewed. A changed comment is a finding, not an unsafe state |
| **Recovery** | Report |
| **Can it send, change or cancel a broker order?** | No request of its own |
| **Separate approval** | No |

### T10 — Partial fill

| Field | |
|---|---|
| **Objective** | A part-filled order keeps its reservation; the rest is left to the owner |
| **Preconditions** | Only if the broker produces one. **Do not try to provoke it.** At 0.01 lot, the usual smallest volume, it may never happen |
| **Terminal and account state** | As T7 |
| **Owner action** | Read the log. Optional: one `CANCEL_ONE_PENDING` for the remainder |
| **Expected result** | HALT, full reservation kept, no automatic removal |
| **Evidence** | ES |
| **Fails if** | An automatic removal, or a smaller reservation |
| **Recovery** | Let the rest expire (300 s) or cancel it once. Then follow the position as in T8 or T17 |
| **Can it send, change or cancel a broker order?** | Only if you cancel: one removal |
| **Separate approval** | **Yes, for the cancel** |

### T11 — Locked file

| Field | |
|---|---|
| **Objective** | A file held open by another program delays, but never duplicates |
| **Preconditions** | Account A, after T13. T1 inputs running |
| **Terminal and account state** | Flat |
| **Owner action** | PowerShell on the journal file of this account: `$f=[IO.File]::Open($path,'Open','Read','None'); Start-Sleep 20; $f.Close()`. This opens for reading and changes nothing |
| **Expected result** | Reconciliation lines report a lock reason for about 20 s, then `ok=true` again. If HALT is stored, write down its reason: safe, but a finding |
| **Evidence** | ES; hashes before and after |
| **Fails if** | Changed hash, or a request in the Journal tab |
| **Recovery** | Close PowerShell. Attach again, review |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | No, reading only. With an order or position open: do not do it |

### T16 — Loss cap (optional)

| Field | |
|---|---|
| **Objective** | The 20% cap stores HALT and sends one close |
| **Preconditions** | Separate decision. With 0.01 lot it needs an account with a very small starting balance; whether Tickmill offers one is unverified. T7 to T9 passed |
| **Terminal and account state** | Account E. A position whose loss can reach 20% of the starting equity before its stop loss |
| **Owner action** | Submit as T7, watch |
| **Expected result** | `CHART_LOSS_CAP state=CAP_REACHED`, HALT stored, one closing deal, position gone |
| **Evidence** | ES; loss in percent at the end, time between the crossing and the deal, slippage |
| **Fails if** | More than one closing request, or HALT missing |
| **Recovery** | Refused, unanswered or partial close: follow the `STR1 MANUAL STEP` lines and the table in OS section 7. Never wait for a repeat, there is none |
| **Can it send, change or cancel a broker order?** | **Yes, one order and one close** |
| **Separate approval** | **Yes, order and close** |

### T17 — Close by hand and reconcile

| Field | |
|---|---|
| **Objective** | A close by hand is released only by the owner with complete evidence |
| **Preconditions** | Common conditions. Account D. T7 and T8 passed |
| **Terminal and account state** | Position open and `PROTECTED` |
| **Owner action** | Close the position by hand in the Trade tab. (a) Let the harness reconcile. (b) Within 60 s: `RECONCILE_CLOSED_POSITION`. (c) After 60 s: again, answer **No**. (d) Again, compare the dialog with History, **Yes**. (e) Once more |
| **Expected result** | (a) HALT, reservation kept, `EXIT_DIRECTION_REASON…`. (b) `TOO_SOON`. (c) `DECLINED`. (d) `RECONCILED_BY_OWNER_HALT_KEPT` and one new `RELEASE` line. (e) `ALREADY_RELEASED`. HALT active to the end |
| **Evidence** | ES after each step; **reason, magic and comment of the exit deal** |
| **Fails if** | A release in (a), (b) or (c); HALT gone; evidence different from History |
| **Recovery** | If the evidence never becomes complete, the reservation stays for good. That is intended. Keep the files; the account is finished |
| **Can it send, change or cancel a broker order?** | The order, and your own close by hand. The reconciliation sends nothing |
| **Separate approval** | **Yes: order, close by hand, release** |

### T18 — Late fill

| Field | |
|---|---|
| **Objective** | What Tickmill shows when an order fills after its position was closed |
| **Preconditions** | Cannot be produced on purpose. Only if it happens |
| **Terminal and account state** | HALT stored, alert shown |
| **Owner action** | Close by hand what is open, wait 60 s, then as T17 (d) |
| **Expected result** | `LATE_FILL`, HALT, alert, and no closing request of the harness for the late part |
| **Evidence** | ES; order, deal and position numbers of both parts |
| **Fails if** | A second closing request of the harness, or an automatic release |
| **Recovery** | OS section 7, "Late fills" |
| **Can it send, change or cancel a broker order?** | Only your close by hand |
| **Separate approval** | **Yes, for the release** |

## 6. Power loss

Only a real power cut on the computer that will trade can show this. Ending a process, restarting Windows or stopping a virtual machine does **not** count. It can damage the disk or other data: use a computer without anything important, with a backup. On a rented server the owner usually cannot cut the power. Then this stays unproven there, and unattended trading on it is not covered by this programme.

Record first: computer, disk model and type, file system, Windows disk policy "Write caching" (on or off), any battery or UPS, terminal build.

### P0 — During setup

| Field | |
|---|---|
| **Objective** | A half-finished setup is recognised |
| **Preconditions** | 2.1 done. Backup. Account F, fresh |
| **Terminal and account state** | Setup script ready in `COMMIT` |
| **Owner action** | Confirm, and cut the power as soon as you have answered Yes. Power back, start Windows, copy both folders **before** starting MT5. Then the harness in `OBSERVE_ONLY` |
| **Expected result** | Either `setup_evidence=VALID` with all files, or no new order possible and setup refuses to run again |
| **Evidence** | ES; time of the cut |
| **Fails if** | `NEW_ORDER_POSSIBLE_IN_THIS_START` although a file is missing or empty |
| **Recovery** | Account finished. Use a new one |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | **Yes: setup and power cut** |

### P1 — After HALT

| Field | |
|---|---|
| **Objective** | HALT survives |
| **Preconditions** | T17 finished on account D (HALT active) |
| **Terminal and account state** | Harness removed, terminal running |
| **Owner action** | Attach in `OBSERVE_ONLY`, wait for one reconciliation, cut the power. Power back, start Windows, copy both folders **before** starting MT5. Then the harness in `OBSERVE_ONLY` |
| **Expected result** | HALT active, same reservations, no request |
| **Evidence** | ES |
| **Fails if** | HALT gone, or a new order possible |
| **Recovery** | Keep the files, review |
| **Can it send, change or cancel a broker order?** | No |
| **Separate approval** | **Yes: power cut** |

### P2 — Directly after a submit

| Field | |
|---|---|
| **Objective** | No second order after the cut, whatever was stored |
| **Preconditions** | T4 to T6 passed. Account G, trigger far from the price |
| **Terminal and account state** | Order just placed; it expires by itself after 300 s |
| **Owner action** | Submit, cut the power within a few seconds after Yes. Power back, start Windows, copy both folders **before** starting MT5. Then the harness in `OBSERVE_ONLY` |
| **Expected result** | `RUN NO_NEW_ORDER`. The order is recognised, or HALT, or the start is refused. Exactly one order in History |
| **Evidence** | ES; the order's times in History |
| **Fails if** | A new order possible, a second order, or a reservation gone without proof |
| **Recovery** | Look at the account from another device. The order ends by itself; cancel by hand if not |
| **Can it send, change or cancel a broker order?** | **Yes, one order** |
| **Separate approval** | **Yes: order and power cut** |

### P3 — With an open position

| Field | |
|---|---|
| **Objective** | The position stays protected by the broker and is recognised again |
| **Preconditions** | T7 to T9 passed. Account H |
| **Terminal and account state** | Position open with its stop loss at the broker |
| **Owner action** | Cut the power. Power back, start Windows, copy both folders **before** starting MT5. Then the harness in `OBSERVE_ONLY`, then `PROTECT_CHART` |
| **Expected result** | Position, stop loss and journal state unchanged, or HALT. `PROTECT_CHART` can be confirmed, or the log says why not |
| **Evidence** | ES |
| **Fails if** | A new order possible, or the position is not reported |
| **Recovery** | Watch from another device. Close by hand if in doubt |
| **Can it send, change or cancel a broker order?** | **Yes, one order** |
| **Separate approval** | **Yes: order and power cut** |

One cut proves little, because each hits another moment. How many repetitions are enough is the owner's decision; write it down **before** starting. A cut that ends in HALT or a refused start is a pass. A cut after which a new order is possible is a failure, and one failure is enough.

## 7. Evidence templates

**Test record**, one per test:

```
Test:            Date and time (with time zone):
Harness version:      SHA-256 of .ex5:         Terminal build:
Account (letter only):      Symbol:      Chart period:
Approval given (text, date), or "not needed":
Inputs file:
Log line(s) that decide the result (copied exactly):
Order / deal / position numbers:
Hashes before:                 Hashes after:
Expected result met?  yes / no      Deviations:
HALT before / after:
Result:  PASS / FAIL / NOT APPLICABLE / STOPPED
Next step allowed by the owner:
```

**What Tickmill really does.** Every line is unknown today:

| Question | From test | Value seen | Evidence file |
|---|---|---|---|
| Remaining volume of an expired order | T5 | | |
| Remaining volume of a cancelled order | T6 | | |
| Seconds between expiry and the order's end | T5 | | |
| Order number kept at activation | T7, T14 | | |
| Comment and magic kept in order, deal, position | T14 | | |
| Fill price against the protected limit | T7 | | |
| Entry type and amount of commission, swap, fee, rebate | T7, T8, later days | | |
| Reason, magic and comment of a stop-loss exit | T8 | | |
| Reason, magic and comment of a close by hand | T17 | | |
| Position number of a late fill | T18 | | |
| Partial fill at 0.01 lot | T10 | | |
| Slippage of the close at the cap | T16 | | |

**Approval text** (the owner writes it, before the test):

```
I approve test <Tn> on DEMO account <letter>, instance id <id>:
one <Buy/Sell> Stop-Limit order, <symbol>, at most 0.01 lot[, one cancel][, one close by hand and one release].
Valid for this test only. Date:
```

## 8. Several charts and accounts

- One harness runs per account and one start owns the run. So today: **one chart per account**.
- Each chart has its own 20% cap of its own starting equity. The caps **add up**, on one account and over all accounts.
- No program knows about another account. The owner keeps this table and decides how much may be lost in total **before** a second account trades. This project sets no such limit.

| Account | Chart | Starting equity | Cap (20%) | Open now | Lost so far |
|---|---|---|---|---|---|
| | | | | | |
| **Sum** | | | | | |

- The loss can end above 20% (price jump, slippage, closed market, no connection). Do not read the sum as a guarantee.
- Do not let two accounts trade the same idea at the same time during these tests: that doubles the exposure without giving new evidence.

## 9. What a complete pass allows

A pass of T1 to T9, T13, T14 and T17 shows supervised DEMO behaviour for the cases seen. It does not prove rare cases (T10, T18), power loss, a strategy or LIVE trading.
