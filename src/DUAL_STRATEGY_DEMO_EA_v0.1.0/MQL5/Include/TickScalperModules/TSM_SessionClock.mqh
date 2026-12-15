//+------------------------------------------------------------------+
//| Trading-session calendar (amendment A4.1 / A4.9)                 |
//+------------------------------------------------------------------+
// Pure, rule-based calendar in the MQL5 subset that is also C++ (tested
// against Python zoneinfo by research/tests/test_mql5_equivalence.py).
// All inputs and outputs are UTC epoch milliseconds; the EA converts broker
// tick time to UTC with the verified broker-to-UTC offset first.
//
// Daylight-saving rules (as in force since 2007 US / 1996 EU):
//   UK: BST from the last Sunday of March 01:00 UTC to the last Sunday of
//       October 01:00 UTC.
//   US: EDT from the second Sunday of March 02:00 EST (07:00 UTC) to the
//       first Sunday of November 02:00 EDT (06:00 UTC).
//   Japan: no daylight saving (UTC+9).
// Sessions (local time, A4.1): TOKYO 09-12 Tokyo; LDN_OPEN 08-11 London;
// LDN_NY_OVERLAP = London 08-17 intersect New York 08-17; NY_OPEN 08-11 New
// York; NY_LATE 11-14 New York. Saturdays and Sundays have no sessions.
#ifndef TSM_SESSION_CLOCK_MQH
#define TSM_SESSION_CLOCK_MQH

#define TSM_SESSION_TOKYO      1
#define TSM_SESSION_LDN_OPEN   2
#define TSM_SESSION_OVERLAP    4
#define TSM_SESSION_NY_OPEN    8
#define TSM_SESSION_NY_LATE    16
#define TSM_SESSION_ALL        31   // the five A4 research windows
// A5 mutually exclusive sessions (PREREGISTRATION A5.1). OVERLAP (4) is shared.
#define TSM_SESSION_LONDON_X   32   // London 08:00 -> overlap start
#define TSM_SESSION_NEWYORK_X  64   // overlap end -> New York 17:00

#define TSM_MS_PER_DAY  86400000
#define TSM_MS_PER_HOUR 3600000

// Days since 1970-01-01 for a proleptic Gregorian date (H. Hinnant's algorithm).
long TSM_DaysFromCivil(const int y_in,const int m,const int d)
  {
   long y=(long)y_in-(m<=2 ? 1 : 0);
   long era=(y>=0 ? y : y-399)/400;
   long yoe=y-era*400;
   long mp=(m>2 ? m-3 : m+9);
   long doy=(153*mp+2)/5+d-1;
   long doe=yoe*365+yoe/4-yoe/100+doy;
   return(era*146097+doe-719468);
  }

// 0=Monday .. 6=Sunday
int TSM_WeekdayOfDays(const long days)
  {
   long w=(days+3)%7;          // 1970-01-01 was a Thursday (3)
   if(w<0) w+=7;
   return((int)w);
  }

void TSM_CivilFromDays(const long z_in,int &y,int &m,int &d)
  {
   long z=z_in+719468;
   long era=(z>=0 ? z : z-146096)/146097;
   long doe=z-era*146097;
   long yoe=(doe-doe/1460+doe/36524-doe/146096)/365;
   long yy=yoe+era*400;
   long doy=doe-(365*yoe+yoe/4-yoe/100);
   long mp=(5*doy+2)/153;
   d=(int)(doy-(153*mp+2)/5+1);
   m=(int)(mp<10 ? mp+3 : mp-9);
   y=(int)(yy+(m<=2 ? 1 : 0));
  }

// Day (days since epoch) of the n-th Sunday (n>=1) of month m, or the last Sunday when n==0.
long TSM_SundayOfMonth(const int y,const int m,const int n)
  {
   if(n>0)
     {
      long first=TSM_DaysFromCivil(y,m,1);
      int wd=TSM_WeekdayOfDays(first);
      long first_sun=first+((6-wd+7)%7);
      return(first_sun+7*(n-1));
     }
   int ny=(m==12 ? y+1 : y),nm=(m==12 ? 1 : m+1);
   long last=TSM_DaysFromCivil(ny,nm,1)-1;
   int wd=TSM_WeekdayOfDays(last);
   return(last-((wd-6+7)%7));
  }

bool TSM_UkSummer(const long utc_ms)
  {
   int y,m,d;
   TSM_CivilFromDays((long)MathFloor((double)utc_ms/TSM_MS_PER_DAY),y,m,d);
   long a=TSM_SundayOfMonth(y,3,0)*TSM_MS_PER_DAY+1*TSM_MS_PER_HOUR;
   long b=TSM_SundayOfMonth(y,10,0)*TSM_MS_PER_DAY+1*TSM_MS_PER_HOUR;
   return(utc_ms>=a && utc_ms<b);
  }

bool TSM_UsSummer(const long utc_ms)
  {
   int y,m,d;
   TSM_CivilFromDays((long)MathFloor((double)utc_ms/TSM_MS_PER_DAY),y,m,d);
   long a=TSM_SundayOfMonth(y,3,2)*TSM_MS_PER_DAY+7*TSM_MS_PER_HOUR;
   long b=TSM_SundayOfMonth(y,11,1)*TSM_MS_PER_DAY+6*TSM_MS_PER_HOUR;
   return(utc_ms>=a && utc_ms<b);
  }

// UTC ms of local hh:mm on UTC-calendar day `days` for a zone with standard
// offset std_h and a daylight flag evaluated at that instant.
long TSM_LondonLocal(const long days,const int hh,const int mm)
  {
   long guess=days*TSM_MS_PER_DAY+(long)hh*TSM_MS_PER_HOUR+(long)mm*60000;
   return(TSM_UkSummer(guess-TSM_MS_PER_HOUR) ? guess-TSM_MS_PER_HOUR : guess);
  }

long TSM_NewYorkLocal(const long days,const int hh,const int mm)
  {
   long std_utc=days*TSM_MS_PER_DAY+(long)(hh+5)*TSM_MS_PER_HOUR+(long)mm*60000;
   return(TSM_UsSummer(std_utc-TSM_MS_PER_HOUR) ? std_utc-TSM_MS_PER_HOUR : std_utc);
  }

// Window bounds [start, end) in UTC ms for session bit `s` of UTC day `days`.
bool TSM_SessionWindow(const long days,const int s,long &start,long &end)
  {
   start=0; end=0;
   if(TSM_WeekdayOfDays(days)>=5) return(false);
   if(s==TSM_SESSION_TOKYO)
     {
      start=days*TSM_MS_PER_DAY;                       // 09:00 JST = 00:00 UTC
      end=start+3*TSM_MS_PER_HOUR;
      return(true);
     }
   if(s==TSM_SESSION_LDN_OPEN)
     {
      start=TSM_LondonLocal(days,8,0); end=TSM_LondonLocal(days,11,0);
      return(true);
     }
   if(s==TSM_SESSION_OVERLAP)
     {
      long a=TSM_LondonLocal(days,8,0),b=TSM_LondonLocal(days,17,0);
      long c=TSM_NewYorkLocal(days,8,0),e=TSM_NewYorkLocal(days,17,0);
      start=(a>c ? a : c); end=(b<e ? b : e);
      return(end>start);
     }
   if(s==TSM_SESSION_NY_OPEN)
     {
      start=TSM_NewYorkLocal(days,8,0); end=TSM_NewYorkLocal(days,11,0);
      return(true);
     }
   if(s==TSM_SESSION_NY_LATE)
     {
      start=TSM_NewYorkLocal(days,11,0); end=TSM_NewYorkLocal(days,14,0);
      return(true);
     }
   if(s==TSM_SESSION_LONDON_X || s==TSM_SESSION_NEWYORK_X)
     {
      long a=TSM_LondonLocal(days,8,0),b=TSM_LondonLocal(days,17,0);
      long c=TSM_NewYorkLocal(days,8,0),e=TSM_NewYorkLocal(days,17,0);
      long os=(a>c ? a : c),oe=(b<e ? b : e);
      if(s==TSM_SESSION_LONDON_X) { start=a; end=os; }
      else                        { start=oe; end=e; }
      return(end>start);
     }
   return(false);
  }

// Bitmask of the sessions that contain utc_ms.
int TSM_ActiveSessions(const long utc_ms)
  {
   long days=(long)MathFloor((double)utc_ms/TSM_MS_PER_DAY);
   int mask=0;
   for(int s=1;s<=TSM_SESSION_NEWYORK_X;s*=2)
     {
      long a=0,b=0;
      if(TSM_SessionWindow(days,s,a,b) && utc_ms>=a && utc_ms<b)
         mask|=s;
     }
   return(mask);
  }

// Scheduled US release blackout (A4.3 EVENT cohort): +-10 min around 08:30
// and 10:00 New York on weekdays. FOMC days are handled by the EA's date list.
bool TSM_InUsReleaseBlackout(const long utc_ms)
  {
   long days=(long)MathFloor((double)utc_ms/TSM_MS_PER_DAY);
   if(TSM_WeekdayOfDays(days)>=5) return(false);
   long a=TSM_NewYorkLocal(days,8,30),b=TSM_NewYorkLocal(days,10,0);
   long w=10*60000;
   return((utc_ms>=a-w && utc_ms<a+w) || (utc_ms>=b-w && utc_ms<b+w));
  }

// 0=Monday .. 6=Sunday for a UTC instant (the FX day of every session window
// equals its UTC calendar date, see hft_study.sessions.fx_day).
int TSM_UtcWeekday(const long utc_ms)
  {
   return(TSM_WeekdayOfDays((long)MathFloor((double)utc_ms/TSM_MS_PER_DAY)));
  }

#endif
