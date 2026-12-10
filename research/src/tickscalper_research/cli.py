from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from .backtest import ReplayConfig, SwapRollover
from .costs import load_cost_model
from .dataset import load_quote_csv, sha256_file
from .metadata import load_mt5_export_metadata, verify_mt5_export_metadata
from .pipeline import build_str03_research_report
from .registry import append_experiment_event
from .str03 import STR03Config

_SAFE_EXPERIMENT_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,69}$")
_SHA1 = re.compile(r"^[0-9a-f]{40}$")
_ROOT_FIELDS = {
    "experiment_id",
    "train_fraction",
    "validation_fraction",
    "embargo_ms",
    "strategy",
    "replay",
}
_STRATEGY_FIELDS = {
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


def _require_exact_fields(payload: dict[str, Any], expected: set[str], label: str) -> None:
    missing = expected - payload.keys()
    extra = payload.keys() - expected
    if missing or extra:
        raise ValueError(
            f"{label} fields mismatch; missing={sorted(missing)}, extra={sorted(extra)}"
        )


def load_run_config(path: str | Path) -> tuple[str, float, float, int, STR03Config, ReplayConfig]:
    with Path(path).open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError("run config must be a JSON object")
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

    strategy_payload = payload["strategy"]
    replay_payload = payload["replay"]
    if not isinstance(strategy_payload, dict) or not isinstance(replay_payload, dict):
        raise ValueError("strategy and replay must be JSON objects")
    _require_exact_fields(strategy_payload, _STRATEGY_FIELDS, "strategy")
    _require_exact_fields(replay_payload, _REPLAY_FIELDS, "replay")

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

    strategy_config = STR03Config(**strategy_payload)
    replay_config = ReplayConfig(**replay_values)
    return (
        experiment_id,
        float(train_fraction),
        float(validation_fraction),
        embargo_ms,
        strategy_config,
        replay_config,
    )


def _event(
    *,
    experiment_id: str,
    sequence: int,
    event_type: str,
    status: str,
    recorded_at_utc: str,
    source_commit: str,
    dataset_sha256: str,
    cost_model_sha256: str,
    config_sha256: str,
    result_sha256: str | None,
    instrument: str,
    broker_server: str,
    details: str,
    strategy_id: str = "STR-03",
    strategy_version: str = "0.1.0",
) -> dict[str, Any]:
    return {
        "schema_version": "1.0",
        "event_id": f"{experiment_id}-{sequence:02d}-{event_type.lower().replace('_', '-')}",
        "experiment_id": experiment_id,
        "sequence": sequence,
        "event_type": event_type,
        "status": status,
        "recorded_at_utc": recorded_at_utc,
        "strategy_id": strategy_id,
        "strategy_version": strategy_version,
        "source_commit": source_commit,
        "dataset_sha256": dataset_sha256,
        "cost_model_sha256": cost_model_sha256,
        "config_sha256": config_sha256,
        "result_sha256": result_sha256,
        "instrument": instrument,
        "broker_server": broker_server,
        "details": details,
    }


def _utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def run_cli(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Run an offline, chronological STR-03 quote replay."
    )
    parser.add_argument("--quotes", required=True, help="Canonical quote CSV")
    parser.add_argument("--metadata", required=True, help="Required MT5 exporter metadata sidecar JSON")
    parser.add_argument("--cost-model", required=True, help="Evidence-backed broker cost JSON")
    parser.add_argument("--config", required=True, help="Strict STR-03 research run JSON")
    parser.add_argument("--source-commit", required=True, help="Full 40-character source commit SHA")
    parser.add_argument("--output", required=True, help="New JSON report path; existing files are not overwritten")
    parser.add_argument("--experiment-dir", required=True, help="Root directory for immutable experiment event records")
    args = parser.parse_args(argv)

    try:
        if not _SHA1.fullmatch(args.source_commit):
            raise ValueError("--source-commit must be a full 40-character lowercase Git SHA")

        quotes_path = Path(args.quotes)
        metadata_path = Path(args.metadata)
        cost_path = Path(args.cost_model)
        config_path = Path(args.config)
        output_path = Path(args.output)
        experiment_root = Path(args.experiment_dir)

        ticks = load_quote_csv(quotes_path)
        costs = load_cost_model(cost_path)
        export_metadata = load_mt5_export_metadata(metadata_path)
        verify_mt5_export_metadata(ticks, export_metadata, costs)
        (
            experiment_id,
            train_fraction,
            validation_fraction,
            embargo_ms,
            strategy_config,
            replay_config,
        ) = load_run_config(config_path)

        dataset_hash = sha256_file(quotes_path)
        metadata_hash = sha256_file(metadata_path)
        cost_hash = sha256_file(cost_path)
        config_hash = sha256_file(config_path)

        common_event_fields = {
            "experiment_id": experiment_id,
            "recorded_at_utc": _utc_now(),
            "source_commit": args.source_commit,
            "dataset_sha256": dataset_hash,
            "cost_model_sha256": cost_hash,
            "config_sha256": config_hash,
            "instrument": costs.symbol,
            "broker_server": costs.server,
        }
        append_experiment_event(
            experiment_root,
            _event(
                **common_event_fields,
                sequence=1,
                event_type="EXPERIMENT_CREATED",
                status="CREATED",
                result_sha256=None,
                details="Immutable STR-03 replay experiment created.",
            ),
        )
        append_experiment_event(
            experiment_root,
            _event(
                **{**common_event_fields, "recorded_at_utc": _utc_now()},
                sequence=2,
                event_type="RUN_STARTED",
                status="RUNNING",
                result_sha256=None,
                details=f"Canonical quote CSV, verified MT5 metadata sidecar sha256={metadata_hash}, cost model and run configuration loaded.",
            ),
        )

        try:
            report = build_str03_research_report(
                ticks,
                costs=costs,
                strategy_config=strategy_config,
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
                import os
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

            import hashlib
            result_hash = hashlib.sha256(output_bytes).hexdigest()
            append_experiment_event(
                experiment_root,
                _event(
                    **{**common_event_fields, "recorded_at_utc": _utc_now()},
                    sequence=3,
                    event_type="RUN_COMPLETED",
                    status="COMPLETE",
                    result_sha256=result_hash,
                    details=f"STR-03 chronological replay report written; metadata_sha256={metadata_hash}; result_sha256={result_hash}.",
                ),
            )
        except Exception as exc:
            append_experiment_event(
                experiment_root,
                _event(
                    **{**common_event_fields, "recorded_at_utc": _utc_now()},
                    sequence=3,
                    event_type="RUN_FAILED",
                    status="FAILED",
                    result_sha256=None,
                    details=f"{type(exc).__name__}: {str(exc)[:400]}",
                ),
            )
            raise

        print(
            json.dumps(
                {
                    "status": "COMPLETE",
                    "experiment_id": experiment_id,
                    "output": str(output_path),
                    "result_sha256": result_hash,
                    "export_metadata_sha256": metadata_hash,
                },
                sort_keys=True,
            )
        )
        return 0
    except Exception as exc:
        print(f"research run failed: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(run_cli())