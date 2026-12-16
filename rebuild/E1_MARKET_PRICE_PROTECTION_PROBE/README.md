# TickScalper E1 — Market/IOC and price-protection feasibility probe

**Purpose:** Determine whether Tickmill's Market/IOC symbols accept hypothetical market-deal and price-bounded Stop-Limit requests at OrderCheck stage.
**Status:** Read-only diagnostic. No trading or pending-order submission.
**Base:** Accepted E0 execution-first branch and E1/E2 current-baseline candidate.

## Why this probe exists

The owner-run profile reports Market execution and IOC-only filling for EURUSD and XAUUSD. MQL5 specifies that the `price` field is ignored for a Market Execution market deal, while IOC controls only how much volume is filled. An IOC market deal therefore has no enforceable maximum entry price in the current E1 design.

The profile also reports the broker allows STOP_LIMIT order types, SL and TP. A Stop-Limit can activate a Limit order at a defined price. That could provide an enforceable entry-price boundary, but its pending-order, fill, expiry, partial-fill and cancellation lifecycle must be validated before it can be added to the execution adapter.

## What the probe checks

For each exact symbol input (default EURUSD and XAUUSD):

- Reads execution/filling/order/expiry flags, fresh quote, spread, tick size and broker volume constraints. Quote freshness compares second-resolution `TimeTradeServer()` with second-resolution `MqlTick.time`; it does not compare a second-resolution clock multiplied by 1,000 against millisecond-resolution `time_msc`. It allows at most one second of apparent negative age from second-boundary quantization and rejects quotes at or beyond the configured age threshold.
- Uses `OrderCheck` on hypothetical Market IOC BUY and SELL requests. The output labels these as compatibility-only, with no price ceiling and not approved for E1 execution.
- Uses `OrderCheck` on hypothetical BUY_STOP_LIMIT and SELL_STOP_LIMIT requests, with conservative trigger/limit geometry, attached SL/TP, and `ORDER_FILLING_RETURN`.
- Requires a finite pending-order expiry mode: SPECIFIED (preferred) or DAY. It does not propose a GTC order for this diagnostic.
- Calculates stop-risk and margin estimates at the protected limit price.

## Safety properties

- Does not call `OrderSend`, `OrderSendAsync`, `CTrade`, order modify/delete, position modify/close APIs.
- Does not create a pending order, position, risk reservation, policy binding, Common Files ledger, file or terminal Global Variable.
- `OrderCheck` validates hypothetical request parameters; an accepted check is **not** proof that a later live request will be accepted or filled.
- A successful Stop-Limit check does not mean E1 pending-order lifecycle is implemented.
- Run this probe only in a clean, isolated demo terminal with no EAs attached. `OrderCheck` returns client-side disabled retcode 10027 when terminal Algo Trading is OFF, so temporarily enable Algo Trading in that isolated terminal only for this diagnostic. The probe itself never submits an order. Turn Algo Trading OFF immediately after the script completes. Never change the existing production/test terminal's Algo Trading setting for this probe.
- Keep v1.1.5 detached/disabled and do not clear its independent XAUUSD HALT.

## Inputs

Defaults: 0.01 lot, 10-point trigger offset, 10-point limit buffer, 500-point stop, 1,000-point target, 15-second quote freshness and 300-second specified expiry (when supported). These are diagnostic geometry only, not approved strategy or risk settings. Do not interpret them as the owner's final entry tolerance or stop distance.

The probe rounds trigger/limit/SL/TP values to the symbol's tick size. BUY Stop-Limit uses a limit cap above the stop trigger; SELL Stop-Limit uses a minimum sale price below the stop trigger. For an activated limit order, the execution price must not be worse than that limit price, but the order may remain unfilled if the market gaps beyond the limit.

## Owner procedure

1. Keep global Algo Trading OFF. Keep all EAs detached/disabled.
2. Extract the ZIP.
3. Copy `TickScalper_E1_MarketPriceProtectionProbe.ex5` to `MQL5/Scripts/TickScalper/`.
4. Refresh Navigator → Scripts and run once on a chart.
5. Keep the two default symbols unless your Market Watch uses suffixes; then enter the exact symbol names.
6. Share all Experts lines beginning `E1 PRICE PROTECTION`.

Do not enable Algo Trading to force an inconclusive OrderCheck result. If OrderCheck reports client-side trading disabled or another permission-related retcode, we will record it as inconclusive rather than relaxing terminal permissions.

## Interpretation

- Market IOC OrderCheck pass: broker-side request syntax/parameter compatibility only. It does not solve price-bound execution.
- Stop-Limit OrderCheck pass: broker-side hypothetical pending Stop-Limit request checks passed for that symbol and request geometry. Still not broker placement/fill proof.
- Stop-Limit check failure: preserve the fail-closed Market/IOC block and investigate the exact retcode/comment.
- The probe does not enable trading or authorize any order.

## Next engineering gate

If Stop-Limit checks pass, build a separately versioned E1 pending-entry adapter with durable pending-order reservations, finite expiry, activation/fill/partial-fill reconciliation, cancellation, restart recovery, and emergency-stop semantics. Do not route STR-01/STR-02 into it until those runtime and recovery tests pass.


## Quote-time precision note

The probe validates freshness using the second-resolution `TimeTradeServer()` value and `MqlTick.time`. The millisecond `MqlTick.time_msc` is retained for diagnostics only; it is not directly compared against a second-resolution clock multiplied by 1,000.
