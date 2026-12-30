# Release notes — E1 Stop-Limit lifecycle / DEMO harness

## Strategy signal gate and Stop-Limit evaluation (2026-12-30), harness still 1.007
No broker test has been performed. **The harness, setup and all order code are unchanged.** No program uses the new parts and no strategy exists.

- **New:** `STR1_StrategySignal.mqh`, what a strategy may hand over and the checks before the governor sees it. Python reference with the same answers in 387 cases; native suite with 29 assertions, added to CI.
- **New:** `model/stop_limit_evaluation.py`, what Stop-Limit orders would have done on recorded quotes.
- **Measured:** the entry alone earns nothing after costs (`stop_limit_entry_study/RESULTS.md`).
- **Owner tests:** all deferred, none run.

## Harness 1.007, gaps found by running the harness itself (2026-12-30), on top of 1.006
Development build. No broker test has been performed.

- **New test:** the harness file itself runs on the simulated broker (`STR1_HarnessActions_FaultInjectionTests.mq5`, 135 assertions). Until now only the parts below it were executed.
- **Fixed: actions skipped without a word.** After a chart-period change, a chosen cancel, reconciliation, preflight or protection was ignored. A second order was and stays impossible.
- **Fixed: silence when the cap is not watched.** Alerts now say so when the connection or the account is lost, and when a start is refused without connection or with a pending order open.
- **Fixed: overdue order.** The reconciliation asked for an operator cancel that the cancel action refused. One confirmed cancel is now possible in that state only.
- **Stricter:** no submit with a closing deviation of 0 points. Enter means No in every dialog.
- **Clearer dialogs:** the volume is a maximum; the allowed closing price difference is shown.
- **New documents:** `REQUIREMENTS_MATRIX.md`, `DEMO_ACCEPTANCE_PROGRAMME.md`, `STRATEGY_INTEGRATION_SPEC.md`.
- **Unchanged:** governor, adapter, protection, journal, registers and all file formats; 2% default, 20% cap, 0.01 lot; one closing request, never repeated; HALT is never cleared.

## Harness 1.006, close by hand and late fills (2026-12-30), on top of 1.005
Development build. No broker test has been performed. Rules: `OPERATING_SAFETY.md` section 7.

- **New: owner reconciliation.** Until now a position closed by hand kept its reservation for good. `RECONCILE_CLOSED_POSITION` releases it if the broker's evidence is complete and the owner confirms it. Decision, evidence, reason and time are stored before the release. Refusals are stored too. It sends nothing and never clears HALT.
- **The automatic recovery still refuses a close by hand.** It is also stricter now: the volume in the history must equal the fill in the journal, and a position with a late fill is always left to the owner.
- **New: late fills and reopened positions are recorded**, with HALT and an alert. Before, they were only shown as "not complete" while open, and left no trace once closed. Nothing is closed automatically.
- **A late fill under a new position number is not closed any more.** Before, it got a closing request of its own.
- **A refused close and an unanswered one have different texts**, also after a restart (`CLOSE_REFUSED…`, `CLOSE_OUTCOME_UNCERTAIN…`). Each comes with its manual step.
- **An operator clear of HALT is also refused** while a late fill is not reconciled, or if the chart register is damaged.
- **Unchanged:** one closing request per position, 2% default without upper limit, 20% cap, formats of ledger and journal. The chart register, new in 1.005, has two new kinds of line; 1.005 does not read a file that contains them and then takes no new order.

## Harness 1.005, risk cap, one run per account, one way to the broker (2026-12-30), based on PR #37
Development build. No broker test has been performed. Rules, limits and remaining gaps: `OPERATING_SAFETY.md`.

- **New: risk per chart.** `InpRiskPerTradePercent` (default 2) limits each trade; at 20% loss of the starting equity the chart's positions are closed and HALT is stored. New input `InpChartRiskId`, new action `PROTECT_CHART`. The percentage has no upper limit in the input; the cap still limits every trade.
- **One closing request per position.** It is never repeated. What stays open is reported every minute; procedure: `OPERATING_SAFETY.md` section 7.
- **New: one account, one run.** A restart can no longer place an order. This also closes D16 for new orders.
- **New: witness files** show that records were emptied, replaced or put back, including both together.
- **New: one place that sends.** Only a protected Stop-Limit order, an order removal and a full close pass. **E0 is retired** (1.001) and cannot send. The unused strategy close is refused in normal builds.
- **New: trades of other programs or people raise HALT.**
- **Behaviour changes to expect:** a fresh DEMO account for every submitting start; setup in the same terminal folder; accounts set up earlier can be read, reconciled and cancelled but take no new order; changing the chart period ends the run and the permission to close.
- **Not solved:** both folders put back together, power loss (untested), incomplete broker history, closing while the program is not running.
- **Unchanged:** formats of ledger, journal, policy and audit files, currency limits, 0.01 lot, D1, `OBSERVE_ONLY` default, no automatic retry of entries or closes, the v1.1.5 XAUUSD HALT, STR-01/02 not connected.

## Harness 1.004, corrections before a DEMO test (2026-12-30), based on PR #36
Development build. No broker test has been performed. Reasons, limits and open gaps: `OPERATING_SAFETY.md`.

- **Daily loss counts trading, not cash movements.** Deposits, withdrawals, credit and bonus are ignored. Fees count, credits outside a trade do not. An unknown entry type refuses and raises HALT.
- **No release while volume is unexplained.** An ended order must account for its whole volume, otherwise the reservation stays and HALT is raised.
- **A pending order may live 300 seconds at most.** Still active 60 seconds after expiry: HALT, operator cancel.
- **Market entry is off at compile time.** It had no caller.
- **Behaviour change to expect:** if Tickmill shows no remaining volume for a cancelled or expired order, each one will HALT.
- **Not fixed:** D16, loss of both record files, incomplete broker history.
- **Unchanged:** file formats, risk limits, D1, `OBSERVE_ONLY` default, the v1.1.5 XAUUSD HALT, STR-01/02 not connected.

## Harness 1.003, persistence integrity (2026-12-29), stacked on PR #34
Development build. Draft. No broker test has been performed.

- **D9–D19 fixed, except one part of D16.** If every HALT write fails and the terminal stops before storage works again, the next start cannot know. Design for owner decision: `SESSION_LIFECYCLE_DESIGN.md`. Details, error classes and limits: `PERSISTENCE_INTEGRITY.md`. File formats are unchanged.
- **New owner tool:** `STR1_PolicyBinding_Setup.mq5` makes the first policy binding from owner-typed values and leaves an audit record. The governor no longer creates one.
- **New harness action:** `STR1_DEMO_PREFLIGHT_ONLY` checks prices, policy and files without a reservation, journal record or broker call.
- **New gate for submits:** `InpArmedTestCase` and `InpArmedTestApproval`.
- **HALT raised during an operator clear is kept.** The clear renames and compares the markers, and gives up if anything newer exists. Raises append and retry.
- **HALT checked again directly before every entry `OrderSend`**, with the account lock held until the call returns. A refusal sends nothing and releases the reservation. A HALT that arrives after that last look does not stop the request.
- **`halt_sources` in the harness log** shows where a HALT is stored.
- **New offline test** of the real submit, cancel, close and reconcile code against a simulated broker. Simulated answers are not broker evidence.
- **Behaviour change:** an account that has history but no audit record can still be read, reconciled and cancelled, but cannot take new exposure.
- **Open in the release below:** D9–D19 are all present in harness 1.002.
- **Unchanged:** risk limits and their meaning, D1, `OBSERVE_ONLY` default, the v1.1.5 XAUUSD HALT, STR-01/02 not connected.

## PR #34 corrective commit: durable release protocol (2026-12-29)
Development build. Draft. No broker test has been performed.

- **R1, idempotent release** (`RESERVATION_RELEASE_PROTOCOL.md`): pre-send, terminal no-fill and flat-position releases go through `CommitReleaseThenJournal`. It reads the ledger commit state, releases only if that release is not already committed, then writes the terminal journal state. If the journal write fails, HALT is latched and the next pass completes the journal without releasing again. HALT is never cleared automatically.
  - **Exception: definitive broker rejection at send time.** This path still calls `ReleaseDefinitiveRejection` directly and then writes the journal. If that journal write fails, HALT is latched. On restart, `CommitReleaseThenJournal` completes the journal only if the ledger shows that exact release as committed and no order or position with the same symbol and magic exists. Otherwise the intent moves to the unknown-outcome path under HALT. This path therefore does not have the same guarantees as the three above.
  - **Torn journal record:** if a failed write leaves a partial line, the journal does not load, recovery refuses to run and HALT stays latched. It is not completed automatically.
- **R2, ledger timestamp defect (pre-existing since `07dd2b2`)**: governor events were written as `YYYY.MM.DD hh:mm:ss` and replay rejected them, so a ledger became unreadable after its first governor-written line (fail closed). Events are now written as an integer epoch. **Existing affected ledgers are left untouched and still refuse INIT**; see owner test OWNER-T12.
- **R3**: ledger event and HALT appends now reject short writes, matching the journal.
- **R4**: ticket-less recovery now fails closed on a same symbol/magic history order whose comment differs, where it was previously skipped silently.
- **R5**: native offline fault-injection script (72 assertions) plus 24 source-policy tests. The seam (`STR1_FAULT_INJECTION`) is defined only by that script.
- **Unchanged**: D1 operator-only remainder cancel, OBSERVE_ONLY defaults, all risk, identity and policy checks, the v1.1.5 XAUUSD HALT, STR-01/02 not connected.

## Harness 1.002, lifecycle hardening (2026-12-29), stacked on PR #32
Development build. Draft. **Not** a production release. No broker test has been performed.

- **D1:** reconciliation no longer sends broker requests. A partial-fill remainder is cancelled only through the operator-armed one-shot cancel. (This is a behaviour change from #32; owner decision requested.)
- **D2:** a protected position closed by server SL/TP now reaches verified flat-history release instead of a permanent HALT.
- **D3:** a restart in `SENDING` now recovers through `UNKNOWN_HALTED` from broker evidence. It is never resent.
- **D4:** cancellation requires an exact account/policy binding and an exact active-order identity before `TRADE_ACTION_REMOVE`.
- **D5:** a short journal write is detected and treated as not durable.
- **D6:** bounded local lock-acquisition retry for the journal and ledger (at most 5 × 20 ms). There is no broker retry.
- **D7:** one harness instance per account, enforced by an exclusive lock.
- **D8:** evidence-grade compile verdict (`tools/ci/Invoke-MetaEditorCompile.ps1`), a characterised exit code, a fresh-EX5 check, a packaged-source identity check, test results and `build-manifest.json` in the artifact.
- **Tests:** +39 deterministic lifecycle scenarios (`tests/test_lifecycle_hardening.py`, model bound to the journal source) and +17 source-policy checks (`tests/test_lifecycle_hardening_source_policy.py`).
- **Unchanged:** defaults (`OBSERVE_ONLY`, arm off, login 0, empty phrase), confirmation phrases, source gate, risk limits, policy binding, the v1.1.5 XAUUSD HALT, STR-01/02 not connected, no market/IOC fallback, no position close or modify.
