//+------------------------------------------------------------------+
//| STR1_StrategySignal_FaultInjectionTests.mq5                      |
//| OFFLINE TEST ONLY. Runs the signal gate against the answers of   |
//| the Python reference model, and passes accepted TEST signals on  |
//| to the production governor and adapter on a SIMULATED broker.    |
//| The signals are made up. This is no strategy and no evidence of  |
//| how a broker behaves.                                            |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "Offline tests of the strategy signal gate. No real trade calls."

#define STR1_FAULT_INJECTION
#include <STR1/Execution/STR1_FakeBroker.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>
#include <STR1/Execution/STR1_FaultTestAccount.mqh>
#include <STR1/Execution/STR1_StrategySignal.mqh>
#include <STR1/Execution/STR1_StrategySignalVectors.mqh>

string g_out="",g_case="";
int    g_pass=0,g_fail=0;
void Check(const string what,const bool ok,const string detail="")
  {
   if(ok) g_pass++; else g_fail++;
   string line=detail;
   StringReplace(line,"\r",""); StringReplace(line,"\n"," / "); StringReplace(line,"|",",");
   g_out+=(ok?"PASS":"FAIL")+" | "+g_case+" | "+what+(line!=""?" | "+line:"")+"\r\n";
  }

//--- the reference model's answers ------------------------------------------------
void G01_Vectors(void)
  {
   g_case="G01_same_answers_as_the_reference_model";
   CSTR1SignalGate gate;
   int wrong=0,answers=0,accepted=0; string first="";
   for(int i=0;i<ArraySize(g_str1_signal_vectors);i++)
     {
      string f[],got="";
      int n=StringSplit(g_str1_signal_vectors[i],'|',f);
      if(f[0]=="C" && n==9)
         got=(gate.Configure(f[1],f[2],f[3],StringToDouble(f[4]),StringToInteger(f[5]),
                             StringToInteger(f[6]),StringToInteger(f[7]))?"1":"0");
      else if(f[0]=="S" && n==3) got=(gate.Start(StringToInteger(f[1]))?"1":"0");
      else if(f[0]=="Q" && n==3) { gate.OnQuote(StringToInteger(f[1])); got="1"; }
      else if(f[0]=="A" && n==18)
        {
         STR1_StrategySignal s;
         s.strategy_id=f[1]; s.strategy_version=f[2]; s.signal_id=f[3]; s.symbol=f[4];
         s.side=(ENUM_STR1_SIDE)(int)StringToInteger(f[5]);
         s.cause_time_msc=StringToInteger(f[6]); s.signal_time_msc=StringToInteger(f[7]);
         s.valid_until_msc=StringToInteger(f[8]);
         s.trigger_price=StringToDouble(f[9]); s.limit_price=StringToDouble(f[10]);
         s.stop_loss_price=StringToDouble(f[11]); s.take_profit_price=StringToDouble(f[12]);
         bool ok=gate.Accept(s,StringToDouble(f[13]),StringToDouble(f[14]),StringToInteger(f[15]),
                             StringToInteger(f[16]),got);
         answers++;
         if(ok) accepted++;
         if(ok!=(got=="")) got="RETURN_VALUE_AND_REASON_DISAGREE";
        }
      else got="LINE_NOT_UNDERSTOOD";
      if(got!=f[n-1]) { wrong++; if(first=="") first="line "+(string)i+" got "+got+" expected "+f[n-1]; }
     }
   Check("every line read",ArraySize(g_str1_signal_vectors)==STR1_SIGNAL_VECTORS && answers>300,(string)answers);
   Check("accepted and refused signals both occur",accepted>20 && answers-accepted>200,(string)accepted);
   Check("all answers equal",wrong==0,(string)wrong+" "+first);
  }

//--- fixtures on the simulated broker ---------------------------------------------
CSTR1AccountRiskGovernor     *g_gov=NULL;
CSTR1PendingOrderJournal     *g_jour=NULL;
CSTR1PendingStopLimitAdapter g_pending;
CSTR1SignalGate      g_gate;
STR1_StrategySignal  g_signal;
STR1_SignalOrderSettings g_settings;
STR1_TradeIntent     g_intent;
STR1_RiskPolicy      g_policy;
STR1_RiskDecision    g_decision;
STR1_ExecutionReport g_report;
string g_key="",g_reason="";
long   g_now=0;

bool Restart(void)
  {
   if(CheckPointer(g_gov)==POINTER_DYNAMIC) delete g_gov;
   if(CheckPointer(g_jour)==POINTER_DYNAMIC) delete g_jour;
   g_gov=new CSTR1AccountRiskGovernor;
   g_jour=new CSTR1PendingOrderJournal;
   string r="";
   return(g_gov.InitForFaultTest(g_key,g_reason) && g_jour.InitForFaultTest(g_key,g_reason) &&
          g_gov.UseChart("SG_CHART","EURUSD",880012,2.0,r));
  }
void Signal(const ENUM_STR1_SIDE side)
  {
   ZeroMemory(g_signal);
   g_signal.strategy_id="TEST_STRATEGY"; g_signal.strategy_version="1.0.0"; g_signal.symbol="EURUSD";
   g_signal.side=side;
   g_signal.cause_time_msc=g_now-1000; g_signal.signal_time_msc=g_now; g_signal.valid_until_msc=g_now+240000;
   double d=(side==STR1_SIDE_BUY?1.0:-1.0),from=(side==STR1_SIDE_BUY?1.10010:1.10000);
   g_signal.trigger_price=NormalizeDouble(from+d*0.00040,5);
   g_signal.limit_price=NormalizeDouble(from+d*0.00030,5);
   g_signal.stop_loss_price=NormalizeDouble(from-d*0.00110,5);
   g_signal.take_profit_price=NormalizeDouble(from+d*0.00190,5);
   g_signal.signal_id=STR1_SignalId("TEST_STRATEGY","1.0.0","EURUSD",side,g_signal.cause_time_msc);
  }
bool Gate(void) // as after a start of the host
  {
   return(g_gate.Configure("TEST_STRATEGY","1.0.0","EURUSD",0.00001,5000,60000,0) && g_gate.Start(g_now-60000));
  }
bool Accept(void) { return g_gate.Accept(g_signal,1.10000,1.10010,g_now,g_now,g_reason); }
bool Build(void)  { return g_gate.BuildIntent(g_settings,g_intent,g_reason); }
bool Reserve(void) { return g_gov.EvaluateAndReserve(g_intent,g_policy,g_decision,g_reason); }
bool Submit(void) { return g_pending.SubmitPendingStopLimitOnce(g_intent,g_policy,g_decision,g_gov,g_jour,g_report,g_reason); }
bool Account(const string name,const ENUM_STR1_SIDE side)
  {
   STR1_FaultReset();
   SimReset();
   string seed="SG"+(string)(long)TimeLocal()+name;
   bool ok=STR1_FaultEstablish(seed,g_reason);
   g_key=STR1_FaultUseAccount(seed);
   sim_company=g_str1_test_identity.company; sim_server=g_str1_test_identity.server;
   sim_currency=g_str1_test_identity.currency; sim_login=g_str1_test_identity.login;
   STR1_FaultPolicy(g_policy);
   g_str1_faults.sim_identity=0;
   g_settings.magic_number=880012; g_settings.requested_volume=0.01;
   g_settings.max_risk_account_currency=5.0; g_settings.max_spread_points=30; g_settings.max_quote_age_seconds=30;
   g_now=(long)TimeTradeServer()*1000;
   ok=(ok && Restart() && Gate());
   Signal(side);
   if(!ok) Check("prepare",false,g_reason);
   return ok;
  }

void G02_Handover(void)
  {
   g_case="G02_what_was_checked_is_what_is_handed_over";
   if(!Account("H",STR1_SIDE_BUY)) return;
   Check("nothing accepted: no intent",!Build() && g_reason=="NO_ACCEPTED_SIGNAL" && StringLen(g_intent.intent_id)==0,g_reason);
   Check("accepted",Accept(),g_reason);
   STR1_StrategySignal before=g_signal;
   g_signal.stop_loss_price=1.00000; g_signal.trigger_price=1.20000; g_signal.side=STR1_SIDE_SELL;
   Check("later changes by the caller have no effect",Build() && g_intent.stop_loss_price==before.stop_loss_price &&
         g_intent.pending_trigger_price==before.trigger_price && g_intent.pending_limit_price==before.limit_price &&
         g_intent.take_profit_price==before.take_profit_price && g_intent.side==STR1_SIDE_BUY,g_reason);
   Check("identity, life and host values",g_intent.intent_id==before.signal_id && g_intent.strategy_id=="TEST_STRATEGY" &&
         g_intent.strategy_version=="1.0.0" && g_intent.symbol=="EURUSD" && g_intent.entry_kind==STR1_ENTRY_STOP_LIMIT &&
         (long)g_intent.pending_expiration*1000==before.valid_until_msc && g_intent.requested_volume==0.01 &&
         g_intent.magic_number==880012 && g_intent.max_risk_account_currency==5.0);
   Check("one intent per accepted signal",!Build() && g_reason=="NO_ACCEPTED_SIGNAL",g_reason);
   Signal(STR1_SIDE_SELL);
   bool sell=Accept(); g_signal=before;
   Check("a refusal withdraws an accepted signal",sell && !Accept() && g_reason=="DUPLICATE_SIGNAL" && !Build(),g_reason);
   Signal(STR1_SIDE_BUY); g_signal.stop_loss_price=MathArcsin(2.0);
   Check("not a number is refused",Gate() && !Accept() && g_reason=="STATIC_GEOMETRY_PRICE_MISSING_OR_INVALID",g_reason);
   Check("id is safe and fits the order comment",STR1_IsSafeToken(before.signal_id,8,24));
  }
void G03_Governor(void)
  {
   g_case="G03_governor_and_adapter_on_the_simulated_broker";
   for(int side=0;side<2;side++)
     {
      string name=(side==0?"buy: ":"sell: ");
      if(!Account(name,(ENUM_STR1_SIDE)side)) continue;
      Check(name+"gate passes",Accept() && Build(),g_reason);
      STR1_TradeIntent intent=g_intent;
      Check(name+"governor reserves",Reserve(),g_reason);
      Check(name+"one order, as proposed",Submit() && sim_entry_requests==1 && ArraySize(sim_orders)==1 &&
            sim_orders[0].type==(side==0?ORDER_TYPE_BUY_STOP_LIMIT:ORDER_TYPE_SELL_STOP_LIMIT) &&
            sim_orders[0].price==g_signal.trigger_price && sim_orders[0].stoplimit==g_signal.limit_price &&
            sim_orders[0].sl==g_signal.stop_loss_price && sim_orders[0].tp==g_signal.take_profit_price &&
            (long)sim_orders[0].expiration*1000==g_signal.valid_until_msc,g_reason);
      string comment=(ArraySize(sim_orders)==1?sim_orders[0].comment:"NO_ORDER");
      Check(name+"the whole id is in the order comment",comment=="S1_"+g_signal.signal_id,comment);
      Check(name+"gate refuses the repeat",!Accept() && g_reason=="DUPLICATE_SIGNAL",g_reason);
      // A restarted host has an empty gate. The governor still stops the same signal.
      g_intent=intent;
      Check(name+"after a restart the governor refuses it",Restart() && !Reserve() && sim_entry_requests==1,g_reason);
     }
  }
void G04_NoWayAround(void)
  {
   g_case="G04_the_governor_keeps_the_last_word";
   if(!Account("HALT",STR1_SIDE_BUY)) return;
   string r="";
   bool halt=g_gov.EnableMasterKillSwitch("SIGNAL_TEST",r);
   Check("HALT: gate may pass, governor refuses",halt && Accept() && Build() && !Reserve() && !Submit() && sim_entry_requests==0,g_reason);
   Check("the refusal does not free the signal",!Accept() && g_reason=="DUPLICATE_SIGNAL" && g_gov.IsHaltActive(),g_reason);
   if(!Account("RISK",STR1_SIDE_BUY)) return;
   g_settings.max_risk_account_currency=0.01;
   Check("risk too large: refused, no HALT",Accept() && Build() && !Reserve() && sim_entry_requests==0 && !g_gov.IsHaltActive(),g_reason);
   if(!Account("REJECT",STR1_SIDE_BUY)) return;
   sim_answer=SIM_REJECT;
   Check("broker rejection uses the signal up",Accept() && Build() && Reserve() && !Submit() && !Accept() &&
         g_reason=="DUPLICATE_SIGNAL" && sim_entry_requests==1,g_reason);
   if(!Account("SILENT",STR1_SIDE_BUY)) return;
   sim_answer=SIM_TIMEOUT_NOT_DONE;
   Check("no usable answer: HALT, never sent again",Accept() && Build() && Reserve() && !Submit() && g_gov.IsHaltActive() &&
         !Accept() && !Submit() && sim_entry_requests==1,g_reason);
   Check("no property was read that the simulated broker does not model",sim_unknown_property==0,(string)sim_unknown_property);
  }

void OnStart()
  {
   if(MQLInfoInteger(MQL_TESTER)) { g_case="PRE"; Check("not in tester",false); }
   G01_Vectors();
   G02_Handover();
   G03_Governor();
   G04_NoWayAround();
   if(CheckPointer(g_gov)==POINTER_DYNAMIC) delete g_gov;
   if(CheckPointer(g_jour)==POINTER_DYNAMIC) delete g_jour;
   g_out+="SUMMARY | pass="+(string)g_pass+" fail="+(string)g_fail+
          " | orders_total="+(string)STR1_RealOrdersTotal()+" positions_total="+(string)STR1_RealPositionsTotal()+
          " account_login_present="+(STR1_RealLoginPresent()?"true":"false")+"\r\n";
   int h=FileOpen("STR1_StrategySignal_FaultInjectionTests.result.txt",FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h!=INVALID_HANDLE) { FileWriteString(h,g_out); FileClose(h); }
   Print("STR1 signal gate tests: pass=",g_pass," fail=",g_fail);
  }
