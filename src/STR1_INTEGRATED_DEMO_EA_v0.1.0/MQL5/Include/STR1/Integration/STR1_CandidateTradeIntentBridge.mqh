#ifndef STR1_CANDIDATE_TRADE_INTENT_BRIDGE_MQH
#define STR1_CANDIDATE_TRADE_INTENT_BRIDGE_MQH

#include <STR1/Strategy/STR1_TickMomentumCandidate.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>

// E3 integration increment 0.1. This source is intentionally non-submitting.
// Do not unlock until E0/E1/E2 runtime, replay and strategy approval gates pass.
#define STR1_E3_DEMO_SUBMISSION_ENABLED false

enum ENUM_STR1_INTENT_BRIDGE_STATUS
  {
   STR1_IB_BLOCKED=0,
   STR1_IB_PREPARED_HELD=1
  };

struct SSTR1IntentEnvelope
  {
   bool     demo_profile_verified;
   bool     owner_risk_input_approved;
   string   risk_input_approval_reference;
   bool     cost_model_approved;
   string   cost_model_id;
   double   trade_tick_size;
   ulong    magic_number;
   double   requested_volume_lots;
   double   stop_loss_price;
   double   take_profit_price;
   double   max_risk_account_currency;
   int      max_spread_points;
   int      max_quote_age_seconds;
   datetime created_at;
   datetime expires_at;
  };

struct SSTR1IntentBridgeResult
  {
   ENUM_STR1_INTENT_BRIDGE_STATUS status;
   bool     prepared;
   bool     route_permitted;
   string   signal_id;
   string   intent_id;
   string   broker_profile_id;
   string   instrument_profile_id;
   string   exact_symbol;
   string   source_run_id;
   ulong    source_quote_sequence;
   string   parameter_set_id;
   string   parameter_approval_reference;
   string   expected_net_edge_model_id;
   string   protective_exit_model_id;
   string   cost_model_id;
   string   risk_input_approval_reference;
   string   reason_code;
   string   reason;
  };

void STR1_ClearIntentBridgeResult(SSTR1IntentBridgeResult &result)
  {
   result.status=STR1_IB_BLOCKED;
   result.prepared=false;
   result.route_permitted=false;
   result.signal_id="";
   result.intent_id="";
   result.broker_profile_id="";
   result.instrument_profile_id="";
   result.exact_symbol="";
   result.source_run_id="";
   result.source_quote_sequence=0;
   result.parameter_set_id="";
   result.parameter_approval_reference="";
   result.expected_net_edge_model_id="";
   result.protective_exit_model_id="";
   result.cost_model_id="";
   result.risk_input_approval_reference="";
   result.reason_code="NOT_EVALUATED";
   result.reason="Intent bridge has not been evaluated.";
  }

void STR1_ClearTradeIntent(STR1_TradeIntent &intent)
  {
   intent.intent_id="";
   intent.strategy_id="";
   intent.strategy_version="";
   intent.symbol="";
   intent.side=STR1_SIDE_BUY;
   intent.magic_number=0;
   intent.requested_volume=0.0;
   intent.reference_bid=0.0;
   intent.reference_ask=0.0;
   intent.source_quote_time_msc=0;
   intent.stop_loss_price=0.0;
   intent.take_profit_price=0.0;
   intent.max_risk_account_currency=0.0;
   intent.max_spread_points=0;
   intent.max_quote_age_seconds=0;
   intent.created_at=0;
   intent.expires_at=0;
  }

// Deterministic 64-bit FNV-style digest of the full candidate signal identity.
// This is an idempotency label, not authentication. A collision is handled
// conservatively by E2 duplicate-intent rejection.
string STR1_IntentIdFromSignal(const string signal_id)
  {
   ulong hash=1469598103934665603;
   for(int i=0;i<StringLen(signal_id);i++)
     {
      hash^=(ulong)StringGetCharacter(signal_id,i);
      hash*=1099511628211;
     }
   return(StringFormat("S1_%I64u",hash));
  }

bool STR1_E3_DemoSubmissionEnabled(void)
  {
   return(STR1_E3_DEMO_SUBMISSION_ENABLED);
  }

bool STR1_IntentPriceAligned(const double price,const double tick_size)
  {
   if(!MathIsValidNumber(price) || !MathIsValidNumber(tick_size) ||
      price<=0.0 || tick_size<=0.0)
      return(false);
   double units=price/tick_size;
   return(MathIsValidNumber(units) &&
          MathAbs(units-MathRound(units))<=1e-6);
}

// Map an already-approved STR-01 candidate to the existing E1/E2 contract.
// This routine does not initialize E2, reserve risk, submit broker requests,
// close positions, or enable terminal trading.
bool STR1_BuildTradeIntentFromCandidate(
   const SSTR1CandidateDecision &candidate,
   const SSTR1CandidateConfig &config,
   const SSTR1CandidateContext &context,
   const SFeatureSnapshot &features,
   const SSTR1IntentEnvelope &envelope,
   STR1_TradeIntent &intent,
   SSTR1IntentBridgeResult &result)
  {
   STR1_ClearTradeIntent(intent);
   STR1_ClearIntentBridgeResult(result);

   string reason="";
   if(!STR1_CandidateConfigValid(config,reason))
     {
      result.reason_code="CANDIDATE_CONFIG_INVALID";
      result.reason=reason;
      return(false);
     }
   if(!STR1_CandidateFeaturesValid(features,reason))
     {
      result.reason_code="CANDIDATE_FEATURES_INVALID";
      result.reason=reason;
      return(false);
     }
   if(candidate.status!=STR1_SC_DIRECTIONAL_CANDIDATE ||
      !candidate.directional_candidate ||
      (candidate.direction!=STR1_SC_BUY && candidate.direction!=STR1_SC_SELL) ||
      candidate.signal_id=="")
     {
      result.reason_code="NO_VALID_DIRECTIONAL_CANDIDATE";
      result.reason="Only a non-empty BUY or SELL candidate may be converted to an intent.";
      return(false);
     }
   if(!candidate.risk_review_eligible ||
      candidate.reason_code!="RISK_REVIEW_READY_NOT_EXECUTION_APPROVAL" ||
      !config.parameter_set_approved ||
      !config.expected_net_edge_model_approved ||
      !config.protective_exit_model_approved)
     {
      result.reason_code="STRATEGY_MODEL_APPROVALS_INCOMPLETE";
      result.reason="Parameter, net-edge and protective-exit approvals are all required.";
      return(false);
     }
   if(context.broker_profile_id!=config.expected_broker_profile_id ||
      context.instrument_profile_id!=config.expected_instrument_profile_id ||
      context.symbol!=config.expected_symbol ||
      !STR1_CandidateTokenValid(context.source_run_id) ||
      context.source_quote_sequence==0)
     {
      result.reason_code="MARKET_PROFILE_OR_SOURCE_IDENTITY_MISMATCH";
      result.reason="The broker, instrument, exact symbol or source quote identity is not bound to this candidate.";
      return(false);
     }
   if(!context.evaluation_enabled || !context.live_quote_seen || !context.terminal_connected ||
      !context.symbol_synchronized || !context.collector_integrity_ok ||
      !context.tick_flag_quality_reviewed || !context.session_allowed ||
      !context.volatility_regime_allowed || !context.position_clear ||
      !context.cooldown_elapsed)
     {
      result.reason_code="CANDIDATE_CONTEXT_GATE_FAILED";
      result.reason="At least one live-data, session, regime, exposure or cooldown gate is false.";
      return(false);
     }
   if(context.quote_age_ms<0 ||
      context.quote_age_ms>config.max_quote_age_ms ||
      envelope.max_quote_age_seconds<1 ||
      envelope.max_quote_age_seconds>30 ||
      context.quote_age_ms>(long)envelope.max_quote_age_seconds*1000)
     {
      result.reason_code="QUOTE_AGE_OUTSIDE_EXECUTION_ENVELOPE";
      result.reason="The source quote is older than the candidate or E1/E2 execution envelope permits.";
      return(false);
     }
   if(!TerminalInfoInteger(TERMINAL_CONNECTED) ||
      AccountInfoInteger(ACCOUNT_LOGIN)<=0 ||
      AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
      !envelope.demo_profile_verified ||
      !envelope.owner_risk_input_approved ||
      !STR1_IsSafeToken(envelope.risk_input_approval_reference,3,48) ||
      !envelope.cost_model_approved ||
      !STR1_IsSafeToken(envelope.cost_model_id,3,32))
     {
      result.reason_code="DEMO_RISK_OR_COST_APPROVAL_MISSING";
      result.reason="An owner-verified DEMO profile, risk-input approval and explicit cost-model approval are required.";
      return(false);
     }
   if(envelope.magic_number==0 ||
      !MathIsValidNumber(envelope.requested_volume_lots) ||
      envelope.requested_volume_lots<=0.0 ||
      envelope.requested_volume_lots>0.01 ||
      !MathIsValidNumber(envelope.max_risk_account_currency) ||
      envelope.max_risk_account_currency<=0.0 ||
      !MathIsValidNumber(envelope.take_profit_price) ||
      envelope.take_profit_price<0.0 ||
      envelope.max_spread_points<=0 ||
      !STR1_IntentPriceAligned(envelope.stop_loss_price,envelope.trade_tick_size) ||
      (envelope.take_profit_price>0.0 &&
       !STR1_IntentPriceAligned(envelope.take_profit_price,envelope.trade_tick_size)))
     {
      result.reason_code="EXECUTION_ENVELOPE_INVALID";
      result.reason="Magic, volume, risk, spread or tick-aligned protective prices are invalid.";
      return(false);
     }
   if(!MathIsValidNumber(features.bid) || !MathIsValidNumber(features.ask) ||
      features.bid<=0.0 || features.ask<features.bid)
     {
      result.reason_code="EXECUTABLE_REFERENCE_QUOTE_INVALID";
      result.reason="A valid reference Bid/Ask pair is required.";
      return(false);
     }

   if(candidate.direction==STR1_SC_BUY)
     {
      if(features.displacement_ticks<=0.0 ||
         envelope.stop_loss_price>=features.bid ||
         (envelope.take_profit_price>0.0 && envelope.take_profit_price<=features.ask))
        {
         result.reason_code="BUY_DIRECTION_OR_PROTECTIVE_PRICE_INVALID";
         result.reason="BUY requires positive displacement, a stop below Bid and an optional target above Ask.";
         return(false);
        }
     }
   else
     {
      if(features.displacement_ticks>=0.0 ||
         envelope.stop_loss_price<=features.ask ||
         (envelope.take_profit_price>0.0 && envelope.take_profit_price>=features.bid))
        {
         result.reason_code="SELL_DIRECTION_OR_PROTECTIVE_PRICE_INVALID";
         result.reason="SELL requires negative displacement, a stop above Ask and an optional target below Bid.";
         return(false);
        }
     }

   datetime now=TimeTradeServer();
   if(now<=0 || envelope.created_at<=0 ||
      envelope.created_at>now+1 ||
      envelope.expires_at<=now ||
      envelope.expires_at<=envelope.created_at ||
      envelope.expires_at-envelope.created_at>30 ||
      features.latest_time_msc<=0 ||
      features.latest_time_msc>(long)now*1000+1000)
     {
      result.reason_code="INTENT_TIME_OR_QUOTE_TIMESTAMP_INVALID";
      result.reason="Server time, source quote timestamp or short intent expiry is invalid.";
      return(false);
     }

   string intent_id=STR1_IntentIdFromSignal(candidate.signal_id);
   if(!STR1_IsSafeToken(intent_id,6,48))
     {
      result.reason_code="INTENT_ID_INVALID";
      result.reason="The deterministic candidate identity did not produce a valid E2 intent token.";
      return(false);
     }

   intent.intent_id=intent_id;
   intent.strategy_id=config.strategy_id;
   intent.strategy_version=config.strategy_version;
   intent.symbol=context.symbol;
   intent.side=(candidate.direction==STR1_SC_BUY?STR1_SIDE_BUY:STR1_SIDE_SELL);
   intent.magic_number=envelope.magic_number;
   intent.requested_volume=envelope.requested_volume_lots;
   intent.reference_bid=features.bid;
   intent.reference_ask=features.ask;
   intent.source_quote_time_msc=features.latest_time_msc;
   intent.stop_loss_price=envelope.stop_loss_price;
   intent.take_profit_price=envelope.take_profit_price;
   intent.max_risk_account_currency=envelope.max_risk_account_currency;
   intent.max_spread_points=envelope.max_spread_points;
   intent.max_quote_age_seconds=envelope.max_quote_age_seconds;
   intent.created_at=envelope.created_at;
   intent.expires_at=envelope.expires_at;

   result.status=STR1_IB_PREPARED_HELD;
   result.prepared=true;
   result.route_permitted=STR1_E3_DemoSubmissionEnabled();
   result.signal_id=candidate.signal_id;
   result.intent_id=intent.intent_id;
   result.broker_profile_id=context.broker_profile_id;
   result.instrument_profile_id=context.instrument_profile_id;
   result.exact_symbol=context.symbol;
   result.source_run_id=context.source_run_id;
   result.source_quote_sequence=context.source_quote_sequence;
   result.parameter_set_id=config.parameter_set_id;
   result.parameter_approval_reference=config.parameter_approval_reference;
   result.expected_net_edge_model_id=config.expected_net_edge_model_id;
   result.protective_exit_model_id=config.protective_exit_model_id;
   result.cost_model_id=envelope.cost_model_id;
   result.risk_input_approval_reference=envelope.risk_input_approval_reference;
   result.reason_code="INTENT_PREPARED_E2_E1_RUNTIME_GATES_PENDING";
   result.reason="TradeIntent mapped successfully and held locally. Broker submission is disabled in this build.";
   return(true);
  }

#endif // STR1_CANDIDATE_TRADE_INTENT_BRIDGE_MQH
