# Operating safety: who can send orders, what is enforced, what is missing

State of harness 1.007. Nothing here has been tested on a broker. Tests named L17–L30 and H01–H12 use a **simulated** broker. What is done and open: `REQUIREMENTS_MATRIX.md`.

## 1. Programs that can send an order

| Program | Sends | Can it send as delivered? | Uses ledger, journal and HALT? |
|---|---|---|---|
| `TickScalper_E1_StopLimit_DemoHarness.mq5` 1.007 | One Stop-Limit order; one cancel; full closes of its own positions at the loss cap | No. Default `OBSERVE_ONLY`; each of the three needs its own arm, phrase and a Yes in the dialog, in every start | Yes |
| `TickScalper_E0_ExecutionProbe.mq5` 1.001 | Nothing. **Retired**: the order call is compiled out | No | No |
| `STR1_ExecutionAdapter.mqh` (market entry and close) | Nothing in a normal build: entry and close are both refused | No program calls it | Yes |
| Compile probes, setup script, fault scripts | Nothing | — | — |

In the harness, `OBSERVE_ONLY`, preflight, reconciliation and `RECONCILE_CLOSED_POSITION` send nothing.

**One way out.** `STR1_BrokerGate.mqh` contains the only `OrderSend` of the E1/E2 code. On a DEMO account it lets three kinds of request through: a Stop-Limit order with stop loss and expiry, the removal of an order, and the full close of one named position on a hedging account. Everything else is refused there, whatever the caller wants. A harness built with a test switch does not compile (checked). Test L28.

**Not covered by any of this:**

- Older harness builds, and compiled E0 1.000 files, can still trade on a terminal that has them. Those before 1.005 ignore the run register and the loss cap; 1.005 and 1.006 do not say when the cap is not watched.
- Older lines outside this sequence contain their own senders: `DualStrategyDemoEA.mq5` (PR #22 to #24), `STR1_DemoExecutionHarness.mq5` and an older `STR1_ExecutionAdapter.mqh` (PR #15, #17 to #24). PR #28 and #29 carry copies of E0 and the market adapter.
- Compiled files in the repository (`evidence/…/TickScalper_STR1.ex5` and two scripts) cannot be read back to source. The source stored beside them has no `OrderSend`; that the binaries match it is not proven.
- Files on the owner's computer were not inspected.
- Manual trading in the terminal is never blocked.

**Detected afterwards:** once a chart is registered, any trade that belongs to no registered chart raises HALT (`FOREIGN_TRADING_ACTIVITY`). This does not undo that trade, and it relies on the magic number: another program using the same symbol and magic is not recognised. Test L27.

**Retirement plan (owner action, not done):** on the designated DEMO terminal keep one harness build only. Remove E0, older harness builds and the older EAs from `MQL5\Experts`, compiled `.ex5` files included, and check that no chart or profile still loads them. E0 stays in the repository as history.

## 2. Controls and where they are enforced

| Control | Where | Limit |
|---|---|---|
| DEMO, Tickmill, USD, hedging, exact account | Harness start; governor before every reservation | — |
| Volume at most 0.01, stop loss required | Governor | — |
| Daily loss | Governor, before a reservation and after a fill (section 3) | Sees only what the terminal's history shows |
| No release without proof of no execution | Adapter and governor (section 4) | Trusts what the broker reports |
| Pending order lives at most 300 s | Governor before a reservation; adapter when the request is built (section 5) | The broker ends the order, not this program |
| HALT, checked again just before sending | Governor | A HALT raised after that check does not stop the request |
| No second order after an uncertain result | Ledger and journal | — |
| Position closed by hand or filled late | Released only by the owner with complete broker evidence (section 7) | Trusts what the broker reports |
| One account, one run | Run register, checked before a reservation and just before sending (section 6) | Per account, not per person: nothing stops the owner from setting up another account |
| Records emptied, replaced or put back | Witness files in the terminal's own folder (section 6) | Not seen if both folders are put back together |
| Percentage per trade and 20% cap per chart | Governor and `STR1_ChartProtection.mqh` (section 7) | The program must be running, connected and armed |

## 3. Daily loss

Result of the broker-server day = trades + deductions + open profit or loss.

| Entry in the account history | Counts |
|---|---|
| Buy or sell deal: profit, commission, swap, fee | Yes, gains and losses |
| Charge, correction, commission (single, daily, monthly, agent), interest, dividend, tax | Only when negative |
| Balance, credit, bonus | Never |
| Cancelled trade, or a type this build does not know | Nobody can say. Refused, HALT |

Reasons:

- [MetaQuotes lists the types](https://www.mql5.com/en/docs/constants/tradingconstants/dealproperties) but does not say which one a broker uses for a rebate. A rebate is not a deposit, but it is not proof of a better trading result either. So no credit outside a trade raises the allowance. The cost is that a real rebate is ignored.
- When a trade is cancelled, its result is set to zero and taken back by "a separated balance operation", which looks like a withdrawal.

**Before this change** every entry was added up. A deposit of 1,000 after a loss of 40 (limit 33) allowed the next order. A withdrawal of 500 without any loss raised a HALT. Tests L17 and L18.

**Limits:** Tickmill's entry type for rebates and fees is unverified. A fee booked as a balance entry would be missed. A cancelled trade's balance entry on a later day cannot be recognised. A deal the terminal has not received cannot be counted. The day is the broker-server day; [the terminal calculates that time using the computer's clock settings](https://www.mql5.com/en/docs/dateandtime/timetradeserver).

## 4. Ended orders and unexplained volume

A missing deal is not proof that nothing was executed. An order that ended as cancelled, expired or rejected is released only if

`executed volume shown by deals + volume the broker shows as unfilled = approved volume`

Otherwise the reservation stays, the journal says `UNKNOWN_HALTED` and HALT is stored. The ledger checks the same thing again for a no-fill release. If the deal and position appear later, the record moves to `PROTECTED`; HALT stays until the owner clears it. While an order is still active, the same comparison now applies exactly; before, a difference of up to half a volume step passed.

**Before this change** a cancelled order with 0.006 of 0.010 left, and no deal shown, was released without HALT. Test L19.

**Limit:** MetaQuotes documents `ORDER_VOLUME_CURRENT` only as "Order current volume". Whether Tickmill keeps the unfilled amount there after a cancel or expiry is unverified. If it shows zero, **every** cancel or expiry will HALT. That is the safe direction, and OWNER-T5 and T6 will show it.

## 5. Lifetime of a pending order

- Limit: **300 seconds** (`STR1_MAX_PENDING_LIFETIME_SECONDS`), a constant, not an input. It is our own policy: the only lifetime a Tickmill `OrderCheck` has been seen to accept. **No Tickmill maximum was found, and no source guarantees when an expired order disappears.**
- A longer, missing or past expiry is refused before a reservation. The expiry is part of the approval, so a restart or changed input cannot extend it.
- An order still active 60 seconds after its expiry raises HALT and is reported for an operator cancel. Nothing is cancelled automatically. `CANCEL_ONE_PENDING` can then send one confirmed cancel (before 1.007 it refused this very case). Test H08.
- If the program or terminal is not running, nobody watches this. The order then depends on the broker alone. Test L20.

## 6. Lost records, lost HALT, restarts

**Run register** (`Common\Files\TickScalper\Runs`). `OPEN` is written before anything that can lead to an order. From then on only that one program start may add exposure. Every later start can look, reconcile, cancel and close, but never open. Changing the chart period or an input counts as a new start.

- **D16 is closed for new orders:** a HALT that could not be stored is forgotten by the next start, but that start is not allowed to trade anyway. If the register can still be written, the account is also marked `RETIRED`.
- If the attempt is refused before a reservation and without HALT, the run is marked `UNUSED` and a later start may try again.
- There is no tool to reopen a run. **Every further run needs a fresh DEMO account.**

**Witness files** (`MQL5\Files\TickScalper\Witness`, in the terminal's own folder). They note the length and content hash of the ledger, journal, run register and chart register after every change. Setup creates them.

| Situation at start or later | Result | Test |
|---|---|---|
| Ledger or journal emptied, replaced or put back to an older copy, alone or together | HALT, no new order | L21 |
| Run or chart register deleted, emptied, changed or put back | No new order; for the chart register also HALT | L23, L27 |
| Witness missing or damaged, or another terminal is used | No new order, no HALT. Reading, reconciling and cancelling still work | L21 |
| Files and registers cannot be written at all | No new order in any later start | L22 |
| Reservation without any record of an order | Kept for ever, account blocked. There is no release tool; the reconciliation of section 7 does not apply | L10, D18 |

**What still cannot be seen:**

| Gap | What happens |
|---|---|
| Both folders put back together (disk image, whole-computer restore) and the broker history is empty or not loaded | Looks like a new account. L21 shows it on purpose |
| HALT raised in a start that never opened a run, when nothing at all can be written | Forgotten by the next start |
| History incomplete | [`HistorySelect`](https://www.mql5.com/en/docs/trading/historyselect) does not say whether everything was received. Loss and volume checks use what is shown |
| Records added by someone with correct checksums | Accepted. The checksums find damage, not forgery |

**Process stop, terminal crash and power loss are different.** Stops of the process were tested with simulated faults and, for earlier stages, with killed terminals. Power loss was never tested, and [`FileFlush`](https://www.mql5.com/en/docs/files/fileflush) reports no result. After a power loss a witness can be newer than its file; that is treated as a rollback: HALT.

## 7. Risk policy

| Rule | How it works |
|---|---|
| **Per trade** | `InpRiskPerTradePercent`, default 2 (the policy). Percentage of the chart's starting equity. Any value above 0 is accepted; the dialog marks a value other than 2 as edited, and the value used is recorded |
| **Overall, per chart** | Fixed 20% of the starting equity. Not an input |
| **Starting equity** | Written once, with the chart's first evaluation on a flat account. Restarts, other inputs, another chart name or another magic number do not reset it; they are refused |
| **What counts** | The chart's closed trades with profit, commission, swap and fees; its open loss with swap; charges outside trades. An open profit, deposits and withdrawals do not count |
| **Near the cap** | A new trade may not plan to lose more than what is left before the cap, whatever percentage is entered |
| **At the cap** | Recorded, persistent HALT, then every position of that chart is closed. After the owner clears HALT the chart stays capped |

The owner's currency limits, the daily limit and 0.01 lot still apply. The strictest limit wins, so with 0.01 lot the 2% is a ceiling and rarely the actual size.

**Closing at the cap**

- Only in a start where the operator confirmed it: the submit dialog includes it. After any restart use `PROTECT_CHART`. A start without it raises HALT and an alert, and closes nothing.
- Checked every 2 to 5 seconds, only while the terminal is connected to this account. If that stops, there is one alert and `PROTECTION INTERRUPTED` in the log, later `PROTECTION RESUMED`. Until then only the stop loss at the broker works. Test H06.
- **After a terminal restart without connection the harness does not start.** It shows an alert; attach it again when connected. MetaQuotes documents that [a failed start unloads the program](https://www.mql5.com/en/docs/event_handlers/oninit).
- The closing request uses the policy's maximum deviation in points. With 0, any price change could refuse it, so a submit with 0 is refused.
- Enter means **No** in every dialog.
- **The loss can end above 20%** through a price jump, slippage or a closed market.
- **One closing request per position, never repeated**: not after a refusal, a partial close or a missing answer, and not after a restart. What stays open is shown in the log and as an alert every minute until it is gone. The server's answer is stored, so a refusal and a missing answer stay apart after a restart. Only a request that never left the program is made again.
- The position's server-side stop loss works in every case.
- Pending orders are not cancelled (operator only, 300 s expiry). If one fills on after its position was closed, the new part is **not** closed: see "Late fills" below.
- If the ledger or journal is damaged when the program starts, it does not start, and nothing closes at the cap. It shows an alert.

**Several charts.** Each chart has its own 20%, so the caps add up: three charts can lose about 60% of the account's starting equity. The log and the dialog show the sum. HALT stops new orders on the whole account; closing concerns only the capped chart. In this build one harness runs per account and one start owns the run, so in practice there is **one chart per account**, and the sum to watch is the one over all accounts. No program adds that up.

Tests L24 to L27.

### After the close: four different things

**1. Automatic recovery.** Runs by itself while the harness reconciles, also after a restart. It releases a reservation only if

- no position and no order of this chart is open;
- all exits are the stop loss, the take profit or the harness's own request;
- volume in equals volume out and equals the fill in the journal; and
- no late fill is on record for the position.

It never clears HALT. It never accepts a close by hand.

**2. Operator reconciliation.** For a position that **you closed by hand**, or that was **filled late**. Action `RECONCILE_CLOSED_POSITION`, one trade at a time:

1. Wait until the position is gone and at least 60 seconds have passed since its last deal.
2. In the **History** tab, check all deals of the position yourself. Save the Experts log, the tabs, and copies of both `TickScalper` folders.
3. Start the harness with the same account, chart and policy inputs, and:
   - `InpAction` = `STR1_DEMO_RECONCILE_CLOSED_POSITION`, `InpArmManualAction` = true;
   - `InpOperatorConfirmation` = `I_CONFIRM_THIS_POSITION_IS_CLOSED_AND_I_CHECKED_ITS_DEALS`;
   - `InpReconcileIntentId` from the log, `InpReconcilePositionId` from the History tab, `InpReconcileReason` in your own words.
4. The harness prints the broker's evidence. If it is complete, a dialog shows it. The preselected answer is **No**.
5. After Yes the evidence is read again. If anything changed, it is refused.
6. The decision is written to the chart register first: intent, position, order, volumes, every deal, a hash of them, your reason, server time. Only then one `RELEASE` line is added to the ledger. No earlier line is changed.

A No and a refusal are recorded too. The action sends nothing to the broker and **does not clear HALT**. The chart stays capped, and the account has had its run. There is no way to skip the evidence, no list and no "release all".

If the program stops in between: decision stored but no release means the reservation is still held, so repeat the action. Release stored but the journal not finished means the next reconciliation finishes it.

**3. Evidence the broker must show** for an operator reconciliation. All of it, otherwise nothing is released:

| Evidence | Why |
|---|---|
| The position number and order number are the ones in ledger and journal | No other trade is meant |
| No open position on this symbol, no order of this chart | A position that is only missing proves nothing |
| The opening order is shown as filled, cancelled or expired | It cannot fill any further |
| Filled volume plus unfilled volume equals the approved volume | No fill is missing |
| Every entry deal belongs to this order; the order opened no other position | |
| Every exit is by hand (desktop, mobile, web), stop loss, take profit or the harness's own request, in the right direction | |
| Volume in equals volume out, and neither is less than what was seen before | History can be incomplete for a while |
| No trade of another program or person on the account | |
| Last deal at least 60 seconds old. This is our own margin, not a Tickmill figure | Late deals |
| HALT stored; ledger, journal and chart register sound, with witness | |

**4. What keeps HALT and the reservation until a review.** The harness has no way to settle these:

- closed by a margin stop-out, by "Close By", or by another program;
- a deal missing, or volumes that do not add up, for good;
- more volume than was ordered;
- a late fill under a new position number;
- a position whose number was never recorded;
- a trade that belongs to no chart;
- a damaged, missing or replaced ledger, journal or chart register, or a missing witness.

Keep the files and ask for a review. Do not edit them. **HALT itself always stays until the owner decides**, even after a clean automatic recovery or reconciliation; no program here clears it.

### What the log says and what to do

| Text in the log | Meaning | Do |
|---|---|---|
| `CLOSE_REFUSED_NOT_REPEATED_CLOSE_BY_HAND … retcode=` | The server said no. The position is open | Close exactly this position in the Trade tab |
| `CLOSE_OUTCOME_UNCERTAIN_NOT_REPEATED_CLOSE_BY_HAND` | Sent, no usable answer. The server may still do it | Look at Trade and History first. Close by hand only what is still open |
| `CLOSE_NOT_COMPLETE_NOT_REPEATED_CLOSE_BY_HAND` | Carried out, but volume is left | Close the rest by hand |
| `LATE_FILL_OPEN_NOT_REPEATED_CLOSE_BY_HAND` | Volume appeared after the close | Cancel what is left of the order, then close by hand |
| `LATE_FILL_RECORDED_OWNER_RECONCILIATION_REQUIRED` | The late volume is closed again | Reconcile |
| `OPENING_DEAL_UNKNOWN_NOT_CLOSED_CLOSE_BY_HAND` | A position whose origin cannot be read yet | If it does not settle, close by hand |

Close with the full remaining volume. Do not open an opposite order and do not use "Close By". A restart shows the same state again, read from the stored records.

### Late fills

When a closing request is made, the volume it is meant to close is recorded. At every check, the deals and the open position are compared with the last record. More volume in, or a position that shows again, is written to the chart register (`LATE_FILL`, `REOPENED`, or `UNEXPLAINED` when the position is there but its deal is not), HALT is stored with the reason `LATE_FILL_AFTER_CAP_CLOSE`, and an alert appears. **Nothing is closed.** This also works when the late part was closed again before anyone looked, and when it carries a new position number, which is recognised by the order in its opening deal. A history that is empty for a while does not count as a change.

A finished trade is watched as well (`LATE_FILL_AFTER_POSITION_CLOSED`), as long as periodic reconciliation is on. If its reservation was already released, the ledger is not changed; reconciliation then only records your decision, and an operator clear of HALT is refused until that is done.

**Limits.** All this sees only what the terminal shows, and only while the harness runs. How Tickmill numbers a late fill is unverified. A snapshot that is wrong for a moment can cause a false `REOPENED` or `UNEXPLAINED`; that costs a reconciliation, nothing else.

In all cases the next test needs a fresh DEMO account. Tests L26, L29 and L30.

## 8. What each step means

| Step | Needs | Does not mean |
|---|---|---|
| **Merge** | Owner approval; PRs in order, with merge commits | Permission to trade |
| **Supervised DEMO test** | Section 9 | Broker behaviour is proven |
| **Unattended trading** | Everything in section 9 passed; a power-loss test on the real hardware; a strategy connected and validated | Permission for LIVE |

## 9. Before the first DEMO order

1. This change reviewed and in the build used.
2. One terminal, one harness, all other senders removed (section 1).
3. A **fresh DEMO account for every submitting start**. After any unclean stop, lost file or unexplained HALT: stop, keep the files, review by hand. Never reset or reuse the account.
4. Owner values for the risk policy, then setup **in the same terminal folder that will trade**, then OWNER-T1, T2, T2b, T3 and T15 (`DEMO_ACCEPTANCE_PROGRAMME.md`).
5. A separate owner approval for each order from T4 on. The owner stays at the terminal until the order has ended.
