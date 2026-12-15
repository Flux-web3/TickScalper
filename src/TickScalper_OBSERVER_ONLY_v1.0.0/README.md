# TickScalper Observer-Only EA v1.0.0

## Purpose

This is a separate, read-only market-data observer for the current Tickmill DEMO environment. It is intended to collect evidence before any further changes to the trade-capable v1.1.3 build.

It supports Tickmill EURUSD and XAUUSD symbols, including broker suffixes. It pins the broker company and server to the values recorded in the current terminal log:

- Company: `Tickmill Ltd`
- Server: `Tickmill-Demo`
- Account mode: DEMO

## What it records

The EA creates two CSV files under the terminal's **MQL5/Files** directory:

- `TickScalper_ObserverOnly_<SYMBOL>_<RUN_ID>_samples.csv`: one periodic sample per poll. It records pre-copy and post-copy live quotes, the final record returned by `CopyTicksRange`, history count, API error, buffer saturation, comparison results, quote age, spread, terminal connectivity, symbol synchronization and permission metadata.
- `TickScalper_ObserverOnly_<SYMBOL>_<RUN_ID>_callbacks.csv`: the quote snapshot observed by each delivered MT5 `OnTick` callback, with broker tick time and local monotonic callback time.

The sample status distinguishes a history/live match, a live quote that moved during collection, a stable live quote that is ahead of the returned history, an empty response, an API error and a saturated history buffer.

## Installation and use

1. Keep the existing trade-capable v1.1.3 EA files unchanged.
2. Copy `TickScalperObserverOnlyEA.ex5` into `MQL5/Experts/TickScalper/` (create the folder if needed).
3. In MT5, open EURUSD, attach **TickScalper Observer-Only EA**, and leave the global Algo Trading switch OFF and the EA's **Allow Algo Trading** permission unchecked.
4. Repeat on XAUUSD. Use the same Run ID if both charts are part of the same observation session; the symbol is part of each output filename.
5. Do not attach the trade-capable EA for this observation run. The observer does not need trading permissions.

The default sample interval is 1 second with a 3-second recent-history comparison window. The Run ID can be changed for each new observation session. No risk percentages, strategy parameters or saved policy bindings are read or changed by this observer.

## Safety boundary

The source is standalone and does not include a trading library or trade execution interface. It reads quotes and account/terminal permission metadata, writes local CSV files, and prints diagnostics. It does not place, change or cancel trades and does not manage positions.

This build is for observation on Tickmill DEMO only. It does not evaluate STR-01/STR-02 strategy signals, validate strategy profitability, or establish broker execution quality. Its purpose is to collect clean evidence about the quote stream and the exact CopyTicksRange/live-snapshot relationship.
