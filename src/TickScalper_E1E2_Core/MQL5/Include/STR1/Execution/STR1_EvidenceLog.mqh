//+------------------------------------------------------------------+
//| STR1_EvidenceLog.mqh                                             |
//| 1. A witness: a second, append-only note of how long each record |
//|    file was and what it contained, kept in this terminal's own   |
//|    MQL5\Files and not in Common\Files. It shows that a file was  |
//|    emptied, replaced or put back to an older copy, even when all |
//|    files in Common were changed together.                        |
//| 2. A small append-only log with sequence number, checksum and    |
//|    read-back, used for the run register and the chart register.  |
//| The setup tool creates the witnesses, so a missing one is never  |
//| normal, and an account can only trade from the terminal folder in|
//| which it was set up. Nothing here repairs, shortens or deletes a |
//| file. If both folders are put back together, nothing shows it.   |
//+------------------------------------------------------------------+
#ifndef STR1_EVIDENCE_LOG_MQH
#define STR1_EVIDENCE_LOG_MQH

#include "STR1_ExecutionContracts.mqh"

#define STR1_WITNESS_SCHEMA "STR1WIT1"
#define STR1_WITNESS_OK          1  // the file still starts with everything seen before
#define STR1_WITNESS_UNPROVEN    0  // no usable witness: readable, but no new exposure
#define STR1_WITNESS_CONTRADICTS -1 // the file is shorter or different than before

// Hash of the first `length` bytes of an open FILE_BIN file.
bool STR1_HashFilePrefix(const int handle,const ulong length,string &hash_text)
  {
   ulong hash=1469598103934665603;
   uchar bytes[];
   if(length>0)
     {
      if(length>=INT_MAX || !FileSeek(handle,0,SEEK_SET) ||
         (ulong)FileReadArray(handle,bytes,0,(int)length)!=length) return false;
      for(int i=0;i<(int)length;i++)
        {
         hash^=(ulong)bytes[i];
         hash*=1099511628211;
        }
     }
   hash_text=(string)hash;
   return true;
  }

class CSTR1Witness
  {
private:
   string m_path;     // in this terminal's MQL5\Files
   long   m_sequence;
   ulong  m_size;
   string m_hash;
   int    m_state;

   // The last record of the witness; every record must be intact and in order.
   bool ReadLast(bool &present)
     {
      present=true;
      m_sequence=0; m_size=0; m_hash="";
      ResetLastError();
      if(!FileIsExist(m_path))
        {
         present=(GetLastError()!=ERR_FILE_NOT_EXIST);
         return !present;
        }
      int handle=INVALID_HANDLE;
      for(int i=0;i<STR1_FILE_LOCK_ATTEMPTS && handle==INVALID_HANDLE;i++)
        {
         if(i>0) Sleep(STR1_FILE_LOCK_RETRY_MS);
         handle=FileOpen(m_path,FILE_READ|FILE_BIN|FILE_ANSI|FILE_SHARE_READ);
        }
      if(handle==INVALID_HANDLE) return false;
      string lines[],detail="";
      bool ok=STR1_ReadStrictRecords(handle,lines,detail);
      FileClose(handle);
      if(!ok || ArraySize(lines)==0) return false;
      for(int i=0;i<ArraySize(lines);i++)
        {
         string f[];
         if(StringSplit(lines[i],(ushort)StringGetCharacter("|",0),f)!=5 ||
            f[0]!=STR1_WITNESS_SCHEMA || f[1]!=(string)(i+1)) return false;
         string body=f[0]+"|"+f[1]+"|"+f[2]+"|"+f[3];
         ulong size=(ulong)StringToInteger(f[2]);
         if(f[4]!=(string)STR1_Hash64(body) || f[2]!=(string)size || size<m_size) return false;
         m_sequence=i+1; m_size=size; m_hash=f[3];
        }
      return true;
     }

   bool Write(const ulong size,const string hash)
     {
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.witness_write_fail)) return false;
#endif
      string line=string(STR1_WITNESS_SCHEMA)+"|"+(string)(m_sequence+1)+"|"+(string)size+"|"+hash;
      line+="|"+(string)STR1_Hash64(line)+"\r\n";
      int out=FileOpen(m_path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI);
      if(out==INVALID_HANDLE) return false;
      bool ok=(FileSeek(out,0,SEEK_END) && FileWriteString(out,line)==(uint)StringLen(line));
      FileFlush(out);
      FileClose(out);
      if(ok) { m_sequence++; m_size=size; m_hash=hash; }
      return ok;
     }

public:
   CSTR1Witness(void) { m_path=""; m_sequence=0; m_size=0; m_hash=""; m_state=STR1_WITNESS_UNPROVEN; }
   void SetPath(const string path) { m_path=path; m_state=STR1_WITNESS_UNPROVEN; }
   string Path(void) { return m_path; }
   int  State(void) { return m_state; }

   // Compares an open file with the witness. A longer file is accepted: the
   // file is written first, so a stop in between leaves the witness behind.
   int Verify(const int handle,string &reason)
     {
      reason="";
      m_state=STR1_WITNESS_UNPROVEN;
      ulong size=FileSize(handle);
      bool present=false;
      if(!ReadLast(present)) { reason="WITNESS_UNREADABLE"; return m_state; }
      if(!present)
        {
         reason="WITNESS_MISSING_SETUP_WAS_NOT_DONE_IN_THIS_TERMINAL";
         return m_state;
        }
      string now_hash="";
      if(size<m_size) m_state=STR1_WITNESS_CONTRADICTS;
      else if(m_size==0) m_state=STR1_WITNESS_OK;
      else if(!STR1_HashFilePrefix(handle,m_size,now_hash)) { reason="RECORDS_UNREADABLE"; return m_state; }
      else m_state=(now_hash==m_hash?STR1_WITNESS_OK:STR1_WITNESS_CONTRADICTS);
      if(m_state==STR1_WITNESS_CONTRADICTS)
         reason="RECORDS_REPLACED_OR_ROLLED_BACK size="+(string)size+" seen_before="+(string)m_size;
      return m_state;
     }

   // The file does not exist: right only if it never held anything.
   int VerifyAbsent(string &reason)
     {
      reason="";
      m_state=STR1_WITNESS_UNPROVEN;
      bool present=false;
      if(!ReadLast(present)) reason="WITNESS_UNREADABLE";
      else if(!present) reason="WITNESS_MISSING_SETUP_WAS_NOT_DONE_IN_THIS_TERMINAL";
      else if(m_size>0) { m_state=STR1_WITNESS_CONTRADICTS; reason="RECORDS_MISSING_BUT_SEEN_BEFORE"; }
      else m_state=STR1_WITNESS_OK;
      return m_state;
     }

   // Setup tool only: the first record, for a file that holds nothing yet.
   bool Create(void)
     {
      bool present=true;
      if(!ReadLast(present) || present) return false;
      return(Write(0,"0") && ReadLast(present) && present);
     }

   // Notes the file as it is now. Only after Verify found nothing wrong, so
   // that a changed file can never be made to look right.
   bool Record(const int handle)
     {
      if(m_state!=STR1_WITNESS_OK) return false;
      ulong size=FileSize(handle);
      string hash="";
      bool ok=STR1_HashFilePrefix(handle,size,hash);
      if(ok && size==m_size) return true;
      if(ok && Write(size,hash)) return true;
      m_state=STR1_WITNESS_UNPROVEN;
      return false;
     }
  };

// schema|sequence|<body>|checksum, one record per line, in Common\Files. The
// caller holds the account lock during every call.
class CSTR1EvidenceLog
  {
private:
   string m_path;
   string m_schema;
   CSTR1Witness m_witness;

public:
   void SetPath(const string schema,const string path,const string witness_path)
     {
      m_schema=schema; m_path=path;
      m_witness.SetPath(witness_path);
     }
   string Path(void) { return m_path; }
   string WitnessPath(void) { return m_witness.Path(); }

   // The bodies of all records. False for anything damaged, replaced, missing
   // or without its witness. With proven=false a missing witness is accepted:
   // closing positions at the loss cap must not depend on it.
   bool Load(string &bodies[],string &reason,const bool proven=true)
     {
      reason="";
      ArrayResize(bodies,0);
      ResetLastError();
      if(!FileIsExist(m_path,FILE_COMMON))
        {
         if(GetLastError()!=ERR_FILE_NOT_EXIST) { reason=m_schema+"_PATH_STATE_UNKNOWN"; return false; }
         int state=m_witness.VerifyAbsent(reason);
         if(state==STR1_WITNESS_OK) return true;
         reason=(state==STR1_WITNESS_CONTRADICTS?STR1_CLASS_MISSING:"")+m_schema+" "+reason;
         return false;
        }
      int handle=FileOpen(m_path,FILE_READ|FILE_BIN|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ);
      if(handle==INVALID_HANDLE) { reason=m_schema+"_UNREADABLE"; return false; }
      string lines[];
      bool ok=STR1_ReadStrictRecords(handle,lines,reason);
      if(ok && ArraySize(lines)==0) { ok=false; reason=STR1_CLASS_EMPTY_UNPROVEN; }
      if(ok)
        {
         int state=m_witness.Verify(handle,reason);
         ok=(state==STR1_WITNESS_OK || (state==STR1_WITNESS_UNPROVEN && !proven));
         if(state==STR1_WITNESS_CONTRADICTS) reason=STR1_CLASS_CORRUPT+reason;
        }
      FileClose(handle);
      for(int i=0;i<ArraySize(lines) && ok;i++)
        {
         string prefix=m_schema+"|"+(string)(i+1)+"|";
         int last=StringLen(lines[i])-1;
         while(last>=0 && StringGetCharacter(lines[i],last)!='|') last--;
         string head=StringSubstr(lines[i],0,MathMax(last,0));
         ok=(StringFind(lines[i],prefix)==0 && last>StringLen(prefix) &&
             StringSubstr(lines[i],last+1)==(string)STR1_Hash64(head));
         if(!ok) reason=STR1_CLASS_CORRUPT+"LINE_"+(string)(i+1);
         else
           {
            ArrayResize(bodies,i+1);
            bodies[i]=StringSubstr(head,StringLen(prefix));
           }
        }
      if(!ok) { ArrayResize(bodies,0); reason+=" "+m_schema; }
      return ok;
     }

   // Appends one record, reads the file back and notes it in the witness. A
   // failure leaves the log unusable for new exposure, never usable by luck.
   bool Append(const string body,string &reason)
     {
      string before[];
      if(!Load(before,reason)) return false;
      string line=m_schema+"|"+(string)(ArraySize(before)+1)+"|"+body;
      line+="|"+(string)STR1_Hash64(line)+"\r\n";
#ifdef STR1_FAULT_INJECTION
      if(STR1_FaultTake(g_str1_faults.register_append_fail))
        { reason=m_schema+"_APPEND_FAILED fault_injected"; return false; }
      if(STR1_FaultTake(g_str1_faults.register_short_write))
         line=StringSubstr(line,0,StringLen(line)/2);
#endif
      int handle=FileOpen(m_path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE) { reason=m_schema+"_APPEND_OPEN_FAILED"; return false; }
      bool ok=(FileSeek(handle,0,SEEK_END) &&
               FileWriteString(handle,line)==(uint)StringLen(line));
      FileFlush(handle);
      ok=(ok && m_witness.Record(handle));
      FileClose(handle);
      string after[];
      ok=(ok && Load(after,reason) && ArraySize(after)==ArraySize(before)+1 &&
          after[ArraySize(before)]==body);
      if(!ok && reason=="") reason=m_schema+"_APPEND_NOT_CONFIRMED";
      return ok;
     }
  };

#endif // STR1_EVIDENCE_LOG_MQH
