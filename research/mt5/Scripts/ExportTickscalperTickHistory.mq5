//+------------------------------------------------------------------+
//| TickScalper research tick-history exporter                        |
//| Read-only Script. No trading, order, or position APIs.            |
//+------------------------------------------------------------------+
#property strict
#property script_show_inputs
#property version "1.001"
#property description "Read-only Tickmill-Demo COPY_TICKS_ALL export with build-bound research provenance."

input string InpExporterSourceCommit=""; // Copy source_commit from the matching native compile manifest.
input string InpExporterEx5Sha256="";     // Copy ex5_sha256 from that manifest.
input string InpSymbol="";
input ulong  InpFromUtcEpochMs=0;       // Inclusive UTC Unix epoch milliseconds.
input ulong  InpToUtcEpochMs=0;         // Inclusive UTC Unix epoch milliseconds.
input string InpOutputBaseName="tickscalper-research-quotes";
input int    InpChunkMilliseconds=60000;
input int    InpBufferCapacity=100000;
input int    InpMaxSplitDepth=32;
input int    InpMaxHistoryRetries=3;
input int    InpRetryDelayMilliseconds=1000;

string g_symbol="";
string g_csv_partial="";
string g_csv_final="";
string g_meta_partial="";
string g_meta_final="";
int    g_digits=0;
double g_tick_size=0.0;

string JsonEscape(string value)
  {
   StringReplace(value,"\\","\\\\");
   StringReplace(value,"\"","\\\"");
   StringReplace(value,"\r","\\r");
   StringReplace(value,"\n","\\n");
   StringReplace(value,"\t","\\t");
   return(value);
  }

bool IsLowerHex(const string value,const int expected_length)
  {
   if(StringLen(value)!=expected_length)
      return(false);
   for(int i=0;i<expected_length;i++)
     {
      ushort ch=StringGetCharacter(value,i);
      bool is_digit=(ch>='0' && ch<='9');
      bool is_lower=(ch>='a' && ch<='f');
      if(!is_digit && !is_lower)
         return(false);
     }
   return(true);
  }

bool SafeBaseName(const string value)
  {
   int length=StringLen(value);
   if(length<1 || length>100 || value=="." || value=="..")
      return(false);
   for(int i=0;i<length;i++)
     {
      ushort ch=StringGetCharacter(value,i);
      bool allowed=((ch>='A' && ch<='Z') ||
                    (ch>='a' && ch<='z') ||
                    (ch>='0' && ch<='9') ||
                    ch=='_' || ch=='-' || ch=='.');
      if(!allowed)
         return(false);
     }
   return(true);
  }

bool ValidateAccountAndSymbol(void)
  {
   string company=AccountInfoString(ACCOUNT_COMPANY);
   string server=AccountInfoString(ACCOUNT_SERVER);
   long mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(mode!=ACCOUNT_TRADE_MODE_DEMO ||
      StringFind(company,"Tickmill")<0 ||
      server!="Tickmill-Demo")
     {
      PrintFormat("EXPORT BLOCKED: Tickmill-Demo required. company=%s server=%s account_mode=%d",
                  company,server,(int)mode);
      return(false);
     }

   if(!SymbolSelect(g_symbol,true))
     {
      PrintFormat("EXPORT BLOCKED: SymbolSelect failed for %s, error=%d",g_symbol,GetLastError());
      return(false);
     }

   g_tick_size=SymbolInfoDouble(g_symbol,SYMBOL_TRADE_TICK_SIZE);
   g_digits=(int)SymbolInfoInteger(g_symbol,SYMBOL_DIGITS);
   double tick_value=SymbolInfoDouble(g_symbol,SYMBOL_TRADE_TICK_VALUE);
   double contract_size=SymbolInfoDouble(g_symbol,SYMBOL_TRADE_CONTRACT_SIZE);
   double volume_min=SymbolInfoDouble(g_symbol,SYMBOL_VOLUME_MIN);
   double volume_step=SymbolInfoDouble(g_symbol,SYMBOL_VOLUME_STEP);
   double volume_max=SymbolInfoDouble(g_symbol,SYMBOL_VOLUME_MAX);
   if(!MathIsValidNumber(g_tick_size) || g_tick_size<=0.0 ||
      !MathIsValidNumber(tick_value) || tick_value<=0.0 ||
      !MathIsValidNumber(contract_size) || contract_size<=0.0 ||
      !MathIsValidNumber(volume_min) || volume_min<=0.0 ||
      !MathIsValidNumber(volume_step) || volume_step<=0.0 ||
      !MathIsValidNumber(volume_max) || volume_max<volume_min ||
      g_digits<0 || g_digits>12)
     {
      PrintFormat("EXPORT BLOCKED: incomplete or invalid symbol trading specification for %s",g_symbol);
      return(false);
     }
   if(StringLen(AccountInfoString(ACCOUNT_CURRENCY))==0)
     {
      Print("EXPORT BLOCKED: account currency is unavailable.");
      return(false);
     }
   return(true);
  }

bool ValidateQuote(const MqlTick &tick,const ulong from_msc,const ulong to_msc)
  {
   if(tick.time_msc<=0 ||
      (ulong)tick.time_msc<from_msc ||
      (ulong)tick.time_msc>to_msc)
      return(false);
   if(!MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      !MathIsValidNumber(tick.last) || !MathIsValidNumber(tick.volume_real))
      return(false);
   if(tick.bid<=0.0 || tick.ask<tick.bid ||
      tick.last<0.0 || tick.volume_real<0.0)
      return(false);
   return(true);
  }

bool ExportRange(const ulong from_msc,
                 const ulong to_msc,
                 const int depth,
                 const int file_handle,
                 ulong &sequence,
                 ulong &record_count,
                 long &first_tick_msc,
                 long &last_tick_msc)
  {
   if(to_msc<from_msc)
      return(false);

   MqlTick ticks[];
   if(ArrayResize(ticks,InpBufferCapacity)!=InpBufferCapacity)
     {
      PrintFormat("EXPORT FAILED: could not allocate %d tick records",InpBufferCapacity);
      return(false);
     }

   int copied=-1;
   int error=0;
   for(int attempt=0;attempt<=InpMaxHistoryRetries;attempt++)
     {
      ResetLastError();
      copied=CopyTicksRange(g_symbol,ticks,COPY_TICKS_ALL,from_msc,to_msc);
      error=GetLastError();

      // A timeout means the terminal may still be synchronizing this range.
      // Retry the entire range; never accept a partial timeout response.
      if(error==ERR_HISTORY_TIMEOUT && attempt<InpMaxHistoryRetries)
        {
         Sleep(InpRetryDelayMilliseconds);
         continue;
        }
      break;
     }

   bool buffer_saturated=(error==ERR_HISTORY_SMALL_BUFFER || copied>=InpBufferCapacity);
   if(buffer_saturated)
     {
      ArrayFree(ticks);
      if(from_msc>=to_msc || depth>=InpMaxSplitDepth)
        {
         PrintFormat("EXPORT FAILED: one-millisecond range is still buffer-saturated at %I64u (capacity=%d)",
                     from_msc,InpBufferCapacity);
         return(false);
        }

      ulong midpoint=from_msc+(to_msc-from_msc)/2;
      if(midpoint<from_msc || midpoint>=to_msc)
        {
         PrintFormat("EXPORT FAILED: could not split saturated range [%I64u,%I64u]",
                     from_msc,to_msc);
         return(false);
        }

      // Disjoint integer-millisecond ranges preserve every same-ms quote
      // group and cannot duplicate records at a child-range boundary.
      if(!ExportRange(from_msc,midpoint,depth+1,file_handle,sequence,
                      record_count,first_tick_msc,last_tick_msc))
         return(false);
      return(ExportRange(midpoint+1,to_msc,depth+1,file_handle,sequence,
                         record_count,first_tick_msc,last_tick_msc));
     }

   if(copied<0 || error!=0)
     {
      ArrayFree(ticks);
      PrintFormat("EXPORT FAILED: CopyTicksRange [%I64u,%I64u] copied=%d error=%d",
                  from_msc,to_msc,copied,error);
      return(false);
     }

   long previous_time_msc=0;
   for(int i=0;i<copied;i++)
     {
      if(!ValidateQuote(ticks[i],from_msc,to_msc))
        {
         ArrayFree(ticks);
         PrintFormat("EXPORT FAILED: invalid MqlTick record in range [%I64u,%I64u], index=%d",
                     from_msc,to_msc,i);
         return(false);
        }
      if((previous_time_msc>0 && ticks[i].time_msc<previous_time_msc) ||
         (last_tick_msc>0 && ticks[i].time_msc<last_tick_msc))
        {
         ArrayFree(ticks);
         PrintFormat("EXPORT FAILED: non-monotonic broker tick order in range [%I64u,%I64u]",
                     from_msc,to_msc);
         return(false);
        }

      sequence++;
      uint written=FileWrite(
         file_handle,
         ticks[i].time_msc,
         sequence,
         DoubleToString(ticks[i].bid,g_digits),
         DoubleToString(ticks[i].ask,g_digits),
         DoubleToString(ticks[i].last,g_digits),
         StringFormat("%I64u",ticks[i].volume),
         DoubleToString(ticks[i].volume_real,16),
         StringFormat("%u",ticks[i].flags)
      );
      if(written==0)
        {
         ArrayFree(ticks);
         PrintFormat("EXPORT FAILED: CSV write failed at source sequence %I64u, error=%d",
                     sequence,GetLastError());
         return(false);
        }

      if(first_tick_msc==0)
         first_tick_msc=ticks[i].time_msc;
      last_tick_msc=ticks[i].time_msc;
      record_count++;
      previous_time_msc=ticks[i].time_msc;
     }

   ArrayFree(ticks);
   return(true);
  }

string BuildMetadataJson(const ulong record_count,
                         const long first_tick_msc,
                         const long last_tick_msc)
  {
   string company=JsonEscape(AccountInfoString(ACCOUNT_COMPANY));
   string server=JsonEscape(AccountInfoString(ACCOUNT_SERVER));
   string currency=JsonEscape(AccountInfoString(ACCOUNT_CURRENCY));
   string symbol=JsonEscape(g_symbol);
   double tick_value=SymbolInfoDouble(g_symbol,SYMBOL_TRADE_TICK_VALUE);
   double contract_size=SymbolInfoDouble(g_symbol,SYMBOL_TRADE_CONTRACT_SIZE);
   double volume_min=SymbolInfoDouble(g_symbol,SYMBOL_VOLUME_MIN);
   double volume_step=SymbolInfoDouble(g_symbol,SYMBOL_VOLUME_STEP);
   double volume_max=SymbolInfoDouble(g_symbol,SYMBOL_VOLUME_MAX);
   long execution_mode=SymbolInfoInteger(g_symbol,SYMBOL_TRADE_EXEMODE);
   long filling_mode=SymbolInfoInteger(g_symbol,SYMBOL_FILLING_MODE);
   long terminal_build=TerminalInfoInteger(TERMINAL_BUILD);

   string json=StringFormat(
      "{\r\n"
      "  \"schema_version\": \"1.0\",\r\n"
      "  \"exporter_version\": \"1.1.0\",\r\n"
      "  \"exporter_source_commit\": \"%s\",\r\n"
      "  \"exporter_ex5_sha256\": \"%s\",\r\n"
      "  \"broker_company\": \"%s\",\r\n"
      "  \"broker_server\": \"%s\",\r\n"
      "  \"account_currency\": \"%s\",\r\n"
      "  \"instrument\": \"%s\",\r\n"
      "  \"timestamp_unit\": \"unix_epoch_milliseconds_utc\",\r\n"
      "  \"from_utc_epoch_ms\": %I64u,\r\n"
      "  \"to_utc_epoch_ms\": %I64u,\r\n"
      "  \"first_tick_time_msc\": %I64d,\r\n"
      "  \"last_tick_time_msc\": %I64d,\r\n"
      "  \"record_count\": %I64u,\r\n"
      "  \"copy_mode\": \"COPY_TICKS_ALL\",\r\n"
      "  \"same_millisecond_records_preserved\": true,\r\n"
      "  \"trade_tick_size\": %s,\r\n"
      "  \"tick_value_per_lot\": %s,\r\n"
      "  \"contract_size\": %s,\r\n"
      "  \"digits\": %d,\r\n"
      "  \"volume_min\": %s,\r\n"
      "  \"volume_step\": %s,\r\n"
      "  \"volume_max\": %s,\r\n"
      "  \"execution_mode\": %I64d,\r\n"
      "  \"filling_mode_flags\": %I64d,\r\n"
      "  \"terminal_build\": %I64d\r\n"
      "}\r\n",
      InpExporterSourceCommit,InpExporterEx5Sha256,
      company,server,currency,symbol,
      InpFromUtcEpochMs,InpToUtcEpochMs,
      first_tick_msc,last_tick_msc,record_count,
      DoubleToString(g_tick_size,12),
      DoubleToString(tick_value,8),
      DoubleToString(contract_size,8),
      g_digits,
      DoubleToString(volume_min,8),
      DoubleToString(volume_step,8),
      DoubleToString(volume_max,8),
      execution_mode,filling_mode,terminal_build
   );
   return(json);
  }

void DeletePartialFiles(void)
  {
   if(FileIsExist(g_csv_partial))
      FileDelete(g_csv_partial);
   if(FileIsExist(g_meta_partial))
      FileDelete(g_meta_partial);
  }

void OnStart(void)
  {
   g_symbol=(StringLen(InpSymbol)>0 ? InpSymbol : _Symbol);

   if(InpFromUtcEpochMs==0 || InpToUtcEpochMs<InpFromUtcEpochMs)
     {
      Print("EXPORT BLOCKED: provide a positive inclusive UTC epoch-millisecond range.");
      return;
     }
   if(InpChunkMilliseconds<1 || InpBufferCapacity<2 ||
      InpMaxSplitDepth<1 || InpMaxHistoryRetries<0 ||
      InpRetryDelayMilliseconds<0)
     {
      Print("EXPORT BLOCKED: chunk, capacity, split-depth or retry inputs are invalid.");
      return;
     }
   if(!SafeBaseName(InpOutputBaseName))
     {
      Print("EXPORT BLOCKED: output base name may contain only letters, digits, dot, dash and underscore.");
      return;
     }
   if(!IsLowerHex(InpExporterSourceCommit,40) ||
      !IsLowerHex(InpExporterEx5Sha256,64))
     {
      Print("EXPORT BLOCKED: supply the lowercase source_commit and ex5_sha256 from the matching native MetaEditor compile-manifest.json.");
      return;
     }
   if(!ValidateAccountAndSymbol())
      return;

   g_csv_partial=InpOutputBaseName+".partial.csv";
   g_csv_final=InpOutputBaseName+".csv";
   g_meta_partial=InpOutputBaseName+".partial.meta.json";
   g_meta_final=InpOutputBaseName+".meta.json";

   if(FileIsExist(g_csv_final) || FileIsExist(g_meta_final) ||
      FileIsExist(g_csv_partial) || FileIsExist(g_meta_partial))
     {
      Print("EXPORT BLOCKED: final or partial output already exists. Use a new base name; existing evidence is never overwritten.");
      return;
     }

   ResetLastError();
   int file_handle=FileOpen(g_csv_partial,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(file_handle==INVALID_HANDLE)
     {
      PrintFormat("EXPORT FAILED: could not open temporary CSV, error=%d",GetLastError());
      return;
     }

   uint header_written=FileWrite(
      file_handle,
      "time_msc","sequence","bid","ask","last","volume","volume_real","flags"
   );
   if(header_written==0)
     {
      FileClose(file_handle);
      DeletePartialFiles();
      PrintFormat("EXPORT FAILED: could not write canonical CSV header, error=%d",GetLastError());
      return;
     }

   ulong sequence=0;
   ulong record_count=0;
   long first_tick_msc=0;
   long last_tick_msc=0;
   ulong chunk_from=InpFromUtcEpochMs;
   ulong chunk_width=(ulong)InpChunkMilliseconds;

   while(chunk_from<=InpToUtcEpochMs)
     {
      ulong chunk_to=InpToUtcEpochMs;
      if(chunk_width-1 < InpToUtcEpochMs-chunk_from)
         chunk_to=chunk_from+chunk_width-1;

      if(!ExportRange(chunk_from,chunk_to,0,file_handle,sequence,
                      record_count,first_tick_msc,last_tick_msc))
        {
         FileClose(file_handle);
         DeletePartialFiles();
         Print("EXPORT FAILED: incomplete tick data detected. No final dataset was published.");
         return;
        }

      FileFlush(file_handle);
      if(chunk_to==InpToUtcEpochMs)
         break;
      chunk_from=chunk_to+1;
     }

   FileFlush(file_handle);
   FileClose(file_handle);

   if(record_count==0)
     {
      DeletePartialFiles();
      Print("EXPORT FAILED: the requested range contained no tick records.");
      return;
     }

   string metadata=BuildMetadataJson(record_count,first_tick_msc,last_tick_msc);
   ResetLastError();
   int meta_handle=FileOpen(g_meta_partial,FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(meta_handle==INVALID_HANDLE)
     {
      DeletePartialFiles();
      PrintFormat("EXPORT FAILED: could not create metadata file, error=%d",GetLastError());
      return;
     }
   uint metadata_written=FileWriteString(meta_handle,metadata);
   FileFlush(meta_handle);
   FileClose(meta_handle);
   if(metadata_written==0)
     {
      DeletePartialFiles();
      Print("EXPORT FAILED: metadata write was empty.");
      return;
     }

   if(!FileMove(g_meta_partial,0,g_meta_final,0))
     {
      DeletePartialFiles();
      PrintFormat("EXPORT FAILED: could not publish metadata file, error=%d",GetLastError());
      return;
     }
   if(!FileMove(g_csv_partial,0,g_csv_final,0))
     {
      FileDelete(g_meta_final);
      DeletePartialFiles();
      PrintFormat("EXPORT FAILED: could not publish CSV file, error=%d",GetLastError());
      return;
     }

   PrintFormat(
      "TICKSCALPER RESEARCH EXPORT COMPLETE: symbol=%s records=%I64u range=[%I64u,%I64u] csv=%s metadata=%s",
      g_symbol,record_count,InpFromUtcEpochMs,InpToUtcEpochMs,g_csv_final,g_meta_final
   );
  }