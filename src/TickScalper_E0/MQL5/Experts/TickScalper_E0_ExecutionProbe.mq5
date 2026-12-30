//+------------------------------------------------------------------+
//| TickScalper E0 - execution-first DEMO probe                      |
//| Manual, one-shot, one-chart execution evidence harness.           |
//+------------------------------------------------------------------+
#property strict
#property version   "1.001"
#property description "TickScalper E0: operator-triggered Tickmill DEMO execution probe. RETIRED: this build cannot send orders."

input group "01 - Safety and broker identity"
input bool   InpEnableManualDemoOrders=false; // Explicitly enable the manual DEMO buttons (default OFF)
input string InpExpectedCompany="";           // Exact ACCOUNT_COMPANY copied from MT5
input string InpExpectedServer="";            // Exact ACCOUNT_SERVER copied from MT5
input string InpExpectedSymbol="";             // Exact chart symbol including any suffix
input string InpExpectedAccountCurrency="USD"; // Exact account currency; cost reserve is denominated in this currency

input group "02 - Single test order"
input double InpTestVolume=0.01;               // Fixed test volume; never resized automatically
input int    InpStopLossPoints=0;              // Required server-side stop distance in symbol points; 0 blocks trading
input double InpMaxSpreadPoints=30.0;          // Maximum spread in symbol points
input double InpMaxMarginPercent=30.0;         // Maximum total account margin usage for this one-order probe
input long   InpMagicNumber=2026121501;        // Unique E0 test magic; one-shot lock uses this value

input group "03 - Risk and execution"
input double InpRiskPerTradePercent=2.0;       // Requested risk; hard maximum is 2% of current balance
input bool   InpCostsReviewed=false;           // Confirm round-turn commission/fees were checked
input double InpCostReservePerLot=6.0;         // Round-turn cost reserve per 1.00 lot in account currency
input double InpMaxAdverseDeviationPoints=5.0; // Post-fill adverse deviation cap; equality is allowed

#define E0_HARD_MAX_RISK_PERCENT 2.0
#define E0_HARD_MAX_MARGIN_PERCENT 30.0
#define E0_FRESH_TICK_MAX_AGE_MS 500
#define E0_CONFIRMATION_TIMEOUT_MS 15000
#define E0_TIMER_MS 250

string   g_journal_path="TickScalper_E0\\events.csv";
string   g_buy_button="TS_E0_BUY";
string   g_sell_button="TS_E0_SELL";
string   g_lock_key="";
string   g_volume_key="";
string   g_reference_key="";
string   g_side_key="";
string   g_time_key="";
datetime g_request_time=0;
string   g_intent_id="";
string   g_status="STARTING";
string   g_halt_reason="";
bool     g_halted=false;
bool     g_consumed=false;
bool     g_submission_started=false;
bool     g_order_seen=false;
bool     g_deal_seen=false;
bool     g_position_protected=false;
bool     g_closed_confirmed=false;
bool     g_deal_reconciled_logged=false;
bool     g_protection_observed=false;
bool     g_closed_logged=false;
ulong    g_last_tick_local_ms=0;
ulong    g_submit_local_ms=0;
ulong    g_order_ticket=0;
ulong    g_position_identifier=0;
double   g_reference_price=0.0;
double   g_requested_volume=0.0;
ENUM_ORDER_TYPE g_order_side=ORDER_TYPE_BUY;

string BoolText(const bool value)
  {
   return(value ? "true" : "false");
  }

string SideText(const ENUM_ORDER_TYPE side)
  {
   return(side==ORDER_TYPE_BUY ? "BUY" : "SELL");
  }

string MakeLockKey()
  {
   string key="TS_E0_"+IntegerToString((int)InpMagicNumber)+"_"+StringSubstr(_Symbol,0,18);
   return(StringSubstr(key,0,63));
  }

bool Journal(const string event_name,
             const string detail,
             const ulong order_ticket=0,
             const ulong deal_ticket=0,
             const ulong position_id=0,
             const double volume=0.0,
             const double price=0.0,
             const double stop_loss=0.0,
             const uint retcode=0)
  {
   int handle=FileOpen(g_journal_path,
                       FILE_COMMON|FILE_CSV|FILE_READ|FILE_WRITE|
                       FILE_SHARE_READ|FILE_SHARE_WRITE,
                       ';');
   if(handle==INVALID_HANDLE)
     {
      PrintFormat("E0 JOURNAL FAILURE: cannot open common journal; error=%d",GetLastError());
      return(false);
     }

   if(FileSize(handle)==0)
      FileWrite(handle,"server_time","event","intent_id","symbol","detail",
                "order_ticket","deal_ticket","position_id","volume","price",
                "server_sl","retcode");

   ResetLastError();
   FileSeek(handle,0,SEEK_END);
   FileWrite(handle,
             TimeToString(TimeCurrent(),TIME_DATE|TIME_SECONDS),
             event_name,g_intent_id,_Symbol,detail,
             (string)order_ticket,(string)deal_ticket,(string)position_id,
             DoubleToString(volume,8),DoubleToString(price,_Digits),
             DoubleToString(stop_loss,_Digits),(string)retcode);
   FileFlush(handle);
   bool ok=(GetLastError()==0);
   FileClose(handle);
   if(!ok)
      Print("E0 JOURNAL FAILURE: write/flush did not complete cleanly.");
   return(ok);
  }

void Halt(const string reason)
  {
   if(!g_halted)
     {
      g_halted=true;
      g_halt_reason=reason;
      g_status="UNKNOWN_HALTED";
      Journal("HALT",reason,g_order_ticket,0,g_position_identifier,
              g_requested_volume,g_reference_price,0,0);
      PrintFormat("E0 UNKNOWN_HALTED: %s. No new entry or retry is permitted.",reason);
     }
  }

void UpdatePanel()
  {
   string text="TickScalper E0 | "+g_status;
   if(g_halted)
      text+=" | HALT: "+g_halt_reason;
   else if(!InpEnableManualDemoOrders)
      text+=" | Manual orders OFF";
   else if(!g_consumed)
      text+=" | One manual DEMO test available";
   Comment(text);
  }

bool CreateButton(const string name,const string caption,const int y)
  {
   if(ObjectFind(0,name)>=0)
      ObjectDelete(0,name);
   if(!ObjectCreate(0,name,OBJ_BUTTON,0,0,0))
      return(false);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,12);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,132);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,26);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
   ObjectSetString(0,name,OBJPROP_TEXT,caption);
   return(true);
  }

bool HasAnyPositionOnSymbol()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0)
         continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol)
         return(true);
     }
   return(false);
  }

bool HasAnyPendingOrderOnSymbol()
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0)
         continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol)
         return(true);
     }
   return(false);
  }

bool FindOwnPosition(ulong &ticket,ulong &identifier,double &volume,double &sl)
  {
   ticket=0;
   identifier=0;
   volume=0.0;
   sl=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong current=PositionGetTicket(i);
      if(current==0)
         continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
         continue;
      ticket=current;
      identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      volume=PositionGetDouble(POSITION_VOLUME);
      sl=PositionGetDouble(POSITION_SL);
      return(true);
     }
   return(false);
  }

bool FindOwnActiveOrder(ulong &ticket)
  {
   ticket=0;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong current=OrderGetTicket(i);
      if(current==0)
         continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol)
         continue;
      if(OrderGetInteger(ORDER_MAGIC)!=InpMagicNumber)
         continue;
      ticket=current;
      return(true);
     }
   return(false);
  }

bool CurrentAccountAndSymbolChecks(string &reason)
  {
   reason="";
   if(MQLInfoInteger(MQL_TESTER)) reason="STRATEGY_TESTER_NOT_ALLOWED";
   else if(!InpEnableManualDemoOrders) reason="MANUAL_DEMO_ORDERS_DISABLED";
   else if(InpExpectedCompany=="") reason="EXPECTED_COMPANY_NOT_CONFIGURED";
   else if(InpExpectedServer=="") reason="EXPECTED_SERVER_NOT_CONFIGURED";
   else if(InpExpectedSymbol=="") reason="EXPECTED_SYMBOL_NOT_CONFIGURED";
   else if(InpExpectedAccountCurrency=="") reason="EXPECTED_ACCOUNT_CURRENCY_NOT_CONFIGURED";
   else if(AccountInfoString(ACCOUNT_CURRENCY)!=InpExpectedAccountCurrency) reason="ACCOUNT_CURRENCY_MISMATCH";
   else if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO) reason="DEMO_ACCOUNT_REQUIRED";
   else if(AccountInfoString(ACCOUNT_COMPANY)!=InpExpectedCompany) reason="BROKER_COMPANY_MISMATCH";
   else if(AccountInfoString(ACCOUNT_SERVER)!=InpExpectedServer) reason="BROKER_SERVER_MISMATCH";
   else if(_Symbol!=InpExpectedSymbol) reason="CHART_SYMBOL_MISMATCH";
   else if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING) reason="HEDGING_ACCOUNT_REQUIRED";
   else if(!TerminalInfoInteger(TERMINAL_CONNECTED)) reason="TERMINAL_DISCONNECTED";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) reason="TERMINAL_ALGO_TRADING_DISABLED";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) reason="EA_ALGO_TRADING_DISABLED";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) reason="ACCOUNT_TRADING_DISABLED";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT)) reason="EXPERT_TRADING_NOT_ALLOWED";
   else if(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE)!=SYMBOL_TRADE_MODE_FULL) reason="SYMBOL_NOT_FULL_TRADE_MODE";
   else if(InpMagicNumber<=0) reason="INVALID_MAGIC_NUMBER";
   else if(InpStopLossPoints<=0) reason="SERVER_STOP_DISTANCE_REQUIRED";
   else if(InpMaxSpreadPoints<=0.0) reason="INVALID_SPREAD_LIMIT";
   else if(InpMaxMarginPercent<=0.0 || InpMaxMarginPercent>E0_HARD_MAX_MARGIN_PERCENT) reason="MARGIN_INPUT_ABOVE_HARD_CAP";
   else if(InpRiskPerTradePercent<=0.0 || InpRiskPerTradePercent>E0_HARD_MAX_RISK_PERCENT) reason="RISK_INPUT_ABOVE_HARD_CAP";
   else if(!InpCostsReviewed) reason="COMMISSION_AND_FEES_NOT_REVIEWED";
   else if(InpCostReservePerLot<0.0) reason="INVALID_COST_RESERVE";
   else if(InpMaxAdverseDeviationPoints<0.0) reason="INVALID_DEVIATION_LIMIT";
   return(reason=="");
  }

bool SelectFillingMode(ENUM_ORDER_TYPE_FILLING &mode,string &reason)
  {
   reason="";
   long execution=(long)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE);
   long filling=(long)SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   if(execution==SYMBOL_TRADE_EXECUTION_MARKET)
     {
      if((filling & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK)
         mode=ORDER_FILLING_FOK;
      else if((filling & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC)
         mode=ORDER_FILLING_IOC;
      else
        {
         reason="MARKET_EXECUTION_HAS_NO_ADVERTISED_FOK_OR_IOC";
         return(false);
        }
     }
   else if(execution==SYMBOL_TRADE_EXECUTION_REQUEST ||
           execution==SYMBOL_TRADE_EXECUTION_INSTANT)
      mode=ORDER_FILLING_FOK;
   else
     {
      reason="UNSUPPORTED_SYMBOL_EXECUTION_MODE";
      return(false);
     }
   return(true);
  }

double SnapStopPrice(const ENUM_ORDER_TYPE side,const double price,
                     const double tick_size,const int digits)
  {
   if(tick_size<=0.0)
      return(0.0);
   double units=price/tick_size;
   double rounded=(side==ORDER_TYPE_BUY ? MathFloor(units+1e-10) : MathCeil(units-1e-10));
   return(NormalizeDouble(rounded*tick_size,digits));
  }

bool ValidateVolume(string &reason)
  {
   reason="";
   double min_volume=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double max_volume=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(!MathIsValidNumber(InpTestVolume) || min_volume<=0.0 ||
      max_volume<min_volume || step<=0.0)
     {
      reason="BROKER_VOLUME_CONTRACT_INVALID";
      return(false);
     }
   if(InpTestVolume<min_volume-1e-9 || InpTestVolume>max_volume+1e-9)
     {
      reason="TEST_VOLUME_OUTSIDE_BROKER_RANGE";
      return(false);
     }
   double step_count=(InpTestVolume-min_volume)/step;
   if(MathAbs(step_count-MathRound(step_count))>1e-6)
     {
      reason="TEST_VOLUME_OFF_BROKER_STEP";
      return(false);
     }
   return(true);
  }

bool BuildAndCheckRequest(const ENUM_ORDER_TYPE side,
                          MqlTradeRequest &request,
                          MqlTradeCheckResult &check,
                          MqlTick &tick,
                          double &stop_loss,
                          double &estimated_risk,
                          string &reason)
  {
   reason="";
   ZeroMemory(request);
   ZeroMemory(check);
   if(!CurrentAccountAndSymbolChecks(reason))
      return(false);
   if(g_halted || g_consumed || g_submission_started)
     {
      reason=(g_halted ? "HALT_LATCHED" : "ONE_SHOT_ALREADY_CONSUMED");
      return(false);
     }
   if(g_last_tick_local_ms==0 || GetTickCount64()-g_last_tick_local_ms>E0_FRESH_TICK_MAX_AGE_MS)
     {
      reason="CHART_TICK_NOT_FRESH";
      return(false);
     }
   if(!ValidateVolume(reason))
      return(false);
   if(HasAnyPositionOnSymbol())
     {
      reason="EXISTING_SYMBOL_POSITION_REQUIRES_RECONCILIATION";
      return(false);
     }
   if(HasAnyPendingOrderOnSymbol())
     {
      reason="EXISTING_SYMBOL_PENDING_ORDER_REQUIRES_RECONCILIATION";
      return(false);
     }
   if(!SymbolInfoTick(_Symbol,tick) || tick.time<=0 ||
      tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid)
     {
      reason="CURRENT_QUOTE_INVALID";
      return(false);
     }

   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(point<=0.0 || tick_size<=0.0 || digits<0)
     {
      reason="SYMBOL_PRICE_CONTRACT_INVALID";
      return(false);
     }
   double spread_points=(tick.ask-tick.bid)/point;
   if(!MathIsValidNumber(spread_points) || spread_points>InpMaxSpreadPoints)
     {
      reason="SPREAD_LIMIT_OR_INVALID";
      return(false);
     }
   long order_mode=(long)SymbolInfoInteger(_Symbol,SYMBOL_ORDER_MODE);
   if((order_mode & SYMBOL_ORDER_SL)!=SYMBOL_ORDER_SL)
     {
      reason="BROKER_SYMBOL_DOES_NOT_ALLOW_SERVER_STOP";
      return(false);
     }

   double entry=(side==ORDER_TYPE_BUY ? tick.ask : tick.bid);
   double min_stop=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   if((double)InpStopLossPoints<min_stop)
     {
      reason="CONFIGURED_STOP_BELOW_BROKER_MINIMUM";
      return(false);
     }
   double stop_distance=(double)InpStopLossPoints*point;
   stop_loss=(side==ORDER_TYPE_BUY ? entry-stop_distance : entry+stop_distance);
   // Round the stop away from entry: never make the requested risk distance tighter.
   stop_loss=SnapStopPrice(side,stop_loss,tick_size,digits);
   if(stop_loss<=0.0 || (side==ORDER_TYPE_BUY && stop_loss>=entry) ||
      (side==ORDER_TYPE_SELL && stop_loss<=entry))
     {
      reason="SERVER_STOP_PRICE_INVALID";
      return(false);
     }

   double estimated_profit=0.0;
   if(!OrderCalcProfit(side,_Symbol,InpTestVolume,entry,stop_loss,estimated_profit) ||
      !MathIsValidNumber(estimated_profit) || estimated_profit>=0.0)
     {
      reason="STOP_RISK_CALCULATION_FAILED";
      return(false);
     }
   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   estimated_risk=MathAbs(estimated_profit)+InpCostReservePerLot*InpTestVolume;
   double risk_cap=balance*(InpRiskPerTradePercent/100.0);
   if(balance<=0.0 || !MathIsValidNumber(estimated_risk) ||
      estimated_risk>risk_cap)
     {
      reason="ESTIMATED_STOP_AND_COST_RISK_EXCEEDS_CAP";
      return(false);
     }

   double required_margin=0.0;
   if(!OrderCalcMargin(side,_Symbol,InpTestVolume,entry,required_margin) ||
      !MathIsValidNumber(required_margin) || required_margin<=0.0)
     {
      reason="MARGIN_CALCULATION_FAILED";
      return(false);
     }
   double current_margin=AccountInfoDouble(ACCOUNT_MARGIN);
   double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double margin_cap=balance*(InpMaxMarginPercent/100.0);
   if(!MathIsValidNumber(current_margin) || !MathIsValidNumber(free_margin) ||
      current_margin<0.0 || free_margin<0.0 ||
      required_margin>free_margin || current_margin+required_margin>margin_cap)
     {
      reason="ACCOUNT_MARGIN_BUDGET_EXCEEDED";
      return(false);
     }

   ENUM_ORDER_TYPE_FILLING fill_mode=ORDER_FILLING_FOK;
   if(!SelectFillingMode(fill_mode,reason))
      return(false);

   request.action=TRADE_ACTION_DEAL;
   request.magic=(ulong)InpMagicNumber;
   request.symbol=_Symbol;
   request.volume=InpTestVolume;
   request.type=side;
   request.price=entry;
   request.sl=stop_loss;
   request.tp=0.0;
   request.deviation=0; // Market-execution pre-fill price bound is not assumed.
   request.type_filling=fill_mode;
   request.type_time=ORDER_TIME_GTC;
   request.comment=g_intent_id;

   ResetLastError();
   if(!OrderCheck(request,check))
     {
      reason=StringFormat("ORDER_CHECK_CALL_FAILED_%d_RETCODE_%u",GetLastError(),check.retcode);
      return(false);
     }
   // Per MQL5, a successful OrderCheck normally returns retcode 0.
   if(check.retcode!=0)
     {
      reason=StringFormat("ORDER_CHECK_REJECTED_%u_%s",check.retcode,check.comment);
      return(false);
     }
   g_reference_price=entry;
   return(true);
  }

void SubmitManual(const ENUM_ORDER_TYPE side)
  {
#ifndef E0_RETIRED_SENDER_ENABLED
   // E0 knows neither the risk ledger nor its HALT, so it no longer trades. It
   // still reads and reports what an earlier E0 order did.
   Print("E0 BLOCKED: retired. This build cannot send orders. Use the E1 harness.");
   return;
#endif
   if(g_halted || g_consumed || g_submission_started)
     {
      Print("E0 BLOCKED: one-shot lock or HALT is active.");
      return;
     }

   g_intent_id=StringFormat("E0-%I64u",GetTickCount64());
   MqlTradeRequest request={};
   MqlTradeCheckResult check={};
   MqlTick tick={};
   double stop_loss=0.0;
   double estimated_risk=0.0;
   string reason="";
   if(!BuildAndCheckRequest(side,request,check,tick,stop_loss,estimated_risk,reason))
     {
      g_status="PREFLIGHT_BLOCKED";
      PrintFormat("E0 PREFLIGHT BLOCKED: %s",reason);
      UpdatePanel();
      return;
     }

   if(!Journal("INTENT_DURABLE",
               "side="+SideText(side)+";check_retcode="+(string)check.retcode,
               0,0,0,InpTestVolume,g_reference_price,stop_loss,0))
     {
      Halt("INTENT_JOURNAL_NOT_DURABLE");
      UpdatePanel();
      return;
     }

   g_requested_volume=InpTestVolume;
   g_order_side=side;
   g_request_time=TimeCurrent();
   if(g_request_time<=0)
     {
      Halt("BROKER_TIME_UNAVAILABLE_BEFORE_SUBMISSION");
      UpdatePanel();
      return;
     }
   if(GlobalVariableSet(g_volume_key,g_requested_volume)==0 ||
      GlobalVariableSet(g_reference_key,g_reference_price)==0 ||
      GlobalVariableSet(g_side_key,(double)side)==0 ||
      GlobalVariableSet(g_time_key,(double)g_request_time)==0)
     {
      Halt("ONE_SHOT_RECOVERY_METADATA_COULD_NOT_BE_PERSISTED");
      UpdatePanel();
      return;
     }
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(g_volume_key) || !GlobalVariableCheck(g_reference_key) ||
      !GlobalVariableCheck(g_side_key) || !GlobalVariableCheck(g_time_key))
     {
      Halt("ONE_SHOT_RECOVERY_METADATA_MISSING_AFTER_FLUSH");
      UpdatePanel();
      return;
     }
   if(GlobalVariableSet(g_lock_key,(double)TimeLocal())==0 ||
      !GlobalVariableCheck(g_lock_key))
     {
      Halt("ONE_SHOT_LOCK_COULD_NOT_BE_PERSISTED");
      UpdatePanel();
      return;
     }
   GlobalVariablesFlush();
   g_status="SUBMISSION_SENT";
   g_submission_started=true;
   g_submit_local_ms=GetTickCount64();
   g_consumed=true;

   MqlTradeResult result={};
   ResetLastError();
   bool call_ok=false;
#ifdef E0_RETIRED_SENDER_ENABLED
   call_ok=OrderSend(request,result);
#endif
   int last_error=GetLastError();
   g_order_ticket=result.order;
   bool send_log_ok=Journal("SEND_RETURNED",
                            "call_ok="+BoolText(call_ok)+";last_error="+(string)last_error+
                            ";request_id="+(string)result.request_id+
                            ";comment="+result.comment,
                            result.order,result.deal,0,result.volume,result.price,stop_loss,result.retcode);

   // This is deliberately not a fill state, even when retcode is DONE.
   if(!call_ok)
      Halt("ORDERSEND_CALL_FAILED_OR_OUTCOME_UNCERTAIN");
   if(!send_log_ok)
      Halt("SEND_RESULT_JOURNAL_FAILED");
   if(!g_halted)
      g_status="AWAITING_BROKER_DEAL";
   PrintFormat("E0 SEND RETURNED: call_ok=%s retcode=%u order=%I64u deal=%I64u. Broker deal history is still required.",
               BoolText(call_ok),result.retcode,result.order,result.deal);
   UpdatePanel();
  }

void ReconcileHistory()
  {
   if(!g_submission_started && !g_consumed)
      return;

   datetime now=TimeCurrent();
   datetime history_from=(g_request_time>0 ? g_request_time-60 : now-86400);
   if(now<=0 || history_from<0 || !HistorySelect(history_from,now+60))
     {
      if(g_submission_started)
         Halt("BROKER_HISTORY_SELECT_FAILED");
      return;
     }

   double entry_volume=0.0;
   double exit_volume=0.0;
   ulong matched_position_id=0;
   ulong latest_order=0;
   int matching_deals=0;
   double max_adverse=0.0;

   if(g_order_ticket==0)
     {
      ulong active_order=0;
      if(FindOwnActiveOrder(active_order))
        {
         g_order_ticket=active_order;
         g_order_seen=true;
         g_status="BROKER_ORDER_STILL_ACTIVE";
        }
     }

   int total=HistoryDealsTotal();

   // Pass 1: identify entry deals by this E0 magic and exact order. Closing
   // deals are intentionally NOT filtered by DEAL_MAGIC: an SL/TP close may
   // carry a different magic. Position identifier is the stable join key.
   for(int i=0;i<total;i++)
     {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0)
         continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=_Symbol)
         continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry!=DEAL_ENTRY_IN && entry!=DEAL_ENTRY_INOUT)
         continue;
      if(HistoryDealGetInteger(deal,DEAL_MAGIC)!=InpMagicNumber)
         continue;

      ulong order=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
      if(g_order_ticket>0 && order!=g_order_ticket)
         continue;
      if(latest_order==0)
         latest_order=order;
      if(g_order_ticket==0 && order>0)
         g_order_ticket=order;

      double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
      double price=HistoryDealGetDouble(deal,DEAL_PRICE);
      ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      if(position_id==0)
        {
         Halt("BROKER_ENTRY_DEAL_HAS_NO_POSITION_IDENTIFIER");
         return;
        }
      if(matched_position_id==0)
         matched_position_id=position_id;
      else if(position_id!=matched_position_id)
        {
         Halt("MULTIPLE_POSITION_IDENTIFIERS_FOR_ONE_SHOT_INTENT");
         return;
        }

      if(entry==DEAL_ENTRY_INOUT)
        {
         Halt("UNEXPECTED_NETTING_REVERSAL_DEAL_ON_HEDGING_PROBE");
         return;
        }
      entry_volume+=volume;
      matching_deals++;
      double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
      if(point>0.0 && g_reference_price>0.0)
        {
         double adverse=(g_order_side==ORDER_TYPE_BUY ?
                         (price-g_reference_price)/point :
                         (g_reference_price-price)/point);
         if(adverse>max_adverse)
            max_adverse=adverse;
        }
     }

   if(g_order_ticket==0 && latest_order>0)
      g_order_ticket=latest_order;

   // Pass 2: all exits for the identified position are included by
   // DEAL_POSITION_ID, irrespective of the closing deal's DEAL_MAGIC.
   if(matched_position_id>0)
     {
      for(int i=0;i<total;i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
            continue;
         if(HistoryDealGetString(deal,DEAL_SYMBOL)!=_Symbol)
            continue;
         if((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=matched_position_id)
            continue;
         ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
         if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
            exit_volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
        }
     }
   if(entry_volume>InpTestVolume+1e-8)
     {
      Halt("BROKER_HISTORY_OVERFILL");
      return;
     }

   if(matching_deals>0)
     {
      g_deal_seen=true;
      g_position_identifier=matched_position_id;
      if(!g_deal_reconciled_logged)
        {
         if(!Journal("BROKER_DEAL_RECONCILED",
                     "deal_count="+(string)matching_deals+
                     ";entry_volume="+DoubleToString(entry_volume,8)+
                     ";exit_volume="+DoubleToString(exit_volume,8),
                     g_order_ticket,0,g_position_identifier,entry_volume,
                     g_reference_price,0,0))
            Halt("BROKER_DEAL_JOURNAL_FAILED");
         g_deal_reconciled_logged=true;
        }

      if(entry_volume>0.0 && entry_volume<g_requested_volume-1e-8)
         Halt("PARTIAL_FILL_REQUIRES_OPERATOR_RECONCILIATION");
      if(max_adverse>InpMaxAdverseDeviationPoints)
         Halt("POST_FILL_ADVERSE_DEVIATION_OVERRUN");

      ulong position_ticket=0;
      ulong position_id=0;
      double position_volume=0.0;
      double server_sl=0.0;
      bool position_exists=FindOwnPosition(position_ticket,position_id,position_volume,server_sl);
      if(position_exists)
        {
         if(MathAbs(position_volume-(entry_volume-exit_volume))>1e-8)
            Halt("LIVE_POSITION_VOLUME_DOES_NOT_RECONCILE_TO_DEALS");
         if(server_sl<=0.0)
            Halt("BROKER_POSITION_HAS_NO_SERVER_SIDE_STOP");
         else
           {
            double actual_entry=PositionGetDouble(POSITION_PRICE_OPEN);
            ENUM_POSITION_TYPE position_type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            ENUM_ORDER_TYPE calc_side=(position_type==POSITION_TYPE_BUY ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
            double actual_stop_profit=0.0;
            double balance_now=AccountInfoDouble(ACCOUNT_BALANCE);
            if(!OrderCalcProfit(calc_side,_Symbol,position_volume,actual_entry,server_sl,actual_stop_profit) ||
               !MathIsValidNumber(actual_stop_profit) || actual_stop_profit>=0.0)
               Halt("POST_FILL_STOP_RISK_RECALCULATION_FAILED");
            else if(MathAbs(actual_stop_profit)+InpCostReservePerLot*position_volume>
                    balance_now*(InpRiskPerTradePercent/100.0))
               Halt("POST_FILL_RISK_CAP_EXCEEDED");
            g_protection_observed=true;
            if(!g_position_protected)
              {
               bool protection_log_ok=Journal("POSITION_PROTECTED",
                                              "server-side position and stop read from MT5",
                                              g_order_ticket,0,position_id,position_volume,
                                              PositionGetDouble(POSITION_PRICE_OPEN),server_sl,0);
               g_position_protected=true;
               if(!protection_log_ok)
                  Halt("POSITION_PROTECTION_JOURNAL_FAILED");
               else if(!g_halted)
                  g_status="POSITION_PROTECTED";
              }
           }
        }
      else if(exit_volume+1e-8>=entry_volume && entry_volume>0.0)
        {
         if(!g_closed_logged)
           {
            bool close_log_ok=Journal("CLOSED_CONFIRMED",
                                      "entry and exit deal volumes reconciled; no matching position remains",
                                      g_order_ticket,0,g_position_identifier,entry_volume,0,0,0);
            if(!close_log_ok)
               Halt("CLOSE_RECONCILIATION_JOURNAL_FAILED");
            else
              {
               g_closed_confirmed=true;
               g_closed_logged=true;
               if(!g_halted) g_status="CLOSED_CONFIRMED";
              }
           }
        }
      else
         Halt("BROKER_DEAL_EXISTS_BUT_POSITION_AND_EXIT_HISTORY_DO_NOT_RECONCILE");
     }
   else if(g_submission_started && GetTickCount64()-g_submit_local_ms>E0_CONFIRMATION_TIMEOUT_MS)
     {
      if(g_order_ticket>0 && OrderSelect(g_order_ticket))
        {
         g_status="BROKER_ORDER_STILL_ACTIVE";
         Halt("MARKET_REQUEST_REMAINS_ACTIVE_WITHOUT_CONFIRMED_DEAL");
        }
      else
         Halt("NO_BROKER_DEAL_CONFIRMED_WITHIN_TIMEOUT");
     }
  }

void OnTick()
  {
   g_last_tick_local_ms=GetTickCount64();
  }

void OnTimer()
  {
   ReconcileHistory();
   UpdatePanel();
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   // Keep the callback short; the timer performs state reconstruction.
   string detail="type="+EnumToString(trans.type)+
                 ";symbol="+trans.symbol+
                 ";order_state="+EnumToString(trans.order_state)+
                 ";deal_type="+EnumToString(trans.deal_type);
   if(trans.type==TRADE_TRANSACTION_REQUEST)
      detail+=";request_magic="+(string)request.magic+
              ";request_symbol="+request.symbol+
              ";request_id="+(string)result.request_id+
              ";result_retcode="+(string)result.retcode;
   if(!Journal("TRADE_TRANSACTION",detail,trans.order,trans.deal,trans.position,
               trans.volume,trans.price,trans.price_sl,
               (trans.type==TRADE_TRANSACTION_REQUEST ? result.retcode : 0)))
      Halt("TRADE_TRANSACTION_JOURNAL_FAILED");
   if(trans.type==TRADE_TRANSACTION_REQUEST &&
      request.magic==(ulong)InpMagicNumber && request.symbol==_Symbol &&
      result.order>0 && g_order_ticket==0)
      g_order_ticket=result.order;
   if(trans.symbol==_Symbol && trans.order>0 && g_order_ticket==0 &&
      g_submission_started)
      g_order_ticket=trans.order;
  }

int OnInit()
  {
   g_lock_key=MakeLockKey();
   g_volume_key=StringSubstr(g_lock_key,0,55)+"_VOL";
   g_reference_key=StringSubstr(g_lock_key,0,55)+"_REF";
   g_side_key=StringSubstr(g_lock_key,0,55)+"_SIDE";
   g_time_key=StringSubstr(g_lock_key,0,55)+"_TIME";
   FolderCreate("TickScalper_E0",FILE_COMMON);
   if(!CreateButton(g_buy_button,"DEMO BUY (ONE SHOT)",26) ||
      !CreateButton(g_sell_button,"DEMO SELL (ONE SHOT)",58))
      PrintFormat("E0 panel warning: chart button creation failed; error=%d",GetLastError());

   if(GlobalVariableCheck(g_lock_key))
     {
      g_consumed=true;
      g_halted=true;
      g_halt_reason="ONE_SHOT_LOCK_FOUND_RESTART_RECONCILIATION_REQUIRED";
      g_status="UNKNOWN_HALTED";
      g_submission_started=true;
      g_submit_local_ms=GetTickCount64();
      g_intent_id="E0-RECOVERY";
      if(GlobalVariableCheck(g_volume_key))
         g_requested_volume=GlobalVariableGet(g_volume_key);
      if(GlobalVariableCheck(g_reference_key))
         g_reference_price=GlobalVariableGet(g_reference_key);
      if(GlobalVariableCheck(g_side_key))
         g_order_side=(ENUM_ORDER_TYPE)(int)GlobalVariableGet(g_side_key);
      if(GlobalVariableCheck(g_time_key))
         g_request_time=(datetime)GlobalVariableGet(g_time_key);
     }
   if(HasAnyPositionOnSymbol() || HasAnyPendingOrderOnSymbol())
     {
      g_consumed=true;
      g_halted=true;
      if(g_halt_reason=="") g_halt_reason="EXISTING_SYMBOL_EXPOSURE_AT_STARTUP";
      g_status="UNKNOWN_HALTED";
     }

   EventSetMillisecondTimer(E0_TIMER_MS);
   Journal("EA_INITIALIZED",
           "manual_enabled="+BoolText(InpEnableManualDemoOrders)+
           ";broker="+AccountInfoString(ACCOUNT_COMPANY)+
           ";server="+AccountInfoString(ACCOUNT_SERVER)+
           ";currency="+AccountInfoString(ACCOUNT_CURRENCY)+
           ";symbol="+_Symbol+
           ";account_mode="+(string)AccountInfoInteger(ACCOUNT_TRADE_MODE),
           0,0,0,0,0,0,0);
   Print("TickScalper E0 loaded. No strategy is running. No order is sent until a manual button is clicked and every preflight gate passes.");
   UpdatePanel();
   return(INIT_SUCCEEDED);
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(id!=CHARTEVENT_OBJECT_CLICK)
      return;
   if(sparam==g_buy_button)
     {
      ObjectSetInteger(0,g_buy_button,OBJPROP_STATE,false);
      SubmitManual(ORDER_TYPE_BUY);
     }
   else if(sparam==g_sell_button)
     {
      ObjectSetInteger(0,g_sell_button,OBJPROP_STATE,false);
      SubmitManual(ORDER_TYPE_SELL);
     }
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectDelete(0,g_buy_button);
   ObjectDelete(0,g_sell_button);
   Comment("");
   Journal("EA_DEINITIALIZED","reason="+(string)reason,
           g_order_ticket,0,g_position_identifier,0,0,0,0);
  }
//+------------------------------------------------------------------+
