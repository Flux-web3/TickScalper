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
// A reconciliation waits this long after the last deal, so that a further fill
// or a deal shown late is not missed.
#define STR1_REVIEW_SETTLE_SECONDS 60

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
   int      chart;     // index of its chart
   uint     retcode;   // the server's answer, 0 while there is none
   datetime last;
  };
// What was last seen of a position after its closing request. The three volumes
// come from the deals and the open position; entered and exited never go down,
// so that a history that is late or incomplete for a while hides nothing.
struct STR1_Exposure
  {
   ulong    position;
   ulong    origin;    // the closed position whose order opened this one, or itself
   double   entered;
   double   exited;
   double   open;
   bool     late;      // volume appeared after the close
   int      chart;     // index of its chart
   bool     reviewed;  // the owner's reconciliation came after the last late volume
   datetime last;
  };
// Evidence of the broker for one position that is no longer open.
struct STR1_CloseEvidence
  {
   string   intent_id;
   ulong    position;
   ulong    order;
   double   entered;
   double   exited;
   int      by_hand;   // exits made by a person
   bool     late;      // a late fill is on record for this position
   bool     released;  // the ledger holds no reservation any more
   string   deals;     // ticket:order:entry:type:reason:volume:price:profit:time;...
   string   hash;
   STR1_CloseEvidence(void) { position=0; order=0; entered=0.0; exited=0.0; by_hand=0; late=false; released=false; }
  };

class CSTR1ChartRegister
  {
private:
   CSTR1EvidenceLog m_log;
   STR1_Chart    m_charts[];
   STR1_CapClose m_closes[];
   STR1_Exposure m_exposures[];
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
      if(f[0]=="EXPOSURE") return(n==9 && ApplyExposure(f));
      if(f[0]=="REVIEW") return(n==12 && ApplyReview(f));
      if(n!=5 || (f[0]!="CLOSE" && f[0]!="CLOSE_ANSWERED") || !m_charts[c].capped) return false;
      ulong position=(ulong)StringToInteger(f[2]);
      int k=FindClose(position);
      if(position==0 || (f[0]=="CLOSE_ANSWERED" && k<0)) return false;
      if(k<0)
        {
         k=ArraySize(m_closes); ArrayResize(m_closes,k+1);
         m_closes[k].position=position; m_closes[k].attempts=0; m_closes[k].chart=c;
        }
      if(f[0]=="CLOSE") m_closes[k].attempts++;
      m_closes[k].answered=(f[0]=="CLOSE_ANSWERED");
      m_closes[k].not_sent=(m_closes[k].answered && f[3]=="0"); // no server answers 0
      m_closes[k].retcode=(uint)StringToInteger(f[3]);
      m_closes[k].last=(datetime)StringToInteger(f[4]);
      return true;
     }
   // EXPOSURE|chart|position|origin|kind|entered|exited|open|time
   bool ApplyExposure(const string &f[])
     {
      STR1_Exposure e;
      e.position=(ulong)StringToInteger(f[2]); e.origin=(ulong)StringToInteger(f[3]);
      e.entered=StringToDouble(f[5]); e.exited=StringToDouble(f[6]); e.open=StringToDouble(f[7]);
      e.last=(datetime)StringToInteger(f[8]);
      e.chart=Find(f[1]);
      bool late=(f[4]=="LATE_FILL" || f[4]=="REOPENED" || f[4]=="UNEXPLAINED");
      if(e.position==0 || e.origin==0 || (!late && f[4]!="BASELINE" && f[4]!="CHANGE") ||
         e.entered<0.0 || e.exited<0.0 || e.open<0.0) return false;
      int k=FindExposure(e.position);
      e.late=(late || (k>=0 && m_exposures[k].late));
      e.reviewed=(!late && k>=0 && m_exposures[k].reviewed);
      if(k<0) { k=ArraySize(m_exposures); ArrayResize(m_exposures,k+1); }
      m_exposures[k]=e;
      return true;
     }
   // REVIEW|chart|intent|position|order|decision|hash|entered|exited|deals|reason|time
   bool ApplyReview(const string &f[])
     {
      if(f[5]!="ACCEPTED" && f[5]!="DECLINED" && f[5]!="REFUSED") return false;
      int k=FindExposure((ulong)StringToInteger(f[3]));
      if(f[5]=="ACCEPTED" && k>=0) m_exposures[k].reviewed=true;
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
      ArrayResize(m_charts,0); ArrayResize(m_closes,0); ArrayResize(m_exposures,0); ArrayResize(m_unsaved,0);
      m_log.SetPath("STR1CHART1",path,witness);
     }
   string Path(void) { return m_log.Path(); }

   // On failure the charts already known to this program stay in memory.
   bool Load(string &reason,const bool proven=true)
     {
      string rows[];
      if(!m_log.Load(rows,reason,proven)) return false;
      STR1_Chart charts[]; STR1_CapClose closes[]; STR1_Exposure exposures[];
      ArrayCopy(closes,m_closes); ArrayCopy(exposures,m_exposures);
      int known=ArraySize(m_charts);
      ArrayResize(charts,known);
      for(int i=0;i<known;i++) charts[i]=m_charts[i];
      ArrayResize(m_charts,0); ArrayResize(m_closes,0); ArrayResize(m_exposures,0);
      for(int i=0;i<ArraySize(rows);i++)
         if(!Apply(rows[i]))
           {
            reason=STR1_CLASS_CORRUPT+"CHART_REGISTER_LINE_"+(string)(i+1);
            ArrayResize(m_charts,known);
            for(int k=0;k<known;k++) m_charts[k]=charts[k];
            ArrayResize(m_closes,0); ArrayCopy(m_closes,closes);
            ArrayResize(m_exposures,0); ArrayCopy(m_exposures,exposures);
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
   int  CountCloses(void) { return ArraySize(m_closes); }
   bool GetCloseAt(const int i,STR1_CapClose &close)
     { if(i<0 || i>=ArraySize(m_closes)) return false; close=m_closes[i]; return true; }
   bool Unsaved(void) { return(ArraySize(m_unsaved)>0); }
   int FindExposure(const ulong position)
     { for(int i=0;i<ArraySize(m_exposures);i++) if(m_exposures[i].position==position) return i; return -1; }
   bool HasClose(const ulong position) { return(FindClose(position)>=0); }
   string ExposureChart(const int i) { return m_charts[m_exposures[i].chart].id; }
   int  CountExposures(void) { return ArraySize(m_exposures); }
   bool GetExposure(const int i,STR1_Exposure &e)
     {
      ZeroMemory(e);
      if(i<0 || i>=ArraySize(m_exposures)) return false;
      e=m_exposures[i];
      return true;
     }
   bool WriteExposure(const string id,const STR1_Exposure &e,const string kind,string &reason)
     {
      return WriteOrKeep("EXPOSURE|"+id+"|"+(string)e.position+"|"+(string)e.origin+"|"+kind+"|"+
                         DoubleToString(e.entered,8)+"|"+DoubleToString(e.exited,8)+"|"+
                         DoubleToString(e.open,8)+"|"+T(STR1_ServerTime()),reason);
     }
   // Never kept in memory only: a decision that is not on disk was not made.
   bool WriteReview(const string id,const STR1_CloseEvidence &e,const string decision,
                    const string why,string &reason)
     {
      string row="REVIEW|"+id+"|"+e.intent_id+"|"+(string)e.position+"|"+(string)e.order+"|"+decision+"|"+
                 (e.hash==""?"0":e.hash)+"|"+DoubleToString(e.entered,8)+"|"+DoubleToString(e.exited,8)+"|"+
                 (e.deals==""?"NONE":e.deals)+"|"+why+"|"+T(STR1_ServerTime());
      if(!m_log.Append(row,reason)) return false;
      return Apply(row);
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
