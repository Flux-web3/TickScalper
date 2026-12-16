# E1/E2 owner runbook — no-trade probe

## Before running

1. Use the same Tickmill DEMO terminal used for the successful E0 run.
2. Keep MT5 global Algo Trading OFF.
3. Confirm the account has no open positions or pending orders.
4. Leave the E0 EA removed or disabled. Do not reset its one-shot lock, change its magic number, or delete any E0/E1/E2 Common Files state.
5. Keep the old v1.1.5 XAUUSD EA disabled. Do not clear its HALT or reset its risk baseline.

## Install and run

1. In MT5, choose File → Open Data Folder.
2. Open MQL5/Scripts/ and create a TickScalper subfolder.
3. Copy STR1_ExecutionCore_CompileProbe.ex5 from the build package into that folder.
4. In Navigator, right-click Scripts → Refresh.
5. Run STR1_ExecutionCore_CompileProbe once from any chart.
6. Use the exact EURUSD/XAUUSD Market Watch symbols in the inputs, including suffixes if present.
7. Set InpExpectedAccountLogin to the current DEMO login locally if you want the identity comparison. The result prints only login_configured and login_matches; do not post the account number.
8. Capture all Experts lines beginning STR1 E1/E2.

## Expected evidence

- STR1 E1/E2 COMPILE PROBE PASS with Tickmill company/server, DEMO account mode and account currency.
- EURUSD and XAUUSD symbol profiles, including execution mode, filling flags, order flags, point/tick size, volume limits and stop/freeze levels.
- STR1 E1/E2 COMPILE PROBE COMPLETE.

The script creates/opens the E1/E2 account-scoped .lock and .events files under the MT5 Common Files path. It does not create a policy binding or reservation. Do not manually edit/delete these files.

## Stop conditions

If governor initialization fails, the profile does not match the account used for E0, the account is not flat, or the output reports missing/invalid symbol metadata, stop and send the complete E1/E2 Experts output. Do not attempt an order, clear any HALT, reset any lock, or change the E0 magic number.

## What this run does not do

It does not prove OrderCheck/OrderSend, entry fill, stop protection, close execution, ledger recovery, lock contention, risk governor runtime correctness, or strategy profitability. It does not arm E1/E2 or authorize STR-01/STR-02 integration or LIVE trading.
