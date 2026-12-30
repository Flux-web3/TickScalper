# E1 Stop-Limit pending-order lifecycle

**Status:** Development implementation, first added in PR #30. No strategy is connected. The DEMO harness can submit and cancel one order when the owner arms it; its default is `OBSERVE_ONLY`. Which programs can send orders: `OPERATING_SAFETY.md`. What is done and open: `REQUIREMENTS_MATRIX.md`. Tests for the owner: `OWNER_ACCEPTANCE_CHECKLIST.md`, details in `DEMO_ACCEPTANCE_PROGRAMME.md`. Strategy boundary: `STRATEGY_INTEGRATION_SPEC.md`.  
**Terminal pre-trade check only:** on 2026-12-16 the owner's v1.103 probe had all four Buy/Sell Stop-Limit request variants on EURUSD and XAUUSD accepted by `OrderCheck` on Tickmill DEMO. No order was sent. This is not evidence of broker execution or order lifecycle; there is none so far. The lifecycle tests use a simulated broker.  
**Execution permission:** Not approved. OrderCheck is hypothetical request validation, not order placement or a fill.

## 1. What the broker test proved

The owner-run v1.103 read-only probe returned check_api_ok=true, retcode=0, comment=Done for:

| Symbol | Buy Stop-Limit | Sell Stop-Limit |
|---|---:|---:|
| EURUSD | Accepted | Accepted |
| XAUUSD | Accepted | Accepted |

Those checks used ORDER_FILLING_RETURN, ORDER_TIME_SPECIFIED, a five-minute expiry, attached SL/TP, and the corrected stop/limit geometry. Algo Trading was turned off after the successful run. The probe made no OrderSend call and created no pending orders.

The apparent expiry-time discrepancy in the raw log was a timezone comparison issue. The Experts-tab prefix is Lagos local time (UTC+1); expiry_server_time is broker-server UTC. The logged epoch quote time and expiry differ by approximately 300 seconds, and v1.103 independently logged specified_expiry_seconds=300.

The successful Market IOC checks do not approve Market IOC for E1. The existing market adapter still refuses Market/Exchange execution modes when no broker-enforced entry-price ceiling exists.

## 2. Stop-Limit request contract

The versioned STR1_TradeIntent now distinguishes STR1_ENTRY_MARKET from STR1_ENTRY_STOP_LIMIT. For a Stop-Limit intent it binds:

- trigger price (pending_trigger_price);
- protected limit (pending_limit_price);
- finite broker expiry (pending_expiration).

All three values are part of the intent fingerprint. Changing one after the risk decision invalidates the reservation binding.

The broker request is a TRADE_ACTION_PENDING request:

- Buy: trigger above current Ask; price=trigger; stoplimit=Buy Limit cap below trigger.
- Sell: trigger below current Bid; price=trigger; stoplimit=Sell Limit floor above trigger.
- Filling: ORDER_FILLING_RETURN, matching the successful Tickmill OrderCheck.
- Lifetime: ORDER_TIME_SPECIFIED; GTC is not used.
- Protection: SL/TP are attached and must satisfy broker tick alignment and stop-distance rules.

The account risk governor calculates stop risk and margin from the protected limit price, not the current Ask/Bid. It also validates broker STOP_LIMIT and SPECIFIED-expiry flags, fresh quote and spread, trigger geometry, quote deviation, broker volume step, SL/TP geometry, and the existing risk/margin policy.

## 3. Durable lifecycle

CSTR1PendingOrderJournal uses an account-scoped FILE_COMMON journal and exclusive lock. It stores the original intent, policy fingerprints, reference quote, requested volume, trigger and limit prices, SL/TP, expiry, reserved risk/margin, broker order ticket, filled volume, position identifier and position ticket. Each state snapshot is appended and flushed; replay checks immutable fields, timestamps, legal transitions, monotonic filled volume and overfill.

The adapter exposes explicit methods but is not wired to a strategy or host EA in this PR:

1. **Prepare:** persist the full pending intent before any broker request.
2. **Preflight:** validate permissions and broker metadata, rebuild price/risk/margin checks, then call OrderCheck.
3. **Submit once:** persist the E2 reservation as submitted and journal state as sending before the only OrderSend call.
4. **Acknowledgement:** a returned order ticket is saved as acknowledged. It is not counted as a fill.
5. **Reconcile (no broker requests):** a restart in `SENDING` is treated as an unknown send outcome (HALT, `UNKNOWN_HALTED`, never resent); correlate active/history orders by durable ticket and exact intent identity; correlate deals by DEAL_ORDER; verify position ID, volume, entry price and server SL/TP.
6. **Activation:** the Stop-Limit ticket may change from Stop-Limit to the corresponding Limit type when triggered. The adapter checks the same durable ticket and protected limit. It does not mistake activation for a deal.
7. **Partial fill:** preserve the full risk reservation and latch the account HALT. Reconciliation never sends a broker request (2026-12-29, D1); at most one remainder-cancel request is sent, and only through the operator-armed one-shot cancel path. A cancel acknowledgement is not proof that the remainder disappeared. Terminal broker history and live position evidence are required.
8. **No-fill release:** release the E2 reservation only after exact terminal history (cancelled, expired or rejected) that shows the whole volume as unfilled, no matching active order, no deals attached to the order and no matching live position. If executed and unfilled volume do not add up, the reservation stays and HALT is raised.
9. **Position protection:** a filled position is not accepted until its identity, filled quantity, protected entry-price boundary, server SL/TP and account-risk limits are reconciled.
10. **Close:** release the risk reservation only after exit history reconciles to the stable position identifier and the live position is absent.

Ambiguous send/cancel outcomes, ticket mismatches, inconsistent history, overfills, missing protection, missing positions and journal corruption fail closed. No automatic submission retry or speculative reservation release is allowed.

## 4. Safety boundaries

- No STR-01/STR-02 TradeIntent is connected to this adapter.
- One EA calls SubmitPendingStopLimitOnce, CancelPendingOrderOnce and ReconcileAll: the DEMO harness (`../E1_STOP_LIMIT_DEMO_HARNESS/README.md`), each only as an armed one-shot action, except ReconcileAll, which sends nothing. The harness can also close its own positions at the 20% loss cap, if the operator confirmed it in that start.
- The native compile probe only includes the adapter so MetaEditor parses/compiles it. The probe does not initialise the journal or call OrderCheck, OrderSend, cancel or position-management methods.
- The adapter's order methods are not approved for broker use outside the harness and the owner's separate approval for each test. Do not copy it into another EA.
- Market IOC remains blocked from E1. Market entry is refused unless a program is compiled with `STR1_MARKET_ENTRY_ENABLED`; only the simulated-broker test is.
- Existing E1/E2 demo-account, volume, risk, margin and persistent HALT controls remain in place.
- The separate v1.1.5 XAUUSD HALT has not been cleared or modified.
- No PR is merged, no deployment is made and no LIVE trading is authorised.

## 5. Validation still required

The current CI workflow runs the existing E1/E2 and new Stop-Limit Python policy/model tests, then compiles eight targets with native MetaEditor: the lifecycle probe, the DEMO harness, the five fault scripts and the policy setup script. It also runs the five fault scripts offline (three with a simulated broker), with no account and the network blocked. CI never runs the setup script or the harness.

The DEMO harness exists: it calls ReconcileAll on a timer and has one armed submit and one armed cancel. **It has not been run against a broker.** The owner's tests (`OWNER_MT5_REQUIRED_TESTS.md`) on a fresh DEMO account are deferred and not run. They must compare the journal, Experts log, Trade tab, History tab and final broker position/order state. They must prove:

- pending order placement and exact ticket correlation;
- activation to Limit on the same ticket;
- full and partial fills;
- one-shot remainder cancellation and terminal cancellation evidence;
- finite expiry and no-fill risk release;
- server SL/TP after fill;
- restart/crash recovery at every durable transition;
- exit-deal and position-flat reconciliation;
- kill-switch persistence and operator-only clear;
- the 20% loss cap and its close.

Only after those tests pass should any strategy integration be considered. A source test, model test, native compile, or successful OrderCheck cannot substitute for broker-side lifecycle evidence.

## 2026-12-29 lifecycle audit and hardening

See `LIFECYCLE_AUDIT_2026-12-29.md` (defects D1–D8 with evidence and corrections), `LIFECYCLE_ACCEPTANCE_MATRIX.md` (what each evidence level has and has not proven) and `OWNER_MT5_REQUIRED_TESTS.md` (tests only the owner's MT5 terminal can perform). `RELEASE_NOTES.md` lists the build changes. `RESERVATION_RELEASE_PROTOCOL.md` documents the crash-consistent reservation-release protocol, its fault-injection results and the order-ownership findings. `PERSISTENCE_INTEGRITY.md` documents how history files, HALT, setup and the ledger/journal comparison behave, and defects D9–D19. `SESSION_LIFECYCLE_DESIGN.md` is the earlier proposal for D16; a stricter variant is built (`OPERATING_SAFETY.md` section 6).
