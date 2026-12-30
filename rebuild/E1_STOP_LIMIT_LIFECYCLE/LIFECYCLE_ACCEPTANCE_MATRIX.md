# E1 Stop-Limit lifecycle — acceptance matrix

Status per evidence level. **Only performed checks are marked done.** Nothing in this matrix is a Tickmill broker result unless the column says so and an owner log is referenced.

Legend: ✅ done in this build · ⏳ requires the owner's MT5 terminal / Tickmill DEMO · — not applicable

| # | Scenario | Source policy | Python model | Native compile | MT5 terminal observation | Broker OrderCheck | Broker placement | Activation / fill | Cancel / expiry | Restart recovery (real) |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | OrderCheck rejection, no send | ✅ | ✅ | ✅ | ⏳ | ⏳ | — | — | — | — |
| 2 | OrderSend definitive rejection | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | — | — | — |
| 3 | OrderSend timeout / unknown | ✅ | ✅ | ✅ | ⏳ (not safely inducible) | — | ⏳ | — | — | ⏳ |
| 4 | Acknowledgement is not a fill | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | — | — | — |
| 5 | Pending order remains active | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | — | — | — |
| 6 | Activation keeps the same ticket | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ | — | — |
| 7 | Full fill → protected position | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ | — | — |
| 8 | Partial fill: HALT, full reservation, no auto-cancel | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ (not inducible at 0.01 lot) | — | — |
| 9 | Partial fill → one operator remainder cancel | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ | ⏳ | — |
| 10 | Duplicate cancel refused | ✅ | ✅ | ✅ | ⏳ | — | — | — | ⏳ | — |
| 11 | Cancel ACK without terminal proof | ✅ | ✅ | ✅ | ⏳ | — | — | — | ⏳ | — |
| 12 | Expiry without fill | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | — | ⏳ | — |
| 13 | Terminal no-fill proof | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | — | ⏳ | — |
| 14 | Restart while PREPARED (local terminal kill, pre-send path only, on `0389b5e`; no broker) | ✅ | ✅ | ✅ | ⏳ | — | — | — | — | ⏳ |
| 15 | Restart while SENDING (D3) | ✅ | ✅ | ✅ | ⏳ (not safely inducible) | — | — | — | — | ⏳ |
| 16 | Restart while SUBMITTED / WORKING | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | — | — | ⏳ |
| 17 | Restart after activation | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ | — | ⏳ |
| 18 | Restart after partial fill | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ | — | ⏳ |
| 19 | Restart during cancellation | ✅ | ✅ | ✅ | ⏳ | — | — | — | ⏳ | ⏳ |
| 20 | Corrupt / torn journal record (unterminated and NUL-filled files were accepted before D9–D11 were fixed; see P1–P3) | ✅ | ✅ | ✅ | ⏳ (copy of journal only) | — | — | — | — | — |
| 21 | Duplicate / out-of-order history | ✅ | ✅ | ✅ | ⏳ | — | — | ⏳ | — | — |
| 22 | Conflicting position identity | ✅ | ✅ | ✅ | — (not inducible) | — | — | — | — | — |
| 23 | Unexpected manual account activity | ✅ | ✅ | ✅ | ⏳ | — | — | — | — | — |
| 24 | Lock contention (bounded retry, D6) | ✅ | ✅ | ✅ | ⏳ | — | — | — | — | — |
| 25 | Failed reservation release | ✅ | ✅ | ✅ | — (not inducible) | — | — | — | — | — |
| 26 | Failed journal append | ✅ | ✅ | ✅ | — (not inducible) | — | — | — | — | — |
| 27 | Persistent HALT blocks, never auto-clears (D16: see P7 and L22) | ✅ | ✅ | ✅ | ⏳ | — | — | — | — | ⏳ |
| 28 | Repeated reconciliation is idempotent | ✅ | ✅ | ✅ | ⏳ | — | — | — | — | — |
| D2 | PROTECTED → server SL/TP close → release | ✅ | ✅ | ✅ | ⏳ | — | ⏳ | ⏳ | — | ⏳ |
| D7 | Second harness instance refused | ✅ | — | ✅ | ⏳ | — | — | — | — | — |

### Durable release protocol (PR #34 corrective commit): native offline fault injection

Column meaning: "Native offline" = the real MQL5 code executed in an MT5 terminal with no account and injected persistence faults. This is simulated evidence, not broker evidence.

| # | Scenario | Source policy | Native offline (fault injection) | Broker (DEMO) |
|---|---|---|---|---|
| R1 | Restart after governor release, before journal completion | ✅ | ✅ T02 | — (not inducible) |
| R2 | Journal short write / write failure | ✅ | ✅ T02 T03 T12 | — |
| R3 | Ledger short write / write failure | ✅ | ✅ T04 T05 | — |
| R4 | Duplicate release requests | ✅ | ✅ T06 | ⏳ T13 |
| R5 | Corrupt / conflicting release records | ✅ | ✅ T07 T08 | — |
| R6 | Lock acquisition failure / real contention | ✅ | ✅ T09 T10 | ⏳ T11 |
| R7 | Recovery with unresolved vs completed release | ✅ | ✅ T01 T11 T12 | ⏳ T13 |
| R8 | Ledger timestamp written as integer epoch (defect §1a) | ✅ | ✅ T01–T12 (all read back) | ⏳ T12 T13 |
| R9 | Ticket-less recovery with altered comment fails closed | ✅ | — (needs history) | ⏳ T14 |
| R10 | Instance lock / account isolation | ✅ | ✅ T13 | ⏳ T2 |

These cases run in CI since `0389b5e`: 17 cases, 72 of 72 assertions, build 6416, run 52551423968.

### Persistence integrity (D9–D14, D16–D19): native offline

Same meaning of "native offline" as above. "Process kill" = the terminal process was killed with SIGKILL and a new terminal checked the files; local Wine only.

| # | Scenario | Source policy | Native offline | Process kill | Broker (DEMO) |
|---|---|---|---|---|---|
| P1 | D9 cut-off final record | ✅ | ✅ 18 | — | — |
| P2 | D10 shortened identifiers | — | ✅ 5 | — | — |
| P3 | D11 NUL and non-text bytes | ✅ | ✅ 17 | — | — |
| P4 | D12 missing or empty history | ✅ | ✅ 16 | — | ⏳ OWNER-T12 |
| P5 | D13 ledger and journal disagree | ✅ | ✅ 21 | — | ⏳ OWNER-T1 |
| P6 | D14 time moves backwards | ✅ | ✅ 12 | — | — |
| P7 | D16 failed HALT writes. Stop before storage works again: L22 | ✅ | ✅ 24 | — | — |
| P8 | D17 operator clear, including a HALT raised during it | ✅ | ✅ 65 | ✅ 7 stages; two terminals ✅ 4 stages | — |
| P9 | D18 orphaned reservation | ✅ | ✅ 5 | — | — |
| P10 | D19 no implicit policy binding | ✅ | ✅ 5 | — | — |
| P11 | Setup script refusals, commit, interruption | ✅ | ✅ 31 | ✅ 11 stages | ⏳ setup step |
| P12 | Audit record validation | — | ✅ 12 | — | ⏳ OWNER-T1 |
| P13 | Invalid leg refused before any reservation | ✅ | ✅ 3 | — | ⏳ OWNER-T3 |

### Lifecycle code on a simulated broker: native offline

The real submit, cancel, close and reconcile code runs in the MQL5 runtime. **Every broker answer is simulated**, so nothing here is broker evidence.

| # | Scenario | Assertions | Broker (DEMO) |
|---|---|---|---|
| L01 | Accept, activate, fill, server close | 8 | ⏳ |
| L02 | Rejection, failed check | 3 | ⏳ |
| L03 | Ambiguous answer | 5 | not inducible |
| L04 | Partial fill | 4 | ⏳ OWNER-T10 |
| L05 | Cancel, expiry | 6 | ⏳ OWNER-T5 |
| L06 | Filled and closed while the program was away | 2 | ⏳ |
| L07 | HALT at each point of a Stop-Limit submission | 27 (two terminals ✅ 2 stages) | — |
| L08 | HALT at each point of a market submission | 21 | — |
| L09 | Submission gate rules | 12 | — |
| L10 | Program stops during submission | 4 | — |
| L11 | Market entry and close | 7 | ⏳ |
| L12 | Simulation replaced every trade call | 1 | — |
| L13 | Order sent, then all evidence after `PREPARED` lost | 14 | not inducible |
| L14 | Repeated recovery, second order | 6 | not inducible |
| L15 | Missing or malformed ledger or journal | 5 | not inducible |
| L16 | HALT cannot be stored | 4 | not inducible |

Failed flush is **not testable**, because MQL5 `FileFlush` returns no status.

**Compatibility evidence only.** The four owner-run v1.103 Stop-Limit `OrderCheck` successes (EURUSD/XAUUSD × Buy/Sell, Tickmill DEMO, 2026-12-16) show that the broker accepts the request shape. They do **not** prove placement, activation, fill, cancellation, expiry or restart recovery.

### Corrections before a DEMO test (L17–L22, E1): native, simulated broker

"Before" = assertions that fail when the same test runs on the code of PR #36 (`bc5a827`).

| # | Scenario | Before | Now | Broker (DEMO) |
|---|---|---|---|---|
| C1 | L17 Daily loss with deposits, withdrawals, rebates, fees, swap | 18 of 29 fail | ✅ 29 | ⏳ entry types unverified |
| C2 | L18 Unknown entry types, day boundary, restart, late or missing history | 11 of 15 fail | ✅ 15 | — |
| C3 | L19 Ended or active order with unexplained volume | 15 of 19 fail | ✅ 19 | ⏳ OWNER-T5 T6 |
| C4 | L20 Lifetime limit, invalid expiry, order active after expiry | 6 of 12 fail | ✅ 12 | ⏳ OWNER-T5 |
| C5 | L21 Both record files lost or rolled back. Rollback and replacement added in the next table | 0 of 6 fail | ✅ see G1 | — |
| C6 | L22 Daily-loss HALT not stored. Restart added in the next table | 3 of 3 fail | ✅ see G2 | — |
| C7 | E1 Lifetime helper, market entry off in a normal build | not applicable | ✅ 4 | — |

### Risk cap, run register, witnesses, broker gate (harness 1.005): native, simulated broker

PR #37 has none of these controls. Its own tests L16, L19, L21 and L22 recorded the old behaviour as known gaps. To show that the new tests depend on the new code, each control was removed from a copy and L21 to L28 were run again; the unchanged copy passed. G4 and G6 were repeated on 2026-12-30 after the rules changed (123 of 123 in the unchanged copy); the other numbers are from the run before that.

| # | Scenario | Assertions | Control removed: what fails | Broker (DEMO) |
|---|---|---|---|---|
| G1 | L21 Records emptied, replaced, put back; witness missing or damaged; other terminal | ✅ 21 | Witness check: 4 | ⏳ OWNER-T15 |
| G2 | L22 HALT cannot be stored, then restart | ✅ 4 | Retirement: 1 | not inducible |
| G3 | L23 One account, one run | ✅ 15 | Run check: 5, including 2 in L22 | ⏳ OWNER-T9 |
| G4 | L24 Percentage per trade without upper limit; starting equity and losses cannot be reset | ✅ 18 | Percentage: 9. Reset check: 2. With a 20% input limit put back: 3 | ⏳ OWNER-T3 |
| G5 | L25 Loss cap reached, what counts, who may close | ✅ 13 | Cap: 30 over L25 to L27 | ⏳ OWNER-T16 |
| G6 | L26 One closing request per position: refused, partial, no answer, late fill; HALT, reservation, no new order; manual close | ✅ 32 (27 before 1.006) | With repeating put back: 18 of the 31 checks reached (1.006). Without the notice: 5 (1.005) | mostly not inducible |
| G7 | L27 Cap with failed writes, lost files, missing history, other senders, two charts | ✅ 13 | Foreign-trade check: 2 | — |
| G8 | L28 Broker gate refuses 11 kinds of request | ✅ 11 | Gate: the run aborts, because a forbidden close reaches the simulated broker | — |

### The harness itself (harness 1.007): native, simulated broker

The harness file is included unchanged. Trade functions, dialogs, alerts, timer and clock are replaced. "Before" = checks that fail when the same test runs on harness 1.006; 16 do: in H01 2, H03 2, H04 1, H06 3, H07 1, H08 5, H09 1, H11 1.

| # | Scenario | Assertions | Broker (DEMO) |
|---|---|---|---|
| H1 | H01 Start refused: account, connection, second instance, damaged files, interval, and the alert for each | ✅ 26 | ⏳ OWNER-T1 T2 T2b |
| H2 | H02 `OBSERVE_ONLY` sends nothing | ✅ 6 | ⏳ OWNER-T1 |
| H3 | H03 Every missing or wrong input refuses the submit before a reservation | ✅ 21 | ⏳ OWNER-T3 |
| H4 | H04 One submit, then every later start in the same program life | ✅ 11 | ⏳ OWNER-T4 T9 |
| H5 | H05 Loss cap: with and without permission, one request, manual steps | ✅ 12 | ⏳ OWNER-T16 |
| H6 | H06 Connection lost and back | ✅ 4 | ⏳ OWNER-T2b |
| H7 | H07 `PROTECT_CHART` | ✅ 7 | ⏳ OWNER-T2b T9 |
| H8 | H08 Cancel: wrong input, No, one request, no repeat, overdue order | ✅ 18 | ⏳ OWNER-T6 |
| H9 | H09 `RECONCILE_CLOSED_POSITION` | ✅ 17 | ⏳ OWNER-T17 |
| H10 | H10 Preflight | ✅ 4 | ⏳ OWNER-T3 |
| H11 | H11 HALT and records reported at start | ✅ 8 | ⏳ OWNER-T1 T12 |
| H12 | H12 Simulation replaced every trade call | ✅ 1 | — |

**Controls removed one at a time** from a copy of the harness; the unchanged copy passes.

| Removed | Fails |
|---|---|
| Every start may act (the skipped action) | 2 |
| No submit with 0 deviation | 1 |
| Alert when protection is interrupted | 3 |
| Alerts for no connection and a pending order | 3 |
| Cancel of an overdue order | 2 |
| Enter means No | 4 |
| Right to close is not carried over | 1 |
| Yes needed to submit | 3 |
| Yes needed to cancel | 2 |
| Yes needed to reconcile | 2 |
| DEMO account check at start | 3 |
| Exposure check after the dialog | 1 |
| Close at the cap only with permission | 3 |
| Test approval | 2 |
| Yes needed to protect | 1 |

### Close by hand and late fills (harness 1.006): native, simulated broker

| # | Scenario | Assertions | Broker (DEMO) |
|---|---|---|---|
| G9 | L29 Owner reconciles a close by hand: evidence, confirmation, reason, refusal, interruption between the steps, restart, 16 kinds of incomplete or contradictory evidence | ✅ 56 | ⏳ OWNER-T17 |
| G10 | L30 Late fill: open, closed again unseen, after the release, new position number, delayed or empty history, position hidden and shown again, failed write, restart | ✅ 33 | ⏳ OWNER-T18, not inducible |

**The original failures.** Seven checks of the wanted behaviour were run on the unchanged code of `be10853`. All seven fail there:

| Situation on `be10853` | What happened |
|---|---|
| Closed by hand | Reservation held for good, no way to settle it |
| Close refused by the server | Shown with the same text as a partial close |
| Late fill, still open | Shown, but not recorded |
| Late fill, closed again | No sign of it |
| The same, next reconciliation | **Reservation released without review** |
| Late fill under a new position number | **A second closing request** |
| Finished position shows volume again | No HALT |

**Controls removed one at a time**, L26, L29 and L30 run on each copy. The unchanged copy passes 122 of 122.

| Removed | Fails |
|---|---|
| Tracking of closed positions | 14 |
| HALT when a late fill is found | 8 |
| Recognising a late fill by its order | 3 |
| HALT when a finished position returns | 3 |
| Late fill blocks the automatic release | 2 |
| Late fill blocks clearing HALT | 2 |
| Text of a refused close | 1 |
| Volume never counted down when history is empty | 1 |
| Evidence must equal what was confirmed | 8 |
| Decision stored before the release | 2 |
| Result of storing the decision is checked | 1 |
| Volume in equals volume out | 2 |
| Kind of exit | 2 |
| 60 seconds after the last deal | 1 |

**Not executed anywhere:** the harness's own dialogs, alerts and timer, and the action `RECONCILE_CLOSED_POSITION` as a whole; the functions it calls are tested. They are compiled and checked by source tests only. OWNER-T1, T3, T16 and T17 cover them.
