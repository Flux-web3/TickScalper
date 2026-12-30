#ifndef STR1_EXECUTION_CONTRACTS_MQH
#define STR1_EXECUTION_CONTRACTS_MQH

#define STR1_EXEC_CONTRACT_VERSION "1.1.0"
#define STR1_EXEC_SCHEMA_VERSION   "STR1_EXEC_CORE_0.2"

enum ENUM_STR1_SIDE
  {
   STR1_SIDE_BUY=0,
   STR1_SIDE_SELL=1
  };

enum ENUM_STR1_ENTRY_KIND
  {
   STR1_ENTRY_MARKET=0,
   STR1_ENTRY_STOP_LIMIT=1
  };

enum ENUM_STR1_RISK_REASON
  {
   STR1_RISK_ALLOW=0,
   STR1_RISK_MASTER_DISABLED,
   STR1_RISK_KILL_SWITCH,
   STR1_RISK_ACCOUNT_MISMATCH,
   STR1_RISK_INVALID_INTENT,
   STR1_RISK_INVALID_POLICY,
   STR1_RISK_DUPLICATE_INTENT,
   STR1_RISK_DUPLICATE_MAGIC_SYMBOL,
   STR1_RISK_SYMBOL_ALREADY_EXPOSED,
   STR1_RISK_STRATEGY_RISK_LIMIT,
   STR1_RISK_LEDGER_UNAVAILABLE,
   STR1_RISK_LEDGER_CORRUPT,
   STR1_RISK_UNPROTECTED_EXISTING_EXPOSURE,
   STR1_RISK_PENDING_ORDER_PRESENT,
   STR1_RISK_DAILY_LOSS_LIMIT,
   STR1_RISK_MAX_POSITIONS,
   STR1_RISK_TOTAL_RISK_LIMIT,
   STR1_RISK_SYMBOL_RISK_LIMIT,
   STR1_RISK_TRADE_RISK_LIMIT,
   STR1_RISK_MARGIN_LIMIT,
   STR1_RISK_MARKET_DATA_INVALID,
   STR1_RISK_BROKER_CALCULATION_FAILED,
   STR1_RISK_RUN_USED,
   STR1_RISK_CHART_LIMIT
  };

enum ENUM_STR1_RESERVATION_STATE
  {
   STR1_RESERVATION_RESERVED=1,
   STR1_RESERVATION_SUBMITTED=2,
   STR1_RESERVATION_UNKNOWN=3,
   STR1_RESERVATION_VISIBLE=4,
   STR1_RESERVATION_CLOSING=5,
   STR1_RESERVATION_RELEASED=6
  };

enum ENUM_STR1_EXECUTION_STATE
  {
   STR1_EXEC_NOT_SUBMITTED=0,
   STR1_EXEC_REJECTED,
   STR1_EXEC_SUBMITTED,
   STR1_EXEC_UNKNOWN,
   STR1_EXEC_PARTIAL,
   STR1_EXEC_POSITION_VISIBLE,
   STR1_EXEC_CLOSING,
   STR1_EXEC_FLAT_RECONCILED,
   STR1_EXEC_MANUAL_INTERVENTION
  };

struct STR1_TradeIntent
  {
   string              intent_id;
   string              strategy_id;
   string              strategy_version;
   string              symbol;
   ENUM_STR1_SIDE      side;
   ENUM_STR1_ENTRY_KIND entry_kind;
   double              pending_trigger_price;
   double              pending_limit_price;
   datetime            pending_expiration;
   ulong               magic_number;
   double              requested_volume;
   double              reference_bid;
   double              reference_ask;
   long                source_quote_time_msc;
   double              stop_loss_price;
   double              take_profit_price;
   double              max_risk_account_currency;
   int                 max_spread_points;
   int                 max_quote_age_seconds;
   datetime            created_at;
   datetime            expires_at;
  };

struct STR1_RiskPolicy
  {
   string              policy_id;
   string              expected_company;
   string              expected_server;
   string              expected_account_currency;
   long                expected_account_login;
   ENUM_ACCOUNT_TRADE_MODE expected_account_mode;
   bool                master_enabled;
   double              max_trade_risk_currency;
   double              max_order_volume_lots;
   double              max_total_open_risk_currency;
   double              max_symbol_open_risk_currency;
   double              max_strategy_open_risk_currency;
   double              max_margin_use_percent_equity;
   double              max_daily_loss_currency;
   int                 max_open_positions;
   double              commission_reserve_per_lot;
   double              swap_reserve_per_lot;
   double              slippage_reserve_per_lot;
   double              other_fee_reserve_per_lot;
   int                 max_entry_deviation_points;
  };

struct STR1_RiskDecision
  {
   bool                    allowed;
   ENUM_STR1_RISK_REASON   reason_code;
   string                  reason;
   string                  intent_id;
   string                  policy_id;
   string                  policy_fingerprint;
   string                  intent_fingerprint;
   double                  approved_volume;
   double                  calculated_stop_risk;
   double                  reserved_risk;
   double                  required_margin;
   double                  account_risk_before;
   double                  symbol_risk_before;
   double                  margin_use_percent_after;
   double                  daily_net_pnl;
   datetime                decision_time;
  };

struct STR1_ExecutionReport
  {
   ENUM_STR1_EXECUTION_STATE state;
   string                    intent_id;
   string                    symbol;
   ENUM_STR1_SIDE            side;
   bool                      order_check_ok;
   uint                      order_check_retcode;
   uint                      trade_retcode;
   string                    trade_comment;
   ulong                     order_ticket;
   ulong                     deal_ticket;
   ulong                     position_identifier;
   double                    requested_volume;
   double                    filled_volume;
   double                    fill_price;
   ulong                     order_check_call_us;
   ulong                     order_send_call_us;
   long                      source_quote_time_msc;
   long                      request_quote_time_msc;
   string                    reconciliation_note;
  };

struct STR1_Reservation
  {
   string                    intent_id;
   string                    strategy_id;
   string                    symbol;
   ulong                     magic_number;
   ENUM_STR1_RESERVATION_STATE state;
   double                    risk_currency;
   double                    margin_currency;
   double                    approved_volume;
   string                    risk_policy_id;
   string                    risk_policy_fingerprint;
   string                    intent_fingerprint;
   datetime                  created_at;
   datetime                  updated_at;
   ulong                     position_identifier;
   // Derived on ledger replay only (never serialized): which ledger event
   // released the row and from which state. Used to recognise an already
   // committed release after a crash, so it is completed, never repeated.
   string                    release_event;
   int                       release_prior_state;
  };

void STR1_ClearRiskDecision(STR1_RiskDecision &value)
  {
   value.allowed=false;
   value.reason_code=STR1_RISK_INVALID_POLICY;
   value.reason="";
   value.intent_id="";
   value.policy_id="";
   value.policy_fingerprint="";
   value.intent_fingerprint="";
   value.approved_volume=0.0;
   value.calculated_stop_risk=0.0;
   value.reserved_risk=0.0;
   value.required_margin=0.0;
   value.account_risk_before=0.0;
   value.symbol_risk_before=0.0;
   value.margin_use_percent_after=0.0;
   value.daily_net_pnl=0.0;
   value.decision_time=0;
  }

void STR1_ClearExecutionReport(STR1_ExecutionReport &value)
  {
   value.state=STR1_EXEC_NOT_SUBMITTED;
   value.intent_id="";
   value.symbol="";
   value.side=STR1_SIDE_BUY;
   value.order_check_ok=false;
   value.order_check_retcode=0;
   value.trade_retcode=0;
   value.trade_comment="";
   value.order_ticket=0;
   value.deal_ticket=0;
   value.position_identifier=0;
   value.requested_volume=0.0;
   value.filled_volume=0.0;
   value.fill_price=0.0;
   value.order_check_call_us=0;
   value.order_send_call_us=0;
   value.source_quote_time_msc=0;
   value.request_quote_time_msc=0;
   value.reconciliation_note="";
  }

string STR1_RiskReasonText(const ENUM_STR1_RISK_REASON reason)
  {
   switch(reason)
     {
      case STR1_RISK_ALLOW: return "ALLOW";
      case STR1_RISK_MASTER_DISABLED: return "MASTER_DISABLED";
      case STR1_RISK_KILL_SWITCH: return "KILL_SWITCH_ACTIVE";
      case STR1_RISK_ACCOUNT_MISMATCH: return "ACCOUNT_IDENTITY_MISMATCH";
      case STR1_RISK_INVALID_INTENT: return "INVALID_OR_EXPIRED_INTENT";
      case STR1_RISK_INVALID_POLICY: return "INVALID_RISK_POLICY";
      case STR1_RISK_DUPLICATE_INTENT: return "DUPLICATE_INTENT_ID";
      case STR1_RISK_DUPLICATE_MAGIC_SYMBOL: return "DUPLICATE_ACTIVE_MAGIC_SYMBOL";
      case STR1_RISK_SYMBOL_ALREADY_EXPOSED: return "SYMBOL_ALREADY_EXPOSED";
      case STR1_RISK_STRATEGY_RISK_LIMIT: return "STRATEGY_RISK_LIMIT";
      case STR1_RISK_LEDGER_UNAVAILABLE: return "RISK_LEDGER_UNAVAILABLE";
      case STR1_RISK_LEDGER_CORRUPT: return "RISK_LEDGER_CORRUPT";
      case STR1_RISK_UNPROTECTED_EXISTING_EXPOSURE: return "UNPROTECTED_EXISTING_EXPOSURE";
      case STR1_RISK_PENDING_ORDER_PRESENT: return "PENDING_ORDER_PRESENT";
      case STR1_RISK_DAILY_LOSS_LIMIT: return "DAILY_LOSS_LIMIT";
      case STR1_RISK_MAX_POSITIONS: return "MAX_OPEN_POSITIONS";
      case STR1_RISK_TOTAL_RISK_LIMIT: return "TOTAL_RISK_LIMIT";
      case STR1_RISK_SYMBOL_RISK_LIMIT: return "SYMBOL_RISK_LIMIT";
      case STR1_RISK_TRADE_RISK_LIMIT: return "TRADE_RISK_LIMIT";
      case STR1_RISK_MARGIN_LIMIT: return "MARGIN_LIMIT";
      case STR1_RISK_MARKET_DATA_INVALID: return "MARKET_DATA_INVALID";
      case STR1_RISK_BROKER_CALCULATION_FAILED: return "BROKER_CALCULATION_FAILED";
      case STR1_RISK_RUN_USED: return "ACCOUNT_RUN_ALREADY_USED";
      case STR1_RISK_CHART_LIMIT: return "CHART_RISK_LIMIT_OR_SETTINGS";
     }
   return "UNKNOWN_RISK_REASON";
  }

// Bounded exclusive-lock acquisition for FILE_COMMON journals/ledgers:
// at most 5 attempts, 20 ms apart (worst case ~80 ms of local waiting).
// Durable release protocol (see rebuild/E1_STOP_LIMIT_LIFECYCLE/RESERVATION_RELEASE_PROTOCOL.md).
// The ledger RELEASE/RELEASE_PENDING append is the single commit point.
#define STR1_RELEASE_KIND_PRE_SEND            1
#define STR1_RELEASE_KIND_DEFINITIVE_REJECT   2
#define STR1_RELEASE_KIND_PENDING_NO_FILL     3
#define STR1_RELEASE_KIND_FLAT_POSITION       4
#define STR1_RELEASE_NOT_COMMITTED            0
#define STR1_RELEASE_COMMITTED                1
#define STR1_RELEASE_CONFLICT                -1

#ifdef STR1_FAULT_INJECTION
// Test-only fault plan. Compiled ONLY into the offline fault-injection test
// script; production programs never define STR1_FAULT_INJECTION.
struct STR1_FaultPlan
  {
   int journal_append_fail;
   int journal_short_write;
   int journal_lock_fail;
   int ledger_append_fail;
   int ledger_short_write;
   int ledger_lock_fail;
   int halt_kill_marker_fail;   // .kill marker write
   int halt_halt_marker_fail;   // .halt marker write
   int halt_ledger_fail;        // HALT/CLEAR ledger event write
   int marker_claim_fail;       // marker claim during an operator clear
   int witness_write_fail;      // second, local note of a record file
   int register_append_fail;    // run or chart register write
   int register_short_write;
   int clock_offset_seconds;    // added to the server time
   int stop_stage;              // return at this crash point (simulated stop)
   int hang_stage;              // wait at this crash point for a real SIGKILL
   int sim_history_orders;      // extra broker history orders reported
   int sim_history_deals;       // extra broker history deals reported
   int sim_history_fail;        // broker history unavailable
   int sim_exposure;            // extra open positions reported
   int sim_identity;            // use the bound test identity as the account
  };
STR1_FaultPlan g_str1_faults;
bool STR1_FaultTake(int &counter)
  {
   if(counter<=0) return false;
   counter--;
   return true;
  }
void STR1_FaultReset()
  {
   g_str1_faults.journal_append_fail=0;
   g_str1_faults.journal_short_write=0;
   g_str1_faults.journal_lock_fail=0;
   g_str1_faults.ledger_append_fail=0;
   g_str1_faults.ledger_short_write=0;
   g_str1_faults.ledger_lock_fail=0;
   g_str1_faults.halt_kill_marker_fail=0;
   g_str1_faults.halt_halt_marker_fail=0;
   g_str1_faults.halt_ledger_fail=0;
   g_str1_faults.marker_claim_fail=0;
   g_str1_faults.witness_write_fail=0;
   g_str1_faults.register_append_fail=0;
   g_str1_faults.register_short_write=0;
   g_str1_faults.clock_offset_seconds=0;
   g_str1_faults.stop_stage=0;
   g_str1_faults.hang_stage=0;
   g_str1_faults.sim_history_orders=0;
   g_str1_faults.sim_history_deals=0;
   g_str1_faults.sim_history_fail=0;
   g_str1_faults.sim_exposure=0;
   // sim_identity stays: it selects the disposable account, it is not a fault.
  }
// Called at every crash point, so that a test can act as another program there.
typedef void (*STR1_FaultHook)(const int stage);
STR1_FaultHook g_str1_fault_hook=NULL;
// A crash point either stops the operation (simulated) or announces itself and
// waits, so that an outer process can kill the terminal exactly there.
bool STR1_FaultStage(const int stage)
  {
   if(g_str1_faults.hang_stage==stage)
     {
      int signal=FileOpen("TickScalper\\FaultTest\\hang."+(string)stage,
                          FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(signal!=INVALID_HANDLE) FileClose(signal);
      while(!IsStopped() &&
            !FileIsExist("TickScalper\\FaultTest\\resume."+(string)stage,FILE_COMMON)) Sleep(20);
     }
   if(g_str1_fault_hook!=NULL)
     {
      STR1_FaultHook hook=g_str1_fault_hook;
      g_str1_fault_hook=NULL; // the other program's own crash points do not count
      hook(stage);
      g_str1_fault_hook=hook;
     }
   return(g_str1_faults.stop_stage==stage);
  }
#define STR1_CRASH_POINT(stage) if(STR1_FaultStage(stage)) return false;
#else
#define STR1_CRASH_POINT(stage)
#endif

// The only clock used for persisted event times.
datetime STR1_ServerTime(void)
  {
#ifdef STR1_FAULT_INJECTION
   return TimeTradeServer()+g_str1_faults.clock_offset_seconds;
#else
   return TimeTradeServer();
#endif
  }

#define STR1_FILE_LOCK_ATTEMPTS 5
#define STR1_FILE_LOCK_RETRY_MS 20

// Longest life of a pending order, checked before the reservation and again
// when the request is built. 300 s is the only lifetime a Tickmill OrderCheck
// has been seen to accept; no broker maximum is known. Not an input: a longer
// one needs new evidence and a code change.
#define STR1_MAX_PENDING_LIFETIME_SECONDS 300
// Time given to the broker to end an expired order before HALT is raised.
#define STR1_PENDING_EXPIRY_GRACE_SECONDS 60

bool STR1_PendingLifetimeAllowed(const datetime expiration,const datetime now)
  {
   return(now>0 && expiration>now &&
          (long)expiration-(long)now<=STR1_MAX_PENDING_LIFETIME_SECONDS);
  }

// Market entries have no caller, no order journal and no approval. They stay
// refused unless a program defines STR1_MARKET_ENTRY_ENABLED before including
// this file; only the simulated-broker test does.
bool STR1_MarketEntryEnabled(void)
  {
#ifdef STR1_MARKET_ENTRY_ENABLED
   return true;
#else
   return false;
#endif
  }

bool STR1_IsSafeToken(const string value,const int min_length=1,const int max_length=48)
  {
   int n=StringLen(value);
   if(n<min_length || n>max_length)
      return false;
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(value,i);
      bool ok=((c>='0' && c<='9') ||
               (c>='A' && c<='Z') ||
               (c>='a' && c<='z') ||
               c=='_' || c=='-' || c=='.');
      if(!ok) return false;
     }
   return true;
  }

// ---------------------------------------------------------------------------
// Strict persistence reading (rebuild/E1_STOP_LIMIT_LIFECYCLE/PERSISTENCE_INTEGRITY.md)
// Every refusal reason starts with one of these classes. The class is for
// diagnosis only: every class refuses to load, and nothing is ever repaired.
// ---------------------------------------------------------------------------
#define STR1_CLASS_MISSING            "MISSING:"
#define STR1_CLASS_EMPTY_UNPROVEN     "EMPTY_UNPROVEN:"
#define STR1_CLASS_INCOMPLETE_TAIL    "INCOMPLETE_TAIL:"
#define STR1_CLASS_NON_TEXT_CONTENT   "NON_TEXT_CONTENT:"
#define STR1_CLASS_UNSUPPORTED_SCHEMA "UNSUPPORTED_SCHEMA:"
#define STR1_CLASS_LEGACY_TIMESTAMP   "LEGACY_TIMESTAMP:"
#define STR1_CLASS_CORRUPT            "CORRUPT:"

// Accounts for every byte of an open FILE_BIN file: printable ASCII records,
// each ended by exactly CR LF, no blank record. An empty file yields zero
// records and true; the caller must decide whether empty is proven.
bool STR1_ReadStrictRecords(const int handle,string &records[],string &reason)
  {
   reason="";
   ArrayResize(records,0);
   ulong size=FileSize(handle);
   if(size==0) return true;
   if(size>=INT_MAX || !FileSeek(handle,0,SEEK_SET))
     {
      reason=STR1_CLASS_CORRUPT+"FILE_TOO_LARGE_OR_SEEK_FAILED";
      return false;
     }
   uchar bytes[];
   ResetLastError();
   uint got=FileReadArray(handle,bytes,0,(int)size);
   if((ulong)got!=size)
     {
      reason=STR1_CLASS_CORRUPT+"FILE_READ_INCOMPLETE error="+(string)GetLastError();
      return false;
     }
   int n=(int)size,start=0,count=0;
   for(int i=0;i<n;i++)
     {
      uchar c=bytes[i];
      if(c==13)
        {
         if(i+1>=n)
           {
            reason=STR1_CLASS_INCOMPLETE_TAIL+"FINAL_LINE_FEED_MISSING";
            return false;
           }
         if(bytes[i+1]!=10)
           {
            reason=STR1_CLASS_CORRUPT+"LONE_CARRIAGE_RETURN_OFFSET_"+(string)i;
            return false;
           }
         if(i==start)
           {
            reason=STR1_CLASS_CORRUPT+"BLANK_RECORD_OFFSET_"+(string)i;
            return false;
           }
         count++;
         i++;
         start=i+1;
        }
      else if(c==10)
        {
         reason=STR1_CLASS_CORRUPT+"LONE_LINE_FEED_OFFSET_"+(string)i;
         return false;
        }
      else if(c<32 || c>126)
        {
         reason=STR1_CLASS_NON_TEXT_CONTENT+"BYTE_"+(string)(int)c+"_OFFSET_"+(string)i;
         return false;
        }
     }
   if(start!=n)
     {
      reason=STR1_CLASS_INCOMPLETE_TAIL+"FINAL_RECORD_NOT_TERMINATED";
      return false;
     }
   if(ArrayResize(records,count)!=count)
     {
      reason=STR1_CLASS_CORRUPT+"RECORD_MEMORY_ALLOCATION_FAILED";
      return false;
     }
   start=0;
   int index=0;
   for(int i=0;i<n;i++)
      if(bytes[i]==13)
        {
         records[index++]=CharArrayToString(bytes,start,i-start,CP_ACP);
         i++;
         start=i+1;
        }
   return true;
  }

// "YYYY.MM.DD hh:mm:ss", the date form written by builds before c1ad4f4's fix.
bool STR1_IsLegacyTimestamp(const string value)
  {
   return(StringLen(value)==19 && StringGetCharacter(value,4)=='.' &&
          StringGetCharacter(value,13)==':');
  }

// 64-bit FNV-style hash used for file keys and fingerprints. Identity only,
// not a security control. Must stay equal to the governor/journal copies.
ulong STR1_Hash64(const string value)
  {
   ulong hash=1469598103934665603;
   for(int i=0;i<StringLen(value);i++)
     {
      hash^=(ulong)StringGetCharacter(value,i);
      hash*=1099511628211;
     }
   return hash;
  }

// Static Stop-Limit geometry. Uses only the request's own prices: no quote,
// no broker stops level, no trade function. Runs before any reservation.
bool STR1_StopLimitGeometryValid(const ENUM_STR1_SIDE side,const double trigger,
                                 const double limit_price,const double stop_loss,
                                 const double take_profit,string &reason)
  {
   reason="";
   if(!MathIsValidNumber(trigger) || !MathIsValidNumber(limit_price) ||
      !MathIsValidNumber(stop_loss) || !MathIsValidNumber(take_profit) ||
      trigger<=0.0 || limit_price<=0.0 || stop_loss<=0.0 || take_profit<0.0 ||
      (side!=STR1_SIDE_BUY && side!=STR1_SIDE_SELL))
     {
      reason="STATIC_GEOMETRY_PRICE_MISSING_OR_INVALID";
      return false;
     }
   double direction=(side==STR1_SIDE_BUY?1.0:-1.0);
   if((trigger-limit_price)*direction<=0.0)
      reason="STATIC_GEOMETRY_TRIGGER_ON_WRONG_SIDE_OF_LIMIT";
   else if((limit_price-stop_loss)*direction<=0.0)
      reason="STATIC_GEOMETRY_STOP_LOSS_ON_WRONG_SIDE_OF_LIMIT";
   else if(take_profit>0.0 && (take_profit-limit_price)*direction<=0.0)
      reason="STATIC_GEOMETRY_TAKE_PROFIT_ON_WRONG_SIDE_OF_LIMIT";
   return(reason=="");
  }

#endif // STR1_EXECUTION_CONTRACTS_MQH
