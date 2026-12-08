# TickScalper Dual Strategy DEMO EA — owner guide

## Important

This EA owner-test revision **0.1.1** is for a dedicated **Tickmill-Demo hedging account only**. Never attach it to a LIVE account. This stage is controlled DEMO order testing, not Strategy Tester or a no-trade test.

The previous build is superseded. Install only the new **DualStrategyDemoEA.ex5** after the matching CI build succeeds. Do not run the old and new EA builds together.

## 1. Clean up MT5 and install the new EA

The latest log showed both an older program named **TickScalper-DualStrategyDemoEA** and the newer **DualStrategyDemoEA** running. Do not run both builds together.

1. Open your Tickmill-Demo hedging account in one MT5 terminal.
2. Open every chart where either old EA is attached. Remove the old EA from all charts, including any extra XAUUSD H1 chart. Do not close or alter an unrelated position; first confirm the account is flat and all previous EA trades are reconciled.
3. In MT5, choose **File → Open Data Folder → MQL5 → Experts → TickScalper**. Remove or move the old **TickScalper-DualStrategyDemoEA.ex5** only after it is no longer attached.
4. Copy the new **DualStrategyDemoEA.ex5** into that folder.
5. In Navigator, right-click **Expert Advisors** and choose **Refresh**.
6. Attach one new EA to the exact Tickmill EURUSD symbol and one to the exact Tickmill XAUUSD symbol. Both charts must use the same terminal and account.

The chart timeframe can be selected independently. STR-02 calculates from completed M1 bars; STR-01 uses incoming ticks.

## 2. Understand the Inputs tab

The settings are grouped by purpose. The normal and advanced controls below are editable; 0.01 lots, 10% daily loss, 4% margin and four positions are defaults, not code-level maximums.

### Basic trading

| Setting | What it means | Default |
|---|---|---:|
| **Allow DEMO Trading** | Main ON/OFF switch for new orders | OFF |
| **Enable STR-01** | Allows Strategy 1 to trade | ON |
| **Enable STR-02** | Allows Strategy 2 to trade | ON |
| **Entry Volume (lots)** | Exact lot size requested for each order | 0.01 |
| **Risk per Trade (%)** | Maximum planned loss allowed for one trade, as a percentage of saved equity | 0.25% |
| **Daily Loss Limit (%)** | Stops new trades after the configured daily loss | 10.00% |
| **Maximum Margin Use (%)** | Account-wide used/reserved margin ceiling, as a percentage of saved equity | 4.00% |
| **Maximum Open Positions** | Maximum total open account positions plus active EA reservations; manual and other-EA positions count too | 4 |
| **Broker Costs Reviewed** | Confirms you checked commission, swap and other charges | OFF |
| **Trading Cost Reserve per Lot** | Combined extra commission, swap, fees and slippage estimate for 1.00 lot, in account currency | 0.00 |

### Total account-risk limits

| Setting | What it controls | Default |
|---|---|---:|
| **Maximum Total Open Risk (%)** | Combined stop-loss risk across all account positions and active reservations | 1.00% |
| **Maximum Risk per Symbol (%)** | Combined risk on one symbol, including manual/other-EA positions | 0.75% |
| **Maximum Risk per Strategy (%)** | Combined stop-loss risk for one strategy | 0.75% |

These percentages are ceilings for combined risk. Total and per-symbol exposure include all account positions plus active reservations; per-strategy exposure includes reservations attributed to that strategy. A new trade must fit under the per-trade limit and every remaining applicable budget.

### Broker execution checks

| Setting | What it means | Default |
|---|---|---:|
| **Maximum Entry Deviation (points)** | Maximum price deviation used for entry and close requests | 5 |
| **Maximum Spread (points)** | No entry when the broker spread is above this value | 50 |
| **Maximum Quote Age (seconds)** | Rejects price data older than this value for entries and position closes | 3 |
| **Order Intent Lifetime (seconds)** | Maximum age of a prepared entry request before it expires | 10 |

### Strategy settings

The **STR-01 Settings** and **STR-02 Settings** groups expose their signal thresholds, lookback windows, cooldowns, stop/target distances and maximum holding times. STR-01 ATR Period (default 14 completed M1 bars) is editable as well. MT5 still needs enough price history and memory to calculate the selected period.

The tick-buffer capacity must be at least 32 and at least one greater than STR-01 Lookback Changes. The session start and end values use Tickmill server time. Directional persistence and directional efficiency are ratios, so those two values must stay between 0 and 1.

### One-time risk policy maintenance

| Setting | What it does |
|---|---|
| **Apply Updated Risk Settings** | Saves changed shared risk or lot limits while master trading is OFF and the account is flat. It preserves the existing saved equity reference. |
| **Reset Risk Reference to Current Equity** | Also resets the saved equity baseline to current account equity. Use only when you deliberately want a new reference. |
| **Clear Persistent Emergency Halt** | One-time recovery from a separate safety shutdown. It works only with master trading OFF, no open positions/orders and no active EA reservations. Resolve the original issue first. |

The apply/reset/clear checkboxes are one-time actions. After an action, turn its checkbox OFF and reinitialise the chart before enabling trading.

**Daily-loss behaviour:** the cash threshold is based on the saved equity reference and stays the same across restarts. The P&L measurement window resets at the start of each Tickmill server day. The governor checks it at admission and again immediately before OrderSend. Reaching the daily limit blocks new entries for the rest of that broker day; it does not permanently latch the emergency kill switch or automatically close existing positions. If the threshold is crossed only after an order has been accepted, the already-protected position is reconciled and managed normally; the next entry is blocked. A pre-send validation failure releases its unused reservation only after the governor verifies that no matching position/order exists.

## 3. Lot size and risk: important difference

**Lot size and cash risk are not the same thing.**

- **0.01** is the default requested lot size. You can enter **0.05**, **0.10** or another size permitted by Tickmill for that symbol.
- The EA checks the broker's actual minimum lot, maximum lot and volume step. It rejects a size that the broker does not support.
- The EA uses the same validated live quote for protective prices and the initial requested-lot risk estimate, then rechecks quote freshness and price movement immediately before submission.
- If that exact size exceeds your per-trade, combined-risk or margin limit, the EA rejects the order and explains why. It will **not** silently reduce your lot size, increase your risk or force a trade.

Your saved risk reference in the previous log was **$100**. At the default 0.25% per-trade setting, the cash allowance is **$0.25**. The previous log estimated the 0.01-lot stop risk at roughly $3–$4 on XAUUSD and around $0.40 on EURUSD. Those were estimates from that earlier run's stop distances; the new build calculates price and risk from one consistent validated quote. A 0.05-lot request would be larger still. Therefore, changing the lot input to 0.05 alone will not make a trade pass: the chosen risk limit, stop distance, open-risk budgets and margin must also accommodate it.

The EA does not decide what risk you should take. It enforces the values you enter and the broker's actual contract rules.

## 4. Apply changed risk or lot settings

The shared risk policy is tied to the account and its saved equity reference. When you change the lot size, per-trade risk, daily loss, margin, open-risk budgets, position count or cost reserve, apply the new policy once.

1. Make sure there are **no open positions, pending orders or active EA reservations**. Reconcile any previous EA trade first.
2. Turn OFF MT5's global **Algo Trading** button.
3. Set **Allow DEMO Trading** OFF on both charts.
4. Enter the same shared risk, lot and cost settings on both charts.
5. On the first chart only, set **Apply Updated Risk Settings** ON and press OK to reinitialise the EA.
6. Open Toolbox → Experts. Confirm the log says **RISK POLICY APPLIED**.
7. Turn **Apply Updated Risk Settings** OFF on the first chart and press OK again.
8. Ensure the second chart has the same shared settings and both one-time checkboxes OFF. Reinitialise it and check that it reports the shared risk policy as ready.

This update preserves your existing saved equity reference. Use **Reset Risk Reference to Current Equity** only when you intentionally want a new cash-risk baseline; it must be applied under the same flat-account and master-OFF conditions.

### Recover from a persistent emergency halt

A persistent HALT is different from the daily-loss stop. It is raised for serious execution or reconciliation problems, such as an uncertain fill or a post-fill identity, protection, risk or margin mismatch. A daily threshold reached after an accepted order is not itself an execution-integrity failure. It is not safe to clear a genuine persistent HALT just because a new day has started.

1. Stop new entries. Keep the EA attached while any position or uncertain order/close remains.
2. Resolve the cause shown in the Experts log. Confirm the account has **no open positions, no pending orders and no active EA reservations**.
3. Turn OFF MT5 global Algo Trading and **Allow DEMO Trading** on both charts.
4. On one chart only, turn **Clear Persistent Emergency Halt** ON and reinitialise the EA.
5. Proceed only if the log confirms **Emergency halt cleared**. Turn that checkbox OFF and reinitialise both charts before any later trading.
6. If the EA refuses to clear it, do not delete Common Files or force a reset. Reconcile the outstanding position/order/history first.

Do not edit or delete files in MT5 Common Files manually. Do not change shared risk settings while EA positions are open.

## 5. Enable DEMO orders

Orders require all of the following:

1. **Allow DEMO Trading** ON in the EA Inputs on both charts.
2. **Allow Algo Trading** checked in the EA properties on both charts.
3. MT5's global **Algo Trading** toolbar button ON.
4. **Broker Costs Reviewed** ON after you have checked and entered the actual cost reserve.
5. Tickmill-Demo, hedging, quote freshness, **entry** spread, stop, risk and margin checks passing.
6. The symbol must use the broker execution mode supported by this build. At attach time, check the Experts log for **BROKER SYMBOL PREFLIGHT** and confirm **entry_compatible=YES**. This build accepts price-bounded Request/Instant execution with FOK; Market/Exchange entry execution is deliberately blocked because the configured entry-deviation limit cannot be guaranteed before fill.

There is no manual start-time input. The EA becomes eligible to trade as soon as permissions and safety checks pass.

## 6. Read the chart status panel

The panel shows:

- Account, server, symbol and timeframe.
- Master trading, STR-01 and STR-02 states.
- MT5, chart-EA and broker-account trading permissions.
- Requested lot size, per-trade cash-risk allowance and daily cash-loss stop.
- Total, per-symbol and per-strategy open-risk ceilings.
- Margin ceiling and number of EA-owned positions.
- Broker-cost review and reserve.
- Current strategy signals and the reason a new entry is blocked.

A risk, entry-spread, quote, margin or broker-contract block is intentional. Read the explanation before changing a setting. The entry spread ceiling is not applied to position closes: closing reduces exposure, so a wider spread alone does not stop an exit. A close still requires a fresh valid quote, permissions and broker-supported FOK; broker-side SL/TP remains the fallback protection.

New entries are account-wide risk checked. An unrelated pending order blocks new entries because pending-order risk is not modelled. Existing positions without a usable server-side stop, unavailable/stale exposure quotes or uncomputable stop risk also block new entries. This is a fail-closed account protection, not a limit on lot size.

## 7. Run the DEMO tests

Use both EURUSD and XAUUSD charts for these stages:

1. **STR-01 alone:** STR-01 ON and STR-02 OFF on both charts. Observe natural entries, broker-side SL/TP, ownership and exits.
2. **STR-02 alone:** STR-01 OFF and STR-02 ON on both charts. Repeat the checks.
3. **Both together:** turn both strategies ON on both charts. Confirm independent Magic Number ownership and shared account limits.

Do not force entries, manually duplicate orders or retry orders with uncertain outcomes. A period without a qualifying signal is recorded as **no signal**, not a failed order test. After attach or restart, STR-02 waits for the next newly completed M1 candle.

## 8. Evidence and safety

Keep the EA running while it owns positions or unresolved trade/close operations. Stop new entries and investigate if the log reports UNKNOWN, a persistent HALT, a missing protective stop, stale quote, ownership mismatch or unreconciled trade. Broker-side SL/TP must remain in place. TP, SL, broker stop-out and fully reconciled manual terminal/mobile/web exits are recognised as valid exit reasons; a reservation is released only after matching position-ID history and full entry/exit volume reconciliation.

Save both chart Experts logs, both .set files, screenshots of Inputs and charts, exact symbols, MT5 build, timestamps, source commit and EX5 hash. For each trade, record order/deal/position IDs, requested and filled lot size, entry/exit prices, SL/TP, fees, slippage and final state. Redact account numbers before sharing logs.

**Private DEMO testing only. LIVE trading, community distribution and profitability claims are not approved.**
