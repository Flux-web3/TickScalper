//+------------------------------------------------------------------+
//| TickScalper Dual Strategy DEMO EA v0.1.0                         |
//| STR-01 + STR-02 independent trading; Tickmill DEMO / hedging only |
//+------------------------------------------------------------------+
#property strict
#property version   "1.000"
#property description "Independent STR-01 and STR-02 Tickmill DEMO trader. Temporary owner-test build; not community or LIVE approved."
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

input group "01 - Trading (Tickmill DEMO only)"
input bool   InpAllowDemoTrading=false; // Main ON/OFF switch. Keep OFF until both charts and all settings are checked.
input bool   InpEnableSTR01=true;       // Allow Strategy 1 (tick momentum) to trade.
input bool   InpEnableSTR02=true;       // Allow Strategy 2 (M1 session momentum) to trade.
input double InpEntryVolumeLots=0.01;   // Requested size per entry. The EA will NEVER exceed 0.01 lots.
input double InpRiskPerTradePercent=0.25; // Maximum planned loss for one trade, as % of saved account reference.
input double InpDailyLossLimitPercent=10.00; // Daily account loss stop. Editable above 0% up to 10%; 10% is the hard maximum.
input double InpMaxMarginUsePercent=4.00; // Maximum margin used by this EA, as % of saved reference equity. Hard maximum 4%.
input int    InpMaxOpenPositions=4;       // Maximum combined EA positions across both symbols. Hard maximum 4.
input bool   InpBrokerCostsReviewed=false; // Turn ON only after checking the cost estimate below for this exact Tickmill account.
input double InpTradingCostReservePerLot=0.0; // Total extra commission/swap/fees/slippage per 1.00 lot, in account currency. Use 0 only if confirmed free.
input bool   InpResetRiskReferenceToCurrentEquity=false; // One-time reset only: flat account, no orders, master OFF. Set back to false afterwards.

// Technical strategy thresholds and IDs are intentionally hidden from the normal Inputs tab.
// Change these only through a reviewed source update.
const string InpRunId="OWNER_DEMO_TEST_01";
const ulong  InpSTR01MagicNumber=8600101;
const ulong  InpSTR02MagicNumber=8600201;
const double InpTotalOpenRiskPercent=1.00;
const double InpPerSymbolRiskPercent=0.75;
const double InpPerStrategyRiskPercent=0.75;
const int    InpMaxDeviationPoints=5;
const int    InpMaxSpreadPoints=50;
const int    InpMaxQuoteAgeSeconds=3;
const int    InpSTR01LookbackChanges=20;
const double InpSTR01MinDisplacementTicks=10.0;
const double InpSTR01MinDirectionalPersistence=0.65;
const double InpSTR01MaxSpreadTicks=25.0;
const long   InpSTR01MaxIntertickGapMs=15000;
const long   InpSTR01MaxFeatureHorizonMs=15000;
const int    InpSTR01CooldownSeconds=10;
const double InpSTR01StopATRMultiple=1.50;
const double InpSTR01TargetATRMultiple=2.00;
const int    InpSTR01MaxHoldMinutes=10;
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

struct SStrategySignal
  {
   bool     active;
   int      direction;
   double   atr;
   datetime signal_time;
   string   reason;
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


void SetTradingStatus(const string reason)
  {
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
   panel+="Requested size: "+DoubleToString(InpEntryVolumeLots,2)+" lot (0.01 hard cap)";
   panel+=" | Risk/trade: "+DoubleToString(InpRiskPerTradePercent,2)+"%";
   panel+=" | Daily stop: "+DoubleToString(InpDailyLossLimitPercent,2)+"%\n";
   panel+="Risk reference: "+DoubleToString(g_policy.reference_equity,2)+" "+g_currency;
   panel+=" | Daily cash stop: "+DoubleToString(g_policy.max_daily_loss_currency,2)+" "+g_currency+"\n";
   panel+="EA-owned positions: "+(string)CountTickScalperPositions()+" / "+(string)InpMaxOpenPositions+"\n";
   panel+="Broker costs reviewed: "+(InpBrokerCostsReviewed ? "YES" : "NO");
   panel+=" | Reserve: "+DoubleToString(InpTradingCostReservePerLot,2)+" "+g_currency+" per 1.00 lot\n";
   panel+="STR-01 signal: "+(g_str01_signal.active ? "CANDIDATE" : g_str01_signal.reason)+"\n";
   panel+="STR-02 signal: "+(g_str02_signal.active ? "CANDIDATE" : g_str02_signal.reason)+"\n";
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

bool ValidInputs(void)
  {
   if(InpRunId=="" || StringLen(InpRunId)>40 ||
      InpSTR01MagicNumber==0 || InpSTR02MagicNumber==0 ||
      InpSTR01MagicNumber==InpSTR02MagicNumber ||
      !MathIsValidNumber(InpEntryVolumeLots) ||
      InpEntryVolumeLots<=0.0 || InpEntryVolumeLots>0.01 ||
      !MathIsValidNumber(InpRiskPerTradePercent) ||
      InpRiskPerTradePercent<=0.0 || InpRiskPerTradePercent>1.0 ||
      !MathIsValidNumber(InpDailyLossLimitPercent) ||
      InpDailyLossLimitPercent<=0.0 || InpDailyLossLimitPercent>10.0 ||
      !MathIsValidNumber(InpMaxMarginUsePercent) ||
      InpMaxMarginUsePercent<=0.0 || InpMaxMarginUsePercent>4.0 ||
      InpMaxOpenPositions<1 || InpMaxOpenPositions>4 ||
      !MathIsValidNumber(InpTradingCostReservePerLot) ||
      InpTradingCostReservePerLot<0.0 ||
      InpSTR01LookbackChanges<2 || InpSTR01LookbackChanges>512 ||
      InpSTR02LookbackM1Bars<4 || InpSTR02LookbackM1Bars>120 ||
      InpSTR01CooldownSeconds<0 || InpSTR02CooldownSeconds<0 ||
      InpSTR01MaxHoldMinutes<1 || InpSTR02MaxHoldMinutes<1 ||
      InpMaxSpreadPoints<1 || InpMaxQuoteAgeSeconds<1 || InpMaxQuoteAgeSeconds>10 ||
      InpMaxDeviationPoints<0 ||
      !MathIsValidNumber(InpSTR01StopATRMultiple) || InpSTR01StopATRMultiple<=0.0 ||
      !MathIsValidNumber(InpSTR01TargetATRMultiple) || InpSTR01TargetATRMultiple<=0.0 ||
      !MathIsValidNumber(InpSTR02StopATRMultiple) || InpSTR02StopATRMultiple<=0.0 ||
      !MathIsValidNumber(InpSTR02TargetATRMultiple) || InpSTR02TargetATRMultiple<=0.0 ||
      !MathIsValidNumber(InpSTR01MinDisplacementTicks) || InpSTR01MinDisplacementTicks<=0.0 ||
      !MathIsValidNumber(InpSTR01MinDirectionalPersistence) ||
      InpSTR01MinDirectionalPersistence<0.0 || InpSTR01MinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(InpSTR01MaxSpreadTicks) || InpSTR01MaxSpreadTicks<=0.0 ||
      InpSTR01MaxIntertickGapMs<=0 || InpSTR01MaxFeatureHorizonMs<=0 ||
      !MathIsValidNumber(InpSTR02MinImpulseATR) || InpSTR02MinImpulseATR<=0.0 ||
      !MathIsValidNumber(InpSTR02MinDirectionalEfficiency) ||
      InpSTR02MinDirectionalEfficiency<=0.0 || InpSTR02MinDirectionalEfficiency>1.0 ||
      InpSTR02SessionStartHour<0 || InpSTR02SessionStartHour>23 ||
      InpSTR02SessionEndHour<0 || InpSTR02SessionEndHour>23)
      return(false);

   if(!InpEnableSTR01 && !InpEnableSTR02)
      return(false);
   return(true);
  }
bool CalculateATR(const string symbol,const int period,double &atr)
  {
   atr=0.0;
   if(period<2 || period>100)
      return(false);
   MqlRates bars[];
   ArraySetAsSeries(bars,true);
   int needed=period+1;
   int copied=CopyRates(symbol,PERIOD_M1,1,needed,bars);
   if(copied<needed)
      return(false);

   double sum=0.0;
   for(int i=0;i<period;i++)
     {
      double range=bars[i].high-bars[i].low;
      range=MathMax(range,MathAbs(bars[i].high-bars[i+1].close));
      range=MathMax(range,MathAbs(bars[i].low-bars[i+1].close));
      if(!MathIsValidNumber(range) || range<=0.0)
         return(false);
      sum+=range;
     }
   atr=sum/(double)period;
   return(MathIsValidNumber(atr) && atr>0.0);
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

bool BuildProtectivePrices(const int direction,const double atr,
                           const double stop_multiple,const double target_multiple,
                           double &stop_loss,double &take_profit)
  {
   stop_loss=0.0;
   take_profit=0.0;
   if((direction!=1 && direction!=-1) ||
      !MathIsValidNumber(atr) || atr<=0.0)
      return(false);

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.bid<=0.0 || tick.ask<tick.bid)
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

void BuildRiskPolicy(const double reference_equity)
  {
   double equity=reference_equity;
   g_policy.reference_equity=reference_equity;
   double max_trade_pct=InpRiskPerTradePercent;
   g_policy.policy_id="TS_DUAL_DEMO_V010";
   g_policy.expected_company=g_company;
   g_policy.expected_server="Tickmill-Demo";
   g_policy.expected_account_currency=g_currency;
   g_policy.expected_account_login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   g_policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   g_policy.master_enabled=InpAllowDemoTrading;
   g_policy.max_trade_risk_currency=equity*max_trade_pct/100.0;
   g_policy.max_order_volume_lots=0.01;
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

   double atr=0.0;
   if(!CalculateATR(_Symbol,14,atr))
     {
      g_str01_signal.reason="M1_ATR_NOT_READY";
      return;
     }
   g_str01_signal.active=true;
   g_str01_signal.direction=(g_str01_core_decision.direction==STR1_BUY ? 1 : -1);
   g_str01_signal.atr=atr;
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
                          const int cooldown_seconds,datetime &last_entry)
  {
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
   if(!SymbolInfoTick(_Symbol,tick) || tick.time<=0 ||
      (long)now-(long)tick.time<0 ||
      (long)now-(long)tick.time>InpMaxQuoteAgeSeconds)
     {
      PrintFormat("%s ENTRY BLOCKED: quote is stale or unavailable.",strategy_id);
      return;
     }

   double stop_loss=0.0,take_profit=0.0;
   if(!BuildProtectivePrices(signal.direction,signal.atr,stop_multiple,target_multiple,
                             stop_loss,take_profit))
     {
      PrintFormat("%s ENTRY BLOCKED: protective SL/TP could not be calculated.",strategy_id);
      return;
     }

   // Both charts use the same saved reference for their cash-risk budget.
   double risk_budget=g_policy.reference_equity*InpRiskPerTradePercent/100.0;
   if(!MathIsValidNumber(risk_budget) || risk_budget<=0.0)
     {
      SetTradingStatus(strategy_id+" entry blocked: the saved per-trade risk budget is invalid.");
      return;
     }

   // Explain a minimum-lot trade that cannot fit inside the selected risk limit.
   double broker_min_lots=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   if(!MathIsValidNumber(broker_min_lots) || broker_min_lots<=0.0)
     {
      SetTradingStatus(strategy_id+" entry blocked: the broker minimum lot size could not be read.");
      return;
     }
   if(broker_min_lots>InpEntryVolumeLots+0.00000001)
     {
      SetTradingStatus(strategy_id+" entry blocked: broker minimum is "+DoubleToString(broker_min_lots,2)+
                       " lots, above your "+DoubleToString(InpEntryVolumeLots,2)+
                       "-lot setting and the 0.01-lot hard cap.");
      return;
     }
   MqlTick risk_tick;
   ZeroMemory(risk_tick);
   if(!SymbolInfoTick(_Symbol,risk_tick) || risk_tick.bid<=0.0 || risk_tick.ask<=risk_tick.bid)
     {
      SetTradingStatus(strategy_id+" entry blocked: a current quote is required to estimate minimum-lot risk.");
      return;
     }
   ENUM_ORDER_TYPE minimum_order_type=(signal.direction>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   double minimum_entry=(signal.direction>0 ? risk_tick.ask : risk_tick.bid);
   double minimum_loss=0.0;
   if(!OrderCalcProfit(minimum_order_type,_Symbol,broker_min_lots,minimum_entry,stop_loss,minimum_loss) ||
      !MathIsValidNumber(minimum_loss) || minimum_loss>=0.0)
     {
      SetTradingStatus(strategy_id+" entry blocked: MT5 could not calculate the broker minimum-lot loss at the proposed stop.");
      return;
     }
   double minimum_total_risk=MathAbs(minimum_loss)+InpTradingCostReservePerLot*broker_min_lots;
   if(minimum_total_risk>risk_budget+0.01)
     {
      SetTradingStatus(strategy_id+" entry blocked: broker minimum "+DoubleToString(broker_min_lots,2)+
                       " lots risks about "+DoubleToString(minimum_total_risk,2)+" "+g_currency+
                       ", above your per-trade allowance of "+DoubleToString(risk_budget,2)+" "+g_currency+
                       ". The EA will not increase your risk or lot size to force this trade.");
      return;
     }

   STR1_TradeIntent intent;
   intent.strategy_id=strategy_id;
   intent.strategy_version="0.1.0";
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
   intent.take_profit_price=take_profit;
   intent.max_risk_account_currency=risk_budget;
   intent.max_spread_points=InpMaxSpreadPoints;
   intent.max_quote_age_seconds=InpMaxQuoteAgeSeconds;
   intent.created_at=now;
   intent.expires_at=now+10;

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
   ulong position_identifier=0;
   bool visible=false;
   for(int attempt=0;attempt<10;attempt++)
     {
      if(g_adapter.ConfirmPositionVisible(intent,g_policy,decision,g_governor,
                                          position_identifier,reason))
        {
         visible=true;
         break;
        }
      if(reason!="POSITION_NOT_VISIBLE_YET")
         break;
      Sleep(100);
     }

   if(!visible)
     {
      string state_reason="";
      g_governor.MarkUnknown(intent.intent_id,state_reason);
      string halt_reason="";
      g_governor.EnableMasterKillSwitch("DUAL_EA_FILL_CONFIRMATION_NOT_COMPLETED",halt_reason);
      PrintFormat("%s FILL REQUIRES MANUAL RECONCILIATION intent=%s reason=%s halt=%s",
                  strategy_id,intent.intent_id,reason,halt_reason);
      return;
     }

   PrintFormat("%s POSITION CONFIRMED intent=%s symbol=%s side=%s magic=%I64u position_id=%I64u lots=%.2f SL=%.*f TP=%.*f",
               strategy_id,intent.intent_id,_Symbol,
               (signal.direction>0 ? "BUY" : "SELL"),magic,position_identifier,
               decision.approved_volume,_Digits,stop_loss,_Digits,take_profit);
   SetTradingStatus("");
  }

void ManageStrategyPosition(const string strategy_id,const ulong magic,
                            const SStrategySignal &signal,const int max_hold_minutes,
                            const int max_spread_points,
                            datetime &last_reservation_check,string &last_manager_error)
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
      return; // Empty-symbol reconciliation runs every five seconds, not every market tick.
   last_reservation_check=now;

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
         PrintFormat("%s POSITION MANAGEMENT PAUSED: shared reservation ledger unavailable: %s",
                     strategy_id,reason);
      last_manager_error=reason;
      SetTradingStatus(strategy_id+" position safety check paused; broker-side SL/TP remain untouched. "+reason);
      return;
     }

   if(last_manager_error!="" && !has_position &&
      StringFind(g_last_trading_status,strategy_id+" position safety check paused")==0)
      SetTradingStatus("");
   last_manager_error="";
   if(!has_position)
     {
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
                   now-opened_at>max_hold_minutes*60);
   bool reverse_exit=(signal.active &&
                      ((side==POSITION_TYPE_BUY && signal.direction<0) ||
                       (side==POSITION_TYPE_SELL && signal.direction>0)));
   if(!time_exit && !reverse_exit)
      return;

   STR1_ExecutionReport report;
   string close_reason="";
   if(g_adapter.CloseOwnedPositionOnce(reservation.intent_id,g_policy,_Symbol,magic,
                                       ticket,(ulong)InpMaxDeviationPoints,
                                       max_spread_points,g_governor,report,close_reason))
      PrintFormat("%s EXIT REQUEST ACCEPTED intent=%s ticket=%I64u reason=%s",
                  strategy_id,reservation.intent_id,ticket,
                  (time_exit ? "MAX_HOLD" : "OPPOSITE_SIGNAL"));
   else
      PrintFormat("%s EXIT NOT CONFIRMED intent=%s state=%d reason=%s",
                  strategy_id,reservation.intent_id,(int)report.state,close_reason);
  }

void ManageAllStrategyPositions(void)
  {
   ManageStrategyPosition("STR1",InpSTR01MagicNumber,g_str01_signal,
                          InpSTR01MaxHoldMinutes,InpMaxSpreadPoints,
                          g_last_str01_reservation_check,g_str01_last_manager_error);
   ManageStrategyPosition("STR2",InpSTR02MagicNumber,g_str02_signal,
                          InpSTR02MaxHoldMinutes,InpMaxSpreadPoints,
                          g_last_str02_reservation_check,g_str02_last_manager_error);
  }

int OnInit(void)
  {
   if(!ValidInputs() || !IsSupportedSymbol(_Symbol))
     {
      Print("DUAL EA INIT FAILED: invalid inputs or unsupported symbol. Attach to exact EURUSD/XAUUSD Market Watch symbols.");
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
   if(!g_tick_buffer.Init(2048))
     {
      Print("DUAL EA INIT FAILED: tick buffer allocation failed.");
      return(INIT_FAILED);
     }

   string reason="";
   if(!g_governor.Init(reason))
     {
      PrintFormat("DUAL EA INIT FAILED: shared risk ledger unavailable: %s",reason);
      return(INIT_FAILED);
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
   // An explicit rebind starts a new reference point using current equity.
   // Otherwise, reuse the saved reference so a restart does not change the
   // daily-loss cash limit after account equity has moved.
   if(InpResetRiskReferenceToCurrentEquity)
      reference_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(!InpResetRiskReferenceToCurrentEquity && !policy_binding_exists)
      reference_equity=AccountInfoDouble(ACCOUNT_BALANCE);
   if(!MathIsValidNumber(reference_equity) || reference_equity<=0.0)
     {
      Print("DUAL EA INIT FAILED: reference equity is unavailable.");
      return(INIT_FAILED);
     }
   BuildRiskPolicy(reference_equity);
   if(legacy_policy && !InpResetRiskReferenceToCurrentEquity)
      Print("RISK POLICY UPDATE REQUIRED: the saved policy is an older format. Rebind once while flat before enabling new entries.");
   if(InpResetRiskReferenceToCurrentEquity)
     {
      if(InpAllowDemoTrading)
        {
         Print("DUAL EA INIT FAILED: turn OFF Allow DEMO Trading before resetting the saved risk reference.");
         return(INIT_FAILED);
        }
      if(!g_governor.RebindAccountRiskPolicy(g_policy,
                                             "REBIND_STR1_ACCOUNT_RISK_POLICY",reason))
        {
         PrintFormat("DUAL EA INIT FAILED: risk-policy rebind refused: %s",reason);
         return(INIT_FAILED);
        }
     }

   g_shared_policy_ready=(!legacy_policy || InpResetRiskReferenceToCurrentEquity);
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
   if(!EventSetTimer(1))
     {
      PrintFormat("DUAL EA INIT FAILED: one-second timer could not start error=%d",GetLastError());
      return(INIT_FAILED);
     }

   g_initialised=true;
   UpdateStatusPanel();
   PrintFormat("TICKSCALPER DUAL DEMO EA v0.1.0 READY run=%s symbol=%s company=%s server=%s login=%I64d mode=DEMO margin_mode=HEDGING STR01=%s STR02=%s master_trading=%s start=IMMEDIATE_WHEN_PERMISSIONS_AND_SAFETY_CHECKS_PASS",
               InpRunId,_Symbol,g_company,g_server,AccountInfoInteger(ACCOUNT_LOGIN),
               (InpEnableSTR01 ? "ON" : "OFF"),(InpEnableSTR02 ? "ON" : "OFF"),
               (InpAllowDemoTrading ? "ON" : "OFF"));
   Print("TEMPORARY OWNER BUILD: login allowlist and local licence are bypassed only here. Tickmill-Demo, hedging, shared risk limits, broker checks and server-side SL/TP remain enforced.");
   PrintFormat("DAILY LOSS LIMIT: %.2f%%; account-currency threshold: %.2f %s. The bound cash threshold stays fixed until an explicit flat-account policy rebind.",
               InpDailyLossLimitPercent,g_policy.max_daily_loss_currency,g_currency);
   PrintFormat("RISK REFERENCE EQUITY: %.2f %s. The shared currency risk limits remain fixed to this saved reference until an explicit rebind.",g_policy.reference_equity,g_currency);
   PrintFormat("OWNER SETTINGS: volume=%.2f lots; risk/trade=%.2f%%; daily stop=%.2f%%; max margin=%.2f%%; max positions=%d; broker costs reviewed=%s",
               InpEntryVolumeLots,InpRiskPerTradePercent,InpDailyLossLimitPercent,
               InpMaxMarginUsePercent,InpMaxOpenPositions,
               (InpBrokerCostsReviewed ? "YES" : "NO"));
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_initialised=false;
   Comment("");
   PrintFormat("TICKSCALPER DUAL DEMO EA STOPPED symbol=%s reason=%d. Existing positions retain broker-side SL/TP; reconcile them before removing the test EA permanently.",
               _Symbol,reason);
  }

void OnTick(void)
  {
   if(!g_initialised || !TerminalInfoInteger(TERMINAL_CONNECTED))
      return;

   MqlTick tick;
   ZeroMemory(tick);
   if(!SymbolInfoTick(_Symbol,tick))
      return;
   if(g_tick_buffer.Add(tick))
      g_quote_sequence++;

   EvaluateSTR01();
   TryOpenStrategyTrade("STR1",InpSTR01MagicNumber,g_str01_signal,
                        InpSTR01StopATRMultiple,InpSTR01TargetATRMultiple,
                        InpSTR01CooldownSeconds,g_last_str01_entry);
  }

void OnTimer(void)
  {
   if(!g_initialised || !TerminalInfoInteger(TERMINAL_CONNECTED))
      return;

   EvaluateSTR02();
   // Refresh STR-01 and manage positions once per timer event, not on every market tick.
   EvaluateSTR01();
   if(InpAllowDemoTrading)
      RefreshSharedRiskPolicy();
   ManageAllStrategyPositions();

   TryOpenStrategyTrade("STR1",InpSTR01MagicNumber,g_str01_signal,
                        InpSTR01StopATRMultiple,InpSTR01TargetATRMultiple,
                        InpSTR01CooldownSeconds,g_last_str01_entry);
   TryOpenStrategyTrade("STR2",InpSTR02MagicNumber,g_str02_signal,
                        InpSTR02StopATRMultiple,InpSTR02TargetATRMultiple,
                        InpSTR02CooldownSeconds,g_last_str02_entry);
   if(!InpAllowDemoTrading)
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
