//+------------------------------------------------------------------+
//| STR1_ChartProtection.mqh                                         |
//| The 20% loss cap of a chart. When a chart has lost 20% of its    |
//| starting equity, the governor records it and raises HALT; this   |
//| class then closes that chart's own positions. It opens nothing,  |
//| changes no order and never touches another chart's position.     |
//|                                                                  |
//| The loss can end above 20%: the price can jump, and closing takes|
//| time. The program must be running and connected. The server-side |
//| stop loss of the position works without it.                      |
//| A pending order of the chart is left to the operator and to its  |
//| 300-second expiry; if it fills after the cap, the new position is|
//| closed as well.                                                  |
//+------------------------------------------------------------------+
#ifndef STR1_CHART_PROTECTION_MQH
#define STR1_CHART_PROTECTION_MQH

#include "STR1_AccountRiskGovernor.mqh"
#include "STR1_BrokerGate.mqh"

class CSTR1ChartProtection
  {
private:
   bool TradePermissions(string &reason)
     {
      reason="";
      if(MQLInfoInteger(MQL_TESTER)) reason="STRATEGY_TESTER";
      else if(!TerminalInfoInteger(TERMINAL_CONNECTED)) reason="TERMINAL_DISCONNECTED";
      else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) reason="TERMINAL_ALGO_TRADING_OFF";
      else if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) reason="EA_ALLOW_ALGO_TRADING_OFF";
      else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) reason="ACCOUNT_TRADE_DISABLED";
      else if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT)) reason="EXPERT_TRADING_NOT_ALLOWED";
      return(reason=="");
     }

   // Closing reduces risk, so neither a wide spread nor an old quote stops it.
   bool BuildClose(const ulong ticket,const ulong magic,const ulong deviation_points,
                   MqlTradeRequest &request,string &reason)
     {
      ZeroMemory(request);
      MqlTick tick;
      if(!PositionSelectByTicket(ticket)) { reason="POSITION_NO_LONGER_SHOWN"; return false; }
      request.symbol=PositionGetString(POSITION_SYMBOL);
      if(!SymbolInfoTick(request.symbol,tick) || !MathIsValidNumber(tick.bid) ||
         !MathIsValidNumber(tick.ask) || tick.bid<=0.0 || tick.ask<=0.0)
        { reason="NO_PRICE_FOR_CLOSE"; return false; }
      bool buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
      long modes=SymbolInfoInteger(request.symbol,SYMBOL_FILLING_MODE);
      request.action=TRADE_ACTION_DEAL;
      request.position=ticket;
      request.magic=magic; // the exit must be recognisable as this chart's own
      request.volume=PositionGetDouble(POSITION_VOLUME);
      request.type=(buy?ORDER_TYPE_SELL:ORDER_TYPE_BUY);
      request.price=(buy?tick.bid:tick.ask);
      request.deviation=deviation_points;
      request.type_time=ORDER_TIME_GTC;
      request.type_filling=((modes & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK?ORDER_FILLING_FOK:
                            ((modes & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC?ORDER_FILLING_IOC:
                             ORDER_FILLING_FOK));
      request.comment="STR1_LOSS_CAP_CLOSE";
      return true;
     }

public:
   // One check. may_close=false: reports and raises HALT, but sends nothing.
   // Returns a STR1_CAP_ value; detail always says what was found and done.
   int Run(CSTR1AccountRiskGovernor &governor,const bool may_close,
           const ulong deviation_points,int &closes_sent,string &detail)
     {
      closes_sent=0;
      int state=governor.CheckChartLossCaps(detail);
      if(state!=STR1_CAP_REACHED) return state;
      if(!may_close)
        {
         detail+=" | LOSS CAP REACHED. This start may not close positions: close them by hand or start PROTECT_CHART.";
         return state;
        }
      string permission="";
      if(!TradePermissions(permission))
        {
         detail+=" | LOSS CAP REACHED BUT CLOSING IS NOT POSSIBLE "+permission+": close the positions by hand.";
         return state;
        }
      for(int i=0;i<10;i++) // far more positions than one chart can hold
        {
         ulong ticket=0,magic=0;
         string note="";
         if(!governor.BeginCapClose(ticket,magic,note))
           {
            if(note!="") detail+=" |"+note;
            break;
           }
         detail+=(note==""?"":" |"+note);
         MqlTradeRequest request;
         MqlTradeResult result;
         ZeroMemory(result);
         string reason="";
         bool sent=false,api_ok=false;
         if(BuildClose(ticket,magic,deviation_points,request,reason))
            api_ok=STR1_SendToBroker(request,result,sent);
         // Without one of these answers the request stays on record as uncertain.
         // A request that was sent is never repeated, whatever the answer was.
         bool done=(api_ok && result.retcode==TRADE_RETCODE_DONE);
         bool partial=(api_ok && result.retcode==TRADE_RETCODE_DONE_PARTIAL);
         bool refused=(!sent || (api_ok && CloseWasRefused(result.retcode)));
         governor.EndCapClose(done || partial || refused,(sent?result.retcode:0));
         if(sent) closes_sent++;
         detail+=" | CLOSE ticket="+(string)ticket+" sent="+(sent?"true":"false")+
                 " retcode="+(string)result.retcode+" "+
                 (done?"DONE":(partial?"PART_LEFT_OPEN_CLOSE_BY_HAND":(!sent?"NOT_SENT":(refused?"REFUSED_CLOSE_BY_HAND":"OUTCOME_UNCERTAIN_CLOSE_BY_HAND"))))+
                 " "+result.comment+" "+reason;
        }
      return state;
     }

   // Answers that mean: this request changed nothing.
   static bool CloseWasRefused(const uint retcode)
     {
      switch(retcode)
        {
         case TRADE_RETCODE_REQUOTE:
         case TRADE_RETCODE_REJECT:
         case TRADE_RETCODE_INVALID:
         case TRADE_RETCODE_INVALID_VOLUME:
         case TRADE_RETCODE_INVALID_PRICE:
         case TRADE_RETCODE_TRADE_DISABLED:
         case TRADE_RETCODE_MARKET_CLOSED:
         case TRADE_RETCODE_PRICE_CHANGED:
         case TRADE_RETCODE_PRICE_OFF:
         case TRADE_RETCODE_INVALID_FILL:
         case TRADE_RETCODE_TOO_MANY_REQUESTS:
         case TRADE_RETCODE_SERVER_DISABLES_AT:
         case TRADE_RETCODE_CLIENT_DISABLES_AT:
            return true;
        }
      return false;
     }
  };

#endif // STR1_CHART_PROTECTION_MQH
