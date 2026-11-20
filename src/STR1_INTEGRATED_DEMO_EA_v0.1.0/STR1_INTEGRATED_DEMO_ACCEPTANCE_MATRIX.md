# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Scope:** candidate-to-TradeIntent bridge, synthetic compile probe and native build packaging.  
**PR:** #18 — E3 TradeIntent Bridge, draft and unmerged.  
**Status:** source/CI build acceptance is separate from owner-terminal runtime and broker-lifecycle acceptance.

## Build acceptance

| Gate | Required evidence | Status |
|---|---|---|
| Candidate-to-intent mapping | Approved STR-01 candidate is mapped into the existing STR1_TradeIntent contract | Implemented |
| Source identity binding | Exact broker/instrument/symbol, run ID, quote sequence and signal identity | Implemented; source-policy covered |
| DEMO-only guard | Connected terminal, positive account login and ACCOUNT_TRADE_MODE_DEMO required | Implemented; source-policy covered |
| Model/risk approval gates | Parameter, expected-net-edge, protective-exit, cost-model and owner risk-input approvals | Implemented; source-policy covered |
| Intent safety envelope | BUY/SELL direction, protective-side/tick alignment, volume <= 0.01 lot, risk ceiling, spread, quote age and <=30-second expiry | Implemented; source-policy covered |
| Audit context | Profile/source sequence and model/cost/risk approval identifiers returned with prepared intent | Implemented; source-policy covered |
| E1/E2 submission boundary | No E2 reservation, E1 submit, OrderCheck, OrderSend or close call; compile-time submission flag false | Implemented; source-policy covered |
| E1/E2 source-policy regression | Existing regression suite | PASS — 75/75 |
| STR-01 candidate source-policy regression | Existing candidate suite | PASS — 9/9 |
| E3 source-policy regression | Integrated bridge and probe boundary suite | PASS — 12/12 on latest successful build |
| Native MetaEditor compile | E0, E1/E2, STR-01 candidate and E3 probe; 0 errors / 0 warnings per target | PASS — MetaEditor 5.0.0.6327, four targets |
| Build manifest | SHA-256 and byte-count verification for packaged files | PASS — 19/19 entries independently verified |

## Runtime and trading gates

| Gate | Required evidence | Status |
|---|---|---|
| Candidate synthetic runtime | Owner MT5 Experts log, all assertions pass, EX5 SHA/source commit recorded | PASS — candidate probe 30/30; owner EX5/source provenance not verified |
| E3 bridge synthetic runtime | Owner MT5 Experts log for this exact E3 EX5, all assertions pass, SUBMISSION DISABLED visible | NOT RUN — owner terminal required |
| E0 identity/attachment | EURUSD/XAUUSD Tickmill-Demo identity, attachment, unarmed state | PASS — owner submission |
| E0 negative preflight | Invalid/wrong account, wrong symbol, reused Run ID, stale state and other arming blockers fail closed | PARTIAL — reused Run ID rejection observed; full matrix not accepted |
| E0 BUY/SELL lifecycle | Supervised DEMO BUY and SELL request, acknowledgement/fill, server-side SL, deal/position reconciliation, close deal and final flat history | NOT RUN |
| E1/E2 terminal runtime | Policy/account binding, reservation ledger, restart/crash, same-host contention, duplicate, unknown outcome, HALT/CLEAR and risk boundaries | NOT RUN |
| DEMO feed replay | Separate exact-profile EURUSD and XAUUSD captures, tick-flag review, collector reconciliation and chronological replay | NOT COMPLETE |
| Strategy calibration | Frozen per-instrument parameters, executable-side costs/net edge, stop/invalidation/decay/maximum-hold validation | NOT APPROVED |
| Submission-capable Integrated DEMO EA | Separate reviewed build wiring E2 and E1 after every prerequisite passes | NOT BUILT |
| LIVE execution / community distribution | Independent owner approval and acceptance | NOT APPROVED |

## Promotion rule

A successful Python suite or MetaEditor compile proves source-policy and compilation only. A synthetic probe proves only the assertions it executes. Neither constitutes a broker order lifecycle, strategy validation, profitability result or live trading approval.

The present E3 increment prepares a TradeIntent object and holds it locally. It cannot reserve account risk or submit an order. Keep PR #18 draft until its source/CI build evidence is reviewed; do not merge it as a trading release. A separate submission-capable EA change remains blocked by E0/E1/E2 owner-terminal runtime, DEMO replay and STR-01 model-calibration gates.
