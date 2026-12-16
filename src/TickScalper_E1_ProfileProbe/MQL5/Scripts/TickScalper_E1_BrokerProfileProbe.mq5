//+------------------------------------------------------------------+
//| TickScalper_E1_BrokerProfileProbe.mq5                            |
//| Read-only Tickmill broker/account profile probe.                 |
//| Does not check, submit, modify, or close any trade.               |
//+------------------------------------------------------------------+
#property strict
#property version   "1.000"
#property script_show_inputs
#property description "TickScalper E1 broker profile probe. Read-only; no trade requests."

input group "Exact Market Watch symbols"
input string InpEURUSDSymbol="EURUSD"; // Include broker suffix if present
input string InpXAUUSDSymbol="XAUUSD"; // Include broker suffix if present

string AccountTradeModeName(const long mode)
  {
   if(mode==ACCOUNT_TRADE_MODE_DEMO) return "DEMO";
   if(mode==ACCOUNT_TRADE_MODE_CONTEST) return "CONTEST";
   if(mode==ACCOUNT_TRADE_MODE_REAL) return "REAL";
   return "UNKNOWN";
  }

string AccountMarginModeName(const long mode)
  {
   if(mode==ACCOUNT_MARGIN_MODE_RETAIL_NETTING) return "RETAIL_NETTING";
   if(mode==ACCOUNT_MARGIN_MODE_EXCHANGE) return "EXCHANGE";
   if(mode==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING) return "RETAIL_HEDGING";
   return "UNKNOWN";
  }

string SymbolTradeModeName(const long mode)
  {
   if(mode==SYMBOL_TRADE_MODE_DISABLED) return "DISABLED";
   if(mode==SYMBOL_TRADE_MODE_LONGONLY) return "LONG_ONLY";
   if(mode==SYMBOL_TRADE_MODE_SHORTONLY) return "SHORT_ONLY";
   if(mode==SYMBOL_TRADE_MODE_CLOSEONLY) return "CLOSE_ONLY";
   if(mode==SYMBOL_TRADE_MODE_FULL) return "FULL";
   return "UNKNOWN";
  }

string SymbolExecutionModeName(const long mode)
  {
   if(mode==SYMBOL_TRADE_EXECUTION_REQUEST) return "REQUEST";
   if(mode==SYMBOL_TRADE_EXECUTION_INSTANT) return "INSTANT";
   if(mode==SYMBOL_TRADE_EXECUTION_MARKET) return "MARKET";
   if(mode==SYMBOL_TRADE_EXECUTION_EXCHANGE) return "EXCHANGE";
   return "UNKNOWN";
  }

string FillingModesText(const long flags)
  {
   string value="";
   if((flags & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK) value+="FOK ";
   if((flags & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC) value+="IOC ";
   if((flags & SYMBOL_FILLING_BOC)==SYMBOL_FILLING_BOC) value+="BOC ";
   if(value=="") value="NONE";
   return value;
  }

string OrderModesText(const long flags)
  {
   string value="";
   if((flags & SYMBOL_ORDER_MARKET)==SYMBOL_ORDER_MARKET) value+="MARKET ";
   if((flags & SYMBOL_ORDER_LIMIT)==SYMBOL_ORDER_LIMIT) value+="LIMIT ";
   if((flags & SYMBOL_ORDER_STOP)==SYMBOL_ORDER_STOP) value+="STOP ";
   if((flags & SYMBOL_ORDER_STOP_LIMIT)==SYMBOL_ORDER_STOP_LIMIT) value+="STOP_LIMIT ";
   if((flags & SYMBOL_ORDER_SL)==SYMBOL_ORDER_SL) value+="SL ";
   if((flags & SYMBOL_ORDER_TP)==SYMBOL_ORDER_TP) value+="TP ";
   if((flags & SYMBOL_ORDER_CLOSEBY)==SYMBOL_ORDER_CLOSEBY) value+="CLOSE_BY ";
   if(value=="") value="NONE";
   return value;
  }

void PrintSymbolProfile(const string symbol)
  {
   Print("TICKSCALPER E1 PROFILE BEGIN symbol=",symbol);
   if(symbol=="")
     {
      Print("TICKSCALPER E1 PROFILE SKIP: symbol input is empty");
      return;
     }

   ResetLastError();
   if(!SymbolSelect(symbol,true))
     {
      Print("TICKSCALPER E1 PROFILE FAILED symbol=",symbol,
            " reason=SYMBOL_SELECT_FAILED error=",GetLastError());
      return;
     }

   MqlTick tick;
   ZeroMemory(tick);
   bool tick_ok=SymbolInfoTick(symbol,tick);
   long trade_mode=SymbolInfoInteger(symbol,SYMBOL_TRADE_MODE);
   long execution_mode=SymbolInfoInteger(symbol,SYMBOL_TRADE_EXEMODE);
   long filling_flags=SymbolInfoInteger(symbol,SYMBOL_FILLING_MODE);
   long order_flags=SymbolInfoInteger(symbol,SYMBOL_ORDER_MODE);
   long digits=SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   long stops=SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freeze=SymbolInfoInteger(symbol,SYMBOL_TRADE_FREEZE_LEVEL);

   double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   double tick_value=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE);
   double tick_value_profit=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE_PROFIT);
   double tick_value_loss=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
   double contract_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_CONTRACT_SIZE);
   double volume_min=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double volume_max=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
   double volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double volume_limit=SymbolInfoDouble(symbol,SYMBOL_VOLUME_LIMIT);
   double spread_points=0.0;
   if(tick_ok && point>0.0)
      spread_points=(tick.ask-tick.bid)/point;

   Print("TICKSCALPER E1 PROFILE symbol=",symbol,
         " selected=",SymbolInfoInteger(symbol,SYMBOL_SELECT),
         " trade_mode=",SymbolTradeModeName(trade_mode),"(",trade_mode,")",
         " execution_mode=",SymbolExecutionModeName(execution_mode),"(",execution_mode,")",
         " filling=",FillingModesText(filling_flags)," flags=",filling_flags,
         " order_modes=",OrderModesText(order_flags)," flags=",order_flags,
         " digits=",digits,
         " point=",DoubleToString(point,10),
         " tick_size=",DoubleToString(tick_size,10),
         " tick_value=",DoubleToString(tick_value,8),
         " tick_value_profit=",DoubleToString(tick_value_profit,8),
         " tick_value_loss=",DoubleToString(tick_value_loss,8),
         " contract_size=",DoubleToString(contract_size,4),
         " volume_min=",DoubleToString(volume_min,8),
         " volume_max=",DoubleToString(volume_max,8),
         " volume_step=",DoubleToString(volume_step,8),
         " volume_limit=",DoubleToString(volume_limit,8),
         " stops_level_points=",stops,
         " freeze_level_points=",freeze,
         " tick_ok=",tick_ok,
         " bid=",DoubleToString(tick.bid,(int)digits),
         " ask=",DoubleToString(tick.ask,(int)digits),
         " spread_points=",DoubleToString(spread_points,2),
         " quote_time_msc=",tick.time_msc);

   Print("TICKSCALPER E1 PROFILE END symbol=",symbol);
  }

void OnStart()
  {
   long trade_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   long margin_mode=AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   Print("TICKSCALPER E1 PROFILE PROBE BEGIN",
         " company=",AccountInfoString(ACCOUNT_COMPANY),
         " server=",AccountInfoString(ACCOUNT_SERVER),
         " currency=",AccountInfoString(ACCOUNT_CURRENCY),
         " account_trade_mode=",AccountTradeModeName(trade_mode),"(",trade_mode,")",
         " account_margin_mode=",AccountMarginModeName(margin_mode),"(",margin_mode,")",
         " connected=",TerminalInfoInteger(TERMINAL_CONNECTED),
         " terminal_algo_trading=",TerminalInfoInteger(TERMINAL_TRADE_ALLOWED),
         " account_trade_allowed=",AccountInfoInteger(ACCOUNT_TRADE_ALLOWED),
         " expert_trade_allowed=",AccountInfoInteger(ACCOUNT_TRADE_EXPERT),
         " balance=",DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),
         " equity=",DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2),
         " margin=",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN),2),
         " free_margin=",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE),2));

   PrintSymbolProfile(InpEURUSDSymbol);
   PrintSymbolProfile(InpXAUUSDSymbol);

   Print("TICKSCALPER E1 PROFILE PROBE COMPLETE",
         " no TradeIntent created; no reservation created;",
         " no OrderCheck/OrderSend/OrderSendAsync;",
         " no position/order modify or close call;",
         " no file/global-variable write.");
  }
//+------------------------------------------------------------------+
