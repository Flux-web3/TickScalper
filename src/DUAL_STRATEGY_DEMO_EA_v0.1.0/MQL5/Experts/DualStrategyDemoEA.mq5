//+------------------------------------------------------------------+
//| TickScalper Tick-Driven Dual DEMO EA v0.1.6                      |
//| STR-01 + STR-02 tick scalping; Tickmill DEMO / hedging only      |
//+------------------------------------------------------------------+
#property strict
#property version   "1.100"
#property description "Independent chart-instance Tickmill DEMO EA for STR-01/STR-02; owner-test revision 1.0.0."
// Each chart owns its risk limits, daily PnL, ledger, policy and HALT.
// Broker permissions and actual free margin remain genuinely account-wide.

// This compile-time bypass is intentionally defined only in this private
// DEMO owner-test EA. It does not alter E0, the old observer, or other builds.
#define STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE 1

#include <STR1/Access/STR1_LocalLicense.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <TickScalper/MarketData/TickBuffer.mqh>
#include <TickScalper/MarketData/QuoteCursor.mqh>
#include <TickScalper/Features/FeatureEngine.mqh>
#include <TickScalper/Strategies/TickMomentum.mqh>

input group "01 - Basic Trading (Tickmill DEMO only)"
input string InpChartInstanceId="AUTO"; // AUTO = this chart's ID; use a unique explicit token for a stable identity.
input bool   InpAllowDemoTrading=false; // New trades from THIS chart only.
input bool   InpEnableSTR01=true;       // Tick impulse / momentum continuation.
input bool   InpEnableSTR02=true;       // Tick pullback / continuation.
input double InpEntryVolumeLots=0.01;   // Requested lot size for THIS chart instance.
input double InpRiskPerTradePercent=0.25; // Maximum planned loss for one trade from THIS chart.

input group "02 - This Chart Risk Limits"
input bool   InpBrokerCostsReviewed=false; // Confirm actual Tickmill costs for THIS symbol before enabling entries.
input double InpTradingCostReservePerLot=0.0; // Cost reserve used only by this chart instance.
input double InpInstanceDailyLossLimitPercent=5.0; // Daily realised + negative floating PnL stop for this chart only.
input double InpMaxMarginUsePercent=30.0; // This chart's planned margin budget as % of its saved equity reference.
input int    InpMaxOpenPositions=8; // Maximum positions owned by this chart's two strategies.
input double InpTotalOpenRiskPercent=20.0; // Combined open-risk limit for this chart instance.
input double InpPerSymbolRiskPercent=20.0; // Per-symbol open-risk limit for this chart instance.
input double InpPerStrategyRiskPercent=20.0; // Per-strategy open-risk limit for this chart instance.

input group "03 - Tick Feed and Execution (per chart)"
input int    InpMaxEntryQuoteAgeMs=500; // Maximum local processing age for an accepted live tick batch.
input int    InpMaxEntryDeviationPoints=5; // Post-fill tolerance on Market Execution; not a guaranteed pre-fill cap.
input double InpMaxSpreadTicks=12.0; // Maximum current spread in SYMBOL_TRADE_TICK_SIZE units.
input int    InpOrderIntentLifetimeSeconds=2;
input int    InpPositionConfirmationTimeoutSeconds=3;
input int    InpManagementTimerIntervalMilliseconds=100; // Fallback position maintenance; entries remain tick-triggered.
input int    InpTickBufferCapacity=2048; // Rolling microstructure feature window.
input int    InpCursorGroupLimit=10000; // Maximum records retained for one millisecond's duplicate-safe cursor prefix.

input group "04 - STR-01 Tick Impulse (per chart)"
input int    InpSTR01LookbackChanges=12;
input double InpSTR01MinDisplacementTicks=4.0;
input double InpSTR01MinDirectionalPersistence=0.72;
input double InpSTR01MinVelocityTicksPerSecond=4.0;
input double InpSTR01MaxSpreadTicks=12.0;
input long   InpSTR01MaxIntertickGapMs=500;
input long   InpSTR01MaxFeatureHorizonMs=3000;
input int    InpSTR01CooldownMilliseconds=750;

input group "05 - STR-02 Tick Pullback Continuation (per chart)"
input int    InpSTR02LookbackChanges=12;
input double InpSTR02MinImpulseTicks=6.0;
input double InpSTR02MinDirectionalPersistence=0.70;
input double InpSTR02MinVelocityTicksPerSecond=3.0;
input double InpSTR02MaxSpreadTicks=12.0;
input long   InpSTR02MaxIntertickGapMs=500;
input long   InpSTR02MaxFeatureHorizonMs=3000;
input double InpSTR02MinPullbackTicks=2.0;
input double InpSTR02MaxPullbackTicks=8.0;
input double InpSTR02ResumeTicks=2.0;
input int    InpSTR02SetupMaxAgeMilliseconds=3000;
input int    InpSTR02CooldownMilliseconds=1000;

input group "06 - Initial Stop, Trailing Stop and Time Exit (per chart)"
input double InpInitialStopTicks=0.0; // 0=AUTO (EURUSD 10, XAUUSD 100 trade ticks); >0 overrides this chart only.
input double InpTrailingActivationTicks=12.0; // Begin trailing after this much unrealised price movement.
input double InpTrailingDistanceTicks=8.0; // Keep the stop this many trade ticks behind Bid/Ask.
input double InpTrailingStepTicks=2.0; // Only submit a modification when SL improves by at least this step.
input int    InpTrailingMinModifyIntervalMs=100;
input int    InpMaxHoldSeconds=60; // Failsafe time exit; trailing stop is the primary exit mechanism.
input bool   InpEnableReversalExit=true; // Independently detect adverse tick reversals for identified positions.
input int    InpReversalExitLookbackChanges=6; // Recent quote changes required to assess reversal.
input double InpReversalExitMinAdverseDisplacementTicks=4.0; // Minimum displacement against the open position.
input double InpReversalExitMinDirectionalPersistence=0.65; // Minimum directional consistency of the reversal.
input double InpReversalExitMinAdverseVelocityTicksPerSecond=2.0; // Minimum adverse tick velocity.
input double InpReversalExitMaxSpreadTicks=20.0; // Reject reversal readings during unusually wide spreads.
input long   InpReversalExitMaxIntertickGapMs=500;
input long   InpReversalExitMaxFeatureHorizonMs=2000;
input int    InpReversalExitRetryIntervalMs=250; // Retry risk-validated close checks at a bounded interval.

input group "07 - This Chart Maintenance (normally leave OFF)"
input bool   InpApplyUpdatedRiskSettings=false; // Rebind this chart's policy while its own trades/orders are flat.
input bool   InpResetRiskReferenceToCurrentEquity=false; // Reset only this chart's saved equity baseline.
input bool   InpClearPersistentEmergencyHalt=false; // Clear only this chart's HALT after its own state is reconciled.
input bool   InpReconcileUnconfirmedSubmissions=false; // Reconcile this chart's new-instance reservations.
input bool   InpReconcileLegacyAccountSubmissions=false; // One-time migration: reconcile old fixed-magic reservations for this chart symbol.
input bool   InpClearLegacyAccountHalt=false; // One-time migration: clear old shared HALT only after the entire old account state is flat.

const int    InpUnconfirmedSubmissionGraceSeconds=60;
const int    InpMaxTickCopyCapacity=100000;
const string InpRunId="OWNER_DEMO_TEST_03";

struct SStrategySignal
  {
   bool     active;
   int      direction;
   datetime signal_time;
   long     source_tick_time_msc;
   ulong    source_quote_sequence;
   string   reason;
  };

struct SPendingTradeConfirmation
  {
   bool               active;
   string             strategy_id;
   ulong              magic_number;
   int                direction;
   double             stop_loss;
   double             take_profit;
   ulong              started_ms;
   ulong              last_poll_ms;
   STR1_TradeIntent   intent;
   STR1_RiskPolicy    policy;
   STR1_RiskDecision  decision;
  };

CSTR1AccountRiskGovernor g_governor;
CSTR1AccountRiskGovernor g_legacy_governor;
CSTR1ExecutionAdapter    g_adapter;
STR1_RiskPolicy          g_policy;
CTickBuffer              g_tick_buffer;
CQuoteCursor             g_tick_cursor;
CFeatureEngine           g_feature_engine;
CTickMomentumStrategy    g_str01_engine;
SFeatureSnapshot         g_str01_features;
SFeatureSnapshot         g_str02_features;
bool                     g_str01_reversal_exit_latched=false;
bool                     g_str02_reversal_exit_latched=false;
string                   g_str01_reversal_exit_reason="";
string                   g_str02_reversal_exit_reason="";
SSTR1Decision            g_str01_core_decision;
SStrategySignal          g_str01_signal;
SStrategySignal          g_str02_signal;
SPendingTradeConfirmation g_str01_pending_confirmation;
SPendingTradeConfirmation g_str02_pending_confirmation;

MqlTick g_tick_copy[];
MqlTick g_latest_tick;
MqlTick g_live_snapshot;
int g_tick_batch_start=0;
int g_tick_batch_count=0;
bool g_tick_feed_fault_latched=false;
string g_tick_feed_error="";
ulong g_last_tick_callback_us=0;
ulong g_last_str01_entry_local_ms=0;
ulong g_last_str02_entry_local_ms=0;
ulong g_last_str01_trail_attempt_ms=0;
ulong g_last_str02_trail_attempt_ms=0;
int g_str02_setup_direction=0;
bool g_str02_pullback_seen=false;
double g_str02_impulse_extreme=0.0;
double g_str02_pullback_extreme=0.0;
long g_str02_setup_started_msc=0;

string g_company="";
string g_server="";
string g_currency="";
string g_instance_id="";
string g_instance_lease_path="";
int    g_instance_lease_handle=INVALID_HANDLE;
ulong  g_instance_hash=0;
ulong  g_str01_magic_number=0;
ulong  g_str02_magic_number=0;
double g_trade_tick_size=0.0;
double g_initial_stop_ticks=0.0;
ulong  g_quote_sequence=0;
ulong  g_intent_sequence=0;
datetime g_last_str01_entry=0;
datetime g_last_str02_entry=0;
datetime g_last_policy_refresh_time=0;
bool g_instance_policy_ready=false;
bool g_initialised=false;
ulong g_last_str01_reservation_check_ms=0;
ulong g_last_str02_reservation_check_ms=0;
string g_str01_last_manager_error="";
string g_str02_last_manager_error="";
string g_str01_trailing_error="";
string g_str02_trailing_error="";
string g_last_trading_status="";
string g_policy_update_message="";
bool   g_policy_update_required=false;
string g_maintenance_action_message="";
string g_status_throttle_key="";
ulong  g_status_throttle_last_ms=0;

void SetTradingStatus(const string reason)
  {
   g_status_throttle_key="";
   g_status_throttle_last_ms=0;
   if(reason!=g_last_trading_status)
     {
      g_last_trading_status=reason;
      if(reason!="")
         PrintFormat("TRADING STATUS: %s",reason);
      else
         Print("TRADING STATUS: entry prerequisites are clear.");
     }
   UpdateStatusPanel();
  }

void SetTradingStatusThrottled(const string key,const string reason,
                               const uint interval_ms=30000)
  {
   ulong now_ms=GetTickCount64();
   bool log_now=(key!=g_status_throttle_key ||
                 g_status_throttle_last_ms==0 ||
                 now_ms<g_status_throttle_last_ms ||
                 now_ms-g_status_throttle_last_ms>=interval_ms);
   g_last_trading_status=reason;
   if(log_now)
     {
      PrintFormat("TRADING STATUS: %s",reason);
      g_status_throttle_key=key;
      g_status_throttle_last_ms=now_ms;
     }
   UpdateStatusPanel();
  }

bool TradingPermissionsReady(string &reason)
  {
   reason="";
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      reason="MT5 is disconnected from the broker.";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      reason="MT5 global Algo Trading button is OFF. Turn it ON.";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      reason="This chart's EA setting 'Allow Algo Trading' is OFF. Enable it in the EA properties.";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      reason="The broker/account currently does not allow trading.";
   return(reason=="");
  }

ulong TickScalperIdentityHash(const string value)
  {
   ulong hash=1469598103934665603;
   for(int i=0;i<StringLen(value);i++)
     {
      hash^=(ulong)StringGetCharacter(value,i);
      hash*=1099511628211;
     }
   return(hash);
  }

bool IsValidChartInstanceToken(const string value)
  {
   int length=StringLen(value);
   if(value=="AUTO") return true;
   if(length<3 || length>48) return false;
   for(int i=0;i<length;i++)
     {
      ushort ch=StringGetCharacter(value,i);
      bool allowed=((ch>='A' && ch<='Z') ||
                    (ch>='a' && ch<='z') ||
                    (ch>='0' && ch<='9') ||
                    ch=='_' || ch=='-' || ch=='.');
      if(!allowed) return false;
     }
   return true;
  }

bool ResolveChartInstanceIdentity(string &reason)
  {
   reason="";
   if(!IsValidChartInstanceToken(InpChartInstanceId))
     {
      reason="CHART_INSTANCE_ID_MUST_BE_AUTO_OR_3_TO_48_SAFE_CHARACTERS";
      return false;
     }
   g_instance_id=(InpChartInstanceId=="AUTO" ?
                  "CHART_"+(string)ChartID() : InpChartInstanceId);
   string account_identity=AccountInfoString(ACCOUNT_COMPANY)+"|"+
                           AccountInfoString(ACCOUNT_SERVER)+"|"+
                           (string)AccountInfoInteger(ACCOUNT_LOGIN)+"|"+
                           AccountInfoString(ACCOUNT_CURRENCY);
   string account_key=(string)TickScalperIdentityHash(account_identity);
   g_instance_hash=TickScalperIdentityHash(account_key+"|"+g_instance_id);
   // Keep magic values within signed 64-bit range because MT5 exposes
   // POSITION_MAGIC / ORDER_MAGIC through long-valued integer properties.
   // The 52-bit hash leaves ample collision resistance for chart instances.
   ulong magic_suffix=(g_instance_hash & 0x000FFFFFFFFFFFFF)*2;
   g_str01_magic_number=860000000000+magic_suffix+1;
   g_str02_magic_number=860000000000+magic_suffix+2;
   if(g_instance_hash==0 || g_str01_magic_number==g_str02_magic_number ||
      g_str01_magic_number==0 || g_str02_magic_number==0)
     {
      reason="CHART_INSTANCE_MAGIC_NUMBER_DERIVATION_FAILED";
      return false;
     }
   g_instance_lease_path="TickScalper\\ChartInstances\\"+
                         (string)g_instance_hash+".lease";
   return true;
  }

bool AcquireChartInstanceLease(string &reason)
  {
   reason="";
   if(g_instance_lease_handle!=INVALID_HANDLE)
     {
      reason="CHART_INSTANCE_LEASE_ALREADY_HELD_BY_THIS_EXPERT";
      return false;
     }
   ResetLastError();
   // FILE_COMMON plus the default exclusive open semantics prevents the same
   // explicit instance ID being attached twice, including from another MT5
   // terminal installation on this Windows host.
   g_instance_lease_handle=FileOpen(g_instance_lease_path,
                                     FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(g_instance_lease_handle==INVALID_HANDLE)
     {
      int error=GetLastError();
      reason="CHART_INSTANCE_ALREADY_RUNNING_OR_LEASE_UNAVAILABLE error="+(string)error;
      return false;
     }
   FileSeek(g_instance_lease_handle,0,SEEK_SET);
   uint written=FileWriteString(g_instance_lease_handle,
                                "TICKSCALPER_INSTANCE|"+g_instance_id+"|"+
                                (string)ChartID()+"|"+(string)TimeTradeServer()+"\\r\\n");
   FileFlush(g_instance_lease_handle);
   if(written==0)
     {
      int error=GetLastError();
      FileClose(g_instance_lease_handle);
      g_instance_lease_handle=INVALID_HANDLE;
      reason="CHART_INSTANCE_LEASE_WRITE_FAILED error="+(string)error;
      return false;
     }
   PrintFormat("CHART INSTANCE IDENTITY: instance=%s STR01_magic=%I64u STR02_magic=%I64u lease=HELD",
               g_instance_id,g_str01_magic_number,g_str02_magic_number);
   return true;
  }

void ReleaseChartInstanceLease(void)
  {
   if(g_instance_lease_handle!=INVALID_HANDLE)
     {
      FileClose(g_instance_lease_handle);
      g_instance_lease_handle=INVALID_HANDLE;
     }
  }

int CountTickScalperPositions(void)
  {
   int count=0;
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0)
         continue;
      string symbol=PositionGetString(POSITION_SYMBOL);
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(symbol==_Symbol &&
         (magic==g_str01_magic_number || magic==g_str02_magic_number))
         count++;
     }
   return(count);
  }

void UpdateStatusPanel(void)
  {
   string panel="TICKSCALPER — TICKMILL DEMO ONLY\\n";
   panel+="Account: "+(string)AccountInfoInteger(ACCOUNT_LOGIN)+" | "+g_server+" | "+g_currency+"\\n";
   panel+="This chart instance: "+g_instance_id+" | "+_Symbol+" ("+EnumToString(_Period)+")\\n";
   panel+="New entries on this chart: "+(InpAllowDemoTrading ? "ON" : "OFF");
   panel+=" | STR-01: "+(InpEnableSTR01 ? "ON" : "OFF");
   panel+=" | STR-02: "+(InpEnableSTR02 ? "ON" : "OFF")+"\\n";
   panel+="MT5 Algo Trading: "+(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ? "ON" : "OFF");
   panel+=" | Chart permission: "+(MQLInfoInteger(MQL_TRADE_ALLOWED) ? "YES" : "NO");
   panel+=" | Broker permission: "+(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ? "YES" : "NO")+"\\n";
   panel+="This chart lot: "+DoubleToString(InpEntryVolumeLots,2);
   panel+=" | Risk/trade: "+DoubleToString(InpRiskPerTradePercent,2)+"%";
   panel+=" ("+DoubleToString(g_policy.max_trade_risk_currency,2)+" "+g_currency+")\\n";
   panel+="This chart daily loss stop: "+DoubleToString(InpInstanceDailyLossLimitPercent,2)+"%";
   panel+=" ("+DoubleToString(g_policy.max_daily_loss_currency,2)+" "+g_currency+")";
   panel+=" | Equity reference: "+DoubleToString(g_policy.reference_equity,2)+" "+g_currency+"\\n";
   panel+="This chart max total risk: "+DoubleToString(InpTotalOpenRiskPercent,2)+"%";
   panel+=" | Symbol/strategy limits: "+DoubleToString(InpPerSymbolRiskPercent,1)+"% / "+DoubleToString(InpPerStrategyRiskPercent,1)+"%";
   panel+=" | Margin budget: "+DoubleToString(InpMaxMarginUsePercent,1)+"%";
   panel+=" | Position cap: "+(string)InpMaxOpenPositions+"\\n";
   panel+="This chart spread cap: "+DoubleToString(InpMaxSpreadTicks,1)+" ticks";
   panel+=" | Quote age: "+(string)InpMaxEntryQuoteAgeMs+" ms";
   panel+=" | Entry deviation: "+(string)InpMaxEntryDeviationPoints+" points\\n";
   panel+="Initial SL: "+DoubleToString(g_initial_stop_ticks,1)+" trade ticks ("+(InpInitialStopTicks>0.0 ? "CHART OVERRIDE" : "SYMBOL AUTO")+")";
   panel+=" | Trail: "+DoubleToString(InpTrailingActivationTicks,1)+"/"+DoubleToString(InpTrailingDistanceTicks,1)+"/"+DoubleToString(InpTrailingStepTicks,1)+" ticks";
   panel+=" | Reversal exit: "+(InpEnableReversalExit ? "ON" : "OFF");
   panel+=" | TP: NONE\\n";
   panel+="Costs reviewed for this chart: "+(InpBrokerCostsReviewed ? "YES" : "NO");
   panel+=" | Cost reserve: "+DoubleToString(InpTradingCostReservePerLot,2)+" "+g_currency+"/lot\\n";
   panel+="STR-01: "+(g_str01_signal.active ? "CANDIDATE" : g_str01_signal.reason);
   panel+=" | pending fill: "+(g_str01_pending_confirmation.active ? "YES" : "NO")+"\\n";
   panel+="STR-02: "+(g_str02_signal.active ? "CANDIDATE" : g_str02_signal.reason);
   panel+=" | pending fill: "+(g_str02_pending_confirmation.active ? "YES" : "NO")+"\\n";
   panel+="This chart risk policy: "+(g_instance_policy_ready ? "READY" : "NOT READY");
   panel+=" | This chart positions: "+(string)CountTickScalperPositions();
   panel+=" | Broker account positions (all owners): "+(string)PositionsTotal();
   if(g_instance_lease_handle==INVALID_HANDLE)
      panel+="\\nINSTANCE LEASE: LOST";
   if(g_last_trading_status!="")
      panel+="\\nTrading paused: "+g_last_trading_status;
   Comment(panel);
  }

void ClearStrategySignal(SStrategySignal &signal,const string reason)
  {
   signal.active=false;
   signal.direction=0;
   signal.signal_time=0;
   signal.source_tick_time_msc=0;
   signal.source_quote_sequence=0;
   signal.reason=reason;
  }

bool IsSupportedSymbol(const string symbol)
  {
   return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
  }

bool ResolveInitialStopTicks(string &reason)
  {
   reason="";
   if(!MathIsValidNumber(InpInitialStopTicks) || InpInitialStopTicks<0.0)
     {
      reason="Initial Stop Ticks must be zero (automatic symbol default) or a positive chart-specific override.";
      return(false);
     }
   if(InpInitialStopTicks>0.0)
     {
      g_initial_stop_ticks=InpInitialStopTicks;
      return(true);
     }
   if(StringFind(_Symbol,"EURUSD")==0)
      g_initial_stop_ticks=10.0;
   else if(StringFind(_Symbol,"XAUUSD")==0)
      g_initial_stop_ticks=100.0;
   else
     {
      reason="No automatic initial-stop profile exists for this symbol; enter a positive chart-specific InpInitialStopTicks value.";
      return(false);
     }
   return(true);
  }

bool ValidInputs(string &reason)
  {
   reason="";
   if(InpRunId=="" || StringLen(InpRunId)>40 ||
      !IsValidChartInstanceToken(InpChartInstanceId))
     {
      reason="Run ID or chart instance ID is invalid. Use AUTO or a unique 3-48 character token.";
      return(false);
     }
   if(!MathIsValidNumber(InpEntryVolumeLots) || InpEntryVolumeLots<=0.0 ||
      !MathIsValidNumber(InpRiskPerTradePercent) || InpRiskPerTradePercent<=0.0)
     {
      reason="This chart's requested volume and per-trade risk must both be positive.";
      return(false);
     }
   if(!MathIsValidNumber(InpTradingCostReservePerLot) || InpTradingCostReservePerLot<0.0 ||
      !MathIsValidNumber(InpInstanceDailyLossLimitPercent) ||
      InpInstanceDailyLossLimitPercent<=0.0 || InpInstanceDailyLossLimitPercent>100.0)
     {
      reason="This chart's cost reserve or daily loss limit is invalid. Daily loss must be greater than 0 and no more than 100 percent.";
      return(false);
     }
   if(!MathIsValidNumber(InpMaxMarginUsePercent) || InpMaxMarginUsePercent<=0.0 ||
      InpMaxMarginUsePercent>100.0 || InpMaxOpenPositions<1 || InpMaxOpenPositions>100 ||
      !MathIsValidNumber(InpTotalOpenRiskPercent) || InpTotalOpenRiskPercent<=0.0 || InpTotalOpenRiskPercent>100.0 ||
      !MathIsValidNumber(InpPerSymbolRiskPercent) || InpPerSymbolRiskPercent<=0.0 || InpPerSymbolRiskPercent>100.0 ||
      !MathIsValidNumber(InpPerStrategyRiskPercent) || InpPerStrategyRiskPercent<=0.0 || InpPerStrategyRiskPercent>100.0)
     {
      reason="This chart's risk, margin or position-limit input is outside its allowed range.";
      return(false);
     }
   if(InpMaxEntryQuoteAgeMs<50 || InpMaxEntryDeviationPoints<0 ||
      !MathIsValidNumber(InpMaxSpreadTicks) || InpMaxSpreadTicks<=0.0 ||
      InpOrderIntentLifetimeSeconds<1 ||
      InpPositionConfirmationTimeoutSeconds<1 ||
      InpManagementTimerIntervalMilliseconds<100 ||
      InpCursorGroupLimit<32 ||
      InpUnconfirmedSubmissionGraceSeconds<30)
     {
      reason="Tick-feed or execution settings are invalid. Quote age must be >=50 ms, spread and timeouts positive, deviation non-negative, cursor limit >=32 and timer >=100 ms.";
      return(false);
     }
   if(InpTickBufferCapacity<32 ||
      InpSTR01LookbackChanges<2 ||
      InpTickBufferCapacity<InpSTR01LookbackChanges+1 ||
      InpSTR02LookbackChanges<2 ||
      InpTickBufferCapacity<InpSTR02LookbackChanges+1 ||
      (InpEnableReversalExit && (InpReversalExitLookbackChanges<2 ||
       InpTickBufferCapacity<InpReversalExitLookbackChanges+1)))
     {
      reason="Tick Buffer Capacity must be >=32 and at least one greater than both strategy lookbacks.";
      return(false);
     }
   if(!MathIsValidNumber(InpSTR01MinDisplacementTicks) || InpSTR01MinDisplacementTicks<=0.0 ||
      !MathIsValidNumber(InpSTR01MinDirectionalPersistence) ||
      InpSTR01MinDirectionalPersistence<=0.0 || InpSTR01MinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(InpSTR01MinVelocityTicksPerSecond) || InpSTR01MinVelocityTicksPerSecond<=0.0 ||
      !MathIsValidNumber(InpSTR01MaxSpreadTicks) || InpSTR01MaxSpreadTicks<=0.0 ||
      InpSTR01MaxIntertickGapMs<=0 || InpSTR01MaxFeatureHorizonMs<=0 ||
      InpSTR01CooldownMilliseconds<0)
     {
      reason="STR-01 tick-impulse thresholds, lookback horizon, spread or cooldown are invalid.";
      return(false);
     }
   if(!MathIsValidNumber(InpSTR02MinImpulseTicks) || InpSTR02MinImpulseTicks<=0.0 ||
      !MathIsValidNumber(InpSTR02MinDirectionalPersistence) ||
      InpSTR02MinDirectionalPersistence<=0.0 || InpSTR02MinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(InpSTR02MinVelocityTicksPerSecond) || InpSTR02MinVelocityTicksPerSecond<=0.0 ||
      !MathIsValidNumber(InpSTR02MaxSpreadTicks) || InpSTR02MaxSpreadTicks<=0.0 ||
      InpSTR02MaxIntertickGapMs<=0 || InpSTR02MaxFeatureHorizonMs<=0 ||
      !MathIsValidNumber(InpSTR02MinPullbackTicks) || InpSTR02MinPullbackTicks<=0.0 ||
      !MathIsValidNumber(InpSTR02MaxPullbackTicks) ||
      InpSTR02MaxPullbackTicks<=InpSTR02MinPullbackTicks ||
      !MathIsValidNumber(InpSTR02ResumeTicks) || InpSTR02ResumeTicks<=0.0 ||
      InpSTR02SetupMaxAgeMilliseconds<100 ||
      InpSTR02CooldownMilliseconds<0)
     {
      reason="STR-02 pullback thresholds, setup age or cooldown are invalid.";
      return(false);
     }
   if(InpEnableReversalExit &&
      (InpReversalExitLookbackChanges<2 ||
       !MathIsValidNumber(InpReversalExitMinAdverseDisplacementTicks) || InpReversalExitMinAdverseDisplacementTicks<=0.0 ||
       !MathIsValidNumber(InpReversalExitMinDirectionalPersistence) ||
       InpReversalExitMinDirectionalPersistence<=0.0 || InpReversalExitMinDirectionalPersistence>1.0 ||
       !MathIsValidNumber(InpReversalExitMinAdverseVelocityTicksPerSecond) ||
       InpReversalExitMinAdverseVelocityTicksPerSecond<=0.0 ||
       !MathIsValidNumber(InpReversalExitMaxSpreadTicks) || InpReversalExitMaxSpreadTicks<=0.0 ||
       InpReversalExitMaxIntertickGapMs<=0 || InpReversalExitMaxFeatureHorizonMs<=0 ||
       InpReversalExitRetryIntervalMs<100))
     {
      reason="Tick-reversal exit thresholds, lookback, spread, timing or retry interval are invalid.";
      return(false);
     }
   if(!MathIsValidNumber(InpInitialStopTicks) || InpInitialStopTicks<0.0 ||
      !MathIsValidNumber(InpTrailingActivationTicks) ||
      !MathIsValidNumber(InpTrailingDistanceTicks) ||
      !MathIsValidNumber(InpTrailingStepTicks) ||
      InpTrailingActivationTicks<=InpTrailingDistanceTicks ||
      InpTrailingDistanceTicks<=0.0 || InpTrailingStepTicks<=0.0 ||
      InpTrailingMinModifyIntervalMs<50 || InpMaxHoldSeconds<1)
     {
      reason="Initial stop / trailing configuration is invalid. Activation must exceed trailing distance so the first trail locks positive movement.";
      return(false);
     }
   int maintenance_actions=(InpApplyUpdatedRiskSettings ? 1 : 0)+
                           (InpResetRiskReferenceToCurrentEquity ? 1 : 0)+
                           (InpClearPersistentEmergencyHalt ? 1 : 0)+
                           (InpReconcileUnconfirmedSubmissions ? 1 : 0)+
                           (InpReconcileLegacyAccountSubmissions ? 1 : 0)+
                           (InpClearLegacyAccountHalt ? 1 : 0);
   if(maintenance_actions>1)
     {
      reason="Run only one one-time maintenance action per EA initialisation.";
      return(false);
     }
   return(true);
  }

double RoundDownToTick(const double price,const double tick_size,const int digits)
  {
   if(price<=0.0 || tick_size<=0.0)
      return(0.0);
   return(NormalizeDouble(MathFloor(price/tick_size+1e-9)*tick_size,digits));
  }

double RoundUpToTick(const double price,const double tick_size,const int digits)
  {
   if(price<=0.0 || tick_size<=0.0)
      return(0.0);
   return(NormalizeDouble(MathCeil(price/tick_size-1e-9)*tick_size,digits));
  }

bool BuildInitialStopPrice(const MqlTick &tick,const int direction,
                            const double stop_ticks,double &stop_loss,
                            double &take_profit)
  {
   stop_loss=0.0;
   take_profit=0.0; // Tick-scalping exits are managed by the server-side trailing stop.
   if((direction!=1 && direction!=-1) ||
      !MathIsValidNumber(stop_ticks) || stop_ticks<=0.0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
      return(false);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   if(point<=0.0 || tick_size<=0.0)
      return(false);
   double minimum_distance=((double)stops_level+2.0)*point;
   double stop_distance=MathMax(stop_ticks*tick_size,minimum_distance);
   if(direction>0)
     {
      stop_loss=RoundDownToTick(tick.bid-stop_distance,tick_size,digits);
      return(stop_loss>0.0 && stop_loss<tick.bid);
     }
   stop_loss=RoundUpToTick(tick.ask+stop_distance,tick_size,digits);
   return(stop_loss>tick.ask);
  }

void BuildRiskPolicy(const double reference_equity)
  {
   double equity=reference_equity;
   g_policy.reference_equity=reference_equity;
   g_policy.policy_id="TSI_"+(string)g_instance_hash;
   g_policy.instance_id=g_instance_id;
   g_policy.str01_magic_number=g_str01_magic_number;
   g_policy.str02_magic_number=g_str02_magic_number;
   g_policy.expected_company=g_company;
   g_policy.expected_server="Tickmill-Demo";
   g_policy.expected_account_currency=g_currency;
   g_policy.expected_account_login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   g_policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   g_policy.master_enabled=InpAllowDemoTrading;
   g_policy.max_trade_risk_currency=equity*InpRiskPerTradePercent/100.0;
   g_policy.max_order_volume_lots=InpEntryVolumeLots;
   g_policy.max_total_open_risk_currency=equity*InpTotalOpenRiskPercent/100.0;
   g_policy.max_symbol_open_risk_currency=equity*InpPerSymbolRiskPercent/100.0;
   g_policy.max_strategy_open_risk_currency=equity*InpPerStrategyRiskPercent/100.0;
   g_policy.max_margin_use_percent_equity=InpMaxMarginUsePercent;
   g_policy.max_daily_loss_currency=equity*InpInstanceDailyLossLimitPercent/100.0;
   g_policy.max_open_positions=InpMaxOpenPositions;
   g_policy.commission_reserve_per_lot=InpTradingCostReservePerLot;
   g_policy.swap_reserve_per_lot=0.0;
   g_policy.slippage_reserve_per_lot=0.0;
   g_policy.other_fee_reserve_per_lot=0.0;
   g_policy.max_entry_deviation_points=InpMaxEntryDeviationPoints;
  }

bool CollectFreshTickBatch(int &accepted_bidask_ticks,string &reason)
  {
   accepted_bidask_ticks=0;
   reason="";
   g_tick_batch_start=0;
   g_tick_batch_count=0;
   if(g_tick_feed_fault_latched)
     {
      reason="TICK_PROCESSING_FAULT_LATCHED_REINITIALISE_REQUIRED";
      return(false);
     }

   MqlTick latest;
   ZeroMemory(latest);
   ResetLastError();
   if(!SymbolInfoTick(_Symbol,latest))
     {
      int snapshot_error=GetLastError();
      reason=StringFormat("LIVE_SYMBOL_SNAPSHOT_UNAVAILABLE symbol=%s error=%d selected=%s visible=%s",
                          _Symbol,snapshot_error,
                          (SymbolInfoInteger(_Symbol,SYMBOL_SELECT)?"YES":"NO"),
                          (SymbolInfoInteger(_Symbol,SYMBOL_VISIBLE)?"YES":"NO"));
      return(false);
     }
   // A zero-spread quote is valid. Reject crossed quotes, not equality.
   if(latest.time_msc<=0 || latest.time<=0 ||
      !MathIsValidNumber(latest.bid) || !MathIsValidNumber(latest.ask) ||
      latest.bid<=0.0 || latest.ask<latest.bid)
     {
      reason=StringFormat("LIVE_SYMBOL_SNAPSHOT_INVALID symbol=%s bid=%.10f ask=%.10f time=%I64d time_msc=%I64d digits=%d point=%.10f tick_size=%.10f selected=%s visible=%s trade_mode=%d",
                          _Symbol,latest.bid,latest.ask,(long)latest.time,
                          (long)latest.time_msc,
                          (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),
                          SymbolInfoDouble(_Symbol,SYMBOL_POINT),
                          SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE),
                          (SymbolInfoInteger(_Symbol,SYMBOL_SELECT)?"YES":"NO"),
                          (SymbolInfoInteger(_Symbol,SYMBOL_VISIBLE)?"YES":"NO"),
                          (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE));
      return(false);
     }

   long cursor_time=g_tick_cursor.TimeMsc();
   ulong from_msc=(cursor_time>0 ? (ulong)cursor_time : (ulong)latest.time_msc);
   ulong to_msc=(ulong)latest.time_msc;
   if(to_msc<from_msc)
     {
      reason="TICK_CURSOR_AHEAD_OF_LIVE_SYMBOL_TIME";
      return(false);
     }

   int capacity=4096;
   int copied=-1;
   int api_error=0;
   while(true)
     {
      if(capacity>InpMaxTickCopyCapacity)
         capacity=InpMaxTickCopyCapacity;
      if(ArrayResize(g_tick_copy,capacity)!=capacity)
        {
         reason="TICK_RANGE_BUFFER_ALLOCATION_FAILED";
         return(false);
        }
      ResetLastError();
      copied=CopyTicksRange(_Symbol,g_tick_copy,COPY_TICKS_ALL,from_msc,to_msc);
      api_error=GetLastError();
      if(api_error==ERR_HISTORY_SMALL_BUFFER || copied>=capacity)
        {
         if(capacity>=InpMaxTickCopyCapacity)
           {
            reason="TICK_RANGE_EXCEEDS_HARD_BATCH_CAPACITY";
            return(false);
           }
         if(capacity>InpMaxTickCopyCapacity/2)
            capacity=InpMaxTickCopyCapacity;
         else
            capacity*=2;
         continue;
        }
      if(api_error==ERR_HISTORY_TIMEOUT)
        {
         reason="COPY_TICKS_RANGE_SYNC_TIMEOUT";
         return(false);
        }
      if(copied<0 || api_error!=0)
        {
         reason="COPY_TICKS_RANGE_FAILED error="+IntegerToString(api_error);
         return(false);
        }
      break;
     }
   if(copied<=0)
     {
      reason="COPY_TICKS_RANGE_RETURNED_NO_RECORDS";
      return(false);
     }

   // Do not commit a partial history response. The final record must exactly
   // match the terminal's current symbol snapshot for this collection cycle.
   if(!Str1SameTick(g_tick_copy[copied-1],latest))
     {
      reason="COPY_TICKS_RANGE_NOT_CAUGHT_UP_TO_LIVE_SNAPSHOT";
      return(false);
     }

   long previous_msc=(long)from_msc;
   for(int i=0;i<copied;i++)
     {
      long tick_msc=g_tick_copy[i].time_msc;
      if(tick_msc<(long)from_msc || tick_msc>(long)to_msc || tick_msc<previous_msc)
        {
         reason="TICK_RANGE_BOUNDS_OR_ORDER_VIOLATION";
         return(false);
        }
      previous_msc=tick_msc;
      string validation=Str1RawValidation(g_tick_copy[i],0);
      if(validation!="OK")
        {
         reason="TICK_HISTORY_RAW_VALIDATION_"+validation;
         return(false);
        }
     }

   int matched=0;
   ENUM_STR1_RECON recon=g_tick_cursor.Reconcile(g_tick_copy,copied,matched);
   if(recon==STR1_RECON_PREFIX_CHANGED)
     {
      reason="TICK_HISTORY_ACTIVE_MILLISECOND_PREFIX_CHANGED";
      return(false);
     }
   if(recon==STR1_RECON_PREFIX_INCOMPLETE)
     {
      reason="TICK_HISTORY_ACTIVE_MILLISECOND_PREFIX_INCOMPLETE";
      return(false);
     }

   for(int i=matched;i<copied;i++)
      if((g_tick_copy[i].flags & (uint)(TICK_FLAG_BID|TICK_FLAG_ASK))!=0)
         accepted_bidask_ticks++;

   g_tick_batch_start=matched;
   g_tick_batch_count=copied;
   g_live_snapshot=latest;
   return(true);
  }

bool ProcessFreshTickBatch(const int expected_bidask_ticks,string &reason)
  {
   reason="";
   int accepted=0;
   bool have_str01_candidate=false;
   bool have_str02_candidate=false;
   SStrategySignal latest_str01_candidate;
   SStrategySignal latest_str02_candidate;

   for(int i=g_tick_batch_start;i<g_tick_batch_count;i++)
     {
      int ordinal=-1;
      if(!g_tick_cursor.Append(g_tick_copy[i],ordinal))
        {
         g_tick_feed_fault_latched=true;
         reason="TICK_HISTORY_CURSOR_APPEND_FAILED_AFTER_PARTIAL_BATCH";
         return(false);
        }

      uint quote_flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
      if((g_tick_copy[i].flags & quote_flags)==0)
         continue;

      if(!g_tick_buffer.Add(g_tick_copy[i]))
        {
         g_tick_feed_fault_latched=true;
         reason="TICK_FEATURE_BUFFER_APPEND_FAILED_AFTER_PARTIAL_BATCH";
         return(false);
        }
      accepted++;
      g_quote_sequence++;
      g_latest_tick=g_tick_copy[i];

      // Replay each accepted quote in the exact history order. This is
      // important when multiple ticks were coalesced into a single OnTick.
      EvaluateSTR01();
      EvaluateSTR02();

      if(g_str01_signal.active)
        {
         latest_str01_candidate=g_str01_signal;
         have_str01_candidate=true;
        }
      if(g_str02_signal.active)
        {
         latest_str02_candidate=g_str02_signal;
         have_str02_candidate=true;
        }
     }

   if(accepted!=expected_bidask_ticks)
     {
      g_tick_feed_fault_latched=true;
      reason="TICK_BATCH_QUOTE_COUNT_CHANGED_DURING_PROCESSING";
      return(false);
     }

   // Submit against the freshest current quote, not an intermediate event
   // from the replay. Signal age is checked separately in the entry routine.
   g_latest_tick=g_live_snapshot;
   if(have_str01_candidate &&
      latest_str01_candidate.source_quote_sequence==g_quote_sequence)
      g_str01_signal=latest_str01_candidate;
   else
      ClearStrategySignal(g_str01_signal,"STR01_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE");

   if(have_str02_candidate &&
      latest_str02_candidate.source_quote_sequence==g_quote_sequence)
      g_str02_signal=latest_str02_candidate;
   else
      ClearStrategySignal(g_str02_signal,"STR02_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE");

   return(true);
  }

void EvaluateSTR01(void)
  {
   ClearStrategySignal(g_str01_signal,"STR01_DISABLED");
   if(!InpEnableSTR01)
      return;
   if(!g_feature_engine.Calculate(g_tick_buffer,InpSTR01LookbackChanges,
                                  g_trade_tick_size,g_str01_features))
     {
      g_str01_signal.reason=g_str01_features.invalid_reason;
      return;
     }
   SSTR1Config config;
   config.min_displacement_ticks=InpSTR01MinDisplacementTicks;
   config.min_directional_persistence=InpSTR01MinDirectionalPersistence;
   config.max_spread_ticks=MathMin(InpSTR01MaxSpreadTicks,InpMaxSpreadTicks);
   config.max_intertick_gap_ms=InpSTR01MaxIntertickGapMs;
   config.max_lookback_elapsed_ms=InpSTR01MaxFeatureHorizonMs;
   g_str01_engine.Evaluate(g_str01_features,config,g_str01_core_decision);
   if(!g_str01_core_decision.quality_candidate)
     {
      g_str01_signal.reason=g_str01_core_decision.reason;
      return;
     }
   if(MathAbs(g_str01_features.velocity_ticks_per_second)<
      InpSTR01MinVelocityTicksPerSecond)
     {
      g_str01_signal.reason="TICK_IMPULSE_VELOCITY_GATE";
      return;
     }
   g_str01_signal.active=true;
   g_str01_signal.direction=(g_str01_core_decision.direction==STR1_BUY ? 1 : -1);
   g_str01_signal.signal_time=TimeTradeServer();
   g_str01_signal.source_tick_time_msc=g_latest_tick.time_msc;
   g_str01_signal.source_quote_sequence=g_quote_sequence;
   g_str01_signal.reason="STR01_TICK_IMPULSE_CANDIDATE";
  }

void ResetSTR02TickSetup(void)
  {
   g_str02_setup_direction=0;
   g_str02_pullback_seen=false;
   g_str02_impulse_extreme=0.0;
   g_str02_pullback_extreme=0.0;
   g_str02_setup_started_msc=0;
  }

void EvaluateSTR02(void)
  {
   ClearStrategySignal(g_str02_signal,"STR02_DISABLED");
   if(!InpEnableSTR02)
     {
      ResetSTR02TickSetup();
      return;
     }
   if(!g_feature_engine.Calculate(g_tick_buffer,InpSTR02LookbackChanges,
                                  g_trade_tick_size,g_str02_features))
     {
      g_str02_signal.reason=g_str02_features.invalid_reason;
      return;
     }
   if(g_str02_features.spread_ticks>MathMin(InpSTR02MaxSpreadTicks,InpMaxSpreadTicks) ||
      g_str02_features.max_intertick_gap_ms>InpSTR02MaxIntertickGapMs ||
      g_str02_features.lookback_elapsed_ms>InpSTR02MaxFeatureHorizonMs)
     {
      g_str02_signal.reason="STR02_TICK_QUALITY_GATE";
      return;
     }
   double mid=(g_latest_tick.bid+g_latest_tick.ask)*0.5;
   if(g_str02_setup_direction==0)
     {
      int direction=(g_str02_features.displacement_ticks>0.0 ? 1 :
                     (g_str02_features.displacement_ticks<0.0 ? -1 : 0));
      if(direction==0 ||
         MathAbs(g_str02_features.displacement_ticks)<InpSTR02MinImpulseTicks ||
         g_str02_features.directional_persistence<InpSTR02MinDirectionalPersistence ||
         MathAbs(g_str02_features.velocity_ticks_per_second)<InpSTR02MinVelocityTicksPerSecond)
        {
         g_str02_signal.reason="STR02_WAITING_FOR_TICK_IMPULSE";
         return;
        }
      g_str02_setup_direction=direction;
      g_str02_impulse_extreme=mid;
      g_str02_pullback_extreme=mid;
      g_str02_setup_started_msc=g_latest_tick.time_msc;
      g_str02_pullback_seen=false;
      g_str02_signal.reason="STR02_IMPULSE_ARMED_WAITING_FOR_PULLBACK";
      return;
     }

   long setup_age=g_latest_tick.time_msc-g_str02_setup_started_msc;
   if(setup_age<0 || setup_age>InpSTR02SetupMaxAgeMilliseconds)
     {
      ResetSTR02TickSetup();
      g_str02_signal.reason="STR02_SETUP_EXPIRED";
      return;
     }

   double favourable=0.0,adverse=0.0;
   if(g_str02_setup_direction>0)
     {
      if(!g_str02_pullback_seen)
        {
         if(mid>g_str02_impulse_extreme)
            g_str02_impulse_extreme=mid;
         adverse=(g_str02_impulse_extreme-mid)/g_trade_tick_size;
         if(adverse>InpSTR02MaxPullbackTicks)
           {
            ResetSTR02TickSetup();
            g_str02_signal.reason="STR02_PULLBACK_TOO_DEEP";
            return;
           }
         if(adverse>=InpSTR02MinPullbackTicks)
           {
            g_str02_pullback_seen=true;
            g_str02_pullback_extreme=mid;
           }
         else
           {
            g_str02_signal.reason="STR02_WAITING_FOR_BULLISH_PULLBACK";
            return;
           }
        }
      if(mid<g_str02_pullback_extreme)
         g_str02_pullback_extreme=mid;
      adverse=(g_str02_impulse_extreme-g_str02_pullback_extreme)/g_trade_tick_size;
      favourable=(mid-g_str02_pullback_extreme)/g_trade_tick_size;
     }
   else
     {
      if(!g_str02_pullback_seen)
        {
         if(mid<g_str02_impulse_extreme)
            g_str02_impulse_extreme=mid;
         adverse=(mid-g_str02_impulse_extreme)/g_trade_tick_size;
         if(adverse>InpSTR02MaxPullbackTicks)
           {
            ResetSTR02TickSetup();
            g_str02_signal.reason="STR02_PULLBACK_TOO_DEEP";
            return;
           }
         if(adverse>=InpSTR02MinPullbackTicks)
           {
            g_str02_pullback_seen=true;
            g_str02_pullback_extreme=mid;
           }
         else
           {
            g_str02_signal.reason="STR02_WAITING_FOR_BEARISH_PULLBACK";
            return;
           }
        }
      if(mid>g_str02_pullback_extreme)
         g_str02_pullback_extreme=mid;
      adverse=(g_str02_pullback_extreme-g_str02_impulse_extreme)/g_trade_tick_size;
      favourable=(g_str02_pullback_extreme-mid)/g_trade_tick_size;
     }

   if(adverse>InpSTR02MaxPullbackTicks)
     {
      ResetSTR02TickSetup();
      g_str02_signal.reason="STR02_PULLBACK_TOO_DEEP";
      return;
     }
   if(favourable>=InpSTR02ResumeTicks)
     {
      g_str02_signal.active=true;
      g_str02_signal.direction=g_str02_setup_direction;
         g_str02_signal.signal_time=TimeTradeServer();
      g_str02_signal.source_tick_time_msc=g_latest_tick.time_msc;
      g_str02_signal.source_quote_sequence=g_quote_sequence;
      g_str02_signal.reason="STR02_TICK_PULLBACK_CONTINUATION_CANDIDATE";
      ResetSTR02TickSetup();
      return;
     }
   g_str02_signal.reason="STR02_WAITING_FOR_CONTINUATION_TICK";
  }

bool FindOwnedPosition(const string symbol,const ulong magic,
                       ulong &ticket,ulong &position_identifier,
                       ENUM_POSITION_TYPE &side,datetime &opened_at)
  {
   ticket=0;
   position_identifier=0;
   side=POSITION_TYPE_BUY;
   opened_at=0;
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong current=PositionGetTicket(i);
      if(current==0)
         return(false);
      if(PositionGetString(POSITION_SYMBOL)==symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==magic)
        {
         ticket=current;
         position_identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         side=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         opened_at=(datetime)PositionGetInteger(POSITION_TIME);
         return(true);
        }
     }
   return(false);
  }

bool RefreshInstanceRiskPolicy(void)
  {
   if(g_policy_update_required || InpApplyUpdatedRiskSettings ||
      InpResetRiskReferenceToCurrentEquity)
     {
      g_instance_policy_ready=false;
      return(false);
     }
   datetime now=TimeTradeServer();
   if(now<=0)
     {
      g_instance_policy_ready=false;
      return(false);
     }
   // This instance's FILE_COMMON policy read is rate-limited. The execution
   // governor still validates the exact per-instance policy at reservation time.
   if(g_last_policy_refresh_time>0 && now>=g_last_policy_refresh_time &&
      now-g_last_policy_refresh_time<5)
      return(g_instance_policy_ready);

   g_last_policy_refresh_time=now;
   g_instance_policy_ready=false;
   double reference_equity=g_policy.reference_equity;
   bool binding_exists=false,legacy_policy=false;
   string reason="";
   if(!g_governor.LoadBoundPolicyReferenceEquity(reference_equity,
                                                  binding_exists,
                                                  legacy_policy,reason))
     {
      SetTradingStatus("This chart's risk policy file is temporarily busy or unavailable: "+reason);
      return(false);
     }
   if(legacy_policy)
     {
      SetTradingStatus("This chart's saved risk policy is an older format. Rebind this chart's policy while its own entries are OFF and MT5 global Algo Trading is OFF.");
      return(false);
     }
   if(binding_exists &&
      MathAbs(reference_equity-g_policy.reference_equity)>0.0000001)
     {
      // Only this instance's saved equity reference is refreshed here.
      BuildRiskPolicy(reference_equity);
      PrintFormat("CHART INSTANCE POLICY SYNCHRONISED: instance=%s reference equity %.2f %s",
                  g_instance_id,g_policy.reference_equity,g_currency);
     }
   g_instance_policy_ready=true;
   if(StringFind(g_last_trading_status,"This chart's risk policy")==0 ||
      StringFind(g_last_trading_status,"saved risk policy")==0)
      SetTradingStatus("");
   return(true);
  }

void TryOpenStrategyTrade(const string strategy_id,const ulong magic,
                          const SStrategySignal &signal,const int cooldown_ms,
                          ulong &last_entry_local_ms,
                          SPendingTradeConfirmation &pending)
  {
   if(g_str01_reversal_exit_latched || g_str02_reversal_exit_latched)
     {
      SetTradingStatusThrottled("REVERSAL_EXIT_PENDING_"+_Symbol,
                                "New entries are paused while a confirmed tick-reversal exit awaits broker reconciliation.",
                                1000);
      return;
     }
   if(pending.active)
     {
      SetTradingStatusThrottled("FILL_CONFIRMATION_PENDING_"+strategy_id,
                                strategy_id+" entry is awaiting broker position confirmation; duplicate submission is blocked.",
                                30000);
      return;
     }
   if(InpClearPersistentEmergencyHalt || InpReconcileUnconfirmedSubmissions ||
      InpReconcileLegacyAccountSubmissions || InpClearLegacyAccountHalt ||
      g_maintenance_action_message!="")
     {
      SetTradingStatus(g_maintenance_action_message!="" ? g_maintenance_action_message :
                       "One-time maintenance is active for this chart. Disable its maintenance input before allowing entries.");
      return;
     }
   if(InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity || g_policy_update_required)
     {
      SetTradingStatus(g_policy_update_message!="" ? g_policy_update_message :
                       "This chart's policy maintenance is required while its entries are OFF and its own positions/orders are flat.");
      return;
     }
   if(!InpAllowDemoTrading)
      return; // This chart instance may be independently disabled.
   string permission_reason="";
   if(!TradingPermissionsReady(permission_reason))
     {
      SetTradingStatus(permission_reason);
      return;
     }
   if(!signal.active || (signal.direction!=1 && signal.direction!=-1))
      return;
   if(!InpBrokerCostsReviewed)
     {
      SetTradingStatusThrottled("BROKER_COSTS_NOT_REVIEWED_"+_Symbol,
                                "Broker costs for "+_Symbol+" have not been reviewed on this chart; entry is blocked.",
                                30000);
      return;
     }
   if(!g_instance_policy_ready)
     {
      SetTradingStatus("This chart's instance risk policy is not ready. New entries remain blocked.");
      return;
     }

   ulong monotonic_now=GetTickCount64();
   if(last_entry_local_ms>0 && monotonic_now>=last_entry_local_ms &&
      monotonic_now-last_entry_local_ms<(ulong)cooldown_ms)
      return;
   if(g_last_tick_callback_us==0 ||
      GetMicrosecondCount()<g_last_tick_callback_us ||
      (GetMicrosecondCount()-g_last_tick_callback_us)/1000>(ulong)InpMaxEntryQuoteAgeMs)
     {
      SetTradingStatusThrottled("ENTRY_TICK_TOO_OLD_"+strategy_id,
                                strategy_id+" entry blocked because the processed live tick batch exceeded this chart's quote-age limit.",
                                2000);
      return;
     }

   ulong existing_ticket=0,existing_position_id=0;
   ENUM_POSITION_TYPE existing_side=POSITION_TYPE_BUY;
   datetime existing_opened=0;
   if(FindOwnedPosition(_Symbol,magic,existing_ticket,existing_position_id,
                        existing_side,existing_opened))
      return; // One position per strategy and symbol.

   MqlTick tick=g_latest_tick;
   long signal_age_msc=tick.time_msc-signal.source_tick_time_msc;
   if(tick.time<=0 || tick.time_msc<=0 ||
      signal.source_tick_time_msc<=0 || signal.source_quote_sequence==0 ||
      signal.source_quote_sequence!=g_quote_sequence ||
      signal_age_msc<0 || signal_age_msc>InpMaxEntryQuoteAgeMs ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
     {
      SetTradingStatusThrottled("ENTRY_QUOTE_INVALID_"+strategy_id,
                                strategy_id+" entry blocked: the accepted live Bid/Ask snapshot is invalid or the tick signal became stale before submission.",
                                2000);
      return;
     }
   double spread_ticks=(tick.ask-tick.bid)/g_trade_tick_size;
   if(!MathIsValidNumber(spread_ticks) || spread_ticks>InpMaxSpreadTicks)
     {
      SetTradingStatusThrottled("ENTRY_SPREAD_GATE_"+strategy_id,
                                StringFormat("%s entry blocked: spread %.2f trade ticks exceeds this chart's %.2f-tick ceiling.",
                                             strategy_id,spread_ticks,InpMaxSpreadTicks),
                                2000);
      return;
     }

   // Apply the per-strategy attempt cooldown even when subsequent local or
   // account-risk checks deny the order; this avoids hammering the shared
   // reservation ledger on every incoming tick during a persistent denial.
   last_entry_local_ms=monotonic_now;

   datetime now=TimeTradeServer();
   if(now<=0)
      return;
   double stop_loss=0.0,take_profit=0.0;
   if(!BuildInitialStopPrice(tick,signal.direction,g_initial_stop_ticks,
                             stop_loss,take_profit))
     {
      PrintFormat("%s ENTRY BLOCKED: initial server-side stop could not be built from the current quote and broker stop level.",strategy_id);
      return;
     }

   double risk_budget=g_policy.reference_equity*InpRiskPerTradePercent/100.0;
   if(!MathIsValidNumber(risk_budget) || risk_budget<=0.0)
      return;

   double broker_min_lots=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double broker_max_lots=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double broker_volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(!MathIsValidNumber(broker_min_lots) || !MathIsValidNumber(broker_max_lots) ||
      !MathIsValidNumber(broker_volume_step) || broker_min_lots<=0.0 ||
      broker_max_lots<broker_min_lots || broker_volume_step<=0.0)
     {
      SetTradingStatus(strategy_id+" entry blocked: broker volume rules could not be read for "+_Symbol+".");
      return;
     }
   if(InpEntryVolumeLots<broker_min_lots-0.00000001 ||
      InpEntryVolumeLots>broker_max_lots+0.00000001)
     {
      SetTradingStatus(strategy_id+" entry blocked: requested "+DoubleToString(InpEntryVolumeLots,2)+
                       " lots are outside this symbol's broker range ("+
                       DoubleToString(broker_min_lots,2)+" to "+DoubleToString(broker_max_lots,2)+").");
      return;
     }
   double volume_steps=(InpEntryVolumeLots-broker_min_lots)/broker_volume_step;
   double rounded_volume=broker_min_lots+MathRound(volume_steps)*broker_volume_step;
   if(MathAbs(rounded_volume-InpEntryVolumeLots)>broker_volume_step*0.0001)
     {
      SetTradingStatus(strategy_id+" entry blocked: requested lot does not match the broker's "+
                       DoubleToString(broker_volume_step,4)+" lot step.");
      return;
     }

   ENUM_ORDER_TYPE requested_order_type=(signal.direction>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   double requested_entry=(signal.direction>0 ? tick.ask : tick.bid);
   double requested_loss=0.0;
   if(!OrderCalcProfit(requested_order_type,_Symbol,InpEntryVolumeLots,
                       requested_entry,stop_loss,requested_loss) ||
      !MathIsValidNumber(requested_loss) || requested_loss>=0.0)
     {
      SetTradingStatus(strategy_id+" entry blocked: MT5 could not calculate planned loss to the initial stop.");
      return;
     }
   double requested_total_risk=MathAbs(requested_loss)+
                               InpTradingCostReservePerLot*InpEntryVolumeLots;
   if(requested_total_risk>risk_budget+0.01)
     {
      SetTradingStatusThrottled("REQUESTED_LOT_RISK_"+strategy_id,
                                strategy_id+" entry blocked: requested "+DoubleToString(InpEntryVolumeLots,2)+
                                " lots would risk about "+DoubleToString(requested_total_risk,2)+" "+g_currency+
                                ", above this chart's per-trade allowance of "+DoubleToString(risk_budget,2)+
                                " "+g_currency+". Lot size is never silently reduced.",
                                30000);
      return;
     }

   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(!MathIsValidNumber(point) || point<=0.0)
      return;
   int max_spread_points=(int)MathCeil((InpMaxSpreadTicks*g_trade_tick_size)/point-1e-9);
   if(max_spread_points<1)
      max_spread_points=1;
   int max_quote_age_seconds=(int)MathMax(1.0,MathCeil((double)InpMaxEntryQuoteAgeMs/1000.0));

   STR1_TradeIntent intent;
   intent.strategy_id=strategy_id;
   intent.strategy_version="0.2.0";
   intent.intent_id=StringFormat("%s_%s_%I64d_%I64u",
                                 strategy_id,_Symbol,tick.time_msc,++g_intent_sequence);
   intent.symbol=_Symbol;
   intent.side=(signal.direction>0 ? STR1_SIDE_BUY : STR1_SIDE_SELL);
   intent.magic_number=magic;
   intent.requested_volume=InpEntryVolumeLots;
   intent.reference_bid=tick.bid;
   intent.reference_ask=tick.ask;
   intent.source_quote_time_msc=tick.time_msc;
   intent.stop_loss_price=stop_loss;
   intent.take_profit_price=0.0; // No fixed TP: initial SL plus server-side trailing stop.
   intent.max_risk_account_currency=risk_budget;
   intent.max_spread_points=max_spread_points;
   intent.max_quote_age_seconds=max_quote_age_seconds;
   intent.created_at=now;
   intent.expires_at=now+InpOrderIntentLifetimeSeconds;

   STR1_RiskDecision decision;
   string reason="";
   if(!g_governor.EvaluateAndReserve(intent,g_policy,decision,reason))
     {
      SetTradingStatus(strategy_id+" entry denied by account safety checks: "+reason);
      return;
     }

   STR1_ExecutionReport report;
   if(!g_adapter.SubmitMarketOnce(intent,g_policy,decision,g_governor,report,reason))
     {
      last_entry_local_ms=GetTickCount64();
      SetTradingStatus(strategy_id+" order was not confirmed; no automatic retry was made. "+reason);
      return;
     }

   last_entry_local_ms=GetTickCount64();
   pending.active=true;
   pending.strategy_id=strategy_id;
   pending.magic_number=magic;
   pending.direction=signal.direction;
   pending.stop_loss=stop_loss;
   pending.take_profit=0.0;
   pending.started_ms=GetTickCount64();
   pending.last_poll_ms=0;
   pending.intent=intent;
   pending.policy=g_policy;
   pending.decision=decision;
   PrintFormat("%s TICK ORDER ACCEPTED; NON-BLOCKING POSITION CONFIRMATION STARTED intent=%s timeout=%d sec SL=%.*f TP=NONE",
               strategy_id,intent.intent_id,InpPositionConfirmationTimeoutSeconds,_Digits,stop_loss);
  }

void CheckPendingTradeConfirmation(SPendingTradeConfirmation &pending)
  {
   if(!pending.active)
      return;

   ulong now_ms=GetTickCount64();
   if(pending.last_poll_ms>0 && now_ms>=pending.last_poll_ms &&
      now_ms-pending.last_poll_ms<100)
      return;
   pending.last_poll_ms=now_ms;

   ulong position_identifier=0;
   string reason="";
   if(g_adapter.ConfirmPositionVisible(pending.intent,pending.policy,
                                       pending.decision,g_governor,
                                       position_identifier,reason))
     {
      PrintFormat("%s POSITION CONFIRMED intent=%s symbol=%s side=%s magic=%I64u position_id=%I64u lots=%.2f server_SL=%.*f server_TP=%s",
                  pending.strategy_id,pending.intent.intent_id,_Symbol,
                  (pending.direction>0 ? "BUY" : "SELL"),
                  pending.magic_number,position_identifier,
                  pending.decision.approved_volume,
                  _Digits,pending.stop_loss,(pending.take_profit>0.0 ? "SET" : "NONE"));
      pending.active=false;
      SetTradingStatus("");
      return;
     }

   ulong timeout_ms=(ulong)InpPositionConfirmationTimeoutSeconds*1000;
   ulong elapsed_ms=(now_ms>=pending.started_ms ? now_ms-pending.started_ms : 0);
   if(reason=="POSITION_NOT_VISIBLE_YET" && elapsed_ms<timeout_ms)
      return;

   string state_reason="",halt_reason="";
   bool unknown_saved=g_governor.MarkUnknown(pending.intent.intent_id,
                                              state_reason,position_identifier);
   bool halt_saved=g_governor.EnableMasterKillSwitch(
                      "DUAL_EA_FILL_CONFIRMATION_NOT_COMPLETED",halt_reason);
   PrintFormat("%s FILL REQUIRES MANUAL RECONCILIATION intent=%s position_id=%I64u reason=%s unknown_saved=%s state_reason=%s halt_saved=%s halt_reason=%s",
               pending.strategy_id,pending.intent.intent_id,position_identifier,
               (reason!="" ? reason : "POSITION_CONFIRMATION_TIMEOUT"),
               (unknown_saved ? "true" : "false"),state_reason,
               (halt_saved ? "true" : "false"),halt_reason);
   pending.active=false;
   SetTradingStatus(pending.strategy_id+" fill is UNKNOWN and the account is HALTED. Inspect the actual MT5 position and server-side SL/TP; do not assume protection is attached or correct. Manually close if either protective level is missing or wrong; do not retry.");
  }

void CheckPendingTradeConfirmations(void)
  {
   CheckPendingTradeConfirmation(g_str01_pending_confirmation);
   CheckPendingTradeConfirmation(g_str02_pending_confirmation);
  }

void TryUpdateTrailingStop(const string strategy_id,const ulong magic,
                            ulong &last_attempt_ms,string &last_trailing_error)
  {
   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   if(!FindOwnedPosition(_Symbol,magic,ticket,position_identifier,side,opened_at))
      return;

   ulong monotonic_now=GetTickCount64();
   if(last_attempt_ms>0 && monotonic_now>=last_attempt_ms &&
      monotonic_now-last_attempt_ms<(ulong)InpTrailingMinModifyIntervalMs)
      return;
   if(!PositionSelectByTicket(ticket))
      return;

   // Trailing modifies an existing position only. It is deliberately allowed
   // while this chart's new-entry switch is OFF or its instance HALT is active, but still
   // requires the terminal, chart and broker to permit trade modifications.
   string permission_reason="";
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      permission_reason="TERMINAL_DISCONNECTED";
   else if(MQLInfoInteger(MQL_TESTER))
      permission_reason="STRATEGY_TESTER_NOT_ALLOWED";
   else if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
      permission_reason="TICKMILL_DEMO_ACCOUNT_REQUIRED";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      permission_reason="TERMINAL_ALGO_TRADING_DISABLED";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      permission_reason="CHART_EA_TRADE_PERMISSION_DISABLED";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
           !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      permission_reason="BROKER_ACCOUNT_TRADE_PERMISSION_DISABLED";
   if(permission_reason!="")
     {
      if(last_trailing_error!="TRAILING_PERMISSION_"+permission_reason)
        {
         last_trailing_error="TRAILING_PERMISSION_"+permission_reason;
         PrintFormat("%s TRAILING STOP NOT UPDATED ticket=%I64u reason=%s; the existing broker-side SL remains in force.",
                     strategy_id,ticket,permission_reason);
        }
      return;
     }

   MqlTick tick;
   ZeroMemory(tick);
   if(!SymbolInfoTick(_Symbol,tick) ||
      tick.time<=0 || tick.time_msc<=0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
      return;
   datetime server_now=TimeTradeServer();
   // TimeTradeServer is only second-resolution. Do not compare it directly
   // with tick.time_msc (that would appear negative for fresh sub-second ticks).
   long quote_age_seconds=(long)server_now-(long)tick.time;
   if(server_now<=0 || quote_age_seconds<0 || quote_age_seconds>1)
      return;

   if(!PositionSelectByTicket(ticket) ||
      PositionGetString(POSITION_SYMBOL)!=_Symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=magic ||
      (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=position_identifier)
      return;

   double open_price=PositionGetDouble(POSITION_PRICE_OPEN);
   double current_sl=PositionGetDouble(POSITION_SL);
   double current_tp=PositionGetDouble(POSITION_TP);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freeze_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   if(!MathIsValidNumber(open_price) || !MathIsValidNumber(current_sl) ||
      !MathIsValidNumber(current_tp) || tick_size<=0.0 || point<=0.0 ||
      current_sl<=0.0)
     {
      if(last_trailing_error!="INITIAL_SERVER_STOP_MISSING_OR_METADATA_INVALID")
        {
         last_trailing_error="INITIAL_SERVER_STOP_MISSING_OR_METADATA_INVALID";
         PrintFormat("%s TRAILING STOP BLOCKED: position must retain a valid initial server-side SL; ticket=%I64u",
                     strategy_id,ticket);
        }
      return;
     }

   double profit_ticks=0.0;
   double proposed_sl=0.0;
   double minimum_distance=((double)MathMax(stops_level,freeze_level)+1.0)*point;
   if(side==POSITION_TYPE_BUY)
     {
      profit_ticks=(tick.bid-open_price)/tick_size;
      if(profit_ticks<InpTrailingActivationTicks)
         return;
      double desired=tick.bid-InpTrailingDistanceTicks*tick_size;
      double broker_limit=tick.bid-minimum_distance;
      proposed_sl=RoundDownToTick(MathMin(desired,broker_limit),tick_size,digits);
      if(proposed_sl<=open_price ||
         proposed_sl<=current_sl+InpTrailingStepTicks*tick_size-1e-9 ||
         proposed_sl>=tick.bid-minimum_distance+tick_size*0.1)
         return;
     }
   else
     {
      profit_ticks=(open_price-tick.ask)/tick_size;
      if(profit_ticks<InpTrailingActivationTicks)
         return;
      double desired=tick.ask+InpTrailingDistanceTicks*tick_size;
      double broker_limit=tick.ask+minimum_distance;
      proposed_sl=RoundUpToTick(MathMax(desired,broker_limit),tick_size,digits);
      if(proposed_sl>=open_price ||
         proposed_sl>=current_sl-InpTrailingStepTicks*tick_size+1e-9 ||
         proposed_sl<=tick.ask+minimum_distance-tick_size*0.1)
         return;
     }

   // Never widen/remove an existing SL or add a fixed TP. The broker validates
   // stop/freeze rules; the returned position is read back before declaring OK.
   MqlTradeRequest request;
   MqlTradeResult result;
   ZeroMemory(request);
   ZeroMemory(result);
   request.action=TRADE_ACTION_SLTP;
   request.position=ticket;
   request.symbol=_Symbol;
   request.magic=magic;
   request.sl=proposed_sl;
   request.tp=current_tp;

   last_attempt_ms=monotonic_now;
   ResetLastError();
   bool sent=OrderSend(request,result);
   int send_error=GetLastError();
   if(!sent || result.retcode!=TRADE_RETCODE_DONE)
     {
      string error_code="TRAILING_MODIFY_REJECTED_"+(string)result.retcode+"_ERR_"+(string)send_error;
      if(error_code!=last_trailing_error)
        {
         last_trailing_error=error_code;
         PrintFormat("%s TRAILING STOP MODIFY NOT CONFIRMED ticket=%I64u current_sl=%.*f requested_sl=%.*f retcode=%u error=%d comment=%s",
                     strategy_id,ticket,_Digits,current_sl,_Digits,proposed_sl,
                     result.retcode,send_error,result.comment);
        }
      return;
     }

   if(!PositionSelectByTicket(ticket))
     {
      PrintFormat("%s TRAILING MODIFY SENT BUT POSITION COULD NOT BE RESELECTED ticket=%I64u; inspect the terminal position and server SL.",
                  strategy_id,ticket);
      return;
     }
   double verified_sl=PositionGetDouble(POSITION_SL);
   double verified_tp=PositionGetDouble(POSITION_TP);
   if(MathAbs(verified_sl-proposed_sl)>tick_size*0.51 ||
      MathAbs(verified_tp-current_tp)>tick_size*0.51)
     {
      PrintFormat("%s TRAILING MODIFY NOT VERIFIED ticket=%I64u requested_sl=%.*f actual_sl=%.*f requested_tp=%.*f actual_tp=%.*f",
                  strategy_id,ticket,_Digits,proposed_sl,_Digits,verified_sl,
                  _Digits,current_tp,_Digits,verified_tp);
      return;
     }
   last_trailing_error="";
   PrintFormat("%s TRAILING STOP UPDATED ticket=%I64u side=%s profit_ticks=%.2f old_sl=%.*f new_sl=%.*f tp=%.*f",
               strategy_id,ticket,(side==POSITION_TYPE_BUY ? "BUY" : "SELL"),
               profit_ticks,_Digits,current_sl,_Digits,verified_sl,_Digits,verified_tp);
  }

void UpdateTrailingStopsForChart(void)
  {
   // These calls intentionally do not require a VISIBLE ledger state. An
   // identified UNKNOWN fill is still eligible for risk-reducing stop tightening.
   TryUpdateTrailingStop("STR1",g_str01_magic_number,g_last_str01_trail_attempt_ms,
                         g_str01_trailing_error);
   TryUpdateTrailingStop("STR2",g_str02_magic_number,g_last_str02_trail_attempt_ms,
                         g_str02_trailing_error);
  }

bool IsAdverseTickReversal(const int position_direction,const SFeatureSnapshot &features,
                           string &reason)
  {
   reason="";
   if(position_direction!=1 && position_direction!=-1)
     {
      reason="INVALID_POSITION_DIRECTION";
      return(false);
     }
   if(!features.valid || features.latest_time_msc<=0 ||
      features.latest_time_msc!=g_latest_tick.time_msc ||
      features.lookback_elapsed_ms<=0 ||
      features.lookback_elapsed_ms>InpReversalExitMaxFeatureHorizonMs)
     {
      reason="REVERSAL_FEATURES_INVALID_OR_STALE";
      return(false);
     }
   if(features.spread_ticks>InpReversalExitMaxSpreadTicks ||
      features.max_intertick_gap_ms>InpReversalExitMaxIntertickGapMs)
     {
      reason="REVERSAL_TICK_QUALITY_GATE";
      return(false);
     }
   double adverse_displacement_ticks=-(double)position_direction*features.displacement_ticks;
   double adverse_velocity_ticks_per_second=-(double)position_direction*features.velocity_ticks_per_second;
   if(!MathIsValidNumber(adverse_displacement_ticks) ||
      !MathIsValidNumber(adverse_velocity_ticks_per_second) ||
      !MathIsValidNumber(features.directional_persistence))
     {
      reason="REVERSAL_FEATURE_VALUE_INVALID";
      return(false);
     }
   if(adverse_displacement_ticks<InpReversalExitMinAdverseDisplacementTicks ||
      adverse_velocity_ticks_per_second<InpReversalExitMinAdverseVelocityTicksPerSecond ||
      features.directional_persistence<InpReversalExitMinDirectionalPersistence)
     {
      reason="REVERSAL_CONFIRMATION_THRESHOLDS_NOT_MET";
      return(false);
     }
   reason=StringFormat("ADVERSE_TICK_DISPLACEMENT=%.2f; ADVERSE_VELOCITY=%.2f ticks/sec; PERSISTENCE=%.2f",
                       adverse_displacement_ticks,adverse_velocity_ticks_per_second,
                       features.directional_persistence);
   return(true);
  }

void UpdateTickReversalExitSignals(void)
  {
   if(!InpEnableReversalExit)
      return;
   if(g_last_tick_callback_us==0 || GetMicrosecondCount()<g_last_tick_callback_us ||
      (GetMicrosecondCount()-g_last_tick_callback_us)/1000>(ulong)InpMaxEntryQuoteAgeMs)
      return;
   SFeatureSnapshot reversal_features;
   if(!g_feature_engine.Calculate(g_tick_buffer,InpReversalExitLookbackChanges,
                                  g_trade_tick_size,reversal_features))
      return;

   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   bool has_str1=FindOwnedPosition(_Symbol,g_str01_magic_number,ticket,position_identifier,side,opened_at);
   if(has_str1 && !g_str01_reversal_exit_latched)
     {
      string reason="";
      int direction=(side==POSITION_TYPE_BUY ? 1 : -1);
      if(IsAdverseTickReversal(direction,reversal_features,reason))
        {
         g_str01_reversal_exit_latched=true;
         g_str01_reversal_exit_reason=reason;
         PrintFormat("STR1 TICK REVERSAL CONFIRMED ticket=%I64u side=%s details=%s; durable reservation validation is required before the close request.",
                     ticket,(direction>0 ? "BUY" : "SELL"),reason);
        }
     }

   ticket=0; position_identifier=0; opened_at=0;
   bool has_str2=FindOwnedPosition(_Symbol,g_str02_magic_number,ticket,position_identifier,side,opened_at);
   if(has_str2 && !g_str02_reversal_exit_latched)
     {
      string reason="";
      int direction=(side==POSITION_TYPE_BUY ? 1 : -1);
      if(IsAdverseTickReversal(direction,reversal_features,reason))
        {
         g_str02_reversal_exit_latched=true;
         g_str02_reversal_exit_reason=reason;
         PrintFormat("STR2 TICK REVERSAL CONFIRMED ticket=%I64u side=%s details=%s; durable reservation validation is required before the close request.",
                     ticket,(direction>0 ? "BUY" : "SELL"),reason);
        }
     }
  }

void ManageStrategyPosition(const string strategy_id,const ulong magic,
                            const SStrategySignal &signal,const int max_hold_seconds,
                            const int max_quote_age_seconds,
                            ulong &last_reservation_check_ms,string &last_manager_error,
                            SPendingTradeConfirmation &pending,const bool force_exit_check)
  {
   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   bool has_position=FindOwnedPosition(_Symbol,magic,ticket,position_identifier,side,opened_at);
   datetime now=TimeTradeServer();
   if(now<=0)
      return;
   ulong monotonic_now=GetTickCount64();
   if(last_reservation_check_ms>0 && monotonic_now>=last_reservation_check_ms)
     {
      ulong minimum_interval_ms=(force_exit_check ? (ulong)InpReversalExitRetryIntervalMs :
                                 (has_position ? (ulong)1000 : (ulong)5000));
      if(monotonic_now-last_reservation_check_ms<minimum_interval_ms)
         return; // Fast bounded checks after reversal; normal ledger polling remains throttled.
     }
   last_reservation_check_ms=monotonic_now;

   STR1_Reservation reservation;
   string reason="";
   bool has_reservation=g_governor.FindActiveReservationForPosition(_Symbol,magic,
                                                                     reservation,reason);
   if(!has_reservation && reason!="")
     {
      if(!has_position)
        {
         if(last_manager_error!=reason)
            PrintFormat("%s RESERVATION RECONCILIATION DEFERRED (no owned position): %s",
                        strategy_id,reason);
         last_manager_error=reason;
         return;
        }
      if(last_manager_error!=reason)
         PrintFormat("%s POSITION MANAGEMENT PAUSED: this chart's reservation ledger unavailable: %s",
                     strategy_id,reason);
      last_manager_error=reason;
      SetTradingStatus(strategy_id+" position safety check paused; broker-side SL/TP remain untouched. "+reason);
      return;
     }

   if(last_manager_error!="" && !has_position &&
      StringFind(g_last_trading_status,strategy_id+" position safety check paused")==0)
      SetTradingStatus("");

   if(!has_position)
     {
      if(has_reservation && reservation.position_identifier==0 &&
         (reservation.state==STR1_RESERVATION_SUBMITTED ||
          reservation.state==STR1_RESERVATION_UNKNOWN))
        {
         // A request awaiting its configured asynchronous confirmation is not
         // an orphan. Only a durable reservation with no in-memory pending
         // confirmation (e.g. after terminal restart) raises the account HALT.
         if(pending.active && pending.intent.intent_id==reservation.intent_id)
            return;
         string unconfirmed="This strategy has a SUBMITTED/UNKNOWN reservation without a broker position ID. This chart instance is halted; review broker history and reconcile this instance before allowing new entries.";
         if(last_manager_error!=unconfirmed)
           {
            PrintFormat("%s UNCONFIRMED SUBMISSION REQUIRES THIS CHART'S HALT AND RECONCILIATION intent=%s state=%d",
                        strategy_id,reservation.intent_id,(int)reservation.state);
            string halt_reason="";
            bool halt_set=g_governor.EnableMasterKillSwitch(
                             "UNCONFIRMED_SUBMISSION_REQUIRES_OPERATOR_REVIEW",halt_reason);
            PrintFormat("%s ORPHAN SUBMISSION INSTANCE HALT: persisted=%s reason=%s",
                        strategy_id,(halt_set ? "YES" : "NO"),halt_reason);
            if(halt_set)
               last_manager_error=unconfirmed;
           }
         SetTradingStatusThrottled("UNCONFIRMED_SUBMISSION_"+strategy_id,
                                   strategy_id+": "+unconfirmed,30000);
         return;
        }
      last_manager_error="";
      if(!has_reservation)
        {
         // Flat with no remaining reservation: the close lifecycle is reconciled.
         if(strategy_id=="STR1")
           {
            g_str01_reversal_exit_latched=false;
            g_str01_reversal_exit_reason="";
           }
         else
           {
            g_str02_reversal_exit_latched=false;
            g_str02_reversal_exit_reason="";
           }
        }
      if(has_reservation && reservation.position_identifier>0 &&
         (reservation.state==STR1_RESERVATION_VISIBLE ||
          reservation.state==STR1_RESERVATION_CLOSING ||
          reservation.state==STR1_RESERVATION_UNKNOWN))
        {
         string release_reason="";
         if(g_adapter.ReleaseAfterFlatHistory(reservation.intent_id,
                                              reservation.position_identifier,
                                              g_governor,release_reason))
           {
            PrintFormat("%s FLAT HISTORY RECONCILED intent=%s",
                        strategy_id,reservation.intent_id);
            // Keep new entries paused until the durable reservation is released.
            if(strategy_id=="STR1")
              {
               g_str01_reversal_exit_latched=false;
               g_str01_reversal_exit_reason="";
              }
            else
              {
               g_str02_reversal_exit_latched=false;
               g_str02_reversal_exit_reason="";
              }
           }
         else if(release_reason!="")
            PrintFormat("%s FLAT HISTORY PENDING intent=%s reason=%s",
                        strategy_id,reservation.intent_id,release_reason);
        }
      return;
     }

   last_manager_error="";
   if(!has_reservation || reservation.position_identifier==0 ||
      reservation.position_identifier!=position_identifier)
     {
      PrintFormat("%s OWNED POSITION HAS NO MATCHING DURABLE RESERVATION symbol=%s magic=%I64u. Keep server SL/TP; investigate manually.",
                  strategy_id,_Symbol,magic);
      return;
     }

   if(reservation.state==STR1_RESERVATION_CLOSING)
      return; // Never send a second close while the first outcome is unresolved.
   if(reservation.state!=STR1_RESERVATION_VISIBLE)
      return; // SUBMITTED/UNKNOWN states require reconciliation, not a new action.

   bool time_exit=(opened_at>0 && now>opened_at &&
                   now-opened_at>(long)max_hold_seconds);
   bool opposite_signal_exit=(signal.active &&
                              ((side==POSITION_TYPE_BUY && signal.direction<0) ||
                               (side==POSITION_TYPE_SELL && signal.direction>0)));
   bool tick_reversal_exit=(strategy_id=="STR1" ? g_str01_reversal_exit_latched :
                            g_str02_reversal_exit_latched);
   if(!time_exit && !opposite_signal_exit && !tick_reversal_exit)
      return;

   STR1_ExecutionReport report;
   string close_reason="";
   if(g_adapter.CloseOwnedPositionOnce(reservation.intent_id,g_policy,_Symbol,magic,
                                       ticket,(ulong)InpMaxEntryDeviationPoints,
                                       max_quote_age_seconds,
                                       g_governor,report,close_reason))
      PrintFormat("%s EXIT REQUEST ACCEPTED intent=%s ticket=%I64u reason=%s",
                  strategy_id,reservation.intent_id,ticket,
                  (time_exit ? "MAX_HOLD" :
                   (tick_reversal_exit ? "TICK_REVERSAL_CONFIRMED" : "OPPOSITE_SIGNAL")));
   else
      PrintFormat("%s EXIT NOT CONFIRMED intent=%s state=%d reason=%s",
                  strategy_id,reservation.intent_id,(int)report.state,close_reason);
  }

void ManageAllStrategyPositions(void)
  {
   int max_quote_age_seconds=(int)MathMax(1.0,MathCeil((double)InpMaxEntryQuoteAgeMs/1000.0));
   ManageStrategyPosition("STR1",g_str01_magic_number,g_str01_signal,
                          InpMaxHoldSeconds,max_quote_age_seconds,
                          g_last_str01_reservation_check_ms,g_str01_last_manager_error,
                          g_str01_pending_confirmation,g_str01_reversal_exit_latched);
   ManageStrategyPosition("STR2",g_str02_magic_number,g_str02_signal,
                          InpMaxHoldSeconds,max_quote_age_seconds,
                          g_last_str02_reservation_check_ms,g_str02_last_manager_error,
                          g_str02_pending_confirmation,g_str02_reversal_exit_latched);
  }

int OnInit(void)
  {
   g_policy_update_required=false;
   g_policy_update_message="";
   g_maintenance_action_message="";
   g_status_throttle_key="";
   g_status_throttle_last_ms=0;
   ZeroMemory(g_str01_pending_confirmation);
   ZeroMemory(g_str02_pending_confirmation);
   string input_error="";
   if(!ValidInputs(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!IsSupportedSymbol(_Symbol))
     {
      PrintFormat("DUAL EA INIT FAILED: chart symbol '%s' is not supported. Use the exact Tickmill Market Watch EURUSD or XAUUSD symbol.",
                  _Symbol);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!ResolveInitialStopTicks(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(MQLInfoInteger(MQL_TESTER))
     {
      Print("DUAL EA INIT FAILED: this first build is for a connected Tickmill DEMO terminal, not Strategy Tester.");
      return(INIT_FAILED);
     }

   g_company=AccountInfoString(ACCOUNT_COMPANY);
   g_server=AccountInfoString(ACCOUNT_SERVER);
   g_currency=AccountInfoString(ACCOUNT_CURRENCY);
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
      StringFind(g_company,"Tickmill")<0 || g_server!="Tickmill-Demo")
     {
      PrintFormat("DUAL EA INIT FAILED: Tickmill-Demo account required. company=%s server=%s mode=%d",
                  g_company,g_server,(int)AccountInfoInteger(ACCOUNT_TRADE_MODE));
      return(INIT_FAILED);
     }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("DUAL EA INIT FAILED: a hedging account is required so STR-01 and STR-02 can own separate positions on the same symbol.");
      return(INIT_FAILED);
     }
   if(!ResolveChartInstanceIdentity(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_PARAMETERS_INCORRECT);
     }
   // Acquire the exclusive instance lease before touching any persistent
   // ledger, policy, legacy migration or HALT state. A duplicate identity
   // must not mutate the state owned by the already-running chart.
   if(!AcquireChartInstanceLease(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_FAILED);
     }
   ResetLastError();
   if(!SymbolSelect(_Symbol,true))
     {
      PrintFormat("DUAL EA INIT FAILED: could not select chart symbol %s in Market Watch, error=%d",
                  _Symbol,GetLastError());
      return(INIT_FAILED);
     }

   g_trade_tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(!MathIsValidNumber(g_trade_tick_size) || g_trade_tick_size<=0.0)
     {
      Print("DUAL EA INIT FAILED: broker trade tick size is unavailable.");
      return(INIT_FAILED);
     }

   // Report the exact per-symbol execution contract before any signal exists.
   // This makes a broker-mode incompatibility visible at attach time instead
   // of leaving the owner to wait for a candidate before seeing the blocker.
   long symbol_execution_mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE);
   long symbol_filling_modes=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   bool market_execution=(symbol_execution_mode==SYMBOL_TRADE_EXECUTION_MARKET);
   bool fok_available=((symbol_filling_modes & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK);
   bool ioc_available=((symbol_filling_modes & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC);
   ENUM_ORDER_TYPE_FILLING selected_fill_mode=ORDER_FILLING_FOK;
   bool pre_fill_deviation_enforced=false;
   string preflight_reason="";
   bool entry_execution_compatible=g_adapter.GetSupportedFillMode(
      _Symbol,selected_fill_mode,pre_fill_deviation_enforced,preflight_reason);
   string selected_fill_name=(entry_execution_compatible ?
                             (selected_fill_mode==ORDER_FILLING_IOC ? "IOC" : "FOK") :
                             "UNSUPPORTED");
   PrintFormat("BROKER SYMBOL PREFLIGHT: symbol=%s execution_mode=%d filling_modes=%d FOK_available=%s IOC_available=%s selected_fill=%s pre_fill_deviation_enforced=%s post_fill_deviation_guard=YES entry_compatible=%s",
               _Symbol,(int)symbol_execution_mode,(int)symbol_filling_modes,
               (fok_available ? "YES" : "NO"),
               (ioc_available ? "YES" : "NO"),
               selected_fill_name,
               (pre_fill_deviation_enforced ? "YES" : "NO"),
               (entry_execution_compatible ? "YES" : "NO"));
   if(market_execution && entry_execution_compatible &&
      selected_fill_mode==ORDER_FILLING_IOC)
      Print("BROKER SYMBOL EXECUTION NOTE: Market Execution uses broker-supported IOC because FOK is unavailable. IOC may partially fill; a partial entry or close remains UNKNOWN, latches this chart instance's HALT and requires operator reconciliation for this instance. No automatic retry or silent resizing is performed. Verify the server-side initial SL; no fixed TP is sent.");
   else if(market_execution && entry_execution_compatible)
      Print("BROKER SYMBOL EXECUTION NOTE: Market Execution uses broker-supported FOK. The broker chooses the fill price; this chart's entry-deviation guard is checked after execution and is not a guaranteed pre-fill cap. Any post-fill price/risk breach triggers persistent HALT and manual reconciliation; the server-side initial SL must be present.");
   else if(!entry_execution_compatible)
      PrintFormat("BROKER SYMBOL ENTRY BLOCK: %s",preflight_reason);

   if(!g_tick_buffer.Init(InpTickBufferCapacity))
     {
      PrintFormat("DUAL EA INIT FAILED: could not allocate the requested tick buffer (%d points).",
                  InpTickBufferCapacity);
      return(INIT_FAILED);
     }
   g_tick_cursor.Init(InpCursorGroupLimit);
   if(ArrayResize(g_tick_copy,0)!=0)
     {
      Print("DUAL EA INIT FAILED: tick-history batch array could not be reset.");
      return(INIT_FAILED);
     }
   ZeroMemory(g_latest_tick);
   ResetSTR02TickSetup();

   string reason="";
   if(InpReconcileLegacyAccountSubmissions || InpClearLegacyAccountHalt)
     {
      if(InpAllowDemoTrading || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        {
         Print("LEGACY MIGRATION BLOCKED: turn OFF this chart's Allow DEMO Trading and the MT5 global Algo Trading button before running legacy account reconciliation.");
         return(INIT_FAILED);
        }
      string legacy_reason="";
      if(!g_legacy_governor.Init(legacy_reason))
        {
         PrintFormat("LEGACY MIGRATION FAILED: old account ledger could not be opened: %s",legacy_reason);
         return(INIT_FAILED);
        }
      if(InpReconcileLegacyAccountSubmissions)
        {
         string old_str01_reason="",old_str02_reason="";
         bool old_str01_ok=g_legacy_governor.ReconcileUnconfirmedSubmission(
                              _Symbol,8600101,
                              "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                              InpUnconfirmedSubmissionGraceSeconds,old_str01_reason);
         bool old_str02_ok=g_legacy_governor.ReconcileUnconfirmedSubmission(
                              _Symbol,8600201,
                              "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                              InpUnconfirmedSubmissionGraceSeconds,old_str02_reason);
         PrintFormat("LEGACY RESERVATION MIGRATION: symbol=%s STR-01=%s (%s); STR-02=%s (%s)",
                     _Symbol,(old_str01_ok?"ACTION_COMPLETE":"NOT_RESOLVED"),old_str01_reason,
                     (old_str02_ok?"ACTION_COMPLETE":"NOT_RESOLVED"),old_str02_reason);
         g_maintenance_action_message="Legacy reservations were checked for "+_Symbol+
                                      ". Review both Experts results; visible positions or uncertain fills remain blocked until history is reconciled. Disable this migration input before continuing.";
        }
      if(InpClearLegacyAccountHalt)
        {
         string clear_legacy_reason="";
         if(g_legacy_governor.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",
                                                    clear_legacy_reason))
            g_maintenance_action_message="Legacy account-wide HALT cleared after the old ledger and broker account passed the legacy clear checks. Disable this migration input, then reattach.";
         else
            g_maintenance_action_message="Legacy account-wide HALT was NOT cleared: "+clear_legacy_reason;
         PrintFormat("LEGACY HALT MIGRATION: %s",g_maintenance_action_message);
        }
     }

   if(!g_governor.Init(g_instance_id,g_str01_magic_number,g_str02_magic_number,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: chart-instance risk ledger unavailable: %s",reason);
      return(INIT_FAILED);
     }
   if(!g_governor.CheckLegacySharedState(reason))
     {
      PrintFormat("DUAL EA INIT FAILED: legacy account-wide TickScalper state still needs reconciliation before this independent chart can start: %s. Do not delete the old ledger or force-clear HALT.",
                  reason);
      return(INIT_FAILED);
     }

   if(InpReconcileUnconfirmedSubmissions)
     {
      bool ea_master_enabled=InpAllowDemoTrading;
      bool terminal_algo_enabled=(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
      bool chart_algo_permission=(bool)MQLInfoInteger(MQL_TRADE_ALLOWED);
      if(ea_master_enabled || terminal_algo_enabled)
         g_maintenance_action_message=StringFormat(
            "Unconfirmed submission recovery NOT run. EA Inputs > Allow DEMO Trading=%s; MT5 main-toolbar Algo Trading=%s; this chart's EA trade permission=%s. Set the first two to OFF, then reinitialise this chart.",
            (ea_master_enabled ? "ON" : "OFF"),
            (terminal_algo_enabled ? "ON" : "OFF"),
            (chart_algo_permission ? "ON" : "OFF"));
      else
        {
         string str01_reason="",str02_reason="";
         bool str01_ok=g_governor.ReconcileUnconfirmedSubmission(
                          _Symbol,g_str01_magic_number,
                          "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                          InpUnconfirmedSubmissionGraceSeconds,str01_reason);
         bool str02_ok=g_governor.ReconcileUnconfirmedSubmission(
                          _Symbol,g_str02_magic_number,
                          "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                          InpUnconfirmedSubmissionGraceSeconds,str02_reason);
         PrintFormat("UNCONFIRMED SUBMISSION RECONCILIATION: symbol=%s STR1=%s (%s); STR2=%s (%s)",
                     _Symbol,(str01_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),str01_reason,
                     (str02_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),str02_reason);
         g_maintenance_action_message="This chart's submission reconciliation was attempted for "+_Symbol+
                                      ". Read both strategy results. Any located position/deal remains reserved until flat history is proven. Turn OFF Reconcile Unconfirmed Submissions and reinitialise.";
        }
     }

   if(InpClearPersistentEmergencyHalt)
     {
      bool ea_master_enabled=InpAllowDemoTrading;
      bool terminal_algo_enabled=(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
      bool chart_algo_permission=(bool)MQLInfoInteger(MQL_TRADE_ALLOWED);
      if(ea_master_enabled || terminal_algo_enabled)
         g_maintenance_action_message=StringFormat(
            "Emergency HALT NOT cleared. EA Inputs > Allow DEMO Trading=%s; MT5 main-toolbar Algo Trading=%s; this chart's EA trade permission=%s. Set the first two to OFF, then reinitialise this chart. The separate EA Properties > Allow Algo Trading checkbox is not the EA Inputs master switch.",
            (ea_master_enabled ? "ON" : "OFF"),
            (terminal_algo_enabled ? "ON" : "OFF"),
            (chart_algo_permission ? "ON" : "OFF"));
      else if(!g_governor.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",reason))
         g_maintenance_action_message="This chart's emergency HALT was NOT cleared: "+reason+
                                      ". Resolve this instance's cause and reconcile its positions, orders and reservations first.";
      else
         g_maintenance_action_message="This chart's emergency HALT cleared. Turn OFF Clear Persistent Emergency Halt and reinitialise this chart before enabling its entries.";
      PrintFormat("EMERGENCY HALT MAINTENANCE: %s",g_maintenance_action_message);
     }

   double reference_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   bool policy_binding_exists=false,legacy_policy=false;
   if(!g_governor.LoadBoundPolicyReferenceEquity(reference_equity,
                                                  policy_binding_exists,
                                                  legacy_policy,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: saved risk policy could not be read: %s",reason);
      return(INIT_FAILED);
     }
   // Keep the current saved equity reference when only the risk settings change.
   // Reset it only when the separate one-time reference checkbox is selected.
   if(!InpResetRiskReferenceToCurrentEquity && !policy_binding_exists)
      reference_equity=AccountInfoDouble(ACCOUNT_BALANCE);
   double previously_bound_reference_equity=reference_equity;
   if(InpResetRiskReferenceToCurrentEquity)
      reference_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(!MathIsValidNumber(reference_equity) || reference_equity<=0.0)
     {
      Print("DUAL EA INIT FAILED: reference equity is unavailable.");
      return(INIT_FAILED);
     }
   BuildRiskPolicy(reference_equity);
   if(legacy_policy && !InpResetRiskReferenceToCurrentEquity)
      Print("RISK POLICY UPDATE REQUIRED: the saved policy is an older format. Rebind once while flat before enabling new entries.");
   if(legacy_policy && !InpApplyUpdatedRiskSettings &&
      !InpResetRiskReferenceToCurrentEquity)
     {
      g_policy_update_required=true;
      g_policy_update_message="This chart's saved risk policy uses an older format. Apply this chart's updated policy while its own positions/orders are flat and entries are OFF.";
     }
   bool risk_policy_rebound=false;
   if(InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity)
     {
      if(InpAllowDemoTrading || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        {
         g_policy_update_required=true;
         g_policy_update_message="Account policy was NOT applied. Turn OFF this chart's Allow DEMO Trading and the MT5 global Algo Trading button first.";
         if(InpResetRiskReferenceToCurrentEquity)
            BuildRiskPolicy(previously_bound_reference_equity);
        }
      else if(!g_governor.RebindAccountRiskPolicy(g_policy,
                                                   "REBIND_STR1_ACCOUNT_RISK_POLICY",reason))
        {
         g_policy_update_required=true;
         g_policy_update_message="This chart's risk settings were NOT applied: "+reason+
                                 ". This chart must have no owned pending orders, positions or active reservations.";
         if(InpResetRiskReferenceToCurrentEquity)
            BuildRiskPolicy(previously_bound_reference_equity);
        }
      else
        {
         risk_policy_rebound=true;
         g_policy_update_message="This chart's policy applied. Turn OFF the one-time maintenance checkbox and reinitialise this chart before enabling entries.";
         PrintFormat("CHART INSTANCE POLICY APPLIED: instance=%s equity reference=%.2f %s; daily stop=%.2f%%; max total risk=%.2f%%; margin budget=%.2f%%; cost reserve=%.2f %s/lot.",
                     g_instance_id,g_policy.reference_equity,g_currency,
                     InpInstanceDailyLossLimitPercent,InpTotalOpenRiskPercent,
                     InpMaxMarginUsePercent,InpTradingCostReservePerLot,g_currency);
        }
     }

   g_instance_policy_ready=(!legacy_policy && !g_policy_update_required) || risk_policy_rebound;
   if(!InpApplyUpdatedRiskSettings && !InpResetRiskReferenceToCurrentEquity &&
      policy_binding_exists && !legacy_policy)
     {
      if(!g_governor.CheckAccountRiskPolicyBinding(g_policy,reason))
        {
         g_policy_update_required=true;
         g_instance_policy_ready=false;
         g_policy_update_message="This chart's risk settings differ from its saved policy binding. Apply this chart's policy while this instance's positions/orders are flat and entries are OFF.";
         if(reason!="")
            PrintFormat("CHART INSTANCE POLICY UPDATE REQUIRED: %s (%s)",g_policy_update_message,reason);
        }
     }
   if(!g_governor.GetLastStrategyIntentTime(_Symbol,"STR1",g_str01_magic_number,
                                           g_last_str01_entry,reason) ||
      !g_governor.GetLastStrategyIntentTime(_Symbol,"STR2",g_str02_magic_number,
                                           g_last_str02_entry,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: prior strategy cooldown state could not be read: %s",reason);
      return(INIT_FAILED);
     }
   datetime server_now=TimeTradeServer();
   ulong monotonic_now=GetTickCount64();
   if(server_now>0 && g_last_str01_entry>0 && server_now>=g_last_str01_entry)
     {
      ulong elapsed=(ulong)(server_now-g_last_str01_entry)*1000;
      if(elapsed<(ulong)InpSTR01CooldownMilliseconds)
         g_last_str01_entry_local_ms=monotonic_now-elapsed;
     }
   if(server_now>0 && g_last_str02_entry>0 && server_now>=g_last_str02_entry)
     {
      ulong elapsed=(ulong)(server_now-g_last_str02_entry)*1000;
      if(elapsed<(ulong)InpSTR02CooldownMilliseconds)
         g_last_str02_entry_local_ms=monotonic_now-elapsed;
     }

   ClearStrategySignal(g_str01_signal,"WARMING_UP_TICK_IMPULSE_BUFFER");
   ClearStrategySignal(g_str02_signal,"WARMING_UP_TICK_PULLBACK_BUFFER");
   if(!EventSetMillisecondTimer(InpManagementTimerIntervalMilliseconds))
     {
      PrintFormat("DUAL EA INIT FAILED: management timer could not start at %d ms error=%d",
                  InpManagementTimerIntervalMilliseconds,GetLastError());
      ReleaseChartInstanceLease();
      return(INIT_FAILED);
     }

   g_initialised=true;
   UpdateStatusPanel();
   PrintFormat("TICKSCALPER INDEPENDENT CHART EA v1.0.0 READY run=%s instance=%s symbol=%s STR01_magic=%I64u STR02_magic=%I64u company=%s server=%s login=%I64d mode=DEMO margin_mode=HEDGING STR01=%s STR02=%s chart_entries=%s",
               InpRunId,g_instance_id,_Symbol,g_str01_magic_number,g_str02_magic_number,
               g_company,g_server,AccountInfoInteger(ACCOUNT_LOGIN),
               (InpEnableSTR01 ? "ON" : "OFF"),(InpEnableSTR02 ? "ON" : "OFF"),
               (InpAllowDemoTrading ? "ON" : "OFF"));
   Print("PRIVATE OWNER DEMO BUILD: Each chart owns its independent policy, daily loss limit, risk budgets, magic numbers, ledger and persistent HALT. Broker permissions and actual free margin remain account-wide.");
   PrintFormat("CHART INSTANCE DAILY LOSS STOP: %.2f%%; threshold: %.2f %s. Instance=%s",
               InpInstanceDailyLossLimitPercent,g_policy.max_daily_loss_currency,g_currency,g_instance_id);
   PrintFormat("CHART INSTANCE RISK POLICY: equity reference=%.2f %s; max total risk=%.2f%%; symbol risk=%.2f%%; strategy risk=%.2f%%; margin budget=%.2f%%; max positions=%d; cost reserve=%.2f %s/lot",
               g_policy.reference_equity,g_currency,InpTotalOpenRiskPercent,
               InpPerSymbolRiskPercent,InpPerStrategyRiskPercent,
               InpMaxMarginUsePercent,InpMaxOpenPositions,InpTradingCostReservePerLot,g_currency);
   PrintFormat("CHART-LOCAL SETTINGS: lot=%.2f; risk/trade=%.2f%% (%.2f %s); spread=%.1f trade ticks; quote age=%d ms; deviation=%d points; initial SL input=%.1f (0=AUTO), effective initial SL=%.1f trade ticks; trail activate/distance/step=%.1f/%.1f/%.1f trade ticks; max hold=%d sec; reversal exit=%s; costs reviewed=%s",
               InpEntryVolumeLots,InpRiskPerTradePercent,g_policy.max_trade_risk_currency,g_currency,
               InpMaxSpreadTicks,InpMaxEntryQuoteAgeMs,InpMaxEntryDeviationPoints,
               InpInitialStopTicks,g_initial_stop_ticks,InpTrailingActivationTicks,InpTrailingDistanceTicks,
               InpTrailingStepTicks,InpMaxHoldSeconds,(InpEnableReversalExit ? "ON" : "OFF"),
               (InpBrokerCostsReviewed ? "YES" : "NO"));
   PrintFormat("TICK REVERSAL EXIT PROFILE: enabled=%s lookback=%d; adverse displacement=%.1f trade ticks; persistence=%.2f; adverse velocity=%.1f ticks/sec; max spread=%.1f ticks; retry=%d ms",
               (InpEnableReversalExit ? "YES" : "NO"),InpReversalExitLookbackChanges,
               InpReversalExitMinAdverseDisplacementTicks,InpReversalExitMinDirectionalPersistence,
               InpReversalExitMinAdverseVelocityTicksPerSecond,InpReversalExitMaxSpreadTicks,
               InpReversalExitRetryIntervalMs);
   PrintFormat("TICK STRATEGIES: STR1 lookback=%d displacement=%.1f persistence=%.2f velocity=%.1f ticks/sec; STR2 lookback=%d impulse=%.1f pullback=%.1f..%.1f resume=%.1f ticks",
               InpSTR01LookbackChanges,InpSTR01MinDisplacementTicks,InpSTR01MinDirectionalPersistence,
               InpSTR01MinVelocityTicksPerSecond,InpSTR02LookbackChanges,InpSTR02MinImpulseTicks,
               InpSTR02MinPullbackTicks,InpSTR02MaxPullbackTicks,InpSTR02ResumeTicks);
   PrintFormat("INSTANCE IDENTIFIERS: id=%s magic_STR01=%I64u magic_STR02=%I64u; actual broker free-margin remains a common account constraint.",
               g_instance_id,g_str01_magic_number,g_str02_magic_number);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_initialised=false;
   ReleaseChartInstanceLease();
   Comment("");
   if(g_str01_pending_confirmation.active || g_str02_pending_confirmation.active)
      PrintFormat("EA REMOVED WITH UNCONFIRMED SUBMISSION: STR1=%s intent=%s; STR2=%s intent=%s. Reconcile broker order/deal history before clearing the durable reservation.",
                  (g_str01_pending_confirmation.active ? "YES" : "NO"),
                  g_str01_pending_confirmation.intent.intent_id,
                  (g_str02_pending_confirmation.active ? "YES" : "NO"),
                  g_str02_pending_confirmation.intent.intent_id);
   PrintFormat("TICKSCALPER DUAL DEMO EA STOPPED symbol=%s reason=%d. Existing positions retain broker-side SL/TP; reconcile them before removing the test EA permanently.",
               _Symbol,reason);
  }

void OnTick(void)
  {
   if(!g_initialised || !TerminalInfoInteger(TERMINAL_CONNECTED))
      return;

   // OnTick is only a notification and can be coalesced. Recover the entire
   // available tick range, then replay every bid/ask update in exact order.
   g_last_tick_callback_us=GetMicrosecondCount();
   CheckPendingTradeConfirmations();

   // Risk reduction is deliberately prioritised ahead of feature processing.
   UpdateTrailingStopsForChart();

   int accepted_ticks=0;
   string collect_reason="";
   if(!CollectFreshTickBatch(accepted_ticks,collect_reason))
     {
      if(collect_reason!="")
         SetTradingStatusThrottled("TICK_FEED_INCOMPLETE_"+_Symbol,
                                   "Tick history is not clean for "+_Symbol+" ("+collect_reason+"). New entries are paused until the feed is reconciled.",
                                   2000);
      return;
     }

   string process_reason="";
   if(!ProcessFreshTickBatch(accepted_ticks,process_reason))
     {
      SetTradingStatus("Tick replay failed closed for "+_Symbol+": "+process_reason+
                       ". New entries are disabled until the EA is reinitialised and tick history is recovered.");
      return;
     }
   if(accepted_ticks<=0)
      return;

   // Evaluate reversal on the just-replayed quotes. A confirmed signal is latched
   // and uses the same durable-reservation-validated one-shot close path.
   UpdateTickReversalExitSignals();
   if(g_str01_reversal_exit_latched || g_str02_reversal_exit_latched)
      ManageAllStrategyPositions();

   // One submission opportunity per strategy per recovered batch. Signals
   // from intermediate quotes must still be fresh against the live snapshot.
   if(g_instance_lease_handle==INVALID_HANDLE)
     {
      SetTradingStatus("This chart's exclusive instance lease is unavailable. New entries remain disabled.");
      return;
     }
   TryOpenStrategyTrade("STR1",g_str01_magic_number,g_str01_signal,
                        InpSTR01CooldownMilliseconds,g_last_str01_entry_local_ms,
                        g_str01_pending_confirmation);
   TryOpenStrategyTrade("STR2",g_str02_magic_number,g_str02_signal,
                        InpSTR02CooldownMilliseconds,g_last_str02_entry_local_ms,
                        g_str02_pending_confirmation);
  }

void OnTimer(void)
  {
   if(!g_initialised)
      return;

   CheckPendingTradeConfirmations();
   // Trailing remains active for identified UNKNOWN fills because it only
   // tightens an existing server-side SL and does not submit new exposure.
   UpdateTrailingStopsForChart();

   if(TerminalInfoInteger(TERMINAL_CONNECTED))
      UpdateTickReversalExitSignals();

   if(TerminalInfoInteger(TERMINAL_CONNECTED))
     {
      RefreshInstanceRiskPolicy();
      ManageAllStrategyPositions();
     }

   if(InpClearPersistentEmergencyHalt || InpReconcileUnconfirmedSubmissions ||
      InpReconcileLegacyAccountSubmissions || InpClearLegacyAccountHalt ||
      g_maintenance_action_message!="")
      SetTradingStatus(g_maintenance_action_message!="" ? g_maintenance_action_message :
                       "One-time maintenance is active for this chart. Disable its maintenance input before allowing entries.");
   else if(InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity || g_policy_update_required)
      SetTradingStatus(g_policy_update_message!="" ? g_policy_update_message :
                       "This chart's policy maintenance is required with this chart's entries OFF and its own positions/orders flat.");
   else if(!InpAllowDemoTrading)
      SetTradingStatus("New entries are OFF on this chart instance. Existing positions continue to be managed.");
   else
     {
      string permission_reason="";
      if(!TradingPermissionsReady(permission_reason))
         SetTradingStatus(permission_reason);
      else if(!InpBrokerCostsReviewed)
         SetTradingStatus("Broker costs for this symbol have not been reviewed on this chart.");
      else if(!g_instance_policy_ready)
         SetTradingStatus("This chart's instance risk policy is not ready. Check the Experts log.");
     }
   UpdateStatusPanel();
  }

//+------------------------------------------------------------------+
