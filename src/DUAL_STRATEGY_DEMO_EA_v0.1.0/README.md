# TickScalper Independent Chart DEMO EA v1.1.0

Private MT5 owner-test build for a **Tickmill-Demo retail-hedging** account. Every attached chart is an independent instance with its own strategies, risk policy, daily-loss count, magic numbers, reservation ledger and emergency HALT. It is not approved for LIVE use and has no demonstrated profitability.

## Strategies

- **STR1 — tick momentum (impulse continuation).** On each new Bid/Ask quote it measures, over the last 12 quote changes, net displacement (≥ 4 trade ticks), directional persistence (≥ 0.72), velocity (≥ 4 ticks/s), spread, inter-tick gap (≤ 500 ms) and horizon (≤ 3 s). A signal is only acted on if it belongs to the newest quote. Cooldown 750 ms.
- **STR2 — pullback then continuation.** A state machine: an impulse (≥ 6 ticks, persistence ≥ 0.70, ≥ 3 ticks/s) arms a setup; price must pull back 2–8 ticks, then resume 2 ticks in the impulse direction within 3 s. A pullback deeper than 8 ticks or an expired setup resets it. Cooldown 1000 ms.

Ticks are recovered with `CopyTicksRange(COPY_TICKS_ALL)` and a duplicate-safe millisecond cursor, because MT5 can coalesce `OnTick` events. If history, ordering or cursor state is uncertain, new entries fail closed. This is retail MT5 tick scalping, not colocated HFT.

Each strategy can hold at most **one position per chart**. Entries use the fixed lot you set; a lot that breaches broker volume rules or the risk limit is **blocked, never resized**. Every entry carries a broker-side stop-loss and **no take-profit**. Exits: trailing stop, tick-reversal exit, opposite signal, maximum hold time, and the server stop-loss.

## Inputs (what the owner sees)

| # | Shown as | Default | Allowed | Notes |
|---|---|---:|---|---|
| 1 | Allow NEW trades on this chart | false | on/off | Existing trades are always managed |
| 2 | Use strategy STR1 - tick momentum | true | on/off | |
| 3 | Use strategy STR2 - pullback then continuation | true | on/off | |
| 4 | Largest lot per trade | 0 (= broker maximum) | ≥ 0 | Upper cap; the lot is sized to the risk % |
| 5 | Daily loss limit, % of this chart's starting equity | **5.0** | >0 to 100 | Blocks new entries only |
| 6 | Risk per trade, % of starting equity | **2.0** (editable) | >0 to 2 (hard cap), ≤ daily limit | Lot = largest broker step with stop loss + costs ≤ this %; also limited by margin; skipped if even the minimum lot is too risky |
| 7 | Maximum margin this chart may use, % of starting equity | 30 | >0 to 100 | Also capped by real account free margin |
| 8 | I have checked this symbol's commission and fees | false | on/off | Entries blocked until ON |
| 9 | Commission + fees per 1.00 lot, round turn | 6.0 (Tickmill Raw) | ≥ 0 | Added to per-trade risk and lot sizing |
| 10 | Skip new trades when spread is wider than (ticks) | 12 | >0 to 1000 | Single spread control for both strategies |
| 11 | Close any trade after this many seconds | 60 | 1 to 86400 | Failsafe time exit |
| 12 | Stop-loss distance in price ticks | 0 (auto) | ≥ 0 | 0 = EURUSD 10 / XAUUSD 100 trade ticks |
| 13 | Start trailing after this profit (ticks) | 12 | > 0 | |
| 14 | Trailing distance (ticks) | 8 | > 0 | Stop only ever tightens |
| 15 | Exit early when price reverses sharply | true | on/off | |
| 16 | Chart ID | AUTO | AUTO or 3–48 of `A-Z a-z 0-9 _ - .` | AUTO = one instance per symbol |
| 17 | One-time maintenance action | None | list | Set back to None afterwards |

"Ticks" are MT5 trade ticks (`SYMBOL_TRADE_TICK_SIZE`), not pips. Old `.set` preset files from v0.1.x/v1.0.0 **do not apply**: every input was renamed or regrouped.

Everything else (strategy thresholds, timeouts, buffer sizes, reversal sensitivity, trailing step, open-risk ceilings, position cap) is an internal constant in the `INTERNAL` section of the source, with the same values the previous inputs had. See the owner guide for the full list and reasons.

## Per-chart protection

- **Starting equity.** Saved when the chart's policy is first bound (account balance at that moment). It changes only with the maintenance action *Reset starting equity*.
- **Daily loss.** Today's realised PnL of this chart's trades (profit + commission + swap + fee) since **broker-server midnight** (`TimeTradeServer`), plus negative floating PnL of this chart's open positions. When it reaches the limit, new entries stop until the next broker-server day. Stops, trailing, reversal exits and time exits keep running. A restart does not reset it: the figure is recomputed from broker deal history.
- **Open-risk ceilings** are derived from the per-trade limit: one trade's risk per strategy, two per chart, max 2 positions.
- **HALT.** Latched per chart on partial fills, unconfirmed closes, post-fill risk breaches or uncertain outcomes. It blocks new entries on that chart only.
- **Margin.** Each chart has its own margin budget, and every reservation must also fit the account's real free margin **minus margin admitted by any chart in the last 15 s** (shared `FILE_COMMON` register). This prevents two charts from passing the free-margin check simultaneously before either fill is visible.

**There is no combined account-wide daily-loss cap.** Two charts at 5% each can lose about 10% of a common equity base before both stop.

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
- `FILE_COMMON` coordinates terminals of one Windows user on **one host only**. Separate VPSs/computers do not share leases, ledgers, HALT or the margin register. Use globally unique Chart IDs and do not rely on cross-host protection.
- Account-level commission deals without a position ID are not attributed to any chart. Floating loss on a position opened yesterday counts in full today.
- The daily limit is a stop on new entries, not a guaranteed maximum loss (gaps, slippage).
- Permissions: the build needs no WebRequest, sockets or shell. The shared execution core includes the offline-licence module, which declares `advapi32.dll` CryptoAPI imports. In this DEMO build the licence bypass removes every call path to them, but MT5 may still list the DLL dependency.

## Legacy (PR #22) state

The build refuses to start while an old account-wide HALT, an active old reservation, or any position/order with old magic `8600101`/`8600201` exists. Never delete the old `FILE_COMMON` files to bypass this. Use the maintenance actions *Old v0.1.x upgrade: reconcile* and *clear old account-wide stop* as described in [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md).

**Release boundary:** private Tickmill-Demo testing only. Native MetaEditor compilation of the exact commit, source-policy tests and observed DEMO execution are all required before owner acceptance.
