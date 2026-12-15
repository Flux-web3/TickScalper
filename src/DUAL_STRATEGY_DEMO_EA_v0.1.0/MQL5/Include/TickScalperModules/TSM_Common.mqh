//+------------------------------------------------------------------+
//| TickScalper registry modules - shared quote history and features |
//+------------------------------------------------------------------+
// Written in the subset of MQL5 that is also valid C++ (classes, fixed
// member arrays, scalar types, Math* calls). The same source text is
// compiled by MetaEditor for the EA and by g++ with a small shim for the
// Python<->MQL5 equivalence tests (research/tests/test_mql5_equivalence.py).
// Do not use MQL5-only syntax here (dynamic arrays, strings, pointers,
// ArrayResize, datetime); the equivalence test would stop compiling.
//
// Units: prices are converted to trade ticks (price / trade tick size).
// Times are broker tick times in milliseconds (MqlTick.time_msc).
// A module is Reset() at the start of each trading day (and after a feed
// fault); research resets at each contiguous data segment, which has a
// one-hour warm-up before any session window.
#ifndef TSM_COMMON_MQH
#define TSM_COMMON_MQH

#define TSM_HISTORY_CAPACITY 32768   // power of two
#define TSM_HISTORY_MASK     32767
#define TSM_SIGMA_RING       8192    // >= lookback/grid + lag + 1 (6000 + 600 + 1)
#define TSM_SIGMA_MASK       8191

// numpy.round(x, 6) equivalent (round half to even on the scaled value).
double TSM_Round6(const double x)
  {
   double s=x*1000000.0;
   double f=MathFloor(s);
   double d=s-f;
   double r=f;
   if(d>0.5) r=f+1.0;
   else if(d==0.5) r=(MathMod(f,2.0)==0.0 ? f : f+1.0);
   return(r/1000000.0);
  }

// Quote history of the current day: time, mid price, rounded mid in ticks
// and spread in ticks, addressed by the day's quote ordinal (0..count-1).
class CTsmHistory
  {
public:
   long   m_t[TSM_HISTORY_CAPACITY];
   double m_mid[TSM_HISTORY_CAPACITY];      // (bid+ask)*0.5, price
   double m_mt[TSM_HISTORY_CAPACITY];       // round((bid+ask)*0.5/tick, 6)
   double m_sp[TSM_HISTORY_CAPACITY];       // round((ask-bid)/tick, 6)
   long   m_count;
   double m_tick;

            CTsmHistory(void) { m_count=0; m_tick=0.0; }
   void     Reset(const double tick) { m_count=0; m_tick=tick; }
   long     Count(void) const { return(m_count); }
   long     Oldest(void) const { return(m_count>TSM_HISTORY_CAPACITY ? m_count-TSM_HISTORY_CAPACITY : 0); }
   bool     Has(const long i) const { return(i>=Oldest() && i<m_count && i>=0); }
   long     T(const long i) const { return(m_t[(int)(i & TSM_HISTORY_MASK)]); }
   double   Mid(const long i) const { return(m_mid[(int)(i & TSM_HISTORY_MASK)]); }
   double   Mt(const long i) const { return(m_mt[(int)(i & TSM_HISTORY_MASK)]); }
   double   Sp(const long i) const { return(m_sp[(int)(i & TSM_HISTORY_MASK)]); }

   long     Add(const long t,const double bid,const double ask)
     {
      int k=(int)(m_count & TSM_HISTORY_MASK);
      m_t[k]=t;
      m_mid[k]=(bid+ask)*0.5;
      m_mt[k]=TSM_Round6(m_mid[k]/m_tick);
      m_sp[k]=TSM_Round6((ask-bid)/m_tick);
      m_count++;
      return(m_count-1);
     }

   // Ordinal of the last quote with time <= x; -1 if none (also -1 when the
   // answer has been evicted from the ring: callers then treat it as unknown).
   long     LastAtOrBefore(const long x,bool &evicted) const
     {
      evicted=false;
      long lo=Oldest(),hi=m_count-1;
      if(m_count==0 || T(lo)>x)
        {
         if(m_count>TSM_HISTORY_CAPACITY) evicted=true;
         return(-1);
        }
      while(lo<hi)
        {
         long mid=(lo+hi+1)/2;
         if(T(mid)<=x) lo=mid; else hi=mid-1;
        }
      return(lo);
     }
  };

// Causal rolling sigma (hft_study.strategies._rolling_sigma): RMS of w-ms mid
// moves (in ticks) sampled on a grid_ms grid that starts at the day's first
// quote, over the previous lookback_ms; the value at a quote uses grid points
// strictly before it. Cumulative sums mirror numpy's cumsum order.
class CTsmRollingSigma
  {
public:
   int    m_lag;
   int    m_len;
   long   m_grid;
   double m_gm[TSM_SIGMA_RING];     // grid mid (price)
   double m_cum[TSM_SIGMA_RING];    // cumulative sum of r^2 up to each grid point
   long   m_gcount;
   long   m_gnext;
   double m_last_mid;
   bool   m_started;
   double m_tick;
   double m_value;                  // sigma at the latest quote (NaN-like: <0 means unknown)

            CTsmRollingSigma(void) { m_lag=10; m_len=6000; m_grid=100; Reset(1.0); }
   void     Configure(const long w_ms,const long lookback_ms,const long grid_ms)
     {
      m_grid=grid_ms;
      m_lag=(int)(w_ms/grid_ms);
      m_len=(int)(lookback_ms/grid_ms);
     }
   void     Reset(const double tick)
     {
      m_tick=tick; m_gcount=0; m_gnext=0; m_last_mid=0.0; m_started=false; m_value=-1.0;
     }
   bool     Valid(void) const { return(m_value>=0.0); }
   double   Value(void) const { return(m_value); }

   void     Append(const double gm)
     {
      long g=m_gcount;
      int  k=(int)(g & TSM_SIGMA_MASK);
      m_gm[k]=gm;
      double r=0.0;
      if(g>=m_lag)
         r=(gm-m_gm[(int)((g-m_lag) & TSM_SIGMA_MASK)])/m_tick;
      double prev=(g>0 ? m_cum[(int)((g-1) & TSM_SIGMA_MASK)] : 0.0);
      m_cum[k]=prev+r*r;
      m_gcount++;
     }

   // Call once per quote, before any decision at that quote.
   void     OnQuote(const long t,const double mid)
     {
      if(!m_started)
        {
         m_started=true;
         m_gnext=t;
         m_value=-1.0;
         m_last_mid=mid;
         return;
        }
      while(m_gnext<t)
        {
         Append(m_last_mid);
         m_gnext+=m_grid;
        }
      long k=m_gcount-1;                     // last grid point strictly before t
      if(k>=(long)m_len+m_lag && m_len>0)
        {
         double ms=(m_cum[(int)(k & TSM_SIGMA_MASK)]-m_cum[(int)((k-m_len) & TSM_SIGMA_MASK)])/(double)m_len;
         m_value=MathSqrt(ms);
        }
      else
         m_value=-1.0;
      m_last_mid=mid;
     }
  };

// Signal produced by a module on the current quote.
struct STsmSignal
  {
   int    direction;     // +1 buy, -1 sell, 0 none
   double sl_ticks;      // stop distance from the entry side
   double tp_ticks;      // target distance (0 = none)
  };

void TSM_ClearSignal(STsmSignal &s)
  {
   s.direction=0;
   s.sl_ticks=0.0;
   s.tp_ticks=0.0;
  }

#endif
