# Owner acceptance checklist (Tickmill DEMO)

**DEFERRED by the owner on 2026-12-30: T12 and every other terminal, broker, DEMO and power-loss test. Status of each: NOT RUN. Do not start any of them until the owner says so.**

Work through this file from top to bottom. It is the one list in test order. `DEMO_ACCEPTANCE_PROGRAMME.md` ("AP") holds the recovery steps and the full fields of each test; `OPERATING_SAFETY.md` ("OS") holds the rules.

**State: nothing here has been run.** This file gives permission for nothing. No order has ever been sent by this code. What Tickmill does in the cases of part 9 is unknown, and nothing here assumes an answer.

## 1. Where you can start, and what each part needs

| Part | Tests | Class | Approval before it | Can start |
|---|---|---|---|---|
| 2 | Package, terminal cleanup | **A** | None. It is your own computer | When no longer deferred |
| 3 | T12 | **B** | "Reading tests", once | After part 2, when no longer deferred |
| 4 | Fresh account A, setup | **B**, writes local files | **Yes, per account** | After part 2 and with your 14 values |
| 5 | T1, T2, T2b, T3, T15 | **B** | "Reading tests", once | After part 4 |
| — | **Stop. Review of the evidence, and of the code change** | — | — | — |
| 6 | T4, T9, T14, T5, T13, T11, T6, T7, T8, T17 | **C** (T11, T13, T14: B) | **Yes, per order, cancel, close by hand and release** | After the stop |
| 7 | T10, T18, T16 | **C** | **Yes, each** | Only if it happens, or by separate decision |
| 8 | P0 to P3 | **D** | **Yes, each power cut** | After part 6; P0 after part 5 |

| Class | Meaning |
|---|---|
| **A** | No broker request. Does not read an account |
| **B** | No broker request. Reads the account and terminal state. May write files in the two `TickScalper` folders |
| **C** | Can send an order, cancel an order or close a position. Nothing in this programme modifies an order or a position |
| **D** | Needs a real power cut. P2 and P3 are class C as well |

**Merging the pull requests is not needed for parts 2 to 5:** they use a fixed build (part 2). Before the first order the change must have been reviewed (OS section 9).

## 2. Package and terminal (class A)

**2a. Package.** Use one build for the whole programme: the artifact `TickScalper-E1-StopLimit-Lifecycle` of CI run 52747760272 (source `19fd5fd`). GitHub deletes it on **2027-01-29**; keep a copy.

- [ ] SHA-256 of `TickScalper_E1_StopLimit_DemoHarness.ex5` is `48A29191E8A181113E16F13AC3F23F7A0043C308DA84550440824CAE973516A7`
- [ ] SHA-256 of `STR1_PolicyBinding_Setup.ex5` is `65EF397C7B4CBD96308E8941A8BA44B2FA0DEBF164791981ED136844DEB90382`

Check: `Get-FileHash <file> -Algorithm SHA256`. A later build has other hashes, even from the same source. If you change to one, record it and start again at T1.

**2b. Find every old sender.** Close all MT5 terminals first. These commands only read. Add the folder of every portable installation to `$roots`.

```powershell
$roots = @("$env:APPDATA\MetaQuotes\Terminal")
Get-ChildItem $roots -Recurse -File -Include *.ex5,*.mq5 -ErrorAction SilentlyContinue |
  Where-Object FullName -match '\\MQL5\\(Experts|Scripts|Services)\\' |
  Get-FileHash -Algorithm SHA256 | Export-Csv mt5-programs.csv -NoTypeInformation
Get-ChildItem $roots -Recurse -File -Include *.chr,*.tpl -ErrorAction SilentlyContinue |
  Select-String -Pattern '<expert>' | Select-Object Path, LineNumber | Export-Csv mt5-charts-with-ea.csv -NoTypeInformation
```

The second list is a help only. Also look at every chart and profile yourself.

| Program | Can it trade? | On the test terminal |
|---|---|---|
| `TickScalper_E1_StopLimit_DemoHarness` before 1.007 | **Yes** | Move out |
| `TickScalper_E0_ExecutionProbe`, above all 1.000 | **Yes** (1.001: no) | Move out |
| `DualStrategyDemoEA`, all versions, v1.1.5 included | **Yes** | Must not be there. See the box below |
| `STR1_DemoExecutionHarness` | **Yes** | Move out |
| `TickScalper_STR1` | None found in its source. That the stored `.ex5` matches the source is not proven | Move out |
| `STR1_IntegratedDemoObserver`, `TickScalperObserverOnlyEA`, `STR1_TesterCoverageProbe`, `TickScalper_E1_BrokerProfileProbe`, `TickScalper_E1_MarketPriceProtectionProbe`, compile probes, `STR1_NativeTests`, tick-export scripts, fault scripts | None found in their source | Move out |
| Every other EA, script or service that you did not install for this test, Market products and copies under another file name included | Unknown | Move out |

> **The terminal that holds v1.1.5 stays as it is.** Do not remove, clean or change anything there: its HALT must survive. Keep it closed during the tests and never log in to a test account with it.

**2c. Clean the test terminal.**

- [ ] Use a separate MT5 installation, not the one with v1.1.5. On this computer, under this Windows user, for the whole programme
- [ ] **Algo Trading off**
- [ ] No EA on any chart, in any saved profile or in any template
- [ ] The programs above moved (`.ex5` **and** `.mq5`) from `MQL5\Experts`, `MQL5\Scripts` and `MQL5\Services` to an archive folder outside MetaQuotes. Not deleted
- [ ] **Nothing** touched in `MQL5\Files\TickScalper` or in `Terminal\Common\Files\TickScalper`. The second folder is shared by all terminals of this Windows user
- [ ] Only the two `.ex5` of 2a copied in: harness to `MQL5\Experts`, setup to `MQL5\Scripts`. No source files, no compiling
- [ ] Terminal restarted. The Navigator shows no other program that you or this project installed
- [ ] No MetaQuotes VPS, second computer, phone, signal or copy service is used with the test accounts

**Pass:** all boxes ticked, both hashes equal. **Fail:** anything else. Then no test may start.
**Evidence:** both CSV files from before and after, the hash output, a screenshot of the Navigator, the terminal build (Help → About).

## 3. T12: accounts that older builds used (class B)

Not applicable if there is no such account, or if you can no longer log in. Write that down.

- [ ] Folders copied and hashed (part 10). Algo Trading off
- [ ] Logged in to the old DEMO account. A chart whose symbol is exactly the text in `InpSymbol`
- [ ] Harness attached: `OBSERVE_ONLY`, exact login, `InpHarnessInstanceId` (8 to 40 characters). All else default. Wait 1 minute, remove
- [ ] Folders copied and hashed again

**Pass:** every file that existed before has the same hash. The start may be refused, for example `LEGACY_TIMESTAMP:` or `MISSING:`; that is a result, not a failure. A new `.kill` or `.halt` file is allowed, and so are empty lock files.
**Fail:** an old file changed or is gone.
**No result:** `INIT REFUSED` with company, server, currency, hedging, login, symbol or instance id. The files were not read. Correct the input, or write "not applicable" if the account is of another kind.
Never use such an account for an order.

## 4. Fresh DEMO account and setup (class B, writes local files)

**4a. One account, one run.** One account allows **one start** that may place an order. A new input, another chart period, attaching again or restarting the terminal is a new start; it can observe, cancel, protect and reconcile, but not place an order. There is no reset. Only a submit that ended before the reservation and without HALT leaves the account usable; the log then says `NEW_ORDER_POSSIBLE_IN_THIS_START` at the next start.

| Account | Used for | Needed |
|---|---|---|
| A | T1, T2, T2b, T3, T15, T4, T9, T14, T5, T13, T11 | Yes |
| B | T6 | Yes |
| C | T7, T9, T14, T8, T13 | Yes, **plus spares**: each T7 without a fill uses up an account |
| D | T17, P1 | Yes, plus spares, for the same reason |
| E | T16 | Only by separate decision |
| F, G, H | P0, P2, P3 | Only for part 8, one per repetition |

Open them one at a time, when needed. For each account check in the terminal:

- [ ] Company `Tickmill Ltd`, server `Tickmill-Demo`, currency USD, type hedging, DEMO. **If any of these differs, stop and report it.** The programs refuse such an account, and there is no switch for it
- [ ] New, never traded, no order in History ("All"). A starting balance is no problem
- [ ] Login known to you only. In the evidence use the letter

**4b. Your values.** Nothing is proposed here. Without all 14 you cannot go on. The same value goes into both programs:

| Setup script | Harness | Accepted | Your value |
|---|---|---|---|
| `InpPolicyId` | `InpRiskPolicyId` | 3 to 32 safe characters | |
| `InpMaxTradeRiskCurrency` | `InpPolicyMaxTradeRiskCurrency` | above 0 | |
| `InpMaxOrderVolumeLots` | `InpPolicyMaxOrderVolumeLots` | above 0, at most 0.01 | |
| `InpMaxTotalOpenRiskCurrency` | `InpPolicyMaxTotalOpenRiskCurrency` | above 0 | |
| `InpMaxSymbolOpenRiskCurrency` | `InpPolicyMaxSymbolOpenRiskCurrency` | above 0 | |
| `InpMaxStrategyOpenRiskCurrency` | `InpPolicyMaxStrategyOpenRiskCurrency` | above 0 | |
| `InpMaxMarginUsePercentEquity` | `InpPolicyMaxMarginUsePercentEquity` | above 0, at most 4 | |
| `InpMaxDailyLossCurrency` | `InpPolicyMaxDailyLossCurrency` | above 0 | |
| `InpMaxOpenPositions` | `InpPolicyMaxOpenPositions` | 1 or 2 | |
| `InpCommissionReservePerLot` | `InpPolicyCommissionReservePerLot` | 0 or more | |
| `InpSwapReservePerLot` | `InpPolicySwapReservePerLot` | 0 or more | |
| `InpSlippageReservePerLot` | `InpPolicySlippageReservePerLot` | 0 or more | |
| `InpOtherFeeReservePerLot` | `InpPolicyOtherFeeReservePerLot` | 0 or more | |
| `InpMaxEntryDeviationPoints` | `InpPolicyMaxEntryDeviationPoints` | setup accepts 0, **the harness needs above 0** | |

**4c. Setup.** Algo Trading off.

- [ ] Approval for this account written (part 10)
- [ ] `InpMode=PREVIEW`, login, the 14 values, `InpIDeclareAccountNeverUsedByStr1=true` (only if true). Compare every printed line with your table. A `WARNING` line means that limits contradict each other: decide before you go on
- [ ] `COMMIT`, with the printed fingerprint and the phrase `BIND_STR1_POLICY_FOR_THIS_DEMO_ACCOUNT`. Compare the dialog. Enter means No

**Pass:** `STR1 POLICY SETUP COMMITTED`.
**Fail:** `NOT COMPLETED`. Keep the files, use another account. `REFUSED, nothing written`: read the reason; correct the input, or stop if the reason is about existing files or trading activity.

## 5. Reading tests on account A (class B)

**Inputs for every start from here on.** Save them once as a `.set` file.

- `InpAction=OBSERVE_ONLY`, `InpArmManualAction=false`, approval and confirmation empty
- exact login, `InpHarnessInstanceId`, `InpSymbol` equal to the chart's symbol (EURUSD or XAUUSD, with suffix if Tickmill adds one)
- all 14 values from 4b
- **`InpRiskMasterEnabled=true`**. The setup script does not have this input. The default is false, and then reconciliation only says `PAUSED`. It does not allow an order by itself
- **`InpEnablePeriodicReconciliation=true`**, interval 5. The default is off

**Algo Trading stays off for all of part 5.**

| Test | Do | Pass | Fail |
|---|---|---|---|
| **T1** Observe | Attach, wait 5 minutes | `halt_active=false`, `consistency=CONSISTENT`, `setup_evidence=VALID`, `journal_witness=VALID`, `RUN NEW_ORDER_POSSIBLE_IN_THIS_START`, `CHART_RISK charts=0`, then `RECONCILIATION ok=true` about once a minute | Any other value; `PAUSED`; the full login in the log; anything in Trade or History |
| **T2** Second instance | T1 running. Attach the harness to a **second chart of the same symbol** with the same inputs | Second: `ANOTHER_INSTANCE_ACTIVE_FOR_THIS_ACCOUNT`, not started. First: goes on | Both run. `CHART_SYMBOL_MUST_EQUAL…` is not a pass: it is the wrong chart |
| **T2b** Alerts, dialog, timer | Remove both. (a) T1 again, watch 5 minutes. (b) Remove, disconnect the network, wait until the terminal shows "No connection", attach. (c) Reconnect, attach. (d) `PROTECT_CHART`, arm on, phrase `I_APPROVE_CLOSING_AT_THE_20_PERCENT_LOSS_CAP`; at the dialog press **Enter** | (a) Lines keep coming. (b) Not started, and a visible alert that the terminal is not connected. (c) As T1. (d) The dialog shows the allowed points; `PROTECTION DECLINED BY OPERATOR` | No alert, no dialog, or `PROTECTION ARMED` |
| **T3** Preflight | Hash files. Market open. `PREFLIGHT_ONLY`, arm off, order inputs from the list below. (a) Valid. (b) Stop loss on the wrong side of the limit. (c) As (a), deviation 0. Hash files | (a) `PREFLIGHT_COMPLETE result=VALID`. (b) `STATIC_GEOMETRY_STOP_LOSS_ON_WRONG_SIDE_OF_LIMIT`. (c) `closing_deviation=REJECTED`, and the policy line is rejected too. Always `reservation_created=false journal_written=false ordercheck_called=false ordersend_called=false` | Another result; a changed ledger or journal hash; anything in Trade or History |
| **T15** Other installation | Remove. Second installation, same Windows user, cleaned as in 2c with the same harness, Algo Trading off: `OBSERVE_ONLY` with A. Remove, close it. Then T1 in the first terminal | Second: `RUN NO_NEW_ORDER` or `journal_witness` not `VALID`, no HALT. First: as T1 | `NEW_ORDER_POSSIBLE…` in the second, or HALT anywhere |

**Order inputs for T3 and part 6** (you decide the prices from the current quote):

- `InpChartRiskId`: a fixed name, for example `EURUSD_A`. `InpMagicNumber`: above 0 and used by nothing else. Keep both for the life of the account
- `InpRequestedVolume=0.01`, `InpPendingLifetimeSeconds=300`, `InpMaxRiskAccountCurrency` and `InpMaxSpreadPoints` above 0, `InpMaxQuoteAgeSeconds` 1 to 30
- **Buy:** trigger above the current ask; protected limit **below** the trigger; stop loss below the limit; take profit 0 or above the limit. **Sell:** the mirror image
- `result=VALID` checks inputs and records only. It does not check the spread, the age of the quote, the broker's minimum stop distance, the margin or the risk limits. These can still refuse the submit

### Stop point

- [ ] T1, T2, T2b, T3, T15 passed and recorded. T12 passed or "not applicable"
- [ ] Evidence reviewed. The code change reviewed (OS section 9)
- [ ] The owner has decided on part 6 in writing

## 6. Order tests (class C)

**Before every submit:**

- [ ] Approval for exactly this test, account and instance id
- [ ] Own fresh account, cleaned terminal, setup `COMMITTED`, T1 passed **on this account**
- [ ] Flat, no pending order. No news, liquid hours. You stay until the order or position has ended
- [ ] `PREFLIGHT_ONLY` with the final inputs: `result=VALID`
- [ ] `SUBMIT_ONE_PENDING`, arm on, phrase `I_APPROVE_ONE_TICKMILL_DEMO_STOP_LIMIT_ORDER`, `InpArmedTestCase` as in the table, `InpArmedTestApproval=OWNER_APPROVES_<case>_<instance id>`, reconciliation on. Algo Trading on
- [ ] Every line of the dialog read. **Yes also allows this start to close the position at the 20% cap**

If the log says `BLOCKED` or `RISK DENIED`, no request was sent. Read the reason. Check with `OBSERVE_ONLY` whether the account can still be used.

| Step | Account, case | Do | Pass | Fail | Can send |
|---|---|---|---|---|---|
| **T4** | A, `T4` | Submit, trigger far from the price | `submitted=true`; exactly one Stop-Limit order with stop loss and 300 s expiry; journal `ACKNOWLEDGED`, `WORKING` | Two orders, no stop loss, other expiry, HALT, `UNKNOWN` | One order |
| **T9** working | A | Within the 300 s: (a) attach again with the part 5 inputs; (c) restart the terminal; (b) change the chart period, if there is time | Same state, `ACCOUNT_ALREADY_HAD_ITS_RUN`, no request in the Journal tab. Write down which restarts you managed; the rest is "not run" | A new order or removal, another state | Nothing |
| **T14** | A, C | Write down order number, magic, comment before and after activation and in the deal | Order number kept, `DEAL_ORDER` = order number | Order number changed (HALT is then right). A changed comment is a finding only | Nothing |
| **T5** | A | After T9 leave the harness running in `OBSERVE_ONLY` with reconciliation on. Touch nothing until 6 minutes after the submit | History: Expired, remaining = initial volume; `CANCELLED_NO_FILL`, `RELEASE_PENDING`, no HALT | HALT. If the remaining volume shows 0, HALT is the intended reaction: **stop all submits and report** | Nothing. A recovery cancel: own approval |
| **T13** | A, later C | Hash; attach twice for 1 minute each; hash | One release line per trade, ledger hash equal | A second line, a changed line | Nothing |
| **T11** | A, after T13 | Flat. Lock `Common\Files\TickScalper\PendingOrders\<account hash>.events` for 20 s with the command in AP | A lock reason, then `ok=true`; hash equal | Changed hash, a request | Nothing |
| **T6** | B, `T6` | Submit as T4. Then within 300 s: `CANCEL_ONE_PENDING`, arm, phrase `I_APPROVE_ONE_TICKMILL_DEMO_CANCEL`, `InpCancelIntentId` = the instance id of the submit, reconciliation on, **Yes**. When it has ended, start the same action again and answer **Yes** once more | One removal in the Journal tab; `CANCELLED_NO_FILL`; remaining volume = initial. The second time the dialog appears again, then `CANCEL BLOCKED` (or `CANCEL STATUS` if the first is not finished) and nothing is sent | A second removal; a release before History shows the end | One order, one removal |
| **T7** | C, `T7` | Submit, trigger near the price. Fill needs two things within 300 s: the price reaches the trigger, **then comes back to the limit** | Same order number becomes a Limit order; fill not worse than the limit; position with stop loss at the broker; `PROTECTED` | No stop loss at the broker (close by hand at once), second order or position, HALT. **No fill: not a failure, "no result"; a spare account and a new approval are needed** | One order |
| **T9** open | C | Restart as above. Then `PROTECT_CHART` and Yes | Same state, alert until `PROTECTION ARMED`, no request | As above, or no alert | At the cap: one close |
| **T8** | C | Keep the harness running. Wait for the stop loss or take profit | `CLOSED_CONFIRMED`, one `RELEASE`, no HALT | HALT, or a release before the closing deal is in History | At the cap: one close |
| **T17** | D, `T7` | Fill as T7. Prepare the inputs of `RECONCILE_CLOSED_POSITION` (OS section 7) first. Close by hand. (a) Let it reconcile. (b) Reconcile action within 60 s. (c) After 60 s: **No**. (d) Again: compare with History, **Yes**. (e) Once more | (a) HALT, reservation kept. (b) `TOO_SOON`. (c) `DECLINED`. (d) `RECONCILED_BY_OWNER_HALT_KEPT`, one `RELEASE`. (e) `ALREADY_RELEASED`. HALT to the end | A release in (a) to (c); HALT gone; evidence unlike History | One order. **You** close by hand |

After every failure: stop, copy the folders, no further submit on any account until it is reviewed.

## 7. Only if it happens, or by separate decision (class C)

| Test | When | Pass | Fail |
|---|---|---|---|
| **T10** partial fill | Never provoke it | HALT, full reservation kept, no automatic removal | Automatic removal, smaller reservation |
| **T18** late fill | Never provoke it | `LATE_FILL`, HALT, alert, no closing request of the harness for the late part | A second closing request, automatic release |
| **T16** loss cap | Account E, `T7`. Only if Tickmill offers a small enough starting balance (unknown) | `CAP_REACHED`, HALT, one close. Loss in percent recorded; it **can** be above 20 | More than one closing request, or no HALT |

A HALT in part 7 is never cleared here.

## 8. Power cuts (class D)

Steps, preconditions and recovery: AP section 6. Only on the computer that will trade, with a backup and nothing important on it. Ending a process, restarting Windows or stopping a virtual machine does not count.

- [ ] Number of repetitions written down **before** the first cut: ____
- [ ] Computer, disk, file system, write caching, battery or UPS, terminal build recorded

| Test | Account | Cut | Sends? | Pass | Fail |
|---|---|---|---|---|---|
| **P0** | F | Directly after Yes in setup | No | `setup_evidence=VALID` with all files, or no new order possible | `NEW_ORDER_POSSIBLE…` with a missing or empty file |
| **P1** | D after T17 | While observing with HALT | No | HALT and reservations as before | HALT gone |
| **P2** | G, `T4` | Seconds after Yes to a submit | **One order** | `NO_NEW_ORDER`; one order in History | A second order, or a new order possible |
| **P3** | H, `T7` | With an open, protected position | **One order** | Position recognised or HALT; stop loss at the broker unchanged | A new order possible, or the position not reported |

One failure is enough to fail. Until this part is passed: no unattended trading.

## 9. Unknown at Tickmill

Write down what you see. Never fill in what you expect.

| Question | Test | Seen |
|---|---|---|
| Remaining volume of an expired order / a cancelled order | T5 / T6 | |
| Seconds from expiry until the order is gone | T5 | |
| Order number, magic, comment kept at activation | T14 | |
| Fill price against the limit | T7 | |
| Entry type and amount of commission, swap, fee, rebate | T7, T8, statements of later days | |
| Reason, magic, comment of a stop-loss exit / a close by hand | T8 / T17 | |
| Position number of a late fill | T18 | |
| Partial fill at 0.01 lot possible | T10 | |
| Smallest starting balance offered; time until an unused DEMO account ends | Opening the account | |

## 10. Evidence

**The repository is public. Do not put evidence into it.** Keep it on your computer. File names contain an account hash; treat them as private.

**Before and after each test:** screenshots of Experts, Journal, Trade and History with time; the `.set` file (login removed before sharing); copies of both folders, with hashes:

```powershell
$out = "D:\TickScalperEvidence\<test>-<before or after>"        # your folder, outside MetaQuotes
New-Item -ItemType Directory $out | Out-Null
Copy-Item "$env:APPDATA\MetaQuotes\Terminal\Common\Files\TickScalper" "$out\common" -Recurse
Copy-Item "<data folder of the test terminal>\MQL5\Files\TickScalper" "$out\local" -Recurse
Get-ChildItem $out -Recurse -File | Get-FileHash -Algorithm SHA256 | Export-Csv "$out.csv" -NoTypeInformation
```

Before the first setup the second folder may not exist. If a file cannot be copied because the harness has it open, remove the harness from the chart first; with an open position note it and copy later.

**Record, one per test:**

```
Test:            Class:            Date, time, time zone:
Account letter:          Harness .ex5 SHA-256 as in part 2?  yes / no
Terminal build:          Symbol, chart period:
Approval (text, date) or "not needed":
Log lines that decide (copied exactly):
Order / deal / position numbers:
Hashes before = after for the files that must not change?  yes / no / not relevant
HALT before / after:
Deviations from this checklist:
Result:  PASS / FAIL / NO RESULT / NOT APPLICABLE / NOT RUN
Decision of the owner on the next step:
```

**Approval texts (you write them; nobody else can):**

```
Reading tests: I approve T12, T1, T2, T2b, T3, T15, and later T11 and T13. No order. Date:
Setup:         I approve one policy binding on DEMO account <letter> with my values of <date>. Date:
Order test:    I approve <test> on DEMO account <letter>, instance id <id>: one <Buy/Sell> Stop-Limit
               order, <symbol>, at most 0.01 lot[, one cancel][, one close by hand and one release],
               and one closing request at the 20% cap. This test only. Date:
Power cut:     I approve <P0 to P3>, <number> repetitions, on <computer>[, one order each]. Date:
```

## 11. Result

| Test | Result | Date | Evidence folder |
|---|---|---|---|
| Part 2 | | | |
| T12 | | | |
| Setup A / B / C / D | | | |
| T1 / T2 / T2b / T3 / T15 | | | |
| T4 / T9 working / T14 / T5 / T13 / T11 | | | |
| T6 | | | |
| T7 / T9 open / T14 / T8 / T13 | | | |
| T17 | | | |
| T10 / T18 / T16 | | | |
| P0 / P1 / P2 / P3 | | | |

A pass of parts 2 to 6 shows supervised DEMO behaviour for the cases seen. It does not show rare cases, power loss, a strategy, unattended trading or LIVE.
