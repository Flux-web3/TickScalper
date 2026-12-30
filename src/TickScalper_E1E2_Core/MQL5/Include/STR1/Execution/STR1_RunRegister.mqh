//+------------------------------------------------------------------+
//| STR1_RunRegister.mqh                                             |
//| One account, one run. OPEN is written before the first check that|
//| can lead to an order. From then on only the program start that   |
//| wrote it may add exposure; every later start may only look,      |
//| reconcile, cancel and close. So a HALT that could not be stored  |
//| is not forgotten by a restart: the restart is not eligible.      |
//|   OPEN    a run began                                            |
//|   UNUSED  it ended without any reservation, HALT or request      |
//|   RETIRED never again, whatever else the files say               |
//| There is no tool to reopen or reset it. A new run needs a new    |
//| DEMO account.                                                    |
//+------------------------------------------------------------------+
#ifndef STR1_RUN_REGISTER_MQH
#define STR1_RUN_REGISTER_MQH

#include "STR1_EvidenceLog.mqh"

class CSTR1RunRegister
  {
private:
   CSTR1EvidenceLog m_log;
   string m_mine; // run opened by this start of this program; "" after Init

   // event, run id, ledger size and hash of the last record.
   bool Last(string &event,string &run,string &ledger,string &reason)
     {
      event=""; run=""; ledger="";
      string rows[];
      if(!m_log.Load(rows,reason)) return false;
      for(int i=0;i<ArraySize(rows);i++)
        {
         string f[];
         bool ok=(StringSplit(rows[i],(ushort)StringGetCharacter("|",0),f)==5 &&
                  STR1_IsSafeToken(f[1],8,48) && StringToInteger(f[2])>0);
         if(ok && f[0]=="OPEN") ok=(event=="" || event=="UNUSED");
         else if(ok && f[0]=="UNUSED") ok=(event=="OPEN" && f[1]==run);
         else if(ok && f[0]!="RETIRED") ok=false;
         if(ok && event=="RETIRED") ok=false;
         if(!ok) { reason=STR1_CLASS_CORRUPT+"RUN_REGISTER_SEQUENCE_LINE_"+(string)(i+1); return false; }
         event=f[0]; run=f[1]; ledger=f[3];
        }
      return true;
     }
   bool Write(const string event,const string run,const string ledger,const string note,string &reason)
     {
      return m_log.Append(event+"|"+run+"|"+StringFormat("%I64d",(long)MathMax(1,(long)STR1_ServerTime()))+
                          "|"+ledger+"|"+note,reason);
     }

public:
   CSTR1RunRegister(void) { m_mine=""; }
   // Every Init is a new start, also when MT5 keeps the program in memory.
   void Bind(const string path,const string witness)
     { m_mine=""; m_log.SetPath("STR1RUN1",path,witness); }
   string Path(void) { return m_log.Path(); }

   // Whether this start could still open a run. Writes nothing.
   bool Eligible(const bool reservations_exist,string &reason)
     {
      string event="",run="",ledger="";
      if(!Last(event,run,ledger,reason)) return false;
      if(m_mine!="" && event=="OPEN" && run==m_mine) return true;
      if(event=="" && reservations_exist) reason="RESERVATIONS_EXIST_WITHOUT_A_RECORDED_RUN";
      else if(event=="RETIRED") reason="ACCOUNT_RETIRED_USE_A_NEW_DEMO_ACCOUNT";
      else if(event=="OPEN") reason="ACCOUNT_ALREADY_HAD_ITS_RUN_USE_A_NEW_DEMO_ACCOUNT";
      return(reason=="");
     }
   bool Mine(string &reason)
     {
      string event="",run="",ledger="";
      if(!Last(event,run,ledger,reason)) return false;
      if(m_mine!="" && event=="OPEN" && run==m_mine) return true;
      reason="THIS_PROGRAM_START_DOES_NOT_OWN_THE_RUN";
      return false;
     }
   // opened: true only when this call wrote the OPEN record.
   bool Open(const string ledger,const bool reservations_exist,bool &opened,string &reason)
     {
      opened=false;
      if(!Eligible(reservations_exist,reason)) return false;
      if(m_mine!="") { string r=""; if(Mine(r)) return true; }
      string run="RUN_"+StringFormat("%I64d",(long)STR1_ServerTime())+"_"+
                 (string)GetTickCount()+"_"+(string)(GetMicrosecondCount()%1000000);
      if(!Write("OPEN",run,ledger,"NONE",reason)) return false;
      m_mine=run;
      opened=true;
      return true;
     }
   // Only for the run of this start, and only if the ledger is byte for byte
   // what it was when the run was opened.
   bool CloseUnused(const string ledger_now,string &reason)
     {
      string event="",run="",ledger="";
      if(!Last(event,run,ledger,reason)) return false;
      if(m_mine=="" || event!="OPEN" || run!=m_mine || ledger!=ledger_now)
        { reason="RUN_NOT_PROVEN_UNUSED"; return false; }
      if(!Write("UNUSED",run,ledger,"NONE",reason)) return false;
      m_mine="";
      return true;
     }
   bool Retire(const string note,string &reason)
     {
      string event="",run="",ledger="";
      if(!Last(event,run,ledger,reason)) return false;
      if(event=="RETIRED") return true;
      return Write("RETIRED",(run==""?"RUN_NONE":run),(ledger==""?"0:0":ledger),
                   (STR1_IsSafeToken(note,1,64)?note:"HALT_NOT_STORED"),reason);
     }
  };

#endif // STR1_RUN_REGISTER_MQH
