//+------------------------------------------------------------------+
//| STR1_Lifecycle_FaultInjectionTests.mq5                           |
//| OFFLINE TEST ONLY. Runs the production submit, cancel, reconcile |
//| and close code against a SIMULATED broker (STR1_FakeBroker.mqh). |
//| Every trade function is replaced at compile time; no request can |
//| leave the program. Results say how this code reacts to assumed   |
//| broker answers, never how a real broker behaves.                 |
//| With MQL5\Files\str1_kill.cfg present it runs one named step of  |
//| the two-terminal test instead.                                   |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "Offline lifecycle tests on a simulated broker. No real trade calls."

#define STR1_FAULT_INJECTION
#include <STR1/Execution/STR1_FakeBroker.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <STR1/Execution/STR1_FaultTestAccount.mqh>

string g_out="",g_run="",g_case="",g_key="";
int    g_pass=0,g_fail=0,g_accounts=0;

void Check(const string what,const bool ok,const string detail="")
  {
   if(ok) g_pass++; else g_fail++;
   g_out+=(ok?"PASS":"FAIL")+" | "+g_case+" | SIMULATED_BROKER: "+what+(detail!=""?" | "+detail:"")+"\r\n";
  }
bool Has(const string text,const string part) { return(StringFind(text,part)>=0); }

//--- one disposable account with one running program -------------------------
CSTR1AccountRiskGovernor      *g_gov=NULL;
CSTR1PendingOrderJournal      *g_jour=NULL;
CSTR1PendingStopLimitAdapter  g_pending;
CSTR1ExecutionAdapter         g_market;
STR1_TradeIntent g_intent;
STR1_RiskPolicy  g_policy;
STR1_RiskDecision g_decision;
STR1_ExecutionReport g_report;
string g_reason="";

bool Start(void) // or restart: nothing survives but the files and the broker
  {
   if(CheckPointer(g_gov)==POINTER_DYNAMIC) delete g_gov;
   if(CheckPointer(g_jour)==POINTER_DYNAMIC) delete g_jour;
   g_gov=new CSTR1AccountRiskGovernor;
   g_jour=new CSTR1PendingOrderJournal;
   return(g_gov.InitForFaultTest(g_key,g_reason) && g_jour.InitForFaultTest(g_key,g_reason));
  }
void Identity(const string seed)
  {
   g_key=STR1_FaultUseAccount(seed);
   sim_company=g_str1_test_identity.company; sim_server=g_str1_test_identity.server;
   sim_currency=g_str1_test_identity.currency; sim_login=g_str1_test_identity.login;
   STR1_FaultPolicy(g_policy);
   g_str1_faults.sim_identity=0; // from here the production identity code reads the simulated account
  }
bool NewAccount(const ENUM_STR1_ENTRY_KIND kind=STR1_ENTRY_STOP_LIMIT,const string fixed_seed="")
  {
   STR1_FaultReset();
   g_str1_fault_hook=NULL;
   SimReset();
   g_accounts++;
   string seed=(fixed_seed!=""?fixed_seed:"LC"+g_run+(string)g_accounts);
   bool ok=STR1_FaultEstablish(seed,g_reason);
   Identity(seed);
   ok=(ok && Start());
   if(!ok) Check("test account setup",false,g_reason);
   datetime now=TimeTradeServer();
   ZeroMemory(g_intent);
   STR1_ClearRiskDecision(g_decision);
   STR1_ClearExecutionReport(g_report);
   g_intent.intent_id="LC_"+(string)g_accounts+"_"+StringSubstr(g_run,0,16);
   g_intent.strategy_id="DEMO_HARNESS";
   g_intent.strategy_version="0.1.0";
   g_intent.symbol="EURUSD";
   g_intent.side=STR1_SIDE_BUY;
   g_intent.entry_kind=kind;
   if(kind==STR1_ENTRY_STOP_LIMIT)
     {
      g_intent.pending_trigger_price=1.10050;
      g_intent.pending_limit_price=1.10040;
      g_intent.pending_expiration=now+300;
     }
   g_intent.magic_number=880011;
   g_intent.requested_volume=0.01;
   g_intent.reference_bid=1.10000;
   g_intent.reference_ask=1.10010;
   g_intent.source_quote_time_msc=(long)now*1000;
   g_intent.stop_loss_price=1.09900;
   g_intent.take_profit_price=1.10200;
   g_intent.max_risk_account_currency=5.0;
   g_intent.max_spread_points=30;
   g_intent.max_quote_age_seconds=30;
   g_intent.created_at=now;
   g_intent.expires_at=now+60;
   return ok;
  }
bool Reserve(void) { return g_gov.EvaluateAndReserve(g_intent,g_policy,g_decision,g_reason); }
bool Submit(void)
  {
   if(g_intent.entry_kind==STR1_ENTRY_MARKET)
      return g_market.SubmitMarketOnce(g_intent,g_policy,g_decision,g_gov,g_report,g_reason);
   return g_pending.SubmitPendingStopLimitOnce(g_intent,g_policy,g_decision,g_gov,g_jour,g_report,g_reason);
  }
bool Reconcile(void) { return g_pending.ReconcilePendingOrder(g_intent.intent_id,g_policy,g_gov,g_jour,g_report,g_reason); }
bool Cancel(void)    { return g_pending.CancelPendingOrderOnce(g_intent.intent_id,g_policy,g_gov,g_jour,g_report,g_reason); }
string Outcome(void) { return EnumToString(g_report.state)+" "+g_report.reconciliation_note+" "+g_reason; }
int Reservation(void) // -1: none
  {
   STR1_Reservation rows[]; datetime newest=0; bool halted=false; string ignored="";
   if(!g_gov.GetReservations(rows,newest,halted,ignored)) return -2;
   for(int i=0;i<ArraySize(rows);i++) if(rows[i].intent_id==g_intent.intent_id) return (int)rows[i].state;
   return -1;
  }
int Journal(void)
  {
   STR1_PendingOrderRecord record; bool found=false; string ignored="";
   if(!g_jour.Get(g_intent.intent_id,record,found,ignored)) return -2;
   return(found?(int)record.state:-1);
  }
bool Is(const int reservation,const int journal) { return(Reservation()==reservation && Journal()==journal); }
string States(void) { return "reservation="+(string)Reservation()+" journal="+(string)Journal()+" "+Outcome(); }
bool Working(void) // a simulated order is acknowledged and seen at the broker
  {
   return(NewAccount() && Reserve() && Submit() && Reconcile());
  }

//--- the rival program that raises HALT ------------------------------------------
CSTR1AccountRiskGovernor *g_rival=NULL; // running before the submission starts
bool   g_rival_ready=false;
int    g_raise_stage=0;
string g_raise_reason="";
void RaiseNow(void)
  {
   if(!g_rival_ready) { g_raise_reason="RIVAL_NOT_READY"; return; }
   g_rival.EnableMasterKillSwitch("RIVAL_HALT",g_raise_reason);
  }
void StartRival(void)
  {
   if(CheckPointer(g_rival)==POINTER_DYNAMIC) delete g_rival;
   g_rival=new CSTR1AccountRiskGovernor;
   string r="";
   g_rival_ready=g_rival.InitForFaultTest(g_key,r);
   g_raise_reason="NOT_RAISED";
  }
void RaiseAtStage(const int stage) { if(stage==g_raise_stage) RaiseNow(); }

//--- normal life ---------------------------------------------------------------------
void L01_FullLife(void)
  {
   g_case="L01_accept_activate_fill_close";
   if(!NewAccount()) return;
   Check("reserved",Reserve() && Is(STR1_RESERVATION_RESERVED,-1),g_reason);
   Check("accepted: acknowledged, reservation submitted",Submit() && Is(STR1_RESERVATION_SUBMITTED,STR1_PENDING_ACKNOWLEDGED) && g_report.order_ticket>0,Outcome());
   ulong ticket=g_report.order_ticket;
   Check("order seen working",Reconcile() && Journal()==STR1_PENDING_WORKING,Outcome());
   SimActivate(ticket);
   Check("activation seen",Reconcile() && Journal()==STR1_PENDING_ACTIVATED,Outcome());
   SimFill(ticket,0.01,1.10040);
   Check("fill seen, position protected, reservation kept",Reconcile() && Is(STR1_RESERVATION_VISIBLE,STR1_PENDING_PROTECTED),States());
   Check("restart keeps it",Start() && Reconcile() && Is(STR1_RESERVATION_VISIBLE,STR1_PENDING_PROTECTED) && !g_gov.IsHaltActive(),States());
   SimClosePosition(ticket,DEAL_REASON_SL,0);
   Check("stop-loss close proven by history, reservation released",Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED),States());
   Check("one entry request in all, no other request",sim_entry_requests==1 && sim_cancel_requests==0 && sim_close_requests==0 && !g_gov.IsHaltActive());
  }
void L02_NothingAccepted(void)
  {
   g_case="L02_rejected_or_failed_check";
   if(!NewAccount()) return;
   Reserve(); sim_answer=SIM_REJECT;
   Check("definitive rejection: released, recorded, no HALT",!Submit() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_REJECTED_NO_FILL) && !g_gov.IsHaltActive(),States());
   Check("a second submit of the same intent sends nothing",!Submit() && sim_entry_requests==1,Outcome());
   if(!NewAccount()) return;
   Reserve(); sim_check_fails=true;
   Check("failed OrderCheck: nothing sent, released, aborted",!Submit() && sim_entry_requests==0 && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_ABORTED),States());
  }
void L03_Ambiguous(void)
  {
   g_case="L03_ambiguous_answer";
   if(!NewAccount()) return;
   Reserve(); sim_answer=SIM_TIMEOUT_DONE;
   Check("no usable answer: HALT, reservation kept",!Submit() && Is(STR1_RESERVATION_UNKNOWN,STR1_PENDING_UNKNOWN_HALTED) && g_gov.IsHaltActive(),States());
   Check("not sent again",!Submit() && sim_entry_requests==1,Outcome());
   Check("restart: HALT active",Start() && g_gov.IsHaltActive(),g_reason);
   Check("order found by its comment, HALT stays",Reconcile() && Journal()==STR1_PENDING_WORKING && g_gov.IsHaltActive(),States());
   if(!NewAccount()) return;
   Reserve(); sim_answer=SIM_TIMEOUT_NOT_DONE; Submit();
   Check("order not found: nothing released, HALT stays",!Reconcile() && Is(STR1_RESERVATION_UNKNOWN,STR1_PENDING_UNKNOWN_HALTED) && g_gov.IsHaltActive() && sim_entry_requests==1,States());
  }
void L04_PartialFill(void)
  {
   g_case="L04_partial_fill";
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   ulong ticket=g_report.order_ticket;
   SimActivate(ticket); Reconcile();
   SimFill(ticket,0.004,1.10040);
   Check("HALT, full reservation kept, no request sent",!Reconcile() && Is(STR1_RESERVATION_UNKNOWN,STR1_PENDING_PARTIAL_FILL) && g_gov.IsHaltActive() && sim_cancel_requests==0,States());
   Check("operator cancel works under HALT, sent once",Cancel() && sim_cancel_requests==1 && Journal()==STR1_PENDING_CANCEL_ACKNOWLEDGED,States());
   Check("remainder gone: position protected, HALT stays",Reconcile() && Is(STR1_RESERVATION_VISIBLE,STR1_PENDING_PROTECTED) && g_gov.IsHaltActive(),States());
   Check("one entry request",sim_entry_requests==1);
  }
void L05_Cancel(void)
  {
   g_case="L05_cancel_and_expiry";
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   Check("cancel acknowledged, reservation kept",Cancel() && Is(STR1_RESERVATION_SUBMITTED,STR1_PENDING_CANCEL_ACKNOWLEDGED),States());
   Check("cancel proven by history, reservation released",Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CANCELLED_NO_FILL),States());
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   sim_answer=SIM_TIMEOUT_DONE;
   Check("cancel without usable answer: HALT, reservation kept",!Cancel() && Is(STR1_RESERVATION_UNKNOWN,STR1_PENDING_UNKNOWN_HALTED) && g_gov.IsHaltActive(),States());
   Check("cancel not sent again",!Cancel() && sim_cancel_requests==1,Outcome());
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   SimEndOrder(g_report.order_ticket,ORDER_STATE_EXPIRED);
   Check("expiry proven by history, reservation released",Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CANCELLED_NO_FILL),States());
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   sim_history_fails=true;
   Check("history unavailable: HALT, reservation kept",!Reconcile() && Reservation()==STR1_RESERVATION_UNKNOWN && g_gov.IsHaltActive(),States());
  }
void L06_FlatBeforeSeen(void)
  {
   g_case="L06_filled_and_closed_while_away";
   if(!NewAccount()) return;
   Reserve(); Submit();
   ulong ticket=g_report.order_ticket;
   SimActivate(ticket); SimFill(ticket,0.01,1.10040); SimClosePosition(ticket,DEAL_REASON_TP,0);
   Check("restart: entry and exit found in history, released",Start() && Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED),States());
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   ticket=g_report.order_ticket;
   SimActivate(ticket); SimFill(ticket,0.01,1.10040);
   sim_position_hidden=true;
   Check("position hidden, no exit in history: nothing released",!Reconcile() && Reservation()==STR1_RESERVATION_UNKNOWN,States());
  }

//--- HALT at each point of a submission ----------------------------------------------
void HaltAt(const ENUM_STR1_ENTRY_KIND kind,const string what,const int stage,const bool sent,
            const int reservation,const int journal)
  {
   if(!NewAccount(kind)) return;
   StartRival();
   if(stage==1) RaiseNow();               // before the reservation
   bool reserved=Reserve();
   if(stage==2) RaiseNow();               // after the reservation
   g_raise_stage=stage;
   g_str1_fault_hook=RaiseAtStage;
   if(stage==5) sim_during_send=RaiseNow; // the request is at the broker
   if(reserved) Submit();
   g_str1_fault_hook=NULL;
   if(stage==6) RaiseNow();
   Check("HALT "+what+": request "+(sent?"SENT":"not sent"),reserved==(stage!=1) &&
         (Has(g_raise_reason,"HALT_MARKER") || Has(g_raise_reason,"EMERGENCY_HALT") || g_raise_reason=="") &&
         sim_entry_requests==(sent?1:0),"entry_requests="+(string)sim_entry_requests+" raise="+g_raise_reason);
   if(kind==STR1_ENTRY_MARKET)
      Check("HALT "+what+": reservation as expected",Reservation()==reservation,States());
   else
      Check("HALT "+what+": records as expected",Is(reservation,journal),States());
   Check("HALT "+what+": active here and after restart",g_gov.IsHaltActive() && Start() && g_gov.IsHaltActive(),g_gov.HaltSources());
  }
void L07_HaltStopLimit(void)
  {
   g_case="L07_halt_race_stop_limit";
   ENUM_STR1_ENTRY_KIND k=STR1_ENTRY_STOP_LIMIT;
   HaltAt(k,"before the reservation",1,false,-1,-1);
   HaltAt(k,"after the reservation",2,false,STR1_RESERVATION_RESERVED,-1);
   HaltAt(k,"after MarkSubmitted",41,false,STR1_RESERVATION_RELEASED,STR1_PENDING_REJECTED_NO_FILL);
   HaltAt(k,"after the SENDING record",42,false,STR1_RESERVATION_RELEASED,STR1_PENDING_REJECTED_NO_FILL);
   HaltAt(k,"inside the gate, lock held",43,false,STR1_RESERVATION_RELEASED,STR1_PENDING_REJECTED_NO_FILL);
   HaltAt(k,"after the last check",44,true,STR1_RESERVATION_SUBMITTED,STR1_PENDING_ACKNOWLEDGED);
   Check("the raiser was told a request may be in flight",Has(g_raise_reason,"A_BROKER_REQUEST_MAY_ALREADY_BE_IN_FLIGHT"),g_raise_reason);
   Check("reconciliation still finds the order, HALT stays",Reconcile() && Journal()==STR1_PENDING_WORKING && g_gov.IsHaltActive(),States());
   HaltAt(k,"during OrderSend",5,true,STR1_RESERVATION_SUBMITTED,STR1_PENDING_ACKNOWLEDGED);
   HaltAt(k,"after OrderSend",6,true,STR1_RESERVATION_SUBMITTED,STR1_PENDING_ACKNOWLEDGED);
   Check("cancel still possible under HALT",Reconcile() && Cancel() && sim_cancel_requests==1,Outcome());
  }
void L08_HaltMarket(void)
  {
   g_case="L08_halt_race_market";
   ENUM_STR1_ENTRY_KIND k=STR1_ENTRY_MARKET;
   HaltAt(k,"before the reservation",1,false,-1,-1);
   HaltAt(k,"after the reservation",2,false,STR1_RESERVATION_RESERVED,-1);
   HaltAt(k,"after MarkSubmitted",41,false,STR1_RESERVATION_RELEASED,-1);
   HaltAt(k,"inside the gate, lock held",43,false,STR1_RESERVATION_RELEASED,-1);
   HaltAt(k,"after the last check",44,true,STR1_RESERVATION_SUBMITTED,-1);
   HaltAt(k,"during OrderSend",5,true,STR1_RESERVATION_SUBMITTED,-1);
   HaltAt(k,"after OrderSend",6,true,STR1_RESERVATION_SUBMITTED,-1);
  }
void L09_Gate(void)
  {
   g_case="L09_submission_gate";
   if(!NewAccount()) return;
   string id=g_intent.intent_id;
   Reserve();
   Check("gate refuses a reservation that is not submitted",!g_gov.BeginBrokerSubmission(id,g_reason) && Has(g_reason,"REQUIRES_SUBMITTED"),g_reason);
   Check("a refusal cannot release a reservation that was never submitted",!g_gov.ReleaseRefusedAtGate(id,g_reason) && Reservation()==STR1_RESERVATION_RESERVED,g_reason);
   g_gov.MarkSubmitted(id,g_reason);
   Check("release without a refusal at the gate is refused",!g_gov.ReleaseRefusedAtGate("OTHER_INTENT",g_reason) && Reservation()==STR1_RESERVATION_SUBMITTED,g_reason);
   StartRival();
   Check("gate opens",g_gov.BeginBrokerSubmission(id,g_reason),g_reason);
   string r="";
   Check("while open: another program cannot reserve, release or change state",!g_rival.MarkUnknown(id,r) && Has(r,"LOCK"),r);
   Check("while open: the gate cannot open twice",!g_gov.BeginBrokerSubmission(id,r) && Has(r,"ALREADY_OPEN"),r);
   g_gov.EndBrokerSubmission();
   Check("after closing: release refused, the request may have been sent",!g_gov.ReleaseRefusedAtGate(id,g_reason) && Reservation()==STR1_RESERVATION_SUBMITTED,g_reason);
   Check("after closing: other programs work again",g_rival.MarkUnknown(id,r),r);
   // Lock busy at the gate: no request, no HALT needed, reservation released.
   if(!NewAccount()) return;
   Reserve();
   g_raise_stage=42; g_str1_fault_hook=FailLockOnce;
   Check("lock busy at the gate: nothing sent, released",!Submit() && sim_entry_requests==0 && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_REJECTED_NO_FILL),States());
   // Refused, and then the release itself cannot be written.
   if(!NewAccount()) return;
   Reserve(); StartRival();
   g_raise_stage=42; g_str1_fault_hook=RaiseAndFailLedger;
   Check("refused and not releasable: nothing sent, reservation kept",!Submit() && sim_entry_requests==0 && Reservation()!=STR1_RESERVATION_RELEASED && g_report.state==STR1_EXEC_MANUAL_INTERVENTION,States());
   STR1_FaultReset(); g_str1_fault_hook=NULL;
   Check("restart: still kept, HALT active, never sent",Start() && !Reconcile() && Reservation()==STR1_RESERVATION_UNKNOWN && g_gov.IsHaltActive() && sim_entry_requests==0,States());
   Check("restart: the refusal no longer allows a release",!g_gov.ReleaseRefusedAtGate(g_intent.intent_id,g_reason),g_reason);
  }
void FailLockOnce(const int stage) { if(stage==g_raise_stage) g_str1_faults.ledger_lock_fail=1; }
void RaiseAndFailLedger(const int stage) { if(stage==g_raise_stage) { RaiseNow(); g_str1_faults.ledger_append_fail=99; } }

void L10_StoppedProgram(void)
  {
   g_case="L10_program_stops_during_submission";
   for(int stage=41;stage<=42;stage++)
     {
      if(!NewAccount()) return;
      Reserve();
      g_str1_faults.stop_stage=stage;
      Submit();
      g_str1_faults.stop_stage=0;
      Check("stopped at "+(string)stage+": nothing sent",sim_entry_requests==0 && Reservation()==STR1_RESERVATION_SUBMITTED,States());
      Start();
      bool ok=Reconcile();
      Check("restart after "+(string)stage+": HALT, nothing released, nothing sent",!ok && Reservation()==STR1_RESERVATION_UNKNOWN &&
            g_gov.IsHaltActive() && sim_entry_requests==0,States()+" halt="+g_gov.HaltSources());
     }
  }
void L11_MarketLife(void)
  {
   g_case="L11_market_entry_and_close";
   ulong id=0;
   if(!NewAccount(STR1_ENTRY_MARKET)) return;
   Check("accepted",Reserve() && Submit() && sim_entry_requests==1,Outcome());
   Check("position confirmed",g_market.ConfirmPositionVisible(g_intent,g_policy,g_decision,g_gov,id,g_reason) && Reservation()==STR1_RESERVATION_VISIBLE,g_reason);
   g_gov.EnableMasterKillSwitch("TEST_HALT",g_reason);
   Check("closing the position is allowed under HALT",g_market.CloseOwnedPositionOnce(g_intent.intent_id,g_policy,"EURUSD",880011,id,20,30,g_gov,g_report,g_reason) && sim_close_requests==1,Outcome());
   Check("close not sent twice",!g_market.CloseOwnedPositionOnce(g_intent.intent_id,g_policy,"EURUSD",880011,id,20,30,g_gov,g_report,g_reason) && sim_close_requests==1,Outcome());
   Check("released from flat history, HALT stays",g_market.ReleaseAfterFlatHistory(g_intent.intent_id,id,g_gov,g_reason) && Reservation()==STR1_RESERVATION_RELEASED && g_gov.IsHaltActive(),g_reason);
   if(!NewAccount(STR1_ENTRY_MARKET)) return;
   Reserve(); sim_answer=SIM_REJECT;
   Check("rejected: released",!Submit() && Reservation()==STR1_RESERVATION_RELEASED,States());
   if(!NewAccount(STR1_ENTRY_MARKET)) return;
   Reserve(); sim_answer=SIM_TIMEOUT_DONE;
   Check("no usable answer: reservation kept, not sent again",!Submit() && Reservation()==STR1_RESERVATION_UNKNOWN && !Submit() && sim_entry_requests==1,States());
  }

//--- only the PREPARED record and the reservation survive; the order may exist -----------
// Keeps the lines of a file up to the first one that contains the mark.
bool KeepUntil(const string path,const string mark)
  {
   string kept="";
   bool cut=false;
   int h=FileOpen(path,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   while(!FileIsEnding(h) && !cut)
     {
      string line=FileReadString(h);
      cut=Has(line,mark);
      if(!cut) kept+=line+"\r\n";
     }
   FileClose(h);
   h=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   FileWriteString(h,kept);
   FileClose(h);
   return(cut && kept!="");
  }
void Append(const string path,const string text)
  {
   int h=FileOpen(path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return;
   FileSeek(h,0,SEEK_END); FileWriteString(h,text); FileClose(h);
  }
string LedgerFile(void)  { return "TickScalper\\FaultTest\\SharedRisk\\"+g_key+".events"; }
string JournalFile(void) { return "TickScalper\\FaultTest\\PendingOrders\\"+g_key+".events"; }
string JournalText(void)
  {
   string text="";
   int h=FileOpen(JournalFile(),FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return "MISSING";
   while(!FileIsEnding(h)) text+=FileReadString(h)+"\n";
   FileClose(h);
   return text;
  }
// The order is sent and acknowledged once; then every later record is lost.
bool LostEvidence(ulong &ticket)
  {
   if(!NewAccount() || !Reserve()) return false;
   g_str1_fault_hook=KeepPrepared;
   bool sent=Submit();
   g_str1_fault_hook=NULL;
   ticket=g_report.order_ticket;
   int h=FileOpen(JournalFile(),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   StringReplace(g_prepared,"\n","\r\n");
   FileWriteString(h,g_prepared); FileClose(h);
   bool ok=(sent && KeepUntil(LedgerFile(),"|SUBMITTED|") && Start() &&
            Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED) && !g_gov.IsHaltActive() && sim_entry_requests==1);
   if(!ok) Check("prepare",false,States());
   return ok;
  }
string g_prepared="";
void KeepPrepared(const int stage) { if(stage==41) g_prepared=JournalText(); }
// A second, different order: neither the reservation nor the request may pass.
bool SecondOrderBlocked(void)
  {
   STR1_TradeIntent first=g_intent;
   string r="";
   bool ready=g_pending.PersistenceReadyForSubmission("",g_gov,g_jour,r);
   g_intent.intent_id=first.intent_id+"B";
   bool sent=(Reserve() && Submit());
   g_intent=first;
   return(!ready && !sent && sim_entry_requests==1);
  }
void Blocked(const string what)
  {
   bool refused=!Reconcile();
   Check(what+": nothing released, HALT stored",refused && Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED) &&
         g_report.state==STR1_EXEC_MANUAL_INTERVENTION && g_gov.IsHaltDurable(),States());
   Check(what+": same after restart, second order refused",Start() && g_gov.IsHaltActive() && !Reconcile() &&
         Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED) && SecondOrderBlocked(),States());
  }
void L13_EvidenceLost(void)
  {
   g_case="L13_prepared_order_sent_evidence_lost";
   ulong t=0;
   if(LostEvidence(t)) Blocked("order active");
   if(LostEvidence(t))
     {
      sim_orders[SimOrderIndex(t)].active=false; sim_history_fails=true;
      Blocked("accepted, not visible, history unavailable");
     }
   if(LostEvidence(t))
     {
      SimOrder hidden=sim_orders[SimOrderIndex(t)];
      ArrayResize(sim_orders,0);
      Blocked("accepted, absent from orders and history");
      ArrayResize(sim_orders,1); sim_orders[0]=hidden;
      Blocked("the same order visible later");
     }
   if(LostEvidence(t)) { SimActivate(t); SimFill(t,0.01,1.10040); SimClosePosition(t,DEAL_REASON_SL,0); Blocked("filled and closed"); }
   if(LostEvidence(t)) { SimActivate(t); SimFill(t,0.01,1.10040); sim_position_hidden=true; Blocked("filled, position not visible"); }
   if(LostEvidence(t)) { SimActivate(t); SimFill(t,0.004,1.10040); ArrayResize(sim_deals,0); Blocked("partly filled, deal not visible"); }
  }
void L14_SecondOrder(void)
  {
   g_case="L14_prepared_repeats_and_second_order";
   ulong t=0;
   if(!LostEvidence(t)) return;
   Check("restart without reconciliation: second order refused, HALT stored",SecondOrderBlocked() && g_gov.IsHaltDurable(),g_reason);
   Check("the same intent is not sent again",!Submit() && sim_entry_requests==1 && Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED),States());
   bool same=true;
   for(int i=0;i<5;i++)
      same=(Start() && !Reconcile() && same && Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED) && g_gov.IsHaltActive());
   Check("five recovery attempts change nothing",same && sim_entry_requests==1,States());
   int done=0,open=0;
   Check("reconciling everything releases nothing",!g_pending.ReconcileAll(g_policy,g_gov,g_jour,done,open,g_reason) &&
         done==0 && open==1 && Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED),States());
   // A release committed before a stop, but with an order at the broker.
   if(!LostEvidence(t)) return;
   Check("while the order is visible the ledger refuses the release itself",!g_gov.ReleasePreSend(g_intent.intent_id,g_reason) &&
         Reservation()==STR1_RESERVATION_RESERVED,g_reason);
   int i=SimOrderIndex(t);
   sim_orders[i].active=false;
   bool released=g_gov.ReleasePreSend(g_intent.intent_id,g_reason);
   sim_orders[i].active=true;
   Check("release already in the ledger, order visible later: record kept, HALT",released && !Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_PREPARED) && g_gov.IsHaltDurable(),States());
  }
void L15_DamagedFiles(void)
  {
   g_case="L15_prepared_missing_or_malformed_records";
   ulong t=0;
   if(!LostEvidence(t)) return;
   string journal=JournalText();
   KeepUntil(LedgerFile(),"|RESERVE|"); // may leave an empty file, which is refused as well
   bool recovered=(Start() && Reconcile());
   Check("reservation record lost: no second order, journal unchanged",!recovered && SecondOrderBlocked() && JournalText()==journal,g_reason);
   if(!LostEvidence(t)) return;
   Append(LedgerFile(),"DAMAGED|RECORD");
   Check("ledger damaged: start refused, no second order",!Start() && !Reconcile() && SecondOrderBlocked(),g_reason);
   if(!LostEvidence(t)) return;
   Append(JournalFile(),"DAMAGED|RECORD");
   Check("journal damaged: start refused, reservation kept, no second order",!Start() && !Reconcile() && SecondOrderBlocked() && Reservation()==STR1_RESERVATION_RESERVED,g_reason);
   if(!LostEvidence(t)) return;
   FileMove(JournalFile(),FILE_COMMON,JournalFile()+".moved",FILE_COMMON);
   Check("journal missing: start refused, reservation kept, no second order",!Start() && !Reconcile() && SecondOrderBlocked() && Reservation()==STR1_RESERVATION_RESERVED,g_reason);
   if(!LostEvidence(t)) return;
   int h=FileOpen(JournalFile(),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON); if(h!=INVALID_HANDLE) FileClose(h);
   Check("journal empty: reservation kept, no second order",(!Start() || !Reconcile()) && SecondOrderBlocked() && Reservation()==STR1_RESERVATION_RESERVED,g_reason);
  }
void FailHaltWrites(void)
  {
   g_str1_faults.halt_kill_marker_fail=99; g_str1_faults.halt_halt_marker_fail=99; g_str1_faults.halt_ledger_fail=99;
  }
void L16_HaltNotStored(void)
  {
   g_case="L16_prepared_halt_cannot_be_stored";
   ulong t=0;
   if(!LostEvidence(t)) return;
   FailHaltWrites();
   Check("reported, nothing released, HALT active in this program",!Reconcile() && Has(g_reason,"HALT_NOT_STORED") && g_gov.IsHaltActive() &&
         !g_gov.IsHaltDurable() && Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED),States());
   Check("this program refuses a second order",SecondOrderBlocked(),g_reason);
   Check("restart while storage still fails: the HALT is gone, the second order is still refused",Start() && !g_gov.IsHaltActive() &&
         SecondOrderBlocked() && Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED),States());
   STR1_FaultReset();
   Check("restart with working storage: HALT stored",Start() && !Reconcile() && g_gov.IsHaltDurable() &&
         Is(STR1_RESERVATION_RESERVED,STR1_PENDING_PREPARED) && SecondOrderBlocked(),States());
  }

//--- two real terminals: one submits and waits at a stage, the other raises HALT ---------
void WaitAt(const int stage)
  {
   g_str1_faults.hang_stage=stage;
   STR1_FaultStage(stage);
  }
bool Exists(const string extension) { return FileIsExist("TickScalper\\FaultTest\\SharedRisk\\"+g_key+extension,FILE_COMMON); }
bool TwoTerminalStep(void)
  {
   if(!FileIsExist("str1_kill.cfg")) return false;
   int h=FileOpen("str1_kill.cfg",FILE_READ|FILE_TXT|FILE_ANSI);
   string f[];
   StringSplit(FileReadString(h),'|',f); // mode|stage|seed
   FileClose(h);
   int stage=(int)StringToInteger(f[1]);
   g_run=f[2];
   g_case=f[0]+"_"+f[1];
   if(f[0]=="PAIR_SUBMIT")
     {
      if(!NewAccount(STR1_ENTRY_STOP_LIMIT,g_run)) return true;
      Reserve();
      WaitAt(stage*100+40); // until the other terminal is running
      g_str1_faults.hang_stage=stage;
      Submit();
      Check("request "+(stage==44?"SENT":"not sent")+", HALT seen",sim_entry_requests==(stage==44?1:0) && g_gov.IsHaltActive(),States()+" halt="+g_gov.HaltSources());
     }
   if(f[0]=="PAIR_RAISE")
     {
      Identity(g_run);
      StartRival();
      WaitAt(stage*100+90); // until the first terminal is at its stage
      RaiseNow();
      Check("HALT raised from a second terminal",g_rival_ready && Exists(".kill") && Exists(".halt"),g_raise_reason);
     }
   return true;
  }

void OnStart()
  {
   g_run=(string)(long)TimeLocal();
   STR1_FaultReset();
   if(!TwoTerminalStep())
     {
      L01_FullLife();
      L02_NothingAccepted();
      L03_Ambiguous();
      L04_PartialFill();
      L05_Cancel();
      L06_FlatBeforeSeen();
      L07_HaltStopLimit();
      L08_HaltMarket();
      L09_Gate();
      L10_StoppedProgram();
      L11_MarketLife();
      L13_EvidenceLost();
      L14_SecondOrder();
      L15_DamagedFiles();
      L16_HaltNotStored();
      g_case="L12_simulation_complete";
      Check("no property was read that the simulated broker does not model",sim_unknown_property==0,(string)sim_unknown_property);
     }
   if(CheckPointer(g_gov)==POINTER_DYNAMIC) delete g_gov;
   if(CheckPointer(g_jour)==POINTER_DYNAMIC) delete g_jour;
   if(CheckPointer(g_rival)==POINTER_DYNAMIC) delete g_rival;
   // Read from the real terminal, not from the simulated broker.
   g_out+="SUMMARY | pass="+(string)g_pass+" fail="+(string)g_fail+
          " | orders_total="+(string)STR1_RealOrdersTotal()+" positions_total="+(string)STR1_RealPositionsTotal()+
          " account_login_present="+(STR1_RealLoginPresent()?"true":"false")+"\r\n";
   int h=FileOpen("STR1_Lifecycle_FaultInjectionTests.result.txt",FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h!=INVALID_HANDLE) { FileWriteString(h,g_out); FileClose(h); }
   Print("STR1 simulated-broker lifecycle tests: pass=",g_pass," fail=",g_fail);
  }
