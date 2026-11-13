#ifndef TICKSCALPER_RUNSTREAM_MQH
#define TICKSCALPER_RUNSTREAM_MQH

#include <TickScalper/Core/Str1Csv.mqh>

// One output file with a bounded in-memory line queue.
//  - Open() refuses to reuse an existing file (no append, ever).
//  - Enqueue() never blocks and never drops silently: overflow or a bad field
//    count latches the stream into a failed state with an explicit reason.
//  - Drain() performs the only FileWriteString calls, in bounded batches, and
//    requires the returned byte count to equal StringLen(line) exactly (FILE_ANSI,
//    ASCII-only text: bytes written == characters written).
//  - FileFlush() has no success return value; no durability claim is made.
class CRunStream
  {
private:
   string  m_name;
   string  m_path;
   int     m_handle;
   int     m_expected_fields;
   string  m_queue[];
   int     m_capacity;
   int     m_head;
   int     m_count;
   int     m_high_water;
   ulong   m_accepted;
   ulong   m_written;
   ulong   m_overflow;
   ulong   m_write_failures;
   ulong   m_field_mismatch;
   bool    m_failed;
   string  m_fail_reason;
public:
                     CRunStream(void)
     {
      m_name="";
      m_path="";
      m_handle=INVALID_HANDLE;
      m_expected_fields=0;
      m_capacity=0;
      m_head=0;
      m_count=0;
      m_high_water=0;
      m_accepted=0;
      m_written=0;
      m_overflow=0;
      m_write_failures=0;
      m_field_mismatch=0;
      m_failed=false;
      m_fail_reason="";
     }

   static bool       PathExists(const string path) { return(FileIsExist(path)); }

   bool              Open(const string name,const string path,const string header,const int capacity,string &error)
     {
      error="";
      m_name=name;
      m_path=path;
      if(capacity<=0)
        {
         error="BAD_CAPACITY";
         return(false);
        }
      if(FileIsExist(path))
        {
         error="FILE_EXISTS_COLLISION";
         return(false);
        }
      if(ArrayResize(m_queue,capacity)!=capacity)
        {
         error="QUEUE_ALLOC_FAILED";
         return(false);
        }
      m_capacity=capacity;
      m_expected_fields=Str1CountFields(header);
      ResetLastError();
      m_handle=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_SHARE_READ);
      if(m_handle==INVALID_HANDLE)
        {
         error="FILEOPEN_FAILED_"+IntegerToString(GetLastError());
         return(false);
        }
      string line=header+"\r\n";
      ResetLastError();
      uint bytes=FileWriteString(m_handle,line);
      if(bytes!=(uint)StringLen(line))
        {
         error="HEADER_WRITE_FAILED_err"+IntegerToString(GetLastError())+"_bytes"+IntegerToString((int)bytes)+"_expected"+IntegerToString(StringLen(line));
         FileClose(m_handle);
         m_handle=INVALID_HANDLE;
         return(false);
        }
      FileFlush(m_handle);
      return(true);
     }

   bool              Enqueue(const string line)
     {
      if(m_failed)
         return(false);
      if(Str1CountFields(line)!=m_expected_fields)
        {
         m_field_mismatch++;
         m_failed=true;
         m_fail_reason="FIELD_COUNT_MISMATCH";
         return(false);
        }
      if(m_count>=m_capacity)
        {
         m_overflow++;
         m_failed=true;
         m_fail_reason="QUEUE_OVERFLOW";
         return(false);
        }
      m_queue[(m_head+m_count)%m_capacity]=line+"\r\n";
      m_count++;
      m_accepted++;
      if(m_count>m_high_water)
         m_high_water=m_count;
      return(true);
     }

   // Writes up to max_lines queued lines. Returns lines written in this call.
   int               Drain(const int max_lines)
     {
      int n=0;
      if(m_handle==INVALID_HANDLE)
         return(0);
      while(n<max_lines && m_count>0)
        {
         string line=m_queue[m_head];
         ResetLastError();
         uint bytes=FileWriteString(m_handle,line);
         // FILE_ANSI + ASCII-only text: documented byte count equals the character count.
         // Zero (error) or any other count is a write failure; a larger count is not tolerated.
         if(bytes!=(uint)StringLen(line))
           {
            m_write_failures++;
            m_failed=true;
            m_fail_reason="FILE_WRITE_FAILURE_err"+IntegerToString(GetLastError())+"_bytes"+IntegerToString((int)bytes)+"_expected"+IntegerToString(StringLen(line));
            break;
           }
         m_queue[m_head]="";
         m_head=(m_head+1)%m_capacity;
         m_count--;
         m_written++;
         n++;
        }
      return(n);
     }

   void              FlushFile(void)
     {
      if(m_handle!=INVALID_HANDLE)
         FileFlush(m_handle);
     }

   void              Close(void)
     {
      if(m_handle!=INVALID_HANDLE)
        {
         FileFlush(m_handle);
         FileClose(m_handle);
         m_handle=INVALID_HANDLE;
        }
     }

   bool              IsOpen(void) const { return(m_handle!=INVALID_HANDLE); }
   bool              Failed(void) const { return(m_failed); }
   string            FailReason(void) const { return(m_fail_reason); }
   string            Name(void) const { return(m_name); }
   string            Path(void) const { return(m_path); }
   int               Pending(void) const { return(m_count); }
   int               Capacity(void) const { return(m_capacity); }
   int               HighWater(void) const { return(m_high_water); }
   ulong             Accepted(void) const { return(m_accepted); }
   ulong             Written(void) const { return(m_written); }
   ulong             Overflow(void) const { return(m_overflow); }
   ulong             WriteFailures(void) const { return(m_write_failures); }
   ulong             FieldMismatch(void) const { return(m_field_mismatch); }
   bool              CountersClean(void) const
     {
      return(!m_failed && m_count==0 && m_accepted==m_written && m_overflow==0 && m_write_failures==0 && m_field_mismatch==0);
     }
  };

#endif // TICKSCALPER_RUNSTREAM_MQH
