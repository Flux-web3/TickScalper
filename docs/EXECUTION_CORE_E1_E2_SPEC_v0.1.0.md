# E1/E2 — shared MT5 execution adapter and account-risk governor

> **Superseded for the independent-chart EA v1.1.0 (PR #24).** Sections that mention the shared account-wide ledger, policy `TS_DUAL_DEMO_V012`, "Allow DEMO Trading" or separate maintenance checkboxes describe the PR #22 build. For v1.1.0 use [OWNER_TEST_GUIDE.md](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md): the switch is *Allow NEW trades on this chart* and maintenance is a single *One-time maintenance action* list.

**Document type:** as-built component reference for the private dual-strategy DEMO EA in PR #22 (v0.1.6)  
**Last reconciled:** 9 December 2026

Read with the [current testing protocol](TESTING_PROTOCOL.md), [owner guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [Strategy-to-Execution contract](STRATEGY_EXECUTION_CONTRACT_v0.1.0.md).

## 1. Runtime and broker execution

- Dedicated Tickmill-Demo account and exact server/account identity; retail-hedging mode required.
- LIVE and Strategy Tester are rejected. EURUSD/XAUUSD symbol families only; broker suffixes are retained.
- Request/Instant entries use FOK and enforce configured deviation before submission.
- Market entries prefer FOK; IOC is used only when the broker advertises IOC and FOK is unavailable. Market fill price is broker-selected; actual adverse deviation is checked post-fill.
- Market with neither supported FOK nor IOC, Exchange and unknown execution modes are rejected.
- The private owner-test EA bypasses login allowlist/local licence only for this DEMO EA. DEMO, hedging, symbol, permission, account-risk, ledger and server-protection gates remain active.

## 2. Chart-local settings

| Input | Default | Scope |
|---|---:|---|
| Requested lot | 0.01 | Exact lot; broker min/max/step apply |
| Risk per trade | 0.25% | Chart-local budget against saved equity reference |
| Entry spread | 12 trade ticks | Chart-local |
| Entry deviation | 5 points | Chart-local; Market deviation is post-fill |
| Maximum entry quote age | 500 ms | Chart-local |
| Intent lifetime | 2 seconds | Chart-local |
| Position-confirmation timeout | 3 seconds | Per strategy |
| Management timer | 100 ms | Chart-local; 100 ms minimum |
| Initial Stop Ticks | 0 = AUTO | EURUSD 10 / XAUUSD 100 trade ticks; positive override |
| Trailing activation / distance / step | 12 / 8 / 2 ticks | Chart-local |
| Maximum hold | 60 seconds | Chart-local failsafe |

The initial SL unit is broker `SYMBOL_TRADE_TICK_SIZE`, not pip. The EA resolves the effective stop before creating the trade intent and calculates account-currency stop loss for the exact requested lot. It never rounds or silently reduces volume; unsupported or invalid lots are denied.

## 3. Fixed shared account safeguards

These values are account-wide constants in the current dual EA source, not per-chart inputs:

| Safeguard | Default |
|---|---:|
| Daily-loss threshold | 10% of saved reference equity |
| Maximum margin use | 30% |
| Maximum account positions | 8 |
| Total open-risk ceiling | 20% |
| Per-symbol risk ceiling | 20% |
| Per-strategy risk ceiling | 20% |
| Unconfirmed-submission grace | 60 seconds |

The persistent HALT, saved equity reference, reservation ledger and exposure measurement are account-wide. The per-lot cost reserve is part of the shared policy and must match across the two charts. Lot size, per-trade risk, stops, trailing, strategy inputs, quote and deviation limits remain chart-local.

The policy identity is `TS_DUAL_DEMO_V012`. Existing V011 policy binding requires a one-time rebind, only while flat, no orders, all reservations RELEASED, global Algo Trading OFF and chart Allow DEMO Trading OFF. Apply on one chart, disable it, then reinitialize both charts with identical shared cost reserve.

## 4. Account exposure

- All visible account positions contribute to total/per-symbol risk, used margin and account position count, including manual/other-EA positions.
- Active durable reservations not represented by visible positions also contribute; matching position+reservation is counted once.
- Strategy risk is attributed through the ledger.
- Any pending account order blocks new entries because pending-order risk/remainder sizing is not implemented.
- Existing positions without measurable server-side SL risk or a fresh quote block new entries.
- One active reservation is allowed per strategy/symbol; STR-01 and STR-02 may each own a position on the same symbol because the account is hedging.

## 5. Daily loss and persistent HALT

Daily P&L uses the broker-server day: closed-deal profit/costs and current floating losses across the account. Floating gains do not offset realised losses. The daily stop blocks new entries for the remainder of the broker-server day; it does not close existing positions or create a persistent HALT.

Persistent HALT is reserved for execution/reconciliation defects, including uncertain or partial fills and identity, protection, deviation, risk, margin or exposure mismatches. It does not auto-liquidate positions. Clearing it requires the account flat, no pending orders, all reservations RELEASED, and the owner-controlled maintenance procedure.

## 6. Durable ledger and execution lifecycle

Reservations are flushed before entry submission. States include RESERVED, SUBMITTED, UNKNOWN, VISIBLE, CLOSING and RELEASED. The append-only ledger grows dynamically and fails closed on allocation, read, write or validation errors. Replaying a very large file can increase memory and processing cost; archival/compaction is not implemented. FILE_COMMON locking coordinates processes on one host only.

Entry/close lifecycle:
1. Strategy emits a versioned intent; strategy code never sends broker orders.
2. E2 checks account policy, daily stop, exact volume, stop risk, costs, exposure and margin.
3. A durable reservation is committed under the account lock.
4. E1 rechecks quote age, source-intent drift, spread, execution mode, filling mode, volume and stop constraints.
5. OrderCheck must pass; SUBMITTED is persisted; OrderSend is called once.
6. Position visibility is confirmed non-blockingly on ticks/timer, separately for each strategy.
7. Timeout or integrity failure becomes UNKNOWN/HALT; no blind entry retry is made.
8. Post-fill checks verify position identity, exact volume, server SL/TP, actual fill deviation, stop risk, account exposure and margin.
9. Risk/protection/identity mismatch remains UNKNOWN/HALTED. If SL is missing or wrong, owner intervention is required; do not assume protection.
10. Risk-reducing close uses a fresh quote and permissions. Market close omits price/deviation. An uncertain/partial close remains CLOSING/UNKNOWN and is not duplicated.
11. Release requires flat position, no matching order and position-ID history proving equal total entry/exit volume in opposite directions.

## 7. Position management and exits

The dual EA uses tick-driven STR-01 and STR-02 signals; there is no M1-bar entry signal. The manager handles maximum-hold, opposite-signal and adverse tick-reversal exits. The reversal rule is evaluated against a fresh quote feature window and the held position direction; it must pass adverse displacement, velocity, persistence, spread and inter-tick quality gates. It requests a close only for an identified EA-owned position with a durable VISIBLE reservation and uses the adapter's one-shot close path. New entries pause until the position is flat and history reconciliation releases the reservation.

Trailing stop modifications only tighten protection. The broker-side initial SL remains the fallback when the reversal rule does not trigger or the EA is disconnected. Neither rule guarantees price or profitability.

## 8. Orphaned submission recovery and constraints

A SUBMITTED/UNKNOWN reservation may lack a position ID after a terminal restart. Detection latches account HALT. The owner action Reconcile Unconfirmed Submissions checks live positions/orders and deal/order history after the 60-second grace. Exposure remains reserved; release requires verified no-fill or flat-history evidence. It does not clear HALT automatically.

Pending-order risk sizing, correlation/FX-factor concentration, peak-to-trough drawdown, automatic IOC remainder sizing, RETURN filling and automated HALT liquidation are not implemented. CI compilation/source tests do not prove broker-terminal fills, close behavior, actual slippage or profitability.

**Release boundary:** private controlled DEMO testing only. LIVE execution, community distribution and profitability claims are not approved.
