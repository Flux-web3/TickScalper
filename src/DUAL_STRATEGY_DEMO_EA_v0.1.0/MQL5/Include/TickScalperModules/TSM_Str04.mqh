//+------------------------------------------------------------------+
//| STR-04 normalised micro-pullback continuation (registry module)  |
//| Port of research/hft_study/catalog.py _str04_scan / str04_norm   |
//+------------------------------------------------------------------+
// At each quote `cur`, search pivots p from newest to oldest with
// min_pbq..max_pbq quotes between p and cur (and age <= max_age ms):
//  - impulse s0=p-L .. p: |disp| >= min_disp, persistence >= min_pers,
//    pivot is the impulse extreme, no quote of [s0, cur] has spread > cap,
//    no gap > max_gap ms inside [s0, cur];
//  - pullback p+1 .. cur-1 never exceeds the pivot, depth > 0 and
//    depth/|disp| inside [fr_lo, fr_hi];
//  - confirmation: mid at cur beyond the pivot by >= buf.
// Each pivot fires at most once. Thresholds are in symbol-scaled ticks
// (scale 1 for EURUSD, 10 for XAUUSD), as in the research catalogue.
#ifndef TSM_STR04_MQH
#define TSM_STR04_MQH

#include "TSM_Common.mqh"

#define TSM_STR04_RING 128
#define TSM_STR04_MASK 127

class CTsmStr04
  {
public:
   int    m_L;
   double m_min_disp;     // already scaled
   double m_min_pers;
   int    m_min_pbq;
   int    m_max_pbq;
   double m_fr_lo,m_fr_hi;
   double m_buf;          // already scaled
   long   m_max_age;
   double m_max_sp;
   long   m_max_gap;
   bool   m_sigma_exits;  // false: EA exits (fixed SL + trailing); true: sigma SL/TP
   double m_scale;
   bool   m_used[TSM_STR04_RING];
   CTsmRollingSigma m_sigma;

            CTsmStr04(void)
     {
      Configure(12,4.0,0.2,0.5,false,12.0,1.0);
      m_sigma.Configure(1000,600000,100);
      ResetState(1.0);
     }
   void     Configure(const int lookback,const double min_disp,const double fr_lo,const double fr_hi,
                      const bool sigma_exits,const double spread_cap,const double scale)
     {
      m_L=lookback; m_min_disp=min_disp*scale; m_min_pers=0.6; m_min_pbq=1; m_max_pbq=6;
      m_fr_lo=fr_lo; m_fr_hi=fr_hi; m_buf=1.0*scale; m_max_age=3000; m_max_sp=spread_cap;
      m_max_gap=500; m_sigma_exits=sigma_exits; m_scale=scale;
     }
   void     ResetState(const double tick)
     {
      m_sigma.Reset(tick);
      for(int k=0;k<TSM_STR04_RING;k++) m_used[k]=false;
     }

   void     OnQuote(const CTsmHistory &h,const long cur,STsmSignal &out)
     {
      TSM_ClearSignal(out);
      m_sigma.OnQuote(h.T(cur),h.Mid(cur));
      m_used[(int)(cur & TSM_STR04_MASK)]=false;
      double eps=1e-6;
      if(cur<m_L+m_min_pbq+1)
         return;
      long first_p=cur-m_max_pbq-1;
      if(first_p<m_L) first_p=m_L;
      long last_p=cur-m_min_pbq-1;
      for(long p=last_p;p>=first_p;p--)
        {
         if(m_used[(int)(p & TSM_STR04_MASK)]) continue;
         long cnt=cur-p-1;
         if(cnt<m_min_pbq || cnt>m_max_pbq) continue;
         if(h.T(cur)-h.T(p)>m_max_age) continue;
         long s0=p-m_L;
         if(s0<0 || !h.Has(s0)) continue;
         double path=0.0;
         for(long k=s0+1;k<=p;k++) path+=MathAbs(h.Mt(k)-h.Mt(k-1));
         if(path<=eps) continue;
         double disp=h.Mt(p)-h.Mt(s0);
         double pers=MathAbs(disp)/path;
         if(MathAbs(disp)<m_min_disp) continue;
         if(pers+1e-12<m_min_pers) continue;
         double msp=0.0;
         long mgap=0;
         for(long k=s0;k<=cur;k++)
           {
            if(h.Sp(k)>msp) msp=h.Sp(k);
            if(k>s0 && h.T(k)-h.T(k-1)>mgap) mgap=h.T(k)-h.T(k-1);
           }
         if(msp>m_max_sp || mgap>m_max_gap) continue;
         double pm=h.Mt(p);
         bool bad=false;
         double depth=0.0;
         bool conf=false;
         int dirn=0;
         if(disp>0.0)
           {
            for(long k=s0;k<p;k++) if(h.Mt(k)>pm+eps) { bad=true; break; }
            if(bad) continue;
            double mn=1e300;
            for(long k=p+1;k<cur;k++)
              {
               if(h.Mt(k)>pm+eps) { bad=true; break; }
               if(h.Mt(k)<mn) mn=h.Mt(k);
              }
            if(bad) continue;
            depth=pm-mn;
            conf=(h.Mt(cur)>=pm+m_buf-eps);
            dirn=1;
           }
         else
           {
            for(long k=s0;k<p;k++) if(h.Mt(k)<pm-eps) { bad=true; break; }
            if(bad) continue;
            double mx=-1e300;
            for(long k=p+1;k<cur;k++)
              {
               if(h.Mt(k)<pm-eps) { bad=true; break; }
               if(h.Mt(k)>mx) mx=h.Mt(k);
              }
            if(bad) continue;
            depth=mx-pm;
            conf=(h.Mt(cur)<=pm-m_buf+eps);
            dirn=-1;
           }
         if(!conf || depth<=0.0) continue;
         double frac=depth/MathAbs(disp);
         if(!(m_fr_lo-1e-12<=frac && frac<=m_fr_hi+1e-12)) continue;
         m_used[(int)(p & TSM_STR04_MASK)]=true;
         if(m_sigma_exits)
           {
            double sg=m_sigma.Value();
            if(!m_sigma.Valid() || !(sg>0.0))
               return;                           // research drops the signal (no sigma)
            out.direction=dirn;
            out.sl_ticks=MathMax(sg,3.0);
            out.tp_ticks=MathMax(sg,1.0);
           }
         else
           {
            out.direction=dirn;
            out.sl_ticks=10.0*m_scale;            // EA exits: fixed stop, trailing 12/8 (scaled), no TP
            out.tp_ticks=0.0;
           }
         return;
        }
     }
  };

#endif
