# TickScalper E1/E2 — current E0 baseline compile and ledger probe

**Status:** development candidate. No strategy wiring and no trade submission.
**Base:** E0 execution-first baseline and E1 broker-profile probe.

## What this build contains

- Versioned TradeIntent, RiskPolicy, RiskDecision, ExecutionReport and Reservation contracts.
- E1 execution adapter with exact account/policy matching, quote age/spread/deviation checks, server-side SL validation, OrderCheck, one-shot submission and broker reconciliation.
- E2 account-scoped append-only risk ledger, exclusive same-host lock, account policy binding, exposure/margin/daily-loss checks and persistent account HALT/CLEAR.
- Native MetaEditor compile probe. It initializes the E2 ledger and prints the account/symbol profile, but does not create a risk policy binding, evaluate a TradeIntent, create a reservation, call OrderCheck/OrderSend, or modify/close positions.
- Adapted E1/E2 source-policy regression suite.

## Account identity and privacy

The earlier branch used a hard-coded login allowlist in a source header. This build removes that public list. New-entry admission still requires the explicit RiskPolicy to match the actual account identity exactly: company, server, login, account currency and account mode. The adapter rechecks the same identity before submission and the governor rechecks it under its account lock. The account login is not printed by the compile probe or embedded as a source literal.

The policy must be deliberately configured by the owner; this probe does not create or bind one. No account login value is included in this repository build.

## Execution-mode restriction

E1 v0.1 continues to refuse Market/Exchange execution modes for new entries. This is intentionally fail-closed because those modes do not enforce the requested price as a broker-side ceiling in the current adapter design. We will only change this after reviewing the owner-run EURUSD/XAUUSD profile output and agreeing on an execution-control design. No compatibility is assumed from the E0 BUY fill alone.

FOK is required. If a symbol does not support the required execution/filling combination, E1 denies admission. No fallback to IOC/RETURN or unbounded market execution is added.

## Risk envelope and current limits

The E2 core is DEMO-only and permits EURUSD/XAUUSD symbol families with suffix-aware matching. Its hard v0.1 envelope is:
- max order volume: 0.01 lot;
- max open positions: 2;
- max used plus active-reservation margin: 4% of account equity.

The policy must also define positive account-currency limits for per-trade, total account, per-symbol and per-strategy risk, daily loss, margin use and conservative transaction-cost reserves. Values are not inferred or silently defaulted.

These v0.1 limits are implementation caps for controlled testing, not approved production settings. This build does not change the owner's separate 2% per-trade ceiling, 10% daily-loss setting or 20% lifetime-loss requirement, and does not implement them (section 7 there). E2's current daily-loss calculation is the broker-day trading result and costs plus current floating account P&L, without deposits, withdrawals or credits (`../E1_STOP_LIMIT_LIFECYCLE/OPERATING_SAFETY.md` section 3); it is not a persistent intraday equity high-water drawdown model.

## Close-history acceptance

After a position is flat, the ledger releases its reservation only after matching the stable position identifier, symbol, entry magic, opposite exit direction, and reconciled entry/exit volume. Accepted broker closure reasons are server SL, server TP, or an adapter-owned expert close carrying the expected magic. A manual client close is not silently trusted by this automated reconciler; it remains an operator-reconciliation case.

## Native runtime probe side effects

Running STR1_ExecutionCore_CompileProbe calls governor.Init(). This creates or opens the account-scoped E2 Common Files lock and append-only ledger, then validates ledger readability. It does not bind a policy, create a reservation or submit trades. It is a deliberate E2 persistence smoke test. Do not run it if you do not want the E2 ledger files created.

Keep global Algo Trading OFF. The probe does not need it. It does not clear or modify the independent v1.1.5 HALT or E0 one-shot state.

## Owner procedure after a successful build

1. Keep global Algo Trading OFF and leave all EAs detached/disabled.
2. Extract the build package.
3. Copy the three STR1 header files into MQL5/Include/STR1/Execution/, preserving the directory structure.
4. Copy STR1_ExecutionCore_CompileProbe.ex5 and its MQ5 source into MQL5/Scripts/TickScalper/.
5. Refresh Navigator → Scripts and run the script once, using exact Market Watch symbol names (including suffixes) for EURUSD and XAUUSD.
6. Share the Experts lines beginning STR1 E1/E2 COMPILE PROBE and STR1 E1/E2 SYMBOL PROFILE. Redact any login if it appears in surrounding terminal logs; this probe does not print it.
7. Do not arm E1/E2 and do not connect STR-01/STR-02 TradeIntents.

## Still not accepted

This compile/runtime probe is not the reusable execution core's full runtime acceptance. Outstanding tests include malformed/tampered ledger replay, restart/crash recovery, two-chart/two-terminal same-host lock contention, risk/margin boundaries, HALT/CLEAR behavior, reservation state transitions, ambiguous requests, emergency close, and close-history release. E1/E2 strategy integration is not started. LIVE trading is not approved.
