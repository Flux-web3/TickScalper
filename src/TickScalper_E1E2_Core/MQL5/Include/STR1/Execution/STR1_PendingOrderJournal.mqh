#ifndef STR1_PENDING_ORDER_JOURNAL_MQH
#define STR1_PENDING_ORDER_JOURNAL_MQH

#include "STR1_ExecutionContracts.mqh"
#include "STR1_SetupAudit.mqh"
#include "STR1_EvidenceLog.mqh"

#define STR1_PENDING_JOURNAL_SCHEMA "STR1PEND2"
#define STR1_PENDING_JOURNAL_MAX_ROWS 50000

enum ENUM_STR1_PENDING_STATE
  {
   STR1_PENDING_PREPARED=1,
   STR1_PENDING_SENDING=2,
   STR1_PENDING_ACKNOWLEDGED=3,
   STR1_PENDING_WORKING=4,
   STR1_PENDING_ACTIVATED=5,
   STR1_PENDING_CANCEL_REQUESTED=6,
   STR1_PENDING_CANCEL_ACKNOWLEDGED=7,
   STR1_PENDING_PARTIAL_FILL=8,
   STR1_PENDING_FILLED_UNPROTECTED=9,
   STR1_PENDING_PROTECTED=10,
   STR1_PENDING_CANCELLED_NO_FILL=11,
   STR1_PENDING_REJECTED_NO_FILL=12,
   STR1_PENDING_UNKNOWN_HALTED=13,
   STR1_PENDING_ABORTED=14,
   STR1_PENDING_CLOSED_CONFIRMED=15
  };

struct STR1_PendingOrderRecord
  {
   string                  intent_id;
   string                  strategy_id;
   string                  strategy_version;
   string                  symbol;
   ulong                   magic_number;
   ENUM_STR1_SIDE          side;
   double                  volume;
   double                  reference_bid;
   double                  reference_ask;
   long                    source_quote_time_msc;
   double                  trigger_price;
   double                  limit_price;
   double                  stop_loss_price;
   double                  take_profit_price;
   double                  max_risk_account_currency;
   int                     max_spread_points;
   int                     max_quote_age_seconds;
   datetime                intent_created_at;
   datetime                intent_expires_at;
   datetime                expiration_time;
   string                  risk_policy_id;
   string                  risk_policy_fingerprint;
   string                  intent_fingerprint;
   double                  reserved_risk;
   double                  reserved_margin;
   datetime                updated_at;
   ulong                   order_ticket;
   double                  filled_volume;
   ulong                   position_identifier;
   ulong                   position_ticket;
   ENUM_STR1_PENDING_STATE state;
  };

class CSTR1PendingOrderJournal
  {
private:
   string m_account_key;
   string m_lock_path;
   string m_journal_path;
   bool   m_initialized;
   STR1_SetupPaths m_paths;
   ulong  m_journal_size_seen;
   CSTR1Witness m_witness;
   string m_witness_note;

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

   bool BeginTransaction(int &lock_handle,int &journal_handle,string &reason)
     {
      reason="";
      lock_handle=INVALID_HANDLE;
      journal_handle=INVALID_HANDLE;
      // A missing journal is lost or never-created history. It is never created
      // here, and refused before the lock file is created.
      if(!FileIsExist(m_journal_path,FILE_COMMON))
        {
         reason=STR1_CLASS_MISSING+"PENDING_JOURNAL";
         return false;
        }
      // Bounded local lock acquisition only (never a broker retry): a few
      // short attempts absorb momentary contention from another chart or
      // terminal before the caller fails closed.
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.journal_lock_fail))
        {
         reason="PENDING_JOURNAL_LOCK_UNAVAILABLE fault_injected";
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
         reason="PENDING_JOURNAL_LOCK_UNAVAILABLE error="+(string)GetLastError();
         return false;
        }
      if(!FileIsExist(m_journal_path,FILE_COMMON))
        {
         reason=STR1_CLASS_MISSING+"PENDING_JOURNAL";
         FileClose(lock_handle);
         lock_handle=INVALID_HANDLE;
         return false;
        }
      ResetLastError();
      journal_handle=FileOpen(m_journal_path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
      if(journal_handle==INVALID_HANDLE)
        {
         reason="PENDING_JOURNAL_OPEN_FAILED error="+(string)GetLastError();
         FileClose(lock_handle);
         lock_handle=INVALID_HANDLE;
         return false;
        }
      m_witness.Verify(journal_handle,m_witness_note);
      return true;
     }

   void EndTransaction(const int lock_handle,const int journal_handle)
     {
      if(journal_handle!=INVALID_HANDLE)
        {
         m_witness.Record(journal_handle);
         FileClose(journal_handle);
        }
      if(lock_handle!=INVALID_HANDLE) FileClose(lock_handle);
     }

   void CopyRecord(STR1_PendingOrderRecord &dst,const STR1_PendingOrderRecord &src)
     {
      dst.intent_id=src.intent_id;
      dst.strategy_id=src.strategy_id;
      dst.strategy_version=src.strategy_version;
      dst.symbol=src.symbol;
      dst.magic_number=src.magic_number;
      dst.side=src.side;
      dst.volume=src.volume;
      dst.reference_bid=src.reference_bid;
      dst.reference_ask=src.reference_ask;
      dst.source_quote_time_msc=src.source_quote_time_msc;
      dst.trigger_price=src.trigger_price;
      dst.limit_price=src.limit_price;
      dst.stop_loss_price=src.stop_loss_price;
      dst.take_profit_price=src.take_profit_price;
      dst.max_risk_account_currency=src.max_risk_account_currency;
      dst.max_spread_points=src.max_spread_points;
      dst.max_quote_age_seconds=src.max_quote_age_seconds;
      dst.intent_created_at=src.intent_created_at;
      dst.intent_expires_at=src.intent_expires_at;
      dst.expiration_time=src.expiration_time;
      dst.risk_policy_id=src.risk_policy_id;
      dst.risk_policy_fingerprint=src.risk_policy_fingerprint;
      dst.intent_fingerprint=src.intent_fingerprint;
      dst.reserved_risk=src.reserved_risk;
      dst.reserved_margin=src.reserved_margin;
      dst.updated_at=src.updated_at;
      dst.order_ticket=src.order_ticket;
      dst.filled_volume=src.filled_volume;
      dst.position_identifier=src.position_identifier;
      dst.position_ticket=src.position_ticket;
      dst.state=src.state;
     }

   int FindRecord(STR1_PendingOrderRecord &rows[],const string intent_id)
     {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].intent_id==intent_id) return i;
      return -1;
     }

   bool ValidState(const int value)
     {
      return(value>=STR1_PENDING_PREPARED && value<=STR1_PENDING_CLOSED_CONFIRMED);
     }

   bool TerminalState(const ENUM_STR1_PENDING_STATE state)
     {
      return(state==STR1_PENDING_CANCELLED_NO_FILL ||
             state==STR1_PENDING_REJECTED_NO_FILL ||
             state==STR1_PENDING_ABORTED ||
             state==STR1_PENDING_CLOSED_CONFIRMED);
     }

   bool ValidTransition(const ENUM_STR1_PENDING_STATE prior,
                        const ENUM_STR1_PENDING_STATE next)
     {
      if(prior==next)
         return(next==STR1_PENDING_WORKING ||
                next==STR1_PENDING_ACTIVATED ||
                next==STR1_PENDING_PARTIAL_FILL ||
                next==STR1_PENDING_CANCEL_REQUESTED ||
                next==STR1_PENDING_CANCEL_ACKNOWLEDGED ||
                next==STR1_PENDING_UNKNOWN_HALTED);
      switch(prior)
        {
         case STR1_PENDING_PREPARED:
            return(next==STR1_PENDING_SENDING ||
                   next==STR1_PENDING_ABORTED ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_SENDING:
            return(next==STR1_PENDING_ACKNOWLEDGED ||
                   next==STR1_PENDING_REJECTED_NO_FILL ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_ACKNOWLEDGED:
            return(next==STR1_PENDING_WORKING ||
                   next==STR1_PENDING_ACTIVATED ||
                   next==STR1_PENDING_CANCEL_REQUESTED ||
                   next==STR1_PENDING_PARTIAL_FILL ||
                   next==STR1_PENDING_FILLED_UNPROTECTED ||
                   next==STR1_PENDING_CANCELLED_NO_FILL ||
                   next==STR1_PENDING_REJECTED_NO_FILL ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_WORKING:
            return(next==STR1_PENDING_ACTIVATED ||
                   next==STR1_PENDING_CANCEL_REQUESTED ||
                   next==STR1_PENDING_PARTIAL_FILL ||
                   next==STR1_PENDING_FILLED_UNPROTECTED ||
                   next==STR1_PENDING_CANCELLED_NO_FILL ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_ACTIVATED:
            return(next==STR1_PENDING_WORKING ||
                   next==STR1_PENDING_CANCEL_REQUESTED ||
                   next==STR1_PENDING_PARTIAL_FILL ||
                   next==STR1_PENDING_FILLED_UNPROTECTED ||
                   next==STR1_PENDING_CANCELLED_NO_FILL ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_CANCEL_REQUESTED:
            return(next==STR1_PENDING_CANCEL_ACKNOWLEDGED ||
                   next==STR1_PENDING_PARTIAL_FILL ||
                   next==STR1_PENDING_FILLED_UNPROTECTED ||
                   next==STR1_PENDING_CANCELLED_NO_FILL ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_CANCEL_ACKNOWLEDGED:
            return(next==STR1_PENDING_PARTIAL_FILL ||
                   next==STR1_PENDING_FILLED_UNPROTECTED ||
                   next==STR1_PENDING_CANCELLED_NO_FILL ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_PARTIAL_FILL:
            return(next==STR1_PENDING_CANCEL_REQUESTED ||
                   next==STR1_PENDING_PROTECTED ||
                   next==STR1_PENDING_CLOSED_CONFIRMED ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_FILLED_UNPROTECTED:
            return(next==STR1_PENDING_PROTECTED ||
                   next==STR1_PENDING_CLOSED_CONFIRMED ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_PROTECTED:
            return(next==STR1_PENDING_CLOSED_CONFIRMED ||
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_UNKNOWN_HALTED:
            return(next==STR1_PENDING_ACKNOWLEDGED ||
                   next==STR1_PENDING_WORKING ||
                   next==STR1_PENDING_ACTIVATED ||
                   next==STR1_PENDING_CANCEL_REQUESTED ||
                   next==STR1_PENDING_CANCEL_ACKNOWLEDGED ||
                   next==STR1_PENDING_PARTIAL_FILL ||
                   next==STR1_PENDING_FILLED_UNPROTECTED ||
                   next==STR1_PENDING_PROTECTED ||
                   next==STR1_PENDING_CANCELLED_NO_FILL ||
                   next==STR1_PENDING_REJECTED_NO_FILL ||
                   next==STR1_PENDING_CLOSED_CONFIRMED);
         case STR1_PENDING_CANCELLED_NO_FILL:
         case STR1_PENDING_REJECTED_NO_FILL:
         case STR1_PENDING_ABORTED:
         case STR1_PENDING_CLOSED_CONFIRMED:
            return false;
        }
      return false;
     }

   bool SameImmutableFields(const STR1_PendingOrderRecord &a,
                            const STR1_PendingOrderRecord &b)
     {
      double eps=0.00000001;
      return(a.intent_id==b.intent_id &&
             a.strategy_id==b.strategy_id &&
             a.strategy_version==b.strategy_version &&
             a.symbol==b.symbol &&
             a.magic_number==b.magic_number &&
             a.side==b.side &&
             MathAbs(a.volume-b.volume)<=eps &&
             MathAbs(a.reference_bid-b.reference_bid)<=eps &&
             MathAbs(a.reference_ask-b.reference_ask)<=eps &&
             a.source_quote_time_msc==b.source_quote_time_msc &&
             MathAbs(a.trigger_price-b.trigger_price)<=eps &&
             MathAbs(a.limit_price-b.limit_price)<=eps &&
             MathAbs(a.stop_loss_price-b.stop_loss_price)<=eps &&
             MathAbs(a.take_profit_price-b.take_profit_price)<=eps &&
             MathAbs(a.max_risk_account_currency-b.max_risk_account_currency)<=eps &&
             a.max_spread_points==b.max_spread_points &&
             a.max_quote_age_seconds==b.max_quote_age_seconds &&
             a.intent_created_at==b.intent_created_at &&
             a.intent_expires_at==b.intent_expires_at &&
             a.expiration_time==b.expiration_time &&
             a.risk_policy_id==b.risk_policy_id &&
             a.risk_policy_fingerprint==b.risk_policy_fingerprint &&
             a.intent_fingerprint==b.intent_fingerprint &&
             MathAbs(a.reserved_risk-b.reserved_risk)<=eps &&
             MathAbs(a.reserved_margin-b.reserved_margin)<=eps);
     }

   bool ParseRecord(const string line,STR1_PendingOrderRecord &row,string &reason)
     {
      reason="";
      string fields[];
      ushort separator=(ushort)StringGetCharacter("|",0);
      int count=StringSplit(line,separator,fields);
      if(count!=32 || fields[0]!=STR1_PENDING_JOURNAL_SCHEMA)
        {
         reason="PENDING_JOURNAL_SCHEMA_OR_WIDTH_INVALID";
         return false;
        }
      row.intent_id=fields[1];
      row.strategy_id=fields[2];
      row.strategy_version=fields[3];
      row.symbol=fields[4];
      row.magic_number=(ulong)StringToInteger(fields[5]);
      row.side=(ENUM_STR1_SIDE)StringToInteger(fields[6]);
      row.volume=StringToDouble(fields[7]);
      row.reference_bid=StringToDouble(fields[8]);
      row.reference_ask=StringToDouble(fields[9]);
      row.source_quote_time_msc=(long)StringToInteger(fields[10]);
      row.trigger_price=StringToDouble(fields[11]);
      row.limit_price=StringToDouble(fields[12]);
      row.stop_loss_price=StringToDouble(fields[13]);
      row.take_profit_price=StringToDouble(fields[14]);
      row.max_risk_account_currency=StringToDouble(fields[15]);
      row.max_spread_points=(int)StringToInteger(fields[16]);
      row.max_quote_age_seconds=(int)StringToInteger(fields[17]);
      row.intent_created_at=(datetime)StringToInteger(fields[18]);
      row.intent_expires_at=(datetime)StringToInteger(fields[19]);
      row.expiration_time=(datetime)StringToInteger(fields[20]);
      row.risk_policy_id=fields[21];
      row.risk_policy_fingerprint=fields[22];
      row.intent_fingerprint=fields[23];
      row.reserved_risk=StringToDouble(fields[24]);
      row.reserved_margin=StringToDouble(fields[25]);
      row.updated_at=(datetime)StringToInteger(fields[26]);
      row.order_ticket=(ulong)StringToInteger(fields[27]);
      row.filled_volume=StringToDouble(fields[28]);
      row.position_identifier=(ulong)StringToInteger(fields[29]);
      row.position_ticket=(ulong)StringToInteger(fields[30]);
      int state_value=(int)StringToInteger(fields[31]);
      if(!ValidState(state_value))
        {
         reason="PENDING_JOURNAL_STATE_INVALID";
         return false;
        }
      row.state=(ENUM_STR1_PENDING_STATE)state_value;

      bool prices_valid=(MathIsValidNumber(row.volume) &&
                         MathIsValidNumber(row.reference_bid) &&
                         MathIsValidNumber(row.reference_ask) &&
                         MathIsValidNumber(row.trigger_price) &&
                         MathIsValidNumber(row.limit_price) &&
                         MathIsValidNumber(row.stop_loss_price) &&
                         MathIsValidNumber(row.take_profit_price) &&
                         MathIsValidNumber(row.max_risk_account_currency) &&
                         MathIsValidNumber(row.reserved_risk) &&
                         MathIsValidNumber(row.reserved_margin) &&
                         MathIsValidNumber(row.filled_volume));
      if(!STR1_IsSafeToken(row.intent_id,6,48) ||
         !STR1_IsSafeToken(row.strategy_id,3,32) ||
         !STR1_IsSafeToken(row.strategy_version,1,24) ||
         !STR1_IsSafeToken(row.symbol,3,32) ||
         !STR1_IsSafeToken(row.risk_policy_id,3,32) ||
         !STR1_IsSafeToken(row.risk_policy_fingerprint,1,24) ||
         !STR1_IsSafeToken(row.intent_fingerprint,1,24) ||
         row.magic_number==0 ||
         (row.side!=STR1_SIDE_BUY && row.side!=STR1_SIDE_SELL) ||
         !prices_valid ||
         row.volume<=0.0 || row.reference_bid<=0.0 ||
         row.reference_ask<row.reference_bid ||
         row.source_quote_time_msc<=0 ||
         row.trigger_price<=0.0 || row.limit_price<=0.0 ||
         row.stop_loss_price<=0.0 || row.take_profit_price<0.0 ||
         row.max_risk_account_currency<=0.0 ||
         row.max_spread_points<=0 || row.max_quote_age_seconds<1 ||
         row.max_quote_age_seconds>30 ||
         row.intent_created_at<=0 || row.intent_expires_at<=row.intent_created_at ||
         row.updated_at<row.intent_created_at ||
         row.expiration_time<=row.intent_created_at ||
         row.reserved_risk<=0.0 || row.reserved_margin<=0.0 ||
         row.updated_at<=0 || row.filled_volume<0.0 ||
         row.filled_volume>row.volume+0.00000001 ||
         fields[5]!=(string)row.magic_number ||
         fields[6]!=(string)row.side ||
         fields[10]!=StringFormat("%I64d",row.source_quote_time_msc) ||
         fields[16]!=(string)row.max_spread_points ||
         fields[17]!=(string)row.max_quote_age_seconds ||
         fields[18]!=StringFormat("%I64d",(long)row.intent_created_at) ||
         fields[19]!=StringFormat("%I64d",(long)row.intent_expires_at) ||
         fields[20]!=StringFormat("%I64d",(long)row.expiration_time) ||
         fields[26]!=StringFormat("%I64d",(long)row.updated_at) ||
         fields[27]!=(string)row.order_ticket ||
         fields[29]!=(string)row.position_identifier ||
         fields[30]!=(string)row.position_ticket ||
         fields[31]!=(string)state_value)
        {
         reason="PENDING_JOURNAL_RECORD_FIELDS_INVALID";
         return false;
        }

      if(row.side==STR1_SIDE_BUY)
        {
         if(!(row.trigger_price>row.limit_price &&
              row.stop_loss_price<row.limit_price &&
              (row.take_profit_price==0.0 || row.take_profit_price>row.limit_price)))
           {
            reason="PENDING_JOURNAL_BUY_GEOMETRY_INVALID";
            return false;
           }
        }
      else if(!(row.trigger_price<row.limit_price &&
                row.stop_loss_price>row.limit_price &&
                (row.take_profit_price==0.0 ||
                 (row.take_profit_price>0.0 && row.take_profit_price<row.limit_price))))
        {
         reason="PENDING_JOURNAL_SELL_GEOMETRY_INVALID";
         return false;
        }
      return true;
     }

   bool LoadRecords(const int journal_handle,STR1_PendingOrderRecord &rows[],string &reason)
     {
      reason="";
      ArrayResize(rows,0);
      ulong size=FileSize(journal_handle);
      if(size<m_journal_size_seen)
        {
         reason=STR1_CLASS_MISSING+"PENDING_JOURNAL_SHRANK_DURING_SESSION";
         return false;
        }
      string lines[];
      if(!STR1_ReadStrictRecords(journal_handle,lines,reason))
        {
         reason+=" PENDING_JOURNAL";
         return false;
        }
      if(ArraySize(lines)==0)
        {
         // Empty is acceptable only after a committed explicit setup. Whether
         // the ledger then expects records is checked by the adapter
         // (CheckPersistenceConsistency), which sees both files.
         STR1_AccountIdentity identity;
         STR1_ReadAccountIdentity(identity);
         STR1_SetupRecord audit;
         datetime intent_time=0;
         string detail="";
         if(STR1_SetupEvidence(m_paths,identity,audit,intent_time,detail)!=
            STR1_SETUP_EVIDENCE_COMMITTED)
           {
            reason=STR1_CLASS_EMPTY_UNPROVEN+"PENDING_JOURNAL "+detail;
            return false;
           }
        }
      for(int i=0;i<ArraySize(lines);i++)
        {
         string line=lines[i];
         int line_number=i+1;
         STR1_PendingOrderRecord parsed;
         string parse_reason="";
         if(!ParseRecord(line,parsed,parse_reason))
           {
            reason=JournalLineClass(line)+parse_reason+"_LINE_"+(string)line_number;
            return false;
           }
         int index=FindRecord(rows,parsed.intent_id);
         if(index<0)
           {
            if(parsed.state!=STR1_PENDING_PREPARED ||
               parsed.order_ticket!=0 ||
               parsed.position_identifier!=0 ||
               parsed.position_ticket!=0 ||
               parsed.filled_volume!=0.0 ||
               ArraySize(rows)>=STR1_PENDING_JOURNAL_MAX_ROWS)
              {
               reason=STR1_CLASS_CORRUPT+"PENDING_JOURNAL_FIRST_EVENT_INVALID_OR_CAPACITY_EXCEEDED";
               return false;
              }
            int n=ArraySize(rows);
            if(ArrayResize(rows,n+1)!=n+1)
              {
               reason="PENDING_JOURNAL_MEMORY_ALLOCATION_FAILED";
               return false;
              }
            CopyRecord(rows[n],parsed);
            continue;
           }

         STR1_PendingOrderRecord prior;
         CopyRecord(prior,rows[index]);
         if(!SameImmutableFields(prior,parsed) ||
            parsed.updated_at<prior.updated_at ||
            (prior.order_ticket>0 && parsed.order_ticket!=prior.order_ticket) ||
            (prior.position_identifier>0 &&
             parsed.position_identifier!=prior.position_identifier) ||
            (prior.position_ticket>0 && parsed.position_ticket!=prior.position_ticket) ||
            parsed.filled_volume+0.00000001<prior.filled_volume ||
            parsed.filled_volume>parsed.volume+0.00000001 ||
            !ValidTransition(prior.state,parsed.state))
           {
            reason=STR1_CLASS_CORRUPT+"PENDING_JOURNAL_MUTABLE_FIELDS_OR_TRANSITION_INVALID_LINE_"+(string)line_number;
            return false;
           }
         CopyRecord(rows[index],parsed);
        }
      m_journal_size_seen=size;
      return true;
     }

   // Diagnosis only: every class refuses the journal.
   string JournalLineClass(const string line)
     {
      string fields[];
      int count=StringSplit(line,(ushort)StringGetCharacter("|",0),fields);
      if(count>0 && fields[0]!=STR1_PENDING_JOURNAL_SCHEMA)
         return STR1_CLASS_UNSUPPORTED_SCHEMA;
      if(count==32 && STR1_IsLegacyTimestamp(fields[26]))
         return STR1_CLASS_LEGACY_TIMESTAMP;
      return STR1_CLASS_CORRUPT;
     }

   bool AppendSnapshot(const int journal_handle,const STR1_PendingOrderRecord &row,
                       string &reason)
     {
      reason="";
      string line=STR1_PENDING_JOURNAL_SCHEMA+"|"+row.intent_id+"|"+
                  row.strategy_id+"|"+row.strategy_version+"|"+row.symbol+"|"+
                  (string)row.magic_number+"|"+(string)row.side+"|"+
                  DoubleToString(row.volume,8)+"|"+
                  DoubleToString(row.reference_bid,12)+"|"+
                  DoubleToString(row.reference_ask,12)+"|"+
                  StringFormat("%I64d",row.source_quote_time_msc)+"|"+
                  DoubleToString(row.trigger_price,12)+"|"+
                  DoubleToString(row.limit_price,12)+"|"+
                  DoubleToString(row.stop_loss_price,12)+"|"+
                  DoubleToString(row.take_profit_price,12)+"|"+
                  DoubleToString(row.max_risk_account_currency,8)+"|"+
                  (string)row.max_spread_points+"|"+
                  (string)row.max_quote_age_seconds+"|"+
                  StringFormat("%I64d",(long)row.intent_created_at)+"|"+
                  StringFormat("%I64d",(long)row.intent_expires_at)+"|"+
                  StringFormat("%I64d",(long)row.expiration_time)+"|"+
                  row.risk_policy_id+"|"+row.risk_policy_fingerprint+"|"+
                  row.intent_fingerprint+"|"+
                  DoubleToString(row.reserved_risk,8)+"|"+
                  DoubleToString(row.reserved_margin,8)+"|"+
                  StringFormat("%I64d",(long)row.updated_at)+"|"+
                  (string)row.order_ticket+"|"+
                  DoubleToString(row.filled_volume,8)+"|"+
                  (string)row.position_identifier+"|"+
                  (string)row.position_ticket+"|"+(string)row.state;
      if(!FileSeek(journal_handle,0,SEEK_END))
        {
         reason="PENDING_JOURNAL_APPEND_SEEK_FAILED";
         return false;
        }
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.journal_append_fail))
        {
         reason="PENDING_JOURNAL_APPEND_WRITE_FAILED_OR_SHORT fault_injected_fail";
         return false;
        }
      if(STR1_FaultTake(g_str1_faults.journal_short_write))
        {
         FileWriteString(journal_handle,StringSubstr(line,0,StringLen(line)/2));
         FileFlush(journal_handle);
         reason="PENDING_JOURNAL_APPEND_WRITE_FAILED_OR_SHORT fault_injected_short";
         return false;
        }
#endif
      ResetLastError();
      uint written=FileWriteString(journal_handle,line+"\r\n");
      uint expected=(uint)StringLen(line)+2;
      // ">= expected" tolerates any text-mode newline translation; only a
      // short write (torn record) is rejected.
      if(written==0 || written<expected)
        {
         // A short write leaves a torn final line. The next LoadRecords fails
         // closed on it; the caller must treat this transition as not durable.
         reason="PENDING_JOURNAL_APPEND_WRITE_FAILED_OR_SHORT written="+(string)written+
                " expected="+(string)expected+" error="+(string)GetLastError();
         return false;
        }
      FileFlush(journal_handle);
      return true;
     }

   void CopyIntentToRecord(const STR1_TradeIntent &intent,
                           const STR1_RiskPolicy &policy,
                           const STR1_RiskDecision &decision,
                           STR1_PendingOrderRecord &row)
     {
      row.intent_id=intent.intent_id;
      row.strategy_id=intent.strategy_id;
      row.strategy_version=intent.strategy_version;
      row.symbol=intent.symbol;
      row.magic_number=intent.magic_number;
      row.side=intent.side;
      row.volume=decision.approved_volume;
      row.reference_bid=intent.reference_bid;
      row.reference_ask=intent.reference_ask;
      row.source_quote_time_msc=intent.source_quote_time_msc;
      row.trigger_price=intent.pending_trigger_price;
      row.limit_price=intent.pending_limit_price;
      row.stop_loss_price=intent.stop_loss_price;
      row.take_profit_price=intent.take_profit_price;
      row.max_risk_account_currency=intent.max_risk_account_currency;
      row.max_spread_points=intent.max_spread_points;
      row.max_quote_age_seconds=intent.max_quote_age_seconds;
      row.intent_created_at=intent.created_at;
      row.intent_expires_at=intent.expires_at;
      row.expiration_time=intent.pending_expiration;
      row.risk_policy_id=policy.policy_id;
      row.risk_policy_fingerprint=decision.policy_fingerprint;
      row.intent_fingerprint=decision.intent_fingerprint;
      row.reserved_risk=decision.reserved_risk;
      row.reserved_margin=decision.required_margin;
      row.updated_at=STR1_ServerTime();
      row.order_ticket=0;
      row.filled_volume=0.0;
      row.position_identifier=0;
      row.position_ticket=0;
      row.state=STR1_PENDING_PREPARED;
     }

public:
   CSTR1PendingOrderJournal(void)
     {
      m_account_key="";
      m_lock_path="";
      m_journal_path="";
      m_initialized=false;
      m_journal_size_seen=0;
     }

   bool Init(string &reason)
     {
      reason="";
      if(AccountInfoInteger(ACCOUNT_LOGIN)<=0 ||
         AccountInfoString(ACCOUNT_COMPANY)=="" ||
         AccountInfoString(ACCOUNT_SERVER)=="" ||
         AccountInfoString(ACCOUNT_CURRENCY)=="")
        {
         reason="PENDING_JOURNAL_ACCOUNT_IDENTITY_UNAVAILABLE";
         return false;
        }
      m_account_key=BuildAccountKey();
      string folder="TickScalper\\PendingOrders";
      STR1_BuildSetupPaths("TickScalper",m_account_key,m_paths);
      m_witness.SetPath(m_paths.witness_journal);
      m_lock_path=folder+"\\"+m_account_key+".lock";
      m_journal_path=folder+"\\"+m_account_key+".events";
      int lock_handle=INVALID_HANDLE,journal_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,journal_handle,reason)) return false;
      STR1_PendingOrderRecord rows[];
      bool ok=LoadRecords(journal_handle,rows,reason);
      EndTransaction(lock_handle,journal_handle);
      m_initialized=ok;
      return ok;
     }

   bool IsInitialized(void) { return m_initialized; }

   // How the journal compared with its witness when it was last opened:
   // STR1_WITNESS_OK, _UNPROVEN or _CONTRADICTS.
   int WitnessState(string &reason)
     {
      reason=(m_witness_note==""?"WITNESS_NOT_UPDATED":m_witness_note)+" PENDING_JOURNAL";
      return m_witness.State();
     }

#ifdef STR1_FAULT_INJECTION
   bool InitForFaultTest(const string account_key,string &reason)
     {
      reason="";
      m_account_key=account_key;
      string folder="TickScalper\\FaultTest\\PendingOrders";
      STR1_BuildSetupPaths("TickScalper\\FaultTest",m_account_key,m_paths);
      m_witness.SetPath(m_paths.witness_journal);
      m_lock_path=folder+"\\"+m_account_key+".lock";
      m_journal_path=folder+"\\"+m_account_key+".events";
      int lock_handle=INVALID_HANDLE,journal_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,journal_handle,reason)) return false;
      STR1_PendingOrderRecord rows[];
      bool ok=LoadRecords(journal_handle,rows,reason);
      EndTransaction(lock_handle,journal_handle);
      m_initialized=ok;
      return ok;
     }
   string FaultTestJournalPath(void) { return m_journal_path; }
   string FaultTestLockPath(void) { return m_lock_path; }
#endif

   bool StorePrepared(const STR1_TradeIntent &intent,const STR1_RiskPolicy &policy,
                      const STR1_RiskDecision &decision,string &reason)
     {
      reason="";
      if(!m_initialized || intent.entry_kind!=STR1_ENTRY_STOP_LIMIT ||
         !decision.allowed || decision.reason_code!=STR1_RISK_ALLOW ||
         decision.intent_id!=intent.intent_id ||
         decision.policy_id!=policy.policy_id ||
         decision.approved_volume<=0.0 ||
         decision.intent_fingerprint=="")
        {
         reason="PENDING_JOURNAL_PREPARED_DECISION_OR_ENTRY_KIND_INVALID";
         return false;
        }
      STR1_PendingOrderRecord row;
      CopyIntentToRecord(intent,policy,decision,row);
      if(row.updated_at<=0 || row.expiration_time<=row.updated_at ||
         row.volume<=0.0 || row.reserved_risk<=0.0 || row.reserved_margin<=0.0 ||
         !STR1_IsSafeToken(row.intent_id,6,48) ||
         !STR1_IsSafeToken(row.strategy_id,3,32) ||
         !STR1_IsSafeToken(row.strategy_version,1,24) ||
         !STR1_IsSafeToken(row.symbol,3,32) ||
         !STR1_IsSafeToken(row.risk_policy_id,3,32) ||
         !STR1_IsSafeToken(row.risk_policy_fingerprint,1,24) ||
         !STR1_IsSafeToken(row.intent_fingerprint,1,24))
        {
         reason="PENDING_JOURNAL_PREPARED_RECORD_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,journal_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,journal_handle,reason)) return false;
      STR1_PendingOrderRecord rows[];
      if(!LoadRecords(journal_handle,rows,reason))
        {
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      if(FindRecord(rows,row.intent_id)>=0)
        {
         reason="PENDING_JOURNAL_INTENT_ID_NEVER_REUSABLE";
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      for(int i=0;i<ArraySize(rows);i++)
         if(row.updated_at<rows[i].updated_at)
           {
            reason="EVENT_TIME_BEFORE_PERSISTED_HISTORY PENDING_JOURNAL_PREPARED";
            EndTransaction(lock_handle,journal_handle);
            return false;
           }
      bool ok=AppendSnapshot(journal_handle,row,reason);
      EndTransaction(lock_handle,journal_handle);
      return ok;
     }

   bool Update(const string intent_id,const ENUM_STR1_PENDING_STATE next_state,
               const ulong order_ticket,const double filled_volume,
               const ulong position_identifier,const ulong position_ticket,
               string &reason)
     {
      reason="";
      if(!m_initialized || !STR1_IsSafeToken(intent_id,6,48) ||
         !ValidState((int)next_state) ||
         !MathIsValidNumber(filled_volume) || filled_volume<0.0)
        {
         reason="PENDING_JOURNAL_UPDATE_INPUT_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,journal_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,journal_handle,reason)) return false;
      STR1_PendingOrderRecord rows[];
      if(!LoadRecords(journal_handle,rows,reason))
        {
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      int index=FindRecord(rows,intent_id);
      if(index<0)
        {
         reason="PENDING_JOURNAL_INTENT_NOT_FOUND";
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      STR1_PendingOrderRecord row;
      CopyRecord(row,rows[index]);
      if(!ValidTransition(row.state,next_state) ||
         (row.order_ticket>0 && order_ticket!=row.order_ticket) ||
         (row.position_identifier>0 && position_identifier!=row.position_identifier) ||
         (row.position_ticket>0 && position_ticket!=row.position_ticket) ||
         filled_volume+0.00000001<row.filled_volume ||
         filled_volume>row.volume+0.00000001)
        {
         reason="PENDING_JOURNAL_UPDATE_TRANSITION_IDENTITY_OR_VOLUME_INVALID";
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      if(order_ticket>0) row.order_ticket=order_ticket;
      if(position_identifier>0) row.position_identifier=position_identifier;
      if(position_ticket>0) row.position_ticket=position_ticket;
      row.state=next_state;
      row.filled_volume=filled_volume;
      row.updated_at=STR1_ServerTime();
      if(row.updated_at<=0 || row.updated_at<rows[index].updated_at)
        {
         reason="PENDING_JOURNAL_UPDATE_TIMESTAMP_INVALID";
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      bool ok=AppendSnapshot(journal_handle,row,reason);
      EndTransaction(lock_handle,journal_handle);
      return ok;
     }

   bool Get(const string intent_id,STR1_PendingOrderRecord &record,
            bool &found,string &reason)
     {
      reason="";
      found=false;
      if(!m_initialized || !STR1_IsSafeToken(intent_id,6,48))
        {
         reason="PENDING_JOURNAL_GET_INPUT_INVALID";
         return false;
        }
      int lock_handle=INVALID_HANDLE,journal_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,journal_handle,reason)) return false;
      STR1_PendingOrderRecord rows[];
      if(!LoadRecords(journal_handle,rows,reason))
        {
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      int index=FindRecord(rows,intent_id);
      if(index>=0)
        {
         CopyRecord(record,rows[index]);
         found=true;
        }
      EndTransaction(lock_handle,journal_handle);
      return true;
     }

   bool GetAll(STR1_PendingOrderRecord &records[],string &reason)
     {
      reason="";
      ArrayResize(records,0);
      if(!m_initialized)
        {
         reason="PENDING_JOURNAL_NOT_INITIALIZED";
         return false;
        }
      int lock_handle=INVALID_HANDLE,journal_handle=INVALID_HANDLE;
      if(!BeginTransaction(lock_handle,journal_handle,reason)) return false;
      STR1_PendingOrderRecord rows[];
      if(!LoadRecords(journal_handle,rows,reason))
        {
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      if(ArrayResize(records,ArraySize(rows))!=ArraySize(rows))
        {
         reason="PENDING_JOURNAL_OUTPUT_ALLOCATION_FAILED";
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      for(int i=0;i<ArraySize(rows);i++)
         CopyRecord(records[i],rows[i]);
      EndTransaction(lock_handle,journal_handle);
      return true;
     }

   bool HasUnresolvedRecords(bool &unresolved,string &reason)
     {
      reason="";
      unresolved=false;
      STR1_PendingOrderRecord rows[];
      if(!GetAll(rows,reason)) return false;
      for(int i=0;i<ArraySize(rows);i++)
         if(!TerminalState(rows[i].state))
           {
            unresolved=true;
            return true;
           }
      return true;
     }
  };

#endif // STR1_PENDING_ORDER_JOURNAL_MQH
