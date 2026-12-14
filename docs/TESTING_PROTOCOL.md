# TickScalper — current DEMO testing protocol

> **Superseded for the independent-chart EA v1.1.0 (PR #24).** Sections that mention the shared account-wide ledger, policy `TS_DUAL_DEMO_V012`, "Allow DEMO Trading" or separate maintenance checkboxes describe the PR #22 build. For v1.1.0 use [OWNER_TEST_GUIDE.md](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md): the switch is *Allow NEW trades on this chart* and maintenance is a single *One-time maintenance action* list.

**Build:** Dual Strategy DEMO EA v0.1.6, PR #22  
**Stage:** controlled owner DEMO testing only  
**Account:** dedicated Tickmill-Demo retail-hedging account, one terminal/host  
**Symbols:** exact EURUSD and XAUUSD Market Watch symbols  
**PR:** [#22](https://github.com/Flux-web3/TickScalper/pull/22) remains open, draft and unmerged.

## 1. Verify and install the exact build

Use only the latest successful [native MetaEditor workflow](https://github.com/Flux-web3/TickScalper/actions/workflows/compile-mt5-native.yml) whose manifest `source_commit` exactly matches the PR #22 head. Verify seven compile targets, zero errors and warnings, the manifest file hashes, and the dual-EA EX5 SHA-256. Every source or documentation commit that advances the PR head requires a new artifact whose manifest matches that new head.

Reconcile all positions, active orders and reservations before removing old EA instances. Never run the previous `TickScalper-DualStrategyDemoEA` and the current `DualStrategyDemoEA` together. Attach one current EA to EURUSD and one to XAUUSD in the same terminal. Do not reuse old .set files.

## 2. Current chart-local defaults

These are starting values, not optimized parameters or code-level performance claims.

| Control | Default | Scope |
|---|---:|---|
| Lot | Sized to risk % | Largest broker-step lot within risk %, margin budget and broker free margin; optional max-lot cap (0 = broker max) |
| Risk per trade | 2% (editable, >0–2% hard cap, ≤ daily limit) | Chart-local budget against saved equity reference |
| Max entry quote age | 500 ms | Chart-local |
| Max entry deviation | 5 points | Chart-local; Market Execution is checked after fill |
| Max entry spread | 12 trade ticks | Chart-local |
| Order-intent lifetime | 2 seconds | Chart-local |
| Position-confirmation timeout | 3 seconds | Per strategy; non-blocking |
| Management timer | 100 ms | Chart-local; 100 ms minimum |
| Initial Stop Ticks | 0 = AUTO | EURUSD 10 / XAUUSD 100 trade ticks |
| Reversal exit | ON | Six quote changes; at least 4 adverse ticks, 0.65 persistence and 2 adverse ticks/sec |
| Reversal quality gates | 20 ticks / 500 ms / 2 seconds | Max spread / max inter-tick gap / feature horizon |
| Reversal retry interval | 250 ms | Bounded position-manager check |
| Trailing activation / distance / step | 12 / 8 / 2 ticks | Chart-local |
| Maximum hold | 60 seconds | Chart-local failsafe |

A positive **Initial Stop Ticks** value overrides the AUTO default on that chart. Tick values use the broker's `SYMBOL_TRADE_TICK_SIZE`; they are not pips. The broker's minimum stop distance may widen the effective price distance. The actual risk to the broker-side initial SL is calculated for the exact lot before admission.

## 3. Account-wide safeguards and policy migration

The following are fixed source-level safeguards shared by both chart instances; they are not ordinary editable inputs:

| Safeguard | Current setting |
|---|---:|
| Daily-loss threshold | 10% of saved reference equity |
| Maximum margin use | 30% |
| Maximum account positions | 8 |
| Total open-risk ceiling | 20% |
| Per-symbol risk ceiling | 20% |
| Per-strategy risk ceiling | 20% |

Manual and other-EA positions contribute to account exposure. Active reservations also contribute; a visible position and its matching reservation count once. The per-lot trading-cost reserve is part of the shared account policy and **must be identical on both charts**. Lot, per-trade risk, entry deviation, stops and strategy thresholds are chart-local and do not require a shared-policy rebind.

The active EA uses policy ID `TS_DUAL_DEMO_V012`; an existing V011 binding requires a one-time V012 rebind. Perform it only with the account flat, no pending orders, every reservation RELEASED, MT5 global Algo Trading OFF and Allow DEMO Trading OFF on the chart. Apply on one chart only, disable that maintenance input, then reinitialize both charts with all maintenance controls OFF and the same shared cost reserve.

The prior owner logs reported an unresolved XAUUSD STR-01 reservation and persistent account HALT. Treat that HALT as still active unless fresh terminal evidence proves otherwise. Do not delete ledger files or clear HALT by assumption. First reconcile positions, working orders, broker history and every reservation; only then perform the policy rebind. See the owner guide for the full one-time sequence.

## 4. Broker execution and protective orders

At attach, both charts must report `BROKER SYMBOL PREFLIGHT: entry_compatible=YES`.

- Request/Instant entries use FOK and check configured deviation before and after execution.
- Market entries prefer broker-supported FOK; if FOK is unavailable but IOC is explicitly advertised, IOC is used. The broker controls the fill price, so Market deviation is not a guaranteed pre-fill cap.
- An IOC partial or uncertain entry/close remains UNKNOWN/CLOSING, latches shared HALT and requires reconciliation. There is no blind remainder request or duplicate retry.
- Every new entry requests an initial server-side SL and TP=0. The governor checks actual identity, volume, server SL/TP, fill deviation, stop risk, account exposure and margin.
- If the actual SL is missing or wrong, do not assume protection; inspect the position immediately and manually intervene. Unknown/partially executed positions are not automatically liquidated.

A confirmed reversal exit is a separate position-manager rule. It evaluates fresh quote displacement, adverse velocity and directional persistence, subject to spread/inter-tick gates. It closes only the matching EA-owned position after validating its durable VISIBLE reservation. The trigger is latched until the position is flat and history reconciliation releases that reservation. New entries are paused while the exit is unresolved. The rule may close at a loss or exit prematurely; it must be calibrated on DEMO, not assumed profitable.

Trailing is monotonic: BUY SL can only move higher; SELL SL can only move lower. Max-hold remains a failsafe. Neither trailing nor reversal handling guarantees an execution price during gaps, slippage or broker restrictions.

## 5. Orphaned submission recovery and HALT

If terminal restart or EA removal occurs after submission but before a position ID is saved, the durable reservation remains. The EA may latch account HALT when it detects an orphan. Do not delete the ledger or manually remove a reservation.

With global Algo Trading and both chart Allow DEMO Trading switches OFF, wait the grace period (60 seconds default), inspect broker positions, working orders and full history, then use **Reconcile Unconfirmed Submissions** on that symbol chart only. Read the detailed result; ACTION_COMPLETE means the scan ran, not necessarily that a reservation was released.

A found position/deal remains reserved until its position-ID history proves flat. A no-fill intent is released only after the configured grace and required history review. Clear persistent HALT separately only when the account is flat, no working orders remain and every reservation is RELEASED.

## 6. DEMO acceptance sequence

1. Attach with all entries OFF; confirm Tickmill-Demo, retail hedging, supported exact symbols, chart inputs and shared-policy READY state.
2. Start with STR-01 only on one symbol. Verify signal/rejection reasons and broker-confirmed fills.
3. Repeat with STR-02 only; then enable both after their independent lifecycle tests pass.
4. For each symbol and each direction, verify requested/filled volume, the effective initial SL (10 EURUSD or 100 XAUUSD trade ticks unless overridden), TP=0 and broker-side protection.
5. Verify trailing modifications are confirmed by the broker and move only in the protective direction.
6. In DEMO, exercise adverse reversal exits for BUY and SELL positions. Confirm `TICK_REVERSAL_CONFIRMED`, the correct owned-position close, no duplicate close, new-entry pause while unresolved, and **FLAT HISTORY RECONCILED** before the latch clears.
7. Exercise initial-SL and maximum-hold exits and confirm full flat-history reconciliation.
8. Test two chart instances together only after individual symbol tests pass; verify shared HALT and reservation accounting.

Do not force trades, loosen quote/spread gates, increase risk or retry uncertain outcomes just to make a test pass.

## 7. Evidence and release gate

For every run preserve both Experts logs, .set files, Inputs screenshots, exact symbols/specifications, MT5 and MetaEditor builds, source commit, manifest and EX5 hashes, order/deal/position IDs, requested/filled lots, attached SL/TP, close reason, costs, slippage and final reservation state. Redact account identifiers before sharing.

Stop new entries on UNKNOWN, persistent HALT, missing/incorrect protection, stale quote, ownership mismatch or unreconciled operations. Keep the EA attached while a position or unresolved reservation remains.

CI/source tests and a successful compile are not broker-terminal runtime acceptance. No current v0.1.6 demo trade/exit acceptance or profitability has been established. **LIVE execution, community distribution and profitability claims are not approved.**
