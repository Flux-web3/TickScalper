# MT5 Strategy Tester — Long-Horizon Historical Data and Strategy Testing

**Decision:** Use the native MetaTrader 5 Strategy Tester as a primary broker-native historical replay and EA backtesting environment, provided the required date range has sufficient accepted real-tick coverage. Do not treat it as a replacement for the Tickmill LIVE observer, live execution tests or an independently preserved market-data archive.

**Applies to:** STR-01 research, future trade-enabled strategies and Tickmill EURUSD first; expand to other exact broker symbols (including suffixes) only after their history coverage is checked.

## 1. What the Strategy Tester is good for

The Strategy Tester is well suited to:

- Testing an EA over months or years of historical prices without waiting for those dates to occur live.
- Comparing strategy behaviour across different market regimes, volatility conditions and trading sessions.
- Replaying tick-by-tick logic using the broker's historical tick feed when that data is available and accepted by the tester.
- Performing broad, faster screening on M1 OHLC data before conducting slower, high-fidelity tick tests.
- Running repeatable in-sample, out-of-sample and walk-forward test windows.

For STR-01's intended tick-driven scalping work, the final strategy test mode should be **Every tick based on real ticks**. This is the most appropriate built-in model for logic that depends on intraminute quote order, tick frequency, Bid/Ask movement, tick flags, or sub-minute entries and exits.

It is not automatically a complete historical tick archive. The broker/server may not have real ticks for every requested date, and the tester may replace missing or rejected tick minutes with generated ticks from M1 bars.

## 2. Critical distinction: selected mode versus actual data used

Selecting **Every tick based on real ticks** does not prove that every minute in the test used accepted broker ticks.

MT5 checks real ticks against M1 history. If a minute has no tick history, or the tick data fails the tester's consistency checks against the minute bar, the tester can generate ticks for that minute using its Every tick model. A single test can therefore contain a mixture of broker ticks and generated ticks.

A recent MQL5 technical analysis dated 19 October 2026 demonstrated that the report's History Quality figure alone may not equal the percentage of minutes actually processed using accepted real ticks. In its measured examples, the Journal showed that some runs with 100% History Quality still contained large numbers of minutes whose real ticks were discarded and replaced with generated ticks. For each exact run, use the Journal's total and per-day absent/discarded-minute messages to assess the real-tick share. Treat those Journal messages as part of the evidence, not as optional diagnostic text. The Journal's minute counts are a share of minutes, not a share of individual ticks.

**Required project rule for tick-scalping tests:** do not label a multi-year test “real-tick validated” until the exact symbol, server and requested date range have been audited for absent/discarded tick minutes. Prefer ranges with complete accepted real-tick coverage. Where generated minutes exist, identify and separate those ranges; do not silently blend them into a real-tick result.

References:
- [MQL5 Reference — Testing Trading Strategies, including real ticks and spread simulation](https://www.mql5.com/en/docs/runtime/testing)
- [MQL5 Algo Book — Generating ticks in tester](https://www.mql5.com/en/book/automation/tester/tester_ticks)
- [MQL5 Article — Where your backtest stops being real: Measuring the depth of your broker's tick history (19 October 2026)](https://www.mql5.com/en/articles/24562)

## 3. Recommended testing workflow

### Stage A — Establish available history

1. Log in to the intended Tickmill MT5 server and select the exact symbol used for the strategy (for example, EURUSD, including any broker suffix).
2. In Strategy Tester, select a small date range well before the period you expect to use, choose **Every tick based on real ticks**, and run a no-trade history-coverage probe.
3. Inspect the Strategy Tester Journal. Record the earliest date at which real ticks are available, along with any daily or total messages reporting real ticks absent, discarded, or replaced by Every tick generation.
4. Repeat on separate date windows until the tested range and the usable real-tick history boundary are clear. A tick file existing on disk is evidence that a download occurred; it is not proof that the tester accepted all those ticks in the test.
5. Record the broker server, exact symbol, requested start/end dates, terminal build, Journal, report, History Quality and the absent/discarded/generated-minute counts. MT5 treats the selected start date as inclusive and the end date as exclusive; the run ends on the last tick before the end date. Keep this convention consistent when comparing windows.
6. To investigate the earliest available tick-history boundary, run short no-trade probes over date windows earlier than the date currently reported in the Journal. Save the Journal's `ticks data begins from` line. Repeat with earlier-start windows until the reported boundary stops moving across consecutive checks. This is an empirical depth-check procedure described in the 19 October 2026 MQL5 article, not a guarantee that the broker's history will remain unchanged.
7. After estimating the boundary, run a probe over the actual long date range you intend to test. Read both the per-day Journal entries and the final run summary for minutes with real ticks absent or discarded. Preserve the agent log as well as the terminal's Strategy Tester Journal.

### Stage B — Broad historical screening

For strategies whose decisions are based on completed bars rather than intrabar tick sequence, use **1 minute OHLC** or **Open prices only** for an initial broad screen. These modes are faster but are not a valid substitute for real-tick testing of tick-scalping logic.

Use this stage to reject obviously weak strategy ideas and narrow parameter ranges. Do not use results from simplified models as final proof of a tick-based edge.

### Stage C — Tick-sensitive strategy validation

1. Select the intended EA, exact Tickmill symbol and date range.
2. Set Model to **Every tick based on real ticks**.
3. Use the same account deposit currency and relevant contract/account assumptions as the intended live deployment.
4. Verify the Journal for the exact test window and account for any minutes that were absent or discarded and therefore generated.
5. Run each accepted real-tick window separately when history depth differs materially by date. This prevents an older generated-tick period from being blended into a newer real-tick period.
6. Preserve the test settings, report, Journal, EA build/hash, input set and coverage summary for every run.
7. Run a short Visual mode spot-check around selected entries, exits, high-volatility periods and session boundaries. Visual mode is a diagnostic supplement, not a substitute for full-range evidence.

For an eventual tick scalper, use real-tick coverage as a prerequisite for accepted tick-level performance results. If Tickmill does not provide sufficient real-tick depth for the desired period, use the available period as a limited test, obtain a separately sourced dataset with explicit provenance, or change the research scope. Never relabel generated ticks as broker ticks.

### Stage D — Out-of-sample and walk-forward validation

After an initial strategy has been specified:

- Keep chronological in-sample and out-of-sample windows separate.
- Confirm the real/generated tick composition of every window independently.
- Do not compare an in-sample period with near-100% accepted real ticks against an out-of-sample period dominated by generated ticks as though only market conditions changed.
- Use walk-forward windows that maintain comparable data quality and market-cost assumptions.
- Record parameter changes and avoid repeatedly optimising against the same final holdout period.

## 4. Spread and transaction-cost handling

A zero spread can be a valid observation on a Tickmill Raw account when Bid and Ask coincide. It is not, by itself, a collector defect.

There is, however, an important Strategy Tester caveat: MQL5 documents that historical spread is taken from history and that when the historical spread is zero or negative, the tester uses the last known spread at the time of generation. Therefore, do not assume the tester's simulated execution costs preserve every zero-spread observation exactly as captured in a live tick file. This is especially important for a Tickmill Raw account: zero Bid/Ask spread can be valid live data, but the Strategy Tester may substitute its last known spread when the historical spread value is zero or negative.

For every tester build, use a separate no-trade probe to record the Bid, Ask and calculated spread that the EA actually receives in `OnTick()`. Compare those values with the corresponding source tick history and the tester Journal. Also inspect the first ticks after a zero-spread interval and test multiple sessions. This establishes what the tester is actually replaying instead of assuming it preserves every zero-spread observation unchanged.

### Commission and other costs

The MT5 Strategy Tester has Advanced Testing Settings for account conditions, including predefined or custom commission schedules. For a Raw-account strategy test:

- Use the predefined commission settings only after verifying that they match the intended Tickmill Raw account and symbol.
- Otherwise configure the actual commission schedule: per lot or per deal, entry, exit or both sides, and the correct instant/daily/monthly charging method where applicable.
- After the test, inspect deal-level commission and reconcile the total against the assumed schedule and trade volumes. Do not assume a blank or zero commission field is correct without checking the account's fee terms.
- Review swap assumptions for positions held over rollover; do not assume today's swap schedule represents every historical year.
- Run execution-delay sensitivity tests separately. MT5 provides No Delay, Random Delay and Fixed Delay. A fixed custom delay can be set using measured connection latency as a starting point, then stressed above it. Random Delay is a broad stress model (documented as 0–18 seconds), not a precise model of sub-second scalping latency.
- Treat tester delay as a simulated order-request delay only. It does not prove live order routing, liquidity availability, queue priority, broker-side processing or actual slippage.

Zero spread does not mean zero total trading cost. Spread, Raw commission, swaps and execution effects must be evaluated separately.

The current 17 November 2026 STR-01 LIVE capture contains 3,496 zero-spread observations. The owner has confirmed that zero spread is expected on the Raw account during the observed session. Those values are therefore accepted as valid observations. The current run's REVIEW_REQUIRED status is caused by its 69 BID and 1 ASK flag-without-change observations, not by spread.

## 5. Time and session assumptions

MT5 documents that during Strategy Tester runs, TimeLocal(), TimeTradeServer() and TimeGMT() are simulated to the same time. This differs from a live computer, where the local clock, broker server clock and UTC can have different offsets.

Any future strategy that uses London, New York, rollover or other session filters must therefore define and test the time basis explicitly. Do not carry the v0.4.2 live-capture PC timezone metadata assumption directly into tester logic without a tester-specific time mapping.

A one-second OnTimer handler is also called according to simulated test time. A timer-driven EA can therefore incur substantial extra work during a long historical run. Profile the test harness and choose event handling appropriate to historical replay rather than assuming live wall-clock runtime.

## 6. Current STR-01 compatibility boundary

**Do not assume the current STR-01 v0.4.2 observer EA is ready to run inside Strategy Tester.**

The present observer is designed for a connected Tickmill terminal. Its initialisation validates the selected Tickmill company/server/account profile, and its collector uses terminal-connection and symbol-synchronisation readiness gates with timer-driven CopyTicks/CopyTicksRange polling. The project has not yet demonstrated that these live-runtime assumptions behave correctly inside a Strategy Tester agent.

For historical tester work, use a **separate, no-trade historical-data probe / test harness** or a separately designed tester adapter. It should:

- Identify the tester run, exact source EA/build, broker/symbol identity and date window.
- Record the received tick timestamps, Bid, Ask, Last, volume and flags where exposed.
- Record the selected modelling mode and capture Journal evidence about real ticks absent/discarded/generated.
- Produce a machine-readable coverage summary and CSV output with a unique run ID.
- Avoid order placement for pure market-data coverage testing.
- Keep tester outputs separate from live observer captures and from the live CopyTicksRange reconciliation bundle.

Do not weaken the live observer's Tickmill identity, connectivity or synchronisation gates just to make it pass inside Strategy Tester. Treat tester compatibility as a distinct engineering requirement and test it separately.

## 7. Relationship to the live observer and CopyTicksRange workflow

Use each tool for the job it is best suited to:

| Tool | Primary role | What it does not prove |
|---|---|---|
| STR-01 LIVE observer | Collects a contemporaneous Tickmill LIVE quote stream and runtime telemetry | Multi-year historical depth or strategy profitability |
| CopyTicksRange exporter | Retrieves MT5 historical ticks for the selected capture interval so they can be compared with the observer bundle | Historical coverage outside that requested interval or live execution quality |
| MT5 Strategy Tester | Replays historical prices/ticks to test EA logic across long date ranges | Live latency, real order routing, exact live slippage, or complete real-tick coverage unless separately audited |
| Future tester coverage probe | Measures the usable real/generated tick composition and exports test-run diagnostics | Broker execution conditions or future market behaviour |

### Backtesting versus building a durable tick archive

The Strategy Tester is the right tool for replaying historical data through an EA. It should not be treated as the project's only mechanism for building a reusable, multi-year raw-tick archive. A tester run is a simulation with its own accepted/generated tick behaviour and testing-agent storage; its report does not by itself export a complete, provenance-controlled dataset.

If the project needs a durable multi-year CSV archive, build or use a separate read-only historical downloader based on MQL5 `CopyTicksRange()` (or `CopyTicks()` where a start-time-to-present stream is intended). The downloader must select the exact broker server and symbol, request bounded millisecond intervals, handle inclusive range boundaries, preserve tick order and same-millisecond groups, capture API errors and counts, and verify that each requested interval is complete before marking it complete. MQL5 documents distinct `ERR_HISTORY_TIMEOUT`, `ERR_HISTORY_SMALL_BUFFER` and memory errors; an incomplete return must not be treated as a full interval. Choose `COPY_TICKS_INFO` for Bid/Ask quote-change research or `COPY_TICKS_ALL` where every available tick change is required.

**Do not repurpose the current v0.4.2 `STR1_CopyTicksRange_Export` as a general multi-year downloader.** It is deliberately source-run-bound: it expects the matching observer `raw_quotes.csv`, checks its 36-column layout and 11 identity fields, and exports the capture's requested interval for reconciliation. A multi-year archive downloader needs its own inputs, range planner, checkpoint/resume logic, provenance manifest and independent validation.

For overlapping dates, compare tester history with the live observer/export data where possible. Differences should be recorded and explained; they should not be silently reconciled by editing source records.

## 8. Acceptance checklist for a long-term MT5 tester dataset

- [ ] Exact broker server and symbol (including suffix) recorded.
- [ ] Requested start/end dates and Strategy Tester model recorded.
- [ ] **Every tick based on real ticks** selected for tick-sensitive tests.
- [ ] Strategy Tester Journal reviewed for earliest available real ticks and absent/discarded/generated minutes.
- [ ] Actual real-tick coverage assessed per tested window; History Quality alone not treated as sufficient.
- [ ] Any generated-tick windows clearly labelled and excluded from final tick-scalping evidence unless explicitly treated as lower-fidelity sensitivity tests.
- [ ] Bid/Ask/spread behaviour inspected; Raw commission and other costs modelled separately.
- [ ] Tester time/session assumptions reviewed.
- [ ] Report, Journal, test inputs, source revision, EX5 hash and tester-probe CSVs preserved.
- [ ] Out-of-sample/walk-forward windows checked for comparable data quality.
- [ ] Tester results kept separate from live broker execution and latency conclusions.
- [ ] Any multi-year raw-tick archive requirement is handled by a separate CopyTicksRange downloader with bounded requests, completeness/error checks, provenance and independent validation; do not treat a Strategy Tester report as a complete raw-data archive.

## 9. References

- [MQL5 Reference — Testing Trading Strategies](https://www.mql5.com/en/docs/runtime/testing)
- [MQL5 Algo Book — Generating ticks in tester](https://www.mql5.com/en/book/automation/tester/tester_ticks)
- [MetaTrader 5 Help — Strategy Testing, execution delays and advanced commission settings](https://www.metatrader5.com/en/terminal/help/algotrading/testing)
- [MQL5 Reference — CopyTicksRange](https://www.mql5.com/en/docs/series/copyticksrange)
- [MQL5 Reference — CopyTicks](https://www.mql5.com/en/docs/series/copyticks)
- [MQL5 Reference — Symbol Properties](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants)
- [MQL5 Article — Where your backtest stops being real: Measuring the depth of your broker's tick history (19 October 2026)](https://www.mql5.com/en/articles/24562)

**Status:** Documentation recommendation only. No Strategy Tester coverage probe or long-horizon strategy test has yet been executed for this project.
