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
   long   max_lookback_elapsed_ms;
  };

struct SSTR1Decision
  {
   bool                 quality_candidate;
   ENUM_STR1_DIRECTION  direction;
   string               reason;
   double               raw_score;
  };

class CTickMomentumStrategy
  {
public:
   void Evaluate(const SFeatureSnapshot &features,
                 const SSTR1Config &config,
                 SSTR1Decision &decision) const
     {
      decision.quality_candidate=false;
      decision.direction=STR1_FLAT;
      decision.reason="NO_SIGNAL";
      decision.raw_score=0.0;

      if(!features.valid)
        {
         decision.reason=features.invalid_reason;
         return;
        }
      if(features.displacement_ticks>0.0)
         decision.direction=STR1_BUY;
      else if(features.displacement_ticks<0.0)
         decision.direction=STR1_SELL;
      else
        {
         decision.reason="ZERO_DIRECTION";
         return;
        }

      // Boundaries are inclusive: only values strictly beyond a maximum,
      // or strictly below a minimum, are rejected.
      if(features.max_intertick_gap_ms>config.max_intertick_gap_ms)
        {
         decision.reason="INTERTICK_GAP_GATE";
         return;
        }
      if(config.max_lookback_elapsed_ms>0 &&
         features.lookback_elapsed_ms>config.max_lookback_elapsed_ms)
        {
         decision.reason="FEATURE_HORIZON_GATE";
         return;
        }
      if(features.spread_ticks>config.max_spread_ticks)
        {
         decision.reason="SPREAD_GATE";
         return;
        }
      if(MathAbs(features.displacement_ticks)<config.min_displacement_ticks)
        {
         decision.reason="DISPLACEMENT_GATE";
         return;
        }
      if(features.directional_persistence<config.min_directional_persistence)
        {
         decision.reason="PERSISTENCE_GATE";
         return;
        }

      decision.quality_candidate=true;
      decision.raw_score=MathAbs(features.displacement_ticks)*features.directional_persistence;
      decision.reason="QUALITY_CANDIDATE_EDGE_PENDING_COST_FILTER";
     }
  };

#endif // TICKSCALPER_TICKMOMENTUM_MQH
