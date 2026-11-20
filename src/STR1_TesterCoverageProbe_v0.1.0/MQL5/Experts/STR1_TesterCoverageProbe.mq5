//+------------------------------------------------------------------+
//| STR1_TesterCoverageProbe.mq5                                     |
//| No-trade EA for measuring ticks delivered by MT5 Strategy Tester|
//| It does NOT classify each tick as broker-real or generated.      |
//+------------------------------------------------------------------+
#property strict
#property version   "0.10"
#property description "STR-01 no-trade Strategy Tester tick coverage probe; Journal audit required."

input string   InpRunLabel              = "";
input string   InpExpectedSymbol        = "EURUSD";
input string   InpExpectedServer        = "Tickmill-Live";
enum ENUM_PROBE_ACCOUNT_EXPECTATION
  {
   PROBE_ACCOUNT_ANY=0,
   PROBE_ACCOUNT_DEMO=1,
   PROBE_ACCOUNT_REAL=2
  };

input string   InpExpectedCompanyToken  = "Tickmill";
input ENUM_PROBE_ACCOUNT_EXPECTATION InpExpectedAccountMode = PROBE_ACCOUNT_ANY;
input string   InpDeclaredTickModel     = "EVERY_TICK_BASED_ON_REAL_TICKS";
input datetime InpExpectedStart         = D'2020.01.01 00:00';
input datetime InpExpectedEndExclusive  = D'2026.11.18 00:00';

// Output is written to the terminal common Files sandbox so the owner can
// retrieve it after a tester agent exits. Unique run labels and collision
// checks isolate concurrent or repeated tester runs.
#define PROBE_ROOT_FOLDER "TickScalper"
#define PROBE_FOLDER PROBE_ROOT_FOLDER+"\\STR1_TesterCoverageProbe"
#define PROBE_SCHEMA "STR1_TESTER_COVERAGE_SCHEMA_0_1"

int      g_minute_file=INVALID_HANDLE;
int      g_summary_file=INVALID_HANDLE;
bool     g_started=false;
bool     g_finished=false;
string   g_run_label="";
string   g_observed_company="";
string   g_observed_server="";
string   g_actual_symbol="";
string   g_minute_path="";
string   g_summary_path="";
long     g_account_mode=0;
double   g_point=0.0;
double   g_tick_size=0.0;
double   g_price_epsilon=0.0000000001;
int      g_digits=0;
ulong    g_start_us=0;

// Aggregate callback/tick counters.
ulong    g_on_tick_calls=0;
ulong    g_tick_snapshots_read=0;
ulong    g_tick_read_failures=0;
ulong    g_invalid_time_ticks=0;
ulong    g_active_minutes=0;
ulong    g_active_minute_gaps=0;
ulong    g_valid_time_snapshots=0;
ulong    g_zero_spread_snapshots=0;
ulong    g_negative_spread_snapshots=0;
ulong    g_invalid_quote_snapshots=0;
ulong    g_bid_flag_snapshots=0;
ulong    g_ask_flag_snapshots=0;
ulong    g_bid_flag_snapshot_without_change=0;
ulong    g_ask_flag_snapshot_without_change=0;
ulong    g_bid_snapshot_change_without_flag=0;
ulong    g_ask_snapshot_change_without_flag=0;
ulong    g_unknown_flag_snapshots=0;
ulong    g_same_millisecond_adjacent_snapshots=0;
ulong    g_time_regressions=0;
ulong    g_snapshots_on_whole_second=0;
ulong    g_exact_1000ms_snapshot_gaps=0;
ulong    g_minutes_with_spread_change=0;
ulong    g_minute_rows_written=0;
ulong    g_file_write_errors=0;

// First/last tick details.
ulong    g_first_tick_msc=0;
ulong    g_last_tick_msc=0;
string   g_first_tick_time="";
string   g_last_tick_time="";

// Previous valid quote for flag/value comparison.
bool     g_previous_quote_valid=false;
double   g_previous_bid=0.0;
double   g_previous_ask=0.0;
ulong    g_previous_tick_msc=0;

// Current active minute aggregation.
long     g_current_minute_id=-1;
ulong    g_minute_gap_before=0;
ulong    g_minute_snapshots=0;
ulong    g_minute_zero_spread=0;
ulong    g_minute_negative_spread=0;
ulong    g_minute_invalid_quote=0;
ulong    g_minute_bid_flags=0;
ulong    g_minute_ask_flags=0;
ulong    g_minute_bid_flag_snapshot_without_change=0;
ulong    g_minute_ask_flag_snapshot_without_change=0;
ulong    g_minute_bid_snapshot_change_without_flag=0;
ulong    g_minute_ask_snapshot_change_without_flag=0;
ulong    g_minute_unknown_flags=0;
ulong    g_minute_same_msc=0;
ulong    g_minute_time_regressions=0;
ulong    g_minute_whole_second_ticks=0;
ulong    g_minute_exact_1000ms_snapshot_gaps=0;
bool     g_minute_spread_changed=false;
ulong    g_minute_first_msc=0;
ulong    g_minute_last_msc=0;
double   g_minute_first_bid=0.0;
double   g_minute_first_ask=0.0;
double   g_minute_last_bid=0.0;
double   g_minute_last_ask=0.0;
double   g_minute_min_spread=0.0;
double   g_minute_max_spread=0.0;
bool     g_minute_has_spread=false;

string BoolText(const bool value)
  {
   return(value ? "true" : "false");
  }

string ULongText(const ulong value)
  {
   return((string)value);
  }

string LongText(const long value)
  {
   return((string)value);
  }

string TimeText(const datetime value)
  {
   if(value<=0)
      return("");
   return(TimeToString(value,TIME_DATE|TIME_SECONDS));
  }

bool IsSafeRunLabel(const string value)
  {
   int length=StringLen(value);
   if(length<4 || length>48)
      return(false);

   for(int i=0;i<length;i++)
     {
      ushort ch=StringGetCharacter(value,i);
      bool digit=(ch>='0' && ch<='9');
      bool upper=(ch>='A' && ch<='Z');
      bool lower=(ch>='a' && ch<='z');
      if(!digit && !upper && !lower && ch!='_' && ch!='-')
         return(false);
     }
   return(true);
  }

bool ContainsCaseInsensitive(string haystack,string needle)
  {
   StringToLower(haystack);
   StringToLower(needle);
   return(StringFind(haystack,needle)>=0);
  }

bool ExpectedAccountModeMatches(const long actual_mode)
  {
   if(InpExpectedAccountMode==PROBE_ACCOUNT_ANY)
      return(true);
   if(InpExpectedAccountMode==PROBE_ACCOUNT_DEMO)
      return(actual_mode==ACCOUNT_TRADE_MODE_DEMO);
   if(InpExpectedAccountMode==PROBE_ACCOUNT_REAL)
      return(actual_mode==ACCOUNT_TRADE_MODE_REAL);
   return(false);
  }

string ExpectedAccountModeName()
  {
   if(InpExpectedAccountMode==PROBE_ACCOUNT_ANY)
      return("ANY");
   if(InpExpectedAccountMode==PROBE_ACCOUNT_DEMO)
      return("DEMO");
   if(InpExpectedAccountMode==PROBE_ACCOUNT_REAL)
      return("REAL");
   return("UNKNOWN");
  }

string AccountModeName(const long mode)
  {
   if(mode==ACCOUNT_TRADE_MODE_DEMO)
      return("DEMO");
   if(mode==ACCOUNT_TRADE_MODE_CONTEST)
      return("CONTEST");
   if(mode==ACCOUNT_TRADE_MODE_REAL)
      return("REAL");
   return("UNKNOWN");
  }

void CloseFiles()
  {
   if(g_minute_file!=INVALID_HANDLE)
     {
      FileClose(g_minute_file);
      g_minute_file=INVALID_HANDLE;
     }
   if(g_summary_file!=INVALID_HANDLE)
     {
      FileClose(g_summary_file);
      g_summary_file=INVALID_HANDLE;
     }
  }

bool EnsureFolderExists(const string folder_name)
  {
   ResetLastError();
   if(FolderCreate(folder_name,FILE_COMMON))
      return(true);

   int create_error=GetLastError();

   // FileIsExist() returns false with error 5018 when the path is a directory.
   ResetLastError();
   bool file_exists=FileIsExist(folder_name,FILE_COMMON);
   int existence_error=GetLastError();
   if(!file_exists && existence_error==5018)
      return(true);

   PrintFormat("STR1 TESTER PROBE ERROR: CREATE_FOLDER_FAILED folder=%s create_error=%d existence_error=%d file_exists=%s",
               folder_name,create_error,existence_error,BoolText(file_exists));
   return(false);
  }

bool OpenOutputFiles()
  {
   // FolderCreate does not recursively create parent directories.
   // Create the parent first, then its child, in the tester agent's sandbox.
   if(!EnsureFolderExists(PROBE_ROOT_FOLDER))
      return(false);
   if(!EnsureFolderExists(PROBE_FOLDER))
      return(false);

   string prefix=PROBE_FOLDER+"\\TCP_"+g_run_label;
   g_minute_path=prefix+"_minute.csv";
   g_summary_path=prefix+"_summary.csv";

   // Refuse to overwrite evidence from an earlier tester pass.
   if(FileIsExist(g_minute_path,FILE_COMMON) || FileIsExist(g_summary_path,FILE_COMMON))
     {
      PrintFormat("STR1 TESTER PROBE ERROR: OUTPUT_COLLISION run=%s",g_run_label);
      return(false);
     }

   ResetLastError();
   g_minute_file=FileOpen(g_minute_path,FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_COMMON,',');
   if(g_minute_file==INVALID_HANDLE)
     {
      PrintFormat("STR1 TESTER PROBE ERROR: OPEN_MINUTE_FILE_FAILED path=%s error=%d",
                  g_minute_path,GetLastError());
      return(false);
     }

   ResetLastError();
   g_summary_file=FileOpen(g_summary_path,FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_COMMON,',');
   if(g_summary_file==INVALID_HANDLE)
     {
      PrintFormat("STR1 TESTER PROBE ERROR: OPEN_SUMMARY_FILE_FAILED path=%s error=%d",
                  g_summary_path,GetLastError());
      CloseFiles();
      return(false);
     }

   uint bytes=FileWrite(g_minute_file,
                        "schema_version","run_label","symbol","minute_start_msc","minute_start",
                        "valid_ontick_snapshots","first_tick_msc","last_tick_msc","gap_minutes_before",
                        "zero_spread_snapshots","negative_spread_snapshots","invalid_quote_snapshots",
                        "bid_flag_snapshots","ask_flag_snapshots",
                        "bid_flag_snapshot_without_change","ask_flag_snapshot_without_change",
                        "bid_snapshot_change_without_flag","ask_snapshot_change_without_flag","unknown_flag_snapshots",
                        "same_millisecond_adjacent_snapshots","time_regressions",
                        "snapshots_on_whole_second","exact_1000ms_snapshot_gaps","spread_changed_within_minute",
                        "min_spread_price","max_spread_price",
                        "first_bid","first_ask","last_bid","last_ask");
   if(bytes==0)
     {
      PrintFormat("STR1 TESTER PROBE ERROR: WRITE_MINUTE_HEADER_FAILED error=%d",GetLastError());
      CloseFiles();
      return(false);
     }

   bytes=FileWrite(g_summary_file,
                   "schema_version","run_label","declared_tick_model",
                   "expected_symbol","actual_symbol","symbol_match",
                   "expected_server","actual_server","server_match",
                   "expected_company_token","actual_company","company_token_match",
                   "account_mode","expected_account_mode","account_mode_match",
                   "terminal_build","is_tester","is_visual","is_optimization","is_forward",
                   "expected_start_inclusive","expected_end_exclusive","observed_time_window_match",
                   "first_delivered_tick_time","first_delivered_tick_msc",
                   "last_delivered_tick_time","last_delivered_tick_msc",
                   "on_tick_calls","tick_snapshots_read","tick_read_failures","invalid_time_ticks",
                   "active_minutes","active_minute_gaps","valid_ontick_snapshots",
                   "zero_spread_snapshots","negative_spread_snapshots","invalid_quote_snapshots",
                   "bid_flag_snapshots","ask_flag_snapshots",
                   "bid_flag_snapshot_without_change","ask_flag_snapshot_without_change",
                   "bid_snapshot_change_without_flag","ask_snapshot_change_without_flag","unknown_flag_snapshots",
                   "same_millisecond_adjacent_snapshots","time_regressions",
                   "snapshots_on_whole_second","exact_1000ms_snapshot_gaps","minutes_with_spread_change",
                   "minute_rows_written","file_write_errors","elapsed_microseconds",
                   "deinit_reason","probe_status",
                   "point","trade_tick_size","digits");
   if(bytes==0)
     {
      PrintFormat("STR1 TESTER PROBE ERROR: WRITE_SUMMARY_HEADER_FAILED error=%d",GetLastError());
      CloseFiles();
      return(false);
     }

   FileFlush(g_minute_file);
   FileFlush(g_summary_file);
   return(true);
  }

void ResetMinute(const long minute_id,const ulong gap_before)
  {
   g_current_minute_id=minute_id;
   g_minute_gap_before=gap_before;
   g_minute_snapshots=0;
   g_minute_zero_spread=0;
   g_minute_negative_spread=0;
   g_minute_invalid_quote=0;
   g_minute_bid_flags=0;
   g_minute_ask_flags=0;
   g_minute_bid_flag_snapshot_without_change=0;
   g_minute_ask_flag_snapshot_without_change=0;
   g_minute_bid_snapshot_change_without_flag=0;
   g_minute_ask_snapshot_change_without_flag=0;
   g_minute_unknown_flags=0;
   g_minute_same_msc=0;
   g_minute_time_regressions=0;
   g_minute_whole_second_ticks=0;
   g_minute_exact_1000ms_snapshot_gaps=0;
   g_minute_spread_changed=false;
   g_minute_first_msc=0;
   g_minute_last_msc=0;
   g_minute_first_bid=0.0;
   g_minute_first_ask=0.0;
   g_minute_last_bid=0.0;
   g_minute_last_ask=0.0;
   g_minute_min_spread=0.0;
   g_minute_max_spread=0.0;
   g_minute_has_spread=false;
   g_active_minutes++;
   g_active_minute_gaps+=gap_before;
  }

void FlushCurrentMinute()
  {
   if(g_current_minute_id<0 || g_minute_file==INVALID_HANDLE)
      return;

   datetime minute_time=(datetime)(g_current_minute_id*60);
   g_minute_spread_changed=(g_minute_has_spread &&
                             (g_minute_max_spread-g_minute_min_spread)>g_price_epsilon);
   if(g_minute_spread_changed)
      g_minutes_with_spread_change++;

   uint bytes=FileWrite(g_minute_file,
                        PROBE_SCHEMA,g_run_label,g_actual_symbol,
                        LongText(g_current_minute_id*60000),TimeToString(minute_time,TIME_DATE|TIME_MINUTES),
                        ULongText(g_minute_snapshots),
                        ULongText(g_minute_first_msc),ULongText(g_minute_last_msc),
                        ULongText(g_minute_gap_before),
                        ULongText(g_minute_zero_spread),ULongText(g_minute_negative_spread),
                        ULongText(g_minute_invalid_quote),
                        ULongText(g_minute_bid_flags),ULongText(g_minute_ask_flags),
                        ULongText(g_minute_bid_flag_snapshot_without_change),ULongText(g_minute_ask_flag_snapshot_without_change),
                        ULongText(g_minute_bid_snapshot_change_without_flag),ULongText(g_minute_ask_snapshot_change_without_flag),
                        ULongText(g_minute_unknown_flags),ULongText(g_minute_same_msc),
                        ULongText(g_minute_time_regressions),
                        ULongText(g_minute_whole_second_ticks),ULongText(g_minute_exact_1000ms_snapshot_gaps),
                        BoolText(g_minute_spread_changed),
                        (g_minute_has_spread ? DoubleToString(g_minute_min_spread,g_digits+1) : ""),
                        (g_minute_has_spread ? DoubleToString(g_minute_max_spread,g_digits+1) : ""),
                        DoubleToString(g_minute_first_bid,g_digits),
                        DoubleToString(g_minute_first_ask,g_digits),
                        DoubleToString(g_minute_last_bid,g_digits),
                        DoubleToString(g_minute_last_ask,g_digits));
   if(bytes==0)
      g_file_write_errors++;
   else
      g_minute_rows_written++;

   // Flush once per active minute, not once per tick. This keeps large tests bounded.
   FileFlush(g_minute_file);
  }

void WriteSummary(const int deinit_reason)
  {
   if(g_finished || g_summary_file==INVALID_HANDLE)
      return;

   g_finished=true;
   ulong elapsed=(g_start_us>0 ? GetMicrosecondCount()-g_start_us : 0);
   bool symbol_match=(InpExpectedSymbol=="" || InpExpectedSymbol==g_actual_symbol);
   bool server_match=(InpExpectedServer=="" || InpExpectedServer==g_observed_server);
   bool company_match=(InpExpectedCompanyToken=="" ||
                       ContainsCaseInsensitive(g_observed_company,InpExpectedCompanyToken));
   ulong expected_start_msc=(ulong)InpExpectedStart*1000;
   ulong expected_end_exclusive_msc=(ulong)InpExpectedEndExclusive*1000;
   bool observed_time_window_match=(g_valid_time_snapshots>0 &&
                                    g_first_tick_msc>=expected_start_msc &&
                                    g_last_tick_msc<expected_end_exclusive_msc &&
                                    g_last_tick_msc>=g_first_tick_msc);
   string status="FINALIZED_JOURNAL_AUDIT_REQUIRED";
   if(g_valid_time_snapshots==0)
      status="NO_TICKS_RECEIVED";
   else if(g_file_write_errors>0 || g_minute_rows_written!=g_active_minutes)
      status="MINUTE_FILE_WRITE_ERROR";
   else if(g_tick_read_failures>0 || g_invalid_time_ticks>0)
      status="TICK_SNAPSHOT_READ_ERROR";
   else if(g_time_regressions>0)
      status="TIME_ORDER_REVIEW_REQUIRED";
   else if(!observed_time_window_match)
      status="OBSERVED_WINDOW_MISMATCH";

   uint bytes=FileWrite(g_summary_file,
                        PROBE_SCHEMA,g_run_label,InpDeclaredTickModel,
                        InpExpectedSymbol,g_actual_symbol,BoolText(symbol_match),
                        InpExpectedServer,g_observed_server,BoolText(server_match),
                        InpExpectedCompanyToken,g_observed_company,BoolText(company_match),
                        AccountModeName(g_account_mode),ExpectedAccountModeName(),
                        BoolText(ExpectedAccountModeMatches(g_account_mode)),
                        IntegerToString((int)TerminalInfoInteger(TERMINAL_BUILD)),
                        BoolText((bool)MQLInfoInteger(MQL_TESTER)),
                        BoolText((bool)MQLInfoInteger(MQL_VISUAL_MODE)),
                        BoolText((bool)MQLInfoInteger(MQL_OPTIMIZATION)),
                        BoolText((bool)MQLInfoInteger(MQL_FORWARD)),
                        TimeText(InpExpectedStart),TimeText(InpExpectedEndExclusive),
                        BoolText(observed_time_window_match),
                        g_first_tick_time,ULongText(g_first_tick_msc),
                        g_last_tick_time,ULongText(g_last_tick_msc),
                        ULongText(g_on_tick_calls),ULongText(g_tick_snapshots_read),
                        ULongText(g_tick_read_failures),ULongText(g_invalid_time_ticks),
                        ULongText(g_active_minutes),ULongText(g_active_minute_gaps),
                        ULongText(g_valid_time_snapshots),
                        ULongText(g_zero_spread_snapshots),ULongText(g_negative_spread_snapshots),
                        ULongText(g_invalid_quote_snapshots),
                        ULongText(g_bid_flag_snapshots),ULongText(g_ask_flag_snapshots),
                        ULongText(g_bid_flag_snapshot_without_change),ULongText(g_ask_flag_snapshot_without_change),
                        ULongText(g_bid_snapshot_change_without_flag),ULongText(g_ask_snapshot_change_without_flag),
                        ULongText(g_unknown_flag_snapshots),
                        ULongText(g_same_millisecond_adjacent_snapshots),ULongText(g_time_regressions),
                        ULongText(g_snapshots_on_whole_second),ULongText(g_exact_1000ms_snapshot_gaps),
                        ULongText(g_minutes_with_spread_change),
                        ULongText(g_minute_rows_written),ULongText(g_file_write_errors),
                        ULongText(elapsed),IntegerToString(deinit_reason),status,
                        DoubleToString(g_point,10),DoubleToString(g_tick_size,10),
                        IntegerToString(g_digits));
   if(bytes==0)
     {
      PrintFormat("STR1 TESTER PROBE ERROR: SUMMARY_WRITE_FAILED error=%d",GetLastError());
     }

   FileFlush(g_minute_file);
   FileFlush(g_summary_file);
   PrintFormat("STR1 TESTER PROBE SUMMARY: status=%s run=%s symbol=%s snapshots=%I64u active_minutes=%I64u zero_spread=%I64u flag_review=%I64u/%I64u file_errors=%I64u",
               status,g_run_label,g_actual_symbol,g_valid_time_snapshots,g_active_minutes,
               g_zero_spread_snapshots,g_bid_flag_snapshot_without_change,g_ask_flag_snapshot_without_change,
               g_file_write_errors);
  }

int OnInit()
  {
   // The built-in tester supports EAs and indicators, not Scripts. This is an EA.
   // It must never be used as an online collector or a trading component.
   // MQL_FRAME_MODE is mutually exclusive with MQL_TESTER; test it first
   // so the refusal reason is explicit rather than hidden by the tester guard.
   if(MQLInfoInteger(MQL_FRAME_MODE))
     {
      Print("STR1 TESTER PROBE REFUSED: optimization frame mode is not supported.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!MQLInfoInteger(MQL_TESTER))
     {
      Print("STR1 TESTER PROBE REFUSED: this program may run only inside MT5 Strategy Tester.");
      return(INIT_FAILED);
     }
   if(MQLInfoInteger(MQL_OPTIMIZATION))
     {
      Print("STR1 TESTER PROBE REFUSED: optimisation is disabled because each pass needs isolated evidence files.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!IsSafeRunLabel(InpRunLabel))
     {
      Print("STR1 TESTER PROBE REFUSED: Run Label must be 4-48 ASCII letters, digits, underscores or hyphens.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpExpectedStart<=0 || InpExpectedEndExclusive<=InpExpectedStart)
     {
      Print("STR1 TESTER PROBE REFUSED: expected start/end are invalid; end must be exclusive and later than start.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpExpectedSymbol!="" && InpExpectedSymbol!=_Symbol)
     {
      PrintFormat("STR1 TESTER PROBE REFUSED: expected symbol %s but tester chart symbol is %s.",
                  InpExpectedSymbol,_Symbol);
      return(INIT_PARAMETERS_INCORRECT);
     }

   g_run_label=InpRunLabel;
   g_actual_symbol=_Symbol;
   g_observed_company=AccountInfoString(ACCOUNT_COMPANY);
   g_observed_server=AccountInfoString(ACCOUNT_SERVER);
   g_account_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);

   if(InpExpectedServer!="" && g_observed_server!=InpExpectedServer)
     {
      PrintFormat("STR1 TESTER PROBE REFUSED: server mismatch expected=%s actual=%s",
                  InpExpectedServer,g_observed_server);
      return(INIT_FAILED);
     }
   if(InpExpectedCompanyToken!="" &&
      !ContainsCaseInsensitive(g_observed_company,InpExpectedCompanyToken))
     {
      PrintFormat("STR1 TESTER PROBE REFUSED: company token mismatch expected token=%s actual=%s",
                  InpExpectedCompanyToken,g_observed_company);
      return(INIT_FAILED);
     }
   if(!ExpectedAccountModeMatches(g_account_mode))
     {
      PrintFormat("STR1 TESTER PROBE REFUSED: account mode mismatch expected=%s actual=%s",
                  ExpectedAccountModeName(),AccountModeName(g_account_mode));
      return(INIT_FAILED);
     }

   g_point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   g_tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   g_digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(g_point<=0.0)
      g_point=_Point;
   if(g_tick_size<=0.0)
      g_tick_size=g_point;
   g_price_epsilon=MathMax(g_point*0.1,0.0000000001);

   if(!OpenOutputFiles())
      return(INIT_FAILED);

   g_start_us=GetMicrosecondCount();
   g_started=true;

   PrintFormat("STR1 TESTER PROBE START: schema=%s run=%s model_declared=%s symbol=%s expected_server=%s actual_server=%s company=%s mode=%s build=%d visual=%s forward=%s",
               PROBE_SCHEMA,g_run_label,InpDeclaredTickModel,g_actual_symbol,
               InpExpectedServer,g_observed_server,g_observed_company,
               AccountModeName(g_account_mode),(int)TerminalInfoInteger(TERMINAL_BUILD),
               BoolText((bool)MQLInfoInteger(MQL_VISUAL_MODE)),
               BoolText((bool)MQLInfoInteger(MQL_FORWARD)));
   Print("STR1 TESTER PROBE SAFETY: NO TRADE FUNCTIONS; no orders, positions, SL/TP changes or account actions are performed.");
   PrintFormat("STR1 TESTER PROBE OUTPUT: %s ; %s",g_minute_path,g_summary_path);
   PrintFormat("STR1 TESTER PROBE SANDBOX: common_data_path=%s; CSV folder=%s\\Files\\%s.",
               TerminalInfoString(TERMINAL_COMMONDATA_PATH),
               TerminalInfoString(TERMINAL_COMMONDATA_PATH),PROBE_FOLDER);
   Print("STR1 TESTER PROBE NOTE: per-tick real/generated provenance is NOT exposed by this CSV. Reconcile Strategy Tester Journal and agent logs separately.");
   Print("STR1 TESTER PROBE NOTE: spread changes within a minute are one-way evidence against generated ticks; no spread change does NOT prove generation or real ticks.");
   return(INIT_SUCCEEDED);
  }

void OnTick()
  {
   if(!g_started || g_finished || IsStopped())
      return;

   g_on_tick_calls++;
   MqlTick tick;
   ZeroMemory(tick);
   ResetLastError();
   if(!SymbolInfoTick(_Symbol,tick))
     {
      g_tick_read_failures++;
      g_previous_quote_valid=false;
      g_previous_tick_msc=0;
      return;
     }
   g_tick_snapshots_read++;

   if(tick.time_msc==0)
     {
      g_invalid_time_ticks++;
      g_previous_quote_valid=false;
      g_previous_tick_msc=0;
      return;
     }

   g_valid_time_snapshots++;
   if(g_first_tick_msc==0)
     {
      g_first_tick_msc=tick.time_msc;
      g_first_tick_time=TimeText(tick.time);
     }
   g_last_tick_msc=tick.time_msc;
   g_last_tick_time=TimeText(tick.time);

   long minute_id=(long)(tick.time_msc/60000);
   if(g_current_minute_id<0)
      ResetMinute(minute_id,0);
   else if(minute_id!=g_current_minute_id)
     {
      FlushCurrentMinute();
      ulong gap_before=0;
      if(minute_id>g_current_minute_id+1)
         gap_before=(ulong)(minute_id-g_current_minute_id-1);
      ResetMinute(minute_id,gap_before);
      // Do not compare a quote after an inactive-minute gap with a stale quote
      // from before the gap; flags are only compared across a contiguous stream.
      if(gap_before>0)
         g_previous_quote_valid=false;
     }

   // Count adjacent same-millisecond records and timestamp regressions
   // globally and in the current minute, after the minute has been selected.
   if(g_previous_tick_msc>0)
     {
      if(tick.time_msc==g_previous_tick_msc)
        {
         g_same_millisecond_adjacent_snapshots++;
         g_minute_same_msc++;
        }
      else if(tick.time_msc<g_previous_tick_msc)
        {
         g_time_regressions++;
         g_minute_time_regressions++;
         g_previous_quote_valid=false;
        }
     }

   if((tick.time_msc%1000)==0)
     {
      g_snapshots_on_whole_second++;
      g_minute_whole_second_ticks++;
     }
   if(g_previous_tick_msc>0 && tick.time_msc>g_previous_tick_msc &&
      (tick.time_msc-g_previous_tick_msc)==1000)
     {
      g_exact_1000ms_snapshot_gaps++;
      g_minute_exact_1000ms_snapshot_gaps++;
     }

   g_minute_snapshots++;
   g_minute_first_msc=(g_minute_first_msc==0 ? tick.time_msc : g_minute_first_msc);
   g_minute_last_msc=tick.time_msc;

   bool bid_flag=((tick.flags & TICK_FLAG_BID)!=0);
   bool ask_flag=((tick.flags & TICK_FLAG_ASK)!=0);
   uint known_flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK|TICK_FLAG_LAST|
                           TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL);
   uint unknown_mask=(uint)(tick.flags & (~known_flags));

   if(bid_flag)
     {
      g_bid_flag_snapshots++;
      g_minute_bid_flags++;
     }
   if(ask_flag)
     {
      g_ask_flag_snapshots++;
      g_minute_ask_flags++;
     }
   if(unknown_mask!=0)
     {
      g_unknown_flag_snapshots++;
      g_minute_unknown_flags++;
     }

   bool positive_sides=(tick.bid>0.0 && tick.ask>0.0);
   bool quote_valid=(positive_sides && tick.ask>=tick.bid);
   if(!quote_valid)
     {
      g_invalid_quote_snapshots++;
      g_minute_invalid_quote++;
      g_previous_quote_valid=false;
     }

   // Keep negative and zero spreads observable as separate measurements.
   // A negative spread is also an invalid quote; it is never silently coerced.
   if(positive_sides)
     {
      double spread=tick.ask-tick.bid;
      if(MathAbs(spread)<=g_price_epsilon)
        {
         g_zero_spread_snapshots++;
         g_minute_zero_spread++;
        }
      else if(spread< -g_price_epsilon)
        {
         g_negative_spread_snapshots++;
         g_minute_negative_spread++;
        }

      if(!g_minute_has_spread)
        {
         g_minute_min_spread=spread;
         g_minute_max_spread=spread;
         g_minute_has_spread=true;
        }
      else
        {
         g_minute_min_spread=MathMin(g_minute_min_spread,spread);
         g_minute_max_spread=MathMax(g_minute_max_spread,spread);
        }

      if(g_minute_first_bid==0.0 && g_minute_first_ask==0.0)
        {
         g_minute_first_bid=tick.bid;
         g_minute_first_ask=tick.ask;
        }
      g_minute_last_bid=tick.bid;
      g_minute_last_ask=tick.ask;
     }

   if(quote_valid)
     {
      if(g_previous_quote_valid)
        {
         bool bid_changed=(MathAbs(tick.bid-g_previous_bid)>g_price_epsilon);
         bool ask_changed=(MathAbs(tick.ask-g_previous_ask)>g_price_epsilon);

         if(bid_flag && !bid_changed)
           {
            g_bid_flag_snapshot_without_change++;
            g_minute_bid_flag_snapshot_without_change++;
           }
         if(ask_flag && !ask_changed)
           {
            g_ask_flag_snapshot_without_change++;
            g_minute_ask_flag_snapshot_without_change++;
           }
         if(!bid_flag && bid_changed)
           {
            g_bid_snapshot_change_without_flag++;
            g_minute_bid_snapshot_change_without_flag++;
           }
         if(!ask_flag && ask_changed)
           {
            g_ask_snapshot_change_without_flag++;
            g_minute_ask_snapshot_change_without_flag++;
           }
        }

      g_previous_bid=tick.bid;
      g_previous_ask=tick.ask;
      g_previous_quote_valid=true;
     }

   g_previous_tick_msc=tick.time_msc;
  }

void OnDeinit(const int reason)
  {
   if(g_started && !g_finished)
      {
       FlushCurrentMinute();
       WriteSummary(reason);
      }
   CloseFiles();
  }
//+------------------------------------------------------------------+
