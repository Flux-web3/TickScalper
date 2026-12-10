from __future__ import annotations

import json
import os
import re
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

_SAFE_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$")
_SHA256 = re.compile(r"^[0-9a-f]{64}$")
_SHA1 = re.compile(r"^[0-9a-f]{40}$")
_EVENT_STATUS = {
    "EXPERIMENT_CREATED": "CREATED",
    "RUN_STARTED": "RUNNING",
    "RUN_COMPLETED": "COMPLETE",
    "RUN_FAILED": "FAILED",
    "RUN_REJECTED": "REJECTED",
    "RUN_INCOMPLETE": "INCOMPLETE",
}
_REQUIRED = {
    "schema_version",
    "event_id",
    "experiment_id",
    "sequence",
    "event_type",
    "status",
    "recorded_at_utc",
    "strategy_id",
    "strategy_version",
    "source_commit",
    "dataset_sha256",
    "cost_model_sha256",
    "config_sha256",
    "result_sha256",
    "instrument",
    "broker_server",
    "details",
}


def validate_experiment_event(event: dict[str, Any]) -> None:
    if not isinstance(event, dict) or event.keys() != _REQUIRED:
        missing = _REQUIRED - event.keys() if isinstance(event, dict) else _REQUIRED
        extra = event.keys() - _REQUIRED if isinstance(event, dict) else set()
        raise ValueError(
            "invalid event fields; missing=" + ",".join(sorted(missing))
            + "; extra=" + ",".join(sorted(extra))
        )
    if event["schema_version"] != "1.0":
        raise ValueError("unsupported schema_version")
    for field in ("event_id", "experiment_id"):
        if not isinstance(event[field], str) or not _SAFE_ID.fullmatch(event[field]):
            raise ValueError(f"{field} is not a safe identifier")
    if not isinstance(event["sequence"], int) or isinstance(event["sequence"], bool) or event["sequence"] < 1:
        raise ValueError("sequence must be a positive integer")
    if not isinstance(event["event_type"], str) or event["event_type"] not in _EVENT_STATUS:
        raise ValueError("unsupported event_type")
    if not isinstance(event["status"], str) or event["status"] != _EVENT_STATUS[event["event_type"]]:
        raise ValueError("event status does not match event_type")
    if not isinstance(event["recorded_at_utc"], str):
        raise ValueError("recorded_at_utc must be an ISO-8601 string")
    try:
        captured = datetime.fromisoformat(event["recorded_at_utc"].replace("Z", "+00:00"))
    except ValueError as exc:
        raise ValueError("recorded_at_utc must be ISO-8601") from exc
    if captured.tzinfo is None or captured.utcoffset() != timedelta(0):
        raise ValueError("recorded_at_utc must be expressed in UTC (Z or +00:00)")
    for field in ("strategy_id", "strategy_version", "instrument", "broker_server", "details"):
        if not isinstance(event[field], str) or not event[field].strip():
            raise ValueError(f"{field} is required")
    if not isinstance(event["source_commit"], str) or not _SHA1.fullmatch(event["source_commit"]):
        raise ValueError("source_commit must be a full 40-character Git SHA")
    for field in ("dataset_sha256", "cost_model_sha256", "config_sha256"):
        if not isinstance(event[field], str) or not _SHA256.fullmatch(event[field]):
            raise ValueError(f"{field} must be a lowercase SHA-256")
    result_hash = event["result_sha256"]
    if result_hash is not None and (
        not isinstance(result_hash, str) or not _SHA256.fullmatch(result_hash)
    ):
        raise ValueError("result_sha256 must be null or a lowercase SHA-256")
    if event["event_type"] == "RUN_COMPLETED" and result_hash is None:
        raise ValueError("completed runs require a result_sha256")


def append_experiment_event(root: str | Path, event: dict[str, Any]) -> Path:
    validate_experiment_event(event)
    experiment_dir = Path(root) / event["experiment_id"]
    experiment_dir.mkdir(parents=True, exist_ok=True)

    # One file per sequence, opened exclusively. Existing evidence is never overwritten.
    target = experiment_dir / f"{event['sequence']:06d}.json"
    if target.exists():
        raise FileExistsError(f"experiment event already exists: {target.name}")

    existing_sequences: list[int] = []
    for existing_path in experiment_dir.glob("*.json"):
        if not existing_path.stem.isdigit():
            raise ValueError(f"unexpected file in experiment event directory: {existing_path.name}")
        try:
            previous_event = json.loads(existing_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise ValueError(f"unreadable prior experiment event: {existing_path.name}") from exc
        if previous_event.get("event_id") == event["event_id"]:
            raise ValueError("event_id must be unique within an experiment")
        existing_sequences.append(int(existing_path.stem))

    expected_sequence = max(existing_sequences, default=0) + 1
    if event["sequence"] != expected_sequence:
        raise ValueError(f"event sequence must be the next value: {expected_sequence}")

    payload = (json.dumps(event, sort_keys=True, separators=(",", ":")) + "\n").encode("utf-8")
    descriptor = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(payload)
            handle.flush()
            os.fsync(handle.fileno())
    except Exception:
        try:
            target.unlink(missing_ok=True)
        finally:
            raise
    return target