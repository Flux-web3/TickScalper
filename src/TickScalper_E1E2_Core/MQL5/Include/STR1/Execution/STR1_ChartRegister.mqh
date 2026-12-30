//+------------------------------------------------------------------+
//| STR1_ChartRegister.mqh                                           |
//| Per-chart loss accounting: starting equity, start time, the 20%  |
//| cap and every close request made because of it. One file per     |
//| account lists all charts, so that their combined risk is visible.|
//| Losses are never shared between charts. A chart's start is       |
//| written once; no input change or restart replaces it, and there  |
//| is no reset. The caller holds the account lock.                  |
//+------------------------------------------------------------------+
#ifndef STR1_CHART_REGISTER_MQH
#define STR1_CHART_REGISTER_MQH

#include "STR1_EvidenceLog.mqh"

// Owner policy: 20% of the chart's starting equity, then close and HALT. Fixed.
#define STR1_CHART_LOSS_CAP_PERCENT 20.0
// Owner policy: 2% per trade by default, editable as an input.
#define STR1_CHART_DEFAULT_TRADE_RISK_PERCENT 2.0

struct STR1_Chart
  {
   string   id;
   string   symbol;
   ulong    magic;
   double   start_equity;
   datetime started;
   double   cap_percent;
   bool     capped;
  };
struct STR1_CapClose
  {
   ulong    position;  // position identifier, not the ticket
   int      attempts;
   bool     answered;  // the server answered the last request; false: uncertain
   bool     not_sent;  // the last request never left this program
   datetime last;
  };

class CSTR1ChartRegister
  {
private:
   CSTR1EvidenceLog m_log;
   STR1_Chart    m_charts[];
   STR1_CapClose m_closes[];
   // Events of this program that the file refused. They still count here.
   string        m_unsaved[];

   string T(const datetime value) { return StringFormat("%I64d",(long)value); }

   bool Apply(const string row)
     {
      string f[];
      int n=StringSplit(row,(ushort)StringGetCharacter("|",0),f);
      int c=(n>1?Find(f[1]):-1);
      if(n==7 && f[0]=="START" && c<0)
        {
         STR1_Chart chart;
         chart.id=f[1]; chart.symbol=f[2]; chart.magic=(ulong)StringToInteger(f[3]);
         chart.start_equity=StringToDouble(f[4]);
         chart.started=(datetime)StringToInteger(f[5]);
         chart.cap_percent=StringToDouble(f[6]);
         chart.capped=false;
         if(!STR1_IsSafeToken(chart.id,3,40) || chart.symbol=="" || chart.magic==0 ||
            !MathIsValidNumber(chart.start_equity) || chart.start_equity<=0.0 || chart.started<=0 ||
            chart.cap_percent!=STR1_CHART_LOSS_CAP_PERCENT || FindUnit(chart.symbol,chart.magic)>=0) return false;
         int k=ArraySize(m_charts);
         ArrayResize(m_charts,k+1);
         m_charts[k]=chart;
         return true;
        }
      if(c<0) return false;
      if(n==4 && f[0]=="LIMIT") return true; // which percentage was used; not a state
      if(n==4 && f[0]=="CAP") { m_charts[c].capped=true; return true; }
      if(n!=5 || (f[0]!="CLOSE" && f[0]!="CLOSE_ANSWERED") || !m_charts[c].capped) return false;
      ulong position=(ulong)StringToInteger(f[2]);
      int k=FindClose(position);
      if(position==0 || (f[0]=="CLOSE_ANSWERED" && k<0)) return false;
      if(k<0)
        {
         k=ArraySize(m_closes); ArrayResize(m_closes,k+1);
         m_closes[k].position=position; m_closes[k].attempts=0;
        }
      if(f[0]=="CLOSE") m_closes[k].attempts++;
      m_closes[k].answered=(f[0]=="CLOSE_ANSWERED");
      m_closes[k].not_sent=(m_closes[k].answered && f[3]=="0"); // no server answers 0
      m_closes[k].last=(datetime)StringToInteger(f[4]);
      return true;
     }
   // For the loss cap: counts in this program even if the disk refuses it.
   bool WriteOrKeep(const string row,string &reason)
     {
      bool ok=m_log.Append(row,reason);
      if(!ok) { int k=ArraySize(m_unsaved); ArrayResize(m_unsaved,k+1); m_unsaved[k]=row; }
      Apply(row);
      return ok;
     }

public:
   void Bind(const string path,const string witness)
     {
      ArrayResize(m_charts,0); ArrayResize(m_closes,0); ArrayResize(m_unsaved,0);
      m_log.SetPath("STR1CHART1",path,witness);
     }
   string Path(void) { return m_log.Path(); }

   // On failure the charts already known to this program stay in memory.
   bool Load(string &reason,const bool proven=true)
     {
      string rows[];
      if(!m_log.Load(rows,reason,proven)) return false;
      STR1_Chart charts[]; STR1_CapClose closes[];
      ArrayCopy(closes,m_closes);
      int known=ArraySize(m_charts);
      ArrayResize(charts,known);
      for(int i=0;i<known;i++) charts[i]=m_charts[i];
      ArrayResize(m_charts,0); ArrayResize(m_closes,0);
      for(int i=0;i<ArraySize(rows);i++)
         if(!Apply(rows[i]))
           {
            reason=STR1_CLASS_CORRUPT+"CHART_REGISTER_LINE_"+(string)(i+1);
            ArrayResize(m_charts,known);
            for(int k=0;k<known;k++) m_charts[k]=charts[k];
            ArrayResize(m_closes,0); ArrayCopy(m_closes,closes);
            return false;
           }
      for(int i=0;i<ArraySize(m_unsaved);i++) Apply(m_unsaved[i]);
      return true;
     }
   int Count(void) { return ArraySize(m_charts); }
   bool Get(const int i,STR1_Chart &chart)
     { if(i<0 || i>=ArraySize(m_charts)) return false; chart=m_charts[i]; return true; }
   int Find(const string id)
     { for(int i=0;i<ArraySize(m_charts);i++) if(m_charts[i].id==id) return i; return -1; }
   int FindUnit(const string symbol,const ulong magic)
     { for(int i=0;i<ArraySize(m_charts);i++) if(m_charts[i].magic==magic && m_charts[i].symbol==symbol) return i; return -1; }
   bool KnownMagic(const ulong magic)
     { for(int i=0;i<ArraySize(m_charts);i++) if(m_charts[i].magic==magic) return true; return false; }
   int FindClose(const ulong position)
     { for(int i=0;i<ArraySize(m_closes);i++) if(m_closes[i].position==position) return i; return -1; }
   bool GetClose(const ulong position,STR1_CapClose &close)
     {
      int i=FindClose(position);
      ZeroMemory(close);
      if(i<0) return false;
      close=m_closes[i];
      return true;
     }
   bool WriteStart(const string id,const string symbol,const ulong magic,const double equity,string &reason)
     {
      return m_log.Append("START|"+id+"|"+symbol+"|"+(string)magic+"|"+DoubleToString(equity,2)+"|"+
                          T(STR1_ServerTime())+"|"+DoubleToString(STR1_CHART_LOSS_CAP_PERCENT,2),reason);
     }
   bool WriteLimit(const string id,const double percent,string &reason)
     { return m_log.Append("LIMIT|"+id+"|"+DoubleToString(percent,4)+"|"+T(STR1_ServerTime()),reason); }
   bool WriteCap(const string id,const double net,string &reason)
     { return WriteOrKeep("CAP|"+id+"|"+DoubleToString(net,2)+"|"+T(STR1_ServerTime()),reason); }
   bool WriteClose(const string id,const ulong position,const bool request,const uint retcode,string &reason)
     {
      return WriteOrKeep((request?"CLOSE|":"CLOSE_ANSWERED|")+id+"|"+(string)position+"|"+
                          (string)retcode+"|"+T(STR1_ServerTime()),reason);
     }
  };

#endif // STR1_CHART_REGISTER_MQH
