# TickScalper documentation and owner-evidence audit — 20 November 2026

## Verdict

**PASS — unarmed Tickmill-Demo identity/attachment preflight only, for EURUSD and XAUUSD.** Both E0 summaries contain one readiness event, `NOT_ARMED_NO_TRADE`, `arm_execution=false`, zero order/deal/position identifiers and zero requested/filled volume.

This is not an E0 order-lifecycle pass. Negative preflight tests, supervised paired BUY/SELL, close/History reconciliation and E1/E2 terminal runtime remain NOT RUN.

## Scope

Reviewed the current repository README, evidence instructions and runbook, PR #7–#15 metadata, PR #15 Actions logs and artifact, owner E0 Experts/Journal/settings/CSV/lock evidence, and the TickScalper Notion engineering home and active execution, strategy, instrument, QA, roadmap, broker and community pages.

## Owner E0 findings

| Check | EURUSD | XAUUSD |
|---|---|---|
| Run ID | `PRE-EURUSD-01` | `PRE-XAUUSD-01` |
| Experts state | `READY_UNARMED` | `READY_UNARMED` |
| Identity | Tickmill Ltd / Tickmill-Demo / DEMO | Tickmill Ltd / Tickmill-Demo / DEMO |
| Summary result | `NOT_ARMED_NO_TRADE` | `NOT_ARMED_NO_TRADE` |
| Events | 1 readiness event | 1 readiness event |
| Order/deal/position tickets | Zero | Zero |

The Journal contains an earlier Tickmill-Live connection before the later Tickmill-Demo login. The EA readiness/identity lines follow DEMO authorization. The whole Journal is not a DEMO-only session.

## Corrections applied in this audit branch

- Corrected the misleading XAUUSD settings filename to `pre-xauusd-01.set`; no EURUSD `.set` was received.
- Redacted account identifiers, public IPs and the local Windows terminal path from the shared Journal.
- Removed the unredacted screenshot because the terminal title exposed an account login identifier.
- Added a run-level evidence review and separated unarmed identity acceptance from the order lifecycle.
- Corrected root documentation and the evidence workflow to match the EA's actual producer layout: one `T_<TesterId>` directory with Run-ID-specific CSV files, not separate nested Run-ID directories.

## Provenance and timestamp limitations

- The owner submission has a harness build ID but no attached EX5 SHA-256 or source commit. Binary provenance is **UNVERIFIED**.
- Corresponding Experts and CSV `server_time` values differ by approximately one hour. Preserve raw values; record local/broker timezone and DST context before latency analysis.
- Archived `ACTIVE_*.lock` files do not establish an active terminal or live file handle.
- Zero stop/spread/cost values and zero requested volume are expected for the intentionally unarmed preflight, not approved trade inputs.

## Latest CI evidence — separate from owner run

PR #15 head `d4176acf218d95c0549cdea80773ac400af3e6e8` passed [run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406). E1/E2 source-policy: 75/75; candidate source-policy: 9/9. MetaEditor 5.0.0.6327 compiled E0, E1/E2 and candidate synthetic probes with 0 errors / 0 warnings.

Artifact [14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438) contains 15 manifest entries, all hash/byte-count verified. ZIP SHA-256: `d3796846929a90bbba275e9d7ba7623a77fd7f61eb8eda25ae6cd946ffb958a6`. The manifest source commit `6f8263e333c6b5c658b6afe08287dd677c7f6b55` is the CI pull-request merge-context tree, not the branch-head SHA. Compilation did not execute the candidate probe in the owner's terminal.

## Acceptance status

| Gate | State |
|---|---|
| E0 unarmed identity/attachment on both symbols | **PASS** |
| E0 negative preflight | NOT RUN |
| E0 paired supervised DEMO BUY/SELL lifecycle | NOT RUN |
| Owner-run attached EX5/source provenance | UNVERIFIED |
| E1/E2 source-policy | **PASS — 75/75** |
| Candidate source-policy | **PASS — 9/9** |
| E0/E1-E2/candidate native compile | **PASS — 0 errors / 0 warnings** |
| E1/E2 owner-terminal runtime | NOT RUN |
| Candidate synthetic probe inside owner MT5 | NOT RUN |
| STR-01 DEMO replay / profile-specific quality review | NOT RUN |
| Parameter calibration / net edge / protective exits | NOT COMPLETE |
| STR-01 TradeIntent integration | NOT STARTED |
| Integrated continuous DEMO EA | NOT IMPLEMENTED |
| Community 48-hour test | NOT APPROVED |
| LIVE execution / profitability | NOT APPROVED / NOT PROVEN |

## Next actions

1. Run the candidate synthetic probe in the owner's terminal and retain complete Experts output.
2. Replay separate Tickmill DEMO EURUSD/XAUUSD captures and review each data profile.
3. Calibrate strategy parameters, executable-side costs, expected net edge and protective exits using chronological/out-of-sample evidence.
4. Complete E0 negative tests and paired order lifecycle; complete E1/E2 runtime acceptance.
5. Integrate only through TradeIntent → E2 → E1, then owner-validate a continuous DEMO EA before considering community distribution.

## Audit limits

This audit did not send broker orders, rerun the EA, execute the synthetic probe in MT5, recover the exact attached EX5, inspect new position-history evidence or establish profitability. These gates remain open.
