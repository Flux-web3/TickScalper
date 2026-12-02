//+------------------------------------------------------------------+
//| STR-01 Integrated DEMO EA v0.1.0                                  |
//| Tickmill-Demo only; read-only collection and held TradeIntents.   |
//| No broker order submission or position mutation is implemented.  |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "STR-01 Integrated Tickmill DEMO observer. Loss-aware tick collection, candidate evaluation and held TradeIntent logging only; no order execution."
#property copyright "Tick Scalper Project"

#include <TickScalper/Core/BuildInfo.mqh>
#include <TickScalper/Core/Str1Csv.mqh>
#include <TickScalper/Core/Profiles.mqh>
#include <TickScalper/Core/Ages.mqh>
#include <TickScalper/MarketData/TickBuffer.mqh>
#include <TickScalper/MarketData/QuoteCursor.mqh>
#include <TickScalper/Features/FeatureEngine.mqh>
#include <TickScalper/Strategies/TickMomentum.mqh>
#include <TickScalper/Telemetry/Headers.mqh>
#include <TickScalper/Telemetry/RunStream.mqh>
#include <STR1/Strategy/STR1_TickMomentumCandidate.mqh>
#include <STR1/Integration/STR1_CandidateTradeIntentBridge.mqh>

input group "00 - Account access (REQUIRED)"
input long InpAuthorizedAccountNumber = 0; // Enter your approved MT5 account number.

input group "01 - Broker profile and tester metadata (ALL REQUIRED)"
input ENUM_STR1_BROKER_PROFILE InpBrokerProfile      = STR1_PROFILE_UNSELECTED; // This integrated build requires Tickmill DEMO.
input ENUM_STR1_ACCOUNT_SERVER InpAccountServer      = STR1_SERVER_UNSELECTED;  // This integrated build requires Tickmill-Demo.
input string                   InpTesterId           = "";                      // Tester ID assigned by the project owner.
input ENUM_STR1_ACCOUNT_LABEL  InpAccountLabel        = STR1_ACCOUNT_LABEL_UNSELECTED; // Select Raw Demo or Classic Demo to match the account.
input ENUM_STR1_SESSION_LABEL  InpSessionLabel       = STR1_SESSION_UNSET;      // Session label.
input string                   InpPcTimezoneLabel    = "";                      // PC timezone, e.g. UTC+1 Lagos.
input ENUM_STR1_TIMESYNC       InpOsTimeSync         = STR1_TIMESYNC_UNSPECIFIED; // Is automatic PC time sync enabled?

input group "02 - STR-01 Research Features (PROVISIONAL; UNCALIBRATED PLACEHOLDERS)"
input int    InpLookbackChanges            = 20;
input double InpMinDisplacementTicks       = 10.0;
input double InpMinDirectionalPersistence  = 0.65;
input double InpMaxSpreadTicks             = 25.0;
input long   InpMaxIntertickGapMs          = 15000; // Historical placeholder; not calibrated.
input long   InpMaxFeatureHorizonMs         = 0;     // 0 = UNCALIBRATED; blocks candidates when evaluation is ON.
input bool   InpEvaluateResearchSignals    = false; // OFF until the Tickmill parameter registry is approved.

input group "02B - STR-01 candidate identity and approvals (ALL EXPLICIT)"
input string InpExpectedBrokerProfileId       = "TICKMILL_DEMO";
input string InpExpectedInstrumentProfileId  = "";
input string InpExpectedSymbol               = "";
input string InpParameterSetId               = "";
input bool   InpParameterSetApproved         = false;
input string InpParameterApprovalReference   = "";
input bool   InpExpectedNetEdgeModelApproved = false;
input string InpExpectedNetEdgeModelId       = "";
input bool   InpProtectiveExitModelApproved  = false;
input string InpProtectiveExitModelId        = "";
input double InpMinRmsMidMoveTicks           = 0.0;
input double InpMaxRmsMidMoveTicks           = 0.0;
input int    InpMaxQuoteAgeMs                = 0;
input bool   InpTickFlagProfileReviewed      = false;
input bool   InpApprovedSessionWindowConfirmed = false;
input int    InpApprovedSessionStartHour    = 0; // Broker server time, inclusive.
input int    InpApprovedSessionStartMinute  = 0;
input int    InpApprovedSessionEndHour      = 0; // Broker server time, exclusive; may cross midnight.
input int    InpApprovedSessionEndMinute    = 0;
input bool   InpVolatilityRegimeApproved     = false;
input int    InpCandidateCooldownSeconds     = 5;

input group "02C - Held TradeIntent envelope (NO ORDER ROUTING)"
input bool   InpOwnerRiskInputsApproved      = false;
input string InpOwnerRiskApprovalReference   = "";
input bool   InpCostModelApproved            = false;
input string InpCostModelId                  = "";
input ulong  InpIntentMagicNumber            = 0;
input double InpIntentRequestedVolumeLots    = 0.0;
input double InpIntentStopLossPrice          = 0.0;
input double InpIntentTakeProfitPrice        = 0.0;
input double InpIntentMaxRiskAccountCurrency = 0.0;
input int    InpIntentMaxSpreadPoints        = 0;
input int    InpIntentMaxQuoteAgeSeconds     = 0;


input group "03 - Quote collection"
input int    InpTickBufferCapacity         = 2048;
input int    InpWarmupTicks                = 512;
input int    InpCopyBatchSize              = 10000; // Bounded normal poll buffer.
input int    InpRangeMaxTicks            = 150000; // Maximum ticks per CopyTicksRange leaf request.
input int    InpRangeMaxTotalTicks       = 500000; // Hard cap for one complete, uncommitted interval.
input int    InpMaxRangeRequestsPerPoll     = 256;   // Hard cap on CopyTicksRange requests per poll.
input int    InpTimerSeconds               = 1;
input int    InpSampleLogIntervalSeconds   = 5;
input int    InpStaleQuoteWarningMs        = 10000; // Warn when either OnTick or collector-committed quote age is stale.
input int    InpSyncGraceSeconds           = 30;    // Max continuous unclean polls before RUN_INVALID.
input int    InpWarmupTimeoutSeconds       = 180;   // Max time to reach a clean primed cursor.

input group "04 - Telemetry queues and files"
input string InpOutputFolder               = "TickScalper\\STR1_INTEGRATED_DEMO_EA_v0.1.0";
input int    InpRawQueueCapacity           = 50000;
input int    InpAuxQueueCapacity           = 10000;
input int    InpMaxLinesPerFlush           = 5000;
input int    InpFileFlushIntervalSeconds   = 2;
input int    InpHeartbeatSeconds           = 60;
input int    InpDeinitFlushBudgetMs        = 3000;

enum ENUM_STR1_RUN_STATE
  {
   STR1_STATE_INIT=0,
   STR1_STATE_WARMING_UP=1,
   STR1_STATE_ARMED=2,
   STR1_STATE_INVALID=3,
   STR1_STATE_STOPPED=4
  };

enum ENUM_STR1_POLL
  {
   STR1_POLL_CLEAN=0,
   STR1_POLL_HOLD=1,
   STR1_POLL_FAULT=2,
   STR1_POLL_RECOVERY=3
  };

// ---- v0.4.2 provisional research feature/strategy pipeline; no trade execution ----
CTickBuffer           g_tick_buffer;
CFeatureEngine        g_feature_engine;
CTickMomentumStrategy g_strategy;
CQuoteCursor          g_cursor;
SFeatureSnapshot      g_latest_features;
SSTR1Decision         g_latest_decision;
SSTR1CandidateDecision g_candidate_decision;
SSTR1IntentBridgeResult g_intent_bridge_result;
ulong g_last_candidate_us=0;
string g_last_logged_intent_id="";
datetime g_last_held_intent_expires_at=0;

// ---- output streams ----
CRunStream g_events;
CRunStream g_raw;
CRunStream g_callbacks;
CRunStream g_features;
CRunStream g_polls;
CRunStream g_snapshot;
CRunStream g_summary;

// ---- identity ----
string g_run_id="";
string g_tester_id="";
string g_company="";
string g_server="";
string g_account_mode="UNKNOWN";
string g_profile_name="UNSELECTED";
string g_profile_id="";
string g_id_prefix="";
string g_lock_name="";
bool   g_lock_held=false;
double g_lock_token=0.0;
bool   g_ids_ready=false;

// ---- symbol metadata ----
double g_trade_tick_size=0.0;
double g_point=0.0;
int    g_digits=0;
bool   g_metadata_valid=false;
bool   g_snapshot_ok=false;

// ---- lifecycle ----
ENUM_STR1_RUN_STATE g_state=STR1_STATE_INIT;
bool    g_run_invalid=false;
string  g_invalid_reason="";
bool    g_armed_ever=false;
bool    g_in_init=true;
bool    g_finalizing=false;
bool    g_finalized=false;
string  g_final_status="";
ulong   g_start_us=0;
bool    g_start_set=false;
ulong   g_armed_us=0;
ulong   g_last_heartbeat_us=0;
ulong   g_last_file_flush_us=0;
ulong   g_last_sample_us=0;
bool    g_sample_started=false;

// ---- collector state ----
MqlTick g_warm_ticks[];
MqlTick g_poll_ticks[];
MqlTick g_range_ticks[];    // Fully assembled parent interval.
MqlTick g_range_chunk[STR1_RANGE_BUFFER_CAPACITY]; // Fixed buffer; CopyTicksRange cannot grow it.
int     g_range_last_api_error=0; // Error status from the latest leaf request in the current parent interval.
ulong   g_poll_range_requests=0;
ulong   g_poll_range_splits=0;
ulong   g_poll_range_max_depth=0;
ulong   g_poll_connection_transitions=0;
ulong   g_range_requests_total=0;
ulong   g_range_splits_total=0;
ulong   g_range_failures_total=0;
ulong   g_range_max_depth_seen=0;
bool    g_terminal_connected=false;
bool    g_symbol_synchronized=false;
bool    g_connection_state_set=false;
string  g_connection_state="UNKNOWN";
bool    g_recovery_required=false;
string  g_recovery_state="IDLE";
long    g_range_to_msc=0;
ulong   g_poll_recovered_records=0;
ulong   g_disconnect_events=0;
ulong   g_reconnect_events=0;
ulong   g_disconnected_duration_us=0;
ulong   g_disconnect_started_us=0;
bool    g_disconnect_in_progress=false;
bool    g_terminal_ever_connected=false;
ulong   g_symbol_unsync_events=0;
ulong   g_symbol_sync_restored_events=0;
ulong   g_history_timeout_count=0;
ulong   g_recovery_attempts=0;
ulong   g_recovery_failures=0;
ulong   g_recovered_records_total=0;

// Side-specific quality counters; original MqlTick fields are never changed.
ulong   g_bid_flag_without_change=0;
ulong   g_bid_change_without_flag=0;
ulong   g_ask_flag_without_change=0;
ulong   g_ask_change_without_flag=0;
ulong   g_unknown_flag_rows=0;
ulong   g_flag_uncomparable_rows=0;
bool    g_cursor_primed=false;
bool    g_cursor_prefix_incomplete=false;
bool    g_collector_integrity_fault=false;
bool    g_invalid_quote_seen=false;
bool    g_last_poll_clean=false;
bool    g_backlog_pending=false;
ulong   g_backlog_start_us=0;
ulong   g_backlog_max_ms=0;
ulong   g_backlog_events=0;
ulong   g_full_batches=0;
bool    g_unclean_since_set=false;
ulong   g_unclean_since_us=0;
int     g_copy_sync_error=0;
ulong   g_poll_id=0;
ulong   g_quote_sequence=0;
ulong   g_warmup_records=0;
ulong   g_event_seq=0;
ulong   g_sample_seq=0;
ulong   g_prime_attempts=0;
// While a CopyTicks request is being processed, defer queue-triggered invalidation
// until that request's poll row has had its one chance to enter poll_log.
bool    g_poll_in_progress=false;
string  g_deferred_invalid_reason="";

// ---- callback / age state (monotonic microseconds, relative to program start) ----
ulong   g_callback_seq=0;
ulong   g_callbacks_prearm=0;
bool    g_live_quote_seen=false;
bool    g_ontick_seen=false;
ulong   g_last_live_callback_us=0;
bool    g_collector_seen=false;
ulong   g_last_collector_new_us=0;
bool    g_has_valid_features=false;
string  g_last_decision_key="";

string RunStateName(void)
  {
   if(g_state==STR1_STATE_WARMING_UP) return("WARMING_UP");
   if(g_state==STR1_STATE_ARMED)      return("ARMED");
   if(g_state==STR1_STATE_INVALID)    return("INVALID");
   if(g_state==STR1_STATE_STOPPED)    return("STOPPED");
   return("INIT");
  }

string RunStatusName(void)
  {
   if(g_final_status!="")  return(g_final_status);
   if(g_run_invalid)       return("INVALID");
   if(g_state==STR1_STATE_ARMED)      return("RECORDING");
   if(g_state==STR1_STATE_WARMING_UP) return("WARMING_UP");
   return("INIT");
  }

string DeinitReasonName(const int reason)
  {
   switch(reason)
     {
      case REASON_PROGRAM:     return("REASON_PROGRAM");
      case REASON_REMOVE:      return("REASON_REMOVE");
      case REASON_RECOMPILE:   return("REASON_RECOMPILE");
      case REASON_CHARTCHANGE: return("REASON_CHARTCHANGE");
      case REASON_CHARTCLOSE:  return("REASON_CHARTCLOSE");
      case REASON_PARAMETERS:  return("REASON_PARAMETERS");
      case REASON_ACCOUNT:     return("REASON_ACCOUNT");
      case REASON_TEMPLATE:    return("REASON_TEMPLATE");
      case REASON_INITFAILED:  return("REASON_INITFAILED");
      case REASON_CLOSE:       return("REASON_CLOSE");
     }
   return("REASON_UNKNOWN_"+IntegerToString(reason));
  }

string TimeText(const datetime value)
  {
   return(TimeToString(value,TIME_DATE|TIME_SECONDS));
  }

// ---------------------------------------------------------------------------
// Monotonic ages. Unknown is reported explicitly, never as zero.
// ---------------------------------------------------------------------------
// v0.2.1 stale-gate age (callback-based): since the last qualifying Bid/Ask
// OnTick callback, or since observer start if none has been seen yet.
ulong GateAgeMs(void)
  {
   ulong now_us=GetMicrosecondCount();
   bool have_base=(g_live_quote_seen || g_start_set);
   ulong base_us=(g_live_quote_seen ? g_last_live_callback_us : g_start_us);
   if(!have_base || now_us<base_us)
      return(0);
   return((now_us-base_us)/1000);
  }

// Age of the most recent quote committed by the reconciled collector.
// Unlike GateAgeMs(), this cannot be refreshed merely by a later OnTick
// callback if the CopyTicksRange collector has not committed new data.
long CollectorAgeMs(void)
  {
   ulong now_us=GetMicrosecondCount();
   if(!g_collector_seen || now_us<g_last_collector_new_us)
      return(2147483647);
   ulong age_ms=(now_us-g_last_collector_new_us)/1000;
   if(age_ms>2147483647)
      return(2147483647);
   return((long)age_ms);
  }

// ---------------------------------------------------------------------------
// Run events
// ---------------------------------------------------------------------------
bool WriteRunEvent(const string event_type,const string reason)
  {
   if(!g_events.IsOpen() || g_events.Failed())
      return(false);
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
   g_event_seq++;
// ROW_BEGIN:events
   row.AddU(g_event_seq);
   row.AddText(event_type);
   row.AddText(reason,120);
   row.AddU(GetMicrosecondCount());
   row.AddText(TimeText(TimeCurrent()));
   row.AddText(TimeText(TimeTradeServer()));
   row.AddText(TimeText(TimeLocal()));
   row.AddText(TimeText(TimeGMT()));
   row.AddL((long)TimeGMTOffset());
   row.AddText(RunStateName());
   row.AddText(RunStatusName());
   row.AddU(g_warmup_records);
   row.AddU(g_raw.Accepted());
   row.AddU(g_raw.Written());
   row.AddU(g_callbacks.Accepted());
   row.AddU(g_callbacks.Written());
   row.AddU(g_features.Accepted());
   row.AddU(g_features.Written());
   row.AddU(g_polls.Accepted());
   row.AddU(g_polls.Written());
   row.AddU(g_raw.Overflow()+g_callbacks.Overflow()+g_features.Overflow()+g_polls.Overflow()+g_events.Overflow()+g_snapshot.Overflow());
   row.AddU(g_raw.WriteFailures()+g_callbacks.WriteFailures()+g_features.WriteFailures()+g_polls.WriteFailures()+g_events.WriteFailures()+g_snapshot.WriteFailures());
   row.AddL((long)g_raw.HighWater());
// ROW_END:events
   if(!g_events.Enqueue(row.Line()))
      return(false);
   g_events.Drain(1000);
   g_events.FlushFile();
   return(!g_events.Failed());
  }


void RefreshConnectionState(void)
  {
   bool connected=((bool)TerminalInfoInteger(TERMINAL_CONNECTED));
   bool synchronized=SymbolIsSynchronized(_Symbol);
   ulong now_us=GetMicrosecondCount();
   string next_state="CONNECTED_SYNCED";

   if(!connected)
      next_state="DISCONNECTED";
   else if(!synchronized)
      next_state="SYMBOL_UNSYNCED";

   // Count physical connection transitions independently of the recovery state.
   if(g_connection_state_set && g_terminal_connected && !connected)
     {
      g_disconnect_events++;
      g_poll_connection_transitions++;
      g_disconnect_started_us=now_us;
      g_disconnect_in_progress=true;
      WriteRunEvent("TERMINAL_DISCONNECTED",
                    "cursor_msc="+(string)g_cursor.TimeMsc()+
                    ";symbol_synchronized="+(synchronized ? "true" : "false"));
     }
   if(g_connection_state_set && !g_terminal_connected && connected)
     {
      if(g_terminal_ever_connected)
        {
         g_reconnect_events++;
         g_poll_connection_transitions++;
         if(g_disconnect_in_progress)
           {
            g_disconnected_duration_us+=(now_us-g_disconnect_started_us);
            g_disconnect_started_us=0;
            g_disconnect_in_progress=false;
           }
         WriteRunEvent("TERMINAL_RECONNECTED",
                       "cursor_msc="+(string)g_cursor.TimeMsc()+
                       ";symbol_synchronized="+(synchronized ? "true" : "false"));
        }
      else
        {
         // Starting the observer while offline is not a reconnect.
         WriteRunEvent("TERMINAL_CONNECTED",
                       "cursor_msc="+(string)g_cursor.TimeMsc()+
                       ";symbol_synchronized="+(synchronized ? "true" : "false"));
        }
     }
   if(g_connection_state_set && g_symbol_synchronized && !synchronized)
     {
      g_symbol_unsync_events++;
      g_poll_connection_transitions++;
      WriteRunEvent("SYMBOL_UNSYNCHRONIZED","cursor_msc="+(string)g_cursor.TimeMsc());
     }
   if(g_connection_state_set && !g_symbol_synchronized && synchronized)
     {
      g_symbol_sync_restored_events++;
      g_poll_connection_transitions++;
      WriteRunEvent("SYMBOL_SYNCHRONIZED","cursor_msc="+(string)g_cursor.TimeMsc());
     }

   if(g_cursor_primed && (!connected || !synchronized))
     {
      if(!g_recovery_required)
        {
         g_recovery_required=true;
         g_recovery_state="REQUIRED";
         WriteRunEvent("RECOVERY_REQUIRED",
                       "terminal_connected="+(connected ? "true" : "false")+
                       ";symbol_synchronized="+(synchronized ? "true" : "false")+
                       ";cursor_msc="+(string)g_cursor.TimeMsc());
        }
     }

   if(g_connection_state_set && next_state!=g_connection_state)
      WriteRunEvent("CONNECTION_STATE",
                    g_connection_state+"->"+next_state+
                    ";terminal_connected="+(connected ? "true" : "false")+
                    ";symbol_synchronized="+(synchronized ? "true" : "false")+
                    ";cursor_msc="+(string)g_cursor.TimeMsc());

   if(connected)
      g_terminal_ever_connected=true;
   g_terminal_connected=connected;
   g_symbol_synchronized=synchronized;
   g_connection_state=next_state;
   g_connection_state_set=true;
  }

ulong DisconnectedDurationNowUs(void)
  {
   ulong total=g_disconnected_duration_us;
   if(g_disconnect_in_progress)
      total+=(GetMicrosecondCount()-g_disconnect_started_us);
   return(total);
  }

string DataQualityStatus(void)
  {
   bool mismatch=(g_bid_flag_without_change>0 || g_bid_change_without_flag>0 ||
                  g_ask_flag_without_change>0 || g_ask_change_without_flag>0 ||
                  g_unknown_flag_rows>0);
   return(mismatch ? "REVIEW_REQUIRED" : "NO_FLAG_VALUE_ANOMALIES_OBSERVED");
  }

void InvalidateRun(const string reason);

void NoteUncleanPoll(const ulong end_us,const string status)
  {
   g_last_poll_clean=false;
   if(!g_unclean_since_set)
     {
      g_unclean_since_set=true;
      g_unclean_since_us=end_us;
     }
   else if((end_us-g_unclean_since_us)/1000000>(ulong)InpSyncGraceSeconds)
     {
      g_collector_integrity_fault=true;
      InvalidateRun("SYNC_GRACE_EXCEEDED_"+status);
     }
  }

// ---------------------------------------------------------------------------
// Flushing and invalidation
// ---------------------------------------------------------------------------

void DrainStream(CRunStream &stream,const int max_lines)
  {
   stream.Drain(max_lines);
   if(stream.Failed())
      InvalidateRun("STREAM_FAILURE_"+stream.Name()+"_"+stream.FailReason());
  }

bool EnqueueChecked(CRunStream &stream,const string line)
  {
   if(stream.Enqueue(line))
      return(true);
   string reason="ENQUEUE_FAILURE_"+stream.Name()+"_"+stream.FailReason();
   if(g_poll_in_progress)
     {
      // Keep the collector alive only long enough to enqueue the terminal poll
      // row. No later CopyTicks request may start after FinishPollRequest().
      if(g_deferred_invalid_reason=="")
         g_deferred_invalid_reason=reason;
      return(false);
     }
   InvalidateRun(reason);
   return(false);
  }

int TotalPending(void)
  {
   return(g_events.Pending()+g_raw.Pending()+g_callbacks.Pending()+g_features.Pending()+g_polls.Pending()+g_snapshot.Pending());
  }

void FlushQueues(const int max_lines)
  {
   DrainStream(g_events,max_lines);
   DrainStream(g_raw,max_lines);
   DrainStream(g_callbacks,max_lines);
   DrainStream(g_features,max_lines);
   DrainStream(g_polls,max_lines);
   DrainStream(g_snapshot,max_lines);
   ulong now_us=GetMicrosecondCount();
   if(g_last_file_flush_us==0 || now_us-g_last_file_flush_us>=(ulong)InpFileFlushIntervalSeconds*1000000)
     {
      g_last_file_flush_us=now_us;
      g_events.FlushFile();
      g_raw.FlushFile();
      g_callbacks.FlushFile();
      g_features.FlushFile();
      g_polls.FlushFile();
      g_snapshot.FlushFile();
     }
  }

// Drains every queue until empty or the time budget is spent. Returns true if empty.
bool FlushAllWithin(const int budget_ms)
  {
   ulong t0=GetMicrosecondCount();
   while(TotalPending()>0)
     {
      DrainStream(g_events,2000);
      DrainStream(g_raw,2000);
      DrainStream(g_callbacks,2000);
      DrainStream(g_features,2000);
      DrainStream(g_polls,2000);
      DrainStream(g_snapshot,2000);
      if(g_events.Failed() || g_raw.Failed() || g_callbacks.Failed() || g_features.Failed() || g_polls.Failed() || g_snapshot.Failed())
         break;
      if((GetMicrosecondCount()-t0)/1000>(ulong)budget_ms)
         break;
     }
   return(TotalPending()==0);
  }

void InvalidateRun(const string reason)
  {
   if(g_run_invalid)
      return;
   g_run_invalid=true;
   g_invalid_reason=reason;
   g_state=STR1_STATE_INVALID;
   PrintFormat("STR1 RUN_INVALID: %s | raw accepted=%I64u written=%I64u | callbacks accepted=%I64u written=%I64u | feature accepted=%I64u written=%I64u | polls=%I64u",
               reason,g_raw.Accepted(),g_raw.Written(),g_callbacks.Accepted(),g_callbacks.Written(),
               g_features.Accepted(),g_features.Written(),g_poll_id);
   // Flush what was already queued if the files are still writable, then record the fault.
   FlushAllWithin(1500);
   // RUN_INVALID is written (and flushed) BEFORE removal is requested. ExpertRemove() only sets a
   // stop flag; the terminal then stops delivering events and calls OnDeinit. It is never requested
   // from OnInit (the init path returns a failure code instead).
   bool persisted=WriteRunEvent("RUN_INVALID",reason);
   if(!persisted)
      Print("STR1 WARNING: RUN_INVALID could not be persisted; the absent stop/summary makes this run unusable.");
   if(!g_in_init && !g_finalizing)
      ExpertRemove();
  }

// ---------------------------------------------------------------------------
// Quote admission (v0.2.1 continuity rule retained)
// ---------------------------------------------------------------------------
bool AddQuoteWithContinuity(const MqlTick &tick)
  {
   uint quote_flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
   if((tick.flags & quote_flags)==0)
     {
      g_tick_buffer.Clear();
      g_invalid_quote_seen=true;
      return(false);
     }
   if(g_tick_buffer.Add(tick))
     {
      g_invalid_quote_seen=false;
      return(true);
     }
   g_tick_buffer.Clear();
   g_invalid_quote_seen=true;
   return(false);
  }

// ---------------------------------------------------------------------------
// Row writers
// ---------------------------------------------------------------------------
string PollOutcomeName(const ENUM_STR1_POLL result)
  {
   if(result==STR1_POLL_CLEAN)    return("CLEAN");
   if(result==STR1_POLL_HOLD)     return("HOLD");
   if(result==STR1_POLL_RECOVERY) return("RECOVERY");
   return("FAULT");
  }

// One row per tick-history request (CopyTicks warm-up/seed and CopyTicksRange scans/recovery).
// For phases other than ARMED the record counts describe warm-up context, never canonical capture.
bool EnqueuePollRow(const string phase,const ulong start_us,const ulong end_us,const ulong from_msc,
                    const int buffer_capacity,const int copied,const int api_error,const bool batch_full,
                    const string status,const string outcome,const int skipped,const int new_records)
  {
   if(g_run_invalid || !g_polls.IsOpen())
      return(false);
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
// ROW_BEGIN:polls
   row.AddU(g_poll_id);
   row.AddText(phase);
   row.AddU(start_us);
   row.AddU(end_us);
   row.AddU(from_msc);
   row.AddL((long)buffer_capacity);
   row.AddL((long)InpRangeMaxTotalTicks);
   row.AddL((long)copied);
   row.AddL((long)api_error);
   row.AddB(batch_full);
   row.AddText(status);
   row.AddText(outcome);
   row.AddL((long)skipped);
   row.AddL((long)new_records);
   row.AddB(g_backlog_pending);
   row.AddB(g_terminal_connected);
   row.AddB(g_symbol_synchronized);
   row.AddText(g_connection_state);
   row.AddText(g_recovery_state);
   row.AddL(g_range_to_msc);
   row.AddU(g_poll_recovered_records);
   row.AddU(g_poll_range_requests);
   row.AddU(g_poll_range_splits);
   row.AddU(g_poll_range_max_depth);
   row.AddU(g_poll_connection_transitions);
// ROW_END:polls
   return(EnqueueChecked(g_polls,row.Line()));
  }

void BeginPollRequest(void)
  {
   g_poll_in_progress=true;
   g_deferred_invalid_reason="";
   g_poll_recovered_records=0;
   g_poll_range_requests=0;
   g_poll_range_splits=0;
   g_poll_range_max_depth=0;
   g_poll_connection_transitions=0;
  }

// Complete the current tick-history request trace. A raw/callback/feature/poll queue failure
// is promoted to RUN_INVALID only after the poll row has been enqueued. A poll-row
// enqueue failure is itself terminal; the summary will expose the unlogged request.
bool FinishPollRequest(const bool poll_row_logged)
  {
   g_poll_in_progress=false;
   if(!poll_row_logged && g_deferred_invalid_reason=="")
      g_deferred_invalid_reason="POLL_LOG_ROW_NOT_ACCEPTED";
   if(g_deferred_invalid_reason!="")
     {
      string reason=g_deferred_invalid_reason;
      g_deferred_invalid_reason="";
      InvalidateRun(reason);
      return(false);
     }
   return(poll_row_logged);
  }

bool RecordPollRequest(const string phase,const ulong start_us,const ulong end_us,const ulong from_msc,
                       const int buffer_capacity,const int copied,const int api_error,const bool batch_full,
                       const string status,const string outcome,const int skipped,const int new_records)
  {
   bool logged=EnqueuePollRow(phase,start_us,end_us,from_msc,buffer_capacity,copied,api_error,batch_full,
                              status,outcome,skipped,new_records);
   return(FinishPollRequest(logged));
  }

bool EnqueueRawQuote(const MqlTick &tick,const int batch_pos,const int ordinal,const string raw_status,
                     const bool eligible,const string rejection,const SSTR1_FLAG_QUALITY &quality,
                     const ulong poll_start_us,const ulong poll_end_us,const string poll_sync_status)
  {
   if(g_run_invalid || !g_raw.IsOpen())
      return(false);
   bool prices_ok=(MathIsValidNumber(tick.bid) && MathIsValidNumber(tick.ask));
   bool conv_ok=(prices_ok && g_point>0.0 && g_trade_tick_size>0.0);
   double spread_price=(prices_ok ? tick.ask-tick.bid : 0.0);
   g_quote_sequence++;
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
// ROW_BEGIN:raw
   row.AddU(g_quote_sequence);
   row.AddU(g_poll_id);
   row.AddL((long)batch_pos);
   row.AddL((long)ordinal);
   row.AddText(TimeText((datetime)tick.time));
   row.AddL(tick.time_msc);
   row.AddU((ulong)tick.flags);
   row.AddD(tick.bid,g_digits+1);
   row.AddD(tick.ask,g_digits+1);
   row.AddD(tick.last,g_digits+1);
   row.AddU(tick.volume);
   row.AddD(tick.volume_real,2);
   row.AddRaw(prices_ok ? DoubleToString(spread_price,g_digits+1) : "NA");
   row.AddRaw(conv_ok ? DoubleToString(spread_price/g_point,3) : "NA");
   row.AddRaw(conv_ok ? DoubleToString(spread_price/g_trade_tick_size,3) : "NA");
   row.AddText(raw_status);
   row.AddB(eligible);
   row.AddText(rejection);
   row.AddText(Str1FlagValueStatusName(quality.bid_status));
   row.AddText(Str1FlagValueStatusName(quality.ask_status));
   row.AddU(quality.unknown_flags);
   row.AddU(poll_start_us);
   row.AddU(poll_end_us);
   row.AddU(poll_end_us);
   row.AddText(poll_sync_status);
// ROW_END:raw
   bool queued=EnqueueChecked(g_raw,row.Line());
   if(queued)
     {
      if(quality.bid_status==STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE) g_bid_flag_without_change++;
      if(quality.bid_status==STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG) g_bid_change_without_flag++;
      if(quality.ask_status==STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE) g_ask_flag_without_change++;
      if(quality.ask_status==STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG) g_ask_change_without_flag++;
      if(quality.unknown_flags!=0) g_unknown_flag_rows++;
      if(quality.bid_status==STR1_FLAG_VALUE_NOT_COMPARABLE ||
         quality.ask_status==STR1_FLAG_VALUE_NOT_COMPARABLE)
         g_flag_uncomparable_rows++;
     }
   return(queued);
  }


ENUM_STR1_POLL RecordReadinessHold(const string phase,const string status,const ulong start_us)
  {
   ulong end_us=GetMicrosecondCount();
   ulong from_msc=(g_cursor_primed ? (ulong)g_cursor.TimeMsc() : 0);
   g_poll_id++;
   BeginPollRequest();
   if(!RecordPollRequest(phase,start_us,end_us,from_msc,0,0,0,false,status,"HOLD",0,0))
      return(STR1_POLL_FAULT);
   return(STR1_POLL_HOLD);
  }


// Recursively fetch an inclusive range. If a leaf buffer saturates, split at
// millisecond boundaries. All leaf data are assembled and validated before the
// caller is allowed to reconcile or append anything to the canonical cursor.
bool FetchRangeRecursive(const ulong from_msc,const ulong to_msc,const int depth,
                         int &combined_count,string &failure_reason)
  {
   if(depth>64)
     {
      failure_reason="RANGE_SPLIT_DEPTH_LIMIT";
      return(false);
     }
   if(!Str1RangeRequestAllowed((int)g_poll_range_requests,InpMaxRangeRequestsPerPoll))
     {
      failure_reason="RANGE_REQUEST_LIMIT";
      return(false);
     }
   // Sample readiness immediately around each individual CopyTicksRange leaf.
   // A transient disconnect/sync transition invalidates this parent attempt even if
   // the terminal has already reconnected by the time the full split tree ends.
   RefreshConnectionState();
   if(!g_terminal_connected || !g_symbol_synchronized)
     {
      failure_reason="RANGE_READINESS_LOST_BEFORE_LEAF";
      return(false);
     }
   // A connection/symbol transition observed anywhere since BeginPollRequest
   // invalidates the entire parent interval, including earlier successful leaves.
   if(!Str1RangeConnectionStable(0,g_poll_connection_transitions))
     {
      failure_reason="RANGE_CONNECTION_TRANSITION_BETWEEN_LEAVES";
      return(false);
     }
   ulong transitions_before=g_poll_connection_transitions;
   ResetLastError();
   int copied=CopyTicksRange(_Symbol,g_range_chunk,COPY_TICKS_INFO,from_msc,to_msc);
   int api_error=GetLastError();
   g_range_last_api_error=api_error;
   g_poll_range_requests++;
   g_range_requests_total++;
   RefreshConnectionState();
   if(!Str1RangeConnectionStable(transitions_before,g_poll_connection_transitions))
     {
      failure_reason="RANGE_CONNECTION_TRANSITION_DURING_LEAF";
      return(false);
     }
   if((ulong)depth>g_poll_range_max_depth)
      g_poll_range_max_depth=(ulong)depth;
   if((ulong)depth>g_range_max_depth_seen)
      g_range_max_depth_seen=(ulong)depth;

   ENUM_STR1_RANGE_LEAF_ACTION leaf_action=
      Str1ClassifyRangeLeaf(copied,api_error,InpRangeMaxTicks,from_msc,to_msc);

   if(leaf_action==STR1_RANGE_LEAF_RETRY)
     {
      if(api_error==ERR_HISTORY_TIMEOUT)
         g_history_timeout_count++;
      failure_reason=(api_error==ERR_HISTORY_TIMEOUT ? "RANGE_HISTORY_TIMEOUT" :
                     (copied<0 ? "RANGE_COPY_FAILED_"+IntegerToString(api_error) :
                      "RANGE_HISTORY_ERROR_"+IntegerToString(api_error)));
      return(false);
     }
   if(leaf_action==STR1_RANGE_LEAF_FAULT)
     {
      failure_reason="RANGE_SINGLE_MILLISECOND_GROUP_EXCEEDS_BUFFER";
      return(false);
     }

   if(leaf_action==STR1_RANGE_LEAF_SPLIT)
     {
      if(from_msc>=to_msc)
        {
         failure_reason="RANGE_SINGLE_MILLISECOND_GROUP_EXCEEDS_BUFFER";
         return(false);
        }
      ulong mid=0;
      if(!Str1SplitMillisecondRange(from_msc,to_msc,mid))
        {
         failure_reason="RANGE_SPLIT_BOUNDARY_INVALID";
         return(false);
        }
      g_poll_range_splits++;
      g_range_splits_total++;
      if(!WriteRunEvent("RANGE_SPLIT",
                       "from_msc="+(string)from_msc+
                       ";mid_msc="+(string)mid+
                       ";to_msc="+(string)to_msc+
                       ";depth="+IntegerToString(depth)+
                       ";leaf_copied="+IntegerToString(copied)+
                       ";api_error="+IntegerToString(api_error)))
        {
         failure_reason="RANGE_SPLIT_EVENT_WRITE_FAILED";
         return(false);
        }
      if(!FetchRangeRecursive(from_msc,mid,depth+1,combined_count,failure_reason))
         return(false);
      if(!FetchRangeRecursive(mid+1,to_msc,depth+1,combined_count,failure_reason))
         return(false);
      return(true);
     }

   if(leaf_action==STR1_RANGE_LEAF_EMPTY)
     {
      // An empty child interval is valid when a recursive split crosses a quiet
      // period. The parent interval is rejected later only if the aggregate is empty.
      return(true);
     }
   if(leaf_action!=STR1_RANGE_LEAF_ACCEPT)
     {
      failure_reason="RANGE_LEAF_CLASSIFICATION_UNHANDLED";
      return(false);
     }

   long previous_msc=(long)from_msc;
   for(int i=0;i<copied;i++)
     {
      long tick_msc=g_range_chunk[i].time_msc;
      if(tick_msc<(long)from_msc || tick_msc>(long)to_msc || tick_msc<previous_msc)
        {
         failure_reason="RANGE_LEAF_BOUNDS_OR_ORDER_VIOLATION";
         return(false);
        }
      previous_msc=tick_msc;
      if(combined_count>0 && i==0 && g_range_ticks[combined_count-1].time_msc>tick_msc)
        {
         failure_reason="RANGE_CROSS_LEAF_ORDER_VIOLATION";
         return(false);
        }
     }

   if(!Str1RangeAggregateAllowed(combined_count,copied,InpRangeMaxTotalTicks))
     {
      failure_reason="RANGE_TOTAL_TICK_LIMIT";
      return(false);
     }
   int new_total=combined_count+copied;
   if(ArrayResize(g_range_ticks,new_total,InpRangeMaxTotalTicks-new_total)!=new_total)
     {
      failure_reason="RANGE_AGGREGATE_ALLOC_FAILED";
      return(false);
     }
   for(int j=0;j<copied;j++)
      g_range_ticks[combined_count+j]=g_range_chunk[j];
   combined_count=new_total;
   return(true);
  }

ENUM_STR1_POLL CollectSynchronizedRange(bool &batch_full,int &new_records)
  {
   batch_full=false;
   new_records=0;
   RefreshConnectionState();

   // Recovery-pending is independent of readiness: a disconnected terminal can
   // simultaneously be waiting for reconnection and have an uncommitted gap.
   ENUM_STR1_CONNECTION_READINESS readiness=
      Str1ConnectionReadiness(g_terminal_connected,g_symbol_synchronized,g_recovery_required);
   bool is_recovery=g_recovery_required;
   ulong start_us=GetMicrosecondCount();
   ulong from_msc=(ulong)g_cursor.TimeMsc();

   if(readiness==STR1_READINESS_WAIT_CONNECTION || readiness==STR1_READINESS_WAIT_SYMBOL_SYNC)
     {
      string wait_status=(readiness==STR1_READINESS_WAIT_CONNECTION ? "RANGE_WAIT_DISCONNECTED" : "RANGE_WAIT_SYMBOL_SYNC");
      g_recovery_state=(is_recovery ? "WAITING_READINESS" : "IDLE");
      g_poll_id++;
      BeginPollRequest();
      ulong end_us=GetMicrosecondCount();
      bool logged=RecordPollRequest(is_recovery ? "RECOVERY_WAIT" : "RANGE_WAIT",
                                    start_us,end_us,from_msc,0,0,0,false,wait_status,"HOLD",0,0);
      if(!logged)
         return(STR1_POLL_FAULT);
      NoteUncleanPoll(end_us,wait_status);
      return(STR1_POLL_HOLD);
     }

   MqlTick latest;
   ZeroMemory(latest);
   ResetLastError();
   bool tick_ok=SymbolInfoTick(_Symbol,latest);
   int tick_error=GetLastError();
   if(!tick_ok || latest.time_msc<=0 || latest.time_msc<g_cursor.TimeMsc())
     {
      g_recovery_failures++;
      g_recovery_state="FAILED_LATEST_TICK";
      g_poll_id++;
      BeginPollRequest();
      ulong end_us=GetMicrosecondCount();
      bool logged=RecordPollRequest(is_recovery ? "RECOVERY_BACKFILL" : "RANGE_SCAN",
                                    start_us,end_us,from_msc,InpRangeMaxTicks,0,tick_error,false,
                                    "RANGE_LATEST_TICK_UNAVAILABLE","FAULT",0,0);
      if(logged)
         InvalidateRun("RANGE_LATEST_TICK_UNAVAILABLE");
      return(STR1_POLL_FAULT);
     }

   // A retry may not shorten the range that failed previously. Wait until the
   // terminal's current latest quote has caught up to the frozen requested bound.
   if(is_recovery && !Str1RangeBoundReached(latest.time_msc,(ulong)g_range_to_msc))
     {
      g_recovery_state="WAITING_FROZEN_BOUND";
      g_poll_id++;
      BeginPollRequest();
      ulong wait_end_us=GetMicrosecondCount();
      if(!RecordPollRequest("RECOVERY_WAIT",start_us,wait_end_us,from_msc,InpRangeMaxTicks,0,0,false,
                            "RANGE_LATEST_BEHIND_FROZEN_BOUND","HOLD",0,0))
         return(STR1_POLL_FAULT);
      g_recovery_failures++;
      NoteUncleanPoll(wait_end_us,"RANGE_LATEST_BEHIND_FROZEN_BOUND");
      return(STR1_POLL_HOLD);
     }

   // Freeze the inclusive upper bound. A retry after a timeout/partial sync uses
   // the same upper bound; a successful poll clears it after the poll row is recorded.
   if(!is_recovery || g_range_to_msc<=0)
      g_range_to_msc=latest.time_msc;
   if(ArrayResize(g_range_ticks,0)!=0)
     {
      g_recovery_failures++;
      g_recovery_state="FAILED_ARRAY_RESET";
      InvalidateRun("RANGE_ARRAY_RESET_FAILED");
      return(STR1_POLL_FAULT);
     }

   if(is_recovery)
      g_recovery_attempts++;
   g_recovery_state=(is_recovery ? "BACKFILL_RUNNING" : "RANGE_VERIFYING");

   g_range_last_api_error=0;
   g_poll_id++;
   BeginPollRequest();
   int copied=0;
   string range_failure="";
   bool range_ok=FetchRangeRecursive(from_msc,(ulong)g_range_to_msc,0,copied,range_failure);
   int api_error=g_range_last_api_error;
   g_copy_sync_error=api_error;
   // Every split leaf has completed into one assembled interval; this is not
   // an outstanding backlog. Split counts are recorded independently.
   batch_full=false;
   ulong end_us=GetMicrosecondCount();

   // Recheck connectivity and symbol synchronization after the range request.
   RefreshConnectionState();

   string status=(is_recovery ? "BACKFILL_COMPLETE" : "RANGE_SCAN_COMPLETE");
   ENUM_STR1_POLL result=(is_recovery ? STR1_POLL_RECOVERY : STR1_POLL_CLEAN);
   int matched=0;
   int committed=0;
   int skipped=0;

   if(!g_terminal_connected || !g_symbol_synchronized || g_recovery_required!=is_recovery)
     {
      status=(!g_terminal_connected ? "RANGE_CONNECTION_LOST" :
              (!g_symbol_synchronized ? "RANGE_SYMBOL_UNSYNCED" : "RANGE_RECOVERY_STATE_CHANGED"));
      result=STR1_POLL_HOLD;
     }
   else if(!range_ok)
     {
      status=range_failure;
      g_range_failures_total++;
      if(range_failure=="RANGE_SINGLE_MILLISECOND_GROUP_EXCEEDS_BUFFER" ||
         range_failure=="RANGE_TOTAL_TICK_LIMIT" ||
         range_failure=="RANGE_SPLIT_DEPTH_LIMIT" ||
         range_failure=="RANGE_LEAF_BUFFER_ALLOC_FAILED" ||
         range_failure=="RANGE_AGGREGATE_ALLOC_FAILED" ||
         range_failure=="RANGE_CROSS_LEAF_ORDER_VIOLATION" ||
         range_failure=="RANGE_LEAF_BOUNDS_OR_ORDER_VIOLATION" ||
         range_failure=="RANGE_SPLIT_BOUNDARY_INVALID" ||
         range_failure=="RANGE_SPLIT_EVENT_WRITE_FAILED" ||
         range_failure=="RANGE_REQUEST_LIMIT")
         result=STR1_POLL_FAULT;
      else
         result=STR1_POLL_HOLD;
     }
   else if(copied<=0)
     {
      status="RANGE_EMPTY_PREFIX";
      result=STR1_POLL_HOLD;
     }
   else
     {
      ENUM_STR1_RECON recon=g_cursor.Reconcile(g_range_ticks,copied,matched);
      if(recon==STR1_RECON_PREFIX_CHANGED)
        {
         status="RANGE_PREFIX_CHANGED";
         result=STR1_POLL_FAULT;
        }
      else if(recon==STR1_RECON_PREFIX_INCOMPLETE)
        {
         g_cursor_prefix_incomplete=true;
         status="RANGE_PREFIX_INCOMPLETE";
         result=STR1_POLL_HOLD;
        }
      else
        {
         skipped=matched;
         long previous_msc=(long)from_msc;
         for(int i=0;i<copied;i++)
           {
            long m=g_range_ticks[i].time_msc;
            if(m<(long)from_msc || m>g_range_to_msc || m<previous_msc)
              {
               status="RANGE_BOUNDS_OR_ORDER_VIOLATION";
               result=STR1_POLL_FAULT;
               break;
              }
            previous_msc=m;
            if(i>=matched)
              {
               string validation=Str1RawValidation(g_range_ticks[i],0);
               if(validation!="OK")
                 {
                  status="RANGE_RAW_VALIDATION_"+validation;
                  result=STR1_POLL_FAULT;
                  break;
                 }
              }
           }
        }
     }

   if(result==STR1_POLL_CLEAN || result==STR1_POLL_RECOVERY)
     {
      bool armed=(g_state==STR1_STATE_ARMED);
      string raw_sync_status=(is_recovery ? "RECOVERED" : "RANGE_RECONCILED");
      for(int i=matched;i<copied;i++)
        {
         string raw_status=Str1RawValidation(g_range_ticks[i],g_tick_buffer.LatestTimeMsc());
         string rejection="";
         if(raw_status!="OK")
            rejection=raw_status;
         else if((g_range_ticks[i].flags & (uint)(TICK_FLAG_BID|TICK_FLAG_ASK))==0)
            rejection="NO_BIDASK_FLAG";

         MqlTick previous_tick;
         bool previous_known=g_cursor.LastTick(previous_tick);
         SSTR1_FLAG_QUALITY quality;
         Str1AssessTickFlagQuality(g_range_ticks[i],previous_tick,previous_known,g_trade_tick_size,quality);

         bool admitted=AddQuoteWithContinuity(g_range_ticks[i]);
         if(!admitted && rejection=="")
            rejection="BUFFER_REJECTED";

         int ordinal=0;
         if(!g_cursor.Append(g_range_ticks[i],ordinal))
           {
            status="RANGE_CURSOR_APPEND_FAILED";
            result=STR1_POLL_FAULT;
            break;
           }
         committed++;
         if(armed)
           {
            if(!EnqueueRawQuote(g_range_ticks[i],i,ordinal,raw_status,admitted,rejection,quality,
                                start_us,end_us,raw_sync_status))
              {
               status="RANGE_RAW_ENQUEUE_FAILED";
               result=STR1_POLL_FAULT;
               break;
              }
           }
         else
            g_warmup_records++;
        }

      if(result==STR1_POLL_CLEAN || result==STR1_POLL_RECOVERY)
        {
         if(g_cursor.GroupFull())
           {
            status="RANGE_SAME_MS_GROUP_LIMIT";
            result=STR1_POLL_FAULT;
           }
        }
     }

   new_records=committed;
   g_poll_recovered_records=(is_recovery ? (ulong)committed : 0);
   if(committed>0)
     {
      g_collector_seen=true;
      g_last_collector_new_us=end_us;
     }

   if(result==STR1_POLL_RECOVERY)
     {
      g_last_poll_clean=true;
      g_cursor_prefix_incomplete=false;
      g_recovery_required=false;
      g_recovery_state="COMPLETE";
      g_recovered_records_total+=(ulong)committed;
      g_unclean_since_set=false;
      WriteRunEvent("RECOVERY_COMPLETED",
                    "from_msc="+(string)from_msc+
                    ";to_msc="+(string)latest.time_msc+
                    ";recovered_records="+(string)committed);
     }
   else if(result==STR1_POLL_CLEAN)
     {
      g_last_poll_clean=true;
      g_cursor_prefix_incomplete=false;
      g_recovery_state="IDLE";
      g_unclean_since_set=false;
     }
   else if(result==STR1_POLL_HOLD)
     {
      g_last_poll_clean=false;
      g_recovery_required=true;
      g_recovery_state="RETRY_PENDING";
      g_recovery_failures++;
     }
   else
     {
      g_last_poll_clean=false;
      g_recovery_required=true;
      g_recovery_state="FAILED";
      g_recovery_failures++;
      g_collector_integrity_fault=true;
     }

   string phase=(is_recovery ? "RECOVERY_BACKFILL" : "RANGE_SCAN");
   if(!RecordPollRequest(phase,start_us,end_us,from_msc,InpRangeMaxTicks,copied,api_error,
                         batch_full,status,PollOutcomeName(result),skipped,committed))
      return(STR1_POLL_FAULT);

   // Retain the frozen inclusive upper bound in poll_log.csv; clear it only after
   // the request and its corresponding telemetry row have both been accepted.
   if(result==STR1_POLL_CLEAN || result==STR1_POLL_RECOVERY)
      g_range_to_msc=0;

   if(result==STR1_POLL_FAULT)
     {
      InvalidateRun("COLLECTOR_FAULT_"+status);
      return(result);
     }
   if(result==STR1_POLL_HOLD)
      NoteUncleanPoll(end_us,status);
   return(result);
  }

bool EnqueueCallbackRow(const ulong entry_us,const bool snap_ok,const MqlTick &snap,const bool bidask_valid)
  {
   if(g_run_invalid || !g_callbacks.IsOpen())
      return(false);
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
// ROW_BEGIN:callbacks
   row.AddU(g_callback_seq);
   row.AddU(entry_us);
   row.AddText(TimeText(TimeLocal()));
   row.AddB(snap_ok);
   row.AddL(snap.time_msc);
   row.AddU((ulong)snap.flags);
   row.AddD(snap.bid,g_digits+1);
   row.AddD(snap.ask,g_digits+1);
   row.AddB(bidask_valid);
   row.AddText(RunStateName());
// ROW_END:callbacks
   return(EnqueueChecked(g_callbacks,row.Line()));
  }

string DirectionName(void)
  {
   if(g_latest_decision.direction==STR1_BUY)  return("BUY_BIAS");
   if(g_latest_decision.direction==STR1_SELL) return("SELL_BIAS");
   return("FLAT");
  }

string CandidateStatusName(const ENUM_STR1_CANDIDATE_STATUS value)
  {
   if(value==STR1_SC_INVALID_CONFIG) return("INVALID_CONFIG");
   if(value==STR1_SC_BLOCKED) return("BLOCKED");
   if(value==STR1_SC_FLAT_RESULT) return("FLAT_RESULT");
   if(value==STR1_SC_DIRECTIONAL_CANDIDATE) return("DIRECTIONAL_CANDIDATE");
   return("UNKNOWN");
  }

string CandidateDirectionName(const ENUM_STR1_CANDIDATE_DIRECTION value)
  {
   if(value==STR1_SC_BUY) return("BUY");
   if(value==STR1_SC_SELL) return("SELL");
   return("FLAT");
  }

string IntentBridgeStatusName(const ENUM_STR1_INTENT_BRIDGE_STATUS value)
  {
   return(value==STR1_IB_PREPARED_HELD ? "PREPARED_HELD" : "BLOCKED");
  }

// The two ages are computed here, immediately before the row is built.
bool WriteFeatureRow(const string record_type)
  {
   if(g_state!=STR1_STATE_ARMED || g_run_invalid || !g_features.IsOpen())
      return(false);
   ulong now_us=GetMicrosecondCount();
   string ontick_age="";
   string ontick_status="";
   string collector_age="";
   string collector_status="";
   AgeFields(g_ontick_seen,g_last_live_callback_us,now_us,ontick_age,ontick_status);
   AgeFields(g_collector_seen,g_last_collector_new_us,now_us,collector_age,collector_status);
   g_sample_seq++;
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
// ROW_BEGIN:features
   row.AddText(record_type);
   row.AddU(g_sample_seq);
   row.AddU(now_us);
   row.AddText(TimeText(TimeLocal()));
   row.AddText(TimeText(TimeCurrent()));
   row.AddL(g_latest_features.latest_time_msc);
   row.AddRaw(ontick_age);
   row.AddText(ontick_status);
   row.AddRaw(collector_age);
   row.AddText(collector_status);
   row.AddU(GateAgeMs());
   row.AddD(g_latest_features.bid,g_digits+1);
   row.AddD(g_latest_features.ask,g_digits+1);
   row.AddD(g_latest_features.spread_ticks,3);
   row.AddD(g_latest_features.displacement_ticks,3);
   row.AddD(g_latest_features.directional_persistence,3);
   row.AddD(g_latest_features.velocity_ticks_per_second,5);
   row.AddL(g_latest_features.lookback_elapsed_ms);
   row.AddD(g_latest_features.rms_mid_move_ticks,5);
   row.AddL(g_latest_features.max_intertick_gap_ms);
   row.AddL((long)(g_has_valid_features ? g_latest_features.sample_ticks : g_tick_buffer.Count()));
   row.AddText(DirectionName());
   row.AddB(g_latest_decision.quality_candidate);
   row.AddText(g_latest_decision.reason);
   row.AddD(g_latest_decision.raw_score,3);
   row.AddL((long)g_copy_sync_error);
   row.AddB(g_collector_integrity_fault);
   row.AddB(g_invalid_quote_seen);
   row.AddB(g_live_quote_seen);
   row.AddB(g_backlog_pending);
   row.AddText(CandidateStatusName(g_candidate_decision.status));
   row.AddText(CandidateDirectionName(g_candidate_decision.direction));
   row.AddText(g_candidate_decision.signal_id,180);
   row.AddText(g_candidate_decision.reason_code);
   row.AddText(g_candidate_decision.reason,160);
   row.AddB(g_candidate_decision.risk_review_eligible);
   row.AddText(IntentBridgeStatusName(g_intent_bridge_result.status));
   row.AddText(g_intent_bridge_result.intent_id);
   row.AddText(g_intent_bridge_result.reason_code);
// ROW_END:features
   return(EnqueueChecked(g_features,row.Line()));
  }

// ---------------------------------------------------------------------------
// v0.4.2 provisional feature evaluation and fail-closed strategy gates
// ---------------------------------------------------------------------------
void SetDecisionBlocked(const string reason)
  {
   g_latest_decision.quality_candidate=false;
   g_latest_decision.direction=STR1_FLAT;
   g_latest_decision.reason=reason;
   g_latest_decision.raw_score=0.0;
  }

void LogStateIfChanged(void)
  {
   string key=StringFormat("%s|%d|%s|%s|%s|%s|%s",DirectionName(),
                           (g_latest_decision.quality_candidate ? 1 : 0),
                           g_latest_decision.reason,
                           CandidateStatusName(g_candidate_decision.status),
                           g_candidate_decision.reason_code,
                           IntentBridgeStatusName(g_intent_bridge_result.status),
                           g_intent_bridge_result.reason_code+"|"+g_intent_bridge_result.intent_id);
   if(key==g_last_decision_key)
      return;
   g_last_decision_key=key;
   PrintFormat("STR1 STATE: %s | quality_candidate=%s | reason=%s | displacement=%.2f ticks | persistence=%.3f | spread=%.2f ticks",
               DirectionName(),(g_latest_decision.quality_candidate ? "true" : "false"),g_latest_decision.reason,
               g_latest_features.displacement_ticks,g_latest_features.directional_persistence,g_latest_features.spread_ticks);
   WriteFeatureRow("STATE_CHANGE");
  }

bool ApprovedSessionWindowIsCurrent(void)
  {
   if(!InpApprovedSessionWindowConfirmed ||
      InpApprovedSessionStartHour<0 || InpApprovedSessionStartHour>23 ||
      InpApprovedSessionEndHour<0 || InpApprovedSessionEndHour>23 ||
      InpApprovedSessionStartMinute<0 || InpApprovedSessionStartMinute>59 ||
      InpApprovedSessionEndMinute<0 || InpApprovedSessionEndMinute>59)
      return(false);

   int start_minute=InpApprovedSessionStartHour*60+InpApprovedSessionStartMinute;
   int end_minute=InpApprovedSessionEndHour*60+InpApprovedSessionEndMinute;
   if(start_minute==end_minute)
      return(false);

   datetime server_now=TimeTradeServer();
   if(server_now<=0)
      return(false);
   MqlDateTime server_parts;
   if(!TimeToStruct(server_now,server_parts))
      return(false);
   int current_minute=server_parts.hour*60+server_parts.min;

   // Window is [start,end). Overnight windows wrap across midnight.
   if(start_minute<end_minute)
      return(current_minute>=start_minute && current_minute<end_minute);
   return(current_minute>=start_minute || current_minute<end_minute);
  }

bool SymbolHasNoOpenExposure(void)
  {
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) return(false);
      if(PositionGetString(POSITION_SYMBOL)==_Symbol) return(false);
     }
   for(int j=0;j<OrdersTotal();j++)
     {
      ulong ticket=OrderGetTicket(j);
      if(ticket==0) return(false);
      if(OrderGetString(ORDER_SYMBOL)==_Symbol) return(false);
     }
   return(true);
  }

bool HasActiveHeldIntent(void)
  {
   if(g_last_held_intent_expires_at<=0)
      return(false);
   datetime now=TimeTradeServer();
   if(now<=0 || now<g_last_held_intent_expires_at)
      return(true); // Unknown server time fails closed; keep the local intent active.
   g_last_held_intent_expires_at=0;
   return(false);
  }

void EvaluateLatestFeatures(void)
  {
   g_has_valid_features=g_feature_engine.Calculate(g_tick_buffer,InpLookbackChanges,g_trade_tick_size,g_latest_features);
   STR1_ClearCandidateDecision(g_candidate_decision);
   STR1_ClearIntentBridgeResult(g_intent_bridge_result);
   g_latest_decision.quality_candidate=false;
   g_latest_decision.direction=STR1_FLAT;
   g_latest_decision.raw_score=0.0;
   g_latest_decision.reason=(g_has_valid_features ? "NO_SIGNAL" : g_latest_features.invalid_reason);
   if(!g_has_valid_features)
     {
      g_candidate_decision.reason_code="FEATURE_SNAPSHOT_INVALID";
      g_candidate_decision.reason=g_latest_features.invalid_reason;
      LogStateIfChanged();
      return;
     }

   g_latest_features.quote_age_ms=GateAgeMs();
   SSTR1CandidateConfig config;
   config.strategy_id="STR1";
   config.strategy_version="0.1.0";
   config.parameter_set_id=InpParameterSetId;
   config.expected_broker_profile_id=InpExpectedBrokerProfileId;
   config.expected_instrument_profile_id=InpExpectedInstrumentProfileId;
   config.expected_symbol=InpExpectedSymbol;
   config.lookback_changes=InpLookbackChanges;
   config.min_displacement_ticks=InpMinDisplacementTicks;
   config.min_directional_persistence=InpMinDirectionalPersistence;
   config.max_spread_ticks=InpMaxSpreadTicks;
   config.max_intertick_gap_ms=InpMaxIntertickGapMs;
   config.max_feature_horizon_ms=InpMaxFeatureHorizonMs;
   config.max_quote_age_ms=InpMaxQuoteAgeMs;
   config.min_rms_mid_move_ticks=InpMinRmsMidMoveTicks;
   config.max_rms_mid_move_ticks=InpMaxRmsMidMoveTicks;
   config.parameter_set_approved=InpParameterSetApproved;
   config.parameter_approval_reference=InpParameterApprovalReference;
   config.expected_net_edge_model_approved=InpExpectedNetEdgeModelApproved;
   config.expected_net_edge_model_id=InpExpectedNetEdgeModelId;
   config.protective_exit_model_approved=InpProtectiveExitModelApproved;
   config.protective_exit_model_id=InpProtectiveExitModelId;

   bool flags_clean=(g_bid_flag_without_change==0 && g_bid_change_without_flag==0 &&
                     g_ask_flag_without_change==0 && g_ask_change_without_flag==0 &&
                     g_unknown_flag_rows==0);
   ulong now_us=GetMicrosecondCount();
   bool cooldown_elapsed=(g_last_candidate_us==0 ||
                          now_us>=g_last_candidate_us+(ulong)InpCandidateCooldownSeconds*1000000);
   SSTR1CandidateContext context;
   context.broker_profile_id=g_profile_name;
   context.instrument_profile_id=InpExpectedInstrumentProfileId;
   context.symbol=_Symbol;
   context.source_run_id=g_run_id;
   context.source_quote_sequence=g_quote_sequence;
   context.quote_age_ms=CollectorAgeMs();
   context.evaluation_enabled=(InpEvaluateResearchSignals && g_state==STR1_STATE_ARMED);
   context.terminal_connected=g_terminal_connected;
   context.live_quote_seen=g_live_quote_seen;
   context.symbol_synchronized=g_symbol_synchronized;
   context.collector_integrity_ok=(!g_collector_integrity_fault && g_last_poll_clean &&
                                   !g_recovery_required && g_cursor_primed &&
                                   !g_cursor_prefix_incomplete && g_copy_sync_error==0 &&
                                   !g_invalid_quote_seen && !g_backlog_pending);
   context.tick_flag_quality_reviewed=(InpTickFlagProfileReviewed && flags_clean);
   context.session_allowed=(InpOsTimeSync==STR1_TIMESYNC_CONFIRMED_ON && ApprovedSessionWindowIsCurrent());
   context.volatility_regime_allowed=InpVolatilityRegimeApproved;
   context.position_clear=(SymbolHasNoOpenExposure() && !HasActiveHeldIntent());
   context.cooldown_elapsed=cooldown_elapsed;

   STR1_EvaluateCandidate(g_latest_features,context,config,g_candidate_decision);
   if(g_candidate_decision.directional_candidate)
     {
      g_latest_decision.quality_candidate=true;
      g_latest_decision.direction=(g_candidate_decision.direction==STR1_SC_BUY ? STR1_BUY : STR1_SELL);
      g_latest_decision.raw_score=g_candidate_decision.diagnostic_score;
      g_latest_decision.reason=g_candidate_decision.reason_code;

      if(g_candidate_decision.risk_review_eligible)
        {
         SSTR1IntentEnvelope envelope;
         envelope.demo_profile_verified=(InpBrokerProfile==STR1_PROFILE_TICKMILL_DEMO &&
                                         AccountInfoInteger(ACCOUNT_TRADE_MODE)==ACCOUNT_TRADE_MODE_DEMO &&
                                         g_server=="Tickmill-Demo");
         envelope.owner_risk_input_approved=InpOwnerRiskInputsApproved;
         envelope.risk_input_approval_reference=InpOwnerRiskApprovalReference;
         envelope.cost_model_approved=InpCostModelApproved;
         envelope.cost_model_id=InpCostModelId;
         envelope.trade_tick_size=g_trade_tick_size;
         envelope.magic_number=InpIntentMagicNumber;
         envelope.requested_volume_lots=InpIntentRequestedVolumeLots;
         envelope.stop_loss_price=InpIntentStopLossPrice;
         envelope.take_profit_price=InpIntentTakeProfitPrice;
         envelope.max_risk_account_currency=InpIntentMaxRiskAccountCurrency;
         envelope.max_spread_points=InpIntentMaxSpreadPoints;
         envelope.max_quote_age_seconds=InpIntentMaxQuoteAgeSeconds;
         envelope.created_at=TimeTradeServer();
         envelope.expires_at=envelope.created_at+10;
         STR1_TradeIntent intent;
         if(STR1_BuildTradeIntentFromCandidate(g_candidate_decision,config,context,
                                               g_latest_features,envelope,intent,g_intent_bridge_result))
           {
            if(intent.intent_id!="" && intent.intent_id!=g_last_logged_intent_id)
              {
               string detail="intent="+intent.intent_id+
                             ";side="+(intent.side==STR1_SIDE_BUY ? "BUY" : "SELL")+
                             ";signal="+g_candidate_decision.signal_id+
                             ";submit=false";
               bool event_logged=WriteRunEvent("E3_INTENT_PREPARED_HELD",detail);
               bool feature_logged=false;
               if(event_logged)
                  feature_logged=WriteFeatureRow("INTENT_PREPARED_HELD");
               if(!event_logged || !feature_logged)
                 {
                  InvalidateRun("E3_INTENT_TELEMETRY_WRITE_FAILED");
                  return;
                 }
               g_last_logged_intent_id=intent.intent_id;
               g_last_held_intent_expires_at=intent.expires_at;
               PrintFormat("STR1 E3 INTENT PREPARED_HELD id=%s side=%s symbol=%s signal=%s; NO ORDER SUBMITTED",
                           intent.intent_id,(intent.side==STR1_SIDE_BUY ? "BUY" : "SELL"),
                           intent.symbol,g_candidate_decision.signal_id);
              }
           }
        }
      else
        {
         g_intent_bridge_result.reason_code="STRATEGY_MODEL_APPROVALS_INCOMPLETE";
         g_intent_bridge_result.reason="Parameter, expected-net-edge and protective-exit approvals are not all present.";
        }
      g_last_candidate_us=now_us;
     }
   else
      g_latest_decision.reason=g_candidate_decision.reason_code;
   LogStateIfChanged();
  }

// ---------------------------------------------------------------------------
// Arming
// ---------------------------------------------------------------------------
void TryArm(void)
  {
   if(g_state!=STR1_STATE_WARMING_UP || g_run_invalid)
      return;
   if(!g_cursor_primed || !g_last_poll_clean || g_backlog_pending || g_collector_integrity_fault)
      return;
   if(!g_snapshot_ok || !g_metadata_valid)
      return;
   if(!g_events.IsOpen() || !g_raw.IsOpen() || !g_callbacks.IsOpen() || !g_features.IsOpen() || !g_polls.IsOpen())
      return;
   // Discard all callbacks observed during warm-up/priming. Candidate eligibility
   // requires a fresh qualifying OnTick after the reconciled capture is armed.
   g_live_quote_seen=false;
   g_ontick_seen=false;
   g_last_live_callback_us=0;
   g_state=STR1_STATE_ARMED;
   g_armed_ever=true;
   g_armed_us=GetMicrosecondCount();
   g_quote_sequence=0;
   g_last_decision_key="";
   g_sample_started=false;
   g_last_heartbeat_us=g_armed_us;
   string detail="warmup_records="+(string)g_warmup_records+";callbacks_prearm="+(string)g_callbacks_prearm+";cursor_msc="+(string)g_cursor.TimeMsc()+";cursor_group="+IntegerToString(g_cursor.Count());
   WriteRunEvent("CAPTURE_ARMED",detail);
   PrintFormat("STR1 CAPTURE_ARMED run=%s warmup_records=%I64u cursor_group=%d",g_run_id,g_warmup_records,g_cursor.Count());
   EvaluateLatestFeatures();
  }

// ---------------------------------------------------------------------------
// Priming: warm-up context only. Nothing here is written to raw_quotes.csv.
// ---------------------------------------------------------------------------
bool TryPrime(void)
  {
   g_prime_attempts++;
   RefreshConnectionState();
   if(!g_terminal_connected || !g_symbol_synchronized)
     {
      string wait_status=(!g_terminal_connected ? "WARMUP_TERMINAL_DISCONNECTED" : "WARMUP_SYMBOL_UNSYNCED");
      RecordReadinessHold("WARMUP_WAIT_SYNC",wait_status,GetMicrosecondCount());
      g_last_poll_clean=false;
      return(false);
     }
   if(ArrayResize(g_warm_ticks,InpWarmupTicks,InpWarmupTicks)!=InpWarmupTicks)
     {
      InvalidateRun("WARMUP_ARRAY_ALLOC_FAILED");
      return(false);
     }

   // CopyTicks #1: latest N records (context only). The next request is forbidden
   // unless this request's poll row was accepted successfully.
   g_poll_id++;
   BeginPollRequest();
   ulong warm_start_us=GetMicrosecondCount();
   ResetLastError();
   int warm_count=CopyTicks(_Symbol,g_warm_ticks,COPY_TICKS_INFO,0,(uint)InpWarmupTicks);
   int warm_error=GetLastError();
   RefreshConnectionState();
   if(!g_terminal_connected || !g_symbol_synchronized)
     {
      ulong warm_end_us=GetMicrosecondCount();
      g_last_poll_clean=false;
      if(!RecordPollRequest("WARMUP_LATEST",warm_start_us,warm_end_us,0,InpWarmupTicks,warm_count,warm_error,false,
                            "WARMUP_SYNC_LOST_DURING_REQUEST","HOLD",0,0))
         return(false);
      return(false);
     }
   ulong warm_end_us=GetMicrosecondCount();
   g_copy_sync_error=warm_error;
   bool warm_full=(warm_count>=InpWarmupTicks);
   if(warm_count<=0 || warm_error!=0)
     {
      g_last_poll_clean=false;
      if(!RecordPollRequest("WARMUP_LATEST",warm_start_us,warm_end_us,0,InpWarmupTicks,warm_count,warm_error,warm_full,
                            (warm_error==0 ? "WARMUP_LATEST_EMPTY" : "WARMUP_LATEST_UNCLEAN"),"HOLD",0,0))
         return(false);
      return(false);
     }
   long base_time=g_warm_ticks[warm_count-1].time_msc;
   if(base_time<=0)
     {
      g_last_poll_clean=false;
      if(!RecordPollRequest("WARMUP_LATEST",warm_start_us,warm_end_us,0,InpWarmupTicks,warm_count,warm_error,warm_full,
                            "WARMUP_LATEST_BAD_TIME","HOLD",0,0))
         return(false);
      return(false);
     }
   if(!RecordPollRequest("WARMUP_LATEST",warm_start_us,warm_end_us,0,InpWarmupTicks,warm_count,warm_error,warm_full,
                         "WARMUP_LATEST_CLEAN","CLEAN",0,0))
      return(false);

   if(ArrayResize(g_poll_ticks,InpCopyBatchSize,InpCopyBatchSize)!=InpCopyBatchSize)
     {
      InvalidateRun("POLL_ARRAY_ALLOC_FAILED");
      return(false);
     }

   // CopyTicks #2: cursor seed. It is not attempted if the warm-up poll row failed.
   g_poll_id++;
   BeginPollRequest();
   ulong start_us=GetMicrosecondCount();
   ResetLastError();
   int seed_count=CopyTicks(_Symbol,g_poll_ticks,COPY_TICKS_INFO,(ulong)base_time,(uint)InpCopyBatchSize);
   int seed_error=GetLastError();
   RefreshConnectionState();
   if(!g_terminal_connected || !g_symbol_synchronized)
     {
      ulong seed_end_us=GetMicrosecondCount();
      g_last_poll_clean=false;
      if(!RecordPollRequest("WARMUP_SEED",start_us,seed_end_us,(ulong)base_time,InpCopyBatchSize,seed_count,seed_error,false,
                            "PRIME_SYNC_LOST_DURING_REQUEST","HOLD",0,0))
         return(false);
      return(false);
     }
   ulong end_us=GetMicrosecondCount();
   g_copy_sync_error=seed_error;
   bool full=(seed_count>=InpCopyBatchSize);
   if(seed_count<=0 || seed_error!=0)
     {
      g_last_poll_clean=false;
      if(!RecordPollRequest("WARMUP_SEED",start_us,end_us,(ulong)base_time,InpCopyBatchSize,seed_count,seed_error,full,
                            "PRIME_SEED_UNCLEAN","HOLD",0,0))
         return(false);
      return(false);
     }
   int base_count=0;
   while(base_count<seed_count && g_poll_ticks[base_count].time_msc==base_time)
      base_count++;
   if(base_count==0)
     {
      g_last_poll_clean=false;
      if(!RecordPollRequest("WARMUP_SEED",start_us,end_us,(ulong)base_time,InpCopyBatchSize,seed_count,seed_error,full,
                            "PRIME_BASE_GROUP_MISSING","HOLD",0,0))
         return(false);
      return(false);
     }
   if(full && base_count>=seed_count)
     {
      g_collector_integrity_fault=true;
      RecordPollRequest("WARMUP_SEED",start_us,end_us,(ulong)base_time,InpCopyBatchSize,seed_count,seed_error,full,
                        "PRIME_SAME_MS_GROUP_EXCEEDS_BATCH","FAULT",0,0);
      InvalidateRun("PRIME_SAME_MS_GROUP_EXCEEDS_BATCH");
      return(false);
     }

   g_tick_buffer.Clear();
   g_cursor.Reset();
   g_warmup_records=0;
   for(int i=0;i<warm_count;i++)
     {
      if(g_warm_ticks[i].time_msc>=base_time)
         break;
      AddQuoteWithContinuity(g_warm_ticks[i]);
      g_warmup_records++;
     }
   for(int j=0;j<seed_count;j++)
     {
      AddQuoteWithContinuity(g_poll_ticks[j]);
      int ordinal=0;
      if(!g_cursor.Append(g_poll_ticks[j],ordinal))
        {
         g_collector_integrity_fault=true;
         RecordPollRequest("WARMUP_SEED",start_us,end_us,(ulong)base_time,InpCopyBatchSize,seed_count,seed_error,full,
                           "CURSOR_APPEND_FAILED_AT_PRIME","FAULT",0,j);
         InvalidateRun("CURSOR_APPEND_FAILED_AT_PRIME");
         return(false);
        }
      g_warmup_records++;
     }
   g_cursor_primed=true;
   g_cursor_prefix_incomplete=false;
   g_last_poll_clean=true;
   g_unclean_since_set=false;
   if(full)
     {
      g_backlog_pending=true;
      g_backlog_start_us=end_us;
      g_backlog_events++;
      g_full_batches++;
     }
   if(!RecordPollRequest("WARMUP_SEED",start_us,end_us,(ulong)base_time,InpCopyBatchSize,seed_count,seed_error,full,
                         "PRIME_SEED_CLEAN","CLEAN",0,seed_count))
      return(false);
   PrintFormat("STR1 WARMUP: primed cursor at msc=%I64d group=%d warmup_records=%I64u backlog=%s",
               base_time,g_cursor.Count(),g_warmup_records,(g_backlog_pending ? "yes" : "no"));
   return(true);
  }

// ---------------------------------------------------------------------------
// One CopyTicks poll. The cursor and the raw log only move on a CLEAN poll.
// ---------------------------------------------------------------------------

ENUM_STR1_POLL PollOnce(bool &batch_full,int &new_records)
  {
   batch_full=false;
   new_records=0;
   return(CollectSynchronizedRange(batch_full,new_records));
  }

void CollectAvailableTicks(void)
  {
   if(g_run_invalid)
      return;
   if(g_state!=STR1_STATE_WARMING_UP && g_state!=STR1_STATE_ARMED)
      return;
   if(!g_cursor_primed)
     {
      if(TryPrime())
         TryArm();
      return;
     }

   // A parent range scan either reconciles the complete uncommitted interval or
   // returns HOLD/FAULT. Recursive subranges are assembled inside this one poll,
   // so a multi-batch drain loop would only repeat the same already-complete range.
   bool batch_full=false;
   int new_records=0;
   ENUM_STR1_POLL result=PollOnce(batch_full,new_records);
   if(g_run_invalid)
      return;

   if(result==STR1_POLL_CLEAN && g_backlog_pending)
     {
      ulong duration_ms=(GetMicrosecondCount()-g_backlog_start_us)/1000;
      if(duration_ms>g_backlog_max_ms)
         g_backlog_max_ms=duration_ms;
      g_backlog_pending=false;
     }

   if(new_records>0 || result!=STR1_POLL_CLEAN)
      EvaluateLatestFeatures();
   TryArm();
  }

// ---------------------------------------------------------------------------
// Feed health display and periodic sampling
// ---------------------------------------------------------------------------
void UpdateFeedHealth(void)
  {
   if(g_run_invalid || g_finalized)
      return;
   ulong callback_age_ms=GateAgeMs();
   long collector_age_ms=CollectorAgeMs();
   g_latest_features.quote_age_ms=callback_age_ms;
   bool callback_stale=(callback_age_ms>(ulong)InpStaleQuoteWarningMs);
   bool collector_stale=(collector_age_ms>(long)InpStaleQuoteWarningMs);
   if(callback_stale || collector_stale)
     {
      if(g_candidate_decision.directional_candidate || g_intent_bridge_result.prepared)
         WriteRunEvent("E3_CANDIDATE_INVALIDATED_STALE",
                       "signal="+g_candidate_decision.signal_id+
                       ";intent="+g_intent_bridge_result.intent_id+
                       ";callback_age_ms="+(string)callback_age_ms+
                       ";collector_age_ms="+(string)collector_age_ms);
      STR1_ClearCandidateDecision(g_candidate_decision);
      g_last_held_intent_expires_at=0; // A stale quote invalidates any locally held intent immediately.
      g_candidate_decision.reason_code=(collector_stale ? "STALE_COLLECTOR_QUOTE_GATE" : "STALE_ON_TICK_CALLBACK_GATE");
      g_candidate_decision.reason="A previously prepared research candidate was invalidated by stale market-data age.";
      STR1_ClearIntentBridgeResult(g_intent_bridge_result);
      g_intent_bridge_result.reason_code=g_candidate_decision.reason_code;
      g_intent_bridge_result.reason=g_candidate_decision.reason;
      SetDecisionBlocked(collector_stale ? "STALE_COLLECTOR_QUOTE_GATE" : "STALE_ON_TICK_CALLBACK_GATE");
      LogStateIfChanged();
     }
   Comment("STR-01 INTEGRATED DEMO EA v0.1.0 | ",g_profile_name," | ",_Symbol," | state=",RunStateName(),
            "\nrun=",g_run_id," | raw rows=",g_raw.Accepted()," | callbacks=",g_callbacks.Accepted(),
            "\ncandidate=",CandidateStatusName(g_candidate_decision.status)," | reason=",g_candidate_decision.reason_code,
            " | bridge=",IntentBridgeStatusName(g_intent_bridge_result.status),
            "\nREAD-ONLY: prepared intents are held locally; no broker order is submitted.");
  }

void WritePeriodicSample(void)
  {
   if(g_state!=STR1_STATE_ARMED)
      return;
   ulong now_us=GetMicrosecondCount();
   ulong interval_us=(ulong)InpSampleLogIntervalSeconds*1000000;
   if(g_sample_started && now_us-g_last_sample_us<interval_us)
      return;
   g_sample_started=true;
   g_last_sample_us=now_us;
   WriteFeatureRow("FEATURE_SAMPLE");
  }

void HeartbeatIfDue(void)
  {
   if(g_state!=STR1_STATE_ARMED)
      return;
   ulong now_us=GetMicrosecondCount();
   if(now_us-g_last_heartbeat_us<(ulong)InpHeartbeatSeconds*1000000)
      return;
   g_last_heartbeat_us=now_us;
   WriteRunEvent("SESSION_HEARTBEAT","");
  }

// ---------------------------------------------------------------------------
// Snapshot
// ---------------------------------------------------------------------------
// Snapshot row: section, property, value, availability, retrieval_error.
// availability is OK, or UNAVAILABLE with value "NA". Zero is never used as an implicit fallback.
bool SnapAdd(const string section,const string prop_name,const string value,const string availability,const int retrieval_error)
  {
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
   row.AddText(section);
   row.AddText(prop_name);
   row.AddText(value,160);
   row.AddText(availability);
   row.AddL((long)retrieval_error);
   return(g_snapshot.Enqueue(row.Line()));
  }

// Required item: always available by construction (identity, declared labels, clocks, validated metadata).
bool SnapReq(const string section,const string prop_name,const string value)
  {
   return(SnapAdd(section,prop_name,value,"OK",0));
  }

// Optional items use the Boolean-returning overloads so failure is detected explicitly.
bool SnapSymDouble(const string section,const string prop_name,const ENUM_SYMBOL_INFO_DOUBLE prop,const int digits)
  {
   double value=0.0;
   ResetLastError();
   bool got=SymbolInfoDouble(_Symbol,prop,value);
   int err=GetLastError();
   if(got && MathIsValidNumber(value))
      return(SnapAdd(section,prop_name,DoubleToString(value,digits),"OK",0));
   return(SnapAdd(section,prop_name,"NA","UNAVAILABLE",err));
  }

bool SnapSymInteger(const string section,const string prop_name,const ENUM_SYMBOL_INFO_INTEGER prop)
  {
   long value=0;
   ResetLastError();
   bool got=SymbolInfoInteger(_Symbol,prop,value);
   int err=GetLastError();
   if(got)
      return(SnapAdd(section,prop_name,IntegerToString(value),"OK",0));
   return(SnapAdd(section,prop_name,"NA","UNAVAILABLE",err));
  }

// AccountInfo* has no Boolean overload, so availability is judged from the terminal error code.
bool SnapAccInteger(const string section,const string prop_name,const ENUM_ACCOUNT_INFO_INTEGER prop)
  {
   ResetLastError();
   long value=AccountInfoInteger(prop);
   int err=GetLastError();
   if(err==0)
      return(SnapAdd(section,prop_name,IntegerToString(value),"OK",0));
   return(SnapAdd(section,prop_name,"NA","UNAVAILABLE",err));
  }

bool SnapAccString(const string section,const string prop_name,const ENUM_ACCOUNT_INFO_STRING prop)
  {
   ResetLastError();
   string value=AccountInfoString(prop);
   int err=GetLastError();
   if(err==0 && value!="")
      return(SnapAdd(section,prop_name,value,"OK",0));
   return(SnapAdd(section,prop_name,"NA","UNAVAILABLE",err));
  }

string BoolText(const bool value)
  {
   return(value ? "true" : "false");
  }

bool WriteSymbolSnapshot(void)
  {
   bool ok=true;
   // ---- required (validator rejects the run if any is missing) ----
   ok=SnapReq("BUILD","build_id",STR1_BUILD_ID) && ok;
   ok=SnapReq("BUILD","schema_version",STR1_SCHEMA_VERSION) && ok;
   ok=SnapReq("BUILD","config_id",STR1_CONFIG_ID) && ok;
   ok=SnapReq("BUILD","program_name",MQLInfoString(MQL_PROGRAM_NAME)) && ok;
   ok=SnapReq("TERMINAL","terminal_build",IntegerToString(TerminalInfoInteger(TERMINAL_BUILD))) && ok;
   ok=SnapReq("TERMINAL","terminal_connected",BoolText((bool)TerminalInfoInteger(TERMINAL_CONNECTED))) && ok;
   ok=SnapReq("TERMINAL","symbol_synchronized",BoolText(SymbolIsSynchronized(_Symbol))) && ok;
   ok=SnapReq("ACCOUNT","broker_profile",g_profile_name) && ok;
   ok=SnapReq("ACCOUNT","company",g_company) && ok;
   ok=SnapReq("ACCOUNT","server",g_server) && ok;
   ok=SnapReq("ACCOUNT","account_mode",g_account_mode) && ok;
   ok=SnapAccInteger("ACCOUNT","account_trade_allowed",ACCOUNT_TRADE_ALLOWED) && ok;
   ok=SnapAccInteger("ACCOUNT","account_trade_expert_allowed",ACCOUNT_TRADE_EXPERT) && ok;
   ok=SnapReq("TERMINAL","terminal_auto_trading_allowed",BoolText((bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))) && ok;
   ok=SnapReq("PROGRAM","mql_trade_allowed",BoolText((bool)MQLInfoInteger(MQL_TRADE_ALLOWED))) && ok;
   ok=SnapReq("TESTER","tester_id",g_tester_id) && ok;
   ok=SnapReq("TESTER","account_label_declared",Str1AccountLabelName(InpAccountLabel)) && ok;
   ok=SnapReq("TESTER","session_label_declared",Str1SessionName(InpSessionLabel)) && ok;
   ok=SnapReq("TESTER","pc_timezone_label_declared",InpPcTimezoneLabel) && ok;
   ok=SnapReq("TESTER","os_time_sync_declared",Str1TimeSyncName(InpOsTimeSync)) && ok;
   ok=SnapReq("TESTER","selected_server_option",Str1AccountServerName(InpAccountServer)) && ok;
   ok=SnapReq("CLOCKS","time_current_last_known_server",TimeText(TimeCurrent())) && ok;
   ok=SnapReq("CLOCKS","time_trade_server_calc",TimeText(TimeTradeServer())) && ok;
   ok=SnapReq("CLOCKS","time_local_pc",TimeText(TimeLocal())) && ok;
   ok=SnapReq("CLOCKS","time_gmt_pc_derived",TimeText(TimeGMT())) && ok;
   ok=SnapReq("CLOCKS","gmt_offset_s_pc_derived",IntegerToString(TimeGMTOffset())) && ok;
   ok=SnapReq("SYMBOL","symbol",_Symbol) && ok;
   ok=SnapReq("SYMBOL","digits",IntegerToString(g_digits)) && ok;
   ok=SnapReq("SYMBOL","point",DoubleToString(g_point,10)) && ok;
   ok=SnapReq("SYMBOL","trade_tick_size",DoubleToString(g_trade_tick_size,10)) && ok;

   // ---- optional (value or NA + UNAVAILABLE + retrieval error) ----
   ok=SnapAccString("ACCOUNT","currency",ACCOUNT_CURRENCY) && ok;
   ok=SnapAccInteger("ACCOUNT","leverage",ACCOUNT_LEVERAGE) && ok;
   ok=SnapAccInteger("ACCOUNT","margin_mode",ACCOUNT_MARGIN_MODE) && ok;
   ok=SnapSymDouble("SYMBOL","trade_tick_value",SYMBOL_TRADE_TICK_VALUE,8) && ok;
   ok=SnapSymDouble("SYMBOL","trade_tick_value_profit",SYMBOL_TRADE_TICK_VALUE_PROFIT,8) && ok;
   ok=SnapSymDouble("SYMBOL","trade_tick_value_loss",SYMBOL_TRADE_TICK_VALUE_LOSS,8) && ok;
   ok=SnapSymDouble("SYMBOL","contract_size",SYMBOL_TRADE_CONTRACT_SIZE,4) && ok;
   ok=SnapSymDouble("SYMBOL","volume_min",SYMBOL_VOLUME_MIN,4) && ok;
   ok=SnapSymDouble("SYMBOL","volume_max",SYMBOL_VOLUME_MAX,4) && ok;
   ok=SnapSymDouble("SYMBOL","volume_step",SYMBOL_VOLUME_STEP,4) && ok;
   ok=SnapSymInteger("SYMBOL","spread_float_flag",SYMBOL_SPREAD_FLOAT) && ok;
   ok=SnapSymInteger("SYMBOL","spread_reported_points",SYMBOL_SPREAD) && ok;
   ok=SnapSymInteger("SYMBOL","trade_calc_mode",SYMBOL_TRADE_CALC_MODE) && ok;
   ok=SnapSymInteger("SYMBOL","trade_mode",SYMBOL_TRADE_MODE) && ok;
   ok=SnapSymInteger("SYMBOL","trade_exemode",SYMBOL_TRADE_EXEMODE) && ok;
   ok=SnapSymInteger("SYMBOL","filling_flags",SYMBOL_FILLING_MODE) && ok;
   ok=SnapSymInteger("SYMBOL","stops_level_points",SYMBOL_TRADE_STOPS_LEVEL) && ok;
   ok=SnapSymInteger("SYMBOL","freeze_level_points",SYMBOL_TRADE_FREEZE_LEVEL) && ok;

   MqlTick now_tick;
   ZeroMemory(now_tick);
   if(SymbolInfoTick(_Symbol,now_tick) && MathIsValidNumber(now_tick.bid) && MathIsValidNumber(now_tick.ask) &&
      now_tick.bid>0.0 && now_tick.ask>=now_tick.bid)
     {
      double spread_price=now_tick.ask-now_tick.bid;
      ok=SnapReq("OBSERVED","bid",DoubleToString(now_tick.bid,g_digits+1)) && ok;
      ok=SnapReq("OBSERVED","ask",DoubleToString(now_tick.ask,g_digits+1)) && ok;
      ok=SnapReq("OBSERVED","spread_price",DoubleToString(spread_price,g_digits+1)) && ok;
      ok=SnapReq("OBSERVED","spread_points_from_point",DoubleToString(spread_price/g_point,3)) && ok;
      ok=SnapReq("OBSERVED","spread_trade_ticks_from_tick_size",DoubleToString(spread_price/g_trade_tick_size,3)) && ok;
     }
   else
      ok=SnapAdd("OBSERVED","spread_conversions","NA","UNAVAILABLE",GetLastError()) && ok;

   // ---- configuration (informational) ----
   ok=SnapReq("EA_INPUT","InpLookbackChanges",IntegerToString(InpLookbackChanges)) && ok;
   ok=SnapReq("EA_INPUT","InpMinDisplacementTicks",DoubleToString(InpMinDisplacementTicks,4)) && ok;
   ok=SnapReq("EA_INPUT","InpMinDirectionalPersistence",DoubleToString(InpMinDirectionalPersistence,4)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxSpreadTicks",DoubleToString(InpMaxSpreadTicks,4)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxIntertickGapMs",IntegerToString(InpMaxIntertickGapMs)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxFeatureHorizonMs",IntegerToString(InpMaxFeatureHorizonMs)) && ok;
   ok=SnapReq("EA_INPUT","InpTickBufferCapacity",IntegerToString(InpTickBufferCapacity)) && ok;
   ok=SnapReq("EA_INPUT","InpWarmupTicks",IntegerToString(InpWarmupTicks)) && ok;
   ok=SnapReq("EA_INPUT","InpCopyBatchSize",IntegerToString(InpCopyBatchSize)) && ok;
   ok=SnapReq("EA_INPUT","InpRangeMaxTicks",IntegerToString(InpRangeMaxTicks)) && ok;
   ok=SnapReq("EA_INPUT","InpRangeMaxTotalTicks",IntegerToString(InpRangeMaxTotalTicks)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxRangeRequestsPerPoll",IntegerToString(InpMaxRangeRequestsPerPoll)) && ok;
   ok=SnapReq("EA_INPUT","InpTimerSeconds",IntegerToString(InpTimerSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpSampleLogIntervalSeconds",IntegerToString(InpSampleLogIntervalSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpStaleQuoteWarningMs",IntegerToString(InpStaleQuoteWarningMs)) && ok;
   ok=SnapReq("EA_INPUT","InpSyncGraceSeconds",IntegerToString(InpSyncGraceSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpWarmupTimeoutSeconds",IntegerToString(InpWarmupTimeoutSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpRawQueueCapacity",IntegerToString(InpRawQueueCapacity)) && ok;
   ok=SnapReq("EA_INPUT","InpAuxQueueCapacity",IntegerToString(InpAuxQueueCapacity)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxLinesPerFlush",IntegerToString(InpMaxLinesPerFlush)) && ok;
   ok=SnapReq("EA_INPUT","InpFileFlushIntervalSeconds",IntegerToString(InpFileFlushIntervalSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpHeartbeatSeconds",IntegerToString(InpHeartbeatSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpDeinitFlushBudgetMs",IntegerToString(InpDeinitFlushBudgetMs)) && ok;
   ok=SnapReq("EA_INPUT","InpEvaluateResearchSignals",BoolText(InpEvaluateResearchSignals)) && ok;
   ok=SnapReq("EA_INPUT","InpExpectedBrokerProfileId",InpExpectedBrokerProfileId) && ok;
   ok=SnapReq("EA_INPUT","InpExpectedInstrumentProfileId",InpExpectedInstrumentProfileId) && ok;
   ok=SnapReq("EA_INPUT","InpExpectedSymbol",InpExpectedSymbol) && ok;
   ok=SnapReq("EA_INPUT","InpParameterSetId",InpParameterSetId) && ok;
   ok=SnapReq("EA_INPUT","InpParameterSetApproved",BoolText(InpParameterSetApproved)) && ok;
   ok=SnapReq("EA_INPUT","InpParameterApprovalReference",InpParameterApprovalReference) && ok;
   ok=SnapReq("EA_INPUT","InpExpectedNetEdgeModelApproved",BoolText(InpExpectedNetEdgeModelApproved)) && ok;
   ok=SnapReq("EA_INPUT","InpExpectedNetEdgeModelId",InpExpectedNetEdgeModelId) && ok;
   ok=SnapReq("EA_INPUT","InpProtectiveExitModelApproved",BoolText(InpProtectiveExitModelApproved)) && ok;
   ok=SnapReq("EA_INPUT","InpProtectiveExitModelId",InpProtectiveExitModelId) && ok;
   ok=SnapReq("EA_INPUT","InpMinRmsMidMoveTicks",DoubleToString(InpMinRmsMidMoveTicks,6)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxRmsMidMoveTicks",DoubleToString(InpMaxRmsMidMoveTicks,6)) && ok;
   ok=SnapReq("EA_INPUT","InpMaxQuoteAgeMs",IntegerToString(InpMaxQuoteAgeMs)) && ok;
   ok=SnapReq("EA_INPUT","InpTickFlagProfileReviewed",BoolText(InpTickFlagProfileReviewed)) && ok;
   ok=SnapReq("EA_INPUT","InpApprovedSessionWindowConfirmed",BoolText(InpApprovedSessionWindowConfirmed)) && ok;
   ok=SnapReq("EA_INPUT","InpApprovedSessionStartHour",IntegerToString(InpApprovedSessionStartHour)) && ok;
   ok=SnapReq("EA_INPUT","InpApprovedSessionStartMinute",IntegerToString(InpApprovedSessionStartMinute)) && ok;
   ok=SnapReq("EA_INPUT","InpApprovedSessionEndHour",IntegerToString(InpApprovedSessionEndHour)) && ok;
   ok=SnapReq("EA_INPUT","InpApprovedSessionEndMinute",IntegerToString(InpApprovedSessionEndMinute)) && ok;
   ok=SnapReq("EA_INPUT","InpVolatilityRegimeApproved",BoolText(InpVolatilityRegimeApproved)) && ok;
   ok=SnapReq("EA_INPUT","InpCandidateCooldownSeconds",IntegerToString(InpCandidateCooldownSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpOwnerRiskInputsApproved",BoolText(InpOwnerRiskInputsApproved)) && ok;
   ok=SnapReq("EA_INPUT","InpOwnerRiskApprovalReference",InpOwnerRiskApprovalReference) && ok;
   ok=SnapReq("EA_INPUT","InpCostModelApproved",BoolText(InpCostModelApproved)) && ok;
   ok=SnapReq("EA_INPUT","InpCostModelId",InpCostModelId) && ok;
   ok=SnapReq("EA_INPUT","InpIntentMagicNumber",(string)InpIntentMagicNumber) && ok;
   ok=SnapReq("EA_INPUT","InpIntentRequestedVolumeLots",DoubleToString(InpIntentRequestedVolumeLots,8)) && ok;
   ok=SnapReq("EA_INPUT","InpIntentStopLossPrice",DoubleToString(InpIntentStopLossPrice,g_digits+1)) && ok;
   ok=SnapReq("EA_INPUT","InpIntentTakeProfitPrice",DoubleToString(InpIntentTakeProfitPrice,g_digits+1)) && ok;
   ok=SnapReq("EA_INPUT","InpIntentMaxRiskAccountCurrency",DoubleToString(InpIntentMaxRiskAccountCurrency,4)) && ok;
   ok=SnapReq("EA_INPUT","InpIntentMaxSpreadPoints",IntegerToString(InpIntentMaxSpreadPoints)) && ok;
   ok=SnapReq("EA_INPUT","InpIntentMaxQuoteAgeSeconds",IntegerToString(InpIntentMaxQuoteAgeSeconds)) && ok;
   ok=SnapReq("EA_INPUT","InpOutputFolder",InpOutputFolder) && ok;

   if(!ok)
      return(false);
   g_snapshot.Drain(1000);
   g_snapshot.FlushFile();
   return(!g_snapshot.Failed());
  }

// ---------------------------------------------------------------------------
// Initialisation helpers
// ---------------------------------------------------------------------------
bool ValidateNumericInputs(void)
  {
   if(InpLookbackChanges<2 || InpTickBufferCapacity<MathMax(32,InpLookbackChanges+1) || InpTickBufferCapacity>1000000 || InpLookbackChanges>100000 ||
      InpWarmupTicks<InpLookbackChanges+1 || InpWarmupTicks>100000 ||
      InpCopyBatchSize<InpWarmupTicks || InpCopyBatchSize>100000 ||
      InpRangeMaxTicks<InpCopyBatchSize || !Str1RangeBufferLimitAllowed(InpRangeMaxTicks,STR1_RANGE_BUFFER_CAPACITY) ||
      InpRangeMaxTotalTicks<InpRangeMaxTicks || InpRangeMaxTotalTicks>2000000 ||
      !MathIsValidNumber(InpMinDisplacementTicks) || InpMinDisplacementTicks<=0.0 ||
      !MathIsValidNumber(InpMinDirectionalPersistence) || InpMinDirectionalPersistence<0.0 || InpMinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(InpMaxSpreadTicks) || InpMaxSpreadTicks<=0.0 ||
      InpMaxIntertickGapMs<=0 || InpMaxFeatureHorizonMs<0 || InpTimerSeconds<1 ||
      InpSampleLogIntervalSeconds<1 || InpStaleQuoteWarningMs<100 ||
      InpMaxRangeRequestsPerPoll<1 || InpMaxRangeRequestsPerPoll>10000 ||
      InpSyncGraceSeconds<1 || InpWarmupTimeoutSeconds<5 ||
      InpRawQueueCapacity<1000 || InpAuxQueueCapacity<100 ||
      InpMaxLinesPerFlush<100 || InpFileFlushIntervalSeconds<1 ||
      InpHeartbeatSeconds<5 || InpDeinitFlushBudgetMs<100 ||
      InpCandidateCooldownSeconds<1 || InpCandidateCooldownSeconds>3600 ||
      InpMaxQuoteAgeMs<0 ||
      InpApprovedSessionStartHour<0 || InpApprovedSessionStartHour>23 ||
      InpApprovedSessionEndHour<0 || InpApprovedSessionEndHour>23 ||
      InpApprovedSessionStartMinute<0 || InpApprovedSessionStartMinute>59 ||
      InpApprovedSessionEndMinute<0 || InpApprovedSessionEndMinute>59 ||
      !MathIsValidNumber(InpMinRmsMidMoveTicks) || InpMinRmsMidMoveTicks<0.0 ||
      !MathIsValidNumber(InpMaxRmsMidMoveTicks) || InpMaxRmsMidMoveTicks<0.0 ||
      !MathIsValidNumber(InpIntentRequestedVolumeLots) || InpIntentRequestedVolumeLots<0.0 ||
      !MathIsValidNumber(InpIntentStopLossPrice) || InpIntentStopLossPrice<0.0 ||
      !MathIsValidNumber(InpIntentTakeProfitPrice) || InpIntentTakeProfitPrice<0.0 ||
      !MathIsValidNumber(InpIntentMaxRiskAccountCurrency) || InpIntentMaxRiskAccountCurrency<0.0 ||
      InpIntentMaxSpreadPoints<0 || InpIntentMaxQuoteAgeSeconds<0 ||
      InpOutputFolder=="" || StringFind(InpOutputFolder,"..")>=0 || StringFind(InpOutputFolder,":")>=0)
      return(false);
   return(true);
  }

string GenerateRunId(void)
  {
   MathSrand((int)((GetTickCount64() ^ GetMicrosecondCount()) & 0x7FFFFFFF));
   MqlDateTime dt;
   TimeToStruct(TimeLocal(),dt);
   string stamp=StringFormat("%04d%02d%02dT%02d%02d%02d",dt.year,dt.mon,dt.day,dt.hour,dt.min,dt.sec);
   string suffix=StringFormat("%04X%04X",MathRand()%65536,MathRand()%65536);
   return(stamp+"_"+suffix);
  }

string RunFilePath(const string kind)
  {
   string tester=(Str1IsValidTesterId(Str1Trim(InpTesterId)) ? Str1Trim(InpTesterId) : "NOID");
   return(InpOutputFolder+"\\"+g_profile_name+"_"+tester+"_"+g_run_id+"_"+kind+".csv");
  }

// Essential price-unit metadata. Anything missing or non-positive fails closed.
bool ReadSymbolMetadata(void)
  {
   double tick_size=0.0;
   double point=0.0;
   long   digits=0;
   bool ok_tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE,tick_size);
   bool ok_point=SymbolInfoDouble(_Symbol,SYMBOL_POINT,point);
   bool ok_digits=SymbolInfoInteger(_Symbol,SYMBOL_DIGITS,digits);
   g_trade_tick_size=tick_size;
   g_point=point;
   g_digits=(int)digits;
   g_metadata_valid=(ok_tick && ok_point && ok_digits &&
                     MathIsValidNumber(tick_size) && MathIsValidNumber(point) &&
                     tick_size>0.0 && point>0.0 && digits>=0 && digits<=10);
   return(g_metadata_valid);
  }

void CloseAllStreams(void)
  {
   g_events.Close();
   g_raw.Close();
   g_callbacks.Close();
   g_features.Close();
   g_polls.Close();
   g_snapshot.Close();
   g_summary.Close();
  }

bool AcquireLock(void)
  {
   if(g_lock_name=="")
     {
      Print("STR1 INIT FAILED: empty instance-lock name.");
      return(false);
     }

   // Bind the lease to this run so a stale owner cannot release a successor's lock.
   // FNV-1a is used only to derive a terminal-local lease token, not as security.
   ulong token_bits=0xCBF29CE484222325;
   for(int i=0;i<StringLen(g_run_id);i++)
     {
      token_bits^=(ulong)StringGetCharacter(g_run_id,i);
      token_bits*=1099511628211;
     }
   token_bits&=0x001FFFFFFFFFFFFF; // Exact integer range of IEEE-754 double.
   if(token_bits==0) token_bits=1;
   g_lock_token=(double)token_bits;

   // The shared lease is never deleted during normal release. If it vanishes
   // during acquisition, fail closed rather than recreating it: another chart
   // may still be running after an external deletion.
   ResetLastError();
   if(!GlobalVariableTemp(g_lock_name))
     {
      PrintFormat("STR1 INIT FAILED: unable to create instance-lock variable %s (error %d).",
                  g_lock_name,GetLastError());
      return(false);
     }

   ResetLastError();
   if(!GlobalVariableSetOnCondition(g_lock_name,g_lock_token,0.0))
     {
      int error=GetLastError();
      string reason=(error==ERR_GLOBALVARIABLE_NOT_FOUND ?
                     "INSTANCE_LEASE_DISAPPEARED_DURING_ACQUIRE" :
                     "DUPLICATE_INSTANCE_OR_OCCUPIED_LEASE");
      PrintFormat("STR1 INIT FAILED: %s %s (error %d).",reason,g_lock_name,error);
      return(false);
     }

   g_lock_held=true;
   return(true);
  }

void ReleaseLock(void)
  {
   if(g_lock_held)
     {
      // Release only this run's token. Never delete the shared variable:
      // another chart may acquire it immediately after our compare-and-set.
      if(!GlobalVariableSetOnCondition(g_lock_name,0.0,g_lock_token))
         PrintFormat("STR1 WARNING: instance lease token changed before release; refusing to clear successor lease %s.",g_lock_name);
      g_lock_held=false;
      g_lock_token=0.0;
     }
  }

bool AllStreamsClean(void)
  {
   return(g_events.CountersClean() && g_raw.CountersClean() && g_callbacks.CountersClean() &&
          g_features.CountersClean() && g_polls.CountersClean() && g_snapshot.CountersClean());
  }

string ComputeRunStatus(const bool drained)
  {
   if(!g_ids_ready)
      return("NOT_STARTED");
   if(g_run_invalid)
      return("INVALID");
   if(!g_armed_ever)
      return("NEVER_ARMED");
   if(!drained || !AllStreamsClean())
      return("INCOMPLETE_FLUSH");
   if(g_recovery_required || !g_last_poll_clean || g_cursor_prefix_incomplete)
      return("INCOMPLETE_DATA_RECOVERY");
   return("VALID_COMPLETE");
  }

bool WriteSummaryRow(const string stop_reason,const bool drained)
  {
   if(!g_summary.IsOpen())
      return(false);
   bool match=AllStreamsClean();
   ulong overflow=g_raw.Overflow()+g_callbacks.Overflow()+g_features.Overflow()+g_polls.Overflow()+g_events.Overflow()+g_snapshot.Overflow();
   ulong failures=g_raw.WriteFailures()+g_callbacks.WriteFailures()+g_features.WriteFailures()+g_polls.WriteFailures()+g_events.WriteFailures()+g_snapshot.WriteFailures();
   ulong mismatches=g_raw.FieldMismatch()+g_callbacks.FieldMismatch()+g_features.FieldMismatch()+g_polls.FieldMismatch()+g_events.FieldMismatch()+g_snapshot.FieldMismatch();
   CCsvRow row;
   row.AddPrefix(g_id_prefix);
// ROW_BEGIN:summary
   row.AddText(RunStatusName());
   row.AddText(g_invalid_reason,120);
   row.AddB(g_armed_ever);
   row.AddText(stop_reason);
   row.AddU(g_start_set ? GetMicrosecondCount()-g_start_us : 0);
   row.AddL((long)TerminalInfoInteger(TERMINAL_BUILD));
   row.AddU(g_warmup_records);
   row.AddU(g_raw.Accepted());
   row.AddU(g_raw.Written());
   row.AddU(g_callbacks.Accepted());
   row.AddU(g_callbacks.Written());
   row.AddU(g_features.Accepted());
   row.AddU(g_features.Written());
   row.AddU(g_polls.Accepted());
   row.AddU(g_polls.Written());
   row.AddU(g_events.Accepted());
   row.AddU(g_events.Written());
   row.AddU(overflow);
   row.AddU(failures);
   row.AddU(mismatches);
   row.AddL((long)g_raw.Capacity());
   row.AddL((long)g_raw.HighWater());
   row.AddU(g_full_batches);
   row.AddU(g_backlog_events);
   row.AddU(g_backlog_max_ms);
   row.AddU(g_quote_sequence);
   row.AddB(match);
   row.AddB(drained);
   row.AddU(g_bid_flag_without_change);
   row.AddU(g_bid_change_without_flag);
   row.AddU(g_ask_flag_without_change);
   row.AddU(g_ask_change_without_flag);
   row.AddU(g_unknown_flag_rows);
   row.AddU(g_flag_uncomparable_rows);
   row.AddText(DataQualityStatus());
   row.AddU(g_disconnect_events);
   row.AddU(g_reconnect_events);
   row.AddU(DisconnectedDurationNowUs());
   row.AddU(g_symbol_unsync_events);
   row.AddU(g_symbol_sync_restored_events);
   row.AddU(g_history_timeout_count);
   row.AddU(g_recovery_attempts);
   row.AddU(g_recovery_failures);
   row.AddU(g_recovered_records_total);
   row.AddU(g_range_requests_total);
   row.AddU(g_range_splits_total);
   row.AddU(g_range_failures_total);
   row.AddU(g_range_max_depth_seen);
   row.AddU(InpRangeMaxTicks);
   row.AddU(InpRangeMaxTotalTicks);
   row.AddU(InpMaxRangeRequestsPerPoll);
// ROW_END:summary
   if(!g_summary.Enqueue(row.Line()))
      return(false);
   g_summary.Drain(10);
   g_summary.FlushFile();
   return(!g_summary.Failed());
  }

// Idempotent. Called from OnDeinit, and directly when initialisation fails.
// Lifecycle rules:
//   armed, normal end            -> SESSION_STOP (VALID_COMPLETE / INCOMPLETE_FLUSH / INCOMPLETE_DATA_RECOVERY) + summary
//   armed, invalidated           -> RUN_INVALID (already written) + SESSION_STOP with status INVALID + summary INVALID
//   never armed, no fault        -> SESSION_STOP with status NEVER_ARMED + summary NEVER_ARMED
//   never armed, invalid/failed  -> RUN_INVALID only. No SESSION_STOP. Summary row (status INVALID,
//                                   armed_ever=0) only if the summary stream had been opened.
void FinalizeRun(const string stop_reason)
  {
   if(g_finalized)
      return;
   g_finalized=true;
   g_finalizing=true;
   EventKillTimer();
   bool drained=true;
   if(g_ids_ready)
     {
      drained=FlushAllWithin(InpDeinitFlushBudgetMs);
      g_final_status=ComputeRunStatus(drained);
      if(g_final_status=="INCOMPLETE_DATA_RECOVERY")
        {
         string recovery_detail="recovery_state="+g_recovery_state+
                                ";recovery_required="+(g_recovery_required ? "true" : "false")+
                                ";last_poll_clean="+(g_last_poll_clean ? "true" : "false")+
                                ";cursor_prefix_incomplete="+(g_cursor_prefix_incomplete ? "true" : "false")+
                                ";cursor_msc="+(string)g_cursor.TimeMsc()+
                                ";range_to_msc="+(string)g_range_to_msc;
         WriteRunEvent("RECOVERY_INCOMPLETE_AT_STOP",recovery_detail);
        }
      bool emit_stop=(g_armed_ever || !g_run_invalid);
      if(emit_stop)
        {
         string detail=stop_reason+"|status="+g_final_status;
         if(g_run_invalid)
            detail+="|invalid="+g_invalid_reason;
         WriteRunEvent("SESSION_STOP",detail);
        }
      WriteSummaryRow(stop_reason,drained);
     }
   CloseAllStreams();
   ReleaseLock();
   g_state=STR1_STATE_STOPPED;
   Comment("");
   PrintFormat("STR1 FINALIZED run=%s reason=%s status=%s armed=%s raw=%I64u/%I64u callbacks=%I64u/%I64u features=%I64u/%I64u",
               g_run_id,stop_reason,g_final_status,(g_armed_ever ? "yes" : "no"),g_raw.Written(),g_raw.Accepted(),
               g_callbacks.Written(),g_callbacks.Accepted(),g_features.Written(),g_features.Accepted());
  }

int InitFail(const string reason,const int code)
  {
   PrintFormat("STR1 INIT FAILED: %s",reason);
   if(!g_run_invalid)
     {
      g_run_invalid=true;
      g_invalid_reason=reason;
      g_state=STR1_STATE_INVALID;
      if(g_events.IsOpen())
         WriteRunEvent("RUN_INVALID",reason);
     }
   FinalizeRun("INIT_FAILED");
   return(code);
  }

// ---------------------------------------------------------------------------
// Account access allowlist. Keep account IDs out of telemetry and log messages.
// Both the typed account number and the connected MT5 login must match.
// ---------------------------------------------------------------------------
bool Str1AccountLoginAllowlisted(const long login)
  {
   switch(login)
     {
      case 25397846:
      case 25397488:
      case 25397487:
      case 25397446:
      case 25398651:
      case 25399329:
      case 25399270:
         return(true);
     }
   return(false);
  }

// ---------------------------------------------------------------------------
// Event handlers
// ---------------------------------------------------------------------------
int OnInit(void)
  {
   g_start_us=GetMicrosecondCount();
   g_start_set=true;
   g_in_init=true;
   if(!ValidateNumericInputs())
     {
      Print("STR1 INIT FAILED: one or more numeric/path input values are invalid.");
      return(INIT_PARAMETERS_INCORRECT);
     }

   // Passive environment read (no side effects) so every row can carry actual strings.
   g_company=AccountInfoString(ACCOUNT_COMPANY);
   g_server=AccountInfoString(ACCOUNT_SERVER);
   long account_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   long actual_login=AccountInfoInteger(ACCOUNT_LOGIN);
   g_account_mode=Str1AccountModeName(account_mode);

   // Fail closed before creating files or acquiring a terminal lease.
   if(InpAuthorizedAccountNumber<=0 || actual_login!=InpAuthorizedAccountNumber)
     {
      Print("STR1 INIT FAILED: enter the account number for the currently connected MT5 account.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!Str1AccountLoginAllowlisted(actual_login))
     {
      Print("STR1 INIT FAILED: this MT5 account is not on the approved allowlist.");
      return(INIT_FAILED);
     }
   g_profile_name=Str1ProfileName(InpBrokerProfile);
   g_tester_id=(Str1IsValidTesterId(Str1Trim(InpTesterId)) ? Str1Trim(InpTesterId) : "UNSET");
   g_run_id=GenerateRunId();
   string instrument_family=(Str1StartsWithIgnoreCase(_Symbol,STR1_SUPPORTED_SYMBOL_PREFIX_EURUSD) ? STR1_SUPPORTED_SYMBOL_PREFIX_EURUSD : STR1_SUPPORTED_SYMBOL_PREFIX_XAUUSD);
   string instrument_profile_tag=(InpExpectedInstrumentProfileId=="" ? "DATA_ONLY_UNBOUND" : InpExpectedInstrumentProfileId);
   g_profile_id=g_profile_name+"_"+instrument_family+"_STR1_INTEGRATED_DEMO_EA_V0_1_0_"+instrument_profile_tag;
   g_id_prefix=Str1Sanitize(STR1_BUILD_ID)+","+Str1Sanitize(STR1_SCHEMA_VERSION)+","+Str1Sanitize(g_run_id)+","+
               Str1Sanitize(g_tester_id)+","+Str1Sanitize(g_profile_name)+","+Str1Sanitize(g_company)+","+
               Str1Sanitize(g_server)+","+Str1Sanitize(g_account_mode)+","+Str1Sanitize(_Symbol)+","+
               Str1Sanitize(g_profile_id)+","+Str1Sanitize(STR1_CONFIG_ID);

   // Atomically claim one observer lease per symbol per terminal.
   // GlobalVariableCheck()+GlobalVariableTemp() is a check-then-act race when
   // two chart instances initialize concurrently. SetOnCondition serializes
   // the 0 -> 1 acquisition; only one initializer can own the lease.
   g_lock_name="STR1_OBSERVER_LOCK_"+_Symbol;
   if(!AcquireLock())
      return(INIT_FAILED);

   // Collision check across every intended output before any file is created.
   string kinds[7]={"run_events","raw_quotes","ontick_callbacks","feature_samples","symbol_snapshot","run_summary","poll_log"};
   FolderCreate("TickScalper");
   FolderCreate(InpOutputFolder);
   for(int k=0;k<7;k++)
      if(FileIsExist(RunFilePath(kinds[k])))
        {
         PrintFormat("STR1 INIT FAILED: FILE_EXISTS_COLLISION %s. Restart the EA to obtain a new run id.",RunFilePath(kinds[k]));
         ReleaseLock();
         return(INIT_FAILED);
        }

   string error="";
   if(!g_events.Open("run_events",RunFilePath("run_events"),Str1HdrEvents(),InpAuxQueueCapacity,error))
     {
      PrintFormat("STR1 INIT FAILED: run_events open: %s",error);
      ReleaseLock();
      return(INIT_FAILED);
     }
   g_ids_ready=true;
   WriteRunEvent("SESSION_START","init_begin;profile="+g_profile_name+";account_label="+Str1AccountLabelName(InpAccountLabel)+";company_observed="+g_company+";selected_server="+Str1AccountServerName(InpAccountServer));

   string reason="";
   if(!Str1ValidateTesterMetadata(InpTesterId,InpAccountLabel,InpSessionLabel,InpPcTimezoneLabel,InpOsTimeSync,reason))
      return(InitFail(reason,INIT_PARAMETERS_INCORRECT));
   if(!Str1V042ProfileAllowed(InpBrokerProfile))
      return(InitFail("BROKER_PROFILE_UNSELECTED_OR_UNSUPPORTED_V042",INIT_FAILED));
   if(!Str1ValidateAccountLabel(InpAccountLabel,InpBrokerProfile,reason))
      return(InitFail(reason,INIT_PARAMETERS_INCORRECT));
   if(!Str1ValidateBrokerProfile(InpBrokerProfile,account_mode,g_company,g_server,InpAccountServer,_Symbol,reason))
      return(InitFail(reason,INIT_FAILED));
   if(InpBrokerProfile!=STR1_PROFILE_TICKMILL_DEMO || account_mode!=ACCOUNT_TRADE_MODE_DEMO)
      return(InitFail("INTEGRATED_DEMO_EA_REQUIRES_TICKMILL_DEMO_ACCOUNT",INIT_FAILED));
   if(InpExpectedBrokerProfileId!=g_profile_name)
      return(InitFail("EXPECTED_BROKER_PROFILE_ID_MISMATCH",INIT_PARAMETERS_INCORRECT));
   if(InpEvaluateResearchSignals)
     {
      if(InpExpectedSymbol=="" || InpExpectedSymbol!=_Symbol)
         return(InitFail("EXACT_EXPECTED_MARKET_WATCH_SYMBOL_REQUIRED_FOR_RESEARCH",INIT_PARAMETERS_INCORRECT));
      if(!STR1_CandidateTokenValid(InpExpectedInstrumentProfileId))
         return(InitFail("OWNER_ASSIGNED_INSTRUMENT_PROFILE_ID_REQUIRED_FOR_RESEARCH",INIT_PARAMETERS_INCORRECT));
     }
   else
     {
      // Pure observer/data-capture mode may run before research profile IDs are assigned.
      // Supplying a mismatched optional symbol is still rejected.
      if(InpExpectedSymbol!="" && InpExpectedSymbol!=_Symbol)
         return(InitFail("OPTIONAL_EXPECTED_SYMBOL_MISMATCH",INIT_PARAMETERS_INCORRECT));
      if(InpExpectedInstrumentProfileId!="" && !STR1_CandidateTokenValid(InpExpectedInstrumentProfileId))
         return(InitFail("OPTIONAL_INSTRUMENT_PROFILE_ID_INVALID",INIT_PARAMETERS_INCORRECT));
     }
   Print("STR1 E3 DEMO PROFILE VERIFIED: Tickmill-Demo only. Market data and candidate evaluation are read-only; any TradeIntent is held locally and never submitted.");
   if(!ReadSymbolMetadata())
      return(InitFail("INVALID_SYMBOL_METADATA",INIT_FAILED));
   if(!g_tick_buffer.Init(InpTickBufferCapacity))
      return(InitFail("TICK_BUFFER_ALLOC_FAILED",INIT_FAILED));
   g_cursor.Init(InpCopyBatchSize);

   if(!g_raw.Open("raw_quotes",RunFilePath("raw_quotes"),Str1HdrRaw(),InpRawQueueCapacity,error) ||
      !g_callbacks.Open("ontick_callbacks",RunFilePath("ontick_callbacks"),Str1HdrCallbacks(),InpAuxQueueCapacity,error) ||
      !g_features.Open("feature_samples",RunFilePath("feature_samples"),Str1HdrFeatures(),InpAuxQueueCapacity,error) ||
      !g_polls.Open("poll_log",RunFilePath("poll_log"),Str1HdrPolls(),InpAuxQueueCapacity,error) ||
      !g_snapshot.Open("symbol_snapshot",RunFilePath("symbol_snapshot"),Str1HdrSnapshot(),1000,error) ||
      !g_summary.Open("run_summary",RunFilePath("run_summary"),Str1HdrSummary(),10,error))
      return(InitFail("OUTPUT_OPEN_FAILED_"+error,INIT_FAILED));

   g_snapshot_ok=WriteSymbolSnapshot();
   if(!g_snapshot_ok)
      return(InitFail("SYMBOL_SNAPSHOT_WRITE_FAILED",INIT_FAILED));

   g_state=STR1_STATE_WARMING_UP;
   g_latest_decision.quality_candidate=false;
   g_latest_decision.direction=STR1_FLAT;
   g_latest_decision.reason="WARMING_UP";
   g_latest_decision.raw_score=0.0;

   if(!EventSetTimer(InpTimerSeconds))
      return(InitFail("EVENT_SET_TIMER_FAILED_"+IntegerToString(GetLastError()),INIT_FAILED));

   // First priming attempt now; the timer retries until clean or the warm-up timeout expires.
   // g_in_init stays true here so a fault during priming never calls ExpertRemove() from OnInit.
   if(TryPrime())
      TryArm();
   if(g_run_invalid)
      return(InitFail(g_invalid_reason,INIT_FAILED));
   g_in_init=false;

   Print("STR1 INTEGRATED DEMO EA v0.1.0 READY | read-only collection; no order routing; held intents only.");
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   g_in_init=false;
   FinalizeRun(DeinitReasonName(reason));
  }

void OnTick(void)
  {
   ulong entry_us=GetMicrosecondCount();   // first executable statement: handler-entry monotonic time
   if(g_finalized || g_run_invalid)
      return;
   g_callback_seq++;
   MqlTick snap;
   ZeroMemory(snap);
   // SymbolInfoTick() returns the latest known snapshot. It is not a payload attached to
   // this callback, and the callback itself may have been coalesced by the terminal.
   bool snap_ok=SymbolInfoTick(_Symbol,snap);
   bool bidask_valid=false;
   if(snap_ok)
     {
      uint quote_flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
      bidask_valid=((snap.flags & quote_flags)!=0 &&
                    snap.time_msc>0 &&
                    MathIsValidNumber(snap.bid) && MathIsValidNumber(snap.ask) &&
                    snap.bid>0.0 && snap.ask>=snap.bid);
     }
   if(bidask_valid)
     {
      g_live_quote_seen=true;
      g_ontick_seen=true;
      g_last_live_callback_us=entry_us;
     }
   if(g_state==STR1_STATE_ARMED)
      EnqueueCallbackRow(entry_us,snap_ok,snap,bidask_valid);
   else
      g_callbacks_prearm++;
   CollectAvailableTicks();
   EvaluateLatestFeatures();
   UpdateFeedHealth();
  }

void OnTimer(void)
  {
   if(g_finalized)
      return;
   if(!g_run_invalid)
     {
      if(g_state==STR1_STATE_WARMING_UP && g_start_set &&
         (GetMicrosecondCount()-g_start_us)/1000000>(ulong)InpWarmupTimeoutSeconds)
         InvalidateRun("WARMUP_TIMEOUT_NO_CLEAN_SYNC");
      CollectAvailableTicks();
      UpdateFeedHealth();
      WritePeriodicSample();
      HeartbeatIfDue();
     }
   FlushQueues(InpMaxLinesPerFlush);
  }
