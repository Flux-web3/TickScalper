//+------------------------------------------------------------------+
//| STR1_HarnessActions_FaultInjectionTests.mq5                      |
//| OFFLINE TEST ONLY. Runs the DEMO harness itself: its start,      |
//| timer, five actions, dialogs and alerts. The harness file is     |
//| included unchanged, against the SIMULATED broker.                |
//| Replaced for the test: the trade, account and terminal functions |
//| (STR1_FakeBroker.mqh); MessageBox, Alert, Print, the timer, the  |
//| clock of the log and the chart symbol (below); the folder of the |
//| state files. So this shows what the harness does with an answer, |
//| never that a real dialog, alert, timer or broker behaves so.     |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "Offline tests of the DEMO harness on a simulated broker. No real trade calls."

#define STR1_FAULT_INJECTION
#include <STR1/Execution/STR1_FakeBroker.mqh>
#include <STR1/Execution/STR1_BrokerGate.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_ChartProtection.mqh>
#include <STR1/Execution/STR1_FaultTestAccount.mqh>

string g_out="",g_run="",g_case="",g_key="";
int    g_pass=0,g_fail=0,g_accounts=0;

//--- what replaces the terminal around the harness ---------------------------
typedef void (*HtHook)(void);
int     ht_answer=IDNO,ht_boxes=0,ht_box_flags=0;
string  ht_box_text="",ht_alerts="",ht_log="",ht_symbol="EURUSD";
int     ht_alert_count=0,ht_seconds=0,ht_timer=0;
bool    ht_timer_fails=false;
HtHook  ht_during_dialog=NULL;   // what happens while the dialog is open

void HtLog(const string text) { ht_log+=text+"\n"; }
template<typename T0>
void HtPrint(T0 a0)
  { HtLog((string)a0); }
template<typename T0,typename T1>
void HtPrint(T0 a0,T1 a1)
  { HtLog((string)a0+(string)a1); }
template<typename T0,typename T1,typename T2>
void HtPrint(T0 a0,T1 a1,T2 a2)
  { HtLog((string)a0+(string)a1+(string)a2); }
template<typename T0,typename T1,typename T2,typename T3>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3); }
template<typename T0,typename T1,typename T2,typename T3,typename T4>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7,typename T8,typename T9>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7,T8 a8,T9 a9)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7+(string)a8+(string)a9); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7,typename T8,typename T9,typename T10>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7,T8 a8,T9 a9,T10 a10)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7+(string)a8+(string)a9+(string)a10); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7,typename T8,typename T9,typename T10,typename T11,typename T12,typename T13,typename T14>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7,T8 a8,T9 a9,T10 a10,T11 a11,T12 a12,T13 a13,T14 a14)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7+(string)a8+(string)a9+(string)a10+(string)a11+(string)a12+(string)a13+(string)a14); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7,typename T8,typename T9,typename T10,typename T11,typename T12,typename T13,typename T14,typename T15>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7,T8 a8,T9 a9,T10 a10,T11 a11,T12 a12,T13 a13,T14 a14,T15 a15)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7+(string)a8+(string)a9+(string)a10+(string)a11+(string)a12+(string)a13+(string)a14+(string)a15); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7,typename T8,typename T9,typename T10,typename T11,typename T12,typename T13,typename T14,typename T15,typename T16,typename T17,typename T18,typename T19,typename T20>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7,T8 a8,T9 a9,T10 a10,T11 a11,T12 a12,T13 a13,T14 a14,T15 a15,T16 a16,T17 a17,T18 a18,T19 a19,T20 a20)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7+(string)a8+(string)a9+(string)a10+(string)a11+(string)a12+(string)a13+(string)a14+(string)a15+(string)a16+(string)a17+(string)a18+(string)a19+(string)a20); }
template<typename T0,typename T1,typename T2,typename T3,typename T4,typename T5,typename T6,typename T7,typename T8,typename T9,typename T10,typename T11,typename T12,typename T13,typename T14,typename T15,typename T16,typename T17,typename T18,typename T19,typename T20,typename T21>
void HtPrint(T0 a0,T1 a1,T2 a2,T3 a3,T4 a4,T5 a5,T6 a6,T7 a7,T8 a8,T9 a9,T10 a10,T11 a11,T12 a12,T13 a13,T14 a14,T15 a15,T16 a16,T17 a17,T18 a18,T19 a19,T20 a20,T21 a21)
  { HtLog((string)a0+(string)a1+(string)a2+(string)a3+(string)a4+(string)a5+(string)a6+(string)a7+(string)a8+(string)a9+(string)a10+(string)a11+(string)a12+(string)a13+(string)a14+(string)a15+(string)a16+(string)a17+(string)a18+(string)a19+(string)a20+(string)a21); }
void HtAlert(const string text) { ht_alert_count++; ht_alerts+=text+"\n"; }
int HtMessageBox(const string text,const string caption,const int flags)
  {
   ht_boxes++; ht_box_text=text; ht_box_flags=flags;
   if(ht_during_dialog!=NULL) { HtHook hook=ht_during_dialog; ht_during_dialog=NULL; hook(); }
   return ht_answer;
  }
bool HtSetTimer(const int seconds) { if(ht_timer_fails) return false; ht_timer=seconds; return true; }
void HtKillTimer(void) { ht_timer=0; }
datetime HtTimeLocal(void) { return (datetime)(1800000000+ht_seconds); }
string HtSymbol(void) { return ht_symbol; }
// The harness names its own state files. Here they lie in the test folder.
string HtPath(const string path)
  {
   string moved=path;
   StringReplace(moved,"TickScalper\\",STR1_FAULT_ROOT+"\\");
   return moved;
  }
bool HtFileIsExist(const string path,const int flags) { return FileIsExist(HtPath(path),flags); }
int  HtFileOpen(const string path,const int flags)    { return FileOpen(HtPath(path),flags); }
bool HtReadBinding(const string path,string &fingerprint,string &policy_id,string &reason)
  { return STR1_ReadPolicyBindingFile(HtPath(path),fingerprint,policy_id,reason); }

// From here on the text of the harness is compiled, every line of it. An input
// becomes an ordinary variable, a group heading an unused constant.
#define HT_JOIN(a,b) a##b
#define HT_NAME(line) HT_JOIN(g_ht_group_,line)
#define input ;
#define group const string HT_NAME(__LINE__)=
#define OnInit                     HarnessInit
#define OnTimer                    HarnessTimer
#define OnTick                     HarnessTick
#define OnDeinit                   HarnessDeinit
#define Init(reason)               InitForFaultTest(g_key,reason)
#define MessageBox                 HtMessageBox
#define Alert                      HtAlert
#define Print                      HtPrint
#define EventSetTimer              HtSetTimer
#define EventKillTimer             HtKillTimer
#define TimeLocal                  HtTimeLocal
#define Symbol                     HtSymbol
#define FileIsExist                HtFileIsExist
#define FileOpen                   HtFileOpen
#define STR1_ReadPolicyBindingFile HtReadBinding
#include "../../Experts/TickScalper/TickScalper_E1_StopLimit_DemoHarness.mq5"
#undef input
#undef group
#undef OnInit
#undef OnTimer
#undef OnTick
#undef OnDeinit
#undef Init
#undef MessageBox
#undef Alert
#undef Print
#undef EventSetTimer
#undef EventKillTimer
#undef TimeLocal
#undef Symbol
#undef FileIsExist
#undef FileOpen
#undef STR1_ReadPolicyBindingFile

//--- helpers -------------------------------------------------------------------
void Check(const string what,const bool ok,const string detail="")
  {
   if(ok) g_pass++; else g_fail++;
   string line=detail; // one result, one line: the CI runner refuses anything else
   StringReplace(line,"\r",""); StringReplace(line,"\n"," / ");
   g_out+=(ok?"PASS":"FAIL")+" | "+g_case+" | SIMULATED_BROKER: "+what+(line!=""?" | "+line:"")+"\r\n";
  }
bool Has(const string text,const string part) { return(StringFind(text,part)>=0); }
int Times(const string text,const string part)
  {
   int n=0,at=0;
   while((at=StringFind(text,part,at))>=0) { n++; at+=StringLen(part); }
   return n;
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
string StateFiles(void)
  {
   STR1_SetupPaths p; STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
   return FileText(p.ledger)+"#"+FileText(p.journal)+"#"+FileText(p.run)+"#"+FileText(p.charts)+"#"+FileText(p.policy);
  }
int Requests(void) { return sim_entry_requests+sim_cancel_requests+sim_close_requests; }
int Reservation(const string intent)
  {
   STR1_Reservation rows[]; datetime newest=0; bool halted=false; string ignored="";
   if(!g_governor.GetReservations(rows,newest,halted,ignored)) return -2;
   for(int i=0;i<ArraySize(rows);i++) if(rows[i].intent_id==intent) return (int)rows[i].state;
   return -1;
  }
int Reservations(void)
  {
   STR1_Reservation rows[]; datetime newest=0; bool halted=false; string ignored="";
   return(g_governor.GetReservations(rows,newest,halted,ignored)?ArraySize(rows):-1);
  }
int Journal(const string intent)
  {
   STR1_PendingOrderRecord record; bool found=false; string ignored="";
   if(!g_journal.Get(intent,record,found,ignored)) return -2;
   return(found?(int)record.state:-1);
  }
bool LockHeld(void)
  {
   int h=FileOpen(STR1_FAULT_ROOT+"\\DemoHarness\\"+g_key+".instance",FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) return true;
   FileClose(h);
   return false;
  }
// Values the terminal shows for a program nobody has configured.
void DefaultInputs(void)
  {
   InpAction=STR1_DEMO_OBSERVE_ONLY; InpArmManualAction=false; InpOperatorConfirmation="";
   InpArmedTestCase=""; InpArmedTestApproval=""; InpEnablePeriodicReconciliation=false;
   InpReconciliationIntervalSeconds=5; InpCancelIntentId=""; InpReconcileIntentId="";
   InpReconcilePositionId=""; InpReconcileReason="";
  }
void ForgetScreen(void) { ht_boxes=0; ht_box_text=""; ht_alerts=""; ht_alert_count=0; ht_log=""; }
// A new account with its policy, and inputs that fit it. Nothing is armed.
void NewAccount(void)
  {
   HarnessDeinit(0);
   STR1_FaultReset(); g_str1_fault_hook=NULL; SimReset();
   g_accounts++;
   string seed="HA"+g_run+(string)g_accounts,reason="";
   bool ok=STR1_FaultEstablish(seed,reason);
   g_key=STR1_FaultUseAccount(seed);
   sim_company=g_str1_test_identity.company; sim_server=g_str1_test_identity.server;
   sim_currency=g_str1_test_identity.currency; sim_login=g_str1_test_identity.login;
   sim_equity=1000.0;
   STR1_RiskPolicy p; STR1_FaultPolicy(p);
   g_str1_faults.sim_identity=0; // from here the production code reads the simulated account
   if(!ok) Check("test account setup",false,reason);
   DefaultInputs();
   InpExpectedAccountLogin=sim_login; InpHarnessInstanceId="HA_"+StringSubstr(g_run,0,16)+"_"+(string)g_accounts;
   InpSymbol="EURUSD"; InpSide=STR1_SIDE_BUY; InpMagicNumber=880011; InpRequestedVolume=0.01;
   InpTriggerPrice=1.10050; InpProtectedLimitPrice=1.10040; InpStopLossPrice=1.09900; InpTakeProfitPrice=1.10200;
   InpMaxRiskAccountCurrency=5.0; InpMaxSpreadPoints=30; InpMaxQuoteAgeSeconds=30; InpPendingLifetimeSeconds=300;
   InpChartRiskId="HA_CHART"; InpRiskPerTradePercent=2.0;
   InpRiskPolicyId=p.policy_id; InpRiskMasterEnabled=true;
   InpPolicyMaxTradeRiskCurrency=p.max_trade_risk_currency; InpPolicyMaxOrderVolumeLots=p.max_order_volume_lots;
   InpPolicyMaxTotalOpenRiskCurrency=p.max_total_open_risk_currency; InpPolicyMaxSymbolOpenRiskCurrency=p.max_symbol_open_risk_currency;
   InpPolicyMaxStrategyOpenRiskCurrency=p.max_strategy_open_risk_currency; InpPolicyMaxMarginUsePercentEquity=p.max_margin_use_percent_equity;
   InpPolicyMaxDailyLossCurrency=p.max_daily_loss_currency; InpPolicyMaxOpenPositions=p.max_open_positions;
   InpPolicyCommissionReservePerLot=p.commission_reserve_per_lot; InpPolicySwapReservePerLot=p.swap_reserve_per_lot;
   InpPolicySlippageReservePerLot=p.slippage_reserve_per_lot; InpPolicyOtherFeeReservePerLot=p.other_fee_reserve_per_lot;
   InpPolicyMaxEntryDeviationPoints=p.max_entry_deviation_points;
   ht_symbol="EURUSD"; ht_answer=IDNO; ht_during_dialog=NULL; ht_timer_fails=false; ht_seconds=0;
   Unload();
   ForgetScreen();
  }
// The program leaves memory: every variable is as after loading it.
void Unload(void)
  {
   HarnessDeinit(0);
   g_ready=false; g_action_dispatched=false; g_may_close_at_cap=false; g_last_cap_state="";
   g_unarmed_alert_given=false; g_interrupted_alert_given=false; g_last_cap_log=0; g_last_reconcile_ok=false; g_last_reconcile_log=0;
   CSTR1AccountRiskGovernor governor; CSTR1PendingOrderJournal journal; CSTR1PendingStopLimitAdapter adapter; CSTR1ChartProtection protection;
   g_governor=governor; g_journal=journal; g_adapter=adapter; g_protection=protection;
  }
// Attached anew, or started again with the terminal.
int StartNew(void) { Unload(); ForgetScreen(); return HarnessInit(); }
// Inputs or the chart period changed. MT5 calls OnDeinit and OnInit; for a chart
// change it documents that the variables keep their values.
int StartAgain(void) { HarnessDeinit(REASON_CHARTCHANGE); ForgetScreen(); return HarnessInit(); }
void Ticks(const int n) { for(int i=0;i<n;i++) { ht_seconds+=5; g_str1_faults.clock_offset_seconds+=5; HarnessTimer(); } }
void SubmitInputs(void)
  {
   DefaultInputs();
   InpAction=STR1_DEMO_SUBMIT_ONE_PENDING; InpArmManualAction=true; InpOperatorConfirmation=STR1_DEMO_ARM_PHRASE;
   InpArmedTestCase="T4"; InpArmedTestApproval="OWNER_APPROVES_T4_"+InpHarnessInstanceId;
   InpEnablePeriodicReconciliation=true;
  }
void ObserveInputs(void) { DefaultInputs(); InpEnablePeriodicReconciliation=true; }
void CancelInputs(void)
  {
   DefaultInputs(); InpEnablePeriodicReconciliation=true;
   InpAction=STR1_DEMO_CANCEL_ONE_PENDING; InpArmManualAction=true; InpOperatorConfirmation=STR1_DEMO_CANCEL_PHRASE;
   InpCancelIntentId=InpHarnessInstanceId;
  }
void ProtectInputs(void)
  {
   DefaultInputs(); InpEnablePeriodicReconciliation=true;
   InpAction=STR1_DEMO_PROTECT_CHART; InpArmManualAction=true; InpOperatorConfirmation=STR1_DEMO_PROTECT_PHRASE;
  }
void ReconcileInputs(const ulong position)
  {
   DefaultInputs(); InpEnablePeriodicReconciliation=true;
   InpAction=STR1_DEMO_RECONCILE_CLOSED_POSITION; InpArmManualAction=true; InpOperatorConfirmation=STR1_DEMO_RECONCILE_PHRASE;
   InpReconcileIntentId=InpHarnessInstanceId; InpReconcilePositionId=(string)position; InpReconcileReason="closed by hand in the terminal";
  }
// Account with one order sent by the harness after a confirmed dialog.
bool Ordered(ulong &ticket)
  {
   NewAccount(); SubmitInputs(); ht_answer=IDYES;
   int started=StartNew();
   ticket=(ArraySize(sim_orders)==1?sim_orders[0].ticket:0);
   bool ok=(started==INIT_SUCCEEDED && ticket>0 && sim_entry_requests==1 && ht_boxes==1);
   if(!ok) Check("prepare: one order",false,ht_log);
   return ok;
  }
bool Filled(ulong &ticket)
  {
   if(!Ordered(ticket)) return false;
   Ticks(1); SimActivate(ticket); SimFill(ticket,0.01,1.10040); Ticks(1);
   bool ok=(Reservation(InpHarnessInstanceId)==STR1_RESERVATION_VISIBLE);
   if(!ok) Check("prepare: position",false,ht_log);
   return ok;
  }

//--- H01: every reason for which the harness must not start ----------------------
void Refused(const string what,const string expected)
  {
   sim_orders[0].active=false; // a position is open in each of these cases
   int code=StartNew();
   Check("start refused: "+what,code!=INIT_SUCCEEDED && Has(ht_log,expected) && ht_timer==0 && !LockHeld() && Requests()==1 && ht_boxes==0,ht_log);
   ht_seconds+=1000; HarnessTimer();
   Check(what+": the operator is told that nothing watches the position",ht_alert_count==1 && sim_close_requests==0,ht_alerts);
  }
void H01_Start(void)
  {
   g_case="H01_start_refused";
   ulong t=0;
   if(!Filled(t)) return;
   SubmitInputs(); ht_answer=IDYES; sim_floating=-500.0;
   sim_trade_mode=ACCOUNT_TRADE_MODE_REAL;                 Refused("not a DEMO account","DEMO_ACCOUNT_REQUIRED"); sim_trade_mode=ACCOUNT_TRADE_MODE_DEMO;
   string kept=sim_company; sim_company="Other Ltd";       Refused("another company","COMPANY_MISMATCH"); sim_company=kept;
   kept=sim_server; sim_server="Tickmill-Live";            Refused("another server","SERVER_MISMATCH"); sim_server=kept;
   kept=sim_currency; sim_currency="EUR";                  Refused("another currency","CURRENCY_MISMATCH"); sim_currency=kept;
   sim_margin_mode=ACCOUNT_MARGIN_MODE_RETAIL_NETTING;     Refused("a netting account","HEDGING_ACCOUNT_REQUIRED"); sim_margin_mode=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
   InpExpectedAccountLogin=0;                              Refused("no login entered","EXACT_ACCOUNT_LOGIN"); InpExpectedAccountLogin=sim_login+1;
   Refused("another login entered","EXACT_ACCOUNT_LOGIN"); InpExpectedAccountLogin=sim_login;
   ht_symbol="GBPUSD";                                     Refused("chart of another symbol","CHART_SYMBOL_MUST_EQUAL"); ht_symbol="EURUSD";
   InpReconciliationIntervalSeconds=1;                     Refused("timer interval out of range","interval must be"); InpReconciliationIntervalSeconds=5;
   ht_timer_fails=true;                                    Refused("no timer","TIMER INIT FAILED"); ht_timer_fails=false;
   Unload();
   int other=FileOpen(STR1_FAULT_ROOT+"\\DemoHarness\\"+g_key+".instance",FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   ForgetScreen();
   Check("start refused: a second program on the account",HarnessInit()!=INIT_SUCCEEDED && Has(ht_log,"ANOTHER_INSTANCE_ACTIVE") && ht_alert_count==1 && Requests()==1,ht_log);
   FileClose(other);
   sim_connected=0; int code=StartNew();
   Check("start refused: no connection",code!=INIT_SUCCEEDED && Has(ht_log,"TERMINAL_DISCONNECTED"),ht_log);
   Check("no connection: the operator is told",ht_alert_count==1,ht_alerts);
   // At a terminal start the open positions may not be known yet.
   sim_position_hidden=true; StartNew();
   Check("no connection and no position shown: told that this is not known",ht_alert_count==1 && Has(ht_alerts,"not connected"),ht_alerts);
   NewAccount(); ulong o=0;
   if(!Ordered(o)) return;
   sim_trade_mode=ACCOUNT_TRADE_MODE_REAL; StartNew();
   Check("start refused with a pending order: told, it can still be filled",ht_alert_count==1 && Has(ht_alerts,"pending order"),ht_alerts);
   NewAccount(); sim_trade_mode=ACCOUNT_TRADE_MODE_REAL; StartNew();
   Check("start refused on an empty account: no alarm",ht_alert_count==0,ht_alerts);
  }

//--- H02: default inputs -----------------------------------------------------------
void H02_Observe(void)
  {
   g_case="H02_observe_only";
   ulong t=0;
   NewAccount();
   string before=StateFiles();
   Check("starts, timer set",StartNew()==INIT_SUCCEEDED && ht_timer==5,ht_log);
   Ticks(200);
   Check("1000 seconds: no dialog, no request, no state written",ht_boxes==0 && Requests()==0 && ht_alert_count==0 && StateFiles()==before,ht_log);
   if(!Filled(t)) return;
   ObserveInputs(); StartNew(); Ticks(3);
   Check("open position: one alert that this start may not close it",ht_alert_count==1 && Has(ht_alerts,"may NOT close"),ht_alerts);
   sim_floating=-250.0; Ticks(3);
   Check("at the loss cap: HALT stored and told, nothing closed",g_governor.IsHaltDurable() && Has(ht_alerts,"loss cap reached") && sim_close_requests==0 && ArraySize(sim_positions)==1,ht_alerts);
   int alerts=ht_alert_count; Ticks(200);
   Check("1000 seconds later: still nothing sent, no flood of alerts",sim_close_requests==0 && ht_alert_count<=alerts+1 && ht_boxes==0,(string)alerts+" "+(string)ht_alert_count);
   HarnessDeinit(REASON_REMOVE);
   Check("removed: timer stopped, lock free",ht_timer==0 && !LockHeld());
  }

//--- H03: SUBMIT with one thing missing ----------------------------------------------
void NotSubmitted(const string what,const string expected,const int boxes)
  {
   ht_answer=IDYES;
   string before=StateFiles();
   StartNew();
   Check("no order: "+what,Has(ht_log,expected) && ht_boxes==boxes && Requests()==0 && Reservations()<=0 && StateFiles()==before && !g_may_close_at_cap,"boxes="+(string)ht_boxes+" reservations="+(string)Reservations()+" files="+(StateFiles()==before?"same":"CHANGED")+" "+ht_log);
   NewAccount(); SubmitInputs();
  }
void AlgoOff(void)      { sim_algo_trading=0; }
void OtherLogin(void)   { sim_login++; }
void OtherPosition(void)
  {
   int n=ArraySize(sim_positions); ArrayResize(sim_positions,n+1);
   sim_positions[n].ticket=9001; sim_positions[n].symbol="GBPUSD"; sim_positions[n].magic=1; sim_positions[n].type=POSITION_TYPE_BUY;
   sim_positions[n].volume=0.01; sim_positions[n].price=1.3; sim_positions[n].sl=0.0; sim_positions[n].tp=0.0;
  }
void HaltNow(void)      { string r=""; g_governor.EnableMasterKillSwitch("TEST_HALT",r); }
void H03_NotSubmitted(void)
  {
   g_case="H03_submit_refused";
   NewAccount(); SubmitInputs();
   InpArmManualAction=false;                       NotSubmitted("not armed","explicit manual arm",0);
   InpOperatorConfirmation="yes";                  NotSubmitted("wrong phrase","confirmation phrase",0);
   InpArmedTestCase="T1";                          NotSubmitted("no test case that may order","ARMED_TEST_CASE_REQUIRED",0);
   InpArmedTestApproval="OWNER_APPROVES_T5_"+InpHarnessInstanceId; NotSubmitted("approval of another test","SEPARATE_OWNER_APPROVAL",0);
   InpEnablePeriodicReconciliation=false;          NotSubmitted("no periodic reconciliation","requires periodic reconciliation",0);
   InpStopLossPrice=1.11;                          NotSubmitted("stop loss on the wrong side","BLOCKED",0);
   InpStopLossPrice=0.0;                           NotSubmitted("no stop loss","BLOCKED",0);
   InpChartRiskId="";                              NotSubmitted("chart without a name","BLOCKED",0);
   InpPolicyMaxEntryDeviationPoints=0;             NotSubmitted("no deviation for a closing request","maximum deviation",0);
   InpPolicyMaxDailyLossCurrency+=1.0;             NotSubmitted("limits that differ from the bound policy","FINGERPRINT_MISMATCH",1);
   InpRiskMasterEnabled=false;                     NotSubmitted("policy not enabled","POLICY_INPUTS",1);
   InpRequestedVolume=0.0;                         NotSubmitted("no volume","ORDER_INPUTS",1);
   ht_during_dialog=AlgoOff;                       NotSubmitted("Algo Trading switched off during the dialog","trading permission is disabled",1);
   ht_during_dialog=OtherPosition;                 NotSubmitted("another position appears during the dialog","EMPTY_DEMO_ACCOUNT",1);
   ht_answer=IDNO; string before=StateFiles(); StartNew();
   Check("no order: the operator says No",ht_boxes==1 && Has(ht_log,"CANCELLED BY OPERATOR") && Requests()==0 && StateFiles()==before,ht_log);
   ht_answer=IDCANCEL; StartNew();
   Check("no order: the dialog is closed without an answer",ht_boxes==1 && Requests()==0 && StateFiles()==before,ht_log);
   ht_answer=IDYES; ht_during_dialog=OtherLogin; StartNew(); sim_login--;
   Check("no order: another account is logged in during the dialog",ht_boxes==1 && Requests()==0,ht_log);
   NewAccount(); SubmitInputs(); ht_answer=IDYES; ht_during_dialog=HaltNow; StartNew();
   Check("no order: HALT raised during the dialog",ht_boxes==1 && Requests()==0 && Reservations()==0 && g_governor.IsHaltActive(),ht_log);
   NewAccount(); SubmitInputs(); InpRequestedVolume=0.02; ht_answer=IDYES; StartNew();
   Check("0.02 lot entered: 0.01 is ordered, and the dialog says so",sim_entry_requests==1 && sim_orders[0].initial==0.01 && Has(ht_box_text,"at most 0.01"),ht_box_text);
   NewAccount(); SubmitInputs(); InpMaxRiskAccountCurrency=50.0; InpStopLossPrice=1.05; ht_answer=IDYES; StartNew();
   Check("loss at the stop above the limits: fewer lots",sim_entry_requests==1 && sim_orders[0].initial<0.01,ht_log);
   NewAccount(); SubmitInputs(); InpMaxRiskAccountCurrency=50.0; InpStopLossPrice=1.05; sim_volume_step=0.01; ht_answer=IDYES; StartNew();
   Check("no order: the smallest lot is too much for the limits",Requests()==0 && Reservations()==0,ht_log);
  }

//--- H04: SUBMIT, from the dialog to the released reservation ---------------------------
void H04_Submit(void)
  {
   g_case="H04_submit_and_finish";
   ulong t=0;
   if(!Ordered(t)) return;
   string id=InpHarnessInstanceId;
   Check("dialog names what is confirmed",Has(ht_box_text,"EURUSD") && Has(ht_box_text,"0.01") && Has(ht_box_text,"1.10050") && Has(ht_box_text,"1.09900") && Has(ht_box_text,"CLOSES the chart's position") && Has(ht_box_text,"only run"),ht_box_text);
   Check("the Enter key means No",(ht_box_flags & MB_DEFBUTTON2)==MB_DEFBUTTON2,(string)ht_box_flags);
   Check("one order, with stop loss and an expiry of 300 seconds",sim_orders[0].type==ORDER_TYPE_BUY_STOP_LIMIT && sim_orders[0].sl==1.099 && sim_orders[0].expiration>sim_orders[0].setup && sim_orders[0].expiration<=sim_orders[0].setup+300 && sim_orders[0].magic==880011);
   Ticks(1);
   Check("timer finds the order",Journal(id)==STR1_PENDING_WORKING,ht_log);
   SimActivate(t); Ticks(1); SimFill(t,0.01,1.10040); Ticks(1);
   Check("timer finds the position",Reservation(id)==STR1_RESERVATION_VISIBLE && ht_alert_count==0,ht_log);
   SimClosePosition(t,DEAL_REASON_SL,0); Ticks(20);
   Check("closed by its stop loss: released without the operator",Reservation(id)==STR1_RESERVATION_RELEASED && Journal(id)==STR1_PENDING_CLOSED_CONFIRMED && !g_governor.IsHaltActive(),ht_log);
   Check("one request in all, one dialog",Requests()==1 && ht_boxes==1);
   StartAgain();
   Check("period changed, SUBMIT still set: no second order, reason printed",Requests()==1 && ht_boxes==0 && Has(ht_log,"ALREADY_HAD_ITS_RUN"),ht_log);
   InpHarnessInstanceId+="B"; SubmitInputs(); StartNew();
   Check("new start with a new name: no second order",Requests()==1 && ht_boxes==0 && Has(ht_log,"ALREADY_HAD_ITS_RUN"),ht_log);
   NewAccount(); SubmitInputs(); ht_answer=IDYES; sim_answer=SIM_TIMEOUT_DONE; StartNew(); sim_answer=SIM_ACCEPT;
   id=InpHarnessInstanceId; Ticks(3);
   Check("no answer, but the broker has the order: found, not sent again",sim_entry_requests==1 && Journal(id)==STR1_PENDING_WORKING,ht_log);
   NewAccount(); SubmitInputs(); ht_answer=IDYES; sim_answer=SIM_TIMEOUT_NOT_DONE; StartNew(); sim_answer=SIM_ACCEPT;
   id=InpHarnessInstanceId; Ticks(200);
   Check("no answer and no order seen: held for the operator, not sent again",sim_entry_requests==1 && Reservation(id)>=0 && Reservation(id)!=STR1_RESERVATION_RELEASED,ht_log);
  }

//--- H05: the loss cap while the submitting program runs ----------------------------------
void H05_LossCap(void)
  {
   g_case="H05_loss_cap";
   ulong t=0;
   if(!Filled(t)) return;
   sim_floating=-199.0; Ticks(5);
   Check("below the cap: nothing",sim_close_requests==0 && ht_alert_count==0,ht_alerts);
   sim_floating=-200.0; Ticks(1);
   Check("at the cap: one close, alert, HALT stored",sim_close_requests==1 && ArraySize(sim_positions)==0 && ht_alert_count>=1 && Has(ht_alerts,"loss cap reached") && g_governor.IsHaltDurable(),ht_log);
   sim_floating=0.0; Ticks(200);
   Check("1000 seconds later: no further request, HALT stays",Requests()==2 && g_governor.IsHaltDurable(),ht_log);
   StartNew();
   Check("after a restart: HALT, no order",g_governor.IsHaltDurable() && Requests()==2 && Has(ht_log,"halt_active=true"),ht_log);
   for(int i=0;i<3;i++)
     {
      if(!Filled(t)) return;
      string id=InpHarnessInstanceId;
      sim_floating=-300.0;
      if(i==0) { sim_answer=SIM_REJECT; sim_reject_code=TRADE_RETCODE_REQUOTE; }
      if(i==1) sim_answer=SIM_TIMEOUT_NOT_DONE;
      if(i==2) sim_partial_close=true;
      Ticks(1); sim_answer=SIM_ACCEPT; ForgetScreen(); Ticks(200);
      string kind=(i==0?"REFUSED":(i==1?"NOT ANSWERED":"volume is still open"));
      string name=(i==0?"refused close":(i==1?"unanswered close":"partial close"));
      Check(name+": not repeated, reservation and HALT kept",sim_close_requests==1 && ArraySize(sim_positions)==1 && Reservation(id)>=0 && Reservation(id)!=STR1_RESERVATION_RELEASED && g_governor.IsHaltDurable(),ht_log);
      Check(name+": alert each minute, with the step for this case",ht_alert_count>=14 && ht_alert_count<=18 && Has(ht_log,kind) && Has(ht_log,"RECONCILE_CLOSED_POSITION"),(string)ht_alert_count+" "+StringSubstr(ht_log,0,600));
     }
   if(!Filled(t)) return;
   sim_algo_trading=0; sim_floating=-300.0; Ticks(3);
   Check("Algo Trading is off at the cap: nothing sent, operator told",sim_close_requests==0 && Has(ht_log,"TERMINAL_ALGO_TRADING_OFF") && ht_alert_count>=1 && g_governor.IsHaltDurable(),ht_log);
   sim_algo_trading=1; Ticks(1);
   Check("switched on again: closed once",sim_close_requests==1 && ArraySize(sim_positions)==0,ht_log);
  }

//--- H06: the connection fails, or another account is logged in ---------------------------------
void H06_Connection(void)
  {
   g_case="H06_protection_interrupted";
   ulong t=0;
   if(!Filled(t)) return;
   ForgetScreen(); sim_floating=-300.0; sim_connected=0; Ticks(24);
   Check("no connection with an open position: told, once",ht_alert_count==1 && Has(ht_alerts,"NOT watched") && sim_close_requests==0,ht_alerts);
   sim_connected=1; Ticks(1);
   Check("connected again: the cap is applied",sim_close_requests==1 && ArraySize(sim_positions)==0 && Has(ht_log,"PROTECTION RESUMED"),ht_log);
   if(!Filled(t)) return;
   ForgetScreen(); sim_login++; sim_floating=-300.0; Ticks(3); sim_login--;
   Check("another account logged in: nothing sent there, told once",sim_close_requests==0 && ht_alert_count==1,ht_alerts);
   NewAccount(); StartNew(); sim_connected=0; Ticks(24);
   Check("no connection on an empty account that was never armed: no alarm",ht_alert_count==0,ht_alerts);
  }

//--- H07: PROTECT_CHART after a restart ----------------------------------------------------------
void H07_Protect(void)
  {
   g_case="H07_protect_chart";
   ulong t=0;
   if(!Filled(t)) return;
   ProtectInputs(); InpArmManualAction=false; StartNew();
   Check("not armed: no dialog, may not close",ht_boxes==0 && !g_may_close_at_cap,ht_log);
   ProtectInputs(); InpPolicyMaxEntryDeviationPoints=0; StartNew(); InpPolicyMaxEntryDeviationPoints=50;
   Check("no deviation entered: the same",ht_boxes==0 && !g_may_close_at_cap && Has(ht_log,"maximum deviation"),ht_log);
   ProtectInputs(); ht_answer=IDNO; StartNew();
   Check("operator says No: may not close",ht_boxes==1 && !g_may_close_at_cap && Has(ht_log,"DECLINED"),ht_log);
   ht_answer=IDYES; StartNew(); sim_floating=-100.0; Ticks(3);
   Check("operator says Yes: armed, nothing sent below the cap",ht_boxes==1 && g_may_close_at_cap && sim_close_requests==0 && ht_alert_count==0,ht_log);
   Check("dialog shows the chart, the deviation, and Enter means No",Has(ht_box_text,"HA_CHART") && Has(ht_box_text,"50 points") && (ht_box_flags & MB_DEFBUTTON2)==MB_DEFBUTTON2,ht_box_text);
   sim_floating=-250.0; Ticks(1);
   Check("at the cap: one close",sim_close_requests==1 && ArraySize(sim_positions)==0 && sim_entry_requests==1,ht_log);
   if(!Filled(t)) return;
   ObserveInputs(); StartAgain(); sim_floating=-250.0; Ticks(3);
   Check("the right to close is not carried over a change of inputs",!g_may_close_at_cap && sim_close_requests==0 && ht_alert_count>=1,ht_alerts);
  }

//--- H08: CANCEL -------------------------------------------------------------------------------------
void H08_Cancel(void)
  {
   g_case="H08_cancel";
   ulong t=0;
   if(!Ordered(t)) return;
   string id=InpHarnessInstanceId; Ticks(1);
   CancelInputs(); InpOperatorConfirmation=STR1_DEMO_ARM_PHRASE; StartNew();
   Check("phrase of another action: nothing",ht_boxes==0 && sim_cancel_requests==0,ht_log);
   CancelInputs(); InpCancelIntentId="HA_unknown_intent"; StartNew();
   Check("unknown intent: nothing",ht_boxes==0 && sim_cancel_requests==0 && Has(ht_log,"not found"),ht_log);
   CancelInputs(); InpMagicNumber=5; StartNew(); InpMagicNumber=880011;
   Check("order of another chart: nothing",ht_boxes==0 && sim_cancel_requests==0 && Has(ht_log,"not owned"),ht_log);
   CancelInputs(); ht_answer=IDNO; StartNew();
   Check("operator says No: nothing sent",ht_boxes==1 && sim_cancel_requests==0 && Has(ht_log,"DECLINED"),ht_log);
   Check("the Enter key means No",(ht_box_flags & MB_DEFBUTTON2)==MB_DEFBUTTON2);
   ht_answer=IDYES; StartNew();
   Check("operator says Yes: one cancellation",sim_cancel_requests==1 && Has(ht_log,"accepted=true"),ht_log);
   Ticks(3);
   Check("and the order is recorded as cancelled without a fill",Journal(id)==STR1_PENDING_CANCELLED_NO_FILL && Reservation(id)==STR1_RESERVATION_RELEASED,ht_log);
   StartNew();
   Check("asked again: no second request",sim_cancel_requests==1,ht_log);
   // The same program goes on with other inputs.
   if(!Ordered(t)) return;
   Ticks(1); CancelInputs(); ht_answer=IDYES; StartAgain();
   Check("CANCEL set in the running program: carried out, not silently skipped",ht_boxes==1 && sim_cancel_requests==1,ht_log);
   if(!Ordered(t)) return;
   id=InpHarnessInstanceId; Ticks(1); CancelInputs(); ht_answer=IDYES; sim_answer=SIM_TIMEOUT_NOT_DONE; StartNew(); sim_answer=SIM_ACCEPT;
   Ticks(200);
   Check("cancellation not answered: HALT, never sent again by itself",sim_cancel_requests==1 && g_governor.IsHaltDurable() && Reservation(id)!=STR1_RESERVATION_RELEASED,ht_log);
   ObserveInputs(); StartNew(); Ticks(3);
   Check("nor by another start",sim_cancel_requests==1,ht_log);
   CancelInputs(); ht_answer=IDYES; StartNew(); Ticks(3);
   Check("the broker still shows the order: the operator may ask once more, HALT stays",ht_boxes==1 && sim_cancel_requests==2 && sim_orders[0].state==ORDER_STATE_CANCELED && g_governor.IsHaltDurable(),ht_log);
   if(!Ordered(t)) return;
   id=InpHarnessInstanceId; Ticks(90);
   Check("still active 60 seconds after its expiry: HALT, nothing sent, operator asked to cancel",sim_cancel_requests==0 && g_governor.IsHaltDurable() && Has(ht_log,"OPERATOR_CANCEL_REQUIRED"),ht_log);
   CancelInputs(); ht_answer=IDYES; StartNew(); Ticks(3);
   Check("and the CANCEL action does it",ht_boxes==1 && sim_cancel_requests==1 && Reservation(id)==STR1_RESERVATION_RELEASED && g_governor.IsHaltDurable(),ht_log);
   if(!Ordered(t)) return;
   Ticks(1); sim_orders[0].magic=5; CancelInputs(); ht_answer=IDYES; StartNew();
   Check("the order at the broker is not the recorded one: nothing sent, by hand",sim_cancel_requests==0 && Has(ht_log,"cancel it there by hand"),ht_log);
   if(!Ordered(t)) return;
   Ticks(1); SimActivate(t); SimFill(t,0.004,1.10040); Ticks(1);
   Check("partial fill: the rest is left to the operator",sim_cancel_requests==0 && ht_boxes==1);
   CancelInputs(); ht_answer=IDYES; StartNew();
   Check("rest cancelled on request, position untouched",sim_cancel_requests==1 && sim_close_requests==0 && ArraySize(sim_positions)==1,ht_log);
   // Part filled, that part closed at the loss cap, the rest still working.
   if(!Ordered(t)) return;
   Ticks(1); SimActivate(t); SimFill(t,0.004,1.10040); Ticks(1); sim_floating=-300.0; Ticks(1); sim_floating=0.0;
   CancelInputs(); ht_answer=IDYES; StartNew();
   Check("rest of an order whose first part was closed: the CANCEL action works, HALT stays",sim_close_requests==1 && sim_cancel_requests==1 && g_governor.IsHaltDurable(),ht_log);
  }

//--- H09: RECONCILE_CLOSED_POSITION --------------------------------------------------------------------
void NotReconciled(const string what,const string expected)
  {
   ht_answer=IDYES; StartNew();
   int state=Reservation(InpHarnessInstanceId);
   Check("nothing released: "+what,ht_boxes==0 && Has(ht_log,expected) && state>=0 && state!=STR1_RESERVATION_RELEASED && Requests()==1,ht_log);
  }
void MoreVolume(void) { SimAddDeal(sim_orders[0].ticket,sim_orders[0].ticket,"EURUSD",880011,DEAL_TYPE_BUY,DEAL_ENTRY_IN,DEAL_REASON_EXPERT,0.01,1.1,0.0); }
void H09_Reconcile(void)
  {
   g_case="H09_reconcile_closed_position";
   ulong t=0;
   if(!Filled(t)) return;
   string id=InpHarnessInstanceId;
   ReconcileInputs(t); NotReconciled("position still open","complete=false");
   if(!Filled(t)) return;
   id=InpHarnessInstanceId; ObserveInputs(); StartNew();
   SimClosePosition(t,DEAL_REASON_CLIENT,0); ForgetScreen(); Ticks(3);
   Check("closed by hand: the timer releases nothing and names the action",Reservation(id)!=STR1_RESERVATION_RELEASED && Has(ht_log,"run RECONCILE_CLOSED_POSITION"),ht_log);
   ReconcileInputs(t); NotReconciled("too early","TOO_SOON");
   Ticks(30);
   ReconcileInputs(t); InpArmManualAction=false;        NotReconciled("not armed","manual arm");
   ReconcileInputs(t); InpReconcilePositionId+=" ";     NotReconciled("position number with a blank","exact intent ID");
   ReconcileInputs(t); InpReconcileReason="closed";     NotReconciled("no real reason","at least 10 characters");
   ReconcileInputs(t+1);                                NotReconciled("another position number","complete=false");
   ReconcileInputs(t); InpMagicNumber=5;                NotReconciled("order of another chart","does not belong to this chart"); InpMagicNumber=880011;
   ReconcileInputs(t); InpPolicyMaxDailyLossCurrency+=1.0; NotReconciled("limits that differ from the bound policy","FINGERPRINT_MISMATCH"); InpPolicyMaxDailyLossCurrency-=1.0;
   ReconcileInputs(t); ht_answer=IDNO; StartNew();
   Check("operator says No: recorded, nothing released",ht_boxes==1 && Has(ht_log,"recorded=true") && Reservation(id)!=STR1_RESERVATION_RELEASED,ht_log);
   Check("dialog shows order, position, volume and reason; Enter means No",Has(ht_box_text,(string)t) && Has(ht_box_text,"0.010") && Has(ht_box_text,InpReconcileReason) && Has(ht_box_text,"HALT stays") && (ht_box_flags & MB_DEFBUTTON2)==MB_DEFBUTTON2,ht_box_text);
   ht_answer=IDYES; StartNew();
   Check("operator says Yes: released",ht_boxes==1 && Reservation(id)==STR1_RESERVATION_RELEASED && Has(ht_log,"RECONCILED_BY_OWNER_HALT_KEPT"),ht_log);
   Check("HALT stays, no request was sent",g_governor.IsHaltDurable() && Requests()==1);
   string after=StateFiles(); StartNew();
   Check("a second time: no dialog, one release",ht_boxes==0 && Reservation(id)==STR1_RESERVATION_RELEASED && Times(StateFiles(),"|RELEASE|")==Times(after,"|RELEASE|"),ht_log);
   ObserveInputs(); StartNew(); Ticks(20);
   Check("after a restart: HALT, no new order",g_governor.IsHaltDurable() && Has(ht_log,"NO_NEW_ORDER"),ht_log);
   // The evidence changes while the operator reads it.
   if(!Filled(t)) return;
   id=InpHarnessInstanceId; ObserveInputs(); StartNew(); SimClosePosition(t,DEAL_REASON_CLIENT,0); Ticks(30);
   ReconcileInputs(t); ht_answer=IDYES; ht_during_dialog=MoreVolume; StartNew();
   Check("a deal appears during the dialog: nothing released",ht_boxes==1 && Reservation(id)!=STR1_RESERVATION_RELEASED && Has(ht_log,"done=false"),ht_log);
   // The same program goes on with other inputs.
   if(!Filled(t)) return;
   id=InpHarnessInstanceId; SimClosePosition(t,DEAL_REASON_CLIENT,0); Ticks(30);
   ReconcileInputs(t); ht_answer=IDYES; StartAgain();
   Check("RECONCILE set in the running program: carried out, not silently skipped",ht_boxes==1 && Reservation(id)==STR1_RESERVATION_RELEASED,ht_log);
  }

//--- H10: PREFLIGHT --------------------------------------------------------------------------------------
void H10_Preflight(void)
  {
   g_case="H10_preflight";
   NewAccount(); InpAction=STR1_DEMO_PREFLIGHT_ONLY;
   string before=StateFiles(); StartNew();
   Check("all inputs right: VALID, nothing written or asked",Has(ht_log,"PREFLIGHT_COMPLETE result=VALID") && StateFiles()==before && ht_boxes==0 && Requests()==0,ht_log);
   InpStopLossPrice=1.11; StartNew(); InpStopLossPrice=1.099;
   Check("stop loss on the wrong side: REJECTED",Has(ht_log,"PREFLIGHT_COMPLETE result=REJECTED") && Requests()==0,ht_log);
   InpPolicyMaxEntryDeviationPoints=0; StartNew(); InpPolicyMaxEntryDeviationPoints=50;
   Check("no deviation for a closing request: REJECTED",Has(ht_log,"PREFLIGHT_COMPLETE result=REJECTED"),ht_log);
   HaltNow(); before=StateFiles(); StartNew();
   Check("HALT active: REJECTED, HALT stays",Has(ht_log,"PREFLIGHT_COMPLETE result=REJECTED") && g_governor.IsHaltDurable() && StateFiles()==before,ht_log);
  }

//--- H11: HALT and records at the start ----------------------------------------------------------------------
void H11_Records(void)
  {
   g_case="H11_halt_and_records_at_start";
   ulong t=0;
   int actions[]={0,1,2,3,4,5};
   if(!Filled(t)) return;
   HaltNow();
   for(int i=0;i<ArraySize(actions);i++)
     {
      SubmitInputs(); InpAction=(ENUM_STR1_DEMO_HARNESS_ACTION)actions[i]; ht_answer=IDYES; StartNew(); Ticks(2);
      Check("action "+(string)actions[i]+": HALT stays, no request",g_governor.IsHaltDurable() && g_governor.IsHaltActive() && Requests()==1,ht_log);
     }
   if(!Ordered(t)) return;
   STR1_SetupPaths p; STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
   Unload(); FileDelete(p.journal,FILE_COMMON); CancelInputs(); ht_answer=IDYES;
   StartNew(); Ticks(2);
   Check("order records lost: HALT stored, nothing sent, told about the order",g_governor.IsHaltDurable() && Requests()==1 && ht_alert_count>=1,ht_log+ht_alerts);
   NewAccount(); STR1_BuildSetupPaths(STR1_FAULT_ROOT,g_key,p);
   Unload(); FileDelete(p.policy,FILE_COMMON); SubmitInputs(); ht_answer=IDYES; StartNew(); Ticks(2);
   Check("policy file missing: no order, not created again",Requests()==0 && FileText(p.policy)=="MISSING",ht_log);
  }

void OnStart()
  {
   g_run=(string)(long)TimeLocal();
   STR1_FaultReset();
   H01_Start();
   H02_Observe();
   H03_NotSubmitted();
   H04_Submit();
   H05_LossCap();
   H06_Connection();
   H07_Protect();
   H08_Cancel();
   H09_Reconcile();
   H10_Preflight();
   H11_Records();
   Unload();
   g_case="H12_simulation_complete";
   Check("no property was read that the simulated broker does not model",sim_unknown_property==0,(string)sim_unknown_property);
   // Read from the real terminal, not from the simulated broker.
   g_out+="SUMMARY | pass="+(string)g_pass+" fail="+(string)g_fail+
          " | orders_total="+(string)STR1_RealOrdersTotal()+" positions_total="+(string)STR1_RealPositionsTotal()+
          " account_login_present="+(STR1_RealLoginPresent()?"true":"false")+"\r\n";
   int h=FileOpen("STR1_HarnessActions_FaultInjectionTests.result.txt",FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h!=INVALID_HANDLE) { FileWriteString(h,g_out); FileClose(h); }
   Print("STR1 harness tests on the simulated broker: pass=",g_pass," fail=",g_fail);
  }
