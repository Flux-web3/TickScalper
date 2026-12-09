# TickScalper Tick-Driven DEMO EA v0.1.6 — Owner Guide

## 0. Important safety boundary

This is a private **Tickmill-Demo retail-hedging** test build. Do not attach it to a LIVE account or use Strategy Tester. It is a rapid tick-scalping EA, not institutional exchange-colocated HFT. Its signal thresholds are engineering starting values, not proven profitable settings.

The EA sends no fixed take-profit. It attaches an initial broker-side SL, can close early on a confirmed adverse tick reversal, and tightens the SL with server-side trailing. The initial SL remains the hard broker-side protection. Neither reversal exits nor trailing guarantee a profitable or particular exit price.

**Do not install this revision until its pull request passes the native MetaEditor build and regression suite and the artifact manifest is verified against the exact source commit.** A changed source commit invalidates the previous EX5 artifact.

The prior 2026-12-09 logs showed an XAUUSD STR-02 position that was later reconciled flat, an older XAUUSD STR-01 reservation that was still blocking entries, and an account emergency HALT. Check current MT5 positions, active orders, account history and the shared reservation ledger before doing anything with the HALT. Do not delete ledger files or force-clear an unresolved reservation.

## 1. What changed

The older STR-02 M1 session-momentum entry strategy has been removed from this active EA. The active strategies now run on incoming Bid/Ask tick updates:

- **STR-01:** tick impulse continuation. It requires directional displacement, persistence, velocity and acceptable spread/inter-tick timing.
- **STR-02:** a short tick impulse, a bounded pullback and a continuation move before its setup expires.

The EA recovers the available terminal tick sequence with `CopyTicksRange(COPY_TICKS_ALL)`, verifies the active millisecond prefix and replays new Bid/Ask updates in order. If the feed cannot be reconciled, it pauses new entries rather than using a potentially incomplete signal.

## 2. Install after CI passes

1. Keep MT5 global **Algo Trading OFF**.
2. Confirm the logged-in account is Tickmill-Demo and the account mode is Retail Hedging.
3. Check every chart and the Trade tab. Reconcile all live positions and active orders from the previous EA versions before removing them.
4. Remove the old EA from the EURUSD and XAUUSD charts. Do not run the previous DualStrategyDemoEA and this revision together.
5. Copy the new EX5 from the CI artifact into `MQL5/Experts/TickScalper/`, replacing the old file. Refresh Navigator.
6. Attach one copy to the exact Tickmill EURUSD symbol and one to the exact Tickmill XAUUSD symbol. Use one chart instance per symbol.

Use only the artifact produced for the exact latest source commit. Verify the artifact manifest's `source_commit`, the native MetaEditor build results and the EX5 SHA-256 before copying it.

## 3. Configure each chart independently

The settings are now per chart. You do **not** need to use the same lot size, per-trade risk, spread, deviation, strategy thresholds, cooldown or trailing-stop settings on EURUSD and XAUUSD.

| Inputs group | Chart-local controls | Meaning |
|---|---|---|
| 01 — Basic Trading | Allow DEMO Trading; STR-01/STR-02 switches; Entry Volume; Risk per Trade | This chart's entry permission, strategies, exact requested lot and cash-risk cap |
| 02 — Broker Costs | Broker Costs Reviewed; Trading Cost Reserve per Lot | Confirm the cost model for this symbol; the reserve value is shared account policy and must match across charts |
| 03 — Tick Feed and Execution | Max Entry Quote Age; Max Entry Deviation; Max Spread; intent lifetime; confirmation timeout; management timer; tick buffer and cursor limits | Per-chart feed/entry quality and processing limits |
| 04 — STR-01 | Lookback; minimum displacement; directional persistence; velocity; spread; inter-tick gap; feature horizon; cooldown | Per-chart tick-impulse behaviour |
| 05 — STR-02 | Lookback; impulse; persistence; velocity; spread; inter-tick gap; feature horizon; pullback minimum/maximum; resume amount; setup age; cooldown | Per-chart pullback-continuation behaviour |
| 06 — Stops and Exits | Initial SL override; reversal exit and thresholds; trailing activation/distance/step; modification interval; maximum hold | Per-chart stop and exit behaviour |
| 07 — Account Maintenance | Apply Updated Risk Settings; Reset Equity Reference; Clear HALT; Reconcile Unconfirmed Submissions | Shared-account maintenance actions; normally OFF |

A sensible starting workflow is to leave the defaults on both charts first, confirm each chart works, then change one chart's settings at a time. Once the safety and execution path is accepted, you can set a different profile for each symbol.

### Default tick strategy and stop parameters

| Setting | Default |
|---|---:|
| STR-01 lookback | 12 quote changes |
| STR-01 displacement / persistence | 4 ticks / 0.72 |
| STR-01 minimum velocity | 4 ticks per second |
| STR-02 impulse / persistence | 6 ticks / 0.70 |
| STR-02 pullback range | 2–8 ticks |
| STR-02 continuation resume | 2 ticks |
| Maximum signal age at submission | 500 ms |
| Initial server SL | EURUSD: 10 trade ticks; XAUUSD: 100 trade ticks (automatic profile) |
| Initial SL override | Enter any positive value in Initial Stop Ticks; 0 keeps the symbol default |
| Tick-reversal exit | ON; 6 quote changes; 4 adverse ticks; persistence 0.65; adverse velocity 2 ticks/sec |
| Trailing activation | 12 trade ticks |
| Trailing distance | 8 trade ticks |
| Trailing improvement step | 2 trade ticks |
| Maximum holding time | 60 seconds |

All stop and reversal thresholds are editable per chart and are unoptimised starting values, not statistically validated settings. `Initial Stop Ticks=0` selects the EURUSD 10 / XAUUSD 100 trade-tick automatic profile; a positive number overrides it on that chart. Trade ticks use `SYMBOL_TRADE_TICK_SIZE`, not a pip conversion. Broker stop/freeze levels may require a wider stop. The EA calculates actual risk to the initial SL for the exact lot and blocks entries that exceed chart or shared account limits. Reversal detection requires adverse displacement, velocity and persistence to agree; it can close a losing position early or produce a false exit, so calibrate it on DEMO.

## 4. What remains shared across charts

The following remain account-wide, intentionally:

- Persistent emergency HALT and new-entry kill switch.
- Saved equity reference and daily-loss threshold (10% default).
- Maximum total, per-symbol and per-strategy open-risk ceilings (20% each).
- Maximum margin use (30%) and account position cap (8).
- The per-lot trading-cost reserve used by the shared risk governor.
- The durable reservation ledger and account-wide exposure checks.

Do not change the internal account-wide safety constants in source just to make a lot pass. Choose a smaller chart lot or risk value instead.

**The only ordinary input value that must match across charts is Trading Cost Reserve per Lot**, because it is part of the shared account risk policy. Choose a conservative account-currency reserve that covers the symbols being traded, and enter the same amount on each chart. Broker Costs Reviewed is local: turn it ON only on a chart after reviewing that symbol's actual costs.

The shared ledger uses MT5 `FILE_COMMON` files and coordinates instances in the same terminal installation/host. It is not a distributed lock across separate VPSs or separate computers. Do not run two independent MT5 terminals on different machines against the same account and assume they share the reservation lock.

## 5. Account policy migration and one-time maintenance

The active shared policy ID is `TS_DUAL_DEMO_V012` (revision v0.1.2). A previously saved V011 / v0.1.1 binding requires a one-time rebind. A rebind is allowed only when:
- the MT5 global Algo Trading button is OFF;
- this chart's Allow DEMO Trading switch is OFF;
- the account has no live positions or pending orders; and
- all active reservations are RELEASED.

The older XAUUSD STR-01 reservation in the supplied log must be reconciled before rebind. The later STR-02 `FLAT HISTORY RECONCILED` log only reconciles that STR-02 intent; it does not clear a separate STR-01 reservation.

When the account is genuinely flat and all reservations are RELEASED:
1. On one chart only, leave its Allow DEMO Trading switch OFF, keep MT5 global Algo Trading OFF, and turn **Apply Updated Risk Settings** ON.
2. Reinitialise that chart and confirm **ACCOUNT POLICY APPLIED** in the Experts log.
3. Turn the Apply Updated Risk Settings checkbox OFF and reinitialise that chart.
4. Reinitialise the other chart with the same shared cost-reserve value and all maintenance checkboxes OFF.
5. Keep global Algo Trading OFF until both charts show the shared account safety policy as READY.

Do not use Reset Equity Reference unless you deliberately intend to replace the saved equity baseline. Do not clear HALT until the account is flat, no pending orders remain and every reservation is RELEASED.

## 6. Execution, confirmation and trailing behaviour

- Each chart needs its own Allow DEMO Trading switch ON, EA Properties → Allow Algo Trading permission ON, MT5 global Algo Trading ON and Broker Costs Reviewed ON.
- The requested lot must be within the symbol's broker minimum, maximum and step. The EA does not silently round or shrink the requested lot.
- The initial SL is attached with the entry request. The order is rejected or escalated if the resulting position does not show the expected volume and server-side SL. TP is sent as zero.
- A confirmed adverse tick reversal can close the EA-owned position before its initial SL is reached. The default detector uses six quote changes and requires at least four adverse trade ticks, 0.65 directional persistence and 2 adverse ticks/second. The exit reason is logged as `TICK_REVERSAL_CONFIRMED`.
- Reversal-triggered closes are latched until flat-history reconciliation releases the matching reservation. Before submission, the EA validates symbol, magic number, position ticket, position identifier and the durable `VISIBLE` reservation. The execution adapter persists `CLOSING` before sending and will not duplicate uncertain or partial closes; these require manual reconciliation. New entries remain paused while the latch is set.
- Trailing activates only after the position has moved in profit by the configured activation distance. A BUY SL only moves upward; a SELL SL only moves downward. It never removes or widens an existing stop.
- Trailing remains active for identified positions when new entries are OFF or the account HALT is active, provided trade-modification permissions and a fresh quote are available.
- A maximum-hold exit remains a failsafe; the broker-side initial SL remains the hard protection.
- On Market Execution, the broker chooses the fill price. A configured deviation is a post-fill quality guard, not a guaranteed pre-fill price cap. An adverse overrun latches the shared account HALT; if identity, server SL and actual stop risk all pass, the position remains visible and manageable while new entries are blocked.
- A partial IOC fill, missing/wrong server SL, position identity/volume mismatch, unmeasurable risk, or uncertain submission remains UNKNOWN/HALTED and requires manual reconciliation. No automatic retry is allowed. The trailing routine may tighten a position it can identify, but do not assume ordinary time-exit management is active for an UNKNOWN reservation.

If any log says the server SL is missing or wrong, inspect the actual MT5 Trade row immediately. If it is unprotected, close it manually; do not wait for a trailing stop.

## 7. Demo acceptance sequence

Test one symbol at a time with small, affordable requested volume:

1. Confirm the EA is READY and each chart shows its own inputs and shared account safety READY.
2. Start with STR-01 enabled and STR-02 disabled on one chart. Observe signal/rejection logs and at least one broker-confirmed position before enabling both.
3. Repeat with STR-02 only.
4. Verify a real position has the expected side, lot, initial server SL and TP=0.
5. Verify that after the activation threshold is crossed, the broker-side SL moves in the protective direction and never moves backwards. Test BUY and SELL behaviour separately in DEMO.
6. In DEMO, verify a confirmed adverse tick reversal closes the owned position, logs `TICK_REVERSAL_CONFIRMED`, and reaches **FLAT HISTORY RECONCILED**. Repeat for BUY and SELL positions.
7. Verify stop-triggered closure or the maximum-hold failsafe and confirm **FLAT HISTORY RECONCILED**.
8. Only then test both strategies together and then the second symbol with its own stop override and reversal thresholds.

Do not force trades, relax spread/quote gates, widen the initial stop or raise risk just to make the EA trade more often. No signal can mean that no qualifying tick pattern occurred; an entry denial should be investigated by its exact reason code.

Save both chart Inputs, Experts logs, Trade-tab evidence, broker execution details, exact source commit, MT5 build and EX5 SHA-256. Redact account numbers and any other account identifiers before sharing logs.

**Owner DEMO test only.** A successful compile is not proof of profitable execution or LIVE readiness.
