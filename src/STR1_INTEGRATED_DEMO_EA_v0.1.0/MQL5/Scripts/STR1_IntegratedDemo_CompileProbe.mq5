//+------------------------------------------------------------------+
//| STR1_IntegratedDemo_CompileProbe.mq5                              |
//| Synthetic STR-01 -> TradeIntent bridge probe; never submits orders.|
//+------------------------------------------------------------------+
#property strict
#property version "1.010"
#property script_show_inputs
#property description "E3 integration contract probe. Synthetic data only; no broker orders."

#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <STR1/Strategy/STR1_TickMomentumCandidate.mqh>
#include <STR1/Integration/STR1_CandidateTradeIntentBridge.mqh>

int g_pass=0;
int g_fail=0;

void Check(const string name,const bool condition)
  {
   if(condition) { g_pass++; Print("PASS ",name); }
   else          { g_fail++; Print("FAIL ",name); }
  }

void MakeFixture(const bool buy,
                 SSTR1CandidateConfig &config,
                 SSTR1CandidateContext &context,
                 SFeatureSnapshot &features,
                 SSTR1IntentEnvelope &envelope)
  {
   config.strategy_id="STR1";
   config.strategy_version="0.1.0";
   config.parameter_set_id="PARAM-SYNTHETIC-01";
   config.expected_broker_profile_id="TICKMILL-DEMO";
   config.expected_instrument_profile_id="EURUSD-TEST";
   config.expected_symbol="EURUSD";
   config.lookback_changes=4;
   config.min_displacement_ticks=2.0;
   config.min_directional_persistence=0.60;
   config.max_spread_ticks=15.0;
   config.max_intertick_gap_ms=1000;
   config.max_feature_horizon_ms=5000;
   config.max_quote_age_ms=500;
   config.min_rms_mid_move_ticks=0.1;
   config.max_rms_mid_move_ticks=2.0;
   config.parameter_set_approved=true;
   config.parameter_approval_reference="OWNER-SYNTHETIC-APPROVAL";
   config.expected_net_edge_model_approved=true;
   config.expected_net_edge_model_id="EDGE-SYNTHETIC-01";
   config.protective_exit_model_approved=true;
   config.protective_exit_model_id="EXIT-SYNTHETIC-01";

   context.broker_profile_id="TICKMILL-DEMO";
   context.instrument_profile_id="EURUSD-TEST";
   context.symbol="EURUSD";
   context.source_run_id="RUN-SYN-01";
   context.source_quote_sequence=42;
   context.quote_age_ms=100;
   context.evaluation_enabled=true;
   context.terminal_connected=true;
   context.live_quote_seen=true;
   context.symbol_synchronized=true;
   context.collector_integrity_ok=true;
   context.tick_flag_quality_reviewed=true;
   context.session_allowed=true;
   context.volatility_regime_allowed=true;
   context.position_clear=true;
   context.cooldown_elapsed=true;

   features.valid=true;
   features.invalid_reason="OK";
   features.latest_time_msc=(long)TimeTradeServer()*1000;
   features.lookback_elapsed_ms=1000;
   features.quote_age_ms=100;
   features.bid=1.10000;
   features.ask=1.10010;
   features.spread_price=0.00010;
   features.spread_ticks=10.0;
   features.displacement_price=(buy?0.00005:-0.00005);
   features.displacement_ticks=(buy?5.0:-5.0);
   features.directional_persistence=0.80;
   features.velocity_ticks_per_second=(buy?5.0:-5.0);
   features.rms_mid_move_ticks=0.5;
   features.max_intertick_gap_ms=250;
   features.sample_ticks=5;

   envelope.demo_profile_verified=true;
   envelope.owner_risk_input_approved=true;
   envelope.risk_input_approval_reference="OWNER-SYNTHETIC-APPROVAL";
   envelope.cost_model_approved=true;
   envelope.cost_model_id="COST-SYNTHETIC-01";
   envelope.trade_tick_size=0.00001;
   envelope.magic_number=910001;
   envelope.requested_volume_lots=0.01;
   envelope.stop_loss_price=(buy?1.09900:1.10100);
   envelope.take_profit_price=(buy?1.10100:1.09900);
   envelope.max_risk_account_currency=5.0;
   envelope.max_spread_points=30;
   envelope.max_quote_age_seconds=2;
   envelope.created_at=TimeTradeServer();
   envelope.expires_at=envelope.created_at+10;
  }

bool EvaluateFixture(const bool buy,
                    SSTR1CandidateConfig &config,
                    SSTR1CandidateContext &context,
                    SFeatureSnapshot &features,
                    SSTR1IntentEnvelope &envelope,
                    SSTR1CandidateDecision &candidate)
  {
   MakeFixture(buy,config,context,features,envelope);
   STR1_EvaluateCandidate(features,context,config,candidate);
   return(candidate.status==STR1_SC_DIRECTIONAL_CANDIDATE);
  }

void TestBuySellAndIdempotency(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1IntentEnvelope envelope;
   SSTR1CandidateDecision candidate;
   STR1_TradeIntent a,b;
   SSTR1IntentBridgeResult ra,rb;

   bool buy_candidate=EvaluateFixture(true,config,context,features,envelope,candidate);
   bool buy_built=STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,a,ra);
   Check("BUY maps to held TradeIntent",buy_candidate && buy_built &&
         a.side==STR1_SIDE_BUY && a.symbol=="EURUSD" && ra.prepared && !ra.route_permitted);
   Check("Bid/Ask and source timestamp are preserved",
         a.reference_bid==features.bid && a.reference_ask==features.ask &&
         a.source_quote_time_msc==features.latest_time_msc);
   Check("Protective stop and risk ceiling are mapped",
         a.stop_loss_price==envelope.stop_loss_price &&
         a.max_risk_account_currency==envelope.max_risk_account_currency);
   Check("Intent id satisfies E2 safe token",STR1_IsSafeToken(a.intent_id,6,48));
   Check("Bridge retains profile, source sequence and approval identities",
         ra.broker_profile_id==context.broker_profile_id &&
         ra.instrument_profile_id==context.instrument_profile_id &&
         ra.exact_symbol==context.symbol &&
         ra.source_run_id==context.source_run_id &&
         ra.source_quote_sequence==context.source_quote_sequence &&
         ra.parameter_set_id==config.parameter_set_id &&
         ra.parameter_approval_reference==config.parameter_approval_reference &&
         ra.expected_net_edge_model_id==config.expected_net_edge_model_id &&
         ra.protective_exit_model_id==config.protective_exit_model_id);

   bool repeat=STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,b,rb);
   Check("Repeated source signal creates the same intent id",
         repeat && a.intent_id==b.intent_id);

   bool sell_candidate=EvaluateFixture(false,config,context,features,envelope,candidate);
   bool sell_built=STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,b,rb);
   Check("SELL maps to held TradeIntent",sell_candidate && sell_built &&
         b.side==STR1_SIDE_SELL && !rb.route_permitted);
  }

void TestApprovalAndContextBlocks(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1IntentEnvelope envelope;
   SSTR1CandidateDecision candidate;
   STR1_TradeIntent intent;
   SSTR1IntentBridgeResult result;

   EvaluateFixture(true,config,context,features,envelope,candidate);
   config.expected_net_edge_model_approved=false;
   STR1_EvaluateCandidate(features,context,config,candidate);
   Check("Missing net-edge approval blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.cost_model_approved=false;
   Check("Missing cost-model approval blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.demo_profile_verified=false;
   Check("Unverified DEMO profile blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.owner_risk_input_approved=false;
   Check("Unapproved risk inputs block intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   context.tick_flag_quality_reviewed=false;
   Check("Unreviewed tick flags block intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   context.quote_age_ms=1000;
   Check("Stale source quote blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));
  }

void TestLiveQuoteRequiredAtBridge(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1IntentEnvelope envelope;
   SSTR1CandidateDecision candidate;
   STR1_TradeIntent intent;
   SSTR1IntentBridgeResult result;

   bool candidate_ok=EvaluateFixture(true,config,context,features,envelope,candidate);
   context.live_quote_seen=false;
   bool built=STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result);
   Check("Bridge rejects pre-arm or missing live quote",candidate_ok && !built &&
         result.reason_code=="CANDIDATE_CONTEXT_GATE_FAILED");
  }

void TestExecutionEnvelopeBlocks(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1IntentEnvelope envelope;
   SSTR1CandidateDecision candidate;
   STR1_TradeIntent intent;
   SSTR1IntentBridgeResult result;

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.magic_number=0;
   Check("Zero Magic Number blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.requested_volume_lots=0.02;
   Check("Volume above 0.01 lot hard ceiling blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.stop_loss_price=features.bid;
   Check("BUY stop not below Bid blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.take_profit_price=features.ask;
   Check("BUY target not above Ask blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.trade_tick_size=0.00003;
   Check("Non-tick-aligned stop blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.max_quote_age_seconds=31;
   Check("Quote-age envelope above E2 ceiling blocks intent",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));

   EvaluateFixture(true,config,context,features,envelope,candidate);
   envelope.expires_at=envelope.created_at;
   Check("Expired intent blocks intent creation",
         !STR1_BuildTradeIntentFromCandidate(candidate,config,context,features,envelope,intent,result));
  }

void OnStart(void)
  {
   Print("STR1 INTEGRATED DEMO E3 PROBE v0.1.0 - SYNTHETIC DATA ONLY; NO BROKER ORDERS");
   if(TimeTradeServer()<=0)
     {
      Print("STR1 INTEGRATED DEMO E3 PROBE BLOCKED: server time unavailable");
      return;
     }
   TestBuySellAndIdempotency();
   TestApprovalAndContextBlocks();
   TestLiveQuoteRequiredAtBridge();
   TestExecutionEnvelopeBlocks();
   Check("E3 submission switch remains hard-disabled",!STR1_E3_DemoSubmissionEnabled());
   PrintFormat("STR1 INTEGRATED DEMO E3 RESULT: passed=%d failed=%d",g_pass,g_fail);
   if(g_fail==0)
      Print("STR1 INTEGRATED DEMO E3 TESTS: ALL PASSED - SUBMISSION DISABLED");
   else
      Print("STR1 INTEGRATED DEMO E3 TESTS: FAILURES PRESENT");
  }
//+------------------------------------------------------------------+
