from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
EXPERT = ROOT / "MQL5" / "Experts" / "DualStrategyDemoEA.mq5"
STR2 = ROOT / "MQL5" / "Include" / "STR1" / "Strategy" / "STR1_SessionMomentum.mqh"


class DualStrategySourcePolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.expert = EXPERT.read_text(encoding="utf-8")
        cls.str2 = STR2.read_text(encoding="utf-8")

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
        self.assertIn("InpSTR01MaxFeatureHorizonMs<=0", self.expert)
        self.assertIn("InpTradingStartServerTime<=TimeTradeServer()+120", self.expert)
        self.assertIn("now<InpTradingStartServerTime", self.expert)
        self.assertIn("CloseOwnedPositionOnce", self.expert)

    def test_daily_loss_limit_defaults_to_ten_percent_and_remains_editable(self):
        self.assertIn("input double InpDailyLossLimitPercent=10.00;", self.expert)
        self.assertIn("InpDailyLossLimitPercent>10.0", self.expert)
        self.assertIn("g_policy.max_daily_loss_currency=equity*InpDailyLossLimitPercent/100.0;", self.expert)
        self.assertIn("g_governor.RebindAccountRiskPolicy", self.expert)

    def test_shared_risk_and_execution_are_mandatory(self):
        self.assertIn("EvaluateAndReserve", self.expert)
        self.assertIn("SubmitMarketOnce", self.expert)
        self.assertIn("ConfirmPositionVisible", self.expert)
        self.assertIn("ReleaseAfterFlatHistory", self.expert)
        self.assertIn("InpRiskInputsConfirmed", self.expert)
        self.assertIn("InpCostModelConfirmed", self.expert)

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

    def test_str2_only_generates_one_signal_per_closed_m1_bar(self):
        self.assertIn("signal.last_closed_bar_time<=g_last_str02_bar", self.expert)
        self.assertIn("g_last_str02_bar=signal.last_closed_bar_time", self.expert)


if __name__ == "__main__":
    unittest.main(verbosity=2)
