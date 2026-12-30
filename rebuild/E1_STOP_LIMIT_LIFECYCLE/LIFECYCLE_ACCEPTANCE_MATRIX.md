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
| G6 | L26 One closing request per position: refused, partial, no answer, late fill; HALT, reservation, no new order; manual close | ✅ 27 | With repeating put back: 17. Without the notice: 5 | mostly not inducible |
| G7 | L27 Cap with failed writes, lost files, missing history, other senders, two charts | ✅ 13 | Foreign-trade check: 2 | — |
| G8 | L28 Broker gate refuses 11 kinds of request | ✅ 11 | Gate: the run aborts, because a forbidden close reaches the simulated broker | — |

**Not executed anywhere:** the harness's own dialogs, alerts and timer. They are compiled and checked by source tests only. OWNER-T1, T3 and T16 cover them.
