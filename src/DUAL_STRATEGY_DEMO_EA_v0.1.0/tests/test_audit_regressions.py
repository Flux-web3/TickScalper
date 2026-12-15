"""Regression tests for defects found in the 2026-12 STR1/STR2 completion audit.

Each test names the defect it guards. These are source-policy tests: they
prove the code contains (or no longer contains) specific constructs. They do
not replace native MetaEditor compilation or Tickmill DEMO execution evidence.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent.parent
EXPERT = ROOT / "MQL5" / "Experts" / "DualStrategyDemoEA.mq5"
EXEC = REPO / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" / "Execution"
GOVERNOR = EXEC / "STR1_AccountRiskGovernor.mqh"
ADAPTER = EXEC / "STR1_ExecutionAdapter.mqh"
FEATURES = REPO / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "TickScalper" / "Features" / "FeatureEngine.mqh"

# Exact, ordered list of owner-visible inputs: (type, name, default).
# Inputs page (D13): six owner groups plus chart identity/maintenance. Every
# strategy is OFF by default (A4.6 step 5: none has passed research).
EXPECTED_INPUTS = [
    ("bool", "InpAllowNewTrades", "false"),
    ("double", "InpMaxLotSize", "0.0"),
    ("double", "InpDailyLossLimitPercent", "5.0"),
    ("double", "InpRiskPerTradePercent", "2.0"),
    ("double", "InpMaxOverallLossPercent", "20.0"),
    ("double", "InpMaxMarginPercent", "30.0"),
    ("bool", "InpCostsChecked", "false"),
    ("double", "InpCostAllowancePerLot", "6.0"),
    ("double", "InpMaxSpreadTicks", "12.0"),
    ("int", "InpMaxHoldSeconds", "60"),
    ("bool", "InpUseSTR1", "false"),
    ("bool", "InpUseSTR2", "false"),
    ("bool", "InpUseSTR03", "false"),
    ("bool", "InpUseSTR04", "false"),
    ("bool", "InpUseSTR05", "false"),
    ("bool", "InpUseSTR16", "false"),
    ("double", "InpStopLossTicks", "0.0"),
    ("double", "InpTrailStartTicks", "12.0"),
    ("double", "InpTrailDistanceTicks", "8.0"),
    ("bool", "InpExitOnReversal", "true"),
    ("ENUM_TS_STR16_BANDS", "InpSTR16Bands", "TS_STR16_LWMA"),
    ("ENUM_TS_STR16_TIMEFRAME", "InpSTR16Timeframe", "TS_STR16_M1"),
    ("ENUM_TS_SESSION_PRESET", "InpSessionsSTR1", "TS_SESS_RESEARCH_WINDOWS"),
    ("ENUM_TS_SESSION_PRESET", "InpSessionsSTR2", "TS_SESS_RESEARCH_WINDOWS"),
    ("ENUM_TS_SESSION_PRESET", "InpSessionsSTR03", "TS_SESS_RESEARCH_WINDOWS"),
    ("ENUM_TS_SESSION_PRESET", "InpSessionsSTR04", "TS_SESS_RESEARCH_WINDOWS"),
    ("ENUM_TS_SESSION_PRESET", "InpSessionsSTR05", "TS_SESS_RESEARCH_WINDOWS"),
    ("ENUM_TS_SESSION_PRESET", "InpSessionsSTR16", "TS_SESS_RESEARCH_WINDOWS"),
    ("bool", "InpTuesdayToThursdayOnly", "true"),
    ("bool", "InpAvoidUSNewsTimes", "true"),
    ("string", "InpChartId", '"AUTO"'),
    ("ENUM_TS_MAINTENANCE_ACTION", "InpMaintenanceAction", "TS_MAINT_NONE"),
]

EXPECTED_GROUPS = [
    "1. Basic operation (Tickmill DEMO only)",
    "2. Account protection (this chart only)",
    "3. Trading limits",
    "4. Strategy selection (each strategy is independent; none has passed research yet)",
    "5. Strategy-specific settings",
    "6. Trading sessions (new trades only; open trades are always managed)",
    "7. Chart identity and one-time maintenance",
]

REMOVED_INPUTS = [
    "InpAllowDemoTrading", "InpEnableSTR01", "InpEnableSTR02", "InpEntryVolumeLots",
    "InpChartInstanceId", "InpInstanceDailyLossLimitPercent", "InpMaxMarginUsePercent",
    "InpBrokerCostsReviewed", "InpTradingCostReservePerLot", "InpMaxOpenPositions",
    "InpTotalOpenRiskPercent", "InpPerSymbolRiskPercent", "InpPerStrategyRiskPercent",
    "InpSTR01MaxSpreadTicks", "InpSTR02MaxSpreadTicks", "InpInitialStopTicks",
    "InpTrailingActivationTicks", "InpTrailingDistanceTicks", "InpTrailingStepTicks",
    "InpEnableReversalExit", "InpApplyUpdatedRiskSettings",
    "InpResetRiskReferenceToCurrentEquity", "InpClearPersistentEmergencyHalt",
    "InpReconcileUnconfirmedSubmissions", "InpReconcileLegacyAccountSubmissions",
    "InpClearLegacyAccountHalt",
]


def section(source: str, start: str, end: str) -> str:
    start_index = source.index(start)
    body = source[start_index:source.index(end, start_index + len(start))]
    assert len(body) > len(start) + 20, f"section {start!r}..{end!r} is empty"
    return body


class AuditRegressionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.expert = EXPERT.read_text(encoding="utf-8")
        cls.governor = GOVERNOR.read_text(encoding="utf-8")
        cls.adapter = ADAPTER.read_text(encoding="utf-8")

    # --- Defect 1: double-escaped string literals (PR #24 commit 7286037) ---
    def test_no_double_escaped_newlines_in_mql_string_literals(self):
        for name, text in (("EA", self.expert), ("governor", self.governor), ("adapter", self.adapter)):
            for literal in re.findall(r'"(?:[^"\\\n]|\\.)*"', text):
                self.assertNotRegex(literal, r'(?<!\\)\\\\[rn]',
                                    f"{name}: literal backslash-escape (shows as text) in {literal}")
        lease = section(self.expert, "bool AcquireChartInstanceLease", "void ReleaseChartInstanceLease")
        self.assertIn('(string)TimeTradeServer()+"\\r\\n")', lease)

    # --- Defect 2: AUTO identity bound to volatile ChartID() ---
    def test_auto_identity_is_symbol_based_and_stable_across_chart_reopen(self):
        resolver = section(self.expert, "bool ResolveChartInstanceIdentity", "bool AcquireChartInstanceLease")
        self.assertIn('"AUTO_"+SanitiseIdentityToken(_Symbol)', resolver)
        self.assertNotIn('"CHART_"+(string)ChartID()', resolver)
        self.assertNotIn('"CHART_"+', resolver)

    def test_duplicate_identity_is_rejected_by_exclusive_lease(self):
        lease = section(self.expert, "bool AcquireChartInstanceLease", "void ReleaseChartInstanceLease")
        self.assertIn("CHART_ID_ALREADY_IN_USE_OR_LEASE_UNAVAILABLE", lease)
        self.assertIn('FolderCreate("TickScalper",FILE_COMMON)', lease)
        self.assertIn('FolderCreate("TickScalper\\\\ChartInstances",FILE_COMMON)', lease)
        self.assertLess(lease.index("FolderCreate"), lease.index("FileOpen"))
        self.assertIn("FILE_COMMON", lease)

    # --- Defect 3: chart-local risk; no cross-chart reservation sync ---
    def test_each_chart_checks_broker_free_margin_without_shared_reservations(self):
        self.assertNotIn("STR1_INFLIGHT_MARGIN_WINDOW_SECONDS", self.governor)
        self.assertNotIn("AdmitAccountFreeMargin", self.governor)
        self.assertNotIn("m_admission_lock_path", self.governor)
        self.assertNotIn("m_admission_data_path", self.governor)
        self.assertNotIn("TickScalper\\\\AccountMargin", self.governor)
        self.assertIn("TickScalper\\\\ChartInstances", self.governor)
        evaluate = section(self.governor, "bool EvaluateAndReserve", "bool MarkSubmitted")
        self.assertIn("AccountInfoDouble(ACCOUNT_MARGIN_FREE)", evaluate)
        self.assertIn("BROKER_FREE_MARGIN_INSUFFICIENT_FOR_THIS_CHART", evaluate)
        self.assertIn("STR1_RISK_MARGIN_LIMIT", evaluate)

    def test_chart_local_margin_checks_fail_closed_on_invalid_broker_data(self):
        evaluate = section(self.governor, "bool EvaluateAndReserve", "bool MarkSubmitted")
        self.assertIn("MathIsValidNumber(broker_free_margin)", evaluate)
        self.assertIn("broker_free_margin<=0.0", evaluate)
        self.assertIn("approved_margin>broker_free_margin", evaluate)
        self.assertIn("BeginTransaction(lock_handle,ledger_handle,reason)", evaluate)

    # --- Defect 4: IOC partial fill reported as DONE with lower volume ---
    def test_done_with_lower_volume_is_treated_as_partial_for_entry_and_close(self):
        helper = section(self.adapter, "bool IsReportedPartialFill", "public:")
        self.assertIn("TRADE_RETCODE_DONE_PARTIAL", helper)
        self.assertIn("result.volume<requested_volume-tolerance", helper)
        submit = section(self.adapter, "bool SubmitMarketOnce", "bool ConfirmPositionVisible")
        self.assertIn("!partial_entry", submit)
        self.assertLess(submit.index("if(partial_entry)"), submit.index("ReleaseDefinitiveRejection"))
        close = section(self.adapter, "bool CloseOwnedPositionOnce", "bool ReleaseAfterFlatHistory")
        self.assertIn("!partial_close", close)
        self.assertIn("if(partial_close)", close)

    # --- Defect 5: CLOSING reservation stuck while position stays open ---
    def test_unconfirmed_close_with_open_position_latches_chart_halt(self):
        manager = section(self.expert, "void ManageStrategyPosition", "int OnInit(void)")
        closing = section(manager, "reservation.state==STR1_RESERVATION_CLOSING", "STR1_RESERVATION_VISIBLE")
        self.assertIn("CfgCloseConfirmationTimeoutSeconds", closing)
        self.assertIn('EnableMasterKillSwitch("CLOSE_NOT_CONFIRMED_POSITION_STILL_OPEN"', closing)
        self.assertNotIn("CloseOwnedPositionOnce", closing)  # never a second close

    # --- Defect 6: deal-history window could exclude a just-closed deal ---
    def test_history_windows_tolerate_server_clock_drift(self):
        self.assertIn("HistorySelect(0,now+86400)", self.governor)
        self.assertIn("HistorySelect(row.created_at-2,now+86400)", self.governor)
        self.assertNotRegex(self.governor, r"HistorySelect\([^)]*,\s*now\)")

    # --- Defect 7: unmatched-reservation log spam ---
    def test_unmatched_position_message_is_logged_once_and_status_throttled(self):
        manager = section(self.expert, "void ManageStrategyPosition", "int OnInit(void)")
        block = section(manager, "OWNED_POSITION_WITHOUT_MATCHING_RESERVATION", "last_manager_error=\"\";")
        self.assertIn("if(last_manager_error!=unmatched)", block)
        self.assertIn("SetTradingStatusThrottled", block)

    # --- Defect 8: redundant / non-binding inputs ---
    def test_inputs_page_is_exactly_the_reviewed_list_in_order_with_labels(self):
        declared = re.findall(r"^input\s+(\w+)\s+(\w+)=([^;]+);\s*//\s*(\S.*)$", self.expert, re.M)
        self.assertEqual([(t, n, d) for t, n, d, _ in declared], EXPECTED_INPUTS)
        for _, name, _, label in declared:
            self.assertGreater(len(label.strip()), 10, f"{name} needs a plain-language label")
        self.assertEqual(len(re.findall(r"^input\s+(?!group)", self.expert, re.M)), len(EXPECTED_INPUTS))
        self.assertEqual(len(re.findall(r"^sinput\b", self.expert, re.M)), 0)
        self.assertEqual(re.findall(r'^input group "([^"]+)"', self.expert, re.M), EXPECTED_GROUPS)

    def test_removed_inputs_do_not_reappear(self):
        for name in REMOVED_INPUTS:
            self.assertIsNone(re.search(r"\b" + name + r"\b", self.expert), name)

    def test_open_risk_limits_are_derived_from_per_trade_risk_and_bind(self):
        policy = section(self.expert, "void BuildRiskPolicy", "bool CollectFreshTickBatch")
        self.assertIn("double per_trade=equity*InpRiskPerTradePercent/100.0;", policy)
        self.assertIn("per_trade*CfgTotalRiskMultiple", policy)
        self.assertIn("per_trade*CfgPerStrategyRiskMultiple", policy)
        self.assertIn("const int    CfgMaxOpenPositions=2;", self.expert)
        self.assertIn("const double CfgTotalRiskMultiple=2.0;", self.expert)
        self.assertIn("const double CfgPerStrategyRiskMultiple=1.0;", self.expert)

    def test_single_visible_spread_control_drives_both_strategies(self):
        self.assertNotIn("CfgSTR01MaxSpreadTicks", self.expert)
        self.assertNotIn("CfgSTR02MaxSpreadTicks", self.expert)
        self.assertIn("config.max_spread_ticks=InpMaxSpreadTicks;", self.expert)
        self.assertIn("g_str02_features.spread_ticks>InpMaxSpreadTicks", self.expert)

    def test_input_validation_bounds(self):
        valid = section(self.expert, "bool ValidInputs", "void BuildRiskPolicy")
        self.assertIn("InpDailyLossLimitPercent<=0.0 || InpDailyLossLimitPercent>100.0", valid)
        self.assertIn("InpRiskPerTradePercent>InpDailyLossLimitPercent", valid)
        self.assertIn("InpMaxSpreadTicks>1000.0", valid)
        self.assertIn("InpMaxHoldSeconds<1 || InpMaxHoldSeconds>86400", valid)
        self.assertIn("InpMaintenanceAction>TS_MAINT_LEGACY_AUDIT", valid)

    def test_maintenance_actions_are_a_single_enum_not_independent_checkboxes(self):
        for member in ("TS_MAINT_NONE=0", "TS_MAINT_APPLY_SETTINGS=1", "TS_MAINT_RESET_EQUITY=2",
                       "TS_MAINT_CLEAR_HALT=3", "TS_MAINT_RECONCILE_UNCONFIRMED=4",
                       "TS_MAINT_LEGACY_RECONCILE=5", "TS_MAINT_LEGACY_CLEAR_HALT=6",\n                       "TS_MAINT_LEGACY_AUDIT=7"):
            self.assertIn(member, self.expert)
        self.assertIsNone(re.search(r"^input bool\s+Inp(Apply|Reset|Clear|Reconcile)", self.expert, re.M))

    # --- Safety properties that the refactor must preserve ---
    def test_daily_loss_blocks_entries_but_never_protective_actions(self):
        evaluate = section(self.governor, "bool EvaluateAndReserve", "bool ValidateSubmittedIntent")
        self.assertIn("CalculateDailyNetPnl(policy,daily_net,reason)", evaluate)
        presend = section(self.governor, "bool ValidateReservedIntent", "bool MarkBrokerVisible")
        self.assertIn("DAILY_NET_PNL_LIMIT_REACHED_BEFORE_SUBMISSION", presend)
        for protective in (
            section(self.governor, "bool ValidateVisiblePosition", "bool ReleasePreSend"),
            section(self.adapter, "bool CloseOwnedPositionOnce", "bool ReleaseAfterFlatHistory"),
            section(self.expert, "void TryUpdateTrailingStop", "void ManageStrategyPosition"),
        ):
            self.assertNotIn("CalculateDailyNetPnl", protective)
            self.assertNotIn("DailyLossLimitReached", protective)
            self.assertNotIn("KillSwitchExists", protective)

    def test_netting_accounts_are_blocked_at_init(self):
        init = section(self.expert, "int OnInit(void)", "void OnDeinit(const int reason)")
        self.assertIn("ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING", init)

    def test_lease_precedes_every_ledger_or_legacy_access(self):
        init = section(self.expert, "int OnInit(void)", "void OnDeinit(const int reason)")
        lease = init.index("AcquireChartInstanceLease(input_error)")
        for later in ("g_legacy_governor.Init", "g_governor.Init", "TS_MAINT_LEGACY_RECONCILE"):
            self.assertLess(lease, init.index(later), later)

    def test_status_panel_reports_daily_pnl_halt_and_margin_mode(self):
        panel = section(self.expert, "void UpdateStatusPanel", "bool ValidInputs")
        self.assertIn("Today on this chart:", panel)
        self.assertIn("LIMIT REACHED", panel)
        self.assertIn("NOT HEDGING (blocked)", panel)
        refresh = section(self.expert, "void RefreshStatusRiskView", "bool DailyLossLimitReachedForStatus")
        self.assertIn("CfgStatusPnlRefreshSeconds", refresh)
        self.assertIn("g_governor.GetDailyNetPnl", refresh)
        self.assertIn("g_governor.IsHaltActive()", refresh)

    def test_no_network_or_shell_surface_in_demo_ea_or_execution_core(self):
        for text in (self.expert, self.governor, self.adapter):
            for token in ("WebRequest", "SocketCreate", "ShellExecute", "#import"):
                self.assertNotIn(token, text)

    # Defect: (price difference)/tick_size can give N-1e-12 for an exact N-tick move,
    # so ">= N ticks" gates (STR2 pullback/resume, STR1 displacement, spread) silently fail.
    def test_tick_conversions_are_rounded(self):
        features = FEATURES.read_text(encoding="utf-8")
        self.assertIn("MathRound(price_difference/trade_tick_size*1000000.0)/1000000.0", features)
        self.assertIn("out.displacement_ticks=TS_PriceToTicks(", features)
        self.assertIn("out.spread_ticks=TS_PriceToTicks(", features)
        src = EXPERT.read_text(encoding="utf-8")
        self.assertNotRegex(src, r"(adverse|favourable|profit_ticks|spread_ticks)=\([^;]*\)/(g_trade_)?tick_size;")
        self.assertGreaterEqual(src.count("TS_PriceToTicks("), 9)

    # Requirement: signal->order, order->ack and order->fill latency must be measurable on DEMO.
    def test_latency_log_covers_entry_outcomes_and_exits(self):
        src = EXPERT.read_text(encoding="utf-8")
        body = section(src, "void WriteExecutionLatencyRow(", "void ClearStrategySignal(")
        self.assertNotIn("FILE_COMMON", body)
        for column in ("tick_to_signal_us", "signal_to_send_us", "order_send_us", "send_to_visible_us", "slippage_ticks"):
            self.assertIn(column, body)
        for outcome in ('"ENTRY","NOT_CONFIRMED"', '"ENTRY","FILLED"', '"ENTRY","UNKNOWN"', '"EXIT",'):
            self.assertIn(outcome, src)
        # STR1, STR2 and the registry-module dispatch each stamp the signal time.
        self.assertEqual(src.count("signal_local_us=GetMicrosecondCount();"), 3)


if __name__ == "__main__":
    unittest.main()
