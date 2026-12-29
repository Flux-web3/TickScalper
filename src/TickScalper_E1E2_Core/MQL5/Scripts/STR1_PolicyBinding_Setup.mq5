//+------------------------------------------------------------------+
//| STR1_PolicyBinding_Setup.mq5                                     |
//| Owner-run, one-time initialisation of one new Tickmill DEMO      |
//| account. PREVIEW writes nothing. COMMIT needs the fingerprint    |
//| shown by PREVIEW, an exact phrase and a native Yes/No dialog.    |
//| No order functions, no HALT operation, no replacement of files.  |
//| Contains no recommended value: every limit must be typed.        |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "One-time STR1 policy setup for a NEW Tickmill DEMO account. PREVIEW first. Does not trade."
#property script_show_inputs

#include <STR1/Execution/STR1_PolicySetup.mqh>

enum ENUM_STR1_SETUP_MODE
  {
   STR1_SETUP_PREVIEW=0, // PREVIEW: check and show, write nothing
   STR1_SETUP_COMMIT=1   // COMMIT: create the binding once
  };

input group "01 — Mode and confirmation"
input ENUM_STR1_SETUP_MODE InpMode=STR1_SETUP_PREVIEW;
input long   InpExpectedAccountLogin=0;
input bool   InpIDeclareAccountNeverUsedByStr1=false;
input string InpTypedFingerprint=""; // COMMIT only: copy from PREVIEW.
input string InpTypedPhrase="";      // COMMIT only.

input group "02 — Risk policy (owner's own values; -1 = not supplied)"
input string InpPolicyId="";
input double InpMaxTradeRiskCurrency=-1.0;
input double InpMaxOrderVolumeLots=-1.0;
input double InpMaxTotalOpenRiskCurrency=-1.0;
input double InpMaxSymbolOpenRiskCurrency=-1.0;
input double InpMaxStrategyOpenRiskCurrency=-1.0;
input double InpMaxMarginUsePercentEquity=-1.0;
input double InpMaxDailyLossCurrency=-1.0;
input int    InpMaxOpenPositions=-1;
input double InpCommissionReservePerLot=-1.0;
input double InpSwapReservePerLot=-1.0;
input double InpSlippageReservePerLot=-1.0;
input double InpOtherFeeReservePerLot=-1.0;
input int    InpMaxEntryDeviationPoints=-1;

void OnStart()
  {
   STR1_RiskPolicy policy;
   ZeroMemory(policy);
   policy.policy_id=InpPolicyId;
   policy.expected_company=STR1_SETUP_COMPANY;
   policy.expected_server=STR1_SETUP_SERVER;
   policy.expected_account_currency=STR1_SETUP_CURRENCY;
   policy.expected_account_login=InpExpectedAccountLogin;
   policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   policy.master_enabled=false;
   policy.max_trade_risk_currency=InpMaxTradeRiskCurrency;
   policy.max_order_volume_lots=InpMaxOrderVolumeLots;
   policy.max_total_open_risk_currency=InpMaxTotalOpenRiskCurrency;
   policy.max_symbol_open_risk_currency=InpMaxSymbolOpenRiskCurrency;
   policy.max_strategy_open_risk_currency=InpMaxStrategyOpenRiskCurrency;
   policy.max_margin_use_percent_equity=InpMaxMarginUsePercentEquity;
   policy.max_daily_loss_currency=InpMaxDailyLossCurrency;
   policy.max_open_positions=InpMaxOpenPositions;
   policy.commission_reserve_per_lot=InpCommissionReservePerLot;
   policy.swap_reserve_per_lot=InpSwapReservePerLot;
   policy.slippage_reserve_per_lot=InpSlippageReservePerLot;
   policy.other_fee_reserve_per_lot=InpOtherFeeReservePerLot;
   policy.max_entry_deviation_points=InpMaxEntryDeviationPoints;

   CSTR1PolicySetup setup;
   STR1_SetupPaths paths;
   STR1_AccountIdentity identity;
   string reason="";
   if(!setup.Check("TickScalper",policy,InpIDeclareAccountNeverUsedByStr1,paths,identity,reason))
     {
      Print("STR1 POLICY SETUP REFUSED, nothing written: ",reason);
      return;
     }
   string text=setup.Describe(policy,paths);
   Print("STR1 POLICY SETUP PROPOSED CONFIGURATION\n",text);
   if(InpMode!=STR1_SETUP_COMMIT)
     {
      Print("STR1 POLICY SETUP PREVIEW ONLY, nothing written. To create it, run again in COMMIT mode with this fingerprint and the phrase ",STR1_SETUP_PHRASE);
      return;
     }
   if(!setup.Confirmed(policy,InpTypedFingerprint,InpTypedPhrase,reason))
     {
      Print("STR1 POLICY SETUP REFUSED, nothing written: ",reason);
      return;
     }
   if(MessageBox("Create this STR1 policy binding once for this DEMO account?\n\n"+text+
                 "\n\nThis does not enable trading and does not clear a HALT.",
                 "STR1 policy setup",MB_YESNO|MB_ICONWARNING|MB_DEFBUTTON2)!=IDYES)
     {
      Print("STR1 POLICY SETUP DECLINED, nothing written.");
      return;
     }
   if(setup.Commit("TickScalper",policy,InpIDeclareAccountNeverUsedByStr1,
                   InpTypedFingerprint,InpTypedPhrase,reason))
      Print("STR1 POLICY SETUP COMMITTED. Trading remains disabled; the harness still defaults to OBSERVE_ONLY.");
   else
      Print("STR1 POLICY SETUP NOT COMPLETED: ",reason,
            ". Do not edit or delete any file; keep them for review.");
  }
//+------------------------------------------------------------------+
