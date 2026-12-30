# Strategy integration: boundary, rules and evidence

**Specification only.** No strategy is connected, chosen or claimed to work. Nothing here is implemented unless a line says "exists". No LIVE trading is authorised.

## 1. What is ready and what is missing

| Piece | State |
|---|---|
| Order contract `STR1_TradeIntent` with strategy id, version, prices, stop loss, times | Exists |
| Risk decision, reservation, submission, reconciliation, close at the cap, HALT | Exists, tested offline |
| A program that takes signals and calls these parts (**host**) | **Missing.** The harness is a manual test tool and must not become the host |
| Signal contract, id and the checks 1 to 4 of section 3 (`STR1_StrategySignal.mqh`) | Exists, tested offline, **used by no program** |
| Offline evaluation of Stop-Limit entries (`model/stop_limit_evaluation.py`) | Exists, tested |
| A strategy with proven results | **Missing** |
| Market entry | Blocked at compile time. Only Stop-Limit entries are possible |

**Decisions needed from the owner before a host is written:**

| # | Question | Why it matters |
|---|---|---|
| S1 | Keep one run per account for a strategy? | Several trades one after another are possible within one start. But every restart, input change, chart change, Windows update or crash ends new trading on that account **for good**. That suits supervised tests and does not suit running unattended for weeks. Any other rule reopens D16 (a HALT that could not be stored is forgotten at restart) and needs its own design |
| S2 | Which strategy, and only one at first? | One harness or host per account, one position per symbol, no other pending order at the same time |
| S3 | Can the idea be traded with Stop-Limit entries that live at most 300 s? | If not, market entry needs a separate approval and its own tests. There is no price ceiling from the broker for it. Measured offline: about 43% of neutral orders fill, and the entry alone earns nothing after costs (`stop_limit_entry_study/RESULTS.md`) |
| S4 | Limits for the test period: loss, number of trades, end date | Must be fixed before the first trade |
| S5 | Total exposure over several accounts | Nothing in the code limits it |

## 2. Interface

The strategy is a pure calculation. It gets data and returns a proposal. It never sees an order function, a file of the risk system or the account password.

**Input:** closed bars and ticks of one symbol, each with server time; symbol properties; the strategy's own parameters.

**Output:** `NONE` with a reason, or one proposal:

| Field | Rule |
|---|---|
| `strategy_id`, `strategy_version` | Fixed in the code. The version changes with every change of logic or parameters |
| `signal_id` | Calculated only from strategy id, version, symbol, side and the time of the bar or tick that caused it. The same data gives the same id |
| `signal_time` | Server time of the newest data used |
| `valid_until` | After this the signal is dead. At most 300 s |
| side, trigger, protected limit, stop loss, optional take profit | Buy: stop loss < limit < trigger. Sell: the reverse |
| `reason` | Short text for the log |

The strategy proposes **no** volume and no risk. Both come from the owner's policy and the governor. A field "confidence" must not change the size without a separate decision.

## 3. Checking a signal

The host checks in this order. The first failure ends the signal; it is logged once with its reason and is **never** repeated, repaired or queued.

1. The build, strategy id and version are the ones on the owner's approved list.
2. Every number is valid; the prices are in the right order and on the tick grid.
3. Not stale: `signal_time` is not in the future, `valid_until` is not reached, the quote is fresh.
4. Not seen before (section 6).
5. No HALT, this start owns the run, no order or position of this chart, records consistent.
6. Session and news filters, if the strategy has them.
7. The governor (section 4). Its No is final for this signal.

**Exists (`CSTR1SignalGate`):** checks 1 to 4, the start and gap rules of section 7 and the one-time hand-over to `STR1_TradeIntent`. "Approved" means the one id, version and symbol the host configures; who may change that belongs to the arming decision. Checks 5 to 7 and logging belong to the host. The signal also carries `cause_time`, from which its id is calculated.

Three choices in it are stricter than the text above: a refused signal is used up, so a corrected copy is refused too; a signal older than the last one is refused; a trigger that the price has already reached is refused.

A rejected signal is a normal result, not an error. HALT is raised only by the governor and the adapter.

## 4. Risk governor

The host uses the existing calls in the existing order. It adds no way around them.

`UseChart` → `PersistenceReadyForSubmission` → `EvaluateAndReserve` → `SubmitPendingStopLimitOnce` → `ReconcileAll` on a timer → `CheckChartLossCaps` through chart protection on the same timer.

- The host must hold the same single-instance lock as the harness, so that both can never run on one account.
- 2% per trade (default, editable), 20% cap per chart, the owner's currency limits and 0.01 lot apply unchanged.
- The host may not write a policy, clear HALT, release a reservation or change the ledger.
- The host needs its own source-policy tests: no `OrderSend`, no `CTrade`, no `ClearMasterKillSwitch`, no `RebindAccountRiskPolicy`.
- **Arming.** Today every order needs a phrase and a Yes. A strategy that trades by itself needs another approval: per start, for one strategy version, one account, and at most N orders. That is a new control and needs the owner's decision.

## 5. Who owns an order

| Phase | Owner | The strategy may |
|---|---|---|
| Signal | Strategy | Propose or withdraw it before the reservation |
| Reservation to fill | Adapter, ledger, journal | Nothing |
| Pending order | Broker expiry; operator cancel | Ask for nothing. A cancel by the strategy does not exist |
| Open position | Broker stop loss and take profit; the cap | Nothing. No trailing stop, no early exit, no adding |
| After the close | Reconciliation; the owner after a close by hand | Read the final result |

If a strategy needs an exit by signal or a moving stop loss, that is a new kind of broker request. It needs its own approval, broker gate rule and tests. Do not test such a strategy without that exit: its results would describe a different strategy.

## 6. Duplicate signals

- `intent_id` = `signal_id`. The ledger already refuses an id it has seen (`INTENT_ID_ALREADY_SEEN_NEVER_REUSE`, exists) and keeps its history over restarts.
- The id must fit the ledger: 8 to 40 safe characters. The order comment carries only the first 24, so the part that makes it unique must be within the first 24. `STR1_SignalId` gives 18 characters, so the whole id is in the comment.
- One signal per bar and side at most. Ticks inside the same bar give the same id.
- An unclear answer from the broker uses the signal up. It is never sent again.
- A second active order or position for the same symbol is refused (exists).

## 7. Restart and old signals

- After any start the host is not armed and trades nothing.
- With one run per account, a start after the first order never trades again (exists). The rules below matter for a start that has not used its run, and if S1 is changed.
- Signals from data before the start are not traded. The first signal can come from the first bar that **opens** after the start and after history has loaded.
- After a gap in the data (connection lost, computer asleep), the strategy waits for its full warm-up again.
- A signal is not stored to be sent later. The strategy's inner state is rebuilt from history, not from a file.

## 8. Tests before a host may trade on DEMO

| Level | What must be shown |
|---|---|
| Strategy alone | Same data, same signals. No signal changes when later data is added (no look-ahead). Correct on missing bars, gaps, spread jumps and daylight-saving changes |
| MQL5 against the research version | Same signals on the same data, difference explained signal by signal |
| Host on the simulated broker | Every rejection in section 3; duplicate; stale; restart at each point; HALT between signal and send; refused, partial, unanswered and late orders; cap reached; no path around the governor. Each control removed once must make a test fail |
| Forward run without orders | Signals logged on live quotes for a period fixed in advance; compared with a later calculation on the same data |

## 9. Evidence that it is worth trading

**Before DEMO**, in a protocol written down **before** the tests run:

1. The idea, the rules, the parameters and the number of variants tried. Every variant counts, including the ones thrown away.
2. Data source, gaps, time zone. Real ticks for anything that depends on spread or fills.
3. Costs: spread, commission, swap and slippage from Tickmill's account type, and again with worse values.
4. A last part of the data that nobody looks at until the end. It is used once.
5. Walk-forward results, results by year, by session and by market state, not only the total.
6. Stop-Limit orders that did not fill are counted as such. A backtest that fills every order is not valid. `model/stop_limit_evaluation.py` applies the product's entry rules.
7. Drawdown from many reshuffled trade orders, and the chance of reaching the 20% cap.

**How many trades?** With `r` = average result per trade ÷ its standard deviation, showing that the average is above zero (one-sided 5% error, 80% chance to detect it) needs about `6.18 / r²` independent trades:

| r | Trades needed |
|---|---|
| 0.30 | 69 |
| 0.20 | 155 |
| 0.10 | 618 |
| 0.05 | 2,473 |

This is a lower limit: it assumes independent trades and one tested variant. Trades close together, and several variants, need more.

**On DEMO, measured for every signal:**

| Metric | Compared with |
|---|---|
| Signals, rejected (by reason), sent, filled, expired | The research version on the same data |
| Fill price against trigger and limit, slippage of the stop loss, spread | The cost assumption |
| Time from signal to request, to answer, to fill | The assumption in the backtest |
| Net result per trade in money and in units of the planned risk, after all costs | The range expected from the backtest |
| Largest drawdown, longest losing series, distance to the cap | The reshuffled runs |
| HALTs, close by hand, unclear answers, differences between log and broker | Zero unexplained |

**Minimum before anyone discusses LIVE.** Proposed; the owner fixes the numbers before the first DEMO trade:

1. Supervised acceptance T1 to T9, T13, T14 and T17 passed, power-loss tests passed on the real computer.
2. The number of DEMO trades from the formula above, using `r` from the unseen data, and never fewer than the protocol says.
3. Average result after costs above zero with its confidence interval, and inside the range the backtest predicted.
4. No unexplained order, position, release or HALT. No change of version or parameters during the period; a change starts the count again.
5. Weeks with different market states, not one calm period.
6. An independent recalculation from the raw broker statement.

If these are met, the only result is a discussion. DEMO fills can differ from LIVE fills, so a good DEMO result does not prove LIVE profit. LIVE would need its own risk limits, code review, account checks (the present code refuses LIVE) and approval.
