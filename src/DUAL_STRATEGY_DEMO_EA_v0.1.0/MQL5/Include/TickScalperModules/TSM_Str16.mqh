//+------------------------------------------------------------------+
//| STR-16 band-breakout stop entry: band/setup engine                |
//| Port of research/hft_study/catalog.py m1_envelope, lwma_bands and |
//| the setup/spread-gate lines of run_str16                         |
//+------------------------------------------------------------------+
// Bars are Bid-based tf-minute bars that also break at a new trading day.
// The forming bar is included (MT4 shift 0).
//   ENV : lower = SMA(period, bar HIGH) * (1 - dev/100)
//         upper = SMA(period, bar LOW)  * (1 + dev/100)
//   LWMA: lower = LWMA(period, bar LOW), upper = LWMA(period, bar HIGH)
//         (forming bar weight `period`, k bars back weight period-k)
// Both need period-1 completed bars of the same day.
// Setup at a quote: forming-bar range > filt ticks and Bid < lower (buy
// stop) or Bid > upper (sell stop). Optional spread gate: mean spread of
// the last 30 quotes + commission (6 ticks) <= gate ticks.
// Sums are accumulated in the same order as numpy (cumsum over all bars or
// quotes since start), so the results match the research code exactly.
// This module only produces setups; order placement, trailing, expiry and
// cancellation live in the EA (D14) and run through the risk governor.
#ifndef TSM_STR16_MQH
#define TSM_STR16_MQH

#include "TSM_Common.mqh"

#define TSM_STR16_RING        64
#define TSM_STR16_SPREAD_N    30
#define TSM_STR16_COMMISSION  6.0

class CTsmStr16
  {
public:
   int    m_period;
   double m_dev;
   bool   m_lwma;
   long   m_tf_ms;
   double m_filt;
   double m_gate;      // <=0: no spread gate
   double m_tick;
   // bars
   long   m_nb;        // bars started since start (forming bar index = m_nb-1)
   long   m_bar_ix;
   long   m_bar_day;
   double m_fh;
   double m_fl;
   double m_hi[TSM_STR16_RING];
   double m_lo[TSM_STR16_RING];
   long   m_day[TSM_STR16_RING];
   double m_ch[TSM_STR16_RING];   // cumulative completed-bar HIGH sum before bar b
   double m_cl[TSM_STR16_RING];
   double m_ch_run;
   double m_cl_run;
   // spreads
   long   m_nq;
   double m_cs;                   // cumulative spread through the last quote
   double m_cring[TSM_STR16_RING];// cumulative spread before quote j
   // last outputs
   double m_lower;
   double m_upper;
   double m_range;
   bool   m_bands_valid;

            CTsmStr16(void)
     {
      Configure(5,0.02,false,1,150.0,12.0);
      ResetState(1.0);
     }
   void     Configure(const int period,const double dev,const bool lwma,const int tf_min,
                      const double filt_ticks,const double gate_ticks)
     {
      m_period=period; m_dev=dev; m_lwma=lwma; m_tf_ms=(long)tf_min*60000;
      m_filt=filt_ticks; m_gate=gate_ticks;
     }
   bool     ValidConfig(void) const
     {
      return(m_period>=2 && m_period<TSM_STR16_RING/2 && m_tf_ms>0 &&
             m_dev>=0.0 && m_filt>=0.0);
     }
   void     ResetState(const double tick)
     {
      m_tick=tick;
      m_nb=0; m_bar_ix=-1; m_bar_day=-1; m_fh=0.0; m_fl=0.0;
      m_ch_run=0.0; m_cl_run=0.0;
      m_nq=0; m_cs=0.0;
      m_lower=0.0; m_upper=0.0; m_range=0.0; m_bands_valid=false;
      for(int i=0;i<TSM_STR16_RING;i++)
        {
         m_hi[i]=0.0; m_lo[i]=0.0; m_day[i]=-1; m_ch[i]=0.0; m_cl[i]=0.0; m_cring[i]=0.0;
        }
     }

   // One quote. Returns setup direction (+1 buy stop, -1 sell stop, 0 none);
   // gate_ok reports the spread gate (true when the gate is off).
   int      OnQuote(const long t,const double bid,const double ask,const long day,bool &gate_ok)
     {
      // spread gate (global running window, as research)
      m_cring[(int)(m_nq%TSM_STR16_RING)]=m_cs;
      m_cs+=ask-bid;
      long lo=m_nq-(TSM_STR16_SPREAD_N-1);
      if(lo<0) lo=0;
      double avg=(m_cs-m_cring[(int)(lo%TSM_STR16_RING)])/(double)(m_nq+1-lo);
      m_nq++;
      gate_ok=(m_gate<=0.0 || avg+TSM_STR16_COMMISSION*m_tick<=m_gate*m_tick+1e-12);

      // bars
      long bix=t/m_tf_ms;
      if(m_nb==0 || bix!=m_bar_ix || day!=m_bar_day)
        {
         if(m_nb>0)
           {
            int pb=(int)((m_nb-1)%TSM_STR16_RING);
            m_hi[pb]=m_fh; m_lo[pb]=m_fl;
            m_ch_run+=m_fh; m_cl_run+=m_fl;
           }
         int b=(int)(m_nb%TSM_STR16_RING);
         m_day[b]=day; m_ch[b]=m_ch_run; m_cl[b]=m_cl_run;
         m_nb++;
         m_bar_ix=bix; m_bar_day=day;
         m_fh=bid; m_fl=bid;
        }
      else
        {
         if(bid>m_fh) m_fh=bid;
         if(bid<m_fl) m_fl=bid;
        }
      long cur=m_nb-1;
      long k=m_period-1;
      m_bands_valid=(cur>=k && m_day[(int)((cur-k)%TSM_STR16_RING)]==m_day[(int)(cur%TSM_STR16_RING)]);
      m_range=m_fh-m_fl;
      if(!m_bands_valid)
         return(0);
      if(!m_lwma)
        {
         double ph=m_ch[(int)(cur%TSM_STR16_RING)]-m_ch[(int)((cur-k)%TSM_STR16_RING)];
         double pl=m_cl[(int)(cur%TSM_STR16_RING)]-m_cl[(int)((cur-k)%TSM_STR16_RING)];
         double sma_h=(ph+m_fh)/(double)m_period;
         double sma_l=(pl+m_fl)/(double)m_period;
         m_lower=sma_h*(1.0-m_dev/100.0);
         m_upper=sma_l*(1.0+m_dev/100.0);
        }
      else
        {
         double wsum=(double)m_period*(double)(m_period+1)/2.0;
         double sh=0.0,sl=0.0;
         for(long j=1;j<m_period;j++)
           {
            double w=(double)(m_period-j);
            sh+=w*m_hi[(int)((cur-j)%TSM_STR16_RING)];
            sl+=w*m_lo[(int)((cur-j)%TSM_STR16_RING)];
           }
         m_lower=(sl+(double)m_period*m_fl)/wsum;
         m_upper=(sh+(double)m_period*m_fh)/wsum;
        }
      if(!(m_range>m_filt*m_tick))
         return(0);
      if(bid<m_lower) return(1);
      if(bid>m_upper) return(-1);
      return(0);
     }
  };

#endif
