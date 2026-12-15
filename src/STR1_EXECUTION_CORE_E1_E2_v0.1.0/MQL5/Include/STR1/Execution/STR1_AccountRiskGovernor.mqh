#ifndef STR1_ACCOUNT_RISK_GOVERNOR_MQH
#define STR1_ACCOUNT_RISK_GOVERNOR_MQH

#include "STR1_ExecutionContracts.mqh"
#include <STR1/Access/STR1_LocalLicense.mqh>

#define STR1_RISK_LEDGER_SCHEMA "STR1RISK4"

class CSTR1AccountRiskGovernor
  {
private:
   string m_account_key;
   string m_instance_id;
   bool   m_is_instance_scoped;
   ulong  m_instance_magic1;
   ulong  m_instance_magic2;
   ulong  m_instance_extra_magics[];
   string m_lock_path;
   string m_ledger_path;
   string m_kill_path;
   string m_halt_path;
   string m_policy_path;
   string m_baseline_path;
   bool   m_initialized;
   bool   m_persistent_halt;
   // D14 pending-stop support. Set only for the duration of one call by the
   // public pending wrappers below; 0 means the ordinary market-order path.
   double m_pending_entry;
   double m_pending_fill_reference;
   double m_pending_fill_stop;

   // 64-bit non-cryptographic FNV-style hash. Used for file partitioning
   // and configuration identity only; it is not an authentication primitive.
   ulong AccountHash(const string value)
     {
      ulong hash=1469598103934665603;
      for(int i=0;i<StringLen(value);i++)
        {
         hash^=(ulong)StringGetCharacter(value,i);
         hash*=1099511628211;
        }
      return hash;
     }

   string BuildAccountKey()
     {
      string identity=AccountInfoString(ACCOUNT_COMPANY)+"|"+
                      AccountInfoString(ACCOUNT_SERVER)+"|"+
                      (string)AccountInfoInteger(ACCOUNT_LOGIN)+"|"+
                      AccountInfoString(ACCOUNT_CURRENCY);
      return (string)AccountHash(identity);
     }

   string BuildInstanceKey(const string instance_id)
     {
      return (string)AccountHash(BuildAccountKey()+"|"+instance_id);
     }

   bool IsPolicyMagic(const STR1_RiskPolicy &policy,const ulong magic)
     {
      // Older execution-core consumers have no instance scope; retain their
      // legacy account-scoped behaviour. The dual-chart EA always sets both.
      if(policy.instance_id=="" &&
         policy.str01_magic_number==0 && policy.str02_magic_number==0)
         return true;
      if(magic==policy.str01_magic_number ||
         magic==policy.str02_magic_number)
         return true;
      int n=MathMin(MathMax(policy.extra_strategy_count,0),STR1_MAX_EXTRA_STRATEGIES);
      for(int k=0;k<n;k++)
         if(magic==policy.extra_magic_numbers[k]) return true;
      return false;
     }

   // Strategy id that owns a chart magic under this policy, or "" if none.
   string StrategyIdForMagic(const STR1_RiskPolicy &policy,const ulong magic)
     {
      if(magic==policy.str01_magic_number) return "STR1";
      if(magic==policy.str02_magic_number) return "STR2";
      int n=MathMin(MathMax(policy.extra_strategy_count,0),STR1_MAX_EXTRA_STRATEGIES);
      for(int k=0;k<n;k++)
         if(magic==policy.extra_magic_numbers[k]) return policy.extra_strategy_ids[k];
      return "";
     }

   bool IsGovernorMagic(const ulong magic)
     {
      if(!m_is_instance_scoped) return true;
      if(magic==m_instance_magic1 || magic==m_instance_magic2) return true;
      for(int k=0;k<ArraySize(m_instance_extra_magics);k++)
         if(magic==m_instance_extra_magics[k]) return true;
      return false;
     }

   bool InspectPolicyPositionsAndOrders(const STR1_RiskPolicy &policy,
                                        bool &found,string &reason)
     {
      found=false;
      reason="";
      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0)
           {
            reason="INSTANCE_POSITION_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
         if(IsPolicyMagic(policy,magic))
            found=true;
        }
      for(int i=0;i<OrdersTotal();i++)
        {
         ulong ticket=OrderGetTicket(i);
         if(ticket==0)
           {
            reason="INSTANCE_ORDER_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)OrderGetInteger(ORDER_MAGIC);
         if(IsPolicyMagic(policy,magic))
            found=true;
        }
      return true;
     }

   bool ContainsPositionIdentifier(ulong &identifiers[],const ulong identifier)
     {
      if(identifier==0) return false;
      for(int i=0;i<ArraySize(identifiers);i++)
         if(identifiers[i]==identifier) return true;
      return false;
     }

   bool SupportedSymbol(const string symbol)
     {
      // E1/E2 v0.1 scope: only Tickmill EURUSD/XAUUSD families, with suffixes.
      return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
     }

   string PolicyFingerprint(const STR1_RiskPolicy &policy)
     {
      // In scoped mode every chart has its own policy binding. Its risk
      // controls, equity baseline, cost reserve and strategy magics therefore
      // belong in the fingerprint. Legacy unscoped callers retain their
      // previous account-wide policy behaviour.
      string serialized=policy.policy_id+"|"+
         policy.instance_id+"|"+
         (string)policy.str01_magic_number+"|"+
         (string)policy.str02_magic_number+"|"+
         policy.expected_company+"|"+
         policy.expected_server+"|"+
         policy.expected_account_currency+"|"+
         (string)policy.expected_account_login+"|"+
         (string)policy.expected_account_mode+"|"+
         DoubleToString(policy.reference_equity,12)+"|"+
         DoubleToString(policy.max_total_open_risk_currency,12)+"|"+
         DoubleToString(policy.max_symbol_open_risk_currency,12)+"|"+
         DoubleToString(policy.max_strategy_open_risk_currency,12)+"|"+
         DoubleToString(policy.max_margin_use_percent_equity,12)+"|"+
         DoubleToString(policy.max_daily_loss_currency,12)+"|"+
         (string)policy.max_open_positions+"|"+
         DoubleToString(policy.max_trade_risk_currency,12)+"|"+
         DoubleToString(policy.max_order_volume_lots,12)+"|"+
         (policy.size_volume_to_risk ? "SIZE_TO_RISK" : "FIXED_LOT")+"|"+
         (string)policy.max_entry_deviation_points+"|"+
         DoubleToString(policy.commission_reserve_per_lot,12)+"|"+
         DoubleToString(policy.swap_reserve_per_lot,12)+"|"+
         DoubleToString(policy.slippage_reserve_per_lot,12)+"|"+
         DoubleToString(policy.other_fee_reserve_per_lot,12);
      // Chart-only loss caps are fingerprinted for independent chart instances.
      if(policy.instance_id!="")
         serialized+="|"+DoubleToString(policy.max_overall_loss_currency,12);
      // Registry extension: appended only when used, so two-strategy
      // bindings saved before D10 keep their exact fingerprint.
      int extra_n=MathMin(MathMax(policy.extra_strategy_count,0),STR1_MAX_EXTRA_STRATEGIES);
      for(int k=0;k<extra_n;k++)
         serialized+="|X"+(string)k+"="+policy.extra_strategy_ids[k]+":"+
                     (string)policy.extra_magic_numbers[k];
      return (string)AccountHash(serialized);
     }

   string IntentFingerprint(const STR1_TradeIntent &intent)
     {
      string serialized=intent.intent_id+"|"+intent.strategy_id+"|"+
         intent.strategy_version+"|"+intent.symbol+"|"+
         (string)intent.side+"|"+(string)intent.magic_number+"|"+
         DoubleToString(intent.requested_volume,12)+"|"+
         DoubleToString(intent.reference_bid,12)+"|"+
         DoubleToString(intent.reference_ask,12)+"|"+
         StringFormat("%I64d",intent.source_quote_time_msc)+"|"+
         DoubleToString(intent.stop_loss_price,12)+"|"+
         DoubleToString(intent.take_profit_price,12)+"|"+
         DoubleToString(intent.max_risk_account_currency,12)+"|"+
         (string)intent.max_spread_points+"|"+
         (string)intent.max_quote_age_seconds+"|"+
         StringFormat("%I64d",(long)intent.created_at)+"|"+
         StringFormat("%I64d",(long)intent.expires_at);
      return (string)AccountHash(serialized);
     }

   bool BeginTransaction(int &lock_handle,int &ledger_handle,string &reason)
     {
      reason="";
      lock_handle=INVALID_HANDLE;
      ledger_handle=INVALID_HANDLE;

      // This lock belongs to this chart instance only. Other chart
      // instances use different files and do not share its ledger or lock.
      // MQL5 returns 5004 when another process owns this instance's lock.
      // Retry only that error, with a strict 30 ms maximum delay.
      int lock_error=0;
      for(int attempt=0;attempt<4;attempt++)
        {
         ResetLastError();
         lock_handle=FileOpen(m_lock_path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
         if(lock_handle!=INVALID_HANDLE)
            break;
         lock_error=GetLastError();
         if(lock_error!=5004 || attempt==3)
            break;
         Sleep(5*(attempt+1));
        }
      if(lock_handle==INVALID_HANDLE)
        {
         reason="ACCOUNT_RISK_LOCK_BUSY_OR_UNAVAILABLE error="+(string)lock_error+" attempts=4";
         return false;
        }

      ResetLastError();
      ledger_handle=FileOpen(m_ledger_path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(ledger_handle==INVALID_HANDLE)
        {
         int ledger_error=GetLastError();
         reason="ACCOUNT_RISK_LEDGER_OPEN_FAILED error="+(string)ledger_error;
         FileClose(lock_handle);
         lock_handle=INVALID_HANDLE;
         return false;
        }
      return true;
     }

   void EndTransaction(const int lock_handle,const int ledger_handle)
     {
      if(ledger_handle!=INVALID_HANDLE) FileClose(ledger_handle);
      if(lock_handle!=INVALID_HANDLE) FileClose(lock_handle);
     }

   void CopyReservation(STR1_Reservation &destination,const STR1_Reservation &source)
     {
      destination.intent_id=source.intent_id;
      destination.strategy_id=source.strategy_id;
      destination.symbol=source.symbol;
      destination.magic_number=source.magic_number;
      destination.state=source.state;
      destination.risk_currency=source.risk_currency;
      destination.margin_currency=source.margin_currency;
      destination.approved_volume=source.approved_volume;
      destination.risk_policy_id=source.risk_policy_id;
      destination.risk_policy_fingerprint=source.risk_policy_fingerprint;
      destination.intent_fingerprint=source.intent_fingerprint;
      destination.created_at=source.created_at;
      destination.updated_at=source.updated_at;
      destination.position_identifier=source.position_identifier;
     }

   int FindReservation(STR1_Reservation &rows[],const string intent_id)
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].intent_id==intent_id) return i;
      return -1;
     }

   int FindActiveMagicSymbol(STR1_Reservation &rows[],const string symbol,const ulong magic)
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].state!=STR1_RESERVATION_RELEASED &&
            rows[i].symbol==symbol && rows[i].magic_number==magic)
            return i;
      return -1;
     }

   int FindActiveStrategySymbolReservation(STR1_Reservation &rows[],const string symbol,const string strategy)
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].state!=STR1_RESERVATION_RELEASED &&
            rows[i].symbol==symbol && rows[i].strategy_id==strategy)
            return i;
      return -1;
     }

   bool ParseLedgerTimestamp(const string encoded,datetime &parsed)
     {
      parsed=0;
      if(encoded=="") return false;
      bool all_digits=true;
      for(int i=0;i<StringLen(encoded);i++)
        {
         ushort c=StringGetCharacter(encoded,i);
         if(c<'0' || c>'9') { all_digits=false; break; }
        }
      if(all_digits)
        {
         long epoch=StringToInteger(encoded);
         if(epoch<=0 || encoded!=StringFormat("%I64d",epoch)) return false;
         parsed=(datetime)epoch;
         return true;
        }
      // Legacy v0.1.2 rows used the display-formatted MQL5 datetime.
      datetime legacy=StringToTime(encoded);
      if(legacy<=0) return false;
      string with_seconds=TimeToString(legacy,TIME_DATE|TIME_SECONDS);
      string with_minutes=TimeToString(legacy,TIME_DATE|TIME_MINUTES);
      if(encoded!=with_seconds && encoded!=with_minutes) return false;
      parsed=legacy;
      return true;
     }

   bool ApplyLedgerLine(const string line,STR1_Reservation &rows[],string &reason)
     {
      string fields[];
      ushort separator=(ushort)StringGetCharacter("|",0);
      int count=StringSplit(line,separator,fields);
      if(count!=14 || fields[0]!=STR1_RISK_LEDGER_SCHEMA)
        { reason="LEDGER_ROW_SCHEMA_OR_WIDTH_INVALID"; return false; }
      string action=fields[1];
      string intent_id=fields[2];
      if(!STR1_IsSafeToken(intent_id,6,48))
        { reason="LEDGER_INTENT_ID_INVALID"; return false; }
      int index=FindReservation(rows,intent_id);
      if(action=="RESERVE")
        {
         if(index>=0) { reason="LEDGER_DUPLICATE_INTENT"; return false; }
         datetime created_at=0;
         if(!ParseLedgerTimestamp(fields[12],created_at))
           { reason="LEDGER_RESERVATION_TIMESTAMP_INVALID"; return false; }
         STR1_Reservation row;
         row.intent_id=intent_id;
         row.strategy_id=fields[3];
         row.symbol=fields[4];
         row.magic_number=(ulong)StringToInteger(fields[5]);
         row.state=STR1_RESERVATION_RESERVED;
         row.risk_currency=StringToDouble(fields[6]);
         row.margin_currency=StringToDouble(fields[7]);
         row.approved_volume=StringToDouble(fields[8]);
         row.risk_policy_id=fields[9];
         row.risk_policy_fingerprint=fields[10];
         row.intent_fingerprint=fields[11];
         row.created_at=created_at;
         row.updated_at=row.created_at;
         row.position_identifier=(ulong)StringToInteger(fields[13]);
         if(row.magic_number==0 || fields[5]!=(string)row.magic_number)
           { reason="LEDGER_RESERVATION_MAGIC_NUMBER_INVALID"; return false; }
         if(!MathIsValidNumber(row.risk_currency) || row.risk_currency<=0.0)
           { reason="LEDGER_RESERVATION_RISK_CURRENCY_INVALID"; return false; }
         if(!MathIsValidNumber(row.margin_currency) || row.margin_currency<=0.0)
           { reason="LEDGER_RESERVATION_MARGIN_CURRENCY_INVALID"; return false; }
         if(!MathIsValidNumber(row.approved_volume) || row.approved_volume<=0.0)
           { reason="LEDGER_RESERVATION_APPROVED_VOLUME_INVALID"; return false; }
         if(!STR1_IsSafeToken(row.strategy_id,3,32))
           { reason="LEDGER_RESERVATION_STRATEGY_ID_INVALID"; return false; }
         if(!STR1_IsSafeToken(row.symbol,3,32))
           { reason="LEDGER_RESERVATION_SYMBOL_INVALID"; return false; }
         if(!STR1_IsSafeToken(row.risk_policy_id,3,32))
           { reason="LEDGER_RESERVATION_POLICY_ID_INVALID"; return false; }
         if(!STR1_IsSafeToken(row.risk_policy_fingerprint,1,24))
           { reason="LEDGER_RESERVATION_POLICY_FINGERPRINT_INVALID"; return false; }
         if(!STR1_IsSafeToken(row.intent_fingerprint,1,24))
           { reason="LEDGER_RESERVATION_INTENT_FINGERPRINT_INVALID"; return false; }
         if(fields[13]!="0")
           { reason="LEDGER_RESERVED_EVENT_POSITION_ID_MUST_BE_ZERO"; return false; }
         int n=ArraySize(rows);
         if(ArrayResize(rows,n+1)!=n+1)
           { reason="LEDGER_MEMORY_ALLOCATION_FAILED"; return false; }
         CopyReservation(rows[n],row);
         return true;
        }
      if(index<0) { reason="LEDGER_STATE_EVENT_WITHOUT_RESERVATION"; return false; }
      if(fields[3]!=rows[index].strategy_id || fields[4]!=rows[index].symbol ||
         fields[5]!=(string)rows[index].magic_number ||
         fields[6]!=DoubleToString(rows[index].risk_currency,8) ||
         fields[7]!=DoubleToString(rows[index].margin_currency,8) ||
         fields[8]!=DoubleToString(rows[index].approved_volume,8) ||
         fields[9]!=rows[index].risk_policy_id ||
         fields[10]!=rows[index].risk_policy_fingerprint ||
         fields[11]!=rows[index].intent_fingerprint)
        { reason="LEDGER_IMMUTABLE_RESERVATION_FIELDS_CHANGED"; return false; }
      datetime event_time=0;
      if(!ParseLedgerTimestamp(fields[12],event_time))
        { reason="LEDGER_EVENT_TIMESTAMP_INVALID"; return false; }
      ulong event_position_id=(ulong)StringToInteger(fields[13]);
      if(event_time<rows[index].updated_at || fields[13]!=(string)event_position_id)
        { reason="LEDGER_EVENT_TIMESTAMP_INVALID_OR_NONMONOTONIC"; return false; }
      if(rows[index].position_identifier>0 && event_position_id!=rows[index].position_identifier)
        { reason="LEDGER_POSITION_IDENTIFIER_CHANGED"; return false; }
      ENUM_STR1_RESERVATION_STATE prior_state=rows[index].state;
      if(action=="SUBMITTED")
        {
         if(prior_state!=STR1_RESERVATION_RESERVED || event_position_id!=0)
           { reason="LEDGER_INVALID_SUBMITTED_TRANSITION"; return false; }
         rows[index].state=STR1_RESERVATION_SUBMITTED;
        }
      else if(action=="UNKNOWN")
        {
         if(prior_state!=STR1_RESERVATION_SUBMITTED && prior_state!=STR1_RESERVATION_UNKNOWN &&
            prior_state!=STR1_RESERVATION_VISIBLE && prior_state!=STR1_RESERVATION_CLOSING)
           { reason="LEDGER_INVALID_UNKNOWN_TRANSITION"; return false; }
         rows[index].state=STR1_RESERVATION_UNKNOWN;
        }
      else if(action=="VISIBLE")
        {
         if((prior_state!=STR1_RESERVATION_SUBMITTED && prior_state!=STR1_RESERVATION_UNKNOWN &&
             prior_state!=STR1_RESERVATION_CLOSING) || event_position_id==0)
           { reason="LEDGER_INVALID_VISIBLE_TRANSITION"; return false; }
         rows[index].state=STR1_RESERVATION_VISIBLE;
        }
      else if(action=="CLOSING")
        {
         if((prior_state!=STR1_RESERVATION_VISIBLE && prior_state!=STR1_RESERVATION_UNKNOWN) || event_position_id==0)
           { reason="LEDGER_INVALID_CLOSING_TRANSITION"; return false; }
         rows[index].state=STR1_RESERVATION_CLOSING;
        }
      else if(action=="RELEASE")
        {
         bool pre_submission_release=(prior_state==STR1_RESERVATION_RESERVED || prior_state==STR1_RESERVATION_SUBMITTED);
         bool flat_position_release=(prior_state==STR1_RESERVATION_VISIBLE || prior_state==STR1_RESERVATION_CLOSING ||
                                     prior_state==STR1_RESERVATION_UNKNOWN) &&
                                    rows[index].position_identifier>0 && event_position_id==rows[index].position_identifier;
         if((!pre_submission_release && !flat_position_release) || (pre_submission_release && event_position_id!=0))
           { reason="LEDGER_INVALID_RELEASE_TRANSITION_OR_POSITION_ID"; return false; }
         rows[index].state=STR1_RESERVATION_RELEASED;
        }
      else if(action=="NO_FILL_RELEASE")
        {
         if((prior_state!=STR1_RESERVATION_SUBMITTED && prior_state!=STR1_RESERVATION_UNKNOWN) ||
            rows[index].position_identifier!=0 || event_position_id!=0)
           { reason="LEDGER_INVALID_NO_FILL_RELEASE_TRANSITION"; return false; }
         rows[index].state=STR1_RESERVATION_RELEASED;
        }
      else
        { reason="LEDGER_UNKNOWN_EVENT_TYPE"; return false; }
      rows[index].updated_at=event_time;
      rows[index].position_identifier=event_position_id;
      return true;
     }
   bool LoadLedger(const int ledger_handle,STR1_Reservation &rows[],string &reason)
     {
      reason="";
      m_persistent_halt=false;
      ArrayResize(rows,0);
      if(!FileSeek(ledger_handle,0,SEEK_SET))
        {
         reason="LEDGER_SEEK_FAILED";
         return false;
        }
      int line_number=0;
      datetime last_halt_event=0;
      while(!FileIsEnding(ledger_handle))
        {
         string line=FileReadString(ledger_handle);
         line_number++;
         if(line=="") continue;

         if(StringFind(line,"STR1HALT1|")==0)
           {
            string halt_fields[];
            ushort separator=(ushort)StringGetCharacter("|",0);
            int count=StringSplit(line,separator,halt_fields);
            if(count!=4 || halt_fields[0]!="STR1HALT1")
              {
               reason="LEDGER_CORRUPT_HALT_EVENT_LINE_"+(string)line_number;
               return false;
              }
            datetime event_time=(datetime)StringToInteger(halt_fields[2]);
            if((halt_fields[1]!="HALT" && halt_fields[1]!="CLEAR") ||
               event_time<=0 ||
               halt_fields[2]!=StringFormat("%I64d",(long)event_time) ||
               event_time<last_halt_event ||
               !STR1_IsSafeToken(halt_fields[3],1,64))
              {
               reason="LEDGER_CORRUPT_HALT_EVENT_LINE_"+(string)line_number;
               return false;
              }
            last_halt_event=event_time;
            m_persistent_halt=(halt_fields[1]=="HALT");
            continue;
           }

         if(!ApplyLedgerLine(line,rows,reason))
           {
            reason="LEDGER_CORRUPT_LINE_"+(string)line_number+"_"+reason;
            return false;
           }
        }
      return true;
     }

   bool AppendEvent(const int ledger_handle,const string action,
                    const STR1_Reservation &row,const ulong position_id,
                    string &reason)
     {
      reason="";
      datetime event_time=(action=="RESERVE" ? row.created_at : TimeTradeServer());
      if(event_time<=0)
        {
         reason="LEDGER_EVENT_SERVER_TIME_UNAVAILABLE";
         return false;
        }
      string line=STR1_RISK_LEDGER_SCHEMA+"|"+action+"|"+row.intent_id+"|"+
                  row.strategy_id+"|"+row.symbol+"|"+(string)row.magic_number+"|"+
                  DoubleToString(row.risk_currency,8)+"|"+
                  DoubleToString(row.margin_currency,8)+"|"+
                  DoubleToString(row.approved_volume,8)+"|"+row.risk_policy_id+"|"+
                  row.risk_policy_fingerprint+"|"+row.intent_fingerprint+"|"+
                  StringFormat("%I64d",(long)event_time)+"|"+(string)position_id;
      if(!FileSeek(ledger_handle,0,SEEK_END))
        {
         reason="LEDGER_APPEND_SEEK_FAILED";
         return false;
        }
      ResetLastError();
      uint written=FileWriteString(ledger_handle,line+"\r\n");
      if(written==0)
        {
         reason="LEDGER_APPEND_WRITE_FAILED error="+(string)GetLastError();
         return false;
        }
      FileFlush(ledger_handle);
      return true;
     }

   bool AppendHaltEvent(const int ledger_handle,const string action,
                         const string reason,string &error)
     {
      error="";
      if(action!="HALT" && action!="CLEAR")
        {
         error="INVALID_HALT_EVENT_ACTION";
         return false;
        }
      if(!STR1_IsSafeToken(reason,1,64))
        {
         error="HALT_EVENT_REASON_MUST_BE_SAFE_TOKEN";
         return false;
        }
      datetime event_time=TimeTradeServer();
      if(event_time<=0)
        {
         error="HALT_EVENT_SERVER_TIME_UNAVAILABLE";
         return false;
        }
      string line="STR1HALT1|"+action+"|"+
                  StringFormat("%I64d",(long)event_time)+"|"+reason;
      if(!FileSeek(ledger_handle,0,SEEK_END))
        {
         error="HALT_EVENT_APPEND_SEEK_FAILED";
         return false;
        }
      ResetLastError();
      uint written=FileWriteString(ledger_handle,line+"\r\n");
      if(written==0)
        {
         error="HALT_EVENT_APPEND_WRITE_FAILED error="+(string)GetLastError();
         return false;
        }
      FileFlush(ledger_handle);
      m_persistent_halt=(action=="HALT");
      return true;
     }

   bool PersistAccountHalt(const int ledger_handle,const string reason,string &error)
     {
      error="";
      // Set the in-memory latch before performing I/O. If persistence fails,
      // this EA instance still denies subsequent risk admissions.
      m_persistent_halt=true;
      bool marker_written=WriteKillSwitch(reason);
      string ledger_error="";
      bool ledger_written=AppendHaltEvent(ledger_handle,"HALT",reason,ledger_error);
      if(!marker_written && !ledger_written)
        {
         m_persistent_halt=true;
         error="HALT_MARKER_AND_LEDGER_APPEND_BOTH_FAILED "+ledger_error;
         return false;
        }
      m_persistent_halt=true;
      return true;
     }

   bool KillSwitchExists()
     {
      return(m_persistent_halt ||
             FileIsExist(m_kill_path,FILE_COMMON) ||
             FileIsExist(m_halt_path,FILE_COMMON));
     }

   bool WriteKillSwitch(const string reason)
     {
      string record="STR1_ACCOUNT_KILL_SWITCH|"+(string)TimeTradeServer()+"|"+reason+"\r\n";
      bool primary=false,secondary=false;
      ResetLastError();
      int handle=FileOpen(m_kill_path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(handle!=INVALID_HANDLE)
        {
         ResetLastError();
         uint written=FileWriteString(handle,record);
         FileFlush(handle);
         FileClose(handle);
         primary=(written>0 && FileIsExist(m_kill_path,FILE_COMMON));
        }
      ResetLastError();
      handle=FileOpen(m_halt_path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(handle!=INVALID_HANDLE)
        {
         ResetLastError();
         uint written=FileWriteString(handle,record);
         FileFlush(handle);
         FileClose(handle);
         secondary=(written>0 && FileIsExist(m_halt_path,FILE_COMMON));
        }
      return(primary || secondary);
     }

   bool ValidatePolicy(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      bool any_instance_field=(policy.instance_id!="" ||
                               policy.str01_magic_number>0 ||
                               policy.str02_magic_number>0);
      bool valid_instance_fields=(!any_instance_field) ||
         (STR1_IsSafeToken(policy.instance_id,3,48) &&
          policy.str01_magic_number>0 && policy.str02_magic_number>0 &&
          policy.str01_magic_number!=policy.str02_magic_number);
      if(valid_instance_fields &&
         (policy.extra_strategy_count<0 ||
          policy.extra_strategy_count>STR1_MAX_EXTRA_STRATEGIES ||
          (policy.extra_strategy_count>0 && !any_instance_field)))
         valid_instance_fields=false;
      for(int k=0;valid_instance_fields && k<policy.extra_strategy_count;k++)
        {
         ulong mk=policy.extra_magic_numbers[k];
         string idk=policy.extra_strategy_ids[k];
         if(mk==0 || mk==policy.str01_magic_number || mk==policy.str02_magic_number ||
            !STR1_IsSafeToken(idk,3,16) || idk=="STR1" || idk=="STR2")
            valid_instance_fields=false;
         for(int q=0;valid_instance_fields && q<k;q++)
            if(policy.extra_magic_numbers[q]==mk || policy.extra_strategy_ids[q]==idk)
               valid_instance_fields=false;
        }
      if(!valid_instance_fields ||
         !STR1_IsSafeToken(policy.policy_id,3,32) ||
         policy.expected_company=="" || policy.expected_server=="" ||
         policy.expected_account_currency=="" || policy.expected_account_login<=0 ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         policy.reference_equity<=0.0 ||
         policy.max_trade_risk_currency<=0.0 ||
         (any_instance_field && policy.max_overall_loss_currency<=0.0) ||
         policy.max_order_volume_lots<=0.0 ||
         policy.max_total_open_risk_currency<=0.0 ||
         policy.max_symbol_open_risk_currency<=0.0 ||
         policy.max_strategy_open_risk_currency<=0.0 ||
         policy.max_margin_use_percent_equity<=0.0 ||
         policy.max_daily_loss_currency<=0.0 ||
         policy.max_open_positions<1 ||
         policy.commission_reserve_per_lot<0.0 ||
         policy.swap_reserve_per_lot<0.0 ||
         policy.slippage_reserve_per_lot<0.0 ||
         policy.other_fee_reserve_per_lot<0.0 ||
         policy.max_entry_deviation_points<0 ||
         !MathIsValidNumber(policy.reference_equity) ||
          !MathIsValidNumber(policy.max_trade_risk_currency) ||
         !MathIsValidNumber(policy.max_overall_loss_currency) ||
         !MathIsValidNumber(policy.max_order_volume_lots) ||
         !MathIsValidNumber(policy.max_total_open_risk_currency) ||
         !MathIsValidNumber(policy.max_symbol_open_risk_currency) ||
         !MathIsValidNumber(policy.max_strategy_open_risk_currency) ||
         !MathIsValidNumber(policy.max_margin_use_percent_equity) ||
         !MathIsValidNumber(policy.max_daily_loss_currency) ||
         !MathIsValidNumber(policy.commission_reserve_per_lot) ||
         !MathIsValidNumber(policy.swap_reserve_per_lot) ||
         !MathIsValidNumber(policy.slippage_reserve_per_lot) ||
         !MathIsValidNumber(policy.other_fee_reserve_per_lot))
        {
         reason="POLICY_MISSING_INVALID_OR_NONFINITE";
         return false;
        }
      return true;
     }

   bool AccountMatchesPolicy(const STR1_RiskPolicy &policy)
     {
      return AccountInfoString(ACCOUNT_COMPANY)==policy.expected_company &&
             AccountInfoString(ACCOUNT_SERVER)==policy.expected_server &&
             AccountInfoString(ACCOUNT_CURRENCY)==policy.expected_account_currency &&
             AccountInfoInteger(ACCOUNT_LOGIN)==policy.expected_account_login &&
             AccountInfoInteger(ACCOUNT_TRADE_MODE)==policy.expected_account_mode;
     }

   bool IsValidIntent(const STR1_TradeIntent &intent,string &reason)
     {
      reason="";
      datetime now=TimeTradeServer();
      if(!STR1_IsSafeToken(intent.intent_id,6,48) ||
         !STR1_IsSafeToken(intent.strategy_id,3,32) ||
         !STR1_IsSafeToken(intent.strategy_version,1,24) ||
         !STR1_IsSafeToken(intent.symbol,3,32) ||
         !SupportedSymbol(intent.symbol) ||
         intent.magic_number==0 ||
         (intent.side!=STR1_SIDE_BUY && intent.side!=STR1_SIDE_SELL) ||
         intent.requested_volume<=0.0 ||
         !MathIsValidNumber(intent.requested_volume) ||
         !MathIsValidNumber(intent.reference_bid) ||
         !MathIsValidNumber(intent.reference_ask) ||
         intent.reference_bid<=0.0 || intent.reference_ask<=0.0 ||
         intent.reference_ask<intent.reference_bid ||
         intent.source_quote_time_msc<=0 ||
         !MathIsValidNumber(intent.stop_loss_price) || intent.stop_loss_price<=0.0 ||
         !MathIsValidNumber(intent.max_risk_account_currency) ||
         intent.max_risk_account_currency<=0.0 ||
         !MathIsValidNumber(intent.take_profit_price) || intent.take_profit_price<0.0 ||
         intent.max_spread_points<=0 ||
         intent.max_quote_age_seconds<1 ||
         intent.created_at<=0 || intent.expires_at<=now || intent.expires_at<=intent.created_at)
        {
         reason="INTENT_FIELDS_MISSING_INVALID_OR_EXPIRED";
         return false;
        }
      return true;
     }

   // Risk-based sizing (policy.size_volume_to_risk). Called only inside the locked
   // EvaluateAndReserve transaction with that transaction's exact remaining budgets,
   // so sizing and admission are one atomic step (no size-then-deny retry). The
   // result is floored to the broker volume step: it never exceeds any budget, and a
   // budget that cannot fund the broker minimum lot denies the entry (never rounds up).
   bool SizeVolumeToRisk(const ENUM_ORDER_TYPE order_type,const STR1_TradeIntent &intent,
                         const STR1_RiskPolicy &policy,const double entry,
                         const double available_risk,const double available_margin,
                         const double volume_min,const double volume_max,const double volume_step,
                         double &volume,ENUM_STR1_RISK_REASON &code,string &reason)
     {
      volume=0.0;
      reason="";
      double risk_per_lot=0.0;
      string calc_reason="";
      if(!CalculateStopRisk(order_type,intent.symbol,1.0,entry,intent.stop_loss_price,
                            risk_per_lot,calc_reason) || risk_per_lot<=0.0)
        {
         code=STR1_RISK_BROKER_CALCULATION_FAILED;
         reason="SIZING_STOP_RISK_PER_LOT_CALCULATION_FAILED "+calc_reason;
         return false;
        }
      double cost_per_lot=policy.commission_reserve_per_lot+policy.swap_reserve_per_lot+
                          policy.slippage_reserve_per_lot+policy.other_fee_reserve_per_lot;
      double margin_per_lot=0.0;
      if(!OrderCalcMargin(order_type,intent.symbol,1.0,entry,margin_per_lot) ||
         !MathIsValidNumber(margin_per_lot) || margin_per_lot<=0.0)
        {
         code=STR1_RISK_BROKER_CALCULATION_FAILED;
         reason="SIZING_MARGIN_PER_LOT_CALCULATION_FAILED";
         return false;
        }
      double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(!MathIsValidNumber(free_margin) || free_margin<0.0)
         free_margin=0.0;
      double budget=MathMin(available_risk,policy.max_trade_risk_currency);
      double lots_by_risk=budget/(risk_per_lot+cost_per_lot);
      double lots_by_margin=MathMin(available_margin,free_margin)/margin_per_lot;
      double cap=MathMin(lots_by_risk,lots_by_margin);
      cap=MathMin(cap,MathMin(policy.max_order_volume_lots,intent.requested_volume));
      cap=MathMin(cap,volume_max);
      if(!MathIsValidNumber(cap) || cap<volume_min-0.00000001)
        {
         code=(lots_by_margin<lots_by_risk ? STR1_RISK_MARGIN_LIMIT : STR1_RISK_TRADE_RISK_LIMIT);
         reason=StringFormat("SIZED_VOLUME_BELOW_BROKER_MINIMUM lots_by_risk=%.4f lots_by_margin=%.4f broker_min=%.4f",
                             lots_by_risk,lots_by_margin,volume_min);
         return false;
        }
      double steps=MathFloor((cap-volume_min)/volume_step+0.0000001);
      volume=NormalizeDouble(volume_min+steps*volume_step,8);
      if(volume>cap+0.00000001)
         volume=NormalizeDouble(volume-volume_step,8);
      if(volume<volume_min-0.00000001)
        {
         code=STR1_RISK_TRADE_RISK_LIMIT;
         reason="SIZED_VOLUME_BELOW_BROKER_MINIMUM_AFTER_STEP_ROUNDING";
         return false;
        }
      return true;
     }

   bool CalculateStopRisk(const ENUM_ORDER_TYPE order_type,const string symbol,
                          const double volume,const double entry,const double stop,
                          double &risk,string &reason)
     {
      reason="";
      risk=0.0;
      double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
      if(!MathIsValidNumber(point) || !MathIsValidNumber(volume) ||
         !MathIsValidNumber(entry) || !MathIsValidNumber(stop) ||
         point<=0.0 || volume<=0.0 || entry<=0.0 || stop<=0.0)
        {
         reason="STOP_RISK_INPUT_INVALID";
         return false;
        }
      if(order_type==ORDER_TYPE_BUY && stop>=entry)
        {
         reason="BUY_STOP_MUST_BE_BELOW_ENTRY";
         return false;
        }
      if(order_type==ORDER_TYPE_SELL && stop<=entry)
        {
         reason="SELL_STOP_MUST_BE_ABOVE_ENTRY";
         return false;
        }
      double pnl=0.0;
      if(!OrderCalcProfit(order_type,symbol,volume,entry,stop,pnl) ||
         !MathIsValidNumber(pnl) || pnl>=0.0)
        {
         reason="ORDER_CALC_PROFIT_FAILED_OR_STOP_NOT_LOSSING";
         return false;
        }
      risk=MathAbs(pnl);
      return true;
     }

   bool CalculateExistingStopRisk(const ENUM_ORDER_TYPE order_type,const string symbol,
                                   const double volume,const double entry,const double stop,
                                   double &risk,string &reason)
     {
      reason="";
      risk=0.0;
      double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
      if(!MathIsValidNumber(point) || !MathIsValidNumber(volume) ||
         !MathIsValidNumber(entry) || !MathIsValidNumber(stop) ||
         point<=0.0 || volume<=0.0 || entry<=0.0 || stop<=0.0)
        {
         reason="EXISTING_STOP_RISK_INPUT_INVALID";
         return false;
        }
      if(order_type!=ORDER_TYPE_BUY && order_type!=ORDER_TYPE_SELL)
        {
         reason="EXISTING_POSITION_TYPE_INVALID";
         return false;
        }

      double pnl=0.0;
      if(!OrderCalcProfit(order_type,symbol,volume,entry,stop,pnl) ||
         !MathIsValidNumber(pnl))
        {
         reason="EXISTING_ORDER_CALC_PROFIT_FAILED";
         return false;
        }
      risk=MathMax(0.0,-pnl);
      return true;
     }

   int FindMatchingActive(STR1_Reservation &rows[],const string symbol,const ulong magic)
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].state!=STR1_RESERVATION_RELEASED &&
            rows[i].symbol==symbol && rows[i].magic_number==magic)
            return i;
      return -1;
     }

   // D14: risk of a resting stop order at its own order price, including the
   // policy cost reserves, must fit the reservation that admitted it.
   bool PendingStopRiskFits(const STR1_Reservation &row,const STR1_RiskPolicy &policy,
                            const ENUM_ORDER_TYPE type,const double price,
                            const double stop,const double volume,string &reason)
     {
      reason="";
      if(type!=ORDER_TYPE_BUY_STOP && type!=ORDER_TYPE_SELL_STOP)
        { reason="PENDING_ORDER_IS_NOT_A_STOP_ORDER"; return false; }
      if(!MathIsValidNumber(price) || !MathIsValidNumber(stop) || !MathIsValidNumber(volume) ||
         price<=0.0 || stop<=0.0 || volume<=0.0)
        { reason="PENDING_ORDER_PRICE_STOP_OR_VOLUME_INVALID"; return false; }
      if(volume>row.approved_volume+0.00000001)
        { reason="PENDING_ORDER_VOLUME_EXCEEDS_RESERVATION"; return false; }
      ENUM_ORDER_TYPE side=(type==ORDER_TYPE_BUY_STOP?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
      double risk=0.0;
      string calc_reason="";
      if(!CalculateStopRisk(side,row.symbol,volume,price,stop,risk,calc_reason))
        { reason="PENDING_ORDER_STOP_RISK_UNCOMPUTABLE_"+calc_reason; return false; }
      double costs=(policy.commission_reserve_per_lot+policy.swap_reserve_per_lot+
                    policy.slippage_reserve_per_lot+policy.other_fee_reserve_per_lot)*volume;
      if(risk+costs>row.risk_currency+0.01 || risk+costs>policy.max_trade_risk_currency+0.01)
        { reason="PENDING_ORDER_RISK_EXCEEDS_RESERVATION"; return false; }
      return true;
     }

   bool HasLivePositionFor(const string symbol,const ulong magic,bool &found,string &reason)
     {
      found=false;
      reason="";
      for(int p=0;p<PositionsTotal();p++)
        {
         if(PositionGetTicket(p)==0) { reason="POSITION_ENUMERATION_FAILED"; return false; }
         if(PositionGetString(POSITION_SYMBOL)==symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==magic)
            found=true;
        }
      return true;
     }

   // D14: a currently SELECTED instance order is acceptable exposure only when
   // it is a protected stop order owned by exactly one SUBMITTED/UNKNOWN
   // reservation (same symbol and magic, no position yet) whose risk it fits.
   // The reservation itself carries the risk, margin and position count.
   bool SelectedOrderIsCoveredRestingStop(STR1_Reservation &rows[],const STR1_RiskPolicy &policy,
                                          string &reason)
     {
      reason="";
      string symbol=OrderGetString(ORDER_SYMBOL);
      ulong magic=(ulong)OrderGetInteger(ORDER_MAGIC);
      ENUM_ORDER_TYPE type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      double price=OrderGetDouble(ORDER_PRICE_OPEN);
      double stop=OrderGetDouble(ORDER_SL);
      double volume=OrderGetDouble(ORDER_VOLUME_CURRENT);
      int index=-1;
      for(int i=0;i<ArraySize(rows);i++)
        {
         if(rows[i].state==STR1_RESERVATION_RELEASED ||
            rows[i].symbol!=symbol || rows[i].magic_number!=magic)
            continue;
         if(index>=0) { reason="MULTIPLE_RESERVATIONS_FOR_RESTING_ORDER"; return false; }
         index=i;
        }
      if(index<0) { reason="RESTING_ORDER_HAS_NO_RESERVATION"; return false; }
      if((rows[index].state!=STR1_RESERVATION_SUBMITTED &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN) ||
         rows[index].position_identifier!=0)
        { reason="RESTING_ORDER_RESERVATION_STATE_INVALID"; return false; }
      if(rows[index].risk_policy_fingerprint!=PolicyFingerprint(policy))
        { reason="RESTING_ORDER_POLICY_CHANGED"; return false; }
      bool live=false;
      if(!HasLivePositionFor(symbol,magic,live,reason)) return false;
      if(live) { reason="RESTING_ORDER_WITH_LIVE_POSITION_PARTIAL_FILL"; return false; }
      return PendingStopRiskFits(rows[index],policy,type,price,stop,volume,reason);
     }

   bool MeasureAccountExposure(STR1_Reservation &rows[],const STR1_RiskPolicy &policy,
                               const int max_quote_age_seconds,
                               const string proposed_symbol,const string proposed_strategy,
                               double &total_risk,double &symbol_risk,
                               double &strategy_risk,double &margin_used,
                               int &open_position_count,string &reason)
     {
      reason="";
      total_risk=0.0;
      symbol_risk=0.0;
      strategy_risk=0.0;
      // Risk and position counts are this chart's own. Actual account free
      // margin is verified separately at order admission.
      margin_used=0.0;
      open_position_count=0;

      bool matched[];
      if(ArrayResize(matched,ArraySize(rows))!=ArraySize(rows))
        {
         reason="EXPOSURE_MATCH_ARRAY_ALLOCATION_FAILED";
         return false;
        }
      ArrayInitialize(matched,false);

      // Ignore another chart's orders. Only this instance's orders block
      // this instance's entries.
      for(int o=0;o<OrdersTotal();o++)
        {
         ulong order_ticket=OrderGetTicket(o);
         if(order_ticket==0)
           {
            reason="INSTANCE_PENDING_ORDER_ENUMERATION_FAILED";
            return false;
           }
         if(IsPolicyMagic(policy,(ulong)OrderGetInteger(ORDER_MAGIC)))
           {
            // D14: a covered resting stop is counted through its reservation
            // (below). Any other instance order still blocks new entries.
            string cover_reason="";
            if(!SelectedOrderIsCoveredRestingStop(rows,policy,cover_reason))
              {
               reason="INSTANCE_PENDING_ORDER_PRESENT_REQUIRES_RECONCILIATION "+cover_reason;
               return false;
              }
           }
        }

      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0)
           {
            reason="EXISTING_POSITION_TICKET_READ_FAILED";
            return false;
           }
         string symbol=PositionGetString(POSITION_SYMBOL);
         ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
         if(!IsPolicyMagic(policy,magic))
            continue;
         ENUM_POSITION_TYPE pos_type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         double volume=PositionGetDouble(POSITION_VOLUME);
         double entry=PositionGetDouble(POSITION_PRICE_OPEN);
         double stop=PositionGetDouble(POSITION_SL);
         if(stop<=0.0)
           {
            reason="UNPROTECTED_EXISTING_POSITION_"+symbol;
            return false;
           }
         ENUM_ORDER_TYPE order_type=(pos_type==POSITION_TYPE_BUY?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
         double actual_risk=0.0;
         string calc_reason="";
         if(!CalculateExistingStopRisk(order_type,symbol,volume,entry,stop,actual_risk,calc_reason))
           {
            reason="EXISTING_POSITION_RISK_UNCOMPUTABLE_"+symbol+"_"+calc_reason;
            return false;
           }
         // Keep current adverse floating loss in the risk estimate when it
         // exceeds the original entry-to-stop calculation (e.g. after a gap).
         MqlTick exposure_tick;
         if(!SymbolInfoTick(symbol,exposure_tick) ||
            !MathIsValidNumber(exposure_tick.bid) ||
            !MathIsValidNumber(exposure_tick.ask) ||
            exposure_tick.bid<=0.0 || exposure_tick.ask<=0.0 ||
            exposure_tick.ask<exposure_tick.bid || exposure_tick.time<=0)
           {
            reason="EXISTING_POSITION_CURRENT_QUOTE_INVALID_"+symbol;
            return false;
           }
         // Use the broker-sourced quote clock, not the client-PC estimate.
         long exposure_age=(long)TimeCurrent()-(long)exposure_tick.time;
         if(exposure_age< -1 || exposure_age>max_quote_age_seconds)
           {
            reason="EXISTING_POSITION_QUOTE_STALE_"+symbol;
            return false;
           }
         double mark=(pos_type==POSITION_TYPE_BUY?exposure_tick.bid:exposure_tick.ask);
         double margin_price=(pos_type==POSITION_TYPE_BUY?exposure_tick.ask:exposure_tick.bid);
         double position_margin=0.0;
         if(!OrderCalcMargin(order_type,symbol,volume,margin_price,position_margin) ||
            !MathIsValidNumber(position_margin) || position_margin<0.0)
           {
            reason="EXISTING_POSITION_MARGIN_CALC_FAILED_"+symbol;
            return false;
           }
         double floating_pnl=0.0;
         if(!OrderCalcProfit(order_type,symbol,volume,entry,mark,floating_pnl) ||
            !MathIsValidNumber(floating_pnl))
           {
            reason="EXISTING_POSITION_FLOATING_PNL_CALC_FAILED_"+symbol;
            return false;
           }
         actual_risk=MathMax(actual_risk,MathMax(0.0,-floating_pnl));
         actual_risk+=(policy.commission_reserve_per_lot+
                       policy.swap_reserve_per_lot+
                       policy.slippage_reserve_per_lot+
                       policy.other_fee_reserve_per_lot)*volume;

         int reservation_index=FindMatchingActive(rows,symbol,magic);
         if(reservation_index>=0)
           {
            matched[reservation_index]=true;
            double reserved=rows[reservation_index].risk_currency;
            double delta=MathMax(0.0,actual_risk-reserved);
            total_risk+=reserved+delta;
            if(symbol==proposed_symbol) symbol_risk+=reserved+delta;
            if(rows[reservation_index].strategy_id==proposed_strategy)
               strategy_risk+=reserved+delta;
            margin_used+=MathMax(rows[reservation_index].margin_currency,position_margin);
            open_position_count++;
           }
         else
           {
            total_risk+=actual_risk;
            if(symbol==proposed_symbol) symbol_risk+=actual_risk;
            if(proposed_strategy!="" &&
               StrategyIdForMagic(policy,magic)==proposed_strategy)
               strategy_risk+=actual_risk;
            margin_used+=position_margin;
            open_position_count++;
           }
        }

      for(int r=0;r<ArraySize(rows);r++)
        {
         if(rows[r].state==STR1_RESERVATION_RELEASED || matched[r])
            continue;
         total_risk+=rows[r].risk_currency;
         if(rows[r].symbol==proposed_symbol)
            symbol_risk+=rows[r].risk_currency;
         if(rows[r].strategy_id==proposed_strategy)
            strategy_risk+=rows[r].risk_currency;
         margin_used+=rows[r].margin_currency;
         open_position_count++;
        }

      return true;
     }

   bool ReadInstanceLossBaseline(double &baseline_equity,datetime &baseline_time,
                                  string &reason)
     {
      baseline_equity=0.0;
      baseline_time=0;
      reason="";
      if(!m_is_instance_scoped || m_baseline_path=="")
        {
         reason="INSTANCE_LOSS_BASELINE_REQUIRES_CHART_SCOPE";
         return false;
        }
      ResetLastError();
      int handle=FileOpen(m_baseline_path,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE)
        {
         reason="INSTANCE_LOSS_BASELINE_READ_FAILED error="+(string)GetLastError();
         return false;
        }
      string line=FileReadString(handle);
      bool extra=!FileIsEnding(handle);
      if(extra) FileReadString(handle);
      FileClose(handle);
      if(extra || line=="")
        {
         reason="INSTANCE_LOSS_BASELINE_HAS_EXTRA_OR_MISSING_RECORDS";
         return false;
        }
      string fields[];
      ushort separator=(ushort)StringGetCharacter("|",0);
      if(StringSplit(line,separator,fields)!=3 || fields[0]!="TSLOSSBASE1")
        {
         reason="INSTANCE_LOSS_BASELINE_SCHEMA_INVALID";
         return false;
        }
      baseline_equity=StringToDouble(fields[1]);
      long encoded_time=StringToInteger(fields[2]);
      baseline_time=(datetime)encoded_time;
      if(!MathIsValidNumber(baseline_equity) || baseline_equity<=0.0 ||
         encoded_time<=0 ||
         fields[2]!=StringFormat("%I64d",encoded_time))
        {
         reason="INSTANCE_LOSS_BASELINE_VALUES_INVALID";
         return false;
        }
      return true;
     }

   bool CalculateInstanceNetPnlSince(const STR1_RiskPolicy &policy,
                                     const datetime baseline_time,
                                     double &net_pnl,string &reason)
     {
      net_pnl=0.0;
      reason="";
      datetime now=TimeTradeServer();
      if(now<=0 || baseline_time<=0 || baseline_time>now)
        {
         reason="INSTANCE_LIFETIME_PNL_TIME_RANGE_INVALID";
         return false;
        }
      ResetLastError();
      if(!HistorySelect(baseline_time,now+86400))
        {
         reason="INSTANCE_LIFETIME_DEAL_HISTORY_UNAVAILABLE error="+(string)GetLastError();
         return false;
        }
      ulong owned_positions[];
      int total=HistoryDealsTotal();
      for(int i=0;i<total;i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="INSTANCE_LIFETIME_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         long deal_time=(long)HistoryDealGetInteger(deal,DEAL_TIME);
         if(deal_time<(long)baseline_time)
            continue;
         ulong magic=(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC);
         ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         ENUM_DEAL_ENTRY deal_entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
         if(IsPolicyMagic(policy,magic) &&
            (deal_type==DEAL_TYPE_BUY || deal_type==DEAL_TYPE_SELL) &&
            (deal_entry==DEAL_ENTRY_IN || deal_entry==DEAL_ENTRY_INOUT) &&
            position_id>0 && !ContainsPositionIdentifier(owned_positions,position_id))
           {
            int n=ArraySize(owned_positions);
            if(ArrayResize(owned_positions,n+1)!=n+1)
              {
               reason="INSTANCE_LIFETIME_POSITION_INDEX_ALLOCATION_FAILED";
               return false;
              }
            owned_positions[n]=position_id;
           }
        }

      double realised=0.0;
      for(int i=0;i<total;i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="INSTANCE_LIFETIME_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         if(!ContainsPositionIdentifier(owned_positions,position_id))
            continue;
         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         if(deal_type==DEAL_TYPE_CORRECTION ||
            deal_type==DEAL_TYPE_BUY_CANCELED ||
            deal_type==DEAL_TYPE_SELL_CANCELED)
           {
            reason="INSTANCE_LIFETIME_HISTORY_CORRECTION_REQUIRES_REVIEW";
            return false;
           }
         double profit=HistoryDealGetDouble(deal,DEAL_PROFIT);
         double commission=HistoryDealGetDouble(deal,DEAL_COMMISSION);
         double swap=HistoryDealGetDouble(deal,DEAL_SWAP);
         double fee=HistoryDealGetDouble(deal,DEAL_FEE);
         if(!MathIsValidNumber(profit) || !MathIsValidNumber(commission) ||
            !MathIsValidNumber(swap) || !MathIsValidNumber(fee))
           {
            reason="INSTANCE_LIFETIME_HISTORY_PNL_INVALID";
            return false;
           }
         realised+=profit+commission+swap+fee;
        }

      double floating=0.0;
      for(int p=0;p<PositionsTotal();p++)
        {
         ulong ticket=PositionGetTicket(p);
         if(ticket==0)
           {
            reason="INSTANCE_LIFETIME_POSITION_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
         if(!IsPolicyMagic(policy,magic))
            continue;
         ulong position_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if(!ContainsPositionIdentifier(owned_positions,position_id))
           {
            reason="INSTANCE_POSITION_MISSING_FROM_LIFETIME_HISTORY";
            return false;
           }
         long open_time=(long)PositionGetInteger(POSITION_TIME);
         if(open_time<(long)baseline_time)
           {
            reason="INSTANCE_POSITION_PREDATES_LOSS_BASELINE";
            return false;
           }
         double profit=PositionGetDouble(POSITION_PROFIT);
         double swap=PositionGetDouble(POSITION_SWAP);
         if(!MathIsValidNumber(profit) || !MathIsValidNumber(swap))
           {
            reason="INSTANCE_LIFETIME_FLOATING_PNL_INVALID";
            return false;
           }
         floating+=profit+swap;
        }
      net_pnl=realised+floating;
      if(!MathIsValidNumber(net_pnl))
        {
         reason="INSTANCE_LIFETIME_NET_PNL_NONFINITE";
         return false;
        }
      return true;
     }

   bool CheckOverallLossStopWhileLocked(const STR1_RiskPolicy &policy,
                                        const int ledger_handle,
                                        double &net_pnl,string &reason)
     {
      net_pnl=0.0;
      reason="";
      if(!m_is_instance_scoped)
         return true;
      double baseline_equity=0.0;
      datetime baseline_time=0;
      if(!ReadInstanceLossBaseline(baseline_equity,baseline_time,reason) ||
         MathAbs(baseline_equity-policy.reference_equity)>0.0000001)
        {
         if(reason=="") reason="INSTANCE_LOSS_BASELINE_EQUITY_MISMATCH";
         return false;
        }
      if(!CalculateInstanceNetPnlSince(policy,baseline_time,net_pnl,reason))
         return false;
      if(net_pnl<=-policy.max_overall_loss_currency)
        {
         string halt_error="";
         bool persisted=PersistAccountHalt(ledger_handle,"OVERALL_LOSS_LIMIT_REACHED",halt_error);
         reason="OVERALL_LOSS_LIMIT_REACHED net="+DoubleToString(net_pnl,2)+
                " limit=-"+DoubleToString(policy.max_overall_loss_currency,2)+
                " persisted="+(persisted?"YES":"NO")+" "+halt_error;
         return false;
        }
      return true;
     }

   bool CalculateDailyNetPnl(const STR1_RiskPolicy &policy,
                              double &daily_net,string &reason)
     {
      reason="";
      daily_net=0.0;
      // Daily PnL boundaries use broker-sourced time, not the client-PC estimate.
      datetime now=TimeCurrent();
      if(now<=0)
        {
         reason="TRADE_SERVER_TIME_UNAVAILABLE";
         return false;
        }
      MqlDateTime day;
      if(!TimeToStruct(now,day))
        {
         reason="BROKER_DAY_CONVERSION_FAILED";
         return false;
        }
      day.hour=0; day.min=0; day.sec=0;
      datetime day_start=StructToTime(day);
      ResetLastError();
      // Select all available history so a close today can be attributed to a
      // chart-owned position opened before today's broker-server midnight.
      // Use a future upper bound so a just-closed losing deal is not omitted
      // while the terminal is still receiving its final deal/quote updates.
      if(!HistorySelect(0,now+86400))
        {
         reason="INSTANCE_DAILY_DEAL_HISTORY_UNAVAILABLE error="+(string)GetLastError();
         return false;
        }

      ulong owned_positions[];
      int total=HistoryDealsTotal();
      for(int i=0;i<total;i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="INSTANCE_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         ulong magic=(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC);
         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         if(IsPolicyMagic(policy,magic) &&
            (deal_type==DEAL_TYPE_BUY || deal_type==DEAL_TYPE_SELL) &&
            position_id>0 && !ContainsPositionIdentifier(owned_positions,position_id))
           {
            int n=ArraySize(owned_positions);
            if(ArrayResize(owned_positions,n+1)!=n+1)
              {
               reason="INSTANCE_POSITION_HISTORY_INDEX_ALLOCATION_FAILED";
               return false;
              }
            owned_positions[n]=position_id;
           }
        }

      double realised=0.0;
      for(int i=0;i<total;i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="INSTANCE_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         long deal_time=(long)HistoryDealGetInteger(deal,DEAL_TIME);
         if(deal_time<(long)day_start)
            continue;
         ulong magic=(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC);
         ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         // Manual/mobile/web exits can carry a non-EA magic. Count them only
         // when their stable position identifier belongs to this instance.
         if(!IsPolicyMagic(policy,magic) &&
            !ContainsPositionIdentifier(owned_positions,position_id))
            continue;

         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         switch(deal_type)
           {
            case DEAL_TYPE_BUY:
            case DEAL_TYPE_SELL:
            case DEAL_TYPE_COMMISSION:
            case DEAL_TYPE_COMMISSION_DAILY:
            case DEAL_TYPE_COMMISSION_MONTHLY:
            case DEAL_TYPE_COMMISSION_AGENT_DAILY:
            case DEAL_TYPE_COMMISSION_AGENT_MONTHLY:
            case DEAL_TYPE_CHARGE:
            case DEAL_TYPE_INTEREST:
            case DEAL_TAX:
               realised+=HistoryDealGetDouble(deal,DEAL_PROFIT);
               realised+=HistoryDealGetDouble(deal,DEAL_COMMISSION);
               realised+=HistoryDealGetDouble(deal,DEAL_SWAP);
               realised+=HistoryDealGetDouble(deal,DEAL_FEE);
               break;

            case DEAL_TYPE_BALANCE:
            case DEAL_TYPE_CREDIT:
            case DEAL_TYPE_BONUS:
            case DEAL_DIVIDEND:
            case DEAL_DIVIDEND_FRANKED:
               break;

            case DEAL_TYPE_CORRECTION:
            case DEAL_TYPE_BUY_CANCELED:
            case DEAL_TYPE_SELL_CANCELED:
               reason="INSTANCE_DAILY_HISTORY_CORRECTION_OR_CANCELED_TRADE_REQUIRES_RECONCILIATION";
               return false;

            default:
               reason="INSTANCE_DAILY_HISTORY_UNSUPPORTED_DEAL_TYPE_"+(string)deal_type;
               return false;
           }
        }

      // Count negative floating PnL from this instance's positions only.
      // Floating gains do not offset realised losses in the same daily period.
      double floating_losses=0.0;
      for(int p=0;p<PositionsTotal();p++)
        {
         ulong position_ticket=PositionGetTicket(p);
         if(position_ticket==0)
           {
            reason="INSTANCE_DAILY_FLOATING_POSITION_ENUMERATION_FAILED";
            return false;
           }
         if(!IsPolicyMagic(policy,(ulong)PositionGetInteger(POSITION_MAGIC)))
            continue;
         double position_profit=PositionGetDouble(POSITION_PROFIT);
         double position_swap=PositionGetDouble(POSITION_SWAP);
         double position_net=position_profit+position_swap;
         if(!MathIsValidNumber(position_profit) ||
            !MathIsValidNumber(position_swap) ||
            !MathIsValidNumber(position_net))
           {
            reason="INSTANCE_DAILY_FLOATING_POSITION_PNL_INVALID";
            return false;
           }
         floating_losses+=MathMin(0.0,position_net);
        }

      daily_net=realised+floating_losses;
      if(!MathIsValidNumber(daily_net))
        {
         reason="INSTANCE_DAILY_NET_PNL_NONFINITE";
         return false;
        }
      return true;
     }

   bool FindRowsAndCheckDuplicate(STR1_Reservation &rows[],const STR1_TradeIntent &intent,
                                  string &reason)
     {
      reason="";
      if(FindReservation(rows,intent.intent_id)>=0)
        {
         reason="INTENT_ID_ALREADY_SEEN_NEVER_REUSE";
         return false;
        }
      if(FindActiveMagicSymbol(rows,intent.symbol,intent.magic_number)>=0)
        {
         reason="ACTIVE_MAGIC_SYMBOL_ALREADY_RESERVED";
         return false;
        }
      if(FindActiveStrategySymbolReservation(rows,intent.symbol,intent.strategy_id)>=0)
        {
         reason="ACTIVE_SYMBOL_ALREADY_RESERVED";
         return false;
        }
      return true;
     }

   bool AppendStateEvent(const string action,const string intent_id,const ulong position_id,
                         string &reason,const bool allow_closing_restore=false)
     {
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 || rows[index].state==STR1_RESERVATION_RELEASED)
        {
         reason="ACTIVE_RESERVATION_NOT_FOUND";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      if(action=="SUBMITTED" && KillSwitchExists())
        {
         reason="ACCOUNT_KILL_SWITCH_ACTIVE_BEFORE_SUBMISSION";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(action=="SUBMITTED" && rows[index].state!=STR1_RESERVATION_RESERVED)
        {
         reason="INVALID_RESERVATION_TRANSITION_TO_SUBMITTED";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(action=="UNKNOWN" &&
         rows[index].state!=STR1_RESERVATION_SUBMITTED &&
         rows[index].state!=STR1_RESERVATION_UNKNOWN &&
         rows[index].state!=STR1_RESERVATION_VISIBLE &&
         rows[index].state!=STR1_RESERVATION_CLOSING)
        {
         reason="INVALID_RESERVATION_TRANSITION_TO_UNKNOWN";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(action=="VISIBLE" &&
         rows[index].state!=STR1_RESERVATION_SUBMITTED &&
         rows[index].state!=STR1_RESERVATION_UNKNOWN &&
         !(allow_closing_restore && rows[index].state==STR1_RESERVATION_CLOSING))
        {
         reason="INVALID_RESERVATION_TRANSITION_TO_VISIBLE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(action=="CLOSING")
        {
         if((rows[index].state!=STR1_RESERVATION_VISIBLE &&
             rows[index].state!=STR1_RESERVATION_UNKNOWN) ||
            row.position_identifier==0)
           {
            reason="CLOSE_ADMISSION_REQUIRES_RECONCILED_POSITION_AND_NO_CLOSE_IN_FLIGHT";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         bool position_found=false;
         for(int p=0;p<PositionsTotal();p++)
           {
            ulong ticket=PositionGetTicket(p);
            if(ticket==0)
              {
               reason="CLOSE_ADMISSION_POSITION_ENUMERATION_FAILED";
               EndTransaction(lock_handle,ledger_handle);
               return false;
              }
            if(PositionGetString(POSITION_SYMBOL)==row.symbol &&
               (ulong)PositionGetInteger(POSITION_MAGIC)==row.magic_number &&
               (ulong)PositionGetInteger(POSITION_IDENTIFIER)==row.position_identifier)
               position_found=true;
           }
         if(!position_found)
           {
            reason="CLOSE_ADMISSION_POSITION_NOT_VISIBLE_OR_NOT_OWNED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      ulong persisted_position_id=(position_id>0?position_id:row.position_identifier);
      if(action=="VISIBLE")
        {
         if(persisted_position_id==0 ||
            (row.position_identifier>0 && row.position_identifier!=persisted_position_id))
           {
            reason="POSITION_IDENTIFIER_REQUIRED_OR_CHANGED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         bool found=false;
         for(int i=0;i<PositionsTotal();i++)
           {
            ulong ticket=PositionGetTicket(i);
            if(ticket==0)
              {
               reason="VISIBLE_POSITION_ENUMERATION_FAILED";
               EndTransaction(lock_handle,ledger_handle);
               return false;
              }
            if(PositionGetString(POSITION_SYMBOL)==row.symbol &&
               (ulong)PositionGetInteger(POSITION_MAGIC)==row.magic_number &&
               (ulong)PositionGetInteger(POSITION_IDENTIFIER)==persisted_position_id)
               found=true;
           }
         if(!found)
           {
            reason="BROKER_VISIBLE_OWNED_POSITION_NOT_FOUND";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         for(int j=0;j<OrdersTotal();j++)
           {
            ulong order_ticket=OrderGetTicket(j);
            if(order_ticket==0)
              {
               reason="VISIBLE_POSITION_ORDER_ENUMERATION_FAILED";
               EndTransaction(lock_handle,ledger_handle);
               return false;
              }
            if(OrderGetString(ORDER_SYMBOL)==row.symbol &&
               (ulong)OrderGetInteger(ORDER_MAGIC)==row.magic_number)
              {
               reason="VISIBLE_POSITION_MATCHING_ORDER_STILL_EXISTS";
               EndTransaction(lock_handle,ledger_handle);
               return false;
              }
           }
        }
      if(!AppendEvent(ledger_handle,action,row,persisted_position_id,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool IsDefinitiveRejectionRetcode(const uint retcode)
     {
      // Whitelist only server outcomes documented as a request/order rejection.
      // Any unknown code is treated as ambiguous and retains the reservation.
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

   bool HasActiveReservations(STR1_Reservation &rows[])
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].state!=STR1_RESERVATION_RELEASED)
            return true;
      return false;
     }

   bool ReadAccountPolicyBinding(string &fingerprint,string &policy_id,
                                 double &reference_equity,bool &legacy,string &reason)
     {
      fingerprint="";
      policy_id="";
      reference_equity=0.0;
      legacy=false;
      reason="";
      ResetLastError();
      int handle=FileOpen(m_policy_path,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE)
        {
         reason="ACCOUNT_POLICY_BINDING_READ_FAILED error="+(string)GetLastError();
         return false;
        }
      string line=FileReadString(handle);
      bool has_extra=!FileIsEnding(handle);
      if(has_extra)
        {
         string extra=FileReadString(handle);
         reason="ACCOUNT_POLICY_BINDING_HAS_EXTRA_RECORDS";
         FileClose(handle);
         return false;
        }
      FileClose(handle);
      string fields[];
      ushort separator=(ushort)StringGetCharacter("|",0);
      int count=StringSplit(line,separator,fields);

      // STR1POLICY1 stored only a fingerprint. Rebind it once while flat.
      if(count==3 && fields[0]=="STR1POLICY1" &&
         STR1_IsSafeToken(fields[1],1,24) &&
         STR1_IsSafeToken(fields[2],3,32))
        {
         fingerprint=fields[1];
         policy_id=fields[2];
         legacy=true;
         return true;
        }

      if(count!=4 || fields[0]!="STR1POLICY2" ||
         !STR1_IsSafeToken(fields[1],1,24) ||
         !STR1_IsSafeToken(fields[2],3,32))
        {
         reason="ACCOUNT_POLICY_BINDING_SCHEMA_OR_CONTENT_INVALID";
         return false;
        }
      double saved_equity=StringToDouble(fields[3]);
      if(!MathIsValidNumber(saved_equity) || saved_equity<=0.0)
        {
         reason="ACCOUNT_POLICY_BINDING_REFERENCE_EQUITY_INVALID";
         return false;
        }
      fingerprint=fields[1];
      policy_id=fields[2];
      reference_equity=saved_equity;
      return true;
     }

   bool WriteAccountPolicyBinding(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      if(!MathIsValidNumber(policy.reference_equity) || policy.reference_equity<=0.0)
        {
         reason="ACCOUNT_POLICY_REFERENCE_EQUITY_INVALID";
         return false;
        }
      string line="STR1POLICY2|"+PolicyFingerprint(policy)+"|"+policy.policy_id+"|"+
                  DoubleToString(policy.reference_equity,12);
      ResetLastError();
      int handle=FileOpen(m_policy_path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE)
        {
         reason="ACCOUNT_POLICY_BINDING_WRITE_OPEN_FAILED error="+(string)GetLastError();
         return false;
        }
      ResetLastError();
      uint written=FileWriteString(handle,line+"\r\n");
      if(written==0)
        {
         reason="ACCOUNT_POLICY_BINDING_WRITE_FAILED error="+(string)GetLastError();
         FileClose(handle);
         return false;
        }
      FileFlush(handle);
      FileClose(handle);

      string saved_fingerprint="",saved_policy_id="",read_reason="";
      double saved_reference_equity=0.0;
      bool legacy=false;
      if(!ReadAccountPolicyBinding(saved_fingerprint,saved_policy_id,
                                   saved_reference_equity,legacy,read_reason) ||
         legacy ||
         saved_fingerprint!=PolicyFingerprint(policy) ||
         saved_policy_id!=policy.policy_id ||
         MathAbs(saved_reference_equity-policy.reference_equity)>0.0000001)
        {
         reason="ACCOUNT_POLICY_BINDING_READBACK_FAILED "+read_reason;
         return false;
        }
      return true;
     }

   bool ValidateAccountPolicyBinding(const STR1_RiskPolicy &policy,
                                     STR1_Reservation &rows[],
                                     const bool allow_first_bind,string &reason)
     {
      reason="";
      if(FileIsExist(m_policy_path,FILE_COMMON))
        {
         string saved_fingerprint="",saved_policy_id="";
         double saved_reference_equity=0.0;
         bool legacy=false;
         if(!ReadAccountPolicyBinding(saved_fingerprint,saved_policy_id,
                                      saved_reference_equity,legacy,reason))
            return false;
         if(legacy)
           {
            reason="LEGACY_ACCOUNT_RISK_POLICY_REQUIRES_EXPLICIT_REBIND";
            return false;
           }
         if(saved_fingerprint!=PolicyFingerprint(policy) ||
            saved_policy_id!=policy.policy_id ||
            MathAbs(saved_reference_equity-policy.reference_equity)>0.0000001)
           {
            reason="ACCOUNT_RISK_POLICY_MISMATCH_REQUIRES_EXPLICIT_REBIND";
            return false;
           }
         return true;
        }

      if(!allow_first_bind)
        {
         reason="ACCOUNT_RISK_POLICY_BINDING_MISSING";
         return false;
        }
      // First binding is permitted only on a genuinely fresh account ledger.
      // If the policy file is lost after prior use, require explicit operator
      // rebind even if today's account happens to be flat.
      bool owned_exposure=false;
      if(!InspectPolicyPositionsAndOrders(policy,owned_exposure,reason))
         return false;
      if(ArraySize(rows)>0 || owned_exposure)
        {
         reason="CANNOT_INITIAL_BIND_INSTANCE_POLICY_WITH_LEDGER_HISTORY_OR_OWNED_POSITIONS_ORDERS";
         return false;
        }
      return WriteAccountPolicyBinding(policy,reason);
     }

   bool HasMatchingPositionOrOrder(const string symbol,const ulong magic)
     {
      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0) return true; // Unknown enumeration state is treated as still exposed.
         if(PositionGetString(POSITION_SYMBOL)==symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==magic)
            return true;
        }
      for(int j=0;j<OrdersTotal();j++)
        {
         ulong ticket=OrderGetTicket(j);
         if(ticket==0) return true; // Unknown enumeration state is treated as still exposed.
         if(OrderGetString(ORDER_SYMBOL)==symbol &&
            (ulong)OrderGetInteger(ORDER_MAGIC)==magic)
            return true;
        }
      return false;
     }

   bool VerifyFlatHistory(const ulong position_id,const string symbol,const ulong magic,
                         string &reason)
     {
      reason="";
      if(position_id==0)
        {
         reason="POSITION_IDENTIFIER_REQUIRED_FOR_RELEASE";
         return false;
        }
      if(HasMatchingPositionOrOrder(symbol,magic))
        {
         reason="OWNED_POSITION_OR_ORDER_STILL_EXISTS";
         return false;
        }
      if(!HistorySelectByPosition(position_id))
        {
         reason="POSITION_HISTORY_SELECTION_FAILED";
         return false;
        }
      double entry_volume=0.0,exit_volume=0.0;
      int entries=0,exits=0;
      ENUM_DEAL_TYPE entry_type_seen=(ENUM_DEAL_TYPE)-1;
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="POSITION_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         if((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=position_id ||
            HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol)
           {
            reason="POSITION_HISTORY_ID_OR_SYMBOL_MISMATCH";
            return false;
           }
         ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
         ENUM_DEAL_REASON deal_reason=(ENUM_DEAL_REASON)HistoryDealGetInteger(deal,DEAL_REASON);
         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         ulong deal_magic=(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC);
         double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
         if(entry==DEAL_ENTRY_IN || entry==DEAL_ENTRY_INOUT)
           {
            if(entry==DEAL_ENTRY_INOUT || deal_magic!=magic)
              {
               reason="POSITION_HISTORY_ENTRY_REVERSAL_OR_MAGIC_MISMATCH";
               return false;
              }
            // Position side is reconstructed from the first entry deal;
            // subsequent entry deals must retain that same direction.
            if(deal_type!=DEAL_TYPE_BUY && deal_type!=DEAL_TYPE_SELL)
              {
               reason="POSITION_HISTORY_ENTRY_DEAL_TYPE_INVALID";
               return false;
              }
            if(entries>0 && deal_type!=entry_type_seen)
              {
               reason="POSITION_HISTORY_ENTRY_DIRECTION_CHANGED";
               return false;
              }
            entry_type_seen=deal_type;
            entry_volume+=volume;
            entries++;
           }
         else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
           {
            if(entry==DEAL_ENTRY_OUT_BY)
              {
               reason="POSITION_HISTORY_CLOSE_BY_NOT_SUPPORTED";
               return false;
              }
            bool expected_exit_type=(entry_type_seen==DEAL_TYPE_BUY?
                                     deal_type==DEAL_TYPE_SELL:
                                     deal_type==DEAL_TYPE_BUY);
            // A fully reconciled position may close through its broker-side
            // SL or TP, an EA close, a deliberate manual terminal/mobile/web
            // close, or a broker stop-out. Position ID, symbol, opposite deal
            // direction and aggregate closed volume are still verified below.
            bool expected_exit_reason=(deal_reason==DEAL_REASON_SL ||
                                       deal_reason==DEAL_REASON_TP ||
                                       deal_reason==DEAL_REASON_SO ||
                                       deal_reason==DEAL_REASON_CLIENT ||
                                       deal_reason==DEAL_REASON_MOBILE ||
                                       deal_reason==DEAL_REASON_WEB ||
                                       (deal_reason==DEAL_REASON_EXPERT && deal_magic==magic));
            if(!expected_exit_type || !expected_exit_reason)
              {
               reason="POSITION_HISTORY_EXIT_DIRECTION_REASON_OR_MAGIC_MISMATCH";
               return false;
              }
            exits+=1;
            exit_volume+=volume;
           }
        }
      if(entries<=0 || exits<=0)
        {
         reason="POSITION_HISTORY_MISSING_ENTRY_OR_EXIT";
         return false;
        }
      double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
      if(step<=0.0 || MathAbs(entry_volume-exit_volume)>step*0.5)
        {
         reason="POSITION_HISTORY_ENTRY_EXIT_VOLUME_MISMATCH";
         return false;
        }
      return true;
     }

public:
   CSTR1AccountRiskGovernor(void)
     {
      m_account_key="";
      m_instance_id="";
      m_is_instance_scoped=false;
      m_instance_magic1=0;
      m_instance_magic2=0;
      m_lock_path="";
      m_ledger_path="";
      m_kill_path="";
      m_halt_path="";
      m_policy_path="";
      m_baseline_path="";
      m_initialized=false;
      m_persistent_halt=false;
      m_pending_entry=0.0;
      m_pending_fill_reference=0.0;
      m_pending_fill_stop=0.0;
     }

   bool Init(string &reason)
     {
      // Compatibility entry point for the existing legacy account-scoped
      // E0/E1/E2 and observer consumers.
      return Init("LEGACY_SHARED",0,0,reason);
     }

   bool Init(const string instance_id,const ulong magic1,const ulong magic2,
             string &reason)
     {
      ulong none[];
      return Init(instance_id,magic1,magic2,none,reason);
     }

   // Registry entry point: the chart's two original strategy magics plus any
   // additional registered strategy magics (each unique, non-zero).
   bool Init(const string instance_id,const ulong magic1,const ulong magic2,
             const ulong &extra_magics[],string &reason)
     {
      reason="";
      int extra_n=ArraySize(extra_magics);
      if(extra_n>STR1_MAX_EXTRA_STRATEGIES ||
         (extra_n>0 && instance_id=="LEGACY_SHARED"))
        {
         reason="CHART_INSTANCE_ID_OR_MAGIC_NUMBERS_INVALID";
         return false;
        }
      for(int k=0;k<extra_n;k++)
        {
         if(extra_magics[k]==0 || extra_magics[k]==magic1 || extra_magics[k]==magic2)
           {
            reason="CHART_INSTANCE_ID_OR_MAGIC_NUMBERS_INVALID";
            return false;
           }
         for(int q=0;q<k;q++)
            if(extra_magics[q]==extra_magics[k])
              {
               reason="CHART_INSTANCE_ID_OR_MAGIC_NUMBERS_INVALID";
               return false;
              }
        }
      if(AccountInfoInteger(ACCOUNT_LOGIN)<=0 ||
         AccountInfoString(ACCOUNT_COMPANY)=="" ||
         AccountInfoString(ACCOUNT_SERVER)=="" ||
         AccountInfoString(ACCOUNT_CURRENCY)=="")
        {
         reason="ACCOUNT_IDENTITY_UNAVAILABLE";
         return false;
        }
      if(!STR1_IsSafeToken(instance_id,3,48) ||
         ((magic1==0 || magic2==0) && instance_id!="LEGACY_SHARED") ||
         (magic1>0 && magic1==magic2))
        {
         reason="CHART_INSTANCE_ID_OR_MAGIC_NUMBERS_INVALID";
         return false;
        }
      m_instance_id=instance_id;
      m_is_instance_scoped=(instance_id!="LEGACY_SHARED");
      m_instance_magic1=magic1;
      m_instance_magic2=magic2;
      ArrayResize(m_instance_extra_magics,extra_n);
      for(int k=0;k<extra_n;k++) m_instance_extra_magics[k]=extra_magics[k];
      m_account_key=(m_is_instance_scoped ? BuildInstanceKey(instance_id) : BuildAccountKey());
      string folder=(m_is_instance_scoped ?
                     "TickScalper\\ChartInstances" :
                     "TickScalper\\SharedRisk");
      // Each chart instance gets a separate lock, append-only ledger, kill
      // switch, HALT stream and policy binding in FILE_COMMON.
      m_lock_path=folder+"\\"+m_account_key+".lock";
      m_ledger_path=folder+"\\"+m_account_key+".events";
      m_kill_path=folder+"\\"+m_account_key+".kill";
      m_halt_path=folder+"\\"+m_account_key+".halt";
      m_policy_path=folder+"\\"+m_account_key+".policy";
      m_baseline_path=folder+"\\"+m_account_key+".baseline";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      bool ok=LoadLedger(ledger_handle,rows,reason);
      EndTransaction(lock_handle,ledger_handle);
      m_initialized=ok;
      return ok;
     }

   bool LoadOrCreateInstanceLossBaseline(const STR1_RiskPolicy &policy,
                                         const bool reset_baseline,
                                         const bool allow_first_create,
                                         datetime &baseline_time,string &reason)
     {
      reason="";
      baseline_time=0;
      if(!m_initialized || !m_is_instance_scoped ||
         policy.instance_id!=m_instance_id ||
         !MathIsValidNumber(policy.reference_equity) ||
         policy.reference_equity<=0.0)
        {
         reason="INSTANCE_LOSS_BASELINE_POLICY_OR_GOVERNOR_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      bool exists=FileIsExist(m_baseline_path,FILE_COMMON);
      if(!exists && !reset_baseline && !allow_first_create)
        {
         reason="INSTANCE_LOSS_BASELINE_MISSING_USE_RESET_STARTING_EQUITY";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(exists && !reset_baseline)
        {
         double saved_equity=0.0;
         if(!ReadInstanceLossBaseline(saved_equity,baseline_time,reason))
           {
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(MathAbs(saved_equity-policy.reference_equity)>0.0000001)
           {
            reason="INSTANCE_LOSS_BASELINE_EQUITY_MISMATCH_USE_RESET_STARTING_EQUITY";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         EndTransaction(lock_handle,ledger_handle);
         return true;
        }

      bool exposure=false;
      if(HasActiveReservations(rows) ||
         !InspectPolicyPositionsAndOrders(policy,exposure,reason) || exposure)
        {
         if(reason=="") reason="INSTANCE_LOSS_BASELINE_CREATE_OR_RESET_REQUIRES_NO_OWNED_POSITIONS_ORDERS_OR_RESERVATIONS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      datetime now=TimeTradeServer();
      if(now<=0)
        {
         reason="INSTANCE_LOSS_BASELINE_SERVER_TIME_UNAVAILABLE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      string line="TSLOSSBASE1|"+DoubleToString(policy.reference_equity,12)+"|"+
                  StringFormat("%I64d",(long)now);
      ResetLastError();
      int handle=FileOpen(m_baseline_path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE)
        {
         reason="INSTANCE_LOSS_BASELINE_WRITE_OPEN_FAILED error="+(string)GetLastError();
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      ResetLastError();
      uint written=FileWriteString(handle,line+"\r\n");
      FileFlush(handle);
      FileClose(handle);
      if(written==0)
        {
         reason="INSTANCE_LOSS_BASELINE_WRITE_FAILED error="+(string)GetLastError();
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double verify_equity=0.0;
      datetime verify_time=0;
      if(!ReadInstanceLossBaseline(verify_equity,verify_time,reason) ||
         MathAbs(verify_equity-policy.reference_equity)>0.0000001 ||
         verify_time!=now)
        {
         if(reason=="") reason="INSTANCE_LOSS_BASELINE_READBACK_MISMATCH";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      baseline_time=verify_time;
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool GetInstanceNetPnlSince(const STR1_RiskPolicy &policy,
                               const datetime baseline_time,
                               double &net_pnl,string &reason)
     {
      net_pnl=0.0;
      reason="";
      if(!m_initialized || !m_is_instance_scoped ||
         policy.instance_id!=m_instance_id || baseline_time<=0)
        {
         reason="INSTANCE_LIFETIME_PNL_POLICY_OR_GOVERNOR_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double baseline_equity=0.0;
      datetime saved_time=0;
      if(!ReadInstanceLossBaseline(baseline_equity,saved_time,reason) ||
         saved_time!=baseline_time ||
         MathAbs(baseline_equity-policy.reference_equity)>0.0000001)
        {
         if(reason=="") reason="INSTANCE_LIFETIME_PNL_BASELINE_BINDING_MISMATCH";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool ok=CalculateInstanceNetPnlSince(policy,baseline_time,net_pnl,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   bool CheckOverallLossStop(const STR1_RiskPolicy &policy,double &net_pnl,
                             string &reason)
     {
      net_pnl=0.0;
      reason="";
      if(!m_is_instance_scoped)
         return true;
      if(!MathIsValidNumber(policy.max_overall_loss_currency) ||
         policy.max_overall_loss_currency<=0.0)
        {
         reason="OVERALL_LOSS_LIMIT_POLICY_INVALID";
         return false;
        }
      double baseline_equity=0.0;
      datetime baseline_time=0;
      if(!ReadInstanceLossBaseline(baseline_equity,baseline_time,reason) ||
         MathAbs(baseline_equity-policy.reference_equity)>0.0000001)
        {
         if(reason=="") reason="INSTANCE_LOSS_BASELINE_EQUITY_MISMATCH";
         return false;
        }
      double net=0.0;
      if(!GetInstanceNetPnlSince(policy,baseline_time,net,reason))
         return false;
      net_pnl=net;
      if(net<=-policy.max_overall_loss_currency)
        {
         string halt_error="";
         bool halted=EnableMasterKillSwitch("OVERALL_LOSS_LIMIT_REACHED",halt_error);
         reason="OVERALL_LOSS_LIMIT_REACHED net="+DoubleToString(net,2)+
                " limit=-"+DoubleToString(policy.max_overall_loss_currency,2)+
                " persisted="+(halted?"YES":"NO")+" "+halt_error;
         return false;
        }
      return true;
     }

   bool CheckLegacySharedState(string &reason)
     {
      reason="";
      if(!m_is_instance_scoped)
         return true;

      string legacy_key=BuildAccountKey();
      string folder="TickScalper\\SharedRisk";
      string events_path=folder+"\\"+legacy_key+".events";
      string kill_path=folder+"\\"+legacy_key+".kill";
      string halt_path=folder+"\\"+legacy_key+".halt";
      if(FileIsExist(kill_path,FILE_COMMON) || FileIsExist(halt_path,FILE_COMMON))
        {
         reason="LEGACY_ACCOUNT_WIDE_HALT_REQUIRES_OPERATOR_RECONCILIATION";
         return false;
        }

      bool prior_halt=m_persistent_halt;
      if(FileIsExist(events_path,FILE_COMMON))
        {
         ResetLastError();
         int handle=FileOpen(events_path,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
         if(handle==INVALID_HANDLE)
           {
            reason="LEGACY_ACCOUNT_LEDGER_READ_FAILED error="+(string)GetLastError();
            m_persistent_halt=prior_halt;
            return false;
           }
         STR1_Reservation legacy_rows[];
         bool loaded=LoadLedger(handle,legacy_rows,reason);
         FileClose(handle);
         bool legacy_halt=m_persistent_halt;
         m_persistent_halt=prior_halt;
         if(!loaded) return false;
         if(legacy_halt)
           {
            reason="LEGACY_ACCOUNT_WIDE_HALT_REQUIRES_OPERATOR_RECONCILIATION";
            return false;
           }
         for(int i=0;i<ArraySize(legacy_rows);i++)
           {
            if(legacy_rows[i].state!=STR1_RESERVATION_RELEASED)
              {
               reason="LEGACY_ACTIVE_RESERVATION_REQUIRES_RECONCILIATION symbol="+
                      legacy_rows[i].symbol+" strategy="+legacy_rows[i].strategy_id+
                      " state="+(string)legacy_rows[i].state;
               return false;
              }
           }
        }
      else
         m_persistent_halt=prior_halt;

      // Protect existing positions created by the previous fixed-magic build.
      // New chart instances must not silently abandon their broker-side SLs.
      for(int p=0;p<PositionsTotal();p++)
        {
         ulong ticket=PositionGetTicket(p);
         if(ticket==0)
           {
            reason="LEGACY_POSITION_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
         if(magic==8600101 || magic==8600201)
           {
            reason="LEGACY_TICKSCALPER_POSITION_REQUIRES_RECONCILIATION";
            return false;
           }
        }
      for(int o=0;o<OrdersTotal();o++)
        {
         ulong ticket=OrderGetTicket(o);
         if(ticket==0)
           {
            reason="LEGACY_ORDER_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)OrderGetInteger(ORDER_MAGIC);
         if(magic==8600101 || magic==8600201)
           {
            reason="LEGACY_TICKSCALPER_ORDER_REQUIRES_RECONCILIATION";
            return false;
           }
        }
      return true;
     }

   // Configure the legacy namespace without creating a lock, ledger or marker file.
   // Used only by the read-only owner audit action.
   bool InitLegacyAuditOnly(string &reason)
     {
      reason="";
      if(AccountInfoInteger(ACCOUNT_LOGIN)<=0 ||
         AccountInfoString(ACCOUNT_COMPANY)=="" ||
         AccountInfoString(ACCOUNT_SERVER)=="" ||
         AccountInfoString(ACCOUNT_CURRENCY)=="")
        {
         reason="LEGACY_AUDIT_ACCOUNT_IDENTITY_UNAVAILABLE";
         return false;
        }
      m_instance_id="LEGACY_SHARED";
      m_is_instance_scoped=false;
      m_instance_magic1=0;
      m_instance_magic2=0;
      ArrayResize(m_instance_extra_magics,0);
      m_account_key=BuildAccountKey();
      string folder="TickScalper\\SharedRisk";
      m_lock_path=folder+"\\"+m_account_key+".lock";
      m_ledger_path=folder+"\\"+m_account_key+".events";
      m_kill_path=folder+"\\"+m_account_key+".kill";
      m_halt_path=folder+"\\"+m_account_key+".halt";
      m_policy_path=folder+"\\"+m_account_key+".policy";
      m_baseline_path=folder+"\\"+m_account_key+".baseline";
      m_persistent_halt=false;
      m_initialized=true;
      return true;
     }

   // Read-only inventory of the previous account-wide risk state. This method
   // reads existing files and broker state; it never appends, deletes, clears,
   // releases or closes anything.
   bool AuditLegacyMigrationState(string &report,string &reason)
     {
      report="";
      reason="";
      if(!m_initialized || m_is_instance_scoped)
        {
         reason="LEGACY_AUDIT_REQUIRES_INITIALIZED_LEGACY_NAMESPACE";
         return false;
        }
      bool kill_marker=FileIsExist(m_kill_path,FILE_COMMON);
      bool halt_marker=FileIsExist(m_halt_path,FILE_COMMON);
      bool ledger_exists=FileIsExist(m_ledger_path,FILE_COMMON);
      bool prior_halt=m_persistent_halt;
      bool ledger_halt_event=false;
      int active_reservations=0;
      int released_reservations=0;
      string active_details="";
      if(ledger_exists)
        {
         ResetLastError();
         int ledger_handle=FileOpen(m_ledger_path,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
         if(ledger_handle==INVALID_HANDLE)
           {
            reason="LEGACY_AUDIT_LEDGER_READ_FAILED error="+(string)GetLastError();
            m_persistent_halt=prior_halt;
            return false;
           }
         STR1_Reservation rows[];
         bool loaded=LoadLedger(ledger_handle,rows,reason);
         FileClose(ledger_handle);
         if(!loaded)
           {
            m_persistent_halt=prior_halt;
            return false;
           }
         ledger_halt_event=m_persistent_halt;
         for(int i=0;i<ArraySize(rows);i++)
           {
            if(rows[i].state==STR1_RESERVATION_RELEASED)
               released_reservations++;
            else
              {
               active_reservations++;
               if(active_reservations<=8)
                 {
                  if(active_details!="") active_details+="; ";
                  active_details+=StringFormat("%s/%s magic=%I64u state=%d position=%I64u",
                                               rows[i].symbol,rows[i].strategy_id,
                                               rows[i].magic_number,(int)rows[i].state,
                                               rows[i].position_identifier);
                 }
              }
           }
        }
      m_persistent_halt=prior_halt;
      int account_positions=PositionsTotal();
      int legacy_positions=0;
      string legacy_position_details="";
      for(int p=0;p<account_positions;p++)
        {
         ulong ticket=PositionGetTicket(p);
         if(ticket==0)
           {
            reason="LEGACY_AUDIT_POSITION_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
         if(magic==8600101 || magic==8600201)
           {
            legacy_positions++;
            if(legacy_positions<=8)
              {
               if(legacy_position_details!="") legacy_position_details+="; ";
               legacy_position_details+=StringFormat("%s ticket=%I64u magic=%I64u volume=%.2f",
                                                     PositionGetString(POSITION_SYMBOL),ticket,magic,
                                                     PositionGetDouble(POSITION_VOLUME));
              }
           }
        }
      int account_orders=OrdersTotal();
      int legacy_orders=0;
      string legacy_order_details="";
      for(int o=0;o<account_orders;o++)
        {
         ulong ticket=OrderGetTicket(o);
         if(ticket==0)
           {
            reason="LEGACY_AUDIT_ORDER_ENUMERATION_FAILED";
            return false;
           }
         ulong magic=(ulong)OrderGetInteger(ORDER_MAGIC);
         if(magic==8600101 || magic==8600201)
           {
            legacy_orders++;
            if(legacy_orders<=8)
              {
               if(legacy_order_details!="") legacy_order_details+="; ";
               legacy_order_details+=StringFormat("%s ticket=%I64u magic=%I64u",
                                                  OrderGetString(ORDER_SYMBOL),ticket,magic);
              }
           }
        }
      bool clear_eligible=(active_reservations==0 &&
                          account_positions==0 && account_orders==0);
      report=StringFormat(
         "kill_marker=%s halt_marker=%s ledger_exists=%s halt_event=%s active_reservations=%d released_reservations=%d active_details=[%s] account_positions=%d legacy_positions=%d legacy_position_details=[%s] account_orders=%d legacy_orders=%d legacy_order_details=[%s] legacy_clear_eligible=%s",
         (kill_marker?"YES":"NO"),(halt_marker?"YES":"NO"),
         (ledger_exists?"YES":"NO"),(ledger_halt_event?"YES":"NO"),
         active_reservations,released_reservations,active_details,
         account_positions,legacy_positions,legacy_position_details,
         account_orders,legacy_orders,legacy_order_details,
         (clear_eligible?"YES":"NO"));
      return true;
     }

   bool IsInitialized(void) { return m_initialized; }

   // Read-only view of this instance's broker-day net PnL for the status
   // panel. Admission always recomputes it under the ledger lock.
   bool GetDailyNetPnl(const STR1_RiskPolicy &policy,double &daily_net,string &reason)
     {
      daily_net=0.0;
      if(!m_initialized)
        {
         reason="GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      return CalculateDailyNetPnl(policy,daily_net,reason);
     }

   bool IsHaltActive(void) { return KillSwitchExists(); }

   // Resolve one strategy-owned reservation without confusing another strategy
   // that may own a position on the same symbol on a hedging account.
   bool FindActiveReservationForPosition(const string symbol,const ulong magic,
                                         STR1_Reservation &reservation,string &reason)
     {
      reason="";
      if(!m_initialized || symbol=="" || magic==0)
        {
         reason="GOVERNOR_NOT_READY_OR_POSITION_KEY_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int found=-1;
      for(int i=0;i<ArraySize(rows);i++)
        {
         if(rows[i].state==STR1_RESERVATION_RELEASED ||
            rows[i].symbol!=symbol || rows[i].magic_number!=magic)
            continue;
         if(found>=0)
           {
            reason="MULTIPLE_ACTIVE_RESERVATIONS_FOR_STRATEGY_SYMBOL_MAGIC";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         found=i;
        }
      if(found<0)
        {
         EndTransaction(lock_handle,ledger_handle);
         reason="";
         return false;
        }
      CopyReservation(reservation,rows[found]);
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   // Recover a durable SUBMITTED/UNKNOWN reservation that never received
   // a position identifier (for example, terminal restart during post-fill
   // confirmation). This is deliberately owner-triggered and history-gated.
   bool ReconcileUnconfirmedSubmission(const string symbol,const ulong magic,
                                       const string operator_confirmation,
                                       const int grace_seconds,string &reason)
     {
      reason="";
      if(operator_confirmation!="CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED")
        {
         reason="EXPLICIT_OPERATOR_HISTORY_CONFIRMATION_REQUIRED";
         return false;
        }
      if(!m_initialized || MQLInfoInteger(MQL_TESTER) ||
         AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
         symbol=="" || magic==0 || grace_seconds<30)
        {
         reason="UNCONFIRMED_SUBMISSION_RECOVERY_INPUT_OR_DEMO_STATE_INVALID";
         return false;
        }
      datetime now=TimeTradeServer();
      if(now<=0)
        {
         reason="BROKER_SERVER_TIME_UNAVAILABLE_FOR_SUBMISSION_RECOVERY";
         return false;
        }

      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      int index=-1;
      for(int i=0;i<ArraySize(rows);i++)
        {
         if(rows[i].state==STR1_RESERVATION_RELEASED ||
            rows[i].symbol!=symbol || rows[i].magic_number!=magic)
            continue;
         if(index>=0)
           {
            reason="MULTIPLE_ACTIVE_RESERVATIONS_FOR_UNCONFIRMED_SUBMISSION";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         index=i;
        }
      if(index<0)
        {
         reason="NO_ACTIVE_RESERVATION_FOR_SYMBOL_MAGIC";
         EndTransaction(lock_handle,ledger_handle);
         return true;
        }

      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      bool abandoned_pre_send=(row.state==STR1_RESERVATION_RESERVED);
      bool uncertain_submission=(row.state==STR1_RESERVATION_SUBMITTED ||
                                 row.state==STR1_RESERVATION_UNKNOWN);
      if((!abandoned_pre_send && !uncertain_submission) || row.position_identifier!=0)
        {
         reason="RESERVATION_IS_NOT_AN_UNCONFIRMED_OR_ABANDONED_PRE_SEND_INTENT_WITHOUT_POSITION_ID";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(now<row.created_at || now-row.created_at<grace_seconds)
        {
         reason="UNCONFIRMED_SUBMISSION_GRACE_PERIOD_NOT_ELAPSED";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      // First check live positions. If one exists, bind its stable position ID
      // to the reservation and leave it active for manual or normal exit
      // reconciliation. Never free risk while the broker may hold exposure.
      ulong live_position_id=0;
      int live_position_matches=0;
      for(int p=0;p<PositionsTotal();p++)
        {
         ulong ticket=PositionGetTicket(p);
         if(ticket==0)
           {
            reason="UNCONFIRMED_RECOVERY_POSITION_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(PositionGetString(POSITION_SYMBOL)==symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==magic)
           {
            live_position_matches++;
            live_position_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
           }
        }
      if(live_position_matches>1 || (live_position_matches==1 && live_position_id==0))
        {
         reason="UNCONFIRMED_RECOVERY_MULTIPLE_OR_UNIDENTIFIABLE_LIVE_POSITIONS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(live_position_matches==1)
        {
         if(abandoned_pre_send)
           {
            reason="PRE_SEND_RESERVED_HAS_LIVE_POSITION_EVIDENCE_MANUAL_REVIEW_REQUIRED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(!AppendEvent(ledger_handle,"UNKNOWN",row,live_position_id,reason))
           {
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         EndTransaction(lock_handle,ledger_handle);
         reason="LIVE_POSITION_FOUND_AND_POSITION_ID_BOUND_RESERVATION_REMAINS_ACTIVE";
         return true;
        }

      // A working order remains exposure even before a position is visible.
      for(int o=0;o<OrdersTotal();o++)
        {
         ulong ticket=OrderGetTicket(o);
         if(ticket==0)
           {
            reason="UNCONFIRMED_RECOVERY_ORDER_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(OrderGetString(ORDER_SYMBOL)==symbol &&
            (ulong)OrderGetInteger(ORDER_MAGIC)==magic)
           {
            reason="LIVE_ORDER_FOUND_RESERVATION_MUST_REMAIN_ACTIVE";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }

      if(!HistorySelect(row.created_at-2,now+86400))
        {
         reason="UNCONFIRMED_RECOVERY_BROKER_HISTORY_UNAVAILABLE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      // Match deal history by symbol, Magic Number and time after the intent.
      // Any fill evidence must be reconciled to a stable position identifier;
      // the method does not infer that an absent position means no fill.
      ulong history_position_id=0;
      int matching_deals=0;
      for(int d=0;d<HistoryDealsTotal();d++)
        {
         ulong deal=HistoryDealGetTicket(d);
         if(deal==0)
           {
            reason="UNCONFIRMED_RECOVERY_HISTORY_DEAL_READ_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
            (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic ||
            (long)HistoryDealGetInteger(deal,DEAL_TIME_MSC)<(long)row.created_at*1000-2000)
            continue;
         if(abandoned_pre_send)
            {
             reason="PRE_SEND_RESERVED_HAS_BROKER_DEAL_EVIDENCE_MANUAL_REVIEW_REQUIRED";
             EndTransaction(lock_handle,ledger_handle);
             return false;
            }
          matching_deals++;
         ulong deal_position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         if(deal_position_id==0 ||
            (history_position_id>0 && history_position_id!=deal_position_id))
           {
            reason="UNCONFIRMED_RECOVERY_DEAL_POSITION_ID_MISSING_OR_AMBIGUOUS";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         history_position_id=deal_position_id;
        }

      if(matching_deals>0)
        {
         if(!AppendEvent(ledger_handle,"UNKNOWN",row,history_position_id,reason))
           {
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         string history_reason="";
         if(VerifyFlatHistory(history_position_id,symbol,magic,history_reason))
           {
            if(!AppendEvent(ledger_handle,"RELEASE",row,history_position_id,reason))
              {
               EndTransaction(lock_handle,ledger_handle);
               return false;
              }
            EndTransaction(lock_handle,ledger_handle);
            reason="MATCHED_BROKER_POSITION_HISTORY_FULLY_RECONCILED_AND_RESERVATION_RELEASED";
            return true;
           }
         EndTransaction(lock_handle,ledger_handle);
         reason="BROKER_DEAL_FOUND_POSITION_ID_BOUND_BUT_HISTORY_NOT_FULLY_FLAT: "+history_reason;
         return false;
        }

      // No deals were found. A matching historical order may be released only
      // when its broker state proves it was rejected, cancelled or expired.
      int matching_history_orders=0;
      bool definitive_no_fill_order=false;
      for(int h=0;h<HistoryOrdersTotal();h++)
        {
         ulong order=HistoryOrderGetTicket(h);
         if(order==0)
           {
            reason="UNCONFIRMED_RECOVERY_HISTORY_ORDER_READ_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(HistoryOrderGetString(order,ORDER_SYMBOL)!=symbol ||
            (ulong)HistoryOrderGetInteger(order,ORDER_MAGIC)!=magic ||
            (datetime)HistoryOrderGetInteger(order,ORDER_TIME_SETUP)<row.created_at-2)
            continue;
         matching_history_orders++;
          if(abandoned_pre_send)
            {
             reason="PRE_SEND_RESERVED_HAS_HISTORICAL_ORDER_EVIDENCE_MANUAL_REVIEW_REQUIRED";
             EndTransaction(lock_handle,ledger_handle);
             return false;
            }
          
         ENUM_ORDER_STATE order_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(order,ORDER_STATE);
         double initial_volume=HistoryOrderGetDouble(order,ORDER_VOLUME_INITIAL);
         double current_volume=HistoryOrderGetDouble(order,ORDER_VOLUME_CURRENT);
         bool no_fill_state=(order_state==ORDER_STATE_REJECTED ||
                             order_state==ORDER_STATE_CANCELED ||
                             order_state==ORDER_STATE_EXPIRED);
         bool volume_unchanged=(MathIsValidNumber(initial_volume) &&
                                MathIsValidNumber(current_volume) &&
                                initial_volume>0.0 &&
                                MathAbs(initial_volume-current_volume)<=0.00000001);
         definitive_no_fill_order=(no_fill_state && volume_unchanged);
         if(!definitive_no_fill_order)
           {
            reason="HISTORICAL_ORDER_STATE_OR_REMAINING_VOLUME_DOES_NOT_PROVE_NO_FILL";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      if(matching_history_orders>1)
        {
         reason="MULTIPLE_HISTORICAL_ORDERS_MATCH_UNCONFIRMED_RESERVATION";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      // A clean, successfully selected history window with no deal/order, or
      // one definitively rejected/cancelled/expired order and no deals, allows
      // this explicit owner action to release the no-fill reservation.
      string release_action=(abandoned_pre_send ? "RELEASE" : "NO_FILL_RELEASE");
       if(!AppendEvent(ledger_handle,release_action,row,0,reason))
         {
          EndTransaction(lock_handle,ledger_handle);
          return false;
         }
       EndTransaction(lock_handle,ledger_handle);
       if(abandoned_pre_send)
          reason="ABANDONED_PRE_SEND_RESERVED_INTENT_RELEASED_NO_BROKER_POSITION_ORDER_OR_HISTORY_EVIDENCE";
       else
          reason=(matching_history_orders==1 ?
                  "DEFINITIVE_NO_FILL_ORDER_HISTORY_CONFIRMED_RESERVATION_RELEASED" :
                  "NO_POSITION_ORDER_OR_DEAL_FOUND_AFTER_GRACE_AND_OPERATOR_HISTORY_CONFIRMATION_RESERVATION_RELEASED");
      return true;
     }

   bool LoadBoundPolicyReferenceEquity(double &reference_equity,
                                        bool &binding_exists,bool &legacy,string &reason)
     {
      reason="";
      binding_exists=false;
      legacy=false;
      if(!m_initialized)
        {
         reason="GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return false;
      if(!FileIsExist(m_policy_path,FILE_COMMON))
        {
         EndTransaction(lock_handle,ledger_handle);
         return true;
        }
      string fingerprint="",policy_id="";
      double saved_equity=0.0;
      if(!ReadAccountPolicyBinding(fingerprint,policy_id,saved_equity,legacy,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      binding_exists=true;
      if(!legacy)
         reference_equity=saved_equity;
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool CheckAccountRiskPolicyBinding(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      if(!m_initialized || !ValidatePolicy(policy,reason) || !AccountMatchesPolicy(policy))
        {
         if(reason=="") reason="GOVERNOR_OR_DEMO_ACCOUNT_INVALID";
         return(false);
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return(false);
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return(false);
        }
      bool matches=ValidateAccountPolicyBinding(policy,rows,false,reason);
      EndTransaction(lock_handle,ledger_handle);
      return(matches);
     }

   bool GetLastStrategyIntentTime(const string symbol,const string strategy_id,
                                  const ulong magic,datetime &last_intent_time,
                                  string &reason)
     {
      reason="";
      last_intent_time=0;
      if(!m_initialized || symbol=="" || strategy_id=="" || magic==0)
        {
         reason="GOVERNOR_NOT_READY_OR_STRATEGY_KEY_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      for(int i=0;i<ArraySize(rows);i++)
        {
         if(rows[i].symbol!=symbol || rows[i].strategy_id!=strategy_id ||
            rows[i].magic_number!=magic)
            continue;
         if(rows[i].created_at>last_intent_time)
            last_intent_time=rows[i].created_at;
        }
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool RebindAccountRiskPolicy(const STR1_RiskPolicy &policy,
                                const string operator_confirmation,string &reason)
     {
      reason="";
      if(operator_confirmation!="REBIND_STR1_ACCOUNT_RISK_POLICY")
        {
         reason="EXPLICIT_OPERATOR_CONFIRMATION_REQUIRED";
         return false;
        }
      if(policy.master_enabled)
        {
         reason="POLICY_REBIND_REQUIRES_MASTER_TRADING_OFF";
         return false;
        }
      if(!m_initialized || MQLInfoInteger(MQL_TESTER) ||
         !ValidatePolicy(policy,reason) || !AccountMatchesPolicy(policy))
        {
         if(reason=="") reason="GOVERNOR_OR_DEMO_ACCOUNT_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool owned_exposure=false;
      if(!InspectPolicyPositionsAndOrders(policy,owned_exposure,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(HasActiveReservations(rows) || owned_exposure)
        {
         reason="INSTANCE_POLICY_REBIND_REQUIRES_NO_OWNED_RESERVATIONS_POSITIONS_OR_ORDERS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool ok=WriteAccountPolicyBinding(policy,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   bool EnableMasterKillSwitch(const string reason,string &error)
     {
      error="";
      if(!m_initialized)
        {
         error="GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      if(reason=="")
        {
         error="KILL_SWITCH_REASON_REQUIRED";
         return false;
        }
      if(KillSwitchExists())
        {
         error="PERSISTENT_ACCOUNT_KILL_SWITCH_ALREADY_ACTIVE";
         return true;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,error))
        {
         // HALT is monotonic and cannot add exposure. If the exclusive lock is
         // unavailable, attempt both marker files rather than silently skip
         // the emergency stop; ledger replay will be reconciled on restart.
         bool marker_only=WriteKillSwitch(reason);
         if(marker_only)
           {
            error="EMERGENCY_HALT_MARKER_WRITTEN_LOCK_UNAVAILABLE_LEDGER_EVENT_PENDING";
            m_persistent_halt=true;
            return true;
           }
         return false;
        }
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,error))
        {
         bool marker_only=WriteKillSwitch(reason);
         EndTransaction(lock_handle,ledger_handle);
         if(marker_only)
           {
            error="EMERGENCY_HALT_MARKER_WRITTEN_LEDGER_CORRUPT_LEDGER_EVENT_UNAVAILABLE";
            m_persistent_halt=true;
            return true;
           }
         return false;
        }
      bool ok=PersistAccountHalt(ledger_handle,reason,error);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   bool ClearMasterKillSwitch(const string operator_confirmation,string &error)
     {
      error="";
      if(operator_confirmation!="CLEAR_STR1_ACCOUNT_KILL_SWITCH")
        {
         error="EXPLICIT_OPERATOR_CONFIRMATION_REQUIRED";
         return false;
        }
      if(!m_initialized)
        {
         error="GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      if(MQLInfoInteger(MQL_TESTER) ||
         AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
        {
         error="KILL_SWITCH_CLEAR_REQUIRES_DEMO_TERMINAL";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,error)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,error))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      for(int i=0;i<ArraySize(rows);i++)
        {
         if(rows[i].state!=STR1_RESERVATION_RELEASED)
           {
            error="CANNOT_CLEAR_KILL_SWITCH_WITH_ACTIVE_RESERVATIONS";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      for(int p=0;p<PositionsTotal();p++)
        {
         ulong ticket=PositionGetTicket(p);
         if(ticket==0)
           {
            error="INSTANCE_KILL_SWITCH_CLEAR_POSITION_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(IsGovernorMagic((ulong)PositionGetInteger(POSITION_MAGIC)))
           {
            error="CANNOT_CLEAR_INSTANCE_KILL_SWITCH_WHILE_OWNED_POSITIONS_EXIST";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      for(int o=0;o<OrdersTotal();o++)
        {
         ulong ticket=OrderGetTicket(o);
         if(ticket==0)
           {
            error="INSTANCE_KILL_SWITCH_CLEAR_ORDER_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(IsGovernorMagic((ulong)OrderGetInteger(ORDER_MAGIC)))
           {
            error="CANNOT_CLEAR_INSTANCE_KILL_SWITCH_WHILE_OWNED_ORDERS_EXIST";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      bool kill_deleted=FileDelete(m_kill_path,FILE_COMMON) ||
                        !FileIsExist(m_kill_path,FILE_COMMON);
      bool halt_deleted=FileDelete(m_halt_path,FILE_COMMON) ||
                        !FileIsExist(m_halt_path,FILE_COMMON);
      if(!kill_deleted || !halt_deleted)
        {
         error="KILL_SWITCH_MARKER_DELETE_FAILED";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      string clear_reason="";
      if(!AppendHaltEvent(ledger_handle,"CLEAR","OPERATOR_CONFIRMED_CLEAR",clear_reason))
        {
         error="KILL_SWITCH_CLEAR_EVENT_APPEND_FAILED "+clear_reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      m_persistent_halt=false;
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool EvaluateAndReserve(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                           STR1_RiskDecision &decision,string &reason)
     {
      reason="";
      STR1_ClearRiskDecision(decision);
      decision.intent_id=intent.intent_id;
      decision.policy_id=policy.policy_id;
      decision.policy_fingerprint=PolicyFingerprint(policy);
      decision.intent_fingerprint=IntentFingerprint(intent);
      decision.decision_time=TimeTradeServer();

      if(!m_initialized)
        {
         reason="GOVERNOR_NOT_INITIALIZED";
         decision.reason_code=STR1_RISK_LEDGER_UNAVAILABLE;
         decision.reason=reason;
         return false;
        }
      if(MQLInfoInteger(MQL_TESTER))
        {
         reason="STRATEGY_TESTER_NOT_ALLOWED_FOR_E1_E2_DEMO_EXECUTION";
         decision.reason_code=STR1_RISK_ACCOUNT_MISMATCH;
         decision.reason=reason;
         return false;
        }
      if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
        {
         reason="HEDGING_ACCOUNT_REQUIRED_FOR_INDEPENDENT_SAME_SYMBOL_STRATEGIES";
         decision.reason_code=STR1_RISK_ACCOUNT_MISMATCH;
         decision.reason=reason;
         return false;
        }
      string auth_product=STR1_LocalProductForStrategy(intent.strategy_id);
#ifdef STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE
      if(auth_product=="")
        {
         reason="UNKNOWN_STRATEGY_ID";
         decision.reason_code=STR1_RISK_ACCOUNT_MISMATCH;
         decision.reason=reason;
         return false;
        }
#else
      if(auth_product=="" || !STR1_LocalLicenseIsActiveFor(auth_product))
        {
         reason="LOCAL_LICENSE_NOT_ACTIVE_FOR_STRATEGY";
         decision.reason_code=STR1_RISK_ACCOUNT_MISMATCH;
         decision.reason=reason;
         return false;
        }
#endif
      if(!ValidatePolicy(policy,reason))
        {
         decision.reason_code=STR1_RISK_INVALID_POLICY;
         decision.reason=reason;
         return false;
        }
      if(!policy.master_enabled)
        {
         reason="MASTER_TRADING_DISABLED";
         decision.reason_code=STR1_RISK_MASTER_DISABLED;
         decision.reason=reason;
         return false;
        }
      if(KillSwitchExists())
        {
         reason="PERSISTENT_ACCOUNT_KILL_SWITCH_ACTIVE";
         decision.reason_code=STR1_RISK_KILL_SWITCH;
         decision.reason=reason;
         return false;
        }
      if(!AccountMatchesPolicy(policy))
        {
         reason="EXACT_ACCOUNT_COMPANY_SERVER_LOGIN_CURRENCY_OR_MODE_MISMATCH";
         decision.reason_code=STR1_RISK_ACCOUNT_MISMATCH;
         decision.reason=reason;
         return false;
        }
       if(!IsValidIntent(intent,reason))
        {
         decision.reason_code=STR1_RISK_INVALID_INTENT;
         decision.reason=reason;
         return false;
        }

      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
        {
         decision.reason_code=STR1_RISK_LEDGER_UNAVAILABLE;
         decision.reason=reason;
         return false;
        }

      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         decision.reason_code=STR1_RISK_LEDGER_CORRUPT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      // Recheck under the same exclusive account lock to close the race with
      // an operator or another EA enabling the persistent master kill switch.
      if(KillSwitchExists())
        {
         reason="PERSISTENT_ACCOUNT_KILL_SWITCH_ACTIVE";
         decision.reason_code=STR1_RISK_KILL_SWITCH;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(!policy.master_enabled)
        {
         reason="MASTER_TRADING_DISABLED";
         decision.reason_code=STR1_RISK_MASTER_DISABLED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double instance_net_pnl=0.0;
       if(!CheckOverallLossStopWhileLocked(policy,ledger_handle,instance_net_pnl,reason))
         {
          decision.reason_code=(StringFind(reason,"OVERALL_LOSS_LIMIT_REACHED")>=0 ?
                                STR1_RISK_KILL_SWITCH : STR1_RISK_BROKER_CALCULATION_FAILED);
          decision.reason=reason;
          EndTransaction(lock_handle,ledger_handle);
          return false;
         }
       if(!ValidateAccountPolicyBinding(policy,rows,true,reason))
        {
         decision.reason_code=STR1_RISK_INVALID_POLICY;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(!FindRowsAndCheckDuplicate(rows,intent,reason))
        {
         if(StringFind(reason,"INTENT_ID")>=0)
            decision.reason_code=STR1_RISK_DUPLICATE_INTENT;
         else if(StringFind(reason,"SYMBOL")>=0)
            decision.reason_code=STR1_RISK_SYMBOL_ALREADY_EXPOSED;
         else
            decision.reason_code=STR1_RISK_DUPLICATE_MAGIC_SYMBOL;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double daily_net=0.0;
      if(!CalculateDailyNetPnl(policy,daily_net,reason))
        {
         decision.reason_code=STR1_RISK_BROKER_CALCULATION_FAILED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      decision.daily_net_pnl=daily_net;
      if(daily_net<=-policy.max_daily_loss_currency)
        {
         // A daily-loss stop blocks new entries for the remainder of this
         // broker-server day. CalculateDailyNetPnl() re-evaluates from the
         // next broker day; this is not an emergency account kill switch and
         // must not create a permanent cross-day lockout.
         reason="DAILY_NET_PNL_LIMIT_REACHED_FOR_BROKER_DAY";
         decision.reason_code=STR1_RISK_DAILY_LOSS_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double current_risk=0.0,symbol_risk=0.0,strategy_risk=0.0,margin_used=0.0;
      int open_count=0;
      if(!MeasureAccountExposure(rows,policy,intent.max_quote_age_seconds,
                                 intent.symbol,intent.strategy_id,
                                 current_risk,symbol_risk,strategy_risk,
                                 margin_used,open_count,reason))
        {
         decision.reason_code=(StringFind(reason,"PENDING_ORDER")>=0?
                               STR1_RISK_PENDING_ORDER_PRESENT:
                               STR1_RISK_UNPROTECTED_EXISTING_EXPOSURE);
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      decision.account_risk_before=current_risk;
      decision.symbol_risk_before=symbol_risk;
      if(open_count>=policy.max_open_positions)
        {
         reason="MAX_OPEN_POSITION_COUNT_REACHED";
         decision.reason_code=STR1_RISK_MAX_POSITIONS;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      MqlTick tick;
      if(!SymbolInfoTick(intent.symbol,tick) ||
         !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
         tick.bid<=0.0 || tick.ask<=0.0 ||
         tick.ask<tick.bid || tick.time<=0)
        {
         reason="CURRENT_SYMBOL_QUOTE_INVALID";
         decision.reason_code=STR1_RISK_MARKET_DATA_INVALID;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      datetime quote_reference_time=TimeCurrent();
      long quote_age=(long)quote_reference_time-(long)tick.time;
      double point=SymbolInfoDouble(intent.symbol,SYMBOL_POINT);
      string market_data_reason="";
      if(quote_reference_time<=0)
         market_data_reason="BROKER_QUOTE_CLOCK_UNAVAILABLE";
      else if(quote_age< -1)
         market_data_reason="CURRENT_QUOTE_TIMESTAMP_AHEAD_OF_BROKER_CLOCK";
      else if(quote_age>intent.max_quote_age_seconds)
         market_data_reason="CURRENT_QUOTE_STALE";
      else if(!MathIsValidNumber(point) || point<=0.0 ||
              !MathIsValidNumber((tick.ask-tick.bid)/point))
         market_data_reason="CURRENT_QUOTE_SPREAD_UNAVAILABLE";
      else if((tick.ask-tick.bid)/point>(double)intent.max_spread_points)
         market_data_reason="CURRENT_SPREAD_LIMIT";
      else if(tick.time_msc<intent.source_quote_time_msc)
         market_data_reason="CURRENT_QUOTE_PRECEDES_SIGNAL_SOURCE";
      else if(tick.time_msc-intent.source_quote_time_msc>(long)intent.max_quote_age_seconds*1000)
         market_data_reason="SIGNAL_SOURCE_QUOTE_TOO_OLD";
      if(market_data_reason!="")
        {
         reason=market_data_reason;
         decision.reason_code=STR1_RISK_MARKET_DATA_INVALID;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double stop_reference=(intent.side==STR1_SIDE_BUY?tick.bid:tick.ask);
      if((intent.side==STR1_SIDE_BUY && intent.stop_loss_price>=stop_reference) ||
         (intent.side==STR1_SIDE_SELL && intent.stop_loss_price<=stop_reference))
        {
         reason="STOP_ON_WRONG_SIDE_OF_MARKET";
         decision.reason_code=STR1_RISK_INVALID_INTENT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double stop_points=MathAbs(stop_reference-intent.stop_loss_price)/point;
      long minimum_stop=SymbolInfoInteger(intent.symbol,SYMBOL_TRADE_STOPS_LEVEL);
      if(stop_points<(double)minimum_stop+1.0)
        {
         reason="STOP_DISTANCE_BELOW_BROKER_MINIMUM";
         decision.reason_code=STR1_RISK_INVALID_INTENT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(m_pending_entry>0.0)
        {
         // D14 stop order: the order price must be beyond the market by at
         // least the broker stops level, and the stop beyond the order price.
         double pe=m_pending_entry;
         bool side_ok=(intent.side==STR1_SIDE_BUY ?
                       (pe>tick.ask && intent.stop_loss_price<pe) :
                       (pe<tick.bid && intent.stop_loss_price>pe));
         double level_points=(intent.side==STR1_SIDE_BUY ? pe-tick.ask : tick.bid-pe)/point;
         double pending_stop_points=MathAbs(pe-intent.stop_loss_price)/point;
         if(!MathIsValidNumber(pe) || !side_ok ||
            !MathIsValidNumber(level_points) || level_points<(double)minimum_stop ||
            !MathIsValidNumber(pending_stop_points) ||
            pending_stop_points<(double)minimum_stop+1.0)
           {
            reason="PENDING_STOP_LEVEL_OR_STOP_INVALID";
            decision.reason_code=STR1_RISK_INVALID_INTENT;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }

      double equity=AccountInfoDouble(ACCOUNT_EQUITY);
      if(!MathIsValidNumber(equity) || !MathIsValidNumber(margin_used) ||
         equity<=0.0 || margin_used<0.0)
        {
         reason="ACCOUNT_EQUITY_OR_MARGIN_VALUE_INVALID";
         decision.reason_code=STR1_RISK_MARGIN_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double available_margin=policy.reference_equity*policy.max_margin_use_percent_equity/100.0-margin_used;
      double available_risk=MathMin(policy.max_trade_risk_currency,intent.max_risk_account_currency);
      available_risk=MathMin(available_risk,
                             policy.max_total_open_risk_currency-current_risk);
      available_risk=MathMin(available_risk,
                             policy.max_symbol_open_risk_currency-symbol_risk);
      available_risk=MathMin(available_risk,
                             policy.max_strategy_open_risk_currency-strategy_risk);
      if(equity<=0.0 || available_margin<=0.0)
        {
         reason="ACCOUNT_EQUITY_OR_MARGIN_BUDGET_EXHAUSTED";
         decision.reason_code=STR1_RISK_MARGIN_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(available_risk<=0.0)
        {
         reason="TOTAL_OR_SYMBOL_RISK_BUDGET_EXHAUSTED";
         if(policy.max_total_open_risk_currency-current_risk<=0.0)
            decision.reason_code=STR1_RISK_TOTAL_RISK_LIMIT;
         else if(policy.max_symbol_open_risk_currency-symbol_risk<=0.0)
            decision.reason_code=STR1_RISK_SYMBOL_RISK_LIMIT;
         else
            decision.reason_code=STR1_RISK_STRATEGY_RISK_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      ENUM_ORDER_TYPE order_type=(intent.side==STR1_SIDE_BUY?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
      // D14: a stop order is sized and margined at its own (worse) order price.
      double entry=(m_pending_entry>0.0 ? m_pending_entry :
                    (intent.side==STR1_SIDE_BUY?tick.ask:tick.bid));
      double volume_min=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_MIN);
      double volume_max=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_MAX);
      double volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      if(!MathIsValidNumber(volume_min) || !MathIsValidNumber(volume_step) ||
         !MathIsValidNumber(volume_max) ||
         volume_min<=0.0 || volume_step<=0.0 || volume_max<volume_min)
        {
         reason="SYMBOL_VOLUME_SPECIFICATION_INVALID";
         decision.reason_code=STR1_RISK_BROKER_CALCULATION_FAILED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double approved_volume=0.0;
      if(policy.size_volume_to_risk)
        {
         ENUM_STR1_RISK_REASON sizing_code=STR1_RISK_INVALID_INTENT;
         if(!SizeVolumeToRisk(order_type,intent,policy,entry,available_risk,available_margin,
                              volume_min,volume_max,volume_step,approved_volume,sizing_code,reason))
           {
            decision.reason_code=sizing_code;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      else
        {
         // The owner-selected lot size is a fixed request, not a target that
         // the governor may silently reduce. Broker contract limits are authoritative.
         if(intent.requested_volume>policy.max_order_volume_lots+0.00000001)
           {
            reason="REQUESTED_VOLUME_EXCEEDS_CONFIGURED_ORDER_VOLUME";
            decision.reason_code=STR1_RISK_INVALID_INTENT;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(intent.requested_volume<volume_min-0.00000001 ||
            intent.requested_volume>volume_max+0.00000001)
           {
            reason="REQUESTED_VOLUME_OUTSIDE_BROKER_MINIMUM_OR_MAXIMUM";
            decision.reason_code=STR1_RISK_INVALID_INTENT;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         double volume_steps=(intent.requested_volume-volume_min)/volume_step;
         double nearest_volume=NormalizeDouble(volume_min+MathRound(volume_steps)*volume_step,8);
         if(!MathIsValidNumber(volume_steps) ||
            MathAbs(nearest_volume-intent.requested_volume)>volume_step*0.0001)
           {
            reason="REQUESTED_VOLUME_NOT_ALIGNED_TO_BROKER_VOLUME_STEP";
            decision.reason_code=STR1_RISK_INVALID_INTENT;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         approved_volume=NormalizeDouble(intent.requested_volume,8);
        }
      double price_risk=0.0,approved_margin=0.0;
      string calc_reason="";
      if(!CalculateStopRisk(order_type,intent.symbol,approved_volume,entry,
                            intent.stop_loss_price,price_risk,calc_reason))
        {
         reason="REQUESTED_VOLUME_STOP_RISK_CALCULATION_FAILED "+calc_reason;
         decision.reason_code=STR1_RISK_BROKER_CALCULATION_FAILED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double costs=(policy.commission_reserve_per_lot+
                    policy.swap_reserve_per_lot+
                    policy.slippage_reserve_per_lot+
                    policy.other_fee_reserve_per_lot)*approved_volume;
      double approved_risk=price_risk+costs;
      if(approved_risk>available_risk || approved_risk>policy.max_trade_risk_currency)
        {
         reason="REQUESTED_LOT_SIZE_EXCEEDS_REMAINING_TRADE_OR_OPEN_RISK_BUDGET";
         decision.reason_code=(available_risk<policy.max_trade_risk_currency ?
                               STR1_RISK_TOTAL_RISK_LIMIT : STR1_RISK_TRADE_RISK_LIMIT);
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(!OrderCalcMargin(order_type,intent.symbol,approved_volume,entry,approved_margin) ||
         !MathIsValidNumber(approved_margin) || approved_margin<=0.0)
        {
         reason="REQUESTED_VOLUME_MARGIN_CALCULATION_FAILED";
         decision.reason_code=STR1_RISK_BROKER_CALCULATION_FAILED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(approved_margin>available_margin)
        {
         reason="REQUESTED_LOT_SIZE_EXCEEDS_THIS_INSTANCE_MARGIN_BUDGET";
         decision.reason_code=STR1_RISK_MARGIN_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      // Each chart checks the broker's latest free-margin figure independently.
      // There is no cross-chart reservation or state synchronization.
      double broker_free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(!MathIsValidNumber(broker_free_margin) || broker_free_margin<=0.0 ||
         approved_margin>broker_free_margin)
        {
         reason="BROKER_FREE_MARGIN_INSUFFICIENT_FOR_THIS_CHART";
         decision.reason_code=STR1_RISK_MARGIN_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      STR1_Reservation row;
      row.intent_id=intent.intent_id;
      row.strategy_id=intent.strategy_id;
      row.symbol=intent.symbol;
      row.magic_number=intent.magic_number;
      row.state=STR1_RESERVATION_RESERVED;
      row.risk_currency=approved_risk;
      row.margin_currency=approved_margin;
      row.approved_volume=approved_volume;
      row.risk_policy_id=policy.policy_id;
      row.risk_policy_fingerprint=PolicyFingerprint(policy);
      row.intent_fingerprint=IntentFingerprint(intent);
      row.created_at=TimeTradeServer();
      row.updated_at=row.created_at;
      row.position_identifier=0;
      if(!AppendEvent(ledger_handle,"RESERVE",row,0,reason))
        {
         decision.reason_code=STR1_RISK_LEDGER_UNAVAILABLE;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      decision.allowed=true;
      decision.reason_code=STR1_RISK_ALLOW;
      decision.reason="ALLOW";
      decision.approved_volume=approved_volume;
      decision.calculated_stop_risk=approved_risk;
      decision.reserved_risk=approved_risk;
      decision.required_margin=approved_margin;
      decision.margin_use_percent_after=100.0*(margin_used+approved_margin)/policy.reference_equity;
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool MarkSubmitted(const string intent_id,string &reason)
     {
      return AppendStateEvent("SUBMITTED",intent_id,0,reason);
     }

   // ------------------------------------------------------------- D14 pending stops
   // Admission for a buy-stop/sell-stop: identical to EvaluateAndReserve, but
   // the lot is sized, risked and margined at the order price. The reservation
   // stays active (SUBMITTED) while the order rests, so the resting order
   // counts toward this chart's risk, margin and position limits.
   bool EvaluateAndReservePendingStop(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                                      const double order_price,
                                      STR1_RiskDecision &decision,string &reason)
     {
      if(!MathIsValidNumber(order_price) || order_price<=0.0)
        {
         STR1_ClearRiskDecision(decision);
         decision.reason_code=STR1_RISK_INVALID_INTENT;
         reason="PENDING_STOP_ORDER_PRICE_INVALID";
         decision.reason=reason;
         return false;
        }
      m_pending_entry=order_price;
      bool ok=EvaluateAndReserve(intent,policy,decision,reason);
      m_pending_entry=0.0;
      return ok;
     }

   // Read-only check of a proposed stop-order price/stop/volume against the
   // active reservation. Used before every placement and modification.
   bool CheckPendingStopRisk(const string intent_id,const STR1_RiskPolicy &policy,
                             const ENUM_ORDER_TYPE type,const double price,
                             const double stop,const double volume,string &reason)
     {
      reason="";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      bool ok=(index>=0 &&
               (rows[index].state==STR1_RESERVATION_RESERVED ||
                rows[index].state==STR1_RESERVATION_SUBMITTED ||
                rows[index].state==STR1_RESERVATION_UNKNOWN) &&
               rows[index].position_identifier==0);
      if(!ok)
         reason="PENDING_STOP_RESERVATION_NOT_ACTIVE";
      else if(rows[index].risk_policy_fingerprint!=PolicyFingerprint(policy))
        { ok=false; reason="PENDING_STOP_POLICY_CHANGED"; }
      else
         ok=PendingStopRiskFits(rows[index],policy,type,price,stop,volume,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   // Read-only check of the LIVE broker order after placement/modification.
   bool ValidateRestingPendingOrder(const string intent_id,const STR1_RiskPolicy &policy,
                                    const ulong order_ticket,string &reason)
     {
      reason="";
      if(order_ticket==0 || !OrderSelect(order_ticket))
        { reason="RESTING_ORDER_NOT_LIVE"; return false; }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      bool ok=(index>=0 && OrderSelect(order_ticket) &&
               OrderGetString(ORDER_SYMBOL)==rows[index].symbol &&
               (ulong)OrderGetInteger(ORDER_MAGIC)==rows[index].magic_number);
      if(!ok)
         reason="RESTING_ORDER_DOES_NOT_MATCH_RESERVATION";
      else
         ok=SelectedOrderIsCoveredRestingStop(rows,policy,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   // Release a stop-order reservation only when broker history PROVES the
   // order ended without any fill: not live, history state cancelled/expired/
   // rejected with unchanged volume, no deal for that order, no live position.
   bool ReleasePendingNoFill(const string intent_id,const ulong order_ticket,string &reason)
     {
      reason="";
      if(order_ticket==0) { reason="PENDING_NO_FILL_ORDER_TICKET_MISSING"; return false; }
      if(OrderSelect(order_ticket)) { reason="PENDING_ORDER_STILL_LIVE"; return false; }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 ||
         (rows[index].state!=STR1_RESERVATION_SUBMITTED &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN) ||
         rows[index].position_identifier!=0)
        {
         reason="PENDING_NO_FILL_RESERVATION_STATE_INVALID";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      if(HasMatchingPositionOrOrder(row.symbol,row.magic_number))
        {
         reason="CANNOT_RELEASE_WHILE_MATCHING_POSITION_OR_ORDER_EXISTS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      datetime now=TimeTradeServer();
      if(now<=0 || !HistorySelect(row.created_at-2,now+86400) ||
         !HistoryOrderSelect(order_ticket))
        {
         reason="PENDING_NO_FILL_ORDER_HISTORY_UNAVAILABLE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      ENUM_ORDER_STATE state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(order_ticket,ORDER_STATE);
      double initial_volume=HistoryOrderGetDouble(order_ticket,ORDER_VOLUME_INITIAL);
      double current_volume=HistoryOrderGetDouble(order_ticket,ORDER_VOLUME_CURRENT);
      bool no_fill=((state==ORDER_STATE_CANCELED || state==ORDER_STATE_EXPIRED ||
                     state==ORDER_STATE_REJECTED) &&
                    HistoryOrderGetString(order_ticket,ORDER_SYMBOL)==row.symbol &&
                    (ulong)HistoryOrderGetInteger(order_ticket,ORDER_MAGIC)==row.magic_number &&
                    MathIsValidNumber(initial_volume) && MathIsValidNumber(current_volume) &&
                    initial_volume>0.0 && MathAbs(initial_volume-current_volume)<=0.00000001);
      if(!no_fill)
        {
         reason="PENDING_ORDER_HISTORY_DOES_NOT_PROVE_NO_FILL";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      for(int d=0;d<HistoryDealsTotal();d++)
        {
         ulong deal=HistoryDealGetTicket(d);
         if(deal==0)
           {
            reason="PENDING_NO_FILL_DEAL_READ_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if((ulong)HistoryDealGetInteger(deal,DEAL_ORDER)==order_ticket ||
            (HistoryDealGetString(deal,DEAL_SYMBOL)==row.symbol &&
             (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)==row.magic_number &&
             (long)HistoryDealGetInteger(deal,DEAL_TIME_MSC)>=(long)row.created_at*1000-2000))
           {
            reason="PENDING_ORDER_HAS_DEAL_EVIDENCE";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }
      bool ok=AppendEvent(ledger_handle,"NO_FILL_RELEASE",row,0,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   // Post-fill validation for a stop order: the ordinary post-fill checks
   // (volume, server SL, adverse deviation, actual risk vs reservation and
   // chart limits, HALT on any breach), with the final order price as the
   // deviation reference and the final order stop as the expected SL.
   bool ValidateFilledPendingPosition(const STR1_TradeIntent &intent,
                                      const STR1_RiskPolicy &policy,
                                      const STR1_RiskDecision &decision,
                                      const ulong position_id,
                                      const double final_order_price,
                                      const double final_order_stop,string &reason)
     {
      if(!MathIsValidNumber(final_order_price) || final_order_price<=0.0 ||
         !MathIsValidNumber(final_order_stop) || final_order_stop<=0.0)
        {
         reason="POST_FILL_PENDING_REFERENCE_INVALID";
         return false;
        }
      m_pending_fill_reference=final_order_price;
      m_pending_fill_stop=final_order_stop;
      bool ok=ValidateFilledPositionRisk(intent,policy,decision,position_id,reason);
      m_pending_fill_reference=0.0;
      m_pending_fill_stop=0.0;
      return ok;
     }

   bool MarkUnknown(const string intent_id,string &reason,const ulong position_id=0)
     {
      return AppendStateEvent("UNKNOWN",intent_id,position_id,reason);
     }

   bool ValidateSubmittedIntent(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                                const STR1_RiskDecision &decision,string &reason)
     {
      reason="";
      if(!m_initialized || !decision.allowed ||
         decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id ||
         decision.intent_fingerprint!=IntentFingerprint(intent))
        {
         reason="SUBMITTED_INTENT_DECISION_BINDING_INVALID";
         return false;
        }
      if(MQLInfoInteger(MQL_TESTER) ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         !AccountMatchesPolicy(policy))
        {
         reason="CURRENT_DEMO_ACCOUNT_IDENTITY_INVALID_FOR_RECONCILIATION";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      // The submitted request's durable policy/intent fingerprints are the
      // admission evidence. Do not require the mutable current policy file
      // to remain unchanged to reconcile an already-sent broker request.
      int index=FindReservation(rows,intent.intent_id);
      if(index<0 ||
         (rows[index].state!=STR1_RESERVATION_SUBMITTED &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN))
        {
         reason="SUBMITTED_OR_UNKNOWN_RESERVATION_NOT_FOUND";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      bool match=(row.strategy_id==intent.strategy_id &&
                  row.symbol==intent.symbol &&
                  row.magic_number==intent.magic_number &&
                  row.risk_policy_id==decision.policy_id &&
                  row.risk_policy_fingerprint==decision.policy_fingerprint &&
                  row.intent_fingerprint==decision.intent_fingerprint &&
                  row.intent_fingerprint==IntentFingerprint(intent) &&
                  MathAbs(row.approved_volume-decision.approved_volume)<=0.00000001 &&
                  MathAbs(row.risk_currency-decision.reserved_risk)<=0.01 &&
                  MathAbs(row.margin_currency-decision.required_margin)<=0.01);
      if(!match)
         reason="SUBMITTED_RESERVATION_DOES_NOT_MATCH_ORIGINAL_INTENT_OR_DECISION";
      EndTransaction(lock_handle,ledger_handle);
      return match;
     }

   bool ValidateFilledPositionRisk(const STR1_TradeIntent &intent,
                                     const STR1_RiskPolicy &policy,
                                     const STR1_RiskDecision &decision,
                                     const ulong position_id,string &reason)
     {
      reason="";
      if(!m_initialized || position_id==0 ||
         !decision.allowed || decision.intent_id!=intent.intent_id ||
         decision.intent_fingerprint!=IntentFingerprint(intent))
        {
         reason="POST_FILL_DECISION_OR_POSITION_BINDING_INVALID";
         return false;
        }
      if(MQLInfoInteger(MQL_TESTER) ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         !AccountMatchesPolicy(policy))
        {
         reason="POST_FILL_DEMO_ACCOUNT_IDENTITY_INVALID";
         return false;
        }

      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent.intent_id);
      if(index<0 ||
         (rows[index].state!=STR1_RESERVATION_SUBMITTED &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN))
        {
         reason="POST_FILL_SUBMITTED_OR_UNKNOWN_RESERVATION_NOT_FOUND";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      bool binding=(row.strategy_id==intent.strategy_id &&
                    row.symbol==intent.symbol &&
                    row.magic_number==intent.magic_number &&
                    row.risk_policy_id==decision.policy_id &&
                    row.risk_policy_fingerprint==decision.policy_fingerprint &&
                    row.intent_fingerprint==decision.intent_fingerprint &&
                    row.intent_fingerprint==IntentFingerprint(intent) &&
                    MathAbs(row.approved_volume-decision.approved_volume)<=0.00000001 &&
                    MathAbs(row.risk_currency-decision.reserved_risk)<=0.01 &&
                    MathAbs(row.margin_currency-decision.required_margin)<=0.01);
      if(!binding)
        {
         reason="POST_FILL_DURABLE_RESERVATION_DECISION_MISMATCH";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      // The actual broker position must be the exact position opened by this
      // reservation. If ownership cannot be proved, block the account.
      bool exact_position=false;
      for(int position_index=0;position_index<PositionsTotal();position_index++)
        {
         ulong position_ticket=PositionGetTicket(position_index);
         if(position_ticket==0)
           {
            reason="POST_FILL_POSITION_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(PositionGetString(POSITION_SYMBOL)==intent.symbol &&
            (ulong)PositionGetInteger(POSITION_IDENTIFIER)==position_id &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==intent.magic_number &&
            PositionGetInteger(POSITION_TYPE)==
              (intent.side==STR1_SIDE_BUY?POSITION_TYPE_BUY:POSITION_TYPE_SELL))
           {
            exact_position=true;
            break;
           }
        }
      if(!exact_position)
        {
         reason="POST_FILL_POSITION_ID_MAGIC_SYMBOL_OR_DIRECTION_MISMATCH";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_POSITION_IDENTITY_MISMATCH",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double live_volume=PositionGetDouble(POSITION_VOLUME);
      double live_entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double live_stop=PositionGetDouble(POSITION_SL);
      double live_take_profit=PositionGetDouble(POSITION_TP);
      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      double volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      if(!MathIsValidNumber(live_volume) || !MathIsValidNumber(live_entry) ||
         !MathIsValidNumber(live_stop) || !MathIsValidNumber(live_take_profit) ||
         !MathIsValidNumber(tick_size) || !MathIsValidNumber(volume_step) ||
         live_volume<=0.0 || live_entry<=0.0 || live_stop<=0.0 ||
         live_take_profit<0.0 || tick_size<=0.0 || volume_step<=0.0 ||
         !MathIsValidNumber(intent.take_profit_price) || intent.take_profit_price<0.0 ||
         MathAbs(live_volume-decision.approved_volume)>volume_step*0.5 ||
         MathAbs(live_stop-(m_pending_fill_stop>0.0 ? m_pending_fill_stop :
                            intent.stop_loss_price))>tick_size*0.51 ||
         MathAbs(live_take_profit-intent.take_profit_price)>tick_size*0.51)
        {
         reason="POST_FILL_VOLUME_OR_SERVER_SLTP_DOES_NOT_MATCH_APPROVED_INTENT";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_VOLUME_OR_SLTP_MISMATCH",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      // Compare the actual broker entry price with the immutable signal-side
      // reference. A fill outside the configured price-deviation allowance
      // is not silently accepted, even when its stop-risk still fits.
      double point=SymbolInfoDouble(intent.symbol,SYMBOL_POINT);
      // D14: a stop order's reference is its final order price, not the quote
      // at which it was first placed.
      double reference_price=(m_pending_fill_reference>0.0 ? m_pending_fill_reference :
                              (intent.side==STR1_SIDE_BUY?intent.reference_ask:intent.reference_bid));
      if(!MathIsValidNumber(point) || point<=0.0 ||
         !MathIsValidNumber(reference_price) || reference_price<=0.0)
        {
         reason="POST_FILL_ENTRY_PRICE_REFERENCE_OR_POINT_INVALID";
         string halt_error="";
         PersistAccountHalt(ledger_handle,"POST_FILL_ENTRY_REFERENCE_INVALID",halt_error);
         string event_reason="";
         AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      // Only adverse slippage consumes the deviation allowance. A better-than-
      // reference fill is not an execution fault. On Market Execution the
      // broker's fill cannot be capped pre-trade, so an adverse overrun latches
      // the account entry HALT but does not discard a known, correctly protected
      // position: the adapter can still mark it VISIBLE and the manager can
      // continue risk-reducing trailing/time exits. Actual stop-risk is checked
      // below against the approved reservation; that remains a hard fail-closed
      // boundary.
      double signed_deviation_points=
         (intent.side==STR1_SIDE_BUY ?
          (live_entry-reference_price)/point :
          (reference_price-live_entry)/point);
      double adverse_deviation_points=MathMax(0.0,signed_deviation_points);
      if(!MathIsValidNumber(signed_deviation_points) ||
         !MathIsValidNumber(adverse_deviation_points))
        {
         reason="POST_FILL_ENTRY_DEVIATION_CALCULATION_INVALID";
         string halt_error="";
         PersistAccountHalt(ledger_handle,"POST_FILL_ENTRY_DEVIATION_INVALID",halt_error);
         string event_reason="";
         AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(adverse_deviation_points>(double)policy.max_entry_deviation_points)
        {
         string halt_error="";
         bool halt_written=PersistAccountHalt(ledger_handle,"POST_FILL_ADVERSE_PRICE_DEVIATION_OVERRUN",halt_error);
         if(!halt_written)
           {
            reason="POST_FILL_ADVERSE_DEVIATION_HALT_PERSIST_FAILED "+halt_error;
            string event_reason="";
            AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         // Keep the former diagnostic label as a compatibility alias for
         // existing owner log filters. The actual test is now adverse-only.
         PrintFormat("POST-FILL EXECUTION QUALITY HALT: reason=POST_FILL_ADVERSE_PRICE_DEVIATION_OVERRUN legacy_reason=POST_FILL_ACTUAL_ENTRY_PRICE_EXCEEDS_INTENT_DEVIATION strategy=%s symbol=%s side=%s reference=%.*f actual=%.*f signed_deviation=%.2f adverse_deviation=%.2f allowed=%.2f points. Account new entries are halted; this identified, protected position remains eligible for normal trailing and risk-reducing exits.",
                     intent.strategy_id,intent.symbol,
                     (intent.side==STR1_SIDE_BUY ? "BUY" : "SELL"),
                     (int)SymbolInfoInteger(intent.symbol,SYMBOL_DIGITS),reference_price,
                     (int)SymbolInfoInteger(intent.symbol,SYMBOL_DIGITS),live_entry,
                     signed_deviation_points,adverse_deviation_points,
                     (double)policy.max_entry_deviation_points);
        }

      // New-entry policy must still be exactly the policy that reserved this
      // intent. A changed risk policy cannot retrospectively authorize a
      // larger fill, but the durable position ID remains available for close.
      if(decision.policy_fingerprint!=PolicyFingerprint(policy))
        {
         reason="POST_FILL_POLICY_SNAPSHOT_CHANGED";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_POLICY_SNAPSHOT_CHANGED",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      ENUM_ORDER_TYPE order_type=(intent.side==STR1_SIDE_BUY?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
      double stop_risk=0.0;
      string calc_reason="";
      if(!CalculateExistingStopRisk(order_type,intent.symbol,live_volume,
                                    live_entry,live_stop,stop_risk,calc_reason))
        {
         reason="POST_FILL_STOP_RISK_CALCULATION_FAILED_"+calc_reason;
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_STOP_RISK_UNCOMPUTABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      MqlTick tick;
      if(!SymbolInfoTick(intent.symbol,tick) ||
         !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
         tick.bid<=0.0 || tick.ask<=0.0 || tick.ask<tick.bid ||
         tick.time<=0)
        {
         reason="POST_FILL_CURRENT_QUOTE_INVALID_OR_STALE";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_MARKET_DATA_UNAVAILABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      datetime quote_reference_time=TimeCurrent();
      long quote_age=(long)quote_reference_time-(long)tick.time;
      if(quote_reference_time<=0 || quote_age< -1 ||
         quote_age>intent.max_quote_age_seconds)
        {
         reason="POST_FILL_CURRENT_QUOTE_INVALID_OR_STALE";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_MARKET_DATA_UNAVAILABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double mark=(intent.side==STR1_SIDE_BUY?tick.bid:tick.ask);
      double floating_pnl=0.0;
      if(!OrderCalcProfit(order_type,intent.symbol,live_volume,live_entry,mark,floating_pnl) ||
         !MathIsValidNumber(floating_pnl))
        {
         reason="POST_FILL_FLOATING_PNL_CALCULATION_FAILED";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_FLOATING_PNL_UNCOMPUTABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double costs=(policy.commission_reserve_per_lot+
                    policy.swap_reserve_per_lot+
                    policy.slippage_reserve_per_lot+
                    policy.other_fee_reserve_per_lot)*live_volume;
      double actual_position_risk=MathMax(stop_risk,MathMax(0.0,-floating_pnl))+costs;

      double total_risk=0.0,symbol_risk=0.0,strategy_risk=0.0,margin_used=0.0;
      int open_count=0;
      if(!MeasureAccountExposure(rows,policy,intent.max_quote_age_seconds,
                                 intent.symbol,intent.strategy_id,
                                 total_risk,symbol_risk,strategy_risk,
                                 margin_used,open_count,reason))
        {
         reason="POST_FILL_INSTANCE_EXPOSURE_UNMEASURABLE_"+reason;
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_INSTANCE_EXPOSURE_UNMEASURABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double equity=AccountInfoDouble(ACCOUNT_EQUITY);
      double margin_limit=policy.reference_equity*policy.max_margin_use_percent_equity/100.0;
      if(!MathIsValidNumber(equity) || equity<=0.0 ||
         !MathIsValidNumber(margin_used) || margin_used<0.0 ||
         !MathIsValidNumber(actual_position_risk) ||
         !MathIsValidNumber(total_risk) ||
         !MathIsValidNumber(symbol_risk) ||
         !MathIsValidNumber(strategy_risk) ||
         !MathIsValidNumber(margin_limit))
        {
         reason="POST_FILL_INSTANCE_LIMITS_UNMEASURABLE";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_INSTANCE_LIMITS_UNMEASURABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      string breach="";
      if(actual_position_risk>row.risk_currency+0.01 ||
         actual_position_risk>policy.max_trade_risk_currency+0.01)
         breach="POST_FILL_SINGLE_TRADE_RISK_OVERRUN";
      else if(total_risk>policy.max_total_open_risk_currency+0.01)
         breach="POST_FILL_INSTANCE_RISK_LIMIT_OVERRUN";
      else if(symbol_risk>policy.max_symbol_open_risk_currency+0.01)
         breach="POST_FILL_SYMBOL_RISK_LIMIT_OVERRUN";
      else if(strategy_risk>policy.max_strategy_open_risk_currency+0.01)
         breach="POST_FILL_STRATEGY_RISK_LIMIT_OVERRUN";
      else if(margin_used>margin_limit+0.01)
         breach="POST_FILL_INSTANCE_MARGIN_LIMIT_OVERRUN";
      else if(open_count>policy.max_open_positions)
         breach="POST_FILL_MAX_POSITION_COUNT_OVERRUN";
      // Daily P&L is a new-entry gate, not an execution-integrity breach.
      // If it is crossed after this accepted order, keep the protected
      // position visible/manageable and deny the next entry on the same day.

      if(breach!="")
        {
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,breach,halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason=breach+
                " kill_switch_written="+(kill_written?"true":"false")+
                " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

   bool ValidateReservedIntent(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                               const STR1_RiskDecision &decision,string &reason)
     {
      reason="";
      if(!m_initialized || !decision.allowed ||
         decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id)
        {
         reason="RISK_DECISION_NOT_VALID_OR_GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      string auth_product=STR1_LocalProductForStrategy(intent.strategy_id);
      if(MQLInfoInteger(MQL_TESTER))
        {
         reason="STRATEGY_TESTER_NOT_ALLOWED_FOR_E1_E2_DEMO_EXECUTION";
         return false;
        }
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
      if(!policy.master_enabled || !ValidatePolicy(policy,reason) ||
         !AccountMatchesPolicy(policy) || decision.policy_id!=policy.policy_id)
        {
         if(reason=="") reason="CURRENT_ACCOUNT_POLICY_OR_MASTER_ENABLE_MISMATCH";
         return false;
        }
       if(intent.expires_at<=TimeTradeServer())
        {
         reason="TRADE_INTENT_EXPIRED_BEFORE_SUBMISSION";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      double instance_net_pnl=0.0;
       if(!CheckOverallLossStopWhileLocked(policy,ledger_handle,instance_net_pnl,reason))
         {
          EndTransaction(lock_handle,ledger_handle);
          return false;
         }
       if(!ValidateAccountPolicyBinding(policy,rows,false,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      // Recheck the broker-server daily stop immediately before the adapter
      // performs OrderCheck/OrderSend. The order is still RESERVED here, so
      // a hit can be released safely without an emergency HALT.
      double daily_net=0.0;
      string daily_reason="";
      if(!CalculateDailyNetPnl(policy,daily_net,daily_reason))
        {
         reason="PRE_SUBMISSION_DAILY_PNL_UNMEASURABLE_"+daily_reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(daily_net<=-policy.max_daily_loss_currency)
        {
         reason="DAILY_NET_PNL_LIMIT_REACHED_BEFORE_SUBMISSION";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      int index=FindReservation(rows,intent.intent_id);
      if(index<0 || rows[index].state!=STR1_RESERVATION_RESERVED)
        {
         reason="DURABLE_RESERVED_INTENT_NOT_FOUND_OR_NOT_READY";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      double epsilon=0.00000001;
      bool match=(row.strategy_id==intent.strategy_id &&
                  row.symbol==intent.symbol &&
                  row.magic_number==intent.magic_number &&
                  row.risk_policy_id==decision.policy_id &&
                  row.risk_policy_fingerprint==decision.policy_fingerprint &&
                  decision.policy_fingerprint==PolicyFingerprint(policy) &&
                  row.intent_fingerprint==decision.intent_fingerprint &&
                  decision.intent_fingerprint==IntentFingerprint(intent) &&
                  MathAbs(row.approved_volume-decision.approved_volume)<=epsilon &&
                  MathAbs(row.risk_currency-decision.calculated_stop_risk)<=0.01 &&
                  MathAbs(row.risk_currency-decision.reserved_risk)<=0.01 &&
                  MathAbs(row.margin_currency-decision.required_margin)<=0.01);
      if(KillSwitchExists()) match=false;
      if(!match)
         reason="DURABLE_RESERVATION_DOES_NOT_MATCH_INTENT_OR_RISK_DECISION";
      EndTransaction(lock_handle,ledger_handle);
      return match;
     }

   bool MarkBrokerVisible(const string intent_id,const ulong position_id,string &reason)
     {
      return AppendStateEvent("VISIBLE",intent_id,position_id,reason);
     }

   bool MarkClosing(const string intent_id,string &reason)
     {
      return AppendStateEvent("CLOSING",intent_id,0,reason);
     }

   bool RestoreVisibleAfterCloseFailure(const string intent_id,string &reason)
     {
      return AppendStateEvent("VISIBLE",intent_id,0,reason,true);
     }

   bool RestoreVisibleAfterManualCloseReconciliation(const string intent_id,
                                                      const string operator_confirmation,
                                                      string &reason)
     {
      reason="";
      if(operator_confirmation!="CONFIRM_CLOSE_REMAINS_OPEN")
        {
         reason="EXPLICIT_OPERATOR_CONFIRMATION_REQUIRED";
         return false;
        }
      if(MQLInfoInteger(MQL_TESTER) ||
         AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
        {
         reason="MANUAL_CLOSE_RECONCILIATION_REQUIRES_DEMO_TERMINAL";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 ||
         (rows[index].state!=STR1_RESERVATION_CLOSING &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN) ||
         rows[index].position_identifier==0)
        {
         reason="MANUAL_CLOSE_RECONCILIATION_REQUIRES_CLOSING_OR_UNKNOWN_WITH_POSITION_ID";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);

      bool position_found=false;
      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0)
           {
            reason="MANUAL_CLOSE_RECONCILIATION_POSITION_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(PositionGetString(POSITION_SYMBOL)==row.symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==row.magic_number &&
            (ulong)PositionGetInteger(POSITION_IDENTIFIER)==row.position_identifier)
            position_found=true;
        }
      if(!position_found)
        {
         reason="MANUAL_CLOSE_RECONCILIATION_POSITION_NOT_FOUND";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      for(int i=0;i<OrdersTotal();i++)
        {
         ulong ticket=OrderGetTicket(i);
         if(ticket==0)
           {
            reason="MANUAL_CLOSE_RECONCILIATION_ORDER_ENUMERATION_FAILED";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(OrderGetString(ORDER_SYMBOL)==row.symbol &&
            (ulong)OrderGetInteger(ORDER_MAGIC)==row.magic_number)
           {
            reason="MANUAL_CLOSE_RECONCILIATION_MATCHING_ORDER_STILL_EXISTS";
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
        }

      bool ok=AppendEvent(ledger_handle,"VISIBLE",row,row.position_identifier,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   bool ValidateVisiblePosition(const string intent_id,const STR1_RiskPolicy &policy,
                                const string symbol,const ulong magic,
                                const ulong position_ticket,string &reason)
     {
      reason="";
      if(!m_initialized || position_ticket==0)
        {
         reason="GOVERNOR_NOT_READY_OR_POSITION_TICKET_INVALID";
         return false;
        }
      if(MQLInfoInteger(MQL_TESTER) ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         !AccountMatchesPolicy(policy))
        {
         reason="CURRENT_DEMO_ACCOUNT_IDENTITY_INVALID_FOR_POSITION_CLOSE";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 ||
         (rows[index].state!=STR1_RESERVATION_VISIBLE &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN))
        {
         reason="ACTIVE_VISIBLE_RESERVATION_NOT_FOUND_FOR_CLOSE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool valid=false;
      if(PositionSelectByTicket(position_ticket))
        {
         valid=(PositionGetString(POSITION_SYMBOL)==symbol &&
                (ulong)PositionGetInteger(POSITION_MAGIC)==magic &&
                (ulong)PositionGetInteger(POSITION_IDENTIFIER)==rows[index].position_identifier &&
                rows[index].symbol==symbol &&
                rows[index].magic_number==magic &&
                rows[index].position_identifier>0);
        }
      if(!valid) reason="CLOSE_TARGET_DOES_NOT_MATCH_DURABLE_OWNED_POSITION";
      EndTransaction(lock_handle,ledger_handle);
      return valid;
     }

   bool ReleasePreSend(const string intent_id,string &reason)
     {
      reason="";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 || rows[index].state!=STR1_RESERVATION_RESERVED)
        {
         reason="PRE_SEND_RELEASE_REQUIRES_RESERVED_STATE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      if(HasMatchingPositionOrOrder(row.symbol,row.magic_number))
        {
         reason="CANNOT_RELEASE_WHILE_MATCHING_POSITION_OR_ORDER_EXISTS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool ok=AppendEvent(ledger_handle,"RELEASE",row,0,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   bool ReleaseDefinitiveRejection(const string intent_id,const uint retcode,string &reason)
     {
      reason="";
      if(!IsDefinitiveRejectionRetcode(retcode))
        {
         reason="RETCode_NOT_ON_DEFINITIVE_REJECTION_WHITELIST";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 || rows[index].state!=STR1_RESERVATION_SUBMITTED)
        {
         reason="DEFINITIVE_REJECTION_RELEASE_REQUIRES_SUBMITTED_STATE";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      if(HasMatchingPositionOrOrder(row.symbol,row.magic_number))
        {
         reason="CANNOT_RELEASE_WHILE_MATCHING_POSITION_OR_ORDER_EXISTS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool ok=AppendEvent(ledger_handle,"RELEASE",row,0,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   bool ReleaseAfterFlatHistory(const string intent_id,const ulong position_id,string &reason)
     {
      reason="";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      int index=FindReservation(rows,intent_id);
      if(index<0 ||
         (rows[index].state!=STR1_RESERVATION_VISIBLE &&
          rows[index].state!=STR1_RESERVATION_CLOSING &&
          rows[index].state!=STR1_RESERVATION_UNKNOWN))
        {
         reason="FLAT_RELEASE_REQUIRES_VISIBLE_CLOSING_OR_UNKNOWN_RESERVATION";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      if(position_id==0 || row.position_identifier==0 ||
         row.position_identifier!=position_id)
        {
         reason="FLAT_RELEASE_POSITION_IDENTIFIER_DOES_NOT_MATCH_DURABLE_RESERVATION";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(!VerifyFlatHistory(position_id,row.symbol,row.magic_number,reason))
        {
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool ok=AppendEvent(ledger_handle,"RELEASE",row,position_id,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }
  };

#endif // STR1_ACCOUNT_RISK_GOVERNOR_MQH
