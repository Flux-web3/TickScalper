//+------------------------------------------------------------------+
//| TickScalper_E1_MarketPriceProtectionProbe.mq5                    |
//| Read-only OrderCheck diagnostic for Market/IOC and Stop-Limit.    |
//| Never submits, modifies, cancels, or closes a trade.              |
//+------------------------------------------------------------------+
#property strict
#property version   "1.103"
#property script_show_inputs
#property description "E1 Market/IOC and bounded Stop-Limit feasibility probe; OrderCheck only."

input group "Exact Tickmill Market Watch symbols"
input string InpEURUSDSymbol="EURUSD";
input string InpXAUUSDSymbol="XAUUSD";

input group "Hypothetical request geometry (not submitted)"
input int    InpVolumeHundredths=1;           // 1 = 0.01 lot
input int    InpTriggerOffsetPoints=10;
input int    InpLimitBufferPoints=10;
input int    InpStopLossDistancePoints=500;
input int    InpTakeProfitDistancePoints=1000;
input int    InpMaxQuoteAgeSeconds=15;
input int    InpSpecifiedExpirySeconds=300;

#define E1_PROBE_MAGIC 2026121601

double RoundUpToTick(const double price,const double tick_size,const int digits)
  {
   return NormalizeDouble(MathCeil(price/tick_size-1e-10)*tick_size,digits);
  }

double RoundDownToTick(const double price,const double tick_size,const int digits)
  {
   return NormalizeDouble(MathFloor(price/tick_size+1e-10)*tick_size,digits);
  }

bool CheckFreshQuote(const string symbol,MqlTick &tick,double &point,
                     double &tick_size,int &digits,string &reason)
  {
   reason="";
   ZeroMemory(tick);
   if(!SymbolInfoTick(symbol,tick) ||
      tick.time<=0 || tick.time_msc<=0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid)
     {
      reason="QUOTE_INVALID";
      return false;
     }

   // TimeTradeServer() and MqlTick.time are datetime values with
   // whole-second resolution. MqlTick.time_msc has millisecond resolution.
   // A whole-second server clock cannot be expanded into millisecond
   // precision; compare the two second-resolution fields instead.
   long server_now_seconds=(long)TimeTradeServer();
   long quote_time_seconds=(long)tick.time;
   long age_seconds_floor=server_now_seconds-quote_time_seconds;
   // Permit at most one second of apparent negative age from second-boundary
   // quantization; reject larger future skew and conservatively reject quotes
   // at or beyond the configured age threshold.
   if(server_now_seconds<=0 || quote_time_seconds<=0 ||
      age_seconds_floor < -1 ||
      age_seconds_floor >= (long)InpMaxQuoteAgeSeconds)
     {
      reason="QUOTE_STALE_OR_SERVER_TIME_INVALID age_seconds_floor="+(string)age_seconds_floor;
      return false;
     }

   point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   if(!MathIsValidNumber(point) || !MathIsValidNumber(tick_size) ||
      point<=0.0 || tick_size<=0.0 || digits<0 || digits>10)
     {
      reason="PRICE_METADATA_INVALID";
      return false;
     }
   return true;
  }

bool ValidProbeVolume(const string symbol,double &volume,string &reason)
  {
   reason="";
   double min_volume=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double max_volume=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   volume=(double)InpVolumeHundredths/100.0;
   if(!MathIsValidNumber(min_volume) || !MathIsValidNumber(max_volume) ||
      !MathIsValidNumber(step) || min_volume<=0.0 || step<=0.0 ||
      max_volume<min_volume || volume<min_volume-1e-9 ||
      volume>max_volume+1e-9 ||
      MathAbs(volume/step-MathRound(volume/step))>1e-6)
     {
      reason="PROBE_VOLUME_NOT_VALID_FOR_BROKER_MIN_MAX_STEP";
      return false;
     }
   return true;
  }

void PrintCheck(const string label,const bool check_ok,
                const MqlTradeCheckResult &check)
  {
   Print("E1 PRICE PROTECTION CHECK label=",label,
         " check_api_ok=",check_ok,
         " retcode=",check.retcode,
         " comment=",check.comment,
         " projected_balance=",DoubleToString(check.balance,2),
         " projected_equity=",DoubleToString(check.equity,2),
         " projected_margin=",DoubleToString(check.margin,2),
         " projected_free_margin=",DoubleToString(check.margin_free,2));
  }

void CheckMarketIOC(const string symbol,const ENUM_ORDER_TYPE side,
                    const MqlTick &tick,const double point,
                    const double volume,const int digits)
  {
   MqlTradeRequest request;
   MqlTradeCheckResult check;
   ZeroMemory(request);
   ZeroMemory(check);

   request.action=TRADE_ACTION_DEAL;
   request.magic=E1_PROBE_MAGIC;
   request.symbol=symbol;
   request.volume=volume;
   request.type=side;
   request.type_filling=ORDER_FILLING_IOC;
   request.comment="E1_PRICE_CHECK_ONLY";

   if(side==ORDER_TYPE_BUY)
     {
      request.sl=RoundDownToTick(tick.bid-InpStopLossDistancePoints*point,
                                 SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE),digits);
      request.tp=RoundUpToTick(tick.ask+InpTakeProfitDistancePoints*point,
                               SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE),digits);
     }
   else
     {
      request.sl=RoundUpToTick(tick.ask+InpStopLossDistancePoints*point,
                               SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE),digits);
      request.tp=RoundDownToTick(tick.bid-InpTakeProfitDistancePoints*point,
                                 SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE),digits);
     }

   bool ok=OrderCheck(request,check);
   PrintCheck("MARKET_IOC_"+EnumToString(side),ok,check);
   Print("E1 PRICE PROTECTION MARKET IOC CLASSIFICATION symbol=",symbol,
         " type=",EnumToString(side),
         " filling=IOC price_field=0 price_ceiling=NONE",
         " classification=COMPATIBILITY_ONLY_NOT_APPROVED_FOR_E1");
  }

bool SelectFiniteExpiry(const string symbol,ENUM_ORDER_TYPE_TIME &type_time,
                        datetime &expiration,string &description,string &reason)
  {
   reason="";
   expiration=0;
   long modes=SymbolInfoInteger(symbol,SYMBOL_EXPIRATION_MODE);
   if((modes & SYMBOL_EXPIRATION_SPECIFIED)==SYMBOL_EXPIRATION_SPECIFIED)
     {
      type_time=ORDER_TIME_SPECIFIED;
      expiration=TimeTradeServer()+InpSpecifiedExpirySeconds;
      description="SPECIFIED";
      return expiration>TimeTradeServer();
     }
   if((modes & SYMBOL_EXPIRATION_DAY)==SYMBOL_EXPIRATION_DAY)
     {
      type_time=ORDER_TIME_DAY;
      description="DAY";
      return true;
     }
   reason="NO_FINITE_EXPIRATION_MODE_SUPPORTED flags="+(string)modes;
   return false;
  }

void CheckStopLimit(const string symbol,const ENUM_ORDER_TYPE pending_type,
                    const MqlTick &tick,const double point,const double tick_size,
                    const double volume,const int digits)
  {
   string label=EnumToString(pending_type);
   long order_modes=SymbolInfoInteger(symbol,SYMBOL_ORDER_MODE);
   if((order_modes & SYMBOL_ORDER_STOP_LIMIT)!=SYMBOL_ORDER_STOP_LIMIT)
     {
      Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
            " type=",label," reason=STOP_LIMIT_ORDER_TYPE_NOT_SUPPORTED");
      return;
     }

   ENUM_ORDER_TYPE_TIME order_time;
   datetime expiration=0;
   string expiry_description="",expiry_reason="";
   if(!SelectFiniteExpiry(symbol,order_time,expiration,expiry_description,expiry_reason))
     {
      Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
            " type=",label," reason=",expiry_reason);
      return;
     }

   long order_mode=SymbolInfoInteger(symbol,SYMBOL_TRADE_MODE);
   if(order_mode!=SYMBOL_TRADE_MODE_FULL)
     {
      Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
            " type=",label," reason=SYMBOL_NOT_FULL_TRADE_MODE");
      return;
     }
   if((order_modes & SYMBOL_ORDER_SL)!=SYMBOL_ORDER_SL ||
      (order_modes & SYMBOL_ORDER_TP)!=SYMBOL_ORDER_TP)
     {
      Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
            " type=",label," reason=BROKER_DOES_NOT_ALLOW_BOTH_SERVER_SL_TP");
      return;
     }

   int trigger_points=(int)MathMax(InpTriggerOffsetPoints,
                     (int)SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL)+1);
   int limit_buffer_points=(int)MathMax(InpLimitBufferPoints,1);
   double trigger=0.0,limit_price=0.0,sl=0.0,tp=0.0;
   if(pending_type==ORDER_TYPE_BUY_STOP_LIMIT)
     {
      trigger=RoundUpToTick(tick.ask+trigger_points*point,tick_size,digits);
      // A Buy Stop Limit triggers above Ask, then places a Buy Limit below
      // the trigger. The limit price is the maximum acceptable purchase price.
      limit_price=RoundDownToTick(trigger-limit_buffer_points*point,tick_size,digits);
      if(trigger<=tick.ask || limit_price<=0.0 || limit_price>=trigger)
        {
         Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
               " type=",label," reason=BUY_STOP_LIMIT_GEOMETRY_INVALID");
         return;
        }
      sl=RoundDownToTick(limit_price-InpStopLossDistancePoints*point,tick_size,digits);
      tp=RoundUpToTick(limit_price+InpTakeProfitDistancePoints*point,tick_size,digits);
      if(!(sl<limit_price && tp>limit_price))
        {
         Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
               " type=",label," reason=BUY_PROTECTIVE_PRICE_GEOMETRY_INVALID");
         return;
        }
     }
   else if(pending_type==ORDER_TYPE_SELL_STOP_LIMIT)
     {
      trigger=RoundDownToTick(tick.bid-trigger_points*point,tick_size,digits);
      // A Sell Stop Limit triggers below Bid, then places a Sell Limit above
      // the trigger. The limit price is the minimum acceptable sale price.
      limit_price=RoundUpToTick(trigger+limit_buffer_points*point,tick_size,digits);
      if(trigger>=tick.bid || limit_price<=trigger)
        {
         Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
               " type=",label," reason=SELL_STOP_LIMIT_GEOMETRY_INVALID");
         return;
        }
      sl=RoundUpToTick(limit_price+InpStopLossDistancePoints*point,tick_size,digits);
      tp=RoundDownToTick(limit_price-InpTakeProfitDistancePoints*point,tick_size,digits);
      if(!(tp<limit_price && sl>limit_price && tp>0.0))
        {
         Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
               " type=",label," reason=SELL_PROTECTIVE_PRICE_GEOMETRY_INVALID");
         return;
        }
     }
   else
      return;

   if(sl<=0.0 || tp<=0.0)
     {
      Print("E1 PRICE PROTECTION STOP_LIMIT SKIP symbol=",symbol,
            " type=",label," reason=PROTECTIVE_PRICE_NON_POSITIVE");
      return;
     }

   ENUM_ORDER_TYPE market_side=(pending_type==ORDER_TYPE_BUY_STOP_LIMIT?
                                ORDER_TYPE_BUY:ORDER_TYPE_SELL);
   double estimated_stop_pnl=0.0,estimated_margin=0.0;
   bool pnl_ok=OrderCalcProfit(market_side,symbol,volume,limit_price,sl,estimated_stop_pnl);
   bool margin_ok=OrderCalcMargin(market_side,symbol,volume,limit_price,estimated_margin);

   MqlTradeRequest request;
   MqlTradeCheckResult check;
   ZeroMemory(request);
   ZeroMemory(check);
   request.action=TRADE_ACTION_PENDING;
   request.magic=E1_PROBE_MAGIC;
   request.symbol=symbol;
   request.volume=volume;
   request.type=pending_type;
   request.price=trigger;
   request.stoplimit=limit_price;
   request.sl=sl;
   request.tp=tp;
   // Pending orders use RETURN regardless of the symbol's market execution mode.
   request.type_filling=ORDER_FILLING_RETURN;
   request.type_time=order_time;
   request.expiration=expiration;
   request.comment="E1_STOP_LIMIT_CHECK_ONLY";

   bool ok=OrderCheck(request,check);
   PrintCheck(label,ok,check);
   Print("E1 PRICE PROTECTION STOP_LIMIT GEOMETRY symbol=",symbol,
         " type=",label,
         " trigger=",DoubleToString(trigger,digits),
         " request_price=",DoubleToString(request.price,digits),
         " protected_limit=",DoubleToString(limit_price,digits),
         " request_stoplimit=",DoubleToString(request.stoplimit,digits),
         " price_relationship=",(pending_type==ORDER_TYPE_BUY_STOP_LIMIT?
                                 "BUY_LIMIT_BELOW_TRIGGER":"SELL_LIMIT_ABOVE_TRIGGER"),
         " sl=",DoubleToString(sl,digits),
         " tp=",DoubleToString(tp,digits),
         " finite_expiry=",expiry_description,
         " expiry_server_time=",TimeToString(expiration,TIME_DATE|TIME_SECONDS),
         " filling=RETURN",
         " stop_risk_calc_ok=",pnl_ok,
         " stop_risk_account_currency=",
         (pnl_ok?DoubleToString(MathAbs(estimated_stop_pnl),2):"UNAVAILABLE"),
         " margin_calc_ok=",margin_ok,
         " estimated_margin=",(margin_ok?DoubleToString(estimated_margin,2):"UNAVAILABLE"));
   Print("E1 PRICE PROTECTION STOP_LIMIT CLASSIFICATION symbol=",symbol,
         " type=",label,
         " result=",(ok && check.retcode==0?
                     "ORDERCHECK_ACCEPTED_NOT_A_BROKER_FILL":
                     "ORDERCHECK_NOT_ACCEPTED_OR_INCONCLUSIVE"),
         " no_pending_order_created=true");
  }

void ProbeSymbol(const string symbol)
  {
   Print("E1 PRICE PROTECTION SYMBOL BEGIN symbol=",symbol);
   if(symbol=="")
     {
      Print("E1 PRICE PROTECTION SYMBOL SKIP reason=EMPTY_SYMBOL");
      return;
     }
   if(!SymbolSelect(symbol,true))
     {
      Print("E1 PRICE PROTECTION SYMBOL FAILED reason=SYMBOL_SELECT_FAILED error=",GetLastError());
      return;
     }

   MqlTick tick;
   double point=0.0,tick_size=0.0,volume=0.0;
   int digits=0;
   string reason="";
   if(!CheckFreshQuote(symbol,tick,point,tick_size,digits,reason))
     {
      Print("E1 PRICE PROTECTION SYMBOL SKIP symbol=",symbol," reason=",reason);
      return;
     }
   if(!ValidProbeVolume(symbol,volume,reason))
     {
      Print("E1 PRICE PROTECTION SYMBOL SKIP symbol=",symbol," reason=",reason);
      return;
     }

   long execution=SymbolInfoInteger(symbol,SYMBOL_TRADE_EXEMODE);
   long filling=SymbolInfoInteger(symbol,SYMBOL_FILLING_MODE);
   long orders=SymbolInfoInteger(symbol,SYMBOL_ORDER_MODE);
   long expiration=SymbolInfoInteger(symbol,SYMBOL_EXPIRATION_MODE);
   long gtc_mode=SymbolInfoInteger(symbol,SYMBOL_ORDER_GTC_MODE);
   double spread_points=(tick.ask-tick.bid)/point;
   long age_seconds_floor=(long)TimeTradeServer()-(long)tick.time;

   Print("E1 PRICE PROTECTION SYMBOL PROFILE symbol=",symbol,
         " execution_mode=",execution,
         " filling_flags=",filling,
         " order_flags=",orders,
         " expiration_flags=",expiration,
         " gtc_mode=",gtc_mode,
         " stops_level_points=",SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL),
         " freeze_level_points=",SymbolInfoInteger(symbol,SYMBOL_TRADE_FREEZE_LEVEL),
         " point=",DoubleToString(point,10),
         " tick_size=",DoubleToString(tick_size,10),
         " digits=",digits,
         " volume=",DoubleToString(volume,8),
         " bid=",DoubleToString(tick.bid,digits),
         " ask=",DoubleToString(tick.ask,digits),
         " spread_points=",DoubleToString(spread_points,2),
         " quote_age_seconds_floor=",age_seconds_floor,
         " quote_time_msc=",tick.time_msc);

   if(execution==SYMBOL_TRADE_EXECUTION_MARKET &&
      (filling & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC &&
      (orders & SYMBOL_ORDER_MARKET)==SYMBOL_ORDER_MARKET)
     {
      CheckMarketIOC(symbol,ORDER_TYPE_BUY,tick,point,volume,digits);
      CheckMarketIOC(symbol,ORDER_TYPE_SELL,tick,point,volume,digits);
     }
   else
      Print("E1 PRICE PROTECTION MARKET IOC SKIP symbol=",symbol,
            " reason=MARKET_EXECUTION_OR_IOC_PERMISSION_NOT_PRESENT");

   CheckStopLimit(symbol,ORDER_TYPE_BUY_STOP_LIMIT,tick,point,tick_size,volume,digits);
   CheckStopLimit(symbol,ORDER_TYPE_SELL_STOP_LIMIT,tick,point,tick_size,volume,digits);
   Print("E1 PRICE PROTECTION SYMBOL END symbol=",symbol);
  }

void OnStart()
  {
   Print("E1 PRICE PROTECTION PROBE BEGIN",
         " company=",AccountInfoString(ACCOUNT_COMPANY),
         " server=",AccountInfoString(ACCOUNT_SERVER),
         " currency=",AccountInfoString(ACCOUNT_CURRENCY),
         " account_trade_mode=",AccountInfoInteger(ACCOUNT_TRADE_MODE),
         " account_margin_mode=",AccountInfoInteger(ACCOUNT_MARGIN_MODE),
         " terminal_algo_trading=",TerminalInfoInteger(TERMINAL_TRADE_ALLOWED),
         " account_trade_allowed=",AccountInfoInteger(ACCOUNT_TRADE_ALLOWED),
         " expert_trade_allowed=",AccountInfoInteger(ACCOUNT_TRADE_EXPERT),
         " account_balance=",DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),
         " account_equity=",DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2),
         " account_margin=",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN),2),
         " account_free_margin=",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE),2),
         " probe_volume=",DoubleToString((double)InpVolumeHundredths/100.0,2),
         " trigger_offset_points=",InpTriggerOffsetPoints,
         " limit_buffer_points=",InpLimitBufferPoints,
         " sl_points=",InpStopLossDistancePoints,
         " tp_points=",InpTakeProfitDistancePoints,
         " quote_age_limit_seconds=",InpMaxQuoteAgeSeconds,
         " specified_expiry_seconds=",InpSpecifiedExpirySeconds);

   if(InpVolumeHundredths<=0 || InpTriggerOffsetPoints<=0 ||
      InpLimitBufferPoints<=0 || InpStopLossDistancePoints<=0 ||
      InpTakeProfitDistancePoints<=0 || InpMaxQuoteAgeSeconds<=0 ||
      InpSpecifiedExpirySeconds<=0)
     {
      Print("E1 PRICE PROTECTION PROBE ABORT reason=INPUTS_MUST_BE_POSITIVE");
      return;
     }

   ProbeSymbol(InpEURUSDSymbol);
   ProbeSymbol(InpXAUUSDSymbol);
   Print("E1 PRICE PROTECTION PROBE COMPLETE",
         " OrderCheck_calls_only=true",
         " no_order_send=true",
         " no_order_send_async=true",
         " no_pending_order_created=true",
         " no_order_modify_or_delete=true",
         " no_position_modify_or_close=true",
         " no_file_or_terminal_global_variable_write=true",
         " no_E1_or_E2_policy_binding=true");
  }
//+------------------------------------------------------------------+
