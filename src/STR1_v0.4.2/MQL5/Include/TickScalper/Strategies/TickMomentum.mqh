#ifndef TICKSCALPER_TICKMOMENTUM_MQH
#define TICKSCALPER_TICKMOMENTUM_MQH

#include <TickScalper/Features/FeatureEngine.mqh>

enum ENUM_STR1_DIRECTION
  {
   STR1_SELL=-1,
   STR1_FLAT=0,
   STR1_BUY=1
  };

struct SSTR1Config
  {
   double min_displacement_ticks;
   double min_directional_persistence;
   double max_spread_ticks;
   long   max_intertick_gap_ms;
   long   max_lookback_elapsed_ms; // Calibrated maximum total feature-window duration; must be > 0.
  };

struct SSTR1Decision
  {
   bool                 quality_candidate;
   ENUM_STR1_DIRECTION  direction; // BUY/SELL only when every provisional strategy gate passes; otherwise FLAT.
   string               reason;
   double               raw_score; // Diagnostic score only; not probability, expectancy or money.
  };

class CTickMomentumStrategy
  {
private:
   void Reject(SSTR1Decision &decision,const string reason) const
     {
      decision.quality_candidate=false;
      decision.direction=STR1_FLAT;
      decision.reason=reason;
      decision.raw_score=0.0;
     }

public:
   void Evaluate(const SFeatureSnapshot &features,
                 const SSTR1Config &config,
                 SSTR1Decision &decision) const
     {
      Reject(decision,"NO_SIGNAL");

      // Defend the module boundary as well as the EA input boundary. Invalid or
      // uncalibrated configuration must never weaken a gate through bad values.
      if(!MathIsValidNumber(config.min_displacement_ticks) ||
         config.min_displacement_ticks<=0.0 ||
         !MathIsValidNumber(config.min_directional_persistence) ||
         config.min_directional_persistence<0.0 ||
         config.min_directional_persistence>1.0 ||
         !MathIsValidNumber(config.max_spread_ticks) ||
         config.max_spread_ticks<=0.0 ||
         config.max_intertick_gap_ms<=0)
        {
         Reject(decision,"INVALID_STRATEGY_CONFIG");
         return;
        }

      if(config.max_lookback_elapsed_ms<=0)
        {
         Reject(decision,"LOOKBACK_HORIZON_UNCALIBRATED");
         return;
        }

      if(!features.valid)
        {
         Reject(decision,features.invalid_reason);
         return;
        }

      if(!MathIsValidNumber(features.displacement_ticks) ||
         !MathIsValidNumber(features.directional_persistence) ||
         !MathIsValidNumber(features.spread_ticks) ||
         !MathIsValidNumber(features.velocity_ticks_per_second) ||
         !MathIsValidNumber(features.rms_mid_move_ticks) ||
         features.directional_persistence<0.0 ||
         features.directional_persistence>1.0 ||
         features.spread_ticks<0.0 ||
         features.max_intertick_gap_ms<0 ||
         features.lookback_elapsed_ms<=0)
        {
         Reject(decision,"INVALID_FEATURE_VALUE");
         return;
        }

      ENUM_STR1_DIRECTION candidate_direction=STR1_FLAT;
      if(features.displacement_ticks>0.0)
         candidate_direction=STR1_BUY;
      else if(features.displacement_ticks<0.0)
         candidate_direction=STR1_SELL;
      else
        {
         Reject(decision,"ZERO_DIRECTION");
         return;
        }

      // Boundaries are inclusive. A rejected directional bias is not exposed
      // as BUY/SELL: direction remains FLAT unless every gate passes.
      if(features.max_intertick_gap_ms>config.max_intertick_gap_ms)
        {
         Reject(decision,"INTERTICK_GAP_GATE");
         return;
        }
      if(features.lookback_elapsed_ms>config.max_lookback_elapsed_ms)
        {
         Reject(decision,"LOOKBACK_HORIZON_GATE");
         return;
        }
      if(features.spread_ticks>config.max_spread_ticks)
        {
         Reject(decision,"SPREAD_GATE");
         return;
        }
      if(MathAbs(features.displacement_ticks)<config.min_displacement_ticks)
        {
         Reject(decision,"DISPLACEMENT_GATE");
         return;
        }
      if(features.directional_persistence<config.min_directional_persistence)
        {
         Reject(decision,"PERSISTENCE_GATE");
         return;
        }

      double score=MathAbs(features.displacement_ticks)*features.directional_persistence;
      if(!MathIsValidNumber(score))
        {
         Reject(decision,"NON_FINITE_STRATEGY_SCORE");
         return;
        }

      decision.quality_candidate=true;
      decision.direction=candidate_direction;
      decision.raw_score=score;
      decision.reason="QUALITY_CANDIDATE_EDGE_NOT_MODELLED";
     }
  };

#endif // TICKSCALPER_TICKMOMENTUM_MQH
