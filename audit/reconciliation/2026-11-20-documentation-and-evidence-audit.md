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

## Privacy / repository-history boundary

PR #16's proposed tree removes the screenshot that displayed an account login identifier and replaces the Journal with a redacted copy. **PR #16 is still open and unmerged**, so the current `main` tree still contains the originally submitted screenshot and unredacted Journal. The repository is private, but those files remain available to users who already have repository access until the correction is merged or another owner-approved action is taken.

A normal merge removes the sensitive files from the resulting tree; it does not erase the original blobs from prior Git commits. A complete history purge would require a coordinated history rewrite/force-push and any required clone/cache remediation. That destructive operation has **not** been performed or authorised in this audit. Do not claim the original account-identifying material has been purged from Git history.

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


## Supplementary build-provenance check — PR #17 documentation branch

The documentation-only companion [PR #17](https://github.com/Flux-web3/TickScalper/pull/17) triggered a successful build/regression workflow on final branch head `2b09cc315740bc1e963dd9738c29276991999409`: [run 44669021041](https://github.com/Flux-web3/TickScalper/actions/runs/44669021041). E0 source-policy passed 52/52; E1/E2 75/75; candidate 9/9; MetaEditor 5.0.0.6327 compiled all three targets with 0 errors / 0 warnings. [Artifact 14599237574](https://github.com/Flux-web3/TickScalper/actions/runs/44669021041/artifacts/14599237574) has 15/15 independently verified manifest hashes and byte counts. ZIP SHA-256: `1915c309ddc658f81249b6021ebd0f9d0e3f4b6dbe48dff87d50b2097c57ec7d`. Manifest source commit: `0f903973f90d871a1206b3fd633629a7b4d419a8` (the PR merge-context tree).

A byte-level comparison against PR #15's direct build artifact 14597014438 found all MQL5 source/include files in both manifests byte-identical, but the three generated EX5s are not byte-identical. Their artifact-specific hashes are:

| Target | PR #15 artifact 14597014438 | PR #17 artifact 14599237574 |
|---|---|---|
| E0 harness | `57F87527B8AD0D18B04DB4FA6CB1B629A17AAC9B9FF7270A8775D66378734DCD` | `37DA016A51555FCB73743CCCD2CD7CCBE485588704B914E683CA766EB7F7189F` |
| E1/E2 no-trade probe | `CD4F0FB50D2C18A07F2714B301101D0B4F5794C5EDB69E2065E50345714F49D1` | `9C42CAB1CBD6EEB5EAC0823CA6D999B27378BF11BB78FC8A030532EC28CAC569` |
| STR-01 candidate probe | `712F84FA4E4E98DD2047C914B466FF38B407AAAD7A57C8538C2D331EFB4E14FA` | `A47055CB2F9A7B3527C78FFE5316FA49CBED37B9983139BC3D98DE9960F74446` |

Both CI runs report the same MetaEditor/terminal version (5.0.0.6327) and 0/0 compile results. The cause of the binary byte differences has not been established. Treat each EX5 as bound to its own artifact/manifest; do not exchange binaries between packages or validate a file using another artifact's hash. The immediate owner synthetic candidate probe remains tied to PR #15 artifact 14597014438 and candidate hash `712F84FA4E4E98DD2047C914B466FF38B407AAAD7A57C8538C2D331EFB4E14FA`.
