//+------------------------------------------------------------------+
//| STR1_DemoExecutionHarness.mq5                                     |
//| One-shot Tickmill DEMO order-lifecycle test; not a strategy.      |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "One-shot Tickmill DEMO execution harness; no signal wiring."

#include <Trade/Trade.mqh>
#include <STR1/Access/STR1_LocalLicense.mqh>
#define EXEC_BUILD "STR1_DEMO_EXEC_HARNESS_0.1.0"
#define EXEC_SCHEMA "STR1_EXEC_SCHEMA_0.1"
#define EXEC_FOLDER "TickScalper\\STR1_DEMO_EXECUTION"
#define STR1_HARD_MAX_RISK_PERCENT 2.0

enum ENUM_EXEC_SIDE { EXEC_BUY=0, EXEC_SELL=1 };
enum ENUM_EXEC_STATE { ST_INIT=0, ST_READY=1, ST_ARMED=2, ST_UNKNOWN=3, ST_PROTECTED=4, ST_CLOSING=5, ST_COMPLETE=6, ST_FAILED=7, ST_MANUAL=8 };

input group "01 - Exact environment identity"
input string InpExpectedCompanyToken="Tickmill";
input string InpExpectedServer="Tickmill-Demo";
input string InpExpectedSymbol="";
input string InpTesterId="";
input string InpRunId="";
input long InpAccountLoginConfirmation=0; // Must match the connected Tickmill-Demo login.
input ulong InpMagicNumber=0;

input group "02 - Explicit one-shot arming"
input bool InpArmExecution=false;
input string InpArmToken="";
input ENUM_EXEC_SIDE InpSide=EXEC_BUY;

input group "03 - Strict risk and execution bounds"
input double InpRiskPercentPerTrade=0.50; // Target risk as a percentage of current account balance; hard cap 2.00%.
input double InpMaxVolumeLots=0.01;
input int InpStopDistancePoints=0;
input int InpMaxSpreadPoints=0;
input double InpRoundTurnCommissionReservePerLot=0.0;
input double InpSwapReservePerLot=0.0;
input double InpSlippageReservePerLot=0.0;
input double InpOtherFeeReservePerLot=0.0;
input bool InpCostModelConfirmed=false; // Operator confirms commission, fee and slippage inputs for this DEMO symbol.
input double InpMaxMarginUsePercent=2.0;
input int InpMaxDeviationPoints=5;
input int InpMaxQuoteAgeSeconds=3;
input int InpArmTimeoutSeconds=60;
input int InpHoldSeconds=15;
input int InpMaxCloseAttempts=5;

CTrade g_trade;
int g_events=INVALID_HANDLE, g_summary=INVALID_HANDLE, g_lock=INVALID_HANDLE, g_symbol_lock=INVALID_HANDLE;
ENUM_EXEC_STATE g_state=ST_INIT;
string g_state_name="INIT", g_company="", g_server="", g_currency="";
string g_prefix="", g_event_path="", g_summary_path="", g_lock_path="", g_symbol_lock_path="";
string g_last_error="", g_exit_reason="", g_result="NOT_RUN";
bool g_order_attempted=false, g_summary_written=false;
ulong g_order_ticket=0, g_entry_deal=0, g_position_ticket=0, g_position_identifier=0, g_exit_deal=0;
ulong g_event_sequence=0;
ulong g_ordercheck_start_us=0, g_ordercheck_return_us=0;
ulong g_send_start_us=0, g_send_return_us=0, g_first_tx_us=0;
ulong g_position_confirm_us=0, g_close_start_us=0, g_close_return_us=0;
ulong g_arm_start_us=0, g_last_close_us=0, g_last_wait_log_us=0;
string g_last_wait_key="";
int g_close_attempts=0;
uint g_retcode=0;
double g_requested_volume=0.0, g_reference_price=0.0, g_requested_sl=0.0;
double g_planned_risk=0.0, g_margin_required=0.0, g_margin_use_pct=0.0;
double g_entry_bid=0.0, g_entry_ask=0.0, g_entry_spread_points=0.0;
double g_free_margin_before_request=0.0, g_equity_before_request=0.0, g_balance_before_request=0.0;
double g_ordercheck_margin=0.0, g_ordercheck_margin_free=0.0, g_ordercheck_equity=0.0;
long g_entry_quote_time_msc=0, g_entry_quote_age_seconds=0;
uint g_ordercheck_retcode=0, g_entry_retcode=0, g_close_retcode=0;
string g_ordercheck_comment="";
double g_fill_price=0.0, g_exit_price=0.0, g_filled_volume=0.0;
double g_close_reference_price=0.0;
double g_commission=0.0, g_swap=0.0, g_fee=0.0, g_realized_profit=0.0;
double g_entry_signed_slippage_points=0.0, g_exit_signed_slippage_points=0.0;
double g_history_entry_volume=0.0, g_history_exit_volume=0.0;
int g_history_entry_deals=0, g_history_exit_deals=0;
bool g_close_outcome_uncertain=false;
long g_leverage=0, g_margin_mode=0, g_stops_level=0, g_freeze_level=0;
long g_execution_mode=0, g_fill_modes=0, g_ping_us=0, g_symbol_trade_mode=0;
double g_init_free_margin=0.0, g_init_equity=0.0, g_init_balance=0.0, g_init_margin_used=0.0;

string StateText(ENUM_EXEC_STATE s)
  {
   switch(s)
     {
      case ST_READY: return "READY_UNARMED";
      case ST_ARMED: return "ARMED_WAITING_FOR_QUOTE";
      case ST_UNKNOWN: return "REQUEST_SENT_RECONCILIATION_REQUIRED";
      case ST_PROTECTED: return "POSITION_AND_SERVER_SL_CONFIRMED";
      case ST_CLOSING: return "CLOSING";
      case ST_COMPLETE: return "COMPLETE";
      case ST_FAILED: return "FAILED";
      case ST_MANUAL: return "MANUAL_INTERVENTION_REQUIRED";
     }
   return "INIT";
  }
void SetState(ENUM_EXEC_STATE s) { g_state=s; g_state_name=StateText(s); }
string SideText() { return InpSide==EXEC_BUY ? "BUY" : "SELL"; }
string ExpectedArmToken() { return "ARM_STR1_DEMO_"+InpRunId; }
bool ContainsToken(string value,string token)
  {
   StringToLower(value); StringToLower(token);
   return token!="" && StringFind(value,token)>=0;
  }
bool SupportedTestInstrument(string symbol)
  {
   // Tickmill canonical instruments: EURUSD and XAUUSD.
   // Allow an account suffix after the canonical six-character prefix.
   return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
  }
bool ValidRunId(string value)
  {
   int n=StringLen(value);
   if(n<6 || n>24) return false;
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(value,i);
      if(!((c>='0' && c<='9') || (c>='A' && c<='Z') ||
           (c>='a' && c<='z') || c=='_' || c=='-')) return false;
     }
   return true;
  }
bool EnsureFolder(string folder)
  {
   ResetLastError();
   if(FolderCreate(folder,FILE_COMMON)) return true;
   int create_error=GetLastError();
   ResetLastError();
   bool is_file=FileIsExist(folder,FILE_COMMON);
   int exists_error=GetLastError();
   if(!is_file && exists_error==5018) return true;
   PrintFormat("STR1 EXEC FOLDER ERROR %s create=%d exists=%d",folder,create_error,exists_error);
   return false;
  }
void LogEvent(string event_name,string detail="")
  {
   string stamp=TimeToString(TimeTradeServer(),TIME_DATE|TIME_SECONDS);
   ulong monotonic_us=GetMicrosecondCount();
   g_event_sequence++;
   string event_id=InpTesterId+"_"+InpRunId+"_"+(string)g_event_sequence;
   PrintFormat("STR1 EXEC %s id=%s state=%s %s",event_name,event_id,g_state_name,detail);
   if(g_events==INVALID_HANDLE) return;
   uint n=FileWrite(g_events,EXEC_SCHEMA,EXEC_BUILD,InpTesterId,InpRunId,
                    event_id,(string)g_event_sequence,stamp,(string)monotonic_us,event_name,
                    g_state_name,_Symbol,SideText(),detail,(string)g_order_ticket,
                    (string)g_entry_deal,(string)g_position_ticket,(string)g_position_identifier,
                    (string)g_exit_deal,DoubleToString(g_requested_volume,8),
                    DoubleToString(g_reference_price,_Digits),DoubleToString(g_requested_sl,_Digits),
                    (string)g_retcode);
   if(n==0) PrintFormat("STR1 EXEC EVENT WRITE ERROR %d",GetLastError());
   else FileFlush(g_events);
  }
void WriteField(string key,string value)
  {
   if(g_summary!=INVALID_HANDLE) FileWrite(g_summary,key,value);
  }
void WriteSummary()
  {
   if(g_summary_written || g_summary==INVALID_HANDLE) return;
   g_summary_written=true;
   WriteField("schema",EXEC_SCHEMA); WriteField("build_id",EXEC_BUILD);
   WriteField("tester_id",InpTesterId); WriteField("run_id",InpRunId);
   WriteField("event_count",(string)g_event_sequence);
   WriteField("state",g_state_name);
   WriteField("result",g_result); WriteField("company",g_company);
   WriteField("server",g_server); WriteField("account_mode","DEMO");
   WriteField("account_currency",g_currency); WriteField("leverage",(string)g_leverage);
   WriteField("margin_mode",(string)g_margin_mode);
   WriteField("initial_free_margin",DoubleToString(g_init_free_margin,2));
   WriteField("initial_equity",DoubleToString(g_init_equity,2));
   WriteField("initial_balance",DoubleToString(g_init_balance,2));
   WriteField("initial_margin_used",DoubleToString(g_init_margin_used,2));
   WriteField("symbol",_Symbol);
   WriteField("direction",SideText()); WriteField("magic",(string)InpMagicNumber);
   WriteField("execution_mode",(string)g_execution_mode); WriteField("fill_modes",(string)g_fill_modes);
   WriteField("symbol_trade_mode",(string)g_symbol_trade_mode);
   WriteField("terminal_ping_us",(string)g_ping_us);
   WriteField("stops_level_points",(string)g_stops_level); WriteField("freeze_level_points",(string)g_freeze_level);
   WriteField("terminal_build",(string)TerminalInfoInteger(TERMINAL_BUILD));
   WriteField("point",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_POINT),_Digits));
   WriteField("digits",IntegerToString((int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS)));
   WriteField("tick_size",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE),_Digits));
   WriteField("tick_value_profit",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_PROFIT),8));
   WriteField("tick_value_loss",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS),8));
   WriteField("contract_size",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_TRADE_CONTRACT_SIZE),4));
   WriteField("volume_min",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),8));
   WriteField("volume_max",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX),8));
   WriteField("volume_step",DoubleToString(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP),8));
   WriteField("currency_base",SymbolInfoString(_Symbol,SYMBOL_CURRENCY_BASE));
   WriteField("currency_profit",SymbolInfoString(_Symbol,SYMBOL_CURRENCY_PROFIT));
   WriteField("currency_margin",SymbolInfoString(_Symbol,SYMBOL_CURRENCY_MARGIN));
   WriteField("stop_distance_points",IntegerToString(InpStopDistancePoints));
   WriteField("max_spread_points",IntegerToString(InpMaxSpreadPoints));
   WriteField("risk_percent_per_trade",DoubleToString(InpRiskPercentPerTrade,4));
   WriteField("hard_max_risk_percent",DoubleToString(STR1_HARD_MAX_RISK_PERCENT,2));
   WriteField("risk_budget_account_currency",DoubleToString(g_balance_before_request*InpRiskPercentPerTrade/100.0,2));
   WriteField("max_volume_lots",DoubleToString(InpMaxVolumeLots,8));
   WriteField("commission_reserve_per_lot",DoubleToString(InpRoundTurnCommissionReservePerLot,4));
   WriteField("slippage_reserve_per_lot",DoubleToString(InpSlippageReservePerLot,4));
   WriteField("other_fee_reserve_per_lot",DoubleToString(InpOtherFeeReservePerLot,4));
   WriteField("max_margin_use_percent",DoubleToString(InpMaxMarginUsePercent,4));
   WriteField("max_deviation_points",IntegerToString(InpMaxDeviationPoints));
   WriteField("max_quote_age_seconds",IntegerToString(InpMaxQuoteAgeSeconds));
   WriteField("arm_timeout_seconds",IntegerToString(InpArmTimeoutSeconds));
   WriteField("hold_seconds",IntegerToString(InpHoldSeconds));
   WriteField("max_close_attempts",IntegerToString(InpMaxCloseAttempts));
   WriteField("arm_execution",InpArmExecution?"true":"false");
   WriteField("requested_volume",DoubleToString(g_requested_volume,8));
   WriteField("reference_price",DoubleToString(g_reference_price,_Digits));
   WriteField("requested_sl",DoubleToString(g_requested_sl,_Digits));
   WriteField("entry_bid",DoubleToString(g_entry_bid,_Digits));
   WriteField("entry_ask",DoubleToString(g_entry_ask,_Digits));
   WriteField("entry_spread_points",DoubleToString(g_entry_spread_points,2));
   WriteField("entry_quote_time_msc",(string)g_entry_quote_time_msc);
   WriteField("entry_quote_age_seconds",(string)g_entry_quote_age_seconds);
   WriteField("free_margin_before_request",DoubleToString(g_free_margin_before_request,2));
   WriteField("equity_before_request",DoubleToString(g_equity_before_request,2));
   WriteField("balance_before_request",DoubleToString(g_balance_before_request,2));
   WriteField("planned_risk_account_currency",DoubleToString(g_planned_risk,2));
   WriteField("margin_required",DoubleToString(g_margin_required,2));
   WriteField("margin_use_percent",DoubleToString(g_margin_use_pct,4));
   WriteField("filled_volume",DoubleToString(g_filled_volume,8));
   WriteField("fill_price",DoubleToString(g_fill_price,_Digits));
   WriteField("exit_price",DoubleToString(g_exit_price,_Digits));
   WriteField("close_reference_price",DoubleToString(g_close_reference_price,_Digits));
   WriteField("cost_model_confirmed",InpCostModelConfirmed?"true":"false");
   WriteField("entry_signed_slippage_points",DoubleToString(g_entry_signed_slippage_points,2));
   WriteField("exit_signed_slippage_points",DoubleToString(g_exit_signed_slippage_points,2));
   WriteField("commission",DoubleToString(g_commission,2));
   WriteField("swap",DoubleToString(g_swap,2));
   WriteField("fee",DoubleToString(g_fee,2));
   WriteField("realized_profit",DoubleToString(g_realized_profit,2));
   WriteField("history_entry_deals",IntegerToString(g_history_entry_deals));
   WriteField("history_exit_deals",IntegerToString(g_history_exit_deals));
   WriteField("history_entry_volume",DoubleToString(g_history_entry_volume,8));
   WriteField("history_exit_volume",DoubleToString(g_history_exit_volume,8));
   WriteField("order_ticket",(string)g_order_ticket); WriteField("entry_deal",(string)g_entry_deal);
   WriteField("position_ticket",(string)g_position_ticket);
   WriteField("position_identifier",(string)g_position_identifier);
   WriteField("exit_deal",(string)g_exit_deal);
   WriteField("last_retcode",(string)g_retcode);
   WriteField("ordercheck_retcode",(string)g_ordercheck_retcode);
   WriteField("ordercheck_comment",g_ordercheck_comment);
   WriteField("entry_retcode",(string)g_entry_retcode);
   WriteField("close_retcode",(string)g_close_retcode);
   WriteField("ordercheck_reported_margin",DoubleToString(g_ordercheck_margin,2));
   WriteField("ordercheck_reported_free_margin",DoubleToString(g_ordercheck_margin_free,2));
   WriteField("ordercheck_reported_equity",DoubleToString(g_ordercheck_equity,2));
   WriteField("close_outcome_uncertain",g_close_outcome_uncertain?"true":"false");
   WriteField("ordercheck_call_us",(string)(g_ordercheck_return_us>g_ordercheck_start_us?g_ordercheck_return_us-g_ordercheck_start_us:0));
   WriteField("ordersend_call_us",(string)(g_send_return_us>g_send_start_us?g_send_return_us-g_send_start_us:0));
   WriteField("first_trade_transaction_us",(string)(g_first_tx_us>g_send_start_us?g_first_tx_us-g_send_start_us:0));
   WriteField("position_poll_detect_us",(string)(g_position_confirm_us>g_send_start_us?g_position_confirm_us-g_send_start_us:0));
   WriteField("position_poll_caveat","Detection occurs on the one-second OnTimer poll and is not the precise server fill timestamp.");
   WriteField("close_call_us",(string)(g_close_return_us>g_close_start_us?g_close_return_us-g_close_start_us:0));
   WriteField("close_attempts",IntegerToString(g_close_attempts));
   WriteField("exit_reason",g_exit_reason); WriteField("last_error",g_last_error);
   WriteField("latency_caveat","Client-observed intervals, not pure network RTT or one-way broker latency.");
   WriteField("risk_caveat","Planned stop risk is not a guaranteed maximum; gaps, slippage and liquidity can exceed it.");
   FileFlush(g_summary);
  }
void Fail(string reason)
  {
   g_last_error=reason; g_result="FAIL"; SetState(ST_FAILED);
   LogEvent("RUN_FAILED",reason); WriteSummary();
  }
void ManualIntervention(string reason)
  {
   g_last_error=reason; g_result="MANUAL_INTERVENTION_REQUIRED"; SetState(ST_MANUAL);
   LogEvent("MANUAL_INTERVENTION_REQUIRED",reason); WriteSummary();
   Alert("STR1 DEMO EXECUTION: CHECK THE DEMO POSITION IMMEDIATELY. "+reason);
  }
bool OpenEvidence()
  {
   if(!EnsureFolder("TickScalper") || !EnsureFolder(EXEC_FOLDER)) return false;
   if(!EnsureFolder(EXEC_FOLDER+"\\T_"+InpTesterId)) return false;
   g_symbol_lock_path=EXEC_FOLDER+"\\ACTIVE_"+_Symbol+".lock";
   ResetLastError();
   g_symbol_lock=FileOpen(g_symbol_lock_path,FILE_WRITE|FILE_TXT|FILE_COMMON);
   if(g_symbol_lock==INVALID_HANDLE)
     { PrintFormat("STR1 EXEC REFUSED: another harness may already own this symbol lock; error=%d",GetLastError()); return false; }
   FileWriteString(g_symbol_lock,EXEC_BUILD+"|"+g_server+"|"+_Symbol+"|"+InpRunId);
   FileFlush(g_symbol_lock);
   g_prefix=EXEC_FOLDER+"\\T_"+InpTesterId+"\\STR1_EXEC_"+InpRunId;
   g_event_path=g_prefix+"_events.csv"; g_summary_path=g_prefix+"_summary.csv";
   g_lock_path=g_prefix+"_CONSUMED.lock";
   if(FileIsExist(g_event_path,FILE_COMMON) || FileIsExist(g_summary_path,FILE_COMMON) ||
      FileIsExist(g_lock_path,FILE_COMMON))
     {
      Print("STR1 EXEC REFUSED: Run ID already used; supply a new Run ID.");
      FileClose(g_symbol_lock); g_symbol_lock=INVALID_HANDLE;
      return false;
     }
   g_events=FileOpen(g_event_path,FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_COMMON,',');
   g_summary=FileOpen(g_summary_path,FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_COMMON,',');
   if(g_events==INVALID_HANDLE || g_summary==INVALID_HANDLE)
     {
      PrintFormat("STR1 EXEC EVIDENCE OPEN FAILED %d",GetLastError());
      if(g_events!=INVALID_HANDLE) FileClose(g_events);
      if(g_summary!=INVALID_HANDLE) FileClose(g_summary);
      g_events=INVALID_HANDLE; g_summary=INVALID_HANDLE;
      if(g_symbol_lock!=INVALID_HANDLE) FileClose(g_symbol_lock);
      g_symbol_lock=INVALID_HANDLE;
      return false;
     }
   FileWrite(g_events,"schema","build_id","tester_id","run_id","event_id","event_sequence",
             "server_time","local_monotonic_us","event","state","symbol","side","detail",
             "order_ticket","entry_deal","position_ticket","position_identifier","exit_deal",
             "requested_volume","reference_price","requested_sl","retcode");
   FileWrite(g_summary,"field","value");
   FileFlush(g_events); FileFlush(g_summary); return true;
  }
bool ConsumeRunId()
  {
   if(FileIsExist(g_lock_path,FILE_COMMON)) return false;
   g_lock=FileOpen(g_lock_path,FILE_WRITE|FILE_TXT|FILE_COMMON);
   if(g_lock==INVALID_HANDLE) return false;
   FileWriteString(g_lock,EXEC_BUILD+"|"+InpRunId+"|"+(string)TimeTradeServer());
   FileFlush(g_lock); FileClose(g_lock); g_lock=INVALID_HANDLE; return true;
  }
bool ValidateInputs(string &reason)
  {
   reason="";
   if(MQLInfoInteger(MQL_TESTER)) { reason="STRATEGY_TESTER_NOT_ALLOWED"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO) { reason="DEMO_ACCOUNT_REQUIRED"; return false; }
   if(!ContainsToken(g_company,InpExpectedCompanyToken)) { reason="TICKMILL_COMPANY_TOKEN_MISMATCH"; return false; }
   if(InpExpectedServer!="Tickmill-Demo" || g_server!=InpExpectedServer) { reason="EXACT_TICKMILL_DEMO_SERVER_REQUIRED"; return false; }
   if(InpAccountLoginConfirmation<=0 || (long)AccountInfoInteger(ACCOUNT_LOGIN)!=InpAccountLoginConfirmation)
     { reason="ACCOUNT_LOGIN_CONFIRMATION_MISMATCH"; return false; }
   if(!STR1_LocalLicenseInitialize(InpAccountLoginConfirmation,"E0_TEST",reason))
     { reason="LOCAL_LICENSE_REFUSED "+reason; return false; }
   if(InpExpectedSymbol=="" || _Symbol!=InpExpectedSymbol) { reason="EXACT_SYMBOL_REQUIRED"; return false; }
   if(!SupportedTestInstrument(_Symbol)) { reason="ONLY_EURUSD_OR_XAUUSD_SUPPORTED"; return false; }
   if(!ValidRunId(InpTesterId)) { reason="TESTER_ID_REQUIRED_AND_MUST_BE_6_TO_24_SAFE_CHARACTERS"; return false; }
   if(!ValidRunId(InpRunId)) { reason="RUN_ID_INVALID"; return false; }
   if(InpArmExecution && InpMagicNumber==0)
     { reason="NONZERO_MAGIC_REQUIRED_FOR_ARMED_EXECUTION"; return false; }

   // Symbol identity and contract metadata are required even for an unarmed
   // preflight attach so that the operator can populate safe inputs first.
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vstep=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(!MathIsValidNumber(point) || !MathIsValidNumber(tick_size) ||
      !MathIsValidNumber(vmin) || !MathIsValidNumber(vstep) ||
      !MathIsValidNumber(vmax) || point<=0.0 || tick_size<=0.0 ||
      vmin<=0.0 || vstep<=0.0 || vmax<vmin)
     { reason="INVALID_SYMBOL_CONTRACT_METADATA"; return false; }
   g_stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   g_freeze_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   g_execution_mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE);
   g_fill_modes=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   g_symbol_trade_mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE);

   // Unarmed preflight deliberately does not require order-risk, spread,
   // stop-distance, cost-model or FOK inputs. It cannot submit an order.
   if(!InpArmExecution)
      return true;

   if(!MathIsValidNumber(InpRiskPercentPerTrade) ||
      InpRiskPercentPerTrade<=0.0 ||
      InpRiskPercentPerTrade>STR1_HARD_MAX_RISK_PERCENT)
     { reason="RISK_PERCENT_MUST_BE_ABOVE_ZERO_AND_NOT_EXCEED_HARD_2_PERCENT_CAP"; return false; }
   double balance_for_risk=AccountInfoDouble(ACCOUNT_BALANCE);
   if(!MathIsValidNumber(balance_for_risk) || balance_for_risk<=0.0 ||
      !MathIsValidNumber(balance_for_risk*InpRiskPercentPerTrade/100.0))
     { reason="ACCOUNT_BALANCE_OR_PERCENT_RISK_BUDGET_INVALID"; return false; }
   if(!MathIsValidNumber(InpMaxVolumeLots) || InpMaxVolumeLots<=0.0 || InpMaxVolumeLots>0.01)
     { reason="VOLUME_CAP_MUST_BE_AT_MOST_0_01"; return false; }
   if(vmin>InpMaxVolumeLots)
     { reason="BROKER_MIN_VOLUME_EXCEEDS_HARNESS_CAP"; return false; }
   if(InpStopDistancePoints<=0 || InpMaxSpreadPoints<=0)
     { reason="STOP_AND_SPREAD_LIMITS_REQUIRED"; return false; }
   if(!MathIsValidNumber(InpRoundTurnCommissionReservePerLot) ||
      !MathIsValidNumber(InpSwapReservePerLot) ||
      !MathIsValidNumber(InpSlippageReservePerLot) ||
      !MathIsValidNumber(InpOtherFeeReservePerLot) ||
      InpRoundTurnCommissionReservePerLot<0.0 || InpSwapReservePerLot<0.0 ||
      InpSlippageReservePerLot<0.0 || InpOtherFeeReservePerLot<0.0)
     { reason="COST_RESERVES_MUST_BE_FINITE_AND_NONNEGATIVE"; return false; }
   if(!InpCostModelConfirmed)
     { reason="COMMISSION_FEE_AND_SLIPPAGE_COST_MODEL_MUST_BE_CONFIRMED_BEFORE_ARMING"; return false; }
   if(!MathIsValidNumber(InpMaxMarginUsePercent) ||
      InpMaxMarginUsePercent<=0.0 || InpMaxMarginUsePercent>2.0)
     { reason="PER_INSTANCE_MARGIN_USE_MUST_BE_FINITE_AND_AT_MOST_2_PERCENT"; return false; }
   if(InpMaxDeviationPoints<0 || InpMaxDeviationPoints>50 ||
      InpMaxQuoteAgeSeconds<1 || InpMaxQuoteAgeSeconds>10 ||
      InpArmTimeoutSeconds<5 || InpArmTimeoutSeconds>300 ||
      InpHoldSeconds<5 || InpHoldSeconds>120 ||
      InpMaxCloseAttempts<1 || InpMaxCloseAttempts>10)
     { reason="EXECUTION_INPUT_OUT_OF_RANGE"; return false; }
   if(InpArmToken!=ExpectedArmToken())
     { reason="ARM_TOKEN_MISMATCH"; return false; }
   if(g_symbol_trade_mode==SYMBOL_TRADE_MODE_DISABLED ||
      g_symbol_trade_mode==SYMBOL_TRADE_MODE_CLOSEONLY)
     { reason="SYMBOL_NOT_OPEN_FOR_NEW_TRADES"; return false; }
   if(InpSide==EXEC_BUY && g_symbol_trade_mode==SYMBOL_TRADE_MODE_SHORTONLY)
     { reason="SYMBOL_SHORT_ONLY"; return false; }
   if(InpSide==EXEC_SELL && g_symbol_trade_mode==SYMBOL_TRADE_MODE_LONGONLY)
     { reason="SYMBOL_LONG_ONLY"; return false; }
   return true;
  }
bool ExistingExposure(string &reason)
  {
   reason="";
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      // A failed enumeration is unknown exposure, not an empty account.
      if(ticket==0)
        {
         reason="POSITION_ENUMERATION_FAILED_FAIL_CLOSED error="+(string)GetLastError();
         return true;
        }
      if(PositionGetString(POSITION_SYMBOL)==_Symbol)
        {
         reason="EXISTING_POSITION_ON_SYMBOL";
         return true;
        }
     }
   for(int j=0;j<OrdersTotal();j++)
     {
      ulong ticket=OrderGetTicket(j);
      // A failed enumeration is unknown pending exposure, not a clear symbol.
      if(ticket==0)
        {
         reason="ORDER_ENUMERATION_FAILED_FAIL_CLOSED error="+(string)GetLastError();
         return true;
        }
      if(OrderGetString(ORDER_SYMBOL)==_Symbol)
        {
         reason="EXISTING_PENDING_ORDER_ON_SYMBOL";
         return true;
        }
     }
   return false;
  }
bool TradePermissions(string &reason)
  {
   reason="";
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) reason="TERMINAL_DISCONNECTED";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) reason="TERMINAL_ALGO_TRADING_OFF";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) reason="EA_ALLOW_ALGO_TRADING_OFF";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) reason="ACCOUNT_TRADE_DISABLED";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT)) reason="EXPERT_TRADING_NOT_ALLOWED";
   return reason=="";
  }
double RoundToTick(double price,bool round_up)
  {
   double size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(size<=0.0) return 0.0;
   double units=price/size;
   double v=(round_up?MathCeil(units-1e-10):MathFloor(units+1e-10))*size;
   return NormalizeDouble(v,_Digits);
  }
bool FreshQuote(MqlTick &tick,string &reason)
  {
   reason=""; ZeroMemory(tick);
   if(!SymbolInfoTick(_Symbol,tick)) { reason="SYMBOL_INFO_TICK_FAILED"; return false; }
   if(tick.time<=0 || tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid) { reason="INVALID_OR_CROSSED_QUOTE"; return false; }
   long age=(long)TimeTradeServer()-(long)tick.time;
   if(age<0 || age>InpMaxQuoteAgeSeconds) { reason="STALE_OR_FUTURE_QUOTE"; return false; }
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(point<=0.0 || (tick.ask-tick.bid)/point>InpMaxSpreadPoints) { reason="SPREAD_ABOVE_LIMIT"; return false; }
   return true;
  }
bool ChooseFilling(ENUM_ORDER_TYPE_FILLING &filling)
  {
   // Initial harness deliberately uses FOK only. IOC permits partial volume;
   // RETURN may leave a remainder order working. Both violate this one-shot
   // position lifecycle unless separately supported and reconciled.
   long modes=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   long execution=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE);
   // Request and Instant execution permit FOK regardless of the symbol flag.
   // Market and Exchange execution require the explicit FOK symbol flag.
   bool fok_allowed=(execution==SYMBOL_TRADE_EXECUTION_REQUEST ||
                     execution==SYMBOL_TRADE_EXECUTION_INSTANT ||
                     (modes & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK);
   if(!fok_allowed)
      return false;
   filling=ORDER_FILLING_FOK;
   return true;
  }
bool BuildRequest(const MqlTick &tick,MqlTradeRequest &request,double &volume,double &risk,double &margin,double &margin_pct)
  {
   ZeroMemory(request);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vstep=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(point<=0.0 || vmin<=0.0 || vstep<=0.0) return false;
   double entry=(InpSide==EXEC_BUY?tick.ask:tick.bid);
   double raw_sl=(InpSide==EXEC_BUY?tick.bid-InpStopDistancePoints*point:tick.ask+InpStopDistancePoints*point);
   double sl=RoundToTick(raw_sl,InpSide==EXEC_SELL);
   double stop_reference=(InpSide==EXEC_BUY?tick.bid:tick.ask);
   if(sl<=0.0 || MathAbs(stop_reference-sl)/point<(double)g_stops_level+1.0) return false;
   ENUM_ORDER_TYPE_FILLING fill;
   if(!ChooseFilling(fill)) return false;
   ENUM_ORDER_TYPE type=(InpSide==EXEC_BUY?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
   double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   if(free_margin<=0.0 || !MathIsValidNumber(balance) || balance<=0.0 ||
      !MathIsValidNumber(InpRiskPercentPerTrade) ||
      InpRiskPercentPerTrade<=0.0 ||
      InpRiskPercentPerTrade>STR1_HARD_MAX_RISK_PERCENT)
      return false;
   double risk_budget=balance*InpRiskPercentPerTrade/100.0;
   if(!MathIsValidNumber(risk_budget) || risk_budget<=0.0)
      return false;
   double candidate=MathMin(MathMin(InpMaxVolumeLots,vmax),0.01);
   candidate=MathFloor(candidate/vstep+1e-9)*vstep;
   int steps=(int)MathFloor((candidate-vmin)/vstep+1e-9);
   if(steps<0) return false;

   for(int i=0;i<=steps;i++)
     {
      double test=NormalizeDouble(candidate-i*vstep,8);
      if(test<vmin-1e-9) break;
      double pl=0.0;
      if(!OrderCalcProfit(type,_Symbol,test,entry,sl,pl) || !MathIsValidNumber(pl) || pl>=0.0) continue;
      double total_risk=MathAbs(pl)+(InpRoundTurnCommissionReservePerLot+
                                      InpSwapReservePerLot+
                                      InpSlippageReservePerLot+
                                      InpOtherFeeReservePerLot)*test;
      if(total_risk>risk_budget) continue;
      double required=0.0;
      if(!OrderCalcMargin(type,_Symbol,test,entry,required) || !MathIsValidNumber(required) || required<=0.0) continue;
      double usage=100.0*required/free_margin;
      if(usage>InpMaxMarginUsePercent) continue;

      request.action=TRADE_ACTION_DEAL; request.magic=InpMagicNumber; request.symbol=_Symbol;
      request.volume=test; request.type=type; request.price=entry; request.sl=sl; request.tp=0.0;
      request.deviation=(ulong)InpMaxDeviationPoints; request.type_filling=fill;
      request.type_time=ORDER_TIME_GTC; request.comment="STR1_DEMO_"+InpRunId;
      volume=test; risk=total_risk; margin=required; margin_pct=usage;
      g_reference_price=entry; g_requested_sl=sl;
      return true;
     }
   return false;
  }
bool SelectOwnedPosition()
  {
   if(!PositionSelect(_Symbol)) return false;
   if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
      return false;
   if(g_position_identifier>0 &&
      (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=g_position_identifier)
      return false;
   return true;
  }
bool IsKnownDefinitiveCloseRejectRetcode(const uint retcode)
  {
   // Whitelist server responses that explicitly reject the close request.
   // Unknown codes remain ambiguous and are never automatically retried.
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

bool IsCloseRetryableRejectRetcode(const uint retcode)
  {
   // Only transient, unambiguously rejected price/quote responses are retried.
   // DONE_PARTIAL, PLACED, timeouts, connection errors and unknown codes are not.
   return(retcode==TRADE_RETCODE_REQUOTE ||
          retcode==TRADE_RETCODE_PRICE_CHANGED ||
          retcode==TRADE_RETCODE_PRICE_OFF);
  }

void BeginClose(string reason)
  {
   if(!PositionSelect(_Symbol))
     { g_exit_reason=reason+"_ALREADY_FLAT"; g_result="REVIEW"; SetState(ST_COMPLETE); LogEvent("POSITION_ALREADY_FLAT",g_exit_reason); WriteSummary(); return; }
   if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
     { ManualIntervention("POSITION_MAGIC_OWNERSHIP_MISMATCH_DURING_CLOSE_"+reason); return; }
   g_position_ticket=(ulong)PositionGetInteger(POSITION_TICKET);
   SetState(ST_CLOSING); g_close_attempts++;
   MqlTick close_tick;
   if(SymbolInfoTick(_Symbol,close_tick))
     {
      long position_type=PositionGetInteger(POSITION_TYPE);
      g_close_reference_price=(position_type==POSITION_TYPE_BUY?close_tick.bid:close_tick.ask);
     }
   LogEvent("CLOSE_REQUEST",reason);
   g_close_start_us=GetMicrosecondCount(); g_last_close_us=g_close_start_us;
   bool ok=g_trade.PositionClose(g_position_ticket,(ulong)InpMaxDeviationPoints);
   g_close_return_us=GetMicrosecondCount();
   g_retcode=g_trade.ResultRetcode();
   g_close_retcode=g_retcode;
   bool close_complete=(g_retcode==TRADE_RETCODE_DONE);
   bool close_accepted=(close_complete ||
                        g_retcode==TRADE_RETCODE_DONE_PARTIAL ||
                        g_retcode==TRADE_RETCODE_PLACED);
   bool retryable_rejection=IsCloseRetryableRejectRetcode(g_retcode);
   bool known_rejection=IsKnownDefinitiveCloseRejectRetcode(g_retcode);
   // A close is retryable only when the server explicitly rejected it for a
   // transient quote/price condition. Partial, placed, transport, unknown and
   // non-transient rejection outcomes retain the close state for reconciliation.
   g_close_outcome_uncertain=(g_retcode==TRADE_RETCODE_DONE_PARTIAL ||
                              g_retcode==TRADE_RETCODE_PLACED ||
                              g_retcode==TRADE_RETCODE_TIMEOUT ||
                              g_retcode==TRADE_RETCODE_CONNECTION ||
                              g_retcode==TRADE_RETCODE_ERROR ||
                              (!close_complete && !retryable_rejection && !known_rejection));
   LogEvent("CLOSE_RETURN",StringFormat("api_ok=%s accepted=%s uncertain=%s retryable_rejection=%s retcode=%u %s call_us=%I64u",
               ok?"true":"false",close_accepted?"true":"false",
               g_close_outcome_uncertain?"true":"false",retryable_rejection?"true":"false",
               g_retcode,g_trade.ResultRetcodeDescription(),g_close_return_us-g_close_start_us));
   if(close_complete)
      LogEvent("CLOSE_DONE_AWAITING_RECONCILIATION","Do not submit another close; verify position and complete history.");
   else if(g_close_outcome_uncertain)
      LogEvent("CLOSE_OUTCOME_UNCERTAIN","Do not retry automatically; reconcile account history, orders and position state.");
   else if(retryable_rejection)
      LogEvent("CLOSE_REQUEST_REJECTED","Explicit transient rejection; retry only after confirming no close order is pending.");
   else
      LogEvent("CLOSE_NONRETRYABLE_REJECTION","Known rejection is not on the transient retry whitelist; require operator review.");
  }
void LogWaitEvent(const string event_name,const string reason)
  {
   string key=event_name+"|"+reason;
   ulong now=GetMicrosecondCount();
   if(key!=g_last_wait_key || now-g_last_wait_log_us>=1000000)
     {
      LogEvent(event_name,reason);
      g_last_wait_key=key;
      g_last_wait_log_us=now;
     }
  }

void SubmitOneOrder()
  {
   if(g_state!=ST_ARMED || g_order_attempted) return;
   if(GetMicrosecondCount()-g_arm_start_us>(ulong)InpArmTimeoutSeconds*1000000)
     {
      g_result="NO_ORDER_TIMEOUT"; g_exit_reason="ARM_WINDOW_EXPIRED_BEFORE_ELIGIBLE_TICK";
      SetState(ST_COMPLETE); LogEvent("ARM_TIMEOUT",g_exit_reason); WriteSummary(); return;
     }
   string permission="";
   if(!TradePermissions(permission)) { LogWaitEvent("ENTRY_BLOCKED",permission); return; }
   MqlTick tick; string why="";
   if(!FreshQuote(tick,why)) { LogWaitEvent("ENTRY_WAIT",why); return; }
   g_last_wait_key="";
   string exposure="";
   if(ExistingExposure(exposure)) { Fail(exposure); return; }
   MqlTradeRequest request; double volume=0.0,risk=0.0,margin=0.0,margin_pct=0.0;
   if(!BuildRequest(tick,request,volume,risk,margin,margin_pct)) { Fail("NO_VOLUME_PASSES_RISK_MARGIN_STOP_AND_FILL_POLICY"); return; }
   g_entry_bid=tick.bid;
   g_entry_ask=tick.ask;
   g_entry_spread_points=(tick.ask-tick.bid)/SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   g_entry_quote_time_msc=tick.time_msc;
   g_entry_quote_age_seconds=(long)TimeTradeServer()-(long)tick.time;
   g_free_margin_before_request=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   g_equity_before_request=AccountInfoDouble(ACCOUNT_EQUITY);
   g_balance_before_request=AccountInfoDouble(ACCOUNT_BALANCE);
   if(FileIsExist(g_lock_path,FILE_COMMON) || !ConsumeRunId()) { Fail("RUN_ID_ALREADY_CONSUMED_OR_LOCK_FAILED"); return; }

   g_order_attempted=true; // Never retry an ambiguous request.
   g_requested_volume=volume; g_planned_risk=risk; g_margin_required=margin; g_margin_use_pct=margin_pct;
   LogEvent("ENTRY_PRECHECK_SNAPSHOT",StringFormat("bid=%.*f ask=%.*f spread_points=%.2f quote_time_msc=%I64d quote_age_sec=%I64d free_margin=%.2f equity=%.2f balance=%.2f leverage=1:%I64d execution_mode=%I64d fill_modes=%I64d",
            _Digits,g_entry_bid,_Digits,g_entry_ask,g_entry_spread_points,g_entry_quote_time_msc,
            g_entry_quote_age_seconds,g_free_margin_before_request,g_equity_before_request,
            g_balance_before_request,g_leverage,g_execution_mode,g_fill_modes));
   LogEvent("ORDERCHECK_START",StringFormat("volume=%.8f risk=%.2f margin=%.2f use=%.3f%%",volume,risk,margin,margin_pct));
   MqlTradeCheckResult check; ZeroMemory(check); ResetLastError();
   g_ordercheck_start_us=GetMicrosecondCount();
   bool check_ok=OrderCheck(request,check);
   g_ordercheck_return_us=GetMicrosecondCount();
   // MQL5 OrderCheck returning true only confirms the basic structure check.
   // The server/check result code must also be zero before submission.
   g_ordercheck_retcode=check.retcode;
   g_ordercheck_comment=check.comment;
   g_ordercheck_margin=check.margin;
   g_ordercheck_margin_free=check.margin_free;
   g_ordercheck_equity=check.equity;
   if(!check_ok || check.retcode!=0)
     {
      g_retcode=check.retcode;
      Fail("ORDERCHECK_FAILED retcode="+(string)check.retcode+" comment="+check.comment+" error="+(string)GetLastError());
      return;
     }
   LogEvent("ORDERCHECK_PASSED",StringFormat("server_retcode=%u comment=%s",check.retcode,check.comment));

   MqlTradeResult result; ZeroMemory(result); ResetLastError();
   g_send_start_us=GetMicrosecondCount();
   bool sent=OrderSend(request,result);
   g_send_return_us=GetMicrosecondCount(); g_retcode=result.retcode;
   g_entry_retcode=result.retcode;
   // OnTradeTransaction may fire before OrderSend returns. Never overwrite a
   // deal/price already captured by the callback with zero-valued result fields.
   if(result.order>0) g_order_ticket=result.order;
   if(result.deal>0) g_entry_deal=result.deal;
   if(result.price>0.0) g_fill_price=result.price;
   LogEvent("ORDERSEND_RETURN",StringFormat("api_ok=%s retcode=%u comment=%s api_us=%I64u",
                                            sent?"true":"false",g_retcode,result.comment,g_send_return_us-g_send_start_us));
   bool request_accepted=(g_retcode==TRADE_RETCODE_DONE ||
                          g_retcode==TRADE_RETCODE_PLACED);
   bool outcome_uncertain=(g_retcode==TRADE_RETCODE_DONE_PARTIAL ||
                           g_retcode==TRADE_RETCODE_TIMEOUT ||
                           g_retcode==TRADE_RETCODE_CONNECTION ||
                           g_retcode==TRADE_RETCODE_ERROR);
   if(!request_accepted && !outcome_uncertain)
     {
      Fail("ORDER_REQUEST_REJECTED retcode="+(string)g_retcode+" comment="+result.comment+" api_ok="+(sent?"true":"false"));
      return;
     }
   SetState(ST_UNKNOWN);
   if(outcome_uncertain)
      LogEvent("REQUEST_RECONCILIATION_REQUIRED","Timeout/connection/processing result may be uncertain. Entry is never retried.");
   else
      LogEvent("REQUEST_ACCEPTED_WAITING_FOR_POSITION","Server response is not final position confirmation.");
  }
bool HasPendingOrderOnSymbol()
  {
   // This harness is a one-symbol/one-order test. Any pending order on the
   // symbol invalidates the assumed isolated state, even if another Magic
   // Number owns it. Enumeration failure is treated as an unresolved order.
   for(int i=0;i<OrdersTotal();i++)
     {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0)
         return true;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol)
         return true;
     }
   return false;
  }
bool ReconcileClosedPositionHistory(string &reason)
  {
   reason="";
   if(g_position_identifier==0)
     { reason="POSITION_IDENTIFIER_MISSING_CANNOT_RECONCILE_HISTORY"; return false; }

   ResetLastError();
   if(!HistorySelectByPosition(g_position_identifier))
     { reason="HISTORY_SELECT_BY_POSITION_FAILED error="+(string)GetLastError(); return false; }

   int total=HistoryDealsTotal();
   if(total<=0)
     { reason="NO_DEALS_FOUND_FOR_POSITION_IDENTIFIER"; return false; }

   double entry_volume=0.0, exit_volume=0.0;
   double entry_value=0.0, exit_value=0.0;
   double commission=0.0, swap=0.0, fee=0.0, profit=0.0;
   double entry_slippage_sum=0.0, exit_slippage_sum=0.0;
   int entry_count=0, exit_count=0;
   bool entries_owned=true, exits_expected=true, unexpected_reversal=false;
   bool entry_side_matches=true, exit_side_matches=true;
   string last_exit_reason="", unexpected_exit_reason="";

   for(int i=0;i<total;i++)
     {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0)
        { reason="HISTORY_DEAL_TICKET_READ_FAILED"; return false; }

      ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      string deal_symbol=HistoryDealGetString(deal,DEAL_SYMBOL);
      if(position_id!=g_position_identifier || deal_symbol!=_Symbol)
        { reason="HISTORY_POSITION_ID_OR_SYMBOL_MISMATCH"; return false; }

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      ENUM_DEAL_REASON deal_reason=(ENUM_DEAL_REASON)HistoryDealGetInteger(deal,DEAL_REASON);
      ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
      double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
      double price=HistoryDealGetDouble(deal,DEAL_PRICE);
      commission+=HistoryDealGetDouble(deal,DEAL_COMMISSION);
      swap+=HistoryDealGetDouble(deal,DEAL_SWAP);
      fee+=HistoryDealGetDouble(deal,DEAL_FEE);
      profit+=HistoryDealGetDouble(deal,DEAL_PROFIT);

      if(deal_type!=DEAL_TYPE_BUY && deal_type!=DEAL_TYPE_SELL)
         continue;

      if(entry==DEAL_ENTRY_IN || entry==DEAL_ENTRY_INOUT)
        {
         ENUM_DEAL_TYPE expected_entry_type=(InpSide==EXEC_BUY?DEAL_TYPE_BUY:DEAL_TYPE_SELL);
         if(deal_type!=expected_entry_type)
            entry_side_matches=false;
         if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=InpMagicNumber)
            entries_owned=false;
         if(entry==DEAL_ENTRY_INOUT)
            unexpected_reversal=true;
         entry_volume+=volume;
         entry_value+=price*volume;
         entry_count++;
         if(g_entry_deal==0)
            g_entry_deal=deal;

         double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
         if(point>0.0)
            entry_slippage_sum+=(InpSide==EXEC_BUY?(price-g_reference_price)/point:
                                 (g_reference_price-price)/point)*volume;
        }
      else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
        {
         exit_volume+=volume;
         exit_value+=price*volume;
         exit_count++;
         g_exit_deal=deal;
         ulong exit_magic=(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC);
         ENUM_DEAL_TYPE expected_exit_type=(InpSide==EXEC_BUY?DEAL_TYPE_SELL:DEAL_TYPE_BUY);
         if(deal_type!=expected_exit_type)
            exit_side_matches=false;
         bool expected_reason=(entry==DEAL_ENTRY_OUT &&
                               (deal_reason==DEAL_REASON_SL ||
                                (deal_reason==DEAL_REASON_EXPERT && exit_magic==InpMagicNumber)));
         if(!expected_reason)
           {
            exits_expected=false;
            unexpected_exit_reason=(deal_reason==DEAL_REASON_EXPERT && exit_magic!=InpMagicNumber?
                                    "EXPERT_EXIT_MAGIC_MISMATCH":
                                    entry==DEAL_ENTRY_OUT_BY?"UNEXPECTED_CLOSE_BY":
                                    "UNEXPECTED_EXIT_"+EnumToString(deal_reason));
           }
         last_exit_reason=(deal_reason==DEAL_REASON_SL?"SERVER_SIDE_STOP_LOSS":
                           deal_reason==DEAL_REASON_EXPERT && exit_magic==InpMagicNumber?"EXPERT_CLOSE":
                           deal_reason==DEAL_REASON_EXPERT?"EXPERT_EXIT_MAGIC_MISMATCH":
                           entry==DEAL_ENTRY_OUT_BY?"UNEXPECTED_CLOSE_BY":
                           "UNEXPECTED_EXIT_"+EnumToString(deal_reason));

         double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
         if(point>0.0)
           {
            double slip=(deal_reason==DEAL_REASON_SL?
                         (InpSide==EXEC_BUY?(g_requested_sl-price)/point:(price-g_requested_sl)/point):
                         (InpSide==EXEC_BUY?(g_close_reference_price-price)/point:(price-g_close_reference_price)/point));
            exit_slippage_sum+=slip*volume;
           }
        }
     }

   g_history_entry_volume=entry_volume;
   g_history_exit_volume=exit_volume;
   g_history_entry_deals=entry_count;
   g_history_exit_deals=exit_count;
   g_commission=commission;
   g_swap=swap;
   g_fee=fee;
   g_realized_profit=profit;

   double volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(volume_step<=0.0)
     { reason="INVALID_VOLUME_STEP_DURING_HISTORY_RECONCILIATION"; return false; }
   if(entry_count<=0 || exit_count<=0)
     { reason="ENTRY_OR_EXIT_DEAL_MISSING_FROM_POSITION_HISTORY"; return false; }
   if(!entries_owned || unexpected_reversal || !entry_side_matches)
     { reason="ENTRY_DEAL_OWNERSHIP_DIRECTION_MISMATCH_OR_REVERSAL"; return false; }
   if(MathAbs(entry_volume-g_requested_volume)>volume_step*0.5)
     { reason="TOTAL_ENTRY_VOLUME_DOES_NOT_MATCH_REQUESTED_VOLUME"; return false; }
   if(MathAbs(exit_volume-entry_volume)>volume_step*0.5)
     { reason="TOTAL_EXIT_VOLUME_DOES_NOT_MATCH_TOTAL_ENTRY_VOLUME"; return false; }
   if(!exit_side_matches)
     { reason="EXIT_DEAL_DIRECTION_DOES_NOT_MATCH_POSITION_SIDE"; return false; }
   if(!exits_expected)
     { reason=(unexpected_exit_reason!=""?unexpected_exit_reason:last_exit_reason); return false; }

   g_fill_price=(entry_volume>0.0?entry_value/entry_volume:0.0);
   g_exit_price=(exit_volume>0.0?exit_value/exit_volume:0.0);
   g_entry_signed_slippage_points=(entry_volume>0.0?entry_slippage_sum/entry_volume:0.0);
   g_exit_signed_slippage_points=(exit_volume>0.0?exit_slippage_sum/exit_volume:0.0);
   g_exit_reason=last_exit_reason;
   reason="POSITION_HISTORY_RECONCILED";
   return true;
  }

void CompleteFlatPosition(const string event_name)
  {
   if(HasPendingOrderOnSymbol())
     {
      ManualIntervention("PENDING_ORDER_REMAINS_AFTER_SYMBOL_POSITION_FLAT");
      return;
     }
   string history_reason="";
   bool matched=ReconcileClosedPositionHistory(history_reason);
   if(matched)
      g_result="PASS";
   else
     {
      g_result="REVIEW";
      g_exit_reason=history_reason;
     }
   SetState(ST_COMPLETE);
   LogEvent(event_name,history_reason);
   WriteSummary();
  }

void ReconcilePosition()
  {
   if(g_state==ST_UNKNOWN)
     {
      if(SelectOwnedPosition())
        {
         long type=PositionGetInteger(POSITION_TYPE);
         double sl=PositionGetDouble(POSITION_SL), vol=PositionGetDouble(POSITION_VOLUME);
         ulong ticket=(ulong)PositionGetInteger(POSITION_TICKET);
         bool direction_ok=((InpSide==EXEC_BUY && type==POSITION_TYPE_BUY) || (InpSide==EXEC_SELL && type==POSITION_TYPE_SELL));
         double step=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
         bool stop_ok=(sl>0.0 && step>0.0 && MathAbs(sl-g_requested_sl)<=step*0.51);
         if(!direction_ok || !stop_ok || vol<=0.0 || ticket==0)
           { g_position_ticket=ticket; LogEvent("POSITION_PROTECTION_MISMATCH","Closing immediately."); BeginClose("PROTECTION_MISMATCH"); return; }
         if(HasPendingOrderOnSymbol())
           {
            ManualIntervention("ENTRY_REMAINDER_ORDER_FOUND_AFTER_FILL_CANCEL_AND_RECONCILE_MANUALLY");
            return;
           }
         ulong selected_identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if(selected_identifier==0 ||
            (g_position_identifier>0 && selected_identifier!=g_position_identifier))
           {
            ManualIntervention("POSITION_IDENTIFIER_MISMATCH_AFTER_ENTRY");
            return;
           }
         g_position_identifier=selected_identifier;
         double volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
         if(volume_step<=0.0 || MathAbs(vol-g_requested_volume)>volume_step*0.5)
           {
            ManualIntervention("PARTIAL_OR_MISMATCHED_FILL_VOLUME_RECONCILE_MANUALLY");
            return;
           }
         g_position_ticket=ticket; g_filled_volume=vol; g_fill_price=PositionGetDouble(POSITION_PRICE_OPEN);
         g_position_confirm_us=GetMicrosecondCount(); SetState(ST_PROTECTED);
         LogEvent("POSITION_AND_SERVER_SL_CONFIRMED",StringFormat("ticket=%I64u volume=%.8f sl=%.*f",ticket,vol,_Digits,sl));
        }
      else if(PositionSelect(_Symbol))
        {
         ManualIntervention("UNOWNED_POSITION_FOUND_WHILE_ENTRY_RECONCILIATION_EXPECTED");
        }
      else if(g_position_identifier>0)
        {
         // A fast SL/close may happen before the position timer poll, and the
         // exit transaction callback is not required to have populated a
         // cached exit-deal ticket. The stable position ID is the trigger:
         // reconcile all deals directly from account history.
         CompleteFlatPosition("ROUND_TRIP_HISTORY_RECONCILED");
        }
      else if(g_send_return_us>0 && GetMicrosecondCount()-g_send_return_us>10000000)
        {
         if(HasPendingOrderOnSymbol())
            ManualIntervention("ENTRY_ORDER_REMAINS_PENDING_AFTER_10_SECONDS");
         else
            ManualIntervention("REQUEST_SENT_BUT_NO_POSITION_OR_DEAL_RECONCILIATION_AFTER_10_SECONDS");
        }
      return;
     }
   if(g_state==ST_PROTECTED)
     {
      if(!PositionSelect(_Symbol))
        {
         CompleteFlatPosition("POSITION_FLAT_HISTORY_RECONCILED");
         return;
        }
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
        { ManualIntervention("UNOWNED_POSITION_FOUND_WHILE_HARNESS_POSITION_EXPECTED"); return; }
      if(HasPendingOrderOnSymbol())
        { ManualIntervention("UNEXPECTED_PENDING_ORDER_WHILE_POSITION_PROTECTED"); return; }
      double live_sl=PositionGetDouble(POSITION_SL), size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if(live_sl<=0.0 || size<=0.0 || MathAbs(live_sl-g_requested_sl)>size*0.51)
        { BeginClose("SERVER_STOP_MISSING_OR_CHANGED"); return; }
      if(GetMicrosecondCount()-g_position_confirm_us>=(ulong)InpHoldSeconds*1000000)
        BeginClose("HOLD_INTERVAL_COMPLETE");
      return;
     }
   if(g_state==ST_CLOSING)
     {
      if(!PositionSelect(_Symbol))
        {
         CompleteFlatPosition("CLOSE_HISTORY_RECONCILED");
         return;
        }
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
        { ManualIntervention("UNOWNED_POSITION_REMAINS_ON_SYMBOL_DURING_CLOSE"); return; }
      if(HasPendingOrderOnSymbol())
        {
         if(GetMicrosecondCount()-g_last_close_us>10000000)
            ManualIntervention("CLOSE_ORDER_REMAINS_PENDING_AFTER_10_SECONDS");
         return;
        }
      if(g_close_outcome_uncertain)
        {
         ManualIntervention("CLOSE_OUTCOME_UNCERTAIN_POSITION_STILL_OPEN_RECONCILE_MANUALLY");
         return;
        }
      if(g_close_retcode==TRADE_RETCODE_DONE)
        {
         // A DONE response is not permission to send a second close. Allow a
         // bounded broker/terminal reconciliation window, then escalate.
         if(GetMicrosecondCount()-g_last_close_us>10000000)
            ManualIntervention("CLOSE_REPORTED_DONE_BUT_POSITION_STILL_OPEN_AFTER_10_SECONDS");
         return;
        }
      if(!IsCloseRetryableRejectRetcode(g_close_retcode))
        {
         ManualIntervention("CLOSE_REJECTION_NOT_ON_TRANSIENT_RETRY_WHITELIST");
         return;
        }
      if(g_close_attempts>=InpMaxCloseAttempts) { ManualIntervention("POSITION_STILL_OPEN_AFTER_MAX_CLOSE_ATTEMPTS"); return; }
      if(GetMicrosecondCount()-g_last_close_us>=2000000) BeginClose("CLOSE_RETRY");
     }
  }

int OnInit()
  {
   g_company=AccountInfoString(ACCOUNT_COMPANY); g_server=AccountInfoString(ACCOUNT_SERVER);
   g_currency=AccountInfoString(ACCOUNT_CURRENCY); g_leverage=AccountInfoInteger(ACCOUNT_LEVERAGE);
   g_margin_mode=AccountInfoInteger(ACCOUNT_MARGIN_MODE); g_ping_us=TerminalInfoInteger(TERMINAL_PING_LAST);
   g_init_free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   g_init_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   g_init_balance=AccountInfoDouble(ACCOUNT_BALANCE);
   g_init_margin_used=AccountInfoDouble(ACCOUNT_MARGIN);
   string reason="";
   if(!ValidateInputs(reason)) { Print("STR1 EXEC REFUSED: "+reason); return INIT_PARAMETERS_INCORRECT; }
   if(!OpenEvidence()) return INIT_FAILED;
   g_trade.SetExpertMagicNumber(InpMagicNumber); g_trade.SetDeviationInPoints((ulong)InpMaxDeviationPoints);
   g_trade.SetAsyncMode(false);
   if(InpArmExecution)
     {
      ENUM_ORDER_TYPE_FILLING close_filling;
      if(!ChooseFilling(close_filling))
        { Fail("FOK_FILLING_NOT_SUPPORTED_FOR_SYMBOL_EXECUTION_MODE"); return INIT_FAILED; }
      g_trade.SetTypeFilling(close_filling);
     }
   ResetLastError();
   if(!EventSetTimer(1))
     {
      Fail("REQUIRED_ONE_SECOND_MANAGEMENT_TIMER_COULD_NOT_BE_STARTED error="+(string)GetLastError());
      return INIT_FAILED;
     }
   if(InpArmExecution)
     {
      string permission="";
      if(!TradePermissions(permission)) { Fail(permission); return INIT_FAILED; }
      g_arm_start_us=GetMicrosecondCount(); SetState(ST_ARMED);
      LogEvent("ARMED","One market order maximum. No automatic entry retry.");
      PrintFormat("STR1 EXEC ARMED DEMO run=%s token=%s side=%s risk=%g %s",
                  InpRunId,ExpectedArmToken(),SideText(),InpRiskPercentPerTrade,g_currency);
     }
   else { SetState(ST_READY); LogEvent("READY_UNARMED","InpArmExecution=false; no order can be sent."); }

   PrintFormat("STR1 EXEC IDENTITY build=%s company=%s server=%s mode=DEMO symbol=%s leverage=1:%I64d margin_mode=%I64d ping_us=%I64d stops=%I64d freeze=%I64d execution=%I64d filling=%I64d",
               EXEC_BUILD,g_company,g_server,_Symbol,g_leverage,g_margin_mode,g_ping_us,
               g_stops_level,g_freeze_level,g_execution_mode,g_fill_modes);
   Print("STR1 EXEC SAFETY: DEMO only; no Strategy Tester; one order; bounded risk and margin; initial server SL.");
   return INIT_SUCCEEDED;
  }
void OnTick()
  {
   if(g_state==ST_ARMED && STR1_LocalLicenseIsActive()) SubmitOneOrder();
  }
void OnTimer()
  {
   string license_reason="";
   if(!STR1_LocalLicenseRefresh(license_reason) &&
      g_state==ST_ARMED && !g_order_attempted)
     {
      Fail("LOCAL_LICENSE_EXPIRED_OR_INVALID "+license_reason);
      return;
     }
   if(g_state==ST_ARMED)
     {
      if(GetMicrosecondCount()-g_arm_start_us>(ulong)InpArmTimeoutSeconds*1000000)
        { g_result="NO_ORDER_TIMEOUT"; g_exit_reason="NO_ELIGIBLE_QUOTE_WITHIN_ARM_WINDOW"; SetState(ST_COMPLETE); LogEvent("ARM_TIMEOUT",g_exit_reason); WriteSummary(); }
      return;
     }
   ReconcilePosition();
  }
void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
  {
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || trans.deal==0 || !HistoryDealSelect(trans.deal)) return;
   if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol ||
      (ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=InpMagicNumber) return;
   if(g_first_tx_us==0 && g_send_start_us>0) g_first_tx_us=GetMicrosecondCount();
   ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal,DEAL_ENTRY);
   ENUM_DEAL_REASON why=(ENUM_DEAL_REASON)HistoryDealGetInteger(trans.deal,DEAL_REASON);
   ulong deal_position_identifier=(ulong)HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
   double price=HistoryDealGetDouble(trans.deal,DEAL_PRICE);
   double commission=HistoryDealGetDouble(trans.deal,DEAL_COMMISSION);
   double swap=HistoryDealGetDouble(trans.deal,DEAL_SWAP);
   double profit=HistoryDealGetDouble(trans.deal,DEAL_PROFIT);
   g_commission+=commission; g_swap+=swap; g_realized_profit+=profit;
   if(entry==DEAL_ENTRY_IN || entry==DEAL_ENTRY_INOUT)
     {
      if(deal_position_identifier==0 ||
         (g_position_identifier>0 && deal_position_identifier!=g_position_identifier))
        {
         LogEvent("ENTRY_DEAL_POSITION_ID_MISMATCH",StringFormat("deal=%I64u deal_position_id=%I64u expected=%I64u",
                  trans.deal,deal_position_identifier,g_position_identifier));
         return;
        }
      if(g_position_identifier==0) g_position_identifier=deal_position_identifier;
      if(g_entry_deal==0) g_entry_deal=trans.deal;
      g_fill_price=price;
      double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
      if(point>0.0)
         g_entry_signed_slippage_points=(InpSide==EXEC_BUY?(price-g_reference_price)/point:(g_reference_price-price)/point);
      LogEvent("ENTRY_DEAL",StringFormat("deal=%I64u price=%.*f volume=%.8f commission=%g",
                  trans.deal,_Digits,price,HistoryDealGetDouble(trans.deal,DEAL_VOLUME),commission));
     }
   else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
     {
      if(g_position_identifier==0 || deal_position_identifier!=g_position_identifier)
        {
         LogEvent("EXIT_DEAL_POSITION_ID_MISMATCH",StringFormat("deal=%I64u deal_position_id=%I64u expected=%I64u",
                  trans.deal,deal_position_identifier,g_position_identifier));
         return;
        }
      g_exit_deal=trans.deal; g_exit_price=price;
      double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
      if(point>0.0)
        {
         if(why==DEAL_REASON_SL)
            g_exit_signed_slippage_points=(InpSide==EXEC_BUY?(g_requested_sl-price)/point:(price-g_requested_sl)/point);
         else if(g_close_reference_price>0.0)
            g_exit_signed_slippage_points=(InpSide==EXEC_BUY?(g_close_reference_price-price)/point:(price-g_close_reference_price)/point);
        }
      g_exit_reason=(why==DEAL_REASON_SL?"SERVER_SIDE_STOP_LOSS":
                     why==DEAL_REASON_EXPERT?"EXPERT_CLOSE":
                     "UNEXPECTED_EXIT_"+EnumToString(why));
      LogEvent("EXIT_DEAL",StringFormat("deal=%I64u reason=%s price=%.*f commission=%g swap=%g profit=%g",
                  trans.deal,g_exit_reason,_Digits,price,commission,swap,profit));
     }
  }
void OnDeinit(const int reason)
  {
   EventKillTimer();
   // Enumerate every position on this symbol. PositionSelect(symbol) alone
   // can conceal additional hedging-mode positions and must not be treated as
   // a complete account-exposure scan.
   int symbol_position_count=0;
   int unowned_position_count=0;
   bool position_enumeration_failed=false;
   ulong first_symbol_ticket=0;
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0)
        {
         position_enumeration_failed=true;
         break;
        }
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)
         continue;
      symbol_position_count++;
      if(first_symbol_ticket==0)
         first_symbol_ticket=ticket;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
         unowned_position_count++;
     }

   if(position_enumeration_failed)
     {
      ManualIntervention("DEINIT_POSITION_ENUMERATION_FAILED_FAIL_CLOSED_RECONCILE_ACCOUNT_MANUALLY");
     }
   else if(symbol_position_count>0)
     {
      string ownership=(unowned_position_count>0?"UNOWNED_PRESENT":"OWNED");
      string detail=StringFormat("%s positions=%d unowned=%d first_ticket=%I64u",
                                 ownership,symbol_position_count,unowned_position_count,first_symbol_ticket);
      LogEvent("DEINIT_OPEN_POSITION",detail+" position remains; server-side SL is only a fallback. Reconcile and close manually now.");
      Alert("STR1 DEMO EXECUTION: "+(string)symbol_position_count+" POSITION(S) STILL EXIST ON "+_Symbol+" ("+ownership+"). Verify and close/reconcile them manually in MT5 now.");
      g_result="MANUAL_INTERVENTION_REQUIRED";
      g_last_error="EA_REMOVED_WHILE_POSITION_OPEN_"+ownership;
      SetState(ST_MANUAL);
     }
   else if(HasPendingOrderOnSymbol())
     {
      ManualIntervention("EA_REMOVED_WHILE_SYMBOL_ORDER_PENDING_OR_ENUMERATION_FAILED_RECONCILE_OR_CANCEL_IN_MT5_NOW");
     }
   else if(g_state==ST_UNKNOWN || g_state==ST_CLOSING)
     {
      // A missing visible position/order does not resolve an ambiguous request.
      // Never silently end the EA while server outcome/history is unresolved.
      ManualIntervention("EA_REMOVED_WITH_UNRESOLVED_REQUEST_OR_CLOSE_STATE_CHECK_ACCOUNT_ORDERS_AND_HISTORY");
     }
   else if(g_state==ST_READY) { g_result="NOT_ARMED_NO_TRADE"; SetState(ST_COMPLETE); }
   else if(g_state==ST_ARMED) { g_result="ABORTED_BEFORE_ORDER"; g_last_error="EA_REMOVED_WHILE_ARMED"; SetState(ST_FAILED); }
   if(!g_summary_written && g_summary!=INVALID_HANDLE) WriteSummary();
   if(g_events!=INVALID_HANDLE) FileClose(g_events);
   if(g_summary!=INVALID_HANDLE) FileClose(g_summary);
   if(g_symbol_lock!=INVALID_HANDLE) FileClose(g_symbol_lock);
   g_events=INVALID_HANDLE;
   g_summary=INVALID_HANDLE;
   g_symbol_lock=INVALID_HANDLE;
  }
//+------------------------------------------------------------------+
