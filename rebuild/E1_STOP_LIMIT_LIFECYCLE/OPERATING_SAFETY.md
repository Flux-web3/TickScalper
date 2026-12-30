# Operating safety: who can send orders, what is enforced, what is missing

State of the branch that adds this file, based on PR #36 (`bc5a827`). Nothing here has been tested on a broker. Tests named L17–L22 use a **simulated** broker.

## 1. Programs that can send an order

| Program | Sends | Can it send as delivered? | Uses ledger, journal and HALT? |
|---|---|---|---|
| `TickScalper_E1_StopLimit_DemoHarness.mq5` | One Stop-Limit order, or one cancel | No. Default `OBSERVE_ONLY`; a submit needs account number, approval, arm, phrase and a Yes in the dialog | Yes |
| `TickScalper_E0_ExecutionProbe.mq5` | One market order per button press | No. Buttons off by default, broker identity and stop distance empty | **No** |
| `STR1_ExecutionAdapter.mqh` (market entry and close) | Market orders | No program calls it. Entry is refused unless a program defines `STR1_MARKET_ENTRY_ENABLED`; only the simulated test does. Close has no such switch | Yes |
| Compile probes, setup script, fault scripts | Nothing | — | — |

In the harness, `OBSERVE_ONLY`, preflight and reconciliation send nothing.

**Not covered by any of this:**

- Harness builds from PR #31 and #32 (versions before 1.002) can still run on a terminal that has them. They lack every later correction.
- Older lines outside this sequence contain their own senders: `DualStrategyDemoEA.mq5` (PR #22 to #24), `STR1_DemoExecutionHarness.mq5` and an older `STR1_ExecutionAdapter.mqh` (PR #15, #17 to #24). PR #28 and #29 carry copies of E0 and the market adapter.
- Compiled files in the repository (`evidence/…/TickScalper_STR1.ex5` and two scripts) cannot be read back to source. The source stored beside them has no `OrderSend`; that the binaries match it is not proven.
- Files on the owner's computer were not inspected.
- Manual trading in the terminal is never blocked.

**Retirement plan (owner action, not done):** on the designated DEMO terminal keep one harness build only. Remove E0, older harness builds and the older EAs from `MQL5\Experts`, compiled `.ex5` files included, and check that no chart or profile still loads them. E0 stays in the repository as history. Deleting its source, or adding a compile-time block, is a separate decision.

## 2. Controls and where they are enforced

| Control | Where | Limit |
|---|---|---|
| DEMO, Tickmill, USD, hedging, exact account | Harness start; governor before every reservation | — |
| Volume at most 0.01, stop loss required | Governor | — |
| Daily loss | Governor, before a reservation and after a fill (section 3) | Sees only what the terminal's history shows |
| No release without proof of no execution | Adapter and governor (section 4) | Trusts what the broker reports |
| Pending order lives at most 300 s | Governor before a reservation; adapter when the request is built (section 5) | The broker ends the order, not this program |
| HALT, checked again just before sending | Governor | Lost if it could not be stored (section 6) |
| No second order after an uncertain result | Ledger and journal | Needs those files to survive |

## 3. Daily loss

Result of the broker-server day = trades + deductions + open profit or loss.

| Entry in the account history | Counts |
|---|---|
| Buy or sell deal: profit, commission, swap, fee | Yes, gains and losses |
| Charge, correction, commission (single, daily, monthly, agent), interest, dividend, tax | Only when negative |
| Balance, credit, bonus | Never |
| Cancelled trade, or a type this build does not know | Nobody can say. Refused, HALT |

Reasons:

- [MetaQuotes lists the types](https://www.mql5.com/en/docs/constants/tradingconstants/dealproperties) but does not say which one a broker uses for a rebate. A rebate is not a deposit, but it is not proof of a better trading result either. So no credit outside a trade raises the allowance. The cost is that a real rebate is ignored.
- When a trade is cancelled, its result is set to zero and taken back by "a separated balance operation", which looks like a withdrawal.

**Before this change** every entry was added up. A deposit of 1,000 after a loss of 40 (limit 33) allowed the next order. A withdrawal of 500 without any loss raised a HALT. Tests L17 and L18.

**Limits:** Tickmill's entry type for rebates and fees is unverified. A fee booked as a balance entry would be missed. A cancelled trade's balance entry on a later day cannot be recognised. A deal the terminal has not received cannot be counted. The day is the broker-server day; [the terminal calculates that time using the computer's clock settings](https://www.mql5.com/en/docs/dateandtime/timetradeserver).

## 4. Ended orders and unexplained volume

A missing deal is not proof that nothing was executed. An order that ended as cancelled, expired or rejected is released only if

`executed volume shown by deals + volume the broker shows as unfilled = approved volume`

Otherwise the reservation stays, the journal says `UNKNOWN_HALTED` and HALT is stored. The ledger checks the same thing again for a no-fill release. If the deal and position appear later, the record moves to `PROTECTED`; HALT stays until the owner clears it. While an order is still active, the same comparison now applies exactly; before, a difference of up to half a volume step passed.

**Before this change** a cancelled order with 0.006 of 0.010 left, and no deal shown, was released without HALT. Test L19.

**Limit:** MetaQuotes documents `ORDER_VOLUME_CURRENT` only as "Order current volume". Whether Tickmill keeps the unfilled amount there after a cancel or expiry is unverified. If it shows zero, **every** cancel or expiry will HALT. That is the safe direction, and OWNER-T5 and T6 will show it.

## 5. Lifetime of a pending order

- Limit: **300 seconds** (`STR1_MAX_PENDING_LIFETIME_SECONDS`), a constant, not an input. It is our own policy: the only lifetime a Tickmill `OrderCheck` has been seen to accept. **No Tickmill maximum was found, and no source guarantees when an expired order disappears.**
- A longer, missing or past expiry is refused before a reservation. The expiry is part of the approval, so a restart or changed input cannot extend it.
- An order still active 60 seconds after its expiry raises HALT and is reported for an operator cancel. Nothing is cancelled automatically.
- If the program or terminal is not running, nobody watches this. The order then depends on the broker alone. Test L20.

## 6. Known gaps that are still open

| Gap | What happens | Test |
|---|---|---|
| **D16.** No HALT write works, then the program stops | The next start does not know about the HALT. A daily loss is counted again the same day and refused; the next day it is forgotten. An uncertain order still blocks through its reservation | L16, L19, L22 |
| **Both record files emptied, and the terminal shows no history** | Treated as a new account | L21 |
| **Both files replaced by an older, matching copy** | Accepted, unless an unknown order or position is still active | L21 |
| **History incomplete** | [`HistorySelect`](https://www.mql5.com/en/docs/trading/historyselect) does not say whether everything was received. Loss and volume checks can only use what is shown | L18 |

Caught today: files deleted, damaged, cut off, or disagreeing with each other (`PERSISTENCE_INTEGRITY.md`), and both emptied while trades are visible or history is unavailable.

**Process stop, terminal crash and power loss are different.** Stops of the process were tested with simulated faults and with killed terminals. Power loss was never tested, and [`FileFlush`](https://www.mql5.com/en/docs/files/fileflush) reports no result.

**Proposed detection for lost records (not implemented):**

1. At start, compare all visible orders and deals since setup with the ledger. Anything unknown blocks. Finding nothing proves nothing, so it must never unlock an account.
2. Keep a register outside `Common\Files\TickScalper` of accounts already used. An account in the register whose records are missing or older is retired, not repaired.
3. The session record in `SESSION_LIFECYCLE_DESIGN.md`, for D16.

Items 2 and 3 need an owner decision.

## 7. Risk policy

- Owner policy: 2% per trade, editable; 20% overall loss, then close everything and HALT until review; counted **per chart**.
- **Independent per-chart caps add up.** With 20% on each of three charts, the account can lose about 60% of its starting balance before every chart has stopped. Losses on one chart do not stop another.
- **This build does not implement that policy.** It uses fixed currency amounts from one policy per account, a daily limit for the whole account and 0.01 lot. It has no percentage sizing, no 20% cap and never closes positions. Adding them, or changing to account-wide counting, is a separate decision.

## 8. What each step means

| Step | Needs | Does not mean |
|---|---|---|
| **Merge** | Owner approval; PRs in order, with merge commits | Permission to trade |
| **Supervised DEMO test** | Section 9 | Broker behaviour is proven |
| **Unattended trading** | Everything in section 9 passed; D16 and lost-record detection solved; a power-loss test on the real hardware; the risk policy built; a strategy connected and validated | Permission for LIVE |

## 9. Before the first DEMO order

1. This change reviewed and in the build used.
2. One terminal, one harness, all other senders removed (section 1).
3. A **fresh DEMO account**, used for one continuous run. After any unclean stop, lost file or unexplained HALT: stop, keep the files, review by hand. If the records cannot be trusted, retire the account. Never reset or reuse it.
4. Owner values for the risk policy, then setup, then OWNER-T1 to T3 (`OWNER_MT5_REQUIRED_TESTS.md`).
5. A separate owner approval for each order from T4 on. The owner stays at the terminal until the order has ended.
