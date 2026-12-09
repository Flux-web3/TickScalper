#ifndef TICKSCALPER_STR2_SESSION_MOMENTUM_MQH
#define TICKSCALPER_STR2_SESSION_MOMENTUM_MQH

// STR-02 v0.1.0: session-conditioned intraday momentum.
// Signal-only module. Order admission and execution are owned by the shared
// account risk governor and execution adapter in the consuming EA.

struct SSTR2Signal
  {
   bool     directional;
   int      direction;              // +1 BUY, -1 SELL, 0 FLAT
   double   displacement;
   double   atr;
   double   impulse_atr;
   double   directional_efficiency;
   datetime last_closed_bar_time;
   string   reason;
  };

void STR2_ClearSignal(SSTR2Signal &signal)
  {
   signal.directional=false;
   signal.direction=0;
   signal.displacement=0.0;
   signal.atr=0.0;
   signal.impulse_atr=0.0;
   signal.directional_efficiency=0.0;
   signal.last_closed_bar_time=0;
   signal.reason="NOT_EVALUATED";
  }

bool STR2_IsSessionOpen(const datetime server_time,
                        const int start_hour,
                        const int end_hour)
  {
   if(server_time<=0 || start_hour<0 || start_hour>23 ||
      end_hour<0 || end_hour>23 || start_hour==end_hour)
      return(false);

   MqlDateTime parts;
   if(!TimeToStruct(server_time,parts))
      return(false);

   if(start_hour<end_hour)
      return(parts.hour>=start_hour && parts.hour<end_hour);

   // Overnight window, e.g. 22:00–06:00 broker-server time.
   return(parts.hour>=start_hour || parts.hour<end_hour);
  }

bool STR2_EvaluateSessionMomentum(const string symbol,
                                  const int lookback_bars,
                                  const double min_impulse_atr,
                                  const double min_directional_efficiency,
                                  const bool use_session_filter,
                                  const int session_start_hour,
                                  const int session_end_hour,
                                  const int max_spread_points,
                                  const int max_quote_age_seconds,
                                  SSTR2Signal &signal)
  {
   STR2_ClearSignal(signal);

   if(StringFind(symbol,"EURUSD")!=0 && StringFind(symbol,"XAUUSD")!=0)
     {
      signal.reason="UNSUPPORTED_SYMBOL";
      return(false);
     }
   if(lookback_bars<4 ||
      !MathIsValidNumber(min_impulse_atr) || min_impulse_atr<=0.0 ||
      !MathIsValidNumber(min_directional_efficiency) ||
      min_directional_efficiency<=0.0 || min_directional_efficiency>1.0 ||
      max_spread_points<=0 || max_quote_age_seconds<1)
     {
      signal.reason="INVALID_STR2_PARAMETERS";
      return(false);
     }

   datetime now=TimeTradeServer();
   if(use_session_filter &&
      !STR2_IsSessionOpen(now,session_start_hour,session_end_hour))
     {
      signal.reason="SESSION_FILTER";
      return(false);
     }

   MqlTick tick;
   ZeroMemory(tick);
   double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   if(!SymbolInfoTick(symbol,tick) || tick.time<=0 ||
      !MathIsValidNumber(point) || point<=0.0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid ||
      (long)now-(long)tick.time<0 ||
      (long)now-(long)tick.time>max_quote_age_seconds ||
      (tick.ask-tick.bid)/point>(double)max_spread_points)
     {
      signal.reason="QUOTE_OR_SPREAD_GATE";
      return(false);
     }

   int available_closed_bars=Bars(symbol,PERIOD_M1)-1;
   if(available_closed_bars<lookback_bars)
     {
      signal.reason="NOT_ENOUGH_CLOSED_M1_BARS";
      return(false);
     }

   MqlRates bars[];
   ArraySetAsSeries(bars,true);
   int needed=lookback_bars+1;
   int copied=CopyRates(symbol,PERIOD_M1,1,needed,bars);
   if(copied<needed)
     {
      signal.reason="NOT_ENOUGH_CLOSED_M1_BARS";
      return(false);
     }

   // Match the full lookback_bars interval path below: bars[0] is the
   // newest closed bar and bars[lookback_bars] is the oldest endpoint.
   double displacement=bars[0].close-bars[lookback_bars].close;
   double path_length=0.0;
   double atr_sum=0.0;
   for(int i=0;i<lookback_bars;i++)
     {
      double change=bars[i].close-bars[i+1].close;
      path_length+=MathAbs(change);

      double true_range=bars[i].high-bars[i].low;
      true_range=MathMax(true_range,MathAbs(bars[i].high-bars[i+1].close));
      true_range=MathMax(true_range,MathAbs(bars[i].low-bars[i+1].close));
      atr_sum+=true_range;
     }

   double atr=atr_sum/(double)lookback_bars;
   if(!MathIsValidNumber(displacement) || !MathIsValidNumber(path_length) ||
      !MathIsValidNumber(atr) || atr<=0.0 || path_length<=0.0)
     {
      signal.reason="FEATURE_CALCULATION_INVALID";
      return(false);
     }

   double efficiency=MathAbs(displacement)/path_length;
   double impulse=MathAbs(displacement)/atr;
   if(!MathIsValidNumber(efficiency) || !MathIsValidNumber(impulse))
     {
      signal.reason="NON_FINITE_FEATURE";
      return(false);
     }
   if(impulse<min_impulse_atr)
     {
      signal.reason="IMPULSE_BELOW_ATR_THRESHOLD";
      return(false);
     }
   if(efficiency<min_directional_efficiency)
     {
      signal.reason="DIRECTIONAL_EFFICIENCY_GATE";
      return(false);
     }
   if(displacement==0.0)
     {
      signal.reason="FLAT_DIRECTION";
      return(false);
     }

   signal.directional=true;
   signal.direction=(displacement>0.0 ? 1 : -1);
   signal.displacement=displacement;
   signal.atr=atr;
   signal.impulse_atr=impulse;
   signal.directional_efficiency=efficiency;
   signal.last_closed_bar_time=bars[0].time;
   signal.reason="SESSION_MOMENTUM_CANDIDATE";
   return(true);
  }

#endif // TICKSCALPER_STR2_SESSION_MOMENTUM_MQH
