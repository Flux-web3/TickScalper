# Requirements matrix: what is done, what is open

State: harness 1.007, 2026-12-30. "Offline" = can be finished in the repository without a terminal login, a broker or the owner's hardware.

**Evidence short names.** Paths are relative to `src/TickScalper_E1E2_Core`.
LC = `MQL5/Scripts/STR1_Lifecycle_FaultInjectionTests.mq5` (L01–L30). PI = `…PersistenceIntegrity…`. RP = `…ReleaseProtocol…`. HA = `…HarnessActions…` (H01–H12). PY = `tests/`. OS = `OPERATING_SAFETY.md`. AP = `DEMO_ACCEPTANCE_PROGRAMME.md`; the owner's list in test order: `OWNER_ACCEPTANCE_CHECKLIST.md`. SI = `STRATEGY_INTEGRATION_SPEC.md`.

SG = `…StrategySignal…` (G01–G04). **All owner, broker, DEMO and power-loss tests are DEFERRED by the owner since 2026-12-30 and NOT RUN.**

CI for `19fd5fd` (1.007): runs [52747760272](https://github.com/Flux-web3/TickScalper/actions/runs/52747760272), [52747760168](https://github.com/Flux-web3/TickScalper/actions/runs/52747760168), [52747760166](https://github.com/Flux-web3/TickScalper/actions/runs/52747760166); 6 of 6 checks passed.

## 1. Done in the repository, CI-verified

All on a simulated broker or on files alone. None of it is broker evidence.

| ID | Requirement | Depends on | Accepted when | Evidence | Offline |
|---|---|---|---|---|---|
| R1 | One way to the broker: Stop-Limit, order removal, full close; DEMO only | — | Every other request refused | LC L28; PY risk_run_isolation | Done |
| R2 | 2% per trade by default, editable, no upper input limit; 0.01 lot | — | Reservation follows the strictest limit | LC L24 | Done |
| R3 | 20% cap per chart: HALT and one close | R1 | One request per position, never repeated | LC L25–L27 | Done |
| R4 | One account, one run | — | A restart cannot place an order | LC L22, L23 | Done |
| R5 | HALT persists; only an operator call can clear it, and no program here makes that call | — | HALT active after every restart tested | PI; LC L07, L16; PY persistence_integrity | Done |
| R6 | Records damaged, lost or put back are noticed | — | No new order, HALT where proven | PI; LC L15, L21, L23, L27 | Done, except both folders put back together with an empty history (OS section 6) |
| R7 | Release only with proof; no release because a position is absent | — | Volumes add up exactly | RP; LC L05, L19, L29 | Done |
| R8 | Refused, partial, unanswered, late close: owner decides | R3, R7 | HALT, reservation kept, text says what to do | LC L26, L29, L30 | Done |
| R9 | Daily loss counts trading, not deposits | — | Unknown entry types refuse and HALT | LC L17, L18 | Done |
| R10 | Order lifetime 300 s; order active after expiry is reported | — | HALT, no automatic cancel | LC L20 | Done |
| R11 | E0 and the market adapter cannot bypass the controls | R1 | Compiled out or refused | LC L11, C7; PY; Core build | Done |
| R12 | Setup binds only typed values, once | — | No default, no overwrite | PI (E cases); PY persistence_integrity | Done |

## 2. Repository gaps closed in 1.007

Found by running the harness file itself on the simulated broker. Tested locally and in CI.

| ID | Gap in 1.006 | Now | Evidence | Offline |
|---|---|---|---|---|
| N1 | After a chart-period change MT5 keeps the program's values. A CANCEL, RECONCILE, PREFLIGHT or PROTECT chosen then was skipped without a word | Every start may carry out its own action. A second order stays impossible (R4) | HA H04, H08, H09 | Done |
| N2 | Connection lost or another login: the cap was not watched and nobody was told | One alert, a log line, and a line when it works again | HA H06 | Done |
| N3 | A start refused without connection, or with a pending order open, gave no alert or missed the reason | An alert for each case | HA H01 | Done |
| N4 | A submit was possible with a deviation of 0 points: the one closing request at the cap could then be refused by any price change | Refused before a reservation; shown in preflight | HA H03, H10 | Done |
| N5 | An order still active after its expiry asked for an operator cancel, but the cancel action refused it | One confirmed cancel is possible for exactly that state | HA H08 | Done |
| N6 | Enter meant Yes in three dialogs that allow a broker request | Enter means No in all four | HA H04, H07, H08; PY harness_actions | Done |
| N7 | The dialogs did not show that the volume can be smaller, or the allowed closing price difference | Shown | HA H04, H07 | Done |

**Added after 1.007, local only, CI not yet run on it.** No order code changed; no program uses it.

| ID | Item | Evidence | Status |
|---|---|---|---|
| S-1 | Signal contract, id and gate (SI sections 2, 3, 6, 7) | SG, 29 assertions; 387 cases with the same answers in Python and MQL5; PY strategy_signal | Done, tested locally |
| S-2 | Offline evaluation of Stop-Limit entries (SI section 9) | PY stop_limit_evaluation, 15 tests | Done, tested locally |
| S-3 | What the entry costs without a strategy, for decision S3 | `stop_limit_entry_study/RESULTS.md` | Done, exploratory |

**Still open in the repository:**

| ID | Item | Depends on | Accepted when | Offline |
|---|---|---|---|---|
| O1 | Host program for a strategy (its signal gate exists, S-1) | Decisions S1 to S5 (SI) | SI sections 3, 4 and 8 | Yes, after the decisions |
| O2 | Warning when setup binds a deviation of 0 | Owner's wish; the harness already refuses to submit | Preview says so | Yes, optional |
| O3 | Release tool for a reservation without any order record (D18) | Owner decision. Today kept for ever, on purpose | New design | Yes, not recommended |
| O4 | Adding up exposure over several accounts | Owner decision S5 | — | Yes. Today a table by hand (AP section 8) |
| O5 | Rolling back both folders together with an empty history | A trusted store outside the computer | New design | Partly |

None of these blocks supervised tests T1 to T9.

## 3. Automated tests still missing

| ID | Test | Why missing | Offline |
|---|---|---|---|
| A1 | Real dialogs, alerts, timer | Test programs replace them; a person must look | No: AP T2b |
| A2 | Two terminals at once, killed terminals | Done locally (Wine), not in CI | Possible in CI, optional |
| A3 | Failed flush | `FileFlush` reports nothing | No |
| A4 | Terminal build differences: CI 5.0.0.6416, local 6410, owner's unknown | Owner's terminal updates itself | Record the build in every test |

## 4. Owner-operated terminal tests

All **not run**. Details, evidence and recovery: AP.

| ID | Depends on | Accepted when | Sends? | Offline |
|---|---|---|---|---|
| Clean terminal | — | Only the harness and setup script left, hashes match | No | No |
| T12 | Clean terminal | Files unchanged | No | No |
| Setup | Owner's 14 values, approval | `COMMITTED` | No | No |
| T1, T2, T2b, T3, T15 | Setup | As in AP | No | No |
| T4, T5, T14 | Reading tests reviewed, approval | One order, clean expiry | **Yes** | No |
| T6 | T5, approval | One removal | **Yes** | No |
| T7, T8, T9, T13 | T6, approval | Protected fill, one release, restart changes nothing | **Yes** | No |
| T17 | T8, approval | Release only after the owner's Yes | **Yes** | No |
| T11 | T13 | No change, no request | No | No |
| T10, T18 | Only if it happens | As in AP | Only by hand | No |
| T16 | Separate decision | One close, HALT | **Yes** | No |

## 5. Tickmill: unknown until seen on DEMO

The program refuses or HALTs in each case until the answer is known. No assumption is built in.

| ID | Unknown | If it differs from what we expect | Settled by |
|---|---|---|---|
| B1 | Remaining volume of an expired or cancelled order | Every expiry or cancel ends in HALT | T5, T6 |
| B2 | How long an expired order stays visible | HALT after 60 s, operator cancel | T5 |
| B3 | Order number, magic and comment after activation | HALT, or a note only (comment) | T7, T14 |
| B4 | Entry types of commission, swap, fee, rebate | Unknown type: HALT. **A fee booked as "balance" is not counted** | T7, T8, statements of later days |
| B5 | Reason and magic of a stop-loss exit | Not released automatically | T8 |
| B6 | Reason, magic and comment of a close by hand | Evidence incomplete, reservation stays | T17 |
| B7 | Position number of a late fill | Recognised by its order; HALT | T18 |
| B8 | Partial fills at 0.01 lot | HALT, reservation stays | T10 |
| B9 | Slippage of stop loss and cap close | Loss above the plan or above 20% | T8, T16, statistics |
| B10 | When history is complete after a start | Missing deals are not seen; MetaQuotes gives no sign for it | Not fully settleable. Rule: an empty history proves nothing |
| B11 | Whether very small starting balances are offered | T16 not possible | Owner, at account opening |

Evidence of actual broker execution or order lifecycle: **none**; this code has never placed an order. The only contact with Tickmill's side so far is a terminal pre-trade check: four `OrderCheck` requests of probe v1.103 were accepted (2026-12-16). That shows neither execution nor lifecycle behaviour. All lifecycle tests in this repository use a simulated broker.

## 6. Physical power loss

| ID | Item | Depends on | Accepted when | Offline |
|---|---|---|---|---|
| W1 | P0 to P3 (AP section 6) | T4 to T9; the real computer; approval; number of repetitions fixed before | After no cut is a new order possible that should not be, and HALT is never lost | No |

Process-kill tests exist and are not a substitute.

## 7. Strategy

| ID | Item | Depends on | Accepted when | Offline |
|---|---|---|---|---|
| G1 | Decisions S1 to S5 | Owner | Written down | — |
| G2 | Strategy chosen and protocol written | G1 | SI section 9, before any test | Yes |
| G3 | Research evidence | G2, data | Unseen data, costs, number of trades | Yes |
| G4 | Host and its tests | G1, G3 | SI section 8 | Yes |
| G5 | DEMO performance | G4, sections 4 and 6 | SI section 9 | No |

No strategy has been validated.

## 8. Approvals still needed

| # | For | Allows only |
|---|---|---|
| 1 | Pushing later local commits | Publishing, no merge |
| 2 | Review and merge of #25, #26, #27, #30, #31, #32, #34, #35, #36, #37, #38, in this order | Merging, no trading |
| 3 | Reading tests T12, T1, T2, T2b, T3, T15, T11 | No order |
| 4 | Setup, for each account, with the owner's values | One binding |
| 5 | Each of T4 to T9, T16, T17 | That one test |
| 6 | Each power-loss test | That one test |
| 7 | S1 to S5 and work on a host | Offline work |
| 8 | Any clearing of HALT, any change of limits, unattended DEMO, LIVE | Not requested here |

## 9. Readiness

| State | Now | Missing |
|---|---|---|
| Owner-operated DEMO acceptance | **Deferred by the owner. Not claimed.** The code and instructions are prepared; no known repository gap blocks the reading tests | For the reading tests: approvals 3 and 4 and the owner's values. Before the first order: these tests passed, the change reviewed, approval 5 |
| Unattended DEMO | **No** | All of section 4, B1 to B6, section 6, sections 7 G1 to G4, decision S1 |
| LIVE | **No** | Everything above, G5, a separate project decision. The code refuses LIVE |
