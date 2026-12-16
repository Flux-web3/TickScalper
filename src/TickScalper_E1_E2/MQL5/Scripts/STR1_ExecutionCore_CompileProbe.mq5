//+------------------------------------------------------------------+
//| STR1_ExecutionCore_CompileProbe.mq5                               |
//| Compile/runtime metadata probe only; sends no orders.              |
//+------------------------------------------------------------------+
#property strict
#property version "1.020"
#property script_show_inputs
#property description "Compile probe for E1/E2 shared execution core; no trade calls."

#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>

input string InpEURUSDSymbol="EURUSD";
input string InpXAUUSDSymbol="XAUUSD";
input long InpExpectedAccountLogin=0; // Optional local confirmation; no login value is printed or stored

void PrintSymbolProfile(const string symbol)
  {
   Print("STR1 E1/E2 SYMBOL PROFILE BEGIN symbol=",symbol);
   if(symbol=="")
     {
      Print("STR1 E1/E2 SYMBOL PROFILE SKIP: empty symbol input");
      return;
     }
   ResetLastError();
   if(!SymbolSelect(symbol,true))
     {
      Print("STR1 E1/E2 SYMBOL PROFILE FAILED symbol=",symbol,
            " SymbolSelect_error=",GetLastError());
      return;
     }

   MqlTick tick;
   ZeroMemory(tick);
   bool tick_ok=SymbolInfoTick(symbol,tick);
   double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   double volume_min=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double volume_max=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
   double volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double spread_points=0.0;
   if(tick_ok && point>0.0)
      spread_points=(tick.ask-tick.bid)/point;

   Print("STR1 E1/E2 SYMBOL PROFILE symbol=",symbol,
         " selected=",SymbolInfoInteger(symbol,SYMBOL_SELECT),
         " trade_mode=",SymbolInfoInteger(symbol,SYMBOL_TRADE_MODE),
         " execution_mode=",SymbolInfoInteger(symbol,SYMBOL_TRADE_EXEMODE),
         " filling_flags=",SymbolInfoInteger(symbol,SYMBOL_FILLING_MODE),
         " order_flags=",SymbolInfoInteger(symbol,SYMBOL_ORDER_MODE),
         " point=",DoubleToString(point,10),
         " tick_size=",DoubleToString(tick_size,10),
         " volume_min=",DoubleToString(volume_min,8),
         " volume_max=",DoubleToString(volume_max,8),
         " volume_step=",DoubleToString(volume_step,8),
         " stops_level_points=",SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL),
         " freeze_level_points=",SymbolInfoInteger(symbol,SYMBOL_TRADE_FREEZE_LEVEL),
         " tick_ok=",tick_ok,
         " bid=",DoubleToString(tick.bid,10),
         " ask=",DoubleToString(tick.ask,10),
         " spread_points=",DoubleToString(spread_points,2));
   Print("STR1 E1/E2 SYMBOL PROFILE END symbol=",symbol);
  }

void OnStart()
  {
   CSTR1AccountRiskGovernor governor;
   CSTR1ExecutionAdapter adapter;
   string reason="";

   // This initializes/validates the account-scoped ledger only. It does not
   // bind a risk policy, evaluate a TradeIntent, create a reservation or send.
   if(!governor.Init(reason))
     {
      Print("STR1 E1/E2 COMPILE PROBE: governor init failed: ",reason);
      return;
     }

   bool login_configured=(InpExpectedAccountLogin>0);
   bool login_matches=(login_configured && (long)AccountInfoInteger(ACCOUNT_LOGIN)==InpExpectedAccountLogin);
   Print("STR1 E1/E2 COMPILE PROBE PASS: schema=",STR1_EXEC_SCHEMA_VERSION,
         " contract=",STR1_EXEC_CONTRACT_VERSION,
         " company=",AccountInfoString(ACCOUNT_COMPANY),
         " server=",AccountInfoString(ACCOUNT_SERVER),
         " login_configured=",login_configured,
         " login_matches=",login_matches,
         " mode=",AccountInfoInteger(ACCOUNT_TRADE_MODE),
         " account_currency=",AccountInfoString(ACCOUNT_CURRENCY),
         " equity=",DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2),
         " margin=",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN),2),
         " adapter_object_ready=true",
         " order_execution=NOT_CALLED");

   PrintSymbolProfile(InpEURUSDSymbol);
   PrintSymbolProfile(InpXAUUSDSymbol);

   Print("STR1 E1/E2 COMPILE PROBE COMPLETE: metadata only; no TradeIntent,",
         " no risk reservation, no OrderCheck, no OrderSend, no close call.");
  }
//+------------------------------------------------------------------+
