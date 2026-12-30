//+------------------------------------------------------------------+
//| STR1_StrategySignal.mqh                                          |
//| What a strategy may hand over, and the checks a signal must pass |
//| before the risk governor may see it.                             |
//| (rebuild/E1_STOP_LIMIT_LIFECYCLE/STRATEGY_INTEGRATION_SPEC.md)   |
//| Pure calculation: no order, no file, no account, no clock.       |
//| NOT CONNECTED: no program in this repository uses it. A refused  |
//| signal is a normal result and never raises HALT.                 |
//| Reference model: model/strategy_signal.py.                       |
//+------------------------------------------------------------------+
#ifndef STR1_STRATEGY_SIGNAL_MQH
#define STR1_STRATEGY_SIGNAL_MQH
#include <STR1/Execution/STR1_ExecutionContracts.mqh>

#define STR1_SIGNAL_CLOCK_RESOLUTION_MS 1000 // server time has whole seconds, quotes have ms
#define STR1_SIGNAL_GRID_TOLERANCE 0.00001   // in ticks

// No volume, no risk and no "confidence": these come from the owner's policy.
struct STR1_StrategySignal
  {
   string         strategy_id;
   string         strategy_version;
   string         signal_id;        // STR1_SignalId() of the fields below
   string         symbol;
   ENUM_STR1_SIDE side;
   long           cause_time_msc;   // the bar (open time) or tick that caused it
   long           signal_time_msc;  // newest data used
   long           valid_until_msc;  // whole seconds; also the life of the order
   double         trigger_price;
   double         limit_price;
   double         stop_loss_price;
   double         take_profit_price; // 0: none
   string         reason;
  };

// The host's values for the order. Never taken from a strategy.
struct STR1_SignalOrderSettings
  {
   ulong  magic_number;
   double requested_volume;
   double max_risk_account_currency;
   int    max_spread_points;
   int    max_quote_age_seconds;
  };

// 18 safe characters, so the whole id also fits into the order comment.
string STR1_SignalId(const string strategy_id,const string version,const string symbol,
                     const ENUM_STR1_SIDE side,const long cause_time_msc)
  {
   return "SG"+StringFormat("%016I64X",STR1_Hash64("SG1|"+strategy_id+"|"+version+"|"+symbol+"|"+
                            (string)(int)side+"|"+StringFormat("%I64d",cause_time_msc)));
  }

class CSTR1SignalGate
  {
private:
   bool   m_configured;
   bool   m_started;
   string m_strategy_id;
   string m_version;
   string m_symbol;
   double m_tick;
   long   m_max_quote_age_msc;
   long   m_max_gap_msc;
   long   m_warmup_msc;
   long   m_ready_from;   // causes before this are never traded
   long   m_last_quote;
   long   m_last_cause;
   string m_used[];       // ids of the newest cause time; older ones are refused by time
   // The gate's own copy: what was checked is what becomes the intent.
   bool   m_have_accepted;
   STR1_StrategySignal m_accepted;
   double m_accepted_bid;
   double m_accepted_ask;
   long   m_accepted_quote;

   bool OnGrid(const double price)
     {
      double steps=price/m_tick;
      return(MathAbs(steps-MathFloor(steps+0.5))<=STR1_SIGNAL_GRID_TOLERANCE);
     }
   bool Used(const string id)
     {
      for(int i=0;i<ArraySize(m_used);i++) if(m_used[i]==id) return true;
      return false;
     }
   string Verdict(const STR1_StrategySignal &s,const double bid,const double ask,
                  const long quote_msc,const long now_msc)
     {
      string reason="";
      if(!STR1_StopLimitGeometryValid(s.side,s.trigger_price,s.limit_price,s.stop_loss_price,
                                      s.take_profit_price,reason)) return reason;
      if(!OnGrid(s.trigger_price) || !OnGrid(s.limit_price) || !OnGrid(s.stop_loss_price) ||
         !OnGrid(s.take_profit_price)) return "PRICE_NOT_ON_TICK_GRID";
      if(s.cause_time_msc<=0 || s.signal_time_msc<s.cause_time_msc ||
         s.valid_until_msc<=s.signal_time_msc ||
         s.valid_until_msc-s.signal_time_msc>(long)STR1_MAX_PENDING_LIFETIME_SECONDS*1000 ||
         s.valid_until_msc%1000!=0) return "SIGNAL_TIMES_INVALID";
      if(now_msc<=0 || s.signal_time_msc>=now_msc+STR1_SIGNAL_CLOCK_RESOLUTION_MS)
         return "SIGNAL_FROM_THE_FUTURE";
      if(now_msc>=s.valid_until_msc) return "SIGNAL_EXPIRED";
      if(!MathIsValidNumber(bid) || !MathIsValidNumber(ask) || bid<=0.0 || ask<bid || quote_msc<=0)
         return "QUOTE_INVALID";
      if(quote_msc>=now_msc+STR1_SIGNAL_CLOCK_RESOLUTION_MS || now_msc-quote_msc>m_max_quote_age_msc)
         return "QUOTE_NOT_FRESH";
      if(s.side==STR1_SIDE_BUY ? ask>=s.trigger_price : bid<=s.trigger_price)
         return "TRIGGER_ALREADY_REACHED";
      if(s.cause_time_msc<m_ready_from) return "DATA_BEFORE_START_OR_WARMUP";
      return "";
     }

public:
   CSTR1SignalGate(void) { m_configured=false; m_started=false; m_have_accepted=false; }

   // The one strategy, version and symbol the owner approved.
   bool Configure(const string strategy_id,const string version,const string symbol,
                  const double tick_size,const long max_quote_age_msc,
                  const long max_gap_msc,const long warmup_msc)
     {
      m_started=false;
      m_have_accepted=false;
      m_configured=(STR1_IsSafeToken(strategy_id,3,32) && STR1_IsSafeToken(version,1,24) &&
                    STR1_IsSafeToken(symbol,3,32) && MathIsValidNumber(tick_size) && tick_size>0.0 &&
                    max_quote_age_msc>=1000 && max_quote_age_msc<=30000 &&
                    max_gap_msc>0 && warmup_msc>=0);
      m_strategy_id=strategy_id; m_version=version; m_symbol=symbol; m_tick=tick_size;
      m_max_quote_age_msc=max_quote_age_msc; m_max_gap_msc=max_gap_msc; m_warmup_msc=warmup_msc;
      return m_configured;
     }
   // Call once, when history has loaded. Nothing caused earlier is traded.
   bool Start(const long now_msc)
     {
      if(!m_configured || m_started || now_msc<=0) return false;
      m_started=true;
      m_ready_from=now_msc;
      m_last_quote=0;
      m_last_cause=0;
      ArrayResize(m_used,0);
      return true;
     }
   // Call for every quote. A gap or a clock that runs back starts the warm-up again.
   void OnQuote(const long quote_msc)
     {
      if(!m_started || quote_msc<=0) return;
      if(m_last_quote>0 && (quote_msc<m_last_quote || quote_msc-m_last_quote>m_max_gap_msc))
         m_ready_from=MathMax(m_ready_from,quote_msc+m_warmup_msc);
      m_last_quote=quote_msc;
     }
   // True once per signal at most. Every answer, also a refusal, uses the signal up.
   bool Accept(const STR1_StrategySignal &s,const double bid,const double ask,
               const long quote_msc,const long now_msc,string &reason)
     {
      m_have_accepted=false;
      if(!m_started) { reason="GATE_NOT_STARTED"; return false; }
      if(s.strategy_id!=m_strategy_id || s.strategy_version!=m_version || s.symbol!=m_symbol)
        { reason="STRATEGY_NOT_APPROVED"; return false; }
      if(s.signal_id!=STR1_SignalId(s.strategy_id,s.strategy_version,s.symbol,s.side,s.cause_time_msc))
        { reason="SIGNAL_ID_MISMATCH"; return false; }
      OnQuote(quote_msc);
      reason=Verdict(s,bid,ask,quote_msc,now_msc);
      if(reason=="")
        {
         if(s.cause_time_msc<m_last_cause) reason="SIGNAL_OLDER_THAN_LAST";
         else if(s.cause_time_msc==m_last_cause && Used(s.signal_id)) reason="DUPLICATE_SIGNAL";
        }
      if(s.cause_time_msc>m_last_cause)
        {
         m_last_cause=s.cause_time_msc;
         ArrayResize(m_used,0);
        }
      if(s.cause_time_msc==m_last_cause && !Used(s.signal_id))
        {
         int n=ArraySize(m_used);
         if(ArrayResize(m_used,n+1)!=n+1) { reason="SIGNAL_MEMORY_FAILED"; return false; }
         m_used[n]=s.signal_id;
        }
      if(reason!="") return false;
      m_accepted=s;
      m_accepted_bid=bid;
      m_accepted_ask=ask;
      m_accepted_quote=quote_msc;
      m_have_accepted=true;
      return true;
     }
   // The signal accepted last, once. Reserves and sends nothing: the governor
   // decides on the intent, and its No is final for this signal.
   bool BuildIntent(const STR1_SignalOrderSettings &settings,STR1_TradeIntent &intent,string &reason)
     {
      ZeroMemory(intent);
      reason="";
      if(!m_have_accepted) { reason="NO_ACCEPTED_SIGNAL"; return false; }
      m_have_accepted=false;
      intent.intent_id=m_accepted.signal_id;
      intent.strategy_id=m_strategy_id;
      intent.strategy_version=m_version;
      intent.symbol=m_symbol;
      intent.side=m_accepted.side;
      intent.entry_kind=STR1_ENTRY_STOP_LIMIT;
      intent.pending_trigger_price=m_accepted.trigger_price;
      intent.pending_limit_price=m_accepted.limit_price;
      intent.pending_expiration=(datetime)(m_accepted.valid_until_msc/1000);
      intent.magic_number=settings.magic_number;
      intent.requested_volume=settings.requested_volume;
      intent.reference_bid=m_accepted_bid;
      intent.reference_ask=m_accepted_ask;
      intent.source_quote_time_msc=m_accepted_quote;
      intent.stop_loss_price=m_accepted.stop_loss_price;
      intent.take_profit_price=m_accepted.take_profit_price;
      intent.max_risk_account_currency=settings.max_risk_account_currency;
      intent.max_spread_points=settings.max_spread_points;
      intent.max_quote_age_seconds=settings.max_quote_age_seconds;
      intent.created_at=(datetime)(m_accepted.signal_time_msc/1000);
      intent.expires_at=(datetime)(m_accepted.valid_until_msc/1000);
      return true;
     }
  };

#endif // STR1_STRATEGY_SIGNAL_MQH
