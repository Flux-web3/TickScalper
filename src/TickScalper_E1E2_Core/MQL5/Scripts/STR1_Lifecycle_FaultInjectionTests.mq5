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
#define STR1_MARKET_ENTRY_ENABLED // the market adapter is disabled everywhere else
#include <STR1/Execution/STR1_FakeBroker.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <STR1/Execution/STR1_ChartProtection.mqh>
#include <STR1/Execution/STR1_FaultTestAccount.mqh>

string g_out="",g_run="",g_case="",g_key="";
int    g_pass=0,g_fail=0,g_accounts=0;

void Check(const string what,const bool ok,const string detail="")
  {
   if(ok) g_pass++; else g_fail++;
   string line=detail; // one result, one line: the CI runner refuses anything else
   StringReplace(line,"\r",""); StringReplace(line,"\n"," / ");
   g_out+=(ok?"PASS":"FAIL")+" | "+g_case+" | SIMULATED_BROKER: "+what+(line!=""?" | "+line:"")+"\r\n";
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
string g_chart_id="LC_CHART",g_chart_symbol="EURUSD";
ulong  g_chart_magic=880011;
double g_chart_percent=2.0;

bool Start(void) // or restart: nothing survives but the files and the broker
  {
   if(CheckPointer(g_gov)==POINTER_DYNAMIC) delete g_gov;
   if(CheckPointer(g_jour)==POINTER_DYNAMIC) delete g_jour;
   g_gov=new CSTR1AccountRiskGovernor;
   g_jour=new CSTR1PendingOrderJournal;
   bool ok=(g_gov.InitForFaultTest(g_key,g_reason) && g_jour.InitForFaultTest(g_key,g_reason));
   string r="";
   return(ok && g_gov.UseChart(g_chart_id,g_chart_symbol,g_chart_magic,g_chart_percent,r));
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
   bool cut=KeepUntil(LedgerFile(),"|SUBMITTED|");
   STR1_FaultRewitness(g_key); // the witness lost the same records
   bool ok=(sent && cut && Start() &&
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

//--- daily result: trading against cash movements ------------------------------------------
// One finished trade today with the given exit profit, then a new, different intent.
bool TradedToday(const double profit)
  {
   if(!Working()) { Check("prepare",false,Outcome()); return false; }
   ulong t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.01,1.10040);
   bool ok=Reconcile();
   SimClosePosition(t,DEAL_REASON_SL,0);
   ok=(ok && Reconcile() && Reservation()==STR1_RESERVATION_RELEASED && !g_gov.IsHaltActive());
   sim_deals[ArraySize(sim_deals)-1].profit=profit;
   NextIntent();
   if(!ok) Check("prepare",false,States());
   return ok;
  }
void NextIntent(void)
  {
   datetime now=TimeTradeServer();
   g_intent.intent_id+="N";
   g_intent.source_quote_time_msc=(long)now*1000;
   g_intent.pending_expiration=now+300;
   g_intent.created_at=now;
   g_intent.expires_at=now+60;
  }
void Cash(const int type,const double amount)
  { SimAddDeal(0,0,"",0,(ENUM_DEAL_TYPE)type,DEAL_ENTRY_IN,DEAL_REASON_CLIENT,0.0,0.0,amount); }
void Day(const string what,const bool allowed,const double net) // the test policy's daily limit is 33
  {
   bool ok=Reserve();
   Check(what+(allowed?": allowed":": refused, HALT stored"),ok==allowed && MathAbs(g_decision.daily_net_pnl-net)<0.005 &&
         g_gov.IsHaltDurable()==!allowed && Reservation()==(allowed?STR1_RESERVATION_RESERVED:-1),
         "daily="+DoubleToString(g_decision.daily_net_pnl,2)+" "+g_reason);
  }
void L17_DailyResult(void)
  {
   g_case="L17_daily_loss_and_cash_movements";
   int last=0;
   if(TradedToday(-40.0)) Day("loss above the limit",false,-40.0);
   if(TradedToday(-40.0)) { Cash(DEAL_TYPE_BALANCE,1000.0); Day("deposit after that loss",false,-40.0); }
   if(TradedToday(20.0))  { Cash(DEAL_TYPE_BALANCE,-500.0); Day("withdrawal after a profitable day",true,20.0); }
   if(TradedToday(-20.0))
     {
      Cash(DEAL_TYPE_BALANCE,500.0); Cash(DEAL_TYPE_BALANCE,-300.0); Cash(DEAL_TYPE_CREDIT,100.0); Cash(DEAL_TYPE_CREDIT,-100.0); Cash(DEAL_TYPE_BONUS,50.0);
      Day("several cash movements in both directions",true,-20.0);
     }
   int raises[]={DEAL_TYPE_BALANCE,DEAL_TYPE_CREDIT,DEAL_TYPE_BONUS,DEAL_TYPE_CORRECTION,DEAL_TYPE_CHARGE,DEAL_TYPE_COMMISSION,
                 DEAL_TYPE_COMMISSION_DAILY,DEAL_TYPE_COMMISSION_MONTHLY,DEAL_TYPE_COMMISSION_AGENT_DAILY,DEAL_TYPE_COMMISSION_AGENT_MONTHLY,
                 DEAL_TYPE_INTEREST,DEAL_DIVIDEND,DEAL_DIVIDEND_FRANKED,DEAL_TAX};
   for(int i=0;i<ArraySize(raises);i++)
      if(TradedToday(-40.0)) { Cash(raises[i],15.0); Day("rebate of 15 booked as "+EnumToString((ENUM_DEAL_TYPE)raises[i])+" does not reduce the loss",false,-40.0); }
   int costs[]={DEAL_TYPE_CHARGE,DEAL_TYPE_COMMISSION_DAILY,DEAL_TYPE_INTEREST,DEAL_TYPE_CORRECTION,DEAL_TAX,DEAL_DIVIDEND};
   for(int i=0;i<ArraySize(costs);i++)
      if(TradedToday(-20.0)) { Cash(costs[i],-14.0); Day("cost of 14 booked as "+EnumToString((ENUM_DEAL_TYPE)costs[i])+" counts",false,-34.0); }
   if(TradedToday(-30.0))
     {
      last=ArraySize(sim_deals)-1;
      sim_deals[last].commission=-2.0; sim_deals[last].swap=-1.5; sim_deals[last].fee=-0.5;
      Day("commission, swap and fee of the trade count",false,-34.0);
     }
   if(TradedToday(-30.0))
     {
      last=ArraySize(sim_deals)-1;
      sim_deals[last].commission=-1.0; sim_deals[last].swap=-1.0;
      Day("the same below the limit",true,-32.0);
     }
   if(TradedToday(-33.0))  Day("exactly at the limit",false,-33.0);
   if(TradedToday(-32.99)) Day("just below the limit",true,-32.99);
   if(TradedToday(-5.0)) { Cash(DEAL_TYPE_BALANCE,1000.0); sim_floating=-30.0; Day("open loss counts, deposit does not",false,-35.0); }
  }
void L18_DailyUnknown(void)
  {
   g_case="L18_daily_result_unknown_day_boundary_restart";
   int unknown[]={99,DEAL_TYPE_BUY_CANCELED,DEAL_TYPE_SELL_CANCELED};
   for(int i=0;i<ArraySize(unknown);i++)
      if(TradedToday(0.0))
        {
         Cash(unknown[i],0.0);
         Check("deal type "+(string)unknown[i]+": refused, HALT stored",!Reserve() && Has(g_reason,"DAILY_DEAL_TYPE_UNCLASSIFIED") && g_gov.IsHaltDurable() && Reservation()==-1,g_reason);
         Check("deal type "+(string)unknown[i]+": still refused after restart",Start() && g_gov.IsHaltActive() && !Reserve() && Reservation()==-1,g_reason);
        }
   MqlDateTime d; TimeToStruct(TimeTradeServer(),d); d.hour=0; d.min=0; d.sec=0;
   datetime midnight=StructToTime(d);
   if(TradedToday(-40.0))
     {
      for(int i=0;i<ArraySize(sim_deals);i++) sim_deals[i].time=midnight-1;
      Cash(DEAL_TYPE_BALANCE,-500.0); sim_deals[ArraySize(sim_deals)-1].time=midnight-1;
      Day("loss and withdrawal one second before server midnight belong to yesterday",true,0.0);
     }
   if(TradedToday(-40.0)) { sim_deals[ArraySize(sim_deals)-1].time=midnight; Cash(DEAL_TYPE_BALANCE,1000.0); Day("loss at server midnight belongs to today",false,-40.0); }
   if(TradedToday(-40.0)) { Cash(DEAL_TYPE_BALANCE,1000.0); Start(); Day("same answer after a restart",false,-40.0); }
   if(TradedToday(-40.0))
     {
      sim_history_fails=true;
      Check("history unavailable: refused, nothing reserved",!Reserve() && Reservation()==-1,g_reason);
      sim_history_fails=false;
      Cash(DEAL_TYPE_BALANCE,1000.0); sim_deal_read_fails=true;
      Check("an entry cannot be read: refused, nothing reserved",!Reserve() && Has(g_reason,"DEAL_READ_FAILED") && Reservation()==-1,g_reason);
      sim_deal_read_fails=false;
      Day("history back",false,-40.0);
     }
   if(TradedToday(-40.0))
     {
      int last=ArraySize(sim_deals)-1;
      SimDeal late=sim_deals[last]; ArrayResize(sim_deals,last);
      Check("LIMIT: a loss the terminal does not show yet cannot be counted",Reserve() && MathAbs(g_decision.daily_net_pnl)<0.005,g_reason);
      ArrayResize(sim_deals,last+1); sim_deals[last]=late;
      g_gov.ReleasePreSend(g_intent.intent_id,g_reason);
      NextIntent();
      Day2("it counts as soon as it is shown");
     }
   // The check after a fill uses the same calculation.
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   ulong t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.01,1.10040);
   sim_floating=-40.0; Cash(DEAL_TYPE_BALANCE,1000.0);
   Check("after a fill: open loss above the limit raises HALT in spite of a deposit",!Reconcile() && g_gov.IsHaltDurable() && Reservation()==STR1_RESERVATION_UNKNOWN,States());
  }
void Day2(const string what)
  { Check(what,!Reserve() && MathAbs(g_decision.daily_net_pnl+40.0)<0.005 && g_gov.IsHaltDurable() && Reservation()==-1,g_reason); }

//--- an ended order whose executed volume is not explained --------------------------------
// 0.004 of 0.010 was executed, but neither the deal nor the position is shown.
bool HiddenFill(const ENUM_ORDER_STATE end,ulong &t,SimDeal &hidden)
  {
   if(!Working()) { Check("prepare",false,Outcome()); return false; }
   t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.004,1.10040);
   hidden=sim_deals[0];
   ArrayResize(sim_deals,0); sim_position_hidden=true;
   if(end!=ORDER_STATE_PLACED) SimEndOrder(t,end);
   return true;
  }
bool Kept(void) { return(Is(STR1_RESERVATION_UNKNOWN,STR1_PENDING_UNKNOWN_HALTED) && g_gov.IsHaltActive()); }
// A second, different order after an uncertain end: nothing may be sent.
bool SecondIntentBlocked(void)
  {
   STR1_TradeIntent first=g_intent;
   STR1_RiskDecision approved=g_decision;
   NextIntent();
   bool sent=(Reserve() && Submit());
   g_intent=first; g_decision=approved;
   return(!sent && sim_entry_requests==1);
  }
void L19_UnfilledVolume(void)
  {
   g_case="L19_ended_order_with_unexplained_volume";
   ulong t=0; SimDeal deal;
   ENUM_ORDER_STATE ends[]={ORDER_STATE_CANCELED,ORDER_STATE_EXPIRED,ORDER_STATE_REJECTED};
   for(int i=0;i<ArraySize(ends);i++)
      if(HiddenFill(ends[i],t,deal))
         Check(EnumToString(ends[i])+", 0.006 of 0.010 left, no deal shown: reservation kept, HALT stored",
               !Reconcile() && Kept() && g_gov.IsHaltDurable(),States());
   if(!HiddenFill(ORDER_STATE_CANCELED,t,deal)) return;
   Reconcile();
   Check("a second order is refused",SecondIntentBlocked(),g_reason);
   bool same=true;
   for(int i=0;i<4;i++) same=(Start() && !Reconcile() && same && Kept());
   Check("four restarts and reconciliations change nothing",same,States());
   Check("the ledger refuses the release by itself",!g_gov.ReleasePendingNoFill(g_intent,g_decision,t,g_reason) && Has(g_reason,"EXECUTED_VOLUME_NOT_EXCLUDED") && Reservation()==STR1_RESERVATION_UNKNOWN,g_reason);
   ArrayResize(sim_deals,1); sim_deals[0]=deal;
   Check("deal shown later, position not yet: reservation kept",!Reconcile() && Reservation()==STR1_RESERVATION_UNKNOWN && g_gov.IsHaltActive(),States());
   sim_position_hidden=false;
   Check("position shown later: protected with its reservation, HALT stays",Reconcile() && Is(STR1_RESERVATION_VISIBLE,STR1_PENDING_PROTECTED) && g_gov.IsHaltActive(),States());
   // Restart while a cancellation is under way.
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   t=g_report.order_ticket;
   Cancel();
   sim_orders[SimOrderIndex(t)].current=0.006;
   Check("filled in part while being cancelled, restart: reservation kept, HALT",Start() && !Reconcile() && Kept() && SecondIntentBlocked(),States());
   // The broker shows an amount that cannot be right.
   double odd[]={0.0,0.02,-0.01};
   for(int i=0;i<ArraySize(odd);i++)
     {
      if(!Working()) { Check("prepare",false,Outcome()); return; }
      t=g_report.order_ticket;
      SimEndOrder(t,ORDER_STATE_CANCELED); sim_orders[SimOrderIndex(t)].current=odd[i];
      Check("cancelled with "+DoubleToString(odd[i],3)+" left and no deal: reservation kept, HALT",!Reconcile() && Kept(),States());
     }
   // One of two deals is shown, and that part is already closed.
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.004,1.10040); SimClosePosition(t,DEAL_REASON_SL,0);
   sim_orders[SimOrderIndex(t)].current=0.003; SimEndOrder(t,ORDER_STATE_CANCELED);
   Check("0.003 left but only 0.004 shown as executed: nothing released, HALT",!Reconcile() && Kept(),States());
   // Still active, part of it executed, deal not shown.
   if(HiddenFill(ORDER_STATE_PLACED,t,deal))
     {
      sim_volume_step=0.01; // must not hide a difference smaller than one step
      Check("still active with 0.006 left, no deal shown: reservation kept, HALT",!Reconcile() && Reservation()==STR1_RESERVATION_UNKNOWN && g_gov.IsHaltActive(),States());
     }
   // Completely filled, deal and position delayed.
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.01,1.10040);
   deal=sim_deals[0]; ArrayResize(sim_deals,0); sim_position_hidden=true;
   Check("filled, deal not shown: reservation kept, HALT",!Reconcile() && Reservation()==STR1_RESERVATION_UNKNOWN && g_gov.IsHaltActive(),States());
   ArrayResize(sim_deals,1); sim_deals[0]=deal; sim_position_hidden=false;
   Check("both shown later: protected, HALT stays",Reconcile() && Is(STR1_RESERVATION_VISIBLE,STR1_PENDING_PROTECTED) && g_gov.IsHaltActive(),States());
   // The HALT cannot be stored.
   if(!HiddenFill(ORDER_STATE_CANCELED,t,deal)) return;
   FailHaltWrites();
   Reconcile();
   bool here=Kept();
   Check("HALT cannot be stored: after a restart the kept reservation still blocks a second order",here && Start() && !g_gov.IsHaltActive() && SecondIntentBlocked() && Reservation()==STR1_RESERVATION_UNKNOWN,States());
   STR1_FaultReset();
   // Control: a complete cancellation is still released, once.
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   SimEndOrder(g_report.order_ticket,ORDER_STATE_CANCELED);
   Check("nothing executed: released, no HALT",Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CANCELLED_NO_FILL) && !g_gov.IsHaltActive(),States());
   string ledger=FileText(LedgerFile()),journal=JournalText();
   Check("repeated after a restart: no second release",Start() && Reconcile() && Reconcile() && FileText(LedgerFile())==ledger && JournalText()==journal,States());
  }
string FileText(const string path)
  {
   string text="";
   int h=FileOpen(path,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return "MISSING";
   while(!FileIsEnding(h)) text+=FileReadString(h)+"\n";
   FileClose(h);
   return text;
  }

//--- how long a pending order may live -------------------------------------------------------
void L20_Expiry(void)
  {
   g_case="L20_pending_order_lifetime";
   int seconds[]={310,3600,30*86400};
   for(int i=0;i<ArraySize(seconds);i++)
      if(NewAccount())
        {
         g_intent.pending_expiration=g_intent.created_at+seconds[i];
         bool ok=(Reserve() && Submit());
         Check("lifetime of "+(string)seconds[i]+" s: refused before a reservation",!ok && Has(g_reason,"PENDING_LIFETIME") && Reservation()==-1 && sim_entry_requests==0,g_reason);
        }
   datetime wrong[2]; wrong[0]=0; wrong[1]=TimeTradeServer()-1;
   for(int i=0;i<2;i++)
      if(NewAccount())
        {
         g_intent.pending_expiration=wrong[i];
         Check((i==0?"missing":"past")+" expiry: refused before a reservation",!Reserve() && Reservation()==-1 && !Submit() && sim_entry_requests==0,g_reason);
        }
   if(NewAccount())
     {
      Reserve(); g_intent.pending_expiration+=86400;
      Check("lifetime changed after approval: nothing sent",!Submit() && sim_entry_requests==0,g_reason);
     }
   if(NewAccount() && Reserve() && Submit())
     {
      ulong t=g_report.order_ticket;
      sim_orders[SimOrderIndex(t)].expiration=0;
      Check("broker shows no expiry: HALT, reservation kept",!Reconcile() && g_gov.IsHaltActive() && Reservation()==STR1_RESERVATION_UNKNOWN,States());
     }
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   g_str1_faults.clock_offset_seconds=330;
   Check("30 s past its expiry: broker given time, no HALT",Reconcile() && !g_gov.IsHaltActive(),States());
   g_str1_faults.clock_offset_seconds=400;
   Check("100 s past its expiry and still active: HALT stored, reservation kept",!Reconcile() && g_gov.IsHaltDurable() && Reservation()==STR1_RESERVATION_SUBMITTED,States());
   Check("same after a restart, nothing sent by reconciliation",Start() && !Reconcile() && g_gov.IsHaltActive() && sim_cancel_requests==0 && sim_entry_requests==1,States());
   Check("the operator can still cancel it",Cancel() && sim_cancel_requests==1,Outcome());
   Check("then it is released, HALT stays",Reconcile() && Reservation()==STR1_RESERVATION_RELEASED && g_gov.IsHaltActive(),States());
  }

//--- lost records and a lost HALT: what is caught and what is not -----------------------------
void EmptyFile(const string path)
  { int h=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON); if(h!=INVALID_HANDLE) FileClose(h); }
bool Ready(void) { string r=""; return g_pending.PersistenceReadyForSubmission("",g_gov,g_jour,r); }
void L21_LostRecords(void)
  {
   g_case="L21_both_records_lost";
   if(TradedToday(-1.0))
     {
      FileMove(LedgerFile(),FILE_COMMON,LedgerFile()+".moved",FILE_COMMON);
      FileMove(JournalFile(),FILE_COMMON,JournalFile()+".moved",FILE_COMMON);
      Check("both deleted: start refused, nothing recreated",!Start() && !FileIsExist(LedgerFile(),FILE_COMMON) && !FileIsExist(JournalFile(),FILE_COMMON) && !Reserve(),g_reason);
     }
   if(TradedToday(-1.0))
     {
      EmptyFile(LedgerFile()); EmptyFile(JournalFile());
      Check("both emptied, broker shows trades: start refused",!Start() && !Reserve(),g_reason);
      sim_history_fails=true;
      Check("both emptied, history unavailable: start refused",!Start() && !Reserve(),g_reason);
      sim_history_fails=false;
      ArrayResize(sim_orders,0); ArrayResize(sim_deals,0);
      Check("both emptied and the terminal shows no history: refused, HALT stored",!(Start() && Ready()) && !Reserve() && g_gov.IsHaltActive() && Exists(".kill"),g_reason);
     }
   // Both files put back to an earlier, consistent state.
   if(!TradedToday(-1.0)) return;
   FileCopy(LedgerFile(),FILE_COMMON,LedgerFile()+".old",FILE_COMMON|FILE_REWRITE);
   FileCopy(JournalFile(),FILE_COMMON,JournalFile()+".old",FILE_COMMON|FILE_REWRITE);
   bool sent=(Reserve() && Submit());
   ulong t=g_report.order_ticket;
   FileCopy(LedgerFile()+".old",FILE_COMMON,LedgerFile(),FILE_COMMON|FILE_REWRITE);
   FileCopy(JournalFile()+".old",FILE_COMMON,JournalFile(),FILE_COMMON|FILE_REWRITE);
   NextIntent();
   Check("older copies restored, unknown order active: refused",sent && Start() && !Reserve() && sim_entry_requests==2,g_reason);
   SimEndOrder(t,ORDER_STATE_CANCELED);
   Check("older copies restored, the unknown order has ended: refused, HALT stored",Start() && !Ready() && !Reserve() && g_gov.IsHaltDurable() && sim_entry_requests==2,g_gov.HaltSources());
   // One file at a time, each with nothing else wrong.
   for(int i=0;i<2;i++)
     {
      if(!NewAccount() || !Reserve() || !Submit()) { Check("prepare",false,Outcome()); return; }
      string path=(i==0?LedgerFile():JournalFile());
      FileCopy(path,FILE_COMMON,path+".old",FILE_COMMON|FILE_REWRITE);
      Reconcile(); Cancel(); Reconcile();
      FileCopy(path+".old",FILE_COMMON,path,FILE_COMMON|FILE_REWRITE);
      bool started=Start();
      int done=0,open=0;
      g_pending.ReconcileAll(g_policy,g_gov,g_jour,done,open,g_reason);
      Check(string(i==0?"ledger":"journal")+" alone put back to an older copy: HALT stored, no new order",started && g_gov.IsHaltDurable() && !Ready(),g_gov.HaltSources());
     }
   // The witness itself.
   if(!NewAccount()) return;
   Check("control: a new account is ready",Ready() && Has(g_gov.RunStatus(),"NEW_ORDER_POSSIBLE"),g_gov.RunStatus());
   STR1_SetupPaths p; STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
   for(int i=0;i<4;i++)
     {
      if(!NewAccount()) return;
      STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
      string now[4]; now[0]=p.witness_ledger; now[1]=p.witness_journal; now[2]=p.witness_run; now[3]=p.witness_charts;
      FileDelete(now[i]);
      bool order=(Start() && Reserve() && Submit());
      Check("witness "+(string)i+" missing, as in another terminal: nothing sent, no HALT",!order && sim_entry_requests==0 && !g_gov.IsHaltActive(),g_reason);
      if(!NewAccount()) return;
      STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
      now[0]=p.witness_ledger; now[1]=p.witness_journal; now[2]=p.witness_run; now[3]=p.witness_charts;
      int h=FileOpen(now[i],FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI); FileSeek(h,0,SEEK_END); FileWriteString(h,"STR1WIT1|2"); FileClose(h);
      order=(Start() && Reserve() && Submit());
      Check("witness "+(string)i+" incomplete: nothing sent",!order && sim_entry_requests==0,g_reason);
     }
   if(!NewAccount()) return;
   g_str1_faults.witness_write_fail=1;
   Check("one witness write fails: nothing is sent on unproven records",!(Reserve() && Submit()) && sim_entry_requests==0,g_reason);
   if(!Working()) { Check("prepare",false,Outcome()); return; }
   g_str1_faults.witness_write_fail=1;
   Cancel(); Reconcile(); Reconcile();
   Check("a witness that is one record behind catches up, no HALT",Start() && Reconcile() && !g_gov.IsHaltActive() && Reservation()==STR1_RESERVATION_RELEASED,States());
   // What cannot be seen: every file, both witness folders included, put back.
   if(!NewAccount()) return;
   Reserve(); Submit(); SimEndOrder(g_report.order_ticket,ORDER_STATE_CANCELED);
   STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
   EmptyFile(p.ledger); EmptyFile(p.journal); FileDelete(p.run,FILE_COMMON); FileDelete(p.charts,FILE_COMMON);
   string all[4]; all[0]=p.witness_ledger; all[1]=p.witness_journal; all[2]=p.witness_run; all[3]=p.witness_charts;
   for(int i=0;i<4;i++) { FileDelete(all[i]); CSTR1Witness fresh; fresh.SetPath(all[i]); fresh.Create(); }
   Check("everything put back, broker history shows the order: refused",!(Start() && Ready()),g_reason);
   ArrayResize(sim_orders,0); ArrayResize(sim_deals,0);
   Check("LIMIT: everything put back and no broker history: looks like a new account",Start() && Ready(),g_reason);
  }
void L22_LostHalt(void)
  {
   g_case="L22_daily_loss_halt_not_stored";
   if(!TradedToday(-40.0)) return;
   Cash(DEAL_TYPE_BALANCE,1000.0);
   FailHaltWrites();
   Check("refused, HALT active only in this program",!Reserve() && g_gov.IsHaltActive() && !g_gov.IsHaltDurable(),g_reason);
   Check("restart the same day: the HALT is gone, the loss is counted again and refused",Start() && !g_gov.IsHaltActive() && !Reserve() && Reservation()==-1,g_reason);
   STR1_FaultReset();
   for(int i=0;i<ArraySize(sim_deals);i++) sim_deals[i].time-=86400;
   Check("restart the next day: no order, the account is retired",Start() && !Reserve() && Has(g_reason,"ACCOUNT_RETIRED") && Reservation()==-1,g_reason);
   // The same, and the run register cannot be written either.
   if(!TradedToday(-40.0)) return;
   FailHaltWrites(); g_str1_faults.register_append_fail=99;
   Reserve();
   STR1_FaultReset();
   for(int i=0;i<ArraySize(sim_deals);i++) sim_deals[i].time-=86400;
   Check("nothing at all could be stored: the open run still refuses every restart",Start() && !g_gov.IsHaltActive() && !Reserve() && Has(g_reason,"ALREADY_HAD_ITS_RUN"),g_reason);
  }

//--- one account, one run ------------------------------------------------------------------
STR1_SetupPaths Paths(void) { STR1_SetupPaths p; STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p); return p; }
void L23_OneRun(void)
  {
   g_case="L23_one_account_one_run";
   if(!NewAccount()) return;
   StartRival(); string r=""; g_rival.UseChart(g_chart_id,g_chart_symbol,g_chart_magic,g_chart_percent,r);
   Check("first order of the run",Reserve() && Submit());
   STR1_TradeIntent first=g_intent; STR1_RiskDecision d;
   SimEndOrder(g_report.order_ticket,ORDER_STATE_CANCELED); Reconcile();
   NextIntent();
   Check("a second program that was already running: refused",!g_rival.EvaluateAndReserve(g_intent,g_policy,d,r) && Has(r,"RUN_USED"),r);
   Check("the program that owns the run may continue",Reserve() && g_gov.ReleasePreSend(g_intent.intent_id,g_reason));
   NextIntent();
   Check("after a restart, flat and without HALT: refused, nothing reserved",Start() && !g_gov.IsHaltActive() && !Reserve() && Has(g_reason,"RUN_USED") && Reservation()==-1 && sim_entry_requests==1,g_reason);
   Check("the status says so",Has(g_gov.RunStatus(),"NO_NEW_ORDER"),g_gov.RunStatus());
   // MT5 keeps the program in memory when only the chart period changes.
   if(!NewAccount() || !Reserve()) return;
   g_gov.InitForFaultTest(g_key,g_reason); g_gov.UseChart(g_chart_id,g_chart_symbol,g_chart_magic,g_chart_percent,r);
   Check("started again without leaving memory: the reserved order is not sent",!Submit() && sim_entry_requests==0 && Reservation()==STR1_RESERVATION_RESERVED,Outcome());
   Check("its reservation stays, the next start is refused too",Start() && Reservation()==STR1_RESERVATION_RESERVED && !Ready() && SecondOrderRefused(),States());
   // Refused before anything was reserved: the run was not used.
   if(!NewAccount()) return;
   g_intent.max_spread_points=1;
   Check("order refused for its spread",!Reserve() && Has(g_reason,"SPREAD"),g_reason);
   g_intent.max_spread_points=30;
   Check("a later start may still use the account",Start() && Reserve() && Submit() && sim_entry_requests==1,Outcome());
   // The register itself.
   if(!NewAccount()) return;
   g_str1_faults.register_append_fail=1;
   Check("the run cannot be recorded: nothing reserved",!Reserve() && Has(g_reason,"RUN_NOT_RECORDED") && Reservation()==-1,g_reason);
   if(!NewAccount()) return;
   g_str1_faults.register_short_write=1;
   Check("half a record: nothing reserved, also after a restart",!Reserve() && Reservation()==-1 && Start() && !Reserve() && Reservation()==-1,g_reason);
   for(int i=0;i<4;i++)
     {
      if(!NewAccount()) return;
      string path=Paths().run;
      g_intent.max_spread_points=1; Reserve(); g_intent.max_spread_points=30; // OPEN, UNUSED
      FileCopy(path,FILE_COMMON,path+".old",FILE_COMMON|FILE_REWRITE);
      Reserve(); Submit(); SimEndOrder(g_report.order_ticket,ORDER_STATE_CANCELED); Reconcile();
      NextIntent();
      if(i==0) FileDelete(path,FILE_COMMON);
      if(i==1) EmptyFile(path);
      if(i==2) FileCopy(path+".old",FILE_COMMON,path,FILE_COMMON|FILE_REWRITE);
      if(i==3) { int h=FileOpen(path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON); FileSeek(h,30,SEEK_SET); FileWriteString(h,"X"); FileClose(h); }
      string how[]={"deleted","emptied","put back to before the order","changed"};
      Check("run register "+how[i]+": refused",Start() && !Reserve() && Reservation()==-1 && sim_entry_requests==1,g_reason);
     }
  }
bool SecondOrderRefused(void)
  {
   STR1_TradeIntent first=g_intent; STR1_RiskDecision d=g_decision;
   NextIntent();
   bool sent=(Reserve() && Submit());
   g_intent=first; g_decision=d;
   return !sent;
  }

//--- the owner's percentage per trade -------------------------------------------------------
bool Chart(const string id,const string symbol,const ulong magic,const double percent)
  { string r=""; return g_gov.UseChart(id,symbol,magic,percent,r); }
double StartEquity(void)
  {
   string s=g_gov.ChartStatus();
   int at=StringFind(s,"start_equity=");
   return(at<0?-1.0:StringToDouble(StringSubstr(s,at+13)));
  }
void L24_TradeRisk(void)
  {
   g_case="L24_risk_per_trade_of_the_chart";
   double wrong[]={0.0,-1.0,-20.0,MathSqrt(-1.0)};
   if(!NewAccount()) return;
   for(int i=0;i<4;i++)
      Check("percentage "+DoubleToString(wrong[i],2)+" is refused, and so is every order",!Chart(g_chart_id,"EURUSD",880011,wrong[i]) && !Reserve() && Has(g_reason,"CHART_RISK_SETTINGS"),g_reason);
   sim_equity=1000.0;
   Chart(g_chart_id,"EURUSD",880011,0.1); // 1.00
   Check("0.1% of 1000: volume reduced until the planned loss is at most 1.00",Reserve() && g_decision.reserved_risk<=1.0 && g_decision.reserved_risk>0.8 && g_decision.approved_volume<0.01,DoubleToString(g_decision.reserved_risk,4)+" lots="+DoubleToString(g_decision.approved_volume,3));
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   sim_equity=5000.0;
   Chart(g_chart_id,"EURUSD",880011,0.001); // 0.01
   Check("smaller than the smallest volume: refused",!Reserve() && Reservation()==-1,g_reason);
   NextIntent();
   Chart(g_chart_id,"EURUSD",880011,2.0);
   Check("edited to 2%: allowed, starting equity unchanged by input or equity",Reserve() && g_decision.approved_volume==0.01 && StartEquity()==1000.0,g_gov.ChartStatus());
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   Chart("OTHER_NAME","EURUSD",880011,2.0);
   Check("another name for the same chart: refused, starting equity kept",!Reserve() && Has(g_reason,"NOT_RESET") && StartEquity()==1000.0,g_reason);
   Chart(g_chart_id,"EURUSD",880012,2.0);
   g_intent.magic_number=880012;
   Check("the same name with another magic number: refused",!Reserve() && Has(g_reason,"NOT_RESET"),g_reason);
   g_intent.magic_number=880011;
   Check("settings for another magic number than the order: refused",!Reserve() && Has(g_reason,"NOT_FOR_THIS_ORDER"),g_reason);
   Chart(g_chart_id,"EURUSD",880011,2.0);
   // The policy's own limit of 11 stays in force next to the percentage.
   if(!NewAccount()) return;
   Chart(g_chart_id,"EURUSD",880011,20.0);
   g_policy.max_trade_risk_currency=11.0; g_intent.max_risk_account_currency=1.0;
   Check("a higher percentage does not lift the currency limits",Reserve() && g_decision.reserved_risk<=1.0,DoubleToString(g_decision.reserved_risk,4));
   // Close to the cap, a planned loss may not cross it.
   if(!TradedToday(-1.0)) return;
   sim_deals[ArraySize(sim_deals)-1].profit=-1999.5;
   for(int i=0;i<ArraySize(sim_deals);i++) sim_deals[i].time-=86400;
   Check("0.50 left before the cap: the volume fits into it",Reserve() && g_decision.reserved_risk<=0.5 && g_decision.reserved_risk>0.0,DoubleToString(g_decision.reserved_risk,4)+" "+g_reason);
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   Chart(g_chart_id,"EURUSD",880011,50.0);
   Check("50% entered with 0.50 left: accepted, but the loss so far still counts",Reserve() && g_decision.reserved_risk<=0.5 && StartEquity()==10000.0,DoubleToString(g_decision.reserved_risk,4)+" "+g_gov.ChartStatus());
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   g_chart_percent=50.0; Start(); sim_equity=99999.0;
   Check("the same after a restart with changed inputs: no order, same starting equity",!Reserve() && StartEquity()==10000.0,g_reason+" "+g_gov.ChartStatus());
   Chart("OTHER_NAME","EURUSD",880012,2.0); g_intent.magic_number=880012;
   Check("nor with a new name and magic number: no second start",!Reserve() && Has(g_gov.ChartStatus(),"charts=1"),g_reason);
   g_chart_percent=2.0;
   // Above the default and above the cap: the input is taken as entered.
   if(!NewAccount()) return;
   sim_equity=1000.0;
   Chart(g_chart_id,"EURUSD",880011,0.05); Reserve(); double low=g_decision.reserved_risk;
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   Check("20.01% and 100% are accepted as inputs",Chart(g_chart_id,"EURUSD",880011,20.01) && Chart(g_chart_id,"EURUSD",880011,100.0));
   Check("and allow more than a small percentage did",Reserve() && g_decision.reserved_risk>low,DoubleToString(low,4)+" "+DoubleToString(g_decision.reserved_risk,4));
   // The register cannot be used.
   if(!NewAccount()) return;
   g_str1_faults.register_append_fail=0; g_str1_faults.register_short_write=0;
   Reserve(); g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   FileDelete(Paths().charts,FILE_COMMON);
   Check("chart register deleted: refused, no new starting equity",!Reserve() && Has(g_reason,"MISSING") && !FileIsExist(Paths().charts,FILE_COMMON),g_reason);
  }

//--- the 20% cap ----------------------------------------------------------------------------
CSTR1ChartProtection g_guard;
int    g_sent=0;
string g_detail="";
int Guard(const bool may_close=true) { return g_guard.Run(g_gov,may_close,50,g_sent,g_detail); }
bool Position(ulong &t) // an own, protected position; starting equity 1000, cap 200
  {
   if(!NewAccount()) return false;
   sim_equity=1000.0;
   bool ok=(Reserve() && Submit());
   t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.01,1.10040);
   ok=(ok && Reconcile() && Reservation()==STR1_RESERVATION_VISIBLE);
   if(!ok) Check("prepare",false,States());
   return ok;
  }
void L25_LossCap(void)
  {
   g_case="L25_loss_cap_of_the_chart";
   ulong t=0;
   if(!NewAccount()) return;
   Check("no chart registered: nothing to guard",Guard()==STR1_CAP_NONE && g_sent==0,g_detail);
   if(!Position(t)) return;
   Check("no loss",Guard()==STR1_CAP_BELOW,g_detail);
   sim_floating=-199.99;
   Check("one cent before the cap: nothing happens",Guard()==STR1_CAP_BELOW && g_sent==0 && !g_gov.IsHaltActive(),g_detail);
   sim_floating=-200.0;
   Check("exactly 20%: position closed by one request, HALT stored",Guard()==STR1_CAP_REACHED && sim_close_requests==1 && ArraySize(sim_positions)==0 && g_gov.IsHaltDurable(),g_detail);
   sim_floating=0.0;
   Check("the close is recognised, the reservation released, HALT stays",Reconcile() && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED) && g_gov.IsHaltActive(),States());
   Check("no further request",Guard()==STR1_CAP_REACHED && Start() && Guard()==STR1_CAP_REACHED && sim_close_requests==1 && sim_entry_requests==1,g_detail);
   g_gov.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",g_reason);
   NextIntent();
   Check("HALT cleared by the operator: the chart stays capped, no order",Guard()==STR1_CAP_REACHED && !Reserve() && Has(g_gov.ChartStatus(),"CAPPED"),g_gov.ChartStatus()+" "+g_reason);
   // What counts.
   if(!Position(t)) return;
   sim_deals[0].commission=-3.0; sim_position_swap=-2.0; sim_floating=-195.0;
   Check("commission, swap and open loss add up to the cap",Guard()==STR1_CAP_REACHED && sim_close_requests==1,g_detail);
   if(!Position(t)) return;
   Cash(DEAL_TYPE_BALANCE,5000.0); Cash(DEAL_TYPE_CHARGE,-50.0); sim_floating=-150.0;
   Check("a deposit does not hide a loss, a charge counts",Guard()==STR1_CAP_REACHED && sim_close_requests==1,g_detail);
   if(!Position(t)) return;
   sim_deals[0].commission=-200.0; sim_floating=500.0;
   Check("an open profit does not offset a loss",Guard()==STR1_CAP_REACHED,g_detail);
   // Who may close.
   if(!Position(t)) return;
   sim_floating=-300.0;
   Check("a start without permission to close: HALT, nothing sent",Guard(false)==STR1_CAP_REACHED && sim_close_requests==0 && g_gov.IsHaltDurable() && Has(g_detail,"close them by hand"),g_detail);
   Check("after a restart the armed protection closes it",Start() && Guard()==STR1_CAP_REACHED && sim_close_requests==1 && ArraySize(sim_positions)==0,g_detail);
   if(!Position(t)) return;
   sim_floating=-300.0; sim_trade_mode=ACCOUNT_TRADE_MODE_REAL;
   Check("not a DEMO account: nothing is sent",Guard()==STR1_CAP_REACHED && g_sent==0 && sim_close_requests==0,g_detail);
  }
void Later(const int seconds) { g_str1_faults.clock_offset_seconds+=seconds; }
// After a used-up closing request: nothing is sent again, HALT and reservation
// stay, no entry, and the operator sees it, also after a restart.
void Unsettled(const string what,const string note)
  {
   Later(1000);
   Guard(); bool here=Has(g_detail,note);
   Start(); Guard(); bool later=Has(g_detail,note);
   Guard(false); bool unarmed=Has(g_detail,note);
   Check(what+": one request only, also after 1000 s and a restart",sim_close_requests==1 && ArraySize(sim_positions)==1,g_detail);
   Check(what+": shown here, after a restart and without permission to close",here && later && unarmed,g_detail);
   Reconcile(); string r=""; STR1_ConsistencyReport pair;
   Check(what+": reservation kept, stored HALT kept, records consistent",Reservation()!=STR1_RESERVATION_RELEASED && Reservation()>=0 && g_gov.IsHaltDurable() && g_pending.CheckPersistenceConsistency("",g_gov,g_jour,pair)==STR1_PAIR_CONSISTENT,States()+" "+pair.detail);
   bool cleared=g_gov.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",r);
   STR1_TradeIntent first=g_intent; NextIntent();
   bool entry=Reserve();
   g_intent=first;
   Check(what+": HALT cannot be cleared, no new order",!cleared && !entry && sim_entry_requests==1,r+" "+g_reason);
  }
//--- owner reconciliation: what the person does, step by step
STR1_CloseEvidence g_evidence;
string g_outcome="";
const string WHY="I closed it by hand in the terminal";
bool Review(const ulong position)
  {
   STR1_CloseEvidence none; g_evidence=none;
   STR1_PendingOrderRecord record;
   return g_pending.ReviewOwnerClose(g_intent.intent_id,position,g_gov,g_jour,record,g_evidence,g_reason);
  }
bool Complete(const ulong position,const string hash,const string why="I closed it by hand in the terminal")
  { return g_pending.CompleteOwnerClose(g_intent.intent_id,position,hash,why,g_gov,g_jour,g_outcome,g_reason); }
int Times(const string text,const string part)
  {
   int n=0;
   for(int at=StringFind(text,part);at>=0;at=StringFind(text,part,at+1)) n++;
   return n;
  }
int Recorded(const string what) { return Times(FileText(Paths().charts),"|"+what+"|"); }
// Reservation still held, HALT on disk, nothing of it released in the ledger.
bool StillHeld(void)
  {
   int state=Reservation();
   return(state>=0 && state!=STR1_RESERVATION_RELEASED && g_gov.IsHaltDurable() && Times(FileText(LedgerFile()),"|RELEASE|")==0);
  }
bool ReconcileEverything(void) { int a=0,b=0; return g_pending.ReconcileAll(g_policy,g_gov,g_jour,a,b,g_reason); }
bool EntryRefused(void)
  {
   STR1_TradeIntent first=g_intent; int before=sim_entry_requests; NextIntent();
   bool refused=!Reserve();
   g_intent=first;
   return(refused && sim_entry_requests==before);
  }
// How the position ends afterwards. A manual close is no proof the automatic
// recovery accepts; the owner has to reconcile it. The server's stop loss is.
void Ends(const string what,const ulong t,const bool by_hand)
  {
   if(SimPositionIndex(t)<0) { Check(what+": the position is still there to be closed",false); return; }
   SimClosePosition(t,(by_hand?DEAL_REASON_CLIENT:DEAL_REASON_SL),0); sim_floating=0.0; sim_answer=SIM_ACCEPT;
   bool ok=Reconcile();
   Guard();
   bool rest=(g_gov.IsHaltDurable() && Has(g_gov.ChartStatus(),"CAPPED") && !Has(g_detail,"BY_HAND") && sim_close_requests==1);
   if(!by_hand)
     { Check(what+": closed by its stop loss: released, HALT and cap stay, note gone",ok && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED) && rest,States()+" "+g_detail); return; }
   Reconcile(); Start(); Reconcile();
   string r=""; bool cleared=g_gov.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",r);
   Check(what+": closed by hand: note gone, reservation and HALT stay",rest && !cleared && Reservation()>=0 && Reservation()!=STR1_RESERVATION_RELEASED && g_gov.IsHaltDurable() && Has(r,"ACTIVE_RESERVATIONS"),States()+" "+r);
   Later(100);
   Check(what+": the owner reconciles it: released, HALT and cap stay",Review(t) && Complete(t,g_evidence.hash) && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED) && g_gov.IsHaltDurable() && Has(g_gov.ChartStatus(),"CAPPED") && sim_close_requests==1,g_outcome+" "+g_reason);
  }
void L26_CapAnswers(void)
  {
   g_case="L26_answers_to_the_closing_request";
   ulong t=0;
   if(!Position(t)) return;
   sim_floating=-250.0; sim_answer=SIM_REJECT; // retcode NO_MONEY: not a known refusal of a close
   Guard();
   Unsettled("unexpected answer","UNCERTAIN_NOT_REPEATED_CLOSE_BY_HAND");
   if(!Position(t)) return;
   sim_floating=-250.0; sim_answer=SIM_TIMEOUT_NOT_DONE;
   Guard(); sim_answer=SIM_ACCEPT;
   Unsettled("no answer","UNCERTAIN_NOT_REPEATED_CLOSE_BY_HAND");
   Check("no answer: not shown as refused",!Has(g_detail,"CLOSE_REFUSED") && !Has(g_detail,"retcode="),g_detail);
   Ends("no answer",t,true);
   if(!Position(t)) return;
   sim_floating=-250.0; sim_answer=SIM_TIMEOUT_DONE;
   Guard(); sim_floating=0.0; sim_history_fails=true;
   Reconcile();
   Check("no answer, position gone, history unavailable: reservation and HALT kept",Reservation()!=STR1_RESERVATION_RELEASED && Reservation()>=0 && g_gov.IsHaltDurable(),States());
   sim_history_fails=false;
   Check("history back: the close is found and released, HALT stays",Reconcile() && Reservation()==STR1_RESERVATION_RELEASED && sim_close_requests==1 && g_gov.IsHaltDurable(),States());
   // Refused.
   if(!Position(t)) return;
   sim_floating=-250.0; sim_answer=SIM_REJECT; sim_reject_code=TRADE_RETCODE_REQUOTE;
   Guard(); sim_answer=SIM_ACCEPT;
   Unsettled("refused","CLOSE_REFUSED_NOT_REPEATED_CLOSE_BY_HAND");
   Check("refused: the server's answer is still known, not mixed up with no answer",Has(g_detail,"retcode="+(string)TRADE_RETCODE_REQUOTE) && !Has(g_detail,"UNCERTAIN"),g_detail);
   Ends("refused",t,true);
   if(!Position(t)) return;
   sim_floating=-250.0; sim_answer=SIM_REJECT;
   Guard(); sim_answer=SIM_ACCEPT;
   Ends("refused, second case",t,false);
   // Closed in part.
   if(!Position(t)) return;
   sim_floating=-250.0; sim_partial_close=true;
   Guard();
   Unsettled("closed in part","CLOSE_NOT_COMPLETE_NOT_REPEATED_CLOSE_BY_HAND");
   Ends("closed in part",t,false);
   // Never sent: nothing is repeated by trying again.
   if(!Position(t)) return;
   sim_floating=-250.0;
   ulong ticket=0,magic=0;
   Guard(false);
   Check("prepare: a request that never left the program",g_gov.BeginCapClose(ticket,magic,g_detail) && ticket==t); g_gov.EndCapClose(true,0);
   Guard();
   Check("not sent: next try waits",sim_close_requests==0 && Has(g_detail,"WAITING"),g_detail);
   Later(10); Guard();
   Check("then the first and only request is sent",sim_close_requests==1 && ArraySize(sim_positions)==0,g_detail);
   // The order was only filled in part and fills on after the cap.
   if(!Working()) return;
   t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.004,1.10040);
   sim_deals[0].commission=-2000.0;
   Guard();
   Check("part filled at the cap: position closed, the remaining order is left to the operator",ArraySize(sim_positions)==0 && sim_close_requests==1 && sim_cancel_requests==0 && sim_orders[SimOrderIndex(t)].active,g_detail);
   SimFill(t,0.006,1.10040); Later(1000); Guard();
   Check("it fills later: not closed again, the operator is told",ArraySize(sim_positions)==1 && sim_close_requests==1 && Has(g_detail,"LATE_FILL_OPEN_NOT_REPEATED_CLOSE_BY_HAND"),g_detail);
   Check("nothing was opened",sim_entry_requests==1);
  }
void L27_CapEvidence(void)
  {
   g_case="L27_loss_cap_and_records";
   ulong t=0;
   if(!Position(t)) return;
   sim_floating=-250.0; FailHaltWrites(); g_str1_faults.register_append_fail=99;
   Guard();
   Check("nothing can be stored: closed all the same, HALT in this program",sim_close_requests==1 && ArraySize(sim_positions)==0 && g_gov.IsHaltActive(),g_detail);
   Guard();
   Check("and not a second time",sim_close_requests==1,g_detail);
   if(!Position(t)) return;
   Guard(); FileDelete(Paths().charts,FILE_COMMON); sim_floating=-250.0;
   Guard();
   Check("chart register lost while running: HALT, still closed from memory",sim_close_requests==1 && g_gov.IsHaltDurable(),g_detail);
   if(!Position(t)) return;
   FileDelete(Paths().charts,FILE_COMMON); sim_floating=-250.0;
   Check("chart register lost before a restart: HALT, reported, nothing guessed",Start() && Guard()==STR1_CAP_UNKNOWN && sim_close_requests==0 && g_gov.IsHaltDurable(),g_detail);
   if(!Position(t)) return;
   FileDelete(Paths().witness_charts); sim_floating=-250.0;
   Check("only its witness is missing: the cap still works",Start() && Guard()==STR1_CAP_REACHED && sim_close_requests==1,g_detail);
   if(!Position(t)) return;
   sim_floating=-250.0; sim_history_fails=true;
   Check("history unavailable: unknown, nothing sent, no HALT",Guard()==STR1_CAP_UNKNOWN && sim_close_requests==0 && !g_gov.IsHaltActive(),g_detail);
   sim_history_fails=false;
   Check("history back: closed",Guard()==STR1_CAP_REACHED && sim_close_requests==1,g_detail);
   if(!Position(t)) return;
   FileMove(LedgerFile(),FILE_COMMON,LedgerFile()+".moved",FILE_COMMON); sim_floating=-250.0;
   Check("risk ledger lost while running: the cap still works",Guard()==STR1_CAP_REACHED && sim_close_requests==1 && g_gov.IsHaltActive(),g_detail);
   // Other senders on the account.
   if(!Position(t)) return;
   SimAddDeal(777,777,"EURUSD",5,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_CLIENT,0.01,1.1,0.0);
   Check("a trade of another program or person: HALT",Guard()==STR1_CAP_UNKNOWN && g_gov.IsHaltDurable() && Has(g_detail,"FOREIGN_TRADING_ACTIVITY") && sim_close_requests==0,g_detail);
   if(!NewAccount() || !Reserve()) return;
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   SimAddDeal(777,777,"EURUSD",5,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_CLIENT,0.01,1.1,0.0);
   SimAddDeal(778,777,"EURUSD",5,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,DEAL_REASON_CLIENT,0.01,1.1,1.0);
   Check("and no order of our own after it, though it is closed again",!Reserve() && Has(g_reason,"FOREIGN_TRADING_ACTIVITY") && g_gov.IsHaltDurable(),g_reason);
   // Two charts on one account: separate accounts of loss, one shown sum.
   if(!NewAccount() || !Reserve()) return;
   g_gov.ReleasePreSend(g_intent.intent_id,g_reason); NextIntent();
   sim_equity=5000.0; g_intent.magic_number=880012; Chart("LC_CHART_B","EURUSD",880012,2.0);
   Check("second chart registered with its own starting equity, sum shown",Reserve() && Has(g_gov.ChartStatus(),"combined_loss_caps_of_all_charts=3000.00"),g_gov.ChartStatus());
   SimAddPosition(9001,880011); SimAddPosition(9002,880012);
   sim_deals[0].commission=-1999.0; sim_floating=-4.0; // -2 for each position
   Guard();
   Check("only the first chart is at its cap: only its position is closed",sim_close_requests==1 && SimPositionIndex(9001)<0 && SimPositionIndex(9002)>=0,g_detail);
   Check("HALT holds for the whole account",g_gov.IsHaltDurable());
  }
void SimAddPosition(const ulong ticket,const ulong magic)
  {
   int n=ArraySize(sim_positions); ArrayResize(sim_positions,n+1);
   sim_positions[n].ticket=ticket; sim_positions[n].symbol="EURUSD"; sim_positions[n].magic=magic; sim_positions[n].type=POSITION_TYPE_BUY;
   sim_positions[n].volume=0.01; sim_positions[n].price=1.1; sim_positions[n].sl=1.09; sim_positions[n].tp=0.0;
   SimAddDeal(ticket,ticket,"EURUSD",magic,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_EXPERT,0.01,1.1,0.0);
  }

//--- L29: a position closed by hand ----------------------------------------------------------
bool ClosedByHand(ulong &t,const ENUM_DEAL_REASON reason=DEAL_REASON_CLIENT)
  {
   if(!Position(t)) return false;
   SimClosePosition(t,reason,0);
   Reconcile(); Later(100);
   return true;
  }
// The evidence of a hand close with one thing wrong. Nothing may be released.
void NotEnough(const string what,const int kind,const string expected)
  {
   ulong t=0,asked=0;
   if(!Position(t)) return;
   asked=t;
   if(kind==0) sim_position_hidden=true;                             // merely not shown
   if(kind==1) { sim_positions[0].volume=0.004; SimClosePosition(t,DEAL_REASON_CLIENT,0); }
   if(kind==2) SimClosePosition(t,DEAL_REASON_EXPERT,5);             // another program
   if(kind==3) SimClosePosition(t,DEAL_REASON_SO,0);                 // margin stop-out
   if(kind>=4) SimClosePosition(t,DEAL_REASON_CLIENT,0);
   if(kind==4) sim_deals[1].entry=DEAL_ENTRY_OUT_BY;
   if(kind==5) ArrayRemove(sim_deals,0,1);                           // the entry is missing
   if(kind==6) asked=t+1;
   if(kind==7) SimAddDeal(t,9100,"EURUSD",880011,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_EXPERT,0.01,1.1,0.0);
   if(kind==8) sim_deals[1].type=DEAL_TYPE_BUY;
   if(kind==9) sim_orders[SimOrderIndex(t)].current=0.004;           // order and deals disagree
   if(kind==10) SimAddDeal(777,777,"EURUSD",5,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_CLIENT,0.01,1.1,0.0);
   if(kind==11) sim_deals[0].magic=5;
   if(kind==12) { sim_orders[SimOrderIndex(t)].active=true; sim_orders[SimOrderIndex(t)].state=ORDER_STATE_PARTIAL; }
   Reconcile(); Later(100);
   if(kind==13) sim_history_fails=true;
   if(kind==14) FileDelete(Paths().witness_charts);
   if(kind==15) sim_deal_read_fails=true;
   string r="";
   if(!g_gov.IsHaltDurable()) g_gov.EnableMasterKillSwitch("TEST_HALT",r);
   bool proven=Review(asked); string why=g_reason;
   bool done=Complete(asked,(g_evidence.hash==""?"1":g_evidence.hash));
   sim_history_fails=false; sim_deal_read_fails=false;
   Check(what+": refused, HALT and reservation kept",!proven && !done && Has(why,expected) && StillHeld() && Recorded("ACCEPTED")==0,why+" | "+g_reason+" "+States());
   if(kind!=6 && kind!=14) Check(what+": the refused decision is on record",Recorded("REFUSED")==1,FileText(Paths().charts));
  }
void L29_OwnerReconciliation(void)
  {
   g_case="L29_owner_reconciles_a_close_by_hand";
   ulong t=0; string r="";
   if(!Position(t)) return;
   SimClosePosition(t,DEAL_REASON_CLIENT,0);
   bool automatic=Reconcile(); string cause=g_reason;
   Start();
   Check("the former dead end: the automatic recovery never accepts it, also after a restart",!automatic && !Reconcile() && Has(cause,"EXIT_DIRECTION_REASON") && StillHeld(),cause);
   Check("at once: too early to decide",!Review(t) && Has(g_reason,"TOO_SOON"),g_reason);
   Later(100);
   string ledger=FileText(LedgerFile()),charts=FileText(Paths().charts);
   Check("evidence complete: one exit by hand, volume in and out equal",Review(t) && g_evidence.by_hand==1 && !g_evidence.late && MathAbs(g_evidence.entered-0.01)<0.000001 && MathAbs(g_evidence.exited-0.01)<0.000001,g_evidence.deals+" "+g_reason);
   string hash=g_evidence.hash;
   Check("looking at it changes nothing",StillHeld() && FileText(LedgerFile())==ledger && FileText(Paths().charts)==charts);
   Check("no confirmation: nothing released, refusal recorded",!Complete(t,"") && StillHeld() && Recorded("REFUSED")==1,g_reason);
   Check("confirmation of other evidence: the same",!Complete(t,"12345") && Has(g_reason,"EVIDENCE_CHANGED") && StillHeld() && Recorded("REFUSED")==2,g_reason);
   Check("no reason given: the same",!Complete(t,hash,"ok") && Has(g_reason,"REASON_OF_THE_OPERATOR") && StillHeld(),g_reason);
   Check("operator says No: recorded, nothing released",g_gov.RecordDeclinedReview(g_evidence,"EURUSD",880011,WHY,r) && Recorded("DECLINED")==1 && StillHeld(),r);
   Check("HALT can still not be cleared",!g_gov.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",r) && Has(r,"ACTIVE_RESERVATIONS"),r);
   ledger=FileText(LedgerFile());
   Check("confirmed: released and recorded, HALT kept",Complete(t,hash,"closed | by hand") && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED) && g_gov.IsHaltDurable() && g_outcome=="RECONCILED_BY_OWNER_HALT_KEPT",g_outcome+" "+g_reason);
   string row=FileText(Paths().charts);
   Check("the record holds decision, evidence and reason",Recorded("ACCEPTED")==1 && Has(row,"|"+hash+"|") && Has(row,g_evidence.deals) && Has(row,"closed _ by hand"),row);
   Check("ledger history unchanged, one release added",StringFind(FileText(LedgerFile()),ledger)==0 && Times(FileText(LedgerFile()),"|RELEASE|")==1);
   STR1_ConsistencyReport pair;
   Check("after a restart: released, HALT, records consistent, no new order",Start() && Reservation()==STR1_RESERVATION_RELEASED && g_gov.IsHaltDurable() && g_pending.CheckPersistenceConsistency("",g_gov,g_jour,pair)==STR1_PAIR_CONSISTENT && EntryRefused(),pair.detail);
   Check("a second time: nothing to reconcile",!Review(t) && Has(g_reason,"ALREADY_RELEASED") && !Complete(t,hash) && Times(FileText(LedgerFile()),"|RELEASE|")==1,g_reason);
   Check("no request went to the broker",sim_close_requests==0 && sim_cancel_requests==0 && sim_entry_requests==1);
   // Other devices, and what the automatic recovery handles itself.
   if(!ClosedByHand(t,DEAL_REASON_MOBILE)) return;
   Check("closed in the mobile terminal: accepted too",Review(t) && Complete(t,g_evidence.hash) && Reservation()==STR1_RESERVATION_RELEASED,g_reason);
   if(!Position(t)) return;
   SimClosePosition(t,DEAL_REASON_SL,0); Later(100); g_gov.EnableMasterKillSwitch("TEST_HALT",r);
   Check("closed by its stop loss: left to the automatic recovery",!Review(t) && Has(g_reason,"NO_EXIT_BY_HAND") && Reconcile() && Reservation()==STR1_RESERVATION_RELEASED,g_reason);
   if(!Position(t)) return;
   SimClosePosition(t,DEAL_REASON_CLIENT,0); Later(100);
   Check("without a stored HALT: refused",!Review(t) && Has(g_reason,"NEEDS_A_STORED_HALT") && Reservation()==STR1_RESERVATION_VISIBLE,g_reason);
   // Incomplete or contradictory.
   NotEnough("position only not shown",0,"EXIT_DEAL_MISSING");
   NotEnough("closed in part only by the deals",1,"NOT_FULLY_CLOSED");
   NotEnough("closed by another program",2,"EXIT_KIND_NOT_ACCEPTED");
   NotEnough("closed by a margin stop-out",3,"EXIT_KIND_NOT_ACCEPTED");
   NotEnough("closed by an opposite position",4,"EXIT_KIND_NOT_ACCEPTED");
   NotEnough("entry deal missing",5,"FOREIGN_TRADING_ACTIVITY");
   NotEnough("another position number",6,"NOT_THE_RECORDED_ONE");
   NotEnough("the order opened a second position",7,"ORDER_ALSO_OPENED_POSITION");
   NotEnough("exit in the wrong direction",8,"EXIT_KIND_NOT_ACCEPTED");
   NotEnough("order and deals disagree",9,"VOLUME_NOT_ACCOUNTED_FOR");
   NotEnough("a foreign trade on the account",10,"FOREIGN_TRADING_ACTIVITY");
   NotEnough("entry deal of another program",11,"FOREIGN_TRADING_ACTIVITY");
   NotEnough("order still working",12,"STILL_EXISTS");
   NotEnough("history unavailable",13,"HISTORY");
   NotEnough("chart register without its witness",14,"WITNESS");
   NotEnough("a deal cannot be read",15,"READ_FAILED");
   // Interrupted between the steps.
   if(!ClosedByHand(t) || !Review(t)) return;
   g_str1_faults.register_append_fail=1;
   Check("decision cannot be stored: nothing released",!Complete(t,g_evidence.hash) && Has(g_reason,"DECISION_NOT_STORED") && StillHeld(),g_reason);
   g_str1_faults.register_short_write=1;
   Check("decision half written: nothing released, also after a restart",!Complete(t,g_evidence.hash) && StillHeld() && Start() && !Reconcile() && !Review(t) && StillHeld(),g_reason);
   if(!ClosedByHand(t) || !Review(t)) return;
   g_str1_faults.ledger_append_fail=1;
   Check("decision stored, release not: reservation kept",!Complete(t,g_evidence.hash) && Recorded("ACCEPTED")==1 && StillHeld(),g_reason);
   Check("a restart does not release it by itself",Start() && !Reconcile() && !ReconcileEverything() && StillHeld(),g_reason);
   Check("the operator repeats it: released once",Review(t) && Complete(t,g_evidence.hash) && Times(FileText(LedgerFile()),"|RELEASE|")==1 && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED) && g_gov.IsHaltDurable(),g_reason);
   if(!ClosedByHand(t) || !Review(t)) return;
   g_str1_faults.journal_append_fail=1;
   Check("release stored, journal not: reported",!Complete(t,g_evidence.hash) && Reservation()==STR1_RESERVATION_RELEASED && Journal()!=STR1_PENDING_CLOSED_CONFIRMED,g_outcome);
   Check("after a restart the journal is completed, no second release",Start() && Reconcile() && Journal()==STR1_PENDING_CLOSED_CONFIRMED && Times(FileText(LedgerFile()),"|RELEASE|")==1 && g_gov.IsHaltDurable(),States());
   if(!ClosedByHand(t) || !Review(t)) return;
   SimAddDeal(t,t,"EURUSD",880011,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_EXPERT,0.001,1.1,0.0);
   Check("history changes between question and answer: refused",!Complete(t,g_evidence.hash) && StillHeld() && Recorded("ACCEPTED")==0,g_reason);
  }

//--- L30: volume that appears after the close ------------------------------------------------
// 0.004 of 0.01 is filled, the cap closes it, the rest of the order still works.
bool ClosedInPartFill(ulong &t)
  {
   if(!Working()) { Check("prepare",false,Outcome()); return false; }
   sim_equity=1000.0;
   t=g_report.order_ticket;
   SimActivate(t); SimFill(t,0.004,1.10040);
   sim_deals[0].commission=-2000.0;
   Guard();
   bool ok=(ArraySize(sim_positions)==0 && sim_close_requests==1 && !Has(g_detail,"LATE_FILL"));
   if(!ok) Check("prepare",false,g_detail);
   return ok;
  }
bool Late(const string kind) { return(Has(g_detail,"NEW_LATE_FILL "+kind) && Recorded(kind)==1 && g_gov.IsHaltDurable() && Has(FileText(LedgerFile()),"LATE_FILL_AFTER")); }
void L30_LateFill(void)
  {
   g_case="L30_late_fill_and_reopened_position";
   ulong t=0; string r="";
   if(!ClosedInPartFill(t)) return;
   Check("volume before the close is on record",Recorded("BASELINE")==1);
   Guard();
   Check("nothing new: nothing recorded as late",!Has(g_detail,"LATE_FILL"),g_detail);
   SimFill(t,0.006,1.10040); Guard();
   Check("late fill: recorded, HALT with its own reason, not closed",Late("LATE_FILL") && ArraySize(sim_positions)==1 && sim_close_requests==1,g_detail);
   Guard(); Later(1000); Guard();
   Check("recorded once, still shown, still no request",Recorded("LATE_FILL")==1 && !Has(g_detail,"NEW_LATE_FILL") && Has(g_detail,"LATE_FILL_OPEN_NOT_REPEATED_CLOSE_BY_HAND") && sim_close_requests==1,g_detail);
   Start(); Guard();
   Check("after a restart: the same, no request, no new order",Has(g_detail,"LATE_FILL_OPEN_NOT_REPEATED_CLOSE_BY_HAND") && sim_close_requests==1 && g_gov.IsHaltDurable() && EntryRefused(),g_detail);
   Reconcile(); ReconcileEverything();
   Check("reservation kept while it is open",StillHeld(),States());
   Later(100);
   Check("open position: the owner cannot reconcile yet",!Review(t) && Has(g_reason,"STILL_EXISTS"),g_reason);
   SimClosePosition(t,DEAL_REASON_SL,0); Guard();
   Check("closed even by its stop loss: the automatic recovery leaves it to the owner",!Reconcile() && StillHeld() && Has(g_detail,"OWNER_RECONCILIATION_REQUIRED"),g_reason+" "+g_detail);
   Later(100); Start();
   Check("owner reconciles both parts: 0.01 in, 0.01 out",Review(t) && g_evidence.late && MathAbs(g_evidence.entered-0.01)<0.000001 && Complete(t,g_evidence.hash) && Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED) && g_gov.IsHaltDurable(),g_outcome+" "+g_reason);
   Guard();
   Check("afterwards no note, HALT stays",!Has(g_detail,"LATE_FILL") && g_gov.IsHaltDurable() && sim_close_requests==1,g_detail);
   // Filled and closed again between two checks.
   if(!ClosedInPartFill(t)) return;
   SimFill(t,0.006,1.10040); SimClosePosition(t,DEAL_REASON_SL,0); Guard();
   Check("filled late and closed before anyone looked: still found",Late("LATE_FILL") && ArraySize(sim_positions)==0,g_detail);
   if(!ClosedInPartFill(t)) return;
   SimFill(t,0.006,1.10040); SimClosePosition(t,DEAL_REASON_SL,0);
   Check("the same, reconciliation runs first after a restart: not released",Start() && !Reconcile() && StillHeld(),States());
   // Released already.
   if(!ClosedInPartFill(t)) return;
   SimEndOrder(t,ORDER_STATE_CANCELED); Reconcile();
   Check("prepare: rest cancelled, part closed at the cap, released",Is(STR1_RESERVATION_RELEASED,STR1_PENDING_CLOSED_CONFIRMED),States());
   SimFill(t,0.006,1.10040); Guard(); ReconcileEverything();
   Check("fill after the release: recorded, HALT, not closed",Late("LATE_FILL") && ArraySize(sim_positions)==1 && sim_close_requests==1 && Has(g_reason,"LATE_FILL"),g_detail+" "+g_reason);
   SimClosePosition(t,DEAL_REASON_CLIENT,0); Guard(); Later(100);
   Check("closed by hand: HALT cannot be cleared before the reconciliation",!g_gov.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",r) && Has(r,"LATE_FILL_NOT_RECONCILED"),r);
   Check("the owner records it, the ledger has no second release",Review(t) && Complete(t,g_evidence.hash) && g_outcome=="LATE_FILL_RECONCILED_NO_RESERVATION_WAS_HELD" && Times(FileText(LedgerFile()),"|RELEASE|")==1 && g_gov.IsHaltDurable(),g_outcome+" "+g_reason);
   // Not at the cap: stopped out, released, then it comes back.
   if(!Position(t)) return;
   SimClosePosition(t,DEAL_REASON_SL,0); Reconcile();
   Check("finished trade: nothing to report",ReconcileEverything() && !g_gov.IsHaltActive(),g_reason);
   SimAddPosition(t,880011); Guard();
   Check("the finished position shows volume again: HALT, recorded, no request",!ReconcileEverything() && Has(g_reason,"LATE_FILL") && Recorded("LATE_FILL")==1 && Has(FileText(LedgerFile()),"LATE_FILL_AFTER_POSITION_CLOSED") && g_gov.IsHaltDurable() && sim_close_requests==0,g_reason);
   Check("and after a restart",Start() && !ReconcileEverything() && EntryRefused(),g_reason);
   // More volume than was ever ordered can not be explained and stays.
   SimClosePosition(t,DEAL_REASON_CLIENT,0); Guard(); Later(100);
   Check("more volume than ordered: the owner cannot settle it either",!Review(t) && Has(g_reason,"VOLUME_NOT_ACCOUNTED_FOR") && !Complete(t,g_evidence.hash) && g_gov.IsHaltDurable(),g_reason);
   // The late part comes under a position number of its own.
   if(!ClosedInPartFill(t)) return;
   SimAddPosition(9100,880011); sim_deals[ArraySize(sim_deals)-1].order=t; Guard();
   Check("late fill as a new position: recognised by its order, not closed",Late("LATE_FILL") && sim_close_requests==1 && SimPositionIndex(9100)>=0 && Has(g_detail,"of_closed_position="+(string)t),g_detail);
   Start(); Guard(); Later(1000); Guard();
   Check("and not after a restart",sim_close_requests==1 && Has(g_detail,"LATE_FILL_OPEN_NOT_REPEATED_CLOSE_BY_HAND"),g_detail);
   if(!ClosedInPartFill(t)) return;
   SimAddPosition(9100,880011); ArrayRemove(sim_deals,ArraySize(sim_deals)-1,1); Guard();
   Check("new position without its opening deal: not closed, operator told",sim_close_requests==1 && Has(g_detail,"OPENING_DEAL_UNKNOWN_NOT_CLOSED_CLOSE_BY_HAND"),g_detail);
   SimAddDeal(9100,9100,"EURUSD",880011,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_EXPERT,0.01,1.1,0.0); Guard();
   Check("its deal shows an order of its own: closed by its own one request",sim_close_requests==2 && SimPositionIndex(9100)<0,g_detail);
   // Late or contradictory pictures from the broker.
   if(!ClosedInPartFill(t)) return;
   SimFill(t,0.006,1.10040); SimDeal kept=sim_deals[ArraySize(sim_deals)-1]; ArrayRemove(sim_deals,ArraySize(sim_deals)-1,1); Guard();
   Check("position is back, its deal not shown yet: recorded, HALT",Late("UNEXPLAINED") && sim_close_requests==1,g_detail);
   int n=ArraySize(sim_deals); ArrayResize(sim_deals,n+1); sim_deals[n]=kept; Start(); Guard();
   Check("the deal follows after a restart: recorded as well",Late("LATE_FILL"),g_detail);
   if(!ClosedInPartFill(t)) return;
   SimDeal all[]; ArrayResize(all,ArraySize(sim_deals)); for(int i=0;i<ArraySize(all);i++) all[i]=sim_deals[i];
   ArrayResize(sim_deals,0); Guard(); Start(); Guard();
   Check("history empty for a while: not taken for a change",!Has(g_detail,"LATE_FILL") && sim_close_requests==1,g_detail);
   ArrayResize(sim_deals,ArraySize(all)); for(int i=0;i<ArraySize(all);i++) sim_deals[i]=all[i];
   Guard();
   Check("history back: still nothing late",!Has(g_detail,"LATE_FILL"),g_detail);
   if(!Position(t)) return;
   sim_floating=-250.0; sim_answer=SIM_REJECT; sim_reject_code=TRADE_RETCODE_REQUOTE; Guard(); sim_answer=SIM_ACCEPT;
   sim_position_hidden=true; Guard(); Reconcile();
   Check("refused close, then the position is not shown: nothing released",StillHeld(),States());
   sim_position_hidden=false; Start(); Guard();
   Check("it is shown again: recorded as reopened, no request",Late("REOPENED") && sim_close_requests==1,g_detail);
   // The record cannot be written.
   if(!ClosedInPartFill(t)) return;
   SimFill(t,0.006,1.10040); g_str1_faults.register_append_fail=1; Guard();
   Check("late fill cannot be stored: said so, HALT",Has(g_detail,"EXPOSURE_NOT_STORED") && g_gov.IsHaltDurable() && Recorded("LATE_FILL")==0 && sim_close_requests==1,g_detail);
   Later(100);
   Check("not reconciled while it is not stored",!Review(t) && StillHeld(),g_reason);
   Start(); Guard();
   Check("found and stored after a restart",Late("LATE_FILL") && sim_close_requests==1,g_detail);
  }

//--- the one way to the broker ---------------------------------------------------------------
void L28_Gate(void)
  {
   g_case="L28_broker_gate";
   ulong t=0;
   if(!Position(t)) return;
   int before=sim_entry_requests+sim_cancel_requests+sim_close_requests;
   string names[]={"limit order","stop order","stop-limit without stop loss","stop-limit without expiry","change of stop loss",
                   "change of an order","close by another position","close of a part","close in the wrong direction","close of an unknown position","removal without an order"};
   for(int i=0;i<ArraySize(names);i++)
     {
      MqlTradeRequest q; MqlTradeResult a; ZeroMemory(q);
      q.symbol="EURUSD"; q.volume=0.01; q.magic=880011; q.action=TRADE_ACTION_PENDING; q.type=ORDER_TYPE_BUY_STOP_LIMIT;
      q.sl=1.09; q.type_time=ORDER_TIME_SPECIFIED; q.expiration=TimeTradeServer()+300;
      if(i==0) q.type=ORDER_TYPE_BUY_LIMIT;
      if(i==1) q.type=ORDER_TYPE_SELL_STOP;
      if(i==2) q.sl=0.0;
      if(i==3) q.type_time=ORDER_TIME_GTC;
      if(i==4) { q.action=TRADE_ACTION_SLTP; q.position=t; }
      if(i==5) { q.action=TRADE_ACTION_MODIFY; q.order=t; }
      if(i==6) { q.action=TRADE_ACTION_CLOSE_BY; q.position=t; q.position_by=t+1; }
      if(i>=7 && i<=9) { q.action=TRADE_ACTION_DEAL; q.position=t; q.type=ORDER_TYPE_SELL; }
      if(i==7) q.volume=0.005;
      if(i==8) q.type=ORDER_TYPE_BUY;
      if(i==9) q.position=t+500;
      if(i==10) q.action=TRADE_ACTION_REMOVE;
      bool permitted=true;
      bool ok=STR1_SendToBroker(q,a,permitted);
      Check(names[i]+": not sent",!ok && !permitted && sim_entry_requests+sim_cancel_requests+sim_close_requests==before,a.comment);
     }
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
      L17_DailyResult();
      L18_DailyUnknown();
      L19_UnfilledVolume();
      L20_Expiry();
      L21_LostRecords();
      L22_LostHalt();
      L23_OneRun();
      L24_TradeRisk();
      L25_LossCap();
      L26_CapAnswers();
      L27_CapEvidence();
      L28_Gate();
      L29_OwnerReconciliation();
      L30_LateFill();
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
