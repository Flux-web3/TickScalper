# TickScalper Independent Chart DEMO EA v1.1.0 — Owner Guide

## 0. Safety boundary

- **Tickmill-Demo, retail hedging, only.** The EA refuses LIVE, contest, non-Tickmill-Demo servers, netting accounts and the Strategy Tester.
- Strategy thresholds are engineering starting values, not proven profitable settings.
- Install only an EX5 whose `manifest.json` names the exact source commit you are testing. An EX5 built from an older commit is not evidence for the current source.
- The EA sends no take-profit. Every entry has a broker-side stop-loss; trailing only tightens it.

## 1. What each chart owns

Each EA attachment is one independent instance. It has its own:

- New-trade switch, per-strategy switches and session presets, largest lot per trade.
- Starting equity, daily PnL and a separate lifetime loss limit.
- Per-trade risk, margin budget and cost allowance.
- One magic number per strategy (STR1, STR2, STR-03, STR-04, STR-05), all derived from the Chart ID.
- Reservation ledger, emergency HALT and maintenance state, stored under `FILE_COMMON\TickScalper\ChartInstances\<hash>.*`.

A HALT, daily-loss stop or settings change on one chart does not affect another chart.

Shared only as live broker/terminal facts:

- MT5's Algo Trading button and broker trade permission.
- The broker's current balance, equity and free-margin reading. Each chart checks current free margin independently; there is no shared in-flight margin register or chart-to-chart risk synchronisation.

## 2. Inputs page

Every input, its default, the accepted range, and what it does. `ValidInputs` refuses to start the EA when any value is outside its range.

| Group | Shown as | Default | Range | What it does |
|---|---|---:|---|---|
| 1. Basic operation | Allow NEW trades on this chart | false | on/off | Master switch for new entries. Existing trades are always managed. |
| | Largest lot per trade | 0 (= broker maximum) | ≥0 | Upper cap only. The lot is **sized to the risk %** (see below). |
| 2. Account protection | Daily loss limit, % of starting equity | **5.0** | >0–100 | Stops new entries for the rest of the broker day. |
| | Risk per trade, % of starting equity | **2.0** | >0 and ≤ overall-loss % and daily-loss % | Editable. There is no hard-coded 2% ceiling. The lot is the largest broker-step lot whose stop loss plus cost allowance fits this %. It is never rounded up. |
| | Overall loss limit, % of starting equity | **20.0** | >0–100 | Lifetime stop for this chart. At the limit, it halts new entries, cancels its own pending orders and requests closes for its own identified trades. |
| | Maximum margin this chart may use, % | 30 | >0–100 | |
| | I have checked this symbol's commission and fees | false | on/off | Entries are blocked until this is ON. |
| | Commission + fees per 1.00 lot | **6.0** | ≥0 | Account currency, round turn. Tickmill Raw: $3/side = 6 USD (EURUSD and XAUUSD). Use 0 on a Classic account. Added to every trade's risk and lot sizing. |
| 3. Trading limits | Skip new trades when spread is wider than (ticks) | 12 | >0–1000 | Applies to every strategy. The STR-03/04/05 modules also have a fixed research cap of 12 (EURUSD) or 60 (XAUUSD) ticks; the tighter of the two applies. |
| | Close any trade after this many seconds | 60 | 1–86400 | A strategy's own hold limit can be shorter, never longer. |
| 4. Strategy selection | STR-01 tick momentum | **false** | on/off | Each strategy is independent and **off by default**. None has passed research (D13). |
| | STR-02 pullback then continuation | **false** | on/off | |
| | STR-03 quiet-market breakout | **false** | on/off | |
| | STR-04 measured pullback continuation | **false** | on/off | |
| | STR-05 shock fade | **false** | on/off | |
| | STR-16 band breakout with stop orders | **false** | on/off | Places one resting buy-stop/sell-stop with a server SL; see D14 for the full order lifecycle. |
| 5. Strategy-specific settings | STR-01/STR-02 stop-loss (ticks) | 0 | ≥0 | 0 = automatic: EURUSD 10, XAUUSD 100 trade ticks. STR-03/04/05 set their own stops from the research rules. |
| | STR-01/STR-02 start trailing after (ticks) | 12 | ≥0 | |
| | STR-01/STR-02 trailing distance (ticks) | 8 | >0 | |
| | STR-01/STR-02 exit early on sharp reversal | true | on/off | |
| | STR-16 bands | LWMA | LWMA / Envelope | LWMA(3) of bar low/high (owner set file) or Envelope SMA(5) ± 0.02 %. |
| | STR-16 bar timeframe | M1 | M1 / M5 | Bid bars used for the bands. |
| 6. Trading sessions | STR-01 … STR-05, STR-16 may open trades / place orders during | Research windows | preset list | Per-strategy session preset (below). It affects **new entries only**; stops, trailing and closes run at any time. |
| | Open trades on Tuesday–Thursday only | true | on/off | Tue–Thu is the primary research cohort. Mon/Fri were tested for robustness only. |
| | Avoid US news times | true | on/off | No new trades from 10 min before to 10 min after 08:30 and 10:00 New York time on weekdays, or around 14:00 New York on 2026 FOMC days. |
| 7. Identity & maintenance | Chart ID | AUTO | letters, digits, `_-` | See section 3. |
| | One-time maintenance action | None | list | See section 6. Always set it back to None afterwards. |

### Session presets

All times are local exchange time. Daylight-saving time is handled per zone and per date: UK rules for London, US rules for New York, and Tokyo has none. Weekends never trade.

| Preset | Window(s) |
|---|---|
| Research windows (default) | Any of the five windows below |
| Tokyo | 09:00–12:00 Tokyo (00:00–03:00 UTC) |
| London open | 08:00–11:00 London |
| London–New York overlap | max(08:00 London, 08:00 NY) – min(17:00 London, 17:00 NY) |
| New York open | 08:00–11:00 New York |
| New York late morning | 11:00–14:00 New York |
| London and New York | London open + overlap + NY open + NY late |
| Any time | No session filter (weekend, Tue–Thu and news settings still apply) |
| London only (A5) | 08:00 London → overlap start (winter UTC 08–13, summer 07–12) |
| New York only (A5) | Overlap end → 17:00 New York (winter UTC 17–22, summer 16–21) |
| London + overlap + New York (A5) | 08:00 London → 17:00 New York, no gaps |

The A5 presets match the study sessions in `docs/SESSION_VALIDATION_2026-12.md`. For the A5 overlap, use the "London–New York overlap" preset: it is the same window. All presets block **new entries only**. Positions that are already open, stops, trailing stops, resting-order management and reconciliation always keep running.

**Broker clock and fail-safe behaviour.** The EA derives the broker's UTC offset as `TimeTradeServer() − TimeGMT()`, rounded to 30 minutes.
- If the raw offset is more than 120 s from a half-hour step, new entries are blocked.
- After any change in the offset (for example a DST switch), new entries are blocked for 300 s.
- Either way, the status line shows the reason, and protective management carries on.

### Settings hidden from the Inputs page

These are fixed in the source's `INTERNAL` section with the same values the old inputs had. They are hidden because changing them requires engineering review, not owner tuning.

| Setting | Value | Why hidden |
|---|---:|---|
| Max open positions per chart | 2 | Structural: one per strategy. The old value of 8 could never be reached. |
| Total / symbol open risk | 2 × per-trade risk | Derived from the editable per-trade input; separate from the 20% lifetime loss stop. |
| Per-strategy open risk | 1 × per-trade risk | Same reason. |
| Max quote age at entry | 500 ms | Execution-safety parameter. |
| Post-fill slippage tolerance | 5 points | Execution-safety parameter. |
| Order intent lifetime | 2 s | Execution-safety parameter. |
| Position confirmation timeout | 3 s | Execution-safety parameter. |
| Close confirmation timeout | 15 s | Execution-safety parameter. A close not confirmed in time triggers a HALT. |
| Management timer | 100 ms | Engine. |
| Tick buffer | 2048 | Engine. |
| Cursor limit | 10000 | Engine. |
| Max tick copy | 100000 | Engine. |
| Unconfirmed grace | 60 s | Engine. |
| STR1 thresholds | lookback 12, displacement 4, persistence 0.72, velocity 4/s, gap 500 ms, horizon 3000 ms, cooldown 750 ms | Strategy research parameters, not owner settings. |
| STR2 thresholds | lookback 12, impulse 6, persistence 0.70, velocity 3/s, pullback 2–8, resume 2, setup age 3000 ms, cooldown 1000 ms | Strategy research parameters, not owner settings. |
| STR-03 / STR-04 / STR-05 thresholds | `CfgSTR03*`, `CfgSTR04*`, `CfgSTR05*` in source. These are the A4 DEV-selected values once phase 1 has run; until then they are first-grid values. | Strategy research parameters. They match the Python research code exactly (equivalence tests). |
| Module cooldown | 750 ms | Strategy research parameter. |
| STR-16 order parameters | range filter 15, stop 5, order offset 2, trailing 2 ticks; spread gate off; HARD mode: 10 s order expiry, spread-cap cancel, 60 s hold; 120 s server-side expiry backstop | Strategy research parameters (owner set file, grid STR16_MA). |
| Broker-offset settle time | 300 s | Clock fail-safe. |
| Reversal exit thresholds | lookback 6, adverse 4 ticks, persistence 0.65, velocity 2/s, spread 20, gap 500 ms, horizon 2000 ms, retry 250 ms | Strategy research parameters, not owner settings. |
| Trailing step | 2 ticks | Strategy research parameter. |
| Trailing modify interval | 100 ms | Strategy research parameter. |
| Per-strategy spread limits | removed | They duplicated the visible spread setting. |

Old `.set` files do not load correctly into this version because the input names changed. Re-enter values by hand, then save a new `.set` per chart.

### STR-16 resting orders (what you will see)

- At most one resting STR-16 stop order per chart. While it rests, it counts against this chart's risk, margin and 2-position limits exactly like an open trade.
- The EA moves the order (and its stop) toward the market only. It cancels the order on:
  - 10 s expiry;
  - a wide spread;
  - session end;
  - new trades OFF, a HALT or maintenance;
  - a broker-day change;
  - the daily loss limit;
  - an opposing trade on the chart;
  - removal of the EA.
- After removal or a restart, any leftover STR-16 order is cancelled and its reservation is released from broker history.
- A partial fill or an outcome that cannot be proven from broker history HALTs this chart for your review.

## 3. Chart ID

- **AUTO** becomes `AUTO_<symbol>`, for example `AUTO_EURUSD`. It survives EA, chart and terminal restarts, so a reopened chart keeps its daily-loss count and keeps managing its trades.
- Only one AUTO chart per symbol is allowed. For a second chart on the same symbol, enter a unique ID such as `EURUSD_2`.
- An ID may be 3–48 characters, using letters, digits, `_`, `-` and `.`.
- Never give two charts the same ID. The exclusive lease rejects a duplicate on the same host with `CHART_ID_ALREADY_IN_USE_OR_LEASE_UNAVAILABLE`.
- Changing a chart's ID creates a new instance. It does not inherit the old one's trades, ledger or daily-loss count.
- **Chart files are local to one Windows host** (MT5 `FILE_COMMON`). Different chart IDs use separate ledgers, baselines and HALT files; they do not synchronise risk or trade PnL. Separate computers or VPSs do not share those files, so each host operates independently.

**Upgrading from v1.0.0.** v1.0.0 named AUTO instances `CHART_<ChartID>`. To finish managing any position such an instance left open:

1. Find the old ID in the Experts log line `CHART INSTANCE IDENTITY: instance=CHART_...`.
2. Attach v1.1.0 with **Allow NEW trades = false** and Chart ID set to exactly that value.
3. Let the position close.
4. Switch the chart back to AUTO.

## 4. Daily loss and lifetime loss stop

- **Baseline (starting equity):** current account equity when this chart first binds its policy. The saved value is reused after restart and changes only with *Reset starting equity*.
- **Lifetime loss limit:** 20% by default, measured from that saved starting equity. It counts this chart's realised PnL (including profit, commission, swap and fees) plus the floating PnL of its open trades. It does not reset at broker midnight.
- **Daily limit in money:** starting equity × daily %. The chart panel also shows the separate lifetime limit in money: starting equity × overall-loss %.
- **Today's figure:** this chart's realised deals since **broker-server midnight** (MT5 `TimeTradeServer`, the broker's timezone, not your PC's), including profit, commission, swap and fees, plus negative floating PnL of this chart's open positions. Deals are attributed by this chart's magic numbers or by positions it owns. Manual closes of this chart's positions are therefore included.
- **Reset:** automatically at broker-server midnight. Restarting the EA or terminal does **not** reset it, because the figure is recalculated from broker history.
- **Daily-limit effect:** new entries stop until the next broker-server day. Stop-loss, trailing, reversal exit and time exit continue.
- **Lifetime-limit effect:** this chart latches a persistent HALT, blocks new entries, cancels its own pending order(s) and requests closes for its own identified open trades. It remains halted until manual review.
- **Close safety:** a position must match this chart's recorded symbol, magic number and position ID before the EA closes it. An unmatched or unverified position is left for manual reconciliation rather than guessed.
- **Limits of the figure:**
  - Account-level charges that carry no position ID are not attributed.
  - A position opened yesterday counts its full floating loss today.
  - Gaps and slippage can exceed the limit.
- **No combined 20% cap:** two charts can each reach their own 20% threshold, so the combined account loss can exceed 20%. This is intentional because chart risk is not synchronised.

## 5. Installing

1. Keep MT5 **Algo Trading OFF**.
2. Confirm the account is Tickmill-Demo and retail hedging.

Start with one chart only so its first DEMO behaviour can be checked before adding another chart.
3. From the CI artifact for the exact commit, use only `DualStrategyEA/DualStrategyDemoEA.ex5`. Keep `manifest.json` and `compile-results.json`.
4. Copy the EX5 to `MQL5/Experts/TickScalper/`, then refresh the Navigator.
5. Attach the EA to the chart with **Allow NEW trades = false**.
6. In EA Properties → Common, enable *Allow Algo Trading*. DLL imports and WebRequest are not needed.
7. Check the Experts tab for:
   - `CHART INSTANCE IDENTITY` with its two magic numbers;
   - `TICKSCALPER INDEPENDENT CHART EA v1.1.0 READY`.
8. If the chart has an old saved policy but no loss-baseline file, it refuses to start rather than silently reset the 20% clock. With this chart flat, use *Reset starting equity* once, then return the maintenance action to None.
9. If you see *settings differ from its saved policy binding*, apply the changed settings while this chart is flat and MT5 Algo Trading is OFF, then return the maintenance action to None.

## 6. One-time maintenance actions

Use only one action per initialisation, then set it back to **None**. Actions affect only this chart unless they are marked *Old v0.1.x*.

| Action | When | Requirements |
|---|---|---|
| Apply changed protection settings | After changing any protection or limit input | This chart flat; Algo Trading OFF |
| Reset starting equity | To re-base the daily and lifetime loss limits after review | This chart flat; Algo Trading OFF |
| Clear this chart's emergency stop | After reviewing why the HALT happened | This chart's positions, orders and reservations reconciled; MT5 Algo Trading OFF |
| Reconcile an unconfirmed order | After checking broker history for an UNKNOWN submission | — |
| Old v0.1.x upgrade: reconcile | Migration from the PR #22 fixed-magic build | One symbol at a time |
| Old v0.1.x upgrade: clear old account-wide stop | Last step of the PR #22 migration | Whole account flat; every old reservation released |

### Review after the 20% lifetime stop

1. Keep this chart's new-trade switch and MT5 Algo Trading OFF.
2. Confirm its pending orders and positions are flat. Reconcile any UNKNOWN or unmatched trade from broker history.
3. After reviewing the cause, use *Reset starting equity* while the chart is flat.
4. Then use *Clear this chart's emergency stop*. Set the one-time action back to None before considering new entries.

The 20% figure is a trigger, not a guaranteed maximum loss. Gaps, slippage, broker rejection, a lost connection or MT5 being offline can make the final loss larger. Two charts are not coordinated and can exceed 20% combined.

### PR #22 migration

The new EA will not start while it finds an old HALT, an unreleased old reservation, or an old position/order (magic `8600101` or `8600201`). Do not delete the old shared files.

1. Turn off new entries on every old chart. Keep MT5 Algo Trading OFF and remove the old EA after its positions are safely closed.
2. Attach the new EA with *Allow NEW trades* OFF. Set maintenance to **Old v0.1.x upgrade: audit old state (read-only)**. It reports old HALT files, reservation states, and broker positions/orders. It does not clear or release anything.
3. Read the Experts log line starting `LEGACY MIGRATION AUDIT (READ ONLY)`. If the audit cannot read the old ledger, stop and keep the HALT in place.
4. On each symbol with an old unresolved reservation, run **Old v0.1.x upgrade: reconcile old orders for this symbol** only after checking that symbol's broker positions, pending orders and deal history. Repeat for every old symbol. An open position or uncertain fill must stay unresolved until it is genuinely reconciled.
5. Only when every old reservation is `RELEASED` and the **whole account has no open positions or pending orders**, run **Old v0.1.x upgrade: clear old account-wide stop** once. This old account-wide action is deliberately stricter than the new per-chart risk system.
6. Set maintenance back to **None**, reinitialise the new EA, and confirm the log says `TICKSCALPER INDEPENDENT CHART EA v1.1.0 READY`.

The audit is read-only. The clear action still checks the old ledger and the whole broker account; it does not guess whether a position is safe. Never force-clear HALT, delete the old ledger, or run the old and new EA together.

## 7. Execution behaviour you should expect

- The entry is sent with its stop-loss and TP = 0. If the resulting position has the wrong volume or no server stop, the chart is escalated to HALT for reconciliation.
- **Partial fills:** an IOC fill smaller than requested is treated as partial, both for entries and for closes. This includes fills the broker reports as "done" with a smaller volume. The reservation becomes UNKNOWN, the chart HALTs, and nothing is retried or resized.
- **Close not confirmed:** if a close was accepted but the position is still open after 15 s, the chart HALTs and the panel says so. The position keeps its server stop-loss. Close it manually if appropriate, then reconcile and clear the HALT.
- Trailing, reversal and time exits continue while new entries are off or the daily limit is reached. At the overall loss stop, the EA requests closes for this chart's identified trades and cancels its own pending order. An uncertain or unmatched close remains HALTed for manual reconciliation.
- STR1 and STR2 on the same chart can hold opposite positions at the same time. That is possible only on hedging accounts and is expected.

### Execution latency log (DEMO measurement)

Each entry and exit attempt appends one row to
`<MT5 data folder>/MQL5/Files/TickScalper/Latency/<ChartID>_<symbol>.csv`. This is the terminal's own
sandbox, not `FILE_COMMON`. Logging never blocks or alters trading. If the file cannot be opened, the
Experts tab prints `LATENCY LOG UNAVAILABLE` once.

| Column | Meaning |
|---|---|
| `tick_to_signal_us` | Tick batch received → strategy signal raised |
| `signal_to_send_us` | Signal raised → risk checks done and OrderSend starting |
| `order_check_us`, `order_send_us` | `OrderCheck` duration; `OrderSend` round trip (request → trade-server result, i.e. order → acknowledgement) |
| `send_to_visible_us` | OrderSend returned → position visible to the EA (order → fill confirmation) |
| `outcome` | ENTRY: `FILLED`, `NOT_CONFIRMED` (rejected or not sent; `retcode`/`detail` say why) or `UNKNOWN` (halted). EXIT: `ACCEPTED` or `NOT_CONFIRMED` |
| `slippage_ticks` | Fill vs. the quote used for the request; positive = worse for the EA |

Summarise a DEMO session with:

```
python3 tools/latency_report.py <path>/TickScalper/Latency/*.csv
```

It reports p50/p90/p99 per strategy and event, rejection and unknown rates, the partial-fill rate and
slippage. These are measurements of your terminal and VPS on Tickmill DEMO only, not live evidence.
Broker-side stop and trailing exits are not sent by the EA, so they have no row. Read them from the
MT5 deal history.

## 8. DEMO acceptance sequence

1. Keep Algo Trading OFF. Attach EURUSD and XAUUSD charts, both with *Allow NEW trades* false. Confirm different instance IDs and magic numbers.
2. Change the daily % on one chart only, apply it, and confirm the other chart's policy is unchanged.
3. Turn Algo Trading ON. Enable new trades on one chart with STR1 only, then STR2 only, then both.
4. For each fill, check:
   - magic number;
   - lot;
   - server stop-loss;
   - TP = 0;
   - that the trailing stop only tightens;
   - the reversal and time exits.
5. Close the EA's position manually on the trade tab. Confirm today's chart PnL on the panel includes the result within about 5 s.
6. Restart the terminal. Confirm the same `AUTO_<symbol>` instance resumes, today's PnL is unchanged and open positions are still managed.
7. Attach a second EA to the same symbol with AUTO. It must be rejected (`CHART_ID_ALREADY_IN_USE...`).
8. Save the inputs, Experts log, trade history, instance IDs, magic numbers, source commit, MT5 build and EX5 SHA-256 for each chart.

Do not loosen spread or quote gates, widen stops or raise risk just to get more trades.

## 9. Before any LIVE consideration (not approved)

All of the following are required first:

- A native compile of the exact commit.
- A green CI run.
- Weeks of DEMO evidence across sessions and both symbols.
- Measured fill and slippage statistics.
- An out-of-sample and walk-forward strategy evaluation including costs.
- Your explicit written approval.
