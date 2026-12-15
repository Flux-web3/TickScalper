# TickScalper Independent Chart DEMO EA v1.1.5

Private MT5 owner-test build for a **Tickmill-Demo retail-hedging** account. Every attached chart is an independent instance with its own strategies, starting-equity baseline, daily and lifetime loss tracking, risk policy, magic numbers, reservation ledger and emergency HALT. It is not approved for LIVE use and has no demonstrated profitability.

## Strategies

- **STR1 — tick momentum (impulse continuation).** On each new Bid/Ask quote it measures, over the last 12 quote changes, net displacement (≥ 4 trade ticks), directional persistence (≥ 0.72), velocity (≥ 4 ticks/s), spread, inter-tick gap (≤ 500 ms) and horizon (≤ 3 s). A signal is only acted on if it belongs to the newest quote. Cooldown 750 ms.
- **STR2 — pullback then continuation.** A state machine: an impulse (≥ 6 ticks, persistence ≥ 0.70, ≥ 3 ticks/s) arms a setup; price must pull back 2–8 ticks, then resume 2 ticks in the impulse direction within 3 s. A pullback deeper than 8 ticks or an expired setup resets it. Cooldown 1000 ms.
- **STR-03 quiet-market breakout, STR-04 measured pullback continuation, STR-05 shock fade.** These are research modules in `MQL5/Include/TickScalperModules/`. Their stops and targets come from the research rules, and they match the Python research code exactly (see `research/tests/test_mql5_equivalence.py`). They use the same per-trade risk sizing and governor admission as STR1/STR2.

- **STR-16 band breakout (stop orders).** Places one resting buy-stop/sell-stop with a server SL. The risk governor holds the order's risk reservation while it rests, and the order is trailed toward the market, expired or cancelled. Fills are confirmed through the ordinary post-fill checks; partial or unproven outcomes HALT the chart (D14).

**Every strategy is OFF by default (D13).** None has passed the pre-registered research gates. Each has its own switch. The EA has no session, weekday or scheduled-news entry restrictions.

Ticks are recovered with `CopyTicksRange(COPY_TICKS_ALL)` and a duplicate-safe millisecond cursor, because MT5 can coalesce `OnTick` events. If history, ordering or cursor state is uncertain, new entries fail closed. This is retail MT5 tick scalping, not colocated HFT.

Each strategy can hold at most **one position per chart**, and the chart holds at most two. The lot is **sized down to the risk %** (largest broker step that fits). It is never rounded up; if even the minimum lot does not fit, the entry is skipped. Every entry carries a broker-side stop-loss.
- STR1/STR2 send no take-profit and exit by trailing stop, tick-reversal exit, opposite signal, maximum hold time or the server stop-loss.
- STR-03/04/05 send their research stop and take-profit, plus the maximum hold time.

## Inputs (what the owner sees)

The Inputs page has six groups:
1. Basic operation
2. Account protection
3. Trading limits
4. Strategy selection
5. Strategy-specific settings
6. Chart identity and maintenance

The **owner guide, section 2** gives every input's default, range and meaning.

Key points:
- **Risk per trade** defaults to 2% and is editable in Inputs. It is independent of the daily and lifetime percentages; choose values that match your own risk plan.
- **Overall loss limit** defaults to 20% of starting equity, independently for each chart; this is an editable default, not a maximum.
- **Daily loss limit** defaults to 10%; this is editable, not a maximum.
- **Margin budget** defaults to 30% and is editable independently.
- All four percentage inputs accept any positive finite value. There are no EA-imposed upper percentage ceilings, and per-trade risk is not forced below the daily or lifetime percentage.
- **All strategies are off.**
- **Entry schedule:** no EA-imposed time-of-day, weekday or scheduled-news restriction. Broker market hours, fresh-quote checks, strategy conditions, spread, risk, margin and execution safeguards still apply.

"Ticks" are MT5 trade ticks (`SYMBOL_TRADE_TICK_SIZE`), not pips. Old `.set` preset files from v0.1.x/v1.0.0 **do not apply**: every input was renamed or regrouped.

Everything else (strategy thresholds, timeouts, buffer sizes, reversal sensitivity, trailing step, open-risk ceilings, position cap) is an internal constant in the `INTERNAL` section of the source, with the same values the previous inputs had. See the owner guide for the full list and reasons.

## Per-chart protection

- **Starting equity.** The first chart baseline uses current account equity when its policy is first bound. The saved baseline is reused after restart and changes only with *Reset starting equity*.
- **Daily loss.** Today's realised PnL of this chart's trades (profit + commission + swap + fee) since **broker-server midnight** (`TimeTradeServer`), plus negative floating PnL of this chart's open positions. When it reaches the limit, new entries stop until the next broker-server day. Stops, trailing, reversal exits and time exits keep running. A restart does not reset it: the figure is recomputed from broker deal history.
- **Open-risk ceilings** are derived from the per-trade limit: one trade's risk per strategy, two per chart, max 2 positions.
- **Lifetime loss stop.** The 20% default is per chart, measured from its saved starting equity using that chart's realised PnL (including costs) plus its open-trade PnL. At the limit, the chart latches HALT, blocks entries, cancels its own pending orders and requests closes for its own identified trades. Manual review is required before restart.
- **HALT.** Latched per chart on partial fills, unconfirmed closes, post-fill risk breaches, uncertain outcomes or the lifetime loss stop. It blocks new entries on that chart only.
- **Margin.** Each chart has its own margin budget and independently checks the broker's latest real free margin. There is no cross-chart reservation or risk synchronization.

**There is no combined account-wide loss cap.** Two charts can each reach their own 20% threshold, so combined account losses can exceed 20%. The 20% is a trigger, not a guaranteed maximum: gaps, slippage, rejected closes, connection loss or MT5 being offline can cause a larger loss.

## Measurement and numerical safety

- **Latency log.** One CSV row per entry/exit attempt in `MQL5/Files/TickScalper/Latency/`, with tick→signal, signal→send, OrderSend round-trip and send→position-visible times in µs, retcode, outcome, slippage and spread. `tools/latency_report.py` turns it into p50/p90/p99 and rejection/partial-fill rates. See the owner guide, section 7.
- **Tick conversions are rounded to 1e-6 tick** (`TS_PriceToTicks`). Plain `(price difference)/tick_size` can give 1.9999999999 for an exact 2-tick move, so `>= 2 ticks` gates could silently miss. This affected the STR2 pullback/resume gates, STR1 displacement, spread gates and trailing profit.

## Identity

`AUTO` resolves to `AUTO_<symbol>`. It is stable across EA, chart and terminal restarts, so a reopened chart continues the same daily-loss count and still manages its positions. A second chart on the same symbol must use a unique explicit Chart ID (e.g. `EURUSD_2`); the exclusive lease rejects duplicates.

*Upgrading from v1.0.0 (PR #24 before this change):* v1.0.0 AUTO identities were `CHART_<ChartID>`. To manage positions left open by such an instance, attach the EA with Chart ID set to that exact `CHART_<number>` (shown in the old Experts log line `CHART INSTANCE IDENTITY`), let them close, then switch back to AUTO. The changed defaults also change the policy fingerprint: run *Apply changed protection settings* once on each flat chart.

## Shared, and limits

- Shared account facts: MT5 Algo Trading button, broker trade permission, balance/equity, real free margin.
- **Netting accounts are blocked** at start-up (hedging is required).
- With STR1 and STR2 both on one chart, opposite-direction positions can coexist (hedging).
- `FILE_COMMON` coordinates terminals of one Windows user on **one host only**. Separate VPSs/computers do not share chart leases, ledgers, baselines or HALT. Use globally unique Chart IDs and do not rely on cross-host protection.
- Account-level commission deals without a position ID are not attributed to any chart. Floating loss on a position opened yesterday counts in full today.
- The daily limit stops new entries. The 20% lifetime limit requests a close and HALT, but neither is a guaranteed maximum loss under gaps, slippage or connectivity failures.
- Permissions: the build needs no WebRequest, sockets or shell. The shared execution core includes the offline-licence module, which declares `advapi32.dll` CryptoAPI imports. In this DEMO build the licence bypass removes every call path to them, but MT5 may still list the DLL dependency.

## Legacy (PR #22) state

The build refuses to start while an old account-wide HALT, an active old reservation, or any position/order with old magic `8600101`/`8600201` exists. Never delete the old `FILE_COMMON` files to bypass this. Start with the new **read-only legacy audit** action, then reconcile each old symbol from broker history. Clear the old account-wide stop only after every reservation is released and the whole broker account has no open positions or orders. See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md).

**Release boundary:** private Tickmill-Demo testing only. Native MetaEditor compilation of the exact commit, source-policy tests and observed DEMO execution are all required before owner acceptance.
