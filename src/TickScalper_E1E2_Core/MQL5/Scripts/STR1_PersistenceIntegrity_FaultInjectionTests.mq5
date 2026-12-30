//+------------------------------------------------------------------+
//| STR1_PersistenceIntegrity_FaultInjectionTests.mq5                |
//| OFFLINE TEST ONLY. Regression tests for defects D9-D14, D16-D19  |
//| and for the account setup, on disposable files under             |
//| Common\Files\TickScalper\FaultTest. Runs the production code.    |
//| Never calls a submit, cancel or reconcile path.                  |
//| With MQL5\Files\str1_kill.cfg present it runs one named step     |
//| instead, so that an outer process can kill the terminal in it.   |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "Offline persistence-integrity tests for E1/E2. No trade calls."

#define STR1_FAULT_INJECTION
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <STR1/Execution/STR1_FaultTestAccount.mqh>

#define CLEAR_PHRASE "CLEAR_STR1_ACCOUNT_KILL_SWITCH"

string g_out="",g_run="",g_case="";
int    g_pass=0,g_fail=0;
STR1_SetupPaths g_p;
string g_witness_key="";

void Check(const string what,const bool ok,const string detail="")
  {
   if(ok) g_pass++; else g_fail++;
   g_out+=(ok?"PASS":"FAIL")+" | "+g_case+" | "+what+(detail!=""?" | "+detail:"")+"\r\n";
  }
bool Starts(const string text,const string prefix) { return(StringFind(text,prefix)==0); }
bool Has(const string text,const string part) { return(StringFind(text,part)>=0); }

//--- files -----------------------------------------------------------------
bool Exists(const string path) { return FileIsExist(path,FILE_COMMON); }
void Raw(const string path,uchar &bytes[])
  {
   ArrayResize(bytes,0);
   int h=FileOpen(path,FILE_READ|FILE_BIN|FILE_COMMON);
   if(h==INVALID_HANDLE) return;
   if(FileSize(h)>0) FileReadArray(h,bytes,0,(int)FileSize(h));
   FileClose(h);
  }
void PutRaw(const string path,const uchar &bytes[])
  {
   int h=FileOpen(path,FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(h==INVALID_HANDLE) { Check("test could not write "+path,false); return; }
   if(ArraySize(bytes)>0) FileWriteArray(h,bytes);
   FileClose(h);
   // A fixture, not a manipulation: its witnesses fit, so that every refusal
   // below comes from the rule under test. Rollbacks: Lifecycle test L21.
   if(path==g_p.ledger || path==g_p.journal) STR1_FaultRewitness(g_witness_key);
  }
void Put(const string path,const string text)
  {
   uchar bytes[];
   int n=StringToCharArray(text,bytes,0,WHOLE_ARRAY,CP_ACP);
   ArrayResize(bytes,MathMax(0,n-1)); // without the terminating NUL
   PutRaw(path,bytes);
  }
string Text(const string path)
  {
   uchar bytes[];
   Raw(path,bytes);
   return(ArraySize(bytes)==0?"":CharArrayToString(bytes,0,ArraySize(bytes),CP_ACP));
  }
// Presence, size and content of one file, NUL bytes included.
string Print1(const string path)
  {
   if(!Exists(path)) return "absent;";
   uchar bytes[];
   Raw(path,bytes);
   string text=(string)ArraySize(bytes)+":";
   for(int i=0;i<ArraySize(bytes);i++) text+=StringFormat("%02x",bytes[i]);
   return text+";";
  }
string DurableState()
  {
   return Print1(g_p.ledger)+Print1(g_p.journal)+Print1(g_p.kill)+Print1(g_p.halt)+
          Print1(g_p.policy)+Print1(g_p.intent)+Print1(g_p.audit);
  }

//--- accounts --------------------------------------------------------------
string Seed(const string name) { return "PI"+g_run+name; }
string Use(const string name)
  {
   STR1_FaultReset();
   string key=STR1_FaultUseAccount(Seed(name));
   STR1_BuildSetupPaths(STR1_FAULT_ROOT,key,g_p);
   g_witness_key=key;
   return key;
  }
bool Establish(const string name)
  {
   Use(name);
   string r="";
   bool ok=STR1_FaultEstablish(Seed(name),r);
   if(!ok) Check("test account setup",false,r);
   return ok;
  }
bool Gov(CSTR1AccountRiskGovernor &g,string &r) { return g.InitForFaultTest(g_p.account_key,r); }
bool Jour(CSTR1PendingOrderJournal &j,string &r) { return j.InitForFaultTest(g_p.account_key,r); }
string GovReason() { CSTR1AccountRiskGovernor g; string r=""; return(Gov(g,r)?"LOADED":r); }
string JourReason() { CSTR1PendingOrderJournal j; string r=""; return(Jour(j,r)?"LOADED":r); }

void Fixture(const string id,STR1_TradeIntent &intent,STR1_RiskPolicy &policy,STR1_RiskDecision &decision)
  {
   ZeroMemory(intent);
   datetime now=TimeTradeServer();
   intent.intent_id=id;
   intent.strategy_id="DEMO_HARNESS";
   intent.strategy_version="0.1.0";
   intent.symbol="EURUSD";
   intent.side=STR1_SIDE_BUY;
   intent.entry_kind=STR1_ENTRY_STOP_LIMIT;
   intent.pending_trigger_price=1.10200;
   intent.pending_limit_price=1.10150;
   intent.pending_expiration=now+300;
   intent.magic_number=880011;
   intent.requested_volume=0.01;
   intent.reference_bid=1.10000;
   intent.reference_ask=1.10010;
   intent.source_quote_time_msc=(long)now*1000;
   intent.stop_loss_price=1.10000;
   intent.take_profit_price=1.10300;
   intent.max_risk_account_currency=5.0;
   intent.max_spread_points=30;
   intent.max_quote_age_seconds=5;
   intent.created_at=now-10;
   intent.expires_at=now+60;
   STR1_FaultPolicy(policy);
   STR1_ClearRiskDecision(decision);
   decision.allowed=true;
   decision.reason_code=STR1_RISK_ALLOW;
   decision.intent_id=id;
   decision.policy_id=policy.policy_id;
   decision.policy_fingerprint="PFP123";
   decision.intent_fingerprint="IFP456";
   decision.approved_volume=0.01;
   decision.calculated_stop_risk=1.25;
   decision.reserved_risk=1.25;
   decision.required_margin=2.50;
  }
string LedgerLine(const string action,const string id,const datetime t,const string pid="0",
                  const string strategy="DEMO_HARNESS")
  {
   return STR1_RISK_LEDGER_SCHEMA+"|"+action+"|"+id+"|"+strategy+"|EURUSD|880011|"+
          DoubleToString(1.25,8)+"|"+DoubleToString(2.50,8)+"|"+DoubleToString(0.01,8)+
          "|FAULT_POLICY|PFP123|IFP456|"+StringFormat("%I64d",(long)t)+"|"+pid;
  }
// Ledger events "RESERVE,SUBMITTED,VISIBLE:77", all at the current time.
void PutLedger(const string id,const string events,const string strategy="DEMO_HARNESS")
  {
   string parts[],text="";
   int n=(events==""?0:StringSplit(events,',',parts));
   for(int i=0;i<n;i++)
     {
      string pair[];
      int m=StringSplit(parts[i],':',pair);
      text+=LedgerLine(pair[0],id,TimeTradeServer(),(m>1?pair[1]:"0"),strategy)+"\r\n";
     }
   Put(g_p.ledger,text);
  }
// Journal states after PREPARED, for example "SENDING,ACKNOWLEDGED,WORKING".
bool PutJournal(const string id,const string states,const ulong pid=77)
  {
   CSTR1PendingOrderJournal j;
   string r="";
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   if(!Jour(j,r) || !j.StorePrepared(intent,policy,decision,r))
     { Check("test journal setup",false,r); return false; }
   string parts[];
   int n=(states==""?0:StringSplit(states,',',parts));
   for(int i=0;i<n;i++)
     {
      int state=-1;
      for(int k=0;k<40 && state<0;k++)
         if(EnumToString((ENUM_STR1_PENDING_STATE)k)=="STR1_PENDING_"+parts[i]) state=k;
      ENUM_STR1_PENDING_STATE next=(ENUM_STR1_PENDING_STATE)state;
      bool fill=(next==STR1_PENDING_FILLED_UNPROTECTED || next==STR1_PENDING_PROTECTED ||
                 next==STR1_PENDING_CLOSED_CONFIRMED);
      bool sent=(next!=STR1_PENDING_SENDING && next!=STR1_PENDING_ABORTED);
      if(state<0 || !j.Update(id,next,(sent?555:0),(fill?0.01:0.0),(fill?pid:0),
                              (fill && next!=STR1_PENDING_FILLED_UNPROTECTED?pid:0),r))
        { Check("test journal state "+parts[i],false,r); return false; }
     }
   return true;
  }
int Consistency(STR1_ConsistencyReport &found,CSTR1AccountRiskGovernor &g,
                CSTR1PendingOrderJournal &j,const string in_flight="")
  {
   CSTR1PendingStopLimitAdapter a;
   return a.CheckPersistenceConsistency(in_flight,g,j,found);
  }
bool ReadyToSubmit(string &r)
  {
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; CSTR1PendingStopLimitAdapter a;
   if(!Gov(g,r) || !Jour(j,r)) return false;
   return a.PersistenceReadyForSubmission("",g,j,r);
  }

//--- D9, D10, D11 ------------------------------------------------------------
// Writes changed bytes to one of the two files and expects a refusal that
// starts with the given class and leaves every byte as it was.
void ExpectRefused(const string what,const bool journal,const uchar &bytes[],const string expected)
  {
   string path=(journal?g_p.journal:g_p.ledger);
   PutRaw(path,bytes);
   string before=Print1(path);
   string r=(journal?JourReason():GovReason());
   Check((journal?"journal ":"ledger ")+what,Starts(r,expected) && Print1(path)==before,r);
  }
void Cut(uchar &bytes[],const int remove) { ArrayResize(bytes,ArraySize(bytes)-remove); }

void D09_FinalLine()
  {
   g_case="D09_incomplete_final_record";
   if(!Establish(g_case)) return;
   string id="PI_D09_"+g_run;
   PutLedger(id,"RESERVE,SUBMITTED"); PutJournal(id,"SENDING,ACKNOWLEDGED");
   Check("valid ledger written with CR LF loads",GovReason()=="LOADED");
   Check("valid journal from the real writer loads",JourReason()=="LOADED");
   for(int file=0;file<2;file++)
     {
      string path=(file==1?g_p.journal:g_p.ledger);
      uchar good[],bad[];
      Raw(path,good);
      ArrayCopy(bad,good); Cut(bad,2); ExpectRefused("without final CR LF",file==1,bad,STR1_CLASS_INCOMPLETE_TAIL);
      ArrayFree(bad); ArrayCopy(bad,good); Cut(bad,1); ExpectRefused("without final LF",file==1,bad,STR1_CLASS_INCOMPLETE_TAIL);
      ArrayFree(bad); ArrayCopy(bad,good); Cut(bad,20); ExpectRefused("cut inside the final record",file==1,bad,STR1_CLASS_INCOMPLETE_TAIL);
      int first=0; while(good[first]!=13) first++;
      ArrayFree(bad); ArrayCopy(bad,good,0,0,first); ArrayCopy(bad,good,first,first+1);
      ExpectRefused("lone LF in the middle",file==1,bad,STR1_CLASS_CORRUPT);
      ArrayFree(bad); ArrayCopy(bad,good,0,0,first+1); ArrayCopy(bad,good,first+1,first+2);
      ExpectRefused("lone CR in the middle",file==1,bad,STR1_CLASS_CORRUPT);
      ArrayFree(bad); ArrayCopy(bad,good); int n=ArraySize(bad); ArrayResize(bad,n+2); bad[n]=13; bad[n+1]=10;
      ExpectRefused("blank record at the end",file==1,bad,STR1_CLASS_CORRUPT);
      PutRaw(path,good);
     }
   // Every writer on a truncated file: nothing is appended, HALT still works.
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; string r="";
   Gov(g,r); Jour(j,r);
   uchar ledger[],journal[];
   Raw(g_p.ledger,ledger); Cut(ledger,2); PutRaw(g_p.ledger,ledger);
   Raw(g_p.journal,journal); Cut(journal,2); PutRaw(g_p.journal,journal);
   string l0=Print1(g_p.ledger),j0=Print1(g_p.journal);
   bool u=g.MarkUnknown(id,r);
   Check("MarkUnknown refused on truncated ledger",!u && Print1(g_p.ledger)==l0,r);
   bool rel=g.ReleasePreSend(id,r);
   Check("release refused on truncated ledger",!rel && Print1(g_p.ledger)==l0,r);
   bool up=j.Update(id,STR1_PENDING_WORKING,555,0.0,0,0,r);
   Check("journal update refused on truncated journal",!up && Print1(g_p.journal)==j0,r);
   bool h=g.EnableMasterKillSwitch("TEST_HALT",r);
   Check("HALT marker still possible, ledger bytes unchanged",h && Exists(g_p.kill) && Print1(g_p.ledger)==l0,r);
  }

void D10_Identifiers()
  {
   g_case="D10_truncated_identifiers";
   if(!Establish(g_case)) return;
   string id="PI_D10_"+g_run,pid="1234567890";
   string text=LedgerLine("RESERVE",id,TimeTradeServer())+"\r\n"+
               LedgerLine("SUBMITTED",id,TimeTradeServer())+"\r\n"+
               LedgerLine("VISIBLE",id,TimeTradeServer(),pid);
   int refused=0;
   for(int cut=0;cut<=StringLen(pid);cut++)
     {
      Put(g_p.ledger,StringSubstr(text,0,StringLen(text)-cut));
      if(Starts(GovReason(),STR1_CLASS_INCOMPLETE_TAIL)) refused++;
     }
   Check("position id cut at each of 11 points, no line ending: all refused",refused==11,(string)refused);
   string bad[]={"","-1","+5","007","12x","1 2","9223372036854775808","99999999999999999999"};
   refused=0;
   string accepted="";
   for(int i=0;i<ArraySize(bad);i++)
     {
      Put(g_p.ledger,LedgerLine("RESERVE",id,TimeTradeServer())+"\r\n"+
          LedgerLine("SUBMITTED",id,TimeTradeServer())+"\r\n"+
          LedgerLine("VISIBLE",id,TimeTradeServer(),bad[i])+"\r\n");
      if(Starts(GovReason(),STR1_CLASS_CORRUPT)) refused++; else accepted+=" ["+bad[i]+"]";
     }
   Check("8 malformed or unconvertible position ids refused",refused==8,(string)refused+accepted);
   string ids[]={"","ABCDE","HAS SPACE1","1234567890123456789012345678901234567890123456789"};
   refused=0;
   for(int i=0;i<ArraySize(ids);i++)
     {
      Put(g_p.ledger,LedgerLine("RESERVE",ids[i],TimeTradeServer())+"\r\n");
      if(Starts(GovReason(),STR1_CLASS_CORRUPT)) refused++;
     }
   Check("4 intent ids of wrong length or syntax refused",refused==4,(string)refused);
   PutLedger(id,"RESERVE,SUBMITTED,VISIBLE:9223372036854775807");
   Check("boundary: largest signed 64-bit id accepted",GovReason()=="LOADED");
   // A shortened but correctly terminated id is caught by the other file.
   PutLedger(id,"RESERVE,SUBMITTED,UNKNOWN:12345,VISIBLE:12345");
   PutJournal(id,"SENDING,ACKNOWLEDGED,WORKING,FILLED_UNPROTECTED,PROTECTED",1234567890);
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; string r=""; STR1_ConsistencyReport c;
   Gov(g,r); Jour(j,r);
   Check("shortened terminated id contradicts the journal",Consistency(c,g,j)==STR1_PAIR_INCONSISTENT,c.detail);
  }

void D11_NulBytes()
  {
   g_case="D11_nul_and_non_text_bytes";
   if(!Establish(g_case)) return;
   string id="PI_D11_"+g_run;
   PutLedger(id,"RESERVE,SUBMITTED"); PutJournal(id,"SENDING");
   for(int file=0;file<2;file++)
     {
      string path=(file==1?g_p.journal:g_p.ledger);
      uchar good[],bad[];
      Raw(path,good);
      int n=ArraySize(good),first=0;
      while(good[first]!=13) first++;
      ArrayCopy(bad,good); ArrayResize(bad,n+1); bad[n]=0; ExpectRefused("one NUL after the end",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      ArrayFree(bad); ArrayCopy(bad,good); ArrayResize(bad,n+200); ArrayFill(bad,n,200,0); ExpectRefused("200 NUL after the end",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      ArrayFree(bad); ArrayCopy(bad,good); ArrayFill(bad,first+2,n-first-2,0); ExpectRefused("records replaced by NUL",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      ArrayFree(bad); ArrayCopy(bad,good); bad[0]=0; ExpectRefused("NUL as first byte",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      ArrayFree(bad); ArrayCopy(bad,good); bad[first-1]=0; ExpectRefused("NUL inside a record",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      ArrayFree(bad); ArrayCopy(bad,good); bad[first+1]=0; ExpectRefused("NUL in place of LF",file==1,bad,STR1_CLASS_CORRUPT);
      ArrayFree(bad); ArrayCopy(bad,good); bad[5]=200; ExpectRefused("byte above 126",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      ArrayFree(bad); ArrayResize(bad,64); ArrayFill(bad,0,64,0); ExpectRefused("file of NUL only",file==1,bad,STR1_CLASS_NON_TEXT_CONTENT);
      PutRaw(path,good);
     }
   Check("restored files load",GovReason()=="LOADED" && JourReason()=="LOADED");
  }

//--- D12 -----------------------------------------------------------------------
void D12_MissingOrEmpty()
  {
   g_case="D12_missing_or_empty_history";
   string r="",id="PI_D12_"+g_run;
   Use(g_case+"_never");
   r=GovReason();
   Check("never set up: ledger MISSING",Starts(r,STR1_CLASS_MISSING),r);
   r=JourReason();
   Check("never set up: journal MISSING",Starts(r,STR1_CLASS_MISSING),r);
   Check("ordinary start created no file, not even a lock",!Exists(g_p.ledger) && !Exists(g_p.journal) &&
         !Exists(g_p.ledger_lock) && !Exists(g_p.journal_lock) && !Exists(g_p.policy) && !Exists(g_p.audit));
   Put(g_p.ledger,""); Put(g_p.journal,"");
   r=GovReason();
   Check("empty ledger without setup evidence refused",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);
   r=JourReason();
   Check("empty journal without setup evidence refused",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);

   if(!Establish(g_case+"_ok")) return;
   Check("explicitly set up account starts",GovReason()=="LOADED" && JourReason()=="LOADED");
   g_str1_faults.sim_history_orders=1; r=GovReason();
   Check("empty ledger refused when the broker shows an order",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);
   STR1_FaultReset(); g_str1_faults.sim_history_deals=1; r=GovReason();
   Check("empty ledger refused when the broker shows a deal",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);
   STR1_FaultReset(); g_str1_faults.sim_exposure=1; r=GovReason();
   Check("empty ledger refused with an open position",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);
   STR1_FaultReset(); g_str1_faults.sim_history_fail=1; r=GovReason();
   Check("empty ledger refused when history is unavailable",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);
   STR1_FaultReset();
   PutJournal(id,"SENDING,ACKNOWLEDGED,WORKING"); r=GovReason();
   Check("emptied ledger refused when the journal has history",Starts(r,STR1_CLASS_EMPTY_UNPROVEN),r);
   Put(g_p.journal,""); Put(g_p.halt,"x"); r=GovReason();
   Check("emptied ledger refused beside a HALT marker",Starts(r,STR1_CLASS_EMPTY_UNPROVEN) && Text(g_p.halt)=="x",r);
   FileMove(g_p.ledger,FILE_COMMON,g_p.ledger+".moved",FILE_COMMON); r=GovReason();
   Check("missing ledger refused beside a HALT marker, marker unchanged",
         Starts(r,STR1_CLASS_MISSING) && Text(g_p.halt)=="x" && !Exists(g_p.ledger),r);

   // Loss while running.
   if(!Establish(g_case+"_shrink")) return;
   PutLedger(id,"RESERVE,SUBMITTED"); PutJournal(id,"SENDING");
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j;
   Gov(g,r); Jour(j,r);
   PutLedger(id,"RESERVE");
   bool ok=g.MarkUnknown(id,r);
   Check("ledger shrank during the session: refused and HALT",!ok && Has(r,"SHRANK") && g.IsHaltActive() && Exists(g_p.kill),r);
   Put(g_p.journal,"");
   ok=j.Update(id,STR1_PENDING_ACKNOWLEDGED,555,0.0,0,0,r);
   Check("journal shrank during the session: refused",!ok && Has(r,"SHRANK"),r);
   if(!Establish(g_case+"_gone")) return;
   PutLedger(id,"RESERVE,SUBMITTED"); PutJournal(id,"SENDING");
   CSTR1AccountRiskGovernor g2; Gov(g2,r);
   FileMove(g_p.ledger,FILE_COMMON,g_p.ledger+".moved",FILE_COMMON);
   ok=g2.MarkUnknown(id,r);
   Check("ledger disappeared during the session: refused, HALT, not recreated",
         !ok && Starts(r,STR1_CLASS_MISSING) && g2.IsHaltActive() && !Exists(g_p.ledger),r);
  }

//--- D13 and D18 -----------------------------------------------------------------
void Pair(const string what,const string ledger,const string journal,const int expected,
          const string strategy="DEMO_HARNESS")
  {
   static int number=0;
   number++;
   if(!Establish(g_case+"_"+(string)number)) return;
   string id="PI_D13_"+(string)number+"_"+g_run;
   PutLedger(id,ledger,strategy);
   if(journal!="NONE") PutJournal(id,journal);
   string before=DurableState(),r="";
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; STR1_ConsistencyReport c;
   if(!Gov(g,r) || !Jour(j,r)) { Check(what,false,"open "+r); return; }
   int result=Consistency(c,g,j);
   Check(what,result==expected && DurableState()==before,"class="+(string)result+" "+c.detail);
  }
void D13_Pairs()
  {
   g_case="D13_ledger_journal_pairs";
   Pair("RESERVED + PREPARED",                 "RESERVE","",STR1_PAIR_RECOVERABLE);
   Pair("SUBMITTED + PREPARED",                "RESERVE,SUBMITTED","",STR1_PAIR_RECOVERABLE);
   Pair("SUBMITTED + SENDING",                 "RESERVE,SUBMITTED","SENDING",STR1_PAIR_CONSISTENT);
   Pair("SUBMITTED + WORKING",                 "RESERVE,SUBMITTED","SENDING,ACKNOWLEDGED,WORKING",STR1_PAIR_CONSISTENT);
   Pair("VISIBLE + PROTECTED, same id",        "RESERVE,SUBMITTED,UNKNOWN:77,VISIBLE:77","SENDING,ACKNOWLEDGED,WORKING,FILLED_UNPROTECTED,PROTECTED",STR1_PAIR_CONSISTENT);
   Pair("released before send + ABORTED",      "RESERVE,RELEASE","ABORTED",STR1_PAIR_CONSISTENT);
   Pair("released before send + PREPARED",     "RESERVE,RELEASE","",STR1_PAIR_RECOVERABLE);
   Pair("released no fill + CANCELLED",        "RESERVE,SUBMITTED,RELEASE_PENDING","SENDING,ACKNOWLEDGED,WORKING,CANCELLED_NO_FILL",STR1_PAIR_CONSISTENT);
   Pair("released no fill + WORKING",          "RESERVE,SUBMITTED,RELEASE_PENDING","SENDING,ACKNOWLEDGED,WORKING",STR1_PAIR_RECOVERABLE);
   Pair("rejected + REJECTED_NO_FILL",         "RESERVE,SUBMITTED,RELEASE","SENDING,REJECTED_NO_FILL",STR1_PAIR_CONSISTENT);
   Pair("RESERVED + WORKING",                  "RESERVE","SENDING,ACKNOWLEDGED,WORKING",STR1_PAIR_INCONSISTENT);
   Pair("SUBMITTED + CANCELLED (never released)","RESERVE,SUBMITTED","SENDING,ACKNOWLEDGED,WORKING,CANCELLED_NO_FILL",STR1_PAIR_INCONSISTENT);
   Pair("released before send + WORKING",      "RESERVE,RELEASE","SENDING,ACKNOWLEDGED,WORKING",STR1_PAIR_INCONSISTENT);
   Pair("released no fill + PROTECTED",        "RESERVE,SUBMITTED,RELEASE_PENDING","SENDING,ACKNOWLEDGED,WORKING,FILLED_UNPROTECTED,PROTECTED",STR1_PAIR_INCONSISTENT);
   Pair("SUBMITTED, no journal record",        "RESERVE,SUBMITTED","NONE",STR1_PAIR_INCONSISTENT);
   Pair("released before send, no journal record","RESERVE,RELEASE","NONE",STR1_PAIR_CONSISTENT);
   Pair("other strategy active, no journal",   "RESERVE,SUBMITTED","NONE",STR1_PAIR_UNATTRIBUTED,"OTHER_STRATEGY");

   if(!Establish(g_case+"_lost")) return;
   string id="PI_D13L_"+g_run,r="";
   PutLedger(id,"RESERVE,SUBMITTED"); PutJournal(id,"SENDING");
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; CSTR1PendingStopLimitAdapter a; STR1_ConsistencyReport c;
   Gov(g,r); Jour(j,r);
   string ledger=Print1(g_p.ledger);
   FileMove(g_p.journal,FILE_COMMON,g_p.journal+".moved",FILE_COMMON);
   a.CheckPersistenceConsistency("",g,j,c);
   Check("journal missing with a reservation outstanding",c.result==STR1_PAIR_INCONSISTENT && Has(c.detail,"MISSING:PENDING_JOURNAL"),c.detail);
   a.HaltIfInconsistent(c,g);
   string now=Print1(g_p.ledger);
   int size_before=(int)StringToInteger(ledger);
   string body_before=StringSubstr(ledger,StringFind(ledger,":")+1);
   StringReplace(body_before,";","");
   Check("HALT latched, reservation history kept, journal not recreated",
         g.IsHaltDurable() && Has(now,body_before) && StringToInteger(now)>size_before && !Exists(g_p.journal));
   if(!Establish(g_case+"_noledgerrow")) return;
   PutJournal(id,"SENDING,ACKNOWLEDGED,WORKING"); PutLedger("PI_D13X_"+g_run,"RESERVE,RELEASE");
   CSTR1AccountRiskGovernor g2; CSTR1PendingOrderJournal j2; Gov(g2,r); Jour(j2,r);
   Check("journal record whose reservation is lost",Consistency(c,g2,j2)==STR1_PAIR_INCONSISTENT && Has(c.detail,"JOURNAL_RECORD_WITHOUT_RESERVATION"),c.detail);
   STR1_FaultReset(); g_str1_faults.ledger_lock_fail=1;
   Check("a busy lock is unreadable, not damage",Consistency(c,g2,j2)==STR1_PAIR_UNREADABLE,c.detail);
   STR1_FaultReset();
  }

void D18_Orphan()
  {
   g_case="D18_orphaned_reservation";
   if(!Establish(g_case)) return;
   string id="PI_D18_"+g_run,r="";
   PutLedger(id,"RESERVE");
   string before=DurableState();
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; CSTR1PendingStopLimitAdapter a; STR1_ConsistencyReport c;
   Gov(g,r); Jour(j,r);
   Consistency(c,g,j);
   Check("reported by exact intent id",c.orphan_count==1 && c.orphan_intents==id && Has(c.detail,"ORPHANED_RESERVATION"),c.detail);
   Check("new submission blocked",!a.PersistenceReadyForSubmission("",g,j,r) && Has(r,id),r);
   Check("reservation kept, no byte changed",DurableState()==before);
   Check("the caller's own fresh reservation is not an orphan",Consistency(c,g,j,id)==STR1_PAIR_CONSISTENT && c.orphan_count==0,c.detail);
   Check("still reported after restart",!ReadyToSubmit(r) && Has(r,id) && DurableState()==before,r);
  }

//--- D14 ---------------------------------------------------------------------------
void D14_Time()
  {
   g_case="D14_time_moves_backwards";
   if(!Establish(g_case)) return;
   string id="PI_D14_"+g_run,r="";
   datetime t=TimeTradeServer();
   Put(g_p.ledger,LedgerLine("RESERVE",id,t+600)+"\r\n"+LedgerLine("SUBMITTED",id,t+600)+"\r\n");
   CSTR1AccountRiskGovernor g; Gov(g,r);
   string before=Print1(g_p.ledger);
   bool ok=g.MarkUnknown(id,r);
   Check("state event earlier than history refused, bytes unchanged",!ok && Has(r,"EVENT_TIME_BEFORE_PERSISTED_HISTORY") && Print1(g_p.ledger)==before,r);
   Check("ledger still loads",GovReason()=="LOADED");
   g_str1_faults.clock_offset_seconds=700;
   ok=g.MarkUnknown(id,r);
   Check("later event accepted and reloads",ok && GovReason()=="LOADED",r);
   STR1_FaultReset();
   PutLedger(id,"RESERVE,SUBMITTED,UNKNOWN,UNKNOWN");
   Check("repeated equal times accepted",GovReason()=="LOADED");
   Put(g_p.ledger,LedgerLine("RESERVE",id,t)+"\r\n"+LedgerLine("SUBMITTED",id,t-1)+"\r\n");
   r=GovReason();
   Check("persisted backwards time refused",Has(r,"NONMONOTONIC"),r);
   Put(g_p.ledger,LedgerLine("RESERVE",id,t+5)+"\r\n"+LedgerLine("RESERVE",id+"B",t)+"\r\n");
   Check("historical files with times out of order across reservations load",GovReason()=="LOADED");

   if(!Establish(g_case+"_halt")) return;
   Put(g_p.ledger,"STR1HALT1|HALT|"+StringFormat("%I64d",(long)t+600)+"|OLD\r\nSTR1HALT1|CLEAR|"+StringFormat("%I64d",(long)t+600)+"|OLD\r\n");
   CSTR1AccountRiskGovernor h; Gov(h,r);
   before=Print1(g_p.ledger);
   ok=h.EnableMasterKillSwitch("TEST_HALT",r);
   Check("HALT with the clock behind: marker written, ledger intact",ok && Exists(g_p.kill) && Exists(g_p.halt) && Print1(g_p.ledger)==before,r);
   CSTR1AccountRiskGovernor h2;
   Check("HALT found after restart",Gov(h2,r) && h2.IsHaltActive(),r);

   if(!Establish(g_case+"_submit")) return;
   Put(g_p.ledger,LedgerLine("RESERVE",id,t+600)+"\r\n"+LedgerLine("RELEASE",id,t+600)+"\r\n");
   before=DurableState();
   Check("submission blocked while the clock is behind the ledger",!ReadyToSubmit(r) && Has(r,"EVENT_TIME_BEFORE_PERSISTED_HISTORY") && DurableState()==before,r);
   g_str1_faults.clock_offset_seconds=700;
   Check("submission allowed again once time has passed",ReadyToSubmit(r),r);
   STR1_FaultReset();
   if(!Establish(g_case+"_journal")) return;
   g_str1_faults.clock_offset_seconds=40; PutJournal(id,"SENDING"); STR1_FaultReset();
   CSTR1PendingOrderJournal j; Jour(j,r);
   before=Print1(g_p.journal);
   ok=j.Update(id,STR1_PENDING_ACKNOWLEDGED,555,0.0,0,0,r);
   Check("journal update earlier than history refused, bytes unchanged",!ok && Print1(g_p.journal)==before,r);
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id+"N",intent,policy,decision);
   ok=j.StorePrepared(intent,policy,decision,r);
   Check("new journal record earlier than history refused",!ok && Has(r,"EVENT_TIME_BEFORE_PERSISTED_HISTORY") && Print1(g_p.journal)==before,r);
  }

//--- D16 ---------------------------------------------------------------------------
// Real folders at the marker paths are not needed: each write is failed by name.
void HaltFailure(const string what,const int kill_fail,const int halt_fail,const int ledger_fail,
                 const bool expect_durable)
  {
   static int number=0;
   number++;
   if(!Establish(g_case+"_"+(string)number)) return;
   string id="PI_D16_"+(string)number+"_"+g_run,r="";
   PutLedger(id,"RESERVE"); PutJournal(id,"");
   CSTR1AccountRiskGovernor g; Gov(g,r);
   g_str1_faults.halt_kill_marker_fail=kill_fail;
   g_str1_faults.halt_halt_marker_fail=halt_fail;
   g_str1_faults.halt_ledger_fail=ledger_fail;
   bool ok=g.EnableMasterKillSwitch("TEST_HALT",r);
   Check(what+": result reported truthfully",ok==expect_durable && (expect_durable || Has(r,"HALT_ACTIVE_IN_MEMORY_ONLY")),r);
   STR1_Reservation rows[]; datetime newest=0; bool halted=false; string ignored="";
   g.GetReservations(rows,newest,halted,ignored); // the ledger read that used to lose it
   string before=Print1(g_p.ledger);
   bool sent=g.MarkSubmitted(id,r);
   Check(what+": HALT survives a ledger read, MarkSubmitted refused",halted && g.IsHaltActive() && !sent && Has(r,"KILL_SWITCH") && Print1(g_p.ledger)==before,r);
   CSTR1AccountRiskGovernor after; Gov(after,ignored);
   Check(what+": after restart while storage still fails",after.IsHaltActive()==expect_durable);
   STR1_FaultReset();
   g.GetReservations(rows,newest,halted,ignored); // storage works again: any ledger access
   CSTR1AccountRiskGovernor later; Gov(later,ignored);
   Check(what+": stored as soon as storage works, restart is halted",later.IsHaltActive() && g.IsHaltActive(),later.HaltSources());
  }
void D16_HaltWriteFailure()
  {
   g_case="D16_failed_halt_writes";
   HaltFailure("all three writes fail",99,99,99,false);
   HaltFailure("only .halt marker succeeds",99,0,99,true);
   HaltFailure("only .kill marker succeeds",0,99,99,true);
   HaltFailure("only the ledger event succeeds",99,99,0,true);
   if(!Establish(g_case+"_repeat")) return;
   string id="PI_D16R_"+g_run,r="";
   PutLedger(id,"RESERVE");
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; CSTR1PendingStopLimitAdapter a; Gov(g,r); Jour(j,r);
   for(int i=0;i<3;i++)
     {
      g_str1_faults.halt_kill_marker_fail=1; g_str1_faults.halt_halt_marker_fail=1; g_str1_faults.halt_ledger_fail=1;
      g.EnableMasterKillSwitch("TEST_HALT",r);
     }
   STR1_FaultReset();
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   Check("three failed attempts: reserving stays blocked",!g.EvaluateAndReserve(intent,policy,decision,r) && Has(r,"KILL_SWITCH"),r);
   Check("three failed attempts: submission check stays blocked",!a.PersistenceReadyForSubmission(id,g,j,r) && Has(r,"KILL_SWITCH"),r);
   Check("three failed attempts: MarkSubmitted stays blocked",!g.MarkSubmitted(id,r) && Has(r,"KILL_SWITCH"),r);
   Check("a later attempt can still store the HALT",g.EnableMasterKillSwitch("TEST_HALT",r) && g.IsHaltDurable(),r);
   // Control: the same path works without a HALT.
   if(!Establish(g_case+"_control")) return;
   PutLedger(id,"RESERVE"); PutJournal(id,"");
   CSTR1AccountRiskGovernor c0; Gov(c0,r);
   Check("control: without HALT MarkSubmitted succeeds",c0.MarkSubmitted(id,r),r);
   // HALT as the very first event of a new account must reach the ledger too.
   if(!Establish(g_case+"_first")) return;
   CSTR1AccountRiskGovernor f; Gov(f,r);
   bool stored=f.EnableMasterKillSwitch("TEST_HALT",r);
   Check("HALT on a new empty ledger: markers and ledger event stored",stored && Exists(g_p.kill) && Exists(g_p.halt) && Has(Text(g_p.ledger),"|HALT|") && GovReason()=="LOADED",r);
   if(!Establish(g_case+"_markers")) return;
   PutLedger(id,"RESERVE"); CSTR1AccountRiskGovernor c; Gov(c,r);
   // Marker files removed from outside while the governor runs.
   c.EnableMasterKillSwitch("TEST_HALT",r);
   FileMove(g_p.kill,FILE_COMMON,g_p.kill+".moved",FILE_COMMON); FileMove(g_p.halt,FILE_COMMON,g_p.halt+".moved",FILE_COMMON);
   Check("both markers removed while running: HALT stays",c.IsHaltActive());
   CSTR1AccountRiskGovernor c2; Gov(c2,r);
   Check("both markers removed, restart: HALT comes back from the ledger",c2.IsHaltActive(),r);
  }

//--- D17 ---------------------------------------------------------------------------
int CountText(const string path,const string part)
  {
   string text=Text(path);
   int n=0,at=0;
   while((at=StringFind(text,part,at))>=0) { n++; at++; }
   return n;
  }
bool HaltedAccount(const string name)
  {
   if(!Establish(name)) return false;
   CSTR1AccountRiskGovernor g; string r="";
   return(Gov(g,r) && g.EnableMasterKillSwitch("TEST_HALT",r));
  }
void D17_ClearOrder()
  {
   g_case="D17_operator_clear_sequence";
   string r="";
   if(!HaltedAccount(g_case+"_ok")) return;
   CSTR1AccountRiskGovernor g; Gov(g,r);
   Check("wrong confirmation refused",!g.ClearMasterKillSwitch("yes",r) && g.IsHaltActive() && Exists(g_p.kill),r);
   Check("confirmed clear completes",g.ClearMasterKillSwitch(CLEAR_PHRASE,r) && !g.IsHaltActive() && !Exists(g_p.kill) && !Exists(g_p.halt) && CountText(g_p.ledger,"|CLEAR|")==1,r);
   CSTR1AccountRiskGovernor g1; Gov(g1,r);
   Check("clear holds after restart",!g1.IsHaltActive(),r);
   for(int stage=31;stage<=36;stage++)
     {
      if(!HaltedAccount(g_case+"_"+(string)stage)) return;
      CSTR1AccountRiskGovernor a; Gov(a,r);
      g_str1_faults.stop_stage=stage;
      bool ok=a.ClearMasterKillSwitch(CLEAR_PHRASE,r);
      STR1_FaultReset();
      Check("stopped at stage "+(string)stage+": running instance stays halted",!ok && a.IsHaltActive(),r);
      CSTR1AccountRiskGovernor b; Gov(b,r);
      bool expected=(stage<35); // at 35 the order is recorded
      Check("stopped at stage "+(string)stage+": restart is "+(expected?"halted":"cleared"),b.IsHaltActive()==expected &&
            CountText(g_p.ledger,"|CLEAR|")==(expected?0:1),r);
     }
   if(!HaltedAccount(g_case+"_append")) return;
   CSTR1AccountRiskGovernor c; Gov(c,r);
   string before=DurableState();
   g_str1_faults.halt_ledger_fail=1;
   bool ok=c.ClearMasterKillSwitch(CLEAR_PHRASE,r);
   STR1_FaultReset();
   Check("CLEAR record cannot be written: files unchanged, HALT stays",!ok && c.IsHaltActive() && DurableState()==before,r);
   g_str1_faults.marker_claim_fail=1;
   ok=c.ClearMasterKillSwitch(CLEAR_PHRASE,r);
   STR1_FaultReset();
   CSTR1AccountRiskGovernor d; string r2=""; Gov(d,r2);
   Check("markers cannot be taken away: HALT stays, also after restart",!ok && c.IsHaltActive() && d.IsHaltActive(),r);
   Check("the operator can repeat the clear",d.ClearMasterKillSwitch(CLEAR_PHRASE,r) && !d.IsHaltActive(),r);
   if(!HaltedAccount(g_case+"_active")) return;
   PutLedger("PI_D17_"+g_run,"RESERVE");
   CSTR1AccountRiskGovernor e; Gov(e,r);
   Check("clear refused with an outstanding reservation",!e.ClearMasterKillSwitch(CLEAR_PHRASE,r) && Has(r,"ACTIVE_RESERVATIONS") && e.IsHaltActive(),r);
  }

// Another program raises HALT while the operator's clear is running. It uses
// the same reason in the same second, so that only a new line tells them apart.
CSTR1AccountRiskGovernor *g_rival=NULL;
int    g_rival_stage=0;
string g_rival_reason="";
void RivalRaises(const int stage)
  {
   if(stage==g_rival_stage) g_rival.EnableMasterKillSwitch("TEST_HALT",g_rival_reason);
  }
void RivalMarkerOnly(const int stage) // as if the ledger was out of reach for it
  {
   if(stage!=g_rival_stage) return;
   g_str1_faults.ledger_lock_fail=5;
   RivalRaises(stage);
   g_str1_faults.ledger_lock_fail=0;
  }
void RivalLedgerOnly(const int stage) // as if both its marker writes failed
  {
   if(stage!=g_rival_stage) return;
   g_str1_faults.halt_kill_marker_fail=1; g_str1_faults.halt_halt_marker_fail=1;
   RivalRaises(stage);
  }
void OtherProgramClears(const int stage)
  {
   if(stage==g_rival_stage) g_rival.ClearMasterKillSwitch(CLEAR_PHRASE,g_rival_reason);
  }
void ClearAgainst(const string name,const int stage,STR1_FaultHook hook,const bool cleared)
  {
   string r="",ignored="";
   if(!HaltedAccount(g_case+"_"+name+(string)stage)) return;
   CSTR1AccountRiskGovernor operator_side,other; Gov(operator_side,r); Gov(other,r);
   g_rival=GetPointer(other); g_rival_stage=stage; g_rival_reason="NOT_RAISED";
   g_str1_fault_hook=hook;
   bool ok=operator_side.ClearMasterKillSwitch(CLEAR_PHRASE,r);
   g_str1_fault_hook=NULL;
   string where=name+" at stage "+(string)stage;
   Check(where+": the new HALT was stored",g_rival_reason!="NOT_RAISED" && (Exists(g_p.kill) || Exists(g_p.halt)),g_rival_reason);
   Check(where+": clear "+(cleared?"was already complete":"abandoned")+", HALT active here",ok==cleared && operator_side.IsHaltActive(),r);
   CSTR1AccountRiskGovernor after; bool loaded=Gov(after,ignored);
   Check(where+": HALT active in the other program and after restart",loaded && other.IsHaltActive() && after.IsHaltActive(),after.HaltSources());
   Check(where+": a later clear works",after.ClearMasterKillSwitch(CLEAR_PHRASE,r) && !after.IsHaltActive() && GovReason()=="LOADED",r);
  }
void D17_ConcurrentHalt()
  {
   g_case="D17_halt_raised_during_clear";
   ClearAgainst("rival",30,RivalRaises,false);
   ClearAgainst("rival_marker_only",30,RivalMarkerOnly,false);
   ClearAgainst("rival_ledger_only",30,RivalLedgerOnly,false);
   for(int stage=31;stage<=35;stage++) ClearAgainst("rival",stage,RivalRaises,false);
   ClearAgainst("rival",36,RivalRaises,true); // too late for the check, but its files stay
   string r="",ignored="";
   // A HALT that only the markers know, and a clear that stops after taking them.
   if(!Establish(g_case+"_stopped")) return;
   PutLedger("PI_D17S_"+g_run,"RESERVE,RELEASE");
   CSTR1AccountRiskGovernor m,m2; Gov(m,ignored);
   g_str1_faults.ledger_lock_fail=5;
   m.EnableMasterKillSwitch("TEST_HALT",ignored);
   STR1_FaultReset();
   int before=CountText(g_p.ledger,"|HALT|");
   g_str1_faults.stop_stage=34;
   m.ClearMasterKillSwitch(CLEAR_PHRASE,ignored);
   STR1_FaultReset();
   bool gone=(!Exists(g_p.kill) && !Exists(g_p.halt)),loaded=Gov(m2,ignored);
   Check("marker-only HALT, clear stopped after taking both markers: ledger keeps it",before==0 && gone && loaded && m2.IsHaltActive(),m2.HaltSources());
   // A program that still has a marker open: the clear must not go through.
   if(!HaltedAccount(g_case+"_open")) return;
   CSTR1AccountRiskGovernor g; Gov(g,r);
   int h=FileOpen(g_p.halt,FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   bool ok=g.ClearMasterKillSwitch(CLEAR_PHRASE,r);
   Check("marker held open by a writer: clear refused",h!=INVALID_HANDLE && !ok && g.IsHaltActive(),r);
   FileClose(h);
   CSTR1AccountRiskGovernor g2; Gov(g2,ignored);
   Check("marker held open by a writer: HALT after restart",g2.IsHaltActive(),g2.HaltSources());
   h=FileOpen(g_p.kill,FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   ok=g2.ClearMasterKillSwitch(CLEAR_PHRASE,r);
   Check("marker cannot be read: clear refused",h!=INVALID_HANDLE && !ok && Has(r,"UNREADABLE") && g2.IsHaltActive(),r);
   bool raised=g.EnableMasterKillSwitch("TEST_HALT",ignored);
   Check("raise while one marker is locked: stored in the others",raised && CountText(g_p.halt,"TEST_HALT")>=2,ignored);
   FileClose(h);
  }
void D17_SecondInstance()
  {
   g_case="D17_second_running_program";
   string r="";
   if(!HaltedAccount(g_case)) return;
   CSTR1AccountRiskGovernor a,b; Gov(a,r); Gov(b,r);
   b.EnableMasterKillSwitch("TEST_HALT",r);
   Check("cleared by the first program",a.ClearMasterKillSwitch(CLEAR_PHRASE,r) && a.HaltSources()=="NONE",r);
   Check("the second stays halted and says why",b.IsHaltActive() && Has(b.HaltSources(),"RESTART_THIS_PROGRAM"),b.HaltSources());
   Check("the second did not bring the HALT back to disk",!Exists(g_p.kill) && !Exists(g_p.halt) && !a.IsHaltActive());
   CSTR1AccountRiskGovernor b2; Gov(b2,r);
   Check("the second is free after its restart",!b2.IsHaltActive(),b2.HaltSources());
   // Two operators clear at the same time: one clear, no damage.
   if(!HaltedAccount(g_case+"_two")) return;
   CSTR1AccountRiskGovernor c,d; Gov(c,r); Gov(d,r);
   g_rival=GetPointer(d); g_rival_stage=30; g_str1_fault_hook=OtherProgramClears;
   bool ok=c.ClearMasterKillSwitch(CLEAR_PHRASE,r);
   g_str1_fault_hook=NULL;
   Check("two clears at once: one completes, the other is refused",!ok && c.IsHaltActive() && !d.IsHaltActive() && CountText(g_p.ledger,"|CLEAR|")==1,r);
  }

//--- D19 ---------------------------------------------------------------------------
void D19_NoImplicitBinding()
  {
   g_case="D19_no_implicit_policy_binding";
   if(!Establish(g_case)) return;
   string id="PI_D19_"+g_run,r="";
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   CSTR1AccountRiskGovernor g; Gov(g,r);
   Check("control: a matching binding passes the binding step",!g.EvaluateAndReserve(intent,policy,decision,r) && !Has(r,"POLICY") && !Has(r,"NEW_EXPOSURE"),r);
   PutLedger(id,"RESERVE");
   FileMove(g_p.policy,FILE_COMMON,g_p.policy+".moved",FILE_COMMON);
   Gov(g,r);
   Fixture(id,intent,policy,decision);
   string ledger=Print1(g_p.ledger);
   bool ok=g.ValidateReservedIntent(intent,policy,decision,r);
   Check("ValidateReservedIntent: refused, no policy file",!ok && r=="ACCOUNT_RISK_POLICY_BINDING_MISSING" && !Exists(g_p.policy),r);
   ok=g.EvaluateAndReserve(intent,policy,decision,r);
   Check("EvaluateAndReserve: refused, no policy file, ledger unchanged",!ok && r=="ACCOUNT_RISK_POLICY_BINDING_MISSING" && !Exists(g_p.policy) && Print1(g_p.ledger)==ledger,r);
   PutLedger(id,"RESERVE,RELEASE");
   CSTR1AccountRiskGovernor b; Gov(b,r);
   ok=b.RebindAccountRiskPolicy(policy,"REBIND_STR1_ACCOUNT_RISK_POLICY",r);
   Check("rebind cannot create a first binding",!ok && r=="POLICY_REBIND_REQUIRES_EXISTING_BINDING" && !Exists(g_p.policy),r);
   FileMove(g_p.policy+".moved",FILE_COMMON,g_p.policy,FILE_COMMON);
   policy.max_trade_risk_currency+=1.0;
   string bound=Print1(g_p.policy);
   ok=b.EvaluateAndReserve(intent,policy,decision,r);
   Check("different limits refused, binding unchanged",!ok && Has(r,"POLICY_MISMATCH") && Print1(g_p.policy)==bound,r);
  }

//--- rules every program gets unless it opts out --------------------------------------
void E1_FixedLimits()
  {
   g_case="E1_lifetime_limit_and_market_entry_off";
   datetime now=TimeTradeServer();
   Check("lifetime of 1 to 300 s allowed",STR1_PendingLifetimeAllowed(now+1,now) && STR1_PendingLifetimeAllowed(now+300,now));
   Check("301 s, now, past, missing and unknown time refused",!STR1_PendingLifetimeAllowed(now+301,now) && !STR1_PendingLifetimeAllowed(now,now) &&
         !STR1_PendingLifetimeAllowed(now-1,now) && !STR1_PendingLifetimeAllowed(0,now) && !STR1_PendingLifetimeAllowed(300,0));
   if(!Establish(g_case)) return;
   string id="PI_E1_"+g_run,r="";
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   intent.entry_kind=STR1_ENTRY_MARKET;
   intent.pending_trigger_price=0.0; intent.pending_limit_price=0.0; intent.pending_expiration=0;
   CSTR1AccountRiskGovernor g; Gov(g,r);
   string before=DurableState();
   bool ok=g.EvaluateAndReserve(intent,policy,decision,r);
   Check("market entry: no reservation",!ok && r=="MARKET_ENTRY_DISABLED_IN_THIS_BUILD" && DurableState()==before,r);
   Fixture(id,intent,policy,decision);
   intent.entry_kind=STR1_ENTRY_MARKET;
   CSTR1ExecutionAdapter market; STR1_ExecutionReport report;
   ok=market.SubmitMarketOnce(intent,policy,decision,g,report,r);
   Check("market entry: adapter refuses before anything else",!ok && r=="MARKET_ENTRY_DISABLED_IN_THIS_BUILD" && report.state==STR1_EXEC_REJECTED && DurableState()==before,r);
  }

//--- setup and audit record ----------------------------------------------------------
bool Setup(STR1_RiskPolicy &policy,string &r,const bool declared=true,const string phrase=STR1_SETUP_PHRASE)
  {
   CSTR1PolicySetup s;
   return s.Commit(STR1_FAULT_ROOT,policy,declared,STR1_PolicyFingerprintText(policy),phrase,r);
  }
void S1_SetupRefusals()
  {
   g_case="S1_setup_refusals_write_nothing";
   Use(g_case);
   string r="",empty=DurableState();
   STR1_RiskPolicy policy,p; STR1_FaultPolicy(policy);
   CSTR1PolicySetup s;
   int refused=0;
   for(int i=0;i<18;i++)
     {
      p=policy;
      switch(i)
        {
         case 0: p.policy_id=""; break;
         case 1: p.expected_company=""; break;
         case 2: p.expected_server="Tickmill-Live"; break;
         case 3: p.expected_account_currency="EUR"; break;
         case 4: p.expected_account_login=0; break;
         case 5: p.max_trade_risk_currency=-1.0; break;
         case 6: p.max_order_volume_lots=0.02; break;
         case 7: p.max_total_open_risk_currency=-1.0; break;
         case 8: p.max_symbol_open_risk_currency=0.0; break;
         case 9: p.max_strategy_open_risk_currency=-1.0; break;
         case 10: p.max_margin_use_percent_equity=4.1; break;
         case 11: p.max_daily_loss_currency=MathSqrt(-1.0); break;
         case 12: p.max_open_positions=3; break;
         case 13: p.commission_reserve_per_lot=-1.0; break;
         case 14: p.swap_reserve_per_lot=-1.0; break;
         case 15: p.slippage_reserve_per_lot=-1.0; break;
         case 16: p.other_fee_reserve_per_lot=-1.0; break;
         case 17: p.max_entry_deviation_points=-1; break;
        }
      if(!Setup(p,r) && Has(r,"SETUP_VALUE_MISSING_OR_INVALID")) refused++;
     }
   Check("18 missing or invalid values refused",refused==18 && DurableState()==empty,(string)refused);
   Check("wrong phrase refused",!Setup(policy,r,true,"yes") && DurableState()==empty,r);
   Check("wrong fingerprint refused",!s.Commit(STR1_FAULT_ROOT,policy,true,"1",STR1_SETUP_PHRASE,r) && DurableState()==empty,r);
   Check("missing owner declaration refused",!Setup(policy,r,false) && DurableState()==empty,r);
   p=policy; p.expected_account_login++;
   Check("other login refused",!Setup(p,r) && Has(r,"LOGIN_MISMATCH") && DurableState()==empty,r);
   g_str1_test_identity.trade_mode=ACCOUNT_TRADE_MODE_REAL;
   Check("LIVE account refused",!Setup(policy,r) && Has(r,"REQUIRES_DEMO") && DurableState()==empty,r);
   Use(g_case);
   g_str1_faults.sim_history_deals=1;
   Check("account with trades refused",!Setup(policy,r) && Has(r,"ACTIVITY") && DurableState()==empty,r);
   STR1_FaultReset(); g_str1_faults.sim_exposure=1;
   Check("account with a position refused",!Setup(policy,r) && Has(r,"NOT_FLAT") && DurableState()==empty,r);
   STR1_FaultReset();
   int instance=FileOpen(g_p.instance,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   Check("refused while the harness holds its instance lock",!Setup(policy,r) && Has(r,"IS_RUNNING") && DurableState()==empty,r);
   FileClose(instance);
   STR1_SetupPaths paths; STR1_AccountIdentity identity;
   bool ok=s.Check(STR1_FAULT_ROOT,policy,true,paths,identity,r);
   string shown=s.Describe(policy,paths);
   Check("preview check passes and writes nothing",ok && DurableState()==empty && !Exists(g_p.ledger_lock),r);
   Check("preview shows every value and the fingerprint, not the login",Has(shown,STR1_PolicyFingerprintText(policy)) &&
         Has(shown,"Max entry deviation (points): 50") && Has(shown,"Max daily loss: 33.0") && !Has(shown,(string)identity.login));
   string found="";
   string targets[]={"intent","audit","policy","ledger","journal","kill","halt","ledger_lock","journal_lock","audit_tmp"};
   for(int i=0;i<10;i++)
     {
      Use(g_case+targets[i]); STR1_FaultPolicy(policy);
      string path=(i==0?g_p.intent:i==1?g_p.audit:i==2?g_p.policy:i==3?g_p.ledger:i==4?g_p.journal:
                   i==5?g_p.kill:i==6?g_p.halt:i==7?g_p.ledger_lock:i==8?g_p.journal_lock:g_p.audit+".tmp");
      Put(path,"");
      string before=DurableState();
      if(!Setup(policy,r) && Has(r,path) && DurableState()==before) found+=targets[i]+" ";
     }
   Check("each of 10 kinds of existing file is refused by name",found=="intent audit policy ledger journal kill halt ledger_lock journal_lock audit_tmp ",found);
  }
void S2_SetupCommit()
  {
   g_case="S2_setup_commit_and_duplicate";
   if(!Establish(g_case)) return;
   string r="",before=DurableState();
   STR1_RiskPolicy policy; STR1_FaultPolicy(policy);
   Check("ledger and journal created empty",Print1(g_p.ledger)=="0:;" && Print1(g_p.journal)=="0:;");
   Check("policy file is the established one-line format",Text(g_p.policy)=="STR1POLICY1|"+STR1_PolicyFingerprintText(policy)+"|FAULT_POLICY\r\n");
   Check("no login in the audit or intent file",!Has(Text(g_p.audit)+Text(g_p.intent),(string)g_str1_test_identity.login));
   Check("no HALT marker and no temporary file",!Exists(g_p.kill) && !Exists(g_p.halt) && !Exists(g_p.audit+".tmp") && !Exists(g_p.policy+".tmp"));
   Check("second identical setup refused",!Setup(policy,r) && DurableState()==before,r);
   policy.max_daily_loss_currency+=1.0;
   Check("setup with other limits refused",!Setup(policy,r) && DurableState()==before,r);
   Check("new account is ready only after setup",ReadyToSubmit(r),r);
   policy.max_daily_loss_currency-=1.0;
   // The governor's own fingerprint must equal the setup tool's.
   CSTR1AccountRiskGovernor g; Gov(g,r);
   STR1_TradeIntent intent; STR1_RiskDecision decision;
   Fixture("PI_S2_"+g_run,intent,policy,decision);
   g.EvaluateAndReserve(intent,policy,decision,r);
   Check("governor and setup compute the same fingerprint",decision.policy_fingerprint==STR1_PolicyFingerprintText(policy));
  }
// What must hold after setup stopped or was killed at a stage.
bool InterruptedSetupHolds(const int stage,string &r)
  {
   string before=DurableState(),a="",b="";
   STR1_RiskPolicy policy; STR1_FaultPolicy(policy);
   bool again=Setup(policy,a);
   bool ready=ReadyToSubmit(b);
   r=a+" / "+b;
   if(again || DurableState()!=before) return false;
   if(stage==11) return(ready && Has(a,"SETUP_REFUSES_EXISTING_STATE"));
   return(!ready && Has(a,"SETUP_PREVIOUS_RUN_INTERRUPTED"));
  }
void S3_SetupInterrupted()
  {
   g_case="S3_setup_stopped_at_each_stage";
   for(int stage=1;stage<=11;stage++)
     {
      Use(g_case+(string)stage);
      STR1_RiskPolicy policy; STR1_FaultPolicy(policy);
      string r="";
      g_str1_faults.stop_stage=stage;
      bool ok=Setup(policy,r);
      STR1_FaultReset();
      bool holds=InterruptedSetupHolds(stage,r);
      Check("stage "+(string)stage+(stage==11?": complete on disk":": blocked and recognised as interrupted"),!ok && holds,r);
     }
  }
void S4_AuditValidation()
  {
   g_case="S4_audit_record_validation";
   string r="";
   string names[]={"missing","empty","unterminated","field changed","truncated","wrong schema","intent missing","policy replaced","other account","uncommitted stage","note changed, only the checksum shows it"};
   for(int i=0;i<11;i++)
     {
      if(!Establish(g_case+"donor"+(string)i)) return;
      string donor=Text(g_p.audit);
      if(!Establish(g_case+(string)i)) return;
      string text=Text(g_p.audit);
      string id="PI_S4_"+(string)i+"_"+g_run;
      // Non-empty, finished history: the ledger itself is readable without the audit.
      PutLedger(id,"RESERVE,RELEASE");
      if(i==0) FileMove(g_p.audit,FILE_COMMON,g_p.audit+".moved",FILE_COMMON);
      if(i==1) Put(g_p.audit,"");
      if(i==2) Put(g_p.audit,StringSubstr(text,0,StringLen(text)-2));
      if(i==3) { StringReplace(text,"|11.000000000000|","|12.000000000000|"); Put(g_p.audit,text); }
      if(i==4) Put(g_p.audit,StringSubstr(text,0,120)+"\r\n");
      if(i==5) { StringReplace(text,"STR1SETUP1|","STR1SETUP9|"); Put(g_p.audit,text); }
      if(i==6) FileMove(g_p.intent,FILE_COMMON,g_p.intent+".moved",FILE_COMMON);
      if(i==7) Put(g_p.policy,"STR1POLICY1|12345|FAULT_POLICY\r\n");
      if(i==8) Put(g_p.audit,donor);
      if(i==9) Put(g_p.audit,Text(g_p.intent));
      if(i==10) { StringReplace(text,"_OWNER_DECLARED|","_OWNER_DECLAREX|"); Put(g_p.audit,text); }
      string before=DurableState();
      CSTR1AccountRiskGovernor g; bool loaded=Gov(g,r);
      bool allowed=g.SetupEvidenceAllowsNewExposure(r);
      Check(names[i]+": history readable, new exposure blocked, nothing changed",loaded && !allowed && Has(r,"NEW_EXPOSURE_BLOCKED") && DurableState()==before,r);
     }
   if(!Establish(g_case+"old")) return;
   Put(g_p.ledger,LedgerLine("RESERVE","PI_S4_OLD",TimeTradeServer()-5000)+"\r\n"+LedgerLine("RELEASE","PI_S4_OLD",TimeTradeServer()-4000)+"\r\n");
   Check("history older than the setup contradicts it",!ReadyToSubmit(r) && Has(r,"SETUP_AUDIT_IS_NEWER_THAN_LEDGER_HISTORY"),r);
  }

void T3_StaticGeometry()
  {
   g_case="T3_invalid_leg_refused_before_reservation";
   if(!Establish(g_case)) return;
   string r="",before=DurableState();
   Check("valid BUY and SELL prices pass",STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1020,1.1015,1.1000,1.1030,r) &&
         STR1_StopLimitGeometryValid(STR1_SIDE_SELL,1.0980,1.0985,1.1000,1.0970,r) && STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1020,1.1015,1.1000,0.0,r),r);
   int refused=0;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1020,1.1015,1.1016,1.1030,r)) refused++;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1020,1.1015,1.1015,1.1030,r)) refused++;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1010,1.1015,1.1000,1.1030,r)) refused++;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1020,1.1015,1.1000,1.1014,r)) refused++;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_SELL,1.0980,1.0985,1.0984,1.0970,r)) refused++;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_SELL,1.0990,1.0985,1.1000,1.0970,r)) refused++;
   if(!STR1_StopLimitGeometryValid(STR1_SIDE_BUY,1.1020,1.1015,0.0,0.0,r)) refused++;
   Check("7 invalid price sets refused without any broker data",refused==7,(string)refused);
   CSTR1AccountRiskGovernor g; Gov(g,r);
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture("PI_T3_"+g_run,intent,policy,decision);
   intent.stop_loss_price=1.10160;
   Check("governor refuses the invalid leg, no reservation written",!g.EvaluateAndReserve(intent,policy,decision,r) && Has(r,"STATIC_GEOMETRY") && DurableState()==before,r);
  }

//--- one step for an outer kill ---------------------------------------------------------
// str1_kill.cfg: mode|stage|seed. HANG modes never return; VERIFY judges the files.
void WaitAt(const int stage)
  {
   g_str1_faults.hang_stage=stage;
   STR1_FaultStage(stage);
  }
bool KillMode()
  {
   if(!FileIsExist("str1_kill.cfg")) return false;
   int h=FileOpen("str1_kill.cfg",FILE_READ|FILE_TXT|FILE_ANSI);
   string f[];
   StringSplit(FileReadString(h),'|',f);
   FileClose(h);
   string mode=f[0],r="";
   int stage=(int)StringToInteger(f[1]);
   g_run=f[2];
   g_case=mode+"_"+f[1];
   if(mode=="SETUP_HANG")
     {
      Use("kill");
      STR1_RiskPolicy policy; STR1_FaultPolicy(policy);
      g_str1_faults.hang_stage=stage;
      Setup(policy,r);
     }
   if(mode=="CLEAR_HANG")
     {
      if(!HaltedAccount("kill")) { Check("prepare",false); return true; }
      CSTR1AccountRiskGovernor g; Gov(g,r);
      g_str1_faults.hang_stage=stage;
      g.ClearMasterKillSwitch(CLEAR_PHRASE,r);
     }
   // Two terminals at once: one clears and waits at a stage, the other raises.
   if(mode=="PAIR_CLEAR")
     {
      if(!HaltedAccount("kill")) { Check("prepare",false); return true; }
      CSTR1AccountRiskGovernor g; Gov(g,r);
      WaitAt(stage*100+40);
      g_str1_faults.hang_stage=stage;
      bool ok=g.ClearMasterKillSwitch(CLEAR_PHRASE,r);
      CSTR1AccountRiskGovernor after; Gov(after,r);
      Check("clear "+(stage==36?"was already complete":"abandoned")+", HALT active here and after restart",
            ok==(stage==36) && g.IsHaltActive() && after.IsHaltActive(),after.HaltSources());
     }
   if(mode=="PAIR_RAISE")
     {
      Use("kill");
      CSTR1AccountRiskGovernor g;
      bool loaded=Gov(g,r);
      WaitAt(stage*100+90);
      bool ok=g.EnableMasterKillSwitch("TEST_HALT",r);
      Check("HALT stored by the second terminal",loaded && ok && (Exists(g_p.kill) || Exists(g_p.halt)),r);
     }
   if(mode=="SETUP_VERIFY")
     {
      Use("kill");
      bool holds=InterruptedSetupHolds(stage,r);
      Check("setup killed here",holds,r);
     }
   if(mode=="CLEAR_VERIFY")
     {
      Use("kill");
      CSTR1AccountRiskGovernor g;
      bool loaded=Gov(g,r);
      Check("clear killed here: files load, HALT "+(stage<35?"active":"cleared"),loaded && g.IsHaltActive()==(stage<35),r);
     }
   return true;
  }

void OnStart()
  {
   g_run=(string)(long)TimeLocal();
   STR1_FaultReset();
   if(!KillMode())
     {
      D09_FinalLine();
      D10_Identifiers();
      D11_NulBytes();
      D12_MissingOrEmpty();
      D13_Pairs();
      D14_Time();
      D16_HaltWriteFailure();
      D17_ClearOrder();
      D17_ConcurrentHalt();
      D17_SecondInstance();
      D18_Orphan();
      D19_NoImplicitBinding();
      E1_FixedLimits();
      S1_SetupRefusals();
      S2_SetupCommit();
      S3_SetupInterrupted();
      S4_AuditValidation();
      T3_StaticGeometry();
     }
   g_out+="SUMMARY | pass="+(string)g_pass+" fail="+(string)g_fail+
          " | orders_total="+(string)OrdersTotal()+" positions_total="+(string)PositionsTotal()+
          " account_login_present="+(AccountInfoInteger(ACCOUNT_LOGIN)>0?"true":"false")+"\r\n";
   int h=FileOpen("STR1_PersistenceIntegrity_FaultInjectionTests.result.txt",
                  FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h!=INVALID_HANDLE) { FileWriteString(h,g_out); FileClose(h); }
   Print("STR1 persistence-integrity tests: pass=",g_pass," fail=",g_fail);
  }
