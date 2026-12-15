from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent.parent

EXPERT = ROOT / "MQL5" / "Experts" / "DualStrategyDemoEA.mq5"
GOVERNOR = REPO / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" / "Execution" / "STR1_AccountRiskGovernor.mqh"
ADAPTER = REPO / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" / "Execution" / "STR1_ExecutionAdapter.mqh"
LICENSE = REPO / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "STR1" / "Access" / "STR1_LocalLicense.mqh"
QUOTE_CURSOR = REPO / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "TickScalper" / "MarketData" / "QuoteCursor.mqh"
FEATURES = REPO / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "TickScalper" / "Features" / "FeatureEngine.mqh"
TICK_BUFFER = REPO / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "TickScalper" / "MarketData" / "TickBuffer.mqh"
TICK_MOMENTUM = REPO / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "TickScalper" / "Strategies" / "TickMomentum.mqh"


def section(source: str, start: str, end: str) -> str:
    start_index = source.index(start)
    end_index = source.index(end, start_index)
    return source[start_index:end_index]


class TickScalperSourcePolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.expert = EXPERT.read_text(encoding="utf-8")
        cls.governor = GOVERNOR.read_text(encoding="utf-8")
        cls.adapter = ADAPTER.read_text(encoding="utf-8")
        cls.license = LICENSE.read_text(encoding="utf-8")
        cls.cursor = QUOTE_CURSOR.read_text(encoding="utf-8")
        cls.features = FEATURES.read_text(encoding="utf-8")
        cls.buffer = TICK_BUFFER.read_text(encoding="utf-8")
        cls.momentum = TICK_MOMENTUM.read_text(encoding="utf-8")

    def test_private_build_is_tickmill_demo_only_and_does_not_enable_live_or_tester(self):
        self.assertIn("#define STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE 1", self.expert)
        self.assertIn('g_server!="Tickmill-Demo"', self.expert)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", self.expert)
        self.assertIn("ACCOUNT_MARGIN_MODE_RETAIL_HEDGING", self.expert)
        self.assertIn("MQL_TESTER", self.expert)
        self.assertNotIn("STR1_LocalLicenseInitialize(", self.expert)
        self.assertIn("private owner demo build", self.expert.lower())

    def test_chart_local_inputs_exist_for_each_open_symbol_instance(self):
        for declaration in (
            "input bool   InpAllowNewTrades=false;",
            "input bool   InpUseSTR1=false;",
            "input bool   InpUseSTR2=false;",
            "input double InpMaxLotSize=0.0;",
            "input double InpRiskPerTradePercent=2.0;",
            "input double InpMaxOverallLossPercent=20.0;",
            "const int    CfgMaxEntryQuoteAgeMs=500;",
            "const int    CfgMaxEntryDeviationPoints=5;",
            "input double InpMaxSpreadTicks=12.0;",
            "const int    CfgOrderIntentLifetimeSeconds=2;",
            "const int    CfgPositionConfirmationTimeoutSeconds=3;",
            "const int    CfgManagementTimerIntervalMilliseconds=100;",
            "input double InpStopLossTicks=0.0;",
            "input double InpTrailStartTicks=12.0;",
            "input double InpTrailDistanceTicks=8.0;",
            "const double CfgTrailingStepTicks=2.0;",
        ):
            self.assertIn(declaration, self.expert)
        resolver = section(self.expert, "bool ResolveInitialStopTicks", "bool ValidInputs")
        self.assertIn("g_initial_stop_ticks=10.0;", resolver)
        self.assertIn("g_initial_stop_ticks=100.0;", resolver)
        self.assertIn("g_initial_stop_ticks=InpStopLossTicks;", resolver)

    def test_chart_instance_policy_fingerprint_binds_all_instance_controls(self):
        fingerprint = section(
            self.governor,
            "string PolicyFingerprint(const STR1_RiskPolicy &policy)",
            "string IntentFingerprint(const STR1_TradeIntent &intent)",
        )
        for field in (
            "policy.instance_id",
            "policy.str01_magic_number",
            "policy.str02_magic_number",
            "policy.max_trade_risk_currency",
            "policy.max_overall_loss_currency",
            "policy.max_order_volume_lots",
            "policy.max_entry_deviation_points",
            "policy.max_total_open_risk_currency",
            "policy.max_symbol_open_risk_currency",
            "policy.max_strategy_open_risk_currency",
            "policy.max_margin_use_percent_equity",
            "policy.max_daily_loss_currency",
            "policy.max_open_positions",
            "policy.commission_reserve_per_lot",
        ):
            self.assertIn(field, fingerprint)
        self.assertNotIn("policy.master_enabled", fingerprint)
    def test_daily_loss_and_risk_limits_are_independent_per_chart(self):
        for declaration in (
            'input string InpChartId="AUTO";',
            "input double InpDailyLossLimitPercent=10.0;",
            "input double InpMaxOverallLossPercent=20.0;",
            "input double InpMaxMarginPercent=30.0;",
            "const int    CfgMaxOpenPositions=2;",
            "const double CfgPerStrategyRiskMultiple=1.0;",
            "const double CfgTotalRiskMultiple=2.0;",
        ):
            self.assertIn(declaration, self.expert)
        # Open-risk limits are derived from the per-trade limit so they bind:
        # one position per strategy, two strategies per chart.
        policy = section(self.expert, "void BuildRiskPolicy", "bool CollectFreshTickBatch")
        self.assertIn("g_policy.max_total_open_risk_currency=per_trade*CfgTotalRiskMultiple;", policy)
        self.assertIn("g_policy.max_symbol_open_risk_currency=per_trade*CfgTotalRiskMultiple;", policy)
        self.assertIn("g_policy.max_strategy_open_risk_currency=per_trade*CfgPerStrategyRiskMultiple;", policy)
        self.assertIn("g_policy.max_open_positions=CfgMaxOpenPositions;", policy)
        self.assertIn(
            "g_policy.max_daily_loss_currency=equity*InpDailyLossLimitPercent/100.0;",
            self.expert,
        )
        self.assertIn(
            "g_policy.max_overall_loss_currency=equity*InpMaxOverallLossPercent/100.0;",
            self.expert,
        )
        self.assertIn("LoadOrCreateInstanceLossBaseline", self.expert)
        self.assertIn("CheckOverallLossLimit", self.expert)
        self.assertIn("bool CalculateDailyNetPnl(const STR1_RiskPolicy &policy", self.governor)
        self.assertIn("IsPolicyMagic(policy", self.governor)
        self.assertIn('"TickScalper\\\\ChartInstances"', self.governor)
        self.assertIn("MeasureAccountExposure", self.governor)
        self.assertIn("AccountInfoDouble(ACCOUNT_MARGIN_FREE)", self.governor)
    def test_chart_specific_risk_and_volume_are_applied_per_intent(self):
        self.assertIn("g_policy.max_trade_risk_currency=equity*InpRiskPerTradePercent/100.0;", self.expert)
        self.assertIn("g_policy.max_order_volume_lots=(InpMaxLotSize>0.0 ? InpMaxLotSize :", self.expert)
        self.assertIn("g_policy.size_volume_to_risk=true;", self.expert)
        self.assertIn("intent.requested_volume=g_policy.max_order_volume_lots;", self.expert)
        self.assertIn("intent.max_risk_account_currency=risk_budget;", self.expert)
        self.assertIn("g_policy.max_entry_deviation_points=CfgMaxEntryDeviationPoints;", self.expert)
        self.assertIn('g_policy.policy_id="TSI_"', self.expert)
        self.assertIn("g_policy.instance_id=g_instance_id;", self.expert)
        self.assertIn("g_policy.str01_magic_number=g_str01_magic_number;", self.expert)
        self.assertIn("g_policy.str02_magic_number=g_str02_magic_number;", self.expert)
    def test_instance_policy_rebind_is_scoped_and_trading_off_only(self):
        self.assertIn("RebindAccountRiskPolicy", self.expert)
        self.assertIn("TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)", self.expert)
        self.assertIn("INSTANCE_POLICY_REBIND_REQUIRES_NO_OWNED_RESERVATIONS_POSITIONS_OR_ORDERS", self.governor)
        self.assertIn("InspectPolicyPositionsAndOrders(policy,owned_exposure,reason)", self.governor)
        self.assertIn("g_governor.Init(g_instance_id,g_str01_magic_number,g_str02_magic_number,registry_magics,reason)", self.expert)
        self.assertIn("This chart's risk settings differ from its saved policy binding.", self.expert)
    def test_policy_mismatch_is_reported_before_generic_loss_check_status(self):
        entry = section(self.expert, "void TryOpenStrategyTrade", "void CheckPendingTradeConfirmation")
        policy_gate = entry.index("g_policy_update_required")
        loss_gate = entry.index("if(!g_overall_loss_check_ready)")
        self.assertLess(policy_gate, loss_gate)
        self.assertIn("g_overall_loss_check_error", entry)
        self.assertIn("state=%s", self.expert)
        self.assertIn("configured_new_trades=%s", self.expert)
        self.assertNotIn("EA v1.1.3 READY run=", self.expert)

    def test_cost_reserve_is_independent_per_chart(self):
        self.assertIn("input double InpCostAllowancePerLot=6.0;", self.expert)
        self.assertIn("g_policy.commission_reserve_per_lot=InpCostAllowancePerLot;", self.expert)
        self.assertIn("policy.commission_reserve_per_lot", self.governor)
        self.assertIn("policy.instance_id", self.governor)
    def test_complete_tick_history_is_recovered_with_duplicate_safe_cursor(self):
        self.assertIn('#include <TickScalper/MarketData/QuoteCursor.mqh>', self.expert)
        self.assertIn("CQuoteCursor", self.expert)
        self.assertIn("g_tick_cursor;", self.expert)
        self.assertIn("CopyTicksRange(_Symbol,g_tick_copy,COPY_TICKS_ALL", self.expert)
        self.assertIn("g_tick_cursor.Reconcile(g_tick_copy,copied,matched)", self.expert)
        self.assertIn("g_tick_cursor.Append(g_tick_copy[i],ordinal)", self.expert)
        self.assertIn("STR1_RECON_PREFIX_CHANGED", self.cursor)
        self.assertIn("STR1_RECON_PREFIX_INCOMPLETE", self.cursor)
        self.assertIn("Duplicate suppression is deliberately NOT performed here.", self.buffer)

    def test_tick_batch_is_replayed_in_order_and_strategy_is_evaluated_for_each_quote(self):
        replay = section(
            self.expert,
            "bool ProcessFreshTickBatch",
            "void EvaluateSTR01",
        )
        self.assertIn("for(int i=g_tick_batch_start;i<g_tick_batch_count;i++)", replay)
        self.assertIn("g_tick_cursor.Append", replay)
        self.assertIn("g_tick_buffer.Add(g_tick_copy[i])", replay)
        self.assertIn("EvaluateSTR01();", replay)
        self.assertIn("EvaluateSTR02();", replay)
        self.assertIn("latest_str01_candidate.source_quote_sequence==g_quote_sequence", replay)
        self.assertIn("latest_str02_candidate.source_quote_sequence==g_quote_sequence", replay)
        self.assertIn("STR01_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE", replay)
        self.assertIn("STR02_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE", replay)
        self.assertIn("TICK_PROCESSING_FAULT_LATCHED_REINITIALISE_REQUIRED", self.expert)
        self.assertIn("g_tick_feed_fault_latched=true;", replay)

    def test_entry_is_live_tick_driven_and_not_submitted_by_timer(self):
        tick = section(self.expert, "void OnTick(void)", "void OnTimer(void)")
        timer = self.expert.split("void OnTimer(void)", 1)[1]
        self.assertIn("CollectFreshTickBatch", tick)
        self.assertIn("ProcessFreshTickBatch", tick)
        self.assertIn('TryOpenStrategyTrade("STR1"', tick)
        self.assertIn('TryOpenStrategyTrade("STR2"', tick)
        self.assertNotIn("TryOpenStrategyTrade(", timer)
        self.assertIn("CheckPendingTradeConfirmations", tick)
        self.assertIn("UpdateTrailingStopsForChart", tick)
        self.assertIn("UpdateTrailingStopsForChart", timer)

    def test_no_m1_bar_or_atr_signal_logic_remains_in_the_active_dual_ea(self):
        for removed in (
            "PERIOD_M1",
            "CopyRates(",
            "CalculateATR",
            "STR1_SessionMomentum",
            "InpSTR02LookbackM1Bars",
            "InpSTR01ATRPeriod",
        ):
            self.assertNotIn(removed, self.expert)

    def test_str01_is_a_tick_impulse_strategy_with_speed_and_microstructure_gates(self):
        self.assertIn("void EvaluateSTR01(void)", self.expert)
        self.assertIn("CfgSTR01LookbackChanges", self.expert)
        self.assertIn("CfgSTR01MinDisplacementTicks", self.expert)
        self.assertIn("CfgSTR01MinDirectionalPersistence", self.expert)
        self.assertIn("CfgSTR01MinVelocityTicksPerSecond", self.expert)
        self.assertIn("CfgSTR01MaxIntertickGapMs", self.expert)
        self.assertIn("TICK_IMPULSE_VELOCITY_GATE", self.expert)
        self.assertIn("velocity_ticks_per_second", self.features)
        self.assertIn("max_intertick_gap_ms", self.features)

    def test_str02_is_a_tick_impulse_pullback_and_continuation_strategy(self):
        self.assertIn("CfgSTR02MinImpulseTicks", self.expert)
        self.assertIn("CfgSTR02MinPullbackTicks", self.expert)
        self.assertIn("CfgSTR02MaxPullbackTicks", self.expert)
        self.assertIn("CfgSTR02ResumeTicks", self.expert)
        self.assertIn("CfgSTR02SetupMaxAgeMilliseconds", self.expert)
        self.assertIn("STR02_WAITING_FOR_BULLISH_PULLBACK", self.expert)
        self.assertIn("STR02_WAITING_FOR_BEARISH_PULLBACK", self.expert)
        self.assertIn("STR02_TICK_PULLBACK_CONTINUATION_CANDIDATE", self.expert)
        self.assertIn("STR02_PULLBACK_TOO_DEEP", self.expert)

    def test_tick_signals_are_explicitly_bound_to_their_source_tick(self):
        self.assertIn("long     source_tick_time_msc;", self.expert)
        self.assertIn("ulong    source_quote_sequence;", self.expert)
        self.assertIn("g_str01_signal.source_tick_time_msc=g_latest_tick.time_msc;", self.expert)
        self.assertIn("g_str02_signal.source_tick_time_msc=g_latest_tick.time_msc;", self.expert)
        self.assertIn("source_quote_sequence=g_quote_sequence;", self.expert)
        self.assertIn("signal.source_quote_sequence!=g_quote_sequence", self.expert)
        self.assertIn("signal_age_msc>CfgMaxEntryQuoteAgeMs", self.expert)
        self.assertIn("TICK_BATCH_QUOTE_COUNT_CHANGED_DURING_PROCESSING", self.expert)

    def test_symbol_default_initial_stop_ticks_are_editable_per_chart(self):
        self.assertIn("input double InpStopLossTicks=0.0;", self.expert)
        resolver = section(self.expert, "bool ResolveInitialStopTicks", "bool ValidInputs")
        self.assertIn("InpStopLossTicks>0.0", resolver)
        self.assertIn("g_initial_stop_ticks=InpStopLossTicks;", resolver)
        self.assertIn('StringFind(_Symbol,"EURUSD")==0', resolver)
        self.assertIn("g_initial_stop_ticks=10.0;", resolver)
        self.assertIn('StringFind(_Symbol,"XAUUSD")==0', resolver)
        self.assertIn("g_initial_stop_ticks=100.0;", resolver)
        self.assertIn("BuildInitialStopPrice(tick,signal.direction,g_initial_stop_ticks", self.expert)
        self.assertIn("0=AUTO", self.expert)

    def test_tick_reversal_exit_is_independent_and_uses_confirmed_adverse_microstructure(self):
        for declaration in (
            "input bool   InpExitOnReversal=true;",
            "const int    CfgReversalExitLookbackChanges=6;",
            "const double CfgReversalExitMinAdverseDisplacementTicks=4.0;",
            "const double CfgReversalExitMinDirectionalPersistence=0.65;",
            "const double CfgReversalExitMinAdverseVelocityTicksPerSecond=2.0;",
        ):
            self.assertIn(declaration, self.expert)
        detector = section(self.expert, "bool IsAdverseTickReversal", "void ManageStrategyPosition")
        self.assertIn("adverse_displacement_ticks", detector)
        self.assertIn("adverse_velocity_ticks_per_second", detector)
        self.assertIn("directional_persistence", detector)
        self.assertIn("features.latest_time_msc!=g_latest_tick.time_msc", detector)
        self.assertIn("g_str01_reversal_exit_latched=true;", detector)
        self.assertIn("g_str02_reversal_exit_latched=true;", detector)
        self.assertIn("UpdateTickReversalExitSignals();", self.expert)

    def test_reversal_exit_uses_durable_reservation_and_existing_one_shot_close_path(self):
        manager = section(self.expert, "void ManageStrategyPosition", "void ManageAllStrategyPositions")
        self.assertIn("reservation.state!=STR1_RESERVATION_VISIBLE", manager)
        self.assertIn("tick_reversal_exit", manager)
        self.assertIn("TICK_REVERSAL_CONFIRMED", manager)
        self.assertIn("CloseOwnedPositionOnce", manager)
        self.assertIn("force_exit_check", manager)
        self.assertIn("CfgReversalExitRetryIntervalMs", manager)

    def test_reversal_exit_latches_until_flat_history_is_reconciled_and_blocks_entries(self):
        entry = section(self.expert, "void TryOpenStrategyTrade", "void CheckPendingTradeConfirmation")
        self.assertIn("if(AnyReversalExitLatched())", entry)
        latch = section(self.expert, "bool AnyReversalExitLatched", "bool OppositeChartPositionExists")
        self.assertIn("g_str01_reversal_exit_latched || g_str02_reversal_exit_latched", latch)
        self.assertIn("g_slots[k].reversal_latched", latch)
        manager = section(self.expert, "void ManageStrategyPosition", "void ManageAllStrategyPositions")
        self.assertIn("FLAT HISTORY RECONCILED", manager)
        # The latch is passed by reference per strategy (D11) and cleared once flat.
        self.assertIn("bool &reversal_latched,string &reversal_reason", manager)
        self.assertEqual(manager.count("reversal_latched=false;"), 2)
        self.assertIn("bool tick_reversal_exit=reversal_latched;", manager)
        manage_all = section(self.expert, "void ManageAllStrategyPositions", "int OnInit")
        self.assertIn("g_str01_reversal_exit_latched,g_str01_reversal_exit_reason", manage_all)
        self.assertIn("g_str02_reversal_exit_latched,g_str02_reversal_exit_reason", manage_all)
        self.assertIn("ReleaseAfterFlatHistory", manager)

    def test_no_fixed_take_profit_is_submitted_but_server_initial_stop_is_required(self):
        self.assertIn("intent.stop_loss_price=stop_loss;", self.expert)
        # STR1/STR2 (signal.sl_ticks==0) use BuildInitialStopPrice, which never sets a TP.
        self.assertIn("intent.take_profit_price=take_profit;", self.expert)
        builder = section(self.expert, "bool BuildInitialStopPrice", "void BuildRiskPolicy")
        self.assertIn("take_profit=0.0;", builder)
        self.assertNotIn("take_profit=Round", builder)
        entry = section(self.expert, "void TryOpenStrategyTrade", "void CheckPendingTradeConfirmation")
        self.assertIn("bool stops_built=(signal.sl_ticks>0.0 ?", entry)
        self.assertNotIn("sl_ticks=", section(self.expert, "void EvaluateSTR01", "bool FindOwnedPosition"))
        self.assertIn("live_take_profit-intent.take_profit_price", self.governor)
        self.assertIn("live_take_profit<0.0", self.governor)
        self.assertIn("intent.take_profit_price<0.0", self.governor)
        self.assertIn("request.tp=intent.take_profit_price;", self.adapter)
        self.assertIn("live_stop<=0.0", self.governor)

    def test_trailing_stop_only_moves_in_the_profit_protecting_direction(self):
        trailing = section(
            self.expert,
            "void TryUpdateTrailingStop",
            "void UpdateTrailingStopsForChart",
        )
        self.assertIn("profit_ticks<trail_start_ticks", trailing)
        chart = section(self.expert, "void UpdateTrailingStopsForChart", "bool IsAdverseTickReversal")
        self.assertEqual(chart.count("InpTrailStartTicks,InpTrailDistanceTicks"), 2)
        self.assertIn("proposed_sl<=current_sl+CfgTrailingStepTicks*tick_size", trailing)
        self.assertIn("proposed_sl>=current_sl-CfgTrailingStepTicks*tick_size", trailing)
        self.assertIn("request.action=TRADE_ACTION_SLTP;", trailing)
        self.assertIn("request.tp=current_tp;", trailing)
        self.assertIn("PositionGetDouble(POSITION_SL)", trailing)
        self.assertIn("PositionGetDouble(POSITION_TP)", trailing)
        self.assertIn("TRAILING STOP UPDATED", trailing)

    def test_trailing_stop_validates_permissions_and_does_not_depend_on_entry_switch_or_halt(self):
        trailing = section(
            self.expert,
            "void TryUpdateTrailingStop",
            "void UpdateTrailingStopsForChart",
        )
        self.assertIn("TERMINAL_TRADE_ALLOWED", trailing)
        self.assertIn("MQL_TRADE_ALLOWED", trailing)
        self.assertIn("ACCOUNT_TRADE_ALLOWED", trailing)
        self.assertIn("ACCOUNT_TRADE_EXPERT", trailing)
        self.assertNotIn("InpAllowNewTrades", trailing)
        self.assertNotIn("KillSwitchExists", trailing)
        manager = section(
            self.expert,
            "void UpdateTrailingStopsForChart",
            "void ManageStrategyPosition",
        )
        self.assertIn("g_str01_magic_number", manager)
        self.assertIn("g_str02_magic_number", manager)

    def test_tick_callback_freshness_uses_monotonic_clock(self):
        helper = section(self.expert, "bool HasRecentTickCallback", "bool TradingPermissionsReady")
        self.assertIn("g_last_tick_callback_us", helper)
        self.assertIn("GetMicrosecondCount()", helper)
        self.assertIn("max_age_ms*(ulong)1000", helper)
        trailing = section(
            self.expert,
            "void TryUpdateTrailingStop",
            "void UpdateTrailingStopsForChart",
        )
        self.assertIn("HasRecentTickCallback((ulong)CfgMaxEntryQuoteAgeMs)", trailing)
        manager = section(
            self.expert,
            "void ManageStrategyPosition",
            "void ManageAllStrategyPositions",
        )
        self.assertIn("HasRecentTickCallback((ulong)CfgMaxEntryQuoteAgeMs)", manager)
        self.assertNotIn("HasRecentTickCallback((ulong)max_quote_age_seconds*(ulong)1000)", manager)
        self.assertIn("EXIT_WAITING_FOR_FRESH_QUOTE_", manager)
        self.assertIn("if(SymbolInfoTick(_Symbol,position_quote))", manager)
        self.assertIn("position_server_time=position_quote.time;", manager)
        self.assertNotIn("position_server_time=TimeCurrent();", manager)
        self.assertNotIn("now-opened_at>(long)max_hold_seconds", manager)

    def test_trailing_quote_age_uses_second_resolution_safely(self):
        trailing = section(
            self.expert,
            "void TryUpdateTrailingStop",
            "void UpdateTrailingStopsForChart",
        )
        self.assertIn("HasRecentTickCallback((ulong)CfgMaxEntryQuoteAgeMs)", trailing)
        self.assertNotIn("TimeTradeServer()", trailing)
        self.assertNotIn("TimeCurrent()", trailing)

    def test_market_quote_age_uses_server_quote_clock_not_client_pc_estimate(self):
        self.assertIn("long exposure_age=(long)TimeCurrent()-(long)exposure_tick.time;", self.governor)
        self.assertNotIn("(long)TimeTradeServer()-(long)exposure_tick.time", self.governor)
        self.assertIn("datetime quote_reference_time=TimeCurrent();", self.governor)
        self.assertNotIn("(long)TimeTradeServer()-(long)tick.time", self.governor)
        self.assertIn("datetime quote_reference_time=TimeCurrent();", self.adapter)
        self.assertNotIn("(long)TimeTradeServer()-(long)tick.time", self.adapter)
        close_adapter = section(
            self.adapter,
            "bool CloseOwnedPositionOnce",
            "bool ReleaseAfterFlatHistory",
        )
        self.assertNotIn("TimeCurrent()", close_adapter)
        self.assertNotIn("TimeTradeServer()", close_adapter)
        self.assertIn("age< -1", self.adapter)
        for reason in (
            "BROKER_QUOTE_CLOCK_UNAVAILABLE",
            "CURRENT_QUOTE_TIMESTAMP_AHEAD_OF_BROKER_CLOCK",
            "CURRENT_QUOTE_STALE",
            "EXECUTION_SPREAD_UNAVAILABLE",
            "EXECUTION_SPREAD_LIMIT",
            "CURRENT_QUOTE_PRECEDES_SIGNAL_SOURCE",
            "INTENT_SOURCE_QUOTE_TOO_OLD",
        ):
            self.assertIn(reason, self.adapter)
        self.assertNotIn("EXECUTION_QUOTE_STALE_OR_POINT_INVALID", self.adapter)
        self.assertIn("quote_age< -1", self.governor)
        for reason in (
            "BROKER_QUOTE_CLOCK_UNAVAILABLE",
            "CURRENT_QUOTE_TIMESTAMP_AHEAD_OF_BROKER_CLOCK",
            "CURRENT_QUOTE_STALE",
            "CURRENT_QUOTE_SPREAD_UNAVAILABLE",
            "CURRENT_SPREAD_LIMIT",
            "CURRENT_QUOTE_PRECEDES_SIGNAL_SOURCE",
            "SIGNAL_SOURCE_QUOTE_TOO_OLD",
        ):
            self.assertIn(reason, self.governor)
        self.assertNotIn("STALE_QUOTE_OR_SPREAD_LIMIT", self.governor)
        daily_pnl = section(
            self.governor,
            "bool CalculateDailyNetPnl",
            "bool FindRowsAndCheckDuplicate",
        )
        self.assertIn("datetime now=TimeCurrent();", daily_pnl)
        self.assertNotIn("datetime now=TimeTradeServer();", daily_pnl)

    def test_unknown_fill_is_not_retried_and_still_receives_risk_reducing_trailing(self):
        self.assertIn("MarkUnknown", self.expert)
        self.assertIn("EnableMasterKillSwitch", self.expert)
        self.assertIn("no automatic retry", self.expert.lower())
        self.assertIn("UpdateTrailingStopsForChart();", self.expert)
        trailing = section(
            self.expert,
            "void TryUpdateTrailingStop",
            "void UpdateTrailingStopsForChart",
        )
        self.assertNotIn("STR1_RESERVATION_VISIBLE", trailing)
        self.assertNotIn("reservation.state", trailing)

    def test_post_fill_deviation_checks_adverse_slippage_only_and_halts_new_entries(self):
        deviation = section(
            self.governor,
            "double signed_deviation_points=",
            "// New-entry policy must still be exactly the policy",
        )
        self.assertIn("(live_entry-reference_price)/point", deviation)
        self.assertIn("(reference_price-live_entry)/point", deviation)
        self.assertIn("MathMax(0.0,signed_deviation_points)", deviation)
        self.assertIn("POST_FILL_ADVERSE_PRICE_DEVIATION_OVERRUN", deviation)
        self.assertIn("this identified, protected position remains eligible", deviation)
        adverse = deviation.split("if(adverse_deviation_points>", 1)[1]
        self.assertIn("if(!halt_written)", adverse)
        halt_failure = adverse.split("// Keep the former diagnostic label", 1)[0]
        managed_position_path = adverse.split("// Keep the former diagnostic label", 1)[1]
        self.assertIn('AppendEvent(ledger_handle,"UNKNOWN"', halt_failure)
        self.assertNotIn('AppendEvent(ledger_handle,"UNKNOWN"', managed_position_path)

    def test_wrong_or_missing_server_stop_remains_unknown_and_halted(self):
        fill_check = section(
            self.governor,
            "bool ValidateFilledPositionRisk",
            "bool ValidateReservedIntent",
        ) if "bool ValidateReservedIntent" in self.governor else self.governor[
            self.governor.index("bool ValidateFilledPositionRisk"):
            self.governor.index("bool ValidateVisiblePosition")
        ]
        self.assertIn("live_stop<=0.0", fill_check)
        self.assertIn("POST_FILL_VOLUME_OR_SERVER_SLTP_DOES_NOT_MATCH_APPROVED_INTENT", fill_check)
        self.assertIn('AppendEvent(ledger_handle,"UNKNOWN"', fill_check)
        self.assertIn("POST_FILL_STOP_RISK_UNCOMPUTABLE", fill_check)

    def test_market_execution_deviation_is_not_claimed_to_be_a_pre_fill_guarantee(self):
        self.assertIn("pre_fill_deviation_enforced", self.expert)
        self.assertIn("not a guaranteed pre-fill cap", self.expert)
        self.assertIn("entry-deviation guard is checked after execution", self.expert)

    def test_lot_is_sized_to_risk_inside_the_locked_governor_admission(self):
        # Decision D8: the EA requests a cap; the governor sizes the lot atomically.
        entry = section(
            self.expert,
            "void TryOpenStrategyTrade",
            "void CheckPendingTradeConfirmation",
        )
        self.assertIn("intent.requested_volume=g_policy.max_order_volume_lots;", entry)
        self.assertNotIn("OrderCalcProfit(", entry)          # no extra broker calc on the hot path
        self.assertIn("intent.max_risk_account_currency=risk_budget;", entry)
        governor_entry = section(
            self.governor,
            "bool EvaluateAndReserve",
            "bool MarkSubmitted",
        )
        self.assertIn("if(policy.size_volume_to_risk)", governor_entry)
        self.assertIn("SizeVolumeToRisk(order_type,intent,policy,entry,available_risk,available_margin,", governor_entry)
        # fixed-lot branch (other EAs) keeps the exact-lot semantics
        self.assertIn("approved_volume=NormalizeDouble(intent.requested_volume,8);", governor_entry)
        # the sized lot still passes the unchanged risk and margin admission checks
        after = governor_entry.split("double price_risk=0.0,approved_margin=0.0;", 1)[1]
        self.assertIn("REQUESTED_LOT_SIZE_EXCEEDS_REMAINING_TRADE_OR_OPEN_RISK_BUDGET", after)
        self.assertIn("REQUESTED_LOT_SIZE_EXCEEDS_THIS_INSTANCE_MARGIN_BUDGET", after)
        self.assertIn("AccountInfoDouble(ACCOUNT_MARGIN_FREE)", after)
        self.assertNotIn("AdmitAccountFreeMargin(", self.governor)
        self.assertNotIn("m_admission_lock_path", self.governor)
        sizing = section(self.governor, "bool SizeVolumeToRisk", "bool CalculateStopRisk")
        self.assertIn("MathFloor((cap-volume_min)/volume_step", sizing)   # floor: never above budget
        self.assertNotIn("MathCeil", sizing)
        self.assertNotIn("MathRound", sizing)
        self.assertIn("SIZED_VOLUME_BELOW_BROKER_MINIMUM", sizing)          # never rounds up to the minimum
        self.assertIn("MathMin(policy.max_order_volume_lots,intent.requested_volume)", sizing)
        self.assertIn("ACCOUNT_MARGIN_FREE", sizing)

    def test_position_confirmation_is_non_blocking_and_hard_checks_sl_tp_and_actual_risk(self):
        self.assertIn("NON-BLOCKING POSITION CONFIRMATION STARTED", self.expert)
        self.assertIn("CheckPendingTradeConfirmations", self.expert)
        self.assertIn("ValidateFilledPositionRisk", self.adapter)
        self.assertIn("POST_FILL_STOP_RISK_CALCULATION_FAILED", self.governor)
        self.assertIn("POST_FILL_SINGLE_TRADE_RISK_OVERRUN", self.governor)

    def test_overall_loss_stop_closes_chart_owned_trades_and_halts_until_review(self):
        self.assertIn("input double InpMaxOverallLossPercent=20.0;", self.expert)
        self.assertIn("g_overall_loss_limit_triggered=true;", self.expert)
        self.assertIn("g_str01_reversal_exit_latched=true;", self.expert)
        self.assertIn("g_str02_reversal_exit_latched=true;", self.expert)
        self.assertIn("OVERALL_LOSS_LIMIT_REACHED", self.expert)
        self.assertIn("LoadOrCreateInstanceLossBaseline", self.governor)
        self.assertIn("CalculateInstanceNetPnlSince", self.governor)
        self.assertIn("CheckOverallLossStop", self.governor)
        self.assertIn("reservation.state==STR1_RESERVATION_UNKNOWN", self.expert)

    def test_chart_risk_files_are_namespaced_and_no_account_margin_register_exists(self):
        self.assertIn('".baseline"', self.governor)
        self.assertIn("TickScalper\\\\ChartInstances", self.governor)
        self.assertNotIn("TickScalper\\\\AccountMargin", self.governor)
        self.assertNotIn("m_admission_lock_path", self.governor)
        self.assertNotIn("AdmitAccountFreeMargin", self.governor)

    def test_instance_halt_is_scoped_to_one_chart_and_its_strategy_magics(self):
        self.assertIn("KillSwitchExists()", self.governor)
        self.assertIn("PERSISTENT_ACCOUNT_KILL_SWITCH_ACTIVE", self.governor)
        self.assertIn("g_governor.EvaluateAndReserve(intent,g_policy,decision,reason)", self.expert)
        self.assertIn("EnableMasterKillSwitch", self.expert)
        self.assertIn("TickScalper\\\\ChartInstances", self.governor)
        self.assertIn("m_instance_magic1", self.governor)
        self.assertIn("m_instance_magic2", self.governor)
        self.assertIn("IsGovernorMagic", self.governor)
    def test_max_hold_failsafe_is_in_seconds_and_position_exits_remain_reduced_risk(self):
        self.assertIn("input int    InpMaxHoldSeconds=60;", self.expert)
        manager = section(self.expert, "void ManageStrategyPosition", "void ManageAllStrategyPositions")
        self.assertIn("position_server_time=position_quote.time;", manager)
        self.assertIn("position_server_time-opened_at>(long)max_hold_seconds", manager)
        self.assertNotIn("now-opened_at>(long)max_hold_seconds", manager)
        self.assertIn("CloseOwnedPositionOnce", self.expert)

    def test_local_license_clock_guard_is_retained(self):
        refresh = section(
            self.license,
            "bool STR1_LocalLicenseRefresh",
            "bool STR1_LocalLicenseInitialize",
        )
        self.assertIn("previous_last_utc=g_str1_license_last_utc", refresh)
        self.assertIn("watermark=(previous_last_utc>now ? previous_last_utc : now)", refresh)
        self.assertIn("GlobalVariablesFlush()", refresh)
        self.assertIn("LOCAL_CLOCK_GUARD_PERSIST_READBACK_FAILED", refresh)

    def test_tick_feature_and_strategy_modules_reject_bad_values(self):
        self.assertIn("NON_FINITE_FEATURE", self.features)
        self.assertIn("INVALID_FEATURE_VALUE", self.momentum)
        self.assertIn("LOOKBACK_HORIZON_UNCALIBRATED", self.momentum)
        self.assertIn("TICK_BUFFER_READ_ERROR", self.features)
        self.assertIn("NON_MONOTONIC_TICK_TIME", self.features)


    def test_zero_spread_live_quotes_are_valid_and_invalid_quotes_are_diagnosable(self):
        collector = section(
            self.expert,
            "bool CollectFreshTickBatch",
            "bool ProcessFreshTickBatch",
        )
        self.assertIn("latest.ask<latest.bid", collector)
        self.assertNotIn("latest.ask<=latest.bid", collector)
        self.assertIn("LIVE_SYMBOL_SNAPSHOT_INVALID symbol=%s bid=%.10f ask=%.10f", collector)
        self.assertIn("time_msc=%I64d", collector)
        self.assertIn("SYMBOL_SELECT", collector)
        self.assertIn("SYMBOL_TRADE_TICK_SIZE", collector)
        self.assertIn("SymbolSelect(_Symbol,true)", self.expert)

    def test_instance_lease_is_acquired_before_any_persistent_state_mutation(self):
        init = section(self.expert, "int OnInit(void)", "void OnDeinit(const int reason)")
        self.assertLess(
            init.index("ResolveChartInstanceIdentity(input_error)"),
            init.index("AcquireChartInstanceLease(input_error)"),
        )
        lease_index = init.index("AcquireChartInstanceLease(input_error)")
        self.assertLess(lease_index, init.index("TS_MAINT_LEGACY_RECONCILE"))
        self.assertLess(lease_index, init.index("g_legacy_governor.Init"))
        self.assertLess(lease_index, init.index("g_governor.Init"))
        self.assertIn("ReleaseChartInstanceLease();", self.expert.split("void OnDeinit(const int reason)", 1)[1])

    def test_chart_instance_identity_lease_and_legacy_migration_are_fail_closed(self):
        self.assertIn('input string InpChartId="AUTO";', self.expert)
        self.assertIn("ResolveChartInstanceIdentity", self.expert)
        self.assertIn("ulong magic_suffix=(g_instance_hash & 0x000FFFFFFFFFFFFF)*2;", self.expert)
        self.assertIn("g_str01_magic_number=860000000000+magic_suffix+1;", self.expert)
        self.assertIn("g_str02_magic_number=860000000000+magic_suffix+2;", self.expert)
        self.assertIn('g_policy.policy_id="TSI_"+(string)g_instance_hash;', self.expert)
        self.assertIn("AcquireChartInstanceLease", self.expert)
        self.assertIn("ReleaseChartInstanceLease", self.expert)
        self.assertIn("CheckLegacySharedState", self.expert)
        self.assertIn("(InpMaintenanceAction==TS_MAINT_LEGACY_RECONCILE)", self.expert)
        self.assertIn("(InpMaintenanceAction==TS_MAINT_LEGACY_CLEAR_HALT)", self.expert)
        self.assertIn("LEGACY_ACCOUNT_WIDE_HALT_REQUIRES_OPERATOR_RECONCILIATION", self.governor)

    def test_legacy_migration_audit_is_read_only_and_reports_all_clear_conditions(self):
        self.assertIn("TS_MAINT_LEGACY_AUDIT=7", self.expert)
        self.assertIn("InpMaintenanceAction>TS_MAINT_LEGACY_AUDIT", self.expert)
        init = section(self.expert, "int OnInit(void)", "void OnDeinit(const int reason)")
        self.assertIn("g_legacy_governor.InitLegacyAuditOnly(legacy_reason)", init)
        self.assertIn("g_legacy_governor.AuditLegacyMigrationState(audit_report,audit_reason)", init)
        self.assertLess(init.index("AuditLegacyMigrationState"), init.index("g_governor.Init("))
        self.assertIn("TS_MAINT_LEGACY_AUDIT", self.expert)
        audit = section(self.governor, "bool AuditLegacyMigrationState", "bool IsInitialized")
        for token in ("FileIsExist(m_kill_path,FILE_COMMON)", "FileIsExist(m_halt_path,FILE_COMMON)",
                      "STR1_RESERVATION_RELEASED", "PositionsTotal()", "OrdersTotal()",
                      "8600101", "8600201", "legacy_clear_eligible"):
            self.assertIn(token, audit)
        for forbidden in ("FileDelete(", "FileWrite", "AppendEvent(", "AppendHaltEvent(",
                          "ClearMasterKillSwitch(", "ReleaseReservation("):
            self.assertNotIn(forbidden, audit)
        audit_init = section(self.governor, "bool InitLegacyAuditOnly", "bool AuditLegacyMigrationState")
        self.assertNotIn("BeginTransaction(", audit_init)
        self.assertNotIn("FileOpen(", audit_init)

    def test_legacy_clear_still_requires_no_active_reservations_or_open_account_trades(self):
        clear = section(self.governor, "bool ClearMasterKillSwitch", "bool EvaluateAndReserve")
        self.assertIn("rows[i].state!=STR1_RESERVATION_RELEASED", clear)
        self.assertIn("PositionsTotal()", clear)
        self.assertIn("OrdersTotal()", clear)
        self.assertIn("IsGovernorMagic", clear)
        self.assertIn("if(!m_is_instance_scoped) return true;", self.governor)

if __name__ == "__main__":
    unittest.main()
