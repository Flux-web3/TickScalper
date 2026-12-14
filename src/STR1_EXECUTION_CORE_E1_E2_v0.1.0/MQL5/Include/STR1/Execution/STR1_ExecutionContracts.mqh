#ifndef STR1_EXECUTION_CONTRACTS_MQH
#define STR1_EXECUTION_CONTRACTS_MQH

#define STR1_EXEC_CONTRACT_VERSION "1.0.0"
#define STR1_EXEC_SCHEMA_VERSION   "STR1_EXEC_CORE_0.1"

enum ENUM_STR1_SIDE
  {
   STR1_SIDE_BUY=0,
   STR1_SIDE_SELL=1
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
   STR1_RISK_BROKER_CALCULATION_FAILED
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

#define STR1_MAX_EXTRA_STRATEGIES 8
// Owner hard cap (D12): per-trade risk may not exceed 2% of the policy's
// reference equity, whatever the caller requests.
#define STR1_MAX_TRADE_RISK_FRACTION 0.02

struct STR1_TradeIntent
  {
   string              intent_id;
   string              strategy_id;
   string              strategy_version;
   string              symbol;
   ENUM_STR1_SIDE      side;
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
   // Empty instance_id and zero magic values preserve legacy account-scoped
   // behaviour for older E0/E1/E2 and observer consumers. The dual-strategy
   // EA always supplies a non-empty chart instance and two unique magics.
   string              instance_id;
   ulong               str01_magic_number;
   ulong               str02_magic_number;
   // Strategy registry extension (D10). Additional chart-owned strategies,
   // each with its own unique magic and strategy_id, sharing this chart's one
   // risk budget, position ceiling and ledger. Zero count = the original
   // two-strategy behaviour and an unchanged policy fingerprint.
   int                 extra_strategy_count;
   ulong               extra_magic_numbers[STR1_MAX_EXTRA_STRATEGIES];
   string              extra_strategy_ids[STR1_MAX_EXTRA_STRATEGIES];
   string              expected_company;
   string              expected_server;
   string              expected_account_currency;
   long                expected_account_login;
   ENUM_ACCOUNT_TRADE_MODE expected_account_mode;
   bool                master_enabled;
   double              reference_equity; // Saved equity baseline used only by this chart instance's currency risk limits.
   double              max_trade_risk_currency;
   double              max_order_volume_lots;
   // false: requested_volume is a fixed lot that is admitted or denied, never resized.
   // true: the governor sizes the lot inside the locked admission step to the largest
   // broker-step volume whose stop risk + costs fits the remaining per-trade/open-risk
   // budget and whose margin fits this instance's margin budget and broker free margin.
   // requested_volume and max_order_volume_lots are then upper caps. Never rounds up.
   bool                size_volume_to_risk;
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
     }
   return "UNKNOWN_RISK_REASON";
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

#endif // STR1_EXECUTION_CONTRACTS_MQH
