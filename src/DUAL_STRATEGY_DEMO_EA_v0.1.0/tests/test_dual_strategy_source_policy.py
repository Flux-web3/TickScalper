from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
EXPERT = ROOT / "MQL5" / "Experts" / "DualStrategyDemoEA.mq5"
STR2 = ROOT / "MQL5" / "Include" / "STR1" / "Strategy" / "STR1_SessionMomentum.mqh"
LICENSE = ROOT.parent.parent / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "STR1" / "Access" / "STR1_LocalLicense.mqh"
GOVERNOR = ROOT.parent.parent / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" / "Execution" / "STR1_AccountRiskGovernor.mqh"
ADAPTER = ROOT.parent.parent / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" / "Execution" / "STR1_ExecutionAdapter.mqh"
FEATURE = ROOT.parent.parent / "src" / "STR1_v0.4.0" / "MQL5" / "Include" / "TickScalper" / "Features" / "FeatureEngine.mqh"
MOMENTUM = ROOT.parent.parent / "src" / "STR1_v0.4.0" / "MQL5" / "Include" / "TickScalper" / "Strategies" / "TickMomentum.mqh"


class DualStrategySourcePolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.expert = EXPERT.read_text(encoding="utf-8")
        cls.str2 = STR2.read_text(encoding="utf-8")
        cls.license = LICENSE.read_text(encoding="utf-8")
        cls.governor = GOVERNOR.read_text(encoding="utf-8")
        cls.adapter = ADAPTER.read_text(encoding="utf-8")
        cls.feature = FEATURE.read_text(encoding="utf-8")
        cls.momentum = MOMENTUM.read_text(encoding="utf-8")

    def test_private_build_only_bypasses_login_licence_gate(self):
        self.assertIn("#define STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE 1", self.expert)
        self.assertIn('g_server!="Tickmill-Demo"', self.expert)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", self.expert)
        self.assertNotIn("STR1_LocalLicenseInitialize(", self.expert)

    def test_both_strategies_are_independently_switchable_and_trade_capable(self):
        self.assertIn("input bool   InpEnableSTR01=true", self.expert)
        self.assertIn("input bool   InpEnableSTR02=true", self.expert)
        self.assertIn('TryOpenStrategyTrade("STR1"', self.expert)
        self.assertIn('TryOpenStrategyTrade("STR2"', self.expert)
        self.assertIn("InpSTR01MagicNumber", self.expert)
        self.assertIn("InpSTR02MagicNumber", self.expert)
        self.assertIn("config.max_lookback_elapsed_ms=InpSTR01MaxFeatureHorizonMs", self.expert)
        self.assertIn("CloseOwnedPositionOnce", self.expert)

    def test_daily_loss_and_trade_risk_have_editable_defaults_without_code_ceiling(self):
        self.assertIn("input double InpDailyLossLimitPercent=10.00;", self.expert)
        self.assertIn("input double InpRiskPerTradePercent=0.25;", self.expert)
        self.assertNotIn("InpDailyLossLimitPercent>10.0", self.expert)
        self.assertNotIn("InpRiskPerTradePercent>1.0", self.expert)
        self.assertIn("g_policy.max_daily_loss_currency=equity*InpDailyLossLimitPercent/100.0;", self.expert)

    def test_str01_volume_is_computed_from_cash_risk_and_str2_lot_remains_editable(self):
        self.assertIn("input double InpSTR02EntryVolumeLots=0.01;", self.expert)
        self.assertIn("const double InpSTR01MaxOrderVolumeLots=100.0;", self.expert)
        self.assertIn("g_policy.max_order_volume_lots=InpSTR01MaxOrderVolumeLots;", self.expert)
        self.assertIn("CalculateSTR01RiskBasedVolume", self.expert)
        self.assertIn("risk_budget/total_risk_per_lot", self.expert)
        self.assertIn("MathFloor((allowed_volume-volume_min)/volume_step", self.expert)
        self.assertIn("planned_risk>risk_budget+0.01", self.expert)
        self.assertNotIn("InpSTR01MaxOrderVolumeLots>100.0", self.expert)
        self.assertNotIn("policy.max_order_volume_lots>0.01", self.governor)

    def test_ordinary_owner_controls_are_limited_to_basic_trading_and_cost_review(self):
        for declaration in (
            "input bool   InpAllowDemoTrading=false;",
            "input bool   InpEnableSTR01=true;",
            "input bool   InpEnableSTR02=true;",
            "input double InpSTR02EntryVolumeLots=0.01;",
            "input double InpRiskPerTradePercent=0.25;",
            "input double InpDailyLossLimitPercent=10.00;",
            "input bool   InpBrokerCostsReviewed=false;",
            "input double InpTradingCostReservePerLot=0.0;",
            "input bool   InpApplyUpdatedRiskSettings=false;",
            "input bool   InpResetRiskReferenceToCurrentEquity=false;",
            "input bool   InpClearPersistentEmergencyHalt=false;",
            "input bool   InpReconcileUnconfirmedSubmissions=false;",
        ):
            self.assertIn(declaration, self.expert)

    def test_account_risk_and_execution_limits_are_internal_presets(self):
        for declaration in (
            "const double InpMaxMarginUsePercent=30.00;",
            "const int    InpMaxOpenPositions=8;",
            "const double InpTotalOpenRiskPercent=20.00;",
            "const double InpPerSymbolRiskPercent=20.00;",
            "const double InpPerStrategyRiskPercent=20.00;",
            "const int    InpMaxDeviationPoints=5;",
            "const int    InpMaxSpreadPoints=50;",
            "const int    InpMaxQuoteAgeSeconds=3;",
            "const int    InpOrderIntentLifetimeSeconds=10;",
            "const int    InpPositionConfirmationTimeoutSeconds=5;",
            "const int    InpManagementTimerIntervalMilliseconds=500;",
            "const int    InpUnconfirmedSubmissionGraceSeconds=60;",
        ):
            self.assertIn(declaration, self.expert)
            self.assertNotIn("input "+declaration.removeprefix("const "), self.expert)

    def test_strategy_parameters_are_internal_presets(self):
        names = (
            "InpTickBufferCapacity", "InpSTR01LookbackChanges",
            "InpSTR01MinDisplacementTicks", "InpSTR01MinDirectionalPersistence",
            "InpSTR01MaxSpreadTicks", "InpSTR01MaxIntertickGapMs",
            "InpSTR01MaxFeatureHorizonMs", "InpSTR01CooldownSeconds",
            "InpSTR01MinVelocityTicksPerSecond", "InpSTR01StopRmsMultiplier",
            "InpSTR01StopSpreadMultiplier", "InpSTR01MinStopTicks",
            "InpSTR01EntryProjectionFraction", "InpSTR01EntryCostCoverageMultiple",
            "InpSTR01ProfitTargetR", "InpSTR01MaxOrderVolumeLots", "InpSTR01MaxHoldMinutes",
            "InpSTR02LookbackM1Bars", "InpSTR02MinImpulseATR",
            "InpSTR02MinDirectionalEfficiency", "InpSTR02UseSessionFilter",
            "InpSTR02SessionStartHour", "InpSTR02SessionEndHour",
            "InpSTR02CooldownSeconds", "InpSTR02StopATRMultiple",
            "InpSTR02TargetATRMultiple", "InpSTR02MaxHoldMinutes",
        )
        for name in names:
            start=self.expert.index(name)
            declaration=self.expert[max(0,start-30):start+len(name)+2]
            self.assertIn("const ", declaration)
            self.assertNotIn("input ", declaration)

    def test_no_old_hidden_ceiling_remains_in_active_order_governor(self):
        for forbidden in (
            "max_order_volume_lots>0.01",
            "max_margin_use_percent_equity>4.0",
            "max_open_positions>4",
            "max_quote_age_seconds>30",
            "steps>50000",
        ):
            self.assertNotIn(forbidden, self.governor)

    def test_str01_risk_sizing_is_explicit_before_the_governor_and_not_silently_changed_afterward(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        governor_entry = self.governor.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertIn("CalculateSTR01RiskBasedVolume", entry)
        self.assertIn("intent.requested_volume=requested_volume;", entry)
        self.assertIn("double approved_volume=NormalizeDouble(intent.requested_volume,8);", governor_entry)
        self.assertNotIn("for(int step=steps;step>=0;step--)", governor_entry)
        self.assertNotIn("MathMin(intent.requested_volume,policy.max_order_volume_lots)", governor_entry)
        self.assertIn("STR-02 does not silently resize its requested lot", entry)

    def test_exact_requested_lots_are_checked_against_live_broker_contract(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        self.assertIn("SYMBOL_VOLUME_MIN", entry)
        self.assertIn("SYMBOL_VOLUME_MAX", entry)
        self.assertIn("SYMBOL_VOLUME_STEP", entry)
        self.assertIn("requested lot size does not match the broker", entry)
        self.assertIn("REQUESTED_VOLUME_NOT_ALIGNED_TO_BROKER_VOLUME_STEP", self.governor)

    def test_execution_adapter_validates_volume_from_broker_minimum_and_step(self):
        self.assertIn("approved_volume_steps=(decision.approved_volume-volume_min)/volume_step", self.adapter)
        self.assertIn("decision.approved_volume>volume_max", self.adapter)
        self.assertIn("APPROVED_VOLUME_OUTSIDE_BROKER_RANGE_OR_OFF_VOLUME_STEP", self.adapter)

    def test_str01_minimum_lot_and_cash_budget_fail_closed_while_str2_exact_lot_is_checked(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        self.assertIn("RISK_BUDGET_BELOW_BROKER_MINIMUM_LOT", self.expert)
        self.assertIn("planned_risk>risk_budget+0.01", self.expert)
        self.assertIn("STR-02 does not silently resize its requested lot", entry)
        self.assertIn("REQUESTED_LOT_SIZE_EXCEEDS_REMAINING_TRADE_OR_OPEN_RISK_BUDGET", self.governor)

    def test_one_validated_quote_drives_protection_and_requested_lot_risk(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        self.assertIn("BuildSTR01TickStop(tick,signal.direction,g_str01_features", entry)
        self.assertIn("STR01CostEdgePass(tick,signal", entry)
        self.assertIn("CalculateSTR01RiskBasedVolume", entry)
        self.assertIn("BuildProtectivePrices(tick,signal.direction", entry)
        self.assertIn("double requested_entry=(signal.direction>0 ? tick.ask : tick.bid);", entry)
        self.assertIn("take_profit=0.0;", entry)
        self.assertNotIn("SymbolInfoTick(_Symbol,risk_tick)", entry)
        builder = self.expert.split("bool BuildProtectivePrices", 1)[1].split("void BuildRiskPolicy", 1)[0]
        self.assertNotIn("SymbolInfoTick(_Symbol,tick)", builder)

    def test_order_intent_lifetime_is_editable(self):
        self.assertIn("const int    InpOrderIntentLifetimeSeconds=10;", self.expert)
        self.assertIn("intent.expires_at=now+InpOrderIntentLifetimeSeconds;", self.expert)

    def test_str01_signal_uses_tick_features_not_m1_atr(self):
        evaluate = self.expert.split("void EvaluateSTR01", 1)[1].split("void EvaluateSTR02", 1)[0]
        self.assertIn("g_feature_engine.Calculate(g_tick_buffer,InpSTR01LookbackChanges", evaluate)
        self.assertIn("InpSTR01MinVelocityTicksPerSecond", evaluate)
        self.assertIn("g_str01_features.rms_mid_move_ticks", evaluate)
        self.assertNotIn("CalculateATR", evaluate)
        self.assertNotIn("InpSTR01ATRPeriod", self.expert)
        self.assertIn("lookback_elapsed_ms", self.feature)
        self.assertIn("config.max_lookback_elapsed_ms", self.momentum)
        self.assertIn("FEATURE_HORIZON_GATE", self.momentum)
        self.assertIn("InpSTR01MaxFeatureHorizonMs", self.expert)

    def test_same_symbol_ownership_requires_hedging(self):
        self.assertIn("ACCOUNT_MARGIN_MODE_RETAIL_HEDGING", self.expert)
        self.assertIn("POSITION_MAGIC", self.expert)

    def test_str01_uses_server_stop_and_dynamic_tick_exit_without_fixed_tp(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        manager = self.expert.split("void ManageStrategyPosition", 1)[1].split("void ManageAllStrategyPositions", 1)[0]
        filled = self.governor.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        self.assertIn("intent.stop_loss_price=stop_loss", entry)
        self.assertIn("take_profit=0.0;", entry)
        self.assertIn("intent.take_profit_price=take_profit;", entry)
        self.assertIn("DYNAMIC_TICK_PROFIT_EXIT", manager)
        self.assertIn("OPPOSITE_TICK_MOMENTUM", manager)
        self.assertIn("InpSTR01ProfitTargetR", manager)
        self.assertIn("take_profit_matches", filled)
        self.assertIn("POSITION_TP", filled)
        self.assertIn("intent.take_profit_price==0.0", filled)
        self.assertIn("InpSTR01MaxHoldMinutes", self.expert)

    def test_str2_is_session_conditioned_and_uses_closed_m1_bars(self):
        self.assertIn("CopyRates(symbol,PERIOD_M1,1,needed,bars)", self.str2)
        self.assertIn("double displacement=bars[0].close-bars[lookback_bars].close", self.str2)
        self.assertIn("double change=bars[i].close-bars[i+1].close", self.str2)
        self.assertIn("const int max_quote_age_seconds", self.str2)
        self.assertIn("(long)now-(long)tick.time>max_quote_age_seconds", self.str2)
        self.assertIn("STR2_IsSessionOpen", self.str2)
        self.assertIn("impulse<min_impulse_atr", self.str2)
        self.assertIn("efficiency<min_directional_efficiency", self.str2)
        self.assertNotIn("lookback_bars>120", self.str2)
        self.assertNotIn("max_quote_age_seconds>10", self.str2)
        self.assertNotIn("OrderSend(", self.str2)
        self.assertNotIn("CTrade", self.str2)

    def test_saved_reference_equity_and_prior_cooldowns_are_reused(self):
        self.assertIn("BuildRiskPolicy(reference_equity)", self.expert)
        self.assertIn("LoadBoundPolicyReferenceEquity", self.expert)
        self.assertIn("GetLastStrategyIntentTime", self.expert)
        self.assertIn("RefreshSharedRiskPolicy", self.expert)

    def test_policy_settings_can_be_applied_without_resetting_saved_equity(self):
        self.assertIn("input bool   InpApplyUpdatedRiskSettings=false;", self.expert)
        self.assertIn("CheckAccountRiskPolicyBinding", self.expert)
        self.assertIn("InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity", self.expert)
        self.assertIn("Risk settings applied.", self.expert)
        self.assertIn("policy_id=\"TS_DUAL_DEMO_V020\"", self.expert)

    def test_str2_waits_for_a_new_closed_bar_after_attach_or_restart(self):
        self.assertIn("g_str02_bar_initialized", self.expert)
        self.assertIn("WAITING_FOR_NEXT_CLOSED_M1_BAR_AFTER_ATTACH", self.expert)
        self.assertIn("signal.last_closed_bar_time<=g_last_str02_bar", self.expert)

    def test_rebind_requires_master_off_and_account_flat(self):
        self.assertIn("InpResetRiskReferenceToCurrentEquity", self.expert)
        self.assertIn('"REBIND_STR1_ACCOUNT_RISK_POLICY"', self.expert)
        self.assertIn("POLICY_REBIND_REQUIRES_MASTER_TRADING_OFF", self.governor)
        self.assertIn("POLICY_REBIND_REQUIRES_NO_ACTIVE_RESERVATIONS_POSITIONS_OR_ORDERS", self.governor)

    def test_offline_licence_clock_never_moves_its_persisted_watermark_backwards(self):
        refresh = self.license.split("bool STR1_LocalLicenseRefresh", 1)[1].split("bool STR1_LocalLicenseInitialize", 1)[0]
        self.assertIn("previous_last_utc=g_str1_license_last_utc", refresh)
        self.assertIn("watermark=(previous_last_utc>now ? previous_last_utc : now)", refresh)
        self.assertIn("GlobalVariablesFlush()", refresh)
        self.assertIn("LOCAL_CLOCK_GUARD_PERSIST_READBACK_FAILED", refresh)
        self.assertNotIn("g_str1_license_last_utc=now;", refresh)

    def test_shared_policy_sync_is_rate_limited_and_fails_closed(self):
        refresh = self.expert.split("bool RefreshSharedRiskPolicy", 1)[1].split("void TryOpenStrategyTrade", 1)[0]
        self.assertIn("now-g_last_policy_refresh_time<5", refresh)
        self.assertIn("g_shared_policy_ready=false", refresh)
        self.assertIn("g_shared_policy_ready=true", refresh)
        self.assertIn("EvaluateAndReserve", self.expert)

    def test_entry_path_checks_reservation_atomically_not_with_a_separate_file_read(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        self.assertNotIn("FindActiveReservationForPosition", entry)
        self.assertIn("EvaluateAndReserve", entry)
        self.assertIn("Duplicate positions and reservations are checked atomically", entry)

    def test_manager_throttles_empty_position_reconciliation_and_labels_it_accurately(self):
        manager = self.expert.split("void ManageStrategyPosition", 1)[1].split("void ManageAllStrategyPositions", 1)[0]
        self.assertIn("now-last_reservation_check<5", manager)
        self.assertIn("RESERVATION RECONCILIATION DEFERRED (no owned position)", manager)
        tick = self.expert.split("void OnTick", 1)[1].split("void OnTimer", 1)[0]
        self.assertIn("ManageAllStrategyPositions()", tick)
        self.assertLess(tick.index("ManageAllStrategyPositions()"),tick.index('TryOpenStrategyTrade("STR1"'))
        timer = self.expert.split("void OnTimer", 1)[1]
        self.assertIn("ManageAllStrategyPositions", timer)

    def test_strategy_entries_are_tick_driven_and_stale_quote_reasons_are_specific(self):
        tick = self.expert.split("void OnTick", 1)[1].split("void OnTimer", 1)[0]
        timer = self.expert.split("void OnTimer", 1)[1]
        self.assertIn('TryOpenStrategyTrade("STR1"', tick)
        self.assertIn('TryOpenStrategyTrade("STR2"', tick)
        self.assertNotIn("TryOpenStrategyTrade(", timer)
        self.assertIn("EvaluateSTR02()", timer)
        self.assertIn("ManageAllStrategyPositions()", timer)
        self.assertIn("ENTRY_QUOTE_UNAVAILABLE_", self.expert)
        self.assertIn("ENTRY_QUOTE_INVALID_", self.expert)
        self.assertIn("ENTRY_QUOTE_CLOCK_SKEW_", self.expert)
        self.assertIn("ENTRY_QUOTE_STALE_", self.expert)
        self.assertIn("Waiting for a fresh broker tick.", self.expert)
        self.assertNotIn("ENTRY BLOCKED: quote is stale or unavailable.", self.expert)

    def test_quote_age_input_is_used_through_entry_exposure_and_position_close_paths(self):
        self.assertIn("intent.max_quote_age_seconds<1", self.governor)
        self.assertIn("exposure_age>max_quote_age_seconds", self.governor)
        self.assertIn("(long)TimeTradeServer()-(long)tick.time>intent.max_quote_age_seconds", self.governor)
        self.assertIn("intent.max_quote_age_seconds=InpMaxQuoteAgeSeconds;", self.expert)
        self.assertIn("InpSTR01MaxHoldMinutes,InpMaxQuoteAgeSeconds", self.expert)
        self.assertIn("InpSTR02MaxHoldMinutes,InpMaxQuoteAgeSeconds", self.expert)
        self.assertNotIn("max_spread_points,max_quote_age_seconds", self.expert)
        self.assertNotIn("max_spread_points", self.adapter.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0])
        self.assertIn("max_quote_age_seconds<1", self.adapter)
        self.assertIn("(long)TimeTradeServer()-(long)tick.time>max_quote_age_seconds", self.adapter)
        self.assertNotIn("(long)TimeTradeServer()-(long)tick.time>3", self.adapter)

    def test_status_panel_shows_all_algo_permissions(self):
        self.assertIn("TERMINAL_TRADE_ALLOWED", self.expert)
        self.assertIn("MQL_TRADE_ALLOWED", self.expert)
        self.assertIn("ACCOUNT_TRADE_ALLOWED", self.expert)
        self.assertIn("Comment(panel)", self.expert)

    def test_governor_lock_is_exclusive_and_retries_brief_contention(self):
        begin = self.governor.split("bool BeginTransaction", 1)[1].split("void EndTransaction", 1)[0]
        self.assertIn("for(int attempt=0;attempt<4;attempt++)", begin)
        self.assertIn("lock_error!=5004", begin)
        self.assertIn("Sleep(5*(attempt+1))", begin)
        self.assertIn("FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON", begin)
        self.assertNotIn("FILE_SHARE_WRITE", begin)

    def test_entry_permission_checks_explain_master_terminal_ea_and_account(self):
        self.assertIn("Master trading is OFF", self.expert)
        self.assertIn("MT5 global Algo Trading button is OFF", self.expert)
        self.assertIn("'Allow Algo Trading' is OFF", self.expert)
        self.assertIn("broker/account currently does not allow trading", self.expert)

    def test_initialisation_errors_are_specific_and_both_strategies_may_be_off(self):
        self.assertIn("ValidInputs(string &reason)", self.expert)
        self.assertIn('PrintFormat("DUAL EA INIT FAILED: %s",input_error)', self.expert)
        self.assertNotIn("DUAL EA INIT FAILED: invalid inputs or unsupported symbol.", self.expert)
        self.assertNotIn("if(!InpEnableSTR01 && !InpEnableSTR02)", self.expert)

    def test_take_profit_stop_out_and_manual_closes_release_only_after_full_history_reconciliation(self):
        history = self.governor.split("bool VerifyFlatHistory", 1)[1].split("public:", 1)[0]
        for reason in ("DEAL_REASON_SL", "DEAL_REASON_TP", "DEAL_REASON_SO",
                       "DEAL_REASON_CLIENT", "DEAL_REASON_MOBILE", "DEAL_REASON_WEB"):
            self.assertIn(reason, history)
        self.assertIn("DEAL_REASON_EXPERT && deal_magic==magic", history)
        self.assertIn("HistorySelectByPosition(position_id)", history)
        self.assertIn("MathAbs(entry_volume-exit_volume)>step*0.5", history)
        self.assertIn("DEAL_POSITION_ID", history)

    def test_daily_loss_is_a_broker_day_gate_not_a_permanent_emergency_halt(self):
        daily = self.governor.split("if(daily_net<=-policy.max_daily_loss_currency)", 1)[1].split("double current_risk", 1)[0]
        self.assertIn("DAILY_NET_PNL_LIMIT_REACHED_FOR_BROKER_DAY", daily)
        self.assertNotIn("PersistAccountHalt", daily)
        self.assertNotIn("WriteKillSwitch", daily)

    def test_risk_reducing_closes_are_not_blocked_by_entry_spread_ceiling(self):
        close = self.adapter.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertNotIn("max_spread_points", close)
        self.assertNotIn("(tick.ask-tick.bid)/point>", close)
        self.assertIn("max_quote_age_seconds", close)
        self.assertIn("SelectSupportedFillMode(symbol,close_fill_mode", close)
        self.assertIn("CloseOwnedPositionOnce", self.expert)
        self.assertNotIn("max_spread_points,max_quote_age_seconds", self.expert)

    def test_emergency_halt_has_a_guarded_owner_recovery_control(self):
        self.assertIn("input bool   InpClearPersistentEmergencyHalt=false;", self.expert)
        self.assertIn('ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",reason)', self.expert)
        self.assertIn("Emergency halt cleared.", self.expert)
        clear = self.governor.split("bool ClearMasterKillSwitch", 1)[1].split("bool EvaluateAndReserve", 1)[0]
        self.assertIn("PositionsTotal()>0 || OrdersTotal()>0", clear)
        self.assertIn("CANNOT_CLEAR_KILL_SWITCH_WITH_ACTIVE_RESERVATIONS", clear)

    def test_broker_execution_mode_preflight_supports_tickmill_market_ioc_safely(self):
        self.assertIn("SYMBOL_TRADE_EXEMODE", self.expert)
        self.assertIn("SYMBOL_FILLING_MODE", self.expert)
        self.assertIn("BROKER SYMBOL PREFLIGHT", self.expert)
        self.assertIn("BROKER SYMBOL ENTRY BLOCK", self.expert)
        self.assertIn("IOC_available=%s", self.expert)
        self.assertIn("selected_fill=%s", self.expert)
        self.assertIn("Market Execution uses broker-supported IOC", self.expert)
        self.assertIn("post_fill_deviation_guard=YES", self.expert)
        self.assertIn("GetSupportedFillMode", self.expert)
        self.assertIn("SelectSupportedFillMode", self.adapter)
        self.assertIn("EXCHANGE_OR_UNKNOWN_ENTRY_EXECUTION_MODE_NOT_SUPPORTED", self.adapter)
        self.assertIn("MARKET_EXECUTION_HAS_NO_SUPPORTED_FOK_OR_IOC_FILL_MODE", self.adapter)
        self.assertIn("SYMBOL_FILLING_IOC", self.adapter)
        self.assertIn("IOC_PARTIAL_ENTRY_REQUIRES_OPERATOR_RECONCILIATION", self.adapter)
        self.assertIn("IOC_PARTIAL_CLOSE_REQUIRES_OPERATOR_RECONCILIATION", self.adapter)

    def test_margin_ceiling_uses_saved_equity_reference_pre_and_post_fill(self):
        self.assertIn("available_margin=policy.reference_equity*policy.max_margin_use_percent_equity/100.0-margin_used", self.governor)
        self.assertIn("decision.margin_use_percent_after=100.0*(margin_used+approved_margin)/policy.reference_equity", self.governor)
        self.assertIn("margin_limit=policy.reference_equity*policy.max_margin_use_percent_equity/100.0", self.governor)
        self.assertNotIn("available_margin=equity*policy.max_margin_use_percent_equity", self.governor)
        self.assertNotIn("margin_limit=equity*policy.max_margin_use_percent_equity", self.governor)

    def test_position_limit_panel_is_explicitly_account_wide_and_source_version_matches_package(self):
        self.assertIn("const int    InpMaxOpenPositions=8;", self.expert)
        self.assertIn("PositionsTotal()", self.expert)
        self.assertIn("Position cap (incl. active reservations)", self.expert)
        self.assertIn("TickScalper Dual Strategy DEMO EA v0.2.0", self.expert)
        self.assertIn("now-opened_at>(long)max_hold_minutes*60", self.expert)

    def test_pre_submission_rechecks_daily_loss_and_does_not_create_persistent_halt(self):
        pre_send = self.governor.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        self.assertIn("CalculateDailyNetPnl(daily_net,daily_reason)", pre_send)
        self.assertIn("DAILY_NET_PNL_LIMIT_REACHED_BEFORE_SUBMISSION", pre_send)
        self.assertNotIn("PersistAccountHalt", pre_send)
        self.assertIn("bool ValidateFilledPositionRisk", self.governor)
        post_fill = self.governor.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        self.assertNotIn("CalculateDailyNetPnl", post_fill)
        self.assertNotIn("POST_FILL_DAILY_LOSS_LIMIT_REACHED", post_fill)
        self.assertIn("POST_FILL_SINGLE_TRADE_RISK_OVERRUN", post_fill)

    def test_failed_pre_submission_validation_releases_only_a_verified_unused_reservation(self):
        submit = self.adapter.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0]
        block = submit.split("if(!governor.ValidateReservedIntent", 1)[1].split("MqlTradeRequest request", 1)[0]
        self.assertIn("governor.ReleasePreSend(intent.intent_id,release_reason)", block)
        self.assertIn("PRE_SUBMISSION_VALIDATION_FAILED_NO_ORDER_SENT_RESERVATION_RELEASED", block)
        release = self.governor.split("bool ReleasePreSend", 1)[1].split("bool ReleaseDefinitiveRejection", 1)[0]
        self.assertIn("rows[index].state!=STR1_RESERVATION_RESERVED", release)
        self.assertIn("HasMatchingPositionOrOrder(row.symbol,row.magic_number)", release)
        self.assertIn("CANNOT_RELEASE_WHILE_MATCHING_POSITION_OR_ORDER_EXISTS", release)

    def test_fill_visibility_timeout_is_owner_configurable_not_a_fixed_one_second_cap(self):
        self.assertIn("const int    InpPositionConfirmationTimeoutSeconds=5;", self.expert)
        self.assertIn("InpPositionConfirmationTimeoutSeconds<1", self.expert)
        manager = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        self.assertIn("InpPositionConfirmationTimeoutSeconds=5", self.expert)
        self.assertIn("pending.active=true", manager)
        self.assertIn("pending.started_ms=GetTickCount64()", manager)
        self.assertNotIn("while(true)", manager)
        self.assertNotIn("Sleep(", manager)
        poll = self.expert.split("void CheckPendingTradeConfirmation", 1)[1].split("void CheckPendingTradeConfirmations", 1)[0]
        self.assertIn("InpPositionConfirmationTimeoutSeconds", poll)
        self.assertIn("ConfirmPositionVisible", poll)
        self.assertIn("GetTickCount64()", poll)
        self.assertIn("MarkUnknown", poll)
        self.assertIn("EnableMasterKillSwitch", poll)
        self.assertNotIn("Sleep(", poll)
        self.assertIn("position confirmation timeout=%d sec", self.expert)
        tick = self.expert.split("void OnTick", 1)[1].split("void OnTimer", 1)[0]
        timer = self.expert.split("void OnTimer", 1)[1]
        self.assertIn("CheckPendingTradeConfirmations()", tick)
        self.assertIn("CheckPendingTradeConfirmations()", timer)

    def test_unconfirmed_submission_recovery_is_history_gated_and_cannot_force_clear_a_live_order(self):
        recovery = self.governor.split("bool ReconcileUnconfirmedSubmission", 1)[1].split("bool LoadBoundPolicyReferenceEquity", 1)[0]
        for required in (
            "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
            "grace_seconds<30",
            "PositionsTotal()",
            "OrdersTotal()",
            "HistorySelect(",
            "HistoryDealsTotal()",
            "HistoryOrdersTotal()",
            "VerifyFlatHistory(",
            "NO_FILL_RELEASE",
            "ORDER_VOLUME_INITIAL",
            "ORDER_VOLUME_CURRENT",
            "ORDER_STATE",
        ):
            self.assertIn(required, recovery)
        self.assertIn("UNCONFIRMED_RECOVERY_BROKER_HISTORY_UNAVAILABLE", recovery)
        self.assertIn("LIVE_ORDER_FOUND_RESERVATION_MUST_REMAIN_ACTIVE", recovery)
        self.assertIn("HISTORICAL_ORDER_STATE_OR_REMAINING_VOLUME_DOES_NOT_PROVE_NO_FILL", recovery)
        parser = self.governor.split('else if(action=="NO_FILL_RELEASE")', 1)[1].split('else', 1)[0]
        self.assertIn("STR1_RESERVATION_SUBMITTED", parser)
        self.assertIn("STR1_RESERVATION_UNKNOWN", parser)
        self.assertIn("rows[index].position_identifier!=0", parser)

    def test_owner_recovery_input_is_single_action_master_off_and_surfaces_orphaned_reservations(self):
        self.assertIn("input bool   InpReconcileUnconfirmedSubmissions=false;", self.expert)
        self.assertIn("const int    InpUnconfirmedSubmissionGraceSeconds=60;", self.expert)
        self.assertIn("InpUnconfirmedSubmissionGraceSeconds<30", self.expert)
        self.assertIn("maintenance_actions>1", self.expert)
        self.assertIn("g_governor.ReconcileUnconfirmedSubmission(", self.expert)
        self.assertIn("ea_master_enabled=InpAllowDemoTrading", self.expert)
        self.assertIn("terminal_algo_enabled=(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)", self.expert)
        self.assertIn("chart_algo_permission=(bool)MQLInfoInteger(MQL_TRADE_ALLOWED)", self.expert)
        self.assertIn("EA Inputs > Allow DEMO Trading", self.expert)
        self.assertIn("MT5 main-toolbar Algo Trading", self.expert)
        recovery_guard = self.expert.split("if(InpReconcileUnconfirmedSubmissions)", 1)[1].split("if(InpClearPersistentEmergencyHalt)", 1)[0]
        self.assertIn("Unconfirmed submission recovery NOT run.", recovery_guard)
        self.assertIn("chart_algo_permission", recovery_guard)
        self.assertIn("Set the first two to OFF", recovery_guard)
        self.assertIn("UNCONFIRMED SUBMISSION RECONCILIATION", self.expert)
        manager = self.expert.split("void ManageStrategyPosition", 1)[1].split("void ManageAllStrategyPositions", 1)[0]
        self.assertIn("reservation.position_identifier==0", manager)
        self.assertIn("UNCONFIRMED SUBMISSION REQUIRES ACCOUNT HALT AND RECONCILIATION", manager)

    def test_management_timer_is_editable_and_no_longer_fixed_to_one_second(self):
        self.assertIn("const int    InpManagementTimerIntervalMilliseconds=500;", self.expert)
        self.assertIn("InpManagementTimerIntervalMilliseconds<100", self.expert)
        self.assertIn("EventSetMillisecondTimer(InpManagementTimerIntervalMilliseconds)", self.expert)
        self.assertNotIn("EventSetTimer(1)", self.expert)
        self.assertIn("management timer=%d ms", self.expert)

    def test_status_panel_exposes_nonblocking_confirmation_and_editable_management_cadence(self):
        self.assertIn("g_str01_pending_confirmation.active", self.expert)
        self.assertIn("g_str02_pending_confirmation.active", self.expert)
        self.assertIn("fill confirmation:", self.expert)
        self.assertIn("CheckPendingTradeConfirmations()", self.expert)
        self.assertNotIn("Sleep(100)", self.expert)

    def test_postfill_sl_and_tp_must_both_match_the_approved_intent(self):
        filled = self.governor.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        for token in ("POSITION_SL", "POSITION_TP", "live_stop", "live_take_profit",
                      "intent.stop_loss_price", "intent.take_profit_price",
                      "POST_FILL_VOLUME_OR_SERVER_SLTP_DOES_NOT_MATCH_APPROVED_INTENT",
                      "POST_FILL_VOLUME_OR_SLTP_MISMATCH"):
            self.assertIn(token, filled)

    def test_orphaned_submitted_reservation_triggers_shared_account_halt(self):
        manager = self.expert.split("void ManageStrategyPosition", 1)[1].split("void ManageAllStrategyPositions", 1)[0]
        self.assertIn("reservation.position_identifier==0", manager)
        self.assertIn("UNCONFIRMED_SUBMISSION_REQUIRES_OPERATOR_REVIEW", manager)
        self.assertIn("g_governor.EnableMasterKillSwitch(", manager)
        self.assertIn("UNCONFIRMED SUBMISSION REQUIRES ACCOUNT HALT", manager)
        self.assertIn("account is halted", manager.lower())

    def test_persistent_halt_activation_is_idempotent_across_both_charts(self):
        activate = self.governor.split("bool EnableMasterKillSwitch", 1)[1].split("bool ClearMasterKillSwitch", 1)[0]
        self.assertIn("if(KillSwitchExists())", activate)
        self.assertIn("PERSISTENT_ACCOUNT_KILL_SWITCH_ALREADY_ACTIVE", activate)

    def test_active_nonblocking_confirmation_is_not_mistaken_for_a_terminal_orphan(self):
        manager = self.expert.split("void ManageStrategyPosition", 1)[1].split("void ManageAllStrategyPositions", 1)[0]
        self.assertIn("SPendingTradeConfirmation &pending", manager[:400])
        self.assertIn("pending.active && pending.intent.intent_id==reservation.intent_id", manager)
        self.assertLess(manager.index("pending.active && pending.intent.intent_id==reservation.intent_id"),
                        manager.index("EnableMasterKillSwitch("))


if __name__ == "__main__":
    unittest.main(verbosity=2)
