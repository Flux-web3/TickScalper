//+------------------------------------------------------------------+
//| TickScalper Observer-Only EA v1.0.0                              |
//| Read-only market-data observation for Tickmill DEMO.             |
//| No trading interface or execution path is included.               |
//+------------------------------------------------------------------+
#property strict
#property version   "1.000"
#property description "TickScalper read-only market-data observer for Tickmill DEMO EURUSD/XAUUSD."

input group "1. Run identity"
input string InpRunId = "OBS_20261215";        // Change for each observation session.
input string InpExpectedCompany = "Tickmill Ltd";
input string InpExpectedServer = "Tickmill-Demo";

input group "2. Observation"
input int InpPollIntervalMs = 1000;            // Timer sample interval.
input int InpHistoryLookbackMs = 3000;          // Recent range checked against the live quote.
input int InpMaxHistoryTicks = 100000;          // Maximum CopyTicksRange records per sample.
input bool InpPrintSamplesToExperts = true;     // Print one compact diagnostic per sample.

int g_samples_file = INVALID_HANDLE;
int g_callbacks_file = INVALID_HANDLE;
ulong g_total_callbacks = 0;
ulong g_callbacks_since_sample = 0;
ulong g_last_callback_mono_ms = 0;
ulong g_last_flush_mono_ms = 0;
ulong g_sample_sequence = 0;
bool g_initialised = false;

string SafeFileToken(const string value)
  {
   string result=value;
   for(int i=0;i<StringLen(result);i++)
     {
      ushort c=StringGetCharacter(result,i);
      bool ok=((c>='0' && c<='9') ||
               (c>='A' && c<='Z') ||
               (c>='a' && c<='z') ||
               c=='_' || c=='-' || c=='.');
      if(!ok)
         StringSetCharacter(result,i,'_');
     }
   return result;
  }

bool ValidRunId(const string value)
  {
   int n=StringLen(value);
   if(n<3 || n>40)
      return false;
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(value,i);
      bool ok=((c>='0' && c<='9') ||
               (c>='A' && c<='Z') ||
               (c>='a' && c<='z') ||
               c=='_' || c=='-' || c=='.');
      if(!ok)
         return false;
     }
   return true;
  }

bool SupportedSymbol(const string symbol)
  {
   return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
  }

bool SameQuote(const MqlTick &a,const MqlTick &b)
  {
   return(a.time_msc==b.time_msc &&
          a.flags==b.flags &&
          a.bid==b.bid &&
          a.ask==b.ask &&
          a.last==b.last &&
          a.volume==b.volume &&
          a.volume_real==b.volume_real);
  }

string YesNo(const bool value)
  {
   return(value ? "YES" : "NO");
  }

bool OpenCsv(const string filename,const string header,int &handle)
  {
   handle=FileOpen(filename,
                   FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ|FILE_SHARE_WRITE,
                   ',',
                   CP_UTF8);
   if(handle==INVALID_HANDLE)
     {
      PrintFormat("OBSERVER FILE OPEN FAILED: file=%s error=%d",filename,GetLastError());
      return false;
     }
   if(FileSize(handle)==0)
      FileWriteString(handle,header+"\r\n");
   else
      FileSeek(handle,0,SEEK_END);
   FileFlush(handle);
   return true;
  }

void WriteCallback(const MqlTick &tick)
  {
   if(g_callbacks_file==INVALID_HANDLE)
      return;
   FileWrite(g_callbacks_file,
             InpRunId,
             (string)g_total_callbacks,
             TimeToString(TimeLocal(),TIME_DATE|TIME_SECONDS),
             TimeToString(TimeTradeServer(),TIME_DATE|TIME_SECONDS),
             (string)GetTickCount64(),
             (string)tick.time,
             (string)tick.time_msc,
             DoubleToString(tick.bid,_Digits),
             DoubleToString(tick.ask,_Digits),
             DoubleToString(tick.last,_Digits),
             DoubleToString(tick.volume,0),
             DoubleToString(tick.volume_real,8),
             (string)tick.flags);
  }

string SampleStatus(const bool connected,
                    const bool synchronized,
                    const bool before_ok,
                    const bool after_ok,
                    const int copied,
                    const int copy_error,
                    const bool saturated,
                    const bool matches_before,
                    const bool matches_after,
                    const bool live_stable)
  {
   if(!connected) return "TERMINAL_DISCONNECTED";
   if(!synchronized) return "SYMBOL_NOT_SYNCHRONIZED";
   if(!before_ok) return "LIVE_QUOTE_READ_FAILED";
   if(copied<0) return "COPY_TICKS_RANGE_FAILED";
   if(copy_error!=0) return "COPY_TICKS_RANGE_API_ERROR";
   if(copied==0) return "COPY_TICKS_RANGE_EMPTY";
   if(saturated) return "COPY_TICKS_RANGE_AT_CAPACITY";
   if(matches_before) return "HISTORY_MATCHES_PRE_COPY_SNAPSHOT";
   if(matches_after) return "HISTORY_MATCHES_POST_COPY_SNAPSHOT";
   if(!after_ok) return "LIVE_QUOTE_READ_FAILED_AFTER_COPY";
   if(!live_stable) return "LIVE_QUOTE_CHANGED_DURING_COPY";
   return "HISTORY_BEHIND_STABLE_LIVE_QUOTE";
  }

void ObserveOnce()
  {
   if(!g_initialised || g_samples_file==INVALID_HANDLE)
      return;

   g_sample_sequence++;
   ulong now_mono=GetTickCount64();
   bool connected=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   bool synchronized=SymbolIsSynchronized(_Symbol);
   MqlTick before,after,last_history;
   ZeroMemory(before);
   ZeroMemory(after);
   ZeroMemory(last_history);

   ResetLastError();
   bool before_ok=SymbolInfoTick(_Symbol,before);
   int before_error=GetLastError();

   int copied=-1;
   int copy_error=0;
   bool saturated=false;
   long from_msc=0;
   long to_msc=0;
   if(before_ok && before.time_msc>0)
     {
      to_msc=(long)before.time_msc;
      from_msc=to_msc-(long)InpHistoryLookbackMs;
      if(from_msc<1)
         from_msc=1;

      MqlTick history[];
      ResetLastError();
      if(ArrayResize(history,InpMaxHistoryTicks)!=InpMaxHistoryTicks)
        {
         copied=-1;
         copy_error=GetLastError();
        }
      else
        {
         copied=CopyTicksRange(_Symbol,history,COPY_TICKS_ALL,(ulong)from_msc,(ulong)to_msc);
         copy_error=GetLastError();
         saturated=(copied>=InpMaxHistoryTicks);
         if(copied>0 && copied<=ArraySize(history))
            last_history=history[copied-1];
        }
     }
   else
      copy_error=before_error;

   ResetLastError();
   bool after_ok=SymbolInfoTick(_Symbol,after);
   int after_error=GetLastError();

   bool matches_before=(copied>0 && before_ok && SameQuote(last_history,before));
   bool matches_after=(copied>0 && after_ok && SameQuote(last_history,after));
   bool live_stable=(before_ok && after_ok && SameQuote(before,after));
   string status=SampleStatus(connected,synchronized,before_ok,after_ok,
                              copied,copy_error,saturated,matches_before,
                              matches_after,live_stable);

   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double spread_points=-1.0;
   double spread_ticks=-1.0;
   if(after_ok && point>0.0)
      spread_points=(after.ask-after.bid)/point;
   if(after_ok && tick_size>0.0)
      spread_ticks=(after.ask-after.bid)/tick_size;

   datetime server_now=TimeTradeServer();
   long quote_age_seconds=-1;
   if(after_ok && server_now>0 && after.time>0)
      quote_age_seconds=(long)server_now-(long)after.time;

   long last_history_lag_ms=-1;
   if(copied>0 && after_ok)
      last_history_lag_ms=(long)after.time_msc-(long)last_history.time_msc;

   long callback_age_ms=-1;
   if(g_last_callback_mono_ms>0 && now_mono>=g_last_callback_mono_ms)
      callback_age_ms=(long)(now_mono-g_last_callback_mono_ms);

   FileWrite(g_samples_file,
             InpRunId,
             (string)g_sample_sequence,
             _Symbol,
             TimeToString(TimeLocal(),TIME_DATE|TIME_SECONDS),
             TimeToString(server_now,TIME_DATE|TIME_SECONDS),
             YesNo(connected),
             YesNo(synchronized),
             AccountInfoString(ACCOUNT_COMPANY),
             AccountInfoString(ACCOUNT_SERVER),
             (string)AccountInfoInteger(ACCOUNT_TRADE_MODE),
             YesNo((bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)),
             YesNo((bool)MQLInfoInteger(MQL_TRADE_ALLOWED)),
             YesNo((bool)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)),
             YesNo((bool)AccountInfoInteger(ACCOUNT_TRADE_EXPERT)),
             (string)g_callbacks_since_sample,
             (string)callback_age_ms,
             YesNo(before_ok),
             (string)before.time_msc,
             DoubleToString(before.bid,_Digits),
             DoubleToString(before.ask,_Digits),
             (string)before.flags,
             YesNo(after_ok),
             (string)after.time_msc,
             DoubleToString(after.bid,_Digits),
             DoubleToString(after.ask,_Digits),
             (string)after.flags,
             DoubleToString(spread_points,3),
             DoubleToString(spread_ticks,3),
             (string)quote_age_seconds,
             (string)from_msc,
             (string)to_msc,
             (string)copied,
             (string)copy_error,
             YesNo(saturated),
             (string)last_history.time_msc,
             DoubleToString(last_history.bid,_Digits),
             DoubleToString(last_history.ask,_Digits),
             (string)last_history.flags,
             (string)last_history_lag_ms,
             YesNo(matches_before),
             YesNo(matches_after),
             YesNo(live_stable),
             status);

   g_callbacks_since_sample=0;
   FileFlush(g_samples_file);
   if(g_callbacks_file!=INVALID_HANDLE)
      FileFlush(g_callbacks_file);
   g_last_flush_mono_ms=now_mono;

   if(InpPrintSamplesToExperts)
      PrintFormat("OBSERVER SAMPLE: symbol=%s status=%s history_ticks=%d copy_error=%d history_lag_ms=%I64d spread_points=%.3f spread_ticks=%.3f quote_age_seconds=%I64d callbacks=%I64u before_match=%s after_match=%s",
                  _Symbol,status,copied,copy_error,last_history_lag_ms,
                  spread_points,spread_ticks,quote_age_seconds,
                  g_total_callbacks,YesNo(matches_before),YesNo(matches_after));
  }

int OnInit(void)
  {
   if(!ValidRunId(InpRunId))
     {
      Print("OBSERVER INIT FAILED: Run ID must contain 3-40 letters, numbers, dots, underscores or hyphens.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpPollIntervalMs<250 || InpPollIntervalMs>10000 ||
      InpHistoryLookbackMs<250 || InpHistoryLookbackMs>30000 ||
      InpMaxHistoryTicks<1000 || InpMaxHistoryTicks>200000)
     {
      Print("OBSERVER INIT FAILED: observation interval, history lookback or history buffer is outside its supported range.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!SupportedSymbol(_Symbol))
     {
      PrintFormat("OBSERVER INIT FAILED: unsupported symbol=%s; attach to the EURUSD or XAUUSD symbol offered by Tickmill.",
                  _Symbol);
      return INIT_PARAMETERS_INCORRECT;
     }

   string company=AccountInfoString(ACCOUNT_COMPANY);
   string server=AccountInfoString(ACCOUNT_SERVER);
   long account_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(company!=InpExpectedCompany || server!=InpExpectedServer ||
      account_mode!=ACCOUNT_TRADE_MODE_DEMO)
     {
      PrintFormat("OBSERVER INIT FAILED: account identity mismatch. actual_company='%s' expected_company='%s' actual_server='%s' expected_server='%s' account_mode=%I64d required_mode=DEMO",
                  company,InpExpectedCompany,server,InpExpectedServer,account_mode);
      return INIT_FAILED;
     }

   string base="TickScalper_ObserverOnly_"+SafeFileToken(_Symbol)+"_"+SafeFileToken(InpRunId);
   string samples_name=base+"_samples.csv";
   string callbacks_name=base+"_callbacks.csv";
   string sample_header="run_id,sample_seq,symbol,local_time,server_time,terminal_connected,symbol_synchronized,company,server,account_mode,terminal_algo_allowed,ea_algo_allowed,account_trade_allowed,account_trade_expert,on_tick_callbacks_since_sample,last_callback_age_ms,pre_quote_ok,pre_time_msc,pre_bid,pre_ask,pre_flags,post_quote_ok,post_time_msc,post_bid,post_ask,post_flags,spread_points,spread_ticks,quote_age_server_seconds,history_from_msc,history_to_msc,history_count,copy_error,history_buffer_saturated,history_last_time_msc,history_last_bid,history_last_ask,history_last_flags,history_lag_ms,history_matches_pre,history_matches_post,live_quote_stable,status";
   string callback_header="run_id,callback_seq,local_time,server_time,monotonic_ms,tick_time_seconds,tick_time_msc,bid,ask,last,volume,volume_real,flags";

   if(!OpenCsv(samples_name,sample_header,g_samples_file))
      return INIT_FAILED;
   if(!OpenCsv(callbacks_name,callback_header,g_callbacks_file))
     {
      FileClose(g_samples_file);
      g_samples_file=INVALID_HANDLE;
      return INIT_FAILED;
     }

   if(!EventSetMillisecondTimer(InpPollIntervalMs))
     {
      PrintFormat("OBSERVER INIT FAILED: timer setup error=%d",GetLastError());
      FileClose(g_samples_file);
      FileClose(g_callbacks_file);
      g_samples_file=INVALID_HANDLE;
      g_callbacks_file=INVALID_HANDLE;
      return INIT_FAILED;
     }

   g_initialised=true;
   PrintFormat("TICKSCALPER OBSERVER-ONLY v1.0.0 ARMED: run=%s symbol=%s company=%s server=%s mode=DEMO samples=%s callbacks=%s",
               InpRunId,_Symbol,company,server,samples_name,callbacks_name);
   Print("OBSERVER PERMISSIONS: read-only collection; terminal/EA trading permissions are recorded as metadata and are not used by this program.");
   ObserveOnce();
   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   if(!g_initialised)
      return;

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick))
      return;

   g_total_callbacks++;
   g_callbacks_since_sample++;
   g_last_callback_mono_ms=GetTickCount64();
   WriteCallback(tick);
  }

void OnTimer(void)
  {
   ObserveOnce();
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_samples_file!=INVALID_HANDLE)
     {
      FileFlush(g_samples_file);
      FileClose(g_samples_file);
      g_samples_file=INVALID_HANDLE;
     }
   if(g_callbacks_file!=INVALID_HANDLE)
     {
      FileFlush(g_callbacks_file);
      FileClose(g_callbacks_file);
      g_callbacks_file=INVALID_HANDLE;
     }
   g_initialised=false;
   PrintFormat("TICKSCALPER OBSERVER-ONLY STOPPED: symbol=%s reason=%d callbacks=%I64u samples=%I64u",
               _Symbol,reason,g_total_callbacks,g_sample_sequence);
  }
//+------------------------------------------------------------------+
