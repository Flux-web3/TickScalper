# TickScalper research foundation

This package is an offline, deterministic research layer. It does not connect to MT5, import trading APIs, create TradeIntents, or place, modify, or close orders.

## First implementation slice

- Canonical single-instrument quote CSV ingestion with source sequence preservation.
- A pure STR-03 micro-pullback continuation candidate detector.
- Chronological train / validation / test partitions with timestamp-group boundaries and a configurable embargo.
- Strict broker-specific cost-model validation. Missing cost inputs block cost-aware evaluation; no defaults are silently invented.
- Append-only, hash-bound experiment events. An event is written once and cannot be overwritten.

## Canonical quote CSV

The header and order are exact:

    time_msc,sequence,bid,ask,last,volume,volume_real,flags

Each file contains exactly one instrument and one broker-server feed. Record instrument, broker, server, account currency, source range, symbol specification and export provenance in the experiment metadata. The source sequence is a monotonically increasing integer assigned from the original export order. It disambiguates records sharing the same millisecond.

Identical quote rows are retained when their source sequence differs. Do not deduplicate by timestamp, price, or flags. This is essential for replay parity. Quote arrivals are not executed trade volume; STR-03 does not infer traded volume from quote count.

## Cost model

Provide a separate broker-specific JSON cost model with the full fields defined in costs.py and the schema. Ask/bid execution is the price convention, so the quoted spread is already represented by entry and exit sides and must not be subtracted a second time. Commission, other per-side fees, slippage and swap are explicit. A missing or unverified input makes the run incomplete; zero is a value only when supported by broker evidence.

## Experiment provenance

Every event binds the exact source commit, dataset SHA-256, cost-model SHA-256, configuration SHA-256 and strategy version. Events are stored as immutable files under one experiment directory with monotonically increasing sequence numbers. Record failed, rejected and incomplete runs too; do not overwrite them with later results.

## STR-01 / STR-02 concurrent DEMO baseline

Use the [baseline capture template](STR01_STR02_DEMO_BASELINE_CAPTURE_TEMPLATE.md) for every Tickmill-Demo run. Record each instrument and strategy independently, capture the exact EX5/build hashes, market/execution evidence and full reservation/HALT reconciliation. An unresolved reservation, pending order, unknown outcome, missing protective stop or latched HALT makes the run incomplete; never delete the ledger or force-clear HALT to manufacture a clean result.

## Research protocol

1. Freeze the baseline STR-01/02 build and record the matching DEMO build identity.
2. Capture Tickmill-Demo observations separately from historical feeds or other brokers.
3. Validate canonical data and broker cost evidence before calculating net performance.
4. Use chronological splits. Set embargo_ms at least as large as the maximum feature/label overlap or holding horizon used by the evaluated model.
5. Select parameters on training data, use validation for limited selection, and touch the final holdout only after the model/configuration is frozen.
6. Compare STR-03 with STR-02 on identical instruments, data, periods, execution assumptions and cost snapshots.
7. Keep all research output non-trading. Integration requires a separate review, tests, feature flag disabled by default, and the existing shared risk/execution controls.

The command-line runner composes candidate generation, chronological splitting and replay; see the run instructions below. The deterministic replay simulator is documented in [SIMULATOR_SPEC_v0.1.0.md](specs/SIMULATOR_SPEC_v0.1.0.md). It applies next-quote entry, bid/ask execution, adverse slippage, explicit fees, stop/trailing/max-hold exits, optional evidence-backed swap rollovers, MAE/MFE, net expectancy, net profit factor and realized-equity drawdown. It is a research fill approximation—not a broker-terminal emulator or a profitability claim.

## Run the complete chronological STR-03 replay

The command-line runner consumes one canonical quote CSV, its mandatory MT5 exporter metadata sidecar, one evidence-backed broker cost JSON and one strict run-config JSON. Before any candidate generation it verifies the sidecar against the CSV and cost model: Tickmill-Demo server, symbol, account currency, exact record count, first/last timestamp, trade tick size and tick value. It pins the sidecar SHA-256 in the report and experiment event details. A missing or mismatched sidecar blocks the run.

~~~bash
PYTHONPATH=research/src python -m tickscalper_research.cli \
  --quotes ./data/tickmill-eurusd-quotes.csv \
  --metadata ./data/tickmill-eurusd-quotes.meta.json \
  --cost-model ./data/tickmill-eurusd-costs.json \
  --config ./configs/str03-run.json \
  --source-commit FULL_40_CHARACTER_SOURCE_COMMIT \
  --output ./reports/str03-run-001.json \
  --experiment-dir ./experiments
~~~

Validate the run configuration against the str03-run-config.schema.json schema. All replay and strategy parameters are explicit; there are no hidden strategy defaults in the CLI configuration. Use a unique experiment ID for every run. Reusing an ID is rejected because experiment events are append-only.

The runner evaluates the same frozen STR-03 configuration separately on train, validation and test partitions. Do not tune parameters against the test partition and rerun until it looks favourable. Freeze the strategy configuration using training/validation evidence before treating the test partition as a final holdout. The report includes sample counts, candidates, rejected signals, closed trades, any censored open position and metric definitions described in the simulator specification.

Synthetic quotes used by unit tests are only fixtures. They are not Tickmill market data, broker cost evidence or strategy performance evidence.

## Matched STR-02 baseline

The research package now includes a non-trading mirror of the active v0.1.6 STR-02 tick-pullback candidate state machine. Its implementation contract and source mapping are recorded in [STR02_PARITY_SPEC_v0.1.0.md](specs/STR02_PARITY_SPEC_v0.1.0.md). The matched comparison API evaluates STR-02 and STR-03 on the same instrument data, chronological partitions, broker cost model, replay lot, stops, holding time and cooldown. Keep the same configuration fixed across the validation/test comparison; the API does not select a winning strategy or promote either strategy.

The STR-02 candidate mirror is source-derived but is not yet certified by an MT5 per-tick golden-trace parity run. The next parity gate is to compare its armed/reset/candidate timestamps and reason codes against a captured exact-build EA trace before using its comparative statistics for a strategy decision.

## Run the matched STR-02 vs STR-03 comparison

The comparison runner reads the same canonical quote CSV, its mandatory MT5 exporter metadata sidecar, the same broker-specific cost model and a strict matched-comparison config. The sidecar must match the CSV and cost-model instrument, Tickmill-Demo server, account currency, record count, actual time bounds, tick size and tick value. Its SHA-256 is pinned in the comparison report. STR-02 uses the source-derived v0.1.6 candidate mirror; STR-03 uses the separately specified research candidate. Both receive identical chronological partitions and the same replay volume, execution prices, slippage, commissions, stops, trailing rules, maximum holding time and entry cooldown.

~~~bash
PYTHONPATH=research/src python -m tickscalper_research.compare_cli \
  --quotes ./data/tickmill-eurusd-quotes.csv \
  --metadata ./data/tickmill-eurusd-quotes.meta.json \
  --cost-model ./data/tickmill-eurusd-costs.json \
  --config ./configs/matched-str02-str03.json \
  --source-commit FULL_40_CHARACTER_SOURCE_COMMIT \
  --output ./reports/matched-str02-str03-001.json \
  --experiment-dir ./experiments
~~~

Validate the JSON config against [matched-str02-str03-config.schema.json](schemas/matched-str02-str03-config.schema.json). The STR-02 values should reflect the exact reference EA Inputs and effective chart-wide spread gate for the captured build. The STR-03 configuration is a research parameter set, not an optimized default. Freeze it using training/validation evidence before interpreting the holdout test. Both candidate generators are non-trading; simulated fills are not MT5 execution evidence.

The comparison report shows candidate counts, rejected signals, closed trades, any censored position, per-strategy costs and PnL metrics, and the STR-03-minus-STR-02 differences. The report is not a strategy promotion decision. A higher candidate count or training net PnL is not sufficient evidence of an incremental edge.

## Capture broker-native Tickmill-Demo quote history from MT5

The research-only Script source is [ExportTickscalperTickHistory.mq5](mt5/Scripts/ExportTickscalperTickHistory.mq5).

**Compiled Script artifact:** the [native MetaEditor exporter workflow](https://github.com/Flux-web3/TickScalper/actions/workflows/str03-mt5-exporter.yml) publishes the EX5, source, compiler log and SHA-256 manifest as `TickScalper-ReadOnly-History-Exporter`. Use the artifact from a successful run whose source commit matches the exporter source you intend to run. Local MetaEditor compilation is also supported. It is not an Expert Advisor and has no order, position or trade-management functions. It runs only on a DEMO account whose company contains "Tickmill" and whose exact server is \`Tickmill-Demo\`.

1. Copy the \`.mq5\` file into \`MQL5/Scripts/TickScalperResearch/\` under the MT5 data folder, open it in MetaEditor, compile it and confirm **0 errors / 0 warnings**. Run it from Navigator → Scripts, not as an EA.
2. Select the exact broker Market Watch symbol in \`InpSymbol\`. Leave it blank to use the chart symbol.
3. Set `InpExporterSourceCommit` and `InpExporterEx5Sha256` from the matching compile manifest as described below. Set inclusive UTC Unix epoch-millisecond values for \`InpFromUtcEpochMs\` and \`InpToUtcEpochMs\`. Do not enter local time or broker-server wall time. Example conversion in PowerShell:

~~~powershell
([DateTimeOffset]::Parse("2026-12-01T00:00:00Z")).ToUnixTimeMilliseconds()
~~~

4. Choose a new \`InpOutputBaseName\` for each capture. Existing final or partial output names are never overwritten. Keep the same symbol/server/time range in one capture.
5. Allow the terminal to synchronize the requested tick history. The Script retries explicit history timeouts and recursively divides saturated ranges. If it cannot prove a range complete—including a buffer-saturated one-millisecond range—it fails closed and does not publish a final CSV.

Successful output is written beneath the terminal's \`MQL5/Files/\` directory as \`<base>.csv\` and \`<base>.meta.json\`. The CSV header is the canonical research format. The metadata file records the exact symbol, broker server, account currency, requested and actual range, record count, terminal build and symbol trading specification. Copy both files out of the terminal folder and retain them unchanged.

Before importing, verify the CSV and metadata hashes, for example:

~~~powershell
Get-FileHash .\\<base>.csv -Algorithm SHA256
Get-FileHash .\\<base>.meta.json -Algorithm SHA256
~~~

The export contains the full quote snapshots supplied by \`CopyTicksRange(..., COPY_TICKS_ALL, ...)\`. Record count is **quote/tick-record count**, not executed trade volume or order-book depth. The exporter does not calculate commission, other fees, slippage, swap or historical cost schedules. Populate the separate cost model only from broker/account evidence; the current tick-value snapshot in the metadata must not be assumed constant over history without verification. See the official [CopyTicksRange reference](https://www.mql5.com/en/docs/series/copyticksrange) and [MQL5 file sandbox reference](https://www.mql5.com/en/docs/files).

If MT5 or Windows is forcibly closed during export, partial files may remain. Do not feed a \`.partial.csv\` file into the research runner. Verify the failed run, then use a new output base name; never rename a partial file to appear complete.

**Exporter build identity is required.** In the Script inputs, set `InpExporterSourceCommit` to `source_commit` and `InpExporterEx5Sha256` to `ex5_sha256` from the `compile-manifest.json` in the exact successful native exporter artifact you installed. Do not use the artifact ZIP digest in place of the EX5 hash. The Script refuses to export unless both lowercase hashes are valid, and writes them into the metadata sidecar. This binds each dataset to the actual compiled exporter source and binary without hard-coding a self-referential hash into the EX5.