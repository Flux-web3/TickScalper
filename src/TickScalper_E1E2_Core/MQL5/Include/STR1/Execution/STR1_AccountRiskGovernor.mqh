#ifndef STR1_ACCOUNT_RISK_GOVERNOR_MQH
#define STR1_ACCOUNT_RISK_GOVERNOR_MQH

#include "STR1_ExecutionContracts.mqh"
#include "STR1_SetupAudit.mqh"
#include "STR1_EvidenceLog.mqh"
#include "STR1_RunRegister.mqh"
#include "STR1_ChartRegister.mqh"

#define STR1_RISK_LEDGER_SCHEMA "STR1RISK4"
#define STR1_RISK_MAX_LEDGER_ROWS 50000

// A daily history entry that cannot be classified. Refuses and raises HALT.
#define STR1_DAILY_UNCLASSIFIED "DAILY_DEAL_TYPE_UNCLASSIFIED"

// Result of CheckChartLossCaps.
#define STR1_CAP_NONE     0  // no chart is registered yet
#define STR1_CAP_BELOW    1
#define STR1_CAP_REACHED  2  // at least one chart is at its cap
#define STR1_CAP_UNKNOWN -1  // the loss could not be determined

class CSTR1AccountRiskGovernor
  {
private:
   string m_account_key;
   string m_lock_path;
   string m_ledger_path;
   string m_kill_path;
   string m_halt_path;
   string m_policy_path;
   bool   m_initialized;
   bool   m_persistent_halt;      // replayed from the ledger
   bool   m_session_halt;         // raised by this instance; no file read resets it
   string m_unrecorded_halt;      // reason of a HALT that no file holds yet
   int    m_gate_lock;            // open only while a request may be sent
   int    m_gate_ledger;
   string m_gate_refused_intent;  // this instance proved it sent nothing
   STR1_SetupPaths m_paths;
   datetime m_first_event;        // from the last complete replay
   datetime m_newest_event;
   datetime m_last_halt_event;
   ulong  m_ledger_size_seen;
   CSTR1Witness       m_ledger_witness;
   string             m_witness_note;
   CSTR1RunRegister   m_run;
   bool               m_run_opened;   // by the current evaluation
   CSTR1ChartRegister m_charts;
   string m_chart_id;                 // from the inputs; "" refuses every order
   string m_chart_symbol;
   ulong  m_chart_magic;
   double m_chart_risk_percent;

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

   bool SupportedSymbol(const string symbol)
     {
      // E1/E2 v0.1 scope: only Tickmill EURUSD/XAUUSD families, with suffixes.
      return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
     }

   string PolicyFingerprint(const STR1_RiskPolicy &policy)
     {
      string serialized=policy.policy_id+"|"+policy.expected_company+"|"+
         policy.expected_server+"|"+policy.expected_account_currency+"|"+
         (string)policy.expected_account_login+"|"+
         (string)policy.expected_account_mode+"|"+
         DoubleToString(policy.max_trade_risk_currency,12)+"|"+
         DoubleToString(policy.max_order_volume_lots,12)+"|"+
         DoubleToString(policy.max_total_open_risk_currency,12)+"|"+
         DoubleToString(policy.max_symbol_open_risk_currency,12)+"|"+
         DoubleToString(policy.max_strategy_open_risk_currency,12)+"|"+
         DoubleToString(policy.max_margin_use_percent_equity,12)+"|"+
         DoubleToString(policy.max_daily_loss_currency,12)+"|"+
         (string)policy.max_open_positions+"|"+
         DoubleToString(policy.commission_reserve_per_lot,12)+"|"+
         DoubleToString(policy.swap_reserve_per_lot,12)+"|"+
         DoubleToString(policy.slippage_reserve_per_lot,12)+"|"+
         DoubleToString(policy.other_fee_reserve_per_lot,12)+"|"+
         (string)policy.max_entry_deviation_points;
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
         (string)intent.entry_kind+"|"+
         DoubleToString(intent.pending_trigger_price,12)+"|"+
         DoubleToString(intent.pending_limit_price,12)+"|"+
         StringFormat("%I64d",(long)intent.pending_expiration)+"|"+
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

   bool AcquireLock(int &lock_handle,string &reason)
     {
      // No FILE_SHARE flags: this is an exclusive OS-backed lock in FILE_COMMON.
      // It serializes MQL programs and MT5 terminals on this host that use this ledger.
      // Acquisition is bounded and local (never a broker retry).
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.ledger_lock_fail))
        {
         reason="ACCOUNT_RISK_LOCK_BUSY_OR_UNAVAILABLE fault_injected";
         return false;
        }
#endif
      for(int attempt=0;attempt<STR1_FILE_LOCK_ATTEMPTS;attempt++)
        {
         ResetLastError();
         lock_handle=FileOpen(m_lock_path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
         if(lock_handle!=INVALID_HANDLE) break;
         if(attempt+1<STR1_FILE_LOCK_ATTEMPTS) Sleep(STR1_FILE_LOCK_RETRY_MS);
        }
      if(lock_handle==INVALID_HANDLE)
        {
         reason="ACCOUNT_RISK_LOCK_BUSY_OR_UNAVAILABLE error="+(string)GetLastError();
         return false;
        }
      return true;
     }

   bool BeginTransaction(int &lock_handle,int &ledger_handle,string &reason)
     {
      reason="";
      lock_handle=INVALID_HANDLE;
      ledger_handle=INVALID_HANDLE;
      // A HALT that could not be stored is stored at the first opportunity.
      if(m_unrecorded_halt!="") WriteKillSwitch(m_unrecorded_halt);

      // A missing ledger is lost or never-created history, never zero exposure.
      // It is refused before the lock file is created, so that an ordinary
      // start leaves no trace on an account that was never set up.
      if(!FileIsExist(m_ledger_path,FILE_COMMON))
        {
         reason=STR1_CLASS_MISSING+"ACCOUNT_RISK_LEDGER";
         LatchHistoryLoss("LEDGER_MISSING_DURING_SESSION");
         return false;
        }

      if(!AcquireLock(lock_handle,reason)) return false;
      if(!FileIsExist(m_ledger_path,FILE_COMMON))
        {
         reason=STR1_CLASS_MISSING+"ACCOUNT_RISK_LEDGER";
         FileClose(lock_handle);
         lock_handle=INVALID_HANDLE;
         LatchHistoryLoss("LEDGER_MISSING_DURING_SESSION");
         return false;
        }
      ResetLastError();
      ledger_handle=FileOpen(m_ledger_path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
      if(ledger_handle==INVALID_HANDLE)
        {
         reason="ACCOUNT_RISK_LEDGER_OPEN_FAILED error="+(string)GetLastError();
         FileClose(lock_handle);
         lock_handle=INVALID_HANDLE;
         return false;
        }
      m_ledger_witness.Verify(ledger_handle,m_witness_note);
      return true;
     }

   void EndTransaction(const int lock_handle,const int ledger_handle)
     {
      if(ledger_handle!=INVALID_HANDLE)
        {
         m_ledger_witness.Record(ledger_handle);
         // No place took the HALT: the run register is asked to end the account.
         // An open run refuses every later start even if this fails as well.
         string ignored="";
         if(m_unrecorded_halt!="") m_run.Retire(m_unrecorded_halt,ignored);
         FileClose(ledger_handle);
        }
      if(lock_handle!=INVALID_HANDLE) FileClose(lock_handle);
     }

   // History that was present earlier in this session is gone: stop entries.
   void LatchHistoryLoss(const string halt_reason)
     {
      if(!m_initialized) return;
      m_session_halt=true;
      WriteKillSwitch(halt_reason);
     }

   // An empty ledger means zero exposure only for an account whose explicit
   // setup committed and which has shown no activity of any kind since.
   bool EmptyLedgerProven(string &reason)
     {
      STR1_AccountIdentity identity;
      STR1_ReadAccountIdentity(identity);
      STR1_SetupRecord audit;
      datetime intent_time=0;
      if(STR1_SetupEvidence(m_paths,identity,audit,intent_time,reason)!=
         STR1_SETUP_EVIDENCE_COMMITTED)
         return false;
      // Marker files only: a HALT being raised right now is already latched in
      // memory and must still be able to reach the empty ledger.
      if(MarkerPresentOrUnknown(m_kill_path) || MarkerPresentOrUnknown(m_halt_path))
        {
         reason="HALT_ACTIVE_WITHOUT_LEDGER_HISTORY";
         return false;
        }
      if(!FileIsExist(m_paths.journal,FILE_COMMON))
        {
         reason="PENDING_JOURNAL_MISSING";
         return false;
        }
      int journal=INVALID_HANDLE;
      for(int attempt=0;attempt<STR1_FILE_LOCK_ATTEMPTS && journal==INVALID_HANDLE;attempt++)
         journal=FileOpen(m_paths.journal,FILE_READ|FILE_BIN|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ);
      if(journal==INVALID_HANDLE)
        {
         reason="PENDING_JOURNAL_UNREADABLE";
         return false;
        }
      ulong journal_size=FileSize(journal);
      FileClose(journal);
      if(journal_size!=0)
        {
         reason="PENDING_JOURNAL_HAS_HISTORY";
         return false;
        }
      return STR1_BrokerShowsNoActivitySince(intent_time,reason);
     }

   // New exposure needs valid setup evidence that also fits the ledger.
   // Reading, reconciling, cancelling and releasing do not depend on it.
   bool SetupAllowsNewExposure(string &reason)
     {
      STR1_AccountIdentity identity;
      STR1_ReadAccountIdentity(identity);
      STR1_SetupRecord audit;
      datetime intent_time=0;
      if(STR1_SetupEvidence(m_paths,identity,audit,intent_time,reason)!=
         STR1_SETUP_EVIDENCE_COMMITTED)
        {
         reason="NEW_EXPOSURE_BLOCKED "+reason;
         return false;
        }
      if(m_first_event>0 && m_first_event<intent_time)
        {
         reason="NEW_EXPOSURE_BLOCKED SETUP_AUDIT_IS_NEWER_THAN_LEDGER_HISTORY";
         return false;
        }
      datetime now=STR1_ServerTime();
      if(now<=0 || now<m_newest_event || now<audit.server_time)
        {
         reason="NEW_EXPOSURE_BLOCKED EVENT_TIME_BEFORE_PERSISTED_HISTORY";
         return false;
        }
      if(m_ledger_witness.State()!=STR1_WITNESS_OK)
        {
         reason="NEW_EXPOSURE_BLOCKED LEDGER_"+m_witness_note;
         return false;
        }
      return true;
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
      destination.release_event=source.release_event;
      destination.release_prior_state=source.release_prior_state;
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

   int FindActiveSymbolReservation(STR1_Reservation &rows[],const string symbol)
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].state!=STR1_RESERVATION_RELEASED && rows[i].symbol==symbol)
            return i;
      return -1;
     }

   bool ApplyLedgerLine(const string line,STR1_Reservation &rows[],string &reason)
     {
      string fields[];
      ushort separator=(ushort)StringGetCharacter("|",0);
      int count=StringSplit(line,separator,fields);
      if(count!=14 || fields[0]!=STR1_RISK_LEDGER_SCHEMA)
        {
         reason="LEDGER_ROW_SCHEMA_OR_WIDTH_INVALID";
         return false;
        }

      string action=fields[1];
      string intent_id=fields[2];
      if(!STR1_IsSafeToken(intent_id,6,48))
        {
         reason="LEDGER_INTENT_ID_INVALID";
         return false;
        }

      int index=FindReservation(rows,intent_id);
      if(action=="RESERVE")
        {
         // An intent ID is never reusable, even after RELEASE.
         if(index>=0 || ArraySize(rows)>=STR1_RISK_MAX_LEDGER_ROWS)
           {
            reason="LEDGER_DUPLICATE_INTENT_OR_CAPACITY_EXCEEDED";
            return false;
           }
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
         row.created_at=(datetime)StringToInteger(fields[12]);
         row.updated_at=row.created_at;
         row.position_identifier=(ulong)StringToInteger(fields[13]);
         row.release_event="";
         row.release_prior_state=-1;
         if(row.magic_number==0 ||
            fields[5]!=(string)row.magic_number ||
            !MathIsValidNumber(row.risk_currency) || row.risk_currency<=0.0 ||
            !MathIsValidNumber(row.margin_currency) || row.margin_currency<=0.0 ||
            !MathIsValidNumber(row.approved_volume) || row.approved_volume<=0.0 ||
            !STR1_IsSafeToken(row.strategy_id,3,32) ||
            !STR1_IsSafeToken(row.symbol,3,32) ||
            !STR1_IsSafeToken(row.risk_policy_id,3,32) ||
            !STR1_IsSafeToken(row.risk_policy_fingerprint,1,24) ||
            !STR1_IsSafeToken(row.intent_fingerprint,1,24) ||
            row.created_at<=0 ||
            fields[12]!=StringFormat("%I64d",(long)row.created_at) ||
            fields[13]!="0")
           {
            reason="LEDGER_RESERVATION_FIELDS_INVALID";
            return false;
           }
         int n=ArraySize(rows);
         if(ArrayResize(rows,n+1)!=n+1)
           {
            reason="LEDGER_MEMORY_ALLOCATION_FAILED";
            return false;
           }
         CopyReservation(rows[n],row);
         NoteEventTime(row.created_at);
         return true;
        }

      if(index<0)
        {
         reason="LEDGER_STATE_EVENT_WITHOUT_RESERVATION";
         return false;
        }

      // All identity/risk fields are immutable across lifecycle events. Reject
      // tampered or partially rewritten rows instead of silently trusting them.
      if(fields[3]!=rows[index].strategy_id ||
         fields[4]!=rows[index].symbol ||
         fields[5]!=(string)rows[index].magic_number ||
         fields[6]!=DoubleToString(rows[index].risk_currency,8) ||
         fields[7]!=DoubleToString(rows[index].margin_currency,8) ||
         fields[8]!=DoubleToString(rows[index].approved_volume,8) ||
         fields[9]!=rows[index].risk_policy_id ||
         fields[10]!=rows[index].risk_policy_fingerprint ||
         fields[11]!=rows[index].intent_fingerprint)
        {
         reason="LEDGER_IMMUTABLE_RESERVATION_FIELDS_CHANGED";
         return false;
        }

      datetime event_time=(datetime)StringToInteger(fields[12]);
      ulong event_position_id=(ulong)StringToInteger(fields[13]);
      if(event_time<=0 ||
         fields[12]!=StringFormat("%I64d",(long)event_time) ||
         event_time<rows[index].updated_at ||
         fields[13]!=(string)event_position_id)
        {
         reason="LEDGER_EVENT_TIMESTAMP_INVALID_OR_NONMONOTONIC";
         return false;
        }
      if(rows[index].position_identifier>0 &&
         event_position_id!=rows[index].position_identifier)
        {
         reason="LEDGER_POSITION_IDENTIFIER_CHANGED";
         return false;
        }

      ENUM_STR1_RESERVATION_STATE prior_state=rows[index].state;
      if(action=="SUBMITTED")
        {
         if(prior_state!=STR1_RESERVATION_RESERVED || event_position_id!=0)
           {
            reason="LEDGER_INVALID_SUBMITTED_TRANSITION";
            return false;
           }
         rows[index].state=STR1_RESERVATION_SUBMITTED;
        }
      else if(action=="UNKNOWN")
        {
         if(prior_state!=STR1_RESERVATION_SUBMITTED &&
            prior_state!=STR1_RESERVATION_UNKNOWN &&
            prior_state!=STR1_RESERVATION_VISIBLE &&
            prior_state!=STR1_RESERVATION_CLOSING)
           {
            reason="LEDGER_INVALID_UNKNOWN_TRANSITION";
            return false;
           }
         rows[index].state=STR1_RESERVATION_UNKNOWN;
        }
      else if(action=="VISIBLE")
        {
         if((prior_state!=STR1_RESERVATION_SUBMITTED &&
             prior_state!=STR1_RESERVATION_UNKNOWN &&
             prior_state!=STR1_RESERVATION_CLOSING) ||
            event_position_id==0)
           {
            reason="LEDGER_INVALID_VISIBLE_TRANSITION";
            return false;
           }
         rows[index].state=STR1_RESERVATION_VISIBLE;
        }
      else if(action=="CLOSING")
        {
         if((prior_state!=STR1_RESERVATION_VISIBLE &&
             prior_state!=STR1_RESERVATION_UNKNOWN) ||
            event_position_id==0)
           {
            reason="LEDGER_INVALID_CLOSING_TRANSITION";
            return false;
           }
         rows[index].state=STR1_RESERVATION_CLOSING;
        }
      else if(action=="RELEASE")
        {
         bool pre_submission_release=(prior_state==STR1_RESERVATION_RESERVED ||
                                      prior_state==STR1_RESERVATION_SUBMITTED);
         bool flat_position_release=(prior_state==STR1_RESERVATION_VISIBLE ||
                                     prior_state==STR1_RESERVATION_CLOSING ||
                                     prior_state==STR1_RESERVATION_UNKNOWN) &&
                                    rows[index].position_identifier>0 &&
                                    event_position_id==rows[index].position_identifier;
         if((!pre_submission_release && !flat_position_release) ||
            (pre_submission_release && event_position_id!=0))
           {
            reason="LEDGER_INVALID_RELEASE_TRANSITION_OR_POSITION_ID";
            return false;
           }
         rows[index].release_event="RELEASE";
         rows[index].release_prior_state=(int)prior_state;
         rows[index].state=STR1_RESERVATION_RELEASED;
        }
      else if(action=="RELEASE_PENDING")
        {
         // Pending risk can be released only after the execution adapter has
         // independently reconciled the exact history order as terminal and
         // proven that it produced no deals and no live position.
         if((prior_state!=STR1_RESERVATION_SUBMITTED &&
             prior_state!=STR1_RESERVATION_UNKNOWN) ||
            rows[index].position_identifier!=0 || event_position_id!=0)
           {
            reason="LEDGER_PENDING_RELEASE_REQUIRES_SUBMITTED_OR_UNKNOWN_WITHOUT_POSITION";
            return false;
           }
         rows[index].release_event="RELEASE_PENDING";
         rows[index].release_prior_state=(int)prior_state;
         rows[index].state=STR1_RESERVATION_RELEASED;
        }
      else
        {
         reason="LEDGER_UNKNOWN_EVENT_TYPE";
         return false;
        }
      rows[index].updated_at=event_time;
      rows[index].position_identifier=event_position_id;
      NoteEventTime(event_time);
      return true;
     }

   // Refuses rather than repairs. A failed load never lowers a known HALT.
   bool LoadLedger(const int ledger_handle,STR1_Reservation &rows[],string &reason)
     {
      reason="";
      bool halt_before=m_persistent_halt;
      ArrayResize(rows,0);
      bool loaded=ReplayLedger(ledger_handle,rows,reason);
      if(m_ledger_witness.State()==STR1_WITNESS_CONTRADICTS && !m_session_halt)
        {
         // Still read, reconciled and cancelled, but never traded on again.
         m_session_halt=true;
         WriteKillSwitch("LEDGER_REPLACED_OR_ROLLED_BACK");
        }
      if(loaded) return true;
      m_persistent_halt=(m_persistent_halt || halt_before);
      ArrayResize(rows,0);
      return false;
     }

   bool ReplayLedger(const int ledger_handle,STR1_Reservation &rows[],string &reason)
     {
      m_persistent_halt=false;
      m_first_event=0;
      m_newest_event=0;
      m_last_halt_event=0;
      ulong size=FileSize(ledger_handle);
      if(size<m_ledger_size_seen)
        {
         reason=STR1_CLASS_MISSING+"LEDGER_SHRANK_DURING_SESSION";
         LatchHistoryLoss("LEDGER_SHRANK_DURING_SESSION");
         return false;
        }
      string records[];
      if(!STR1_ReadStrictRecords(ledger_handle,records,reason))
        {
         reason+=" LEDGER";
         return false;
        }
      if(ArraySize(records)==0)
        {
         string detail="";
         if(!EmptyLedgerProven(detail))
           {
            reason=STR1_CLASS_EMPTY_UNPROVEN+"LEDGER "+detail;
            return false;
           }
        }
      datetime last_halt_event=0;
      for(int i=0;i<ArraySize(records);i++)
        {
         string line=records[i];
         int line_number=i+1;
         if(StringFind(line,"STR1HALT1|")==0)
           {
            string halt_fields[];
            ushort separator=(ushort)StringGetCharacter("|",0);
            int count=StringSplit(line,separator,halt_fields);
            if(count!=4 || halt_fields[0]!="STR1HALT1")
              {
               reason=STR1_CLASS_CORRUPT+"LEDGER_CORRUPT_HALT_EVENT_LINE_"+(string)line_number;
               return false;
              }
            datetime event_time=(datetime)StringToInteger(halt_fields[2]);
            if((halt_fields[1]!="HALT" && halt_fields[1]!="CLEAR") ||
               event_time<=0 ||
               halt_fields[2]!=StringFormat("%I64d",(long)event_time) ||
               event_time<last_halt_event ||
               !STR1_IsSafeToken(halt_fields[3],1,64))
              {
               reason=STR1_CLASS_CORRUPT+"LEDGER_CORRUPT_HALT_EVENT_LINE_"+(string)line_number;
               return false;
              }
            last_halt_event=event_time;
            NoteEventTime(event_time);
            m_persistent_halt=(halt_fields[1]=="HALT");
            continue;
           }

         string detail="";
         if(!ApplyLedgerLine(line,rows,detail))
           {
            reason=LedgerLineClass(line)+"LEDGER_CORRUPT_LINE_"+(string)line_number+"_"+detail;
            return false;
           }
        }
      m_last_halt_event=last_halt_event;
      m_ledger_size_seen=size;
      return true;
     }

   void NoteEventTime(const datetime event_time)
     {
      if(m_first_event==0 || event_time<m_first_event) m_first_event=event_time;
      if(event_time>m_newest_event) m_newest_event=event_time;
     }

   // Diagnosis only: every class refuses the ledger.
   string LedgerLineClass(const string line)
     {
      string fields[];
      int count=StringSplit(line,(ushort)StringGetCharacter("|",0),fields);
      if(count>0 && fields[0]!=STR1_RISK_LEDGER_SCHEMA)
         return STR1_CLASS_UNSUPPORTED_SCHEMA;
      if(count==14 && STR1_IsLegacyTimestamp(fields[12]))
         return STR1_CLASS_LEGACY_TIMESTAMP;
      return STR1_CLASS_CORRUPT;
     }

   bool AppendEvent(const int ledger_handle,const string action,
                    const STR1_Reservation &row,const ulong position_id,
                    string &reason)
     {
      reason="";
      // Never write a time that replay would refuse, and never invent one.
      datetime event_time=STR1_ServerTime();
      if(event_time<=0)
        {
         reason="LEDGER_EVENT_SERVER_TIME_UNAVAILABLE";
         return false;
        }
      bool opens_exposure=(action=="RESERVE" || action=="SUBMITTED");
      if(event_time<(opens_exposure?m_newest_event:row.updated_at))
        {
         reason="EVENT_TIME_BEFORE_PERSISTED_HISTORY LEDGER_"+action;
         return false;
        }
      string line=STR1_RISK_LEDGER_SCHEMA+"|"+action+"|"+row.intent_id+"|"+
                  row.strategy_id+"|"+row.symbol+"|"+(string)row.magic_number+"|"+
                  DoubleToString(row.risk_currency,8)+"|"+
                  DoubleToString(row.margin_currency,8)+"|"+
                  DoubleToString(row.approved_volume,8)+"|"+row.risk_policy_id+"|"+
                  row.risk_policy_fingerprint+"|"+row.intent_fingerprint+"|"+
                  // Integer epoch seconds: replay requires exactly this form.
                  // A bare (string)datetime cast renders "YYYY.MM.DD hh:mm:ss",
                  // which replay rejects as corrupt (fault-injection T01/T02).
                  StringFormat("%I64d",(long)event_time)+"|"+(string)position_id;
      if(!FileSeek(ledger_handle,0,SEEK_END))
        {
         reason="LEDGER_APPEND_SEEK_FAILED";
         return false;
        }
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.ledger_append_fail))
        {
         reason="LEDGER_APPEND_WRITE_FAILED_OR_SHORT fault_injected_fail";
         return false;
        }
      if(STR1_FaultTake(g_str1_faults.ledger_short_write))
        {
         // Simulates a torn append: part of the line reaches the file.
         FileWriteString(ledger_handle,StringSubstr(line,0,StringLen(line)/2));
         FileFlush(ledger_handle);
         reason="LEDGER_APPEND_WRITE_FAILED_OR_SHORT fault_injected_short";
         return false;
        }
#endif
      ResetLastError();
      uint written=FileWriteString(ledger_handle,line+"\r\n");
      uint expected=(uint)StringLen(line)+2;
      // A short (torn) append is never treated as durable. The partial bytes
      // make the next replay fail closed (corrupt ledger), never a silent
      // release or reservation loss.
      if(written==0 || written<expected)
        {
         reason="LEDGER_APPEND_WRITE_FAILED_OR_SHORT error="+(string)GetLastError();
         return false;
        }
      // FileFlush returns no status in MQL5; durability beyond the OS buffer
      // cannot be observed from MQL5 and is not assumed by the protocol.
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
      datetime event_time=STR1_ServerTime();
      if(event_time<=0)
        {
         error="HALT_EVENT_SERVER_TIME_UNAVAILABLE";
         return false;
        }
      if(event_time<m_last_halt_event)
        {
         error="EVENT_TIME_BEFORE_PERSISTED_HISTORY HALT_LEDGER_EVENT_NOT_WRITTEN";
         return false;
        }
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.halt_ledger_fail))
        {
         error="HALT_EVENT_APPEND_WRITE_FAILED_OR_SHORT fault_injected";
         return false;
        }
#endif
      string line="STR1HALT1|"+action+"|"+
                  StringFormat("%I64d",(long)event_time)+"|"+reason;
      if(!FileSeek(ledger_handle,0,SEEK_END))
        {
         error="HALT_EVENT_APPEND_SEEK_FAILED";
         return false;
        }
      ResetLastError();
      uint written=FileWriteString(ledger_handle,line+"\r\n");
      if(written==0 || written<(uint)StringLen(line)+2)
        {
         error="HALT_EVENT_APPEND_WRITE_FAILED_OR_SHORT error="+(string)GetLastError();
         return false;
        }
      FileFlush(ledger_handle);
      m_last_halt_event=event_time;
      m_persistent_halt=(action=="HALT");
      return true;
     }

   bool PersistAccountHalt(const int ledger_handle,const string reason,string &error)
     {
      error="";
      // Set the in-memory latch before performing I/O. If persistence fails,
      // this EA instance still denies subsequent risk admissions. The session
      // latch survives every later ledger read; only a completed operator
      // clear in this instance resets it.
      m_session_halt=true;
      m_persistent_halt=true;
      bool marker_written=WriteKillSwitch(reason);
      string ledger_error="";
      bool ledger_written=AppendHaltEvent(ledger_handle,"HALT",reason,ledger_error);
      if(!marker_written && !ledger_written)
        {
         m_persistent_halt=true;
         error="HALT_ACTIVE_IN_MEMORY_ONLY HALT_MARKER_AND_LEDGER_APPEND_BOTH_FAILED "+ledger_error;
         return false;
        }
      if(ledger_written) m_unrecorded_halt="";
      if(!ledger_written) error="HALT_MARKER_WRITTEN_LEDGER_EVENT_MISSING "+ledger_error;
      else if(!marker_written) error="HALT_LEDGER_EVENT_WRITTEN_BOTH_MARKERS_FAILED";
      m_persistent_halt=true;
      return true;
     }

   bool KillSwitchExists()
     {
      return(m_session_halt || m_persistent_halt ||
             MarkerPresentOrUnknown(m_kill_path) ||
             MarkerPresentOrUnknown(m_halt_path));
     }

   // Only "file not found" proves absence. Anything else, such as a folder in
   // the marker's place, counts as HALT.
   bool MarkerPresentOrUnknown(const string path)
     {
      ResetLastError();
      return(FileIsExist(path,FILE_COMMON) || GetLastError()!=ERR_FILE_NOT_EXIST);
     }

   string MarkerRecord(const string reason)
     {
      return "STR1_ACCOUNT_KILL_SWITCH|"+(string)TimeTradeServer()+"|"+reason+"\r\n";
     }

   bool WriteKillSwitch(const string reason)
     {
      string record=MarkerRecord(reason);
      bool primary=false,secondary=false;
#ifdef STR1_FAULT_INJECTION
      bool skip_primary=STR1_FaultTake(g_str1_faults.halt_kill_marker_fail);
      bool skip_secondary=STR1_FaultTake(g_str1_faults.halt_halt_marker_fail);
      if(!skip_primary) primary=WriteMarker(m_kill_path,record);
      if(!skip_secondary) secondary=WriteMarker(m_halt_path,record);
#else
      primary=WriteMarker(m_kill_path,record);
      secondary=WriteMarker(m_halt_path,record);
#endif
      m_unrecorded_halt=(primary || secondary?"":reason);
      if(m_unrecorded_halt!="") // most callers cannot report this themselves
         Print("STR1 HALT ",reason," COULD NOT BE WRITTEN TO EITHER MARKER FILE.",
               " Do not restart this program or trade before halt_sources shows it is stored.");
      return(primary || secondary);
     }

   // The marker's existence is the HALT; its text is only for the operator.
   // Each raise adds a line, so that a clear in progress in another program can
   // tell a new HALT from the one it is clearing. Retried because a reader, a
   // second writer or a clear can hold the file for a moment.
   bool WriteMarker(const string path,const string record)
     {
      for(int attempt=0;attempt<STR1_FILE_LOCK_ATTEMPTS;attempt++)
        {
         if(attempt>0) Sleep(STR1_FILE_LOCK_RETRY_MS);
         ResetLastError();
         int handle=FileOpen(path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
         if(handle==INVALID_HANDLE) continue;
         uint written=(FileSeek(handle,0,SEEK_END)?FileWriteString(handle,record):0);
         FileFlush(handle);
         FileClose(handle);
         if(written>0 && FileIsExist(path,FILE_COMMON)) return true;
        }
      return false;
     }

   // "" only when the marker is proven absent.
   string MarkerContent(const string path)
     {
      if(!MarkerPresentOrUnknown(path)) return "";
      int handle=FileOpen(path,FILE_READ|FILE_BIN|FILE_ANSI|FILE_COMMON|
                          FILE_SHARE_READ|FILE_SHARE_WRITE);
      if(handle==INVALID_HANDLE) return "UNREADABLE";
      string content=MarkerText(handle);
      FileClose(handle);
      return content;
     }

   string MarkerText(const int handle)
     {
      ulong size=FileSize(handle);
      return "PRESENT "+(string)size+" "+(size>0?FileReadString(handle,(int)size):"");
     }

   bool ValidatePolicy(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      if(!STR1_IsSafeToken(policy.policy_id,3,32) ||
         policy.expected_company=="" || policy.expected_server=="" ||
         policy.expected_account_currency=="" || policy.expected_account_login<=0 ||
         policy.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO ||
         policy.max_trade_risk_currency<=0.0 ||
         policy.max_order_volume_lots<=0.0 || policy.max_order_volume_lots>0.01 ||
         policy.max_total_open_risk_currency<=0.0 ||
         policy.max_symbol_open_risk_currency<=0.0 ||
         policy.max_strategy_open_risk_currency<=0.0 ||
         policy.max_margin_use_percent_equity<=0.0 ||
         policy.max_margin_use_percent_equity>4.0 ||
         policy.max_daily_loss_currency<=0.0 ||
         policy.max_open_positions<1 || policy.max_open_positions>2 ||
         policy.commission_reserve_per_lot<0.0 ||
         policy.swap_reserve_per_lot<0.0 ||
         policy.slippage_reserve_per_lot<0.0 ||
         policy.other_fee_reserve_per_lot<0.0 ||
         policy.max_entry_deviation_points<0 ||
         !MathIsValidNumber(policy.max_trade_risk_currency) ||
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
      // The five live ACCOUNT_* values, read in one place (STR1_SetupAudit.mqh).
      STR1_AccountIdentity account;
      STR1_ReadAccountIdentity(account);
      return account.company==policy.expected_company &&
             account.server==policy.expected_server &&
             account.currency==policy.expected_account_currency &&
             account.login==policy.expected_account_login &&
             account.trade_mode==policy.expected_account_mode;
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
         (intent.entry_kind!=STR1_ENTRY_MARKET && intent.entry_kind!=STR1_ENTRY_STOP_LIMIT) ||
         (intent.entry_kind==STR1_ENTRY_MARKET &&
          (intent.pending_trigger_price!=0.0 || intent.pending_limit_price!=0.0 ||
           intent.pending_expiration!=0)) ||
         (intent.entry_kind==STR1_ENTRY_STOP_LIMIT &&
          (!MathIsValidNumber(intent.pending_trigger_price) ||
           !MathIsValidNumber(intent.pending_limit_price) ||
           intent.pending_trigger_price<=0.0 || intent.pending_limit_price<=0.0 ||
           intent.pending_expiration<=now)) ||
         intent.max_spread_points<=0 ||
         intent.max_quote_age_seconds<1 || intent.max_quote_age_seconds>30 ||
         intent.created_at<=0 || intent.expires_at<=now || intent.expires_at<=intent.created_at)
        {
         reason="INTENT_FIELDS_MISSING_INVALID_OR_EXPIRED";
         return false;
        }
      if(intent.entry_kind==STR1_ENTRY_MARKET && !STR1_MarketEntryEnabled())
        {
         reason="MARKET_ENTRY_DISABLED_IN_THIS_BUILD";
         return false;
        }
      if(intent.entry_kind==STR1_ENTRY_STOP_LIMIT &&
         !STR1_PendingLifetimeAllowed(intent.pending_expiration,now))
        {
         reason="PENDING_LIFETIME_ABOVE_LIMIT_SECONDS_"+(string)STR1_MAX_PENDING_LIFETIME_SECONDS;
         return false;
        }
      // Rejected here, before any reservation, quote or broker call.
      if(intent.entry_kind==STR1_ENTRY_STOP_LIMIT &&
         !STR1_StopLimitGeometryValid(intent.side,intent.pending_trigger_price,
                                      intent.pending_limit_price,intent.stop_loss_price,
                                      intent.take_profit_price,reason))
         return false;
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

   bool MeasureAccountExposure(STR1_Reservation &rows[],const STR1_RiskPolicy &policy,
                               const string proposed_symbol,const string proposed_strategy,
                               double &total_risk,double &symbol_risk,
                               double &strategy_risk,double &margin_used,
                               int &open_position_count,string &reason)
     {
      reason="";
      total_risk=0.0;
      symbol_risk=0.0;
      strategy_risk=0.0;
      margin_used=AccountInfoDouble(ACCOUNT_MARGIN);
      open_position_count=0;

      bool matched[];
      if(ArrayResize(matched,ArraySize(rows))!=ArraySize(rows))
        {
         reason="EXPOSURE_MATCH_ARRAY_ALLOCATION_FAILED";
         return false;
        }
      ArrayInitialize(matched,false);

      // Pending orders are deliberately not sized/reconciled by core v0.1.
      // Any pending order blocks new exposure until its owner reconciles it.
      if(OrdersTotal()>0)
        {
         reason="PENDING_ORDER_PRESENT_REQUIRES_RECONCILIATION";
         return false;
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
         long exposure_age=(long)TimeTradeServer()-(long)exposure_tick.time;
         if(exposure_age<0 || exposure_age>30)
           {
            reason="EXISTING_POSITION_QUOTE_STALE_"+symbol;
            return false;
           }
         double mark=(pos_type==POSITION_TYPE_BUY?exposure_tick.bid:exposure_tick.ask);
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
            open_position_count++;
           }
         else
           {
            total_risk+=actual_risk;
            if(symbol==proposed_symbol) symbol_risk+=actual_risk;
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

   // How one deal of the day counts. MetaQuotes documents the deal types but
   // not which one a broker uses for a rebate or a fee, so outside a trade only
   // a deduction counts: a credit can never make room for another trade.
   //   trade      profit, commission, swap and fee, with their sign
   //   deduction  fees, interest, tax, dividends, corrections: only if negative
   //   cash       deposits, withdrawals, credit, bonus: never
   // False for anything else. A cancelled trade is one of those: its result is
   // taken back by a separate balance entry that looks like a cash movement.
   bool CountDailyDeal(const long type,const double amount,
                       double &trading,double &deductions,double &not_counted)
     {
      switch((int)type)
        {
         case DEAL_TYPE_BUY:
         case DEAL_TYPE_SELL:
            trading+=amount;
            return true;
         case DEAL_TYPE_BALANCE:
         case DEAL_TYPE_CREDIT:
         case DEAL_TYPE_BONUS:
            not_counted+=amount;
            return true;
         case DEAL_TYPE_CHARGE:
         case DEAL_TYPE_CORRECTION:
         case DEAL_TYPE_COMMISSION:
         case DEAL_TYPE_COMMISSION_DAILY:
         case DEAL_TYPE_COMMISSION_MONTHLY:
         case DEAL_TYPE_COMMISSION_AGENT_DAILY:
         case DEAL_TYPE_COMMISSION_AGENT_MONTHLY:
         case DEAL_TYPE_INTEREST:
         case DEAL_DIVIDEND:
         case DEAL_DIVIDEND_FRANKED:
         case DEAL_TAX:
            if(amount<0.0) deductions+=amount; else not_counted+=amount;
            return true;
        }
      return false;
     }

   // Result of the broker-server calendar day so far, read afresh from the
   // terminal's history each time; nothing is remembered across a restart. A
   // deal the terminal does not show cannot be counted.
   bool CalculateDailyNetPnl(double &daily_net,string &reason)
     {
      reason="";
      daily_net=0.0;
      datetime now=TimeTradeServer();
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
      if(!HistorySelect(day_start,now+60))
        {
         reason="TODAY_DEAL_HISTORY_UNAVAILABLE error="+(string)GetLastError();
         return false;
        }
      double trading=0.0,deductions=0.0,not_counted=0.0;
      int total=HistoryDealsTotal();
      for(int i=0;i<total;i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="DAILY_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         // Checked reads: a failed plain read returns 0, which means "buy deal".
         long type=-1;
         double profit=0.0,commission=0.0,swap=0.0,fee=0.0;
         if(!HistoryDealGetInteger(deal,DEAL_TYPE,type) ||
            !HistoryDealGetDouble(deal,DEAL_PROFIT,profit) ||
            !HistoryDealGetDouble(deal,DEAL_COMMISSION,commission) ||
            !HistoryDealGetDouble(deal,DEAL_SWAP,swap) ||
            !HistoryDealGetDouble(deal,DEAL_FEE,fee))
           {
            reason="DAILY_HISTORY_DEAL_READ_FAILED";
            return false;
           }
         if(!CountDailyDeal(type,profit+commission+swap+fee,trading,deductions,not_counted))
           {
            reason=string(STR1_DAILY_UNCLASSIFIED)+" type="+(string)type;
            return false;
           }
        }
      double floating=AccountInfoDouble(ACCOUNT_PROFIT);
      daily_net=trading+deductions+floating;
      if(!MathIsValidNumber(daily_net) || !MathIsValidNumber(not_counted))
        {
         reason="DAILY_NET_PNL_NONFINITE";
         return false;
        }
      if(not_counted!=0.0)
         Print("STR1 DAILY RESULT trades=",DoubleToString(trading,2),
               " deductions=",DoubleToString(deductions,2),
               " open=",DoubleToString(floating,2),
               " cash_and_credits_not_counted=",DoubleToString(not_counted,2));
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
      if(FindActiveSymbolReservation(rows,intent.symbol)>=0)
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

   bool ReadAccountPolicyBinding(string &fingerprint,string &policy_id,string &reason)
     {
      fingerprint="";
      policy_id="";
      reason="";
      string strict_line="",strict_reason="";
      if(!STR1_ReadSingleRecordFile(m_policy_path,strict_line,strict_reason))
        {
         reason="ACCOUNT_POLICY_BINDING_READ_FAILED "+strict_reason;
         return false;
        }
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
      if(count!=3 || fields[0]!="STR1POLICY1" ||
         !STR1_IsSafeToken(fields[1],1,24) ||
         !STR1_IsSafeToken(fields[2],3,32))
        {
         reason="ACCOUNT_POLICY_BINDING_SCHEMA_OR_CONTENT_INVALID";
         return false;
        }
      fingerprint=fields[1];
      policy_id=fields[2];
      return true;
     }

   bool WriteAccountPolicyBinding(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      string line="STR1POLICY1|"+PolicyFingerprint(policy)+"|"+policy.policy_id;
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
      if(!ReadAccountPolicyBinding(saved_fingerprint,saved_policy_id,read_reason) ||
         saved_fingerprint!=PolicyFingerprint(policy) ||
         saved_policy_id!=policy.policy_id)
        {
         reason="ACCOUNT_POLICY_BINDING_READBACK_FAILED "+read_reason;
         return false;
        }
      return true;
     }

   // Compares only. A missing binding is always refused here: the first binding
   // is created solely by the owner's setup tool (STR1_PolicySetup.mqh).
   bool ValidateAccountPolicyBinding(const STR1_RiskPolicy &policy,string &reason)
     {
      reason="";
      if(FileIsExist(m_policy_path,FILE_COMMON))
        {
         string saved_fingerprint="",saved_policy_id="";
         if(!ReadAccountPolicyBinding(saved_fingerprint,saved_policy_id,reason))
            return false;
         if(saved_fingerprint!=PolicyFingerprint(policy) ||
            saved_policy_id!=policy.policy_id)
           {
            reason="ACCOUNT_RISK_POLICY_MISMATCH_REQUIRES_EXPLICIT_REBIND";
            return false;
           }
         return true;
        }

      reason="ACCOUNT_RISK_POLICY_BINDING_MISSING";
      return false;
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
                         string &reason,const double recorded_fill=0.0)
     {
      reason="";
      if(position_id==0)
        {
         reason="POSITION_IDENTIFIER_REQUIRED_FOR_RELEASE";
         return false;
        }
      if(PositionSelect(symbol))
        {
         reason="SYMBOL_POSITION_STILL_OPEN";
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
            bool expected_exit_reason=(deal_reason==DEAL_REASON_SL ||
                                       deal_reason==DEAL_REASON_TP ||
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
      if(recorded_fill>0.0 && MathAbs(entry_volume-recorded_fill)>step*0.5)
        {
         reason="POSITION_HISTORY_VOLUME_DIFFERS_FROM_RECORDED_FILL";
         return false;
        }
      return true;
     }

public:
   CSTR1AccountRiskGovernor(void)
     {
      m_account_key="";
      m_lock_path="";
      m_ledger_path="";
      m_kill_path="";
      m_halt_path="";
      m_policy_path="";
      m_initialized=false;
      m_persistent_halt=false;
      m_session_halt=false;
      m_unrecorded_halt="";
      m_gate_lock=INVALID_HANDLE;
      m_gate_ledger=INVALID_HANDLE;
      m_gate_refused_intent="";
      m_first_event=0;
      m_newest_event=0;
      m_last_halt_event=0;
      m_ledger_size_seen=0;
      m_witness_note="";
      m_run_opened=false;
      m_chart_id=""; m_chart_symbol=""; m_chart_magic=0; m_chart_risk_percent=0.0;
     }

   bool Init(string &reason)
     {
      reason="";
      if(AccountInfoInteger(ACCOUNT_LOGIN)<=0 ||
         AccountInfoString(ACCOUNT_COMPANY)=="" ||
         AccountInfoString(ACCOUNT_SERVER)=="" ||
         AccountInfoString(ACCOUNT_CURRENCY)=="")
        {
         reason="ACCOUNT_IDENTITY_UNAVAILABLE";
         return false;
        }
      m_account_key=BuildAccountKey();
      string folder="TickScalper\\SharedRisk";
      STR1_BuildSetupPaths("TickScalper",m_account_key,m_paths);
      m_lock_path=folder+"\\"+m_account_key+".lock";
      m_ledger_path=folder+"\\"+m_account_key+".events";
      m_kill_path=folder+"\\"+m_account_key+".kill";
      m_halt_path=folder+"\\"+m_account_key+".halt";
      m_policy_path=folder+"\\"+m_account_key+".policy";
      m_ledger_witness.SetPath(m_paths.witness_ledger);
      m_run.Bind(m_paths.run,m_paths.witness_run);
      m_charts.Bind(m_paths.charts,m_paths.witness_charts);
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      bool ok=LoadLedger(ledger_handle,rows,reason);
      EndTransaction(lock_handle,ledger_handle);
      m_initialized=ok;
      return ok;
     }

   bool IsInitialized(void) { return m_initialized; }

   // Read-only copy of every reservation, released ones included, plus the
   // newest persisted time and the HALT state, all from one locked replay.
   bool GetReservations(STR1_Reservation &rows[],datetime &newest_event,
                        bool &halted,string &reason)
     {
      reason="";
      newest_event=0;
      halted=true;
      ArrayResize(rows,0);
      if(!m_initialized)
        {
         reason="GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      bool ok=LoadLedger(ledger_handle,rows,reason);
      halted=KillSwitchExists();
      EndTransaction(lock_handle,ledger_handle);
      newest_event=m_newest_event;
      return ok;
     }

   // HALT state without a new ledger replay. Unknown marker state is HALT.
   bool IsHaltActive(void) { return(!m_initialized || KillSwitchExists()); }

   // True when a restart would still find the HALT through a marker file.
   bool IsHaltDurable(void)
     {
      return(m_initialized && (FileIsExist(m_kill_path,FILE_COMMON) ||
                               FileIsExist(m_halt_path,FILE_COMMON)));
     }

   // Where the HALT comes from. A latch held only in memory after another
   // program completed the operator clear is reported, never dropped.
   string HaltSources(void)
     {
      if(!m_initialized) return "GOVERNOR_NOT_INITIALIZED";
      string found="";
      if(m_gate_lock==INVALID_HANDLE) // otherwise the ledger was just read
        {
         STR1_Reservation rows[];
         datetime newest=0;
         bool halted=false;
         string ignored="";
         GetReservations(rows,newest,halted,ignored);
        }
      if(MarkerPresentOrUnknown(m_kill_path)) found+=" KILL_MARKER";
      if(MarkerPresentOrUnknown(m_halt_path)) found+=" HALT_MARKER";
      if(m_persistent_halt) found+=" LEDGER";
      if(m_unrecorded_halt!="") found+=" NOT_STORED_ON_DISK";
      if(m_session_halt) found+=" THIS_PROGRAM";
      if(found==" THIS_PROGRAM")
         found+=" CLEARED_ON_DISK_BUT_STILL_HALTED_HERE_RESTART_THIS_PROGRAM";
      return(found==""?"NONE":StringSubstr(found,1));
     }

   // Read-only startup report. Never grants anything by itself.
   bool SetupEvidenceAllowsNewExposure(string &reason)
     {
      if(!m_initialized)
        {
         reason="GOVERNOR_NOT_INITIALIZED";
         return false;
        }
      return SetupAllowsNewExposure(reason);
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
      if(HasActiveReservations(rows) || PositionsTotal()>0 || OrdersTotal()>0)
        {
         reason="POLICY_REBIND_REQUIRES_NO_ACTIVE_RESERVATIONS_POSITIONS_OR_ORDERS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      // Replaces an existing binding only. A first binding needs the setup tool.
      if(!FileIsExist(m_policy_path,FILE_COMMON))
        {
         reason="POLICY_REBIND_REQUIRES_EXISTING_BINDING";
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
      m_session_halt=true;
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
      // Latch locally before lock acquisition or persistence attempts. If both
      // marker writes fail, this instance must still fail closed.
      m_persistent_halt=true;
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,error))
        {
         // HALT is monotonic and cannot add exposure. If the exclusive lock is
         // unavailable, attempt both marker files rather than silently skip
         // the emergency stop; ledger replay will be reconciled on restart.
         bool marker_only=WriteKillSwitch(reason);
         if(marker_only)
           {
            error="EMERGENCY_HALT_MARKER_WRITTEN_LOCK_UNAVAILABLE_LEDGER_EVENT_PENDING"
                  " A_BROKER_REQUEST_MAY_ALREADY_BE_IN_FLIGHT_RECONCILE";
            m_persistent_halt=true;
            return true;
           }
         error="HALT_ACTIVE_IN_MEMORY_ONLY "+error;
         return false;
        }
      STR1_Reservation rows[];
      if(!LoadLedger(ledger_handle,rows,error))
        {
         // LoadLedger resets/replays the ledger latch; restore the emergency
         // in-memory latch before attempting marker-only persistence.
         m_persistent_halt=true;
         bool marker_only=WriteKillSwitch(reason);
         EndTransaction(lock_handle,ledger_handle);
         if(marker_only)
           {
            error="EMERGENCY_HALT_MARKER_WRITTEN_LEDGER_CORRUPT_LEDGER_EVENT_UNAVAILABLE";
            m_persistent_halt=true;
            return true;
           }
         error="HALT_ACTIVE_IN_MEMORY_ONLY "+error;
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
      // What the operator is clearing. Anything newer than this wins.
      string kill_before=MarkerContent(m_kill_path);
      string halt_before=MarkerContent(m_halt_path);
      long ledger_before=FileGetInteger(m_ledger_path,FILE_SIZE,true);
      if(kill_before=="UNREADABLE" || halt_before=="UNREADABLE" || ledger_before<0)
        {
         error="KILL_SWITCH_CLEAR_STATE_UNREADABLE";
         return false;
        }
      STR1_CRASH_POINT(30)
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,error)) return false;
      if((long)FileSize(ledger_handle)!=ledger_before)
        {
         error="KILL_SWITCH_CLEAR_ABORTED_LEDGER_CHANGED_WHILE_WAITING_FOR_LOCK";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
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
      string charts="";
      if(!m_charts.Load(charts,false) && RegisterDamaged(charts))
        {
         error="CANNOT_CLEAR_KILL_SWITCH_CHART_REGISTER_UNUSABLE "+charts;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(UnreviewedLateFills()>0)
        {
         error="CANNOT_CLEAR_KILL_SWITCH_WITH_A_LATE_FILL_NOT_RECONCILED";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(PositionsTotal()>0 || OrdersTotal()>0)
        {
         error="CANNOT_CLEAR_KILL_SWITCH_WHILE_ACCOUNT_HAS_POSITIONS_OR_ORDERS";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      bool ok=CommitOperatorClear(ledger_handle,kill_before,halt_before,error);
      if(!ok) m_persistent_halt=true;
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

private:
   // Order: ledger says HALT, claim both markers, record CLEAR, read it back,
   // look for new markers, reset the latches. A HALT raised at any moment by a
   // program that cannot take the lock therefore survives: either its text is
   // in a claimed marker, which no longer matches, or it made a new marker.
   // Until CLEAR is recorded the ledger itself says HALT, so a stop at any
   // earlier point leaves HALT on disk even with both markers claimed.
   bool CommitOperatorClear(const int ledger_handle,const string kill_before,
                            const string halt_before,string &error)
     {
      STR1_CRASH_POINT(31)
      string detail="";
      if(!m_persistent_halt &&
         !AppendHaltEvent(ledger_handle,"HALT","OPERATOR_CLEAR_STARTED",detail))
        {
         error="KILL_SWITCH_CLEAR_HALT_NOT_RECORDED_FIRST "+detail;
         return false;
        }
      STR1_CRASH_POINT(32)
      bool claimed=ClaimMarker(m_kill_path,kill_before);
      STR1_CRASH_POINT(33)
      claimed=(claimed && ClaimMarker(m_halt_path,halt_before));
      STR1_CRASH_POINT(34)
      if(!claimed)
        {
         RestoreMarkers(kill_before,halt_before);
         error="KILL_SWITCH_CLEAR_ABORTED_NEW_HALT_RAISED_OR_MARKER_NOT_CLAIMED";
         return false;
        }
      if(!AppendHaltEvent(ledger_handle,"CLEAR","OPERATOR_CONFIRMED_CLEAR",detail))
        {
         RestoreMarkers(kill_before,halt_before);
         error="KILL_SWITCH_CLEAR_EVENT_APPEND_FAILED "+detail;
         return false;
        }
      STR1_CRASH_POINT(35)
      STR1_Reservation verified[];
      if(!LoadLedger(ledger_handle,verified,detail) || m_persistent_halt)
        {
         RestoreMarkers(kill_before,halt_before);
         error="KILL_SWITCH_CLEAR_EVENT_READBACK_FAILED "+detail;
         return false;
        }
      if(MarkerPresentOrUnknown(m_kill_path) || MarkerPresentOrUnknown(m_halt_path))
        {
         // The new HALT stays on disk; its own program could not record it.
         AppendHaltEvent(ledger_handle,"HALT","RAISED_DURING_OPERATOR_CLEAR",detail);
         error="KILL_SWITCH_CLEAR_ABORTED_NEW_HALT_RAISED";
         return false;
        }
      STR1_CRASH_POINT(36)
      // Copies of the cleared markers. Nothing reads them, so a leftover is
      // harmless and the next clear replaces it.
      if(kill_before!="") FileDelete(m_kill_path+".claimed",FILE_COMMON);
      if(halt_before!="") FileDelete(m_halt_path+".claimed",FILE_COMMON);
      m_unrecorded_halt="";
      m_session_halt=false;
      m_persistent_halt=false;
      return true;
     }

   // Takes a marker away only if it still is the one the operator is clearing.
   // Exclusive access to the claimed file proves no writer still has it open.
   bool ClaimMarker(const string path,const string before)
     {
      if(before=="") return !MarkerPresentOrUnknown(path);
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.marker_claim_fail)) return false;
#endif
      string claimed=path+".claimed";
      if(!FileMove(path,FILE_COMMON,claimed,FILE_COMMON|FILE_REWRITE)) return false;
      int handle=FileOpen(claimed,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE) return false;
      string content=MarkerText(handle);
      FileClose(handle);
      return(content==before && !MarkerPresentOrUnknown(path));
     }

   // An abandoned clear puts the markers back. A newer marker is never replaced.
   void RestoreMarkers(const string kill_before,const string halt_before)
     {
      if(kill_before!="") RestoreMarker(m_kill_path);
      if(halt_before!="") RestoreMarker(m_halt_path);
     }

   void RestoreMarker(const string path)
     {
      if(MarkerPresentOrUnknown(path)) return;
      if(!FileMove(path+".claimed",FILE_COMMON,path,FILE_COMMON) &&
         !MarkerPresentOrUnknown(path))
         WriteMarker(path,MarkerRecord("OPERATOR_CLEAR_NOT_COMPLETED"));
     }

public:
   bool EvaluateAndReserve(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                           STR1_RiskDecision &decision,string &reason)
     {
      m_run_opened=false;
      bool ok=EvaluateUnderRun(intent,policy,decision,reason);
      if(!ok && m_run_opened) EndUnusedRun();
      return ok;
     }

   // The chart this program trades for, from its inputs. Writes nothing. The
   // chart's starting equity is written with its first evaluation and stays.
   bool UseChart(const string chart_id,const string symbol,const ulong magic,
                 const double risk_percent,string &reason)
     {
      reason="";
      m_chart_id="";
      if(!STR1_IsSafeToken(chart_id,3,40)) reason="CHART_RISK_ID_MUST_BE_3_TO_40_SAFE_CHARACTERS";
      else if(symbol=="" || magic==0) reason="CHART_SYMBOL_OR_MAGIC_MISSING";
      // No upper limit: the owner's input decides. What is left before the loss
      // cap and the owner's currency limits still apply to every trade.
      else if(!MathIsValidNumber(risk_percent) || risk_percent<=0.0)
         reason="RISK_PER_TRADE_MUST_BE_A_NUMBER_ABOVE_0";
      if(reason!="") return false;
      m_chart_id=chart_id; m_chart_symbol=symbol; m_chart_magic=magic;
      m_chart_risk_percent=risk_percent;
      return true;
     }

   // For the log and the confirmation dialog.
   string RunStatus(void)
     {
      int lock=INVALID_HANDLE,ledger=INVALID_HANDLE;
      string reason="";
      STR1_Reservation rows[];
      if(!BeginTransaction(lock,ledger,reason)) return "UNKNOWN "+reason;
      bool ok=(LoadLedger(ledger,rows,reason) && m_run.Eligible(ArraySize(rows)>0,reason));
      EndTransaction(lock,ledger);
      return(ok?"NEW_ORDER_POSSIBLE_IN_THIS_START":"NO_NEW_ORDER "+reason);
     }

   string ChartStatus(void)
     {
      int lock=INVALID_HANDLE;
      string reason="",text="";
      if(!m_initialized || !AcquireLock(lock,reason)) return "UNKNOWN "+reason;
      bool ok=m_charts.Load(reason);
      double sum=0.0;
      for(int i=0;i<m_charts.Count();i++)
        {
         STR1_Chart c; m_charts.Get(i,c);
         double cap=c.start_equity*c.cap_percent/100.0;
         sum+=cap;
         text+=" ["+c.id+" "+c.symbol+" magic="+(string)c.magic+" start_equity="+DoubleToString(c.start_equity,2)+
               " loss_cap="+DoubleToString(cap,2)+(c.capped?" CAPPED":"")+"]";
        }
      FileClose(lock);
      if(!ok) return "UNUSABLE "+reason+text;
      return "charts="+(string)m_charts.Count()+text+
             " combined_loss_caps_of_all_charts="+DoubleToString(sum,2);
     }

   // Compares every registered chart with its loss cap, whatever the inputs of
   // this program say. At the cap: recorded, HALT raised. Sends nothing.
   int CheckChartLossCaps(string &detail)
     {
      detail="";
      int lock=INVALID_HANDLE;
      if(!m_initialized) { detail="GOVERNOR_NOT_INITIALIZED"; return STR1_CAP_UNKNOWN; }
      if(!AcquireLock(lock,detail)) return STR1_CAP_UNKNOWN;
      string reason="",halt="";
      bool loaded=m_charts.Load(reason,false);
      int result=(loaded?STR1_CAP_NONE:STR1_CAP_UNKNOWN);
      if(!loaded)
        {
         detail="CHART_REGISTER "+reason;
         if(RegisterDamaged(reason)) halt="CHART_REGISTER_UNUSABLE";
        }
      for(int i=0;i<m_charts.Count();i++)
        {
         STR1_Chart c; m_charts.Get(i,c);
         double net=0.0,cap=c.start_equity*c.cap_percent/100.0;
         bool measured=MeasureChart(c,net,reason);
         detail+=(detail==""?"":"; ")+c.id+(measured?" net="+DoubleToString(net,2):" "+reason)+
                 " cap=-"+DoubleToString(cap,2);
         if(measured && net<=-cap && !c.capped)
           {
            c.capped=true;
            string write="";
            if(!m_charts.WriteCap(c.id,net,write)) detail+=" CAP_NOT_STORED "+write;
            halt="CHART_LOSS_CAP_REACHED";
           }
         if(c.capped) result=STR1_CAP_REACHED;
         else if(!measured)
           {
            if(result!=STR1_CAP_REACHED) result=STR1_CAP_UNKNOWN;
            if(halt=="") halt=ChartHaltReason(reason);
           }
         else if(result==STR1_CAP_NONE) result=STR1_CAP_BELOW;
        }
      bool new_late=TrackClosedPositions(detail);
      bool late=(UnreviewedLateFills()>0);
      detail+=OpenAfterClose();
      FileClose(lock);
      if(halt!="" && (!KillSwitchExists() || halt=="CHART_LOSS_CAP_REACHED"))
        {
         string error="";
         if(!EnableMasterKillSwitch(halt,error)) detail+=" HALT_NOT_STORED "+error;
        }
      if(new_late || (late && !IsHaltDurable()))
        {
         string error="";
         if(!EnableMasterKillSwitch("LATE_FILL_AFTER_CAP_CLOSE",error)) detail+=" HALT_NOT_STORED "+error;
        }
      return result;
     }

   // The next own position of a capped chart that may be closed now. On success
   // the request is on record and the account lock is HELD until EndCapClose.
   bool BeginCapClose(ulong &ticket,ulong &magic,string &detail)
     {
      detail="";
      ticket=0; magic=0;
      if(!m_initialized || m_gate_lock!=INVALID_HANDLE || !AcquireLock(m_gate_lock,detail)) return false;
      string reason="";
      m_charts.Load(reason,false);
      datetime now=STR1_ServerTime();
      for(int p=0;p<PositionsTotal() && ticket==0;p++)
        {
         ulong candidate=PositionGetTicket(p);
         if(candidate==0) { detail+=" POSITION_NOT_READABLE"; continue; }
         ulong position=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         STR1_Chart c;
         if(!m_charts.Get(m_charts.FindUnit(PositionGetString(POSITION_SYMBOL),
                                            (ulong)PositionGetInteger(POSITION_MAGIC)),c) || !c.capped) continue;
         STR1_CapClose last;
         if(m_charts.GetClose(position,last))
           {
            // Owner policy: one closing request per position, whatever became of
            // it. Only a request that never left this program is made again.
            if(!last.not_sent) continue; // reported by CheckChartLossCaps
            long wait=MathMin(300,(long)(10*MathPow(2,MathMin(last.attempts-1,5))));
            if((long)now-(long)last.last<wait) { detail+=" WAITING_BEFORE_NEXT_CLOSE position="+(string)position; continue; }
           }
         // A late fill can come under a position number of its own. It is not a
         // new position to close, but more of one that had its request already.
         bool known=true;
         if(m_charts.FindExposure(position)>=0 && !m_charts.HasClose(position) && IsLate(position)) continue;
         if(OriginOf(position,m_charts.Find(c.id),known)!=0) continue;
         if(!known) { detail+=" OPENING_DEAL_UNKNOWN_NOT_CLOSED_CLOSE_BY_HAND position="+(string)position; continue; }
         string write="";
         // What the one request is meant to close. Anything above it is late.
         STR1_Exposure held;
         if(!ReadExposure(position,held)) detail+=" POSITION_NOT_READABLE";
         held.entered=MathMax(held.entered,held.exited+held.open);
         if(!m_charts.WriteExposure(c.id,held,"BASELINE",write)) detail+=" VOLUME_NOT_ON_RECORD "+write;
         if(!m_charts.WriteClose(c.id,position,true,0,write)) detail+=" CLOSE_NOT_ON_RECORD "+write;
         ticket=candidate; magic=c.magic;
         m_cap_chart=c.id; m_cap_position=position;
        }
      if(ticket!=0) return true;
      EndBrokerSubmission();
      return false;
     }

   // answered: the outcome of the request is known.
   void EndCapClose(const bool answered,const uint retcode)
     {
      string ignored="";
      if(answered) m_charts.WriteClose(m_cap_chart,m_cap_position,false,retcode,ignored);
      EndBrokerSubmission();
     }

private:
   // Open positions whose one closing request is used up. Shown at every check,
   // also after a restart and by a start that may not close, until they are gone.
   string OpenAfterClose(void)
     {
      string text="";
      for(int p=0;p<PositionsTotal();p++)
        {
         if(PositionGetTicket(p)==0) continue;
         STR1_CapClose last;
         ulong position=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if(!m_charts.GetClose(position,last) || last.not_sent) continue;
         bool executed=(last.retcode==TRADE_RETCODE_DONE || last.retcode==TRADE_RETCODE_DONE_PARTIAL);
         text+=(!last.answered?" CLOSE_OUTCOME_UNCERTAIN":(executed?" CLOSE_NOT_COMPLETE":" CLOSE_REFUSED"))+
               "_NOT_REPEATED_CLOSE_BY_HAND position="+(string)position+
               (last.answered?" retcode="+(string)last.retcode:"");
        }
      for(int i=0;i<m_charts.CountExposures();i++)
        {
         STR1_Exposure e; m_charts.GetExposure(i,e);
         if(!e.late || e.reviewed) continue;
         text+=(e.open>0.0?" LATE_FILL_OPEN_NOT_REPEATED_CLOSE_BY_HAND":" LATE_FILL_RECORDED_OWNER_RECONCILIATION_REQUIRED")+
               " position="+(string)e.position+(e.origin!=e.position?" of_closed_position="+(string)e.origin:"")+
               " entered="+DoubleToString(e.entered,3)+" exited="+DoubleToString(e.exited,3)+" open="+DoubleToString(e.open,3);
        }
      return text;
     }

   bool RegisterDamaged(const string reason)
     {
      return(StringFind(reason,STR1_CLASS_CORRUPT)>=0 || StringFind(reason,STR1_CLASS_MISSING)>=0 ||
             StringFind(reason,STR1_CLASS_INCOMPLETE_TAIL)>=0 || StringFind(reason,STR1_CLASS_EMPTY_UNPROVEN)>=0);
     }
   bool IsLate(const ulong position)
     { STR1_Exposure e; return(m_charts.GetExposure(m_charts.FindExposure(position),e) && e.late); }
   int UnreviewedLateFills(void)
     {
      int n=0;
      for(int i=0;i<m_charts.CountExposures();i++)
        { STR1_Exposure e; m_charts.GetExposure(i,e); if(e.late && !e.reviewed) n++; }
      return n;
     }

   // What the broker shows of one position now. False: the open positions could
   // not be read. A history that is unavailable counts as nothing seen.
   bool ReadExposure(const ulong position,STR1_Exposure &e)
     {
      ZeroMemory(e);
      e.position=position; e.origin=position;
      if(HistorySelectByPosition(position))
         for(int i=0;i<HistoryDealsTotal();i++)
           {
            ulong deal=HistoryDealGetTicket(i);
            if(deal==0 || (ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=position) continue;
            double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
            if(HistoryDealGetInteger(deal,DEAL_ENTRY)==DEAL_ENTRY_IN) e.entered+=volume;
            else e.exited+=volume;
           }
      for(int p=0;p<PositionsTotal();p++)
        {
         if(PositionGetTicket(p)==0) return false;
         if((ulong)PositionGetInteger(POSITION_IDENTIFIER)==position) e.open+=PositionGetDouble(POSITION_VOLUME);
        }
      return true;
     }

   // Compares a position with what was last recorded of it and records what is
   // new. True: volume appeared that was not there before. Sends nothing.
   bool TrackExposure(const string chart,STR1_Exposure &last,string &detail)
     {
      const double tiny=0.00000001;
      STR1_Exposure e;
      if(!ReadExposure(last.position,e)) { detail+=" POSITION_NOT_READABLE"; return false; }
      e.origin=last.origin;
      e.entered=MathMax(e.entered,last.entered);
      e.exited=MathMax(e.exited,last.exited);
      string kind="";
      if(e.entered>last.entered+tiny) kind="LATE_FILL";
      else if(MathAbs(e.exited-last.exited)<=tiny && MathAbs(e.open-last.open)<=tiny) return false;
      else if(e.exited+e.open>e.entered+tiny) kind="UNEXPLAINED"; // the broker contradicts itself, or a deal is not shown yet
      else if(e.open>last.open+tiny) kind="REOPENED";
      else kind="CHANGE";
      string write="";
      if(!m_charts.WriteExposure(chart,e,kind,write)) detail+=" EXPOSURE_NOT_STORED "+write;
      last=e;
      if(kind=="CHANGE") return false;
      detail+=" NEW_LATE_FILL "+kind+" position="+(string)e.position;
      return true;
     }

   // The closed position of this chart whose order also opened this one; 0: none.
   // known=false: a position of this chart had its close and the opening deal of
   // this one is not shown, so that the question cannot be answered.
   ulong OriginOf(const ulong position,const int chart,bool &known)
     {
      known=true;
      ulong orders[],closed[];
      for(int i=0;i<m_charts.CountCloses();i++)
        {
         STR1_CapClose c; m_charts.GetCloseAt(i,c);
         if(c.chart!=chart || c.not_sent || c.position==position) continue;
         int n=ArraySize(orders); ArrayResize(orders,n+1); ArrayResize(closed,n+1);
         orders[n]=c.position; closed[n]=c.position;
         if(!HistorySelectByPosition(c.position)) { known=false; continue; }
         for(int d=0;d<HistoryDealsTotal();d++)
           {
            ulong deal=HistoryDealGetTicket(d);
            if(deal==0 || HistoryDealGetInteger(deal,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
            n=ArraySize(orders); ArrayResize(orders,n+1); ArrayResize(closed,n+1);
            orders[n]=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER); closed[n]=c.position;
           }
        }
      if(ArraySize(orders)==0) return 0;
      bool opened=false;
      if(HistorySelectByPosition(position))
         for(int d=0;d<HistoryDealsTotal();d++)
           {
            ulong deal=HistoryDealGetTicket(d);
            if(deal==0 || HistoryDealGetInteger(deal,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
            opened=true;
            for(int i=0;i<ArraySize(orders);i++)
               if(orders[i]==(ulong)HistoryDealGetInteger(deal,DEAL_ORDER)) return closed[i];
           }
      if(!opened) known=false;
      return 0;
     }

   // Every position that had its closing request, whether it is still open or not.
   bool TrackClosedPositions(string &detail)
     {
      bool found=false;
      ulong own[]; int chart[];
      for(int p=0;p<PositionsTotal();p++)
        {
         if(PositionGetTicket(p)==0) continue;
         int unit=m_charts.FindUnit(PositionGetString(POSITION_SYMBOL),(ulong)PositionGetInteger(POSITION_MAGIC));
         ulong position=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if(unit<0 || m_charts.HasClose(position) || m_charts.FindExposure(position)>=0) continue;
         int n=ArraySize(own); ArrayResize(own,n+1); ArrayResize(chart,n+1); own[n]=position; chart[n]=unit;
        }
      for(int i=0;i<ArraySize(own);i++)
        {
         bool known=true;
         ulong origin=OriginOf(own[i],chart[i],known);
         if(origin==0) continue;
         STR1_Exposure none; ZeroMemory(none); none.position=own[i]; none.origin=origin;
         STR1_Chart c; m_charts.Get(chart[i],c);
         if(TrackExposure(c.id,none,detail)) found=true;
        }
      for(int i=0;i<m_charts.CountExposures();i++)
        {
         STR1_Exposure e; m_charts.GetExposure(i,e);
         STR1_CapClose close;
         bool used=(m_charts.GetClose(e.position,close) && !close.not_sent);
         if(!used && !e.late) continue;
         if(TrackExposure(m_charts.ExposureChart(i),e,detail)) found=true;
        }
      return found;
     }

   // The broker's whole evidence for one position that a person closed, or that
   // was filled late. Only reads. False with a reason as long as anything is
   // missing or contradicts; the caller then keeps the reservation and the HALT.
   // A position that is merely absent proves nothing here.
   bool GatherCloseEvidence(STR1_Reservation &rows[],const string intent_id,const ulong position,
                            const ulong order,const bool buy,const double recorded_fill,
                            STR1_CloseEvidence &e,string &reason)
     {
      const double tiny=0.00000001;
      e.intent_id=intent_id; e.position=position; e.order=order;
      e.entered=0.0; e.exited=0.0; e.by_hand=0; e.late=false; e.released=false; e.deals=""; e.hash="";
      int index=FindReservation(rows,intent_id);
      if(index<0) { reason="REVIEW_RESERVATION_NOT_FOUND"; return false; }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      if(position==0 || order==0 || row.position_identifier!=position)
        { reason="REVIEW_POSITION_IS_NOT_THE_RECORDED_ONE"; return false; }
      if(!IsHaltDurable()) { reason="REVIEW_NEEDS_A_STORED_HALT"; return false; }
      if(!m_charts.Load(reason)) return false;
      if(m_charts.Unsaved()) { reason="REVIEW_CHART_REGISTER_HAS_UNSAVED_EVENTS"; return false; }
      STR1_Chart chart;
      if(!m_charts.Get(m_charts.FindUnit(row.symbol,row.magic_number),chart)) { reason="REVIEW_CHART_NOT_REGISTERED"; return false; }
      STR1_Exposure seen;
      bool tracked=m_charts.GetExposure(m_charts.FindExposure(position),seen);
      e.late=(tracked && seen.late);
      e.released=(row.state==STR1_RESERVATION_RELEASED);
      if(e.released && !(e.late && !seen.reviewed)) { reason="REVIEW_NOTHING_TO_RECONCILE_RESERVATION_ALREADY_RELEASED"; return false; }
      if(!e.released && row.state!=STR1_RESERVATION_VISIBLE && row.state!=STR1_RESERVATION_UNKNOWN)
        { reason="REVIEW_RESERVATION_STATE_NOT_ELIGIBLE"; return false; }
      for(int i=0;i<m_charts.CountExposures();i++)
        {
         STR1_Exposure other; m_charts.GetExposure(i,other);
         if(other.origin==position && other.position!=position)
           { reason="REVIEW_ORDER_ALSO_OPENED_POSITION_"+(string)other.position; return false; }
        }
      if(PositionSelect(row.symbol) || HasMatchingPositionOrOrder(row.symbol,row.magic_number))
        { reason="REVIEW_POSITION_OR_ORDER_STILL_EXISTS"; return false; }
      double net=0.0;
      if(!MeasureChart(chart,net,reason)) return false;
      datetime now=STR1_ServerTime();
      if(now<=0 || !HistorySelect(0,TimeTradeServer()+86400)) { reason="REVIEW_HISTORY_UNAVAILABLE"; return false; }

      bool order_found=false,filled=false;
      double initial=0.0,unfilled=0.0;
      for(int i=0;i<HistoryOrdersTotal();i++)
        {
         if(HistoryOrderGetTicket(i)!=order) continue;
         long state=HistoryOrderGetInteger(order,ORDER_STATE);
         initial=HistoryOrderGetDouble(order,ORDER_VOLUME_INITIAL);
         unfilled=HistoryOrderGetDouble(order,ORDER_VOLUME_CURRENT);
         filled=(state==ORDER_STATE_FILLED);
         order_found=((filled || state==ORDER_STATE_CANCELED || state==ORDER_STATE_EXPIRED) &&
                      HistoryOrderGetString(order,ORDER_SYMBOL)==row.symbol &&
                      (ulong)HistoryOrderGetInteger(order,ORDER_MAGIC)==row.magic_number);
        }
      if(!order_found) { reason="REVIEW_OPENING_ORDER_NOT_SHOWN_AS_ENDED"; return false; }

      long newest=0,first_entry=0;
      int count=0;
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         long id=0,from=0,entry=-1,type=-1,why=-1,time=0,magic=0;
         double volume=0.0,price=0.0,profit=0.0;
         if(deal==0 || !HistoryDealGetInteger(deal,DEAL_POSITION_ID,id) || !HistoryDealGetInteger(deal,DEAL_ORDER,from) ||
            !HistoryDealGetInteger(deal,DEAL_ENTRY,entry) || !HistoryDealGetInteger(deal,DEAL_TYPE,type) ||
            !HistoryDealGetInteger(deal,DEAL_REASON,why) || !HistoryDealGetInteger(deal,DEAL_TIME,time) ||
            !HistoryDealGetInteger(deal,DEAL_MAGIC,magic) || !HistoryDealGetDouble(deal,DEAL_VOLUME,volume) ||
            !HistoryDealGetDouble(deal,DEAL_PRICE,price) || !HistoryDealGetDouble(deal,DEAL_PROFIT,profit))
           { reason="REVIEW_DEAL_NOT_READABLE"; return false; }
         if((ulong)id!=position)
           {
            if((ulong)from==order) { reason="REVIEW_ORDER_ALSO_OPENED_POSITION_"+(string)id; return false; }
            continue;
           }
         if(++count>100) { reason="REVIEW_TOO_MANY_DEALS"; return false; }
         e.deals+=(count>1?";":"")+(string)deal+":"+(string)from+":"+(string)entry+":"+(string)type+":"+(string)why+":"+
                  DoubleToString(volume,8)+":"+DoubleToString(price,8)+":"+DoubleToString(profit,2)+":"+(string)time;
         e.hash=(string)STR1_Hash64(e.deals+"/"+DoubleToString(initial,8)+"/"+DoubleToString(unfilled,8));
         newest=MathMax(newest,time);
         if(volume<=0.0 || price<=0.0 || HistoryDealGetString(deal,DEAL_SYMBOL)!=row.symbol)
           { reason="REVIEW_DEAL_INVALID "+(string)deal; return false; }
         if(entry==DEAL_ENTRY_IN)
           {
            if((ulong)from!=order || (ulong)magic!=row.magic_number || type!=(buy?DEAL_TYPE_BUY:DEAL_TYPE_SELL))
              { reason="REVIEW_ENTRY_DEAL_NOT_OF_THIS_ORDER "+(string)deal; return false; }
            if(first_entry==0 || time<first_entry) first_entry=time;
            e.entered+=volume;
            continue;
           }
         bool by_hand=(why==DEAL_REASON_CLIENT || why==DEAL_REASON_MOBILE || why==DEAL_REASON_WEB);
         bool proven=(why==DEAL_REASON_SL || why==DEAL_REASON_TP || (why==DEAL_REASON_EXPERT && (ulong)magic==row.magic_number));
         if(entry!=DEAL_ENTRY_OUT || type!=(buy?DEAL_TYPE_SELL:DEAL_TYPE_BUY) || (!by_hand && !proven))
           { reason="REVIEW_EXIT_KIND_NOT_ACCEPTED deal="+(string)deal+" entry="+(string)entry+" reason="+(string)why; return false; }
         if(first_entry==0 || time<first_entry) { reason="REVIEW_EXIT_WITHOUT_EARLIER_ENTRY "+(string)deal; return false; }
         if(by_hand) e.by_hand++;
         e.exited+=volume;
        }
      if(e.entered<=tiny || e.exited<=tiny) { reason="REVIEW_ENTRY_OR_EXIT_DEAL_MISSING"; return false; }
      if(MathAbs(e.entered-e.exited)>tiny) { reason="REVIEW_VOLUME_NOT_FULLY_CLOSED"; return false; }
      if(MathAbs(initial-row.approved_volume)>tiny || unfilled<0.0 || (filled && unfilled>tiny) ||
         MathAbs(e.entered+unfilled-row.approved_volume)>tiny)
        { reason="REVIEW_ORDER_VOLUME_NOT_ACCOUNTED_FOR"; return false; }
      if(e.entered+tiny<recorded_fill) { reason="REVIEW_HISTORY_SHOWS_LESS_THAN_THE_JOURNAL"; return false; }
      if(tracked && (e.entered+tiny<seen.entered || e.exited+tiny<seen.exited))
        { reason="REVIEW_HISTORY_SHOWS_LESS_THAN_WAS_SEEN_BEFORE"; return false; }
      if(tracked && e.entered>seen.entered+tiny)
        { reason="REVIEW_LATE_FILL_NOT_YET_RECORDED"; return false; }
      if(e.by_hand==0 && !e.late) { reason="REVIEW_NOT_NEEDED_NO_EXIT_BY_HAND"; return false; }
      if((long)now-newest<STR1_REVIEW_SETTLE_SECONDS) { reason="REVIEW_TOO_SOON_AFTER_THE_LAST_DEAL"; return false; }
      reason="";
      return true;
     }

   // The decision itself, also a refused one. Bars and control characters would
   // break the record and are replaced.
   bool RecordReview(const STR1_CloseEvidence &e,const string symbol,const ulong magic,
                     const string decision,const string why,string &reason)
     {
      STR1_Chart chart;
      if(!m_charts.Load(reason)) return false;
      if(!m_charts.Get(m_charts.FindUnit(symbol,magic),chart)) { reason="REVIEW_CHART_NOT_REGISTERED"; return false; }
      string text=StringSubstr(why,0,300);
      for(int i=0;i<StringLen(text);i++)
        {
         ushort c=StringGetCharacter(text,i);
         if(c<32 || c>126 || c=='|') StringSetCharacter(text,i,'_');
        }
      return m_charts.WriteReview(chart.id,e,decision,(text==""?"NONE":text),reason);
     }

   string m_cap_chart;
   ulong  m_cap_position;

   string LedgerMark(const int ledger_handle)
     {
      string hash="";
      ulong size=FileSize(ledger_handle);
      return(STR1_HashFilePrefix(ledger_handle,size,hash)?(string)size+":"+hash:"");
     }

   // Refused without a trace in the ledger and without HALT: the run was not
   // used, and the same or a later start may try again. Otherwise it stays open.
   void EndUnusedRun(void)
     {
      int lock=INVALID_HANDLE,ledger=INVALID_HANDLE;
      string reason="";
      STR1_Reservation rows[];
      if(!BeginTransaction(lock,ledger,reason)) return;
      if(LoadLedger(ledger,rows,reason) && !KillSwitchExists())
         m_run.CloseUnused(LedgerMark(ledger),reason);
      EndTransaction(lock,ledger);
     }

   // HALT reasons that a chart measurement can give; "" for a passing problem.
   string ChartHaltReason(const string reason)
     {
      if(StringFind(reason,"FOREIGN_TRADING_ACTIVITY")==0) return "FOREIGN_TRADING_ACTIVITY";
      if(StringFind(reason,STR1_DAILY_UNCLASSIFIED)==0) return STR1_DAILY_UNCLASSIFIED;
      return "";
     }

   // Result of one chart since its start: its finished and open trades with all
   // costs, minus account-level charges. An open profit is not counted, nor are
   // deposits and withdrawals. A trade of no registered chart is reported: some
   // other program or person trades on this account.
   bool MeasureChart(const STR1_Chart &chart,double &net,string &reason)
     {
      reason="";
      net=0.0;
      datetime now=TimeTradeServer();
      // The whole history: the account was unused when it was set up, and the
      // PC clock behind the start time may differ from the times of the deals.
      if(now<=0 || !HistorySelect(0,now+86400))
        { reason="CHART_HISTORY_UNAVAILABLE"; return false; }
      ulong mine[],known[];
      int total=HistoryDealsTotal();
      for(int pass=0;pass<2;pass++)
         for(int i=0;i<total;i++)
           {
            ulong deal=HistoryDealGetTicket(i);
            long type=-1,magic=0,position=0,entry=-1,time=0;
            double profit=0.0,commission=0.0,swap=0.0,fee=0.0;
            if(deal==0 || !HistoryDealGetInteger(deal,DEAL_TYPE,type) ||
               !HistoryDealGetInteger(deal,DEAL_MAGIC,magic) ||
               !HistoryDealGetInteger(deal,DEAL_POSITION_ID,position) ||
               !HistoryDealGetInteger(deal,DEAL_ENTRY,entry) ||
               !HistoryDealGetInteger(deal,DEAL_TIME,time) ||
               !HistoryDealGetDouble(deal,DEAL_PROFIT,profit) ||
               !HistoryDealGetDouble(deal,DEAL_COMMISSION,commission) ||
               !HistoryDealGetDouble(deal,DEAL_SWAP,swap) ||
               !HistoryDealGetDouble(deal,DEAL_FEE,fee))
              { reason="CHART_HISTORY_DEAL_READ_FAILED"; return false; }
            bool trade=(type==DEAL_TYPE_BUY || type==DEAL_TYPE_SELL);
            // Only the opening deal shows whose position it is: a stop-loss
            // exit need not carry the magic number.
            if(pass==0)
              {
               if(!trade || entry!=DEAL_ENTRY_IN) continue;
               int unit=m_charts.FindUnit(HistoryDealGetString(deal,DEAL_SYMBOL),(ulong)magic);
               STR1_Chart owner;
               if(!m_charts.Get(unit,owner)) continue;
               int n=ArraySize(known); ArrayResize(known,n+1); known[n]=(ulong)position;
               if(owner.id==chart.id) { n=ArraySize(mine); ArrayResize(mine,n+1); mine[n]=(ulong)position; }
               continue;
              }
            double amount=profit+commission+swap+fee,charges=0.0,ignored=0.0,sum=0.0;
            if(!CountDailyDeal(type,amount,sum,charges,ignored))
              { reason=string(STR1_DAILY_UNCLASSIFIED)+" type="+(string)type; return false; }
            if((datetime)time>=chart.started) net+=charges;
            if(!trade) continue;
            if(Contains(mine,(ulong)position)) net+=amount;
            else if(!Contains(known,(ulong)position))
              { reason="FOREIGN_TRADING_ACTIVITY deal="+(string)deal; return false; }
           }
      double open=0.0;
      for(int p=0;p<PositionsTotal();p++)
        {
         if(PositionGetTicket(p)==0) { reason="CHART_POSITION_READ_FAILED"; return false; }
         STR1_Chart owner;
         if(!m_charts.Get(m_charts.FindUnit(PositionGetString(POSITION_SYMBOL),
                                            (ulong)PositionGetInteger(POSITION_MAGIC)),owner))
           { reason="FOREIGN_TRADING_ACTIVITY open_position"; return false; }
         if(owner.id==chart.id) open+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
        }
      net+=MathMin(0.0,open);
      if(!MathIsValidNumber(net)) { reason="CHART_RESULT_NONFINITE"; return false; }
      return true;
     }
   bool Contains(const ulong &list[],const ulong value)
     {
      for(int i=0;i<ArraySize(list);i++) if(list[i]==value) return true;
      return false;
     }

   // Registers the chart on its first evaluation and returns the most that one
   // trade may lose: the owner's percentage of the starting equity, but never
   // more than what is left before the cap.
   bool ChartAllowsTrade(const STR1_TradeIntent &intent,double &max_loss,
                         string &halt,string &reason)
     {
      max_loss=0.0;
      halt="";
      if(m_chart_id=="" || intent.symbol!=m_chart_symbol || intent.magic_number!=m_chart_magic)
        { reason="CHART_RISK_SETTINGS_MISSING_OR_NOT_FOR_THIS_ORDER"; return false; }
      if(!m_charts.Load(reason)) return false;
      int index=m_charts.Find(m_chart_id);
      int unit=m_charts.FindUnit(m_chart_symbol,m_chart_magic);
      if(index!=unit)
        {
         reason="CHART_IS_REGISTERED_WITH_OTHER_ID_SYMBOL_OR_MAGIC_START_EQUITY_IS_NOT_RESET";
         return false;
        }
      if(index<0)
        {
         double equity=AccountInfoDouble(ACCOUNT_EQUITY);
         if(PositionsTotal()>0 || OrdersTotal()>0 || !MathIsValidNumber(equity) || equity<=0.0)
           { reason="CHART_START_NEEDS_AN_ACCOUNT_WITHOUT_POSITIONS_AND_ORDERS"; return false; }
         if(!m_charts.WriteStart(m_chart_id,m_chart_symbol,m_chart_magic,equity,reason) ||
            !m_charts.Load(reason)) return false;
         index=m_charts.Find(m_chart_id);
        }
      if(!m_charts.WriteLimit(m_chart_id,m_chart_risk_percent,reason)) return false;
      STR1_Chart chart;
      double net=0.0;
      if(!m_charts.Get(index,chart)) { reason="CHART_REGISTER_WRITE_NOT_VISIBLE"; return false; }
      double cap=chart.start_equity*chart.cap_percent/100.0;
      if(chart.capped) { reason="CHART_REACHED_ITS_LOSS_CAP_EARLIER"; return false; }
      if(!MeasureChart(chart,net,reason)) { halt=ChartHaltReason(reason); return false; }
      if(net<=-cap)
        {
         string write="";
         m_charts.WriteCap(chart.id,net,write);
         halt="CHART_LOSS_CAP_REACHED";
         reason="CHART_LOSS_CAP_REACHED net="+DoubleToString(net,2)+" cap=-"+DoubleToString(cap,2);
         return false;
        }
      max_loss=MathMin(chart.start_equity*m_chart_risk_percent/100.0,cap+MathMin(0.0,net));
      return true;
     }

   bool EvaluateUnderRun(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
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
      if(!ValidateAccountPolicyBinding(policy,reason) ||
         !SetupAllowsNewExposure(reason))
        {
         decision.reason_code=STR1_RISK_INVALID_POLICY;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      // On record before anything that can lead to an order. A later start is
      // evaluated like any other, for its HALT side effects, and then refused.
      string run_reason="";
      bool own_run=m_run.Eligible(ArraySize(rows)>0,run_reason);
      if(own_run && !m_run.Open(LedgerMark(ledger_handle),ArraySize(rows)>0,m_run_opened,run_reason))
        {
         reason="RUN_NOT_RECORDED_NO_ORDER "+run_reason;
         decision.reason_code=STR1_RISK_LEDGER_UNAVAILABLE;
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
      if(!CalculateDailyNetPnl(daily_net,reason))
        {
         // Unavailable history may come back; an entry nobody can classify
         // will not explain itself, so it needs the owner.
         if(StringFind(reason,STR1_DAILY_UNCLASSIFIED)==0)
           {
            string halt_error="";
            if(!PersistAccountHalt(ledger_handle,STR1_DAILY_UNCLASSIFIED,halt_error))
               reason+=" "+halt_error;
           }
         decision.reason_code=STR1_RISK_BROKER_CALCULATION_FAILED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      decision.daily_net_pnl=daily_net;
      if(daily_net<=-policy.max_daily_loss_currency)
        {
         string halt_error="";
         if(!PersistAccountHalt(ledger_handle,"DAILY_LOSS_LIMIT_REACHED",halt_error))
           {
            reason="DAILY_LOSS_LIMIT_REACHED_AND_PERSISTENT_HALT_FAILED "+halt_error;
            decision.reason_code=STR1_RISK_LEDGER_UNAVAILABLE;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         reason="DAILY_NET_PNL_LIMIT_REACHED";
         decision.reason_code=STR1_RISK_DAILY_LOSS_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double chart_max_loss=0.0;
      string chart_halt="";
      if(own_run && !ChartAllowsTrade(intent,chart_max_loss,chart_halt,reason))
        {
         string halt_error="";
         if(chart_halt!="" && !PersistAccountHalt(ledger_handle,chart_halt,halt_error))
            reason+=" "+halt_error;
         decision.reason_code=STR1_RISK_CHART_LIMIT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double current_risk=0.0,symbol_risk=0.0,strategy_risk=0.0,margin_used=0.0;
      int open_count=0;
      if(!MeasureAccountExposure(rows,policy,intent.symbol,intent.strategy_id,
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
      if(PositionSelect(intent.symbol))
        {
         reason="SAME_SYMBOL_POSITION_ALREADY_OPEN_V0_1_SINGLE_POSITION_MODE";
         decision.reason_code=STR1_RISK_SYMBOL_ALREADY_EXPOSED;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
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
      long quote_age=(long)TimeTradeServer()-(long)tick.time;
      double point=SymbolInfoDouble(intent.symbol,SYMBOL_POINT);
      if(quote_age<0 || quote_age>intent.max_quote_age_seconds ||
         !MathIsValidNumber(point) || point<=0.0 ||
         !MathIsValidNumber((tick.ask-tick.bid)/point) ||
         (tick.ask-tick.bid)/point>(double)intent.max_spread_points ||
         tick.time_msc<intent.source_quote_time_msc ||
         tick.time_msc-intent.source_quote_time_msc>(long)intent.max_quote_age_seconds*1000)
        {
         reason="STALE_QUOTE_OR_SPREAD_LIMIT";
         decision.reason_code=STR1_RISK_MARKET_DATA_INVALID;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double stop_reference=(intent.entry_kind==STR1_ENTRY_STOP_LIMIT?
                             intent.pending_limit_price:
                             (intent.side==STR1_SIDE_BUY?tick.bid:tick.ask));
      if((intent.side==STR1_SIDE_BUY && intent.stop_loss_price>=stop_reference) ||
         (intent.side==STR1_SIDE_SELL && intent.stop_loss_price<=stop_reference))
        {
         reason="STOP_ON_WRONG_SIDE_OF_RISK_ENTRY";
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
      double available_margin=equity*policy.max_margin_use_percent_equity/100.0-margin_used;
      double available_risk=MathMin(policy.max_trade_risk_currency,intent.max_risk_account_currency);
      available_risk=MathMin(available_risk,
                             policy.max_total_open_risk_currency-current_risk);
      available_risk=MathMin(available_risk,
                             policy.max_symbol_open_risk_currency-symbol_risk);
      available_risk=MathMin(available_risk,
                             policy.max_strategy_open_risk_currency-strategy_risk);
      if(own_run) available_risk=MathMin(available_risk,chart_max_loss);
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
      double entry=(intent.entry_kind==STR1_ENTRY_STOP_LIMIT?
                    intent.pending_limit_price:
                    (intent.side==STR1_SIDE_BUY?tick.ask:tick.bid));
      if(intent.entry_kind==STR1_ENTRY_STOP_LIMIT)
        {
         double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
         double reference=(intent.side==STR1_SIDE_BUY?intent.reference_ask:intent.reference_bid);
         double entry_deviation=MathAbs(entry-reference)/point;
         long order_flags=SymbolInfoInteger(intent.symbol,SYMBOL_ORDER_MODE);
         long expiry_flags=SymbolInfoInteger(intent.symbol,SYMBOL_EXPIRATION_MODE);
         bool geometry=(intent.side==STR1_SIDE_BUY?
                        (intent.pending_trigger_price>tick.ask &&
                         intent.pending_limit_price<intent.pending_trigger_price):
                        (intent.pending_trigger_price<tick.bid &&
                         intent.pending_limit_price>intent.pending_trigger_price));
         if(!MathIsValidNumber(tick_size) || tick_size<=0.0 ||
            MathAbs(intent.pending_trigger_price/tick_size-
                    MathRound(intent.pending_trigger_price/tick_size))>1e-6 ||
            MathAbs(intent.pending_limit_price/tick_size-
                    MathRound(intent.pending_limit_price/tick_size))>1e-6 ||
            !geometry ||
            !MathIsValidNumber(entry_deviation) ||
            entry_deviation>(double)policy.max_entry_deviation_points ||
            (order_flags & SYMBOL_ORDER_STOP_LIMIT)!=SYMBOL_ORDER_STOP_LIMIT ||
            (expiry_flags & SYMBOL_EXPIRATION_SPECIFIED)!=SYMBOL_EXPIRATION_SPECIFIED ||
            intent.pending_expiration<=TimeTradeServer())
           {
            reason="STOP_LIMIT_GEOMETRY_TICK_ALIGNMENT_EXPIRY_OR_DEVIATION_INVALID";
            decision.reason_code=STR1_RISK_INVALID_INTENT;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if((intent.side==STR1_SIDE_BUY &&
             (intent.stop_loss_price>=entry ||
              (intent.take_profit_price>0.0 && intent.take_profit_price<=entry))) ||
            (intent.side==STR1_SIDE_SELL &&
             (intent.stop_loss_price<=entry ||
              (intent.take_profit_price>0.0 && intent.take_profit_price>=entry))))
           {
            reason="STOP_LIMIT_SERVER_PROTECTION_GEOMETRY_INVALID";
            decision.reason_code=STR1_RISK_INVALID_INTENT;
            decision.reason=reason;
            EndTransaction(lock_handle,ledger_handle);
            return false;
           }
         if(intent.take_profit_price>0.0)
           {
            double take_profit_points=MathAbs(intent.take_profit_price-entry)/point;
            long minimum_stop_points=SymbolInfoInteger(intent.symbol,SYMBOL_TRADE_STOPS_LEVEL);
            if(!MathIsValidNumber(take_profit_points) ||
               take_profit_points<(double)minimum_stop_points+1.0)
              {
               reason="STOP_LIMIT_TAKE_PROFIT_DISTANCE_BELOW_BROKER_MINIMUM";
               decision.reason_code=STR1_RISK_INVALID_INTENT;
               decision.reason=reason;
               EndTransaction(lock_handle,ledger_handle);
               return false;
              }
           }
        }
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
      double candidate=MathMin(MathMin(intent.requested_volume,policy.max_order_volume_lots),volume_max);
      candidate=MathFloor(candidate/volume_step+1e-9)*volume_step;
      int steps=(int)MathFloor((candidate-volume_min)/volume_step+1e-9);
      if(steps<0 || steps>50000)
        {
         reason="REQUESTED_VOLUME_BELOW_MINIMUM_OR_SEARCH_BOUND_EXCEEDED";
         decision.reason_code=STR1_RISK_INVALID_INTENT;
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double approved_volume=0.0,approved_risk=0.0,approved_margin=0.0;
      string calc_reason="";
      for(int step=steps;step>=0;step--)
        {
         double volume=NormalizeDouble(volume_min+step*volume_step,8);
         double price_risk=0.0,margin=0.0;
         if(!CalculateStopRisk(order_type,intent.symbol,volume,entry,
                               intent.stop_loss_price,price_risk,calc_reason))
            continue;
         double costs=(policy.commission_reserve_per_lot+
                       policy.swap_reserve_per_lot+
                       policy.slippage_reserve_per_lot+
                       policy.other_fee_reserve_per_lot)*volume;
         double risk=price_risk+costs;
         if(risk>available_risk || risk>policy.max_trade_risk_currency)
            continue;
         if(!OrderCalcMargin(order_type,intent.symbol,volume,entry,margin) ||
            !MathIsValidNumber(margin) || margin<=0.0)
            continue;
         if(margin>available_margin)
            continue;
         approved_volume=volume;
         approved_risk=risk;
         approved_margin=margin;
         break;
        }
      if(approved_volume<=0.0)
        {
         reason="BROKER_MINIMUM_VOLUME_EXCEEDS_REMAINING_RISK_OR_MARGIN_BUDGET "+calc_reason;
         decision.reason_code=(available_margin<=0.0?STR1_RISK_MARGIN_LIMIT:STR1_RISK_TRADE_RISK_LIMIT);
         decision.reason=reason;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      if(!own_run)
        {
         reason="RUN_USED_NO_NEW_ORDER "+run_reason;
         decision.reason_code=STR1_RISK_RUN_USED;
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
      decision.margin_use_percent_after=100.0*(margin_used+approved_margin)/equity;
      EndTransaction(lock_handle,ledger_handle);
      return true;
     }

public:
   bool MarkSubmitted(const string intent_id,string &reason)
     {
      return AppendStateEvent("SUBMITTED",intent_id,0,reason);
     }

   // The submission boundary. On success the account lock is HELD: no program
   // that needs the lock can raise, clear or reserve until EndBrokerSubmission.
   // The caller sends exactly one request and then ends the gate at once. The
   // marker files are looked at last, because an emergency HALT is written
   // even without the lock. A HALT that arrives after that look belongs to a
   // request already on its way; whoever raised it is told the lock was held.
   bool BeginBrokerSubmission(const string intent_id,string &reason)
     {
      reason="SUBMISSION_GATE_ALREADY_OPEN";
      if(m_gate_lock!=INVALID_HANDLE || m_gate_ledger!=INVALID_HANDLE) return false;
      m_gate_refused_intent="";
      bool open=(BeginTransaction(m_gate_lock,m_gate_ledger,reason) &&
                 SubmissionStillAllowed(intent_id,reason));
      if(!open)
        {
         EndBrokerSubmission();
         m_gate_refused_intent=intent_id;
         if(reason=="") reason="SUBMISSION_GATE_STOPPED";
        }
      return open;
     }

   void EndBrokerSubmission(void)
     {
      EndTransaction(m_gate_lock,m_gate_ledger);
      m_gate_lock=INVALID_HANDLE;
      m_gate_ledger=INVALID_HANDLE;
     }

   // Releases a SUBMITTED reservation whose request this instance itself
   // refused at the gate. Impossible after a restart, when nothing proves it.
   bool ReleaseRefusedAtGate(const string intent_id,string &reason)
     {
      if(intent_id=="" || m_gate_refused_intent!=intent_id)
        {
         reason="RELEASE_REQUIRES_A_SUBMISSION_REFUSED_BY_THIS_INSTANCE";
         return false;
        }
      if(!ReleaseSubmittedWithoutExposure(intent_id,reason)) return false;
      m_gate_refused_intent="";
      return true;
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
                                     const ulong position_id,string &reason,
                                     const double confirmed_filled_volume=0.0)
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
      if(PositionSelect(intent.symbol))
        {
         exact_position=((ulong)PositionGetInteger(POSITION_IDENTIFIER)==position_id &&
                         (ulong)PositionGetInteger(POSITION_MAGIC)==intent.magic_number &&
                         PositionGetInteger(POSITION_TYPE)==
                           (intent.side==STR1_SIDE_BUY?POSITION_TYPE_BUY:POSITION_TYPE_SELL));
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
      double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
      double volume_step=SymbolInfoDouble(intent.symbol,SYMBOL_VOLUME_STEP);
      if(!MathIsValidNumber(live_volume) || !MathIsValidNumber(live_entry) ||
         !MathIsValidNumber(live_stop) || !MathIsValidNumber(tick_size) ||
         !MathIsValidNumber(volume_step) || live_volume<=0.0 ||
         live_entry<=0.0 || live_stop<=0.0 || tick_size<=0.0 ||
         volume_step<=0.0 ||
         (intent.entry_kind==STR1_ENTRY_STOP_LIMIT?
          (confirmed_filled_volume<=0.0 ||
           confirmed_filled_volume>decision.approved_volume+volume_step*0.5 ||
           MathAbs(live_volume-confirmed_filled_volume)>volume_step*0.5):
          (confirmed_filled_volume>0.0 ||
           MathAbs(live_volume-decision.approved_volume)>volume_step*0.5)) ||
         MathAbs(live_stop-intent.stop_loss_price)>tick_size*0.51 ||
         (intent.entry_kind==STR1_ENTRY_STOP_LIMIT &&
          ((intent.side==STR1_SIDE_BUY &&
            live_entry>intent.pending_limit_price+tick_size*0.51) ||
           (intent.side==STR1_SIDE_SELL &&
            live_entry<intent.pending_limit_price-tick_size*0.51))))
        {
         reason="POST_FILL_VOLUME_OR_SERVER_STOP_DOES_NOT_MATCH_APPROVED_INTENT";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_VOLUME_OR_STOP_MISMATCH",halt_error);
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
      double reference_price=(intent.side==STR1_SIDE_BUY?intent.reference_ask:intent.reference_bid);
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
      double entry_deviation_points=MathAbs(live_entry-reference_price)/point;
      if(!MathIsValidNumber(entry_deviation_points) ||
         entry_deviation_points>(double)policy.max_entry_deviation_points)
        {
         reason="POST_FILL_ACTUAL_ENTRY_PRICE_EXCEEDS_INTENT_DEVIATION";
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_PRICE_DEVIATION_OVERRUN",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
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
         tick.time<=0 || (long)TimeTradeServer()-(long)tick.time<0 ||
         (long)TimeTradeServer()-(long)tick.time>30)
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
      if(!MeasureAccountExposure(rows,policy,intent.symbol,intent.strategy_id,
                                 total_risk,symbol_risk,strategy_risk,
                                 margin_used,open_count,reason))
        {
         reason="POST_FILL_ACCOUNT_EXPOSURE_UNMEASURABLE_"+reason;
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_ACCOUNT_EXPOSURE_UNMEASURABLE",halt_error);
         string event_reason="";
         bool event_written=AppendEvent(ledger_handle,"UNKNOWN",row,position_id,event_reason);
         reason+=" kill_switch_written="+(kill_written?"true":"false")+
                 " reservation_event_written="+(event_written?"true":"false");
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }

      double equity=AccountInfoDouble(ACCOUNT_EQUITY);
      double margin_limit=equity*policy.max_margin_use_percent_equity/100.0;
      double daily_net=0.0;
      if(!MathIsValidNumber(equity) || equity<=0.0 ||
         !MathIsValidNumber(margin_used) || margin_used<0.0 ||
         !MathIsValidNumber(actual_position_risk) ||
         !MathIsValidNumber(total_risk) ||
         !MathIsValidNumber(symbol_risk) ||
         !MathIsValidNumber(strategy_risk) ||
         !MathIsValidNumber(margin_limit) ||
         !CalculateDailyNetPnl(daily_net,calc_reason))
        {
         reason="POST_FILL_ACCOUNT_LIMIT_OR_DAILY_PNL_UNMEASURABLE_"+calc_reason;
         string halt_error="";
         bool kill_written=PersistAccountHalt(ledger_handle,"POST_FILL_ACCOUNT_LIMITS_UNMEASURABLE",halt_error);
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
         breach="POST_FILL_ACCOUNT_RISK_LIMIT_OVERRUN";
      else if(symbol_risk>policy.max_symbol_open_risk_currency+0.01)
         breach="POST_FILL_SYMBOL_RISK_LIMIT_OVERRUN";
      else if(strategy_risk>policy.max_strategy_open_risk_currency+0.01)
         breach="POST_FILL_STRATEGY_RISK_LIMIT_OVERRUN";
      else if(margin_used>margin_limit+0.01)
         breach="POST_FILL_ACCOUNT_MARGIN_LIMIT_OVERRUN";
      else if(open_count>policy.max_open_positions)
         breach="POST_FILL_MAX_POSITION_COUNT_OVERRUN";
      else if(daily_net<=-policy.max_daily_loss_currency)
         breach="POST_FILL_DAILY_LOSS_LIMIT_REACHED";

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
      if(MQLInfoInteger(MQL_TESTER) ||
         !policy.master_enabled ||
         !ValidatePolicy(policy,reason) || !AccountMatchesPolicy(policy) ||
         decision.policy_id!=policy.policy_id)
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
      if(!ValidateAccountPolicyBinding(policy,reason) ||
         !SetupAllowsNewExposure(reason) || !m_run.Mine(reason))
        {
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
      return ReleaseSubmittedWithoutExposure(intent_id,reason);
     }

private:
   bool SubmissionStillAllowed(const string intent_id,string &reason)
     {
      STR1_Reservation rows[];
      if(!LoadLedger(m_gate_ledger,rows,reason)) return false;
      int index=FindReservation(rows,intent_id);
      if(index<0 || rows[index].state!=STR1_RESERVATION_SUBMITTED)
        {
         reason="SUBMISSION_GATE_REQUIRES_SUBMITTED_RESERVATION";
         return false;
        }
      if(!SetupAllowsNewExposure(reason) || !m_run.Mine(reason)) return false;
      STR1_CRASH_POINT(43)
      if(KillSwitchExists())
        {
         reason="ACCOUNT_KILL_SWITCH_ACTIVE_AT_SUBMISSION_GATE "+HaltSources();
         return false;
        }
      STR1_CRASH_POINT(44)
      return true;
     }

   bool ReleaseSubmittedWithoutExposure(const string intent_id,string &reason)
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

public:
   bool ReleasePendingNoFill(const STR1_TradeIntent &intent,
                              const STR1_RiskDecision &decision,
                              const ulong order_ticket,string &reason)
     {
      reason="";
      if(!m_initialized || order_ticket==0 ||
         intent.entry_kind!=STR1_ENTRY_STOP_LIMIT ||
         !decision.allowed || decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id ||
         decision.intent_fingerprint!=IntentFingerprint(intent))
        {
         reason="PENDING_NO_FILL_RELEASE_BINDING_INVALID";
         return false;
        }
      datetime now=TimeTradeServer();
      if(now<=0 || intent.created_at<=0 ||
         !HistorySelect(intent.created_at-60,now+60))
        {
         reason="PENDING_NO_FILL_HISTORY_UNAVAILABLE";
         return false;
        }

      bool history_order_found=false;
      ENUM_ORDER_STATE terminal_state=ORDER_STATE_STARTED;
      for(int i=0;i<HistoryOrdersTotal();i++)
        {
         ulong ticket=HistoryOrderGetTicket(i);
         if(ticket==0)
           {
            reason="PENDING_NO_FILL_HISTORY_ORDER_ENUMERATION_FAILED";
            return false;
           }
         if(ticket!=order_ticket) continue;
         history_order_found=true;
         terminal_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
         ENUM_ORDER_TYPE stop_type=(intent.side==STR1_SIDE_BUY?
                                    ORDER_TYPE_BUY_STOP_LIMIT:
                                    ORDER_TYPE_SELL_STOP_LIMIT);
         ENUM_ORDER_TYPE limit_type=(intent.side==STR1_SIDE_BUY?
                                     ORDER_TYPE_BUY_LIMIT:
                                     ORDER_TYPE_SELL_LIMIT);
         ENUM_ORDER_TYPE observed_type=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(ticket,ORDER_TYPE);
         double tick_size=SymbolInfoDouble(intent.symbol,SYMBOL_TRADE_TICK_SIZE);
         double history_price=HistoryOrderGetDouble(ticket,ORDER_PRICE_OPEN);
         double history_stoplimit=HistoryOrderGetDouble(ticket,ORDER_PRICE_STOPLIMIT);
         bool pending_geometry=(observed_type==stop_type &&
                                tick_size>0.0 &&
                                MathAbs(history_price-intent.pending_trigger_price)<=tick_size*0.51 &&
                                MathAbs(history_stoplimit-intent.pending_limit_price)<=tick_size*0.51);
         bool activated_limit_geometry=(observed_type==limit_type &&
                                        tick_size>0.0 &&
                                        MathAbs(history_price-intent.pending_limit_price)<=tick_size*0.51 &&
                                        (history_stoplimit==0.0 ||
                                         MathAbs(history_stoplimit-intent.pending_limit_price)<=tick_size*0.51));
         bool exact=(tick_size>0.0 &&
                     HistoryOrderGetString(ticket,ORDER_SYMBOL)==intent.symbol &&
                     (ulong)HistoryOrderGetInteger(ticket,ORDER_MAGIC)==intent.magic_number &&
                     (pending_geometry || activated_limit_geometry) &&
                     MathAbs(HistoryOrderGetDouble(ticket,ORDER_VOLUME_INITIAL)-
                             decision.approved_volume)<=0.00000001 &&
                     MathAbs(HistoryOrderGetDouble(ticket,ORDER_SL)-
                             intent.stop_loss_price)<=tick_size*0.51 &&
                     MathAbs(HistoryOrderGetDouble(ticket,ORDER_TP)-
                             intent.take_profit_price)<=tick_size*0.51 &&
                     (datetime)HistoryOrderGetInteger(ticket,ORDER_TIME_EXPIRATION)==
                             intent.pending_expiration);
         if(!exact)
           {
            reason="PENDING_NO_FILL_HISTORY_ORDER_IDENTITY_MISMATCH";
            return false;
           }
         // A missing deal does not prove that nothing was executed. The order
         // itself must still show its whole volume as unfilled.
         double unfilled=HistoryOrderGetDouble(ticket,ORDER_VOLUME_CURRENT);
         if(!MathIsValidNumber(unfilled) ||
            MathAbs(unfilled-decision.approved_volume)>0.00000001)
           {
            reason="PENDING_NO_FILL_EXECUTED_VOLUME_NOT_EXCLUDED unfilled="+
                   DoubleToString(unfilled,8);
            return false;
           }
         break;
        }
      if(!history_order_found)
        {
         reason="PENDING_NO_FILL_HISTORY_ORDER_NOT_FOUND";
         return false;
        }
      if(terminal_state!=ORDER_STATE_CANCELED &&
         terminal_state!=ORDER_STATE_EXPIRED &&
         terminal_state!=ORDER_STATE_REJECTED)
        {
         reason="PENDING_NO_FILL_ORDER_NOT_IN_CONFIRMED_TERMINAL_STATE";
         return false;
        }

      for(int i=0;i<OrdersTotal();i++)
        {
         ulong ticket=OrderGetTicket(i);
         if(ticket==0)
           {
            reason="PENDING_NO_FILL_ACTIVE_ORDER_ENUMERATION_FAILED";
            return false;
           }
         if(ticket==order_ticket ||
            (OrderGetString(ORDER_SYMBOL)==intent.symbol &&
             (ulong)OrderGetInteger(ORDER_MAGIC)==intent.magic_number))
           {
            reason="PENDING_NO_FILL_MATCHING_ORDER_STILL_ACTIVE";
            return false;
           }
        }

      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0)
           {
            reason="PENDING_NO_FILL_HISTORY_DEAL_ENUMERATION_FAILED";
            return false;
           }
         if((ulong)HistoryDealGetInteger(deal,DEAL_ORDER)==order_ticket)
           {
            reason="PENDING_NO_FILL_ORDER_HAS_EXECUTED_DEAL";
            return false;
           }
        }

      for(int i=0;i<PositionsTotal();i++)
        {
         ulong ticket=PositionGetTicket(i);
         if(ticket==0)
           {
            reason="PENDING_NO_FILL_POSITION_ENUMERATION_FAILED";
            return false;
           }
         if(PositionGetString(POSITION_SYMBOL)==intent.symbol &&
            (ulong)PositionGetInteger(POSITION_MAGIC)==intent.magic_number)
           {
            reason="PENDING_NO_FILL_MATCHING_POSITION_EXISTS";
            return false;
           }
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
          rows[index].state!=STR1_RESERVATION_UNKNOWN) ||
         rows[index].position_identifier!=0 ||
         rows[index].intent_fingerprint!=decision.intent_fingerprint ||
         rows[index].risk_policy_fingerprint!=decision.policy_fingerprint ||
         MathAbs(rows[index].approved_volume-decision.approved_volume)>0.00000001 ||
         MathAbs(rows[index].risk_currency-decision.reserved_risk)>0.01 ||
         MathAbs(rows[index].margin_currency-decision.required_margin)>0.01)
        {
         reason="PENDING_NO_FILL_DURABLE_RESERVATION_MISMATCH";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      bool ok=AppendEvent(ledger_handle,"RELEASE_PENDING",row,0,reason);
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   // Read-only. Reports whether the release of this intent's reservation is
   // already durably committed in the ledger by the expected kind of event.
   // COMMITTED: the ledger row is RELEASED by exactly that event (and, for a
   // flat-position release, that position identifier). NOT_COMMITTED: the row
   // still holds risk. CONFLICT: missing row, unreadable/corrupt ledger, or a
   // release by a different event/position -> caller must fail closed.
   int ReleaseCommitState(const string intent_id,const int kind,
                          const ulong position_id,string &reason)
     {
      reason="";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason))
         return STR1_RELEASE_CONFLICT;
      STR1_Reservation rows[];
      bool loaded=LoadLedger(ledger_handle,rows,reason);
      EndTransaction(lock_handle,ledger_handle);
      if(!loaded) return STR1_RELEASE_CONFLICT;
      int index=FindReservation(rows,intent_id);
      if(index<0)
        {
         reason="RELEASE_COMMIT_STATE_RESERVATION_NOT_FOUND";
         return STR1_RELEASE_CONFLICT;
        }
      if(rows[index].state!=STR1_RESERVATION_RELEASED)
         return STR1_RELEASE_NOT_COMMITTED;
      string expected_event="";
      bool prior_ok=false;
      bool position_ok=false;
      int prior=rows[index].release_prior_state;
      if(kind==STR1_RELEASE_KIND_PRE_SEND)
        {
         expected_event="RELEASE";
         prior_ok=(prior==(int)STR1_RESERVATION_RESERVED);
         position_ok=(position_id==0 && rows[index].position_identifier==0);
        }
      else if(kind==STR1_RELEASE_KIND_DEFINITIVE_REJECT)
        {
         expected_event="RELEASE";
         prior_ok=(prior==(int)STR1_RESERVATION_SUBMITTED);
         position_ok=(position_id==0 && rows[index].position_identifier==0);
        }
      else if(kind==STR1_RELEASE_KIND_PENDING_NO_FILL)
        {
         expected_event="RELEASE_PENDING";
         prior_ok=(prior==(int)STR1_RESERVATION_SUBMITTED ||
                   prior==(int)STR1_RESERVATION_UNKNOWN);
         position_ok=(position_id==0 && rows[index].position_identifier==0);
        }
      else if(kind==STR1_RELEASE_KIND_FLAT_POSITION)
        {
         expected_event="RELEASE";
         prior_ok=(prior==(int)STR1_RESERVATION_VISIBLE ||
                   prior==(int)STR1_RESERVATION_CLOSING ||
                   prior==(int)STR1_RESERVATION_UNKNOWN);
         position_ok=(position_id>0 && rows[index].position_identifier==position_id);
        }
      if(expected_event=="" || rows[index].release_event!=expected_event ||
         !prior_ok || !position_ok)
        {
         reason="RELEASE_COMMIT_STATE_CONFLICTING_RELEASE_RECORD";
         return STR1_RELEASE_CONFLICT;
        }
      return STR1_RELEASE_COMMITTED;
     }

#ifdef STR1_FAULT_INJECTION
   // Test-only: bind to an explicit key without a broker account so the
   // offline fault-injection script can drive the real ledger code.
   bool InitForFaultTest(const string account_key,string &reason)
     {
      reason="";
      m_account_key=account_key;
      string folder="TickScalper\\FaultTest\\SharedRisk";
      STR1_BuildSetupPaths("TickScalper\\FaultTest",m_account_key,m_paths);
      m_lock_path=folder+"\\"+m_account_key+".lock";
      m_ledger_path=folder+"\\"+m_account_key+".events";
      m_kill_path=folder+"\\"+m_account_key+".kill";
      m_halt_path=folder+"\\"+m_account_key+".halt";
      m_policy_path=folder+"\\"+m_account_key+".policy";
      m_ledger_witness.SetPath(m_paths.witness_ledger);
      m_run.Bind(m_paths.run,m_paths.witness_run);
      m_charts.Bind(m_paths.charts,m_paths.witness_charts);
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      bool ok=LoadLedger(ledger_handle,rows,reason);
      EndTransaction(lock_handle,ledger_handle);
      m_initialized=ok;
      return ok;
     }
   string FaultTestLedgerPath(void) { return m_ledger_path; }
   bool FaultTestHalted(void)
     {
      string ignored="";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(BeginTransaction(lock_handle,ledger_handle,ignored))
        {
         STR1_Reservation rows[];
         LoadLedger(ledger_handle,rows,ignored);
         EndTransaction(lock_handle,ledger_handle);
        }
      return KillSwitchExists();
     }
   string FaultTestLockPath(void) { return m_lock_path; }
   bool FaultTestRow(const string intent_id,STR1_Reservation &row,string &reason)
     {
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      bool ok=LoadLedger(ledger_handle,rows,reason);
      EndTransaction(lock_handle,ledger_handle);
      if(!ok) return false;
      int index=FindReservation(rows,intent_id);
      if(index<0) { reason="NOT_FOUND"; return false; }
      CopyReservation(row,rows[index]);
      return true;
     }
#endif

   // Owner reconciliation, first step: what does the broker prove? Changes nothing.
   bool ReviewOwnerClose(const string intent_id,const ulong position_id,const ulong order,const bool buy,
                         const double recorded_fill,STR1_CloseEvidence &e,string &reason)
     {
      reason="";
      int lock_handle=INVALID_HANDLE,ledger_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,ledger_handle,reason)) return false;
      STR1_Reservation rows[];
      bool ok=(LoadLedger(ledger_handle,rows,reason) &&
               GatherCloseEvidence(rows,intent_id,position_id,order,buy,recorded_fill,e,reason));
      EndTransaction(lock_handle,ledger_handle);
      return ok;
     }

   // Second step, after the operator has seen that evidence and confirmed it. The
   // evidence is read again and must be the same. The decision is stored first;
   // only then is the release appended to the ledger, whose earlier lines stay.
   // HALT is not touched. A refusal is recorded as well.
   bool ReleaseAfterOwnerReview(const string intent_id,const ulong position_id,const ulong order,const bool buy,
                                const double recorded_fill,const string confirmed_hash,const string operator_reason,
                                STR1_CloseEvidence &e,string &reason)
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
      bool ok=GatherCloseEvidence(rows,intent_id,position_id,order,buy,recorded_fill,e,reason);
      if(ok && StringLen(operator_reason)<10) { ok=false; reason="REVIEW_REASON_OF_THE_OPERATOR_REQUIRED"; }
      if(ok && (confirmed_hash=="" || confirmed_hash!=e.hash)) { ok=false; reason="REVIEW_EVIDENCE_CHANGED_SINCE_IT_WAS_CONFIRMED"; }
      int index=FindReservation(rows,intent_id);
      if(index<0) { EndTransaction(lock_handle,ledger_handle); return false; }
      STR1_Reservation row;
      CopyReservation(row,rows[index]);
      string write="";
      bool stored=RecordReview(e,row.symbol,row.magic_number,(ok?"ACCEPTED":"REFUSED"),
                               (ok?"":reason+" operator: ")+operator_reason,write);
      if(!stored) reason=(ok?"":reason+" ")+"REVIEW_DECISION_NOT_STORED "+write;
      if(ok && stored && !e.released) ok=AppendEvent(ledger_handle,"RELEASE",row,position_id,reason);
      EndTransaction(lock_handle,ledger_handle);
      return(ok && stored);
     }

   // The operator looked at the evidence and did not confirm it.
   bool RecordDeclinedReview(const STR1_CloseEvidence &e,const string symbol,const ulong magic,
                             const string why,string &reason)
     {
      int lock_handle=INVALID_HANDLE;
      if(!m_initialized || !AcquireLock(lock_handle,reason)) return false;
      bool ok=RecordReview(e,symbol,magic,"DECLINED",why,reason);
      FileClose(lock_handle);
      return ok;
     }

   // For a trade that this program has finished: did its position come back?
   // True: no. Otherwise it is recorded and HALT is raised; nothing is sent.
   bool FinishedPositionStaysClosed(const string symbol,const ulong magic,const ulong position,
                                    const double volume,string &detail)
     {
      detail="";
      int lock=INVALID_HANDLE;
      if(!m_initialized || !AcquireLock(lock,detail)) return false;
      string reason="";
      m_charts.Load(reason,false); // what is damaged is reported by CheckChartLossCaps
      STR1_Exposure last;
      if(!m_charts.GetExposure(m_charts.FindExposure(position),last))
        { last.position=position; last.origin=position; last.entered=volume; last.exited=volume; }
      STR1_Chart chart;
      bool registered=m_charts.Get(m_charts.FindUnit(symbol,magic),chart);
      bool found=(registered?TrackExposure(chart.id,last,detail):false);
      bool late=(IsLate(position) && !last.reviewed);
      FileClose(lock);
      if(found || (late && !IsHaltDurable()))
        {
         string error="";
         if(!EnableMasterKillSwitch("LATE_FILL_AFTER_POSITION_CLOSED",error)) detail+=" HALT_NOT_STORED "+error;
        }
      if((found || late) && detail=="") detail="LATE_FILL_RECORDED_OWNER_RECONCILIATION_REQUIRED";
      return(!found && !late);
     }

   bool ReleaseAfterFlatHistory(const string intent_id,const ulong position_id,string &reason,
                                const double recorded_fill=0.0)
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
      // A position that filled late is settled by the owner, never by itself.
      string charts="",note="";
      if(!m_charts.Load(charts,false) && RegisterDamaged(charts))
        {
         reason="FLAT_RELEASE_CHART_REGISTER_UNUSABLE "+charts;
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      STR1_Exposure last;
      STR1_CapClose close;
      int seen=m_charts.FindExposure(position_id);
      if(m_charts.GetExposure(seen,last) && m_charts.GetClose(position_id,close) && !close.not_sent)
         TrackExposure(m_charts.ExposureChart(seen),last,note);
      if(IsLate(position_id))
        {
         reason="FLAT_RELEASE_REFUSED_LATE_FILL_ON_RECORD_OWNER_RECONCILIATION_REQUIRED";
         EndTransaction(lock_handle,ledger_handle);
         return false;
        }
      if(!VerifyFlatHistory(position_id,row.symbol,row.magic_number,reason,recorded_fill))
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
