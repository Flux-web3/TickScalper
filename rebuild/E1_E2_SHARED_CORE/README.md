# TickScalper E1/E2 — shared execution and account-risk core

**Build scope:** E1 execution adapter + E2 account risk governor, rebased onto the accepted E0 execution-first branch.

This build includes the shared MQL5 contracts, adapter, durable account-level reservation ledger, risk governor, source-policy regression suite and a no-trade native compile/runtime probe.

## Safety boundary

The included script is **not a trading EA**. It:
- Initializes and validates the account-scoped Common Files ledger.
- Instantiates the adapter and prints account/symbol metadata.
- Does not bind a risk policy, evaluate a TradeIntent, create a reservation, run OrderCheck or call OrderSend.
- Does not open, modify or close positions.

Governor initialization creates/opens the account-specific lock and event-ledger files under MT5 Common Files. It does not add a risk reservation or change the separate E0 one-shot lock. Do not delete those files after the probe.

## Account identity

No account login IDs are hard-coded into this branch. Each future RiskPolicy must pin the exact company, server, login, currency and account mode supplied by the operator. The governor rechecks that full identity both before and under the exclusive account lock. The compile probe has an optional login-confirmation input and prints only whether the configured value matches; it does not print the raw login.

## Current E1 execution-mode boundary

The E1 v0.1 adapter accepts new entries only for broker **REQUEST** or **INSTANT** execution modes and requires FOK support. It deliberately rejects **MARKET** and **EXCHANGE** entry modes because the requested price cannot be treated as a broker-enforced execution-price ceiling in those modes.

This is an explicit compatibility gate, not a claim that Tickmill uses a particular mode. Run the separate E1 Broker Profile Probe first and review its actual EURUSD/XAUUSD output before any execution-mode extension or arming decision.

## v0.1 DEMO envelope and limitations

- DEMO account only; exact identity match required.
- EURUSD and XAUUSD symbol families only (broker suffixes accepted by the core).
- Maximum 0.01 lot per order, maximum two open positions, maximum 4% of account equity in used plus reserved margin.
- Owner-supplied positive account-currency risk budgets and cost reserves; the governor fails closed when a policy is missing or invalid.
- One active reservation/position per symbol; same-symbol multi-strategy/netting is not supported.
- FOK-only market entry/close; pending-order entry and partial-fill management are not supported.
- Daily loss calculation is broker-day realized deal P&L/costs plus current floating account P&L. This is not a persistent intraday equity high-water drawdown model.
- The previously specified 10% daily-loss and 20% lifetime-loss controls are not being represented as complete in this build. They require a separately validated policy/model before strategy arming.
- FILE_COMMON locking coordinates MT5 instances on the same host only; it is not distributed across separate computers/VPS hosts.
- No strategy signals, trailing, scale-in, martingale, automatic portfolio liquidation, or LIVE mode.

## Native compile/runtime probe

Script path:

MQL5/Scripts/STR1_ExecutionCore_CompileProbe.mq5

Inputs:
- InpEURUSDSymbol: exact EURUSD Market Watch symbol.
- InpXAUUSDSymbol: exact XAUUSD Market Watch symbol.
- InpExpectedAccountLogin: optionally enter the current DEMO login locally. The script prints only match/not-match, not the number.

Run only on the same Tickmill DEMO terminal used for E0, with global Algo Trading OFF. Keep the account flat and retain the E0 one-shot lock. The probe must not be treated as execution acceptance; it validates initialization and prints the live broker profile only.

See OWNER-RUNBOOK.md for the exact owner procedure and evidence required.

## Acceptance status

Native compile and source-policy CI are prerequisites only. E1/E2 still require owner-terminal ledger replay, restart/crash recovery, same-host lock contention, risk-boundary, HALT/CLEAR and emergency-close tests before any strategy integration. No STR-01/STR-02 intent is connected in this build.
