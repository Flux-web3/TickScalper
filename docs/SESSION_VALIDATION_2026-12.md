# Session validation (December 2026)

**Status:** A4 complete. A5 (three exclusive sessions) is pre-registered and in progress.
**Evidence level:** historical-data backtest only. **Not broker execution. Not profitability.**

**Runtime scope note (15 Dec 2026):** the owner DEMO EA no longer applies session windows, weekday filters or scheduled-news blackouts to entry decisions. The studies below remain historical research evidence; they do not impose live EA trading-hour restrictions.

## 1. Cost model and unit conversion (Tickmill Raw)

| | EURUSD | XAUUSD |
|---|---|---|
| Contract | 100,000 EUR | 100 oz |
| Tick size used | 0.00001 | 0.01 |
| Tick value per 1.00 lot | 100,000 × 0.00001 = **1 USD** | 100 × 0.01 = **1 USD** |
| Commission (round turn, per lot) | 6 USD (3 per side, Tickmill Raw, D9) | same |
| Commission in ticks | 6 USD ÷ 1 USD/tick = **6 ticks** | **6 ticks** |
| Spread | Dukascopy quote spread (BASELINE); ×1.5 + 1 tick slip (STRESS); Tickmill typical (FAVOURABLE, A3) | same |

The tick value assumes a USD account. For EURUSD, 1 tick = 1 USD per lot only when the quote currency is USD, which it is. The broker's actual commission and tick value must be confirmed on the DEMO account (see DEMO_EXECUTION_VALIDATION.md §3).

## 2. A4: five-window study (complete, 14 Dec 2026)

Full report: `research/hft_study/RESULTS_SESSIONS.md`. Raw output: `research/hft_study/results_a4/`.

**Design**
- Windows: Tokyo 09–12, London 08–11, LDN/NY overlap, NY 08–11, NY 11–14, all in local time.
- Data: Dukascopy ticks; 1,440 of 1,440 hours present per symbol (manifest with sha256).
- Periods: DEV 2 Mar–24 Apr, VAL 1–26 Jun, TEST 3 Aug–11 Dec 2026.
- Cohort: Tue–Thu primary.

**Results**
- 0 PASS, 3 FAIL, 1 INCONCLUSIVE (XAU STR-04, London open), 66 not forwarded, 10 experimental (STR-06).
- 0 of 609 half-hour windows were consistent, meaning net > 0 in DEV, VAL and TEST with at least 30 trades in each.
- EURUSD net ≈ −(spread + commission) everywhere. XAUUSD net −8 to −30 ticks per trade.
- Hypothesis only: XAU STR-04 at 08:30–09:30 London, with too few trades in VAL and TEST.

**Limitation:** windows overlap, so NY open and the overlap share trades. A5 fixes this.

## 3. A5: three mutually exclusive sessions (pre-registered 14 Dec 2026)

See `research/hft_study/PREREGISTRATION.md` §A5 for the frozen rules. Results are appended below as each part completes.
