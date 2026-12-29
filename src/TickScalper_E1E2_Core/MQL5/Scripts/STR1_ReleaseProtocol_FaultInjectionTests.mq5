//+------------------------------------------------------------------+
//| STR1_ReleaseProtocol_FaultInjectionTests.mq5                     |
//| OFFLINE TEST ONLY. Drives the real ledger, journal and durable   |
//| release-protocol code with injected persistence faults.          |
//| Never calls a submit/cancel/reconcile path and never sends any   |
//| broker request. Files go to Common\Files\TickScalper\FaultTest.  |
//+------------------------------------------------------------------+
#property strict
#property script_show_inputs false
#property version "1.000"
#property description "Offline fault-injection tests for the E1/E2 durable release protocol. No trade calls."

#define STR1_FAULT_INJECTION
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_FaultTestAccount.mqh>

string g_out="";
int    g_pass=0;
int    g_fail=0;
string g_run="";
// Faults are armed here and applied only after the simulated restart's Init,
// so Init itself never consumes them.
STR1_FaultPlan g_arm;
void ArmReset() { ZeroMemory(g_arm); g_arm.sim_identity=1; }

void Check(const string test,const string what,const bool ok,const string detail="")
  {
   if(ok) g_pass++; else g_fail++;
   g_out+=(ok?"PASS":"FAIL")+" | "+test+" | "+what+(detail!=""?" | "+detail:"")+"\r\n";
  }

// Selects the disposable account that belongs to this test.
string Key(const string test) { return STR1_FaultUseAccount("FI"+g_run+test); }

//--- fixtures --------------------------------------------------------------
void Fixture(const string intent_id,STR1_TradeIntent &intent,STR1_RiskPolicy &policy,
             STR1_RiskDecision &decision)
  {
   ZeroMemory(intent);
   datetime now=TimeTradeServer();
   intent.intent_id=intent_id;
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
   ZeroMemory(policy);
   policy.policy_id="FAULT_POLICY";
   STR1_ClearRiskDecision(decision);
   decision.allowed=true;
   decision.reason_code=STR1_RISK_ALLOW;
   decision.intent_id=intent_id;
   decision.policy_id=policy.policy_id;
   decision.policy_fingerprint="PFP123";
   decision.intent_fingerprint="IFP456";
   decision.approved_volume=0.01;
   decision.reserved_risk=1.25;
   decision.required_margin=2.50;
  }

string LedgerLine(const string action,const string intent_id,const datetime t,const ulong pid)
  {
   return STR1_RISK_LEDGER_SCHEMA+"|"+action+"|"+intent_id+"|DEMO_HARNESS|EURUSD|880011|"+
          DoubleToString(1.25,8)+"|"+DoubleToString(2.50,8)+"|"+DoubleToString(0.01,8)+
          "|FAULT_POLICY|PFP123|IFP456|"+StringFormat("%I64d",(long)t)+"|"+(string)pid;
  }

bool WriteLedger(CSTR1AccountRiskGovernor &g,const string &lines[])
  {
   int h=FileOpen(g.FaultTestLedgerPath(),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   for(int i=0;i<ArraySize(lines);i++) FileWriteString(h,lines[i]+"\r\n");
   FileClose(h);
   return true;
  }

int CountLedger(CSTR1AccountRiskGovernor &g,const string action)
  {
   int h=FileOpen(g.FaultTestLedgerPath(),FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return -1;
   int n=0;
   while(!FileIsEnding(h))
     {
      string l=FileReadString(h);
      if(StringFind(l,STR1_RISK_LEDGER_SCHEMA+"|"+action+"|")==0) n++;
     }
   FileClose(h);
   return n;
  }

int ReservationState(CSTR1AccountRiskGovernor &g,const string id)
  {
   STR1_Reservation row;
   string r="";
   if(!g.FaultTestRow(id,row,r)) return -1;
   return (int)row.state;
  }

int JournalState(CSTR1PendingOrderJournal &j,const string id)
  {
   STR1_PendingOrderRecord rec;
   bool found=false;
   string r="";
   if(!j.Get(id,rec,found,r) || !found) return -1;
   return (int)rec.state;
  }

// Fresh governor + journal over the same durable files = a process restart.
bool Open(const string key,CSTR1AccountRiskGovernor &g,CSTR1PendingOrderJournal &j,string &r)
  {
   return g.InitForFaultTest(key,r) && j.InitForFaultTest(key,r);
  }

// Journal PREPARED (optionally advanced) + ledger lines for one intent.
bool Setup(const string test,const string id,const string &ledger[],
           const ENUM_STR1_PENDING_STATE &path[],const ulong ticket,const ulong pid,
           const ulong pticket)
  {
   CSTR1AccountRiskGovernor g;
   CSTR1PendingOrderJournal j;
   string r="";
   // The governor and the journal no longer create files on their own.
   if(!STR1_FaultEstablish("FI"+g_run+test,r)) { Check(test,"setup account",false,r); return false; }
   if(!Open(Key(test),g,j,r)) { Check(test,"setup open",false,r); return false; }
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   if(!j.StorePrepared(intent,policy,decision,r)) { Check(test,"setup StorePrepared",false,r); return false; }
   for(int i=0;i<ArraySize(path);i++)
     {
      ENUM_STR1_PENDING_STATE st=path[i];
      ulong t=(st==STR1_PENDING_SENDING?0:ticket);
      double fv=((st==STR1_PENDING_FILLED_UNPROTECTED || st==STR1_PENDING_PROTECTED)?0.01:0.0);
      ulong p=((st==STR1_PENDING_FILLED_UNPROTECTED || st==STR1_PENDING_PROTECTED)?pid:0);
      ulong pt=(st==STR1_PENDING_PROTECTED?pticket:0);
      if(!j.Update(id,st,t,fv,p,pt,r)) { Check(test,"setup journal "+EnumToString(st),false,r); return false; }
     }
   if(!WriteLedger(g,ledger)) { Check(test,"setup ledger write",false); return false; }
   return true;
  }

bool Recover(const string test,const string id,const int kind,const ENUM_STR1_PENDING_STATE terminal,
             const ulong ticket,const double fv,const ulong pid,const ulong pticket,
             string &outcome,string &reason)
  {
   CSTR1AccountRiskGovernor g;
   CSTR1PendingOrderJournal j;
   CSTR1PendingStopLimitAdapter a;
   outcome=""; reason="";
   if(!Open(Key(test),g,j,reason)) { outcome="OPEN_FAILED"; ArmReset(); return false; }
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   g_str1_faults=g_arm;
   ArmReset();
   bool ok=a.CommitReleaseThenJournal(id,kind,intent,decision,ticket,fv,pid,pticket,terminal,
                                      g,j,outcome,reason);
   STR1_FaultReset();
   return ok;
  }

//--- scenarios -------------------------------------------------------------
void T01_PreparedRecoveryNeverReleases()
  {
   string T="T01_prepared_recovery_never_releases"; string id="FI_T01_"+g_run;
   datetime t=TimeTradeServer()-100;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,t,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; CSTR1PendingStopLimitAdapter a; string r="";
   Open(Key(T),g,j,r);
   STR1_ExecutionReport rep; ZeroMemory(rep);
   bool ok=a.RecoverPreparedWithoutSend(id,g,j,rep,r);
   Check(T,"recovery refuses",!ok,r+" "+rep.reconciliation_note);
   Check(T,"reservation kept",ReservationState(g,id)==(int)STR1_RESERVATION_RESERVED);
   Check(T,"no RELEASE event",CountLedger(g,"RELEASE")==0);
   Check(T,"journal still PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   Check(T,"HALT stored",g.IsHaltDurable());
  }

void T02_RestartAfterReleaseBeforeJournal()
  {
   string T="T02_restart_after_release_before_journal_completion"; string id="FI_T02_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   g_arm.journal_append_fail=1;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   STR1_FaultReset();
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
   Check(T,"first pass fails",!ok,o);
   Check(T,"outcome = committed, completion pending",o=="RELEASE_COMMITTED_JOURNAL_COMPLETION_PENDING_HALTED",o);
   Check(T,"ledger RELEASED once",ReservationState(g,id)==(int)STR1_RESERVATION_RELEASED && CountLedger(g,"RELEASE")==1);
   Check(T,"journal still PREPARED (non-terminal)",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   Check(T,"HALT latched",g.FaultTestHalted());
   // restart #1: completes journal only
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   CSTR1AccountRiskGovernor g2; CSTR1PendingOrderJournal j2; Open(Key(T),g2,j2,r);
   Check(T,"restart completes",ok && o=="COMPLETED_PRIOR_COMMITTED_RELEASE",o+" "+r);
   Check(T,"still exactly one RELEASE",CountLedger(g2,"RELEASE")==1);
   Check(T,"journal ABORTED",JournalState(j2,id)==(int)STR1_PENDING_ABORTED);
   Check(T,"HALT never auto-cleared",g2.FaultTestHalted());
   // restart #2: duplicate request is a no-op
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"duplicate request no-op",ok && o=="ALREADY_COMPLETE_NO_ACTION",o);
   Check(T,"duplicate: still one RELEASE",CountLedger(g2,"RELEASE")==1);
  }

void T03_JournalShortWriteAtCompletion()
  {
   string T="T03_journal_short_write_at_completion"; string id="FI_T03_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   g_arm.journal_short_write=1;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"short write reported as failure",!ok && StringFind(r,"SHORT")>=0,o+" "+r);
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; string jr="";
   g.InitForFaultTest(Key(T),jr);
   bool jopen=j.InitForFaultTest(Key(T),jr);
   Check(T,"torn journal fails closed on reload",!jopen,jr);
   Check(T,"ledger released exactly once",CountLedger(g,"RELEASE")==1);
   Check(T,"HALT latched",g.FaultTestHalted());
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"recovery on torn journal refuses",!ok,o+" "+r);
   Check(T,"no second release",CountLedger(g,"RELEASE")==1);
  }

void T04_LedgerAppendFailure()
  {
   string T="T04_ledger_append_failure_keeps_reservation"; string id="FI_T04_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   g_arm.ledger_append_fail=1;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   STR1_FaultReset();
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
   Check(T,"fails",!ok && o=="RELEASE_NOT_COMMITTED_HALTED_RESERVATION_RETAINED",o);
   Check(T,"reservation retained (RESERVED)",ReservationState(g,id)==(int)STR1_RESERVATION_RESERVED);
   Check(T,"no RELEASE event",CountLedger(g,"RELEASE")==0);
   Check(T,"journal PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   Check(T,"HALT latched",g.FaultTestHalted());
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   CSTR1AccountRiskGovernor g2; CSTR1PendingOrderJournal j2; Open(Key(T),g2,j2,r);
   Check(T,"in-process release step, repeated directly, releases once and records",ok && o=="RELEASED_AND_RECORDED" && CountLedger(g2,"RELEASE")==1 &&
         JournalState(j2,id)==(int)STR1_PENDING_ABORTED,o);
   Check(T,"HALT still latched",g2.FaultTestHalted());
  }

void T05_LedgerShortWrite()
  {
   string T="T05_ledger_short_write_fails_closed"; string id="FI_T05_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   g_arm.ledger_short_write=1;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"fails, not treated as committed",!ok && o=="RELEASE_NOT_COMMITTED_HALTED_RESERVATION_RETAINED",o+" "+r);
   CSTR1AccountRiskGovernor g; string gr="";
   bool gopen=g.InitForFaultTest(Key(T),gr);
   Check(T,"torn ledger fails closed on reload",!gopen,gr);
   CSTR1PendingOrderJournal j; j.InitForFaultTest(Key(T),gr);
   Check(T,"journal still PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   Check(T,"HALT latched (kill file)",FileIsExist("TickScalper\\FaultTest\\SharedRisk\\"+Key(T)+".kill",FILE_COMMON));
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"second pass refuses, no journal completion",!ok && JournalState(j,id)==(int)STR1_PENDING_PREPARED,o+" "+r);
  }

void T06_DuplicateReleaseRequests()
  {
   string T="T06_duplicate_release_requests"; string id="FI_T06_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"first completes",ok && o=="RELEASED_AND_RECORDED",o);
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
   string rr="";
   Check(T,"direct governor re-release refused",!g.ReleasePreSend(id,rr),rr);
   for(int i=0;i<3;i++) Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"repeated requests are no-ops",o=="ALREADY_COMPLETE_NO_ACTION",o);
   Check(T,"exactly one RELEASE",CountLedger(g,"RELEASE")==1);
   Check(T,"no HALT from duplicates",!g.FaultTestHalted());
  }

void T07_CorruptReleaseRecord()
  {
   string T="T07_corrupt_release_record"; string id="FI_T07_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; CSTR1PendingStopLimitAdapter a; string r="";
   Check(T,"session starts on a clean ledger",Open(Key(T),g,j,r),r);
   // corruption appears mid-session: a torn RELEASE record
   int h=FileOpen(g.FaultTestLedgerPath(),FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h!=INVALID_HANDLE) { FileSeek(h,0,SEEK_END);
      FileWriteString(h,STR1_RISK_LEDGER_SCHEMA+"|RELEASE|"+id+"|DEMO_HARNESS|EURUSD|880011|9.99|BROKEN\r\n"); FileClose(h); }
   STR1_TradeIntent intent; STR1_RiskPolicy policy; STR1_RiskDecision decision;
   Fixture(id,intent,policy,decision);
   string o="";
   bool ok=a.CommitReleaseThenJournal(id,STR1_RELEASE_KIND_PRE_SEND,intent,decision,0,0.0,0,0,
                                      STR1_PENDING_ABORTED,g,j,o,r);
   Check(T,"corrupt release record -> conflict, no release",!ok && o=="RELEASE_CONFLICT_HALTED_RECORD_RETAINED",o+" "+r);
   Check(T,"journal PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   Check(T,"HALT latched (kill file)",FileIsExist("TickScalper\\FaultTest\\SharedRisk\\"+Key(T)+".kill",FILE_COMMON));
   CSTR1AccountRiskGovernor g2; string gr="";
   Check(T,"restart refuses to initialise on corrupt ledger",!g2.InitForFaultTest(Key(T),gr),gr);
  }

void T08_ConflictingReleaseRecord()
  {
   string T="T08_conflicting_release_record"; string id="FI_T08_"+g_run;
   datetime t=TimeTradeServer()-100;
   string L[]; ArrayResize(L,3);
   L[0]=LedgerLine("RESERVE",id,t,0);
   L[1]=LedgerLine("SUBMITTED",id,t+1,0);
   L[2]=LedgerLine("RELEASE_PENDING",id,t+2,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
   Check(T,"pre-send recovery vs pending release -> conflict",!ok && o=="RELEASE_CONFLICT_HALTED_RECORD_RETAINED",o);
   Check(T,"journal PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   Check(T,"HALT latched",g.FaultTestHalted());
   // flat release with a different position id also conflicts
   string T2="T08b_flat_release_position_mismatch"; string id2="FI_T08B_"+g_run;
   string L2[]; ArrayResize(L2,4);
   L2[0]=LedgerLine("RESERVE",id2,t,0); L2[1]=LedgerLine("SUBMITTED",id2,t+1,0);
   L2[2]=LedgerLine("VISIBLE",id2,t+2,9001); L2[3]=LedgerLine("RELEASE",id2,t+3,9001);
   ENUM_STR1_PENDING_STATE P2[]; ArrayResize(P2,3);
   P2[0]=STR1_PENDING_SENDING; P2[1]=STR1_PENDING_ACKNOWLEDGED; P2[2]=STR1_PENDING_FILLED_UNPROTECTED;
   if(!Setup(T2,id2,L2,P2,5001,9002,0)) return;
   ok=Recover(T2,id2,STR1_RELEASE_KIND_FLAT_POSITION,STR1_PENDING_CLOSED_CONFIRMED,5001,0.01,9002,0,o,r);
   CSTR1PendingOrderJournal j2; string jr=""; j2.InitForFaultTest(Key(T2),jr);
   Check(T2,"position-id mismatch -> conflict",!ok && o=="RELEASE_CONFLICT_HALTED_RECORD_RETAINED",o);
   Check(T2,"journal stays FILLED_UNPROTECTED",JournalState(j2,id2)==(int)STR1_PENDING_FILLED_UNPROTECTED);
  }

void T09_LockAcquisitionFailure()
  {
   string T="T09_lock_acquisition_failure"; string id="FI_T09_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   g_arm.ledger_lock_fail=1;
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   STR1_FaultReset();
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
   Check(T,"ledger lock failure fails closed",!ok && o=="RELEASE_CONFLICT_HALTED_RECORD_RETAINED",o);
   Check(T,"reservation retained",ReservationState(g,id)==(int)STR1_RESERVATION_RESERVED);
   Check(T,"journal PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   g_arm.journal_lock_fail=1;
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"journal lock failure before release -> no release",!ok && CountLedger(g,"RELEASE")==0,o);
   ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"after lock recovers: released once",ok && CountLedger(g,"RELEASE")==1,o);
  }

void T10_RealLockContention()
  {
   string T="T10_real_lock_contention_and_retry_timing"; string id="FI_T10_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; string r=""; Open(Key(T),g,j,r);
   int holder=FileOpen(g.FaultTestLockPath(),FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   Check(T,"test holds the ledger lock",holder!=INVALID_HANDLE);
   uint t0=GetTickCount();
   string sr="";
   int st=g.ReleaseCommitState(id,STR1_RELEASE_KIND_PRE_SEND,0,sr);
   uint waited=GetTickCount()-t0;
   Check(T,"contended read fails closed (CONFLICT)",st==STR1_RELEASE_CONFLICT,sr);
   Check(T,"bounded retry waited >= 60 ms and < 1000 ms",waited>=60 && waited<1000,(string)waited+" ms");
   string rr="";
   Check(T,"contended release refused",!g.ReleasePreSend(id,rr),rr);
   if(holder!=INVALID_HANDLE) FileClose(holder);
   Check(T,"after holder exits: state readable, reservation intact",
         g.ReleaseCommitState(id,STR1_RELEASE_KIND_PRE_SEND,0,sr)==STR1_RELEASE_NOT_COMMITTED &&
         ReservationState(g,id)==(int)STR1_RESERVATION_RESERVED,sr);
   Check(T,"lock file persists but is not a lock by existence",FileIsExist(g.FaultTestLockPath(),FILE_COMMON));
  }

void T11_RedoForAllReleaseKinds()
  {
   datetime t=TimeTradeServer()-100;
   string o,r;
   // pending no-fill committed, journal WORKING
   string T="T11a_pending_no_fill_committed_redo"; string id="FI_T11A_"+g_run;
   string L[]; ArrayResize(L,3);
   L[0]=LedgerLine("RESERVE",id,t,0); L[1]=LedgerLine("SUBMITTED",id,t+1,0); L[2]=LedgerLine("RELEASE_PENDING",id,t+2,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,3);
   P[0]=STR1_PENDING_SENDING; P[1]=STR1_PENDING_ACKNOWLEDGED; P[2]=STR1_PENDING_WORKING;
   if(Setup(T,id,L,P,5001,0,0))
     {
      bool ok=Recover(T,id,STR1_RELEASE_KIND_PENDING_NO_FILL,STR1_PENDING_CANCELLED_NO_FILL,5001,0.0,0,0,o,r);
      CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
      Check(T,"completes without re-release",ok && o=="COMPLETED_PRIOR_COMMITTED_RELEASE" &&
            CountLedger(g,"RELEASE_PENDING")==1 && JournalState(j,id)==(int)STR1_PENDING_CANCELLED_NO_FILL,o);
     }
   // flat position committed, journal PROTECTED
   T="T11b_flat_position_committed_redo"; id="FI_T11B_"+g_run;
   ArrayResize(L,4);
   L[0]=LedgerLine("RESERVE",id,t,0); L[1]=LedgerLine("SUBMITTED",id,t+1,0);
   L[2]=LedgerLine("VISIBLE",id,t+2,9001); L[3]=LedgerLine("RELEASE",id,t+3,9001);
   ArrayResize(P,4);
   P[0]=STR1_PENDING_SENDING; P[1]=STR1_PENDING_ACKNOWLEDGED; P[2]=STR1_PENDING_FILLED_UNPROTECTED; P[3]=STR1_PENDING_PROTECTED;
   if(Setup(T,id,L,P,5001,9001,7001))
     {
      bool ok=Recover(T,id,STR1_RELEASE_KIND_FLAT_POSITION,STR1_PENDING_CLOSED_CONFIRMED,5001,0.01,9001,7001,o,r);
      CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
      Check(T,"completes without re-release",ok && o=="COMPLETED_PRIOR_COMMITTED_RELEASE" &&
            CountLedger(g,"RELEASE")==1 && JournalState(j,id)==(int)STR1_PENDING_CLOSED_CONFIRMED,o+" "+r);
     }
   // definitive rejection committed, journal SENDING
   T="T11c_definitive_rejection_committed_redo"; id="FI_T11C_"+g_run;
   ArrayResize(L,3);
   L[0]=LedgerLine("RESERVE",id,t,0); L[1]=LedgerLine("SUBMITTED",id,t+1,0); L[2]=LedgerLine("RELEASE",id,t+2,0);
   ArrayResize(P,1); P[0]=STR1_PENDING_SENDING;
   if(Setup(T,id,L,P,0,0,0))
     {
      bool ok=Recover(T,id,STR1_RELEASE_KIND_DEFINITIVE_REJECT,STR1_PENDING_REJECTED_NO_FILL,0,0.0,0,0,o,r);
      CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
      Check(T,"completes without re-release",ok && o=="COMPLETED_PRIOR_COMMITTED_RELEASE" &&
            CountLedger(g,"RELEASE")==1 && JournalState(j,id)==(int)STR1_PENDING_REJECTED_NO_FILL,o);
     }
   // definitive rejection NOT committed: never released during recovery
   T="T11d_uncommitted_rejection_not_released_in_recovery"; id="FI_T11D_"+g_run;
   ArrayResize(L,2); L[0]=LedgerLine("RESERVE",id,t,0); L[1]=LedgerLine("SUBMITTED",id,t+1,0);
   ArrayResize(P,1); P[0]=STR1_PENDING_SENDING;
   if(Setup(T,id,L,P,0,0,0))
     {
      bool ok=Recover(T,id,STR1_RELEASE_KIND_DEFINITIVE_REJECT,STR1_PENDING_REJECTED_NO_FILL,0,0.0,0,0,o,r);
      CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
      Check(T,"refused, reservation SUBMITTED->UNKNOWN retained, HALT",!ok &&
            CountLedger(g,"RELEASE")==0 && ReservationState(g,id)==(int)STR1_RESERVATION_UNKNOWN &&
            JournalState(j,id)==(int)STR1_PENDING_SENDING && g.FaultTestHalted(),o);
     }
  }

void T12_RepeatedReconciliationAfterFailedPersistence()
  {
   string T="T12_repeated_passes_after_failed_persistence"; string id="FI_T12_"+g_run;
   string L[]; ArrayResize(L,1); L[0]=LedgerLine("RESERVE",id,TimeTradeServer()-100,0);
   ENUM_STR1_PENDING_STATE P[]; ArrayResize(P,0);
   if(!Setup(T,id,L,P,0,0,0)) return;
   string o,r;
   int failed=0;
   for(int i=0;i<3;i++)   // three consecutive restarts whose completion write fails
     {
      g_arm.journal_append_fail=1;
      if(!Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r) &&
         (o=="RELEASE_COMMITTED_JOURNAL_COMPLETION_PENDING_HALTED")) failed++;
     }
   Check(T,"each failed pass reports completion pending",failed==3,(string)failed);
   STR1_FaultReset();
   CSTR1AccountRiskGovernor g; CSTR1PendingOrderJournal j; Open(Key(T),g,j,r);
   Check(T,"three failed passes: one RELEASE only",CountLedger(g,"RELEASE")==1,o);
   Check(T,"journal still PREPARED",JournalState(j,id)==(int)STR1_PENDING_PREPARED);
   bool ok=Recover(T,id,STR1_RELEASE_KIND_PRE_SEND,STR1_PENDING_ABORTED,0,0.0,0,0,o,r);
   Check(T,"fourth pass completes",ok && o=="COMPLETED_PRIOR_COMMITTED_RELEASE" && CountLedger(g,"RELEASE")==1,o);
  }

void T13_InstanceLock()
  {
   string T="T13_single_instance_lock_semantics";
   string path="TickScalper\\FaultTest\\DemoHarness\\"+Key(T)+".instance";
   int a=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   int b=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   Check(T,"first holder acquires",a!=INVALID_HANDLE);
   Check(T,"second concurrent open refused",b==INVALID_HANDLE,(string)GetLastError());
   string other="TickScalper\\FaultTest\\DemoHarness\\"+Key(T)+"_OTHERACCOUNT.instance";
   int c=FileOpen(other,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   Check(T,"different account key is isolated",c!=INVALID_HANDLE);
   if(b!=INVALID_HANDLE) FileClose(b);
   if(c!=INVALID_HANDLE) FileClose(c);
   if(a!=INVALID_HANDLE) FileClose(a);
   int d=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   Check(T,"re-acquire after release without deleting the file",d!=INVALID_HANDLE &&
         FileIsExist(path,FILE_COMMON));
   if(d!=INVALID_HANDLE) FileClose(d);
  }

void OnStart()
  {
   g_run=(string)(long)TimeLocal();
   STR1_FaultReset();
   ArmReset();
   if(MQLInfoInteger(MQL_TESTER)) { Check("PRE","not in tester",false); }
   T01_PreparedRecoveryNeverReleases();
   T02_RestartAfterReleaseBeforeJournal();
   T03_JournalShortWriteAtCompletion();
   T04_LedgerAppendFailure();
   T05_LedgerShortWrite();
   T06_DuplicateReleaseRequests();
   T07_CorruptReleaseRecord();
   T08_ConflictingReleaseRecord();
   T09_LockAcquisitionFailure();
   T10_RealLockContention();
   T11_RedoForAllReleaseKinds();
   T12_RepeatedReconciliationAfterFailedPersistence();
   T13_InstanceLock();
   g_out+="SUMMARY | pass="+(string)g_pass+" fail="+(string)g_fail+
          " | orders_total="+(string)OrdersTotal()+" positions_total="+(string)PositionsTotal()+
          " account_login_present="+(AccountInfoInteger(ACCOUNT_LOGIN)>0?"true":"false")+"\r\n";
   int h=FileOpen("STR1_ReleaseProtocol_FaultInjectionTests.result.txt",
                  FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h!=INVALID_HANDLE) { FileWriteString(h,g_out); FileClose(h); }
   Print("STR1 fault-injection tests: pass=",g_pass," fail=",g_fail);
  }
