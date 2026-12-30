#ifndef STR1_PENDING_STOP_LIMIT_ADAPTER_MQH
#define STR1_PENDING_STOP_LIMIT_ADAPTER_MQH

#include "STR1_ExecutionContracts.mqh"
#include "STR1_AccountRiskGovernor.mqh"
#include "STR1_ExecutionAdapter.mqh"
#include "STR1_PendingOrderJournal.mqh"
#include "STR1_BrokerGate.mqh"

// The only strategy that uses this adapter and its journal in this build.
#define STR1_PENDING_OWN_STRATEGY "DEMO_HARNESS"

// Ledger/journal comparison, ordered by severity.
#define STR1_PAIR_CONSISTENT   0
#define STR1_PAIR_RECOVERABLE  1 // known crash state; blocks new submissions
#define STR1_PAIR_UNATTRIBUTED 2 // active row of a strategy without a journal
#define STR1_PAIR_UNREADABLE   3 // could not compare, e.g. lock busy
#define STR1_PAIR_INCONSISTENT 4 // lost or contradictory history; HALT

struct STR1_ConsistencyReport
  {
   int      result;
   string   detail;            // first finding of the worst class
   int      orphan_count;      // reservations with no journal record (D18)
   string   orphan_intents;
   int      uncertain_prepared; // PREPARED records whose reservation is still held
   datetime newest_event;      // newest time in either file
   int      journal_witness;   // STR1_WITNESS_ value: is this still the same journal
   string   witness_note;
   bool     halted;
  };

class CSTR1PendingStopLimitAdapter
  {
private:
   bool TradePermissions(string &reason)
     {
      reason="";
      if(MQLInfoInteger(MQL_TESTER))
         reason="STRATEGY_TESTER_NOT_ALLOWED_FOR_DEMO_EXECUTION";
      else if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
         reason="DEMO_ACCOUNT_REQUIRED";
      else if(!TerminalInfoInteger(TERMINAL_CONNECTED))
         reason="TERMINAL_DISCONNECTED";
      else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
         reason="TERMINAL_ALGO_TRADING_OFF";
      else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
         reason="EA_ALLOW_ALGO_TRADING_OFF";
      else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
         reason="ACCOUNT_TRADE_DISABLED";
      else if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
         reason="EXPERT_TRADING_NOT_ALLOWED";
      return(reason=="");
     }

   bool IsDefinitiveRejectionRetcode(const uint retcode)
     {
      switch(retcode)
        {
         case TRADE_RETCODE_REQUOTE:
         case TRADE_RETCODE_REJECT:
         case TRADE_RETCODE_CANCEL:
         case TRADE_RETCODE_INVALID:
         case TRADE_RETCODE_INVALID_VOLUME:
         case TRADE_RETCODE_INVALID_PRICE:
         case TRADE_RETCODE_INVALID_STOPS:
         case TRADE_RETCODE_TRADE_DISABLED:
         case TRADE_RETCODE_MARKET_CLOSED:
         case TRADE_RETCODE_NO_MONEY:
         case TRADE_RETCODE_PRICE_CHANGED:
         case TRADE_RETCODE_PRICE_OFF:
         case TRADE_RETCODE_INVALID_EXPIRATION:
         case TRADE_RETCODE_INVALID_FILL:
         case TRADE_RETCODE_ONLY_REAL:
         case TRADE_RETCODE_LIMIT_ORDERS:
         case TRADE_RETCODE_LIMIT_VOLUME:
         case TRADE_RETCODE_INVALID_ORDER:
         case TRADE_RETCODE_LIMIT_POSITIONS:
         case TRADE_RETCODE_REJECT_CANCEL:
         case TRADE_RETCODE_LONG_ONLY:
         case TRADE_RETCODE_SHORT_ONLY:
         case TRADE_RETCODE_CLOSE_ONLY:
         case TRADE_RETCODE_FIFO_CLOSE:
         case TRADE_RETCODE_HEDGE_PROHIBITED:
            return true;
        }
      return false;
     }

   string OrderComment(const STR1_TradeIntent &intent)
     {
      return "S1_"+StringSubstr(intent.intent_id,0,24);
     }

   bool BuildPendingRequest(const STR1_TradeIntent &intent,
                            const STR1_RiskPolicy &policy,
                            const STR1_RiskDecision &decision,
                            MqlTradeRequest &request,
                            long &request_quote_time_msc,
                            string &reason)
     {
      reason="";
      request_quote_time_msc=0;
      ZeroMemory(request);
      if(intent.entry_kind!=STR1_ENTRY_STOP_LIMIT ||
         !decision.allowed || decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id ||
         decision.approved_volume<=0.0)
        {
         reason="PENDING_REQUEST_INTENT_OR_RISK_DECISION_INVALID";
         return false;
        }
      if(!TradePermissions(reason)) return false;
      if(!policy.master_enabled ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         AccountInfoInteger(ACCOUNT_LOGIN)!=policy.expected_account_login ||
         AccountInfoString(ACCOUNT_COMPANY)!=policy.expected_company ||
         AccountInfoString(ACCOUNT_SERVER)!=policy.expected_server ||
         AccountInfoString(ACCOUNT_CURRENCY)!=policy.expected_account_currency)
        {
         reason="PENDING_REQUEST_ACCOUNT_POLICY_MISMATCH";
         return false;
        }

      MqlTick tick;
      ZeroMemory(tick);
      if(!SymbolInfoTick(intent.symbol,tick) ||
         tick.time<=0 || tick.time_msc<=0 ||
         !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
         tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid)
        {
         reason="PENDING_REQUEST_QUOTE_INVALID";
         return false;
        }
      long quote_age=(long)TimeTradeServer()-(long)tick.time;
      double point=SymbolInfoDouble(intent.symbol,SYMBOL_POINT);
      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      int digits=(int)SymbolInfoInteger(intent.symbol,SYMBOL_DIGITS);
      if(quote_age<0 || quote_age>intent.max_quote_age_seconds ||
         tick.time_msc<intent.source_quote_time_msc ||
         tick.time_msc-intent.source_quote_time_msc>
            (long)intent.max_quote_age_seconds*1000 ||
         !MathIsValidNumber(point) || !MathIsValidNumber(tick_size) ||
         point<=0.0 || tick_size<=0.0 || digits<0 || digits>10)
        {
         reason="PENDING_REQUEST_QUOTE_STALE_OR_PRICE_METADATA_INVALID";
         return false;
        }
      double spread=(tick.ask-tick.bid)/point;
      if(!MathIsValidNumber(spread) || spread>(double)intent.max_spread_points)
        {
         reason="PENDING_REQUEST_SPREAD_LIMIT";
         return false;
        }

      long order_flags=SymbolInfoInteger(intent.symbol,SYMBOL_ORDER_MODE);
      long expiry_flags=SymbolInfoInteger(intent.symbol,SYMBOL_EXPIRATION_MODE);
      long trade_mode=SymbolInfoInteger(intent.symbol,SYMBOL_TRADE_MODE);
      if((order_flags & SYMBOL_ORDER_STOP_LIMIT)!=SYMBOL_ORDER_STOP_LIMIT ||
         (order_flags & SYMBOL_ORDER_SL)!=SYMBOL_ORDER_SL ||
         (order_flags & SYMBOL_ORDER_TP)!=SYMBOL_ORDER_TP ||
         (expiry_flags & SYMBOL_EXPIRATION_SPECIFIED)!=SYMBOL_EXPIRATION_SPECIFIED ||
         trade_mode!=SYMBOL_TRADE_MODE_FULL ||
         !STR1_PendingLifetimeAllowed(intent.pending_expiration,TimeTradeServer()))
        {
         reason="PENDING_REQUEST_BROKER_FLAGS_TRADE_MODE_OR_EXPIRY_INVALID";
         return false;
        }

      double trigger_units=intent.pending_trigger_price/tick_size;
      double limit_units=intent.pending_limit_price/tick_size;
      double sl_units=intent.stop_loss_price/tick_size;
      double tp_units=intent.take_profit_price/tick_size;
      double signal_reference=(intent.side==STR1_SIDE_BUY?
                               intent.reference_ask:intent.reference_bid);
      double entry_deviation=MathAbs(intent.pending_limit_price-signal_reference)/point;
      bool geometry=(intent.side==STR1_SIDE_BUY?
                     (intent.pending_trigger_price>tick.ask &&
                      intent.pending_limit_price<intent.pending_trigger_price &&
                      intent.stop_loss_price<intent.pending_limit_price &&
                      (intent.take_profit_price==0.0 ||
                       intent.take_profit_price>intent.pending_limit_price)):
                     (intent.pending_trigger_price<tick.bid &&
                      intent.pending_limit_price>intent.pending_trigger_price &&
                      intent.stop_loss_price>intent.pending_limit_price &&
                      (intent.take_profit_price==0.0 ||
                       (intent.take_profit_price>0.0 &&
                        intent.take_profit_price<intent.pending_limit_price))));
      if(MathAbs(trigger_units-MathRound(trigger_units))>1e-6 ||
         MathAbs(limit_units-MathRound(limit_units))>1e-6 ||
         MathAbs(sl_units-MathRound(sl_units))>1e-6 ||
         (intent.take_profit_price>0.0 &&
          MathAbs(tp_units-MathRound(tp_units))>1e-6) ||
         !MathIsValidNumber(entry_deviation) ||
         entry_deviation>(double)policy.max_entry_deviation_points ||
         !geometry)
        {
         reason="PENDING_REQUEST_GEOMETRY_TICK_ALIGNMENT_OR_SIGNAL_DEVIATION_INVALID";
         return false;
        }

      double stop_points=MathAbs(intent.pending_limit_price-intent.stop_loss_price)/point;
      long stops_level=SymbolInfoInteger(intent.symbol,SYMBOL_TRADE_STOPS_LEVEL);
      double take_profit_points=0.0;
      if(intent.take_profit_price>0.0)
         take_profit_points=MathAbs(intent.take_profit_price-intent.pending_limit_price)/point;
      if(!MathIsValidNumber(stop_points) ||
         stop_points<(double)stops_level+1.0 ||
         (intent.take_profit_price>0.0 &&
          (!MathIsValidNumber(take_profit_points) ||
           take_profit_points<(double)stops_level+1.0)))
        {
         reason="PENDING_REQUEST_SERVER_SLTP_DISTANCE_INVALID";
         return false;
        }

      ENUM_ORDER_TYPE market_side=(intent.side==STR1_SIDE_BUY?
                                   ORDER_TYPE_BUY:ORDER_TYPE_SELL);
      double stop_pnl=0.0,margin=0.0;
      if(!OrderCalcProfit(market_side,intent.symbol,decision.approved_volume,
                          intent.pending_limit_price,intent.stop_loss_price,stop_pnl) ||
         !MathIsValidNumber(stop_pnl) || stop_pnl>=0.0)
        {
         reason="PENDING_REQUEST_STOP_RISK_RECALCULATION_FAILED";
         return false;
        }
      double costs=(policy.commission_reserve_per_lot+
                    policy.swap_reserve_per_lot+
                    policy.slippage_reserve_per_lot+
                    policy.other_fee_reserve_per_lot)*decision.approved_volume;
      double worst_case_risk=MathAbs(stop_pnl)+costs;
      if(!MathIsValidNumber(worst_case_risk) ||
         worst_case_risk>decision.reserved_risk+0.01 ||
         worst_case_risk>policy.max_trade_risk_currency+0.01)
        {
         reason="PENDING_REQUEST_WORST_CASE_RISK_EXCEEDS_RESERVATION";
         return false;
        }
      if(!OrderCalcMargin(market_side,intent.symbol,decision.approved_volume,
                          intent.pending_limit_price,margin) ||
         !MathIsValidNumber(margin) || margin<=0.0 ||
         margin>decision.required_margin+0.01)
        {
         reason="PENDING_REQUEST_MARGIN_EXCEEDS_RESERVATION";
         return false;
        }

      double volume_min=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_MIN);
      double volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      double volume_max=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_MAX);
      if(!MathIsValidNumber(volume_min) || !MathIsValidNumber(volume_step) ||
         !MathIsValidNumber(volume_max) || volume_min<=0.0 ||
         volume_step<=0.0 || volume_max<volume_min ||
         decision.approved_volume<volume_min-1e-9 ||
         decision.approved_volume>volume_max+1e-9 ||
         MathAbs(decision.approved_volume/volume_step-
                 MathRound(decision.approved_volume/volume_step))>1e-6)
        {
         reason="PENDING_REQUEST_VOLUME_NOT_ON_BROKER_STEP";
         return false;
        }

      request.action=TRADE_ACTION_PENDING;
      request.magic=intent.magic_number;
      request.symbol=intent.symbol;
      request.volume=decision.approved_volume;
      request.type=(intent.side==STR1_SIDE_BUY?
                    ORDER_TYPE_BUY_STOP_LIMIT:ORDER_TYPE_SELL_STOP_LIMIT);
      request.price=intent.pending_trigger_price;
      request.stoplimit=intent.pending_limit_price;
      request.sl=intent.stop_loss_price;
      request.tp=intent.take_profit_price;
      request.type_filling=ORDER_FILLING_RETURN;
      request.type_time=ORDER_TIME_SPECIFIED;
      request.expiration=intent.pending_expiration;
      request.comment=OrderComment(intent);
      request_quote_time_msc=tick.time_msc;
      return true;
     }

   bool AccountBoundToPolicy(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      if(MQLInfoInteger(MQL_TESTER) ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
         policy.expected_account_login<=0 ||
         AccountInfoInteger(ACCOUNT_LOGIN)!=policy.expected_account_login ||
         AccountInfoString(ACCOUNT_COMPANY)!=policy.expected_company ||
         AccountInfoString(ACCOUNT_SERVER)!=policy.expected_server ||
         AccountInfoString(ACCOUNT_CURRENCY)!=policy.expected_account_currency)
        {
         reason="PENDING_ACCOUNT_IDENTITY_DOES_NOT_MATCH_POLICY";
         return false;
        }
      return true;
     }

   void NotePair(STR1_ConsistencyReport &out,const int result,const string detail)
     {
      if(result>out.result)
        {
         out.result=result;
         out.detail=detail;
        }
     }

   // Persistence damage, as opposed to a busy lock.
   bool IsPersistenceDamage(const string reason)
     {
      return(StringFind(reason,STR1_CLASS_MISSING)==0 ||
             StringFind(reason,STR1_CLASS_EMPTY_UNPROVEN)==0 ||
             StringFind(reason,STR1_CLASS_INCOMPLETE_TAIL)==0 ||
             StringFind(reason,STR1_CLASS_NON_TEXT_CONTENT)==0 ||
             StringFind(reason,STR1_CLASS_UNSUPPORTED_SCHEMA)==0 ||
             StringFind(reason,STR1_CLASS_LEGACY_TIMESTAMP)==0 ||
             StringFind(reason,STR1_CLASS_CORRUPT)==0);
     }

   bool SameReservations(STR1_Reservation &a[],STR1_Reservation &b[])
     {
      if(ArraySize(a)!=ArraySize(b)) return false;
      for(int i=0;i<ArraySize(a);i++)
         if(a[i].intent_id!=b[i].intent_id || a[i].state!=b[i].state ||
            a[i].updated_at!=b[i].updated_at ||
            a[i].position_identifier!=b[i].position_identifier) return false;
      return true;
     }

   // Classifies one reservation against its journal record. The table follows
   // the write order in SubmitPendingStopLimitOnce, ReconcilePendingOrder and
   // CommitReleaseThenJournal (PERSISTENCE_INTEGRITY.md, section 5).
   int ClassifyPair(const STR1_Reservation &row,const STR1_PendingOrderRecord &record)
     {
      if(row.strategy_id!=record.strategy_id || row.symbol!=record.symbol ||
         row.magic_number!=record.magic_number ||
         row.risk_policy_id!=record.risk_policy_id ||
         row.risk_policy_fingerprint!=record.risk_policy_fingerprint ||
         row.intent_fingerprint!=record.intent_fingerprint ||
         DoubleToString(row.approved_volume,8)!=DoubleToString(record.volume,8) ||
         DoubleToString(row.risk_currency,8)!=DoubleToString(record.reserved_risk,8) ||
         DoubleToString(row.margin_currency,8)!=DoubleToString(record.reserved_margin,8) ||
         (row.position_identifier>0 && record.position_identifier>0 &&
          row.position_identifier!=record.position_identifier))
         return STR1_PAIR_INCONSISTENT;

      int state=(int)record.state;
      bool terminal=(state==STR1_PENDING_ABORTED ||
                     state==STR1_PENDING_CANCELLED_NO_FILL ||
                     state==STR1_PENDING_REJECTED_NO_FILL ||
                     state==STR1_PENDING_CLOSED_CONFIRMED);
      bool filled=(state==STR1_PENDING_PARTIAL_FILL ||
                   state==STR1_PENDING_FILLED_UNPROTECTED ||
                   state==STR1_PENDING_PROTECTED);
      bool ids_equal=(row.position_identifier>0 &&
                      row.position_identifier==record.position_identifier);

      if(row.state==STR1_RESERVATION_RELEASED)
        {
         int prior=row.release_prior_state;
         bool pending_release=(row.release_event=="RELEASE_PENDING");
         bool pre_send=(!pending_release && prior==(int)STR1_RESERVATION_RESERVED);
         bool rejected=(!pending_release && prior==(int)STR1_RESERVATION_SUBMITTED);
         bool flat=(!pending_release && !pre_send && !rejected);
         if(terminal)
           {
            bool match=((state==STR1_PENDING_ABORTED && pre_send) ||
                        (state==STR1_PENDING_CANCELLED_NO_FILL && pending_release) ||
                        (state==STR1_PENDING_REJECTED_NO_FILL && (rejected || pending_release)) ||
                        (state==STR1_PENDING_CLOSED_CONFIRMED && flat && ids_equal));
            return(match?STR1_PAIR_CONSISTENT:STR1_PAIR_INCONSISTENT);
           }
         bool completable=((pre_send && state==STR1_PENDING_PREPARED) ||
                           (rejected && state==STR1_PENDING_SENDING) ||
                           (pending_release && state!=STR1_PENDING_PREPARED && !filled) ||
                           (flat && ids_equal &&
                            (filled || state==STR1_PENDING_UNKNOWN_HALTED)));
         return(completable?STR1_PAIR_RECOVERABLE:STR1_PAIR_INCONSISTENT);
        }
      if(terminal) return STR1_PAIR_INCONSISTENT;

      switch(row.state)
        {
         case STR1_RESERVATION_RESERVED:
            return(state==STR1_PENDING_PREPARED?STR1_PAIR_RECOVERABLE:STR1_PAIR_INCONSISTENT);
         case STR1_RESERVATION_SUBMITTED:
         case STR1_RESERVATION_UNKNOWN:
            if(state==STR1_PENDING_PREPARED) return STR1_PAIR_RECOVERABLE;
            if(state==STR1_PENDING_PROTECTED)
               return(row.state==STR1_RESERVATION_UNKNOWN && ids_equal?
                      STR1_PAIR_CONSISTENT:STR1_PAIR_INCONSISTENT);
            return STR1_PAIR_CONSISTENT;
         case STR1_RESERVATION_VISIBLE:
            return(ids_equal && (filled || state==STR1_PENDING_UNKNOWN_HALTED)?
                   STR1_PAIR_CONSISTENT:STR1_PAIR_INCONSISTENT);
        }
      return STR1_PAIR_INCONSISTENT; // CLOSING is never written on this path
     }

   void LatchUnknownAndHalt(const string intent_id,
                            const ulong position_identifier,
                            const string reason_code,
                            CSTR1AccountRiskGovernor &governor)
     {
      string ignored="";
      governor.MarkUnknown(intent_id,ignored,position_identifier);
      governor.EnableMasterKillSwitch(reason_code,ignored);
     }

   bool RecordUnderReview(const string intent_id,const ulong position_id,CSTR1PendingOrderJournal &journal,
                          STR1_PendingOrderRecord &record,string &reason)
     {
      bool found=false;
      if(!journal.Get(intent_id,record,found,reason)) return false;
      if(!found) { reason="REVIEW_JOURNAL_RECORD_NOT_FOUND"; return false; }
      if(position_id==0 || record.position_identifier!=position_id || record.order_ticket==0)
        { reason="REVIEW_POSITION_IS_NOT_THE_RECORDED_ONE"; return false; }
      if(record.state!=STR1_PENDING_PROTECTED && record.state!=STR1_PENDING_PARTIAL_FILL &&
         record.state!=STR1_PENDING_FILLED_UNPROTECTED && record.state!=STR1_PENDING_UNKNOWN_HALTED &&
         record.state!=STR1_PENDING_CLOSED_CONFIRMED)
        { reason="REVIEW_JOURNAL_STATE_NOT_ELIGIBLE state="+(string)(int)record.state; return false; }
      return true;
     }

   bool MatchingOrderOrPositionExists(const string symbol,const ulong magic)
     {
      for(int i=0;i<OrdersTotal();i++)
        {
         ulong ticket=OrderGetTicket(i);
         if(ticket==0) return true; // enumeration failure: assume exposure
         if(OrderGetString(ORDER_SYMBOL)==symbol &&
            (ulong)OrderGetInteger(ORDER_MAGIC)==magic) return true;
        }
      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0) return true;
         if(PositionGetString(POSITION_SYMBOL)==symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==magic) return true;
        }
      return false;
     }

   bool SamePrice(const double actual,const double expected,
                  const double tick_size)
     {
      return(MathIsValidNumber(actual) && MathIsValidNumber(expected) &&
             MathIsValidNumber(tick_size) && tick_size>0.0 &&
             MathAbs(actual-expected)<=tick_size*0.51);
     }

   bool ActiveOrderMatches(const ulong ticket,const STR1_TradeIntent &intent,
                           const STR1_RiskDecision &decision,
                           ENUM_ORDER_TYPE &observed_type,
                           double &current_volume,string &reason)
     {
      reason="";
      if(ticket==0 || !OrderSelect(ticket))
        {
         reason="PENDING_ACTIVE_ORDER_SELECT_FAILED";
         return false;
        }
      observed_type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      current_volume=OrderGetDouble(ORDER_VOLUME_CURRENT);
      double initial_volume=OrderGetDouble(ORDER_VOLUME_INITIAL);
      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      ENUM_ORDER_TYPE stop_type=(intent.side==STR1_SIDE_BUY?
                                 ORDER_TYPE_BUY_STOP_LIMIT:ORDER_TYPE_SELL_STOP_LIMIT);
      ENUM_ORDER_TYPE limit_type=(intent.side==STR1_SIDE_BUY?
                                  ORDER_TYPE_BUY_LIMIT:ORDER_TYPE_SELL_LIMIT);
      double price_open=OrderGetDouble(ORDER_PRICE_OPEN);
      double stoplimit=OrderGetDouble(ORDER_PRICE_STOPLIMIT);
      bool price_match=false;
      if(observed_type==stop_type)
         price_match=(SamePrice(price_open,intent.pending_trigger_price,tick_size) &&
                      SamePrice(stoplimit,intent.pending_limit_price,tick_size));
      else if(observed_type==limit_type)
         price_match=(SamePrice(price_open,intent.pending_limit_price,tick_size) &&
                      (stoplimit==0.0 ||
                       SamePrice(stoplimit,intent.pending_limit_price,tick_size)));
      else
         price_match=false;

      bool exact=(OrderGetString(ORDER_SYMBOL)==intent.symbol &&
                  (ulong)OrderGetInteger(ORDER_MAGIC)==intent.magic_number &&
                  MathAbs(initial_volume-decision.approved_volume)<=0.00000001 &&
                  MathIsValidNumber(current_volume) && current_volume>0.0 &&
                  current_volume<=initial_volume+0.00000001 &&
                  MathAbs(OrderGetDouble(ORDER_SL)-intent.stop_loss_price)<=tick_size*0.51 &&
                  MathAbs(OrderGetDouble(ORDER_TP)-intent.take_profit_price)<=tick_size*0.51 &&
                  (datetime)OrderGetInteger(ORDER_TIME_EXPIRATION)==intent.pending_expiration &&
                  price_match);
      if(!exact)
        {
         reason="PENDING_ACTIVE_ORDER_IDENTITY_OR_PROTECTIVE_PRICE_MISMATCH";
         return false;
        }
      return true;
     }

   bool HistoryOrderMatches(const ulong ticket,const STR1_TradeIntent &intent,
                            const STR1_RiskDecision &decision,
                            ENUM_ORDER_STATE &history_state,string &reason)
     {
      reason="";
      if(ticket==0)
        {
         reason="PENDING_HISTORY_ORDER_TICKET_INVALID";
         return false;
        }
      ENUM_ORDER_TYPE observed=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(ticket,ORDER_TYPE);
      ENUM_ORDER_TYPE stop_type=(intent.side==STR1_SIDE_BUY?
                                 ORDER_TYPE_BUY_STOP_LIMIT:ORDER_TYPE_SELL_STOP_LIMIT);
      ENUM_ORDER_TYPE limit_type=(intent.side==STR1_SIDE_BUY?
                                  ORDER_TYPE_BUY_LIMIT:ORDER_TYPE_SELL_LIMIT);
      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      double price_open=HistoryOrderGetDouble(ticket,ORDER_PRICE_OPEN);
      double stoplimit=HistoryOrderGetDouble(ticket,ORDER_PRICE_STOPLIMIT);
      bool price_match=false;
      if(observed==stop_type)
         price_match=(SamePrice(price_open,intent.pending_trigger_price,tick_size) &&
                      SamePrice(stoplimit,intent.pending_limit_price,tick_size));
      else if(observed==limit_type)
         price_match=(SamePrice(price_open,intent.pending_limit_price,tick_size) &&
                      (stoplimit==0.0 ||
                       SamePrice(stoplimit,intent.pending_limit_price,tick_size)));
      bool exact=(HistoryOrderGetString(ticket,ORDER_SYMBOL)==intent.symbol &&
                  (ulong)HistoryOrderGetInteger(ticket,ORDER_MAGIC)==intent.magic_number &&
                  MathAbs(HistoryOrderGetDouble(ticket,ORDER_VOLUME_INITIAL)-
                          decision.approved_volume)<=0.00000001 &&
                  MathAbs(HistoryOrderGetDouble(ticket,ORDER_SL)-
                          intent.stop_loss_price)<=tick_size*0.51 &&
                  MathAbs(HistoryOrderGetDouble(ticket,ORDER_TP)-
                          intent.take_profit_price)<=tick_size*0.51 &&
                  (datetime)HistoryOrderGetInteger(ticket,ORDER_TIME_EXPIRATION)==
                          intent.pending_expiration &&
                  price_match);
      if(!exact)
        {
         reason="PENDING_HISTORY_ORDER_IDENTITY_MISMATCH";
         return false;
        }
      history_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
      return true;
     }

   bool FindActiveOrder(const STR1_TradeIntent &intent,
                        const STR1_RiskDecision &decision,
                        ulong &order_ticket,ENUM_ORDER_TYPE &order_type,
                        double &current_volume,string &reason)
     {
      reason="";
      ulong expected_ticket=order_ticket;
      order_ticket=expected_ticket;
      current_volume=0.0;
      int matches=0;
      for(int i=0;i<OrdersTotal();i++)
        {
         ulong candidate=OrderGetTicket(i);
         if(candidate==0)
           {
            reason="PENDING_ACTIVE_ORDER_ENUMERATION_FAILED";
            return false;
           }
         bool same_symbol_magic=(intent.entry_kind==STR1_ENTRY_STOP_LIMIT &&
                                 OrderGetString(ORDER_SYMBOL)==intent.symbol &&
                                 (ulong)OrderGetInteger(ORDER_MAGIC)==intent.magic_number);
         if(same_symbol_magic && expected_ticket>0 && candidate!=expected_ticket)
           {
            reason="PENDING_ACTIVE_ORDER_TICKET_CHANGED_OR_COLLIDED_WITH_DURABLE_INTENT";
            return false;
           }
         if(same_symbol_magic && expected_ticket==0 &&
            OrderGetString(ORDER_COMMENT)!=OrderComment(intent))
           {
            reason="PENDING_ACTIVE_ORDER_COLLISION_DURING_TICKET_RECOVERY";
            return false;
           }
         bool correlated=(expected_ticket>0?
                          candidate==expected_ticket:
                          OrderGetString(ORDER_COMMENT)==OrderComment(intent));
         if(same_symbol_magic && correlated)
           {
            ENUM_ORDER_TYPE candidate_type;
            double candidate_volume=0.0;
            string match_reason="";
            if(!ActiveOrderMatches(candidate,intent,decision,
                                   candidate_type,candidate_volume,match_reason))
              {
               reason=match_reason;
               return false;
              }
            matches++;
            order_ticket=candidate;
            order_type=candidate_type;
            current_volume=candidate_volume;
           }
        }
      if(matches>1)
        {
         reason="MULTIPLE_ACTIVE_PENDING_ORDERS_MATCH_INTENT";
         return false;
        }
      return true;
     }

   bool FindHistoryOrder(const STR1_TradeIntent &intent,
                         const STR1_RiskDecision &decision,
                         ulong &order_ticket,ENUM_ORDER_STATE &history_state,
                         string &reason)
     {
      reason="";
      ulong expected_ticket=order_ticket;
      int matches=0;
      ulong matched_ticket=0;
      ENUM_ORDER_STATE matched_state=ORDER_STATE_STARTED;
      for(int i=0;i<HistoryOrdersTotal();i++)
        {
         ulong candidate=HistoryOrderGetTicket(i);
         if(candidate==0)
           {
            reason="PENDING_HISTORY_ORDER_ENUMERATION_FAILED";
            return false;
           }
         if(HistoryOrderGetString(candidate,ORDER_SYMBOL)!=intent.symbol ||
            (ulong)HistoryOrderGetInteger(candidate,ORDER_MAGIC)!=intent.magic_number)
            continue;
         bool comment_match=(HistoryOrderGetString(candidate,ORDER_COMMENT)==OrderComment(intent));
         if(expected_ticket>0 && candidate!=expected_ticket && comment_match)
           {
            reason="PENDING_HISTORY_ORDER_TICKET_COLLISION_FOR_DURABLE_INTENT";
            return false;
           }
         // Ticket-less recovery relies on the broker preserving ORDER_COMMENT.
         // A same symbol/magic order placed at or after this intent's creation
         // whose comment differs (altered, truncated or absent) makes ownership
         // ambiguous: fail closed instead of silently skipping it. HALT and the
         // reservation are retained by the caller either way.
         if(expected_ticket==0 && !comment_match &&
            (datetime)HistoryOrderGetInteger(candidate,ORDER_TIME_SETUP)>=intent.created_at)
           {
            reason="PENDING_HISTORY_ORDER_COMMENT_MISMATCH_OWNERSHIP_AMBIGUOUS";
            return false;
           }
         bool correlated=(expected_ticket>0?candidate==expected_ticket:comment_match);
         if(!correlated) continue;
         ENUM_ORDER_STATE candidate_state;
         string match_reason="";
         if(!HistoryOrderMatches(candidate,intent,decision,candidate_state,match_reason))
           {
            reason=match_reason;
            return false;
           }
         matches++;
         matched_ticket=candidate;
         matched_state=candidate_state;
        }
      if(matches>1)
        {
         reason="MULTIPLE_HISTORY_ORDERS_MATCH_INTENT";
         return false;
        }
      if(matches==1)
        {
         if(order_ticket>0 && order_ticket!=matched_ticket)
           {
            reason="ACTIVE_AND_HISTORY_ORDER_TICKET_CONFLICT";
            return false;
           }
         order_ticket=matched_ticket;
         history_state=matched_state;
        }
      return true;
     }

   bool ReconcileEntryDeals(const ulong order_ticket,
                            const STR1_TradeIntent &intent,
                            const STR1_RiskDecision &decision,
                            double &filled_volume,double &average_price,
                            ulong &position_identifier,string &reason)
     {
      reason="";
      filled_volume=0.0;
      average_price=0.0;
      position_identifier=0;
      double notional=0.0;
      int matched_deals=0;
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="PENDING_HISTORY_DEAL_ENUMERATION_FAILED";
            return false;
           }
         if((ulong)HistoryDealGetInteger(deal,DEAL_ORDER)!=order_ticket)
            continue;
         matched_deals++;
         ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
         ENUM_DEAL_TYPE type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
         double price=HistoryDealGetDouble(deal,DEAL_PRICE);
         ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         ENUM_DEAL_TYPE expected_type=(intent.side==STR1_SIDE_BUY?
                                        DEAL_TYPE_BUY:DEAL_TYPE_SELL);
         if(entry!=DEAL_ENTRY_IN || type!=expected_type ||
            HistoryDealGetString(deal,DEAL_SYMBOL)!=intent.symbol ||
            (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=intent.magic_number ||
            !MathIsValidNumber(volume) || volume<=0.0 ||
            !MathIsValidNumber(price) || price<=0.0 ||
            position_id==0)
           {
            reason="PENDING_ENTRY_DEAL_IDENTITY_OR_DIRECTION_INVALID";
            return false;
           }
         if((intent.side==STR1_SIDE_BUY &&
             price>intent.pending_limit_price+
                   SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE)*0.51) ||
            (intent.side==STR1_SIDE_SELL &&
             price<intent.pending_limit_price-
                   SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE)*0.51))
           {
            reason="PENDING_EXECUTION_PRICE_BREACHED_PROTECTED_LIMIT";
            return false;
           }
         if(position_identifier>0 && position_identifier!=position_id)
           {
            reason="PENDING_DEALS_HAVE_MULTIPLE_POSITION_IDENTIFIERS";
            return false;
           }
         position_identifier=position_id;
         filled_volume+=volume;
         notional+=volume*price;
        }
      if(filled_volume>decision.approved_volume+0.00000001)
        {
         reason="PENDING_ORDER_OVERFILLED";
         return false;
        }
      if(matched_deals>0 && filled_volume>0.0)
         average_price=notional/filled_volume;
      return true;
     }

   bool FindLivePosition(const STR1_TradeIntent &intent,const ulong position_identifier,
                         ulong &position_ticket,double &volume,double &entry,
                         double &stop_loss,double &take_profit,string &reason)
     {
      reason="";
      position_ticket=0;
      volume=0.0;
      entry=0.0;
      stop_loss=0.0;
      take_profit=0.0;
      int matches=0;
      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0)
           {
            reason="PENDING_POSITION_ENUMERATION_FAILED";
            return false;
           }
         if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=position_identifier)
            continue;
         if(PositionGetString(POSITION_SYMBOL)!=intent.symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC)!=intent.magic_number ||
            PositionGetInteger(POSITION_TYPE)!=
               (intent.side==STR1_SIDE_BUY?POSITION_TYPE_BUY:POSITION_TYPE_SELL))
           {
            reason="PENDING_POSITION_IDENTITY_OR_DIRECTION_MISMATCH";
            return false;
           }
         matches++;
         position_ticket=ticket;
         volume=PositionGetDouble(POSITION_VOLUME);
         entry=PositionGetDouble(POSITION_PRICE_OPEN);
         stop_loss=PositionGetDouble(POSITION_SL);
         take_profit=PositionGetDouble(POSITION_TP);
        }
      if(matches>1)
        {
         reason="PENDING_POSITION_IDENTIFIER_NOT_UNIQUE";
         return false;
        }
      return(matches==1);
     }

   void RestoreIntentAndDecision(const STR1_PendingOrderRecord &record,
                                 STR1_TradeIntent &intent,
                                 STR1_RiskDecision &decision)
     {
      ZeroMemory(intent);
      intent.intent_id=record.intent_id;
      intent.strategy_id=record.strategy_id;
      intent.strategy_version=record.strategy_version;
      intent.symbol=record.symbol;
      intent.side=record.side;
      intent.entry_kind=STR1_ENTRY_STOP_LIMIT;
      intent.pending_trigger_price=record.trigger_price;
      intent.pending_limit_price=record.limit_price;
      intent.pending_expiration=record.expiration_time;
      intent.magic_number=record.magic_number;
      intent.requested_volume=record.volume;
      intent.reference_bid=record.reference_bid;
      intent.reference_ask=record.reference_ask;
      intent.source_quote_time_msc=record.source_quote_time_msc;
      intent.stop_loss_price=record.stop_loss_price;
      intent.take_profit_price=record.take_profit_price;
      intent.max_risk_account_currency=record.max_risk_account_currency;
      intent.max_spread_points=record.max_spread_points;
      intent.max_quote_age_seconds=record.max_quote_age_seconds;
      intent.created_at=record.intent_created_at;
      intent.expires_at=record.intent_expires_at;

      STR1_ClearRiskDecision(decision);
      decision.allowed=true;
      decision.reason_code=STR1_RISK_ALLOW;
      decision.reason="RESTORED_FROM_PENDING_JOURNAL";
      decision.intent_id=record.intent_id;
      decision.policy_id=record.risk_policy_id;
      decision.policy_fingerprint=record.risk_policy_fingerprint;
      decision.intent_fingerprint=record.intent_fingerprint;
      decision.approved_volume=record.volume;
      decision.calculated_stop_risk=record.reserved_risk;
      decision.reserved_risk=record.reserved_risk;
      decision.required_margin=record.reserved_margin;
      decision.decision_time=record.updated_at;
     }

public:
   CSTR1PendingStopLimitAdapter(void) {}

   // Durable, idempotent reservation-release protocol
   // (rebuild/E1_STOP_LIMIT_LIFECYCLE/RESERVATION_RELEASE_PROTOCOL.md).
   // PRECONDITION: the caller has already verified the terminal broker
   // evidence for `kind`. This function sends no broker request.
   //   step 1  terminal evidence verified (caller)
   //   step 2  read the ledger commit state of this release
   //   step 3  append the governor release (the single commit point), unless
   //           step 2 shows it is already committed by exactly this kind
   //   step 4  append the terminal journal record
   // A crash or write failure between 3 and 4 leaves a COMMITTED release with
   // a non-terminal journal row; the next pass performs step 4 only. A
   // reservation is therefore never released twice and a journal row never
   // claims a release the ledger does not hold. Any conflict, unreadable
   // ledger, failed release or failed completion latches HALT (never cleared
   // here) and leaves the journal row non-terminal for the next pass.
   bool CommitReleaseThenJournal(const string intent_id,const int kind,
                                 const STR1_TradeIntent &intent,
                                 const STR1_RiskDecision &decision,
                                 const ulong order_ticket,const double filled_volume,
                                 const ulong position_identifier,
                                 const ulong position_ticket,
                                 const ENUM_STR1_PENDING_STATE terminal_state,
                                 CSTR1AccountRiskGovernor &governor,
                                 CSTR1PendingOrderJournal &journal,
                                 string &outcome,string &reason)
     {
      reason="";
      outcome="";
      string state_reason="";
      int commit=governor.ReleaseCommitState(intent_id,kind,position_identifier,state_reason);
      if(commit==STR1_RELEASE_CONFLICT)
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "RELEASE_COMMIT_STATE_CONFLICT_OR_UNREADABLE",governor);
         outcome="RELEASE_CONFLICT_HALTED_RECORD_RETAINED";
         reason=state_reason;
         return false;
        }
      bool prior_commit=(commit==STR1_RELEASE_COMMITTED);
      // Duplicate request after full completion: no write of any kind.
      STR1_PendingOrderRecord existing;
      bool found=false;
      string get_reason="";
      if(!journal.Get(intent_id,existing,found,get_reason) || !found)
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "RELEASE_PROTOCOL_JOURNAL_UNREADABLE",governor);
         outcome="JOURNAL_UNREADABLE_HALTED_NO_RELEASE_ATTEMPTED";
         reason=(get_reason!=""?get_reason:"PENDING_JOURNAL_INTENT_NOT_FOUND");
         return false;
        }
      if(prior_commit && existing.state==terminal_state)
        {
         outcome="ALREADY_COMPLETE_NO_ACTION";
         return true;
        }
      if(!prior_commit)
        {
         bool released=false;
         string release_reason="";
         if(kind==STR1_RELEASE_KIND_PRE_SEND)
            released=governor.ReleasePreSend(intent_id,release_reason);
         else if(kind==STR1_RELEASE_KIND_PENDING_NO_FILL)
            released=governor.ReleasePendingNoFill(intent,decision,order_ticket,release_reason);
         else if(kind==STR1_RELEASE_KIND_FLAT_POSITION)
            released=governor.ReleaseAfterFlatHistory(intent_id,position_identifier,release_reason,filled_volume);
         else if(kind==STR1_RELEASE_KIND_DEFINITIVE_REJECT)
            released=governor.ReleaseRefusedAtGate(intent_id,release_reason);
         else
            release_reason="RELEASE_KIND_NOT_RELEASABLE_DURING_RECOVERY";
         if(!released)
           {
            // A failed or short append may still have reached the file. Only an
            // exact committed release is accepted; anything else fails closed.
            string recheck_reason="";
            if(governor.ReleaseCommitState(intent_id,kind,position_identifier,
                                           recheck_reason)!=STR1_RELEASE_COMMITTED)
              {
               LatchUnknownAndHalt(intent_id,position_identifier,
                                   "RESERVATION_RELEASE_NOT_COMMITTED",governor);
               outcome="RELEASE_NOT_COMMITTED_HALTED_RESERVATION_RETAINED";
               reason=release_reason;
               return false;
              }
           }
        }
      string journal_reason="";
      if(!journal.Update(intent_id,terminal_state,order_ticket,filled_volume,
                         position_identifier,position_ticket,journal_reason))
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "RELEASE_COMMITTED_JOURNAL_COMPLETION_PENDING",governor);
         outcome="RELEASE_COMMITTED_JOURNAL_COMPLETION_PENDING_HALTED";
         reason=journal_reason;
         return false;
        }
      outcome=(prior_commit?"COMPLETED_PRIOR_COMMITTED_RELEASE":"RELEASED_AND_RECORDED");
      return true;
     }

   // PREPARED does not prove that nothing was sent: later records may have been
   // lost. Recovery therefore never releases. It only completes the journal row
   // of a release already committed in the ledger while no matching exposure is
   // visible. Anything else keeps the reservation and the record and raises HALT.
   bool RecoverPreparedWithoutSend(const string intent_id,
                                   CSTR1AccountRiskGovernor &governor,
                                   CSTR1PendingOrderJournal &journal,
                                   STR1_ExecutionReport &report,string &reason)
     {
      STR1_TradeIntent no_intent;
      ZeroMemory(no_intent);
      STR1_RiskDecision no_decision;
      STR1_ClearRiskDecision(no_decision);
      string outcome="",evidence="";
      STR1_PendingOrderRecord record;
      bool found=false;
      if(governor.ReleaseCommitState(intent_id,STR1_RELEASE_KIND_PRE_SEND,0,evidence)!=
         STR1_RELEASE_COMMITTED || !journal.Get(intent_id,record,found,evidence) || !found ||
         MatchingOrderOrPositionExists(record.symbol,record.magic_number))
        {
         string ignored="",halt_error="";
         governor.MarkUnknown(intent_id,ignored);
         bool halted=(governor.IsHaltDurable() ||
                      governor.EnableMasterKillSwitch("PREPARED_OUTCOME_UNCERTAIN",halt_error));
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="PREPARED_OUTCOME_UNCERTAIN_NOTHING_RELEASED";
         reason="PREPARED_OUTCOME_UNCERTAIN_OWNER_REVIEW_REQUIRED "+evidence+
                (halted?"":" HALT_NOT_STORED "+halt_error);
         return false;
        }
      if(!CommitReleaseThenJournal(intent_id,STR1_RELEASE_KIND_PRE_SEND,
                                   no_intent,no_decision,0,0.0,0,0,
                                   STR1_PENDING_ABORTED,governor,journal,
                                   outcome,reason))
        {
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="PREPARED_RECOVERY_"+outcome;
         return false;
        }
      report.state=STR1_EXEC_REJECTED;
      report.reconciliation_note="CRASH_RECOVERY_ABORTED_PREPARED_REQUEST_BEFORE_SEND_"+outcome;
      return true;
     }

   // Compares the ledger with the journal. Reads only; releases nothing.
   // Ledger, journal, ledger again: if another program changed the ledger in
   // between, the comparison is repeated once and then reported as unreadable.
   // in_flight_intent is the caller's own reservation that has legitimately not
   // reached the journal yet; pass "" everywhere else.
   int CheckPersistenceConsistency(const string in_flight_intent,
                                   CSTR1AccountRiskGovernor &governor,
                                   CSTR1PendingOrderJournal &journal,
                                   STR1_ConsistencyReport &out)
     {
      STR1_Reservation rows[],again[];
      STR1_PendingOrderRecord records[];
      datetime newest=0,newest_again=0;
      string reason="";
      bool stable=false;
      for(int attempt=0;attempt<2 && !stable;attempt++)
        {
         out.result=STR1_PAIR_CONSISTENT;
         out.detail="";
         out.orphan_count=0;
         out.orphan_intents="";
         out.uncertain_prepared=0;
         out.newest_event=0;
         out.halted=true;
         out.journal_witness=STR1_WITNESS_UNPROVEN;
         out.witness_note="NOT_READ";
         bool first_halted=true;
         if(!governor.GetReservations(rows,newest,first_halted,reason) ||
            !journal.GetAll(records,reason) ||
            !governor.GetReservations(again,newest_again,out.halted,reason))
           {
            NotePair(out,(IsPersistenceDamage(reason)?STR1_PAIR_INCONSISTENT:
                                                      STR1_PAIR_UNREADABLE),reason);
            return out.result;
           }
         stable=SameReservations(rows,again);
         out.journal_witness=journal.WitnessState(out.witness_note);
        }
      if(!stable)
        {
         NotePair(out,STR1_PAIR_UNREADABLE,"LEDGER_CHANGED_DURING_CONSISTENCY_CHECK");
         return out.result;
        }

      out.newest_event=newest_again;
      int matched=0;
      for(int j=0;j<ArraySize(records);j++)
         if(records[j].updated_at>out.newest_event) out.newest_event=records[j].updated_at;
      for(int i=0;i<ArraySize(rows);i++)
        {
         int index=-1;
         for(int j=0;j<ArraySize(records) && index<0;j++)
            if(records[j].intent_id==rows[i].intent_id) index=j;
         if(index>=0)
           {
            matched++;
            int pair=ClassifyPair(rows[i],records[index]);
            if(records[index].state==STR1_PENDING_PREPARED &&
               rows[i].state!=STR1_RESERVATION_RELEASED) out.uncertain_prepared++;
            NotePair(out,pair,(pair==STR1_PAIR_INCONSISTENT?"LEDGER_JOURNAL_CONTRADICTION":
                               "INTERRUPTED_OPERATION")+" intent="+rows[i].intent_id+
                     " ledger_state="+(string)(int)rows[i].state+
                     " journal_state="+(string)(int)records[index].state);
            continue;
           }
         if(rows[i].intent_id==in_flight_intent &&
            rows[i].state==STR1_RESERVATION_RESERVED) continue;
         // Released before anything was sent, or another strategy's finished row.
         if(rows[i].state==STR1_RESERVATION_RELEASED &&
            (rows[i].strategy_id!=STR1_PENDING_OWN_STRATEGY ||
             (rows[i].release_event=="RELEASE" &&
              rows[i].release_prior_state==(int)STR1_RESERVATION_RESERVED))) continue;
         string who="intent="+rows[i].intent_id+" strategy="+rows[i].strategy_id+
                    " ledger_state="+(string)(int)rows[i].state;
         if(rows[i].strategy_id!=STR1_PENDING_OWN_STRATEGY)
            NotePair(out,STR1_PAIR_UNATTRIBUTED,"RESERVATION_OF_STRATEGY_WITHOUT_JOURNAL "+who);
         else if(rows[i].state==STR1_RESERVATION_RESERVED)
           {
            out.orphan_count++;
            out.orphan_intents+=(out.orphan_intents==""?"":",")+rows[i].intent_id;
            NotePair(out,STR1_PAIR_RECOVERABLE,
                     "ORPHANED_RESERVATION_NO_JOURNAL_RECORD_OWNER_DECISION_REQUIRED "+who);
           }
         else
            NotePair(out,STR1_PAIR_INCONSISTENT,"JOURNAL_HISTORY_MISSING "+who);
        }
      if(matched!=ArraySize(records))
         NotePair(out,STR1_PAIR_INCONSISTENT,"JOURNAL_RECORD_WITHOUT_RESERVATION count="+
                  (string)(ArraySize(records)-matched));
      return out.result;
     }

   // Latches HALT for damaged or contradictory history and for a PREPARED
   // record whose outcome is uncertain. Keeps every reservation and record
   // exactly as found.
   void HaltIfInconsistent(const STR1_ConsistencyReport &found,
                           CSTR1AccountRiskGovernor &governor)
     {
      bool inconsistent=(found.result==STR1_PAIR_INCONSISTENT);
      bool replaced=(found.journal_witness==STR1_WITNESS_CONTRADICTS);
      if((!inconsistent && !replaced && found.uncertain_prepared==0) || governor.IsHaltDurable()) return;
      string ignored="";
      if(replaced && !inconsistent)
        {
         governor.EnableMasterKillSwitch("JOURNAL_REPLACED_OR_ROLLED_BACK",ignored);
         return;
        }
      governor.EnableMasterKillSwitch((inconsistent?"LEDGER_JOURNAL_INCONSISTENT":
                                       "PREPARED_OUTCOME_UNCERTAIN"),ignored);
     }

   // Every condition the persistent state must meet before a new submission.
   bool PersistenceReadyForSubmission(const string in_flight_intent,
                                      CSTR1AccountRiskGovernor &governor,
                                      CSTR1PendingOrderJournal &journal,string &reason)
     {
      reason="";
      STR1_ConsistencyReport found;
      if(CheckPersistenceConsistency(in_flight_intent,governor,journal,found)!=
         STR1_PAIR_CONSISTENT)
        {
         HaltIfInconsistent(found,governor);
         reason="PERSISTENCE_NOT_CONSISTENT_SUBMISSION_BLOCKED "+found.detail;
         return false;
        }
      if(found.halted || governor.IsHaltActive())
        {
         reason="PERSISTENT_ACCOUNT_KILL_SWITCH_ACTIVE";
         return false;
        }
      if(found.journal_witness!=STR1_WITNESS_OK)
        {
         HaltIfInconsistent(found,governor);
         reason="PERSISTENCE_NOT_PROVEN_SUBMISSION_BLOCKED "+found.witness_note;
         return false;
        }
      if(STR1_ServerTime()<found.newest_event)
        {
         reason="EVENT_TIME_BEFORE_PERSISTED_HISTORY SUBMISSION_BLOCKED";
         return false;
        }
      return governor.SetupEvidenceAllowsNewExposure(reason);
     }

   bool SubmitPendingStopLimitOnce(const STR1_TradeIntent &intent,
                                   const STR1_RiskPolicy &policy,
                                   const STR1_RiskDecision &decision,
                                   CSTR1AccountRiskGovernor &governor,
                                   CSTR1PendingOrderJournal &journal,
                                   STR1_ExecutionReport &report,string &reason)
     {
      reason="";
      STR1_ClearExecutionReport(report);
      report.intent_id=intent.intent_id;
      report.symbol=intent.symbol;
      report.side=intent.side;
      report.requested_volume=decision.approved_volume;
      report.source_quote_time_msc=intent.source_quote_time_msc;

      if(intent.entry_kind!=STR1_ENTRY_STOP_LIMIT ||
         !decision.allowed || decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id ||
         decision.approved_volume<=0.0)
        {
         reason="PENDING_SUBMISSION_RISK_DECISION_NOT_BOUND_TO_STOP_LIMIT_INTENT";
         report.state=STR1_EXEC_REJECTED;
         report.reconciliation_note="NO_ORDER_SENT_INVALID_PENDING_DECISION";
         return false;
        }
      if(!governor.ValidateReservedIntent(intent,policy,decision,reason))
        {
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="PENDING_DURABLE_RISK_RESERVATION_INVALID_NO_ORDER_SENT "+reason;
         return false;
        }
      if(!PersistenceReadyForSubmission(intent.intent_id,governor,journal,reason))
        {
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="NO_ORDER_SENT_PERSISTENCE_BLOCKED_RESERVATION_RETAINED "+reason;
         return false;
        }

      string journal_reason="";
      if(!journal.StorePrepared(intent,policy,decision,journal_reason))
        {
         reason="PENDING_JOURNAL_PREPARE_FAILED "+journal_reason;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="NO_ORDER_SENT_PENDING_JOURNAL_NOT_DURABLE";
         string ignored="";
         governor.EnableMasterKillSwitch("PENDING_JOURNAL_PREPARE_FAILED",ignored);
         return false;
        }

      MqlTradeRequest request;
      long request_quote_time_msc=0;
      if(!BuildPendingRequest(intent,policy,decision,request,
                              request_quote_time_msc,reason))
        {
         // Durable release protocol: ledger commit first, then the terminal
         // journal row. A failure between them is completed by recovery.
         string outcome="";
         if(!CommitReleaseThenJournal(intent.intent_id,STR1_RELEASE_KIND_PRE_SEND,
                                      intent,decision,0,0.0,0,0,STR1_PENDING_ABORTED,
                                      governor,journal,outcome,journal_reason))
           {
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            report.reconciliation_note="PREFLIGHT_FAILED_"+outcome;
            reason="PENDING_PREFLIGHT_RELEASE_PROTOCOL_INCOMPLETE "+journal_reason;
            return false;
           }
         report.state=STR1_EXEC_REJECTED;
         report.reconciliation_note="NO_ORDER_SENT_PREFLIGHT_FAILED_RESERVATION_RELEASED";
         return false;
        }
      report.request_quote_time_msc=request_quote_time_msc;

      MqlTradeCheckResult check;
      ZeroMemory(check);
      ulong check_start=GetMicrosecondCount();
      bool check_ok=OrderCheck(request,check);
      report.order_check_call_us=GetMicrosecondCount()-check_start;
      report.order_check_ok=check_ok;
      report.order_check_retcode=check.retcode;
      if(!check_ok || check.retcode!=0)
        {
         reason="PENDING_ORDERCHECK_FAILED retcode="+(string)check.retcode+
                " comment="+check.comment;
         // OrderCheck is non-submitting. Durable release protocol: ledger commit
         // first, then the terminal journal row; recovery completes any gap.
         string outcome="";
         if(!CommitReleaseThenJournal(intent.intent_id,STR1_RELEASE_KIND_PRE_SEND,
                                      intent,decision,0,0.0,0,0,STR1_PENDING_ABORTED,
                                      governor,journal,outcome,journal_reason))
           {
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            report.reconciliation_note="ORDERCHECK_FAILED_"+outcome;
            reason+="; PENDING_RELEASE_PROTOCOL_INCOMPLETE "+journal_reason;
            return false;
           }
         report.state=STR1_EXEC_REJECTED;
         report.reconciliation_note="ORDERCHECK_FAILED_NO_ORDER_SENT_RESERVATION_RELEASED";
         return false;
        }

      // The E2 reservation is moved to SUBMITTED before the journal enters
      // SENDING and before the only OrderSend call. A crash in either gap is
      // reconciled from durable state; it never causes an automatic resend.
      if(!governor.MarkSubmitted(intent.intent_id,reason))
        {
         string ignored="";
         governor.EnableMasterKillSwitch("PENDING_MARK_SUBMITTED_FAILED",ignored);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="NO_ORDER_SENT_MARK_SUBMITTED_FAILED_RISK_RESERVATION_REQUIRES_RECONCILIATION";
         return false;
        }
      STR1_CRASH_POINT(41)
      if(!journal.Update(intent.intent_id,STR1_PENDING_SENDING,0,0.0,0,0,journal_reason))
        {
         string ignored="";
         governor.MarkUnknown(intent.intent_id,ignored);
         governor.EnableMasterKillSwitch("PENDING_JOURNAL_SENDING_WRITE_FAILED",ignored);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="NO_ORDER_SENT_JOURNAL_SENDING_WRITE_FAILED_RESERVATION_RETAINED";
         return false;
        }

      STR1_CRASH_POINT(42)
      // Last HALT check, made while holding the account lock that every
      // reservation, clear and lock-taking HALT needs. Nothing may be added
      // between the gate and OrderSend.
      string gate_reason="";
      if(!governor.BeginBrokerSubmission(intent.intent_id,gate_reason))
        {
         reason="SUBMISSION_GATE_REFUSED_NO_ORDER_SENT "+gate_reason;
         // Recorded like a definitive rejection: no order, no fill.
         string outcome="";
         bool closed=CommitReleaseThenJournal(intent.intent_id,
                                              STR1_RELEASE_KIND_DEFINITIVE_REJECT,
                                              intent,decision,0,0.0,0,0,
                                              STR1_PENDING_REJECTED_NO_FILL,
                                              governor,journal,outcome,journal_reason);
         report.state=(closed?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
         report.reconciliation_note="NO_ORDER_SENT_BLOCKED_AT_SUBMISSION_GATE_"+outcome;
         if(!closed) reason+="; "+journal_reason;
         return false;
        }
      MqlTradeResult result;
      ZeroMemory(result);
      ulong send_start=GetMicrosecondCount();
      bool permitted=false;
      bool api_ok=STR1_SendToBroker(request,result,permitted);
      governor.EndBrokerSubmission();
      report.order_send_call_us=GetMicrosecondCount()-send_start;
      report.trade_retcode=result.retcode;
      report.trade_comment=result.comment;
      report.order_ticket=result.order;
      report.deal_ticket=result.deal;
      report.fill_price=result.price;

      if(api_ok && result.order>0 &&
         (result.retcode==TRADE_RETCODE_PLACED ||
          result.retcode==TRADE_RETCODE_DONE ||
          result.retcode==TRADE_RETCODE_DONE_PARTIAL))
        {
         if(!journal.Update(intent.intent_id,STR1_PENDING_ACKNOWLEDGED,
                            result.order,0.0,0,0,journal_reason))
           {
            LatchUnknownAndHalt(intent.intent_id,0,
                                 "PENDING_JOURNAL_ACKNOWLEDGEMENT_WRITE_FAILED",
                                 governor);
            report.state=STR1_EXEC_UNKNOWN;
            report.reconciliation_note="BROKER_ORDER_TICKET_RETURNED_BUT_JOURNAL_ACK_WRITE_FAILED";
            reason=journal_reason;
            return false;
           }
         report.state=STR1_EXEC_SUBMITTED;
         report.reconciliation_note="PENDING_ORDER_ACKNOWLEDGED_AWAIT_ACTIVE_ORDER_HISTORY_AND_DEALS";
         return true;
        }

      if(api_ok && result.order==0 && IsDefinitiveRejectionRetcode(result.retcode))
        {
         bool released=governor.ReleaseDefinitiveRejection(intent.intent_id,
                                                           result.retcode,journal_reason);
         bool recorded=journal.Update(intent.intent_id,
                                      (released?STR1_PENDING_REJECTED_NO_FILL:
                                                STR1_PENDING_UNKNOWN_HALTED),
                                      0,0.0,0,0,journal_reason);
         if(!released || !recorded)
           {
            LatchUnknownAndHalt(intent.intent_id,0,
                                 "PENDING_DEFINITIVE_REJECTION_RELEASE_FAILED",
                                 governor);
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            report.reconciliation_note="DEFINITIVE_REJECTION_BUT_RESERVATION_OR_JOURNAL_NOT_RELEASED";
           }
         else
           {
            report.state=STR1_EXEC_REJECTED;
            report.reconciliation_note="DEFINITIVE_PENDING_REJECTION_NO_ORDER_OR_DEAL";
           }
         reason="PENDING_ORDER_REJECTED retcode="+(string)result.retcode+
                " comment="+result.comment;
         return false;
        }

      LatchUnknownAndHalt(intent.intent_id,0,
                          "PENDING_ORDER_SEND_OUTCOME_UNKNOWN",governor);
      string ignored="";
      journal.Update(intent.intent_id,STR1_PENDING_UNKNOWN_HALTED,
                     result.order,0.0,0,0,ignored);
      report.state=STR1_EXEC_UNKNOWN;
      report.reconciliation_note="ORDER_SEND_OUTCOME_UNKNOWN_KEEP_RESERVATION_NEVER_RESEND";
      reason="PENDING_ORDER_SEND_OUTCOME_UNKNOWN api_ok="+(api_ok?"true":"false")+
             " retcode="+(string)result.retcode+" "+result.comment;
      return false;
     }

   bool CancelPendingOrderOnce(const string intent_id,
                               const STR1_RiskPolicy &policy,
                               CSTR1AccountRiskGovernor &governor,
                               CSTR1PendingOrderJournal &journal,
                               STR1_ExecutionReport &report,string &reason)
     {
      reason="";
      STR1_ClearExecutionReport(report);
      report.intent_id=intent_id;
      // Contradictory records cannot identify the order safely. The operator
      // can still cancel it by hand in MetaTrader.
      STR1_ConsistencyReport persistence;
      if(CheckPersistenceConsistency("",governor,journal,persistence)>=STR1_PAIR_UNREADABLE)
        {
         HaltIfInconsistent(persistence,governor);
         reason="PENDING_CANCEL_PERSISTENCE_NOT_TRUSTWORTHY "+persistence.detail;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="CANCEL_NOT_SENT_PERSISTENCE_INCONSISTENT_OR_UNREADABLE";
         return false;
        }
      STR1_PendingOrderRecord record;
      bool found=false;
      string journal_reason="";
      if(!journal.Get(intent_id,record,found,journal_reason) || !found ||
         record.order_ticket==0)
        {
         reason="PENDING_CANCEL_JOURNAL_RECORD_OR_ORDER_TICKET_NOT_FOUND "+journal_reason;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      if(record.state!=STR1_PENDING_WORKING &&
         record.state!=STR1_PENDING_ACTIVATED &&
         record.state!=STR1_PENDING_PARTIAL_FILL)
        {
         reason="PENDING_CANCEL_STATE_DOES_NOT_ALLOW_ONE_SHOT_CANCEL";
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      if(!TradePermissions(reason))
        {
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="CANCEL_NOT_SENT_TRADE_PERMISSION_BLOCKED";
         return false;
        }
      if(!AccountBoundToPolicy(policy,reason) ||
         record.risk_policy_id!=policy.policy_id)
        {
         if(reason=="") reason="PENDING_CANCEL_RISK_POLICY_ID_MISMATCH";
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="CANCEL_NOT_SENT_ACCOUNT_OR_POLICY_IDENTITY_MISMATCH";
         return false;
        }
      STR1_TradeIntent cancel_intent;
      STR1_RiskDecision cancel_decision;
      RestoreIntentAndDecision(record,cancel_intent,cancel_decision);
      ENUM_ORDER_TYPE cancel_order_type;
      double cancel_order_volume=0.0;
      string identity_reason="";
      if(!ActiveOrderMatches(record.order_ticket,cancel_intent,cancel_decision,
                             cancel_order_type,cancel_order_volume,identity_reason))
        {
         // Nothing is sent and the durable record is unchanged; targeted
         // reconciliation decides whether the order is terminal.
         reason="PENDING_CANCEL_TARGET_NOT_PROVEN_ACTIVE_AND_OWNED "+identity_reason;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="CANCEL_NOT_SENT_TARGET_IDENTITY_UNPROVEN";
         return false;
        }

      if(record.filled_volume>0.0 &&
         record.filled_volume<record.volume-0.00000001)
        {
         string halt_reason="";
         governor.MarkUnknown(intent_id,halt_reason,record.position_identifier);
         governor.EnableMasterKillSwitch("STOP_LIMIT_PARTIAL_FILL_REMAINDER_CANCEL",halt_reason);
        }

      if(!journal.Update(intent_id,STR1_PENDING_CANCEL_REQUESTED,
                         record.order_ticket,record.filled_volume,
                         record.position_identifier,record.position_ticket,
                         journal_reason))
        {
         reason="PENDING_CANCEL_INTENT_NOT_DURABLE "+journal_reason;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }

      ulong active_ticket=0;
      for(int i=0;i<OrdersTotal();i++)
        {
         ulong ticket=OrderGetTicket(i);
         if(ticket==0)
           {
            reason="PENDING_CANCEL_ACTIVE_ORDER_ENUMERATION_FAILED";
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            LatchUnknownAndHalt(intent_id,record.position_identifier,
                                "PENDING_CANCEL_ORDER_ENUMERATION_FAILED",governor);
            return false;
           }
         if(ticket==record.order_ticket)
            active_ticket=ticket;
        }
      if(active_ticket==0)
        {
         reason="PENDING_CANCEL_ORDER_NOT_ACTIVE_RECONCILE_HISTORY_NO_SECOND_SEND";
         report.state=STR1_EXEC_UNKNOWN;
         report.reconciliation_note=reason;
         return false;
        }

      MqlTradeRequest request;
      MqlTradeResult result;
      ZeroMemory(request);
      ZeroMemory(result);
      request.action=TRADE_ACTION_REMOVE;
      request.order=record.order_ticket;
      bool permitted=false;
      bool api_ok=STR1_SendToBroker(request,result,permitted);
      report.trade_retcode=result.retcode;
      report.trade_comment=result.comment;
      report.order_ticket=record.order_ticket;
      if(api_ok && result.retcode==TRADE_RETCODE_DONE)
        {
         if(!journal.Update(intent_id,STR1_PENDING_CANCEL_ACKNOWLEDGED,
                            record.order_ticket,record.filled_volume,
                            record.position_identifier,record.position_ticket,
                            journal_reason))
           {
            LatchUnknownAndHalt(intent_id,record.position_identifier,
                                "PENDING_CANCEL_ACK_JOURNAL_WRITE_FAILED",governor);
            reason=journal_reason;
            report.state=STR1_EXEC_UNKNOWN;
            return false;
           }
         report.state=STR1_EXEC_CLOSING;
         report.reconciliation_note="CANCEL_REQUEST_ACKNOWLEDGED_ORDER_ABSENCE_NOT_YET_CONFIRMED";
         return true;
        }

      LatchUnknownAndHalt(intent_id,record.position_identifier,
                          "PENDING_CANCEL_OUTCOME_UNKNOWN",governor);
      journal.Update(intent_id,STR1_PENDING_UNKNOWN_HALTED,
                     record.order_ticket,record.filled_volume,
                     record.position_identifier,record.position_ticket,journal_reason);
      report.state=STR1_EXEC_UNKNOWN;
      report.reconciliation_note="CANCEL_OUTCOME_UNKNOWN_NO_AUTOMATIC_RETRY_KEEP_RISK_RESERVATION";
      reason="PENDING_CANCEL_OUTCOME_UNKNOWN api_ok="+(api_ok?"true":"false")+
             " retcode="+(string)result.retcode+" "+result.comment;
      return false;
     }

   bool ReconcilePendingOrder(const string intent_id,
                              const STR1_RiskPolicy &policy,
                              CSTR1AccountRiskGovernor &governor,
                              CSTR1PendingOrderJournal &journal,
                              STR1_ExecutionReport &report,string &reason)
     {
      reason="";
      STR1_ClearExecutionReport(report);
      report.intent_id=intent_id;
      STR1_PendingOrderRecord record;
      bool found=false;
      string journal_reason="";
      if(!journal.Get(intent_id,record,found,journal_reason) || !found)
        {
         reason="PENDING_RECONCILIATION_JOURNAL_RECORD_NOT_FOUND "+journal_reason;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      report.symbol=record.symbol;
      report.side=record.side;
      report.requested_volume=record.volume;
      report.filled_volume=record.filled_volume;
      report.order_ticket=record.order_ticket;
      report.position_identifier=record.position_identifier;

      if(record.state==STR1_PENDING_ABORTED ||
         record.state==STR1_PENDING_CANCELLED_NO_FILL ||
         record.state==STR1_PENDING_REJECTED_NO_FILL ||
         record.state==STR1_PENDING_CLOSED_CONFIRMED)
        {
         report.state=(record.state==STR1_PENDING_CLOSED_CONFIRMED?
                       STR1_EXEC_FLAT_RECONCILED:STR1_EXEC_REJECTED);
         report.reconciliation_note="PENDING_RECORD_TERMINAL_NO_NEW_BROKER_ACTION";
         return true;
        }

      STR1_TradeIntent intent;
      STR1_RiskDecision decision;
      RestoreIntentAndDecision(record,intent,decision);
      if(record.risk_policy_id!=policy.policy_id)
        {
         reason="PENDING_RECONCILIATION_RISK_POLICY_ID_CHANGED";
         LatchUnknownAndHalt(intent_id,record.position_identifier,
                             "PENDING_RECONCILIATION_POLICY_MISMATCH",governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }

      if(record.state==STR1_PENDING_PREPARED)
        {
         // Never releases: completes a release committed before a stop,
         // otherwise keeps everything and raises HALT.
         return RecoverPreparedWithoutSend(intent_id,governor,journal,report,reason);
        }

      if(record.state==STR1_PENDING_PROTECTED)
        {
         // A protected position normally disappears through its server-side
         // SL/TP. Ownership revalidation needs a live position, so absence is
         // checked first and routed to verified flat-history release; it must
         // not latch a permanent HALT that makes the release path unreachable.
         string identity_reason="";
         if(!AccountBoundToPolicy(policy,identity_reason))
           {
            reason=identity_reason;
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            return false;
           }
         if(record.position_ticket==0 || record.position_identifier==0)
           {
            reason="PROTECTED_RECORD_WITHOUT_POSITION_IDENTITY";
            LatchUnknownAndHalt(intent_id,record.position_identifier,
                                "PROTECTED_RECORD_WITHOUT_POSITION_IDENTITY",governor);
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            return false;
           }
         if(PositionSelectByTicket(record.position_ticket))
           {
            string validate_reason="";
            if(!governor.ValidateVisiblePosition(intent_id,policy,intent.symbol,
                                                  intent.magic_number,
                                                  record.position_ticket,validate_reason))
              {
               LatchUnknownAndHalt(intent_id,record.position_identifier,
                                   "PROTECTED_POSITION_OWNERSHIP_REVALIDATION_FAILED",governor);
               report.state=STR1_EXEC_MANUAL_INTERVENTION;
               reason=validate_reason;
               return false;
              }
           }
         else
           {
            if(!HistorySelect(record.intent_created_at-60,TimeTradeServer()+60))
              {
               reason="PROTECTED_POSITION_CLOSE_HISTORY_UNAVAILABLE";
               report.state=STR1_EXEC_UNKNOWN;
               return false;
              }
            string outcome="";
            if(!CommitReleaseThenJournal(intent_id,STR1_RELEASE_KIND_FLAT_POSITION,
                                         intent,decision,record.order_ticket,
                                         record.filled_volume,record.position_identifier,
                                         record.position_ticket,STR1_PENDING_CLOSED_CONFIRMED,
                                         governor,journal,outcome,reason))
              {
               report.state=STR1_EXEC_UNKNOWN;
               report.reconciliation_note="PROTECTED_FLAT_"+outcome;
               return false;
              }
            report.state=STR1_EXEC_FLAT_RECONCILED;
            report.reconciliation_note="POSITION_FLAT_AND_EXIT_HISTORY_CONFIRMED";
            return true;
           }
         report.state=STR1_EXEC_POSITION_VISIBLE;
         report.reconciliation_note="POSITION_REMAINS_VISIBLE_WITH_DURABLE_RISK_RESERVATION";
         return true;
        }

      if(record.state==STR1_PENDING_SENDING)
        {
         // A definitive rejection is released at send time only. If that ledger
         // release committed but the REJECTED_NO_FILL journal write did not,
         // complete the journal (never release again) provided no matching
         // order or position exists. Otherwise fall through to UNKNOWN.
         string reject_state_reason="";
         if(governor.ReleaseCommitState(intent_id,STR1_RELEASE_KIND_DEFINITIVE_REJECT,0,
                                        reject_state_reason)==STR1_RELEASE_COMMITTED &&
            !MatchingOrderOrPositionExists(intent.symbol,intent.magic_number))
           {
            string outcome="";
            if(!CommitReleaseThenJournal(intent_id,STR1_RELEASE_KIND_DEFINITIVE_REJECT,
                                         intent,decision,0,0.0,0,0,
                                         STR1_PENDING_REJECTED_NO_FILL,
                                         governor,journal,outcome,reason))
              {
               report.state=STR1_EXEC_MANUAL_INTERVENTION;
               report.reconciliation_note="DEFINITIVE_REJECTION_"+outcome;
               return false;
              }
            report.state=STR1_EXEC_REJECTED;
            report.reconciliation_note="DEFINITIVE_REJECTION_RELEASE_COMPLETED_AFTER_RESTART";
            return true;
           }

         // SENDING is durable immediately before the only OrderSend call. After
         // a restart the broker outcome is unknown by definition: latch HALT,
         // move the journal to UNKNOWN_HALTED (from which evidence-based
         // transitions are legal) and reconcile from broker evidence. Never
         // resend.
         LatchUnknownAndHalt(intent_id,0,"PENDING_RESTART_WHILE_SENDING_OUTCOME_UNKNOWN",governor);
         if(!journal.Update(intent_id,STR1_PENDING_UNKNOWN_HALTED,0,0.0,0,0,journal_reason))
           {
            reason="PENDING_SENDING_RECOVERY_JOURNAL_WRITE_FAILED "+journal_reason;
            report.state=STR1_EXEC_UNKNOWN;
            return false;
           }
         record.state=STR1_PENDING_UNKNOWN_HALTED;
        }

      datetime now=TimeTradeServer();
      if(now<=0 || !HistorySelect(record.intent_created_at-60,now+60))
        {
         reason="PENDING_HISTORY_SELECT_FAILED";
         LatchUnknownAndHalt(intent_id,record.position_identifier,
                             "PENDING_HISTORY_UNAVAILABLE",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }

      ulong order_ticket=record.order_ticket;
      ENUM_ORDER_TYPE active_order_type=ORDER_TYPE_BUY_STOP_LIMIT;
      double current_order_volume=0.0;
      if(!FindActiveOrder(intent,decision,order_ticket,active_order_type,
                          current_order_volume,reason))
        {
         LatchUnknownAndHalt(intent_id,record.position_identifier,
                             "PENDING_ACTIVE_ORDER_IDENTITY_UNCERTAIN",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }
      ENUM_ORDER_STATE history_state=ORDER_STATE_STARTED;
      if(!FindHistoryOrder(intent,decision,order_ticket,history_state,reason))
        {
         LatchUnknownAndHalt(intent_id,record.position_identifier,
                             "PENDING_HISTORY_ORDER_IDENTITY_UNCERTAIN",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }

      if(order_ticket==0)
        {
         LatchUnknownAndHalt(intent_id,0,"PENDING_ORDER_TICKET_NOT_RECOVERABLE",governor);
         journal.Update(intent_id,STR1_PENDING_UNKNOWN_HALTED,0,0.0,0,0,journal_reason);
         report.state=STR1_EXEC_UNKNOWN;
         reason="PENDING_ORDER_NOT_FOUND_IN_ACTIVE_OR_HISTORY_BOOK";
         return false;
        }

      double filled_volume=0.0,average_fill_price=0.0;
      ulong position_identifier=0;
      if(!ReconcileEntryDeals(order_ticket,intent,decision,
                              filled_volume,average_fill_price,
                              position_identifier,reason))
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_ENTRY_DEAL_RECONCILIATION_FAILED",governor);
         journal.Update(intent_id,STR1_PENDING_UNKNOWN_HALTED,
                        order_ticket,record.filled_volume,
                        record.position_identifier,record.position_ticket,journal_reason);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }

      if(record.position_identifier>0 && position_identifier>0 &&
         record.position_identifier!=position_identifier)
        {
         reason="PENDING_POSITION_IDENTIFIER_CHANGED";
         LatchUnknownAndHalt(intent_id,record.position_identifier,
                             "PENDING_POSITION_IDENTIFIER_CHANGED",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }
      report.filled_volume=filled_volume;
      report.fill_price=average_fill_price;
      report.order_ticket=order_ticket;
      report.position_identifier=position_identifier;

      bool active=(order_ticket>0 && current_order_volume>0.0);
      if(active)
        {
         // The broker, not this program, ends an order at its expiry. If it has
         // not, stop new exposure; the order itself is left to the operator.
         bool overdue=(STR1_ServerTime()>
                       intent.pending_expiration+STR1_PENDING_EXPIRY_GRACE_SECONDS);
         if(overdue && !governor.IsHaltDurable())
           {
            string halt_error="";
            governor.EnableMasterKillSwitch("PENDING_ORDER_ACTIVE_AFTER_EXPIRY",halt_error);
           }
         if(MathAbs(current_order_volume+filled_volume-decision.approved_volume)>0.00000001)
           {
            reason="PENDING_ACTIVE_REMAINDER_AND_HISTORY_FILL_VOLUME_MISMATCH";
            LatchUnknownAndHalt(intent_id,position_identifier,
                                "PENDING_ACTIVE_REMAINDER_VOLUME_MISMATCH",governor);
            report.state=STR1_EXEC_UNKNOWN;
            return false;
           }
         if(filled_volume>0.00000001 &&
            filled_volume<decision.approved_volume-0.00000001)
           {
            string halt_error="";
            governor.MarkUnknown(intent_id,halt_error,position_identifier);
            governor.EnableMasterKillSwitch("STOP_LIMIT_PARTIAL_FILL_REQUIRES_RECONCILIATION",
                                            halt_error);
            if(record.state!=STR1_PENDING_PARTIAL_FILL &&
               record.state!=STR1_PENDING_CANCEL_REQUESTED &&
               record.state!=STR1_PENDING_CANCEL_ACKNOWLEDGED)
              {
               if(!journal.Update(intent_id,STR1_PENDING_PARTIAL_FILL,
                                  order_ticket,filled_volume,
                                  position_identifier,0,journal_reason))
                 {
                  report.state=STR1_EXEC_MANUAL_INTERVENTION;
                  reason=journal_reason;
                  return false;
                 }
              }
            // Reconciliation is observation plus local durable bookkeeping only.
            // It never sends a broker request: the remainder cancellation is an
            // operator-approved, one-shot action (CancelPendingOrderOnce).
            report.state=STR1_EXEC_PARTIAL;
            report.reconciliation_note=
               ((record.state==STR1_PENDING_CANCEL_REQUESTED ||
                 record.state==STR1_PENDING_CANCEL_ACKNOWLEDGED)?
                "PARTIAL_FILL_CANCELLATION_ALREADY_REQUESTED_AWAIT_TERMINAL_ORDER_STATE":
                "PARTIAL_FILL_REMAINDER_ACTIVE_OPERATOR_CANCEL_REQUIRED_KEEP_FULL_RISK_RESERVATION");
            return false;
           }
         if(filled_volume>=decision.approved_volume-0.00000001)
           {
            LatchUnknownAndHalt(intent_id,position_identifier,
                                "PENDING_FULL_VOLUME_BUT_ORDER_STILL_ACTIVE",governor);
            report.state=STR1_EXEC_UNKNOWN;
            reason="PENDING_ORDER_REMAINS_ACTIVE_AFTER_FULL_RECORDED_FILL";
            return false;
           }
         if(record.state==STR1_PENDING_CANCEL_REQUESTED ||
            record.state==STR1_PENDING_CANCEL_ACKNOWLEDGED)
           {
            report.state=STR1_EXEC_CLOSING;
            report.reconciliation_note="CANCEL_IN_PROGRESS_ACTIVE_ORDER_STILL_VISIBLE_NO_RETRY";
            return false;
           }
         ENUM_STR1_PENDING_STATE working_state=
            (active_order_type==(intent.side==STR1_SIDE_BUY?
                                 ORDER_TYPE_BUY_LIMIT:ORDER_TYPE_SELL_LIMIT)?
             STR1_PENDING_ACTIVATED:STR1_PENDING_WORKING);
         if(record.state!=working_state)
           {
            if(!journal.Update(intent_id,working_state,order_ticket,
                               filled_volume,0,0,journal_reason))
              {
               reason=journal_reason;
               LatchUnknownAndHalt(intent_id,0,
                                   "PENDING_WORKING_STATE_JOURNAL_UPDATE_FAILED",governor);
               report.state=STR1_EXEC_UNKNOWN;
               return false;
              }
           }
         if(overdue)
           {
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            reason="PENDING_ORDER_STILL_ACTIVE_AFTER_ITS_EXPIRY_OPERATOR_CANCEL_REQUIRED";
            return false;
           }
         report.state=STR1_EXEC_SUBMITTED;
         report.reconciliation_note=(working_state==STR1_PENDING_ACTIVATED?
                                     "STOP_LIMIT_TRIGGERED_LIMIT_ORDER_ACTIVE":
                                     "STOP_LIMIT_PENDING_ORDER_ACTIVE");
         return true;
        }

      if(!HistoryOrderMatches(order_ticket,intent,decision,history_state,reason))
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_TERMINAL_ORDER_RECONCILIATION_FAILED",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }

      // An order that ended before it was filled must account for its whole
      // volume: executed deals plus what the broker shows as unfilled. If it
      // does not, a deal is missing from the history and nothing is released.
      if(history_state!=ORDER_STATE_FILLED)
        {
         double unfilled=HistoryOrderGetDouble(order_ticket,ORDER_VOLUME_CURRENT);
         if(!MathIsValidNumber(unfilled) || unfilled<0.0 ||
            MathAbs(filled_volume+unfilled-decision.approved_volume)>0.00000001)
           {
            reason="PENDING_ENDED_ORDER_VOLUME_NOT_ACCOUNTED_FOR filled="+
                   DoubleToString(filled_volume,8)+" unfilled="+DoubleToString(unfilled,8);
            LatchUnknownAndHalt(intent_id,position_identifier,
                                "PENDING_ENDED_ORDER_VOLUME_NOT_ACCOUNTED_FOR",governor);
            if(record.state!=STR1_PENDING_UNKNOWN_HALTED &&
               !journal.Update(intent_id,STR1_PENDING_UNKNOWN_HALTED,
                               order_ticket,record.filled_volume,
                               record.position_identifier,record.position_ticket,journal_reason))
               reason+=" JOURNAL_WRITE_FAILED "+journal_reason;
            report.state=STR1_EXEC_UNKNOWN;
            return false;
           }
        }

      if(filled_volume<=0.00000001)
        {
         if(history_state!=ORDER_STATE_CANCELED &&
            history_state!=ORDER_STATE_EXPIRED &&
            history_state!=ORDER_STATE_REJECTED)
           {
            LatchUnknownAndHalt(intent_id,0,
                                "PENDING_NO_FILL_WITHOUT_TERMINAL_BROKER_STATE",governor);
            report.state=STR1_EXEC_UNKNOWN;
            return false;
           }
         ENUM_STR1_PENDING_STATE terminal_no_fill=
            (history_state==ORDER_STATE_REJECTED?
             STR1_PENDING_REJECTED_NO_FILL:STR1_PENDING_CANCELLED_NO_FILL);
         string outcome="";
         if(!CommitReleaseThenJournal(intent_id,STR1_RELEASE_KIND_PENDING_NO_FILL,
                                      intent,decision,order_ticket,0.0,0,0,
                                      terminal_no_fill,governor,journal,outcome,reason))
           {
            report.state=STR1_EXEC_MANUAL_INTERVENTION;
            report.reconciliation_note="TERMINAL_NO_FILL_"+outcome;
            return false;
           }
         report.state=STR1_EXEC_REJECTED;
         report.reconciliation_note="BROKER_TERMINAL_ORDER_CONFIRMED_NO_DEALS_RISK_RESERVATION_RELEASED";
         return true;
        }

      if(position_identifier==0 ||
         (history_state!=ORDER_STATE_FILLED &&
          history_state!=ORDER_STATE_CANCELED &&
          history_state!=ORDER_STATE_EXPIRED))
        {
         reason="PENDING_FILLED_VOLUME_WITHOUT_TERMINAL_ORDER_OR_POSITION_ID";
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_FILL_TERMINAL_EVIDENCE_INVALID",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }
      double confirmed_volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      if(!MathIsValidNumber(confirmed_volume_step) || confirmed_volume_step<=0.0)
        {
         reason="PENDING_CONFIRMED_FILL_VOLUME_STEP_INVALID";
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_CONFIRMED_FILL_VOLUME_STEP_INVALID",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }
      if(history_state==ORDER_STATE_FILLED &&
         MathAbs(filled_volume-decision.approved_volume)>confirmed_volume_step*0.51)
        {
         reason="PENDING_FILLED_ORDER_VOLUME_DOES_NOT_MATCH_APPROVED_VOLUME";
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_FILLED_ORDER_VOLUME_MISMATCH",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }
      bool partial=(filled_volume<decision.approved_volume-confirmed_volume_step*0.51);
      if(partial)
        {
         string halt_error="";
         governor.MarkUnknown(intent_id,halt_error,position_identifier);
         governor.EnableMasterKillSwitch("STOP_LIMIT_PARTIAL_FILL_REQUIRES_RECONCILIATION",
                                         halt_error);
        }
      else if(history_state!=ORDER_STATE_FILLED)
        {
         reason="FULL_VOLUME_FILL_WITH_NONFILLED_TERMINAL_ORDER_STATE";
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_FULL_FILL_ORDER_STATE_CONFLICT",governor);
         report.state=STR1_EXEC_UNKNOWN;
         return false;
        }

      // Persist a broker-confirmed deal state before attempting position
      // adoption or flat-history release. This makes restart recovery legal
      // from ACKNOWLEDGED / WORKING / CANCEL_ACKNOWLEDGED / UNKNOWN states.
      ENUM_STR1_PENDING_STATE fill_state=(partial?
                                          STR1_PENDING_PARTIAL_FILL:
                                          STR1_PENDING_FILLED_UNPROTECTED);
      if(record.state!=fill_state &&
         !journal.Update(intent_id,fill_state,order_ticket,filled_volume,
                         position_identifier,0,journal_reason))
        {
         reason="PENDING_FILL_STATE_JOURNAL_WRITE_FAILED "+journal_reason;
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_FILL_STATE_JOURNAL_WRITE_FAILED",governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }

      ulong position_ticket=0;
      double live_volume=0.0,live_entry=0.0,live_sl=0.0,live_tp=0.0;
      string position_reason="";
      bool position_found=FindLivePosition(intent,position_identifier,
                                            position_ticket,live_volume,live_entry,
                                            live_sl,live_tp,position_reason);
      if(!position_found && position_reason!="")
        {
         reason="PENDING_POSITION_IDENTITY_OR_ENUMERATION_FAILURE "+position_reason;
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_POSITION_IDENTITY_OR_ENUMERATION_FAILURE",
                             governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }

      if(!position_found)
        {
         string mark_reason="";
         governor.MarkUnknown(intent_id,mark_reason,position_identifier);
         if(!HistorySelect(record.intent_created_at-60,TimeTradeServer()+60))
           {
            LatchUnknownAndHalt(intent_id,position_identifier,
                                "PENDING_POSITION_NOT_VISIBLE_OR_FLAT_HISTORY_UNCONFIRMED",
                                governor);
            report.state=STR1_EXEC_UNKNOWN;
            return false;
           }
         string outcome="";
         if(!CommitReleaseThenJournal(intent_id,STR1_RELEASE_KIND_FLAT_POSITION,
                                      intent,decision,order_ticket,filled_volume,
                                      position_identifier,0,STR1_PENDING_CLOSED_CONFIRMED,
                                      governor,journal,outcome,reason))
           {
            report.state=STR1_EXEC_UNKNOWN;
            report.reconciliation_note="POSITION_FLAT_"+outcome;
            return false;
           }
         report.state=STR1_EXEC_FLAT_RECONCILED;
         report.reconciliation_note="ENTRY_AND_EXIT_HISTORY_RECONCILED_POSITION_ALREADY_FLAT";
         return true;
        }

      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      double volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      bool entry_within_protected_limit=
         (intent.side==STR1_SIDE_BUY?
          live_entry<=intent.pending_limit_price+tick_size*0.51:
          live_entry>=intent.pending_limit_price-tick_size*0.51);
      if(!MathIsValidNumber(tick_size) || tick_size<=0.0 ||
         !MathIsValidNumber(volume_step) || volume_step<=0.0 ||
         !MathIsValidNumber(live_entry) || live_entry<=0.0 ||
         !entry_within_protected_limit ||
         MathAbs(live_volume-filled_volume)>volume_step*0.51 ||
         !SamePrice(live_sl,intent.stop_loss_price,tick_size) ||
         !SamePrice(live_tp,intent.take_profit_price,tick_size))
        {
         reason="PENDING_LIVE_POSITION_VOLUME_ENTRY_OR_SERVER_SLTP_MISMATCH";
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_POST_FILL_SERVER_PROTECTION_FAILED",governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }

      if(!governor.ValidateFilledPositionRisk(intent,policy,decision,
                                              position_identifier,reason,
                                              filled_volume))
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_POST_FILL_RISK_VALIDATION_FAILED",governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      if(!governor.MarkBrokerVisible(intent_id,position_identifier,reason))
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_BROKER_VISIBLE_RESERVATION_WRITE_FAILED",governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      if(!journal.Update(intent_id,STR1_PENDING_PROTECTED,order_ticket,
                         filled_volume,position_identifier,position_ticket,
                         journal_reason))
        {
         LatchUnknownAndHalt(intent_id,position_identifier,
                             "PENDING_PROTECTED_JOURNAL_WRITE_FAILED",governor);
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         reason=journal_reason;
         return false;
        }

      report.order_ticket=order_ticket;
      report.position_identifier=position_identifier;
      report.filled_volume=filled_volume;
      report.state=STR1_EXEC_POSITION_VISIBLE;
      report.reconciliation_note=(partial?
         "PARTIAL_FILL_REMAINDER_TERMINAL_POSITION_PROTECTED_ACCOUNT_HALTED_OPERATOR_REVIEW_REQUIRED":
         "FULL_FILL_POSITION_AND_SERVER_SLTP_VERIFIED");
      return true;
     }

   // Owner reconciliation of a position that a person closed, or that was filled
   // late. Never called by itself: the harness calls it for one intent and one
   // position number typed by the operator. Sends nothing, never clears HALT.
   bool ReviewOwnerClose(const string intent_id,const ulong position_id,
                         CSTR1AccountRiskGovernor &governor,CSTR1PendingOrderJournal &journal,
                         STR1_PendingOrderRecord &record,STR1_CloseEvidence &evidence,string &reason)
     {
      STR1_ConsistencyReport files;
      if(CheckPersistenceConsistency("",governor,journal,files)>=STR1_PAIR_UNREADABLE)
        { reason="REVIEW_RECORDS_NOT_TRUSTWORTHY "+files.detail; return false; }
      if(!RecordUnderReview(intent_id,position_id,journal,record,reason)) return false;
      return governor.ReviewOwnerClose(intent_id,position_id,record.order_ticket,record.side==STR1_SIDE_BUY,
                                       record.filled_volume,evidence,reason);
     }
   bool CompleteOwnerClose(const string intent_id,const ulong position_id,const string confirmed_hash,
                           const string operator_reason,CSTR1AccountRiskGovernor &governor,
                           CSTR1PendingOrderJournal &journal,string &outcome,string &reason)
     {
      outcome="NOT_RECONCILED_HALT_AND_RESERVATION_KEPT";
      STR1_ConsistencyReport files;
      if(CheckPersistenceConsistency("",governor,journal,files)>=STR1_PAIR_UNREADABLE)
        { reason="REVIEW_RECORDS_NOT_TRUSTWORTHY "+files.detail; return false; }
      STR1_PendingOrderRecord record;
      if(!RecordUnderReview(intent_id,position_id,journal,record,reason)) return false;
      STR1_CloseEvidence evidence;
      if(!governor.ReleaseAfterOwnerReview(intent_id,position_id,record.order_ticket,record.side==STR1_SIDE_BUY,
                                           record.filled_volume,confirmed_hash,operator_reason,evidence,reason)) return false;
      if(evidence.released) { outcome="LATE_FILL_RECONCILED_NO_RESERVATION_WAS_HELD"; return true; }
      // The ledger holds the release now. The common protocol completes the
      // journal, here or, after a stop, in the next automatic reconciliation.
      STR1_TradeIntent intent;
      STR1_RiskDecision decision;
      RestoreIntentAndDecision(record,intent,decision);
      if(!CommitReleaseThenJournal(intent_id,STR1_RELEASE_KIND_FLAT_POSITION,intent,decision,record.order_ticket,
                                   evidence.entered,position_id,record.position_ticket,STR1_PENDING_CLOSED_CONFIRMED,
                                   governor,journal,outcome,reason)) return false;
      outcome="RECONCILED_BY_OWNER_HALT_KEPT";
      return true;
     }

   bool ReconcileAll(const STR1_RiskPolicy &policy,
                     CSTR1AccountRiskGovernor &governor,
                     CSTR1PendingOrderJournal &journal,
                     int &reconciled,int &unresolved,string &reason)
     {
      reason="";
      reconciled=0;
      unresolved=0;
      // Compare both files first: an empty or lost journal must never look like
      // "nothing to reconcile". Contradictions stop here with no release.
      STR1_ConsistencyReport before;
      if(CheckPersistenceConsistency("",governor,journal,before)>=STR1_PAIR_UNREADABLE)
        {
         HaltIfInconsistent(before,governor);
         reason="PERSISTENCE_NOT_TRUSTWORTHY_NOTHING_RECONCILED "+before.detail;
         return false;
        }
      // An older journal that still fits the ledger is worked with, under HALT.
      if(before.journal_witness==STR1_WITNESS_CONTRADICTS) HaltIfInconsistent(before,governor);
      STR1_PendingOrderRecord records[];
      if(!journal.GetAll(records,reason))
         return false;
      for(int i=0;i<ArraySize(records);i++)
        {
         if(records[i].state==STR1_PENDING_ABORTED ||
            records[i].state==STR1_PENDING_CANCELLED_NO_FILL ||
            records[i].state==STR1_PENDING_REJECTED_NO_FILL)
            continue;
         if(records[i].state==STR1_PENDING_CLOSED_CONFIRMED)
           {
            // Finished is not forgotten: a late fill can open the position again.
            string late="";
            if(!governor.FinishedPositionStaysClosed(records[i].symbol,records[i].magic_number,
                                                     records[i].position_identifier,records[i].filled_volume,late))
              {
               unresolved++;
               if(reason=="") reason="INTENT_"+records[i].intent_id+" "+late;
              }
            continue;
           }
         STR1_ExecutionReport report;
         string reconcile_reason="";
         if(ReconcilePendingOrder(records[i].intent_id,policy,governor,
                                  journal,report,reconcile_reason))
            reconciled++;
         else
           {
            unresolved++;
            if(reason=="") reason="INTENT_"+records[i].intent_id+" "+reconcile_reason;
           }
        }
      STR1_ConsistencyReport after;
      if(CheckPersistenceConsistency("",governor,journal,after)!=STR1_PAIR_CONSISTENT)
        {
         HaltIfInconsistent(after,governor);
         if(reason=="") reason="PERSISTENCE_NOT_CONSISTENT_AFTER_RECONCILIATION "+after.detail;
         return false;
        }
      return(unresolved==0);
     }
  };

#endif // STR1_PENDING_STOP_LIMIT_ADAPTER_MQH
