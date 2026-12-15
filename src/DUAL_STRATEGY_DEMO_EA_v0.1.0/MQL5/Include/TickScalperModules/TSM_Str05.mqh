//+------------------------------------------------------------------+
//| STR-05 shock-and-snap fade (registry module)                     |
//| Port of research/hft_study/catalog.py str05_snap / _str05_scan    |
//+------------------------------------------------------------------+
// Shock at a quote: z = (mid move over the last w ms) / sigma_w with
// |z| >= k, the preceding 60 s calm (|prior 60-s move| < 3 * sigma_60) and
// spread <= cap; only the first quote of each run of shock quotes counts.
// After a shock (direction d, size |move|) the module watches up to
// wait_ms: once price retraces `retrace` * size from the post-shock
// extreme it fades the shock (direction -d) if the spread is <= cap.
// SL = max(|extreme - mid| + 0.25*size, 3) ticks; TP = max(f*size, 1).
// While a shock is being watched (including the quote that fills), new
// shocks are ignored; scanning resumes on the next quote.
#ifndef TSM_STR05_MQH
#define TSM_STR05_MQH

#include "TSM_Common.mqh"

class CTsmStr05
  {
public:
   long   m_w;
   double m_k;
   double m_f;
   double m_spread_cap;
   long   m_wait_ms;
   double m_retrace;
   CTsmRollingSigma m_sig_w;
   CTsmRollingSigma m_sig_60;
   // state
   bool   m_prev_cond;
   bool   m_armed;
   int    m_d;
   double m_size;
   double m_ext;
   long   m_t0;

            CTsmStr05(void)
     {
      Configure(1000,4.0,0.5,12.0);
      ResetState(1.0);
     }
   void     Configure(const long w,const double k,const double f,const double spread_cap)
     {
      m_w=w; m_k=k; m_f=f; m_spread_cap=spread_cap; m_wait_ms=2000; m_retrace=0.2;
      m_sig_w.Configure(w,600000,100);
      m_sig_60.Configure(60000,600000,100);
     }
   void     ResetState(const double tick)
     {
      m_sig_w.Reset(tick); m_sig_60.Reset(tick);
      m_prev_cond=false; m_armed=false; m_d=0; m_size=0.0; m_ext=0.0; m_t0=0;
     }

   // Mid move (ticks) from the last quote at or before t-span to quote `to`;
   // false when unavailable (start of day or evicted history).
   bool     MoveTo(const CTsmHistory &h,const long to,const long at_time,double &mv) const
     {
      bool ev=false;
      long j=h.LastAtOrBefore(at_time,ev);
      if(j<0 || ev) return(false);
      mv=(h.Mid(to)-h.Mid(j))/h.m_tick;
      return(true);
     }

   void     OnQuote(const CTsmHistory &h,const long i,STsmSignal &out)
     {
      TSM_ClearSignal(out);
      long t=h.T(i);
      m_sig_w.OnQuote(t,h.Mid(i));
      m_sig_60.OnQuote(t,h.Mid(i));
      // ---- shock condition at this quote (evaluated on every quote)
      bool cond=false;
      double move_w=0.0;
      bool have_w=MoveTo(h,i,t-m_w,move_w);
      if(have_w)
        {
         bool ev=false;
         long j1=h.LastAtOrBefore(t-m_w,ev);
         long j2=h.LastAtOrBefore(t-m_w-60000,ev);
         if(j1>=0 && j2>=0 && !ev && m_sig_w.Valid() && m_sig_w.Value()>0.0 && m_sig_60.Valid())
           {
            double prior=(h.Mid(j1)-h.Mid(j2))/h.m_tick;
            double z=move_w/m_sig_w.Value();
            bool calm=MathAbs(prior)<3.0*m_sig_60.Value();
            cond=(calm && h.Sp(i)<=m_spread_cap && MathAbs(z)>=m_k);
           }
        }
      bool first=(cond && !m_prev_cond);
      m_prev_cond=cond;
      // ---- watching a shock
      if(m_armed)
        {
         if(t-m_t0<=m_wait_ms)
           {
            double m=h.Mt(i);
            bool fired=false;
            if(m_d>0)
              {
               if(m>m_ext) m_ext=m;
               if(m_ext-m>=m_retrace*m_size) fired=true;
              }
            else
              {
               if(m<m_ext) m_ext=m;
               if(m-m_ext>=m_retrace*m_size) fired=true;
              }
            if(fired)
              {
               m_armed=false;
               if(h.Sp(i)<=m_spread_cap)
                 {
                  out.direction=-m_d;
                  out.sl_ticks=MathMax(MathAbs(m_ext-m)+0.25*m_size,3.0);
                  out.tp_ticks=MathMax(m_f*m_size,1.0);
                 }
               return;      // the fill quote itself is not scanned for a new shock
              }
            return;
           }
         m_armed=false;     // wait expired: this quote is scanned for a new shock
        }
      if(first)
        {
         m_armed=true;
         m_d=(move_w>0.0 ? 1 : (move_w<0.0 ? -1 : 0));
         m_size=MathAbs(move_w);
         m_ext=h.Mt(i);
         m_t0=t;
        }
     }
  };

#endif
