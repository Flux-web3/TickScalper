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

// Produces disjoint inclusive millisecond ranges [from,mid] and [mid+1,to].
// A timestamp group is never divided because both children use integer-ms bounds.
bool Str1RangeRequestAllowed(const int requests_used,const int requests_limit)
  {
   return(requests_used>=0 && requests_limit>0 && requests_used<requests_limit);
  }

enum ENUM_STR1_RANGE_LEAF_ACTION
  {
   STR1_RANGE_LEAF_ACCEPT=0,
   STR1_RANGE_LEAF_EMPTY=1,
   STR1_RANGE_LEAF_SPLIT=2,
   STR1_RANGE_LEAF_RETRY=3,
   STR1_RANGE_LEAF_FAULT=4
  };

ENUM_STR1_RANGE_LEAF_ACTION Str1ClassifyRangeLeaf(const int copied,const int api_error,
                                                   const int buffer_capacity,
                                                   const ulong from_msc,const ulong to_msc)
  {
   if(api_error==ERR_HISTORY_TIMEOUT)
      return(STR1_RANGE_LEAF_RETRY);
   if(api_error==ERR_HISTORY_SMALL_BUFFER || copied>=buffer_capacity)
     {
      if(to_msc>from_msc)
         return(STR1_RANGE_LEAF_SPLIT);
      return(STR1_RANGE_LEAF_FAULT);
     }
   if(copied<0 || api_error!=0)
      return(STR1_RANGE_LEAF_RETRY);
   if(copied==0)
      return(STR1_RANGE_LEAF_EMPTY);
   return(STR1_RANGE_LEAF_ACCEPT);
  }

bool Str1RangeBoundReached(const ulong latest_msc,const ulong frozen_to_msc)
  {
   return(frozen_to_msc==0 || latest_msc>=frozen_to_msc);
  }

bool Str1RangeAggregateAllowed(const int current_count,const int added_count,const int maximum_count)
  {
   if(current_count<0 || added_count<0 || maximum_count<0 || current_count>maximum_count)
      return(false);
   return(added_count<=maximum_count-current_count);
  }

bool Str1RangeConnectionStable(const ulong transitions_before,const ulong transitions_after)
  {
   return(transitions_before==transitions_after);
  }

bool Str1SplitMillisecondRange(const ulong from_msc,const ulong to_msc,ulong &mid_msc)
  {
   mid_msc=0;
   if(to_msc<=from_msc)
      return(false);
   mid_msc=from_msc+(to_msc-from_msc)/2;
   return(mid_msc>=from_msc && mid_msc<to_msc);
  }

enum ENUM_STR1_CONNECTION_READINESS
  {
   STR1_READINESS_READY=0,
   STR1_READINESS_WAIT_CONNECTION=1,
   STR1_READINESS_WAIT_SYMBOL_SYNC=2,
   STR1_READINESS_RECOVERY_PENDING=3
  };

ENUM_STR1_CONNECTION_READINESS Str1ConnectionReadiness(const bool terminal_connected,
                                                        const bool symbol_synchronized,
                                                        const bool recovery_required)
  {
   if(!terminal_connected)
      return(STR1_READINESS_WAIT_CONNECTION);
   if(!symbol_synchronized)
      return(STR1_READINESS_WAIT_SYMBOL_SYNC);
   if(recovery_required)
      return(STR1_READINESS_RECOVERY_PENDING);
   return(STR1_READINESS_READY);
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

#define STR1_RANGE_BUFFER_CAPACITY 150000

bool Str1RangeBufferLimitAllowed(const int requested_capacity,const int static_capacity)
  {
   return(requested_capacity>0 && static_capacity>0 && requested_capacity<=static_capacity);
  }

enum ENUM_STR1_FLAG_VALUE_STATUS
  {
   STR1_FLAG_VALUE_NOT_COMPARABLE=0,
   STR1_FLAG_VALUE_MATCH_CHANGED=1,
   STR1_FLAG_VALUE_MATCH_UNCHANGED=2,
   STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE=3,
   STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG=4
  };

struct SSTR1_FLAG_QUALITY
  {
   ENUM_STR1_FLAG_VALUE_STATUS bid_status;
   ENUM_STR1_FLAG_VALUE_STATUS ask_status;
   uint unknown_flags;
  };

ENUM_STR1_FLAG_VALUE_STATUS Str1FlagValueStatus(const uint flags,const uint flag_bit,
                                                 const double current_value,const double previous_value,
                                                 const bool previous_known,const double tick_size)
  {
   if(!previous_known || !MathIsValidNumber(current_value) || !MathIsValidNumber(previous_value))
      return(STR1_FLAG_VALUE_NOT_COMPARABLE);
   double tolerance=(MathIsValidNumber(tick_size) && tick_size>0.0 ? tick_size*0.5 : 1.0e-12);
   bool flag_set=((flags & flag_bit)!=0);
   // Ignore sub-half-tick floating-point noise; compare actual price movement
   // against the captured symbol's trade tick size.
   bool value_changed=(MathAbs(current_value-previous_value)>tolerance);
   if(flag_set && value_changed)
      return(STR1_FLAG_VALUE_MATCH_CHANGED);
   if(!flag_set && !value_changed)
      return(STR1_FLAG_VALUE_MATCH_UNCHANGED);
   if(flag_set)
      return(STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE);
   return(STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG);
  }

void Str1AssessTickFlagQuality(const MqlTick &tick,const MqlTick &previous_tick,
                               const bool previous_known,const double tick_size,SSTR1_FLAG_QUALITY &quality)
  {
   quality.bid_status=Str1FlagValueStatus(tick.flags,(uint)TICK_FLAG_BID,
                                          tick.bid,previous_tick.bid,previous_known,tick_size);
   quality.ask_status=Str1FlagValueStatus(tick.flags,(uint)TICK_FLAG_ASK,
                                          tick.ask,previous_tick.ask,previous_known,tick_size);
   uint known_flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK|TICK_FLAG_LAST|
                           TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL);
   quality.unknown_flags=(tick.flags & (~known_flags));
  }

string Str1FlagValueStatusName(const ENUM_STR1_FLAG_VALUE_STATUS status)
  {
   switch(status)
     {
      case STR1_FLAG_VALUE_NOT_COMPARABLE:    return("NOT_COMPARABLE");
      case STR1_FLAG_VALUE_MATCH_CHANGED:     return("MATCH_CHANGED");
      case STR1_FLAG_VALUE_MATCH_UNCHANGED:   return("MATCH_UNCHANGED");
      case STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE:return("FLAG_WITHOUT_CHANGE");
      case STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG:return("CHANGE_WITHOUT_FLAG");
     }
   return("UNKNOWN_STATUS");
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
   bool              LastTick(MqlTick &tick) const
     {
      if(m_count<=0)
         return(false);
      tick=m_group[m_count-1];
      return(true);
     }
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
      // Never let one active-millisecond prefix grow beyond the configured cap.
      // A full group is a fail-closed condition until a later millisecond arrives.
      if(m_limit>0 && m_count>=m_limit)
         return(false);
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
