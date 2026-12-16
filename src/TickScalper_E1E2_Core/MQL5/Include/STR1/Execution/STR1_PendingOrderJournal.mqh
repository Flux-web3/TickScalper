#ifndef STR1_PENDING_ORDER_JOURNAL_MQH
#define STR1_PENDING_ORDER_JOURNAL_MQH

#include "STR1_ExecutionContracts.mqh"

#define STR1_PENDING_JOURNAL_SCHEMA "STR1PEND1"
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
   string                  symbol;
   ulong                   magic_number;
   ENUM_STR1_SIDE          side;
   double                  volume;
   double                  trigger_price;
   double                  limit_price;
   double                  stop_loss_price;
   double                  take_profit_price;
   datetime                expiration_time;
   datetime                updated_at;
   ulong                   order_ticket;
   double                  filled_volume;
   ulong                   position_identifier;
   ENUM_STR1_PENDING_STATE state;
  };

class CSTR1PendingOrderJournal
  {
private:
   string m_account_key;
   string m_lock_path;
   string m_journal_path;
   bool   m_initialized;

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
      ResetLastError();
      lock_handle=FileOpen(m_lock_path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(lock_handle==INVALID_HANDLE)
        {
         reason="PENDING_JOURNAL_LOCK_UNAVAILABLE error="+(string)GetLastError();
         return false;
        }
      ResetLastError();
      journal_handle=FileOpen(m_journal_path,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(journal_handle==INVALID_HANDLE)
        {
         reason="PENDING_JOURNAL_OPEN_FAILED error="+(string)GetLastError();
         FileClose(lock_handle);
         lock_handle=INVALID_HANDLE;
         return false;
        }
      return true;
     }

   void EndTransaction(const int lock_handle,const int journal_handle)
     {
      if(journal_handle!=INVALID_HANDLE) FileClose(journal_handle);
      if(lock_handle!=INVALID_HANDLE) FileClose(lock_handle);
     }

   void CopyRecord(STR1_PendingOrderRecord &dst,const STR1_PendingOrderRecord &src)
     {
      dst.intent_id=src.intent_id;
      dst.symbol=src.symbol;
      dst.magic_number=src.magic_number;
      dst.side=src.side;
      dst.volume=src.volume;
      dst.trigger_price=src.trigger_price;
      dst.limit_price=src.limit_price;
      dst.stop_loss_price=src.stop_loss_price;
      dst.take_profit_price=src.take_profit_price;
      dst.expiration_time=src.expiration_time;
      dst.updated_at=src.updated_at;
      dst.order_ticket=src.order_ticket;
      dst.filled_volume=src.filled_volume;
      dst.position_identifier=src.position_identifier;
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

   bool ValidTransition(const ENUM_STR1_PENDING_STATE prior,
                        const ENUM_STR1_PENDING_STATE next)
     {
      if(prior==next)
         return(next==STR1_PENDING_WORKING ||
                next==STR1_PENDING_ACTIVATED ||
                next==STR1_PENDING_PARTIAL_FILL ||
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
                   next==STR1_PENDING_UNKNOWN_HALTED);
         case STR1_PENDING_FILLED_UNPROTECTED:
            return(next==STR1_PENDING_PROTECTED ||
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
                   next==STR1_PENDING_CANCELLED_NO_FILL);
        }
      return false;
     }

   bool SameImmutableFields(const STR1_PendingOrderRecord &a,
                            const STR1_PendingOrderRecord &b)
     {
      double eps=0.00000001;
      return(a.intent_id==b.intent_id &&
             a.symbol==b.symbol &&
             a.magic_number==b.magic_number &&
             a.side==b.side &&
             MathAbs(a.volume-b.volume)<=eps &&
             MathAbs(a.trigger_price-b.trigger_price)<=eps &&
             MathAbs(a.limit_price-b.limit_price)<=eps &&
             MathAbs(a.stop_loss_price-b.stop_loss_price)<=eps &&
             MathAbs(a.take_profit_price-b.take_profit_price)<=eps &&
             a.expiration_time==b.expiration_time);
     }

   bool ParseRecord(const string line,STR1_PendingOrderRecord &row,string &reason)
     {
      reason="";
      string fields[];
      ushort separator=(ushort)StringGetCharacter("|",0);
      int count=StringSplit(line,separator,fields);
      if(count!=16 || fields[0]!=STR1_PENDING_JOURNAL_SCHEMA)
        {
         reason="PENDING_JOURNAL_SCHEMA_OR_WIDTH_INVALID";
         return false;
        }
      row.intent_id=fields[1];
      row.symbol=fields[2];
      row.magic_number=(ulong)StringToInteger(fields[3]);
      row.side=(ENUM_STR1_SIDE)StringToInteger(fields[4]);
      row.volume=StringToDouble(fields[5]);
      row.trigger_price=StringToDouble(fields[6]);
      row.limit_price=StringToDouble(fields[7]);
      row.stop_loss_price=StringToDouble(fields[8]);
      row.take_profit_price=StringToDouble(fields[9]);
      row.expiration_time=(datetime)StringToInteger(fields[10]);
      row.updated_at=(datetime)StringToInteger(fields[11]);
      row.order_ticket=(ulong)StringToInteger(fields[12]);
      row.filled_volume=StringToDouble(fields[13]);
      row.position_identifier=(ulong)StringToInteger(fields[14]);
      int state_value=(int)StringToInteger(fields[15]);
      if(!ValidState(state_value))
        {
         reason="PENDING_JOURNAL_STATE_INVALID";
         return false;
        }
      row.state=(ENUM_STR1_PENDING_STATE)state_value;
      if(!STR1_IsSafeToken(row.intent_id,6,48) ||
         !STR1_IsSafeToken(row.symbol,3,32) ||
         row.magic_number==0 ||
         (row.side!=STR1_SIDE_BUY && row.side!=STR1_SIDE_SELL) ||
         !MathIsValidNumber(row.volume) || row.volume<=0.0 ||
         !MathIsValidNumber(row.trigger_price) || row.trigger_price<=0.0 ||
         !MathIsValidNumber(row.limit_price) || row.limit_price<=0.0 ||
         !MathIsValidNumber(row.stop_loss_price) || row.stop_loss_price<=0.0 ||
         !MathIsValidNumber(row.take_profit_price) || row.take_profit_price<0.0 ||
         row.expiration_time<=0 || row.updated_at<=0 ||
         !MathIsValidNumber(row.filled_volume) || row.filled_volume<0.0 ||
         fields[3]!=(string)row.magic_number ||
         fields[10]!=StringFormat("%I64d",(long)row.expiration_time) ||
         fields[11]!=StringFormat("%I64d",(long)row.updated_at) ||
         fields[12]!=(string)row.order_ticket ||
         fields[14]!=(string)row.position_identifier ||
         fields[15]!=(string)state_value)
        {
         reason="PENDING_JOURNAL_RECORD_FIELDS_INVALID";
         return false;
        }
      return true;
     }

   bool LoadRecords(const int journal_handle,STR1_PendingOrderRecord &rows[],string &reason)
     {
      reason="";
      ArrayResize(rows,0);
      if(!FileSeek(journal_handle,0,SEEK_SET))
        {
         reason="PENDING_JOURNAL_SEEK_START_FAILED";
         return false;
        }
      int line_number=0;
      while(!FileIsEnding(journal_handle))
        {
         string line=FileReadString(journal_handle);
         if(line=="") continue;
         line_number++;
         STR1_PendingOrderRecord parsed;
         string parse_reason="";
         if(!ParseRecord(line,parsed,parse_reason))
           {
            reason=parse_reason+"_LINE_"+(string)line_number;
            return false;
           }
         int index=FindRecord(rows,parsed.intent_id);
         if(index<0)
           {
            if(parsed.state!=STR1_PENDING_PREPARED ||
               parsed.order_ticket!=0 ||
               parsed.position_identifier!=0 ||
               parsed.filled_volume!=0.0 ||
               ArraySize(rows)>=STR1_PENDING_JOURNAL_MAX_ROWS)
              {
               reason="PENDING_JOURNAL_FIRST_EVENT_INVALID_OR_CAPACITY_EXCEEDED";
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
            parsed.filled_volume+0.00000001<prior.filled_volume ||
            !ValidTransition(prior.state,parsed.state))
           {
            reason="PENDING_JOURNAL_MUTABLE_FIELDS_OR_TRANSITION_INVALID_LINE_"+(string)line_number;
            return false;
           }
         CopyRecord(rows[index],parsed);
        }
      return true;
     }

   bool AppendSnapshot(const int journal_handle,const STR1_PendingOrderRecord &row,
                       string &reason)
     {
      reason="";
      string line=STR1_PENDING_JOURNAL_SCHEMA+"|"+row.intent_id+"|"+row.symbol+"|"+
                  (string)row.magic_number+"|"+(string)row.side+"|"+
                  DoubleToString(row.volume,8)+"|"+
                  DoubleToString(row.trigger_price,12)+"|"+
                  DoubleToString(row.limit_price,12)+"|"+
                  DoubleToString(row.stop_loss_price,12)+"|"+
                  DoubleToString(row.take_profit_price,12)+"|"+
                  StringFormat("%I64d",(long)row.expiration_time)+"|"+
                  StringFormat("%I64d",(long)row.updated_at)+"|"+
                  (string)row.order_ticket+"|"+
                  DoubleToString(row.filled_volume,8)+"|"+
                  (string)row.position_identifier+"|"+(string)row.state;
      if(!FileSeek(journal_handle,0,SEEK_END))
        {
         reason="PENDING_JOURNAL_APPEND_SEEK_FAILED";
         return false;
        }
      ResetLastError();
      uint written=FileWriteString(journal_handle,line+"\r\n");
      if(written==0)
        {
         reason="PENDING_JOURNAL_APPEND_WRITE_FAILED error="+(string)GetLastError();
         return false;
        }
      FileFlush(journal_handle);
      return true;
     }

public:
   CSTR1PendingOrderJournal(void)
     {
      m_account_key="";
      m_lock_path="";
      m_journal_path="";
      m_initialized=false;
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

   bool StorePrepared(const STR1_PendingOrderRecord &input,string &reason)
     {
      reason="";
      if(!m_initialized)
        {
         reason="PENDING_JOURNAL_NOT_INITIALIZED";
         return false;
        }
      STR1_PendingOrderRecord row;
      CopyRecord(row,input);
      row.state=STR1_PENDING_PREPARED;
      row.updated_at=TimeTradeServer();
      if(!STR1_IsSafeToken(row.intent_id,6,48) ||
         !STR1_IsSafeToken(row.symbol,3,32) ||
         row.magic_number==0 ||
         (row.side!=STR1_SIDE_BUY && row.side!=STR1_SIDE_SELL) ||
         !MathIsValidNumber(row.volume) || row.volume<=0.0 ||
         !MathIsValidNumber(row.trigger_price) || row.trigger_price<=0.0 ||
         !MathIsValidNumber(row.limit_price) || row.limit_price<=0.0 ||
         !MathIsValidNumber(row.stop_loss_price) || row.stop_loss_price<=0.0 ||
         !MathIsValidNumber(row.take_profit_price) || row.take_profit_price<0.0 ||
         row.expiration_time<=row.updated_at)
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
      bool ok=AppendSnapshot(journal_handle,row,reason);
      EndTransaction(lock_handle,journal_handle);
      return ok;
     }

   bool Update(const string intent_id,const ENUM_STR1_PENDING_STATE next_state,
               const ulong order_ticket,const double filled_volume,
               const ulong position_identifier,string &reason)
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
         filled_volume+0.00000001<row.filled_volume ||
         (order_ticket>0 && row.order_ticket>0 && order_ticket!=row.order_ticket))
        {
         reason="PENDING_JOURNAL_UPDATE_TRANSITION_OR_IDENTITY_INVALID";
         EndTransaction(lock_handle,journal_handle);
         return false;
        }
      row.state=next_state;
      if(order_ticket>0) row.order_ticket=order_ticket;
      if(position_identifier>0) row.position_identifier=position_identifier;
      row.filled_volume=filled_volume;
      row.updated_at=TimeTradeServer();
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
  };

#endif // STR1_PENDING_ORDER_JOURNAL_MQH
