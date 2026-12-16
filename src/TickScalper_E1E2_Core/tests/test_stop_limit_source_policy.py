from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
CONTRACTS = (ROOT / "MQL5/Include/STR1/Execution/STR1_ExecutionContracts.mqh").read_text()
GOVERNOR = (ROOT / "MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text()
MARKET_ADAPTER = (ROOT / "MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text()
JOURNAL = (ROOT / "MQL5/Include/STR1/Execution/STR1_PendingOrderJournal.mqh").read_text()
PROBE = (ROOT / "MQL5/Scripts/STR1_StopLimitLifecycle_CompileProbe.mq5").read_text()
MODEL = (ROOT / "model/stop_limit_lifecycle.py").read_text()


class StopLimitSourcePolicyTests(unittest.TestCase):
    def test_versioned_stop_limit_intent_fields_are_in_shared_contract(self):
        self.assertIn("STR1_ENTRY_STOP_LIMIT", CONTRACTS)
        self.assertIn("pending_trigger_price", CONTRACTS)
        self.assertIn("pending_limit_price", CONTRACTS)
        self.assertIn("pending_expiration", CONTRACTS)

    def test_pending_prices_and_expiry_are_bound_into_intent_fingerprint(self):
        fingerprint = GOVERNOR.split("string IntentFingerprint", 1)[1].split("bool BeginTransaction", 1)[0]
        for field in ("entry_kind", "pending_trigger_price", "pending_limit_price", "pending_expiration"):
            self.assertIn("intent." + field, fingerprint)

    def test_pending_risk_reservation_uses_protected_limit_not_current_market_quote(self):
        risk = GOVERNOR.split("ENUM_ORDER_TYPE order_type=(intent.side", 1)[1].split("double volume_min", 1)[0]
        self.assertIn("intent.pending_limit_price", risk)
        self.assertIn("STOP_LIMIT_GEOMETRY_TICK_ALIGNMENT_EXPIRY_OR_DEVIATION_INVALID", risk)
        self.assertIn("SYMBOL_ORDER_STOP_LIMIT", risk)
        self.assertIn("SYMBOL_EXPIRATION_SPECIFIED", risk)

    def test_server_side_stop_and_take_profit_are_validated_from_protected_limit(self):
        risk = GOVERNOR.split('if(intent.entry_kind==STR1_ENTRY_STOP_LIMIT)', 1)[1].split("double volume_min", 1)[0]
        self.assertIn("STOP_LIMIT_SERVER_PROTECTION_GEOMETRY_INVALID", risk)
        self.assertIn("intent.stop_loss_price>=entry", risk)
        self.assertIn("intent.take_profit_price<=entry", risk)

    def test_post_fill_gate_enforces_stop_limit_price_cap_and_partial_volume(self):
        filled = GOVERNOR.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        self.assertIn("confirmed_filled_volume", filled)
        self.assertIn("intent.pending_limit_price", filled)
        self.assertIn("live_entry>intent.pending_limit_price", filled)
        self.assertIn("live_entry<intent.pending_limit_price", filled)

    def test_existing_market_adapter_rejects_stop_limit_intents(self):
        market = MARKET_ADAPTER.split("bool BuildMarketRequest", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        self.assertIn("MARKET_ADAPTER_REJECTS_NON_MARKET_ENTRY_INTENT", market)
        self.assertIn("intent.entry_kind!=STR1_ENTRY_MARKET", market)

    def test_pending_journal_is_account_scoped_and_exclusive(self):
        self.assertIn("BuildAccountKey()", JOURNAL)
        self.assertIn("FILE_COMMON", JOURNAL)
        self.assertIn("m_lock_path", JOURNAL)
        self.assertIn("PENDING_JOURNAL_LOCK_UNAVAILABLE", JOURNAL)

    def test_pending_journal_persists_complete_recovery_and_risk_binding(self):
        for field in (
            "intent_id", "strategy_id", "strategy_version", "reference_bid",
            "reference_ask", "source_quote_time_msc", "trigger_price",
            "limit_price", "stop_loss_price", "take_profit_price",
            "intent_created_at", "intent_expires_at", "expiration_time",
            "risk_policy_fingerprint", "intent_fingerprint", "reserved_risk",
            "reserved_margin", "order_ticket", "filled_volume",
            "position_identifier", "position_ticket",
        ):
            self.assertIn(field, JOURNAL)

    def test_pending_journal_is_append_only_and_flushes_snapshots(self):
        self.assertIn("FileSeek(journal_handle,0,SEEK_END)", JOURNAL)
        self.assertIn("FileWriteString(journal_handle,line+", JOURNAL)
        self.assertIn("FileFlush(journal_handle)", JOURNAL)
        self.assertNotIn("FileDelete(", JOURNAL)
        self.assertNotIn("FileOpen(m_journal_path,FILE_WRITE", JOURNAL)

    def test_pending_journal_replays_and_lists_unresolved_records(self):
        self.assertIn("LoadRecords", JOURNAL)
        self.assertIn("GetAll(", JOURNAL)
        self.assertIn("HasUnresolvedRecords", JOURNAL)
        self.assertIn("PENDING_JOURNAL_MUTABLE_FIELDS_OR_TRANSITION_INVALID", JOURNAL)

    def test_journal_rejects_overfill_and_non_monotonic_state(self):
        self.assertIn("filled_volume>row.volume", JOURNAL)
        self.assertIn("parsed.filled_volume+0.00000001<prior.filled_volume", JOURNAL)
        self.assertIn("ValidTransition(prior.state,parsed.state)", JOURNAL)

    def test_journal_never_sends_or_modifies_broker_orders(self):
        for api in ("OrderSend(", "OrderSendAsync(", "OrderModify(", "OrderDelete(",
                    "PositionModify(", "PositionClose("):
            self.assertNotIn(api, JOURNAL)

    def test_compile_probe_does_not_initialise_journal_or_trade(self):
        self.assertIn("compile_only=true", PROBE)
        self.assertIn("journal_init_not_called=true", PROBE)
        for api in ("Init(", "OrderCheck(", "OrderSend(", "OrderSendAsync(",
                    "PositionModify(", "PositionClose("):
            self.assertNotIn(api, PROBE)

    def test_reference_model_keeps_acknowledgement_distinct_from_fill(self):
        self.assertIn("State.ACKNOWLEDGED", MODEL)
        self.assertIn("State.FILLED_UNPROTECTED", MODEL)
        self.assertIn("DEAL_ARRIVED_BEFORE_ORDER_TICKET_CORRELATION", MODEL)

    def test_reference_model_requires_terminal_confirmation_before_no_fill_release(self):
        self.assertIn("no_fill_release_allowed", MODEL)
        self.assertIn("terminal_order_confirmed", MODEL)
        self.assertIn("active_order_confirmed", MODEL)

    def test_reference_model_has_cap_sl_tp_restart_and_partial_fill_guards(self):
        for guard in (
            "FILL_BREACHED_PROTECTED_LIMIT_PRICE",
            "PARTIAL_FILL_REQUIRES_RECONCILIATION",
            "SERVER_STOP_MISSING_OR_MISMATCH",
            "RECOVERY_ORDER_MISSING_OR_AMBIGUOUS",
            "POSITION_MISSING_WITHOUT_EXIT_HISTORY",
        ):
            self.assertIn(guard, MODEL)


if __name__ == "__main__":
    unittest.main()
