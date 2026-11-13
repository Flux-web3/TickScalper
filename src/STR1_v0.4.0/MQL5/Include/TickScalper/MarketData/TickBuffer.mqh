#ifndef TICKSCALPER_TICKBUFFER_MQH
#define TICKSCALPER_TICKBUFFER_MQH

struct STickPoint
  {
   long      time_msc;
   double    bid;
   double    ask;
   double    mid;
   double    spread;
   double    last;
   ulong     volume;
   double    volume_real;
   uint      flags;
  };

class CTickBuffer
  {
private:
   STickPoint m_data[];
   int        m_capacity;
   int        m_count;
   int        m_next;
   long       m_latest_time_msc;

public:
                     CTickBuffer(void)
     {
      m_capacity=0;
      m_count=0;
      m_next=0;
      m_latest_time_msc=0;
     }

   bool              Init(const int capacity)
     {
      if(capacity<32)
         return(false);
      if(ArrayResize(m_data,capacity)!=capacity)
         return(false);
      m_capacity=capacity;
      m_count=0;
      m_next=0;
      m_latest_time_msc=0;
      return(true);
     }

   // Duplicate suppression is deliberately NOT performed here. The collector
   // uses a timestamp + within-millisecond sequence cursor. This preserves
   // legitimate identical quote records sharing the same millisecond.
   bool              Add(const MqlTick &tick)
     {
      if(m_capacity<=0 || tick.time_msc<=0)
         return(false);
      if(!MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
         !MathIsValidNumber(tick.last) || !MathIsValidNumber(tick.volume_real))
         return(false);
      if(tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid)
         return(false);
      if(m_latest_time_msc>0 && tick.time_msc<m_latest_time_msc)
         return(false);

      STickPoint point;
      point.time_msc=tick.time_msc;
      point.bid=tick.bid;
      point.ask=tick.ask;
      point.spread=tick.ask-tick.bid;
      point.mid=tick.bid+point.spread*0.5;
      if(!MathIsValidNumber(point.spread) || !MathIsValidNumber(point.mid) || point.spread<0.0)
         return(false);
      point.last=tick.last;
      point.volume=tick.volume;
      point.volume_real=tick.volume_real;
      point.flags=tick.flags;

      m_data[m_next]=point;
      m_next++;
      if(m_next>=m_capacity)
         m_next=0;
      if(m_count<m_capacity)
         m_count++;
      if(tick.time_msc>m_latest_time_msc)
         m_latest_time_msc=tick.time_msc;
      return(true);
     }

   void              Clear(void)
     {
      m_count=0;
      m_next=0;
      m_latest_time_msc=0;
     }

   int               Count(void) const { return(m_count); }
   int               Capacity(void) const { return(m_capacity); }
   long              LatestTimeMsc(void) const { return(m_latest_time_msc); }

   bool              GetFromLatest(const int offset,STickPoint &point) const
     {
      if(offset<0 || offset>=m_count || m_capacity<=0)
         return(false);
      int index=m_next-1-offset;
      while(index<0)
         index+=m_capacity;
      point=m_data[index];
      return(true);
     }
  };

#endif // TICKSCALPER_TICKBUFFER_MQH
