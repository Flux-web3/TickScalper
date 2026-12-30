from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
CONTRACTS = (ROOT / "MQL5/Include/STR1/Execution/STR1_ExecutionContracts.mqh").read_text()
GOVERNOR = (ROOT / "MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text()
MARKET_ADAPTER = (ROOT / "MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text()
JOURNAL = (ROOT / "MQL5/Include/STR1/Execution/STR1_PendingOrderJournal.mqh").read_text()
PENDING_ADAPTER = (ROOT / "MQL5/Include/STR1/Execution/STR1_PendingStopLimitAdapter.mqh").read_text()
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


    def test_pending_submit_is_durable_one_shot_and_ordercheck_precedes_send(self):
        submit = PENDING_ADAPTER.split("bool SubmitPendingStopLimitOnce", 1)[1].split("bool CancelPendingOrderOnce", 1)[0]
        self.assertEqual(submit.count("STR1_SendToBroker("), 1)
        self.assertNotIn("OrderSendAsync(", submit)
        self.assertLess(submit.index("journal.StorePrepared"), submit.index("OrderCheck(request,check)"))
        self.assertLess(submit.index("OrderCheck(request,check)"), submit.index("governor.MarkSubmitted"))
        self.assertLess(submit.index("governor.MarkSubmitted"), submit.index("STR1_PENDING_SENDING"))
        self.assertLess(submit.index("STR1_PENDING_SENDING"), submit.index("STR1_SendToBroker(request,result,permitted)"))
        self.assertIn("PENDING_ORDER_SEND_OUTCOME_UNKNOWN", submit)
        self.assertIn("NEVER_RESEND", submit)

    def test_pending_order_request_uses_protected_stoplimit_fields_and_return(self):
        builder = PENDING_ADAPTER.split("bool BuildPendingRequest", 1)[1].split("void LatchUnknownAndHalt", 1)[0]
        for token in (
            "TRADE_ACTION_PENDING", "ORDER_TYPE_BUY_STOP_LIMIT",
            "ORDER_TYPE_SELL_STOP_LIMIT", "request.price=intent.pending_trigger_price",
            "request.stoplimit=intent.pending_limit_price",
            "request.type_filling=ORDER_FILLING_RETURN",
            "request.type_time=ORDER_TIME_SPECIFIED",
            "request.expiration=intent.pending_expiration",
            "intent.pending_limit_price,intent.stop_loss_price",
            "PENDING_REQUEST_WORST_CASE_RISK_EXCEEDS_RESERVATION",
        ):
            self.assertIn(token, builder)

    def test_pending_cancel_is_one_shot_and_cancel_ack_does_not_release_reservation(self):
        cancel = PENDING_ADAPTER.split("bool CancelPendingOrderOnce", 1)[1].split("bool ReconcilePendingOrder", 1)[0]
        self.assertEqual(cancel.count("STR1_SendToBroker("), 1)
        self.assertLess(cancel.index("STR1_PENDING_CANCEL_REQUESTED"), cancel.index("STR1_SendToBroker(request,result,permitted)"))
        self.assertIn("STR1_PENDING_CANCEL_ACKNOWLEDGED", cancel)
        self.assertIn("ORDER_ABSENCE_NOT_YET_CONFIRMED", cancel)
        self.assertNotIn("ReleasePendingNoFill", cancel)
        self.assertNotIn("ReleaseAfterFlatHistory", cancel)
        self.assertNotIn("record.state!=STR1_PENDING_UNKNOWN_HALTED", cancel)

    def test_pending_reconciliation_uses_active_history_deal_and_position_evidence(self):
        reconcile = PENDING_ADAPTER.split("bool ReconcilePendingOrder", 1)[1].split("bool ReconcileAll", 1)[0]
        for token in (
            "FindActiveOrder", "FindHistoryOrder", "ReconcileEntryDeals",
            "FindLivePosition", "ValidateFilledPositionRisk",
            "STR1_RELEASE_KIND_PENDING_NO_FILL", "STR1_RELEASE_KIND_FLAT_POSITION",
            "CommitReleaseThenJournal(",
            "STOP_LIMIT_PARTIAL_FILL_REQUIRES_RECONCILIATION",
            "PENDING_POST_FILL_SERVER_PROTECTION_FAILED",
        ):
            self.assertIn(token, reconcile)
        protocol = PENDING_ADAPTER.split("bool CommitReleaseThenJournal", 1)[1].split("bool RecoverPreparedWithoutSend", 1)[0]
        for call in ("governor.ReleasePendingNoFill(", "governor.ReleaseAfterFlatHistory(",
                     "governor.ReleasePreSend(", "governor.ReleaseCommitState("):
            self.assertIn(call, protocol)

    def test_no_fill_release_requires_exact_terminal_history_and_zero_active_order_deals_position(self):
        release = GOVERNOR.split("bool ReleasePendingNoFill", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        for token in (
            "ORDER_STATE_CANCELED", "ORDER_STATE_EXPIRED", "ORDER_STATE_REJECTED",
            "PENDING_NO_FILL_MATCHING_ORDER_STILL_ACTIVE",
            "PENDING_NO_FILL_ORDER_HAS_EXECUTED_DEAL",
            "PENDING_NO_FILL_MATCHING_POSITION_EXISTS",
            'AppendEvent(ledger_handle,"RELEASE_PENDING",row,0,reason)',
        ):
            self.assertIn(token, release)
        self.assertIn("ORDER_TYPE_BUY_LIMIT", release)
        self.assertIn("ORDER_TYPE_SELL_LIMIT", release)

    def test_activated_order_history_is_accepted_only_at_original_limit_price(self):
        release = GOVERNOR.split("bool ReleasePendingNoFill", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertIn("activated_limit_geometry", release)
        self.assertIn("intent.pending_limit_price", release)
        self.assertIn("ORDER_PRICE_OPEN", release)

    def test_journal_allows_close_only_after_filled_or_unknown_reconciled_state(self):
        transitions = JOURNAL.split("bool ValidTransition", 1)[1].split("bool SameImmutableFields", 1)[0]
        self.assertIn("case STR1_PENDING_PARTIAL_FILL:", transitions)
        self.assertIn("next==STR1_PENDING_CLOSED_CONFIRMED", transitions)
        self.assertIn("case STR1_PENDING_UNKNOWN_HALTED:", transitions)


    def test_recovery_keeps_the_original_broker_order_ticket(self):
        active = PENDING_ADAPTER.split("bool FindActiveOrder", 1)[1].split("bool FindHistoryOrder", 1)[0]
        history = PENDING_ADAPTER.split("bool FindHistoryOrder", 1)[1].split("bool ReconcileEntryDeals", 1)[0]
        self.assertIn("ulong expected_ticket=order_ticket", active)
        self.assertIn("candidate!=expected_ticket", active)
        self.assertIn("ulong expected_ticket=order_ticket", history)
        self.assertIn("candidate!=expected_ticket", history)
        self.assertIn("PENDING_ACTIVE_ORDER_TICKET_CHANGED_OR_COLLIDED_WITH_DURABLE_INTENT", active)
        self.assertIn("PENDING_HISTORY_ORDER_TICKET_COLLISION_FOR_DURABLE_INTENT", history)

    def test_identity_mismatch_is_not_treated_as_position_already_flat(self):
        reconcile = PENDING_ADAPTER.split("bool ReconcilePendingOrder", 1)[1].split("bool ReconcileAll", 1)[0]
        self.assertIn('if(!position_found && position_reason!="")', reconcile)
        self.assertIn("PENDING_POSITION_IDENTITY_OR_ENUMERATION_FAILURE", reconcile)
        post_fill = reconcile.split("bool position_found=FindLivePosition", 1)[1]
        self.assertLess(post_fill.index('if(!position_found && position_reason!="")'),
                        post_fill.index("STR1_RELEASE_KIND_FLAT_POSITION"))

    def test_native_compile_probe_includes_adapter_but_never_calls_it(self):
        self.assertIn("STR1_PendingStopLimitAdapter.mqh", PROBE)
        self.assertIn("pending_adapter_class_ready=true", PROBE)
        self.assertNotIn("SubmitPendingStopLimitOnce(", PROBE)
        self.assertNotIn("CancelPendingOrderOnce(", PROBE)


    def test_journal_replays_expired_orders_after_the_expiry_timestamp(self):
        parser = JOURNAL.split("bool ParseRecord", 1)[1].split("bool LoadRecords", 1)[0]
        self.assertIn("row.expiration_time<=row.intent_created_at", parser)
        self.assertNotIn("row.expiration_time<=row.updated_at", parser)

    def test_filled_terminal_order_must_match_approved_volume(self):
        reconcile = PENDING_ADAPTER.split("bool ReconcilePendingOrder", 1)[1].split("bool ReconcileAll", 1)[0]
        self.assertIn("history_state==ORDER_STATE_FILLED", reconcile)
        self.assertIn("PENDING_FILLED_ORDER_VOLUME_DOES_NOT_MATCH_APPROVED_VOLUME", reconcile)
        self.assertIn("confirmed_volume_step*0.51", reconcile)

    def test_stoplimit_sl_and_tp_both_obey_broker_minimum_distance(self):
        builder = PENDING_ADAPTER.split("bool BuildPendingRequest", 1)[1].split("void LatchUnknownAndHalt", 1)[0]
        self.assertIn("PENDING_REQUEST_SERVER_SLTP_DISTANCE_INVALID", builder)
        self.assertIn("take_profit_points<(double)stops_level+1.0", builder)
        risk = GOVERNOR.split('if(intent.entry_kind==STR1_ENTRY_STOP_LIMIT)', 1)[1].split("double volume_min", 1)[0]
        self.assertIn("STOP_LIMIT_TAKE_PROFIT_DISTANCE_BELOW_BROKER_MINIMUM", risk)

    def test_contract_version_reflects_stoplimit_entry_fields(self):
        self.assertIn('#define STR1_EXEC_CONTRACT_VERSION "1.1.0"', CONTRACTS)
        self.assertIn('#define STR1_EXEC_SCHEMA_VERSION   "STR1_EXEC_CORE_0.2"', CONTRACTS)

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


    def test_failed_reservation_release_never_hides_pending_intent_as_terminal(self):
        submit = PENDING_ADAPTER.split("bool SubmitPendingStopLimitOnce", 1)[1].split("bool CancelPendingOrderOnce", 1)[0]
        preflight = submit.split("if(!BuildPendingRequest", 1)[1].split("report.request_quote_time_msc", 1)[0]
        ordercheck = submit.split("if(!check_ok || check.retcode!=0)", 1)[1].split("// The E2 reservation", 1)[0]
        recovery = PENDING_ADAPTER.split("if(record.state==STR1_PENDING_PREPARED)", 1)[1].split("if(record.state==STR1_PENDING_PROTECTED)", 1)[0]
        for block in (preflight, ordercheck):
            self.assertIn("if(!CommitReleaseThenJournal(", block)
            self.assertLess(block.index("STR1_RELEASE_KIND_PRE_SEND"), block.index("STR1_PENDING_ABORTED"))
            self.assertIn("STR1_EXEC_MANUAL_INTERVENTION", block)
        self.assertIn("RecoverPreparedWithoutSend(", recovery)
        prepared = PENDING_ADAPTER.split("bool RecoverPreparedWithoutSend", 1)[1].split("bool SubmitPendingStopLimitOnce", 1)[0]
        self.assertIn("STR1_RELEASE_KIND_PRE_SEND", prepared)
        self.assertLess(prepared.index("STR1_RELEASE_KIND_PRE_SEND"), prepared.index("STR1_PENDING_ABORTED"))
        # Recovery itself never releases: without a committed release it halts and returns first.
        guard = prepared.split("if(!CommitReleaseThenJournal(", 1)[0]
        self.assertIn("governor.ReleaseCommitState(intent_id,STR1_RELEASE_KIND_PRE_SEND,0,evidence)!=\n"
                      "         STR1_RELEASE_COMMITTED ||", guard)
        self.assertIn("MatchingOrderOrPositionExists(", guard)
        self.assertIn('EnableMasterKillSwitch("PREPARED_OUTCOME_UNCERTAIN"', guard)
        self.assertIn("return false;", guard)
        self.assertNotIn("journal.Update(", guard)
        self.assertNotIn("governor.Release", guard.replace("governor.ReleaseCommitState(", ""))
        protocol = PENDING_ADAPTER.split("bool CommitReleaseThenJournal", 1)[1].split("bool RecoverPreparedWithoutSend", 1)[0]
        # A release that is not committed in the ledger latches HALT and returns
        # before any terminal journal write: the PREPARED record is retained.
        not_committed = protocol.index("RELEASE_NOT_COMMITTED_HALTED_RESERVATION_RETAINED")
        self.assertLess(protocol.index("governor.ReleasePreSend("), not_committed)
        self.assertLess(not_committed, protocol.index("journal.Update("))
        self.assertIn('"RESERVATION_RELEASE_NOT_COMMITTED"', protocol)

if __name__ == "__main__":
    unittest.main()
