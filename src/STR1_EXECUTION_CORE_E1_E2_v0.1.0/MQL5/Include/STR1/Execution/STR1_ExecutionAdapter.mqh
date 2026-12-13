#ifndef STR1_EXECUTION_ADAPTER_MQH
#define STR1_EXECUTION_ADAPTER_MQH

#include "STR1_ExecutionContracts.mqh"
#include <STR1/Access/STR1_LocalLicense.mqh>
#include "STR1_AccountRiskGovernor.mqh"

class CSTR1ExecutionAdapter
  {
private:
   bool CurrentQuote(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                     MqlTick &tick,double &entry,string &reason)
     {
      reason="";
      ZeroMemory(tick);
      if(!SymbolInfoTick(intent.symbol,tick) ||
         tick.time<=0 || tick.time_msc<=0 ||
         !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
         tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid)
        {
         reason="EXECUTION_QUOTE_INVALID";
         return false;
        }
      long age=(long)TimeTradeServer()-(long)tick.time;
      double point=SymbolInfoDouble(intent.symbol,SYMBOL_POINT);
      if(!MathIsValidNumber(point) || point<=0.0 ||
         age<0 || age>intent.max_quote_age_seconds)
        {
         reason="EXECUTION_QUOTE_STALE_OR_POINT_INVALID";
         return false;
        }
      double spread_points=(tick.ask-tick.bid)/point;
      if(!MathIsValidNumber(spread_points) ||
         spread_points>(double)intent.max_spread_points)
        {
         reason="EXECUTION_SPREAD_LIMIT";
         return false;
        }
      if(tick.time_msc<intent.source_quote_time_msc ||
         tick.time_msc-intent.source_quote_time_msc>(long)intent.max_quote_age_seconds*1000)
        {
         reason="INTENT_SOURCE_QUOTE_TOO_OLD";
         return false;
        }
      entry=(intent.side==STR1_SIDE_BUY?tick.ask:tick.bid);
      double reference=(intent.side==STR1_SIDE_BUY?intent.reference_ask:intent.reference_bid);
      if(!MathIsValidNumber(reference) || !MathIsValidNumber(entry) ||
         reference<=0.0 ||
         !MathIsValidNumber(MathAbs(entry-reference)/point) ||
         MathAbs(entry-reference)/point>(double)policy.max_entry_deviation_points)
        {
         reason="ENTRY_PRICE_MOVED_BEYOND_INTENT_DEVIATION";
         return false;
        }
      return true;
     }

   bool SelectSupportedFillMode(const string symbol,
                                ENUM_ORDER_TYPE_FILLING &fill_mode,
                                bool &price_bounded,string &reason)
     {
      reason="";
      long execution=SymbolInfoInteger(symbol,SYMBOL_TRADE_EXEMODE);
      long modes=SymbolInfoInteger(symbol,SYMBOL_FILLING_MODE);
      price_bounded=(execution==SYMBOL_TRADE_EXECUTION_REQUEST ||
                     execution==SYMBOL_TRADE_EXECUTION_INSTANT);
      // Request/Instant allow FOK independently of symbol fill flags.
      if(price_bounded)
        {
         fill_mode=ORDER_FILLING_FOK;
         return true;
        }
      if(execution!=SYMBOL_TRADE_EXECUTION_MARKET)
        {
         reason="EXCHANGE_OR_UNKNOWN_ENTRY_EXECUTION_MODE_NOT_SUPPORTED";
         return false;
        }
      // Market execution requires an advertised fill flag. Prefer FOK;
      // use IOC only when the broker explicitly advertises IOC support.
      if((modes & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK)
        {
         fill_mode=ORDER_FILLING_FOK;
         return true;
        }
      if((modes & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC)
        {
         fill_mode=ORDER_FILLING_IOC;
         return true;
        }
      reason="MARKET_EXECUTION_HAS_NO_SUPPORTED_FOK_OR_IOC_FILL_MODE";
      return false;
     }

   bool TradePermissions(string &reason)
     {
      reason="";
      if(MQLInfoInteger(MQL_TESTER)) reason="STRATEGY_TESTER_NOT_ALLOWED_FOR_DEMO_EXECUTION";
      else if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO) reason="DEMO_ACCOUNT_REQUIRED";
      else if(!TerminalInfoInteger(TERMINAL_CONNECTED)) reason="TERMINAL_DISCONNECTED";
      else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) reason="TERMINAL_ALGO_TRADING_OFF";
      else if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) reason="EA_ALLOW_ALGO_TRADING_OFF";
      else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) reason="ACCOUNT_TRADE_DISABLED";
      else if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT)) reason="EXPERT_TRADING_NOT_ALLOWED";
      return(reason=="");
     }

   bool ValidateIntentDecision(const STR1_TradeIntent &intent,
                               const STR1_RiskPolicy &policy,
                               const STR1_RiskDecision &decision,string &reason)
     {
      reason="";
      if(!decision.allowed || decision.reason_code!=STR1_RISK_ALLOW)
        {
         reason="RISK_DECISION_NOT_ALLOW";
         return false;
        }
      string auth_product=STR1_LocalProductForStrategy(intent.strategy_id);
#ifdef STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE
      if(auth_product=="")
        {
         reason="UNKNOWN_STRATEGY_ID";
         return false;
        }
#else
      if(auth_product=="" || !STR1_LocalLicenseIsActiveFor(auth_product))
        {
         reason="LOCAL_LICENSE_NOT_ACTIVE_FOR_STRATEGY";
         return false;
        }
#endif
      datetime now=TimeTradeServer();
      if(!policy.master_enabled ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
         AccountInfoInteger(ACCOUNT_LOGIN)!=policy.expected_account_login ||
         AccountInfoString(ACCOUNT_COMPANY)!=policy.expected_company ||
         AccountInfoString(ACCOUNT_SERVER)!=policy.expected_server ||
         AccountInfoString(ACCOUNT_CURRENCY)!=policy.expected_account_currency)
        {
         reason="CURRENT_ACCOUNT_POLICY_OR_MASTER_ENABLE_MISMATCH";
         return false;
        }
      if(intent.intent_id=="" || decision.intent_id!=intent.intent_id ||
         decision.policy_id!=policy.policy_id ||
         decision.approved_volume<=0.0 || !MathIsValidNumber(decision.approved_volume) ||
         decision.reserved_risk<=0.0 || !MathIsValidNumber(decision.reserved_risk) ||
         decision.required_margin<=0.0 || !MathIsValidNumber(decision.required_margin) ||
         decision.intent_fingerprint=="" ||
         intent.magic_number==0 || intent.expires_at<=now)
        {
         reason="RISK_DECISION_OR_INTENT_BINDING_INVALID_OR_EXPIRED";
         return false;
        }
      return true;
     }

   bool BuildMarketRequest(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                           const STR1_RiskDecision &decision,MqlTradeRequest &request,
                           long &request_quote_time_msc,string &reason)
     {
      reason="";
      request_quote_time_msc=0;
      ZeroMemory(request);
      if(!ValidateIntentDecision(intent,policy,decision,reason)) return false;
      if(!TradePermissions(reason)) return false;

      MqlTick tick;
      double entry=0.0;
      if(!CurrentQuote(intent,policy,tick,entry,reason)) return false;
      ENUM_ORDER_TYPE_FILLING selected_fill_mode=ORDER_FILLING_FOK;
      bool price_bounded_execution=false;
      if(!SelectSupportedFillMode(intent.symbol,selected_fill_mode,
                                  price_bounded_execution,reason))
         return false;

      double point=SymbolInfoDouble(intent.symbol,SYMBOL_POINT);
      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      double volume_min=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_MIN);
      double volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      double volume_max=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_MAX);
      if(!MathIsValidNumber(point) || !MathIsValidNumber(tick_size) ||
         !MathIsValidNumber(volume_min) || !MathIsValidNumber(volume_step) ||
         !MathIsValidNumber(volume_max) ||
         point<=0.0 || tick_size<=0.0 || volume_min<=0.0 ||
         volume_step<=0.0 || volume_max<volume_min)
        {
         reason="SYMBOL_CONTRACT_METADATA_INVALID";
         return false;
        }
      double approved_volume_steps=(decision.approved_volume-volume_min)/volume_step;
      if(!MathIsValidNumber(decision.approved_volume) ||
         decision.approved_volume<volume_min-1e-9 ||
         decision.approved_volume>volume_max+1e-9 ||
         MathAbs(approved_volume_steps-MathRound(approved_volume_steps))>1e-6)
        {
         reason="APPROVED_VOLUME_OUTSIDE_BROKER_RANGE_OR_OFF_VOLUME_STEP";
         return false;
        }

      double stop=intent.stop_loss_price;
      double stop_reference=(intent.side==STR1_SIDE_BUY?tick.bid:tick.ask);
      long stops_level=SymbolInfoInteger(intent.symbol,SYMBOL_TRADE_STOPS_LEVEL);
      double stop_points=MathAbs(stop_reference-stop)/point;
      double stop_tick_units=stop/tick_size;
      bool stop_tick_aligned=MathAbs(stop_tick_units-MathRound(stop_tick_units))<=1e-6;
      if(!MathIsValidNumber(stop) || !MathIsValidNumber(stop_points) ||
         stop<=0.0 || !stop_tick_aligned ||
         (intent.side==STR1_SIDE_BUY && stop>=tick.bid) ||
         (intent.side==STR1_SIDE_SELL && stop<=tick.ask) ||
         stop_points<(double)stops_level+1.0)
        {
         reason="INITIAL_SERVER_STOP_INVALID_TICK_ALIGNMENT_OR_BELOW_BROKER_MINIMUM";
         return false;
        }

      ENUM_ORDER_TYPE order_type=(intent.side==STR1_SIDE_BUY?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
      double pnl=0.0;
      if(!OrderCalcProfit(order_type,intent.symbol,decision.approved_volume,entry,stop,pnl) ||
         !MathIsValidNumber(pnl) || pnl>=0.0)
        {
         reason="EXECUTION_STOP_RISK_RECALCULATION_FAILED";
         return false;
        }
      double estimated_risk=MathAbs(pnl)+
         (policy.commission_reserve_per_lot+policy.swap_reserve_per_lot+
          policy.slippage_reserve_per_lot+policy.other_fee_reserve_per_lot)*decision.approved_volume;
      if(estimated_risk>decision.reserved_risk+0.01)
        {
         reason="PRICE_MOVEMENT_INCREASED_RISK_BEYOND_APPROVED_RESERVATION";
         return false;
        }

      if(intent.take_profit_price>0.0)
        {
         double tp=intent.take_profit_price;
         double tp_tick_units=tp/tick_size;
         if(!MathIsValidNumber(tp) ||
            MathAbs(tp_tick_units-MathRound(tp_tick_units))>1e-6 ||
            (intent.side==STR1_SIDE_BUY && tp<=entry) ||
            (intent.side==STR1_SIDE_SELL && tp>=entry))
           {
            reason="TAKE_PROFIT_PRICE_INVALID_OR_NOT_TICK_ALIGNED";
            return false;
           }
        }

      long order_modes=SymbolInfoInteger(intent.symbol,SYMBOL_ORDER_MODE);
      if((order_modes & SYMBOL_ORDER_MARKET)!=SYMBOL_ORDER_MARKET)
        {
         reason="SYMBOL_MARKET_ORDER_MODE_NOT_ALLOWED";
         return false;
        }

      long trade_mode=SymbolInfoInteger(intent.symbol,SYMBOL_TRADE_MODE);
      if(trade_mode==SYMBOL_TRADE_MODE_DISABLED ||
         trade_mode==SYMBOL_TRADE_MODE_CLOSEONLY ||
         (intent.side==STR1_SIDE_BUY && trade_mode==SYMBOL_TRADE_MODE_SHORTONLY) ||
         (intent.side==STR1_SIDE_SELL && trade_mode==SYMBOL_TRADE_MODE_LONGONLY))
        {
         reason="SYMBOL_TRADE_MODE_PROHIBITS_REQUESTED_ENTRY";
         return false;
        }

      double margin=0.0;
      if(!OrderCalcMargin(order_type,intent.symbol,decision.approved_volume,entry,margin) ||
         !MathIsValidNumber(margin) || margin<=0.0 ||
         margin>decision.required_margin+0.01)
        {
         reason="MARGIN_RECALCULATION_EXCEEDS_APPROVED_RESERVATION";
         return false;
        }

      request.action=TRADE_ACTION_DEAL;
      request.magic=intent.magic_number;
      request.symbol=intent.symbol;
      request.volume=decision.approved_volume;
      request.type=order_type;
      // Request/Instant require a broker-confirmable price and deviation.
      // Market Execution does not require a price; leave it zero and enforce
      // the configured deviation against the actual fill after confirmation.
      request.price=(price_bounded_execution ? entry : 0.0);
      request.sl=stop;
      request.tp=intent.take_profit_price;
      request.deviation=(price_bounded_execution ?
                         (ulong)policy.max_entry_deviation_points : 0);
      request.type_filling=selected_fill_mode;
      request.type_time=ORDER_TIME_GTC;
      request.comment="S1_"+StringSubstr(intent.intent_id,0,24);
      // Preserve the exact millisecond timestamp of the quote used to build
      // the request; whole-second server time is not sufficient for execution analysis.
      request_quote_time_msc=tick.time_msc;
      return true;
     }

   bool IsDefinitiveRejectionRetcode(const uint retcode)
     {
      // Keep this whitelist in sync with the governor. Unknown codes fail closed.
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

   // Some brokers report an IOC market order that filled only part of the
   // requested volume as TRADE_RETCODE_DONE with a smaller result.volume
   // instead of TRADE_RETCODE_DONE_PARTIAL. Treat both as partial fills.
   // A zero result.volume is not evidence of a partial fill; the post-fill
   // position volume check remains the authoritative backstop.
   bool IsReportedPartialFill(const MqlTradeResult &result,const string symbol,
                              const double requested_volume)
     {
      if(result.retcode==TRADE_RETCODE_DONE_PARTIAL)
         return true;
      if(result.retcode!=TRADE_RETCODE_DONE || result.volume<=0.0)
         return false;
      double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
      double tolerance=(MathIsValidNumber(step) && step>0.0 ? step*0.5 : 0.000000005);
      return(result.volume<requested_volume-tolerance);
     }

public:
   CSTR1ExecutionAdapter(void) {}

   bool GetSupportedFillMode(const string symbol,
                             ENUM_ORDER_TYPE_FILLING &fill_mode,
                             bool &price_bounded,string &reason)
     {
      return SelectSupportedFillMode(symbol,fill_mode,price_bounded,reason);
     }

   bool SubmitMarketOnce(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                         const STR1_RiskDecision &decision,
                         CSTR1AccountRiskGovernor &governor,
                         STR1_ExecutionReport &report,string &reason)
     {
      reason="";
      STR1_ClearExecutionReport(report);
      report.intent_id=intent.intent_id;
      report.symbol=intent.symbol;
      report.side=intent.side;
      report.requested_volume=decision.approved_volume;
      report.source_quote_time_msc=intent.source_quote_time_msc;

      if(!decision.allowed || decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id || decision.approved_volume<=0.0)
        {
         reason="RISK_DECISION_NOT_BOUND_TO_THIS_INTENT_NO_RESERVATION_RELEASE_ATTEMPTED";
         report.state=STR1_EXEC_REJECTED;
         report.reconciliation_note="NO_ORDER_SENT_INVALID_RISK_DECISION";
         return false;
        }

      if(!governor.ValidateReservedIntent(intent,policy,decision,reason))
        {
         // ValidateReservedIntent runs before OrderCheck/OrderSend. A failed
         // pre-send gate must not leave a RESERVED row permanently consuming
         // strategy, position, risk or margin capacity. ReleasePreSend verifies
         // that no matching live position/order exists before releasing it.
         string release_reason="";
         bool released=governor.ReleasePreSend(intent.intent_id,release_reason);
         report.state=(released?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
         report.reconciliation_note=(released?
                                     "PRE_SUBMISSION_VALIDATION_FAILED_NO_ORDER_SENT_RESERVATION_RELEASED":
                                     "PRE_SUBMISSION_VALIDATION_FAILED_RESERVATION_RETAINED "+release_reason);
         if(!released)
            reason+="; reservation release requires reconciliation: "+release_reason;
         return false;
        }

      MqlTradeRequest request;
      long request_quote_time_msc=0;
      if(!BuildMarketRequest(intent,policy,decision,request,request_quote_time_msc,reason))
        {
         string release_reason="";
         governor.ReleasePreSend(intent.intent_id,release_reason);
         report.state=(release_reason==""?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
         report.reconciliation_note=(release_reason==""?"NO_ORDER_SENT_RESERVATION_RELEASED":
                                     "PRE_SEND_BLOCK_RESERVATION_RELEASE_FAILED "+release_reason);
         return false;
        }
      report.request_quote_time_msc=request_quote_time_msc;

      MqlTradeCheckResult check;
      ZeroMemory(check);
      ulong check_start=GetMicrosecondCount();
      bool check_ok=OrderCheck(request,check);
      ulong check_end=GetMicrosecondCount();
      report.order_check_call_us=check_end-check_start;
      report.order_check_ok=check_ok;
      report.order_check_retcode=check.retcode;
      if(!check_ok || check.retcode!=0)
        {
         reason="ORDERCHECK_FAILED retcode="+(string)check.retcode+" "+check.comment;
         string release_reason="";
         bool released=governor.ReleasePreSend(intent.intent_id,release_reason);
         report.state=(released?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
         report.reconciliation_note=(released?"ORDERCHECK_FAILED_NO_ORDER_SENT":
                                     "ORDERCHECK_FAILED_BUT_RESERVATION_NOT_RELEASED "+release_reason);
         return false;
        }

      // Persist SUBMITTED before the one and only OrderSend. A crash between
      // these operations retains the reservation and requires reconciliation.
      if(!governor.MarkSubmitted(intent.intent_id,reason))
        {
         string release_reason="";
         bool released=governor.ReleasePreSend(intent.intent_id,release_reason);
         report.state=(released?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
         report.reconciliation_note="SUBMISSION_ADMISSION_BLOCKED_NO_ORDER_SENT "+
                                   reason+" release="+release_reason;
         return false;
        }

      MqlTradeResult result;
      ZeroMemory(result);
      ulong send_start=GetMicrosecondCount();
      bool api_ok=OrderSend(request,result);
      ulong send_end=GetMicrosecondCount();
      report.order_send_call_us=send_end-send_start;
      report.trade_retcode=result.retcode;
      report.trade_comment=result.comment;
      report.order_ticket=result.order;
      report.deal_ticket=result.deal;
      report.filled_volume=result.volume;
      report.fill_price=result.price;

      bool partial_entry=IsReportedPartialFill(result,intent.symbol,decision.approved_volume);
      if(api_ok && result.retcode==TRADE_RETCODE_DONE && !partial_entry)
        {
         report.state=STR1_EXEC_SUBMITTED;
         report.reconciliation_note="SERVER_REPORTED_DONE_AWAIT_POSITION_AND_HISTORY_RECONCILIATION";
         return true;
        }

      if(partial_entry)
        {
         // A partial IOC execution is not a successful full order. Preserve
         // the reservation, latch THIS chart instance's HALT and require
         // operator review. The remaining volume is never re-sent.
         string state_reason="",halt_reason="";
         bool unknown_saved=governor.MarkUnknown(intent.intent_id,state_reason);
         bool halt_saved=governor.EnableMasterKillSwitch(
                            "MARKET_IOC_PARTIAL_ENTRY_REQUIRES_OPERATOR_RECONCILIATION",
                            halt_reason);
         report.state=STR1_EXEC_UNKNOWN;
         report.reconciliation_note="IOC_PARTIAL_ENTRY_REQUIRES_OPERATOR_RECONCILIATION_NO_AUTOMATIC_RETRY";
         reason=StringFormat("IOC entry partially filled: requested=%.8f filled=%.8f; reservation retained; UNKNOWN=%s (%s); chart HALT=%s (%s). Inspect actual position and server-side SL/TP; do not retry.",
                             report.requested_volume,report.filled_volume,
                             (unknown_saved?"true":"false"),state_reason,
                             (halt_saved?"true":"false"),halt_reason);
         return false;
        }

      if(!api_ok || result.retcode==TRADE_RETCODE_PLACED ||
         (result.retcode!=TRADE_RETCODE_DONE &&
          !IsDefinitiveRejectionRetcode(result.retcode)))
        {
         string state_reason="";
         governor.MarkUnknown(intent.intent_id,state_reason);
         report.state=STR1_EXEC_UNKNOWN;
         report.reconciliation_note="OUTCOME_UNKNOWN_RESERVATION_RETAINED_NO_AUTOMATIC_RETRY "+state_reason;
         reason="ORDER_SEND_OUTCOME_UNKNOWN api_ok="+(api_ok?"true":"false")+
                " retcode="+(string)result.retcode+" "+result.comment;
         return false;
        }

      string release_reason="";
      bool released=governor.ReleaseDefinitiveRejection(intent.intent_id,result.retcode,release_reason);
      report.state=(released?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
      report.reconciliation_note=(released?"DEFINITIVE_SERVER_REJECTION_RESERVATION_RELEASED":
                                  "REJECTION_RELEASE_FAILED_RESERVATION_RETAINED "+release_reason);
      reason="ORDER_SEND_REJECTED retcode="+(string)result.retcode+" "+result.comment;
      return false;
     }

   bool ConfirmPositionVisible(const STR1_TradeIntent &intent,
                               const STR1_RiskPolicy &policy,
                               const STR1_RiskDecision &decision,
                               CSTR1AccountRiskGovernor &governor,
                               ulong &position_identifier,string &reason)
     {
      reason="";
      position_identifier=0;
      if(!decision.allowed || decision.intent_id!=intent.intent_id ||
         decision.approved_volume<=0.0 || decision.policy_id=="")
        {
         reason="CONFIRMATION_RISK_DECISION_INVALID";
         return false;
        }
      ulong observed_magic=0;
      ENUM_POSITION_TYPE observed_side=POSITION_TYPE_BUY;
      ulong observed_position_id=0;
      bool owned_position_found=false;
      for(int position_index=0;position_index<PositionsTotal();position_index++)
        {
         ulong position_ticket=PositionGetTicket(position_index);
         if(position_ticket==0)
           {
            reason="POSITION_ENUMERATION_FAILED_DURING_FILL_CONFIRMATION";
            return false;
           }
         if(PositionGetString(POSITION_SYMBOL)==intent.symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==intent.magic_number &&
            PositionGetInteger(POSITION_TYPE)==
              (intent.side==STR1_SIDE_BUY?POSITION_TYPE_BUY:POSITION_TYPE_SELL))
           {
            observed_magic=(ulong)PositionGetInteger(POSITION_MAGIC);
            observed_side=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            observed_position_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
            owned_position_found=true;
            break;
           }
        }
      if(!owned_position_found)
        {
         reason="POSITION_NOT_VISIBLE_YET";
         return false;
        }
      if(observed_position_id==0)
        {
         reason="POSITION_IDENTIFIER_MISSING_AFTER_FILL";
         string state_reason="";
         governor.MarkUnknown(intent.intent_id,state_reason);
         string kill_reason="";
         governor.EnableMasterKillSwitch("POST_FILL_POSITION_ID_MISSING",kill_reason);
         return false;
        }

      // Preserve the broker-observed identifier for diagnostics even if the
      // ownership/direction check fails. A mismatch is never auto-adopted.
      position_identifier=observed_position_id;
      if(observed_magic!=intent.magic_number ||
         observed_side!=(intent.side==STR1_SIDE_BUY?POSITION_TYPE_BUY:POSITION_TYPE_SELL))
        {
         reason="POSITION_OWNERSHIP_OR_DIRECTION_MISMATCH";
         string state_reason="";
         governor.MarkUnknown(intent.intent_id,state_reason,observed_position_id);
         string kill_reason="";
         governor.EnableMasterKillSwitch("POST_FILL_POSITION_OWNERSHIP_MISMATCH",kill_reason);
         return false;
        }

      // The stable identifier is retained for later operator reconciliation
      // even if a subsequent reservation or post-fill risk check fails.
      if(!governor.ValidateSubmittedIntent(intent,policy,decision,reason))
        {
         string state_reason="";
         governor.MarkUnknown(intent.intent_id,state_reason,position_identifier);
         string kill_reason="";
         governor.EnableMasterKillSwitch("POST_FILL_SUBMISSION_RECONCILIATION_FAILED",kill_reason);
         return false;
        }
      if(!governor.ValidateFilledPositionRisk(intent,policy,decision,
                                              position_identifier,reason))
         return false;

      return governor.MarkBrokerVisible(intent.intent_id,position_identifier,reason);
     }

   bool CloseOwnedPositionOnce(const string intent_id,const STR1_RiskPolicy &policy,
                               const string symbol,const ulong magic,
                               const ulong position_ticket,const ulong deviation_points,
                               const int max_quote_age_seconds,
                               CSTR1AccountRiskGovernor &governor,
                               STR1_ExecutionReport &report,string &reason)
     {
      reason="";
      STR1_ClearExecutionReport(report);
      report.intent_id=intent_id;
      report.symbol=symbol;
      if(!governor.ValidateVisiblePosition(intent_id,policy,symbol,magic,position_ticket,reason))
        {
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="CLOSE_NOT_SUBMITTED_DURABLE_POSITION_VALIDATION_FAILED "+reason;
         return false;
        }
      if(deviation_points>(ulong)policy.max_entry_deviation_points ||
         max_quote_age_seconds<1 ||
         MQLInfoInteger(MQL_TESTER) ||
         AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
         !TerminalInfoInteger(TERMINAL_CONNECTED) ||
         !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
         !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
         !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
         !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
        {
         reason="TRADE_PERMISSION_BLOCKED_BEFORE_CLOSE";
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      if(!PositionSelectByTicket(position_ticket))
        {
         reason="POSITION_TICKET_NOT_FOUND";
         report.state=STR1_EXEC_REJECTED;
         return false;
        }
      if(PositionGetString(POSITION_SYMBOL)!=symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=magic)
        {
         reason="POSITION_SYMBOL_OR_MAGIC_OWNERSHIP_MISMATCH";
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      // Closing reduces exposure. Never apply the entry spread ceiling.
      // Market prefers FOK and falls back to broker-advertised IOC.
      // Partial IOC closes become UNKNOWN/HALTED and are never auto-retried.
      // A server-side SL remains mandatory for entry and post-fill acceptance.

      MqlTick tick;
      double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
      if(!SymbolInfoTick(symbol,tick) || tick.time<=0 ||
         !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
         !MathIsValidNumber(point) || point<=0.0 ||
         tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid ||
         (long)TimeTradeServer()-(long)tick.time<0 ||
         (long)TimeTradeServer()-(long)tick.time>max_quote_age_seconds)
        {
         reason="CLOSE_QUOTE_INVALID_OR_STALE";
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      ulong close_position_identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(close_position_identifier==0)
        {
         reason="CLOSE_POSITION_IDENTIFIER_UNAVAILABLE";
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      ENUM_POSITION_TYPE pos_type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      MqlTradeRequest request;
      ZeroMemory(request);
      request.action=TRADE_ACTION_DEAL;
      request.position=position_ticket;
      request.magic=magic;
      request.symbol=symbol;
      request.volume=PositionGetDouble(POSITION_VOLUME);
      request.type=(pos_type==POSITION_TYPE_BUY?ORDER_TYPE_SELL:ORDER_TYPE_BUY);
      ENUM_ORDER_TYPE_FILLING close_fill_mode=ORDER_FILLING_FOK;
      bool price_bounded_close=false;
      if(!SelectSupportedFillMode(symbol,close_fill_mode,
                                  price_bounded_close,reason))
        {
         reason="CLOSE_FILL_MODE_UNAVAILABLE_"+reason;
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         return false;
        }
      // Market Execution ignores price/deviation for TRADE_ACTION_DEAL.
      // Request/Instant require the current opposite-side quote and deviation.
      request.price=(price_bounded_close ?
                     (pos_type==POSITION_TYPE_BUY?tick.bid:tick.ask) : 0.0);
      request.deviation=(price_bounded_close ? deviation_points : 0);
      request.type_filling=close_fill_mode;
      request.type_time=ORDER_TIME_GTC;
      request.comment="STR1_CLOSE";

      // Claim the close lifecycle under the account lock before checking/sending.
      // A second chart attempting the same close now fails the VISIBLE -> CLOSING
      // transition and cannot submit a duplicate close request.
      if(!governor.MarkClosing(intent_id,reason))
        {
         report.state=STR1_EXEC_MANUAL_INTERVENTION;
         report.reconciliation_note="CLOSE_ADMISSION_FAILED_NO_ORDER_SENT "+reason;
         return false;
        }

      MqlTradeCheckResult check;
      ZeroMemory(check);
      bool check_ok=OrderCheck(request,check);
      report.order_check_ok=check_ok;
      report.order_check_retcode=check.retcode;
      if(!check_ok || check.retcode!=0)
        {
         string restore_reason="";
         bool restored=governor.RestoreVisibleAfterCloseFailure(intent_id,restore_reason);
         reason="CLOSE_ORDERCHECK_FAILED "+(string)check.retcode+" "+check.comment;
         report.state=(restored?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
         report.reconciliation_note=(restored?"CLOSE_ORDERCHECK_FAILED_NO_ORDER_SENT_POSITION_RESTORED_VISIBLE":
                                     "CLOSE_ORDERCHECK_FAILED_BUT_CLOSE_LOCK_REMAINS "+restore_reason);
         return false;
        }

      MqlTradeResult result;
      ZeroMemory(result);
      ulong start=GetMicrosecondCount();
      bool sent=OrderSend(request,result);
      report.order_send_call_us=GetMicrosecondCount()-start;
      report.trade_retcode=result.retcode;
      report.trade_comment=result.comment;
      report.order_ticket=result.order;
      report.deal_ticket=result.deal;
      report.filled_volume=result.volume;
      report.fill_price=result.price;
      bool partial_close=IsReportedPartialFill(result,symbol,request.volume);
      if(sent && result.retcode==TRADE_RETCODE_DONE && !partial_close)
        {
         // CLOSING was persisted before OrderCheck/OrderSend. Keep that lock
         // until flat position history is independently reconciled.
         report.state=STR1_EXEC_CLOSING;
         report.reconciliation_note="CLOSE_DONE_RECONCILE_POSITION_AND_HISTORY";
         return true;
        }
      if(partial_close)
        {
         // Keep the partial close locked as UNKNOWN and latch this chart's
         // HALT. The remaining open volume keeps its server-side SL.
         // The remaining volume must be measured before any operator action.
         string state_reason="",halt_reason="";
         bool unknown_saved=governor.MarkUnknown(intent_id,state_reason,
                                                 close_position_identifier);
         bool halt_saved=governor.EnableMasterKillSwitch(
                            "MARKET_IOC_PARTIAL_CLOSE_REQUIRES_OPERATOR_RECONCILIATION",
                            halt_reason);
         report.state=STR1_EXEC_UNKNOWN;
         report.reconciliation_note="IOC_PARTIAL_CLOSE_REQUIRES_OPERATOR_RECONCILIATION_NO_AUTOMATIC_RETRY";
         reason=StringFormat("IOC close partially filled: requested=%.8f filled=%.8f; reservation retained; UNKNOWN=%s (%s); chart HALT=%s (%s). Inspect remaining position/history; do not retry automatically.",
                             request.volume,report.filled_volume,
                             (unknown_saved?"true":"false"),state_reason,
                             (halt_saved?"true":"false"),halt_reason);
         return false;
        }

      if(!sent || result.retcode==TRADE_RETCODE_PLACED ||
         (result.retcode!=TRADE_RETCODE_DONE &&
          !IsDefinitiveRejectionRetcode(result.retcode)))
        {
         // Keep the durable CLOSING state: outcome is uncertain and another
         // chart must not retry while broker state is being reconciled.
         report.state=STR1_EXEC_UNKNOWN;
         report.reconciliation_note="CLOSE_OUTCOME_UNKNOWN_DO_NOT_RETRY_AUTOMATICALLY_RESERVATION_REMAINS_CLOSING";
         reason="CLOSE_OUTCOME_UNKNOWN retcode="+(string)result.retcode+" "+result.comment;
         return false;
        }
      string restore_reason="";
      bool restored=governor.RestoreVisibleAfterCloseFailure(intent_id,restore_reason);
      report.state=(restored?STR1_EXEC_REJECTED:STR1_EXEC_MANUAL_INTERVENTION);
      report.reconciliation_note=(restored?"DEFINITIVE_CLOSE_REJECTION_POSITION_RESTORED_VISIBLE":
                                  "DEFINITIVE_CLOSE_REJECTION_BUT_CLOSE_LOCK_REMAINS "+restore_reason);
      reason="CLOSE_REJECTED retcode="+(string)result.retcode+" "+result.comment;
      return false;
     }

   bool ReleaseAfterFlatHistory(const string intent_id,const ulong position_identifier,
                                CSTR1AccountRiskGovernor &governor,string &reason)
     {
      return governor.ReleaseAfterFlatHistory(intent_id,position_identifier,reason);
     }
  };

#endif // STR1_EXECUTION_ADAPTER_MQH
