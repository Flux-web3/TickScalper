# TickScalper master strategy register (13 December 2026)

This register covers every strategy identifier found in the TickScalper project. It is compiled from these sources:

- **Notion, TickScalper Engineering Home v1.5:**
  - "03 — Strategy Research & Tick-Momentum Specification" (sections 8 and 16–18);
  - "08 — Research Register, Decision Log & Open Questions";
  - "11 — WayGrowLite-Derived Reversal Scalper";
  - "STR-02 — Session-Conditioned / Intraday Momentum — Research Specification v0.1.0".
- **The repository:** all 26 remote branches, all commit messages, and every PR and issue (#1–#24).
- **PR #23** (`research/specs/STR03_MICRO_PULLBACK_SPEC_v0.1.0.md`).

The search found TickScalper IDs **STR-01 to STR-16 only**. There is no STR-17 or higher.

> **Project separation.** The Notion workspace also has a three-digit registry, STR-001 to STR-074, which includes "STR-016 — DEX-DEX same-chain pool" and "STR-071 — Multi-Venue Triangular Arbitrage". That registry belongs to the separate **Abrigator** product (crypto/DEX arbitrage). It is **not** TickScalper scope, and none of its strategies are included here. TickScalper's STR-16 is the WayGrowLite-derived reversal scalper.

## Approval status as documented (before 13 December 2026)

The documents are consistent on approval status:

- "V1 allow-list remains STR-01 only."
- "STR-13–STR-16 are not enabled in live or demo execution by virtue of being documented."
- STR-02 was implemented in PR #19 by owner direction.

No other strategy carries a documented approval. STR-11 and STR-12 are explicit **no-go**.

**Owner direction, 13 December 2026.** You directed that STR-03, STR-04, STR-05 and STR-16 ("and others") be researched and implemented in the EA. This log treats that as **approval to research and implement them as independently selectable modules, disabled by default unless validated**. It is not evidence that any of them is profitable.

The direction does **not** extend to the no-go strategies:

- **STR-11** is latency arbitrage, which Tickmill's terms exclude.
- **STR-12** is grid/martingale, an uncontrolled tail risk.

Implementing either would breach the "do not weaken risk controls" and broker-terms constraints. They are recorded as rejected, with that reason.

## Numbering conflict that must be understood

| Name | Notion catalogue | PR #23 (10 Dec) | Current EA (PR #22/#24) |
|---|---|---|---|
| Tick momentum continuation | STR-01 | STR-01 | `STR1`: tick impulse (20-change displacement + persistence) |
| Session-conditioned momentum (closed M1 bars) | **STR-02** | "STR-02 parity" | Replaced in PR #22. You have rejected the M1/session approach. |
| Volatility compression → expansion breakout | **STR-03** | not present | not present |
| Micro-pullback continuation | **STR-04** | **"STR-03"** (impulse-normalised pullback) | `STR2` is an absolute-tick impulse → pullback → resume, which is a micro-pullback variant |
| Post-shock mean reversion | STR-05 | not present | not present |

Two consequences follow:

1. The current EA's "STR2" is no longer the catalogue's STR-02. It is a micro-pullback strategy from the STR-04 family.
2. PR #23's "STR-03" is also STR-04 family.

The research therefore tests both pullback variants, the existing absolute-tick one (`S2_EXISTING`) and PR #23's normalised one (`STR04_NORM`), under the catalogue IDs. The final EA labels each strategy with its catalogue ID, so the names stop colliding.

## Register

| ID | Name | Documented hypothesis | Original entry / exit | Data / horizon | Documented status | Class after 13 Dec | Research (this study) | EA status (start of work) |
|---|---|---|---|---|---|---|---|---|
| STR-01 | Tick momentum continuation | A directional tick impulse persists long enough to cover costs | 20-change displacement ≥ 10 ticks, persistence ≥ 0.65 (historical: ATR stops, 10-min hold). Current EA: tick stops 10/100, trail 12/8, 60 s max | Bid/ask ticks; seconds | V1 baseline; "not production-approved" | **Approved** (baseline) | `S1_EXISTING` + `MOM_VOL` variants | Implemented (`STR1`) |
| STR-02 | Session-conditioned intraday momentum | Session-scale intraday momentum | Closed M1 bars, session windows | Minutes to session | Overlay research; implemented in PR #19 | **Retired** in favour of the tick pullback (owner rejected M1/session) | Not a seconds strategy; not re-tested | Replaced by the micro-pullback `STR2` |
| STR-03 | Volatility compression → expansion breakout | Breakout after compression continues | Compression measure, breakout level, confirmation, invalidation (not numerically specified) | Ticks; seconds–minutes | Research-only | **Approved for research + implementation** (owner, 13 Dec) | New family `STR03_BRK` (spec reconstructed; see amendment) | **MQL5 module `TSM_Str03`** (D13), OFF by default; setups match the research code |
| STR-04 | Micro-pullback continuation | Re-acceleration after a shallow retracement in an impulse | Impulse → bounded retracement → pivot break (PR #23 spec) | Ticks; seconds | Research-only; ablation vs STR-01 required | **Approved for research + implementation** | `S2_EXISTING` (absolute) + `PULLBACK_VOL` + `STR04_NORM` (PR #23 port) | Implemented as `STR2` (absolute variant); **normalized variant as MQL5 module `TSM_Str04`** (D13), OFF by default |
| STR-05 | Post-shock mean reversion / snapback | A transient liquidity shock partly reverts | Shock + regime gate; block news, wide spreads, strong trends (not numerically specified) | Ticks; seconds | Research-only; hard regime gate | **Approved for research + implementation** | `MR_VOL` + new `STR05_SNAP` (stall-confirmed, spread/trend gated) | **MQL5 module `TSM_Str05`** (D13), OFF by default |
| STR-06 | Signed tick-direction imbalance proxy | Imbalance of up and down quote changes predicts direction | Count of signed mid changes over a window | Ticks; seconds | "Feature experiment only" | **Experimental** | New family `STR06_IMB` (tested as a standalone signal so it can be classified) | Not implemented |
| STR-07 | True order-flow imbalance | LOB order-flow predicts returns | Needs queue/depth/order events | LOB | Blocked: data unavailable | **Blocked** (MT5 retail FX/CFD quotes have no order book) | Not testable | No |
| STR-08 | Participant FX order-flow | Customer flow is informative | Needs participant flow data | — | Not implementable | **Blocked** (data) | Not testable | No |
| STR-09 | Cointegration pairs | Mean-reverting spread | Two-leg; pair not chosen | Minutes–days | Later research; no pair approved | **Proposed / deferred** (EURUSD–XAUUSD is not an established cointegrated pair; not seconds-horizon) | Not tested | No |
| STR-10 | Market making / spread capture | Earn the spread | Passive quotes, queue priority | Sub-second | Not suitable for V1 | **Rejected** (retail CFD has no queue or rebates) | Not tested | No |
| STR-11 | Latency / stale-price arbitrage | Exploit feed latency | — | — | **No-go** | **Rejected** (broker terms) | Not tested | Never |
| STR-12 | Grid / martingale / recovery | — | — | — | **No-go** | **Rejected** (tail risk) | Not tested | Never |
| STR-13 | FX time-of-day seasonality | Local-session EUR/USD bias (Breedon & Ranaldo) | Pre-registered time windows | Hours | Research overlay, EURUSD first | **Experimental** (overlay, not seconds-horizon) | `STR13_TOD` diagnostic: does a train-period hour-of-day sign persist out of sample? | No |
| STR-14 | Adaptive rule discovery (GP) | Evolved rules beat baselines | Offline grammar search | 1-minute | Offline research only | **Experimental** (offline only; not a fixed EA strategy) | Not run: needs a separate experiment registry and nested walk-forward. Blocked by scope | No |
| STR-15 | Bayesian model averaging | Combining screened rules adds value | Meta-model over validated rules | — | "Follows, not precedes, validated candidates" | **Experimental** (meta-model) | Only meaningful if ≥ 2 candidates validate | No |
| STR-16 | WayGrowLite-derived Envelope-extension reversal | Extension beyond a short Envelope is followed by a tradable retracement | Bid beyond the Envelope band + current-bar range > Filter → trailing Buy Stop / Sell Stop at Ask+Limit / Bid−Limit; SL; trailing stop Distance; no TP | Chart bars (shift-0) + ticks; seconds | Research-only; "separate, disabled-by-default module"; modified-EX4 logic unresolved | **Approved for research + implementation** (owner, 13 Dec) | New family `STR16_ENV`: public-reference logic, hardened (pending expiry, spread revalidation), M1 | **MQL5 module `TSM_Str16`** with full pending stop-order lifecycle (D14), OFF by default; ENV or LWMA bands, M1/M5 |

## What remains unknowable from the records

- **STR-03 and STR-05:** the documents give the concept and the gates, not numeric rules. The study uses a minimal, explicitly labelled reconstruction (amendment A1). The original approval did not include these rules.
- **STR-16, update 13 December 2026, 23:08 UTC.** The owner supplied the modified EX4 as `HFT_2.ex4`.
  - **File:** 50,344 bytes; sha256 `f29de31b2c68c0d5cb2c44c7878ddbcb63e54a09f845faaf0147f4ab05237cdf`.
  - **What can be read:** only the UTF-16 header, "Copyright 2013 waygrow. Modified by Invisible Trader / http://www.waygrow.com". This confirms that it is the modified WayGrowLite variant.
  - **What cannot be read:** the format is MT4 EX4 (`EX-` magic, header field 0x0641). The body is encrypted or compressed, with 7.997 bits/byte of entropy. No input names, defaults or logic can be recovered statically. It was not decompiled: the code is third-party and protected, and decompiling it would circumvent that protection.
  - **Platform:** it is an MT4 binary and cannot run on the MT5 target.
  - **How parity could be established:** only with (a) the `.mq4` source, (b) its Inputs tab or `.set` file, or (c) black-box MT4 Strategy Tester runs compared with the study's model on the same bars. The binary is not committed to the repository.
- **STR-16 `.set` file (owner, 13 Dec, ~23:15 UTC).** `Bam_SingleuserLicence.set` gives:
  - **Parameters:** Filter 15, SL 5, Limit 2, Distance 2, MAPeriod 3, MAMethod 3 (LWMA), TrailingStop 1, spread gate 19000 (off), FixedLots 200 with UseMM=false, and a 24-hour time filter.
  - **No Envelope inputs.** The `.set` has no Envelope inputs, which suggests the modified EA trades LWMA(3) LOW/HIGH bands instead of Envelopes. This is a hypothesis, tested as `STR16_MA` (PREREGISTRATION amendment A2) alongside the Envelope reading (`STR16_ENV`).
  - **Lot size.** Under v1.2's lot formula, FixedLots=200 means 0.01 lot on EURUSD but **2.0 lots on XAUUSD**. TickScalper does not adopt this. It uses its own per-trade risk limit: 2% by default, editable (decision D7).
  - **Timeframe (owner, 14 Dec):** M1 is the production timeframe; M5 is an acceptable alternative. `STR16_MA` tests both.
- **STR-16 (earlier):** the owner's modified EX4 and its full input screen were unavailable. Its Envelope period and deviation, the meaning of `TrailingStop=1`, and the chart timeframe are unknown. The study implements the **public WayGrowLite v1.2 reference logic** on M1, with hardened pending-order controls, and labels it that way. Parity with the modified EX4 is **not** claimed.

## Study results (14 December 2026)

Full tables: `research/hft_study/RESULTS.md`. Label: historical-data backtest.

| ID | Family | EURUSD test net/trade (n) | XAUUSD test net/trade (n) | Verdict | EA status |
|---|---|---|---|---|---|
| STR-01 | S1_EXISTING | −8.53 (365) | not selected (≤4 train trades) | Fail | DEMO test strategy only; entries OFF by default |
| STR-02 | S2_EXISTING | −7.85 (85) | not selected (≤1 train trade) | Fail | DEMO test strategy only; entries OFF by default |
| STR-03 | STR03_BRK | −8.95 (2,167) | −47.13 (201) | Fail | Not registered |
| STR-04 | STR04_NORM | not selected (≤1 train trade) | −48.99 (260) | Fail | Not registered |
| STR-05 | STR05_SNAP | −7.66 (94) | −49.08 (355) | Fail | Not registered |
| STR-06 | STR06_IMB | −8.93 (3,729) | −50.07 (386) | Fail | Not registered |
| STR-13 | time-of-day (diagnostic) | no slot met threshold | sign unstable across splits | Not eligible | Not registered |
| STR-16 | STR16_ENV | −8.48 (40) | −50.72 (269,825; stop inside spread) | Fail | Not registered |
| STR-16 | STR16_MA (owner HFT_2 set, M1/M5) | −9.21 (8,689) | −50.52 (92,202; stop inside spread) | Fail | Not registered |

Units are trade ticks (EUR 0.00001, XAU 0.01) after spread and a 6-tick commission. Primary run (Dukascopy spreads) shown.

**A3 scenario (Tickmill typical spreads, RESULTS.md §3b):** no pass either. The closest are:
- XAUUSD STR-04: −3.04 ticks per trade, n=383, CI [−10.8, +3.3], PF 0.95, walk-forward 0/4.
- XAUUSD STR-16 ENV: −4.59, PF 0.79, walk-forward 1/4.

These are the only candidates worth a fresh-data study. EURUSD stays −5.3 to −7.1 for every family.

## Session study results (amendment A4, 14 December 2026)

Historical-data backtest only. Full report: `research/hft_study/RESULTS_SESSIONS.md`.
- **Data:** fresh Dukascopy ticks, EURUSD and XAUUSD.
- **Periods:** DEV (Mar–Apr), VAL (Jun), TEST (Aug–Dec).
- **Sessions:** Tokyo, London open, overlap, NY open, NY 11–14.
- **Cohort:** Tue–Thu primary.

| Result | Count |
|---|---|
| Strategy × session × symbol PASS | **0** |
| FAIL on TEST | 3 (XAUUSD STR-05 in overlap, NY open, NY 11–14) |
| INCONCLUSIVE | 1 (XAUUSD STR-04, London open: TEST −2.0 ticks/trade, 84 trades) |
| Did not pass the DEV/VAL gate | 66 |
| STR-06, experimental only | 10 |
| Consistently profitable half-hour windows (A4.10) | **0 of 609** |

- **Hypothesis only, not evidence:** XAUUSD STR-04, 08:30–09:30 London, was positive in all three periods. Below the 30-trade minimum in VAL and TEST.
- **Status of every module:** stays OFF by default, with no evidence-based session preset (D15).
