# Tickmill DEMO execution validation

**Status: BLOCKED — no DEMO execution has occurred.** No broker evidence exists. Nothing in this file is a result until §4 has entries.

## 1. Why it is blocked
This work runs in a cloud Linux container. MetaEditor 5 under Wine can compile, but:
- there are no Tickmill DEMO login credentials, and no terminal connected to a trade server;
- the MT5 terminal cannot be logged in here without the owner's account. Credentials must never be put into the repository or the chat.

## 2. What is ready
- **EA:** `DualStrategyDemoEA` (EX5 sha256 in the PR body and in §5). All strategies are OFF by default, and the EA refuses non-DEMO accounts (`ACCOUNT_TRADE_MODE` must be DEMO).
- **Execution path:** the shared governor is the only route to order send. It enforces the 2% hard cap per trade, counts resting-order reservations, allows 2 positions per chart, and uses locked FILE_COMMON ledgers.
- **Per-trade latency and execution CSV:** signal → send → acknowledgement → fill timestamps; requested vs filled price; spread at signal and at fill; commission; final net P&L.
- **Tools:** `latency_report.py` reports p50/p90/p99 latency, rejection rate, partial-fill rate and slippage.

## 3. Owner steps to run DEMO (one strategy at a time)
1. In MT5, log in to the **Tickmill DEMO** server, Raw account, USD.
2. Copy `DualStrategyDemoEA.ex5` (or compile the source) plus the `STR1`/`TickScalperModules` includes into `MQL5/`.
3. Attach the EA to an **EURUSD M1** chart. Enable algo trading.
4. In Inputs: new trades ON; exactly **one** strategy ON; risk ≤ 2%; set that strategy's session preset.
5. Run for at least 30 trades per session cohort. Then collect `MQL5/Files/Common/TickScalper/*latency*.csv` and the ledger files.
6. Confirm and record:
   - the broker commission per lot from the account history;
   - SYMBOL_TRADE_TICK_VALUE and the contract size for both symbols.
7. Repeat for the next strategy, then for XAUUSD.

## 4. Results log
_No entries. Append dated entries only from real DEMO runs._

## 5. Build under test
Recorded per commit in the PR #24 body ("Commit | Change | Status" table).
