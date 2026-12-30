//+------------------------------------------------------------------+
//| STR1_BrokerGate.mqh                                              |
//| The only place in this code that calls OrderSend. It lets three  |
//| kinds of request through, on a DEMO account, and nothing else:   |
//|   a new Stop-Limit order with stop loss and expiry               |
//|   the removal of a pending order                                 |
//|   the full close of one named position                           |
//| A new market order is refused here whatever the caller defines.  |
//| Only the simulated broker of the tests may receive one.          |
//+------------------------------------------------------------------+
#ifndef STR1_BROKER_GATE_MQH
#define STR1_BROKER_GATE_MQH

#include "STR1_ExecutionContracts.mqh"

// Test switches must not reach a program that can trade. These two lines do
// not compile, on purpose.
#ifdef STR1_MARKET_ENTRY_ENABLED
#ifndef STR1_FAULT_INJECTION
STR1_MARKET_ENTRY_ENABLED_IS_FOR_THE_SIMULATED_BROKER_ONLY;
#endif
#endif
#ifdef STR1_PRODUCTION_PROGRAM
#ifdef STR1_FAULT_INJECTION
STR1_FAULT_INJECTION_MUST_NOT_BE_DEFINED_IN_A_PRODUCTION_PROGRAM;
#endif
#endif

bool STR1_RequestPermitted(const MqlTradeRequest &request,string &reason)
  {
   reason="";
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO) reason="DEMO_ACCOUNT_REQUIRED";
   else if(request.action==TRADE_ACTION_PENDING)
     {
      if((request.type!=ORDER_TYPE_BUY_STOP_LIMIT && request.type!=ORDER_TYPE_SELL_STOP_LIMIT) ||
         request.sl<=0.0 || request.expiration<=0 || request.type_time!=ORDER_TIME_SPECIFIED)
         reason="ONLY_PROTECTED_EXPIRING_STOP_LIMIT_ORDERS";
     }
   else if(request.action==TRADE_ACTION_REMOVE)
     { if(request.order==0) reason="REMOVAL_NEEDS_AN_ORDER"; }
   else if(request.action==TRADE_ACTION_DEAL)
     {
      if(request.position==0)
        {
#ifdef STR1_FAULT_INJECTION
         if(!STR1_MarketEntryEnabled()) reason="MARKET_ENTRY_IS_NOT_PERMITTED";
#else
         reason="MARKET_ENTRY_IS_NOT_PERMITTED";
#endif
        }
      else if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
         reason="CLOSE_BY_POSITION_NEEDS_A_HEDGING_ACCOUNT"; // elsewhere it could open one
      else if(!PositionSelectByTicket(request.position) ||
              PositionGetString(POSITION_SYMBOL)!=request.symbol ||
              MathAbs(PositionGetDouble(POSITION_VOLUME)-request.volume)>0.00000001 ||
              request.type!=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?ORDER_TYPE_SELL:ORDER_TYPE_BUY))
         reason="REQUEST_IS_NOT_THE_FULL_CLOSE_OF_AN_OPEN_POSITION";
     }
   else reason="REQUEST_KIND_IS_NOT_PERMITTED";
   return(reason=="");
  }

// permitted=false proves that nothing was sent.
bool STR1_SendToBroker(const MqlTradeRequest &request,MqlTradeResult &result,bool &permitted)
  {
   ZeroMemory(result);
   string reason="";
   permitted=STR1_RequestPermitted(request,reason);
   if(!permitted)
     {
      result.comment="NOT_SENT "+reason;
      Print("STR1 BROKER GATE REFUSED A REQUEST, NOTHING SENT: ",reason);
      return false;
     }
#ifdef STR1_FAULT_INJECTION
#ifndef STR1_FAKE_BROKER_MQH
   // A test without the simulated broker has nobody to send to.
   permitted=false;
   result.comment="NOT_SENT TEST_BUILD_WITHOUT_SIMULATED_BROKER";
   return false;
#else
   return OrderSend(request,result);
#endif
#else
   return OrderSend(request,result);
#endif
  }

#endif // STR1_BROKER_GATE_MQH
