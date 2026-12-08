from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
EXPERT = ROOT / "MQL5" / "Experts" / "DualStrategyDemoEA.mq5"
STR2 = ROOT / "MQL5" / "Include" / "STR1" / "Strategy" / "STR1_SessionMomentum.mqh"
LICENSE = ROOT.parent.parent / "src" / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "STR1" / "Access" / "STR1_LocalLicense.mqh"
GOVERNOR = ROOT.parent.parent / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" / "Execution" / "STR1_AccountRiskGovernor.mqh"


class DualStrategySourcePolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.expert = EXPERT.read_text(encoding="utf-8")
        cls.str2 = STR2.read_text(encoding="utf-8")
        cls.license = LICENSE.read_text(encoding="utf-8")
        cls.governor = GOVERNOR.read_text(encoding="utf-8")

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

    def test_daily_loss_limit_defaults_to_ten_percent_and_remains_editable(self):
        self.assertIn("input double InpDailyLossLimitPercent=10.00;", self.expert)
        self.assertIn("InpDailyLossLimitPercent>10.0", self.expert)
        self.assertIn("g_policy.max_daily_loss_currency=equity*InpDailyLossLimitPercent/100.0;", self.expert)
        self.assertIn("g_governor.RebindAccountRiskPolicy", self.expert)

    def test_owner_inputs_are_plain_and_technical_thresholds_are_hidden(self):
        self.assertIn("input bool   InpAllowDemoTrading=false", self.expert)
        self.assertIn("input double InpEntryVolumeLots=0.01", self.expert)
        self.assertIn("input double InpRiskPerTradePercent=0.25", self.expert)
        self.assertIn("input bool   InpBrokerCostsReviewed=false", self.expert)
        self.assertIn("const int    InpSTR01LookbackChanges=20", self.expert)
        self.assertNotIn("input int    InpSTR01LookbackChanges", self.expert)
        self.assertNotIn("InpTradingStartServerTime", self.expert)
        self.assertNotIn("InpRiskInputsConfirmed", self.expert)
        self.assertNotIn("InpCostModelConfirmed", self.expert)

    def test_same_symbol_ownership_requires_hedging(self):
        self.assertIn("ACCOUNT_MARGIN_MODE_RETAIL_HEDGING", self.expert)
        self.assertIn("POSITION_MAGIC", self.expert)

    def test_both_strategies_have_broker_side_protection_and_independent_exits(self):
        self.assertIn("intent.stop_loss_price=stop_loss", self.expert)
        self.assertIn("intent.take_profit_price=take_profit", self.expert)
        self.assertIn("InpSTR01MaxHoldMinutes", self.expert)
        self.assertIn("InpSTR02MaxHoldMinutes", self.expert)

    def test_str2_is_session_conditioned_and_uses_closed_m1_bars(self):
        self.assertIn("CopyRates(symbol,PERIOD_M1,1,needed,bars)", self.str2)
        self.assertIn("double displacement=bars[0].close-bars[lookback_bars].close", self.str2)
        self.assertIn("double change=bars[i].close-bars[i+1].close", self.str2)
        self.assertIn("const int max_quote_age_seconds", self.str2)
        self.assertIn("(long)now-(long)tick.time>max_quote_age_seconds", self.str2)
        self.assertIn("STR2_IsSessionOpen", self.str2)
        self.assertIn("impulse<min_impulse_atr", self.str2)
        self.assertIn("efficiency<min_directional_efficiency", self.str2)
        self.assertNotIn("OrderSend(", self.str2)
        self.assertNotIn("CTrade", self.str2)

    def test_saved_reference_equity_and_prior_cooldowns_are_reused(self):
        self.assertIn("BuildRiskPolicy(reference_equity)", self.expert)
        self.assertIn("LoadBoundPolicyReferenceEquity", self.expert)
        self.assertIn("GetLastStrategyIntentTime", self.expert)
        self.assertIn("RefreshSharedRiskPolicy", self.expert)
        self.assertIn("MathAbs(reference_equity-g_policy.reference_equity)", self.expert)

    def test_str2_waits_for_a_new_closed_bar_after_attach_or_restart(self):
        self.assertIn("g_str02_bar_initialized", self.expert)
        self.assertIn("WAITING_FOR_NEXT_CLOSED_M1_BAR_AFTER_ATTACH", self.expert)
        self.assertIn("signal.last_closed_bar_time<=g_last_str02_bar", self.expert)

    def test_rebind_is_checkbox_confirmed_and_requires_master_off(self):
        self.assertIn("InpResetRiskReferenceToCurrentEquity", self.expert)
        self.assertIn('"REBIND_STR1_ACCOUNT_RISK_POLICY"', self.expert)
        self.assertIn("POLICY_REBIND_REQUIRES_MASTER_TRADING_OFF", self.governor)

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
        self.assertNotIn("ManageAllStrategyPositions", tick)
        timer = self.expert.split("void OnTimer", 1)[1]
        self.assertIn("ManageAllStrategyPositions", timer)

    def test_minimum_lot_preflight_explains_risk_rejection_without_increasing_size(self):
        entry = self.expert.split("void TryOpenStrategyTrade", 1)[1].split("void ManageStrategyPosition", 1)[0]
        self.assertIn("SYMBOL_VOLUME_MIN", entry)
        self.assertIn("OrderCalcProfit(minimum_order_type", entry)
        self.assertIn("minimum_total_risk>risk_budget", entry)
        self.assertIn("will not increase your risk or lot size", entry)
        self.assertIn("g_policy.reference_equity*InpRiskPerTradePercent/100.0", entry)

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
