//+------------------------------------------------------------------+
//| TickScalper Dual Strategy DEMO EA v0.2.0                         |
//| STR-01 + STR-02 independent trading; Tickmill DEMO / hedging only |
//+------------------------------------------------------------------+
#property strict
#property version   "1.005"
#property description "Independent tick-scalping STR-01 and M1 STR-02 Tickmill DEMO trader. Owner-test revision 0.2.0; private DEMO testing only."
// Daily-loss default is 10%; InpDailyLossLimitPercent remains editable in EA Inputs.

// This compile-time bypass is intentionally defined only in this private
// DEMO owner-test EA. It does not alter E0, the old observer, or other builds.
#define STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE 1

#include <STR1/Access/STR1_LocalLicense.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <TickScalper/MarketData/TickBuffer.mqh>
#include <TickScalper/Features/FeatureEngine.mqh>
#include <TickScalper/Strategies/TickMomentum.mqh>
#include <STR1/Strategy/STR1_SessionMomentum.mqh>

input group "01 - Basic Trading (Tickmill DEMO only)"
input bool   InpAllowDemoTrading=false; // Main ON/OFF switch for new trades. Keep OFF while configuring.
input bool   InpEnableSTR01=true;       // Enable the tick-momentum strategy.
input bool   InpEnableSTR02=true;       // Enable the M1 session-momentum strategy.
input double InpSTR02EntryVolumeLots=0.01; // Exact requested STR-02 lot; broker and risk checks decide acceptance.
input double InpRiskPerTradePercent=0.25; // Maximum planned loss per trade, as a percentage of saved equity.
input double InpDailyLossLimitPercent=10.00; // Stop new entries at this broker-day loss percentage.

input group "02 - Broker Cost Review (required before trading)"
input bool   InpBrokerCostsReviewed=false; // Turn ON only after confirming actual costs for this Tickmill account.
input double InpTradingCostReservePerLot=0.0; // Extra commission, fees, swap and slippage reserve per 1.00 lot in account currency.

input group "03 - One-time Maintenance (normally leave OFF)"
input bool   InpApplyUpdatedRiskSettings=false; // Apply these basic settings and internal presets while flat with both trading switches OFF.
input bool   InpResetRiskReferenceToCurrentEquity=false; // Separately reset the saved equity baseline; normally leave OFF.
input bool   InpClearPersistentEmergencyHalt=false; // Use only after positions, orders and all reservations are reconciled.
input bool   InpReconcileUnconfirmedSubmissions=false; // Reconcile an abandoned RESERVED intent or SUBMITTED/UNKNOWN order after reviewing broker history.

// Internal account-risk and execution presets. Not owner-editable Inputs.
const double InpMaxMarginUsePercent=30.00;
const int    InpMaxOpenPositions=8;
const double InpTotalOpenRiskPercent=20.00;
const double InpPerSymbolRiskPercent=20.00;
const double InpPerStrategyRiskPercent=20.00;
const int    InpMaxDeviationPoints=5;
const int    InpMaxSpreadPoints=50;
const int    InpMaxQuoteAgeSeconds=3;
const int    InpOrderIntentLifetimeSeconds=10;
const int    InpPositionConfirmationTimeoutSeconds=5;
const int    InpManagementTimerIntervalMilliseconds=500;

// STR-01 presets: fast tick momentum, tick-volatility protection and short holding horizon.
const int    InpTickBufferCapacity=2048;
const int    InpSTR01LookbackChanges=12;
const double InpSTR01MinDisplacementTicks=6.0;
const double InpSTR01MinDirectionalPersistence=0.70;
const double InpSTR01MaxSpreadTicks=25.0;
const long   InpSTR01MaxIntertickGapMs=750;
const long   InpSTR01MaxFeatureHorizonMs=3000;
const int    InpSTR01CooldownSeconds=3;
const double InpSTR01MinVelocityTicksPerSecond=2.0;
const double InpSTR01StopRmsMultiplier=2.50;
const double InpSTR01StopSpreadMultiplier=1.50;
const double InpSTR01MinStopTicks=3.0;
const double InpSTR01EntryProjectionFraction=0.75;
const double InpSTR01EntryCostCoverageMultiple=1.50;
const double InpSTR01ProfitTargetR=0.50;
const double InpSTR01MaxOrderVolumeLots=100.0;
const int    InpSTR01MaxHoldMinutes=1;

// STR-02 presets: completed M1-bar momentum with Tickmill server-time session filter.
const int    InpSTR02LookbackM1Bars=12;
const double InpSTR02MinImpulseATR=0.55;
const double InpSTR02MinDirectionalEfficiency=0.55;
const bool   InpSTR02UseSessionFilter=true;
const int    InpSTR02SessionStartHour=7;
const int    InpSTR02SessionEndHour=20;
const int    InpSTR02CooldownSeconds=60;
const double InpSTR02StopATRMultiple=1.50;
const double InpSTR02TargetATRMultiple=2.00;
const int    InpSTR02MaxHoldMinutes=120;
const int    InpUnconfirmedSubmissionGraceSeconds=60;

// Run ID and strategy magic numbers identify EA-owned trades; they are not trading limits.
const string InpRunId="OWNER_DEMO_TEST_02";
const ulong  InpSTR01MagicNumber=8600101;
const ulong  InpSTR02MagicNumber=8600201;

struct SStrategySignal
  {
   bool     active;
   int      direction;
   double   atr;
   datetime signal_time;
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
CSTR1ExecutionAdapter    g_adapter;
STR1_RiskPolicy          g_policy;
CTickBuffer              g_tick_buffer;
CFeatureEngine           g_feature_engine;
CTickMomentumStrategy    g_str01_engine;
SFeatureSnapshot         g_str01_features;
SSTR1Decision            g_str01_core_decision;
SSTR2Signal              g_str02_decision;
SStrategySignal          g_str01_signal;
SStrategySignal          g_str02_signal;
SPendingTradeConfirmation g_str01_pending_confirmation;
SPendingTradeConfirmation g_str02_pending_confirmation;

string g_company="";
string g_server="";
string g_currency="";
double g_trade_tick_size=0.0;
ulong  g_quote_sequence=0;
ulong  g_intent_sequence=0;
datetime g_last_str01_entry=0;
datetime g_last_str02_entry=0;
datetime g_last_str02_bar=0;
bool g_str02_bar_initialized=false;
datetime g_last_policy_refresh_time=0;
bool g_shared_policy_ready=false;
bool g_initialised=false;
datetime g_last_str01_reservation_check=0;
datetime g_last_str02_reservation_check=0;
string g_str01_last_manager_error="";
string g_str02_last_manager_error="";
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
      if((StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0) &&
         (magic==InpSTR01MagicNumber || magic==InpSTR02MagicNumber))
         count++;
     }
   return(count);
  }

void UpdateStatusPanel(void)
  {
   string panel="TICKSCALPER — TICKMILL DEMO ONLY\n";
   panel+="Account: "+(string)AccountInfoInteger(ACCOUNT_LOGIN)+" | "+g_server+" | "+g_currency+"\n";
   panel+="Chart: "+_Symbol+" ("+EnumToString(_Period)+") | Hedging required\n";
   panel+="Master trading: "+(InpAllowDemoTrading ? "ON" : "OFF");
   panel+=" | STR-01: "+(InpEnableSTR01 ? "ON" : "OFF");
   panel+=" | STR-02: "+(InpEnableSTR02 ? "ON" : "OFF")+"\n";
   panel+="MT5 Algo Trading: "+(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ? "ON" : "OFF");
   panel+=" | This chart allows algo: "+(MQLInfoInteger(MQL_TRADE_ALLOWED) ? "YES" : "NO");
   panel+=" | Account allows: "+(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ? "YES" : "NO")+"\n";
   panel+="Sizing: STR-01 risk-based (max "+DoubleToString(InpSTR01MaxOrderVolumeLots,2)+" lots)";
   panel+=" | STR-02: "+DoubleToString(InpSTR02EntryVolumeLots,2)+" lots";
   panel+=" | Risk/trade: "+DoubleToString(InpRiskPerTradePercent,2)+"%";
   panel+=" ("+DoubleToString(g_policy.max_trade_risk_currency,2)+" "+g_currency+")";
   panel+=" | Daily stop: "+DoubleToString(InpDailyLossLimitPercent,2)+"%";
   panel+=" ("+DoubleToString(g_policy.max_daily_loss_currency,2)+" "+g_currency+")\n";
   panel+="Risk reference: "+DoubleToString(g_policy.reference_equity,2)+" "+g_currency;
   panel+=" | Preset total risk: "+DoubleToString(InpTotalOpenRiskPercent,2)+"%";
   panel+=" | Preset per-symbol risk: "+DoubleToString(InpPerSymbolRiskPercent,2)+"%";
   panel+=" | Preset per-strategy risk: "+DoubleToString(InpPerStrategyRiskPercent,2)+"%\n";
   panel+="Margin ceiling: "+DoubleToString(InpMaxMarginUsePercent,2)+"%";
   panel+=" | Account positions visible: "+(string)PositionsTotal();
   panel+=" | EA-owned visible: "+(string)CountTickScalperPositions();
   panel+=" | Position cap (incl. active reservations): "+(string)InpMaxOpenPositions+"\n";
   panel+="Broker costs reviewed: "+(InpBrokerCostsReviewed ? "YES" : "NO");
   panel+=" | Reserve: "+DoubleToString(InpTradingCostReservePerLot,2)+" "+g_currency+" per 1.00 lot\n";
   panel+="Spread ceiling: "+(string)InpMaxSpreadPoints+" points";
   panel+=" | Quote age: "+(string)InpMaxQuoteAgeSeconds+" sec";
   panel+=" | Max deviation: "+(string)InpMaxDeviationPoints+" points\n";
   panel+="STR-01 signal: "+(g_str01_signal.active ? "CANDIDATE" : g_str01_signal.reason);
   panel+=" | fill confirmation: "+(g_str01_pending_confirmation.active ? "PENDING" : "IDLE")+"\n";
   panel+="STR-02 signal: "+(g_str02_signal.active ? "CANDIDATE" : g_str02_signal.reason);
   panel+=" | fill confirmation: "+(g_str02_pending_confirmation.active ? "PENDING" : "IDLE")+"\n";
   panel+="Shared risk ledger: "+(g_shared_policy_ready ? "READY" : "NOT READY");
   if(g_last_trading_status!="")
      panel+="\nTrading paused: "+g_last_trading_status;
   Comment(panel);
  }

void ClearStrategySignal(SStrategySignal &signal,const string reason)
  {
   signal.active=false;
   signal.direction=0;
   signal.atr=0.0;
   signal.signal_time=0;
   signal.reason=reason;
  }

bool IsSupportedSymbol(const string symbol)
  {
   return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
  }

bool ValidInputs(string &reason)
  {
   reason="";
   if(InpRunId=="" || StringLen(InpRunId)>40 ||
      InpSTR01MagicNumber==0 || InpSTR02MagicNumber==0 ||
      InpSTR01MagicNumber==InpSTR02MagicNumber)
     {
      reason="The EA's internal strategy identity is invalid. Restore the official EA build.";
      return(false);
     }
   if(!MathIsValidNumber(InpSTR02EntryVolumeLots) || InpSTR02EntryVolumeLots<=0.0 ||
      InpSTR02EntryVolumeLots>InpSTR01MaxOrderVolumeLots)
     {
      reason="STR-02 Entry Volume must be positive and must not exceed the internal per-order safety cap.";
      return(false);
     }
   if(!MathIsValidNumber(InpRiskPerTradePercent) || InpRiskPerTradePercent<=0.0)
     {
      reason="Risk per Trade must be greater than zero.";
      return(false);
     }
   if(!MathIsValidNumber(InpDailyLossLimitPercent) || InpDailyLossLimitPercent<=0.0)
     {
      reason="Daily Loss Limit must be greater than zero.";
      return(false);
     }
   if(!MathIsValidNumber(InpMaxMarginUsePercent) || InpMaxMarginUsePercent<=0.0)
     {
      reason="Maximum Margin Use must be greater than zero.";
      return(false);
     }
   if(InpMaxOpenPositions<1)
     {
      reason="Maximum Open Positions must be at least one.";
      return(false);
     }
   if(!MathIsValidNumber(InpTradingCostReservePerLot) || InpTradingCostReservePerLot<0.0)
     {
      reason="Trading Cost Reserve per Lot cannot be negative or invalid.";
      return(false);
     }
   if(!MathIsValidNumber(InpTotalOpenRiskPercent) || InpTotalOpenRiskPercent<=0.0 ||
      !MathIsValidNumber(InpPerSymbolRiskPercent) || InpPerSymbolRiskPercent<=0.0 ||
      !MathIsValidNumber(InpPerStrategyRiskPercent) || InpPerStrategyRiskPercent<=0.0)
     {
      reason="All three combined open-risk limits must be greater than zero.";
      return(false);
     }
   if(InpMaxDeviationPoints<0 || InpMaxSpreadPoints<1 ||
      InpMaxQuoteAgeSeconds<1 || InpOrderIntentLifetimeSeconds<1 ||
      InpPositionConfirmationTimeoutSeconds<1 ||
      InpManagementTimerIntervalMilliseconds<100 ||
      InpUnconfirmedSubmissionGraceSeconds<30)
     {
      reason="Execution settings are invalid: deviation cannot be negative; spread, quote age, intent lifetime and position-confirmation timeout must be positive; management timer must be at least 100 ms; unconfirmed-submission grace must be at least 30 seconds.";
      return(false);
     }
   if(InpTickBufferCapacity<32 || InpSTR01LookbackChanges<2 ||
      InpTickBufferCapacity<InpSTR01LookbackChanges+1)
     {
      reason="Tick Buffer Capacity must be at least 32 and at least one greater than STR-01 Lookback Changes.";
      return(false);
     }
      if(InpSTR01CooldownSeconds<0 || InpSTR02CooldownSeconds<0 ||
      InpSTR01MaxHoldMinutes<1 || InpSTR02MaxHoldMinutes<1 ||
      InpSTR01MaxIntertickGapMs<=0 || InpSTR01MaxFeatureHorizonMs<=0)
     {
      reason="Cooldowns cannot be negative; maximum holding times and STR-01 time windows must be positive.";
      return(false);
     }
   if(!MathIsValidNumber(InpSTR01MinVelocityTicksPerSecond) || InpSTR01MinVelocityTicksPerSecond<=0.0 ||
      !MathIsValidNumber(InpSTR01StopRmsMultiplier) || InpSTR01StopRmsMultiplier<=0.0 ||
      !MathIsValidNumber(InpSTR01StopSpreadMultiplier) || InpSTR01StopSpreadMultiplier<=0.0 ||
      !MathIsValidNumber(InpSTR01MinStopTicks) || InpSTR01MinStopTicks<=0.0 ||
      !MathIsValidNumber(InpSTR01EntryProjectionFraction) || InpSTR01EntryProjectionFraction<=0.0 ||
      InpSTR01EntryProjectionFraction>1.0 ||
      !MathIsValidNumber(InpSTR01EntryCostCoverageMultiple) || InpSTR01EntryCostCoverageMultiple<1.0 ||
      !MathIsValidNumber(InpSTR01ProfitTargetR) || InpSTR01ProfitTargetR<=0.0 ||
      !MathIsValidNumber(InpSTR01MinDisplacementTicks) || InpSTR01MinDisplacementTicks<=0.0 ||
      !MathIsValidNumber(InpSTR01MinDirectionalPersistence) ||
      InpSTR01MinDirectionalPersistence<=0.0 || InpSTR01MinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(InpSTR01MaxSpreadTicks) || InpSTR01MaxSpreadTicks<=0.0 ||
      !MathIsValidNumber(InpSTR01MaxOrderVolumeLots) || InpSTR01MaxOrderVolumeLots<=0.0)
     {
      reason="One or more STR-01 tick-scalping parameters are invalid.";
      return(false);
     }
   if(InpSTR02LookbackM1Bars<4 ||
      !MathIsValidNumber(InpSTR02MinImpulseATR) || InpSTR02MinImpulseATR<=0.0 ||
      !MathIsValidNumber(InpSTR02MinDirectionalEfficiency) ||
      InpSTR02MinDirectionalEfficiency<=0.0 || InpSTR02MinDirectionalEfficiency>1.0 ||
      !MathIsValidNumber(InpSTR02StopATRMultiple) || InpSTR02StopATRMultiple<=0.0 ||
      !MathIsValidNumber(InpSTR02TargetATRMultiple) || InpSTR02TargetATRMultiple<=0.0 ||
      InpSTR02SessionStartHour<0 || InpSTR02SessionStartHour>23 ||
      InpSTR02SessionEndHour<0 || InpSTR02SessionEndHour>23 ||
      (InpSTR02UseSessionFilter && InpSTR02SessionStartHour==InpSTR02SessionEndHour))
     {
      reason="One or more STR-02 settings are invalid. Lookback must be at least four bars, ratios and distances must be positive, efficiency must be from 0 to 1, and session hours must be valid and different.";
      return(false);
     }
   int maintenance_actions=(InpApplyUpdatedRiskSettings ? 1 : 0)+
                           (InpResetRiskReferenceToCurrentEquity ? 1 : 0)+
                           (InpClearPersistentEmergencyHalt ? 1 : 0)+
                           (InpReconcileUnconfirmedSubmissions ? 1 : 0);
   if(maintenance_actions>1)
     {
      reason="Run only one one-time maintenance action per EA initialisation.";
      return(false);
     }
   // Both strategies may be switched OFF without causing the EA to fail initialisation.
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

bool BuildProtectivePrices(const MqlTick &tick,const int direction,const double atr,
                           const double stop_multiple,const double target_multiple,
                           double &stop_loss,double &take_profit)
  {
   stop_loss=0.0;
   take_profit=0.0;
   if((direction!=1 && direction!=-1) ||
      !MathIsValidNumber(atr) || atr<=0.0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<=tick.bid)
      return(false);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   if(point<=0.0 || tick_size<=0.0)
      return(false);

   double minimum_distance=((double)stops_level+2.0)*point;
   double stop_distance=MathMax(atr*stop_multiple,minimum_distance);
   double target_distance=MathMax(atr*target_multiple,minimum_distance);
   if(direction>0)
     {
      stop_loss=RoundDownToTick(tick.bid-stop_distance,tick_size,digits);
      take_profit=RoundUpToTick(tick.ask+target_distance,tick_size,digits);
      return(stop_loss>0.0 && stop_loss<tick.bid && take_profit>tick.ask);
     }

   stop_loss=RoundUpToTick(tick.ask+stop_distance,tick_size,digits);
   take_profit=RoundDownToTick(tick.bid-target_distance,tick_size,digits);
   return(stop_loss>tick.ask && take_profit>0.0 && take_profit<tick.bid);
  }

bool BuildSTR01TickStop(const MqlTick &tick,const int direction,
                         const SFeatureSnapshot &features,
                         double &stop_loss,double &stop_distance_ticks)
  {
   stop_loss=0.0;
   stop_distance_ticks=0.0;
   if((direction!=1 && direction!=-1) || !features.valid ||
      !MathIsValidNumber(features.rms_mid_move_ticks) ||
      !MathIsValidNumber(features.spread_ticks) ||
      features.rms_mid_move_ticks<=0.0 || features.spread_ticks<0.0)
      return(false);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   if(point<=0.0 || tick_size<=0.0)
      return(false);

   double broker_minimum_ticks=((double)stops_level+2.0)*point/tick_size;
   stop_distance_ticks=MathMax(InpSTR01MinStopTicks,
                       MathMax(features.rms_mid_move_ticks*InpSTR01StopRmsMultiplier,
                               features.spread_ticks*InpSTR01StopSpreadMultiplier));
   stop_distance_ticks=MathMax(stop_distance_ticks,broker_minimum_ticks);
   double stop_distance=stop_distance_ticks*tick_size;
   if(direction>0)
      stop_loss=RoundDownToTick(tick.bid-stop_distance,tick_size,digits);
   else
      stop_loss=RoundUpToTick(tick.ask+stop_distance,tick_size,digits);
   return(stop_loss>0.0 &&
          (direction>0 ? stop_loss<tick.bid : stop_loss>tick.ask));
  }

double STR01CostReservePerLot(void)
  {
   return(g_policy.commission_reserve_per_lot+
          g_policy.swap_reserve_per_lot+
          g_policy.slippage_reserve_per_lot+
          g_policy.other_fee_reserve_per_lot);
  }

bool STR01CostEdgePass(const MqlTick &tick,const SStrategySignal &signal,
                       string &reason,double &projected_net_per_lot)
  {
   reason="";
   projected_net_per_lot=0.0;
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(!MathIsValidNumber(tick_size) || tick_size<=0.0 ||
      !MathIsValidNumber(g_str01_features.displacement_ticks) ||
      !MathIsValidNumber(g_str01_features.spread_ticks))
     {
      reason="TICK_EDGE_INPUT_INVALID";
      return(false);
     }
   double continuation_ticks=MathAbs(g_str01_features.displacement_ticks)*
                              InpSTR01EntryProjectionFraction-
                              g_str01_features.spread_ticks;
   if(continuation_ticks<=0.0)
     {
      reason="EXPECTED_TICK_MOVE_DOES_NOT_CLEAR_SPREAD";
      return(false);
     }
   ENUM_ORDER_TYPE order_type=(signal.direction>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   double entry=(signal.direction>0 ? tick.ask : tick.bid);
   double projected_price=entry+(double)signal.direction*continuation_ticks*tick_size;
   double projected_profit=0.0;
   if(!OrderCalcProfit(order_type,_Symbol,1.0,entry,projected_price,projected_profit) ||
      !MathIsValidNumber(projected_profit) || projected_profit<=0.0)
     {
      reason="PROJECTED_TICK_MOVE_PROFIT_CALCULATION_FAILED";
      return(false);
     }
   double required_cost_cover=STR01CostReservePerLot()*InpSTR01EntryCostCoverageMultiple;
   if(projected_profit+0.0000001<required_cost_cover)
     {
      reason=StringFormat("PROJECTED_TICK_EDGE_BELOW_COST_COVER projected=%.2f required=%.2f",
                          projected_profit,required_cost_cover);
      return(false);
     }
   projected_net_per_lot=projected_profit-STR01CostReservePerLot();
   return(true);
  }

bool CalculateSTR01RiskBasedVolume(const ENUM_ORDER_TYPE order_type,
                                   const double entry,const double stop_loss,
                                   const double risk_budget,double &volume,
                                   double &planned_risk,string &reason)
  {
   reason="";
   volume=0.0;
   planned_risk=0.0;
   double volume_min=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double broker_max=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(!MathIsValidNumber(volume_min) || !MathIsValidNumber(broker_max) ||
      !MathIsValidNumber(volume_step) || volume_min<=0.0 ||
      broker_max<volume_min || volume_step<=0.0 ||
      !MathIsValidNumber(risk_budget) || risk_budget<=0.0)
     {
      reason="BROKER_VOLUME_OR_CASH_RISK_METADATA_INVALID";
      return(false);
     }

   double minimum_volume_loss=0.0;
   if(!OrderCalcProfit(order_type,_Symbol,volume_min,entry,stop_loss,minimum_volume_loss) ||
      !MathIsValidNumber(minimum_volume_loss) || minimum_volume_loss>=0.0)
     {
      reason="BROKER_MINIMUM_LOT_STOP_RISK_CALCULATION_FAILED";
      return(false);
     }
   double total_risk_per_lot=(MathAbs(minimum_volume_loss)+
                              STR01CostReservePerLot()*volume_min)/volume_min;
   if(!MathIsValidNumber(total_risk_per_lot) || total_risk_per_lot<=0.0)
     {
      reason="RISK_PER_LOT_INVALID";
      return(false);
     }

   double risk_limited_volume=risk_budget/total_risk_per_lot;
   double volume_cap=MathMin(broker_max,
                     MathMin(InpSTR01MaxOrderVolumeLots,g_policy.max_order_volume_lots));
   double allowed_volume=MathMin(volume_cap,risk_limited_volume);
   if(allowed_volume<volume_min-0.00000001)
     {
      reason=StringFormat("RISK_BUDGET_BELOW_BROKER_MINIMUM_LOT min=%.4f required_risk=%.2f budget=%.2f",
                          volume_min,volume_min*total_risk_per_lot,risk_budget);
      return(false);
     }

   double steps=MathFloor((allowed_volume-volume_min)/volume_step+0.000000001);
   if(!MathIsValidNumber(steps) || steps<0.0)
     {
      reason="RISK_BASED_VOLUME_STEP_CALCULATION_FAILED";
      return(false);
     }
   volume=NormalizeDouble(volume_min+steps*volume_step,8);
   double final_loss=0.0;
   if(volume<volume_min-0.00000001 ||
      !OrderCalcProfit(order_type,_Symbol,volume,entry,stop_loss,final_loss) ||
      !MathIsValidNumber(final_loss) || final_loss>=0.0)
     {
      reason="RISK_BASED_VOLUME_FINAL_RISK_CALCULATION_FAILED";
      volume=0.0;
      return(false);
     }
   planned_risk=MathAbs(final_loss)+STR01CostReservePerLot()*volume;
   if(!MathIsValidNumber(planned_risk) || planned_risk>risk_budget+0.01)
     {
      reason="RISK_BASED_VOLUME_EXCEEDS_CASH_RISK_BUDGET";
      volume=0.0;
      return(false);
     }
   return(true);
  }

void BuildRiskPolicy(const double reference_equity)
  {
   double equity=reference_equity;
   g_policy.reference_equity=reference_equity;
   g_policy.policy_id="TS_DUAL_DEMO_V020";
   g_policy.expected_company=g_company;
   g_policy.expected_server="Tickmill-Demo";
   g_policy.expected_account_currency=g_currency;
   g_policy.expected_account_login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   g_policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   g_policy.master_enabled=InpAllowDemoTrading;
   g_policy.max_trade_risk_currency=equity*InpRiskPerTradePercent/100.0;
   g_policy.max_order_volume_lots=InpSTR01MaxOrderVolumeLots;
   g_policy.max_total_open_risk_currency=equity*InpTotalOpenRiskPercent/100.0;
   g_policy.max_symbol_open_risk_currency=equity*InpPerSymbolRiskPercent/100.0;
   g_policy.max_strategy_open_risk_currency=equity*InpPerStrategyRiskPercent/100.0;
   g_policy.max_margin_use_percent_equity=InpMaxMarginUsePercent;
   g_policy.max_daily_loss_currency=equity*InpDailyLossLimitPercent/100.0;
   g_policy.max_open_positions=InpMaxOpenPositions;
   g_policy.commission_reserve_per_lot=InpTradingCostReservePerLot;
   g_policy.swap_reserve_per_lot=0.0;
   g_policy.slippage_reserve_per_lot=0.0;
   g_policy.other_fee_reserve_per_lot=0.0;
   g_policy.max_entry_deviation_points=InpMaxDeviationPoints;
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
   config.max_spread_ticks=InpSTR01MaxSpreadTicks;
   config.max_intertick_gap_ms=InpSTR01MaxIntertickGapMs;
   config.max_lookback_elapsed_ms=InpSTR01MaxFeatureHorizonMs;

   g_str01_engine.Evaluate(g_str01_features,config,g_str01_core_decision);
   if(!g_str01_core_decision.quality_candidate)
     {
      g_str01_signal.reason=g_str01_core_decision.reason;
      return;
     }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick))
     {
      g_str01_signal.reason="CURRENT_QUOTE_UNAVAILABLE";
      return;
     }
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(point<=0.0 || (tick.ask-tick.bid)/point>(double)InpMaxSpreadPoints)
     {
      g_str01_signal.reason="SPREAD_POINTS_GATE";
      return;
     }

   if(MathAbs(g_str01_features.velocity_ticks_per_second)<InpSTR01MinVelocityTicksPerSecond)
     {
      g_str01_signal.reason="TICK_VELOCITY_GATE";
      return;
     }
   g_str01_signal.active=true;
   g_str01_signal.direction=(g_str01_core_decision.direction==STR1_BUY ? 1 : -1);
   g_str01_signal.atr=g_str01_features.rms_mid_move_ticks;
   g_str01_signal.signal_time=TimeTradeServer();
   g_str01_signal.reason="STR01_TICK_MOMENTUM_CANDIDATE";
  }

void EvaluateSTR02(void)
  {
   ClearStrategySignal(g_str02_signal,"STR02_DISABLED");
   if(!InpEnableSTR02)
      return;

   SSTR2Signal signal;
   if(!STR2_EvaluateSessionMomentum(_Symbol,InpSTR02LookbackM1Bars,
                                    InpSTR02MinImpulseATR,
                                    InpSTR02MinDirectionalEfficiency,
                                    InpSTR02UseSessionFilter,
                                    InpSTR02SessionStartHour,
                                    InpSTR02SessionEndHour,
                                    InpMaxSpreadPoints,InpMaxQuoteAgeSeconds,signal))
     {
      g_str02_decision=signal;
      g_str02_signal.reason=signal.reason;
      return;
     }

   if(!g_str02_bar_initialized)
     {
      // Never act on a closed bar that was already available when this EA
      // instance attached or restarted. Wait for the next completed M1 bar.
      g_last_str02_bar=signal.last_closed_bar_time;
      g_str02_bar_initialized=true;
      g_str02_decision=signal;
      g_str02_signal.reason="WAITING_FOR_NEXT_CLOSED_M1_BAR_AFTER_ATTACH";
      return;
     }
   if(signal.last_closed_bar_time<=g_last_str02_bar)
     {
      g_str02_signal.reason="WAITING_FOR_NEW_CLOSED_M1_BAR";
      return;
     }
   g_last_str02_bar=signal.last_closed_bar_time;
   g_str02_decision=signal;
   g_str02_signal.active=true;
   g_str02_signal.direction=signal.direction;
   g_str02_signal.atr=signal.atr;
   g_str02_signal.signal_time=signal.last_closed_bar_time;
   g_str02_signal.reason=signal.reason;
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

bool RefreshSharedRiskPolicy(void)
  {
   if(g_policy_update_required || InpApplyUpdatedRiskSettings ||
      InpResetRiskReferenceToCurrentEquity)
     {
      g_shared_policy_ready=false;
      return(false);
     }
   datetime now=TimeTradeServer();
   if(now<=0)
     {
      g_shared_policy_ready=false;
      return(false);
     }
   // Shared FILE_COMMON policy reads are deliberately rate-limited. The
   // execution governor still validates the exact policy at reservation time.
   if(g_last_policy_refresh_time>0 && now>=g_last_policy_refresh_time &&
      now-g_last_policy_refresh_time<5)
      return(g_shared_policy_ready);

   g_last_policy_refresh_time=now;
   g_shared_policy_ready=false;
   double reference_equity=g_policy.reference_equity;
   bool binding_exists=false,legacy_policy=false;
   string reason="";
   if(!g_governor.LoadBoundPolicyReferenceEquity(reference_equity,
                                                  binding_exists,
                                                  legacy_policy,reason))
     {
      SetTradingStatus("Shared risk policy file is temporarily busy or unavailable: "+reason);
      return(false);
     }
   if(legacy_policy)
     {
      SetTradingStatus("The saved risk policy is an older format. Reset the risk reference once while flat, with master trading OFF.");
      return(false);
     }
   if(binding_exists &&
      MathAbs(reference_equity-g_policy.reference_equity)>0.0000001)
     {
      // Both chart instances must use the same account-currency limits.
      // Refresh only the saved equity reference; any other changed risk or
      // cost input still fails the governor's policy fingerprint check.
      BuildRiskPolicy(reference_equity);
      PrintFormat("SHARED RISK POLICY SYNCHRONISED: reference equity %.2f %s",
                  g_policy.reference_equity,g_currency);
     }
   g_shared_policy_ready=true;
   if(StringFind(g_last_trading_status,"Shared risk policy")==0 ||
      StringFind(g_last_trading_status,"saved risk policy")==0)
      SetTradingStatus("");
   return(true);
  }

void TryOpenStrategyTrade(const string strategy_id,const ulong magic,
                          const SStrategySignal &signal,
                          const double stop_multiple,const double target_multiple,
                          const int cooldown_seconds,datetime &last_entry,
                          SPendingTradeConfirmation &pending)
  {
   if(pending.active)
     {
      SetTradingStatusThrottled("FILL_CONFIRMATION_PENDING_"+strategy_id,
                                strategy_id+" entry is waiting for broker position confirmation. No second entry will be sent for this strategy/symbol.",
                                30000);
      return;
     }
   if(InpClearPersistentEmergencyHalt || InpReconcileUnconfirmedSubmissions ||
      g_maintenance_action_message!="")
     {
      SetTradingStatus(g_maintenance_action_message!="" ? g_maintenance_action_message :
                       "One-time submission/HALT maintenance is active. Turn OFF its checkbox and reinitialise both charts before trading.");
      return;
     }
   if(InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity || g_policy_update_required)
     {
      SetTradingStatus(g_policy_update_message!="" ? g_policy_update_message :
                       "Risk settings must be applied while master trading is OFF and the account is flat.");
      return;
     }
   if(!InpAllowDemoTrading)
     {
      SetTradingStatus("Master trading is OFF. Turn ON 'Allow DEMO Trading' on both charts only when ready.");
      return;
     }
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
      SetTradingStatus("Broker costs are not confirmed. Enter the total cost reserve per 1.00 lot, then set 'Broker Costs Reviewed' to ON.");
      return;
     }
   if(!g_shared_policy_ready)
     {
      SetTradingStatus("Shared account risk policy is not ready. Check the Experts log; new entries remain blocked.");
      return;
     }

   datetime now=TimeTradeServer();
   if(now<=0 || (last_entry>0 && now-last_entry<cooldown_seconds))
      return;

   ulong existing_ticket=0,existing_position_id=0;
   ENUM_POSITION_TYPE existing_side=POSITION_TYPE_BUY;
   datetime existing_opened=0;
   if(FindOwnedPosition(_Symbol,magic,existing_ticket,existing_position_id,
                        existing_side,existing_opened))
      return;

   // Duplicate positions and reservations are checked atomically inside EvaluateAndReserve.
   MqlTick tick;
   ZeroMemory(tick);
   if(!SymbolInfoTick(_Symbol,tick))
     {
      SetTradingStatusThrottled("ENTRY_QUOTE_UNAVAILABLE_"+strategy_id,
                                strategy_id+" entry blocked: MT5 could not retrieve the latest "+_Symbol+" quote.",
                                5000);
      return;
     }
   long quote_age_seconds=(long)now-(long)tick.time;
   if(tick.time<=0 || tick.time_msc<=0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<=tick.bid)
     {
      SetTradingStatusThrottled("ENTRY_QUOTE_INVALID_"+strategy_id,
                                strategy_id+" entry blocked: MT5 returned an invalid "+_Symbol+" bid/ask or quote timestamp.",
                                5000);
      return;
     }
   if(quote_age_seconds<0)
     {
      SetTradingStatusThrottled("ENTRY_QUOTE_CLOCK_SKEW_"+strategy_id,
                                StringFormat("%s entry blocked: quote timestamp is ahead of broker time (quote=%s, server=%s). Check terminal/server time synchronisation.",
                                             strategy_id,TimeToString(tick.time,TIME_DATE|TIME_SECONDS),
                                             TimeToString(now,TIME_DATE|TIME_SECONDS)),
                                5000);
      return;
     }
   if(quote_age_seconds>InpMaxQuoteAgeSeconds)
     {
      SetTradingStatusThrottled("ENTRY_QUOTE_STALE_"+strategy_id,
                                StringFormat("%s entry blocked: latest %s quote is %I64d seconds old; allowed age is %d seconds. Waiting for a fresh broker tick.",
                                             strategy_id,_Symbol,quote_age_seconds,InpMaxQuoteAgeSeconds),
                                5000);
      return;
     }

   double stop_loss=0.0,take_profit=0.0,requested_volume=0.0;
   double risk_budget=g_policy.reference_equity*InpRiskPerTradePercent/100.0;
   if(!MathIsValidNumber(risk_budget) || risk_budget<=0.0)
     {
      SetTradingStatus(strategy_id+" entry blocked: the saved per-trade risk budget is invalid.");
      return;
     }
   ENUM_ORDER_TYPE order_type=(signal.direction>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   double requested_entry=(signal.direction>0 ? tick.ask : tick.bid);
   double planned_risk=0.0;

   if(strategy_id=="STR1")
     {
      double stop_distance_ticks=0.0;
      if(!BuildSTR01TickStop(tick,signal.direction,g_str01_features,
                             stop_loss,stop_distance_ticks))
        {
         SetTradingStatusThrottled("STR1_TICK_STOP_INVALID",
                                   "STR-01 entry blocked: a broker-valid tick-volatility stop could not be calculated.",
                                   10000);
         return;
        }

      // No fixed Take Profit: the strategy harvests net tick profit and exits
      // on tick-momentum exhaustion/reversal or its short maximum hold.
      take_profit=0.0;
      string edge_reason="";
      double projected_net_per_lot=0.0;
      if(!STR01CostEdgePass(tick,signal,edge_reason,projected_net_per_lot))
        {
         SetTradingStatusThrottled("STR1_COST_EDGE_"+edge_reason,
                                   "STR-01 entry blocked by its spread/commission-adjusted tick-edge filter: "+edge_reason,
                                   10000);
         return;
        }

      string sizing_reason="";
      if(!CalculateSTR01RiskBasedVolume(order_type,requested_entry,stop_loss,
                                        risk_budget,requested_volume,planned_risk,
                                        sizing_reason))
        {
         SetTradingStatusThrottled("STR1_RISK_SIZING_"+sizing_reason,
                                   "STR-01 entry blocked: risk-based lot sizing could not produce a broker-valid volume inside the cash-risk budget. "+sizing_reason,
                                   10000);
         return;
        }

      PrintFormat("STR-01 TICK SCALP CANDIDATE: side=%s displacement=%.2f ticks velocity=%.2f ticks/sec persistence=%.2f RMS=%.2f ticks spread=%.2f ticks stop=%.2f ticks volume=%.4f lots planned_risk=%.2f %s projected_net_per_lot=%.2f %s TP=NONE",
                  (signal.direction>0 ? "BUY" : "SELL"),
                  g_str01_features.displacement_ticks,
                  g_str01_features.velocity_ticks_per_second,
                  g_str01_features.directional_persistence,
                  g_str01_features.rms_mid_move_ticks,
                  g_str01_features.spread_ticks,stop_distance_ticks,
                  requested_volume,planned_risk,g_currency,
                  projected_net_per_lot,g_currency);
     }
   else
     {
      // STR-02 intentionally retains its closed-M1-bar, ATR-protected model.
      if(!BuildProtectivePrices(tick,signal.direction,signal.atr,
                                stop_multiple,target_multiple,
                                stop_loss,take_profit))
        {
         PrintFormat("%s ENTRY BLOCKED: protective SL/TP could not be calculated.",strategy_id);
         return;
        }

      requested_volume=InpSTR02EntryVolumeLots;
      double broker_min_lots=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
      double broker_max_lots=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
      double broker_volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
      if(!MathIsValidNumber(broker_min_lots) || !MathIsValidNumber(broker_max_lots) ||
         !MathIsValidNumber(broker_volume_step) || broker_min_lots<=0.0 ||
         broker_max_lots<broker_min_lots || broker_volume_step<=0.0)
        {
         SetTradingStatus(strategy_id+" entry blocked: Tickmill volume rules could not be read for this symbol.");
         return;
        }
      if(requested_volume<broker_min_lots-0.00000001 ||
         requested_volume>broker_max_lots+0.00000001)
        {
         SetTradingStatus(strategy_id+" entry blocked: requested "+DoubleToString(requested_volume,2)+
                          " lots is outside this symbol's broker range ("+
                          DoubleToString(broker_min_lots,2)+" to "+DoubleToString(broker_max_lots,2)+").");
         return;
        }
      double volume_steps=(requested_volume-broker_min_lots)/broker_volume_step;
      double rounded_volume=broker_min_lots+MathRound(volume_steps)*broker_volume_step;
      if(MathAbs(rounded_volume-requested_volume)>broker_volume_step*0.0001)
        {
         SetTradingStatus(strategy_id+" entry blocked: requested lot size does not match the broker's "+
                          DoubleToString(broker_volume_step,4)+"-lot volume step.");
         return;
        }
      double requested_loss=0.0;
      if(!OrderCalcProfit(order_type,_Symbol,requested_volume,
                          requested_entry,stop_loss,requested_loss) ||
         !MathIsValidNumber(requested_loss) || requested_loss>=0.0)
        {
         SetTradingStatus(strategy_id+" entry blocked: MT5 could not calculate the risk for STR-02's requested lot size and proposed stop.");
         return;
        }
      planned_risk=MathAbs(requested_loss)+STR01CostReservePerLot()*requested_volume;
      if(planned_risk>risk_budget+0.01)
        {
         SetTradingStatusThrottled("STR2_REQUESTED_LOT_RISK",
                                   strategy_id+" entry blocked: requested "+DoubleToString(requested_volume,2)+
                                   " lots would risk about "+DoubleToString(planned_risk,2)+" "+g_currency+
                                   ", above the per-trade allowance of "+DoubleToString(risk_budget,2)+" "+g_currency+
                                   ". STR-02 does not silently resize its requested lot.",
                                   30000);
         return;
        }
     }

   STR1_TradeIntent intent;
   intent.strategy_id=strategy_id;
   intent.strategy_version="0.2.0";
   intent.intent_id=StringFormat("%s_%s_%I64d_%I64u",
                                 strategy_id,_Symbol,tick.time_msc,++g_intent_sequence);
   intent.symbol=_Symbol;
   intent.side=(signal.direction>0 ? STR1_SIDE_BUY : STR1_SIDE_SELL);
   intent.magic_number=magic;
   intent.requested_volume=requested_volume;
   intent.reference_bid=tick.bid;
   intent.reference_ask=tick.ask;
   intent.source_quote_time_msc=tick.time_msc;
   intent.stop_loss_price=stop_loss;
   intent.take_profit_price=take_profit;
   intent.max_risk_account_currency=risk_budget;
   intent.max_spread_points=InpMaxSpreadPoints;
   intent.max_quote_age_seconds=InpMaxQuoteAgeSeconds;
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
      last_entry=now;
      SetTradingStatus(strategy_id+" order was not confirmed; no automatic retry was made. "+reason);
      return;
     }

   last_entry=now;
   pending.active=true;
   pending.strategy_id=strategy_id;
   pending.magic_number=magic;
   pending.direction=signal.direction;
   pending.stop_loss=stop_loss;
   pending.take_profit=take_profit;
   pending.started_ms=GetTickCount64();
   pending.last_poll_ms=0;
   pending.intent=intent;
   pending.policy=g_policy;
   pending.decision=decision;
   PrintFormat("%s ORDER ACCEPTED; NON-BLOCKING POSITION CONFIRMATION STARTED intent=%s timeout=%d sec volume=%.4f lots stop=%.*f TP=%s",
               strategy_id,intent.intent_id,InpPositionConfirmationTimeoutSeconds,
               requested_volume,_Digits,stop_loss,
               (take_profit>0.0 ? DoubleToString(take_profit,_Digits) : "NONE"));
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
      PrintFormat("%s POSITION CONFIRMED intent=%s symbol=%s side=%s magic=%I64u position_id=%I64u lots=%.2f SL=%.*f TP=%.*f",
                  pending.strategy_id,pending.intent.intent_id,_Symbol,
                  (pending.direction>0 ? "BUY" : "SELL"),
                  pending.magic_number,position_identifier,
                  pending.decision.approved_volume,
                  _Digits,pending.stop_loss,_Digits,pending.take_profit);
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

void ManageStrategyPosition(const string strategy_id,const ulong magic,
                            const SStrategySignal &signal,const int max_hold_minutes,
                            const int max_quote_age_seconds,
                            datetime &last_reservation_check,string &last_manager_error,
                            SPendingTradeConfirmation &pending)
  {
   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   bool has_position=FindOwnedPosition(_Symbol,magic,ticket,position_identifier,side,opened_at);
   datetime now=TimeTradeServer();
   if(now<=0)
      return;
   if(!has_position && last_reservation_check>0 &&
      now>=last_reservation_check && now-last_reservation_check<5)
      return; // Empty-symbol reconciliation runs every five seconds.

   STR1_Reservation reservation;
   string reason="";
   bool has_reservation=false;

   // Keep the hot position-management path on incoming ticks, but avoid a disk
   // ledger replay on every quote. The durable reservation is refreshed on the
   // timer (and whenever the owned position identity changes).
   static ulong cached_ticket_str1=0,cached_ticket_str2=0;
   static STR1_Reservation cached_reservation_str1,cached_reservation_str2;
   static bool cached_valid_str1=false,cached_valid_str2=false;

   bool cache_hit=false;
   if(strategy_id=="STR1")
      cache_hit=(cached_valid_str1 && cached_ticket_str1==ticket &&
                 cached_reservation_str1.position_identifier==position_identifier);
   else
      cache_hit=(cached_valid_str2 && cached_ticket_str2==ticket &&
                 cached_reservation_str2.position_identifier==position_identifier);

   if(has_position && cache_hit)
     {
      if(strategy_id=="STR1")
         reservation=cached_reservation_str1;
      else
         reservation=cached_reservation_str2;
      has_reservation=true;
     }
   else
     {
      bool force_refresh=(!has_position || last_reservation_check==0 ||
                          now<last_reservation_check || now-last_reservation_check>=1);
      if(!force_refresh)
         return;

      last_reservation_check=now;
      has_reservation=g_governor.FindActiveReservationForPosition(_Symbol,magic,
                                                                   reservation,reason);
      if(has_position && has_reservation &&
         reservation.position_identifier==position_identifier &&
         reservation.state==STR1_RESERVATION_VISIBLE)
        {
         if(strategy_id=="STR1")
           {
            cached_reservation_str1=reservation;
            cached_ticket_str1=ticket;
            cached_valid_str1=true;
           }
         else
           {
            cached_reservation_str2=reservation;
            cached_ticket_str2=ticket;
            cached_valid_str2=true;
           }
        }
      else if(!has_position)
        {
         if(strategy_id=="STR1")
           {
            cached_valid_str1=false;
            cached_ticket_str1=0;
           }
         else
           {
            cached_valid_str2=false;
            cached_ticket_str2=0;
           }
        }
     }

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
         PrintFormat("%s POSITION MANAGEMENT PAUSED: shared reservation ledger unavailable: %s",
                     strategy_id,reason);
      last_manager_error=reason;
      SetTradingStatus(strategy_id+" position safety check paused; broker-side SL remains untouched. "+reason);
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
         if(pending.active && pending.intent.intent_id==reservation.intent_id)
            return;
         string unconfirmed="This strategy has a SUBMITTED/UNKNOWN reservation without a broker position ID. The account is halted; review broker history and reconcile before any new trading.";
         if(last_manager_error!=unconfirmed)
           {
            PrintFormat("%s UNCONFIRMED SUBMISSION REQUIRES ACCOUNT HALT AND RECONCILIATION intent=%s state=%d",
                        strategy_id,reservation.intent_id,(int)reservation.state);
            string halt_reason="";
            bool halt_set=g_governor.EnableMasterKillSwitch(
                             "UNCONFIRMED_SUBMISSION_REQUIRES_OPERATOR_REVIEW",halt_reason);
            PrintFormat("%s ORPHAN SUBMISSION ACCOUNT HALT: persisted=%s reason=%s",
                        strategy_id,(halt_set ? "YES" : "NO"),halt_reason);
            if(halt_set)
               last_manager_error=unconfirmed;
           }
         SetTradingStatusThrottled("UNCONFIRMED_SUBMISSION_"+strategy_id,
                                   strategy_id+": "+unconfirmed,30000);
         return;
        }
      last_manager_error="";
      if(has_reservation && reservation.position_identifier>0 &&
         (reservation.state==STR1_RESERVATION_VISIBLE ||
          reservation.state==STR1_RESERVATION_CLOSING ||
          reservation.state==STR1_RESERVATION_UNKNOWN))
        {
         string release_reason="";
         if(g_adapter.ReleaseAfterFlatHistory(reservation.intent_id,
                                              reservation.position_identifier,
                                              g_governor,release_reason))
            PrintFormat("%s FLAT HISTORY RECONCILED intent=%s",
                        strategy_id,reservation.intent_id);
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
      PrintFormat("%s OWNED POSITION HAS NO MATCHING DURABLE RESERVATION symbol=%s magic=%I64u. Keep server SL; investigate manually.",
                  strategy_id,_Symbol,magic);
      return;
     }

   if(reservation.state==STR1_RESERVATION_CLOSING)
      return;
   if(reservation.state!=STR1_RESERVATION_VISIBLE)
      return;

   bool time_exit=(opened_at>0 && now>opened_at &&
                   now-opened_at>(long)max_hold_minutes*60);
   bool reverse_exit=(signal.active &&
                      ((side==POSITION_TYPE_BUY && signal.direction<0) ||
                       (side==POSITION_TYPE_SELL && signal.direction>0)));
   bool tick_profit_exit=false;
   double estimated_net_profit=0.0,profit_exit_threshold=0.0;

   if(strategy_id=="STR1" && PositionSelectByTicket(ticket))
     {
      double live_volume=PositionGetDouble(POSITION_VOLUME);
      double gross_mark_pnl=PositionGetDouble(POSITION_PROFIT)+
                            PositionGetDouble(POSITION_SWAP);
      double estimated_round_trip_cost=STR01CostReservePerLot()*live_volume;
      if(live_volume>0.0 && MathIsValidNumber(gross_mark_pnl) &&
         MathIsValidNumber(estimated_round_trip_cost))
        {
         estimated_net_profit=gross_mark_pnl-estimated_round_trip_cost;
         // Capture a modest fraction of the original stop-risk only after
         // estimated trading costs are covered. This is a dynamic exit,
         // not a broker-side fixed TP.
         profit_exit_threshold=MathMax(estimated_round_trip_cost*0.25,
                                       reservation.risk_currency*InpSTR01ProfitTargetR);
         tick_profit_exit=(estimated_net_profit>=profit_exit_threshold);
        }
     }

   if(!time_exit && !reverse_exit && !tick_profit_exit)
      return;

   string exit_reason=(time_exit ? "MAX_HOLD" :
                       (reverse_exit ? "OPPOSITE_TICK_MOMENTUM" : "DYNAMIC_TICK_PROFIT_EXIT"));
   STR1_ExecutionReport report;
   string close_reason="";
   if(g_adapter.CloseOwnedPositionOnce(reservation.intent_id,g_policy,_Symbol,magic,
                                       ticket,(ulong)InpMaxDeviationPoints,
                                       max_quote_age_seconds,
                                       g_governor,report,close_reason))
     {
      if(strategy_id=="STR1")
         cached_valid_str1=false;
      else
         cached_valid_str2=false;
      PrintFormat("%s EXIT REQUEST ACCEPTED intent=%s ticket=%I64u reason=%s estimated_net=%.2f %s threshold=%.2f",
                  strategy_id,reservation.intent_id,ticket,exit_reason,
                  estimated_net_profit,g_currency,profit_exit_threshold);
     }
   else
      PrintFormat("%s EXIT NOT CONFIRMED intent=%s state=%d reason=%s",
                  strategy_id,reservation.intent_id,(int)report.state,close_reason);
  }

void ManageAllStrategyPositions(void)
  {
   ManageStrategyPosition("STR1",InpSTR01MagicNumber,g_str01_signal,
                          InpSTR01MaxHoldMinutes,InpMaxQuoteAgeSeconds,
                          g_last_str01_reservation_check,g_str01_last_manager_error,
                          g_str01_pending_confirmation);
   ManageStrategyPosition("STR2",InpSTR02MagicNumber,g_str02_signal,
                          InpSTR02MaxHoldMinutes,InpMaxQuoteAgeSeconds,
                          g_last_str02_reservation_check,g_str02_last_manager_error,
                          g_str02_pending_confirmation);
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
      Print("BROKER SYMBOL EXECUTION NOTE: Market Execution uses broker-supported IOC because FOK is unavailable. IOC may partially fill; a partial entry or close remains UNKNOWN, latches shared HALT and requires operator reconciliation. No automatic retry or silent resizing is performed. Broker-selected fill price is checked after execution; server-side SL/TP must be verified.");
   else if(market_execution && entry_execution_compatible)
      Print("BROKER SYMBOL EXECUTION NOTE: Market Execution uses broker-supported FOK. The broker chooses the fill price; Max Entry Deviation is checked against the actual fill after execution and is not a guaranteed pre-fill cap. Any post-fill price/risk breach triggers persistent HALT and manual reconciliation; broker-side SL/TP is required.");
   else if(!entry_execution_compatible)
      PrintFormat("BROKER SYMBOL ENTRY BLOCK: %s",preflight_reason);

   if(!g_tick_buffer.Init(InpTickBufferCapacity))
     {
      PrintFormat("DUAL EA INIT FAILED: could not allocate the requested tick buffer (%d points).",
                  InpTickBufferCapacity);
      return(INIT_FAILED);
     }

   string reason="";
   if(!g_governor.Init(reason))
     {
      PrintFormat("DUAL EA INIT FAILED: shared risk ledger unavailable: %s",reason);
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
                          _Symbol,InpSTR01MagicNumber,
                          "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                          InpUnconfirmedSubmissionGraceSeconds,str01_reason);
         bool str02_ok=g_governor.ReconcileUnconfirmedSubmission(
                          _Symbol,InpSTR02MagicNumber,
                          "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                          InpUnconfirmedSubmissionGraceSeconds,str02_reason);
         PrintFormat("UNCONFIRMED SUBMISSION RECONCILIATION: symbol=%s STR1=%s (%s); STR2=%s (%s)",
                     _Symbol,(str01_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),str01_reason,
                     (str02_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),str02_reason);
         g_maintenance_action_message="Submission reconciliation attempted for "+_Symbol+
                                      ". Read the Experts result for each strategy. Any located position/deal remains reserved until flat history is proven. Turn OFF Reconcile Unconfirmed Submissions and reinitialise.";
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
         g_maintenance_action_message="Emergency halt NOT cleared: "+reason+
                                      ". Resolve the cause, flatten all positions/orders and reconcile all EA reservations first.";
      else
         g_maintenance_action_message="Emergency halt cleared. Turn OFF Clear Persistent Emergency Halt and reinitialise both charts before enabling trading.";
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
      g_policy_update_message="The saved account risk policy is from an older format. With the account flat, master trading OFF and no orders or active reservations, turn ON Apply Updated Risk Settings on one chart.";
     }
   bool risk_policy_rebound=false;
   if(InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity)
     {
      if(InpAllowDemoTrading)
        {
         g_policy_update_required=true;
         g_policy_update_message="Risk settings were NOT applied. Turn OFF Allow DEMO Trading on both charts first.";
         if(InpResetRiskReferenceToCurrentEquity)
            BuildRiskPolicy(previously_bound_reference_equity);
        }
      else if(!g_governor.RebindAccountRiskPolicy(g_policy,
                                                   "REBIND_STR1_ACCOUNT_RISK_POLICY",reason))
        {
         g_policy_update_required=true;
         g_policy_update_message="Risk settings were NOT applied: "+reason+
                                 ". The account must be flat, with no pending orders or active EA reservations.";
         if(InpResetRiskReferenceToCurrentEquity)
            BuildRiskPolicy(previously_bound_reference_equity);
        }
      else
        {
         risk_policy_rebound=true;
         g_policy_update_message="Risk settings applied. Turn OFF both one-time checkboxes and reinitialise both charts before trading.";
         PrintFormat("RISK POLICY APPLIED: saved equity reference=%.2f %s; requested lot=%.2f; risk/trade=%.2f%%; daily loss=%.2f%%; margin=%.2f%%; max positions=%d",
                     g_policy.reference_equity,g_currency,InpSTR02EntryVolumeLots,
                     InpRiskPerTradePercent,InpDailyLossLimitPercent,
                     InpMaxMarginUsePercent,InpMaxOpenPositions);
        }
     }

   g_shared_policy_ready=(!legacy_policy && !g_policy_update_required) || risk_policy_rebound;
   if(!InpApplyUpdatedRiskSettings && !InpResetRiskReferenceToCurrentEquity &&
      policy_binding_exists && !legacy_policy)
     {
      if(!g_governor.CheckAccountRiskPolicyBinding(g_policy,reason))
        {
         g_policy_update_required=true;
         g_shared_policy_ready=false;
         g_policy_update_message="Your editable risk or lot settings differ from the saved account policy. With the account flat, turn OFF master trading, enable Apply Updated Risk Settings on one chart, and reinitialise it.";
         if(reason!="")
            PrintFormat("RISK POLICY UPDATE REQUIRED: %s (%s)",g_policy_update_message,reason);
        }
     }
   if(!g_governor.GetLastStrategyIntentTime(_Symbol,"STR1",InpSTR01MagicNumber,
                                           g_last_str01_entry,reason) ||
      !g_governor.GetLastStrategyIntentTime(_Symbol,"STR2",InpSTR02MagicNumber,
                                           g_last_str02_entry,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: prior strategy cooldown state could not be read: %s",reason);
      return(INIT_FAILED);
     }

   ClearStrategySignal(g_str01_signal,"WAITING_FOR_TICKS");
   ClearStrategySignal(g_str02_signal,"WAITING_FOR_M1_BAR");
   if(!EventSetMillisecondTimer(InpManagementTimerIntervalMilliseconds))
     {
      PrintFormat("DUAL EA INIT FAILED: management timer could not start at %d ms error=%d",
                  InpManagementTimerIntervalMilliseconds,GetLastError());
      return(INIT_FAILED);
     }

   g_initialised=true;
   UpdateStatusPanel();
   PrintFormat("TICKSCALPER DUAL DEMO EA v0.2.0 READY run=%s symbol=%s company=%s server=%s login=%I64d mode=DEMO margin_mode=HEDGING STR01=%s STR02=%s master_trading=%s start=IMMEDIATE_WHEN_PERMISSIONS_AND_SAFETY_CHECKS_PASS",
               InpRunId,_Symbol,g_company,g_server,AccountInfoInteger(ACCOUNT_LOGIN),
               (InpEnableSTR01 ? "ON" : "OFF"),(InpEnableSTR02 ? "ON" : "OFF"),
               (InpAllowDemoTrading ? "ON" : "OFF"));
   Print("TEMPORARY OWNER BUILD: login allowlist and local licence are bypassed only here. Tickmill-Demo, hedging, shared risk limits, broker checks and server-side SL/requested-TP semantics remain verified.");
   PrintFormat("DAILY LOSS LIMIT: %.2f%%; account-currency threshold: %.2f %s. The bound cash threshold stays fixed until an explicit flat-account policy rebind.",
               InpDailyLossLimitPercent,g_policy.max_daily_loss_currency,g_currency);
   PrintFormat("RISK REFERENCE EQUITY: %.2f %s. The shared currency risk limits remain fixed to this saved reference until an explicit rebind.",g_policy.reference_equity,g_currency);
   PrintFormat("BASIC/PRESET SETTINGS: STR-01 sizing=RISK_BASED(max %.2f lots); STR-02 requested volume=%.2f lots; risk/trade=%.2f%% (%.2f %s); daily stop=%.2f%% (%.2f %s); max margin=%.2f%%; max positions=%d; total/symbol/strategy risk=%.2f/%.2f/%.2f%%; quote age=%d sec; intent lifetime=%d sec; position confirmation timeout=%d sec; management timer=%d ms; STR-01 tick lookback=%d changes; costs reviewed=%s; reserve=%.2f %s per 1.00 lot",
               InpSTR01MaxOrderVolumeLots,InpSTR02EntryVolumeLots,InpRiskPerTradePercent,g_policy.max_trade_risk_currency,g_currency,
               InpDailyLossLimitPercent,g_policy.max_daily_loss_currency,g_currency,
               InpMaxMarginUsePercent,InpMaxOpenPositions,InpTotalOpenRiskPercent,
               InpPerSymbolRiskPercent,InpPerStrategyRiskPercent,
               InpMaxQuoteAgeSeconds,InpOrderIntentLifetimeSeconds,
               InpPositionConfirmationTimeoutSeconds,InpManagementTimerIntervalMilliseconds,
               InpSTR01LookbackChanges,(InpBrokerCostsReviewed ? "YES" : "NO"),
               InpTradingCostReservePerLot,g_currency);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_initialised=false;
   Comment("");
   if(g_str01_pending_confirmation.active || g_str02_pending_confirmation.active)
      PrintFormat("EA REMOVED WITH UNCONFIRMED SUBMISSION: STR1=%s intent=%s; STR2=%s intent=%s. Reconcile broker order/deal history before clearing the durable reservation.",
                  (g_str01_pending_confirmation.active ? "YES" : "NO"),
                  g_str01_pending_confirmation.intent.intent_id,
                  (g_str02_pending_confirmation.active ? "YES" : "NO"),
                  g_str02_pending_confirmation.intent.intent_id);
   PrintFormat("TICKSCALPER DUAL DEMO EA STOPPED symbol=%s reason=%d. Existing positions retain broker-side protection; reconcile them before removing the test EA permanently.",
               _Symbol,reason);
  }

void OnTick(void)
  {
   if(!g_initialised || !TerminalInfoInteger(TERMINAL_CONNECTED))
      return;

   CheckPendingTradeConfirmations();

   MqlTick tick;
   ZeroMemory(tick);
   if(!SymbolInfoTick(_Symbol,tick))
      return;
   if(g_tick_buffer.Add(tick))
      g_quote_sequence++;

   EvaluateSTR01();
   // Existing STR-01 positions are managed before another entry can be sent.
   // This keeps profit harvesting, reversals and time exits on incoming ticks.
   ManageAllStrategyPositions();

   TryOpenStrategyTrade("STR1",InpSTR01MagicNumber,g_str01_signal,
                        InpSTR01StopRmsMultiplier,0.0,
                        InpSTR01CooldownSeconds,g_last_str01_entry,
                        g_str01_pending_confirmation);
   // STR-02 remains based on its most recent completed M1 bar.
   TryOpenStrategyTrade("STR2",InpSTR02MagicNumber,g_str02_signal,
                        InpSTR02StopATRMultiple,InpSTR02TargetATRMultiple,
                        InpSTR02CooldownSeconds,g_last_str02_entry,
                        g_str02_pending_confirmation);
  }

void OnTimer(void)
  {
   if(!g_initialised || !TerminalInfoInteger(TERMINAL_CONNECTED))
      return;

   CheckPendingTradeConfirmations();
   EvaluateSTR02();
   // STR-02, shared-policy refresh and owned-position management use the
   // editable millisecond timer; pending fill checks also run on incoming ticks.
   EvaluateSTR01();
   if(InpAllowDemoTrading)
      RefreshSharedRiskPolicy();
   ManageAllStrategyPositions();

   // Entry submissions are deliberately excluded from OnTimer. Cached
   // SymbolInfoTick data can age between market ticks; only OnTick enters.
   if(InpClearPersistentEmergencyHalt || InpReconcileUnconfirmedSubmissions ||
      g_maintenance_action_message!="")
      SetTradingStatus(g_maintenance_action_message!="" ? g_maintenance_action_message :
                       "One-time submission/HALT maintenance is active. Turn OFF its checkbox and reinitialise both charts before trading.");
   else if(InpApplyUpdatedRiskSettings || InpResetRiskReferenceToCurrentEquity || g_policy_update_required)
      SetTradingStatus(g_policy_update_message!="" ? g_policy_update_message :
                       "Risk settings must be applied while master trading is OFF and the account is flat.");
   else if(!InpAllowDemoTrading)
      SetTradingStatus("Master trading is OFF. Turn ON 'Allow DEMO Trading' on both charts only when ready.");
   else
     {
      string permission_reason="";
      if(!TradingPermissionsReady(permission_reason))
         SetTradingStatus(permission_reason);
      else if(!InpBrokerCostsReviewed)
         SetTradingStatus("Broker costs are not confirmed. Enter the reserve and mark Broker Costs Reviewed.");
      else if(!g_shared_policy_ready)
         SetTradingStatus("Shared account risk policy is not ready. Check the Experts log.");
     }
   UpdateStatusPanel();
  }
//+------------------------------------------------------------------+
