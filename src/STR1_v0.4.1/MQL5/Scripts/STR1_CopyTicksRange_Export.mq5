//+------------------------------------------------------------------+
//| STR1_CopyTicksRange_Export - v0.4.1 Tickmill DEMO/LIVE reconciliation exporter       |
//| Non-trading, read-only script. Exports MT5 terminal tick history  |
//| for one EURUSD symbol and millisecond interval using              |
//| COPY_TICKS_INFO, the same mode as the observer, with the same     |
//| the explicitly selected Tickmill DEMO or LIVE profile and full provenance on each row. |
//| The result is INCOMPLETE unless every chunk was retrieved cleanly |
//| and the summary was persisted. COMPLETE only means the export     |
//| finished; reconciliation PASS is decided by                       |
//| Tools/validate_capture_bundle.py against the source capture.      |
//+------------------------------------------------------------------+
#property strict
#property script_show_inputs
#property description "STR-01 v0.4.1 CopyTicksRange exporter (read-only, Tickmill DEMO/LIVE profile-pinned)."
#property copyright "Tick Scalper Project"

#include <TickScalper/Core/BuildInfo.mqh>
#include <TickScalper/Core/Str1Csv.mqh>
#include <TickScalper/Core/Profiles.mqh>
#include <TickScalper/MarketData/QuoteCursor.mqh>
#include <TickScalper/Telemetry/Headers.mqh>

input group "Broker binding (ALL REQUIRED)"
input ENUM_STR1_BROKER_PROFILE InpBrokerProfile = STR1_PROFILE_UNSELECTED; // Select TICKMILL_DEMO or TICKMILL_LIVE; match the source capture.
input string InpExpectedCompany  = "";   // Exact ACCOUNT_COMPANY from the source capture.
input string InpExpectedServer   = "";   // Exact ACCOUNT_SERVER, same value used for the capture.
input string InpTesterId         = "";   // Same pseudonymous tester ID as the capture.
input string InpSourceRunId      = "";   // run_id of the capture being reconciled (from its file names).
input string InpSourceFolder     = "TickScalper\\STR1_v0.4.1_Tickmill_ReadOnly"; // Must point to the observer's run folder in this terminal's MQL5/Files.

input group "Export range"
input string InpSymbol           = "";   // Blank = chart symbol. Must start with EURUSD; keep the broker suffix.
input long   InpFromMsc          = 0;    // Interval start, time_msc as in raw_quotes.csv (inclusive).
input long   InpToMsc            = 0;    // Interval end, time_msc as in raw_quotes.csv (inclusive).
input string InpOutputId         = "";   // Letters, digits, underscore, hyphen.

input group "Chunking"
input int    InpInitialChunkSeconds = 300;     // Initial chunk span; chunks are split on whole-ms boundaries only.
input int    InpMaxTicksPerChunk    = 150000;  // A full buffer is split conservatively; indivisible 1-ms overflow is INCOMPLETE.
input int    InpMaxRetries          = 3;
input int    InpRetrySleepMs        = 300;
input int    InpMaxSplitDepth       = 32;      // Hard recursion-depth bound.
input int    InpMaxCopyCalls        = 10000;   // Hard total CopyTicksRange API-call bound per export.

#define EXPORT_FOLDER "TickScalper\\STR1_v0.4.1_Tickmill_ReadOnly\\export"

string  g_symbol="";
string  g_export_id="";
string  g_prefix="";
int     g_h_ticks=INVALID_HANDLE;
int     g_h_chunks=INVALID_HANDLE;
int     g_h_summary=INVALID_HANDLE;
ulong   g_chunk_seq=0;
ulong   g_copy_calls=0;
ulong   g_chunks_failed=0;
ulong   g_rows=0;
ulong   g_export_seq=0;
long    g_first_msc=-1;
long    g_last_msc=-1;
string  g_incomplete_reason="";
MqlTick g_ticks[STR1_RANGE_BUFFER_CAPACITY]; // Fixed-size: dynamic destinations may grow to the full requested interval.

// FILE_ANSI + ASCII-only text: FileWriteString returns bytes written, equal to the character count.
// Zero (error) or any other count is a failure; a larger count is not tolerated.
bool WriteLine(const int handle,const string line)
  {
   string full=line+"\r\n";
   ResetLastError();
   uint bytes=FileWriteString(handle,full);
   return(bytes==(uint)StringLen(full));
  }

void MarkIncomplete(const string reason)
  {
   if(g_incomplete_reason=="")
      g_incomplete_reason=reason;
  }

bool ValidId(const string id,const int min_len,const int max_len)
  {
   int n=StringLen(id);
   if(n<min_len || n>max_len)
      return(false);
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(id,i);
      if(!((c>='0' && c<='9') || (c>='A' && c<='Z') || (c>='a' && c<='z') || c=='_' || c=='-'))
         return(false);
     }
   return(true);
  }

// Verify the source capture itself before creating any export files. This prevents an
// operator from pairing a DEMO run ID with a LIVE export profile (or vice versa).
// The source file's 36-column header and first data row identity prefix are checked.
bool VerifySourceCaptureIdentity(const long account_mode,const string company,const string server)
  {
   string tester=Str1Trim(InpTesterId);
   string source_path=InpSourceFolder+"\\\\"+Str1ProfileName(InpBrokerProfile)+"_"+tester+"_"+InpSourceRunId+"_raw_quotes.csv";
   ResetLastError();
   int handle=FileOpen(source_path,FILE_READ|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
   if(handle==INVALID_HANDLE)
     {
      PrintFormat("STR1 EXPORT: refused (cannot open source raw_quotes capture %s; error=%d). Confirm source folder, selected profile, tester ID and run ID.",source_path,GetLastError());
      return(false);
     }

   string expected_headers[];
   int header_count=StringSplit(Str1HdrRaw(),StringGetCharacter(",",0),expected_headers);
   if(header_count!=36)
     {
      FileClose(handle);
      PrintFormat("STR1 EXPORT: refused (internal raw_quotes header width %d; expected 36).",header_count);
      return(false);
     }
   for(int i=0;i<header_count;i++)
     {
      if(FileIsEnding(handle))
        {
         FileClose(handle);
         PrintFormat("STR1 EXPORT: refused (source capture ends inside header at field %d).",i);
         return(false);
        }
      string actual_header=FileReadString(handle);
      if(actual_header!=expected_headers[i])
        {
         FileClose(handle);
         PrintFormat("STR1 EXPORT: refused (source capture header mismatch at field %d).",i);
         return(false);
        }
     }

   string actual_identity[11];
   string expected_identity[11];
   for(int j=0;j<11;j++)
     {
      if(FileIsEnding(handle))
        {
         FileClose(handle);
         Print("STR1 EXPORT: refused (source raw_quotes file contains no complete first data row).");
         return(false);
        }
      actual_identity[j]=FileReadString(handle);
     }
   FileClose(handle);

   expected_identity[0]=STR1_BUILD_ID;
   expected_identity[1]=STR1_SCHEMA_VERSION;
   expected_identity[2]=InpSourceRunId;
   expected_identity[3]=tester;
   expected_identity[4]=Str1ProfileName(InpBrokerProfile);
   expected_identity[5]=Str1Sanitize(company);
   expected_identity[6]=Str1Sanitize(server);
   expected_identity[7]=Str1AccountModeName(account_mode);
   expected_identity[8]=Str1Sanitize(g_symbol);
   expected_identity[9]=Str1Sanitize(Str1ProfileName(InpBrokerProfile)+"_EURUSD_STR1_TICKMILL_DATA_GATE_V0_4_1");
   expected_identity[10]=STR1_CONFIG_ID;

   string reason="";
   if(!Str1CaptureIdentityMatches(actual_identity,expected_identity,reason))
     {
      PrintFormat("STR1 EXPORT: refused (%s). Source capture identity does not match the selected account profile, company, server, mode, symbol, build, schema, tester ID or source run ID.",reason);
      return(false);
     }
   PrintFormat("STR1 EXPORT: source capture identity verified | profile=%s run=%s mode=%s symbol=%s",
               expected_identity[4],expected_identity[2],expected_identity[7],expected_identity[8]);
   return(true);
  }

bool WriteChunkRow(const ulong chunk_id,const ulong parent_id,const int depth,const long from_msc,const long to_msc,
                   const int attempts,const int copied,const int api_error,const string status,const ulong written)
  {
   CCsvRow row;
   row.AddPrefix(g_prefix);
   row.AddU(chunk_id);
   row.AddU(parent_id);
   row.AddL((long)depth);
   row.AddL(from_msc);
   row.AddL(to_msc);
   row.AddL((long)attempts);
   row.AddL((long)copied);
   row.AddL((long)api_error);
   row.AddText(status);
   row.AddU(written);
   if(!WriteLine(g_h_chunks,row.Line()))
     {
      MarkIncomplete("CHUNK_LOG_WRITE_FAILURE_err"+IntegerToString(GetLastError()));
      return(false);
     }
   return(true);
  }

// Processes [from_msc,to_msc]. CopyTicksRange documents BOTH bounds as inclusive (a tick is returned when
// time_msc >= from_msc and time_msc <= to_msc), so the request is exactly [from_msc,to_msc] with no
// over-fetch. Adjacent chunks are [a,m] and [m+1,b]; every millisecond therefore belongs to exactly one chunk
// and a same-millisecond group can never be split or duplicated. Any returned tick outside the requested
// bounds, or out of order, is treated as an anomaly: the chunk is marked FAILED and the export INCOMPLETE.
bool ProcessRange(const long from_msc,const long to_msc,const ulong parent_id,const int depth)
  {
   g_chunk_seq++;
   ulong chunk_id=g_chunk_seq;
   int copied=-1;
   int api_error=0;
   int attempts=0;

   if(depth>InpMaxSplitDepth)
     {
      g_chunks_failed++;
      WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,0,-1,0,"FAILED_SPLIT_DEPTH_LIMIT",0);
      MarkIncomplete("SPLIT_DEPTH_LIMIT");
      return(false);
     }
   if(!Str1RangeRequestAllowed((int)g_copy_calls,InpMaxCopyCalls))
     {
      g_chunks_failed++;
      WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,0,-1,0,"FAILED_COPY_CALL_LIMIT",0);
      MarkIncomplete("COPY_CALL_LIMIT_REACHED");
      return(false);
     }

   bool request_limit=false;
   for(int a=0;a<=InpMaxRetries;a++)
     {
      if(!Str1RangeRequestAllowed((int)g_copy_calls,InpMaxCopyCalls))
        {
         request_limit=true;
         break;
        }
      attempts++;
      g_copy_calls++;
      ResetLastError();
      copied=CopyTicksRange(g_symbol,g_ticks,COPY_TICKS_INFO,(ulong)from_msc,(ulong)to_msc);
      api_error=GetLastError();
      if(copied>=0 && api_error==0)
         break;
      Sleep(InpRetrySleepMs);
     }
   if(request_limit)
     {
      g_chunks_failed++;
      WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,attempts,copied,api_error,"FAILED_COPY_CALL_LIMIT",0);
      MarkIncomplete("COPY_CALL_LIMIT_REACHED");
      return(false);
     }

   bool can_split=(to_msc>from_msc);
   if(copied<0 || api_error!=0)
     {
      if(can_split)
        {
         if(!WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,attempts,copied,api_error,"SPLIT_AFTER_ERROR",0))
            return(false);
         ulong mid_msc=0;
         if(!Str1SplitMillisecondRange((ulong)from_msc,(ulong)to_msc,mid_msc))
           {
            g_chunks_failed++;
            MarkIncomplete("SPLIT_BOUNDARY_INVALID");
            return(false);
           }
         long mid=(long)mid_msc;
         bool left=ProcessRange(from_msc,mid,chunk_id,depth+1);
         if(!left)
            return(false);
         bool right=ProcessRange(mid+1,to_msc,chunk_id,depth+1);
         return(right);
        }
      g_chunks_failed++;
      string why=(api_error==ERR_HISTORY_SMALL_BUFFER ? "ERR_HISTORY_SMALL_BUFFER" :
                  (api_error==ERR_HISTORY_TIMEOUT ? "ERR_HISTORY_TIMEOUT" : "SYNC_ERROR_"+IntegerToString(api_error)));
      WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,attempts,copied,api_error,"FAILED_"+why,0);
      MarkIncomplete("CHUNK_FAILED_"+why);
      return(false);
     }

   bool oversize=(copied>=InpMaxTicksPerChunk);
   if(oversize && can_split)
     {
      if(!WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,attempts,copied,api_error,"SPLIT_OVERSIZE",0))
         return(false);
      ulong mid2_msc=0;
      if(!Str1SplitMillisecondRange((ulong)from_msc,(ulong)to_msc,mid2_msc))
        {
         g_chunks_failed++;
         MarkIncomplete("SPLIT_BOUNDARY_INVALID");
         return(false);
        }
      long mid2=(long)mid2_msc;
      bool l2=ProcessRange(from_msc,mid2,chunk_id,depth+1);
      if(!l2)
         return(false);
      bool r2=ProcessRange(mid2+1,to_msc,chunk_id,depth+1);
      return(r2);
     }

   // Integrity of the returned block before anything is written.
   bool anomaly=false;
   long previous_msc=from_msc;
   for(int k=0;k<copied;k++)
     {
      long m=g_ticks[k].time_msc;
      if(m<from_msc || m>to_msc || m<previous_msc)
        {
         anomaly=true;
         break;
        }
      previous_msc=m;
     }
   if(anomaly)
     {
      g_chunks_failed++;
      WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,attempts,copied,api_error,"FAILED_BOUNDS_OR_ORDER_VIOLATION",0);
      MarkIncomplete("CHUNK_BOUNDS_OR_ORDER_VIOLATION");
      return(false);
     }

   ulong written=0;
   int ordinal=0;
   long group_msc=-1;
   bool ok=true;
   for(int i=0;i<copied;i++)
     {
      if(g_ticks[i].time_msc!=group_msc)
        {
         group_msc=g_ticks[i].time_msc;
         ordinal=0;
        }
      g_export_seq++;
      CCsvRow row;
      row.AddPrefix(g_prefix);
      row.AddU(chunk_id);
      row.AddL(from_msc);
      row.AddL(to_msc);
      row.AddU(g_export_seq);
      row.AddL((long)ordinal);
      row.AddText(TimeToString((datetime)g_ticks[i].time,TIME_DATE|TIME_SECONDS));
      row.AddL(g_ticks[i].time_msc);
      row.AddU((ulong)g_ticks[i].flags);
      row.AddD(g_ticks[i].bid,6);
      row.AddD(g_ticks[i].ask,6);
      row.AddD(g_ticks[i].last,6);
      row.AddU(g_ticks[i].volume);
      row.AddD(g_ticks[i].volume_real,2);
      if(!WriteLine(g_h_ticks,row.Line()))
        {
         MarkIncomplete("TICK_ROW_WRITE_FAILURE_err"+IntegerToString(GetLastError()));
         ok=false;
         break;
        }
      if(g_first_msc<0)
         g_first_msc=g_ticks[i].time_msc;
      g_last_msc=g_ticks[i].time_msc;
      ordinal++;
      written++;
      g_rows++;
     }
   if(!ok)
      g_chunks_failed++;
   string status=(ok ? "OK" : "FAILED_WRITE");
   if(ok && oversize)
     {
      // A single-millisecond group larger than the configured maximum cannot be divided. It is preserved
      // intact and in order, and the export is marked INCOMPLETE rather than silently treated as compliant.
      status="OK_OVERSIZE_INDIVISIBLE_GROUP";
      MarkIncomplete("OVERSIZE_INDIVISIBLE_GROUP");
     }
   WriteChunkRow(chunk_id,parent_id,depth,from_msc,to_msc,attempts,copied,api_error,status,written);
   return(ok);
  }

bool WriteSummary(const string result)
  {
   CCsvRow row;
   row.AddPrefix(g_prefix);
   row.AddL(InpFromMsc);
   row.AddL(InpToMsc);
   row.AddRaw(g_first_msc>=0 ? (string)g_first_msc : "NA");
   row.AddRaw(g_last_msc>=0 ? (string)g_last_msc : "NA");
   row.AddText(result);
   row.AddU(g_chunk_seq);
   row.AddU(g_chunks_failed);
   row.AddU(g_copy_calls);
   row.AddU(InpMaxCopyCalls);
   row.AddL(InpMaxSplitDepth);
   row.AddU(g_rows);
   row.AddText(g_incomplete_reason);
   row.AddL((long)TerminalInfoInteger(TERMINAL_BUILD));
   return(WriteLine(g_h_summary,row.Line()));
  }

void CloseAll(void)
  {
   if(g_h_ticks!=INVALID_HANDLE)   { FileFlush(g_h_ticks);   FileClose(g_h_ticks);   g_h_ticks=INVALID_HANDLE; }
   if(g_h_chunks!=INVALID_HANDLE)  { FileFlush(g_h_chunks);  FileClose(g_h_chunks);  g_h_chunks=INVALID_HANDLE; }
   if(g_h_summary!=INVALID_HANDLE) { FileFlush(g_h_summary); FileClose(g_h_summary); g_h_summary=INVALID_HANDLE; }
  }

// Creates a new file and writes its header. Only files created by THIS call are ever deleted by the
// caller's cleanup, because every path is checked for pre-existence before any file is opened.
bool CreateNew(const string path,const string header,int &handle)
  {
   ResetLastError();
   handle=FileOpen(path,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_SHARE_READ);
   if(handle==INVALID_HANDLE)
     {
      PrintFormat("STR1 EXPORT: cannot create %s error=%d",path,GetLastError());
      return(false);
     }
   if(!WriteLine(handle,header))
     {
      PrintFormat("STR1 EXPORT: header write failed for %s",path);
      return(false);
     }
   return(true);
  }

void OnStart(void)
  {
   g_symbol=(InpSymbol=="" ? _Symbol : InpSymbol);

   // ---- broker provenance: same explicitly selected Tickmill DEMO or LIVE profile as the observer ----
   long account_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   string company=AccountInfoString(ACCOUNT_COMPANY);
   string server=AccountInfoString(ACCOUNT_SERVER);
   string reason="";
   if(!Str1V041ProfileAllowed(InpBrokerProfile))
     {
      Print("STR1 EXPORT: refused (select TICKMILL_DEMO or TICKMILL_LIVE explicitly).");
      return;
     }
   if(!Str1ValidateBrokerProfile(InpBrokerProfile,account_mode,company,InpExpectedCompany,server,InpExpectedServer,g_symbol,reason))
     {
      PrintFormat("STR1 EXPORT: refused (%s). Select the matching Tickmill DEMO or LIVE profile, verify that terminal account mode matches it, pin exact ACCOUNT_COMPANY and ACCOUNT_SERVER values, and use an EURUSD symbol.",reason);
      return;
     }
   if(!Str1IsValidTesterId(Str1Trim(InpTesterId)))
     {
      Print("STR1 EXPORT: refused (TESTER_ID_MISSING_OR_INVALID).");
      return;
     }
   if(!ValidId(InpSourceRunId,8,48))
     {
      Print("STR1 EXPORT: refused (SOURCE_RUN_ID_MISSING_OR_INVALID). Use the run_id from the capture's file names.");
      return;
     }
   if(!ValidId(InpOutputId,1,40))
     {
      Print("STR1 EXPORT: refused (OUTPUT_ID_INVALID). Use 1-40 letters, digits, underscore or hyphen.");
      return;
     }
   if(InpFromMsc<=0 || InpToMsc<=InpFromMsc || InpInitialChunkSeconds<1 || InpMaxTicksPerChunk<1000 || !Str1RangeBufferLimitAllowed(InpMaxTicksPerChunk,STR1_RANGE_BUFFER_CAPACITY) || InpMaxRetries<0 || InpRetrySleepMs<0 ||
      InpMaxSplitDepth<1 || InpMaxSplitDepth>64 || InpMaxCopyCalls<1 || InpMaxCopyCalls>100000 ||
      InpSourceFolder=="" || StringFind(InpSourceFolder,"..")>=0 || StringFind(InpSourceFolder,":")>=0)
     {
      Print("STR1 EXPORT: refused (invalid interval or chunk settings; need 0 < from < to).");
      return;
     }
   if(!SymbolSelect(g_symbol,true))
     {
      PrintFormat("STR1 EXPORT: refused (symbol %s not available in Market Watch).",g_symbol);
      return;
     }

   if(!VerifySourceCaptureIdentity(account_mode,company,server))
      return;

   g_export_id=InpOutputId;
   g_prefix=Str1Sanitize(STR1_BUILD_ID)+","+Str1Sanitize(STR1_SCHEMA_VERSION)+","+Str1Sanitize(g_export_id)+","+
            Str1Sanitize(InpSourceRunId)+","+Str1Sanitize(Str1Trim(InpTesterId))+","+Str1Sanitize(Str1ProfileName(InpBrokerProfile))+","+
            Str1Sanitize(company)+","+Str1Sanitize(server)+","+Str1Sanitize(Str1AccountModeName(account_mode))+","+Str1Sanitize(g_symbol);

   // ---- file-creation transaction: check every path first, then create; undo only what was created here ----
   FolderCreate("TickScalper");
   FolderCreate("TickScalper\\STR1_v0.4.1");
   FolderCreate(EXPORT_FOLDER);
   string base=EXPORT_FOLDER+"\\STR1_export_"+Str1ProfileName(InpBrokerProfile)+"_"+g_symbol+"_"+InpSourceRunId+"_"+g_export_id;
   string path_ticks=base+"_ticks.csv";
   string path_chunks=base+"_chunks.csv";
   string path_summary=base+"_summary.csv";
   if(FileIsExist(path_ticks) || FileIsExist(path_chunks) || FileIsExist(path_summary))
     {
      Print("STR1 EXPORT: refused (FILE_EXISTS_COLLISION). Nothing was created or changed. Choose a new InpOutputId.");
      return;
     }
   bool made_ticks=false;
   bool made_chunks=false;
   bool made_summary=false;
   made_ticks=CreateNew(path_ticks,Str1HdrExportTicks(),g_h_ticks);
   if(made_ticks)
      made_chunks=CreateNew(path_chunks,Str1HdrExportChunks(),g_h_chunks);
   if(made_ticks && made_chunks)
      made_summary=CreateNew(path_summary,Str1HdrExportSummary(),g_h_summary);
   if(!(made_ticks && made_chunks && made_summary))
     {
      CloseAll();
      // Every path was absent before this call, so any file that now exists was created by this call.
      bool cleaned=true;
      if(FileIsExist(path_ticks))   cleaned=FileDelete(path_ticks) && cleaned;
      if(FileIsExist(path_chunks))  cleaned=FileDelete(path_chunks) && cleaned;
      if(FileIsExist(path_summary)) cleaned=FileDelete(path_summary) && cleaned;
      PrintFormat("STR1 EXPORT: INCOMPLETE (output creation failed). Partial files removed=%s. A leftover file with no summary row is an incomplete export.",
                  (cleaned ? "yes" : "NO, remove them manually"));
      return;
     }

   long span_ms=(long)InpInitialChunkSeconds*1000;
   long cursor=InpFromMsc;
   while(cursor<=InpToMsc)
     {
      long chunk_to=cursor+span_ms-1;
      if(chunk_to>InpToMsc)
         chunk_to=InpToMsc;
      bool chunk_ok=ProcessRange(cursor,chunk_to,0,0);
      if(!chunk_ok)
         break;
      cursor=chunk_to+1;
     }

   string result=(g_incomplete_reason=="" && g_chunks_failed==0 ? "COMPLETE" : "INCOMPLETE");
   bool summary_ok=WriteSummary(result);
   string persisted=result;
   if(!summary_ok)
     {
      // The summary could not be persisted, so the on-disk status is "no summary" = INCOMPLETE.
      persisted="INCOMPLETE";
      MarkIncomplete("SUMMARY_WRITE_FAILURE_err"+IntegerToString(GetLastError()));
     }
   CloseAll();
   PrintFormat("STR1 EXPORT %s: symbol=%s rows=%I64u chunks=%I64u failed=%I64u first_msc=%I64d last_msc=%I64d reason=%s summary_persisted=%s",
               persisted,g_symbol,g_rows,g_chunk_seq,g_chunks_failed,g_first_msc,g_last_msc,g_incomplete_reason,(summary_ok ? "yes" : "NO"));
  }
