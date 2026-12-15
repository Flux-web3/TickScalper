# STR1/STR2 completion: decision and status log (PR #24, 2026-12)

A running record of decisions made during the PR #24 completion work. Each entry gives the decision, the reasons, the evidence and the status. Entries are added as the work happens. The final report and the PR description summarise this log.

Status labels: implemented / tested locally / natively compiled / DEMO-verified / not attempted / blocked.

## Safety boundary (unchanged)

- Tickmill DEMO only.
- No live trading, no PR merge, and no deletion of PR #22 state.
- No risk control was weakened.

## D1. Audit fixes, cross-chart margin admission, simplified Inputs page (commit 6c92619)

**What changed**

- String escape defects fixed.
- AUTO identity made stable (`AUTO_<symbol>`).
- Cross-chart in-flight margin register added (`FILE_COMMON`, 15 s window, fails closed).
- Partial fills now go to UNKNOWN and latch a chart HALT.
- An unconfirmed close latches a chart HALT.
- 17 owner inputs in 5 groups.

**Status:** implemented, tested locally (299 tests), natively compiled (MetaEditor 5.0.0.6410, 0 errors / 0 warnings).

## D2. Maximum open positions: 2 per chart, not the requested 8 (challenge)

The redesign brief asks for a default of 8 open positions per chart, "subject to strategy-specific validation". **I recommend keeping the effective maximum at 2 per chart (one per strategy) and have not implemented 8.**

**Evidence and reasons**

- **The architecture does not stack positions.** Each strategy has exactly one magic number and one position slot per chart (`FindOwnedPosition` blocks a second entry). Each slot has its own reservation, its own trailing state and its own reversal latch. Eight positions would require either:
  - pyramiding within a strategy, which would need new state, attribution and exit logic per sub-position; or
  - eight concurrent strategies, of which only two exist.
- **No validation supports it.** The seconds-horizon study (D4) simulates one position at a time per strategy. No evidence exists that a second simultaneous position on the same signal has positive expectancy. On a tick horizon it is usually the same bet taken twice, so cost and adverse selection double.
- **Risk.** At the new 2% default (see D7), 8 positions is 16% of open risk per chart before gaps. Under the earlier 0.25% default it was 2%. Several charts multiply this. The daily-loss stop acts only after the loss.
- **The condition in the brief is not met.** No strategy-specific validation of 8 exists.

**Status:** decision documented. The internal constant `CfgMaxOpenPositions=2` is unchanged.

**Owner decision available:** if you still want stacking, it needs a new per-sub-position design and its own study. It should not be a default change.

## D3. Numerical robustness of tick thresholds (commit 33470f4)

`(price difference)/tick_size` can evaluate to N−1e-12 for an exact N-tick move. When that happens, `>= N ticks` gates silently fail:

- STR2 pullback/resume;
- STR1 displacement;
- spread gates;
- trailing profit.

The research port reproduced this on real quotes. Fix: `TS_PriceToTicks` rounds to 1e-6 tick.

**Status:** implemented, regression-tested (mutation-checked), natively compiled.

## D4. Strategy research: pre-registered, out-of-sample (commit e87b904 + f692909)

- **Pre-registration** (`research/hft_study/PREREGISTRATION.md`) was committed before any evaluation. It covers data, costs, splits, candidate families and pass criteria.
- **Costs:** Tickmill Raw commission of $3 per lot per side ($6 round turn) on FX and metals, from tickmill.com account pages. Latency is 150 ms base, with a 400 ms stress case plus extra slippage.
- **Candidates:** the current STR1 and STR2 compete on identical data and costs against four researched families: volatility-scaled momentum, mean reversion, EURUSD↔XAUUSD lead-lag and volatility pullback.
- **Data:** Dukascopy ticks are a proxy for Tickmill's feed, which is a stated limitation.

**Status:** harness implemented and unit-tested. Full run pending the data download. Results and the retain/replace decision will be recorded in `research/hft_study/RESULTS.md` and in D6 below.

## D5. Execution latency measurement (commit 33470f4)

- The EA logs every entry and exit attempt to a per-chart CSV in the terminal's local Files sandbox. Each row has:
  - tick→signal, signal→send, OrderCheck, OrderSend round-trip and send→position-visible times (µs);
  - retcode, outcome, slippage, spread and volumes.
- `tools/latency_report.py` produces the p50/p90/p99 latencies, rejection rate, partial-fill rate and slippage that the HFT verification checklist requires.

**Status:**

- Instrumentation: implemented, tested and compiled.
- Actual Tickmill DEMO latencies: **not measured**. This environment has no Tickmill terminal login, and the terminal is never started here. The owner obtains them by running the acceptance sequence and the report tool.

## D6. STR1/STR2 retain / improve / replace (decided 14 Dec 2026, from the D4 study)

**Evidence.** See `research/hft_study/RESULTS.md`. This is a historical-data backtest, not demo or live evidence.
- STR1/STR2 and every catalogue family fail the pre-registered test (weeks 7–8, opened once):
  - STR-03/04/05/06/16 (ENV and the owner's LWMA set);
  - the 4 generic families.
- **EURUSD:** best net −7.7 ticks per trade (STR05_SNAP, n=94); STR1 −8.5 (n=365); STR2 −7.8 (n=85).
- **XAUUSD:** every family −47 to −51 ticks per trade. STR1/STR2 hardly fire on gold.
- Every family is positive in 0 of 4 walk-forward weeks. PF ≤ 0.22 everywhere.
- **Root cause:** for the primary-run configurations, gross directional skill (mid move per trade) is at most 1.8 ticks on EURUSD and 3.0 on XAUUSD, below the 6-tick commission alone.
- **A3 scenario (Tickmill typical spreads): also no pass.**
  - Closest is XAUUSD STR04_NORM: net −3.0 ticks per trade, CI [−10.8, +3.3], PF 0.95, walk-forward 0/4, stress −18.
  - Its skill (+11.2 ticks) does exceed the commission, so "no spread level could ever pass" is **not** claimed for gold. (An earlier draft said so; corrected.)

**Decision.**
1. **Retain STR1/STR2 as DEMO test strategies only.** They are *not validated*. Each chart's new entries stay OFF by default. They exist to exercise and measure the execution path (latency, fills, rejections) on a Tickmill DEMO account, not to make money.
2. **Improve:** no parameter change. Re-tuning on the same 8 weeks after the test set has been opened would be data-mining.
3. **Replace:** no replacement is approved. None of STR-03/04/05/16 passes, so none is registered as an EA module. The registry (D10/D11) is ready for a module that passes a future pre-registered test on fresh data.
4. **Owner's STR-16 (HFT_2 set) on XAUUSD:** SL 5 / Distance 2 points sit inside even Tickmill's typical gold spread of 9 ticks. Without the 5-tick stress slippage, the stop triggers on the next quote (0.1 s median hold). Do not run that set on gold as configured.

**What would change this.** A new pre-registered study on fresh data targeting XAUUSD with holds of about 10 s or more (STR-04/STR-16 style). That is the only area where measured skill approaches Tickmill's costs. More generally: holding periods long enough for the expected move to exceed the round-trip cost by a margin. Or materially lower costs: commission is the binding constraint, and it is fixed by Tickmill's \$3/side. Either needs a new pre-registration and fresh, unseen data.


## D7 — Default per-trade risk changed from 0.25% to 2% (owner direction, 13 Dec 2026)

**Direction.** The owner said: "TickScalper was never 0.25 per trade but rather 2% per trade by default which is not a hardcap and is editable."

**Record before the change.**
- The EA default had been `0.25` since commit e8e3e9a (8 Dec 2026). At that time the allowed input range was 0–1%.
- `docs/TESTING_PROTOCOL.md` and the E1/E2 spec listed 0.25%.
- The 10 Dec brief also listed "Risk per trade 0.25%" as a default to keep.
- The owner's direction supersedes all of these.

**What changed.** `InpRiskPerTradePercent` now defaults to `2.0`. It is still an ordinary input that the owner can edit.

**What did not change.**
- **The 5% input ceiling.** The EA still refuses to start if the input is above 5%, or above the daily loss limit (default 5%). *Superseded by D8 (10%), then by D12: the hard cap is now 2%.*
- **What the input does.** It is the *maximum loss allowed for one trade*. A trade is blocked when lot × stop distance + costs would exceed it.
- **Position sizing.** The EA still traded the fixed `InpLotSize` (0.01). *Superseded by D8: lots are now sized to the risk %.*

**Consequences at the defaults.**
- **Open risk per chart:** up to 4%, from 2 positions × 2%. The per-strategy limit is 2%.
- **Daily loss:** two full stop-losses (4%) plus costs and gap slippage can reach the 5% daily limit. In practice, the daily limit will usually halt a chart after 2–3 losing trades.
- **Lot size:** with a fixed 0.01 lot, the 2% ceiling rarely bound. *Superseded by D8.*

**Open questions for the owner.**
1. Should the 5% input ceiling stay?
2. Should the EA size positions *to* the risk % instead of using a fixed lot?

Both would be changes to risk controls, so neither has been made without explicit direction.


## D8 — Lots sized to the risk %; input ceiling 10% (owner direction, 14 Dec 2026; ceiling superseded by D12)

**Direction.**
- The risk-per-trade input ceiling is raised to 10%.
- The EA "should calculate the nearest lot size to that 2%".
- "use the option more optimal for latency and faster trade execution."
- STR-16 runs on M1, with M5 as a good alternative; both are in the study.

**Design chosen: sizing inside the governor's locked admission step.**
- **The EA requests a cap.** That cap is `InpMaxLotSize`, or the broker maximum when the input is 0.
- **The governor sizes the lot.** `STR1_AccountRiskGovernor::SizeVolumeToRisk` runs inside the same exclusive transaction that already computes the remaining per-trade, open-risk and margin budgets.
- **Sizing formula:**
  - `budget = min(remaining open-risk budget, per-trade risk)`
  - `lots = min(budget / (stop loss per lot + cost allowance per lot), min(margin budget, broker free margin) / margin per lot, cap, broker max)`
  - The result is floored to the broker volume step.
- **The sized lot is then re-checked.** It still passes the unchanged risk, margin and account free-margin admission checks.

**Why this is the fastest and most reliable option.**
- **One pass.** Sizing and admission happen together, with the exact budgets other charts may be consuming at the same moment. A separate "size in the EA, then let the governor check" design can lose a trade to a deny.
- **No added work on the hot path.** The EA's previous pre-check `OrderCalcProfit` was removed. The governor's two per-lot calculations (`OrderCalcProfit`, `OrderCalcMargin`) are local terminal computations with no server round trip, measured in microseconds. Broker latency (the `OrderSend` round trip) dominates and is unchanged.
- **Same-tick sizing.** The order is sized with the stop and quote of the signal tick.

**"Nearest" means nearest without exceeding.**
- The lot is floored, never rounded up. Rounding to the true nearest step could exceed the risk %, and the unchanged per-trade check would then deny the trade.
- If the risk % cannot fund the broker minimum lot, the trade is skipped. It is never rounded up to the minimum.

**Other EAs are unaffected.** Fixed-lot behaviour remains the default (`size_volume_to_risk=false`) for the E1/E2 core and other consumers. The policy fingerprint records the mode.

**Worked example** (10,000 USD chart equity, 2% = 200 USD, cost allowance 6 USD/lot for Tickmill Raw):

| Case | Calculation | Lot |
|---|---|---|
| EURUSD, 10-tick (1 pip) stop | 200 / (10 + 6) | **12.50** |
| EURUSD at 1:30 leverage (30% margin budget = 3,000 USD; ~3,600 USD per lot) | margin binds: 3,000 / 3,600 | **0.83** |
| XAUUSD, 100-tick (1.00 USD) stop | 200 / (100 + 6) = 1.886 | **1.88** |

**Risks to note.**
- **Large lots on tight stops.** With seconds-horizon stops of 1 pip on EURUSD, a 2% risk implies about 12 lots per 10,000 USD. Gaps and slippage past the stop are not bounded by the 2%. The stress-test results in the study should be read with this in mind.
- **Daily-limit validation.** The 10% ceiling coexists with the "risk ≤ daily loss limit" check. To use more than 5% per trade, the daily limit must be raised too.
- **Cost allowance.** `InpCostAllowancePerLot` defaults to 0, which understates risk per lot. Set it to the broker's real round-turn commission (Tickmill Raw: 6 USD/lot).

**Verification.**
- `tests/test_risk_sizing.py` holds a line-for-line Python reference of `SizeVolumeToRisk`, with the numeric cases above. A source-pin test ties it to the MQL5 code.
- Mutation check: replacing the floor with `MathRound` fails 3 tests.
- Source-policy tests were updated deliberately.
- Native compile: 0 errors / 0 warnings.

## D9 — Tickmill Raw costs (owner-supplied, 14 Dec 2026)

**Tickmill Raw account conditions, as supplied by the owner:**
- EURUSD: typical spread 0.1 pip (minimum 0.0).
- XAUUSD: typical spread $0.09 (minimum 0.00–0.08).
- Commission: $3 per lot per side, $6 round turn, on both symbols.
- Classic account, for comparison: no commission; spreads from 1.6 pips on EURUSD and $0.25–0.40 on gold.

**Changes.**
- `InpCostAllowancePerLot` now defaults to **6.0**, not 0. Lot sizing therefore includes the real commission.
- The "I have checked this symbol's commission and fees" switch still blocks entries until the owner confirms the costs.
- On a Classic account, set the allowance to 0.
- Spread needs no allowance. The planned loss is already measured from the entry ask/bid to the stop.

**Research.** PREREGISTRATION amendment A3 adds a `tickmill_scaled` spread scenario.
- Dukascopy's median spreads are about 3× Tickmill's typical spread on EURUSD and about 5.6× on XAUUSD.
- A strategy that passes only under `tickmill_scaled` is a *conditional pass*. It is enabled by default only after the EA's DEMO execution log confirms the spreads Tickmill actually fills at.

**Challenge.** The owner's note says spreads are "zero most times". The published *typical* figures (0.1 pip and $0.09) do not support this, so the scenario uses the typical spread, not zero. Assuming zero spread would overstate results for live trading.

## D10 — Strategy registry in the risk governor (14 Dec 2026)

**Problem.** The governor knew exactly two chart strategies: `str01_magic_number`/`str02_magic_number`, and STR1/STR2 hard-coded in strategy-risk attribution. Adding STR-03/04/05/16 modules on the same chart would have left their positions invisible to this chart's risk budget, position ceiling and kill-switch-clear checks.

**Change (E1/E2 core).**
- `STR1_RiskPolicy` gains `extra_strategy_count`, `extra_magic_numbers[8]` and `extra_strategy_ids[8]`.
- `IsPolicyMagic`, `IsGovernorMagic` and the new `StrategyIdForMagic` recognise every registered magic. Each extra strategy's open positions therefore count toward:
  - this chart's total and symbol risk;
  - its position ceiling (still 2 per chart, decision D2);
  - its daily loss;
  - the "no owned positions" check before clearing the kill switch.
- Strategy-risk attribution for unreserved positions goes through the magic→strategy map. STR1/STR2 are checked first, so legacy magic-0 behaviour is unchanged.
- `ValidatePolicy` and the new `Init(instance, m1, m2, extra_magics[])` reject:
  - zero magics;
  - duplicate magics;
  - magics that collide with STR1/STR2;
  - unsafe or duplicate strategy ids;
  - the ids "STR1" and "STR2";
  - extras on a legacy unscoped policy;
  - more than 8 extras.
- The policy fingerprint appends extras **only when present**. Saved two-strategy chart bindings, ledgers and HALT state therefore keep their exact fingerprint. No migration is needed and no state is deleted.

**What does not change.** All risk, margin, free-margin, daily-loss and position-count checks run unchanged for every strategy. Each new strategy draws on the chart's one shared budget. Enabling a strategy adds no risk allowance (owner requirement).

**Evidence.**
- E1/E2 suite: 71 tests (the updated attribution pin plus a new registry-validation test).
- Full local CI mirror passed.
- Native MetaEditor compile: 2 targets, 0 errors / 0 warnings. DualStrategyDemoEA.ex5 sha256 `d901c19e…`.
- The EA registers no extra strategies yet (`extra_strategy_count=0`). The modules follow the research results.

## D11 — Strategy slots in the EA; no self-hedging across chart strategies (14 Dec 2026)

**Change (DualStrategyDemoEA).**
- **Strategy slots.** `SStrategySlot g_slots[]` holds everything one registry strategy owns:
  - its own magic and signal;
  - its fill confirmation and cooldown;
  - its trailing settings, reversal latch and manager errors;
  - its signal count.
- **Lifecycle.** Every lifecycle path iterates the slots: per-quote evaluation, entry, fill confirmation, position management, max-hold exit and trailing. The enable switch gates **new entries only**. A disabled module's open position is still managed.
- **Shared functions.** `TryOpenStrategyTrade`, `ManageStrategyPosition` and `TryUpdateTrailingStop` no longer branch on "STR1"/"STR2":
  - the reversal latch and trailing distances are passed per strategy;
  - a signal may carry its own SL/TP (`sl_ticks`/`tp_ticks`).
- **Module stops.** `BuildModuleStopAndTarget` measures module SL/TP from the entry side (ask for buys, bid for sells), as the research simulator does. It widens to the broker minimum distance and never tightens. STR1/STR2 keep their existing bid/ask-anchored initial stop and no TP.
- **Registry magics.** Magic = instance suffix + 1 + k·2^54 (k = 1..8). This cannot collide with any instance's STR1/STR2 magic (always < 2^54) or with another instance's registry magics. The tests check this, including the signed-long range.
- **Policy binding.** All registered magics are bound to the policy and governor (D10) whether enabled or not.
- **Conflict protection (behaviour change).** A strategy may not open against an existing position held by *another* strategy on the same chart and symbol. The check fails closed if positions cannot be enumerated. Before this change, STR1 long and STR2 short could coexist on a hedging account. That gave zero net exposure while paying two spreads and two commissions, which costs money for no position. The duplicate-signal guard (one position per strategy, one in-flight submission) is unchanged.

**Registry contents.** The module table is **empty** in this commit. Every catalogue family failed the pre-registered study (see `research/hft_study/RESULTS.md`). Modules are added only once fully implemented with Python↔MQL5 equivalence tests. With an empty registry the policy fingerprint is unchanged, so no "Apply settings" maintenance is needed. Registering modules later changes the fingerprint once. The EA then blocks entries until the owner applies the settings while flat with entries OFF.

**Evidence.**
- Dual EA suite: 77 tests (5 updated source pins and a new `test_strategy_registry.py` with 9 tests).
- Full local CI mirror passed.
- Native MetaEditor compile: 0 errors / 0 warnings. DualStrategyDemoEA.ex5 sha256 `8bf9e3f8…`.

## D12 — 2% hard per-trade risk cap (owner direction, 14 Dec 2026)

**Direction.** On 14 Dec the owner first asked for a 10% risk-input ceiling (D8). Later the same day they set the authoritative rule: a maximum of 2% risk per trade, which no input or configuration path may raise. The default stays at 2%. This supersedes D8's 10% ceiling. The rest of D8 (sizing the lot to the risk %) stands.

**Enforcement, at two independent layers.**
1. **EA.** `CfgMaxRiskPerTradePercent=2.0` is internal and not an input. `ValidInputs` refuses to start if `InpRiskPerTradePercent` is above 2 or above the daily loss limit.
2. **Governor.** `ValidatePolicy` refuses any policy whose `max_trade_risk_currency` exceeds `reference_equity × STR1_MAX_TRADE_RISK_FRACTION (0.02)`. A policy built by any other path, present or future, is refused too.

**Sizing.** Inside the locked admission step, the governor sizes the lot to `min(remaining open-risk budget, per-trade cap) / (stop risk + cost per lot)`. It floors to the broker step and never rounds up. Every strategy goes through this one path.

**Separate controls (not conflated).**

| Control | Default | Scope |
|---|---|---|
| Per-trade risk | 2% of the chart's starting equity, hard cap | Each entry |
| Chart total open risk | 2 × per-trade | Chart |
| Per-strategy open risk | 1 × per-trade | Each strategy |
| Daily loss limit | 5% | Chart |
| Open positions | 2 | Chart |

None of these depends on how many strategies are enabled. Enabling more strategies cannot multiply the chart's risk.

**Evidence.**
- New `HardRiskCapTests` (3 tests).
- Dual EA and E1/E2 suites pass.
- The local CI run and native compile are recorded in the commit message.

## D13 — Strategy modules STR-03/04/05, all strategies off by default, session gating (14 Dec 2026)

**Direction.** The owner told us to implement every approved strategy as a real MQL5 module, whatever its backtest result. Each module is disabled by default with its own switch. Entries are gated by research sessions, and the gate is safe on DST changes and broker clock problems.

**Decisions.**
1. **All five strategies default to OFF**, including STR-01 and STR-02, which were ON before. Under A4.6.5, no strategy has passed the pre-registered research gates, so none is enabled out of the box. The owner turns each one on deliberately.
2. **Modules.** STR-03, STR-04 and STR-05 are in `Include/TickScalperModules/`. They are written in an MQL5 subset that also compiles as C++. A g++ harness compares them exactly with the Python research implementation (`research/tests/test_mql5_equivalence.py`), on synthetic streams and on real Dukascopy ticks. They register as D10/D11 registry slots, each with its own magic number. They use the same governor admission, 2% sizing (D12), stop validation and hold cap (≤ the Inputs hold limit) as STR-01 and STR-02. Each module sees every quote and resets on the broker-day change.
3. **Session gating** is per strategy and uses simple presets.
   - The clock is date-aware: UK and US DST rules, checked against Python `zoneinfo` every 7 minutes over 2026–2028.
   - It **blocks new entries only**. Stops, trailing, time exits and reconciliation never consult it.
   - It fails closed when the broker offset is not a clean half-hour step (±120 s), and for 300 s after any offset change.
   - Tue–Thu only and the US-news blackout are on by default.
4. **Netting accounts** stay refused at init. This is unchanged and covered by an existing test.
5. **STR-16** (pending-order envelope) is not part of this decision. It needs a governor change so a resting order holds a reservation; that change is recorded in D14.

**Risk effect.** None of the D12 controls changed. Open positions stay at 2 per chart, total open risk at 2× per-trade, and per-strategy risk at 1×, so enabling more strategies cannot multiply chart risk.

**Evidence.**
- `tests/test_modules_and_sessions.py`: 14 tests.
- Equivalence and clock tests in `research/tests/`.
- Local CI mirror: all suites pass, and the native MetaEditor compile gives 0 errors and 0 warnings.

## D14 — STR-16 stop-order lifecycle and resting-order exposure (14 Dec 2026)

**Direction.** The owner asked for STR-16 to be implemented as a real module with a full pending-order lifecycle:
- a risk reservation while the order rests;
- place, modify, expire and cancel;
- fill and partial-fill detection;
- restart reconciliation and handling of unknown states;
- the resting order counted as exposure;
- no safety bypass.

**Governor change: the one deliberate relaxation, and why it does not weaken risk control.** Before D14, any order carrying this chart's magic number blocked new entries outright (`INSTANCE_PENDING_ORDER_PRESENT_REQUIRES_RECONCILIATION`). It still does, unless every one of the following holds:
- the order is a buy-stop or sell-stop with a server SL;
- it is owned by **exactly one** active reservation with the same symbol and magic, in state SUBMITTED or UNKNOWN, with no position yet;
- that reservation's policy fingerprint matches the current policy;
- no live position exists for that magic;
- the order's volume is no larger than the reservation's;
- the stop risk at the **order price**, plus cost reserves, fits both the reservation and the 2% per-trade cap (D12).

A covered order is never "free". Its reservation stays active, so its risk, margin and position count are all included in every later admission decision. Anything else, such as a limit order, an order with no SL, an uncovered order or a partial fill, still fails closed.

**Admission.** `EvaluateAndReservePendingStop` is the ordinary locked `EvaluateAndReserve` with one difference: the lot is sized, risked and margined at the order price, which is worse than the market. It also checks:
- the order price is beyond the market by at least the broker's stops level;
- the SL is beyond the order price by at least the stops level.

**Lifecycle (EA `ManageStr16Order`, on every tick batch and every 100 ms timer).**
1. **Place.** The reservation goes to SUBMITTED. The EA makes one `TRADE_ACTION_PENDING` request with a server SL and a server-side expiry backstop of 120 s, which applies when the broker supports it. After placement, the live order is re-validated against its reservation.
2. **Trail.** The order is only ever moved toward the market. Its SL moves with it, so the risk is unchanged, and the risk is re-checked before each modify. A modify is never attempted inside the freeze level. If a modified order fails validation, the chart HALTs and the order is cancelled.
3. **Cancel** on any of:
   - 10 s expiry (HARD mode);
   - spread above the research cap;
   - session closed;
   - new trades off, STR-16 off, HALT, maintenance, or lost trade permission;
   - broker-day change;
   - an opposing chart position;
   - daily loss reached or unmeasurable;
   - EA stop (`OnDeinit`).
4. **Fill.** The ordinary post-fill checks run against the final order price and SL: volume, server SL, adverse deviation, actual risk against the reservation and chart limits. Any failure means HALT. On success the reservation is marked VISIBLE and the position is managed as a normal slot position: server SL, trailing from entry (it only tightens, never widens) and a hold limit.
5. **Partial fill.** The remainder is cancelled, the reservation goes to UNKNOWN with the position bound, and the chart HALTs. The filled part keeps its SL and normal management.
6. **No fill.** `ReleasePendingNoFill` releases the reservation only when broker history proves there was no fill:
   - the order is not live;
   - its history state is cancelled, expired or rejected;
   - its volume is unchanged;
   - no deal exists for that order, or for that magic since the reservation;
   - no position is open.
7. **Filled and closed before the EA saw it.** The position is bound from history and released by flat-history reconciliation.
8. **Unproven outcome** after 15 s: the reservation goes to UNKNOWN and the chart HALTs.
9. **Restart or unknown send outcome.**
   - Every second, `ReconcileStr16Orphans` adopts any untracked live STR-16 order and cancels it, because signal context is not kept across restarts. It then releases the reservation from history.
   - An untracked reservation is released only when exactly one historical order proves no fill. Otherwise the generic orphan HALT and the owner's reconcile action apply.
   - A second live order for the STR-16 magic number is cancelled, and the chart HALTs.
10. **No self-hedging.** A resting STR-16 order blocks opposite entries by other strategies on this chart, and an opposite position cancels the resting order.

**Module.** `TSM_Str16.mqh` builds the bands and the setup. It covers ENV (SMA 5 ± 0.02 %) and LWMA(3), on M1 or M5 Bid bars including the forming bar, with the range filter and the optional spread gate. Its arithmetic matches numpy exactly. Owner inputs are STR-16 on/off, bands (LWMA or Envelope), timeframe (M1 or M5) and a session preset. Defaults follow the owner's set file (grid STR16_MA): filter 15, stop 5, offset 2, trailing 2 ticks, gate off, HARD mode. These are pending the A4 DEV selection.

**Research vs EA differences (documented, not hidden).**
- The EA caps the hold at the Inputs hold limit (60 s by default). Research REF mode holds up to 1800 s.
- Order and modify latency are real broker latency, not the simulated 150 ms.
- Server-side fills, partial fills and slippage on stop orders are **unverified until a Tickmill DEMO run**.

**Evidence.**
- `tests/test_str16_pending_lifecycle.py`: 16 source-policy tests.
- STR-16 setup equivalence (`research/tests/test_mql5_equivalence.py`), every STR16_ENV and STR16_MA grid configuration:
  - synthetic EURUSD and XAUUSD streams;
  - real Dukascopy ticks: 294,164 EURUSD and 3,448,236 XAUUSD setup quotes matched exactly.
- Native MetaEditor compile: 0 errors, 0 warnings.
- **Not verified:** MT5 runtime behaviour of pending orders on a Tickmill demo server. No DEMO execution has been performed.

## D15 — Outcome of the session study (amendment A4) (14 Dec 2026)

**Result.** The study is pre-registered (PREREGISTRATION §A4) and was run on fresh, complete data. Full report: `research/hft_study/RESULTS_SESSIONS.md`.
- No strategy passes on any session, for EURUSD or XAUUSD.
- No half-hour window is consistently profitable: 0 of 609 were net positive in all three periods with at least 30 trades each.
- EURUSD loses about the round-trip cost on every strategy and session, so gross edge is near zero. XAUUSD loses 8–30 ticks per trade.

**Decisions.**
1. **Strategy defaults unchanged.** Every strategy stays OFF by default. The module parameters keep the owner's set-file values. The DEV-chosen configurations were themselves losing, so making them the EA defaults would add nothing but fitting to noise.
2. **Session presets.** None is described as evidence-based. They stay owner controls for DEMO observation.
3. **No re-tuning.** Nothing is re-tuned on this data.
4. **Follow-up hypothesis.** XAUUSD STR-04 at 08:30–09:30 London (UTC 08:30–09:30 in winter, 07:30–08:30 in summer) was positive in all three periods, but with too few trades. It is recorded as a hypothesis. Confirming it needs a new pre-registration and unused data, preferably Tickmill's own ticks recorded on DEMO.
5. **What the owner can still do.** DEMO execution remains the only route to broker-specific evidence: real spread, commission, slippage, latency, and pending-order behaviour. Nothing here justifies live capital.

## D16 — Observer-driven quote-clock correction (15 Dec 2026)

**Triggering evidence.** The owner ran the read-only Observer-Only EA on Tickmill-Demo for EURUSD and XAUUSD. The capture spans approximately 14 minutes per symbol and contains 865 EURUSD samples and 846 XAUUSD samples. Every sample completed its `CopyTicksRange` request without an API error, empty response or saturated buffer. Every sample's latest historical tick matched the live quote captured before the history request. Four XAUUSD samples differed from the post-request live quote because a new quote arrived during the history read; the historical tick still matched the pre-request snapshot.

The observer calculated quote age using `TimeTradeServer() - tick.time`. Both symbols consistently showed negative values between approximately -41 and -47 seconds. This is not evidence that broker ticks were stale: MQL5 documents that `TimeTradeServer()` is calculated by the client terminal and depends on the computer's clock settings. `TimeCurrent()` is based on the most recent quote time supplied by the trade server; in `OnTick` it is the handled tick time, while in other handlers it is the most recent quote time from Market Watch. References: [TimeTradeServer](https://www.mql5.com/en/docs/dateandtime/timetradeserver), [TimeCurrent](https://www.mql5.com/en/docs/dateandtime/timecurrent).

**Decision and implementation.**
1. Entry quote-age checks use the broker quote clock rather than subtracting the tick timestamp from the client-PC estimate.
2. The risk governor and execution adapter now report distinct market-data rejection reasons: unavailable quote clock, future timestamp, stale current quote, unavailable spread, spread limit, current quote preceding its source signal, and source quote too old. The previous `STALE_QUOTE_OR_SPREAD_LIMIT` label is removed from these checks.
3. Quote-dependent trailing-stop updates and market closes initiated by timer handlers require a recent monotonic tick callback on that chart. This avoids using another Market Watch symbol's quote time to judge the chart's own quote freshness.
4. Maximum-hold evaluation uses the timestamp from `SymbolInfoTick(_Symbol,...)`, so it is tied to the chart's own symbol rather than the terminal-wide latest Market Watch quote.
5. Daily PnL day boundaries use broker-sourced quote time. Ledger/reservation timestamps continue to use their existing clock basis; persisted timing fields are not mixed or rewritten.

**Controls deliberately unchanged.** The configured risk inputs, per-trade and daily limits, spread ceilings, source-tick age bounds, stop distances, volume sizing, strategy defaults and post-fill fail-closed handling are unchanged. A post-fill market-data failure still retains the UNKNOWN reservation and attempts to persist the chart/account HALT. No new strategy was enabled.

**What remains unproven.**
- The observation did not reproduce the earlier `CopyTicksRange` failure; a 14-minute capture does not prove it cannot recur.
- EURUSD reported zero-point spread in many samples. That requires separate broker/specification verification; no spread ceiling was changed.
- No Tickmill-Demo runtime execution, order fill, slippage, commission, pending-order or chart-isolation test has been performed for v1.1.5.
- The observation and successful build do not establish strategy profitability or authorise LIVE trading.

**Code verification superseding the initial D16 status (15 Dec 2026).** The corrected EA was versioned as v1.1.5. The full regression workflow passed 250 Python unit tests across five suites: E1/E2 (72), STR-01 candidate (10), integrated DEMO EA (46), dual-strategy EA (117), and offline licence issuer (5). Windows CryptoAPI RSA interoperability passed. The official MetaEditor build completed all seven compile targets with 0 errors and 0 warnings. The exact source commit, compiler version, compile-results, EX5 SHA-256, manifest and package are recorded in the successful native-build workflow artifact. A further 30/30 manual source-level release invariants passed, including unchanged owner risk inputs and risk ceilings, exact configured quote-age gates, MQL delimiter balance and artifact/file hash integrity.

**Runtime status:** ready for controlled owner testing on Tickmill-Demo only. Do not infer runtime safety, real execution quality or profitability from source tests and compilation. The PR remains Draft, open and unmerged; no LIVE release is approved.
