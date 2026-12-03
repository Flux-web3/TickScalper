#ifndef STR1_TICK_MOMENTUM_CANDIDATE_MQH
#define STR1_TICK_MOMENTUM_CANDIDATE_MQH

#include <TickScalper/Strategies/TickMomentum.mqh>

// Research candidate only. This module does not create TradeIntent objects
// and contains no broker order, account or position-management APIs.

enum ENUM_STR1_CANDIDATE_DIRECTION
  {
   STR1_SC_SELL=-1,
   STR1_SC_FLAT=0,
   STR1_SC_BUY=1
  };

enum ENUM_STR1_CANDIDATE_STATUS
  {
   STR1_SC_INVALID_CONFIG=0,
   STR1_SC_BLOCKED=1,
   STR1_SC_FLAT_RESULT=2,
   STR1_SC_DIRECTIONAL_CANDIDATE=3
  };

struct SSTR1CandidateConfig
  {
   string strategy_id;
   string strategy_version;
   string parameter_set_id;
   string expected_broker_profile_id;
   string expected_instrument_profile_id;
   string expected_symbol; // Exact Market Watch symbol, including suffix.
   int    lookback_changes;
   double min_displacement_ticks;
   double min_directional_persistence;
   double max_spread_ticks;
   long   max_intertick_gap_ms;
   long   max_feature_horizon_ms;
   long   max_quote_age_ms;
   double min_rms_mid_move_ticks;
   double max_rms_mid_move_ticks;
   bool   parameter_set_approved;
   string parameter_approval_reference;
   bool   expected_net_edge_model_approved;
   string expected_net_edge_model_id;
   bool   protective_exit_model_approved;
   string protective_exit_model_id;
  };

struct SSTR1CandidateContext
  {
   string broker_profile_id;
   string instrument_profile_id;
   string symbol;
   string source_run_id;
   ulong  source_quote_sequence;
   long   quote_age_ms;
   bool   evaluation_enabled;
   bool   terminal_connected;
   bool   live_quote_seen;
   bool   symbol_synchronized;
   bool   collector_integrity_ok;
   bool   tick_flag_quality_reviewed;
   bool   session_allowed;
   bool   volatility_regime_allowed;
   bool   position_clear;
   bool   cooldown_elapsed;
  };

struct SSTR1CandidateDecision
  {
   ENUM_STR1_CANDIDATE_STATUS status;
   ENUM_STR1_CANDIDATE_DIRECTION direction;
   bool   directional_candidate;
   bool   risk_review_eligible;
   string signal_id;
   string reason_code;
   string reason;
   double diagnostic_score; // Existing raw score; not probability, expectancy or money.
  };

bool STR1_CandidateTokenValid(const string value)
  {
   int length=StringLen(value);
   if(length<=0 || length>64)
      return(false);
   for(int i=0;i<length;i++)
     {
      ushort c=StringGetCharacter(value,i);
      bool ok=((c>='0' && c<='9') ||
               (c>='A' && c<='Z') ||
               (c>='a' && c<='z') ||
               c=='_' || c=='-' || c=='.' || c=='#');
      if(!ok)
         return(false);
     }
   return(true);
  }

void STR1_ClearCandidateDecision(SSTR1CandidateDecision &decision)
  {
   decision.status=STR1_SC_BLOCKED;
   decision.direction=STR1_SC_FLAT;
   decision.directional_candidate=false;
   decision.risk_review_eligible=false;
   decision.signal_id="";
   decision.reason_code="NOT_EVALUATED";
   decision.reason="Candidate has not been evaluated.";
   decision.diagnostic_score=0.0;
  }

bool STR1_CandidateConfigValid(const SSTR1CandidateConfig &config,string &reason)
  {
   reason="";
   if(!STR1_CandidateTokenValid(config.strategy_id) ||
      !STR1_CandidateTokenValid(config.strategy_version) ||
      !STR1_CandidateTokenValid(config.parameter_set_id) ||
      !STR1_CandidateTokenValid(config.expected_broker_profile_id) ||
      !STR1_CandidateTokenValid(config.expected_instrument_profile_id) ||
      !STR1_CandidateTokenValid(config.expected_symbol))
     {
      reason="IDENTITY_OR_PARAMETER_SET_MISSING_OR_UNSAFE";
      return(false);
     }

   if(config.lookback_changes<2 || config.lookback_changes>4096 ||
      !MathIsValidNumber(config.min_displacement_ticks) ||
      config.min_displacement_ticks<=0.0 ||
      !MathIsValidNumber(config.min_directional_persistence) ||
      config.min_directional_persistence<0.0 ||
      config.min_directional_persistence>1.0 ||
      !MathIsValidNumber(config.max_spread_ticks) ||
      config.max_spread_ticks<=0.0 ||
      config.max_intertick_gap_ms<=0 ||
      config.max_feature_horizon_ms<=0 ||
      config.max_quote_age_ms<=0 ||
      !MathIsValidNumber(config.min_rms_mid_move_ticks) ||
      config.min_rms_mid_move_ticks<0.0 ||
      !MathIsValidNumber(config.max_rms_mid_move_ticks) ||
      config.max_rms_mid_move_ticks<=config.min_rms_mid_move_ticks)
     {
      reason="NUMERIC_PARAMETER_INVALID_OR_UNCALIBRATED";
      return(false);
     }

   if(config.parameter_set_approved &&
      !STR1_CandidateTokenValid(config.parameter_approval_reference))
     {
      reason="PARAMETER_APPROVAL_REFERENCE_MISSING";
      return(false);
     }
   if(config.expected_net_edge_model_approved &&
      !STR1_CandidateTokenValid(config.expected_net_edge_model_id))
     {
      reason="NET_EDGE_MODEL_ID_MISSING";
      return(false);
     }
   if(config.protective_exit_model_approved &&
      !STR1_CandidateTokenValid(config.protective_exit_model_id))
     {
      reason="PROTECTIVE_EXIT_MODEL_ID_MISSING";
      return(false);
     }
   return(true);
  }

bool STR1_CandidateFeaturesValid(const SFeatureSnapshot &features,string &reason)
  {
   reason="";
   if(!features.valid)
     {
      reason=(features.invalid_reason=="" ? "FEATURE_SNAPSHOT_INVALID" : features.invalid_reason);
      return(false);
     }
   if(features.latest_time_msc<=0 ||
      !MathIsValidNumber(features.bid) || !MathIsValidNumber(features.ask) ||
      !MathIsValidNumber(features.spread_price) ||
      features.bid<=0.0 || features.ask<features.bid || features.spread_price<0.0 ||
      !MathIsValidNumber(features.spread_ticks) || features.spread_ticks<0.0 ||
      !MathIsValidNumber(features.displacement_price) ||
      !MathIsValidNumber(features.displacement_ticks) ||
      !MathIsValidNumber(features.directional_persistence) ||
      features.directional_persistence<0.0 || features.directional_persistence>1.0 ||
      !MathIsValidNumber(features.velocity_ticks_per_second) ||
      !MathIsValidNumber(features.rms_mid_move_ticks) || features.rms_mid_move_ticks<0.0 ||
      features.max_intertick_gap_ms<0 || features.lookback_elapsed_ms<=0 ||
      features.sample_ticks<3)
     {
      reason="FEATURE_VALUE_INVALID";
      return(false);
     }
   return(true);
  }

string STR1_CandidateSignalId(const SSTR1CandidateConfig &config,
                              const SSTR1CandidateContext &context,
                              const SFeatureSnapshot &features,
                              const ENUM_STR1_CANDIDATE_DIRECTION direction)
  {
   // A readable composite identity avoids treating a short hash as a
   // collision-proof idempotency key. E1 must still own broker request IDs.
   return(config.strategy_id+"|"+config.strategy_version+"|"+
          config.parameter_set_id+"|"+context.source_run_id+"|"+
          context.symbol+"|"+(string)features.latest_time_msc+"|"+
          (string)context.source_quote_sequence+"|"+(string)((int)direction));
  }

void STR1_EvaluateCandidate(const SFeatureSnapshot &features,
                            const SSTR1CandidateContext &context,
                            const SSTR1CandidateConfig &config,
                            SSTR1CandidateDecision &decision)
  {
   STR1_ClearCandidateDecision(decision);

   string reason="";
   if(!STR1_CandidateConfigValid(config,reason))
     {
      decision.status=STR1_SC_INVALID_CONFIG;
      decision.reason_code=reason;
      decision.reason="Candidate configuration is incomplete, invalid or uncalibrated.";
      return;
     }

   if(context.broker_profile_id!=config.expected_broker_profile_id ||
      context.instrument_profile_id!=config.expected_instrument_profile_id ||
      context.symbol!=config.expected_symbol)
     {
      decision.reason_code="PROFILE_OR_SYMBOL_MISMATCH";
      decision.reason="Observed broker, instrument or exact symbol does not match this parameter set.";
      return;
     }
   if(!STR1_CandidateTokenValid(context.source_run_id) ||
      context.source_quote_sequence==0 || context.quote_age_ms<0)
     {
      decision.reason_code="QUOTE_IDENTITY_OR_AGE_INVALID";
      decision.reason="A valid source run, positive quote sequence and non-negative quote age are required.";
      return;
     }
   if(!context.evaluation_enabled)
     {
      decision.reason_code="SIGNAL_EVALUATION_DISABLED";
      decision.reason="Research signal evaluation is disabled.";
      return;
     }
   if(!context.terminal_connected)
     {
      decision.reason_code="TERMINAL_DISCONNECTED";
      decision.reason="The terminal is not connected.";
      return;
     }
   if(!context.live_quote_seen)
     {
      decision.reason_code="WAITING_FOR_LIVE_QUOTE_EVENT";
      decision.reason="Only priming/history ticks are available; a live OnTick quote event has not yet been observed.";
      return;
     }
   if(!context.symbol_synchronized)
     {
      decision.reason_code="SYMBOL_UNSYNCHRONIZED";
      decision.reason="The exact symbol is not synchronized.";
      return;
     }
   if(!context.collector_integrity_ok)
     {
      decision.reason_code="COLLECTOR_INTEGRITY_NOT_CONFIRMED";
      decision.reason="Market-data collection integrity is not confirmed.";
      return;
     }
   if(!context.tick_flag_quality_reviewed)
     {
      decision.reason_code="TICK_FLAG_QUALITY_REVIEW_PENDING";
      decision.reason="Tick-flag/value observations have not passed review for this data profile.";
      return;
     }
   if(context.quote_age_ms>config.max_quote_age_ms)
     {
      decision.reason_code="STALE_QUOTE";
      decision.reason="The latest quote exceeds the configured maximum age.";
      return;
     }
   if(!context.session_allowed)
     {
      decision.reason_code="SESSION_GATE";
      decision.reason="The current session is outside the approved research window.";
      return;
     }
   if(!context.volatility_regime_allowed)
     {
      decision.reason_code="VOLATILITY_REGIME_GATE";
      decision.reason="The current volatility regime is outside the approved range.";
      return;
     }
   if(!context.position_clear)
     {
      decision.reason_code="POSITION_OR_PENDING_INTENT_EXISTS";
      decision.reason="An existing position, pending intent or unresolved request blocks another candidate.";
      return;
     }
   if(!context.cooldown_elapsed)
     {
      decision.reason_code="COOLDOWN_ACTIVE";
      decision.reason="The strategy cooldown has not elapsed.";
      return;
     }
   if(!STR1_CandidateFeaturesValid(features,reason))
     {
      decision.reason_code=reason;
      decision.reason="The feature snapshot is invalid.";
      return;
     }
   if(features.sample_ticks!=config.lookback_changes+1)
     {
      decision.reason_code="FEATURE_LOOKBACK_MISMATCH";
      decision.reason="The feature window does not match the parameter-set lookback.";
      return;
     }
   if(features.max_intertick_gap_ms>config.max_intertick_gap_ms)
     {
      decision.reason_code="INTERTICK_GAP_GATE";
      decision.reason="The feature window contains an inter-tick gap above the configured maximum.";
      return;
     }
   if(features.lookback_elapsed_ms>config.max_feature_horizon_ms)
     {
      decision.reason_code="FEATURE_HORIZON_GATE";
      decision.reason="The total feature window exceeds the configured maximum horizon.";
      return;
     }
   if(features.rms_mid_move_ticks<config.min_rms_mid_move_ticks ||
      features.rms_mid_move_ticks>config.max_rms_mid_move_ticks)
     {
      decision.reason_code="VOLATILITY_FEATURE_GATE";
      decision.reason="Realised per-quote variation is outside the configured range.";
      return;
     }

   // Reuse the existing directional engine. This layer adds market context,
   // data-quality and approval gates without creating a second signal formula.
   SSTR1Config core_config;
   core_config.min_displacement_ticks=config.min_displacement_ticks;
   core_config.min_directional_persistence=config.min_directional_persistence;
   core_config.max_spread_ticks=config.max_spread_ticks;
   core_config.max_intertick_gap_ms=config.max_intertick_gap_ms;
   core_config.max_lookback_elapsed_ms=config.max_feature_horizon_ms;

   SSTR1Decision core_decision;
   CTickMomentumStrategy core_strategy;
   core_strategy.Evaluate(features,core_config,core_decision);
   if(!core_decision.quality_candidate)
     {
      decision.status=(core_decision.reason=="DISPLACEMENT_GATE" ||
                       core_decision.reason=="PERSISTENCE_GATE" ||
                       core_decision.reason=="ZERO_DIRECTION" ?
                       STR1_SC_FLAT_RESULT : STR1_SC_BLOCKED);
      decision.reason_code=core_decision.reason;
      decision.reason="The existing STR-01 tick-momentum gates rejected this feature snapshot.";
      return;
     }

   ENUM_STR1_CANDIDATE_DIRECTION direction=(core_decision.direction==STR1_BUY ?
                                             STR1_SC_BUY : STR1_SC_SELL);
   decision.status=STR1_SC_DIRECTIONAL_CANDIDATE;
   decision.direction=direction;
   decision.directional_candidate=true;
   decision.signal_id=STR1_CandidateSignalId(config,context,features,direction);
   decision.diagnostic_score=core_decision.raw_score;

   // This permits presentation to E2; it is not E2 risk approval or execution.
   decision.risk_review_eligible=(config.parameter_set_approved &&
                                  config.expected_net_edge_model_approved &&
                                  config.protective_exit_model_approved);
   if(decision.risk_review_eligible)
     {
      decision.reason_code="RISK_REVIEW_READY_NOT_EXECUTION_APPROVAL";
      decision.reason="Directional candidate passed strategy and approval gates; central risk review is still required.";
     }
   else
     {
      decision.reason_code="RESEARCH_ONLY_MODEL_APPROVALS_PENDING";
      decision.reason="Directional candidate is research output; parameter, net-edge or protective-exit approval is missing.";
     }
  }

#endif // STR1_TICK_MOMENTUM_CANDIDATE_MQH
