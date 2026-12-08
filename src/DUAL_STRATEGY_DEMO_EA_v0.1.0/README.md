# TickScalper Dual Strategy DEMO EA v0.1.1

Private owner-test EA for MT5. It contains two independently switchable strategies:

- **STR-01:** tick momentum.
- **STR-02:** session-conditioned momentum using completed M1 bars.

Each strategy has separate Magic Number ownership and cooldown state. Both share the E1/E2 account-risk governor, durable reservation ledger and order-execution adapter.

## Editable owner settings

The Inputs tab exposes the owner controls and advanced strategy settings in groups:

- Requested entry lot size (default **0.01 lots**; no EA-specific 0.01 maximum).
- Risk per trade (default 0.25%).
- Daily-loss stop (default 10%).
- Maximum margin use (default 4%).
- Maximum account positions plus active EA reservations (default 4); manual and other-EA positions count toward this limit.
- Combined account-wide total and per-symbol risk limits, plus strategy-attributed risk limits.
- Cost reserve, spread, price deviation, quote-age and order-intent-lifetime limits.
- STR-01 and STR-02 lookback, the STR-01 ATR period, signal thresholds, cooldown, stop/target distances and maximum holding time.

The percentages, number of positions, execution thresholds and lot size are editable. The total-position and total/per-symbol risk checks include external/manual account exposure; the per-strategy budget is attributed from the EA reservation ledger. The EA validates positive/finite values and the broker's actual volume minimum, maximum and step. There is no fixed 0.01 lot ceiling in the owner EA or shared governor.

The EA submits the exact lot size selected. It does not silently reduce the request to fit risk. If the selected size does not fit the per-trade, combined-risk or margin limits, it declines the order and reports the reason. The broker's contract rules and available margin remain authoritative.

STR-01 ATR Period is editable (default 14 completed M1 bars). The maximum quote age is applied to both entries and position closes. Order Intent Lifetime is editable. The same validated quote is reused for protective prices and initial cash-risk calculation so those checks cannot read two different quotes. The entry spread ceiling is not applied to exits; a close still requires a fresh quote and FOK.

## Shared risk-policy changes

Shared risk and cost settings are bound to the account. When you change the requested lot, risk percentages, margin limit, position limit or cost reserve:

1. Keep the account flat with no pending orders or active EA reservations.
2. Turn OFF the global Algo Trading switch and the EA master switch on both charts.
3. Set identical shared values on both charts.
4. On one chart only, set **Apply Updated Risk Settings** ON and reinitialise.
5. Confirm **RISK POLICY APPLIED** in Toolbox → Experts.
6. Turn that one-time checkbox OFF, reinitialise, and verify the second chart uses the same policy.

Applying updated settings preserves the saved equity reference. The separate **Reset Risk Reference to Current Equity** checkbox also resets that baseline when deliberately required.

## Diagnostics and execution

- Tickmill-Demo only; LIVE accounts and Strategy Tester are rejected.
- A hedging account is required so both strategy Magic Numbers can own separate positions.
- The on-chart status panel shows trading permissions, requested lots, cash risk limits, risk ceilings, margin ceiling, signals, EA-owned positions and the current entry-block reason. The Experts log reports the symbol execution/filling mode at attach.
- Entries require price-bounded Request/Instant execution with FOK. Market/Exchange entry execution remains deliberately unsupported because the configured entry-deviation limit cannot be guaranteed before fill.
- Exact requested-lot risk and protective prices are calculated from the same validated quote before admission; the execution adapter rechecks quote freshness and price movement before sending.
- Position closing uses the same editable maximum quote-age setting as the entry path, but is not blocked by the entry spread ceiling. The configured deviation applies to close requests as well as entries.
- Flat-history reconciliation accepts fully matched SL, TP, stop-out, EA and manual terminal/mobile/web exits; position ID, direction and complete entry/exit volume must still match.
- The daily-loss stop is checked at admission and again immediately before OrderSend. It blocks new entries for the rest of the broker-server day and is recalculated after rollover. If the threshold is crossed only after an accepted order, that protected position is reconciled/managed normally; the next entry is blocked. It does not create a permanent emergency HALT.
- A pre-send validation failure releases its unused reservation only after the governor verifies no matching position/order exists. A one-time **Clear Persistent Emergency Halt** input supports recovery from genuine execution-integrity halts after the cause is resolved, with master trading OFF, no open positions/orders and no active reservations.
- Empty-position reservation reconciliation is rate-limited; live-position safety checks remain active.
- The shared reservation ledger remains exclusive and fail-closed. Any account pending order, or existing position with missing/unmeasurable stop risk, blocks new entries until the exposure is reconciled.
- Broker-side SL/TP remains mandatory and is not removed by the EA.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) for setup and input explanations. Use the [testing protocol](../../../docs/TESTING_PROTOCOL.md) for the owner DEMO sequence.

**Private DEMO testing only. LIVE use, community distribution and profitability claims are not approved.**
