# TickScalper Independent Chart DEMO EA v1.0.0

Private MT5 owner-test build for a Tickmill-Demo retail-hedging account. This release changes the risk architecture so every attached chart instance has an independent risk policy and state namespace. It is not approved for LIVE use and has no demonstrated profitability.

## Strategy model

- **STR-01 — Tick impulse continuation.** Evaluates recent Bid/Ask updates for directional displacement, persistence, velocity, spread and inter-tick timing.
- **STR-02 — Tick pullback continuation.** Detects a short tick impulse, waits for a bounded pullback, then looks for a continuation move before the setup expires.

Both strategies are evaluated on each newly recovered Bid/Ask tick, in timestamp order. MT5 can coalesce `OnTick` notifications while an EA is busy, so the EA uses `CopyTicksRange(COPY_TICKS_ALL)` and a millisecond/within-millisecond cursor to recover the available terminal tick sequence. If history synchronization, ordering, cursor reconciliation or batch processing is uncertain, new entries fail closed. It does not infer missing ticks.

This is **retail MT5 tick scalping**, not exchange-colocated institutional HFT. Entry latency and fill quality remain broker-, terminal-, VPS- and market-dependent.

## Independent chart-instance architecture

Every EA attachment is a separate instance. By default, `InpChartInstanceId=AUTO` creates an identity from that chart's MT5 ChartID. The identity creates two unique strategy magic numbers (one for STR-01 and one for STR-02) and its own state namespace under MT5 `FILE_COMMON`:

- Risk-policy binding and saved equity reference.
- Daily PnL measurement and daily-loss threshold.
- Per-trade, total-open-risk, per-symbol and per-strategy risk limits.
- Planned margin budget and open-position cap.
- Trading-cost reserve and cost-review state.
- Append-only reservation ledger and transaction lock.
- Persistent emergency HALT / new-entry kill switch.
- Cooldown and pending-fill reconciliation state.

A HALT, daily-loss stop, reservation, or risk-policy change in one chart instance does not block a different chart instance. Positions, pending orders, daily PnL and risk reservations belonging to another chart's magic numbers are excluded from this instance's calculations.

**Use a different explicit `InpChartInstanceId` for every chart when you need a stable operator-assigned identity.** Otherwise keep `AUTO` for charts within one terminal. Never reuse an explicit ID on two charts. An exclusive lease prevents the same instance ID from being attached twice on terminals sharing the same Windows MT5 `FILE_COMMON` host. It is not a distributed lock across separate computers or VPSs. When the same broker account is used on multiple computers/VPSs, assign a globally unique explicit token to each chart; `AUTO` uses ChartID, which is not globally unique across terminals. State files and daily-loss/HALT accounting do not synchronize across hosts.

The actual broker account is still one real account. The terminal-wide Algo Trading switch, broker trade permissions, account balance/equity and actual available/free margin are shared external facts. The EA performs a final check against the broker's actual `ACCOUNT_MARGIN_FREE` before reserving a trade. This does not combine chart risk budgets; it prevents any one chart from requesting more margin than the broker account currently has available.

## Per-chart risk inputs

Each chart owns the following configurable limits:

| Input | Default | Scope |
|---|---:|---|
| `InpInstanceDailyLossLimitPercent` | **5.0%** | Realised daily PnL plus negative floating PnL for this instance only |
| `InpRiskPerTradePercent` | 0.25% | Planned stop risk for one trade from this instance |
| `InpTotalOpenRiskPercent` | 20% | Combined open risk of this instance's STR-01 and STR-02 positions/reservations |
| `InpPerSymbolRiskPercent` | 20% | Symbol exposure ceiling for this instance |
| `InpPerStrategyRiskPercent` | 20% | Separate strategy exposure ceiling for this instance |
| `InpMaxMarginUsePercent` | 30% | This instance's planned margin budget against its own equity reference |
| `InpMaxOpenPositions` | 8 | Maximum positions/reservations owned by this instance |
| `InpTradingCostReservePerLot` | 0.0 | Cost reserve used only by this instance |
| `InpBrokerCostsReviewed` | false | Per-chart acknowledgement after reviewing that symbol's charges |

The daily-loss stop is based on the broker-server calendar day. It includes realised trade PnL and charges from this instance's positions, plus negative floating PnL from its still-open positions. It does not include another chart's trades, manual account cashflows, unrelated positions or another chart's floating gains/losses. A breach prevents additional entries from this instance; existing positions remain subject to their broker-side initial SL, trailing and max-hold management. The threshold is a risk stop, not a guaranteed maximum loss: gaps, slippage and broker execution can exceed the configured amount.

**There is intentionally no combined account-wide daily-loss cap in this independent mode.** If two chart instances each have a 5% limit and both were bound to the same 100-unit equity reference, each has its own 5-unit stop; the combined account could therefore be down about 10 units before both chart stops have independently triggered. With three such charts, it could be about 15 units. The aggregate configured stop is the sum of the currency limits saved by all active instances, not one shared 5% limit. Set each chart's percentage and other risk budgets with that aggregate exposure in mind.

Each instance stores its own equity reference when its policy is first bound. `InpResetRiskReferenceToCurrentEquity` resets only that instance's reference, and must be used as a one-time maintenance action with that instance's trading switch and MT5 global Algo Trading OFF and its own positions/orders/reservations flat. The ordinary `InpApplyUpdatedRiskSettings` action similarly rebinds only that chart's policy.

## Exits: no fixed take-profit

The EA sends **no fixed TP**. Each accepted entry must have a broker-side initial SL. The editable `InpInitialStopTicks` input is chart-local: `0` selects starting defaults (EURUSD: **10 trade ticks**; XAUUSD: **100 trade ticks**), while any positive value overrides that chart's default. These are MT5 trade ticks (`SYMBOL_TRADE_TICK_SIZE`), not pips.

A separate tick-reversal exit evaluates recent quote displacement, adverse velocity, directional persistence, spread and inter-tick quality. When confirmed, the EA latches the exit and attempts a close after validating the matching reservation. New entries pause for that instance until the close is reconciled. Reversal exits can close at a loss or produce false exits.

Trailing updates are monotonic: a BUY stop can only move higher; a SELL stop can only move lower. The EA preserves an existing TP rather than adding one, checks broker stop/freeze distances, verifies modified position values and continues risk-reducing trailing for an identified UNKNOWN fill when trade permissions and a fresh quote are available. Maximum holding time is a failsafe; the broker-side initial SL remains primary protection.

## Execution and safety behaviour

- One EA attachment has one unique instance identity and two distinct strategy magic numbers.
- Requested volume is validated against the live broker minimum, maximum and volume step. It is never silently resized.
- Planned risk to the initial SL is calculated for the exact requested volume before the instance ledger reserves the intent.
- Position, order, risk, daily PnL and reservation checks are filtered to the current instance's magic numbers.
- Market Execution may use broker-supported IOC when FOK is unavailable. Partial or ambiguous execution remains UNKNOWN and latches only this instance's HALT; it is never auto-retried.
- A missing/wrong server SL, volume/identity mismatch, unmeasurable risk or uncertain order history requires manual reconciliation of this instance.
- The global MT5 Algo Trading button and actual broker account free margin remain shared terminal/account controls. Turning the global switch OFF disables all chart instances' trading permissions, but it does not combine their policy files or daily-loss accounting.

## Migration from the previous shared-ledger build

The older PR #22 build used fixed magic numbers `8600101` / `8600201` and a single account-wide ledger/HALT. The independent build deliberately refuses to start if it detects an unresolved legacy account-wide HALT, active reservation, or position/order carrying either old magic number. Do not delete the old `FILE_COMMON` files to bypass this check. **Do not run the old PR #22 EA and the independent EA concurrently on the same broker account.** The new EA performs a one-time startup check; it cannot stop a still-running legacy EA from creating a new old-magic reservation after that check. Disable new entries on every old EA chart, allow or safely reconcile its existing positions to a flat state, then retire/remove every old PR #22 EA before enabling the independent instances.

The owner guide describes the one-time legacy reconciliation inputs. Clearing the old account-wide HALT is permitted only after the old ledger has no active reservations and the broker account has no positions or pending orders. After that migration, each chart's new ledger and HALT are independent.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) for the exact install steps, instance-ID rules, risk settings, migration procedure and DEMO acceptance sequence.

**Release boundary:** private Tickmill-Demo testing only. Native MetaEditor compilation, source-policy tests, broker-side stop verification and observed DEMO execution evidence are required before owner acceptance. No profitability or LIVE-readiness claim is made.
