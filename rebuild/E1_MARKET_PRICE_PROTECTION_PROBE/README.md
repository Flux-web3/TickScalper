# TickScalper E1 — Market/IOC and price-protection feasibility probe

**Purpose:** Determine whether Tickmill's Market/IOC symbols accept hypothetical market-deal and price-bounded Stop-Limit requests at OrderCheck stage.
**Status:** v1.103 read-only diagnostic. No trading or pending-order submission.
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

Defaults: 0.01 lot, 10-point trigger offset, 10-point limit buffer, 500-point stop, 1,000-point target, 15-second quote freshness and 300-second specified expiry (when supported). v1.103 logs `specified_expiry_seconds` at startup so the actual configured input is visible; confirm it is 300 for the default five-minute diagnostic expiry. These are diagnostic geometry only, not approved strategy or risk settings. Do not interpret them as the owner's final entry tolerance or stop distance.

The probe rounds trigger/limit/SL/TP values to the symbol's tick size. BUY Stop-Limit activates above Ask and places its Buy Limit below the stop trigger; this is the maximum acceptable buy price. SELL Stop-Limit activates below Bid and places its Sell Limit above the stop trigger; this is the minimum acceptable sale price. v1.103 additionally rejects invalid trigger/limit/protective-level geometry before calling `OrderCheck`, and prints both `request_price` and `request_stoplimit`. A limit order may remain unfilled if the market gaps beyond its limit.

## Owner procedure

**Use only the separate, clean Tickmill DEMO terminal. Do not run this replacement in the original terminal.** Verify that its account shows Tickmill Ltd / Tickmill-Demo / USD / DEMO / Retail Hedging. Keep the original terminal's Algo Trading OFF and do not modify its EAs, HALT state, ledger, or MQL5 data.

1. In the separate diagnostic terminal, confirm no Expert Advisors are attached to any chart and no other automated trading software is running. Do not copy v1.1.5, STR-01, STR-02, or the E1/E2 persistence probe into this terminal.
2. In that diagnostic terminal only, open **File → Open Data Folder → MQL5 → Scripts**. Replace the old `TickScalper_E1_MarketPriceProtectionProbe.ex5` with this v1.103 build. Do not leave two copies with the same script name in different Scripts subfolders.
3. Return to MT5, open Navigator, right-click Scripts and choose Refresh. Confirm the probe is listed.
4. Initially leave the diagnostic terminal's global Algo Trading switch OFF. Once you have verified the terminal is the new DEMO installation and no EAs are attached, temporarily enable Algo Trading in this isolated terminal only. This is required because your earlier `OrderCheck` attempts returned retcode 10027 when the terminal-wide permission was OFF. The reviewed script calls `OrderCheck` only and contains no order-submission, order-modification, order-cancellation, or position-management calls.
5. Open an EURUSD M1 chart and run the script once from Navigator → Scripts. Confirm `InpSpecifiedExpirySeconds=300` unless a different finite expiry has been explicitly selected. The startup log must show `specified_expiry_seconds=300` for the default five-minute test. Keep other defaults unless Market Watch uses different exact symbol names.
6. As soon as the script finishes, turn the diagnostic terminal's global Algo Trading switch OFF again. Do not click New Order, Buy, Sell, or any order-management controls.
7. In Toolbox → Experts, copy all lines beginning `E1 PRICE PROTECTION` and share them for review.

If `OrderCheck` still reports 10027 or another permission-related retcode, do not change permissions further. We will treat that request as inconclusive and inspect the output. Never enable Algo Trading in the original terminal for this diagnostic.

## Interpretation

- Market IOC OrderCheck pass: broker-side request syntax/parameter compatibility only. It does not solve price-bound execution.
- Stop-Limit OrderCheck pass: broker-side hypothetical pending Stop-Limit request checks passed for that symbol and request geometry. Still not broker placement/fill proof.
- Stop-Limit check failure: preserve the fail-closed Market/IOC block and investigate the exact retcode/comment. In particular, distinguish `10015 INVALID_PRICE` from `10016 INVALID_STOPS`, `10022 INVALID_EXPIRATION` and `10030 INVALID_FILL`.
- The probe does not enable trading or authorize any order.

## Next engineering gate

If Stop-Limit checks pass, build a separately versioned E1 pending-entry adapter with durable pending-order reservations, finite expiry, activation/fill/partial-fill reconciliation, cancellation, restart recovery, and emergency-stop semantics. Do not route STR-01/STR-02 into it until those runtime and recovery tests pass.


## Quote-time precision note

The probe validates freshness using the second-resolution `TimeTradeServer()` value and `MqlTick.time`. The millisecond `MqlTick.time_msc` is retained for diagnostics only; it is not directly compared against a second-resolution clock multiplied by 1,000.
