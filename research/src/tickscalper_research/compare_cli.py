from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

from .backtest import ReplayConfig, SwapRollover
from .cli import _event, _require_exact_fields, _utc_now
from .costs import load_cost_model
from .dataset import load_quote_csv, sha256_file
from .metadata import load_mt5_export_metadata, verify_mt5_export_metadata
from .pipeline import build_matched_strategy_comparison_report
from .registry import append_experiment_event
from .str02 import STR02Config
from .str03 import STR03Config

_SAFE_EXPERIMENT_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,69}$")
_SHA1 = re.compile(r"^[0-9a-f]{40}$")
_ROOT_FIELDS = {
    "experiment_id",
    "train_fraction",
    "validation_fraction",
    "embargo_ms",
    "str02",
    "str03",
    "replay",
}
_STR02_FIELDS = {
    "lookback_changes",
    "min_impulse_ticks",
    "min_directional_persistence",
    "min_velocity_ticks_per_second",
    "max_spread_ticks",
    "max_intertick_gap_ms",
    "max_feature_horizon_ms",
    "min_pullback_ticks",
    "max_pullback_ticks",
    "resume_ticks",
    "setup_max_age_ms",
}
_STR03_FIELDS = {
    "impulse_lookback_changes",
    "min_impulse_displacement_ticks",
    "min_impulse_persistence",
    "min_pullback_quotes",
    "max_pullback_quotes",
    "min_pullback_depth_fraction",
    "max_pullback_depth_fraction",
    "breakout_buffer_ticks",
    "max_setup_age_ms",
    "max_spread_ticks",
    "max_intertick_gap_ms",
}
_REPLAY_FIELDS = {
    "instrument",
    "broker_server",
    "volume_lots",
    "starting_equity_currency",
    "initial_stop_ticks",
    "trailing_activation_ticks",
    "trailing_distance_ticks",
    "trailing_step_ticks",
    "max_holding_ms",
    "max_spread_ticks",
    "max_entry_gap_ms",
    "entry_cooldown_ms",
    "swap_rollovers",
    "swap_schedule_complete",
}


def load_comparison_config(
    path: str | Path,
) -> tuple[str, float, float, int, STR02Config, STR03Config, ReplayConfig]:
    with Path(path).open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError("comparison config must be a JSON object")
    _require_exact_fields(payload, _ROOT_FIELDS, "root")

    experiment_id = payload["experiment_id"]
    if not isinstance(experiment_id, str) or not _SAFE_EXPERIMENT_ID.fullmatch(experiment_id):
        raise ValueError("experiment_id must be a safe identifier of at most 70 characters")

    train_fraction = payload["train_fraction"]
    validation_fraction = payload["validation_fraction"]
    embargo_ms = payload["embargo_ms"]
    if (
        not isinstance(train_fraction, (int, float)) or isinstance(train_fraction, bool)
        or not isinstance(validation_fraction, (int, float)) or isinstance(validation_fraction, bool)
    ):
        raise ValueError("train_fraction and validation_fraction must be JSON numbers")
    if not isinstance(embargo_ms, int) or isinstance(embargo_ms, bool) or embargo_ms < 0:
        raise ValueError("embargo_ms must be a non-negative integer")

    str02_payload = payload["str02"]
    str03_payload = payload["str03"]
    replay_payload = payload["replay"]
    if not all(isinstance(item, dict) for item in (str02_payload, str03_payload, replay_payload)):
        raise ValueError("str02, str03 and replay must be JSON objects")

    _require_exact_fields(str02_payload, _STR02_FIELDS, "str02")
    _require_exact_fields(str03_payload, _STR03_FIELDS, "str03")
    _require_exact_fields(replay_payload, _REPLAY_FIELDS, "replay")
    str02_config = STR02Config(**str02_payload)
    str03_config = STR03Config(**str03_payload)

    replay_values = dict(replay_payload)
    rollover_payload = replay_values["swap_rollovers"]
    if not isinstance(rollover_payload, list):
        raise ValueError("swap_rollovers must be a JSON array")
    rollovers: list[SwapRollover] = []
    for index, item in enumerate(rollover_payload):
        if not isinstance(item, dict) or set(item) != {"time_msc", "multiplier"}:
            raise ValueError(
                f"swap_rollovers[{index}] must contain exactly time_msc and multiplier"
            )
        rollovers.append(SwapRollover(**item))
    replay_values["swap_rollovers"] = tuple(rollovers)
    replay_config = ReplayConfig(**replay_values)

    return (
        experiment_id,
        float(train_fraction),
        float(validation_fraction),
        embargo_ms,
        str02_config,
        str03_config,
        replay_config,
    )


def run_comparison_cli(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Run a matched offline STR-02 vs STR-03 chronological replay."
    )
    parser.add_argument("--quotes", required=True, help="Canonical single-instrument quote CSV")
    parser.add_argument("--metadata", required=True, help="Required MT5 exporter metadata sidecar JSON")
    parser.add_argument("--cost-model", required=True, help="Evidence-backed broker cost JSON")
    parser.add_argument("--config", required=True, help="Strict matched-comparison JSON")
    parser.add_argument("--source-commit", required=True, help="Full 40-character source commit SHA")
    parser.add_argument("--output", required=True, help="New JSON report path; existing files are not overwritten")
    parser.add_argument("--experiment-dir", required=True, help="Root directory for immutable experiment events")
    args = parser.parse_args(argv)

    experiment_id: str | None = None
    event_fields: dict[str, Any] | None = None
    events_started = False
    try:
        if not _SHA1.fullmatch(args.source_commit):
            raise ValueError("--source-commit must be a full 40-character lowercase Git SHA")

        quotes_path = Path(args.quotes)
        metadata_path = Path(args.metadata)
        cost_path = Path(args.cost_model)
        config_path = Path(args.config)
        output_path = Path(args.output)
        event_root = Path(args.experiment_dir)

        ticks = load_quote_csv(quotes_path)
        costs = load_cost_model(cost_path)
        export_metadata = load_mt5_export_metadata(metadata_path)
        verify_mt5_export_metadata(ticks, export_metadata, costs)
        (
            experiment_id,
            train_fraction,
            validation_fraction,
            embargo_ms,
            str02_config,
            str03_config,
            replay_config,
        ) = load_comparison_config(config_path)

        dataset_hash = sha256_file(quotes_path)
        metadata_hash = sha256_file(metadata_path)
        cost_hash = sha256_file(cost_path)
        config_hash = sha256_file(config_path)
        strategy_id = "STR-02-v0.1.6-vs-STR-03-v0.1.0"
        strategy_version = "0.1.0"
        event_fields = {
            "experiment_id": experiment_id,
            "source_commit": args.source_commit,
            "dataset_sha256": dataset_hash,
            "cost_model_sha256": cost_hash,
            "config_sha256": config_hash,
            "instrument": costs.symbol,
            "broker_server": costs.server,
            "strategy_id": strategy_id,
            "strategy_version": strategy_version,
        }

        append_experiment_event(
            event_root,
            _event(
                **event_fields,
                sequence=1,
                event_type="EXPERIMENT_CREATED",
                status="CREATED",
                recorded_at_utc=_utc_now(),
                result_sha256=None,
                details=f"Matched STR-02/STR-03 chronological replay created; verified MT5 metadata sha256={metadata_hash}.",
            ),
        )
        append_experiment_event(
            event_root,
            _event(
                **event_fields,
                sequence=2,
                event_type="RUN_STARTED",
                status="RUNNING",
                recorded_at_utc=_utc_now(),
                result_sha256=None,
                details=f"Matched replay inputs loaded; verified MT5 metadata sha256={metadata_hash}; both strategies use identical cost and execution assumptions.",
            ),
        )
        events_started = True

        try:
            report = build_matched_strategy_comparison_report(
                ticks,
                costs=costs,
                str02_config=str02_config,
                str03_config=str03_config,
                replay_config=replay_config,
                train_fraction=train_fraction,
                validation_fraction=validation_fraction,
                embargo_ms=embargo_ms,
                experiment_id=experiment_id,
                source_commit=args.source_commit,
                dataset_sha256=dataset_hash,
                cost_model_sha256=cost_hash,
                config_sha256=config_hash,
                export_metadata_sha256=metadata_hash,
            )
            output_bytes = (
                json.dumps(report, sort_keys=True, indent=2, allow_nan=False) + "\n"
            ).encode("utf-8")

            output_path.parent.mkdir(parents=True, exist_ok=True)
            descriptor = None
            output_created = False
            try:
                descriptor = os.open(
                    output_path,
                    os.O_WRONLY | os.O_CREAT | os.O_EXCL,
                    0o600,
                )
                output_created = True
                with os.fdopen(descriptor, "wb") as handle:
                    descriptor = None
                    handle.write(output_bytes)
                    handle.flush()
                    os.fsync(handle.fileno())
            except Exception:
                if descriptor is not None:
                    os.close(descriptor)
                if output_created:
                    output_path.unlink(missing_ok=True)
                raise

            result_hash = hashlib.sha256(output_bytes).hexdigest()
            append_experiment_event(
                event_root,
                _event(
                    **event_fields,
                    sequence=3,
                    event_type="RUN_COMPLETED",
                    status="COMPLETE",
                    recorded_at_utc=_utc_now(),
                    result_sha256=result_hash,
                    details=f"Matched STR-02/STR-03 report written; metadata_sha256={metadata_hash}; result_sha256={result_hash}.",
                ),
            )
        except Exception as exc:
            append_experiment_event(
                event_root,
                _event(
                    **event_fields,
                    sequence=3,
                    event_type="RUN_FAILED",
                    status="FAILED",
                    recorded_at_utc=_utc_now(),
                    result_sha256=None,
                    details=f"{type(exc).__name__}: {str(exc)[:400]}",
                ),
            )
            raise

        print(json.dumps({
            "status": "COMPLETE",
            "experiment_id": experiment_id,
            "comparison_id": report["comparison_id"],
            "output": str(output_path),
            "result_sha256": result_hash,
            "export_metadata_sha256": metadata_hash,
        }, sort_keys=True))
        return 0
    except Exception as exc:
        print(f"comparison run failed: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(run_comparison_cli())