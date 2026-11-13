#ifndef TICKSCALPER_QUOTECURSOR_MQH
#define TICKSCALPER_QUOTECURSOR_MQH

// Canonical collection cursor. Same algorithm as the v0.2.1 active-millisecond
// group cursor, extracted into a class so it can be driven by array fixtures.
// The cursor is only ever advanced through Append(), and the collector calls
// Append() only after a poll has been judged clean. A failed, partial or
// changed-prefix response never reaches Append().

enum ENUM_STR1_RECON
  {
   STR1_RECON_OK=0,
   STR1_RECON_PREFIX_INCOMPLETE=1,
   STR1_RECON_PREFIX_CHANGED=2
  };

bool Str1SameTick(const MqlTick &a,const MqlTick &b)
  {
   return(a.time_msc==b.time_msc &&
          a.bid==b.bid &&
          a.ask==b.ask &&
          a.last==b.last &&
          a.volume==b.volume &&
          a.volume_real==b.volume_real &&
          a.flags==b.flags);
  }

// Structural validation of a raw quote record. Returns "OK" or a reason.
// latest_msc is the newest time already admitted to the feature buffer (0 if none).
string Str1RawValidation(const MqlTick &tick,const long latest_msc)
  {
   if(tick.time_msc<=0)
      return("INVALID_TIME");
   if(!MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      !MathIsValidNumber(tick.last) || !MathIsValidNumber(tick.volume_real))
      return("NON_FINITE_FIELD");
   if(tick.bid<=0.0 || tick.ask<=0.0)
      return("NON_POSITIVE_PRICE");
   if(tick.ask<tick.bid)
      return("CROSSED_QUOTE");
   if(latest_msc>0 && tick.time_msc<latest_msc)
      return("OUT_OF_ORDER_TIME");
   return("OK");
  }

class CQuoteCursor
  {
private:
   MqlTick m_group[];
   int     m_count;
   long    m_time_msc;
   int     m_limit;
public:
                     CQuoteCursor(void) { m_count=0; m_time_msc=0; m_limit=0; }
   void              Init(const int group_limit)
     {
      ArrayResize(m_group,0);
      m_count=0;
      m_time_msc=0;
      m_limit=group_limit;
     }
   void              Reset(void)
     {
      ArrayResize(m_group,0);
      m_count=0;
      m_time_msc=0;
     }
   long              TimeMsc(void) const { return(m_time_msc); }
   int               Count(void) const { return(m_count); }
   bool              GroupFull(void) const { return(m_limit>0 && m_count>=m_limit); }

   // Read-only check of the returned prefix against the stored active-ms group.
   ENUM_STR1_RECON   Reconcile(const MqlTick &ticks[],const int copied,int &matched) const
     {
      matched=0;
      if(m_count<=0)
         return(STR1_RECON_OK);
      while(matched<copied && matched<m_count && ticks[matched].time_msc==m_time_msc)
        {
         if(!Str1SameTick(ticks[matched],m_group[matched]))
            return(STR1_RECON_PREFIX_CHANGED);
         matched++;
        }
      if(matched<m_count)
         return(STR1_RECON_PREFIX_INCOMPLETE);
      return(STR1_RECON_OK);
     }

   // Appends one accepted record. ordinal receives its position in the ms group.
   bool              Append(const MqlTick &tick,int &ordinal)
     {
      ordinal=-1;
      if(tick.time_msc<m_time_msc)
         return(false);
      if(tick.time_msc>m_time_msc)
        {
         ArrayResize(m_group,0);
         m_count=0;
         m_time_msc=tick.time_msc;
        }
      int reserve=(m_limit>0 ? m_limit : 16);
      if(ArrayResize(m_group,m_count+1,reserve)!=m_count+1)
         return(false);
      ordinal=m_count;
      m_group[m_count]=tick;
      m_count++;
      return(true);
     }
  };

#endif // TICKSCALPER_QUOTECURSOR_MQH
