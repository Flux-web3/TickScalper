# Tests that need the owner's MT5 terminal (Tickmill DEMO only)

**DEFERRED by the owner on 2026-12-30: T12 and every other terminal, broker, DEMO and power-loss test. Status of each: NOT RUN. Do not start any of them until the owner says so.**

**Work from `OWNER_ACCEPTANCE_CHECKLIST.md`**, the one list in test order. This file is an older overview of the pass texts; recovery is in `DEMO_ACCEPTANCE_PROGRAMME.md`. If they differ, follow the checklist.

None of these has been run. Only the owner logs in. Credentials never go into the repository, the chat or a log. Use the harness alone, at **0.01 lot**. Never use LIVE.

**Accounts.** One account allows one submitting start (`OPERATING_SAFETY.md` section 6). Plan fresh DEMO accounts: **A** for T4, T5 and T9 while working; **B** for T6; **C** for T7, T8 and T9 while protected; **D** for T17. T16 and the power-loss tests need further ones. Run setup for each, in the terminal folder that will trade. Accounts set up with an earlier build have no witness files and cannot take a new order.

If the log ever shows `COULD NOT BE WRITTEN TO EITHER MARKER FILE`, or the terminal stopped unexpectedly, do not submit until the account has been reviewed.

**Also read** `OPERATING_SAFETY.md` sections 1 and 9: remove every other order sender first.

Test ids here are `OWNER-T1` to `OWNER-T18`. The fault-injection script has its own cases, written `FI-T01` to `FI-T13`.

After every step, save timestamped screenshots or exports of the **Experts**, **Journal**, **Trade** and **History** tabs, and copies of `Common\Files\TickScalper\` and `MQL5\Files\TickScalper\`. Do not edit or delete the original files.

## Order

1. **OWNER-T12** on any account an earlier build ever used. Reading only.
2. **Setup** on a fresh, never-used DEMO account, with `STR1_PolicyBinding_Setup.mq5` (`PERSISTENCE_INTEGRITY.md` section 7). The owner supplies every value. Run `PREVIEW` first.
3. **OWNER-T1, T2, T2b (alerts, dialogs, timer), T3, T15.** No order can be sent.
4. **OWNER-T4 onwards**, one at a time, each only after its own approval.

A finished setup or an existing policy file does not enable T4 onwards.

## Tests that send no broker request

| ID | Test | How | Pass evidence |
|---|---|---|---|
| T12 | Old account files | First list, hash and copy the files. Then attach in `OBSERVE_ONLY` on each DEMO account used by the PR #22 line before `7fa8b99`, or by the #30→#34 chain up to `c1ad4f4` | Either INIT refused with `LEGACY_TIMESTAMP:` or another class from `PERSISTENCE_INTEGRITY.md` section 4, or a clean INIT **with a non-empty ledger**. INIT refused with `MISSING:` or `EMPTY_UNPROVEN:` means history may be lost, not that the account is clean. Hashes of the existing files are unchanged afterwards; a HALT marker may be added |
| T1 | Attach and observe | After setup, attach in `OBSERVE_ONLY` with periodic reconciliation on | `PERSISTENCE halt_active=false halt_sources=NONE consistency=CONSISTENT orphaned_reservations=0 setup_evidence=VALID journal_witness=VALID`, then `RUN NEW_ORDER_POSSIBLE_IN_THIS_START` and `CHART_RISK charts=0`. No login printed. No order or deal in History |
| T2 | Second instance refused | Attach a second harness on another chart, same account | `ANOTHER_INSTANCE_ACTIVE_FOR_THIS_ACCOUNT`. The second instance fails INIT |
| T3 | Preflight of a valid and an invalid leg | `InpAction=STR1_DEMO_PREFLIGHT_ONLY`, arm **off**, approval inputs **empty**. Run once with valid prices, once with the stop loss on the wrong side of the protected limit | Both: `chart_risk_inputs=VALID` and `run=NEW_ORDER_POSSIBLE_IN_THIS_START`. Valid leg: `static_geometry=VALID`. Invalid leg: `static_geometry=REJECTED reason=STATIC_GEOMETRY_STOP_LOSS_ON_WRONG_SIDE_OF_LIMIT`. Both: `reservation_created=false journal_written=false ordercheck_called=false ordersend_called=false`, ledger and journal hashes unchanged, nothing in Trade or History |
| T15 | Another terminal folder | With account A set up in terminal 1, attach in `OBSERVE_ONLY` in a second terminal installation | `RUN NO_NEW_ORDER` or `journal_witness` other than `VALID`. No HALT. Afterwards terminal 1 still reports `VALID` |

T3 does not depend on the broker's stops level: the prices themselves are invalid. It proves local validation only. Rejection by the broker's own `OrderCheck` cannot be induced safely and stays untested.

## Tests that send a real DEMO request

Each one needs the owner's separate, explicit approval **before** it is run. For a submit, the harness also requires all of these together:

- `InpArmedTestCase` naming the test (`T4` to `T9`);
- `InpArmedTestApproval` set to `OWNER_APPROVES_<case>_<instance id>`, so an approval cannot be reused for another test or another instance id;
- the manual arm, the submit phrase and Yes in the dialog;
- `InpChartRiskId` and `InpRiskPerTradePercent`;
- the matching policy, valid setup evidence and witnesses, consistent files, an unused run and no HALT.

**The submit dialog also allows this start to close the position at the 20% cap.** After a restart that permission is gone: start `PROTECT_CHART` while a position is open.

T17 also needs approval for its close by hand. The reconciliation itself sends nothing; its confirmation is the phrase, the typed numbers, the reason and the dialog.

A cancel (`T6`) has no approval input, because it only reduces exposure. It needs its own arm, phrase, exact intent id and dialog, and still needs the owner's approval before it is run.

| ID | Test | How | Pass evidence |
|---|---|---|---|
| T4 | Placement and working | Armed SUBMIT, trigger far from price | Journal `ACKNOWLEDGED → WORKING`. Trade tab shows a Stop-Limit with SL and a 300 s expiry. Same ticket |
| T5 | Expiry | Submit as in T4 and leave it to expire. Record the time it left the Trade tab, and initial and remaining volume in History | History state Expired. Remaining volume = initial volume. If the broker shows 0 instead, HALT is expected: stop and report. Journal `CANCELLED_NO_FILL`. Ledger `RELEASE_PENDING`. No HALT |
| T6 | Operator cancel | New intent, then armed `CANCEL_ONE_PENDING` | Remaining volume in History as in T5. One remove request. `CANCEL_REQUESTED → CANCEL_ACKNOWLEDGED → CANCELLED_NO_FILL`. A second cancel is refused once the first is acknowledged. After a missing answer, a new start with a new dialog may ask again while the broker still shows the order |
| T7 | Activation and full fill | Trigger near price, owner-supervised | Same ticket becomes Limit. `DEAL_ORDER` = ticket. Journal `PROTECTED`. Position has the server SL |
| T8 | Server SL/TP close (D2) | Let the position hit SL or TP. No harness close | Journal `CLOSED_CONFIRMED`. Ledger `RELEASE`. No permanent HALT |
| T9 | Restart recovery | Remove and re-attach, or restart the terminal, while WORKING, ACTIVATED and PROTECTED | Same journal state after restart. No new order or remove request in History. `RUN NO_NEW_ORDER ... ACCOUNT_ALREADY_HAD_ITS_RUN`. With an open position: an alert that this start may not close at the cap, until `PROTECT_CHART` is started |
| T10 | Partial fill (D1) | Only if the broker produces one. Not inducible at 0.01 | HALT latched. Full reservation kept. **No automatic remove request.** One operator cancel only |
| T11 | Lock contention (D6) | Hold the account journal open in another program during reconciliation | Success within about 80 ms, or a fail-closed reason. No duplicate request |
| T13 | Release protocol on a broker | After T5 and T8, remove and re-attach the harness | One `RELEASE_PENDING` or `RELEASE` line each, with an integer timestamp. The journal is final. A re-attach writes nothing new for those intents |
| T14 | Ownership by ticket and comment (`RESERVATION_RELEASE_PROTOCOL.md` section 4) | In T4 and T7, record `ORDER_COMMENT` before and after activation, and `ORDER_TICKET`, `DEAL_ORDER`, `DEAL_POSITION_ID`, `POSITION_IDENTIFIER` | Same ticket before and after activation. `DEAL_ORDER` = ticket. Comment `S1_` + 24 characters kept, or note exactly how Tickmill alters it |
| T16 | Close at the loss cap | Only if the owner wants it, on its own account. At 0.01 lot it needs a DEMO account with a very small starting balance; whether Tickmill offers one is unverified | At a net loss of 20%: `CHART_LOSS_CAP state=CAP_REACHED`, HALT stored, one closing deal with the chart's magic, position gone. Record the final loss in percent. Exactly one closing request, whatever the answer; if the position stays open, follow "What the log says and what to do" in `OPERATING_SAFETY.md` section 7 |
| T17 | Close by hand and reconcile | On account D: submit and fill as in T7. Close the position by hand in the Trade tab. Then: (a) let the harness reconcile; (b) within 60 seconds run `RECONCILE_CLOSED_POSITION`; (c) later run it and answer **No**; (d) run it again and answer **Yes**; (e) run it once more | (a) HALT, reservation kept, `EXIT_DIRECTION_REASON…`. (b) `TOO_SOON`. (c) `DECLINED`, nothing released. (d) Evidence equals the History tab deal by deal; `RECONCILED_BY_OWNER_HALT_KEPT`; one new `RELEASE` line, earlier ledger lines unchanged. (e) `ALREADY_RELEASED`. The chart register holds one line per decision. HALT active throughout, no request in History beyond your own. **Record the reason, magic number and comment that Tickmill shows for the exit deal** |
| T18 | Late fill | Not inducible on purpose at 0.01 lot. If a partial fill or a late fill ever appears | `LATE_FILL`, HALT, alert, **no closing deal of the harness** for the late part. Record order, deal and position numbers: they show whether Tickmill keeps the position number |

**Record as well, whenever they appear in History:** the type (Balance, Credit, Charge, Commission, …) and amount of every rebate, fee, swap or correction. The daily-loss rules depend on it.

## Covered offline instead

A restart in `SENDING`, an OrderSend timeout, conflicting position identity, failed releases and failed writes cannot be induced safely on a broker. The four native test scripts cover this (72, 238, 420 and 135 assertions, no account). That is simulated evidence, not broker evidence. The owner can repeat any of them on a terminal with no trading need: they write only under `TickScalper\FaultTest\` in both `Files` folders and make no trade calls.
