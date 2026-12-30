//+------------------------------------------------------------------+
//| TickScalper_E1_StopLimit_DemoHarness.mq5                         |
//| Isolated, manually armed Tickmill DEMO lifecycle test harness.   |
//| Broker actions require explicit operator inputs and confirmation.|
//+------------------------------------------------------------------+
#property strict
#property version   "1.007"
#property description "Isolated Tickmill DEMO Stop-Limit harness. Manually armed one-shot test only."

// Stops the build if a test switch is defined; see STR1_BrokerGate.mqh.
#define STR1_PRODUCTION_PROGRAM
#include <STR1/Execution/STR1_BrokerGate.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_ChartProtection.mqh>

// DEMO order-test build. This enables the broker adapter, but does not
// arm it: OBSERVE_ONLY remains the default and the owner must explicitly
// select a one-shot action, provide the exact account/policy inputs,
// arm it, enter the confirmation phrase and accept the native MT5 dialog.
// The account pin and E2 risk governor remain mandatory.
#define STR1_E1_DEMO_BROKER_ACTIONS_ENABLED true

#define STR1_DEMO_ARM_PHRASE "I_APPROVE_ONE_TICKMILL_DEMO_STOP_LIMIT_ORDER"
#define STR1_DEMO_CANCEL_PHRASE "I_APPROVE_ONE_TICKMILL_DEMO_CANCEL"
#define STR1_DEMO_PROTECT_PHRASE "I_APPROVE_CLOSING_AT_THE_20_PERCENT_LOSS_CAP"
#define STR1_DEMO_RECONCILE_PHRASE "I_CONFIRM_THIS_POSITION_IS_CLOSED_AND_I_CHECKED_ITS_DEALS"
#define STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS 300

enum ENUM_STR1_DEMO_HARNESS_ACTION
  {
   STR1_DEMO_OBSERVE_ONLY=0,
   STR1_DEMO_SUBMIT_ONE_PENDING=1,
   STR1_DEMO_CANCEL_ONE_PENDING=2,
   STR1_DEMO_PREFLIGHT_ONLY=3, // Validates inputs and state. Never reserves, checks or sends.
   STR1_DEMO_PROTECT_CHART=4,  // After a restart: closes positions at the loss cap. Never opens.
   STR1_DEMO_RECONCILE_CLOSED_POSITION=5 // After a close by hand or a late fill. Sends nothing, never clears HALT.
  };

input group "01 — Harness safety"
input ENUM_STR1_DEMO_HARNESS_ACTION InpAction=STR1_DEMO_OBSERVE_ONLY;
input long   InpExpectedAccountLogin=0; // Mandatory exact login; zero always blocks.
input string InpHarnessInstanceId="";  // Unique safe token, e.g. DEMO_E1_20261216_A1.
input bool   InpArmManualAction=false;
input string InpOperatorConfirmation="";
input string InpArmedTestCase="";      // SUBMIT only: T4 to T9, one approved acceptance test.
input string InpArmedTestApproval="";  // SUBMIT only: OWNER_APPROVES_<case>_<instance id>.
input bool   InpEnablePeriodicReconciliation=false; // Required for SUBMIT; observes lifecycle every 2–5 seconds..
input int    InpReconciliationIntervalSeconds=5;

input group "02 — Pending order identity and geometry"
input string InpSymbol="EURUSD"; // Must equal the chart's exact Market Watch symbol.
input ENUM_STR1_SIDE InpSide=STR1_SIDE_BUY;
input ulong  InpMagicNumber=0; // Dedicated harness magic; choose a value not used by another EA.
input double InpRequestedVolume=0.01;
input double InpTriggerPrice=0.0;
input double InpProtectedLimitPrice=0.0;
input double InpStopLossPrice=0.0;
input double InpTakeProfitPrice=0.0; // Zero disables TP; SL is mandatory.
input double InpMaxRiskAccountCurrency=0.0;
input int    InpMaxSpreadPoints=0;
input int    InpMaxQuoteAgeSeconds=5;
input int    InpPendingLifetimeSeconds=300; // Must remain five minutes for this test.
input string InpCancelIntentId=""; // Required only for the one-shot CANCEL action.
input string InpReconcileIntentId="";   // RECONCILE only: the exact intent ID from the Experts log.
input string InpReconcilePositionId=""; // RECONCILE only: the position number from the terminal's history.
input string InpReconcileReason="";     // RECONCILE only: what happened, in your words (10 characters or more).

input group "03 — Risk of this chart"
input string InpChartRiskId="";       // Fixed name of this chart's loss account, e.g. EURUSD_A. Never change it.
input double InpRiskPerTradePercent=STR1_CHART_DEFAULT_TRADE_RISK_PERCENT; // Most one trade may lose, % of the chart's starting equity. Policy: 2.
// The overall loss cap of 20% per chart is fixed and not an input.

input group "04 — Existing account-bound risk policy (enter exact previously approved values)"
input string InpRiskPolicyId="";
input bool   InpRiskMasterEnabled=false;
input double InpPolicyMaxTradeRiskCurrency=0.0;
input double InpPolicyMaxOrderVolumeLots=0.0;
input double InpPolicyMaxTotalOpenRiskCurrency=0.0;
input double InpPolicyMaxSymbolOpenRiskCurrency=0.0;
input double InpPolicyMaxStrategyOpenRiskCurrency=0.0;
input double InpPolicyMaxMarginUsePercentEquity=0.0;
input double InpPolicyMaxDailyLossCurrency=0.0;
input int    InpPolicyMaxOpenPositions=0;
input double InpPolicyCommissionReservePerLot=0.0;
input double InpPolicySwapReservePerLot=0.0;
input double InpPolicySlippageReservePerLot=0.0;
input double InpPolicyOtherFeeReservePerLot=0.0;
input int    InpPolicyMaxEntryDeviationPoints=0;

CSTR1AccountRiskGovernor  g_governor;
CSTR1PendingOrderJournal  g_journal;
CSTR1PendingStopLimitAdapter g_adapter;
CSTR1ChartProtection g_protection;

bool g_ready=false;
bool g_action_dispatched=false;
bool g_may_close_at_cap=false; // confirmed by the operator in this program start
string g_last_cap_state="";
bool g_unarmed_alert_given=false;
bool g_interrupted_alert_given=false;
datetime g_last_cap_log=0;
bool g_last_reconcile_ok=false;
datetime g_last_reconcile_log=0;
string g_startup_block_reason="";
int g_instance_lock_handle=INVALID_HANDLE;

bool ExactTickmillDemoPin(string &reason)
  {
   reason="";
   if(MQLInfoInteger(MQL_TESTER))
      reason="STR1_DEMO_HARNESS_TESTER_NOT_ALLOWED";
   else if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
      reason="STR1_DEMO_HARNESS_DEMO_ACCOUNT_REQUIRED";
   else if(AccountInfoString(ACCOUNT_COMPANY)!="Tickmill Ltd")
      reason="STR1_DEMO_HARNESS_COMPANY_MISMATCH";
   else if(AccountInfoString(ACCOUNT_SERVER)!="Tickmill-Demo")
      reason="STR1_DEMO_HARNESS_SERVER_MISMATCH";
   else if(AccountInfoString(ACCOUNT_CURRENCY)!="USD")
      reason="STR1_DEMO_HARNESS_CURRENCY_MISMATCH";
   else if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      reason="STR1_DEMO_HARNESS_HEDGING_ACCOUNT_REQUIRED";
   else if(InpExpectedAccountLogin<=0 ||
           AccountInfoInteger(ACCOUNT_LOGIN)!=InpExpectedAccountLogin)
      reason="STR1_DEMO_HARNESS_EXACT_ACCOUNT_LOGIN_REQUIRED_OR_MISMATCH";
   else if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      reason="STR1_DEMO_HARNESS_TERMINAL_DISCONNECTED";
   else if(InpSymbol=="" || Symbol()!=InpSymbol)
      reason="STR1_DEMO_HARNESS_CHART_SYMBOL_MUST_EQUAL_CONFIGURED_SYMBOL";
   else if(StringFind(InpSymbol,"EURUSD")!=0 && StringFind(InpSymbol,"XAUUSD")!=0)
      reason="STR1_DEMO_HARNESS_SYMBOL_OUTSIDE_E1_SCOPE";
   else if(InpHarnessInstanceId=="" ||
           !STR1_IsSafeToken(InpHarnessInstanceId,8,40))
      reason="STR1_DEMO_HARNESS_INSTANCE_ID_REQUIRED";
   return(reason=="");
  }

ulong HarnessHash(const string value)
  {
   ulong hash=1469598103934665603;
   for(int i=0;i<StringLen(value);i++)
     {
      hash^=(ulong)StringGetCharacter(value,i);
      hash*=1099511628211;
     }
   return hash;
  }

string HarnessAccountKey(void)
  {
   string identity=AccountInfoString(ACCOUNT_COMPANY)+"|"+
                  AccountInfoString(ACCOUNT_SERVER)+"|"+
                  (string)AccountInfoInteger(ACCOUNT_LOGIN)+"|"+
                  AccountInfoString(ACCOUNT_CURRENCY);
   return (string)HarnessHash(identity);
  }

ulong HarnessPolicyFingerprint(const STR1_RiskPolicy &policy)
  {
   string serialized=policy.policy_id+"|"+policy.expected_company+"|"+
      policy.expected_server+"|"+policy.expected_account_currency+"|"+
      (string)policy.expected_account_login+"|"+
      (string)policy.expected_account_mode+"|"+
      DoubleToString(policy.max_trade_risk_currency,12)+"|"+
      DoubleToString(policy.max_order_volume_lots,12)+"|"+
      DoubleToString(policy.max_total_open_risk_currency,12)+"|"+
      DoubleToString(policy.max_symbol_open_risk_currency,12)+"|"+
      DoubleToString(policy.max_strategy_open_risk_currency,12)+"|"+
      DoubleToString(policy.max_margin_use_percent_equity,12)+"|"+
      DoubleToString(policy.max_daily_loss_currency,12)+"|"+
      (string)policy.max_open_positions+"|"+
      DoubleToString(policy.commission_reserve_per_lot,12)+"|"+
      DoubleToString(policy.swap_reserve_per_lot,12)+"|"+
      DoubleToString(policy.slippage_reserve_per_lot,12)+"|"+
      DoubleToString(policy.other_fee_reserve_per_lot,12)+"|"+
      (string)policy.max_entry_deviation_points;
   return HarnessHash(serialized);
  }

// One harness per account on this host: an exclusive FILE_COMMON handle is
// held for the EA lifetime. A second chart or terminal on the same account
// cannot open it and refuses to initialise. The file holds no identifiers.
bool AcquireSingleInstanceLock(string &reason)
  {
   reason="";
   string path="TickScalper\\DemoHarness\\"+HarnessAccountKey()+".instance";
   ResetLastError();
   g_instance_lock_handle=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(g_instance_lock_handle==INVALID_HANDLE)
     {
      reason="STR1_DEMO_HARNESS_ANOTHER_INSTANCE_ACTIVE_FOR_THIS_ACCOUNT_OR_LOCK_UNAVAILABLE error="+
             (string)GetLastError();
      return false;
     }
   return true;
  }

void ReleaseSingleInstanceLock(void)
  {
   if(g_instance_lock_handle!=INVALID_HANDLE)
      FileClose(g_instance_lock_handle);
   g_instance_lock_handle=INVALID_HANDLE;
  }

bool ExistingAccountPolicyBindingMatches(const STR1_RiskPolicy &policy,
                                         string &reason)
  {
   reason="";
   string path="TickScalper\\SharedRisk\\"+HarnessAccountKey()+".policy";
   if(!FileIsExist(path,FILE_COMMON))
     {
      reason="ACCOUNT_POLICY_BINDING_FILE_MISSING_AUTOMATIC_FIRST_BIND_FORBIDDEN";
      return false;
     }
   string bound_fingerprint="",bound_policy_id="";
   if(!STR1_ReadPolicyBindingFile(path,bound_fingerprint,bound_policy_id,reason))
     {
      reason="ACCOUNT_POLICY_BINDING_UNREADABLE "+reason;
      return false;
     }
   if(bound_fingerprint!=(string)HarnessPolicyFingerprint(policy) ||
      bound_policy_id!=policy.policy_id)
     {
      reason="ACCOUNT_POLICY_BINDING_FINGERPRINT_MISMATCH_NO_AUTOMATIC_REBIND";
      return false;
     }
   return true;
  }

bool BuildRiskPolicy(STR1_RiskPolicy &policy,string &reason)
  {
   reason="";
   ZeroMemory(policy);
   policy.policy_id=InpRiskPolicyId;
   policy.expected_company="Tickmill Ltd";
   policy.expected_server="Tickmill-Demo";
   policy.expected_account_currency="USD";
   policy.expected_account_login=InpExpectedAccountLogin;
   policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   policy.master_enabled=InpRiskMasterEnabled;
   policy.max_trade_risk_currency=InpPolicyMaxTradeRiskCurrency;
   policy.max_order_volume_lots=InpPolicyMaxOrderVolumeLots;
   policy.max_total_open_risk_currency=InpPolicyMaxTotalOpenRiskCurrency;
   policy.max_symbol_open_risk_currency=InpPolicyMaxSymbolOpenRiskCurrency;
   policy.max_strategy_open_risk_currency=InpPolicyMaxStrategyOpenRiskCurrency;
   policy.max_margin_use_percent_equity=InpPolicyMaxMarginUsePercentEquity;
   policy.max_daily_loss_currency=InpPolicyMaxDailyLossCurrency;
   policy.max_open_positions=InpPolicyMaxOpenPositions;
   policy.commission_reserve_per_lot=InpPolicyCommissionReservePerLot;
   policy.swap_reserve_per_lot=InpPolicySwapReservePerLot;
   policy.slippage_reserve_per_lot=InpPolicySlippageReservePerLot;
   policy.other_fee_reserve_per_lot=InpPolicyOtherFeeReservePerLot;
   policy.max_entry_deviation_points=InpPolicyMaxEntryDeviationPoints;

   if(!STR1_IsSafeToken(policy.policy_id,3,32) ||
      policy.expected_account_login<=0 ||
      !policy.master_enabled ||
      !MathIsValidNumber(policy.max_trade_risk_currency) ||
      policy.max_trade_risk_currency<=0.0 ||
      !MathIsValidNumber(policy.max_order_volume_lots) ||
      policy.max_order_volume_lots<=0.0 || policy.max_order_volume_lots>0.01 ||
      !MathIsValidNumber(policy.max_total_open_risk_currency) ||
      policy.max_total_open_risk_currency<=0.0 ||
      !MathIsValidNumber(policy.max_symbol_open_risk_currency) ||
      policy.max_symbol_open_risk_currency<=0.0 ||
      !MathIsValidNumber(policy.max_strategy_open_risk_currency) ||
      policy.max_strategy_open_risk_currency<=0.0 ||
      !MathIsValidNumber(policy.max_margin_use_percent_equity) ||
      policy.max_margin_use_percent_equity<=0.0 ||
      policy.max_margin_use_percent_equity>4.0 ||
      !MathIsValidNumber(policy.max_daily_loss_currency) ||
      policy.max_daily_loss_currency<=0.0 ||
      policy.max_open_positions<1 || policy.max_open_positions>2 ||
      !MathIsValidNumber(policy.commission_reserve_per_lot) ||
      !MathIsValidNumber(policy.swap_reserve_per_lot) ||
      !MathIsValidNumber(policy.slippage_reserve_per_lot) ||
      !MathIsValidNumber(policy.other_fee_reserve_per_lot) ||
      policy.commission_reserve_per_lot<0.0 ||
      policy.swap_reserve_per_lot<0.0 ||
      policy.slippage_reserve_per_lot<0.0 ||
      policy.other_fee_reserve_per_lot<0.0 ||
      policy.max_entry_deviation_points<0)
     {
      reason="STR1_DEMO_HARNESS_POLICY_INPUTS_MISSING_INVALID_OR_NOT_MASTER_ENABLED";
      return false;
     }
   return true;
  }

bool BuildPendingIntent(STR1_TradeIntent &intent,string &reason)
  {
   reason="";
   ZeroMemory(intent);
   if(!STR1_IsSafeToken(InpHarnessInstanceId,8,40) ||
      InpMagicNumber==0 ||
      !MathIsValidNumber(InpRequestedVolume) || InpRequestedVolume<=0.0 ||
      !MathIsValidNumber(InpTriggerPrice) || InpTriggerPrice<=0.0 ||
      !MathIsValidNumber(InpProtectedLimitPrice) || InpProtectedLimitPrice<=0.0 ||
      !MathIsValidNumber(InpStopLossPrice) || InpStopLossPrice<=0.0 ||
      !MathIsValidNumber(InpTakeProfitPrice) || InpTakeProfitPrice<0.0 ||
      !MathIsValidNumber(InpMaxRiskAccountCurrency) || InpMaxRiskAccountCurrency<=0.0 ||
      InpMaxSpreadPoints<=0 ||
      InpMaxQuoteAgeSeconds<1 || InpMaxQuoteAgeSeconds>30 ||
      InpPendingLifetimeSeconds!=STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS)
     {
      reason="STR1_DEMO_HARNESS_ORDER_INPUTS_MISSING_INVALID_OR_EXPIRY_NOT_300_SECONDS";
      return false;
     }

   MqlTick tick;
   ZeroMemory(tick);
   if(!SymbolInfoTick(InpSymbol,tick) ||
      tick.time<=0 || tick.time_msc<=0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid)
     {
      reason="STR1_DEMO_HARNESS_CURRENT_QUOTE_INVALID";
      return false;
     }
   datetime now=TimeTradeServer();
   if(now<=0)
     {
      reason="STR1_DEMO_HARNESS_BROKER_SERVER_TIME_UNAVAILABLE";
      return false;
     }

   intent.intent_id=InpHarnessInstanceId;
   intent.strategy_id="DEMO_HARNESS";
   intent.strategy_version="0.1.0";
   intent.symbol=InpSymbol;
   intent.side=InpSide;
   intent.entry_kind=STR1_ENTRY_STOP_LIMIT;
   intent.pending_trigger_price=InpTriggerPrice;
   intent.pending_limit_price=InpProtectedLimitPrice;
   intent.pending_expiration=now+STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS;
   intent.magic_number=InpMagicNumber;
   intent.requested_volume=InpRequestedVolume;
   intent.reference_bid=tick.bid;
   intent.reference_ask=tick.ask;
   intent.source_quote_time_msc=tick.time_msc;
   intent.stop_loss_price=InpStopLossPrice;
   intent.take_profit_price=InpTakeProfitPrice;
   intent.max_risk_account_currency=InpMaxRiskAccountCurrency;
   intent.max_spread_points=InpMaxSpreadPoints;
   intent.max_quote_age_seconds=InpMaxQuoteAgeSeconds;
   intent.created_at=now;
   intent.expires_at=now+1800;
   return true;
  }

bool AccountHasAnyExposure(string &reason)
  {
   reason="";
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0)
        {
         reason="STR1_DEMO_HARNESS_POSITION_ENUMERATION_FAILED";
         return true;
        }
     }
   for(int i=0;i<OrdersTotal();i++)
     {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0)
        {
         reason="STR1_DEMO_HARNESS_ORDER_ENUMERATION_FAILED";
         return true;
        }
     }
   if(PositionsTotal()>0 || OrdersTotal()>0)
     {
      reason="STR1_DEMO_HARNESS_SUBMIT_REQUIRES_EMPTY_DEMO_ACCOUNT";
      return true;
     }
   return false;
  }

void PrintAccountFingerprint(void)
  {
   Print("STR1 DEMO HARNESS ACCOUNT",
         " company=",AccountInfoString(ACCOUNT_COMPANY),
         " server=",AccountInfoString(ACCOUNT_SERVER),
         " login_verified=true",
         " currency=",AccountInfoString(ACCOUNT_CURRENCY),
         " trade_mode=",AccountInfoInteger(ACCOUNT_TRADE_MODE),
         " margin_mode=RETAIL_HEDGING",
         " balance=",DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),
         " equity=",DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2),
         " margin=",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN),2),
         " chart_symbol=",Symbol(),
         " actions_source_enabled=",STR1_E1_DEMO_BROKER_ACTIONS_ENABLED);
  }

// A policy binding alone never permits an armed test. Each one needs its own
// approval, tied to one test case and one intent ID, which cannot be reused.
bool ArmedTestApproved(string &reason)
  {
   reason="";
   if(InpArmedTestCase!="T4" && InpArmedTestCase!="T5" && InpArmedTestCase!="T6" &&
      InpArmedTestCase!="T7" && InpArmedTestCase!="T8" && InpArmedTestCase!="T9")
      reason="STR1_DEMO_HARNESS_ARMED_TEST_CASE_REQUIRED_T4_TO_T9";
   else if(InpArmedTestApproval!="OWNER_APPROVES_"+InpArmedTestCase+"_"+InpHarnessInstanceId)
      reason="STR1_DEMO_HARNESS_SEPARATE_OWNER_APPROVAL_REQUIRED_FOR_THIS_TEST";
   return(reason=="");
  }

// Local checks only: no reservation, no journal record, no OrderCheck, no
// OrderSend. An invalid leg is refused by its own prices, whatever stops level
// the broker reports.
void PreflightOnly(void)
  {
   string reason="";
   bool geometry=STR1_StopLimitGeometryValid(InpSide,InpTriggerPrice,InpProtectedLimitPrice,
                                             InpStopLossPrice,InpTakeProfitPrice,reason);
   Print("STR1 DEMO HARNESS PREFLIGHT static_geometry=",(geometry?"VALID":"REJECTED"),
         " reason=",reason);
   STR1_RiskPolicy policy;
   bool policy_ok=BuildRiskPolicy(policy,reason) &&
                  ExistingAccountPolicyBindingMatches(policy,reason);
   Print("STR1 DEMO HARNESS PREFLIGHT policy_inputs_and_binding=",(policy_ok?"VALID":"REJECTED"),
         " reason=",reason);
   STR1_TradeIntent intent;
   bool intent_ok=BuildPendingIntent(intent,reason);
   Print("STR1 DEMO HARNESS PREFLIGHT order_inputs=",(intent_ok?"VALID":"REJECTED"),
         " reason=",reason);
   string chart_reason="";
   bool chart_ok=g_governor.UseChart(InpChartRiskId,InpSymbol,InpMagicNumber,
                                     InpRiskPerTradePercent,chart_reason);
   Print("STR1 DEMO HARNESS PREFLIGHT chart_risk_inputs=",(chart_ok?"VALID":"REJECTED"),
         " reason=",chart_reason);
   bool deviation_ok=(InpPolicyMaxEntryDeviationPoints>0);
   Print("STR1 DEMO HARNESS PREFLIGHT closing_deviation=",(deviation_ok?"VALID":"REJECTED maximum deviation in points must be above zero"));
   string run_status=g_governor.RunStatus();
   bool run_ok=(StringFind(run_status,"NEW_ORDER_POSSIBLE")==0);
   Print("STR1 DEMO HARNESS PREFLIGHT run=",run_status);
   bool state_ok=g_adapter.PersistenceReadyForSubmission("",g_governor,g_journal,reason);
   Print("STR1 DEMO HARNESS PREFLIGHT persistence=",(state_ok?"READY":"BLOCKED"),
         " reason=",reason);
   Print("STR1 DEMO HARNESS PREFLIGHT_COMPLETE result=",
         (geometry && policy_ok && intent_ok && chart_ok && deviation_ok && run_ok && state_ok?"VALID":"REJECTED"),
         " reservation_created=false journal_written=false ordercheck_called=false ordersend_called=false");
  }

// Printed on every start, before any action. Damage latches HALT.
void ReportPersistenceState(void)
  {
   STR1_ConsistencyReport found;
   g_adapter.CheckPersistenceConsistency("",g_governor,g_journal,found);
   g_adapter.HaltIfInconsistent(found,g_governor);
   string setup_reason="";
   bool setup_ok=g_governor.SetupEvidenceAllowsNewExposure(setup_reason);
   string names[]={"CONSISTENT","RECOVERABLE","UNATTRIBUTED","UNREADABLE","INCONSISTENT"};
   Print("STR1 DEMO HARNESS PERSISTENCE halt_active=",g_governor.IsHaltActive(),
         " halt_sources=",g_governor.HaltSources(),
         " consistency=",names[found.result],
         " orphaned_reservations=",found.orphan_count,
         (found.orphan_count>0?" orphan_intents="+found.orphan_intents:""),
         " setup_evidence=",(setup_ok?"VALID":setup_reason),
         " journal_witness=",(found.journal_witness==STR1_WITNESS_OK?"VALID":found.witness_note),
         " detail=",found.detail);
   Print("STR1 DEMO HARNESS RUN ",g_governor.RunStatus());
   Print("STR1 DEMO HARNESS CHART_RISK ",g_governor.ChartStatus());
  }

void SubmitOnePendingOrder(void)
  {
   if(g_action_dispatched) return;
   g_action_dispatched=true;

   if(!STR1_E1_DEMO_BROKER_ACTIONS_ENABLED)
     {
      Print("STR1 DEMO HARNESS BLOCKED: source-level broker-action gate is false; no OrderCheck or OrderSend path will be entered.");
      return;
     }
   if(!InpArmManualAction ||
      InpOperatorConfirmation!=STR1_DEMO_ARM_PHRASE)
     {
      Print("STR1 DEMO HARNESS BLOCKED: explicit manual arm and confirmation phrase are required.");
      return;
     }
   string approval_reason="";
   if(!ArmedTestApproved(approval_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",approval_reason,". No risk reservation or broker request was made.");
      return;
     }
   string geometry_reason="";
   if(!STR1_StopLimitGeometryValid(InpSide,InpTriggerPrice,InpProtectedLimitPrice,
                                   InpStopLossPrice,InpTakeProfitPrice,geometry_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",geometry_reason,". No risk reservation or broker request was made.");
      return;
     }
   if(!InpEnablePeriodicReconciliation ||
      InpReconciliationIntervalSeconds<2 ||
      InpReconciliationIntervalSeconds>5)
     {
      Print("STR1 DEMO HARNESS BLOCKED: SUBMIT requires periodic reconciliation enabled at a 2–5 second interval. No risk reservation or broker request was made.");
      return;
     }
   // The one closing request at the loss cap uses it. With 0 points any small
   // price change would refuse that request, and it is not repeated.
   if(InpPolicyMaxEntryDeviationPoints<=0)
     {
      Print("STR1 DEMO HARNESS BLOCKED: the policy's maximum deviation in points must be above zero; the closing request at the loss cap uses it. No risk reservation or broker request was made.");
      return;
     }
   string chart_reason="";
   if(!g_governor.UseChart(InpChartRiskId,InpSymbol,InpMagicNumber,InpRiskPerTradePercent,chart_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",chart_reason,". No risk reservation or broker request was made.");
      return;
     }
   string run_status=g_governor.RunStatus();
   if(StringFind(run_status,"NEW_ORDER_POSSIBLE")!=0)
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",run_status,". No risk reservation or broker request was made.");
      return;
     }
   int submit_confirmation=MessageBox(
      "Confirm ONE Tickmill DEMO Stop-Limit submission only.\n"
      "Symbol: "+InpSymbol+"\n"
      "Side: "+(InpSide==STR1_SIDE_BUY?"BUY":"SELL")+"\n"
      "Volume: at most "+DoubleToString(MathMin(InpRequestedVolume,InpPolicyMaxOrderVolumeLots),2)+" (less if the risk limits require it)\n"
      "Trigger: "+DoubleToString(InpTriggerPrice,(int)SymbolInfoInteger(InpSymbol,SYMBOL_DIGITS))+"\n"
      "Protected limit: "+DoubleToString(InpProtectedLimitPrice,(int)SymbolInfoInteger(InpSymbol,SYMBOL_DIGITS))+"\n"
      "SL: "+DoubleToString(InpStopLossPrice,(int)SymbolInfoInteger(InpSymbol,SYMBOL_DIGITS))+"\n"
      "TP: "+(InpTakeProfitPrice>0.0?DoubleToString(InpTakeProfitPrice,(int)SymbolInfoInteger(InpSymbol,SYMBOL_DIGITS)):"disabled")+"\n"
      "Max risk: "+DoubleToString(InpMaxRiskAccountCurrency,2)+" "+AccountInfoString(ACCOUNT_CURRENCY)+"\n"
      "Max spread: "+(string)InpMaxSpreadPoints+" points\n"
      "Risk policy: "+InpRiskPolicyId+"\n"
      "Chart: "+InpChartRiskId+", at most "+DoubleToString(InpRiskPerTradePercent,2)+"% of its starting equity per trade"+
         (InpRiskPerTradePercent==STR1_CHART_DEFAULT_TRADE_RISK_PERCENT?"":" - EDITED, the policy value is 2%")+"\n"
      "Loss cap: at 20% of the starting equity this program CLOSES the chart's position and halts\n"
      "Registered: "+g_governor.ChartStatus()+"\n"
      "This uses the account's only run: after a restart no new order is possible\n"
      "Reconcile interval: "+(string)InpReconciliationIntervalSeconds+" seconds\n"
      "Expiry: 300 seconds. No market-order fallback.",
      "TickScalper DEMO — Confirm one pending order",
      MB_YESNO|MB_ICONWARNING|MB_DEFBUTTON2);
   if(submit_confirmation!=IDYES)
     {
      Print("STR1 DEMO HARNESS SUBMIT CANCELLED BY OPERATOR BEFORE RISK RESERVATION.");
      return;
     }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
     {
      Print("STR1 DEMO HARNESS BLOCKED: terminal, EA or account trading permission is disabled.");
      return;
     }

   string exposure_reason="";
   if(AccountHasAnyExposure(exposure_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",exposure_reason);
      return;
     }
   STR1_PendingOrderRecord records[];
   string journal_reason="";
   if(!g_journal.GetAll(records,journal_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: pending journal read failed: ",journal_reason);
      return;
     }
   bool unresolved=false;
   for(int i=0;i<ArraySize(records);i++)
      if(records[i].state!=STR1_PENDING_ABORTED &&
         records[i].state!=STR1_PENDING_CANCELLED_NO_FILL &&
         records[i].state!=STR1_PENDING_REJECTED_NO_FILL &&
         records[i].state!=STR1_PENDING_CLOSED_CONFIRMED)
         unresolved=true;
   if(unresolved)
     {
      Print("STR1 DEMO HARNESS BLOCKED: unresolved pending lifecycle records exist; reconcile them before a new test.");
      return;
     }

   STR1_RiskPolicy policy;
   string policy_reason="";
   if(!BuildRiskPolicy(policy,policy_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",policy_reason);
      return;
     }
   if(!ExistingAccountPolicyBindingMatches(policy,policy_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",policy_reason);
      return;
     }

   STR1_TradeIntent intent;
   string intent_reason="";
   if(!BuildPendingIntent(intent,intent_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",intent_reason);
      return;
     }

   string persistence_reason="";
   if(!g_adapter.PersistenceReadyForSubmission("",g_governor,g_journal,persistence_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",persistence_reason,". No risk reservation or broker request was made.");
      return;
     }

   STR1_RiskDecision decision;
   string risk_reason="";
   if(!g_governor.EvaluateAndReserve(intent,policy,decision,risk_reason))
     {
      Print("STR1 DEMO HARNESS RISK DENIED reason=",
            STR1_RiskReasonText(decision.reason_code),
            " detail=",risk_reason);
      return;
     }

   g_may_close_at_cap=true; // part of what the operator confirmed above
   STR1_ExecutionReport report;
   string submit_reason="";
   bool submitted=g_adapter.SubmitPendingStopLimitOnce(intent,policy,decision,
                                                       g_governor,g_journal,
                                                       report,submit_reason);
   Print("STR1 DEMO HARNESS SUBMIT RESULT submitted=",submitted,
         " state=",report.state,
         " order_ticket=",report.order_ticket,
         " ordercheck_ok=",report.order_check_ok,
         " ordercheck_retcode=",report.order_check_retcode,
         " trade_retcode=",report.trade_retcode,
         " note=",report.reconciliation_note,
         " reason=",submit_reason);
  }

void CancelOnePendingOrder(void)
  {
   if(g_action_dispatched) return;
   g_action_dispatched=true;

   if(!STR1_E1_DEMO_BROKER_ACTIONS_ENABLED)
     {
      Print("STR1 DEMO HARNESS BLOCKED: source-level broker-action gate is false; no cancellation request will be entered.");
      return;
     }
   if(!InpArmManualAction ||
      InpOperatorConfirmation!=STR1_DEMO_CANCEL_PHRASE)
     {
      Print("STR1 DEMO HARNESS BLOCKED: explicit manual cancel arm and confirmation phrase are required.");
      return;
     }
   if(!STR1_IsSafeToken(InpCancelIntentId,8,40))
     {
      Print("STR1 DEMO HARNESS BLOCKED: valid durable intent ID required for cancellation.");
      return;
     }
   STR1_PendingOrderRecord target_record;
   bool target_found=false;
   string target_journal_reason="";
   if(!g_journal.Get(InpCancelIntentId,target_record,target_found,target_journal_reason) ||
      !target_found)
     {
      Print("STR1 DEMO HARNESS CANCEL BLOCKED: durable intent not found: ",target_journal_reason);
      return;
     }
   if(target_record.intent_id!=InpCancelIntentId ||
      target_record.strategy_id!="DEMO_HARNESS" ||
      target_record.symbol!=InpSymbol ||
      target_record.magic_number!=InpMagicNumber)
     {
      Print("STR1 DEMO HARNESS CANCEL BLOCKED: intent is not owned by this harness instance (strategy/symbol/magic mismatch).");
      return;
     }

   int cancel_confirmation=MessageBox(
      "Confirm ONE cancellation request?\n"
      "Intent: "+target_record.intent_id+"\n"
      "Order ticket: "+(string)target_record.order_ticket+"\n"
      "Symbol: "+target_record.symbol+"\n"
      "Side: "+(target_record.side==STR1_SIDE_BUY?"BUY":"SELL")+"\n"
      "Volume: "+DoubleToString(target_record.volume,2)+"\n"
      "A partial fill may already exist. This action will not close or modify any position.\n"
      "A cancel acknowledgement is not proof that the order is absent.",
      "TickScalper DEMO — Confirm pending-order cancel",
      MB_YESNO|MB_ICONWARNING|MB_DEFBUTTON2);
   if(cancel_confirmation!=IDYES)
     {
      Print("STR1 DEMO HARNESS CANCEL DECLINED BY OPERATOR.");
      return;
     }

   STR1_RiskPolicy policy;
   string policy_reason="";
   if(!BuildRiskPolicy(policy,policy_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",policy_reason);
      return;
     }
   if(!ExistingAccountPolicyBindingMatches(policy,policy_reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",policy_reason);
      return;
     }
   STR1_ExecutionReport reconciliation_report;
   string reconcile_reason="";
   bool reconciled=g_adapter.ReconcilePendingOrder(InpCancelIntentId,policy,
                                                    g_governor,g_journal,
                                                    reconciliation_report,
                                                    reconcile_reason);
   STR1_PendingOrderRecord reconciled_record;
   bool reconciled_record_found=false;
   string refreshed_journal_reason="";
   if(!g_journal.Get(InpCancelIntentId,reconciled_record,
                     reconciled_record_found,refreshed_journal_reason) ||
      !reconciled_record_found ||
      reconciled_record.strategy_id!="DEMO_HARNESS" ||
      reconciled_record.symbol!=InpSymbol ||
      reconciled_record.magic_number!=InpMagicNumber)
     {
      Print("STR1 DEMO HARNESS CANCEL BLOCKED: target identity could not be revalidated after reconciliation: ",
            refreshed_journal_reason);
      return;
     }

   bool cancel_already_requested=(
      reconciled_record.state==STR1_PENDING_CANCEL_REQUESTED ||
      reconciled_record.state==STR1_PENDING_CANCEL_ACKNOWLEDGED);
   if(cancel_already_requested)
     {
      Print("STR1 DEMO HARNESS CANCEL STATUS: the one-shot cancellation request is already recorded for this intent. No duplicate request will be sent. state=",
            reconciled_record.state,
            " order_ticket=",reconciled_record.order_ticket,
            " broker_retcode=",reconciliation_report.trade_retcode,
            " note=",reconciliation_report.reconciliation_note);
      return;
     }

   bool safe_working_order=(reconciled &&
                            reconciliation_report.state==STR1_EXEC_SUBMITTED &&
                            (reconciled_record.state==STR1_PENDING_WORKING ||
                             reconciled_record.state==STR1_PENDING_ACTIVATED));
   bool verified_partial_remainder=(!reconciled &&
                                    reconciliation_report.state==STR1_EXEC_PARTIAL &&
                                    reconciliation_report.order_ticket>0 &&
                                    reconciliation_report.filled_volume>0.0 &&
                                    reconciliation_report.filled_volume<
                                      reconciliation_report.requested_volume &&
                                    reconciled_record.state==STR1_PENDING_PARTIAL_FILL);
   // The broker still shows the identified order after its expiry. HALT is stored
   // and the reconciliation asks for exactly this action.
   bool overdue_order=(!reconciled &&
                       reconciliation_report.state==STR1_EXEC_MANUAL_INTERVENTION &&
                       reconcile_reason=="PENDING_ORDER_STILL_ACTIVE_AFTER_ITS_EXPIRY_OPERATOR_CANCEL_REQUIRED" &&
                       (reconciled_record.state==STR1_PENDING_WORKING ||
                        reconciled_record.state==STR1_PENDING_ACTIVATED));
   if(!safe_working_order && !verified_partial_remainder && !overdue_order)
     {
      Print("STR1 DEMO HARNESS CANCEL BLOCKED: targeted reconciliation did not prove a cancellable order. Nothing was sent. If the Trade tab still shows the order, cancel it there by hand. state=",
            reconciliation_report.state,
            " journal_state=",reconciled_record.state,
            " order_ticket=",reconciliation_report.order_ticket,
            " filled=",DoubleToString(reconciliation_report.filled_volume,8),
            " reason=",reconcile_reason);
      return;
     }

   STR1_ExecutionReport report;
   string cancel_reason="";
   bool cancelled=g_adapter.CancelPendingOrderOnce(InpCancelIntentId,policy,
                                                   g_governor,g_journal,
                                                   report,cancel_reason);
   Print("STR1 DEMO HARNESS CANCEL RESULT accepted=",cancelled,
         " order_ticket=",report.order_ticket,
         " retcode=",report.trade_retcode,
         " note=",report.reconciliation_note,
         " reason=",cancel_reason);
  }

// After a restart: the confirmation to close at the loss cap must be given again.
// A person closed the position, or it was filled late: the automatic recovery
// does not accept that. Shows the broker's evidence for ONE typed position and
// releases its reservation only if the evidence is complete and the operator
// confirms it. Sends no broker request and never clears HALT.
void ReconcileClosedPosition(void)
  {
   if(g_action_dispatched) return;
   g_action_dispatched=true;
   ulong position=(ulong)StringToInteger(InpReconcilePositionId);
   if(!InpArmManualAction || InpOperatorConfirmation!=STR1_DEMO_RECONCILE_PHRASE)
     {
      Print("STR1 DEMO HARNESS BLOCKED: explicit manual arm and the reconciliation phrase are required.");
      return;
     }
   if(!STR1_IsSafeToken(InpReconcileIntentId,6,48) || position==0 ||
      InpReconcilePositionId!=(string)position || StringLen(InpReconcileReason)<10)
     {
      Print("STR1 DEMO HARNESS BLOCKED: exact intent ID, position number and a reason of at least 10 characters are required.");
      return;
     }
   STR1_RiskPolicy policy;
   string reason="";
   if(!BuildRiskPolicy(policy,reason) || !ExistingAccountPolicyBindingMatches(policy,reason))
     {
      Print("STR1 DEMO HARNESS BLOCKED: ",reason);
      return;
     }
   GuardChartLoss(); // first records any late fill that is not on record yet
   STR1_PendingOrderRecord record;
   STR1_CloseEvidence evidence;
   bool proven=g_adapter.ReviewOwnerClose(InpReconcileIntentId,position,g_governor,g_journal,record,evidence,reason);
   if(proven && (record.strategy_id!="DEMO_HARNESS" || record.symbol!=InpSymbol || record.magic_number!=InpMagicNumber))
     {
      Print("STR1 DEMO HARNESS BLOCKED: this intent does not belong to this chart (strategy, symbol or magic number).");
      return;
     }
   Print("STR1 DEMO HARNESS RECONCILIATION EVIDENCE complete=",proven," reason=",reason,
         " intent=",InpReconcileIntentId," position=",position," order=",evidence.order,
         " entered=",DoubleToString(evidence.entered,8)," exited=",DoubleToString(evidence.exited,8),
         " exits_by_hand=",evidence.by_hand," late_fill=",evidence.late," hash=",evidence.hash,
         " deals(ticket:order:entry:type:reason:volume:price:profit:time)=",evidence.deals);
   string outcome="",hash=(proven?evidence.hash:"");
   if(proven && MessageBox("Is this the complete story of the position? Compare it with the History tab.\n"
                 "Intent: "+InpReconcileIntentId+"\n"
                 "Position: "+(string)position+"   Order: "+(string)evidence.order+"\n"
                 "Volume in: "+DoubleToString(evidence.entered,3)+"   Volume out: "+DoubleToString(evidence.exited,3)+"\n"
                 "Exits by hand: "+(string)evidence.by_hand+"   Late fill: "+(evidence.late?"YES":"no")+"\n"
                 "Your reason: "+InpReconcileReason+"\n"
                 "YES records this decision and releases the reservation of this one trade.\n"
                 "HALT stays. No request is sent to the broker.",
                 "TickScalper DEMO — Confirm reconciliation",MB_YESNO|MB_ICONWARNING|MB_DEFBUTTON2)!=IDYES)
     {
      bool stored=g_governor.RecordDeclinedReview(evidence,record.symbol,record.magic_number,InpReconcileReason,reason);
      Print("STR1 DEMO HARNESS RECONCILIATION DECLINED BY OPERATOR. Nothing released. recorded=",stored," ",reason);
      return;
     }
   // Without complete evidence this call only records the refusal.
   bool done=g_adapter.CompleteOwnerClose(InpReconcileIntentId,position,hash,InpReconcileReason,
                                          g_governor,g_journal,outcome,reason);
   Print("STR1 DEMO HARNESS RECONCILIATION RESULT done=",done," outcome=",outcome," reason=",reason,
         " halt=",g_governor.HaltSources());
  }
void ArmChartProtection(void)
  {
   if(!InpArmManualAction || InpOperatorConfirmation!=STR1_DEMO_PROTECT_PHRASE)
     {
      Print("STR1 DEMO HARNESS BLOCKED: explicit manual arm and the protection phrase are required.");
      return;
     }
   if(InpPolicyMaxEntryDeviationPoints<=0)
     {
      Print("STR1 DEMO HARNESS BLOCKED: enter the policy's maximum deviation in points; it is used for the closing request.");
      return;
     }
   if(MessageBox("Close this account's chart positions when a chart has lost 20% of its starting equity?\n"+
                 g_governor.ChartStatus()+"\n"
                 "Closing price may differ by at most "+(string)InpPolicyMaxEntryDeviationPoints+" points\n"
                 "Nothing is opened, cancelled or changed otherwise. HALT is raised at the cap.",
                 "TickScalper DEMO — Confirm loss-cap protection",MB_YESNO|MB_ICONWARNING|MB_DEFBUTTON2)!=IDYES)
     {
      Print("STR1 DEMO HARNESS PROTECTION DECLINED BY OPERATOR.");
      return;
     }
   g_may_close_at_cap=true;
   Print("STR1 DEMO HARNESS PROTECTION ARMED for this program start.");
  }

// Every timer tick, in every mode and whatever the reconciliation input says.
// Without the operator's confirmation in this start it only reports and halts.
// What the person has to do. Each state has its own text.
void PrintManualSteps(const string detail)
  {
   if(StringFind(detail,"CLOSE_REFUSED_")>=0)
      Print("STR1 MANUAL STEP: the server REFUSED the one closing request; the position is open. Close it by hand in the Trade tab.");
   if(StringFind(detail,"CLOSE_OUTCOME_UNCERTAIN_")>=0)
      Print("STR1 MANUAL STEP: the closing request was sent but NOT ANSWERED; the server may still carry it out. Look at the Trade and History tabs first, then close by hand what is still open.");
   if(StringFind(detail,"CLOSE_NOT_COMPLETE_")>=0)
      Print("STR1 MANUAL STEP: the server carried out the closing request, but volume is still open. Close the rest by hand.");
   if(StringFind(detail,"LATE_FILL_OPEN_")>=0)
      Print("STR1 MANUAL STEP: the order was filled further after the close. Cancel what is left of the order, then close the position by hand.");
   if(StringFind(detail,"BY_HAND")>=0 || StringFind(detail,"OWNER_RECONCILIATION_REQUIRED")>=0)
      Print("STR1 MANUAL STEP: afterwards run RECONCILE_CLOSED_POSITION. Closing by hand alone releases no reservation and clears no HALT.");
  }
void GuardChartLoss(void)
  {
   string pin="";
   if(!ExactTickmillDemoPin(pin)) // another account is logged in, or no connection
     {
      if(!g_interrupted_alert_given && (g_may_close_at_cap || PositionsTotal()>0 || OrdersTotal()>0))
        {
         g_interrupted_alert_given=true;
         Print("STR1 DEMO HARNESS PROTECTION INTERRUPTED: ",pin);
         Alert("TickScalper: the 20% loss cap is NOT watched now: "+pin+". Only the stop loss at the broker works. Check the position yourself.");
        }
      return;
     }
   if(g_interrupted_alert_given)
     {
      g_interrupted_alert_given=false;
      Print("STR1 DEMO HARNESS PROTECTION RESUMED.");
     }
   int sent=0;
   string detail="";
   ulong deviation=(ulong)MathMax(0,InpPolicyMaxEntryDeviationPoints);
   int state=g_protection.Run(g_governor,g_may_close_at_cap,deviation,sent,detail);
   if(!g_may_close_at_cap && !g_unarmed_alert_given && PositionsTotal()>0)
     {
      g_unarmed_alert_given=true;
      Alert("TickScalper: a position is open, but this program start may NOT close it at the 20% loss cap. Start PROTECT_CHART or watch it yourself.");
     }
   string names[]={"UNKNOWN","NO_CHART_REGISTERED","BELOW_CAP","CAP_REACHED"};
   string name=names[state+1];
   datetime now=TimeLocal();
   bool late=(StringFind(detail,"NEW_LATE_FILL")>=0);
   if(sent==0 && !late && name==g_last_cap_state && now-g_last_cap_log<60) return;
   if(StringFind(detail,"LATE_FILL")>=0)
      Alert("TickScalper: volume appeared AFTER a position had its closing request. HALT is stored, nothing is closed by the program. If a position is open, close it by hand; then use RECONCILE_CLOSED_POSITION. See the Experts log.");
   // Repeated each minute for as long as such a position is open.
   if(StringFind(detail,"NOT_REPEATED_CLOSE_BY_HAND")>=0)
      Alert("TickScalper: a closing request at the loss cap is NOT settled and will not be repeated. Close the position by hand. See the Experts log.");
   Print("STR1 DEMO HARNESS CHART_LOSS_CAP state=",name," may_close=",g_may_close_at_cap,
         " closes_sent=",sent," ",detail);
   PrintManualSteps(detail);
   if(state==STR1_CAP_REACHED && (sent>0 || name!=g_last_cap_state))
      Alert("TickScalper: chart loss cap reached. Check the open positions now. See the Experts log.");
   g_last_cap_state=name;
   g_last_cap_log=now;
  }

void RunReconciliation(void)
  {
   if(!STR1_E1_DEMO_BROKER_ACTIONS_ENABLED ||
      !InpEnablePeriodicReconciliation)
      return;
   STR1_RiskPolicy policy;
   string policy_reason="";
   if(!BuildRiskPolicy(policy,policy_reason))
     {
      datetime now=TimeLocal();
      if(now-g_last_reconcile_log>=60)
        {
         Print("STR1 DEMO HARNESS RECONCILIATION PAUSED: exact account-bound risk policy inputs required: ",policy_reason);
         g_last_reconcile_log=now;
        }
      return;
     }

   if(!ExistingAccountPolicyBindingMatches(policy,policy_reason))
     {
      datetime now=TimeLocal();
      if(now-g_last_reconcile_log>=60)
        {
         Print("STR1 DEMO HARNESS RECONCILIATION PAUSED: account policy binding not verified: ",policy_reason);
         g_last_reconcile_log=now;
        }
      return;
     }
   int reconciled=0,unresolved=0;
   string reason="";
   bool ok=g_adapter.ReconcileAll(policy,g_governor,g_journal,
                                  reconciled,unresolved,reason);
   g_last_reconcile_ok=ok;
   datetime log_now=TimeLocal();
   if(!ok || log_now-g_last_reconcile_log>=60)
     {
      Print("STR1 DEMO HARNESS RECONCILIATION ok=",ok,
            " reconciled=",reconciled,
            " unresolved=",unresolved,
            " reason=",reason,
            (StringFind(reason,"OWNER_RECONCILIATION_REQUIRED")>=0 || StringFind(reason,"POSITION_HISTORY_EXIT_DIRECTION_REASON")>=0?
             " | the exit was made by hand or a late fill is on record: after checking the History tab run RECONCILE_CLOSED_POSITION":""),
            (ok?"":" | reconciliation sent no broker request; a partial-fill remainder needs the armed one-shot CANCEL action; HALT is never cleared automatically"));
      g_last_reconcile_log=log_now;
     }
  }

// The start is refused: nothing watches the loss cap. Without a connection the
// terminal may not know the positions yet, for example right after its start.
void WarnIfUnprotected(void)
  {
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      Alert("TickScalper did NOT start: the terminal is not connected, so open positions and orders may not be shown. Nothing watches the 20% loss cap. Connect, look at the Trade tab, then start it again.");
   else if(PositionsTotal()==0 && OrdersTotal()>0)
      Alert("TickScalper did NOT start and a pending order is open. If it is filled, nothing closes the position at the 20% loss cap. Watch it or cancel it by hand.");
   else if(PositionsTotal()>0)
      Alert("TickScalper did NOT start and a position is open. Nothing closes it at the 20% loss cap. Watch or close it by hand.");
  }

int OnInit()
  {
   string pin_reason="";
   if(!ExactTickmillDemoPin(pin_reason))
     {
      Print("STR1 DEMO HARNESS INIT REFUSED: ",pin_reason);
      { WarnIfUnprotected(); return INIT_FAILED; }
     }
   if(!AcquireSingleInstanceLock(pin_reason))
     {
      Print("STR1 DEMO HARNESS INIT REFUSED: ",pin_reason);
      { WarnIfUnprotected(); return INIT_FAILED; }
     }
   if(!g_governor.Init(pin_reason))
     {
      Print("STR1 DEMO HARNESS GOVERNOR INIT FAILED: ",pin_reason);
      ReleaseSingleInstanceLock();
      { WarnIfUnprotected(); return INIT_FAILED; }
     }
   if(!g_journal.Init(pin_reason))
     {
      Print("STR1 DEMO HARNESS JOURNAL INIT FAILED: ",pin_reason);
      // A busy lock is temporary; a lost or damaged journal is not.
      if(StringFind(pin_reason,"LOCK_UNAVAILABLE")<0 && !g_governor.IsHaltDurable())
        {
         string halt_reason="";
         g_governor.EnableMasterKillSwitch("PENDING_JOURNAL_UNUSABLE_AT_START",halt_reason);
         Print("STR1 DEMO HARNESS HALT LATCHED: pending journal unusable at start. ",halt_reason);
        }
      ReleaseSingleInstanceLock();
      { WarnIfUnprotected(); return INIT_FAILED; }
     }
   g_ready=true;
   // Never carried over from an earlier start. MT5 also starts the program anew
   // when the chart period or an input is changed.
   g_may_close_at_cap=false;
   g_unarmed_alert_given=false;
   g_interrupted_alert_given=false;
   g_last_cap_state="";
   g_last_reconcile_log=0;
   // MT5 keeps this value when the chart period changes: the action of a later
   // start would be skipped without a word. A second order stays impossible: the
   // account's run belongs to the start that opened it.
   g_action_dispatched=false;
   PrintAccountFingerprint();

   STR1_PendingOrderRecord records[];
   string journal_reason="";
   if(g_journal.GetAll(records,journal_reason))
      Print("STR1 DEMO HARNESS JOURNAL rows=",ArraySize(records),
            " schema=",STR1_PENDING_JOURNAL_SCHEMA,
            " read_ok=true");
   else
      Print("STR1 DEMO HARNESS JOURNAL READ FAILED: ",journal_reason);

   ReportPersistenceState();
   Print("STR1 DEMO HARNESS MODE action=",InpAction,
         " arm_input=",InpArmManualAction,
         " periodic_reconciliation_input=",InpEnablePeriodicReconciliation,
         " source_gate=",STR1_E1_DEMO_BROKER_ACTIONS_ENABLED,
         " strategies_connected=false",
         " market_ioc_enabled=false",
         " production_ea_modified=false");

   if(InpReconciliationIntervalSeconds<2 ||
      InpReconciliationIntervalSeconds>5)
     {
      Print("STR1 DEMO HARNESS INIT REFUSED: reconciliation interval must be 2–5 seconds.");
      g_ready=false;
      ReleaseSingleInstanceLock();
      { WarnIfUnprotected(); return INIT_PARAMETERS_INCORRECT; }
     }
   if(!EventSetTimer(InpReconciliationIntervalSeconds))
     {
      Print("STR1 DEMO HARNESS TIMER INIT FAILED error=",GetLastError());
      g_ready=false;
      ReleaseSingleInstanceLock();
      { WarnIfUnprotected(); return INIT_FAILED; }
     }

   if(InpAction==STR1_DEMO_SUBMIT_ONE_PENDING)
      SubmitOnePendingOrder();
   else if(InpAction==STR1_DEMO_CANCEL_ONE_PENDING)
      CancelOnePendingOrder();
   else if(InpAction==STR1_DEMO_PREFLIGHT_ONLY)
      PreflightOnly();
   else if(InpAction==STR1_DEMO_PROTECT_CHART)
      ArmChartProtection();
   else if(InpAction==STR1_DEMO_RECONCILE_CLOSED_POSITION)
      ReconcileClosedPosition();
   Print("STR1 DEMO HARNESS READY: DEMO-only broker adapter enabled. Current action=",InpAction,
         "; default remains OBSERVE_ONLY. Any submission/cancel still requires the matching manual arm, exact phrase, account/policy checks and native MT5 confirmation.");
   return INIT_SUCCEEDED;
  }

void OnTimer()
  {
   if(!g_ready) return;
   GuardChartLoss();
   RunReconciliation();
  }

void OnTick()
  {
   // Intentionally empty. The harness has no signal-generation logic.
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ReleaseSingleInstanceLock();
   Print("STR1 DEMO HARNESS STOPPED reason=",reason,
         " broker_actions_enabled=",STR1_E1_DEMO_BROKER_ACTIONS_ENABLED);
  }
//+------------------------------------------------------------------+
