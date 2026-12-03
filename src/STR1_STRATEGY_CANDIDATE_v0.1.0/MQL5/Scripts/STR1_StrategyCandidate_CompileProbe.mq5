//+------------------------------------------------------------------+
//| STR-01 candidate probe v0.1.0                                    |
//| Synthetic-only native MT5 checks. No broker orders are submitted. |
//+------------------------------------------------------------------+
#property strict
#property script_show_inputs

#include <STR1/Strategy/STR1_TickMomentumCandidate.mqh>

int g_pass=0;
int g_fail=0;

void Check(const string name,const bool condition)
  {
   if(condition)
     {
      g_pass++;
      PrintFormat("PASS  %s",name);
     }
   else
     {
      g_fail++;
      PrintFormat("FAIL  %s",name);
     }
  }

void BaseConfig(SSTR1CandidateConfig &config)
  {
   config.strategy_id="STR-01";
   config.strategy_version="0.1.0";
   config.parameter_set_id="SYNTHETIC-FIXTURE-01";
   config.expected_broker_profile_id="TICKMILL_DEMO";
   config.expected_instrument_profile_id="TICKMILL_DEMO_EURUSD";
   config.expected_symbol="EURUSD";
   config.lookback_changes=20;
   config.min_displacement_ticks=8.0;
   config.min_directional_persistence=0.70;
   config.max_spread_ticks=3.0;
   config.max_intertick_gap_ms=250;
   config.max_feature_horizon_ms=2500;
   config.max_quote_age_ms=1000;
   config.min_rms_mid_move_ticks=0.10;
   config.max_rms_mid_move_ticks=3.00;
   config.parameter_set_approved=false;
   config.parameter_approval_reference="";
   config.expected_net_edge_model_approved=false;
   config.expected_net_edge_model_id="";
   config.protective_exit_model_approved=false;
   config.protective_exit_model_id="";
  }

void BaseContext(SSTR1CandidateContext &context)
  {
   context.broker_profile_id="TICKMILL_DEMO";
   context.instrument_profile_id="TICKMILL_DEMO_EURUSD";
   context.symbol="EURUSD";
   context.source_run_id="SYNTHETIC-RUN-01";
   context.source_quote_sequence=100;
   context.quote_age_ms=50;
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
  }

void BaseFeatures(SFeatureSnapshot &features)
  {
   features.valid=true;
   features.invalid_reason="OK";
   features.latest_time_msc=1795000000123;
   features.lookback_elapsed_ms=2000;
   features.quote_age_ms=0;
   features.bid=1.10000;
   features.ask=1.10001;
   features.spread_price=0.00001;
   features.spread_ticks=1.0;
   features.displacement_price=0.00012;
   features.displacement_ticks=12.0;
   features.directional_persistence=0.80;
   features.velocity_ticks_per_second=6.0;
   features.rms_mid_move_ticks=0.50;
   features.max_intertick_gap_ms=100;
   features.sample_ticks=21;
  }

void TestBuyCandidate(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("BUY: positive displacement produces BUY candidate",decision.direction==STR1_SC_BUY);
   Check("BUY: candidate has deterministic non-empty signal identity",StringLen(decision.signal_id)>5);
   Check("BUY: unapproved models keep candidate research-only",
         decision.directional_candidate && !decision.risk_review_eligible);
  }

void TestSellCandidate(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);
   features.displacement_ticks=-12.0;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("SELL: negative displacement produces SELL candidate",decision.direction==STR1_SC_SELL);
  }

void TestFlatAndPersistence(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);
   features.displacement_ticks=7.99;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("FLAT: displacement below threshold is not a candidate",
         decision.status==STR1_SC_FLAT_RESULT && !decision.directional_candidate);
   BaseFeatures(features);
   features.directional_persistence=0.699;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("FLAT: persistence below threshold is not a candidate",
         decision.status==STR1_SC_FLAT_RESULT && !decision.directional_candidate);
  }

void TestMarketDataGates(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);

   context.live_quote_seen=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("data: priming/history without live quote blocks candidate",
         decision.reason_code=="WAITING_FOR_LIVE_QUOTE_EVENT");

   BaseContext(context);
   context.quote_age_ms=1001;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("data: stale quote blocks candidate",decision.reason_code=="STALE_QUOTE");

   BaseContext(context); context.collector_integrity_ok=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("data: collector integrity fault blocks candidate",
         decision.reason_code=="COLLECTOR_INTEGRITY_NOT_CONFIRMED");

   BaseContext(context); context.tick_flag_quality_reviewed=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("data: unreviewed tick flags block candidate",
         decision.reason_code=="TICK_FLAG_QUALITY_REVIEW_PENDING");

   BaseContext(context); context.symbol_synchronized=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("data: unsynchronised symbol blocks candidate",
         decision.reason_code=="SYMBOL_UNSYNCHRONIZED");
  }

void TestProfileAndPortfolioGates(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);

   context.symbol="EURUSDm";
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("profile: exact symbol mismatch blocks candidate",
         decision.reason_code=="PROFILE_OR_SYMBOL_MISMATCH");

   BaseContext(context); context.session_allowed=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("session: disallowed session blocks candidate",decision.reason_code=="SESSION_GATE");

   BaseContext(context); context.volatility_regime_allowed=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("regime: disallowed volatility regime blocks candidate",
         decision.reason_code=="VOLATILITY_REGIME_GATE");

   BaseContext(context); context.position_clear=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("position: active position or intent blocks candidate",
         decision.reason_code=="POSITION_OR_PENDING_INTENT_EXISTS");

   BaseContext(context); context.cooldown_elapsed=false;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("cooldown: active cooldown blocks candidate",decision.reason_code=="COOLDOWN_ACTIVE");
  }

void TestNumericalGates(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);

   features.spread_ticks=3.01;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("spread: above-limit spread blocks candidate",decision.reason_code=="SPREAD_GATE");

   BaseFeatures(features); features.max_intertick_gap_ms=251;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("gap: above-limit intertick gap blocks candidate",decision.reason_code=="INTERTICK_GAP_GATE");

   BaseFeatures(features); features.lookback_elapsed_ms=2501;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("horizon: above-limit feature horizon blocks candidate",
         decision.reason_code=="FEATURE_HORIZON_GATE");

   BaseFeatures(features); features.rms_mid_move_ticks=3.01;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("volatility: above-limit realised variation blocks candidate",
         decision.reason_code=="VOLATILITY_FEATURE_GATE");
  }

void TestApprovalBoundaryAndIdentity(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision first,second;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);
   STR1_EvaluateCandidate(features,context,config,first);
   STR1_EvaluateCandidate(features,context,config,second);
   Check("identity: identical source inputs produce identical signal IDs",
         first.signal_id==second.signal_id);
   Check("identity: signal ID includes the source run identity",
         StringFind(first.signal_id,context.source_run_id)>=0);

   config.parameter_set_approved=true;
   config.parameter_approval_reference="SYNTHETIC-APPROVAL-01";
   config.expected_net_edge_model_approved=true;
   config.expected_net_edge_model_id="SYNTHETIC-EDGE-MODEL-01";
   config.protective_exit_model_approved=true;
   config.protective_exit_model_id="SYNTHETIC-EXIT-MODEL-01";
   STR1_EvaluateCandidate(features,context,config,first);
   Check("approval: approved candidate may proceed to E2 risk review",
         first.risk_review_eligible &&
         first.reason_code=="RISK_REVIEW_READY_NOT_EXECUTION_APPROVAL");

   BaseConfig(config);
   config.parameter_set_approved=true;
   config.expected_net_edge_model_approved=true;
   config.protective_exit_model_approved=true;
   config.parameter_approval_reference="SYNTHETIC-APPROVAL-01";
   config.expected_net_edge_model_id="SYNTHETIC-EDGE-MODEL-01";
   config.protective_exit_model_id="SYNTHETIC-EXIT-MODEL-01";
   BaseFeatures(features);
   features.sample_ticks=config.lookback_changes;
   STR1_EvaluateCandidate(features,context,config,first);
   Check("lookback: mismatched feature-window size blocks candidate",
         first.reason_code=="FEATURE_LOOKBACK_MISMATCH");

   features.sample_ticks=config.lookback_changes+1;
   config.expected_net_edge_model_approved=false;
   STR1_EvaluateCandidate(features,context,config,first);
   Check("approval: missing net-edge approval blocks E2 readiness",
         !first.risk_review_eligible &&
         first.reason_code=="RESEARCH_ONLY_MODEL_APPROVALS_PENDING");
  }

void TestInvalidConfiguration(void)
  {
   SSTR1CandidateConfig config;
   SSTR1CandidateContext context;
   SFeatureSnapshot features;
   SSTR1CandidateDecision decision;
   BaseConfig(config); BaseContext(context); BaseFeatures(features);
   config.max_feature_horizon_ms=0;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("config: uncalibrated zero horizon fails closed",
         decision.status==STR1_SC_INVALID_CONFIG);

   BaseConfig(config);
   config.min_directional_persistence=1.01;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("config: persistence outside [0,1] fails closed",
         decision.status==STR1_SC_INVALID_CONFIG);

   BaseConfig(config);
   config.max_rms_mid_move_ticks=config.min_rms_mid_move_ticks;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("config: invalid realised-variation interval fails closed",
         decision.status==STR1_SC_INVALID_CONFIG);

   BaseConfig(config);
   config.parameter_set_approved=true;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("config: parameter approval without a reference fails closed",
         decision.status==STR1_SC_INVALID_CONFIG &&
         decision.reason_code=="PARAMETER_APPROVAL_REFERENCE_MISSING");

   BaseConfig(config);
   config.expected_net_edge_model_approved=true;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("config: edge approval without model identity fails closed",
         decision.status==STR1_SC_INVALID_CONFIG &&
         decision.reason_code=="NET_EDGE_MODEL_ID_MISSING");

   BaseConfig(config);
   config.protective_exit_model_approved=true;
   STR1_EvaluateCandidate(features,context,config,decision);
   Check("config: exit approval without model identity fails closed",
         decision.status==STR1_SC_INVALID_CONFIG &&
         decision.reason_code=="PROTECTIVE_EXIT_MODEL_ID_MISSING");
  }

void OnStart(void)
  {
   Print("STR-01 CANDIDATE PROBE v0.1.0 — SYNTHETIC DATA ONLY; NO BROKER ORDERS");
   TestBuyCandidate();
   TestSellCandidate();
   TestFlatAndPersistence();
   TestMarketDataGates();
   TestProfileAndPortfolioGates();
   TestNumericalGates();
   TestApprovalBoundaryAndIdentity();
   TestInvalidConfiguration();
   PrintFormat("STR-01 CANDIDATE TEST RESULT: passed=%d failed=%d",g_pass,g_fail);
   if(g_fail==0)
      Print("STR-01 CANDIDATE TESTS: ALL PASSED");
   else
      Print("STR-01 CANDIDATE TESTS: FAILURES PRESENT");
  }
