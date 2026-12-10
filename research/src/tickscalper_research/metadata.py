from __future__ import annotations

import json
import math
import re
from dataclasses import dataclass
from pathlib import Path

from .costs import CostModel
from .dataset import QuoteTick, validate_tick_order


_REQUIRED = {
    "schema_version",
    "exporter_version",
    "exporter_source_commit",
    "exporter_ex5_sha256",
    "broker_company",
    "broker_server",
    "account_currency",
    "instrument",
    "timestamp_unit",
    "from_utc_epoch_ms",
    "to_utc_epoch_ms",
    "first_tick_time_msc",
    "last_tick_time_msc",
    "record_count",
    "copy_mode",
    "same_millisecond_records_preserved",
    "trade_tick_size",
    "tick_value_per_lot",
    "contract_size",
    "digits",
    "volume_min",
    "volume_step",
    "volume_max",
    "execution_mode",
    "filling_mode_flags",
    "terminal_build",
}


@dataclass(frozen=True, slots=True)
class MT5ExportMetadata:
    schema_version: str
    exporter_version: str
    exporter_source_commit: str
    exporter_ex5_sha256: str
    broker_company: str
    broker_server: str
    account_currency: str
    instrument: str
    timestamp_unit: str
    from_utc_epoch_ms: int
    to_utc_epoch_ms: int
    first_tick_time_msc: int
    last_tick_time_msc: int
    record_count: int
    copy_mode: str
    same_millisecond_records_preserved: bool
    trade_tick_size: float
    tick_value_per_lot: float
    contract_size: float
    digits: int
    volume_min: float
    volume_step: float
    volume_max: float
    execution_mode: int
    filling_mode_flags: int
    terminal_build: int


def _positive_integer(payload: dict, name: str, *, allow_zero: bool = False) -> int:
    value = payload[name]
    if not isinstance(value, int) or isinstance(value, bool):
        raise ValueError(f"metadata {name} must be an integer")
    if value < (0 if allow_zero else 1):
        raise ValueError(f"metadata {name} is outside its allowed range")
    return value


def _finite_positive(payload: dict, name: str) -> float:
    value = payload[name]
    if (
        not isinstance(value, (int, float))
        or isinstance(value, bool)
        or not math.isfinite(value)
        or value <= 0
    ):
        raise ValueError(f"metadata {name} must be a finite positive number")
    return float(value)


def load_mt5_export_metadata(path: str | Path) -> MT5ExportMetadata:
    with Path(path).open("r", encoding="utf-8-sig") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError("MT5 export metadata must be a JSON object")

    missing = _REQUIRED - payload.keys()
    extra = payload.keys() - _REQUIRED
    if missing or extra:
        raise ValueError(
            "MT5 metadata fields mismatch; "
            f"missing={sorted(missing)}, extra={sorted(extra)}"
        )

    for name in (
        "schema_version",
        "exporter_version",
        "broker_company",
        "broker_server",
        "account_currency",
        "instrument",
        "timestamp_unit",
        "copy_mode",
    ):
        if not isinstance(payload[name], str) or not payload[name].strip():
            raise ValueError(f"metadata {name} must be a non-empty string")

    if payload["schema_version"] != "1.0":
        raise ValueError("unsupported MT5 export metadata schema version")
    if not isinstance(payload["exporter_source_commit"], str) or not re.fullmatch(r"[0-9a-f]{40}", payload["exporter_source_commit"]):
        raise ValueError("metadata exporter_source_commit must be a lowercase 40-character Git SHA")
    if not isinstance(payload["exporter_ex5_sha256"], str) or not re.fullmatch(r"[0-9a-f]{64}", payload["exporter_ex5_sha256"]):
        raise ValueError("metadata exporter_ex5_sha256 must be a lowercase SHA-256")
    if payload["timestamp_unit"] != "unix_epoch_milliseconds_utc":
        raise ValueError("metadata timestamps must be UTC Unix epoch milliseconds")
    if payload["copy_mode"] != "COPY_TICKS_ALL":
        raise ValueError("metadata copy_mode must be COPY_TICKS_ALL")
    if payload["same_millisecond_records_preserved"] is not True:
        raise ValueError("metadata must confirm same-millisecond record preservation")

    for name in (
        "from_utc_epoch_ms",
        "to_utc_epoch_ms",
        "first_tick_time_msc",
        "last_tick_time_msc",
        "record_count",
        "digits",
        "execution_mode",
        "filling_mode_flags",
        "terminal_build",
    ):
        _positive_integer(
            payload,
            name,
            allow_zero=name in {"digits", "execution_mode", "filling_mode_flags"},
        )

    if payload["to_utc_epoch_ms"] < payload["from_utc_epoch_ms"]:
        raise ValueError("metadata requested time range is reversed")
    if payload["first_tick_time_msc"] < payload["from_utc_epoch_ms"]:
        raise ValueError("metadata first tick precedes requested range")
    if payload["last_tick_time_msc"] > payload["to_utc_epoch_ms"]:
        raise ValueError("metadata last tick exceeds requested range")
    if payload["last_tick_time_msc"] < payload["first_tick_time_msc"]:
        raise ValueError("metadata actual tick range is reversed")
    if payload["digits"] > 12:
        raise ValueError("metadata digits exceeds supported precision")

    for name in (
        "trade_tick_size",
        "tick_value_per_lot",
        "contract_size",
        "volume_min",
        "volume_step",
        "volume_max",
    ):
        _finite_positive(payload, name)
    if payload["volume_max"] < payload["volume_min"]:
        raise ValueError("metadata volume_max must be >= volume_min")

    return MT5ExportMetadata(**payload)


def verify_mt5_export_metadata(
    ticks: tuple[QuoteTick, ...] | list[QuoteTick],
    metadata: MT5ExportMetadata,
    costs: CostModel,
) -> None:
    ordered = validate_tick_order(ticks)
    if metadata.broker_company.lower().find("tickmill") < 0:
        raise ValueError("MT5 metadata broker_company is not Tickmill")
    if metadata.broker_server != "Tickmill-Demo":
        raise ValueError("MT5 metadata must identify the Tickmill-Demo server")
    if metadata.broker_server != costs.server:
        raise ValueError("metadata broker server does not match the cost model")
    if metadata.instrument != costs.symbol:
        raise ValueError("metadata instrument does not match the cost model symbol")
    if metadata.account_currency != costs.account_currency:
        raise ValueError("metadata account currency does not match the cost model")
    if metadata.record_count != len(ordered):
        raise ValueError("metadata record_count does not match the CSV row count")
    if metadata.first_tick_time_msc != ordered[0].time_msc:
        raise ValueError("metadata first_tick_time_msc does not match the first CSV record")
    if metadata.last_tick_time_msc != ordered[-1].time_msc:
        raise ValueError("metadata last_tick_time_msc does not match the last CSV record")
    if ordered[0].time_msc < metadata.from_utc_epoch_ms:
        raise ValueError("CSV first record precedes metadata requested range")
    if ordered[-1].time_msc > metadata.to_utc_epoch_ms:
        raise ValueError("CSV last record exceeds metadata requested range")

    if not math.isclose(
        metadata.trade_tick_size,
        costs.tick_size,
        rel_tol=1e-12,
        abs_tol=1e-15,
    ):
        raise ValueError("metadata trade_tick_size does not match the cost model")
    if not math.isclose(
        metadata.tick_value_per_lot,
        costs.tick_value_per_lot,
        rel_tol=1e-9,
        abs_tol=1e-12,
    ):
        raise ValueError("metadata tick_value_per_lot does not match the cost model")