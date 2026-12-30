//+------------------------------------------------------------------+
//| STR1_FakeBroker.mqh                                              |
//| TEST ONLY. A simulated broker for the offline lifecycle script.  |
//| Include it BEFORE the production headers: the macros at the end  |
//| replace every terminal, account, market and trade function those |
//| headers call, OrderSend included. The production code then runs  |
//| unchanged and has no way to reach a broker.                      |
//| Its answers are assumptions about a broker, not evidence of one. |
//+------------------------------------------------------------------+
#ifndef STR1_FAKE_BROKER_MQH
#define STR1_FAKE_BROKER_MQH
#ifdef STR1_FAULT_INJECTION

// The real terminal, read only for the report. Must precede the macros.
int  STR1_RealOrdersTotal(void)    { return OrdersTotal(); }
int  STR1_RealPositionsTotal(void) { return PositionsTotal(); }
bool STR1_RealLoginPresent(void)   { return AccountInfoInteger(ACCOUNT_LOGIN)>0; }

enum ENUM_SIM_ANSWER
  {
   SIM_ACCEPT,             // done, and the broker holds the result
   SIM_REJECT,             // definitive rejection
   SIM_TIMEOUT_DONE,       // no usable answer, but the broker did it
   SIM_TIMEOUT_NOT_DONE    // no usable answer, and the broker did nothing
  };

struct SimOrder
  {
   ulong ticket; string symbol; ulong magic; ENUM_ORDER_TYPE type; ENUM_ORDER_STATE state;
   bool active; double initial; double current; double price; double stoplimit;
   double sl; double tp; datetime expiration; datetime setup; string comment;
  };
struct SimDeal
  {
   ulong ticket; ulong order; ulong position; string symbol; ulong magic; ENUM_DEAL_TYPE type;
   ENUM_DEAL_ENTRY entry; ENUM_DEAL_REASON reason; double volume; double price; double profit;
   double commission; double swap; double fee; datetime time;
  };
struct SimPosition
  {
   ulong ticket; string symbol; ulong magic; ENUM_POSITION_TYPE type;
   double volume; double price; double sl; double tp;
  };
typedef void (*SimHook)(void);

SimOrder    sim_orders[];
SimDeal     sim_deals[];
SimPosition sim_positions[];
ENUM_SIM_ANSWER sim_answer=SIM_ACCEPT;
bool    sim_check_fails=false;
bool    sim_history_fails=false;
bool    sim_position_hidden=false;
SimHook sim_during_send=NULL;      // runs once the request has reached the broker
int     sim_entry_requests=0,sim_cancel_requests=0,sim_close_requests=0;
int     sim_unknown_property=0;    // a property this broker does not model
ulong   sim_next_ticket=1000;
int     sim_order=-1,sim_position=-1;
ulong   sim_history_position=0;    // 0: the selected period
datetime sim_history_from=0,sim_history_to=0;
double  sim_floating=0.0;          // profit of open positions
double  sim_position_swap=0.0;
double  sim_equity=10000.0;
bool    sim_partial_close=false;   // the next close leaves half of the position
int     sim_trade_mode=ACCOUNT_TRADE_MODE_DEMO;
uint    sim_reject_code=TRADE_RETCODE_NO_MONEY;
double  sim_volume_step=0.001;
bool    sim_deal_read_fails=false; // checked reads of a deal fail
string  sim_company="",sim_server="",sim_currency="";
long    sim_login=0;
int     sim_connected=1;           // terminal connected to the trade server
int     sim_algo_trading=1;        // terminal's Algo Trading button
int     sim_margin_mode=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;

void SimReset(void)
  {
   ArrayResize(sim_orders,0); ArrayResize(sim_deals,0); ArrayResize(sim_positions,0);
   sim_answer=SIM_ACCEPT; sim_check_fails=false; sim_history_fails=false; sim_position_hidden=false;
   sim_during_send=NULL;
   sim_entry_requests=0; sim_cancel_requests=0; sim_close_requests=0;
   sim_order=-1; sim_position=-1; sim_history_position=0; sim_floating=0.0; sim_volume_step=0.001;
   sim_reject_code=TRADE_RETCODE_NO_MONEY;
   sim_position_swap=0.0; sim_equity=10000.0; sim_partial_close=false; sim_trade_mode=ACCOUNT_TRADE_MODE_DEMO;
   sim_connected=1; sim_algo_trading=1; sim_margin_mode=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
  }
int SimOrderIndex(const ulong ticket)
  {
   for(int i=0;i<ArraySize(sim_orders);i++) if(sim_orders[i].ticket==ticket) return i;
   return -1;
  }
int SimPositionIndex(const ulong ticket)
  {
   for(int i=0;i<ArraySize(sim_positions);i++) if(sim_positions[i].ticket==ticket) return i;
   return -1;
  }

//--- what the test makes the broker do -------------------------------------
void SimAddDeal(const ulong order,const ulong position,const string symbol,const ulong magic,
                const ENUM_DEAL_TYPE type,const ENUM_DEAL_ENTRY entry,const ENUM_DEAL_REASON reason,
                const double volume,const double price,const double profit)
  {
   int n=ArraySize(sim_deals); ArrayResize(sim_deals,n+1);
   sim_deals[n].ticket=++sim_next_ticket; sim_deals[n].order=order; sim_deals[n].position=position;
   sim_deals[n].symbol=symbol; sim_deals[n].magic=magic; sim_deals[n].type=type; sim_deals[n].entry=entry;
   sim_deals[n].reason=reason; sim_deals[n].volume=volume; sim_deals[n].price=price; sim_deals[n].profit=profit;
   sim_deals[n].commission=0.0; sim_deals[n].swap=0.0; sim_deals[n].fee=0.0; sim_deals[n].time=TimeTradeServer();
  }
void SimActivate(const ulong ticket) // stop-limit triggered, limit order now works
  {
   int i=SimOrderIndex(ticket);
   sim_orders[i].type=(sim_orders[i].type==ORDER_TYPE_BUY_STOP_LIMIT?ORDER_TYPE_BUY_LIMIT:ORDER_TYPE_SELL_LIMIT);
   sim_orders[i].price=sim_orders[i].stoplimit;
   sim_orders[i].stoplimit=0.0;
  }
void SimFill(const ulong ticket,const double volume,const double price)
  {
   int i=SimOrderIndex(ticket);
   bool buy=(sim_orders[i].type==ORDER_TYPE_BUY || sim_orders[i].type==ORDER_TYPE_BUY_LIMIT);
   int p=SimPositionIndex(ticket); // position identifier = ticket of the opening order
   if(p<0)
     {
      p=ArraySize(sim_positions); ArrayResize(sim_positions,p+1);
      sim_positions[p].ticket=ticket; sim_positions[p].symbol=sim_orders[i].symbol;
      sim_positions[p].magic=sim_orders[i].magic; sim_positions[p].volume=0.0;
      sim_positions[p].type=(buy?POSITION_TYPE_BUY:POSITION_TYPE_SELL);
      sim_positions[p].price=price; sim_positions[p].sl=sim_orders[i].sl; sim_positions[p].tp=sim_orders[i].tp;
     }
   sim_positions[p].volume=NormalizeDouble(sim_positions[p].volume+volume,8);
   SimAddDeal(ticket,ticket,sim_orders[i].symbol,sim_orders[i].magic,(buy?DEAL_TYPE_BUY:DEAL_TYPE_SELL),
              DEAL_ENTRY_IN,DEAL_REASON_EXPERT,volume,price,0.0);
   sim_orders[i].current=NormalizeDouble(sim_orders[i].current-volume,8);
   if(sim_orders[i].current<=0.0) { sim_orders[i].active=false; sim_orders[i].state=ORDER_STATE_FILLED; }
  }
void SimEndOrder(const ulong ticket,const ENUM_ORDER_STATE state) // cancelled, expired or rejected
  {
   int i=SimOrderIndex(ticket);
   sim_orders[i].active=false;
   sim_orders[i].state=state;
  }
void SimClosePosition(const ulong ticket,const ENUM_DEAL_REASON reason,const ulong magic)
  {
   int p=SimPositionIndex(ticket);
   bool buy=(sim_positions[p].type==POSITION_TYPE_BUY);
   SimAddDeal(++sim_next_ticket,ticket,sim_positions[p].symbol,magic,(buy?DEAL_TYPE_SELL:DEAL_TYPE_BUY),
              DEAL_ENTRY_OUT,reason,sim_positions[p].volume,sim_positions[p].sl,-1.0);
   ArrayRemove(sim_positions,p,1);
  }

//--- the replaced functions ---------------------------------------------------
bool SimOrderSend(const MqlTradeRequest &request,MqlTradeResult &result)
  {
   ZeroMemory(result);
   bool pending=(request.action==TRADE_ACTION_PENDING);
   bool cancel=(request.action==TRADE_ACTION_REMOVE);
   bool close=(request.action==TRADE_ACTION_DEAL && request.position>0);
   if(cancel) sim_cancel_requests++; else if(close) sim_close_requests++; else sim_entry_requests++;
   if(sim_during_send!=NULL) { SimHook hook=sim_during_send; sim_during_send=NULL; hook(); }
   if(sim_answer==SIM_REJECT) { result.retcode=sim_reject_code; result.comment="SIMULATED_REJECTION"; return true; }
   if(sim_answer!=SIM_TIMEOUT_NOT_DONE)
     {
      if(cancel) SimEndOrder(request.order,ORDER_STATE_CANCELED);
      else if(close && sim_partial_close)
        {
         sim_partial_close=false;
         int p=SimPositionIndex(request.position);
         double part=NormalizeDouble(sim_positions[p].volume/2,8);
         SimAddDeal(++sim_next_ticket,request.position,request.symbol,request.magic,
                    (request.type==ORDER_TYPE_SELL?DEAL_TYPE_SELL:DEAL_TYPE_BUY),DEAL_ENTRY_OUT,DEAL_REASON_EXPERT,part,request.price,-1.0);
         sim_positions[p].volume=NormalizeDouble(sim_positions[p].volume-part,8);
         result.retcode=TRADE_RETCODE_DONE_PARTIAL; result.volume=part;
         return true;
        }
      else if(close) SimClosePosition(request.position,DEAL_REASON_EXPERT,request.magic);
      else
        {
         int n=ArraySize(sim_orders); ArrayResize(sim_orders,n+1);
         sim_orders[n].ticket=++sim_next_ticket; sim_orders[n].symbol=request.symbol; sim_orders[n].magic=request.magic;
         sim_orders[n].type=request.type; sim_orders[n].state=ORDER_STATE_PLACED; sim_orders[n].active=true;
         sim_orders[n].initial=request.volume; sim_orders[n].current=request.volume; sim_orders[n].price=request.price;
         sim_orders[n].stoplimit=request.stoplimit; sim_orders[n].sl=request.sl; sim_orders[n].tp=request.tp;
         sim_orders[n].expiration=request.expiration; sim_orders[n].setup=TimeTradeServer(); sim_orders[n].comment=request.comment;
         if(!pending) SimFill(sim_orders[n].ticket,request.volume,request.price);
         result.order=sim_orders[n].ticket;
         if(!pending) { result.volume=request.volume; result.price=request.price; }
        }
     }
   if(sim_answer==SIM_ACCEPT) { result.retcode=TRADE_RETCODE_DONE; result.comment="SIMULATED_DONE"; return true; }
   result.order=0; result.volume=0.0; result.price=0.0;
   result.retcode=TRADE_RETCODE_TIMEOUT; result.comment="SIMULATED_TIMEOUT";
   return false;
  }
bool SimOrderCheck(const MqlTradeRequest &request,MqlTradeCheckResult &result)
  {
   ZeroMemory(result);
   result.retcode=(sim_check_fails?TRADE_RETCODE_INVALID_STOPS:0);
   return !sim_check_fails;
  }
bool SimOrderCalcProfit(const ENUM_ORDER_TYPE type,const string symbol,const double volume,
                        const double from,const double to,double &profit)
  {
   profit=(type==ORDER_TYPE_BUY?to-from:from-to)*volume*100000.0;
   return true;
  }
bool SimOrderCalcMargin(const ENUM_ORDER_TYPE type,const string symbol,const double volume,
                        const double price,double &margin)
  {
   margin=volume*100000.0*price/100.0;
   return true;
  }

//--- orders
int SimActiveOrder(const int position)
  {
   int seen=0;
   for(int i=0;i<ArraySize(sim_orders);i++)
      if(sim_orders[i].active && seen++==position) return i;
   return -1;
  }
int SimOrdersTotal(void)
  {
   int n=0;
   for(int i=0;i<ArraySize(sim_orders);i++) if(sim_orders[i].active) n++;
   return n;
  }
ulong SimOrderGetTicket(const int position)
  {
   sim_order=SimActiveOrder(position);
   return(sim_order<0?0:sim_orders[sim_order].ticket);
  }
bool SimOrderSelect(const ulong ticket)
  {
   int i=SimOrderIndex(ticket);
   if(i<0 || !sim_orders[i].active) return false;
   sim_order=i;
   return true;
  }
double SimOrderDouble(const int i,const ENUM_ORDER_PROPERTY_DOUBLE property)
  {
   if(i<0) return 0.0;
   switch(property)
     {
      case ORDER_VOLUME_INITIAL:  return sim_orders[i].initial;
      case ORDER_VOLUME_CURRENT:  return sim_orders[i].current;
      case ORDER_PRICE_OPEN:      return sim_orders[i].price;
      case ORDER_PRICE_STOPLIMIT: return sim_orders[i].stoplimit;
      case ORDER_SL:              return sim_orders[i].sl;
      case ORDER_TP:              return sim_orders[i].tp;
     }
   sim_unknown_property++;
   return 0.0;
  }
long SimOrderInteger(const int i,const ENUM_ORDER_PROPERTY_INTEGER property)
  {
   if(i<0) return 0;
   switch(property)
     {
      case ORDER_TYPE:            return sim_orders[i].type;
      case ORDER_STATE:           return sim_orders[i].state;
      case ORDER_MAGIC:           return (long)sim_orders[i].magic;
      case ORDER_TIME_EXPIRATION: return (long)sim_orders[i].expiration;
      case ORDER_TIME_SETUP:      return (long)sim_orders[i].setup;
     }
   sim_unknown_property++;
   return 0;
  }
string SimOrderString(const int i,const ENUM_ORDER_PROPERTY_STRING property)
  {
   if(i<0) return "";
   if(property==ORDER_SYMBOL) return sim_orders[i].symbol;
   if(property==ORDER_COMMENT) return sim_orders[i].comment;
   sim_unknown_property++;
   return "";
  }
double SimOrderGetDouble(const ENUM_ORDER_PROPERTY_DOUBLE property)   { return SimOrderDouble(sim_order,property); }
long   SimOrderGetInteger(const ENUM_ORDER_PROPERTY_INTEGER property) { return SimOrderInteger(sim_order,property); }
string SimOrderGetString(const ENUM_ORDER_PROPERTY_STRING property)   { return SimOrderString(sim_order,property); }

//--- positions
int   SimPositionsTotal(void) { return(sim_position_hidden?0:ArraySize(sim_positions)); }
ulong SimPositionGetTicket(const int i)
  {
   sim_position=(i<SimPositionsTotal()?i:-1);
   return(sim_position<0?0:sim_positions[i].ticket);
  }
bool SimPositionSelectByTicket(const ulong ticket)
  {
   int i=(sim_position_hidden?-1:SimPositionIndex(ticket));
   if(i>=0) sim_position=i;
   return(i>=0);
  }
bool SimPositionSelect(const string symbol)
  {
   for(int i=0;i<SimPositionsTotal();i++)
      if(sim_positions[i].symbol==symbol) { sim_position=i; return true; }
   return false;
  }
double SimPositionGetDouble(const ENUM_POSITION_PROPERTY_DOUBLE property)
  {
   if(sim_position<0) return 0.0;
   switch(property)
     {
      case POSITION_VOLUME:     return sim_positions[sim_position].volume;
      case POSITION_PRICE_OPEN: return sim_positions[sim_position].price;
      case POSITION_SL:         return sim_positions[sim_position].sl;
      case POSITION_TP:         return sim_positions[sim_position].tp;
      case POSITION_PROFIT:     return sim_floating/ArraySize(sim_positions); // evenly spread
      case POSITION_SWAP:       return sim_position_swap;
     }
   sim_unknown_property++;
   return 0.0;
  }
long SimPositionGetInteger(const ENUM_POSITION_PROPERTY_INTEGER property)
  {
   if(sim_position<0) return 0;
   switch(property)
     {
      case POSITION_IDENTIFIER: return (long)sim_positions[sim_position].ticket;
      case POSITION_MAGIC:      return (long)sim_positions[sim_position].magic;
      case POSITION_TYPE:       return sim_positions[sim_position].type;
     }
   sim_unknown_property++;
   return 0;
  }
string SimPositionGetString(const ENUM_POSITION_PROPERTY_STRING property)
  {
   if(sim_position<0) return "";
   if(property==POSITION_SYMBOL) return sim_positions[sim_position].symbol;
   sim_unknown_property++;
   return "";
  }

//--- history: ended orders and all deals
bool SimHistorySelect(const datetime from,const datetime to)
  {
   sim_history_position=0; sim_history_from=from; sim_history_to=to; // the period applies to deals only
   return !sim_history_fails;
  }
bool SimHistorySelectByPosition(const long position)
  {
   sim_history_position=(ulong)position;
   return !sim_history_fails;
  }
int SimHistoryOrder(const int position)
  {
   int seen=0;
   for(int i=0;i<ArraySize(sim_orders);i++)
      if(!sim_orders[i].active && seen++==position) return i;
   return -1;
  }
int   SimHistoryOrdersTotal(void) { return ArraySize(sim_orders)-SimOrdersTotal(); }
ulong SimHistoryOrderGetTicket(const int position)
  {
   int i=SimHistoryOrder(position);
   return(i<0?0:sim_orders[i].ticket);
  }
int SimEndedOrder(const ulong ticket)
  {
   int i=SimOrderIndex(ticket);
   return(i>=0 && sim_orders[i].active?-1:i);
  }
double SimHistoryOrderGetDouble(const ulong ticket,const ENUM_ORDER_PROPERTY_DOUBLE property)   { return SimOrderDouble(SimEndedOrder(ticket),property); }
long   SimHistoryOrderGetInteger(const ulong ticket,const ENUM_ORDER_PROPERTY_INTEGER property) { return SimOrderInteger(SimEndedOrder(ticket),property); }
string SimHistoryOrderGetString(const ulong ticket,const ENUM_ORDER_PROPERTY_STRING property)   { return SimOrderString(SimEndedOrder(ticket),property); }
bool SimDealSelected(const int i)
  {
   if(sim_history_position!=0) return(sim_deals[i].position==sim_history_position);
   return(sim_deals[i].time>=sim_history_from && sim_deals[i].time<=sim_history_to);
  }
int SimHistoryDealsTotal(void)
  {
   int n=0;
   for(int i=0;i<ArraySize(sim_deals);i++) if(SimDealSelected(i)) n++;
   return n;
  }
ulong SimHistoryDealGetTicket(const int position)
  {
   int seen=0;
   for(int i=0;i<ArraySize(sim_deals);i++)
      if(SimDealSelected(i) && seen++==position) return sim_deals[i].ticket;
   return 0;
  }
int SimDealIndex(const ulong ticket)
  {
   for(int i=0;i<ArraySize(sim_deals);i++) if(sim_deals[i].ticket==ticket) return i;
   return -1;
  }
double SimHistoryDealGetDouble(const ulong ticket,const ENUM_DEAL_PROPERTY_DOUBLE property)
  {
   int i=SimDealIndex(ticket);
   if(i<0) return 0.0;
   switch(property)
     {
      case DEAL_VOLUME: return sim_deals[i].volume;
      case DEAL_PRICE:  return sim_deals[i].price;
      case DEAL_PROFIT: return sim_deals[i].profit;
      case DEAL_COMMISSION: return sim_deals[i].commission;
      case DEAL_SWAP:       return sim_deals[i].swap;
      case DEAL_FEE:        return sim_deals[i].fee;
     }
   sim_unknown_property++;
   return 0.0;
  }
bool SimHistoryDealGetDouble(const ulong t,const ENUM_DEAL_PROPERTY_DOUBLE property,double &value)
  { value=SimHistoryDealGetDouble(t,property); return !sim_deal_read_fails; }
bool SimHistoryDealGetInteger(const ulong t,const ENUM_DEAL_PROPERTY_INTEGER property,long &value)
  { value=(sim_deal_read_fails?0:SimHistoryDealGetInteger(t,property)); return !sim_deal_read_fails; }
long SimHistoryDealGetInteger(const ulong ticket,const ENUM_DEAL_PROPERTY_INTEGER property)
  {
   int i=SimDealIndex(ticket);
   if(i<0) return 0;
   switch(property)
     {
      case DEAL_ORDER:       return (long)sim_deals[i].order;
      case DEAL_POSITION_ID: return (long)sim_deals[i].position;
      case DEAL_MAGIC:       return (long)sim_deals[i].magic;
      case DEAL_TYPE:        return sim_deals[i].type;
      case DEAL_ENTRY:       return sim_deals[i].entry;
      case DEAL_REASON:      return sim_deals[i].reason;
      case DEAL_TIME:        return (long)sim_deals[i].time;
     }
   sim_unknown_property++;
   return 0;
  }
string SimHistoryDealGetString(const ulong ticket,const ENUM_DEAL_PROPERTY_STRING property)
  {
   int i=SimDealIndex(ticket);
   if(i>=0 && property==DEAL_SYMBOL) return sim_deals[i].symbol;
   sim_unknown_property++;
   return "";
  }

//--- account, terminal, symbol
double SimAccountInfoDouble(const ENUM_ACCOUNT_INFO_DOUBLE property)
  {
   if(property==ACCOUNT_EQUITY) return sim_equity;
   if(property==ACCOUNT_BALANCE) return sim_equity-sim_floating;
   if(property==ACCOUNT_PROFIT) return sim_floating;
   if(property==ACCOUNT_MARGIN) return 0.0;
   sim_unknown_property++;
   return 0.0;
  }
long SimAccountInfoInteger(const ENUM_ACCOUNT_INFO_INTEGER property)
  {
   switch(property)
     {
      case ACCOUNT_LOGIN:         return sim_login;
      case ACCOUNT_TRADE_MODE:    return sim_trade_mode;
      case ACCOUNT_MARGIN_MODE:   return sim_margin_mode;
      case ACCOUNT_TRADE_ALLOWED: case ACCOUNT_TRADE_EXPERT: return 1;
     }
   sim_unknown_property++;
   return 0;
  }
string SimAccountInfoString(const ENUM_ACCOUNT_INFO_STRING property)
  {
   if(property==ACCOUNT_COMPANY) return sim_company;
   if(property==ACCOUNT_SERVER) return sim_server;
   if(property==ACCOUNT_CURRENCY) return sim_currency;
   sim_unknown_property++;
   return "";
  }
int SimTerminalInfoInteger(const int property)
  {
   if(property==TERMINAL_CONNECTED) return sim_connected;
   if(property==TERMINAL_TRADE_ALLOWED) return sim_algo_trading;
   sim_unknown_property++;
   return 0;
  }
int SimMQLInfoInteger(const int property)
  {
   if(property==MQL_TRADE_ALLOWED) return 1;
   if(property==MQL_TESTER) return 0;
   sim_unknown_property++;
   return 0;
  }
double SimSymbolInfoDouble(const string symbol,const ENUM_SYMBOL_INFO_DOUBLE property)
  {
   switch(property)
     {
      case SYMBOL_POINT: case SYMBOL_TRADE_TICK_SIZE: return 0.00001;
      // A finer step than usual, so that the 0.01 test order can fill in part.
      case SYMBOL_VOLUME_MIN: case SYMBOL_VOLUME_STEP: return sim_volume_step;
      case SYMBOL_VOLUME_MAX: return 100.0;
     }
   sim_unknown_property++;
   return 0.0;
  }
long SimSymbolInfoInteger(const string symbol,const ENUM_SYMBOL_INFO_INTEGER property)
  {
   switch(property)
     {
      case SYMBOL_DIGITS:            return 5;
      case SYMBOL_TRADE_STOPS_LEVEL: return 0;
      case SYMBOL_ORDER_MODE:        return 127;
      case SYMBOL_EXPIRATION_MODE:   return 15;
      case SYMBOL_FILLING_MODE:      return SYMBOL_FILLING_FOK;
      case SYMBOL_TRADE_MODE:        return SYMBOL_TRADE_MODE_FULL;
      case SYMBOL_TRADE_EXEMODE:     return SYMBOL_TRADE_EXECUTION_INSTANT;
     }
   sim_unknown_property++;
   return 0;
  }
bool SimSymbolInfoTick(const string symbol,MqlTick &tick)
  {
   ZeroMemory(tick);
   tick.time=TimeTradeServer();
   tick.time_msc=(long)tick.time*1000;
   tick.bid=1.10000;
   tick.ask=1.10010;
   return true;
  }

#define OrderSend                SimOrderSend
#define OrderCheck               SimOrderCheck
#define OrderCalcProfit          SimOrderCalcProfit
#define OrderCalcMargin          SimOrderCalcMargin
#define OrdersTotal              SimOrdersTotal
#define OrderGetTicket           SimOrderGetTicket
#define OrderSelect              SimOrderSelect
#define OrderGetDouble           SimOrderGetDouble
#define OrderGetInteger          SimOrderGetInteger
#define OrderGetString           SimOrderGetString
#define PositionsTotal           SimPositionsTotal
#define PositionGetTicket        SimPositionGetTicket
#define PositionSelect           SimPositionSelect
#define PositionSelectByTicket   SimPositionSelectByTicket
#define PositionGetDouble        SimPositionGetDouble
#define PositionGetInteger       SimPositionGetInteger
#define PositionGetString        SimPositionGetString
#define HistorySelect            SimHistorySelect
#define HistorySelectByPosition  SimHistorySelectByPosition
#define HistoryOrdersTotal       SimHistoryOrdersTotal
#define HistoryOrderGetTicket    SimHistoryOrderGetTicket
#define HistoryOrderGetDouble    SimHistoryOrderGetDouble
#define HistoryOrderGetInteger   SimHistoryOrderGetInteger
#define HistoryOrderGetString    SimHistoryOrderGetString
#define HistoryDealsTotal        SimHistoryDealsTotal
#define HistoryDealGetTicket     SimHistoryDealGetTicket
#define HistoryDealGetDouble     SimHistoryDealGetDouble
#define HistoryDealGetInteger    SimHistoryDealGetInteger
#define HistoryDealGetString     SimHistoryDealGetString
#define AccountInfoDouble        SimAccountInfoDouble
#define AccountInfoInteger       SimAccountInfoInteger
#define AccountInfoString        SimAccountInfoString
#define TerminalInfoInteger      SimTerminalInfoInteger
#define MQLInfoInteger           SimMQLInfoInteger
#define SymbolInfoDouble         SimSymbolInfoDouble
#define SymbolInfoInteger        SimSymbolInfoInteger
#define SymbolInfoTick           SimSymbolInfoTick

#endif // STR1_FAULT_INJECTION
#endif // STR1_FAKE_BROKER_MQH
