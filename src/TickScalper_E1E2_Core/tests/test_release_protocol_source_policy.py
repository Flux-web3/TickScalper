"""Source-policy pins for the durable, idempotent reservation-release protocol.

These complement the native MQL5 fault-injection script
(MQL5/Scripts/STR1_ReleaseProtocol_FaultInjectionTests.mq5), which executes the
real ledger/journal/protocol code offline. Python cannot execute MQL5; these
tests only pin the structure the native tests exercised.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXEC = ROOT / "MQL5" / "Include" / "STR1" / "Execution"
GOVERNOR = (EXEC / "STR1_AccountRiskGovernor.mqh").read_text()
JOURNAL = (EXEC / "STR1_PendingOrderJournal.mqh").read_text()
ADAPTER = (EXEC / "STR1_PendingStopLimitAdapter.mqh").read_text()
CONTRACTS = (EXEC / "STR1_ExecutionContracts.mqh").read_text()
FAULT_SCRIPT = (ROOT / "MQL5" / "Scripts" / "STR1_ReleaseProtocol_FaultInjectionTests.mq5").read_text()

PROTOCOL = ADAPTER.split("bool CommitReleaseThenJournal", 1)[1].split("bool RecoverPreparedWithoutSend", 1)[0]
COMMIT_STATE = GOVERNOR.split("int ReleaseCommitState", 1)[1].split("#ifdef STR1_FAULT_INJECTION", 1)[0]
APPEND_EVENT = GOVERNOR.split("bool AppendEvent", 1)[1].split("bool AppendHaltEvent", 1)[0] \
    if "bool AppendHaltEvent" in GOVERNOR else GOVERNOR.split("bool AppendEvent", 1)[1][:3000]


def strip_fault_blocks(text):
    return re.sub(r"#ifdef STR1_FAULT_INJECTION.*?#endif", "", text, flags=re.S)


class LedgerTimestampFormat(unittest.TestCase):
    def test_event_timestamp_is_written_as_integer_epoch(self):
        # Regression: (string)TimeTradeServer() renders "YYYY.MM.DD hh:mm:ss",
        # which replay rejects; every ledger became unreadable after one event.
        self.assertNotIn("(string)TimeTradeServer()+\"|\"+(string)position_id", GOVERNOR)
        self.assertNotIn("(string)event_time", GOVERNOR)
        self.assertIn('StringFormat("%I64d",(long)event_time)+"|"+(string)position_id', GOVERNOR)

    def test_replay_requires_integer_epoch(self):
        self.assertIn('fields[12]!=StringFormat("%I64d",(long)event_time)', GOVERNOR)


class ShortWrites(unittest.TestCase):
    def test_ledger_event_append_rejects_short_write(self):
        self.assertIn("written==0 || written<expected", APPEND_EVENT)
        self.assertIn("LEDGER_APPEND_WRITE_FAILED_OR_SHORT", APPEND_EVENT)

    def test_halt_event_append_rejects_short_write(self):
        self.assertIn("HALT_EVENT_APPEND_WRITE_FAILED_OR_SHORT", GOVERNOR)

    def test_journal_append_rejects_short_write(self):
        self.assertIn("written==0 || written<expected", JOURNAL)


class ReleaseProvenance(unittest.TestCase):
    def test_reservation_records_release_event_in_memory_only(self):
        struct = CONTRACTS.split("struct STR1_Reservation", 1)[1].split("};", 1)[0]
        self.assertIn("release_event", struct)
        self.assertIn("release_prior_state", struct)
        # On-disk ledger width is unchanged (14 fields).
        self.assertIn("count!=14 || fields[0]!=STR1_RISK_LEDGER_SCHEMA", GOVERNOR)

    def test_replay_sets_release_event_for_both_release_kinds(self):
        self.assertIn('rows[index].release_event="RELEASE";', GOVERNOR)
        self.assertIn('rows[index].release_event="RELEASE_PENDING";', GOVERNOR)

    def test_commit_state_is_read_only_and_fails_closed(self):
        self.assertNotIn("AppendEvent(", COMMIT_STATE)
        self.assertNotIn("AppendHaltEvent(", COMMIT_STATE)
        self.assertIn("if(!loaded) return STR1_RELEASE_CONFLICT;", COMMIT_STATE)
        self.assertIn("RELEASE_COMMIT_STATE_RESERVATION_NOT_FOUND", COMMIT_STATE)
        self.assertIn("RELEASE_COMMIT_STATE_CONFLICTING_RELEASE_RECORD", COMMIT_STATE)
        self.assertIn("rows[index].position_identifier==position_id", COMMIT_STATE)


class ProtocolOrdering(unittest.TestCase):
    def test_commit_state_is_read_before_any_release(self):
        first_state = PROTOCOL.index("governor.ReleaseCommitState(")
        for call in ("governor.ReleasePreSend(", "governor.ReleasePendingNoFill(",
                     "governor.ReleaseAfterFlatHistory("):
            self.assertLess(first_state, PROTOCOL.index(call))

    def test_conflict_halts_before_release_or_journal(self):
        conflict = PROTOCOL.index("RELEASE_CONFLICT_HALTED_RECORD_RETAINED")
        self.assertLess(conflict, PROTOCOL.index("governor.ReleasePreSend("))
        self.assertLess(conflict, PROTOCOL.index("journal.Update("))

    def test_committed_release_is_never_repeated(self):
        self.assertIn("if(!prior_commit)", PROTOCOL)
        self.assertLess(PROTOCOL.index("if(!prior_commit)"), PROTOCOL.index("governor.ReleasePreSend("))

    def test_failed_release_is_rechecked_and_never_assumed(self):
        block = PROTOCOL.split("if(!released)", 1)[1].split("string journal_reason", 1)[0]
        self.assertIn("governor.ReleaseCommitState(", block)
        self.assertIn("!=STR1_RELEASE_COMMITTED", block)
        self.assertIn('"RESERVATION_RELEASE_NOT_COMMITTED"', block)

    def test_journal_completion_failure_halts_and_keeps_record_non_terminal(self):
        tail = PROTOCOL.split("journal.Update(", 1)[1]
        self.assertIn('"RELEASE_COMMITTED_JOURNAL_COMPLETION_PENDING"', tail)
        self.assertIn("return false;", tail.split('outcome=(prior_commit', 1)[0])

    def test_definitive_rejection_is_never_released_during_recovery(self):
        self.assertIn("RELEASE_KIND_NOT_RELEASABLE_DURING_RECOVERY", PROTOCOL)

    def test_protocol_never_clears_halt_rebinds_policy_or_touches_broker(self):
        code = re.sub(r"//[^\n]*", "", PROTOCOL)
        for forbidden in (r"ClearMasterKillSwitch\s*\(", r"RebindAccountRiskPolicy\s*\(",
                          r"\bOrderSend(Async)?\s*\(", r"PositionClose\s*\(", r"TRADE_ACTION_"):
            self.assertIsNone(re.search(forbidden, code), forbidden)

    def test_every_adapter_release_goes_through_protocol(self):
        body = ADAPTER.split("bool RecoverPreparedWithoutSend", 1)[1]
        for call in ("governor.ReleasePreSend(", "governor.ReleasePendingNoFill(",
                     "governor.ReleaseAfterFlatHistory("):
            self.assertNotIn(call, body, call)
        self.assertEqual(ADAPTER.count("governor.ReleaseDefinitiveRejection("), 1)

    def test_sending_restart_completes_only_committed_rejection_without_exposure(self):
        block = ADAPTER.split("if(record.state==STR1_PENDING_SENDING)", 1)[1].split(
            "PENDING_RESTART_WHILE_SENDING_OUTCOME_UNKNOWN", 1)[0]
        self.assertIn("STR1_RELEASE_KIND_DEFINITIVE_REJECT", block)
        self.assertIn("==STR1_RELEASE_COMMITTED", block)
        self.assertIn("!MatchingOrderOrPositionExists(intent.symbol,intent.magic_number)", block)


class OwnershipFailClosed(unittest.TestCase):
    def test_ticketless_history_comment_mismatch_is_ambiguous(self):
        history = ADAPTER.split("bool FindHistoryOrder", 1)[1].split("bool ReconcileEntryDeals", 1)[0]
        self.assertIn("PENDING_HISTORY_ORDER_COMMENT_MISMATCH_OWNERSHIP_AMBIGUOUS", history)
        self.assertLess(history.index("COMMENT_MISMATCH_OWNERSHIP_AMBIGUOUS"),
                        history.index("if(!correlated) continue;"))

    def test_comment_fits_broker_limit(self):
        self.assertIn('return "S1_"+StringSubstr(intent.intent_id,0,24);', ADAPTER)


class FaultSeamIsolation(unittest.TestCase):
    TEST_SCRIPTS = ("STR1_ReleaseProtocol_FaultInjectionTests.mq5",
                    "STR1_PersistenceIntegrity_FaultInjectionTests.mq5",
                    "STR1_Lifecycle_FaultInjectionTests.mq5",
                    "STR1_HarnessActions_FaultInjectionTests.mq5")
    PRODUCTION = [p for p in (ROOT / "MQL5").rglob("*.mq*")
                  if not p.name.endswith("_FaultInjectionTests.mq5")]

    def test_only_the_fault_script_defines_the_seam(self):
        for path in self.PRODUCTION:
            self.assertNotIn("#define STR1_FAULT_INJECTION", path.read_text(errors="ignore"), str(path))
        self.assertIn("#define STR1_FAULT_INJECTION", FAULT_SCRIPT)

    def test_seam_symbols_exist_only_inside_ifdef_blocks(self):
        for text in (GOVERNOR, JOURNAL, CONTRACTS, ADAPTER,
                     (EXEC / "STR1_SetupAudit.mqh").read_text(),
                     (EXEC / "STR1_PolicySetup.mqh").read_text()):
            outside = strip_fault_blocks(text)
            for symbol in ("InitForFaultTest", "g_str1_faults", "STR1_FaultTake", "FaultTest"):
                self.assertNotIn(symbol, outside)

    def test_test_account_include_is_empty_without_the_seam(self):
        text = (EXEC / "STR1_FaultTestAccount.mqh").read_text()
        outside = re.sub(r"#ifdef STR1_FAULT_INJECTION.*#endif // STR1_FAULT_INJECTION", "", text, flags=re.S)
        left = [line for line in outside.splitlines() if line.strip() and not line.startswith("//")]
        self.assertEqual(left, ["#ifndef STR1_FAULT_TEST_ACCOUNT_MQH", "#define STR1_FAULT_TEST_ACCOUNT_MQH",
                                "#endif // STR1_FAULT_TEST_ACCOUNT_MQH"])

    def test_fault_script_never_reaches_broker_paths(self):
        for forbidden in ("OrderSend", "OrderSendAsync", "CTrade", "SubmitPendingStopLimitOnce",
                          "CancelPendingOrderOnce", "ReconcilePendingOrder(", "ReconcileAll(",
                          "PositionClose", "ClearMasterKillSwitch", "RebindAccountRiskPolicy"):
            self.assertNotIn(forbidden, FAULT_SCRIPT)

    def test_fault_files_are_isolated_from_production_paths(self):
        self.assertIn('"TickScalper\\\\FaultTest\\\\SharedRisk"', GOVERNOR)
        self.assertIn('"TickScalper\\\\FaultTest\\\\PendingOrders"', JOURNAL)

    def test_no_file_delete_based_lock_recovery(self):
        # The only FileDelete calls remove the renamed copies of the markers
        # after a completed operator clear. No lock, instance or ledger file is ever
        # deleted to "recover" a lock.
        for text in (GOVERNOR, JOURNAL, ADAPTER, FAULT_SCRIPT):
            for call in re.findall(r"FileDelete\(([^,)]*)", text):
                self.assertIn(call.strip(), ('m_kill_path+".claimed"', 'm_halt_path+".claimed"'), call)
        harness = (ROOT / "MQL5" / "Experts").rglob("*.mq5")
        for path in harness:
            self.assertNotRegex(path.read_text(errors="ignore"), r"FileDelete\([^)]*instance")


if __name__ == "__main__":
    unittest.main()
