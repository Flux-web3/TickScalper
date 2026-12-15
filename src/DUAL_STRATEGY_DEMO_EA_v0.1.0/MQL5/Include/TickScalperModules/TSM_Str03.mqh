//+------------------------------------------------------------------+
//| STR-03 volatility-compression breakout (registry module)         |
//| Port of research/hft_study/catalog.py str03_breakout             |
//+------------------------------------------------------------------+
// At each quote: hi/lo = max/min rounded mid (ticks) over the quotes of
// [t - wc, t) (current quote excluded); the window is "full" once wc ms of
// the day have elapsed. With sigma = rolling sigma of 1-s moves:
//   compressed = (hi - lo) <= c * sigma
//   buy  when compressed and mid >= hi + b * sigma
//   sell when compressed and mid <= lo - b * sigma
// Only the first quote of each run of breakout quotes signals. Spread must
// be <= the spread cap. SL = max(sl_sig*sigma, 3), TP = max(tp_sig*sigma, 1).
#ifndef TSM_STR03_MQH
#define TSM_STR03_MQH

#include "TSM_Common.mqh"

#define TSM_DEQUE_CAPACITY 16384
#define TSM_DEQUE_MASK     16383

class CTsmStr03
  {
public:
   // configuration
   long   m_wc_ms;
   double m_c;
   double m_b;
   double m_tp_sig;
   double m_sl_sig;
   double m_spread_cap;
   // state
   CTsmRollingSigma m_sigma;
   long   m_qmax[TSM_DEQUE_CAPACITY];   // history ordinals, monotonic deques
   long   m_qmin[TSM_DEQUE_CAPACITY];
   long   m_hmax,m_tmax,m_hmin,m_tmin;
   long   m_first_t;
   bool   m_prev_sig;
   bool   m_fault;                      // deque overflow / evicted history: no signals until Reset

            CTsmStr03(void)
     {
      m_wc_ms=30000; m_c=4.0; m_b=0.5; m_tp_sig=2.0; m_sl_sig=1.0; m_spread_cap=12.0;
      m_sigma.Configure(1000,600000,100);
      ResetState(1.0);
     }
   void     Configure(const long wc_ms,const double c,const double b,const double tp_sig,
                      const double sl_sig,const double spread_cap)
     {
      m_wc_ms=wc_ms; m_c=c; m_b=b; m_tp_sig=tp_sig; m_sl_sig=sl_sig; m_spread_cap=spread_cap;
     }
   void     ResetState(const double tick)
     {
      m_sigma.Reset(tick);
      m_hmax=0; m_tmax=0; m_hmin=0; m_tmin=0;
      m_first_t=0; m_prev_sig=false; m_fault=false;
     }

   // `i` is the ordinal of the quote just added to `h` (the day's history).
   void     OnQuote(const CTsmHistory &h,const long i,STsmSignal &out)
     {
      TSM_ClearSignal(out);
      long t=h.T(i);
      m_sigma.OnQuote(t,h.Mid(i));
      if(i==0)
        {
         m_hmax=0; m_tmax=0; m_hmin=0; m_tmin=0;
         m_first_t=t;
        }
      else
        {
         long j=i-1;
         double mj=h.Mt(j);
         while(m_tmax>m_hmax && h.Mt(m_qmax[(int)((m_tmax-1) & TSM_DEQUE_MASK)])<=mj) m_tmax--;
         if(m_tmax-m_hmax>=TSM_DEQUE_CAPACITY) m_fault=true;
         m_qmax[(int)(m_tmax & TSM_DEQUE_MASK)]=j; m_tmax++;
         while(m_tmin>m_hmin && h.Mt(m_qmin[(int)((m_tmin-1) & TSM_DEQUE_MASK)])>=mj) m_tmin--;
         if(m_tmin-m_hmin>=TSM_DEQUE_CAPACITY) m_fault=true;
         m_qmin[(int)(m_tmin & TSM_DEQUE_MASK)]=j; m_tmin++;
        }
      while(m_hmax<m_tmax && h.T(m_qmax[(int)(m_hmax & TSM_DEQUE_MASK)])<t-m_wc_ms) m_hmax++;
      while(m_hmin<m_tmin && h.T(m_qmin[(int)(m_hmin & TSM_DEQUE_MASK)])<t-m_wc_ms) m_hmin++;
      bool sig=false;
      int  dir=0;
      double sigma=m_sigma.Value();
      if(!m_fault && m_hmax<m_tmax && m_hmin<m_tmin && m_sigma.Valid() && sigma>0.0 &&
         t-m_first_t>=m_wc_ms && h.Sp(i)<=m_spread_cap)
        {
         long qa=m_qmax[(int)(m_hmax & TSM_DEQUE_MASK)];
         long qb=m_qmin[(int)(m_hmin & TSM_DEQUE_MASK)];
         if(!h.Has(qa) || !h.Has(qb))
            m_fault=true;
         else
           {
            double hi=h.Mt(qa),lo=h.Mt(qb),m=h.Mt(i);
            if(hi-lo<=m_c*sigma)
              {
               if(m>=hi+m_b*sigma) { sig=true; dir=1; }
               else if(m<=lo-m_b*sigma) { sig=true; dir=-1; }
              }
           }
        }
      if(sig && !m_prev_sig)
        {
         out.direction=dir;
         out.sl_ticks=MathMax(m_sl_sig*sigma,3.0);
         out.tp_ticks=MathMax(m_tp_sig*sigma,1.0);
        }
      m_prev_sig=sig;
     }
  };

#endif
