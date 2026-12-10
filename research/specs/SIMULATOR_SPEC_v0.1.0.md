# TickScalper deterministic replay simulator v0.1.0

**Purpose:** estimate candidate-strategy execution outcomes using historical quote sequences and explicit broker-specific cost evidence.  
**Mode:** offline research only.  
**Trading authority:** none.  
**Execution equivalence:** not asserted.

## 1. Entry and position model

A replay signal must identify an exact source quote using both \`time_msc\` and \`sequence\`. The simulator enters only on the first recorded quote strictly after that signal quote. It never fills on the signal quote and never reads a future quote to set the entry price.

The simulator is single-instrument and single-position. While a position is open, subsequent signals are rejected with \`POSITION_ALREADY_OPEN\`. One signal may be emitted per source quote in one replay. A configurable cooldown begins after a position closes.

- BUY entry: ask + configured adverse slippage.
- SELL entry: bid - configured adverse slippage.
- BUY exit: bid - configured adverse slippage.
- SELL exit: ask + configured adverse slippage.

Spread is present in bid/ask execution prices and is not subtracted a second time. The per-side slippage input is applied at entry and exit. The simulator uses a fixed slippage estimate; it is not a latency, market-impact or slippage-distribution model.

## 2. Protective exits

Each position starts with a price-based initial stop derived from the actual modelled entry fill and configured trade-tick distance. There is no fixed take-profit.

On each subsequent quote the simulator:
1. Marks the position using the executable exit side and updates MAE/MFE.
2. Checks the existing stop first.
3. Checks maximum holding time.
4. Only if still open, evaluates and applies a monotonic trailing-stop improvement for future quotes.

Checking the existing stop before tightening prevents a newly calculated trailing stop from being treated as though it had already been resting at the broker. A stop crossed by a quote is filled at the currently available bid/ask plus adverse modelled slippage—not automatically at the requested stop price. This captures gap-through loss in the sampled quote sequence but does not model broker-side stop activation latency, rejected modifications or terminal disconnection.

Maximum-hold expiry uses the first recorded quote at or after the configured holding limit. It cannot promise a fill at the exact millisecond if no quote exists then.

## 3. Explicit costs and PnL

The cost model must match the replay's exact instrument and broker server. Tick size and tick value are taken from that broker/symbol cost snapshot. Tick value is assumed to be expressed in the account currency and constant over the replay interval; this requires evidence and may not be suitable for instruments where conversion-dependent tick value changes materially.

- \`gross_pnl_currency\` is computed from modelled fill prices. Therefore it already includes bid/ask spread and entry/exit slippage, but it is before explicit commission, other fees and swap.
- Commission and other fees are charged on both entry and exit, using the supplied per-lot-per-side values.
- \`net_pnl_currency = gross_pnl_currency - commission - other fees - signed swap charge\`.
- \`slippage_cost_currency\` is reported separately as the configured per-side slippage estimate for two sides. It is a diagnostic component already reflected in gross PnL and must not be subtracted from net PnL again.
- Swap charges are signed: positive values debit equity; negative values represent a broker-evidenced credit. Non-zero swap rates require a complete list of UTC rollover events for the replay window. Each event includes an explicit multiplier (for example, a broker-evidenced triple rollover). Broker server time and DST must be converted to the corresponding UTC event timestamp from historical broker evidence. Incomplete schedules block the replay rather than assume swap is zero.

The simulator does not infer commissions, tick value, swap schedule, slippage, or broker fees from market prices.

## 4. Output and metric definitions

Closed trades report entry/exit identities, fills, spread, stop levels, exit reason, gross/net PnL, explicit fees, swap, estimated slippage cost, MAE/MFE, holding time and trailing updates.

Signals rejected for an open position, a pending entry, cooldown, missing next quote, excessive next-quote gap or excessive entry spread are retained with reason codes.

A position still open at the dataset boundary is returned as \`open_position\`; it is not force-closed and is excluded from closed-trade metrics. Its estimated net liquidation is indicative and subtracts estimated exit fees, exit slippage and accrued swap.

- Expectancy is average **net** PnL per closed trade.
- Profit factor is total positive **net** trade PnL divided by the absolute value of negative **net** trade PnL. It is zero when there are losses and no wins, and \`null\` when there are no net losses.
- Gross profit/loss aggregates are computed from gross trade PnL (after bid/ask and slippage, before explicit fees and swap).
- Win rate is based on positive net PnL.
- MAE/MFE are measured from entry fill to each subsequent executable exit-side quote; they include entry-side spread and entry slippage, and exclude hypothetical exit slippage until an exit occurs.
- Maximum realized drawdown is calculated from the closed-trade equity sequence starting at the configured starting equity. It is not intratrade mark-to-market portfolio drawdown.

Always report the closed trade count and any open/censored position beside these statistics. A tiny sample, an empty sample or a null profit factor is not positive evidence.

## 5. Limits and next calibration work

This first simulator intentionally does not model:
- broker minimum stop/freeze distances or stop rounding rules;
- broker volume min/max/step, margin, leverage, partial fills, requotes or execution-mode/FOK/IOC outcomes;
- variable spreads between recorded ticks, queue priority, order-book depth, market impact or stochastic latency;
- terminal restart, network failures, rejected close requests or account-wide reservation interactions;
- multiple simultaneous positions, correlated strategies, portfolio arbitration or cross-symbol risk;
- changing tick-value conversion through time unless the supplied snapshot is demonstrably stable;
- execution decisions between recorded quote updates.

Before using performance reports for a promotion decision, add broker-specific quote/data-quality diagnostics and compare model outputs to exact-build Tickmill-Demo fills, slippage, stop placements and close records. Keep the original broker evidence and dataset immutable.

This simulator supports deterministic strategy research and matched comparisons. It does not prove profitability, broker execution parity, or readiness for LIVE deployment.