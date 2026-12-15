#ifndef TICKSCALPER_FEATUREENGINE_MQH
#define TICKSCALPER_FEATUREENGINE_MQH

#include <TickScalper/MarketData/TickBuffer.mqh>

// Converts a price difference to trade ticks, rounded to 1e-6 tick. Without the rounding a
// move of exactly N ticks can evaluate to N-1e-12 (binary representation of prices), so a
// ">= N ticks" threshold silently fails on an exact N-tick move.
double TS_PriceToTicks(const double price_difference,const double trade_tick_size)
  {
   return(MathRound(price_difference/trade_tick_size*1000000.0)/1000000.0);
  }

struct SFeatureSnapshot
  {
   bool   valid;
   string invalid_reason;
   long   latest_time_msc;
   long   lookback_elapsed_ms;           // Total oldest-to-latest feature window duration, broker milliseconds.
   ulong  quote_age_ms;                 // Local monotonic age since an OnTick event
   double bid;
   double ask;
   double spread_price;
   double spread_ticks;
   double displacement_price;
   double displacement_ticks;
   double directional_persistence;
   double velocity_ticks_per_second;
   double rms_mid_move_ticks;           // RMS of per-quote midpoint changes, in trade ticks
   long   max_intertick_gap_ms;
   int    sample_ticks;
  };

class CFeatureEngine
  {
public:
   bool Calculate(const CTickBuffer &buffer,
                  const int lookback_changes,
                  const double trade_tick_size,
                  SFeatureSnapshot &out) const
     {
      out.valid=false;
      out.invalid_reason="NOT_ENOUGH_TICKS";
      out.latest_time_msc=0;
      out.lookback_elapsed_ms=0;
      out.quote_age_ms=0;
      out.bid=0.0;
      out.ask=0.0;
      out.spread_price=0.0;
      out.spread_ticks=0.0;
      out.displacement_price=0.0;
      out.displacement_ticks=0.0;
      out.directional_persistence=0.0;
      out.velocity_ticks_per_second=0.0;
      out.rms_mid_move_ticks=0.0;
      out.max_intertick_gap_ms=0;
      out.sample_ticks=0;

      if(!MathIsValidNumber(trade_tick_size) || trade_tick_size<=0.0)
        {
         out.invalid_reason="INVALID_TRADE_TICK_SIZE";
         return(false);
        }
      if(lookback_changes<2 || buffer.Count()<lookback_changes+1)
         return(false);

      STickPoint latest,oldest,current,previous;
      if(!buffer.GetFromLatest(0,latest) || !buffer.GetFromLatest(lookback_changes,oldest))
        {
         out.invalid_reason="TICK_BUFFER_READ_ERROR";
         return(false);
        }

      double sum_abs_moves=0.0;
      double sum_squared_moves=0.0;
      long max_gap=0;

      for(int i=0;i<lookback_changes;i++)
        {
         if(!buffer.GetFromLatest(i,current) || !buffer.GetFromLatest(i+1,previous))
           {
            out.invalid_reason="TICK_BUFFER_READ_ERROR";
            return(false);
           }
         if(current.time_msc<previous.time_msc)
           {
            out.invalid_reason="NON_MONOTONIC_TICK_TIME";
            return(false);
           }
         double change=current.mid-previous.mid;
         if(!MathIsValidNumber(change))
           {
            out.invalid_reason="INVALID_PRICE_CHANGE";
            return(false);
           }
         sum_abs_moves+=MathAbs(change);
         sum_squared_moves+=change*change;
         long gap=current.time_msc-previous.time_msc;
         if(gap>max_gap)
            max_gap=gap;
        }

      out.latest_time_msc=latest.time_msc;
      out.bid=latest.bid;
      out.ask=latest.ask;
      out.spread_price=latest.spread;
      out.spread_ticks=TS_PriceToTicks(latest.spread,trade_tick_size);
      out.displacement_price=latest.mid-oldest.mid;
      out.displacement_ticks=TS_PriceToTicks(out.displacement_price,trade_tick_size);
      out.directional_persistence=(sum_abs_moves>0.0 ? MathMin(1.0,MathAbs(out.displacement_price)/sum_abs_moves) : 0.0);
      long elapsed_ms=latest.time_msc-oldest.time_msc;
      if(elapsed_ms<=0)
        {
         out.valid=false;
         out.invalid_reason="ZERO_LOOKBACK_ELAPSED_TIME";
         return(false);
        }
      out.lookback_elapsed_ms=elapsed_ms;
      double elapsed_seconds=(double)elapsed_ms/1000.0;
      out.velocity_ticks_per_second=out.displacement_ticks/elapsed_seconds;
      out.rms_mid_move_ticks=MathSqrt(sum_squared_moves/(double)lookback_changes)/trade_tick_size;
      out.max_intertick_gap_ms=max_gap;
      out.sample_ticks=lookback_changes+1;

      if(!MathIsValidNumber(out.spread_ticks) || !MathIsValidNumber(out.displacement_ticks) ||
         !MathIsValidNumber(out.directional_persistence) || !MathIsValidNumber(out.velocity_ticks_per_second) ||
         !MathIsValidNumber(out.rms_mid_move_ticks))
        {
         out.valid=false;
         out.invalid_reason="NON_FINITE_FEATURE";
         return(false);
        }

      out.valid=true;
      out.invalid_reason="OK";
      return(true);
     }
  };

#endif // TICKSCALPER_FEATUREENGINE_MQH
