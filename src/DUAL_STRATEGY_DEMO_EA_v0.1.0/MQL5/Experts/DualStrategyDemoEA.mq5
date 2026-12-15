//+------------------------------------------------------------------+
//| TickScalper Tick-Driven Dual DEMO EA v1.1.0                      |
//| STR-01 + STR-02 tick scalping; Tickmill DEMO / hedging only      |
//+------------------------------------------------------------------+
#property strict
#property version   "1.110"
#property description "Independent chart-instance Tickmill DEMO EA for STR-01/STR-02; owner-test revision 1.1.0."
// Each chart owns its risk limits, daily PnL, ledger, policy and HALT.
// Broker permissions and actual free margin remain genuinely account-wide.

// This compile-time bypass is intentionally defined only in this private
// DEMO owner-test EA. It does not alter E0, the old observer, or other builds.
#define STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE 1

// The licence module declares advapi32.dll (CryptoAPI) imports for signature
// checks in licensed builds. With the bypass above, no licence function that
// calls a DLL is compiled into any reachable path of this DEMO build.
#include <STR1/Access/STR1_LocalLicense.mqh>
#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <TickScalper/MarketData/TickBuffer.mqh>
#include <TickScalper/MarketData/QuoteCursor.mqh>
#include <TickScalper/Features/FeatureEngine.mqh>
#include <TickScalper/Strategies/TickMomentum.mqh>
#include <TickScalperModules/TSM_Str03.mqh>
#include <TickScalperModules/TSM_Str04.mqh>
#include <TickScalperModules/TSM_Str05.mqh>
#include <TickScalperModules/TSM_Str16.mqh>
#include <TickScalperModules/TSM_SessionClock.mqh>

// ---------------------------------------------------------------------
// OWNER INPUTS PAGE
// MetaTrader 5 shows the trailing "//" comment of each input as its label
// on the Inputs tab (the identifier is shown only when no comment exists),
// and shows "input group" titles as section headers. Every label below is
// therefore written in plain language. Keep this list short: anything an
// ordinary owner does not need to change lives in the INTERNAL section.
// ---------------------------------------------------------------------
// Session presets (amendment A4.1; local times, daylight saving handled per
// zone). "Research sessions" = all five researched windows. "Any time" turns
// session gating off for that strategy (the weekday/news options still apply).
enum ENUM_TS_SESSION_PRESET
  {
   TS_SESS_RESEARCH_WINDOWS=0, // All researched sessions (Tokyo, London open, overlap, New York)
   TS_SESS_TOKYO=1,            // Tokyo 09:00-12:00 Tokyo time
   TS_SESS_LONDON_OPEN=2,      // London open 08:00-11:00 London time
   TS_SESS_LDN_NY_OVERLAP=3,   // London-New York overlap
   TS_SESS_NY_OPEN=4,          // New York open 08:00-11:00 New York time
   TS_SESS_NY_LATE=5,          // New York 11:00-14:00 New York time
   TS_SESS_LONDON_AND_NY=6,    // London open, overlap and New York (no Tokyo)
   TS_SESS_ANY_TIME=7,         // Any time (no session limit)
   TS_SESS_A5_LONDON=8,        // London only: London 08:00 to overlap start
   TS_SESS_A5_NEW_YORK=9,      // New York only: overlap end to New York 17:00
   TS_SESS_A5_ALL=10           // London, overlap and New York (08:00 London to 17:00 New York)
  };

// STR-16 band source and bar timeframe (research grid STR16_ENV / STR16_MA).
enum ENUM_TS_STR16_BANDS
  {
   TS_STR16_LWMA=0,            // LWMA(3) of bar low/high (owner set file)
   TS_STR16_ENVELOPE=1         // Envelope: SMA(5) of bar high/low +-0.02 %
  };
enum ENUM_TS_STR16_TIMEFRAME
  {
   TS_STR16_M1=1,              // 1-minute bars
   TS_STR16_M5=5               // 5-minute bars
  };

enum ENUM_TS_MAINTENANCE_ACTION
  {
   TS_MAINT_NONE=0,                 // None - normal operation
   TS_MAINT_APPLY_SETTINGS=1,       // Apply changed protection settings (chart must be flat)
   TS_MAINT_RESET_EQUITY=2,         // Reset starting equity to current equity (chart must be flat)
   TS_MAINT_CLEAR_HALT=3,           // Clear this chart's emergency stop (after review)
   TS_MAINT_RECONCILE_UNCONFIRMED=4,// Reconcile an unconfirmed order (after history review)
   TS_MAINT_LEGACY_RECONCILE=5,     // Old v0.1.x upgrade: reconcile old orders for this symbol
   TS_MAINT_LEGACY_CLEAR_HALT=6,    // Old v0.1.x upgrade: clear old account-wide stop
   TS_MAINT_LEGACY_AUDIT=7          // Old v0.1.x upgrade: inspect old state without changing it
  };

input group "1. Basic operation (Tickmill DEMO only)"
input bool   InpAllowNewTrades=false;        // Allow NEW trades on this chart (existing trades are always managed)
input double InpMaxLotSize=0.0;              // Largest lot per trade (0 = broker maximum); the lot is sized to the risk %

input group "2. Account protection (this chart only)"
input double InpDailyLossLimitPercent=5.0;   // Daily loss limit, % of this chart's starting equity
input double InpRiskPerTradePercent=2.0;     // Default risk per trade; editable, lot is sized to this %
input double InpMaxOverallLossPercent=20.0;  // Lifetime loss limit for this chart; closes its trades then HALTs
input double InpMaxMarginPercent=30.0;       // Maximum margin this chart may use, % of starting equity
input bool   InpCostsChecked=false;          // I have checked this symbol's commission and fees
input double InpCostAllowancePerLot=6.0;     // Commission + fees per 1.00 lot, round turn (Tickmill Raw: 6 USD)

input group "3. Trading limits"
input double InpMaxSpreadTicks=12.0;         // Skip new trades when spread is wider than (price ticks)
input int    InpMaxHoldSeconds=60;           // Close any trade after this many seconds (a strategy may close sooner)

input group "4. Strategy selection (each strategy is independent; none has passed research yet)"
input bool   InpUseSTR1=false;               // STR-01 tick momentum
input bool   InpUseSTR2=false;               // STR-02 pullback then continuation
input bool   InpUseSTR03=false;              // STR-03 quiet-market breakout
input bool   InpUseSTR04=false;              // STR-04 measured pullback continuation
input bool   InpUseSTR05=false;              // STR-05 shock fade
input bool   InpUseSTR16=false;              // STR-16 band breakout with stop orders (pending orders)

input group "5. Strategy-specific settings"
input double InpStopLossTicks=0.0;           // STR-01/STR-02 stop-loss in price ticks (0 = automatic for symbol)
input double InpTrailStartTicks=12.0;        // STR-01/STR-02 start trailing after this profit (price ticks)
input double InpTrailDistanceTicks=8.0;      // STR-01/STR-02 trailing distance behind price (price ticks)
input bool   InpExitOnReversal=true;         // STR-01/STR-02 exit early when price reverses sharply
input ENUM_TS_STR16_BANDS     InpSTR16Bands=TS_STR16_LWMA;   // STR-16 bands
input ENUM_TS_STR16_TIMEFRAME InpSTR16Timeframe=TS_STR16_M1; // STR-16 bar timeframe

input group "6. Trading sessions (new trades only; open trades are always managed)"
input ENUM_TS_SESSION_PRESET InpSessionsSTR1=TS_SESS_RESEARCH_WINDOWS;  // STR-01 may open trades during
input ENUM_TS_SESSION_PRESET InpSessionsSTR2=TS_SESS_RESEARCH_WINDOWS;  // STR-02 may open trades during
input ENUM_TS_SESSION_PRESET InpSessionsSTR03=TS_SESS_RESEARCH_WINDOWS; // STR-03 may open trades during
input ENUM_TS_SESSION_PRESET InpSessionsSTR04=TS_SESS_RESEARCH_WINDOWS; // STR-04 may open trades during
input ENUM_TS_SESSION_PRESET InpSessionsSTR05=TS_SESS_RESEARCH_WINDOWS; // STR-05 may open trades during
input ENUM_TS_SESSION_PRESET InpSessionsSTR16=TS_SESS_RESEARCH_WINDOWS; // STR-16 may place orders during
input bool   InpTuesdayToThursdayOnly=true;  // Open trades on Tuesday-Thursday only (the researched days)
input bool   InpAvoidUSNewsTimes=true;       // No new trades 10 min either side of 08:30 and 10:00 New York (and FOMC 14:00)

input group "7. Chart identity and one-time maintenance"
input string InpChartId="AUTO";              // Chart ID (AUTO = one EA per symbol; name extra charts uniquely)
input ENUM_TS_MAINTENANCE_ACTION InpMaintenanceAction=TS_MAINT_NONE; // One-time maintenance action (leave at None)

// ---------------------------------------------------------------------
// INTERNAL CONFIGURATION (not shown on the Inputs page)
// These values are part of the reviewed strategy/execution design. They
// are deliberately not owner settings; change them only in a reviewed
// developer build. Values are unchanged from the previous input defaults.
// ---------------------------------------------------------------------
// Derived per-chart limits. Each strategy owns at most one position per
// chart, so a chart can hold at most two positions; open-risk limits are
// derived from the per-trade limit instead of being separately configured.
const int    CfgMaxOpenPositions=2;
const double CfgPerStrategyRiskMultiple=1.0; // x per-trade risk
const double CfgTotalRiskMultiple=2.0;       // x per-trade risk (both strategies)
// Execution and tick feed.
const int    CfgMaxEntryQuoteAgeMs=500;
const int    CfgMaxEntryDeviationPoints=5;  // Post-fill adverse slippage tolerance (Market Execution).
const int    CfgOrderIntentLifetimeSeconds=2;
const int    CfgPositionConfirmationTimeoutSeconds=3;
const int    CfgCloseConfirmationTimeoutSeconds=15;
const int    CfgManagementTimerIntervalMilliseconds=100;
const int    CfgTickBufferCapacity=2048;
const int    CfgCursorGroupLimit=10000;
const int    CfgUnconfirmedSubmissionGraceSeconds=60;
const int    CfgMaxTickCopyCapacity=100000;
const int    CfgStatusPnlRefreshSeconds=5;
const string CfgRunId="OWNER_DEMO_TEST_04";
// STR1 tick impulse.
const int    CfgSTR01LookbackChanges=12;
const double CfgSTR01MinDisplacementTicks=4.0;
const double CfgSTR01MinDirectionalPersistence=0.72;
const double CfgSTR01MinVelocityTicksPerSecond=4.0;
const long   CfgSTR01MaxIntertickGapMs=500;
const long   CfgSTR01MaxFeatureHorizonMs=3000;
const int    CfgSTR01CooldownMilliseconds=750;
// STR2 pullback continuation.
const int    CfgSTR02LookbackChanges=12;
const double CfgSTR02MinImpulseTicks=6.0;
const double CfgSTR02MinDirectionalPersistence=0.70;
const double CfgSTR02MinVelocityTicksPerSecond=3.0;
const long   CfgSTR02MaxIntertickGapMs=500;
const long   CfgSTR02MaxFeatureHorizonMs=3000;
const double CfgSTR02MinPullbackTicks=2.0;
const double CfgSTR02MaxPullbackTicks=8.0;
const double CfgSTR02ResumeTicks=2.0;
const int    CfgSTR02SetupMaxAgeMilliseconds=3000;
const int    CfgSTR02CooldownMilliseconds=1000;
// Registry modules STR-03/04/05 (D13). Parameters are the A4 DEV-selected
// configuration of each strategy (research/hft_study/RESULTS_SESSIONS.md);
// the module logic is verified equal to the research code by
// research/tests/test_mql5_equivalence.py. Thresholds are in price ticks
// (XAUUSD STR-04 thresholds scale x10 as in research).
const int    CfgModuleCooldownMilliseconds=750;
const double CfgModuleSpreadCapTicksEURUSD=12.0; // research spread cap (A1); the visible cap also applies
const double CfgModuleSpreadCapTicksXAUUSD=60.0;
const long   CfgSTR03WindowMs=30000;
const double CfgSTR03CompressionSigma=4.0;
const double CfgSTR03BreakoutSigma=0.5;
const double CfgSTR03TargetSigma=2.0;
const double CfgSTR03StopSigma=1.0;
const int    CfgSTR03HoldSeconds=10;
const int    CfgSTR04LookbackQuotes=12;
const double CfgSTR04MinImpulseTicks=4.0;
const double CfgSTR04PullbackMinFraction=0.2;
const double CfgSTR04PullbackMaxFraction=0.5;
const bool   CfgSTR04SigmaExits=false;           // false: fixed 10-tick stop + trailing 12/8 (x10 XAUUSD), 60 s
const long   CfgSTR05WindowMs=1000;
const double CfgSTR05ShockSigma=4.0;
const double CfgSTR05TargetFraction=0.5;
const int    CfgSTR05HoldSeconds=10;
// STR-16 (D14). Distances in trade ticks (both symbols, as research).
// Owner set-file values (grid STR16_MA): filter 15, stop 5, order offset 2,
// trailing distance 2, spread gate off, HARD mode (10 s order expiry,
// spread cap cancel, 60 s hold). Envelope option: SMA 5, 0.02 %.
const int    CfgSTR16LwmaPeriod=3;
const int    CfgSTR16EnvelopePeriod=5;
const double CfgSTR16EnvelopeDeviationPercent=0.02;
const double CfgSTR16RangeFilterTicks=15.0;
const double CfgSTR16StopTicks=5.0;
const double CfgSTR16OrderOffsetTicks=2.0;
const double CfgSTR16TrailDistanceTicks=2.0;
const double CfgSTR16SpreadGateTicks=-1.0;          // <=0: off
const bool   CfgSTR16HardMode=true;
const long   CfgSTR16OrderExpiryMs=10000;           // EA cancels a resting order after this (HARD mode)
const int    CfgSTR16BackstopExpirySeconds=120;     // server-side expiry backstop if the EA stops
const int    CfgSTR16HoldSeconds=60;                // HARD mode hold (REF research mode: 1800 s)
const ulong  CfgSTR16CancelRetryMs=250;
const ulong  CfgSTR16OutcomeProofTimeoutMs=15000;   // unproven order outcome -> HALT
// Session clock (A4.9): broker-to-UTC offset must be a whole number of
// half-hours; after any change new entries wait this long for it to settle.
const int    CfgBrokerOffsetSettleSeconds=300;
// Trailing and reversal exit details.
const double CfgTrailingStepTicks=2.0;
const int    CfgTrailingMinModifyIntervalMs=100;
const int    CfgReversalExitLookbackChanges=6;
const double CfgReversalExitMinAdverseDisplacementTicks=4.0;
const double CfgReversalExitMinDirectionalPersistence=0.65;
const double CfgReversalExitMinAdverseVelocityTicksPerSecond=2.0;
const double CfgReversalExitMaxSpreadTicks=20.0;
const long   CfgReversalExitMaxIntertickGapMs=500;
const long   CfgReversalExitMaxFeatureHorizonMs=2000;
const int    CfgReversalExitRetryIntervalMs=250;

struct SStrategySignal
  {
   bool     active;
   int      direction;
   datetime signal_time;
   long     source_tick_time_msc;
   ulong    source_quote_sequence;
   ulong    tick_callback_us;      // Local monotonic time the source tick batch was received.
   ulong    signal_local_us;       // Local monotonic time the signal was raised.
   string   reason;
   double   sl_ticks;              // Registry modules: stop distance from entry (0 = chart default stop).
   double   tp_ticks;              // Registry modules: target distance from entry (0 = no TP).
  };

struct SPendingTradeConfirmation
  {
   bool               active;
   string             strategy_id;
   ulong              magic_number;
   int                direction;
   double             stop_loss;
   double             take_profit;
   ulong              started_ms;
   ulong              last_poll_ms;
   ulong              tick_callback_us;
   ulong              signal_local_us;
   ulong              submit_start_us;
   ulong              send_end_us;
   ulong              order_check_call_us;
   ulong              order_send_call_us;
   double             request_price;
   double             fill_price;
   double             spread_ticks;
   STR1_TradeIntent   intent;
   STR1_RiskPolicy    policy;
   STR1_RiskDecision  decision;
  };

// Strategy registry slot (D10/D11). Every registered strategy beyond STR1/STR2
// owns one of these: its own magic, signal, fill confirmation, cooldown,
// trailing and reversal state, and statistics. All slots share this chart's
// single risk budget and 2-position ceiling through the governor.
struct SStrategySlot
  {
   string             id;
   string             title;
   ulong              magic;
   bool               enabled;            // Gates NEW entries only; open positions are always managed.
   int                cooldown_ms;
   int                max_hold_seconds;
   double             trail_start_ticks;  // <0 or distance<=0: no trailing (server SL/TP only).
   double             trail_distance_ticks;
   bool               trail_always;       // trail from entry (may tighten below break-even; never widens)
   SStrategySignal    signal;
   SPendingTradeConfirmation pending;
   ulong              last_entry_local_ms;
   ulong              last_trail_attempt_ms;
   ulong              last_reservation_check_ms;
   string             last_manager_error;
   string             trailing_error;
   bool               reversal_latched;   // Registry modules do not use the tick-reversal exit.
   string             reversal_reason;
   long               signals_raised;
  };

SStrategySlot g_slots[];

// Registry module engines (one instance per chart; every quote is replayed in
// order into the shared day history, then into each module).
CTsmHistory g_tsm_history;
CTsmStr03   g_tsm_str03;
CTsmStr04   g_tsm_str04;
CTsmStr05   g_tsm_str05;
CTsmStr16   g_tsm_str16;

// STR-16 resting stop order (D14). At most one per chart. The governor
// reservation (SUBMITTED) carries its risk, margin and position count while
// it rests. `orphan` = adopted after restart/unknown outcome: no in-memory
// decision, so it is only cancelled and released from broker history.
struct SStr16Order
  {
   bool              active;
   bool              orphan;
   ulong             ticket;
   ulong             magic;
   int               direction;
   double            price;
   double            stop;
   long              placed_quote_msc;
   ulong             placed_local_ms;
   long              placed_day;
   ulong             last_modify_ms;
   bool              cancel_requested;
   string            cancel_reason;
   ulong             last_cancel_ms;
   ulong             gone_since_ms;
   bool              partial_handled;
   int               modifications;
   string            intent_id;
   STR1_TradeIntent  intent;
   STR1_RiskPolicy   policy;
   STR1_RiskDecision decision;
   ulong             tick_callback_us;
   ulong             signal_local_us;
   ulong             submit_start_us;
   double            spread_ticks;
  };
SStr16Order g_str16;
ulong       g_str16_last_orphan_scan_ms=0;
ulong       g_str16_last_daily_check_ms=0;
bool        g_str16_daily_blocked=false;
long        g_tsm_day=-1;
long        g_tsm_last_ordinal=-1;

// Session clock state (A4.9).
long        g_broker_offset_seconds=0;
bool        g_broker_offset_valid=false;
datetime    g_broker_offset_changed_at=0;
string      g_broker_clock_error="Broker clock not checked yet.";

CSTR1AccountRiskGovernor g_governor;
CSTR1AccountRiskGovernor g_legacy_governor;
CSTR1ExecutionAdapter    g_adapter;
STR1_RiskPolicy          g_policy;
datetime                 g_overall_loss_baseline_time=0;
ulong                    g_last_overall_loss_check_ms=0;
double                   g_overall_loss_net_pnl=0.0;
bool                     g_overall_loss_check_ready=false;
bool                     g_overall_loss_limit_triggered=false;
string                   g_overall_loss_check_error="";
CTickBuffer              g_tick_buffer;
CQuoteCursor             g_tick_cursor;
CFeatureEngine           g_feature_engine;
CTickMomentumStrategy    g_str01_engine;
SFeatureSnapshot         g_str01_features;
SFeatureSnapshot         g_str02_features;
bool                     g_str01_reversal_exit_latched=false;
bool                     g_str02_reversal_exit_latched=false;
string                   g_str01_reversal_exit_reason="";
string                   g_str02_reversal_exit_reason="";
SSTR1Decision            g_str01_core_decision;
SStrategySignal          g_str01_signal;
SStrategySignal          g_str02_signal;
SPendingTradeConfirmation g_str01_pending_confirmation;
SPendingTradeConfirmation g_str02_pending_confirmation;

MqlTick g_tick_copy[];
MqlTick g_latest_tick;
MqlTick g_live_snapshot;
int g_tick_batch_start=0;
int g_tick_batch_count=0;
bool g_tick_feed_fault_latched=false;
string g_tick_feed_error="";
ulong g_last_tick_callback_us=0;
ulong g_last_str01_entry_local_ms=0;
ulong g_last_str02_entry_local_ms=0;
ulong g_last_str01_trail_attempt_ms=0;
ulong g_last_str02_trail_attempt_ms=0;
int g_str02_setup_direction=0;
bool g_str02_pullback_seen=false;
double g_str02_impulse_extreme=0.0;
double g_str02_pullback_extreme=0.0;
long g_str02_setup_started_msc=0;

string g_company="";
string g_server="";
string g_currency="";
string g_instance_id="";
string g_instance_lease_path="";
int    g_instance_lease_handle=INVALID_HANDLE;
ulong  g_instance_hash=0;
ulong  g_str01_magic_number=0;
ulong  g_str02_magic_number=0;
double g_trade_tick_size=0.0;
double g_initial_stop_ticks=0.0;
ulong  g_quote_sequence=0;
ulong  g_intent_sequence=0;
datetime g_last_str01_entry=0;
datetime g_last_str02_entry=0;
datetime g_last_policy_refresh_time=0;
bool g_instance_policy_ready=false;
bool g_initialised=false;
ulong g_last_str01_reservation_check_ms=0;
ulong g_last_str02_reservation_check_ms=0;
string g_str01_last_manager_error="";
string g_str02_last_manager_error="";
string g_str01_trailing_error="";
string g_str02_trailing_error="";
string g_last_trading_status="";
string g_policy_update_message="";
bool   g_policy_update_required=false;
string g_maintenance_action_message="";
string g_status_throttle_key="";
ulong  g_status_throttle_last_ms=0;

void SetTradingStatus(const string reason)
  {
   g_status_throttle_key="";
   g_status_throttle_last_ms=0;
   if(reason!=g_last_trading_status)
     {
      g_last_trading_status=reason;
      if(reason!="")
         PrintFormat("TRADING STATUS: %s",reason);
      else
         Print("TRADING STATUS: entry prerequisites are clear.");
     }
   UpdateStatusPanel();
  }

void SetTradingStatusThrottled(const string key,const string reason,
                               const uint interval_ms=30000)
  {
   ulong now_ms=GetTickCount64();
   bool log_now=(key!=g_status_throttle_key ||
                 g_status_throttle_last_ms==0 ||
                 now_ms<g_status_throttle_last_ms ||
                 now_ms-g_status_throttle_last_ms>=interval_ms);
   g_last_trading_status=reason;
   if(log_now)
     {
      PrintFormat("TRADING STATUS: %s",reason);
      g_status_throttle_key=key;
      g_status_throttle_last_ms=now_ms;
     }
   UpdateStatusPanel();
  }

bool TradingPermissionsReady(string &reason)
  {
   reason="";
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      reason="MT5 is disconnected from the broker.";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      reason="MT5 global Algo Trading button is OFF. Turn it ON.";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      reason="This chart's EA setting 'Allow Algo Trading' is OFF. Enable it in the EA properties.";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      reason="The broker/account currently does not allow trading.";
   return(reason=="");
  }

ulong TickScalperIdentityHash(const string value)
  {
   ulong hash=1469598103934665603;
   for(int i=0;i<StringLen(value);i++)
     {
      hash^=(ulong)StringGetCharacter(value,i);
      hash*=1099511628211;
     }
   return(hash);
  }

bool IsValidChartInstanceToken(const string value)
  {
   int length=StringLen(value);
   if(value=="AUTO") return true;
   if(length<3 || length>48) return false;
   for(int i=0;i<length;i++)
     {
      ushort ch=StringGetCharacter(value,i);
      bool allowed=((ch>='A' && ch<='Z') ||
                    (ch>='a' && ch<='z') ||
                    (ch>='0' && ch<='9') ||
                    ch=='_' || ch=='-' || ch=='.');
      if(!allowed) return false;
     }
   return true;
  }

string SanitiseIdentityToken(const string value)
  {
   string out="";
   int length=MathMin(StringLen(value),40);
   for(int i=0;i<length;i++)
     {
      ushort ch=StringGetCharacter(value,i);
      bool allowed=((ch>='A' && ch<='Z') || (ch>='a' && ch<='z') ||
                    (ch>='0' && ch<='9') || ch=='_' || ch=='-' || ch=='.');
      out+=(allowed ? ShortToString(ch) : "_");
     }
   return(out);
  }

bool ResolveChartInstanceIdentity(string &reason)
  {
   reason="";
   if(!IsValidChartInstanceToken(InpChartId))
     {
      reason="CHART_INSTANCE_ID_MUST_BE_AUTO_OR_3_TO_48_SAFE_CHARACTERS";
      return false;
     }
   // AUTO is derived from the symbol, not from ChartID(): a chart ID changes
   // when a chart is closed and reopened, which would silently create a new
   // instance with a fresh daily-loss count and orphan the old positions'
   // trailing/time-exit management. One AUTO instance per symbol is stable
   // across EA, chart and terminal restarts. A second chart on the same
   // symbol must use its own explicit Chart ID; the lease rejects duplicates.
   g_instance_id=(InpChartId=="AUTO" ?
                  "AUTO_"+SanitiseIdentityToken(_Symbol) : InpChartId);
   string account_identity=AccountInfoString(ACCOUNT_COMPANY)+"|"+
                           AccountInfoString(ACCOUNT_SERVER)+"|"+
                           (string)AccountInfoInteger(ACCOUNT_LOGIN)+"|"+
                           AccountInfoString(ACCOUNT_CURRENCY);
   string account_key=(string)TickScalperIdentityHash(account_identity);
   g_instance_hash=TickScalperIdentityHash(account_key+"|"+g_instance_id);
   // Keep magic values within signed 64-bit range because MT5 exposes
   // POSITION_MAGIC / ORDER_MAGIC through long-valued integer properties.
   // The 52-bit hash leaves ample collision resistance for chart instances.
   ulong magic_suffix=(g_instance_hash & 0x000FFFFFFFFFFFFF)*2;
   g_str01_magic_number=860000000000+magic_suffix+1;
   g_str02_magic_number=860000000000+magic_suffix+2;
   if(g_instance_hash==0 || g_str01_magic_number==g_str02_magic_number ||
      g_str01_magic_number==0 || g_str02_magic_number==0)
     {
      reason="CHART_INSTANCE_MAGIC_NUMBER_DERIVATION_FAILED";
      return false;
     }
   if(!RegisterStrategySlots(magic_suffix,reason))
      return false;
   g_instance_lease_path="TickScalper\\ChartInstances\\"+
                         (string)g_instance_hash+".lease";
   return true;
  }

bool AcquireChartInstanceLease(string &reason)
  {
   reason="";
   if(g_instance_lease_handle!=INVALID_HANDLE)
     {
      reason="CHART_INSTANCE_LEASE_ALREADY_HELD_BY_THIS_EXPERT";
      return false;
     }
   // Create the per-chart storage folders before opening the lease or
   // governor files. A fresh MT5 install may not have either directory yet.
   FolderCreate("TickScalper",FILE_COMMON);
   FolderCreate("TickScalper\\ChartInstances",FILE_COMMON);
   ResetLastError();
   // FILE_COMMON plus the default exclusive open semantics prevents the same
   // explicit instance ID being attached twice, including from another MT5
   // terminal installation on this Windows host.
   g_instance_lease_handle=FileOpen(g_instance_lease_path,
                                     FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(g_instance_lease_handle==INVALID_HANDLE)
     {
      int error=GetLastError();
      reason="CHART_ID_ALREADY_IN_USE_OR_LEASE_UNAVAILABLE chart_id="+g_instance_id+
             " error="+(string)error+". Another chart on this computer is already running with this Chart ID."+
             " Give this chart its own unique Chart ID (for example "+SanitiseIdentityToken(_Symbol)+"_2).";
      return false;
     }
   FileSeek(g_instance_lease_handle,0,SEEK_SET);
   uint written=FileWriteString(g_instance_lease_handle,
                                "TICKSCALPER_INSTANCE|"+g_instance_id+"|"+
                                (string)ChartID()+"|"+(string)TimeTradeServer()+"\r\n");
   FileFlush(g_instance_lease_handle);
   if(written==0)
     {
      int error=GetLastError();
      FileClose(g_instance_lease_handle);
      g_instance_lease_handle=INVALID_HANDLE;
      reason="CHART_INSTANCE_LEASE_WRITE_FAILED error="+(string)error;
      return false;
     }
   PrintFormat("CHART INSTANCE IDENTITY: instance=%s STR01_magic=%I64u STR02_magic=%I64u lease=HELD",
               g_instance_id,g_str01_magic_number,g_str02_magic_number);
   return true;
  }

void ReleaseChartInstanceLease(void)
  {
   if(g_instance_lease_handle!=INVALID_HANDLE)
     {
      FileClose(g_instance_lease_handle);
      g_instance_lease_handle=INVALID_HANDLE;
     }
  }

int CountTickScalperPositions(void)
  {
   int count=0;
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0)
         continue;
      string symbol=PositionGetString(POSITION_SYMBOL);
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(symbol==_Symbol &&
         IsChartStrategyMagic(magic))
         count++;
     }
   return(count);
  }

double g_status_daily_net=0.0;
bool   g_status_daily_net_valid=false;
bool   g_status_halt_active=false;
datetime g_status_last_refresh=0;

void RefreshStatusRiskView(const bool force=false)
  {
   datetime now=TimeTradeServer();
   if(!force && g_status_last_refresh>0 && now>=g_status_last_refresh &&
      now-g_status_last_refresh<CfgStatusPnlRefreshSeconds)
      return;
   g_status_last_refresh=now;
   if(!g_governor.IsInitialized())
     {
      g_status_daily_net_valid=false;
      return;
     }
   string reason="";
   g_status_daily_net_valid=g_governor.GetDailyNetPnl(g_policy,g_status_daily_net,reason);
   g_status_halt_active=g_governor.IsHaltActive();
  }

bool CheckOverallLossLimit(void)
  {
   if(!g_initialised || !g_instance_policy_ready)
     {
      g_overall_loss_check_ready=false;
      return(false);
     }
   ulong now_ms=GetTickCount64();
   if(g_last_overall_loss_check_ms>0 && now_ms>=g_last_overall_loss_check_ms &&
      now_ms-g_last_overall_loss_check_ms<1000)
      return(g_overall_loss_limit_triggered);
   g_last_overall_loss_check_ms=now_ms;

   double net_pnl=0.0;
   string reason="";
   if(!g_governor.CheckOverallLossStop(g_policy,net_pnl,reason))
     {
      if(StringFind(reason,"OVERALL_LOSS_LIMIT_REACHED")==0)
        {
         bool first_trigger=!g_overall_loss_limit_triggered;
         g_overall_loss_limit_triggered=true;
         g_overall_loss_check_ready=true;
         g_overall_loss_net_pnl=net_pnl;
         g_str01_reversal_exit_latched=true;
         g_str01_reversal_exit_reason="OVERALL_LOSS_LIMIT_REACHED";
         g_str02_reversal_exit_latched=true;
         g_str02_reversal_exit_reason="OVERALL_LOSS_LIMIT_REACHED";
         for(int k=0;k<ArraySize(g_slots);k++)
           {
            g_slots[k].reversal_latched=true;
            g_slots[k].reversal_reason="OVERALL_LOSS_LIMIT_REACHED";
           }
         SetTradingStatus("OVERALL LOSS LIMIT REACHED. This chart's open trades are being closed, pending orders cancelled and new entries permanently halted until manual review.");
         if(first_trigger)
            PrintFormat("CHART OVERALL LOSS LIMIT REACHED: instance=%s net_pnl=%.2f %s limit=%.2f %s. Closing this chart's owned positions and cancelling its pending orders; HALT remains until manual review.",
                        g_instance_id,net_pnl,g_currency,g_policy.max_overall_loss_currency,g_currency);
         return(true);
        }
      g_overall_loss_check_ready=false;
      g_overall_loss_check_error=reason;
      SetTradingStatusThrottled("OVERALL_LOSS_CHECK_FAILED",
                                "This chart's lifetime loss could not be verified ("+reason+"). New entries are blocked; existing trade protection remains active.",
                                5000);
      return(false);
     }

   g_overall_loss_check_ready=true;
   g_overall_loss_check_error="";
   g_overall_loss_net_pnl=net_pnl;
   return(g_overall_loss_limit_triggered);
  }

bool DailyLossLimitReachedForStatus(void)
  {
   return(g_status_daily_net_valid && g_policy.max_daily_loss_currency>0.0 &&
          g_status_daily_net<=-g_policy.max_daily_loss_currency);
  }

void UpdateStatusPanel(void)
  {
   string panel="TICKSCALPER - TICKMILL DEMO ONLY\n";
   panel+="Account: "+(string)AccountInfoInteger(ACCOUNT_LOGIN)+" | "+g_server+" | "+g_currency+
          " | "+(AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING ? "HEDGING" : "NOT HEDGING (blocked)")+"\n";
   panel+="Chart ID: "+g_instance_id+" | "+_Symbol+" ("+EnumToString(_Period)+")\n";
   panel+="New trades on this chart: "+(InpAllowNewTrades ? "ON" : "OFF");
   panel+=" | STR1: "+(InpUseSTR1 ? "ON" : "OFF");
   panel+=" | STR2: "+(InpUseSTR2 ? "ON" : "OFF");
   for(int k=0;k<ArraySize(g_slots);k++)
      panel+=" | "+g_slots[k].id+": "+(g_slots[k].enabled ? "ON" : "OFF");
   panel+="\n";
   if(g_broker_offset_valid)
     {
      long utc_ms=TimeTradeServer()*1000-g_broker_offset_seconds*1000;
      panel+="Sessions: broker clock UTC"+DoubleToString(g_broker_offset_seconds/3600.0,1)+
             " | now: "+SessionMaskText(TSM_ActiveSessions(utc_ms))+
             " | Tue-Thu only: "+(InpTuesdayToThursdayOnly ? "YES" : "NO")+
             " | US news pause: "+(InpAvoidUSNewsTimes ? "YES" : "NO")+"\n";
     }
   else
      panel+="Sessions: BLOCKED - "+g_broker_clock_error+"\n";
   panel+="MT5 Algo Trading: "+(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ? "ON" : "OFF");
   panel+=" | EA may trade: "+(MQLInfoInteger(MQL_TRADE_ALLOWED) ? "YES" : "NO");
   panel+=" | Broker allows trading: "+(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ? "YES" : "NO")+"\n";
   panel+="Starting equity for this chart: "+DoubleToString(g_policy.reference_equity,2)+" "+g_currency+"\n";
   panel+="Lot: sized to risk (max "+DoubleToString(g_policy.max_order_volume_lots,2)+")";
   panel+=" | Risk per trade: "+DoubleToString(InpRiskPerTradePercent,2)+"% ("+
          DoubleToString(g_policy.max_trade_risk_currency,2)+" "+g_currency+")\n";
   panel+="Overall loss limit: "+DoubleToString(InpMaxOverallLossPercent,2)+"% ("+
          DoubleToString(g_policy.max_overall_loss_currency,2)+" "+g_currency+")";
   panel+=" | This chart net since start: "+DoubleToString(g_overall_loss_net_pnl,2)+" "+g_currency+"\n";
   panel+="Daily loss limit: "+DoubleToString(InpDailyLossLimitPercent,2)+"% ("+
          DoubleToString(g_policy.max_daily_loss_currency,2)+" "+g_currency+")";
   if(g_status_daily_net_valid)
      panel+=" | Today on this chart: "+DoubleToString(g_status_daily_net,2)+" "+g_currency+
             (DailyLossLimitReachedForStatus() ? " - LIMIT REACHED, no new trades until the next broker day" : "");
   else
      panel+=" | Today on this chart: not available yet";
   panel+="\n";
   panel+="Max margin: "+DoubleToString(InpMaxMarginPercent,1)+"% | Max spread: "+
          DoubleToString(InpMaxSpreadTicks,1)+" ticks | Max hold: "+(string)InpMaxHoldSeconds+" s\n";
   panel+="Stop-loss: "+DoubleToString(g_initial_stop_ticks,1)+" ticks ("+
          (InpStopLossTicks>0.0 ? "manual" : "automatic")+")";
   panel+=" | Trail start/distance: "+DoubleToString(InpTrailStartTicks,1)+"/"+
          DoubleToString(InpTrailDistanceTicks,1)+" ticks";
   panel+=" | Reversal exit: "+(InpExitOnReversal ? "ON" : "OFF")+" | Take-profit: none\n";
   panel+="Costs checked: "+(InpCostsChecked ? "YES" : "NO")+" | Cost allowance: "+
          DoubleToString(InpCostAllowancePerLot,2)+" "+g_currency+"/lot\n";
   panel+="STR1: "+(g_str01_signal.active ? "SIGNAL" : g_str01_signal.reason);
   panel+=" | waiting for fill: "+(g_str01_pending_confirmation.active ? "YES" : "NO")+"\n";
   panel+="STR2: "+(g_str02_signal.active ? "SIGNAL" : g_str02_signal.reason);
   panel+=" | waiting for fill: "+(g_str02_pending_confirmation.active ? "YES" : "NO")+"\n";
   panel+="Protection settings: "+(g_instance_policy_ready ? "READY" : "NOT READY");
   panel+=" | Positions on this chart: "+(string)CountTickScalperPositions()+" of "+(string)CfgMaxOpenPositions;
   panel+=" | Other chart positions are not included or managed.";
   if(g_status_halt_active)
      panel+="\nEMERGENCY STOP (HALT) IS ACTIVE ON THIS CHART - new entries blocked until manual review.";
   if(g_overall_loss_limit_triggered)
      panel+="\nOVERALL LOSS CAP HIT - this chart's trades are being closed; HALT is latched.";
   if(!g_overall_loss_check_ready && g_overall_loss_check_error!="")
      panel+="\nOVERALL LOSS CHECK NOT READY - new entries are blocked.";
   if(g_instance_lease_handle==INVALID_HANDLE)
      panel+="\nCHART ID LEASE: LOST";
   if(g_last_trading_status!="")
      panel+="\nTrading paused: "+g_last_trading_status;
   Comment(panel);
  }

// Per-trade execution latency log (DEMO measurement evidence). One CSV row per entry/exit
// attempt in this terminal's own MQL5\Files\TickScalper\Latency folder (never FILE_COMMON).
// Timing columns are local monotonic microseconds (GetMicrosecondCount):
//   tick_to_signal_us  = tick batch received -> strategy signal raised
//   signal_to_send_us  = signal raised -> risk checks done and OrderSend about to start
//   order_check_us     = OrderCheck call duration
//   order_send_us      = OrderSend round trip (synchronous: request -> trade server result = order->ack)
//   send_to_visible_us = OrderSend returned -> position visible to this EA (order->fill confirmation)
// A logging failure never blocks or alters trading; it only prints once per session.
bool g_latency_log_error_reported=false;

void WriteExecutionLatencyRow(const string strategy_id,const string intent_id,
                              const string event_type,const string outcome,
                              const int direction,const string detail,const uint retcode,
                              const ulong tick_callback_us,const ulong signal_local_us,
                              const ulong submit_start_us,const ulong order_check_us,
                              const ulong order_send_us,const ulong send_to_visible_us,
                              const double request_price,const double fill_price,
                              const double spread_ticks,const double requested_volume,
                              const double filled_volume)
  {
   string path="TickScalper\\Latency\\"+SanitiseIdentityToken(g_instance_id)+"_"+_Symbol+".csv";
   int handle=FileOpen(path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_SHARE_READ);
   if(handle==INVALID_HANDLE)
     {
      if(!g_latency_log_error_reported)
         PrintFormat("LATENCY LOG UNAVAILABLE: %s error=%d (trading is unaffected)",path,GetLastError());
      g_latency_log_error_reported=true;
      return;
     }
   if(FileSize(handle)==0)
      FileWriteString(handle,"local_time,server_time,symbol,strategy,intent_id,event,outcome,side,detail,retcode,"
                      "tick_to_signal_us,signal_to_send_us,order_check_us,order_send_us,send_to_visible_us,"
                      "request_price,fill_price,slippage_ticks,spread_ticks,requested_volume,filled_volume\r\n");
   FileSeek(handle,0,SEEK_END);
   double slippage_ticks=0.0;
   if(fill_price>0.0 && request_price>0.0 && g_trade_tick_size>0.0)
      slippage_ticks=TS_PriceToTicks((double)direction*(fill_price-request_price),g_trade_tick_size);
   string clean_detail=detail;
   StringReplace(clean_detail,",",";");
   string row=StringFormat("%s,%s,%s,%s,%s,%s,%s,%s,%s,%u,%I64u,%I64u,%I64u,%I64u,%I64u,%.*f,%.*f,%.2f,%.2f,%.2f,%.2f\r\n",
                           TimeToString(TimeLocal(),TIME_DATE|TIME_SECONDS),
                           TimeToString(TimeTradeServer(),TIME_DATE|TIME_SECONDS),
                           _Symbol,strategy_id,intent_id,event_type,outcome,
                           (direction>0 ? "BUY" : "SELL"),clean_detail,retcode,
                           (signal_local_us>=tick_callback_us && tick_callback_us>0 ? signal_local_us-tick_callback_us : 0),
                           (submit_start_us>=signal_local_us && signal_local_us>0 ? submit_start_us-signal_local_us : 0),
                           order_check_us,order_send_us,send_to_visible_us,
                           _Digits,request_price,_Digits,fill_price,slippage_ticks,spread_ticks,
                           requested_volume,filled_volume);
   FileWriteString(handle,row);
   FileClose(handle);
  }

void ClearStrategySignal(SStrategySignal &signal,const string reason)
  {
   signal.active=false;
   signal.direction=0;
   signal.signal_time=0;
   signal.source_tick_time_msc=0;
   signal.source_quote_sequence=0;
   signal.tick_callback_us=0;
   signal.signal_local_us=0;
   signal.reason=reason;
   signal.sl_ticks=0.0;
   signal.tp_ticks=0.0;
  }


// ---------------------------------------------------------------------
// Strategy registry helpers (D10/D11)
// ---------------------------------------------------------------------
bool IsChartStrategyMagic(const ulong magic)
  {
   if(magic==0) return(false);
   if(magic==g_str01_magic_number || magic==g_str02_magic_number) return(true);
   for(int k=0;k<ArraySize(g_slots);k++)
      if(g_slots[k].magic==magic) return(true);
   return(false);
  }

string ChartStrategyIdForMagic(const ulong magic)
  {
   if(magic==g_str01_magic_number) return("STR1");
   if(magic==g_str02_magic_number) return("STR2");
   for(int k=0;k<ArraySize(g_slots);k++)
      if(g_slots[k].magic==magic) return(g_slots[k].id);
   return("");
  }

bool AnyReversalExitLatched(void)
  {
   if(g_str01_reversal_exit_latched || g_str02_reversal_exit_latched) return(true);
   for(int k=0;k<ArraySize(g_slots);k++)
      if(g_slots[k].reversal_latched) return(true);
   return(false);
  }

// Conflict protection: a chart strategy may not open against a position that
// another strategy on this chart already holds on this symbol (no self-hedge,
// no netting one strategy's exposure with another's).
bool OppositeChartPositionExists(const ulong own_magic,const int direction,string &who)
  {
   who="";
   // A resting STR-16 stop is a committed entry direction: no strategy may
   // open against it, and STR-16 may not rest against an open position.
   if(g_str16.active && !g_str16.orphan && own_magic!=g_str16.magic &&
      ((g_str16.direction>0 && direction<0) || (g_str16.direction<0 && direction>0)))
     {
      who="STR16 resting stop order";
      return(true);
     }
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0)
        {
         who="POSITION_ENUMERATION_FAILED";
         return(true); // fail closed
        }
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(magic==own_magic || !IsChartStrategyMagic(magic)) continue;
      ENUM_POSITION_TYPE side=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if((side==POSITION_TYPE_BUY && direction<0) || (side==POSITION_TYPE_SELL && direction>0))
        {
         who=ChartStrategyIdForMagic(magic);
         return(true);
        }
     }
   return(false);
  }

// Registry modules: SL/TP measured from the entry side (ask for buys, bid for
// sells), matching the research simulator (hft_study/sim.py: levels relative
// to the fill; long stop marked on bid, short stop on ask).
bool BuildModuleStopAndTarget(const MqlTick &tick,const int direction,
                              const double sl_ticks,const double tp_ticks,
                              double &stop_loss,double &take_profit)
  {
   stop_loss=0.0;
   take_profit=0.0;
   if((direction!=1 && direction!=-1) ||
      !MathIsValidNumber(sl_ticks) || sl_ticks<=0.0 ||
      !MathIsValidNumber(tp_ticks) || tp_ticks<0.0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
      return(false);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   if(point<=0.0 || tick_size<=0.0)
      return(false);
   double minimum_distance=((double)stops_level+2.0)*point;
   if(direction>0)
     {
      // Never place the stop closer than the broker minimum to the exit (bid) side.
      stop_loss=RoundDownToTick(MathMin(tick.ask-sl_ticks*tick_size,tick.bid-minimum_distance),
                                tick_size,digits);
      if(tp_ticks>0.0)
         take_profit=RoundUpToTick(MathMax(tick.ask+tp_ticks*tick_size,tick.bid+minimum_distance),
                                   tick_size,digits);
      return(stop_loss>0.0 && stop_loss<tick.bid && (tp_ticks<=0.0 || take_profit>tick.bid));
     }
   stop_loss=RoundUpToTick(MathMax(tick.bid+sl_ticks*tick_size,tick.ask+minimum_distance),
                           tick_size,digits);
   if(tp_ticks>0.0)
      take_profit=RoundDownToTick(MathMin(tick.bid-tp_ticks*tick_size,tick.ask-minimum_distance),
                                  tick_size,digits);
   return(stop_loss>tick.ask && (tp_ticks<=0.0 || (take_profit>0.0 && take_profit<tick.ask)));
  }

void UpdateTrailingStopsForModules(void)
  {
   for(int k=0;k<ArraySize(g_slots);k++)
      TryUpdateTrailingStop(g_slots[k].id,g_slots[k].magic,g_slots[k].last_trail_attempt_ms,
                            g_slots[k].trailing_error,g_slots[k].trail_start_ticks,
                            g_slots[k].trail_distance_ticks,g_slots[k].trail_always);
  }

double ModuleScale(void)
  {
   return(StringFind(_Symbol,"XAUUSD")==0 ? 10.0 : 1.0);
  }

double ModuleSpreadCapTicks(void)
  {
   return(StringFind(_Symbol,"XAUUSD")==0 ? CfgModuleSpreadCapTicksXAUUSD : CfgModuleSpreadCapTicksEURUSD);
  }

void ConfigureSlot(const int k,const string id,const string title,const bool enabled,
                   const int hold_seconds,const double trail_start,const double trail_distance)
  {
   g_slots[k].id=id;
   g_slots[k].title=title;
   g_slots[k].enabled=enabled;
   g_slots[k].cooldown_ms=CfgModuleCooldownMilliseconds;
   g_slots[k].max_hold_seconds=MathMin(hold_seconds,InpMaxHoldSeconds);
   g_slots[k].trail_start_ticks=trail_start;
   g_slots[k].trail_distance_ticks=trail_distance;
   g_slots[k].trail_always=false;
   g_slots[k].pending.active=false;
   g_slots[k].last_entry_local_ms=0;
   g_slots[k].last_trail_attempt_ms=0;
   g_slots[k].last_reservation_check_ms=0;
   g_slots[k].last_manager_error="";
   g_slots[k].trailing_error="";
   g_slots[k].reversal_latched=false;
   g_slots[k].reversal_reason="";
   g_slots[k].signals_raised=0;
  }

// Registry module table (D13). Every module is fully implemented and covered
// by Python<->MQL5 equivalence tests. Slot order fixes each module's magic
// number (RegistryMagic k=1..), so it must never be reordered: append only.
bool RegisterStrategySlots(const ulong magic_suffix,string &reason)
  {
   reason="";
   ArrayResize(g_slots,4);
   double scale=ModuleScale();
   ConfigureSlot(0,"STR03","STR-03 quiet-market breakout",InpUseSTR03,CfgSTR03HoldSeconds,-1.0,0.0);
   if(CfgSTR04SigmaExits)
      ConfigureSlot(1,"STR04","STR-04 measured pullback continuation",InpUseSTR04,30,-1.0,0.0);
   else
      ConfigureSlot(1,"STR04","STR-04 measured pullback continuation",InpUseSTR04,60,12.0*scale,8.0*scale);
   ConfigureSlot(2,"STR05","STR-05 shock fade",InpUseSTR05,CfgSTR05HoldSeconds,-1.0,0.0);
   // STR-16 enters through a resting stop order (D14); after the fill it is a
   // normal slot position: server SL, trailing from entry, hold limit.
   ConfigureSlot(3,"STR16","STR-16 band breakout (stop orders)",InpUseSTR16,
                 (CfgSTR16HardMode ? CfgSTR16HoldSeconds : 1800),0.0,CfgSTR16TrailDistanceTicks);
   g_slots[3].trail_always=true;
   g_tsm_str03.Configure(CfgSTR03WindowMs,CfgSTR03CompressionSigma,CfgSTR03BreakoutSigma,
                         CfgSTR03TargetSigma,CfgSTR03StopSigma,ModuleSpreadCapTicks());
   g_tsm_str04.Configure(CfgSTR04LookbackQuotes,CfgSTR04MinImpulseTicks,CfgSTR04PullbackMinFraction,
                         CfgSTR04PullbackMaxFraction,CfgSTR04SigmaExits,ModuleSpreadCapTicks(),scale);
   g_tsm_str05.Configure(CfgSTR05WindowMs,CfgSTR05ShockSigma,CfgSTR05TargetFraction,ModuleSpreadCapTicks());
   if(InpSTR16Bands==TS_STR16_LWMA)
      g_tsm_str16.Configure(CfgSTR16LwmaPeriod,0.0,true,(int)InpSTR16Timeframe,
                            CfgSTR16RangeFilterTicks,CfgSTR16SpreadGateTicks);
   else
      g_tsm_str16.Configure(CfgSTR16EnvelopePeriod,CfgSTR16EnvelopeDeviationPercent,false,
                            (int)InpSTR16Timeframe,CfgSTR16RangeFilterTicks,CfgSTR16SpreadGateTicks);
   g_tsm_str16.ResetState(g_trade_tick_size>0.0 ? g_trade_tick_size : 1.0);
   if(!g_tsm_str16.ValidConfig())
     {
      reason="STR16_MODULE_CONFIGURATION_INVALID";
      return(false);
     }
   ZeroMemory(g_str16);
   g_str16.active=false;
   g_tsm_day=-1;
   g_tsm_last_ordinal=-1;
   int n=ArraySize(g_slots);
   if(n>STR1_MAX_EXTRA_STRATEGIES)
     {
      reason="STRATEGY_REGISTRY_TOO_LARGE";
      return(false);
     }
   for(int k=0;k<n;k++)
     {
      g_slots[k].magic=RegistryMagic(magic_suffix,k+1);
      if(g_slots[k].magic==g_str01_magic_number || g_slots[k].magic==g_str02_magic_number)
        {
         reason="STRATEGY_REGISTRY_MAGIC_COLLISION";
         return(false);
        }
      ClearStrategySignal(g_slots[k].signal,g_slots[k].id+"_NOT_EVALUATED");
     }
   return(true);
  }

// Adds one accepted quote to the module day history. The history and every
// module restart at each broker-server day (the 17:00 New York rollover on
// Tickmill), which is outside every trading session; research restarts at
// each contiguous data segment with a one-hour warm-up before any session.
bool TsmAddQuote(const MqlTick &tick)
  {
   if(g_trade_tick_size<=0.0 || tick.time_msc<=0)
      return(false);
   long day=(long)(tick.time_msc/86400000);
   if(day!=g_tsm_day)
     {
      g_tsm_history.Reset(g_trade_tick_size);
      g_tsm_str03.ResetState(g_trade_tick_size);
      g_tsm_str04.ResetState(g_trade_tick_size);
      g_tsm_str05.ResetState(g_trade_tick_size);
      g_tsm_day=day;
     }
   g_tsm_last_ordinal=g_tsm_history.Add(tick.time_msc,tick.bid,tick.ask);
   return(true);
  }

// Per-quote dispatch to the registered module at slot k. Disabled modules are
// still evaluated so their state is current when enabled.
void EvaluateRegistryModule(const int k,const MqlTick &tick,const ulong quote_sequence,
                            const double trade_tick_size,SStrategySignal &signal)
  {
   ClearStrategySignal(signal,g_slots[k].id+"_NO_SIGNAL");
   if(g_tsm_last_ordinal<0 || trade_tick_size<=0.0)
     {
      signal.reason=g_slots[k].id+"_NO_HISTORY";
      return;
     }
   STsmSignal s;
   TSM_ClearSignal(s);
   if(g_slots[k].id=="STR03")
      g_tsm_str03.OnQuote(g_tsm_history,g_tsm_last_ordinal,s);
   else if(g_slots[k].id=="STR04")
      g_tsm_str04.OnQuote(g_tsm_history,g_tsm_last_ordinal,s);
   else if(g_slots[k].id=="STR05")
      g_tsm_str05.OnQuote(g_tsm_history,g_tsm_last_ordinal,s);
   else if(g_slots[k].id=="STR16")
     {
      // The band engine keeps its own bar/day state (it is not reset with
      // the day history; bars break at the broker day themselves).
      if(g_tsm_str16.m_tick!=trade_tick_size)
         g_tsm_str16.ResetState(trade_tick_size);
      bool gate_ok=false;
      int d=g_tsm_str16.OnQuote(tick.time_msc,tick.bid,tick.ask,g_tsm_day,gate_ok);
      if(d!=0 && gate_ok)
        {
         s.direction=d;
         s.sl_ticks=CfgSTR16StopTicks;
         s.tp_ticks=0.0;
        }
     }
   else
     {
      signal.reason=g_slots[k].id+"_UNKNOWN_MODULE";
      return;
     }
   if(s.direction!=1 && s.direction!=-1)
      return;
   if(!MathIsValidNumber(s.sl_ticks) || s.sl_ticks<=0.0 ||
      !MathIsValidNumber(s.tp_ticks) || s.tp_ticks<0.0)
     {
      signal.reason=g_slots[k].id+"_INVALID_EXIT_DISTANCES";
      return;
     }
   signal.active=true;
   signal.direction=s.direction;
   signal.signal_time=TimeTradeServer();
   signal.source_tick_time_msc=tick.time_msc;
   signal.source_quote_sequence=quote_sequence;
   signal.reason=g_slots[k].id+"_CANDIDATE";
   signal.sl_ticks=s.sl_ticks;
   signal.tp_ticks=s.tp_ticks;
  }

// Registry magic: instance suffix + 1 + k*2^54 (k=1..8). STR1/STR2 magics of
// every instance are < 2^54, so registry magics never collide with them or
// with another instance's registry magics.
ulong RegistryMagic(const ulong magic_suffix,const int k)
  {
   return(860000000000+magic_suffix+1+((ulong)k<<54));
  }

bool IsSupportedSymbol(const string symbol)
  {
   return(StringFind(symbol,"EURUSD")==0 || StringFind(symbol,"XAUUSD")==0);
  }

bool ResolveInitialStopTicks(string &reason)
  {
   reason="";
   if(!MathIsValidNumber(InpStopLossTicks) || InpStopLossTicks<0.0)
     {
      reason="Initial Stop Ticks must be zero (automatic symbol default) or a positive chart-specific override.";
      return(false);
     }
   if(InpStopLossTicks>0.0)
     {
      g_initial_stop_ticks=InpStopLossTicks;
      return(true);
     }
   if(StringFind(_Symbol,"EURUSD")==0)
      g_initial_stop_ticks=10.0;
   else if(StringFind(_Symbol,"XAUUSD")==0)
      g_initial_stop_ticks=100.0;
   else
     {
      reason="No automatic initial-stop profile exists for this symbol; enter a positive chart-specific InpStopLossTicks value.";
      return(false);
     }
   return(true);
  }

bool ValidInputs(string &reason)
  {
   reason="";
   if(CfgRunId=="" || StringLen(CfgRunId)>40 ||
      !IsValidChartInstanceToken(InpChartId))
     {
      reason="Run ID or chart instance ID is invalid. Use AUTO or a unique 3-48 character token.";
      return(false);
     }
   if(!MathIsValidNumber(InpMaxLotSize) || InpMaxLotSize<0.0 ||
      !MathIsValidNumber(InpRiskPerTradePercent) || InpRiskPerTradePercent<=0.0 ||
      !MathIsValidNumber(InpMaxOverallLossPercent) ||
      InpMaxOverallLossPercent<=0.0 || InpMaxOverallLossPercent>100.0)
     {
      reason="Risk per trade must be positive and the largest lot must be 0 (broker maximum) or positive.";
      return(false);
     }
   if(!MathIsValidNumber(InpCostAllowancePerLot) || InpCostAllowancePerLot<0.0 ||
      !MathIsValidNumber(InpDailyLossLimitPercent) ||
      InpDailyLossLimitPercent<=0.0 || InpDailyLossLimitPercent>100.0)
     {
      reason="This chart's cost reserve or daily loss limit is invalid. Daily loss must be greater than 0 and no more than 100 percent.";
      return(false);
     }
   if(!MathIsValidNumber(InpMaxMarginPercent) || InpMaxMarginPercent<=0.0 ||
      InpMaxMarginPercent>100.0)
     {
      reason="Maximum margin must be greater than 0 and no more than 100 percent.";
      return(false);
     }
   if(InpRiskPerTradePercent>InpMaxOverallLossPercent)
     {
      reason="Risk per trade cannot exceed this chart's overall loss limit.";
      return(false);
     }
   if(InpRiskPerTradePercent>InpDailyLossLimitPercent)
     {
      reason="Maximum loss per trade cannot be larger than the daily loss limit.";
      return(false);
     }
   if(!MathIsValidNumber(InpMaxSpreadTicks) || InpMaxSpreadTicks<=0.0 || InpMaxSpreadTicks>1000.0 ||
      InpMaxHoldSeconds<1 || InpMaxHoldSeconds>86400)
     {
      reason="Maximum spread must be between 0 and 1000 ticks and maximum hold between 1 and 86400 seconds.";
      return(false);
     }
   if(CfgMaxEntryQuoteAgeMs<50 || CfgMaxEntryDeviationPoints<0 ||
      !MathIsValidNumber(InpMaxSpreadTicks) || InpMaxSpreadTicks<=0.0 ||
      CfgOrderIntentLifetimeSeconds<1 ||
      CfgPositionConfirmationTimeoutSeconds<1 ||
      CfgManagementTimerIntervalMilliseconds<100 ||
      CfgCursorGroupLimit<32 ||
      CfgUnconfirmedSubmissionGraceSeconds<30)
     {
      reason="Tick-feed or execution settings are invalid. Quote age must be >=50 ms, spread and timeouts positive, deviation non-negative, cursor limit >=32 and timer >=100 ms.";
      return(false);
     }
   if(CfgTickBufferCapacity<32 ||
      CfgSTR01LookbackChanges<2 ||
      CfgTickBufferCapacity<CfgSTR01LookbackChanges+1 ||
      CfgSTR02LookbackChanges<2 ||
      CfgTickBufferCapacity<CfgSTR02LookbackChanges+1 ||
      (InpExitOnReversal && (CfgReversalExitLookbackChanges<2 ||
       CfgTickBufferCapacity<CfgReversalExitLookbackChanges+1)))
     {
      reason="Tick Buffer Capacity must be >=32 and at least one greater than both strategy lookbacks.";
      return(false);
     }
   if(!MathIsValidNumber(CfgSTR01MinDisplacementTicks) || CfgSTR01MinDisplacementTicks<=0.0 ||
      !MathIsValidNumber(CfgSTR01MinDirectionalPersistence) ||
      CfgSTR01MinDirectionalPersistence<=0.0 || CfgSTR01MinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(CfgSTR01MinVelocityTicksPerSecond) || CfgSTR01MinVelocityTicksPerSecond<=0.0 ||
      CfgSTR01MaxIntertickGapMs<=0 || CfgSTR01MaxFeatureHorizonMs<=0 ||
      CfgSTR01CooldownMilliseconds<0)
     {
      reason="STR-01 tick-impulse thresholds, lookback horizon, spread or cooldown are invalid.";
      return(false);
     }
   if(!MathIsValidNumber(CfgSTR02MinImpulseTicks) || CfgSTR02MinImpulseTicks<=0.0 ||
      !MathIsValidNumber(CfgSTR02MinDirectionalPersistence) ||
      CfgSTR02MinDirectionalPersistence<=0.0 || CfgSTR02MinDirectionalPersistence>1.0 ||
      !MathIsValidNumber(CfgSTR02MinVelocityTicksPerSecond) || CfgSTR02MinVelocityTicksPerSecond<=0.0 ||
      CfgSTR02MaxIntertickGapMs<=0 || CfgSTR02MaxFeatureHorizonMs<=0 ||
      !MathIsValidNumber(CfgSTR02MinPullbackTicks) || CfgSTR02MinPullbackTicks<=0.0 ||
      !MathIsValidNumber(CfgSTR02MaxPullbackTicks) ||
      CfgSTR02MaxPullbackTicks<=CfgSTR02MinPullbackTicks ||
      !MathIsValidNumber(CfgSTR02ResumeTicks) || CfgSTR02ResumeTicks<=0.0 ||
      CfgSTR02SetupMaxAgeMilliseconds<100 ||
      CfgSTR02CooldownMilliseconds<0)
     {
      reason="STR-02 pullback thresholds, setup age or cooldown are invalid.";
      return(false);
     }
   if(InpExitOnReversal &&
      (CfgReversalExitLookbackChanges<2 ||
       !MathIsValidNumber(CfgReversalExitMinAdverseDisplacementTicks) || CfgReversalExitMinAdverseDisplacementTicks<=0.0 ||
       !MathIsValidNumber(CfgReversalExitMinDirectionalPersistence) ||
       CfgReversalExitMinDirectionalPersistence<=0.0 || CfgReversalExitMinDirectionalPersistence>1.0 ||
       !MathIsValidNumber(CfgReversalExitMinAdverseVelocityTicksPerSecond) ||
       CfgReversalExitMinAdverseVelocityTicksPerSecond<=0.0 ||
       !MathIsValidNumber(CfgReversalExitMaxSpreadTicks) || CfgReversalExitMaxSpreadTicks<=0.0 ||
       CfgReversalExitMaxIntertickGapMs<=0 || CfgReversalExitMaxFeatureHorizonMs<=0 ||
       CfgReversalExitRetryIntervalMs<100))
     {
      reason="Tick-reversal exit thresholds, lookback, spread, timing or retry interval are invalid.";
      return(false);
     }
   if(!MathIsValidNumber(InpStopLossTicks) || InpStopLossTicks<0.0 ||
      !MathIsValidNumber(InpTrailStartTicks) ||
      !MathIsValidNumber(InpTrailDistanceTicks) ||
      !MathIsValidNumber(CfgTrailingStepTicks) ||
      InpTrailStartTicks<=InpTrailDistanceTicks ||
      InpTrailDistanceTicks<=0.0 || CfgTrailingStepTicks<=0.0 ||
      CfgTrailingMinModifyIntervalMs<50 || InpMaxHoldSeconds<1)
     {
      reason="Initial stop / trailing configuration is invalid. Activation must exceed trailing distance so the first trail locks positive movement.";
      return(false);
     }
   if(CfgModuleCooldownMilliseconds<0 || CfgModuleSpreadCapTicksEURUSD<=0.0 || CfgModuleSpreadCapTicksXAUUSD<=0.0 ||
      CfgSTR03WindowMs<1000 || CfgSTR03CompressionSigma<=0.0 || CfgSTR03BreakoutSigma<=0.0 ||
      CfgSTR03TargetSigma<=0.0 || CfgSTR03StopSigma<=0.0 || CfgSTR03HoldSeconds<1 ||
      CfgSTR04LookbackQuotes<2 || CfgSTR04LookbackQuotes>100 || CfgSTR04MinImpulseTicks<=0.0 ||
      CfgSTR04PullbackMinFraction<=0.0 || CfgSTR04PullbackMaxFraction<=CfgSTR04PullbackMinFraction ||
      CfgSTR05WindowMs<100 || CfgSTR05ShockSigma<=0.0 || CfgSTR05TargetFraction<=0.0 || CfgSTR05HoldSeconds<1 ||
      CfgBrokerOffsetSettleSeconds<0 ||
      CfgSTR16LwmaPeriod<2 || CfgSTR16EnvelopePeriod<2 || CfgSTR16EnvelopeDeviationPercent<0.0 ||
      CfgSTR16RangeFilterTicks<0.0 || CfgSTR16StopTicks<=0.0 || CfgSTR16OrderOffsetTicks<=0.0 ||
      CfgSTR16TrailDistanceTicks<=0.0 || CfgSTR16OrderExpiryMs<1000 ||
      CfgSTR16BackstopExpirySeconds<60 || CfgSTR16HoldSeconds<1 ||
      (InpSTR16Bands!=TS_STR16_LWMA && InpSTR16Bands!=TS_STR16_ENVELOPE) ||
      (InpSTR16Timeframe!=TS_STR16_M1 && InpSTR16Timeframe!=TS_STR16_M5))
     {
      reason="Registry module or session-clock configuration is invalid.";
      return(false);
     }
   if(InpSessionsSTR1<TS_SESS_RESEARCH_WINDOWS || InpSessionsSTR1>TS_SESS_A5_ALL ||
      InpSessionsSTR2<TS_SESS_RESEARCH_WINDOWS || InpSessionsSTR2>TS_SESS_A5_ALL ||
      InpSessionsSTR03<TS_SESS_RESEARCH_WINDOWS || InpSessionsSTR03>TS_SESS_A5_ALL ||
      InpSessionsSTR04<TS_SESS_RESEARCH_WINDOWS || InpSessionsSTR04>TS_SESS_A5_ALL ||
      InpSessionsSTR05<TS_SESS_RESEARCH_WINDOWS || InpSessionsSTR05>TS_SESS_A5_ALL ||
      InpSessionsSTR16<TS_SESS_RESEARCH_WINDOWS || InpSessionsSTR16>TS_SESS_A5_ALL)
     {
      reason="A trading-session preset is invalid.";
      return(false);
     }
   // A single dropdown selects at most one maintenance action per start.
   if(InpMaintenanceAction<TS_MAINT_NONE || InpMaintenanceAction>TS_MAINT_LEGACY_AUDIT)
     {
      reason="Unknown one-time maintenance action.";
      return(false);
     }
   return(true);
  }

double RoundDownToTick(const double price,const double tick_size,const int digits)
  {
   if(price<=0.0 || tick_size<=0.0)
      return(0.0);
   return(NormalizeDouble(MathFloor(price/tick_size+1e-9)*tick_size,digits));
  }

double RoundUpToTick(const double price,const double tick_size,const int digits)
  {
   if(price<=0.0 || tick_size<=0.0)
      return(0.0);
   return(NormalizeDouble(MathCeil(price/tick_size-1e-9)*tick_size,digits));
  }

bool BuildInitialStopPrice(const MqlTick &tick,const int direction,
                            const double stop_ticks,double &stop_loss,
                            double &take_profit)
  {
   stop_loss=0.0;
   take_profit=0.0; // Tick-scalping exits are managed by the server-side trailing stop.
   if((direction!=1 && direction!=-1) ||
      !MathIsValidNumber(stop_ticks) || stop_ticks<=0.0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
      return(false);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   if(point<=0.0 || tick_size<=0.0)
      return(false);
   double minimum_distance=((double)stops_level+2.0)*point;
   double stop_distance=MathMax(stop_ticks*tick_size,minimum_distance);
   if(direction>0)
     {
      stop_loss=RoundDownToTick(tick.bid-stop_distance,tick_size,digits);
      return(stop_loss>0.0 && stop_loss<tick.bid);
     }
   stop_loss=RoundUpToTick(tick.ask+stop_distance,tick_size,digits);
   return(stop_loss>tick.ask);
  }

void BuildRiskPolicy(const double reference_equity)
  {
   double equity=reference_equity;
   g_policy.reference_equity=reference_equity;
   g_policy.policy_id="TSI_"+(string)g_instance_hash;
   g_policy.instance_id=g_instance_id;
   g_policy.str01_magic_number=g_str01_magic_number;
   g_policy.str02_magic_number=g_str02_magic_number;
   // Strategy registry (D10/D11). With no modules registered the count is zero
   // and the policy fingerprint is identical to the two-strategy binding.
   // Every registered module's magic is bound whether or not its entries are
   // enabled, so a disabled module's open position is still counted and managed.
   g_policy.extra_strategy_count=ArraySize(g_slots);
   for(int k=0;k<ArraySize(g_slots) && k<STR1_MAX_EXTRA_STRATEGIES;k++)
     {
      g_policy.extra_magic_numbers[k]=g_slots[k].magic;
      g_policy.extra_strategy_ids[k]=g_slots[k].id;
     }
   g_policy.expected_company=g_company;
   g_policy.expected_server="Tickmill-Demo";
   g_policy.expected_account_currency=g_currency;
   g_policy.expected_account_login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   g_policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   g_policy.master_enabled=InpAllowNewTrades;
   g_policy.max_trade_risk_currency=equity*InpRiskPerTradePercent/100.0;
   g_policy.max_overall_loss_currency=equity*InpMaxOverallLossPercent/100.0;
   // Risk-based sizing (owner direction, decision D8): the governor sizes each
   // entry inside its locked admission step to the largest broker-step lot whose
   // stop risk + costs fits the per-trade/open-risk budget and whose margin fits.
   // InpMaxLotSize (or the broker maximum when 0) is only an upper cap.
   double broker_max_lots=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   g_policy.max_order_volume_lots=(InpMaxLotSize>0.0 ? InpMaxLotSize :
                                   (MathIsValidNumber(broker_max_lots) ? broker_max_lots : 0.0));
   g_policy.size_volume_to_risk=true;
   // Open-risk ceilings are derived, not separately configured: each of the
   // two strategies owns at most one position on this chart, so the most
   // this chart can have at risk is two full per-trade allowances.
   double per_trade=equity*InpRiskPerTradePercent/100.0;
   g_policy.max_total_open_risk_currency=per_trade*CfgTotalRiskMultiple;
   g_policy.max_symbol_open_risk_currency=per_trade*CfgTotalRiskMultiple;
   g_policy.max_strategy_open_risk_currency=per_trade*CfgPerStrategyRiskMultiple;
   g_policy.max_margin_use_percent_equity=InpMaxMarginPercent;
   g_policy.max_daily_loss_currency=equity*InpDailyLossLimitPercent/100.0;
   g_policy.max_open_positions=CfgMaxOpenPositions;
   g_policy.commission_reserve_per_lot=InpCostAllowancePerLot;
   g_policy.swap_reserve_per_lot=0.0;
   g_policy.slippage_reserve_per_lot=0.0;
   g_policy.other_fee_reserve_per_lot=0.0;
   g_policy.max_entry_deviation_points=CfgMaxEntryDeviationPoints;
  }

bool CollectFreshTickBatch(int &accepted_bidask_ticks,string &reason)
  {
   accepted_bidask_ticks=0;
   reason="";
   g_tick_batch_start=0;
   g_tick_batch_count=0;
   if(g_tick_feed_fault_latched)
     {
      reason="TICK_PROCESSING_FAULT_LATCHED_REINITIALISE_REQUIRED";
      return(false);
     }

   MqlTick latest;
   ZeroMemory(latest);
   ResetLastError();
   if(!SymbolInfoTick(_Symbol,latest))
     {
      int snapshot_error=GetLastError();
      reason=StringFormat("LIVE_SYMBOL_SNAPSHOT_UNAVAILABLE symbol=%s error=%d selected=%s visible=%s",
                          _Symbol,snapshot_error,
                          (SymbolInfoInteger(_Symbol,SYMBOL_SELECT)?"YES":"NO"),
                          (SymbolInfoInteger(_Symbol,SYMBOL_VISIBLE)?"YES":"NO"));
      return(false);
     }
   // A zero-spread quote is valid. Reject crossed quotes, not equality.
   if(latest.time_msc<=0 || latest.time<=0 ||
      !MathIsValidNumber(latest.bid) || !MathIsValidNumber(latest.ask) ||
      latest.bid<=0.0 || latest.ask<latest.bid)
     {
      reason=StringFormat("LIVE_SYMBOL_SNAPSHOT_INVALID symbol=%s bid=%.10f ask=%.10f time=%I64d time_msc=%I64d digits=%d point=%.10f tick_size=%.10f selected=%s visible=%s trade_mode=%d",
                          _Symbol,latest.bid,latest.ask,(long)latest.time,
                          (long)latest.time_msc,
                          (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),
                          SymbolInfoDouble(_Symbol,SYMBOL_POINT),
                          SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE),
                          (SymbolInfoInteger(_Symbol,SYMBOL_SELECT)?"YES":"NO"),
                          (SymbolInfoInteger(_Symbol,SYMBOL_VISIBLE)?"YES":"NO"),
                          (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE));
      return(false);
     }

   long cursor_time=g_tick_cursor.TimeMsc();
   ulong from_msc=(cursor_time>0 ? (ulong)cursor_time : (ulong)latest.time_msc);
   ulong to_msc=(ulong)latest.time_msc;
   if(to_msc<from_msc)
     {
      reason="TICK_CURSOR_AHEAD_OF_LIVE_SYMBOL_TIME";
      return(false);
     }

   int capacity=4096;
   int copied=-1;
   int api_error=0;
   while(true)
     {
      if(capacity>CfgMaxTickCopyCapacity)
         capacity=CfgMaxTickCopyCapacity;
      if(ArrayResize(g_tick_copy,capacity)!=capacity)
        {
         reason="TICK_RANGE_BUFFER_ALLOCATION_FAILED";
         return(false);
        }
      ResetLastError();
      copied=CopyTicksRange(_Symbol,g_tick_copy,COPY_TICKS_ALL,from_msc,to_msc);
      api_error=GetLastError();
      if(api_error==ERR_HISTORY_SMALL_BUFFER || copied>=capacity)
        {
         if(capacity>=CfgMaxTickCopyCapacity)
           {
            reason="TICK_RANGE_EXCEEDS_HARD_BATCH_CAPACITY";
            return(false);
           }
         if(capacity>CfgMaxTickCopyCapacity/2)
            capacity=CfgMaxTickCopyCapacity;
         else
            capacity*=2;
         continue;
        }
      if(api_error==ERR_HISTORY_TIMEOUT)
        {
         reason="COPY_TICKS_RANGE_SYNC_TIMEOUT";
         return(false);
        }
      if(copied<0 || api_error!=0)
        {
         reason="COPY_TICKS_RANGE_FAILED error="+IntegerToString(api_error);
         return(false);
        }
      break;
     }
   if(copied<=0)
     {
      reason="COPY_TICKS_RANGE_RETURNED_NO_RECORDS";
      return(false);
     }

   // Do not commit a partial history response. The final record must exactly
   // match the terminal's current symbol snapshot for this collection cycle.
   if(!Str1SameTick(g_tick_copy[copied-1],latest))
     {
      reason="COPY_TICKS_RANGE_NOT_CAUGHT_UP_TO_LIVE_SNAPSHOT";
      return(false);
     }

   long previous_msc=(long)from_msc;
   for(int i=0;i<copied;i++)
     {
      long tick_msc=g_tick_copy[i].time_msc;
      if(tick_msc<(long)from_msc || tick_msc>(long)to_msc || tick_msc<previous_msc)
        {
         reason="TICK_RANGE_BOUNDS_OR_ORDER_VIOLATION";
         return(false);
        }
      previous_msc=tick_msc;
      string validation=Str1RawValidation(g_tick_copy[i],0);
      if(validation!="OK")
        {
         reason="TICK_HISTORY_RAW_VALIDATION_"+validation;
         return(false);
        }
     }

   int matched=0;
   ENUM_STR1_RECON recon=g_tick_cursor.Reconcile(g_tick_copy,copied,matched);
   if(recon==STR1_RECON_PREFIX_CHANGED)
     {
      reason="TICK_HISTORY_ACTIVE_MILLISECOND_PREFIX_CHANGED";
      return(false);
     }
   if(recon==STR1_RECON_PREFIX_INCOMPLETE)
     {
      reason="TICK_HISTORY_ACTIVE_MILLISECOND_PREFIX_INCOMPLETE";
      return(false);
     }

   for(int i=matched;i<copied;i++)
      if((g_tick_copy[i].flags & (uint)(TICK_FLAG_BID|TICK_FLAG_ASK))!=0)
         accepted_bidask_ticks++;

   g_tick_batch_start=matched;
   g_tick_batch_count=copied;
   g_live_snapshot=latest;
   return(true);
  }

bool ProcessFreshTickBatch(const int expected_bidask_ticks,string &reason)
  {
   reason="";
   int accepted=0;
   bool have_str01_candidate=false;
   bool have_str02_candidate=false;
   SStrategySignal latest_str01_candidate;
   SStrategySignal latest_str02_candidate;
   int slot_n=ArraySize(g_slots);
   bool have_slot_candidate[];
   SStrategySignal latest_slot_candidate[];
   ArrayResize(have_slot_candidate,slot_n);
   ArrayResize(latest_slot_candidate,slot_n);
   for(int k=0;k<slot_n;k++) have_slot_candidate[k]=false;

   for(int i=g_tick_batch_start;i<g_tick_batch_count;i++)
     {
      int ordinal=-1;
      if(!g_tick_cursor.Append(g_tick_copy[i],ordinal))
        {
         g_tick_feed_fault_latched=true;
         reason="TICK_HISTORY_CURSOR_APPEND_FAILED_AFTER_PARTIAL_BATCH";
         return(false);
        }

      uint quote_flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
      if((g_tick_copy[i].flags & quote_flags)==0)
         continue;

      if(!g_tick_buffer.Add(g_tick_copy[i]))
        {
         g_tick_feed_fault_latched=true;
         reason="TICK_FEATURE_BUFFER_APPEND_FAILED_AFTER_PARTIAL_BATCH";
         return(false);
        }
      accepted++;
      g_quote_sequence++;
      g_latest_tick=g_tick_copy[i];

      // Replay each accepted quote in the exact history order. This is
      // important when multiple ticks were coalesced into a single OnTick.
      EvaluateSTR01();
      EvaluateSTR02();

      if(g_str01_signal.active)
        {
         latest_str01_candidate=g_str01_signal;
         have_str01_candidate=true;
        }
      if(g_str02_signal.active)
        {
         latest_str02_candidate=g_str02_signal;
         have_str02_candidate=true;
        }
      // Registry modules see every quote in order (state machines must not
      // skip coalesced ticks); disabled modules still update their state so
      // that enabling one never acts on a stale setup.
      if(slot_n>0 && !TsmAddQuote(g_latest_tick))
        {
         g_tick_feed_fault_latched=true;
         reason="MODULE_HISTORY_APPEND_FAILED";
         return(false);
        }
      for(int k=0;k<slot_n;k++)
        {
         EvaluateRegistryModule(k,g_latest_tick,g_quote_sequence,g_trade_tick_size,
                                g_slots[k].signal);
         if(g_slots[k].signal.active)
           {
            g_slots[k].signal.tick_callback_us=g_last_tick_callback_us;
            g_slots[k].signal.signal_local_us=GetMicrosecondCount();
            g_slots[k].signals_raised++;
            latest_slot_candidate[k]=g_slots[k].signal;
            have_slot_candidate[k]=true;
           }
        }
     }

   if(accepted!=expected_bidask_ticks)
     {
      g_tick_feed_fault_latched=true;
      reason="TICK_BATCH_QUOTE_COUNT_CHANGED_DURING_PROCESSING";
      return(false);
     }

   // Submit against the freshest current quote, not an intermediate event
   // from the replay. Signal age is checked separately in the entry routine.
   g_latest_tick=g_live_snapshot;
   if(have_str01_candidate &&
      latest_str01_candidate.source_quote_sequence==g_quote_sequence)
      g_str01_signal=latest_str01_candidate;
   else
      ClearStrategySignal(g_str01_signal,"STR01_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE");

   if(have_str02_candidate &&
      latest_str02_candidate.source_quote_sequence==g_quote_sequence)
      g_str02_signal=latest_str02_candidate;
   else
      ClearStrategySignal(g_str02_signal,"STR02_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE");
   for(int k=0;k<slot_n;k++)
     {
      if(have_slot_candidate[k] &&
         latest_slot_candidate[k].source_quote_sequence==g_quote_sequence)
         g_slots[k].signal=latest_slot_candidate[k];
      else
         ClearStrategySignal(g_slots[k].signal,g_slots[k].id+"_SIGNAL_NOT_ACTIVE_ON_LATEST_QUOTE");
     }

   return(true);
  }

void EvaluateSTR01(void)
  {
   ClearStrategySignal(g_str01_signal,"STR01_DISABLED");
   if(!InpUseSTR1)
      return;
   if(!g_feature_engine.Calculate(g_tick_buffer,CfgSTR01LookbackChanges,
                                  g_trade_tick_size,g_str01_features))
     {
      g_str01_signal.reason=g_str01_features.invalid_reason;
      return;
     }
   SSTR1Config config;
   config.min_displacement_ticks=CfgSTR01MinDisplacementTicks;
   config.min_directional_persistence=CfgSTR01MinDirectionalPersistence;
   config.max_spread_ticks=InpMaxSpreadTicks; // one visible spread control for both strategies
   config.max_intertick_gap_ms=CfgSTR01MaxIntertickGapMs;
   config.max_lookback_elapsed_ms=CfgSTR01MaxFeatureHorizonMs;
   g_str01_engine.Evaluate(g_str01_features,config,g_str01_core_decision);
   if(!g_str01_core_decision.quality_candidate)
     {
      g_str01_signal.reason=g_str01_core_decision.reason;
      return;
     }
   if(MathAbs(g_str01_features.velocity_ticks_per_second)<
      CfgSTR01MinVelocityTicksPerSecond)
     {
      g_str01_signal.reason="TICK_IMPULSE_VELOCITY_GATE";
      return;
     }
   g_str01_signal.active=true;
   g_str01_signal.direction=(g_str01_core_decision.direction==STR1_BUY ? 1 : -1);
   g_str01_signal.signal_time=TimeTradeServer();
   g_str01_signal.source_tick_time_msc=g_latest_tick.time_msc;
   g_str01_signal.source_quote_sequence=g_quote_sequence;
   g_str01_signal.tick_callback_us=g_last_tick_callback_us;
   g_str01_signal.signal_local_us=GetMicrosecondCount();
   g_str01_signal.reason="STR01_TICK_IMPULSE_CANDIDATE";
  }

void ResetSTR02TickSetup(void)
  {
   g_str02_setup_direction=0;
   g_str02_pullback_seen=false;
   g_str02_impulse_extreme=0.0;
   g_str02_pullback_extreme=0.0;
   g_str02_setup_started_msc=0;
  }

void EvaluateSTR02(void)
  {
   ClearStrategySignal(g_str02_signal,"STR02_DISABLED");
   if(!InpUseSTR2)
     {
      ResetSTR02TickSetup();
      return;
     }
   if(!g_feature_engine.Calculate(g_tick_buffer,CfgSTR02LookbackChanges,
                                  g_trade_tick_size,g_str02_features))
     {
      g_str02_signal.reason=g_str02_features.invalid_reason;
      return;
     }
   if(g_str02_features.spread_ticks>InpMaxSpreadTicks ||
      g_str02_features.max_intertick_gap_ms>CfgSTR02MaxIntertickGapMs ||
      g_str02_features.lookback_elapsed_ms>CfgSTR02MaxFeatureHorizonMs)
     {
      g_str02_signal.reason="STR02_TICK_QUALITY_GATE";
      return;
     }
   double mid=(g_latest_tick.bid+g_latest_tick.ask)*0.5;
   if(g_str02_setup_direction==0)
     {
      int direction=(g_str02_features.displacement_ticks>0.0 ? 1 :
                     (g_str02_features.displacement_ticks<0.0 ? -1 : 0));
      if(direction==0 ||
         MathAbs(g_str02_features.displacement_ticks)<CfgSTR02MinImpulseTicks ||
         g_str02_features.directional_persistence<CfgSTR02MinDirectionalPersistence ||
         MathAbs(g_str02_features.velocity_ticks_per_second)<CfgSTR02MinVelocityTicksPerSecond)
        {
         g_str02_signal.reason="STR02_WAITING_FOR_TICK_IMPULSE";
         return;
        }
      g_str02_setup_direction=direction;
      g_str02_impulse_extreme=mid;
      g_str02_pullback_extreme=mid;
      g_str02_setup_started_msc=g_latest_tick.time_msc;
      g_str02_pullback_seen=false;
      g_str02_signal.reason="STR02_IMPULSE_ARMED_WAITING_FOR_PULLBACK";
      return;
     }

   long setup_age=g_latest_tick.time_msc-g_str02_setup_started_msc;
   if(setup_age<0 || setup_age>CfgSTR02SetupMaxAgeMilliseconds)
     {
      ResetSTR02TickSetup();
      g_str02_signal.reason="STR02_SETUP_EXPIRED";
      return;
     }

   double favourable=0.0,adverse=0.0;
   if(g_str02_setup_direction>0)
     {
      if(!g_str02_pullback_seen)
        {
         if(mid>g_str02_impulse_extreme)
            g_str02_impulse_extreme=mid;
         adverse=TS_PriceToTicks(g_str02_impulse_extreme-mid,g_trade_tick_size);
         if(adverse>CfgSTR02MaxPullbackTicks)
           {
            ResetSTR02TickSetup();
            g_str02_signal.reason="STR02_PULLBACK_TOO_DEEP";
            return;
           }
         if(adverse>=CfgSTR02MinPullbackTicks)
           {
            g_str02_pullback_seen=true;
            g_str02_pullback_extreme=mid;
           }
         else
           {
            g_str02_signal.reason="STR02_WAITING_FOR_BULLISH_PULLBACK";
            return;
           }
        }
      if(mid<g_str02_pullback_extreme)
         g_str02_pullback_extreme=mid;
      adverse=TS_PriceToTicks(g_str02_impulse_extreme-g_str02_pullback_extreme,g_trade_tick_size);
      favourable=TS_PriceToTicks(mid-g_str02_pullback_extreme,g_trade_tick_size);
     }
   else
     {
      if(!g_str02_pullback_seen)
        {
         if(mid<g_str02_impulse_extreme)
            g_str02_impulse_extreme=mid;
         adverse=TS_PriceToTicks(mid-g_str02_impulse_extreme,g_trade_tick_size);
         if(adverse>CfgSTR02MaxPullbackTicks)
           {
            ResetSTR02TickSetup();
            g_str02_signal.reason="STR02_PULLBACK_TOO_DEEP";
            return;
           }
         if(adverse>=CfgSTR02MinPullbackTicks)
           {
            g_str02_pullback_seen=true;
            g_str02_pullback_extreme=mid;
           }
         else
           {
            g_str02_signal.reason="STR02_WAITING_FOR_BEARISH_PULLBACK";
            return;
           }
        }
      if(mid>g_str02_pullback_extreme)
         g_str02_pullback_extreme=mid;
      adverse=TS_PriceToTicks(g_str02_pullback_extreme-g_str02_impulse_extreme,g_trade_tick_size);
      favourable=TS_PriceToTicks(g_str02_pullback_extreme-mid,g_trade_tick_size);
     }

   if(adverse>CfgSTR02MaxPullbackTicks)
     {
      ResetSTR02TickSetup();
      g_str02_signal.reason="STR02_PULLBACK_TOO_DEEP";
      return;
     }
   if(favourable>=CfgSTR02ResumeTicks)
     {
      g_str02_signal.active=true;
      g_str02_signal.direction=g_str02_setup_direction;
      g_str02_signal.signal_time=TimeTradeServer();
      g_str02_signal.source_tick_time_msc=g_latest_tick.time_msc;
      g_str02_signal.source_quote_sequence=g_quote_sequence;
      g_str02_signal.tick_callback_us=g_last_tick_callback_us;
      g_str02_signal.signal_local_us=GetMicrosecondCount();
      g_str02_signal.reason="STR02_TICK_PULLBACK_CONTINUATION_CANDIDATE";
      ResetSTR02TickSetup();
      return;
     }
   g_str02_signal.reason="STR02_WAITING_FOR_CONTINUATION_TICK";
  }

bool FindOwnedPosition(const string symbol,const ulong magic,
                       ulong &ticket,ulong &position_identifier,
                       ENUM_POSITION_TYPE &side,datetime &opened_at)
  {
   ticket=0;
   position_identifier=0;
   side=POSITION_TYPE_BUY;
   opened_at=0;
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong current=PositionGetTicket(i);
      if(current==0)
         return(false);
      if(PositionGetString(POSITION_SYMBOL)==symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==magic)
        {
         ticket=current;
         position_identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         side=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         opened_at=(datetime)PositionGetInteger(POSITION_TIME);
         return(true);
        }
     }
   return(false);
  }

bool RefreshInstanceRiskPolicy(void)
  {
   if(g_policy_update_required || (InpMaintenanceAction==TS_MAINT_APPLY_SETTINGS) ||
      (InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
     {
      g_instance_policy_ready=false;
      return(false);
     }
   datetime now=TimeTradeServer();
   if(now<=0)
     {
      g_instance_policy_ready=false;
      return(false);
     }
   // This instance's FILE_COMMON policy read is rate-limited. The execution
   // governor still validates the exact per-instance policy at reservation time.
   if(g_last_policy_refresh_time>0 && now>=g_last_policy_refresh_time &&
      now-g_last_policy_refresh_time<5)
      return(g_instance_policy_ready);

   g_last_policy_refresh_time=now;
   g_instance_policy_ready=false;
   double reference_equity=g_policy.reference_equity;
   bool binding_exists=false,legacy_policy=false;
   string reason="";
   if(!g_governor.LoadBoundPolicyReferenceEquity(reference_equity,
                                                  binding_exists,
                                                  legacy_policy,reason))
     {
      SetTradingStatus("This chart's risk policy file is temporarily busy or unavailable: "+reason);
      return(false);
     }
   if(legacy_policy)
     {
      SetTradingStatus("This chart's saved risk policy is an older format. Rebind this chart's policy while its own entries are OFF and MT5 global Algo Trading is OFF.");
      return(false);
     }
   if(binding_exists &&
      MathAbs(reference_equity-g_policy.reference_equity)>0.0000001)
     {
      // Only this instance's saved equity reference is refreshed here.
      BuildRiskPolicy(reference_equity);
      PrintFormat("CHART INSTANCE POLICY SYNCHRONISED: instance=%s reference equity %.2f %s",
                  g_instance_id,g_policy.reference_equity,g_currency);
     }
   g_instance_policy_ready=true;
   if(StringFind(g_last_trading_status,"This chart's risk policy")==0 ||
      StringFind(g_last_trading_status,"saved risk policy")==0)
      SetTradingStatus("");
   return(true);
  }

// ---------------------------------------------------------------------
// Session gating (amendment A4.9). Gates NEW entries only; open positions,
// stops, trailing, time exits and reconciliation never depend on it.
// ---------------------------------------------------------------------
int SessionMaskForPreset(const ENUM_TS_SESSION_PRESET preset)
  {
   switch(preset)
     {
      case TS_SESS_RESEARCH_WINDOWS: return(TSM_SESSION_ALL);
      case TS_SESS_TOKYO:            return(TSM_SESSION_TOKYO);
      case TS_SESS_LONDON_OPEN:      return(TSM_SESSION_LDN_OPEN);
      case TS_SESS_LDN_NY_OVERLAP:   return(TSM_SESSION_OVERLAP);
      case TS_SESS_NY_OPEN:          return(TSM_SESSION_NY_OPEN);
      case TS_SESS_NY_LATE:          return(TSM_SESSION_NY_LATE);
      case TS_SESS_LONDON_AND_NY:    return(TSM_SESSION_LDN_OPEN|TSM_SESSION_OVERLAP|TSM_SESSION_NY_OPEN|TSM_SESSION_NY_LATE);
      case TS_SESS_ANY_TIME:         return(TSM_SESSION_ALL);
      case TS_SESS_A5_LONDON:        return(TSM_SESSION_LONDON_X);
      case TS_SESS_A5_NEW_YORK:      return(TSM_SESSION_NEWYORK_X);
      case TS_SESS_A5_ALL:           return(TSM_SESSION_LONDON_X|TSM_SESSION_OVERLAP|TSM_SESSION_NEWYORK_X);
     }
   return(0);
  }

ENUM_TS_SESSION_PRESET SessionPresetFor(const string strategy_id)
  {
   if(strategy_id=="STR1") return(InpSessionsSTR1);
   if(strategy_id=="STR2") return(InpSessionsSTR2);
   if(strategy_id=="STR03") return(InpSessionsSTR03);
   if(strategy_id=="STR04") return(InpSessionsSTR04);
   if(strategy_id=="STR05") return(InpSessionsSTR05);
   if(strategy_id=="STR16") return(InpSessionsSTR16);
   return(TS_SESS_RESEARCH_WINDOWS);   // unknown strategies get the narrowest default
  }

string SessionMaskText(const int mask)
  {
   string out="";
   if((mask&TSM_SESSION_TOKYO)!=0)    out+=(out=="" ? "" : "+")+"Tokyo";
   if((mask&TSM_SESSION_LDN_OPEN)!=0) out+=(out=="" ? "" : "+")+"London open";
   if((mask&TSM_SESSION_OVERLAP)!=0)  out+=(out=="" ? "" : "+")+"London-NY overlap";
   if((mask&TSM_SESSION_NY_OPEN)!=0)  out+=(out=="" ? "" : "+")+"NY open";
   if((mask&TSM_SESSION_NY_LATE)!=0)  out+=(out=="" ? "" : "+")+"NY late";
   return(out=="" ? "none" : out);
  }

// 2026 FOMC decision days (Federal Reserve published schedule; same list as
// research/hft_study/sessions.py). Later years are not covered: the EA logs
// that limitation at start-up.
bool InFomcBlackout(const long utc_ms)
  {
   int fomc[8][3]={{2026,1,28},{2026,3,18},{2026,4,29},{2026,6,17},
                   {2026,7,29},{2026,9,16},{2026,10,28},{2026,12,9}};
   long days=(long)MathFloor((double)utc_ms/TSM_MS_PER_DAY);
   for(int i=0;i<8;i++)
     {
      if(TSM_DaysFromCivil(fomc[i][0],fomc[i][1],fomc[i][2])!=days)
         continue;
      long a=TSM_NewYorkLocal(days,14,0);
      return(utc_ms>=a-600000 && utc_ms<a+600000);
     }
   return(false);
  }

// Broker-to-UTC offset from the terminal's server and GMT clocks. Fails safe:
// an offset that is not a whole number of half-hours (wrong PC clock) blocks
// session-gated entries; any change blocks them until it has been stable for
// CfgBrokerOffsetSettleSeconds.
void UpdateBrokerClock(void)
  {
   datetime server=TimeTradeServer();
   datetime gmt=TimeGMT();
   if(server<=0 || gmt<=0)
     {
      g_broker_offset_valid=false;
      g_broker_clock_error="Broker or GMT clock is unavailable.";
      return;
     }
   long raw=(long)(server-gmt);
   long rounded=(long)MathRound((double)raw/1800.0)*1800;
   if(MathAbs((double)(raw-rounded))>120.0)
     {
      if(g_broker_offset_valid || g_broker_clock_error=="")
         PrintFormat("BROKER CLOCK CHECK FAILED: server-GMT offset %I64d s is not a whole number of half-hours. Session-gated entries are blocked; check the computer clock.",raw);
      g_broker_offset_valid=false;
      g_broker_clock_error=StringFormat("Broker clock offset %I64d s is not a whole number of half-hours (check the computer clock).",raw);
      return;
     }
   if(rounded!=g_broker_offset_seconds && (g_broker_offset_valid || g_broker_offset_changed_at!=0))
     {
      PrintFormat("BROKER CLOCK OFFSET CHANGED: UTC%+.1f -> UTC%+.1f. Session-gated entries wait %d s for it to settle.",
                  g_broker_offset_seconds/3600.0,rounded/3600.0,CfgBrokerOffsetSettleSeconds);
      g_broker_offset_changed_at=server;
     }
   else if(!g_broker_offset_valid && g_broker_offset_changed_at==0)
     {
      g_broker_offset_changed_at=1;   // first valid reading: no settle wait
      PrintFormat("BROKER CLOCK: server time is UTC%+.1f.",rounded/3600.0);
     }
   g_broker_offset_seconds=rounded;
   g_broker_offset_valid=true;
   g_broker_clock_error="";
  }

bool SessionAllowsEntry(const string strategy_id,string &why)
  {
   why="";
   ENUM_TS_SESSION_PRESET preset=SessionPresetFor(strategy_id);
   if(preset==TS_SESS_ANY_TIME && !InpTuesdayToThursdayOnly && !InpAvoidUSNewsTimes)
      return(true);
   if(!g_broker_offset_valid)
     {
      why=g_broker_clock_error;
      return(false);
     }
   datetime now=TimeTradeServer();
   if(g_broker_offset_changed_at>1 && now-g_broker_offset_changed_at<CfgBrokerOffsetSettleSeconds)
     {
      why="the broker clock offset changed recently; waiting for it to settle.";
      return(false);
     }
   long utc_ms=g_latest_tick.time_msc-g_broker_offset_seconds*1000;
   int weekday=TSM_UtcWeekday(utc_ms);
   if(weekday>=5)
     {
      why="weekend.";
      return(false);
     }
   if(InpTuesdayToThursdayOnly && (weekday<1 || weekday>3))
     {
      why="trading days are limited to Tuesday-Thursday.";
      return(false);
     }
   if(InpAvoidUSNewsTimes && (TSM_InUsReleaseBlackout(utc_ms) || InFomcBlackout(utc_ms)))
     {
      why="inside a US news blackout (10 min either side of a scheduled release).";
      return(false);
     }
   if(preset!=TS_SESS_ANY_TIME && (TSM_ActiveSessions(utc_ms)&SessionMaskForPreset(preset))==0)
     {
      why="outside its trading sessions ("+SessionMaskText(SessionMaskForPreset(preset))+").";
      return(false);
     }
   return(true);
  }

void TryOpenStrategyTrade(const string strategy_id,const ulong magic,
                          const SStrategySignal &signal,const int cooldown_ms,
                          ulong &last_entry_local_ms,
                          SPendingTradeConfirmation &pending)
  {
   if(!g_overall_loss_check_ready)
     {
      SetTradingStatusThrottled("OVERALL_LOSS_CHECK_NOT_READY",
                                "This chart's overall loss protection is not ready. New entries stay OFF until its trade history is verified.",
                                5000);
      return;
     }
   if(g_overall_loss_limit_triggered)
      return;
   if(AnyReversalExitLatched())
     {
      SetTradingStatusThrottled("REVERSAL_EXIT_PENDING_"+_Symbol,
                                "New entries are paused while a confirmed tick-reversal exit awaits broker reconciliation.",
                                1000);
      return;
     }
   if(strategy_id=="STR16" && g_str16.active)
      return; // One resting order (or its outcome reconciliation) at a time.
   if(pending.active)
     {
      SetTradingStatusThrottled("FILL_CONFIRMATION_PENDING_"+strategy_id,
                                strategy_id+" entry is awaiting broker position confirmation; duplicate submission is blocked.",
                                30000);
      return;
     }
   if((InpMaintenanceAction==TS_MAINT_CLEAR_HALT) || (InpMaintenanceAction==TS_MAINT_RECONCILE_UNCONFIRMED) ||
      (InpMaintenanceAction==TS_MAINT_LEGACY_RECONCILE) || (InpMaintenanceAction==TS_MAINT_LEGACY_CLEAR_HALT) ||
      (InpMaintenanceAction==TS_MAINT_LEGACY_AUDIT) || g_maintenance_action_message!="")
     {
      SetTradingStatus(g_maintenance_action_message!="" ? g_maintenance_action_message :
                       "One-time maintenance is active for this chart. Set One-time maintenance action back to None before allowing new trades.");
      return;
     }
   if((InpMaintenanceAction==TS_MAINT_APPLY_SETTINGS) || (InpMaintenanceAction==TS_MAINT_RESET_EQUITY) || g_policy_update_required)
     {
      SetTradingStatus(g_policy_update_message!="" ? g_policy_update_message :
                       "This chart's policy maintenance is required while its entries are OFF and its own positions/orders are flat.");
      return;
     }
   if(!InpAllowNewTrades)
      return; // This chart instance may be independently disabled.
   string permission_reason="";
   if(!TradingPermissionsReady(permission_reason))
     {
      SetTradingStatus(permission_reason);
      return;
     }
   if(!signal.active || (signal.direction!=1 && signal.direction!=-1))
      return;
   string session_reason="";
   if(!SessionAllowsEntry(strategy_id,session_reason))
     {
      SetTradingStatusThrottled("SESSION_GATE_"+strategy_id,
                                strategy_id+" entry blocked: "+session_reason,30000);
      return;
     }
   if(!InpCostsChecked)
     {
      SetTradingStatusThrottled("BROKER_COSTS_NOT_REVIEWED_"+_Symbol,
                                "Broker costs for "+_Symbol+" have not been reviewed on this chart; entry is blocked.",
                                30000);
      return;
     }
   if(!g_instance_policy_ready)
     {
      SetTradingStatus("This chart's instance risk policy is not ready. New entries remain blocked.");
      return;
     }

   ulong monotonic_now=GetTickCount64();
   if(last_entry_local_ms>0 && monotonic_now>=last_entry_local_ms &&
      monotonic_now-last_entry_local_ms<(ulong)cooldown_ms)
      return;
   if(g_last_tick_callback_us==0 ||
      GetMicrosecondCount()<g_last_tick_callback_us ||
      (GetMicrosecondCount()-g_last_tick_callback_us)/1000>(ulong)CfgMaxEntryQuoteAgeMs)
     {
      SetTradingStatusThrottled("ENTRY_TICK_TOO_OLD_"+strategy_id,
                                strategy_id+" entry blocked because the processed live tick batch exceeded this chart's quote-age limit.",
                                2000);
      return;
     }

   ulong existing_ticket=0,existing_position_id=0;
   ENUM_POSITION_TYPE existing_side=POSITION_TYPE_BUY;
   datetime existing_opened=0;
   if(FindOwnedPosition(_Symbol,magic,existing_ticket,existing_position_id,
                        existing_side,existing_opened))
      return; // One position per strategy and symbol.
   string conflict_strategy="";
   if(OppositeChartPositionExists(magic,signal.direction,conflict_strategy))
     {
      SetTradingStatusThrottled("OPPOSING_POSITION_"+strategy_id,
                                strategy_id+" entry blocked: "+conflict_strategy+
                                " holds the opposite direction on this chart (no self-hedging).",
                                5000);
      return;
     }

   MqlTick tick=g_latest_tick;
   long signal_age_msc=tick.time_msc-signal.source_tick_time_msc;
   if(tick.time<=0 || tick.time_msc<=0 ||
      signal.source_tick_time_msc<=0 || signal.source_quote_sequence==0 ||
      signal.source_quote_sequence!=g_quote_sequence ||
      signal_age_msc<0 || signal_age_msc>CfgMaxEntryQuoteAgeMs ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
     {
      SetTradingStatusThrottled("ENTRY_QUOTE_INVALID_"+strategy_id,
                                strategy_id+" entry blocked: the accepted live Bid/Ask snapshot is invalid or the tick signal became stale before submission.",
                                2000);
      return;
     }
   double spread_ticks=TS_PriceToTicks(tick.ask-tick.bid,g_trade_tick_size);
   if(!MathIsValidNumber(spread_ticks) || spread_ticks>InpMaxSpreadTicks)
     {
      SetTradingStatusThrottled("ENTRY_SPREAD_GATE_"+strategy_id,
                                StringFormat("%s entry blocked: spread %.2f trade ticks exceeds this chart's %.2f-tick ceiling.",
                                             strategy_id,spread_ticks,InpMaxSpreadTicks),
                                2000);
      return;
     }

   // Apply the per-strategy attempt cooldown even when subsequent local or
   // account-risk checks deny the order; this avoids hammering the shared
   // reservation ledger on every incoming tick during a persistent denial.
   last_entry_local_ms=monotonic_now;

   datetime now=TimeTradeServer();
   if(now<=0)
      return;
   if(strategy_id=="STR16")
     {
      PlaceStr16Order(magic,signal,tick,now);
      return;
     }
   double stop_loss=0.0,take_profit=0.0;
   bool stops_built=(signal.sl_ticks>0.0 ?
                     BuildModuleStopAndTarget(tick,signal.direction,signal.sl_ticks,
                                              signal.tp_ticks,stop_loss,take_profit) :
                     BuildInitialStopPrice(tick,signal.direction,g_initial_stop_ticks,
                                           stop_loss,take_profit));
   if(!stops_built)
     {
      PrintFormat("%s ENTRY BLOCKED: initial server-side stop could not be built from the current quote and broker stop level.",strategy_id);
      return;
     }

   double risk_budget=g_policy.reference_equity*InpRiskPerTradePercent/100.0;
   if(!MathIsValidNumber(risk_budget) || risk_budget<=0.0)
      return;

   // The lot is sized by the governor inside its locked admission step (one atomic
   // pass with the exact remaining risk and margin budgets; no extra broker
   // calculation on this hot path). requested_volume is only the upper cap.
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(!MathIsValidNumber(point) || point<=0.0)
      return;
   int max_spread_points=(int)MathCeil((InpMaxSpreadTicks*g_trade_tick_size)/point-1e-9);
   if(max_spread_points<1)
      max_spread_points=1;
   int max_quote_age_seconds=(int)MathMax(1.0,MathCeil((double)CfgMaxEntryQuoteAgeMs/1000.0));

   STR1_TradeIntent intent;
   intent.strategy_id=strategy_id;
   intent.strategy_version="0.2.0";
   intent.intent_id=StringFormat("%s_%s_%I64d_%I64u",
                                 strategy_id,_Symbol,tick.time_msc,++g_intent_sequence);
   intent.symbol=_Symbol;
   intent.side=(signal.direction>0 ? STR1_SIDE_BUY : STR1_SIDE_SELL);
   intent.magic_number=magic;
   intent.requested_volume=g_policy.max_order_volume_lots;
   intent.reference_bid=tick.bid;
   intent.reference_ask=tick.ask;
   intent.source_quote_time_msc=tick.time_msc;
   intent.stop_loss_price=stop_loss;
   intent.take_profit_price=take_profit; // 0 for STR1/STR2 (SL + trailing); registry modules may set a server TP.
   intent.max_risk_account_currency=risk_budget;
   intent.max_spread_points=max_spread_points;
   intent.max_quote_age_seconds=max_quote_age_seconds;
   intent.created_at=now;
   intent.expires_at=now+CfgOrderIntentLifetimeSeconds;

   STR1_RiskDecision decision;
   string reason="";
   ulong submit_start_us=GetMicrosecondCount();
   if(!g_governor.EvaluateAndReserve(intent,g_policy,decision,reason))
     {
      SetTradingStatus(strategy_id+" entry denied by account safety checks: "+reason);
      return;
     }

   STR1_ExecutionReport report;
   bool submitted=g_adapter.SubmitMarketOnce(intent,g_policy,decision,g_governor,report,reason);
   ulong send_end_us=GetMicrosecondCount();
   double request_price=(signal.direction>0 ? tick.ask : tick.bid);
   double entry_spread_ticks=TS_PriceToTicks(tick.ask-tick.bid,g_trade_tick_size);
   if(!submitted)
     {
      WriteExecutionLatencyRow(strategy_id,intent.intent_id,"ENTRY","NOT_CONFIRMED",
                               signal.direction,reason,report.trade_retcode,
                               signal.tick_callback_us,signal.signal_local_us,submit_start_us,
                               report.order_check_call_us,report.order_send_call_us,0,
                               request_price,report.fill_price,entry_spread_ticks,
                               report.requested_volume,report.filled_volume);
      last_entry_local_ms=GetTickCount64();
      SetTradingStatus(strategy_id+" order was not confirmed; no automatic retry was made. "+reason);
      return;
     }

   last_entry_local_ms=GetTickCount64();
   pending.active=true;
   pending.strategy_id=strategy_id;
   pending.magic_number=magic;
   pending.direction=signal.direction;
   pending.stop_loss=stop_loss;
   pending.take_profit=take_profit;
   pending.started_ms=GetTickCount64();
   pending.last_poll_ms=0;
   pending.intent=intent;
   pending.policy=g_policy;
   pending.decision=decision;
   pending.tick_callback_us=signal.tick_callback_us;
   pending.signal_local_us=signal.signal_local_us;
   pending.submit_start_us=submit_start_us;
   pending.send_end_us=send_end_us;
   pending.order_check_call_us=report.order_check_call_us;
   pending.order_send_call_us=report.order_send_call_us;
   pending.request_price=request_price;
   pending.fill_price=report.fill_price;
   pending.spread_ticks=entry_spread_ticks;
   PrintFormat("%s TICK ORDER ACCEPTED; NON-BLOCKING POSITION CONFIRMATION STARTED intent=%s timeout=%d sec SL=%.*f TP=%s",
               strategy_id,intent.intent_id,CfgPositionConfirmationTimeoutSeconds,_Digits,stop_loss,
               (take_profit>0.0 ? DoubleToString(take_profit,_Digits) : "NONE"));
  }


// =====================================================================
// STR-16 pending stop-order lifecycle (D14)
// =====================================================================
// Place: governor reserves risk at the ORDER price (EvaluateAndReservePendingStop)
//   -> SUBMITTED -> one OrderSend(TRADE_ACTION_PENDING) with server SL and a
//   server-side expiry backstop -> live order validated against the reservation.
// Rest: trailed toward the market only (SL moves with it; risk unchanged and
//   re-checked before every modify); counts as this chart's exposure.
// Cancel: expiry (HARD), spread cap, session end, entries off, HALT, daily
//   loss, broker-day change, opposing chart position, EA stop.
// Fill: position confirmed with the ordinary post-fill checks against the
//   final order price/SL; then managed as a normal slot position.
// Partial fill: remainder cancelled, chart HALT, reservation UNKNOWN.
// No fill: reservation released only when broker history proves no fill.
// Unproven outcome after CfgSTR16OutcomeProofTimeoutMs: UNKNOWN + HALT.

int Str16SlotIndex(void)
  {
   for(int k=0;k<ArraySize(g_slots);k++)
      if(g_slots[k].id=="STR16")
         return(k);
   return(-1);
  }

double Str16OrderPriceFor(const int direction,const MqlTick &tick)
  {
   if(direction>0)
      return(RoundUpToTick(tick.ask+CfgSTR16OrderOffsetTicks*g_trade_tick_size,g_trade_tick_size,_Digits));
   return(RoundDownToTick(tick.bid-CfgSTR16OrderOffsetTicks*g_trade_tick_size,g_trade_tick_size,_Digits));
  }

double Str16StopFor(const int direction,const double order_price)
  {
   if(direction>0)
      return(RoundDownToTick(order_price-CfgSTR16StopTicks*g_trade_tick_size,g_trade_tick_size,_Digits));
   return(RoundUpToTick(order_price+CfgSTR16StopTicks*g_trade_tick_size,g_trade_tick_size,_Digits));
  }

void PlaceStr16Order(const ulong magic,const SStrategySignal &signal,const MqlTick &tick,const datetime now)
  {
   int direction=signal.direction;
   double order_price=Str16OrderPriceFor(direction,tick);
   double stop=Str16StopFor(direction,order_price);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double risk_budget=g_policy.reference_equity*InpRiskPerTradePercent/100.0;
   if(order_price<=0.0 || stop<=0.0 || point<=0.0 ||
      !MathIsValidNumber(risk_budget) || risk_budget<=0.0)
      return;
   int max_spread_points=(int)MathCeil((InpMaxSpreadTicks*g_trade_tick_size)/point-1e-9);
   if(max_spread_points<1)
      max_spread_points=1;

   STR1_TradeIntent intent;
   intent.strategy_id="STR16";
   intent.strategy_version="0.2.0";
   intent.intent_id=StringFormat("STR16_%s_%I64d_%I64u",_Symbol,tick.time_msc,++g_intent_sequence);
   intent.symbol=_Symbol;
   intent.side=(direction>0 ? STR1_SIDE_BUY : STR1_SIDE_SELL);
   intent.magic_number=magic;
   intent.requested_volume=g_policy.max_order_volume_lots;
   intent.reference_bid=tick.bid;
   intent.reference_ask=tick.ask;
   intent.source_quote_time_msc=tick.time_msc;
   intent.stop_loss_price=stop;
   intent.take_profit_price=0.0;
   intent.max_risk_account_currency=risk_budget;
   intent.max_spread_points=max_spread_points;
   intent.max_quote_age_seconds=(int)MathMax(1.0,MathCeil((double)CfgMaxEntryQuoteAgeMs/1000.0));
   intent.created_at=now;
   intent.expires_at=now+CfgOrderIntentLifetimeSeconds;

   STR1_RiskDecision decision;
   string reason="";
   ulong submit_start_us=GetMicrosecondCount();
   if(!g_governor.EvaluateAndReservePendingStop(intent,g_policy,order_price,decision,reason))
     {
      SetTradingStatus("STR16 order denied by account safety checks: "+reason);
      return;
     }
   STR1_ExecutionReport report;
   datetime backstop=TimeTradeServer()+CfgSTR16BackstopExpirySeconds;
   bool placed=g_adapter.SubmitPendingStopOnce(intent,g_policy,decision,g_governor,order_price,
                                               backstop,report,reason);
   double spread_ticks=TS_PriceToTicks(tick.ask-tick.bid,g_trade_tick_size);
   WriteExecutionLatencyRow("STR16",intent.intent_id,"PENDING_PLACE",(placed ? "PLACED" : "NOT_PLACED"),
                            direction,(placed ? "STOP_ORDER_RESTING" : reason),report.trade_retcode,
                            signal.tick_callback_us,signal.signal_local_us,submit_start_us,
                            report.order_check_call_us,report.order_send_call_us,0,
                            order_price,0.0,spread_ticks,decision.approved_volume,0.0);
   if(!placed)
     {
      // A definitive rejection already released the reservation; an unknown
      // outcome left it UNKNOWN and the orphan scan proves it from history.
      SetTradingStatus("STR16 stop order not placed; no automatic retry was made. "+reason);
      return;
     }
   ZeroMemory(g_str16);
   g_str16.active=true;
   g_str16.orphan=false;
   g_str16.ticket=report.order_ticket;
   g_str16.magic=magic;
   g_str16.direction=direction;
   g_str16.price=order_price;
   g_str16.stop=stop;
   g_str16.placed_quote_msc=tick.time_msc;
   g_str16.placed_local_ms=GetTickCount64();
   g_str16.placed_day=g_tsm_day;
   g_str16.intent_id=intent.intent_id;
   g_str16.intent=intent;
   g_str16.policy=g_policy;
   g_str16.decision=decision;
   g_str16.tick_callback_us=signal.tick_callback_us;
   g_str16.signal_local_us=signal.signal_local_us;
   g_str16.submit_start_us=submit_start_us;
   g_str16.spread_ticks=spread_ticks;
   PrintFormat("STR16 STOP ORDER RESTING intent=%s ticket=%I64u %s stop @ %.*f SL=%.*f lots=%.2f reserved_risk=%.2f %s",
               intent.intent_id,report.order_ticket,(direction>0 ? "BUY" : "SELL"),
               _Digits,order_price,_Digits,stop,decision.approved_volume,decision.reserved_risk,g_currency);
   string vreason="";
   if(OrderSelect(g_str16.ticket) &&
      !g_governor.ValidateRestingPendingOrder(g_str16.intent_id,g_policy,g_str16.ticket,vreason))
     {
      string hr="";
      g_governor.EnableMasterKillSwitch("STR16_RESTING_ORDER_NOT_COVERED",hr);
      RequestStr16Cancel("resting order failed reservation check: "+vreason);
     }
  }

void RequestStr16Cancel(const string why)
  {
   if(!g_str16.active)
      return;
   ulong now_ms=GetTickCount64();
   if(!g_str16.cancel_requested)
     {
      g_str16.cancel_requested=true;
      g_str16.cancel_reason=why;
      PrintFormat("STR16 CANCEL REQUESTED intent=%s ticket=%I64u reason=%s",
                  g_str16.intent_id,g_str16.ticket,why);
     }
   else if(g_str16.last_cancel_ms>0 && now_ms>=g_str16.last_cancel_ms &&
           now_ms-g_str16.last_cancel_ms<CfgSTR16CancelRetryMs)
      return;
   g_str16.last_cancel_ms=now_ms;
   uint rc=0;
   string cr="";
   if(!g_adapter.CancelPendingOnce(g_str16.ticket,rc,cr))
      SetTradingStatusThrottled("STR16_CANCEL_RETRY","STR16 order cancel not yet accepted ("+cr+"); retrying.",5000);
  }

// Returns true with a reason when the resting order must be cancelled.
bool Str16CancelReason(string &why)
  {
   why="";
   int k=Str16SlotIndex();
   if(k<0 || !g_slots[k].enabled) { why="STR-16 switched off"; return(true); }
   if(!InpAllowNewTrades) { why="new trades switched off"; return(true); }
   if(g_governor.IsHaltActive()) { why="chart HALT active"; return(true); }
   if(g_policy_update_required || InpMaintenanceAction!=TS_MAINT_NONE) { why="maintenance active"; return(true); }
   string pr="";
   if(!TradingPermissionsReady(pr)) { why="trading permission lost: "+pr; return(true); }
   if(g_tsm_day!=g_str16.placed_day) { why="broker day changed"; return(true); }
   ulong now_ms=GetTickCount64();
   if(CfgSTR16HardMode)
     {
      long quote_age=g_latest_tick.time_msc-g_str16.placed_quote_msc;
      ulong local_age=(now_ms>=g_str16.placed_local_ms ? now_ms-g_str16.placed_local_ms : 0);
      if(quote_age>CfgSTR16OrderExpiryMs || local_age>(ulong)CfgSTR16OrderExpiryMs+2000)
        { why="order expiry reached"; return(true); }
      double spread=TS_PriceToTicks(g_latest_tick.ask-g_latest_tick.bid,g_trade_tick_size);
      if(!MathIsValidNumber(spread) || spread>ModuleSpreadCapTicks())
        { why="spread above cap"; return(true); }
     }
   string sr="";
   if(!SessionAllowsEntry("STR16",sr)) { why="session closed: "+sr; return(true); }
   string who="";
   if(OppositeChartPositionExists(g_str16.magic,g_str16.direction,who))
     { why="opposing chart position: "+who; return(true); }
   if(g_str16_last_daily_check_ms==0 || now_ms<g_str16_last_daily_check_ms ||
      now_ms-g_str16_last_daily_check_ms>=1000)
     {
      g_str16_last_daily_check_ms=now_ms;
      double daily=0.0;
      string dr="";
      g_str16_daily_blocked=(!g_governor.GetDailyNetPnl(g_policy,daily,dr) ||
                             daily<=-g_policy.max_daily_loss_currency);
     }
   if(g_str16_daily_blocked) { why="daily loss limit reached or unmeasurable"; return(true); }
   return(false);
  }

void TrailStr16Order(void)
  {
   ulong now_ms=GetTickCount64();
   if(g_str16.last_modify_ms>0 && now_ms>=g_str16.last_modify_ms &&
      now_ms-g_str16.last_modify_ms<(ulong)CfgTrailingMinModifyIntervalMs)
      return;
   double desired=Str16OrderPriceFor(g_str16.direction,g_latest_tick);
   double half=0.5*g_trade_tick_size;
   if(desired<=0.0 ||
      (g_str16.direction>0 && desired>=g_str16.price-half) ||
      (g_str16.direction<0 && desired<=g_str16.price+half))
      return; // Only ever moves toward the market.
   double new_stop=Str16StopFor(g_str16.direction,desired);
   g_str16.last_modify_ms=now_ms;
   uint rc=0;
   string mr="";
   if(!g_adapter.ModifyPendingStopOnce(g_str16.intent_id,g_policy,g_governor,g_str16.ticket,
                                       desired,new_stop,rc,mr))
      return; // The previous, covered order stays in force.
   g_str16.price=desired;
   g_str16.stop=new_stop;
   g_str16.modifications++;
   string vr="";
   if(OrderSelect(g_str16.ticket) &&
      !g_governor.ValidateRestingPendingOrder(g_str16.intent_id,g_policy,g_str16.ticket,vr))
     {
      string hr="";
      g_governor.EnableMasterKillSwitch("STR16_MODIFIED_ORDER_NOT_COVERED",hr);
      RequestStr16Cancel("modified order failed reservation check: "+vr);
     }
  }

ulong Str16PositionIdFromHistory(const ulong order_ticket,const datetime since)
  {
   datetime now=TimeTradeServer();
   if(now<=0 || !HistorySelect(since-2,now+86400))
      return(0);
   for(int d=0;d<HistoryDealsTotal();d++)
     {
      ulong deal=HistoryDealGetTicket(d);
      if(deal>0 && (ulong)HistoryDealGetInteger(deal,DEAL_ORDER)==order_ticket)
         return((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID));
     }
   return(0);
  }

void ManageStr16Order(void)
  {
   ReconcileStr16Orphans();
   if(!g_str16.active)
      return;
   ulong now_ms=GetTickCount64();
   bool live=(g_str16.ticket>0 && OrderSelect(g_str16.ticket));
   ulong pticket=0,pid=0;
   ENUM_POSITION_TYPE pside=POSITION_TYPE_BUY;
   datetime popened=0;
   bool has_pos=FindOwnedPosition(_Symbol,g_str16.magic,pticket,pid,pside,popened);

   if(live && has_pos)
     {
      // Partial fill: the remainder is cancelled; the filled part keeps its
      // server SL and normal management; this chart halts for review.
      if(!g_str16.partial_handled)
        {
         g_str16.partial_handled=true;
         string ur="",hr="";
         g_governor.MarkUnknown(g_str16.intent_id,ur,pid);
         g_governor.EnableMasterKillSwitch("STR16_PARTIAL_FILL_REQUIRES_RECONCILIATION",hr);
         PrintFormat("STR16 PARTIAL FILL intent=%s ticket=%I64u position_id=%I64u: remainder cancelled, chart HALT set (%s).",
                     g_str16.intent_id,g_str16.ticket,pid,hr);
         SetTradingStatus("STR16 stop order partially filled. The remainder is being cancelled and this chart is HALTED for review.");
        }
      RequestStr16Cancel("partial fill");
      return;
     }
   if(live)
     {
      g_str16.gone_since_ms=0;
      string why="";
      if(g_str16.orphan || g_str16.partial_handled)
         RequestStr16Cancel(g_str16.orphan ? "recovered order without in-memory intent" : "partial fill");
      else if(g_str16.cancel_requested || Str16CancelReason(why))
         RequestStr16Cancel(g_str16.cancel_requested ? g_str16.cancel_reason : why);
      else
         TrailStr16Order();
      return;
     }

   // The order is no longer working.
   if(g_str16.orphan && g_str16.intent_id=="")
     {
      // Recovered order without any reservation: nothing to release. A
      // position it may have opened is handled by the generic manager.
      g_str16.active=false;
      return;
     }
   if(has_pos)
     {
      if(g_str16.partial_handled || g_str16.orphan)
        {
         if(g_str16.orphan)
           {
            string ur="",hr="";
            g_governor.MarkUnknown(g_str16.intent_id,ur,pid);
            g_governor.EnableMasterKillSwitch("STR16_RECOVERED_ORDER_FILLED_REQUIRES_REVIEW",hr);
            PrintFormat("STR16 RECOVERED ORDER FILLED intent=%s position_id=%I64u: reservation bound, chart HALT set for review.",
                        g_str16.intent_id,pid);
           }
         g_str16.active=false;
         return;
        }
      double fp=g_str16.price,fs=g_str16.stop;
      if(HistoryOrderSelect(g_str16.ticket))
        {
         double hp=HistoryOrderGetDouble(g_str16.ticket,ORDER_PRICE_OPEN);
         double hs=HistoryOrderGetDouble(g_str16.ticket,ORDER_SL);
         if(hp>0.0) fp=hp;
         if(hs>0.0) fs=hs;
        }
      ulong confirmed_id=0;
      string cr="";
      bool ok=g_adapter.ConfirmPositionVisible(g_str16.intent,g_str16.policy,g_str16.decision,
                                               g_governor,confirmed_id,cr,fp,fs);
      double fill=0.0;
      if(PositionSelectByTicket(pticket))
         fill=PositionGetDouble(POSITION_PRICE_OPEN);
      WriteExecutionLatencyRow("STR16",g_str16.intent_id,"ENTRY",(ok ? "FILLED" : "UNKNOWN"),
                               g_str16.direction,(ok ? "STOP_ORDER_FILLED" : cr),0,
                               g_str16.tick_callback_us,g_str16.signal_local_us,g_str16.submit_start_us,
                               0,0,0,fp,fill,g_str16.spread_ticks,
                               g_str16.decision.approved_volume,g_str16.decision.approved_volume);
      if(ok)
        {
         PrintFormat("STR16 STOP ORDER FILLED intent=%s position_id=%I64u order_price=%.*f fill=%.*f SL=%.*f modifications=%d",
                     g_str16.intent_id,confirmed_id,_Digits,fp,_Digits,fill,_Digits,fs,g_str16.modifications);
         SetTradingStatus("");
        }
      else
        {
         string ur="",hr="";
         g_governor.MarkUnknown(g_str16.intent_id,ur,pid);
         g_governor.EnableMasterKillSwitch("STR16_FILL_CONFIRMATION_FAILED",hr);
         PrintFormat("STR16 FILL NOT CONFIRMED intent=%s position_id=%I64u reason=%s; chart HALT set.",
                     g_str16.intent_id,pid,cr);
         SetTradingStatus("STR16 fill could not be confirmed ("+cr+"). This chart is HALTED; the position keeps its server SL and is still managed.");
        }
      g_str16.active=false;
      return;
     }

   // Not working and no position: prove the outcome from broker history.
   string rr="";
   if(g_governor.ReleasePendingNoFill(g_str16.intent_id,g_str16.ticket,rr))
     {
      PrintFormat("STR16 ORDER ENDED WITHOUT FILL intent=%s ticket=%I64u (%s); reservation released.",
                  g_str16.intent_id,g_str16.ticket,
                  (g_str16.cancel_requested ? g_str16.cancel_reason : "expired or removed by the server"));
      WriteExecutionLatencyRow("STR16",g_str16.intent_id,"PENDING_END","NO_FILL",g_str16.direction,
                               (g_str16.cancel_requested ? g_str16.cancel_reason : "SERVER_REMOVED"),0,
                               0,0,0,0,0,0,g_str16.price,0.0,0.0,0.0,0.0);
      g_str16.active=false;
      return;
     }
   // Filled and already closed (e.g. stop hit) before the EA observed it.
   if(HistoryOrderSelect(g_str16.ticket) &&
      (ENUM_ORDER_STATE)HistoryOrderGetInteger(g_str16.ticket,ORDER_STATE)==ORDER_STATE_FILLED)
     {
      ulong hpid=Str16PositionIdFromHistory(g_str16.ticket,g_str16.intent.created_at>0 ?
                                            g_str16.intent.created_at : TimeTradeServer()-86400);
      if(hpid>0)
        {
         string ur="",fr="";
         g_governor.MarkUnknown(g_str16.intent_id,ur,hpid);
         if(g_adapter.ReleaseAfterFlatHistory(g_str16.intent_id,hpid,g_governor,fr))
           {
            PrintFormat("STR16 ORDER FILLED AND CLOSED BEFORE CONFIRMATION intent=%s position_id=%I64u; flat history reconciled.",
                        g_str16.intent_id,hpid);
            g_str16.active=false;
            return;
           }
        }
     }
   if(g_str16.gone_since_ms==0)
      g_str16.gone_since_ms=now_ms;
   if(now_ms>=g_str16.gone_since_ms && now_ms-g_str16.gone_since_ms>CfgSTR16OutcomeProofTimeoutMs)
     {
      string ur="",hr="";
      g_governor.MarkUnknown(g_str16.intent_id,ur);
      g_governor.EnableMasterKillSwitch("STR16_ORDER_OUTCOME_UNPROVEN",hr);
      PrintFormat("STR16 ORDER OUTCOME UNPROVEN intent=%s ticket=%I64u last=%s; reservation kept UNKNOWN and chart HALT set. Review broker history, then use the reconcile maintenance action.",
                  g_str16.intent_id,g_str16.ticket,rr);
      SetTradingStatus("STR16 order outcome could not be proven from broker history. This chart is HALTED; review history and reconcile.");
      g_str16.active=false;
     }
  }

// Adopts STR-16 orders/reservations not tracked in memory (EA restart,
// unknown send outcome): a live order is cancelled and its reservation
// released from history; a reservation whose order already ended is released
// when exactly one historical order proves no fill. Anything else is left to
// the generic orphan HALT and the owner's reconcile maintenance action.
void ReconcileStr16Orphans(void)
  {
   int k=Str16SlotIndex();
   if(k<0)
      return;
   ulong now_ms=GetTickCount64();
   if(g_str16_last_orphan_scan_ms>0 && now_ms>=g_str16_last_orphan_scan_ms &&
      now_ms-g_str16_last_orphan_scan_ms<1000)
      return;
   g_str16_last_orphan_scan_ms=now_ms;
   ulong magic=g_slots[k].magic;
   for(int o=0;o<OrdersTotal();o++)
     {
      ulong t=OrderGetTicket(o);
      if(t==0 || OrderGetString(ORDER_SYMBOL)!=_Symbol || (ulong)OrderGetInteger(ORDER_MAGIC)!=magic)
         continue;
      if(g_str16.active && g_str16.ticket==t)
         continue;
      if(g_str16.active)
        {
         // A second order for this magic must never exist: cancel it, HALT.
         uint rc=0;
         string cr="",hr="";
         g_adapter.CancelPendingOnce(t,rc,cr);
         g_governor.EnableMasterKillSwitch("STR16_UNEXPECTED_SECOND_ORDER",hr);
         PrintFormat("STR16 UNEXPECTED SECOND ORDER ticket=%I64u cancelled (%s); chart HALT set.",t,cr);
         continue;
        }
      STR1_Reservation row;
      string fr="";
      bool has_row=g_governor.FindActiveReservationForPosition(_Symbol,magic,row,fr);
      ZeroMemory(g_str16);
      g_str16.active=true;
      g_str16.orphan=true;
      g_str16.ticket=t;
      g_str16.magic=magic;
      g_str16.direction=((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)==ORDER_TYPE_BUY_STOP ? 1 : -1);
      g_str16.price=OrderGetDouble(ORDER_PRICE_OPEN);
      g_str16.stop=OrderGetDouble(ORDER_SL);
      g_str16.placed_local_ms=now_ms;
      g_str16.placed_day=g_tsm_day;
      g_str16.intent_id=(has_row ? row.intent_id : "");
      g_str16.intent.created_at=(has_row ? row.created_at : 0);
      PrintFormat("STR16 RECOVERED RESTING ORDER ticket=%I64u reservation=%s: cancelling (the signal context is not kept across restarts).",
                  t,(has_row ? row.intent_id : "NONE"));
      RequestStr16Cancel("recovered order after restart or unknown outcome");
      if(!has_row)
        {
         // Nothing to release; once the order is gone stop tracking it.
         g_str16.intent_id="";
        }
      return;
     }
   if(g_str16.active)
     {
      if(g_str16.orphan && g_str16.intent_id=="" && !OrderSelect(g_str16.ticket))
         g_str16.active=false;
      return;
     }
   // Untracked SUBMITTED/UNKNOWN reservation with no order and no position.
   STR1_Reservation row;
   string fr="";
   if(!g_governor.FindActiveReservationForPosition(_Symbol,magic,row,fr) ||
      row.position_identifier!=0 ||
      (row.state!=STR1_RESERVATION_SUBMITTED && row.state!=STR1_RESERVATION_UNKNOWN))
      return;
   ulong pt=0,pid=0;
   ENUM_POSITION_TYPE ps=POSITION_TYPE_BUY;
   datetime po=0;
   if(FindOwnedPosition(_Symbol,magic,pt,pid,ps,po))
      return;
   datetime now=TimeTradeServer();
   if(now<=0 || !HistorySelect(row.created_at-2,now+86400))
      return;
   ulong found=0;
   int count=0;
   for(int h=0;h<HistoryOrdersTotal();h++)
     {
      ulong ho=HistoryOrderGetTicket(h);
      if(ho==0 || HistoryOrderGetString(ho,ORDER_SYMBOL)!=_Symbol ||
         (ulong)HistoryOrderGetInteger(ho,ORDER_MAGIC)!=magic ||
         (datetime)HistoryOrderGetInteger(ho,ORDER_TIME_SETUP)<row.created_at-2)
         continue;
      found=ho;
      count++;
     }
   if(count!=1)
      return;
   string rr="";
   if(g_governor.ReleasePendingNoFill(row.intent_id,found,rr))
      PrintFormat("STR16 RECOVERED RESERVATION RELEASED intent=%s order=%I64u: broker history proves no fill.",
                  row.intent_id,found);
  }

void CheckPendingTradeConfirmation(SPendingTradeConfirmation &pending)
  {
   if(!pending.active)
      return;

   ulong now_ms=GetTickCount64();
   if(pending.last_poll_ms>0 && now_ms>=pending.last_poll_ms &&
      now_ms-pending.last_poll_ms<100)
      return;
   pending.last_poll_ms=now_ms;

   ulong position_identifier=0;
   string reason="";
   if(g_adapter.ConfirmPositionVisible(pending.intent,pending.policy,
                                       pending.decision,g_governor,
                                       position_identifier,reason))
     {
      PrintFormat("%s POSITION CONFIRMED intent=%s symbol=%s side=%s magic=%I64u position_id=%I64u lots=%.2f server_SL=%.*f server_TP=%s",
                  pending.strategy_id,pending.intent.intent_id,_Symbol,
                  (pending.direction>0 ? "BUY" : "SELL"),
                  pending.magic_number,position_identifier,
                  pending.decision.approved_volume,
                  _Digits,pending.stop_loss,(pending.take_profit>0.0 ? "SET" : "NONE"));
      ulong visible_us=GetMicrosecondCount();
      WriteExecutionLatencyRow(pending.strategy_id,pending.intent.intent_id,"ENTRY","FILLED",
                               pending.direction,"POSITION_CONFIRMED",0,
                               pending.tick_callback_us,pending.signal_local_us,pending.submit_start_us,
                               pending.order_check_call_us,pending.order_send_call_us,
                               (visible_us>=pending.send_end_us ? visible_us-pending.send_end_us : 0),
                               pending.request_price,pending.fill_price,pending.spread_ticks,
                               pending.decision.approved_volume,pending.decision.approved_volume);
      pending.active=false;
      SetTradingStatus("");
      return;
     }

   ulong timeout_ms=(ulong)CfgPositionConfirmationTimeoutSeconds*1000;
   ulong elapsed_ms=(now_ms>=pending.started_ms ? now_ms-pending.started_ms : 0);
   if(reason=="POSITION_NOT_VISIBLE_YET" && elapsed_ms<timeout_ms)
      return;

   string state_reason="",halt_reason="";
   bool unknown_saved=g_governor.MarkUnknown(pending.intent.intent_id,
                                              state_reason,position_identifier);
   bool halt_saved=g_governor.EnableMasterKillSwitch(
                      "DUAL_EA_FILL_CONFIRMATION_NOT_COMPLETED",halt_reason);
   WriteExecutionLatencyRow(pending.strategy_id,pending.intent.intent_id,"ENTRY","UNKNOWN",
                            pending.direction,(reason!="" ? reason : "POSITION_CONFIRMATION_TIMEOUT"),0,
                            pending.tick_callback_us,pending.signal_local_us,pending.submit_start_us,
                            pending.order_check_call_us,pending.order_send_call_us,0,
                            pending.request_price,pending.fill_price,pending.spread_ticks,
                            pending.decision.approved_volume,0.0);
   PrintFormat("%s FILL REQUIRES MANUAL RECONCILIATION intent=%s position_id=%I64u reason=%s unknown_saved=%s state_reason=%s halt_saved=%s halt_reason=%s",
               pending.strategy_id,pending.intent.intent_id,position_identifier,
               (reason!="" ? reason : "POSITION_CONFIRMATION_TIMEOUT"),
               (unknown_saved ? "true" : "false"),state_reason,
               (halt_saved ? "true" : "false"),halt_reason);
   pending.active=false;
   SetTradingStatus(pending.strategy_id+" fill is UNKNOWN and the account is HALTED. Inspect the actual MT5 position and server-side SL/TP; do not assume protection is attached or correct. Manually close if either protective level is missing or wrong; do not retry.");
  }

void CheckPendingTradeConfirmations(void)
  {
   CheckPendingTradeConfirmation(g_str01_pending_confirmation);
   CheckPendingTradeConfirmation(g_str02_pending_confirmation);
   for(int k=0;k<ArraySize(g_slots);k++)
      CheckPendingTradeConfirmation(g_slots[k].pending);
  }

void TryUpdateTrailingStop(const string strategy_id,const ulong magic,
                            ulong &last_attempt_ms,string &last_trailing_error,
                            const double trail_start_ticks,const double trail_distance_ticks,
                            const bool trail_always=false)
  {
   if(trail_start_ticks<0.0 || trail_distance_ticks<=0.0)
      return; // This strategy does not trail (it keeps its server SL/TP).
   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   if(!FindOwnedPosition(_Symbol,magic,ticket,position_identifier,side,opened_at))
      return;

   ulong monotonic_now=GetTickCount64();
   if(last_attempt_ms>0 && monotonic_now>=last_attempt_ms &&
      monotonic_now-last_attempt_ms<(ulong)CfgTrailingMinModifyIntervalMs)
      return;
   if(!PositionSelectByTicket(ticket))
      return;

   // Trailing modifies an existing position only. It is deliberately allowed
   // while this chart's new-entry switch is OFF or its instance HALT is active, but still
   // requires the terminal, chart and broker to permit trade modifications.
   string permission_reason="";
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      permission_reason="TERMINAL_DISCONNECTED";
   else if(MQLInfoInteger(MQL_TESTER))
      permission_reason="STRATEGY_TESTER_NOT_ALLOWED";
   else if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
      permission_reason="TICKMILL_DEMO_ACCOUNT_REQUIRED";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      permission_reason="TERMINAL_ALGO_TRADING_DISABLED";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      permission_reason="CHART_EA_TRADE_PERMISSION_DISABLED";
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
           !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      permission_reason="BROKER_ACCOUNT_TRADE_PERMISSION_DISABLED";
   if(permission_reason!="")
     {
      if(last_trailing_error!="TRAILING_PERMISSION_"+permission_reason)
        {
         last_trailing_error="TRAILING_PERMISSION_"+permission_reason;
         PrintFormat("%s TRAILING STOP NOT UPDATED ticket=%I64u reason=%s; the existing broker-side SL remains in force.",
                     strategy_id,ticket,permission_reason);
        }
      return;
     }

   MqlTick tick;
   ZeroMemory(tick);
   if(!SymbolInfoTick(_Symbol,tick) ||
      tick.time<=0 || tick.time_msc<=0 ||
      !MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid<=0.0 || tick.ask<tick.bid)
      return;
   datetime server_now=TimeTradeServer();
   // TimeTradeServer is only second-resolution. Do not compare it directly
   // with tick.time_msc (that would appear negative for fresh sub-second ticks).
   long quote_age_seconds=(long)server_now-(long)tick.time;
   if(server_now<=0 || quote_age_seconds<0 || quote_age_seconds>1)
      return;

   if(!PositionSelectByTicket(ticket) ||
      PositionGetString(POSITION_SYMBOL)!=_Symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=magic ||
      (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=position_identifier)
      return;

   double open_price=PositionGetDouble(POSITION_PRICE_OPEN);
   double current_sl=PositionGetDouble(POSITION_SL);
   double current_tp=PositionGetDouble(POSITION_TP);
   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freeze_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   if(!MathIsValidNumber(open_price) || !MathIsValidNumber(current_sl) ||
      !MathIsValidNumber(current_tp) || tick_size<=0.0 || point<=0.0 ||
      current_sl<=0.0)
     {
      if(last_trailing_error!="INITIAL_SERVER_STOP_MISSING_OR_METADATA_INVALID")
        {
         last_trailing_error="INITIAL_SERVER_STOP_MISSING_OR_METADATA_INVALID";
         PrintFormat("%s TRAILING STOP BLOCKED: position must retain a valid initial server-side SL; ticket=%I64u",
                     strategy_id,ticket);
        }
      return;
     }

   double profit_ticks=0.0;
   double proposed_sl=0.0;
   double minimum_distance=((double)MathMax(stops_level,freeze_level)+1.0)*point;
   if(side==POSITION_TYPE_BUY)
     {
      profit_ticks=TS_PriceToTicks(tick.bid-open_price,tick_size);
      if(!trail_always && profit_ticks<trail_start_ticks)
         return;
      double desired=tick.bid-trail_distance_ticks*tick_size;
      double broker_limit=tick.bid-minimum_distance;
      proposed_sl=RoundDownToTick(MathMin(desired,broker_limit),tick_size,digits);
      if((!trail_always && proposed_sl<=open_price) ||
         proposed_sl<=current_sl+CfgTrailingStepTicks*tick_size-1e-9 ||
         proposed_sl>=tick.bid-minimum_distance+tick_size*0.1)
         return;
     }
   else
     {
      profit_ticks=TS_PriceToTicks(open_price-tick.ask,tick_size);
      if(!trail_always && profit_ticks<trail_start_ticks)
         return;
      double desired=tick.ask+trail_distance_ticks*tick_size;
      double broker_limit=tick.ask+minimum_distance;
      proposed_sl=RoundUpToTick(MathMax(desired,broker_limit),tick_size,digits);
      if((!trail_always && proposed_sl>=open_price) ||
         proposed_sl>=current_sl-CfgTrailingStepTicks*tick_size+1e-9 ||
         proposed_sl<=tick.ask+minimum_distance-tick_size*0.1)
         return;
     }

   // Never widen/remove an existing SL or add a fixed TP. The broker validates
   // stop/freeze rules; the returned position is read back before declaring OK.
   MqlTradeRequest request;
   MqlTradeResult result;
   ZeroMemory(request);
   ZeroMemory(result);
   request.action=TRADE_ACTION_SLTP;
   request.position=ticket;
   request.symbol=_Symbol;
   request.magic=magic;
   request.sl=proposed_sl;
   request.tp=current_tp;

   last_attempt_ms=monotonic_now;
   ResetLastError();
   bool sent=OrderSend(request,result);
   int send_error=GetLastError();
   if(!sent || result.retcode!=TRADE_RETCODE_DONE)
     {
      string error_code="TRAILING_MODIFY_REJECTED_"+(string)result.retcode+"_ERR_"+(string)send_error;
      if(error_code!=last_trailing_error)
        {
         last_trailing_error=error_code;
         PrintFormat("%s TRAILING STOP MODIFY NOT CONFIRMED ticket=%I64u current_sl=%.*f requested_sl=%.*f retcode=%u error=%d comment=%s",
                     strategy_id,ticket,_Digits,current_sl,_Digits,proposed_sl,
                     result.retcode,send_error,result.comment);
        }
      return;
     }

   if(!PositionSelectByTicket(ticket))
     {
      PrintFormat("%s TRAILING MODIFY SENT BUT POSITION COULD NOT BE RESELECTED ticket=%I64u; inspect the terminal position and server SL.",
                  strategy_id,ticket);
      return;
     }
   double verified_sl=PositionGetDouble(POSITION_SL);
   double verified_tp=PositionGetDouble(POSITION_TP);
   if(MathAbs(verified_sl-proposed_sl)>tick_size*0.51 ||
      MathAbs(verified_tp-current_tp)>tick_size*0.51)
     {
      PrintFormat("%s TRAILING MODIFY NOT VERIFIED ticket=%I64u requested_sl=%.*f actual_sl=%.*f requested_tp=%.*f actual_tp=%.*f",
                  strategy_id,ticket,_Digits,proposed_sl,_Digits,verified_sl,
                  _Digits,current_tp,_Digits,verified_tp);
      return;
     }
   last_trailing_error="";
   PrintFormat("%s TRAILING STOP UPDATED ticket=%I64u side=%s profit_ticks=%.2f old_sl=%.*f new_sl=%.*f tp=%.*f",
               strategy_id,ticket,(side==POSITION_TYPE_BUY ? "BUY" : "SELL"),
               profit_ticks,_Digits,current_sl,_Digits,verified_sl,_Digits,verified_tp);
  }

void UpdateTrailingStopsForChart(void)
  {
   // These calls intentionally do not require a VISIBLE ledger state. An
   // identified UNKNOWN fill is still eligible for risk-reducing stop tightening.
   TryUpdateTrailingStop("STR1",g_str01_magic_number,g_last_str01_trail_attempt_ms,
                         g_str01_trailing_error,InpTrailStartTicks,InpTrailDistanceTicks);
   TryUpdateTrailingStop("STR2",g_str02_magic_number,g_last_str02_trail_attempt_ms,
                         g_str02_trailing_error,InpTrailStartTicks,InpTrailDistanceTicks);
   UpdateTrailingStopsForModules();
  }

bool IsAdverseTickReversal(const int position_direction,const SFeatureSnapshot &features,
                           string &reason)
  {
   reason="";
   if(position_direction!=1 && position_direction!=-1)
     {
      reason="INVALID_POSITION_DIRECTION";
      return(false);
     }
   if(!features.valid || features.latest_time_msc<=0 ||
      features.latest_time_msc!=g_latest_tick.time_msc ||
      features.lookback_elapsed_ms<=0 ||
      features.lookback_elapsed_ms>CfgReversalExitMaxFeatureHorizonMs)
     {
      reason="REVERSAL_FEATURES_INVALID_OR_STALE";
      return(false);
     }
   if(features.spread_ticks>CfgReversalExitMaxSpreadTicks ||
      features.max_intertick_gap_ms>CfgReversalExitMaxIntertickGapMs)
     {
      reason="REVERSAL_TICK_QUALITY_GATE";
      return(false);
     }
   double adverse_displacement_ticks=-(double)position_direction*features.displacement_ticks;
   double adverse_velocity_ticks_per_second=-(double)position_direction*features.velocity_ticks_per_second;
   if(!MathIsValidNumber(adverse_displacement_ticks) ||
      !MathIsValidNumber(adverse_velocity_ticks_per_second) ||
      !MathIsValidNumber(features.directional_persistence))
     {
      reason="REVERSAL_FEATURE_VALUE_INVALID";
      return(false);
     }
   if(adverse_displacement_ticks<CfgReversalExitMinAdverseDisplacementTicks ||
      adverse_velocity_ticks_per_second<CfgReversalExitMinAdverseVelocityTicksPerSecond ||
      features.directional_persistence<CfgReversalExitMinDirectionalPersistence)
     {
      reason="REVERSAL_CONFIRMATION_THRESHOLDS_NOT_MET";
      return(false);
     }
   reason=StringFormat("ADVERSE_TICK_DISPLACEMENT=%.2f; ADVERSE_VELOCITY=%.2f ticks/sec; PERSISTENCE=%.2f",
                       adverse_displacement_ticks,adverse_velocity_ticks_per_second,
                       features.directional_persistence);
   return(true);
  }

void UpdateTickReversalExitSignals(void)
  {
   if(!InpExitOnReversal)
      return;
   if(g_last_tick_callback_us==0 || GetMicrosecondCount()<g_last_tick_callback_us ||
      (GetMicrosecondCount()-g_last_tick_callback_us)/1000>(ulong)CfgMaxEntryQuoteAgeMs)
      return;
   SFeatureSnapshot reversal_features;
   if(!g_feature_engine.Calculate(g_tick_buffer,CfgReversalExitLookbackChanges,
                                  g_trade_tick_size,reversal_features))
      return;

   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   bool has_str1=FindOwnedPosition(_Symbol,g_str01_magic_number,ticket,position_identifier,side,opened_at);
   if(has_str1 && !g_str01_reversal_exit_latched)
     {
      string reason="";
      int direction=(side==POSITION_TYPE_BUY ? 1 : -1);
      if(IsAdverseTickReversal(direction,reversal_features,reason))
        {
         g_str01_reversal_exit_latched=true;
         g_str01_reversal_exit_reason=reason;
         PrintFormat("STR1 TICK REVERSAL CONFIRMED ticket=%I64u side=%s details=%s; durable reservation validation is required before the close request.",
                     ticket,(direction>0 ? "BUY" : "SELL"),reason);
        }
     }

   ticket=0; position_identifier=0; opened_at=0;
   bool has_str2=FindOwnedPosition(_Symbol,g_str02_magic_number,ticket,position_identifier,side,opened_at);
   if(has_str2 && !g_str02_reversal_exit_latched)
     {
      string reason="";
      int direction=(side==POSITION_TYPE_BUY ? 1 : -1);
      if(IsAdverseTickReversal(direction,reversal_features,reason))
        {
         g_str02_reversal_exit_latched=true;
         g_str02_reversal_exit_reason=reason;
         PrintFormat("STR2 TICK REVERSAL CONFIRMED ticket=%I64u side=%s details=%s; durable reservation validation is required before the close request.",
                     ticket,(direction>0 ? "BUY" : "SELL"),reason);
        }
     }
  }

void ManageStrategyPosition(const string strategy_id,const ulong magic,
                            const SStrategySignal &signal,const int max_hold_seconds,
                            const int max_quote_age_seconds,
                            ulong &last_reservation_check_ms,string &last_manager_error,
                            SPendingTradeConfirmation &pending,const bool force_exit_check,
                            bool &reversal_latched,string &reversal_reason)
  {
   ulong ticket=0,position_identifier=0;
   ENUM_POSITION_TYPE side=POSITION_TYPE_BUY;
   datetime opened_at=0;
   bool has_position=FindOwnedPosition(_Symbol,magic,ticket,position_identifier,side,opened_at);
   datetime now=TimeTradeServer();
   if(now<=0)
      return;
   ulong monotonic_now=GetTickCount64();
   if(last_reservation_check_ms>0 && monotonic_now>=last_reservation_check_ms)
     {
      ulong minimum_interval_ms=(force_exit_check ? (ulong)CfgReversalExitRetryIntervalMs :
                                 (has_position ? (ulong)1000 : (ulong)5000));
      if(monotonic_now-last_reservation_check_ms<minimum_interval_ms)
         return; // Fast bounded checks after reversal; normal ledger polling remains throttled.
     }
   last_reservation_check_ms=monotonic_now;

   STR1_Reservation reservation;
   string reason="";
   bool has_reservation=g_governor.FindActiveReservationForPosition(_Symbol,magic,
                                                                     reservation,reason);
   if(!has_reservation && reason!="")
     {
      if(!has_position)
        {
         if(last_manager_error!=reason)
            PrintFormat("%s RESERVATION RECONCILIATION DEFERRED (no owned position): %s",
                        strategy_id,reason);
         last_manager_error=reason;
         return;
        }
      if(last_manager_error!=reason)
         PrintFormat("%s POSITION MANAGEMENT PAUSED: this chart's reservation ledger unavailable: %s",
                     strategy_id,reason);
      last_manager_error=reason;
      SetTradingStatus(strategy_id+" position safety check paused; broker-side SL/TP remain untouched. "+reason);
      return;
     }

   if(last_manager_error!="" && !has_position &&
      StringFind(g_last_trading_status,strategy_id+" position safety check paused")==0)
      SetTradingStatus("");

   if(!has_position)
     {
      if(has_reservation && reservation.position_identifier==0 &&
         (reservation.state==STR1_RESERVATION_SUBMITTED ||
          reservation.state==STR1_RESERVATION_UNKNOWN))
        {
         // A request awaiting its configured asynchronous confirmation is not
         // an orphan. Only a durable reservation with no in-memory pending
         // confirmation (e.g. after terminal restart) raises the account HALT.
         if(pending.active && pending.intent.intent_id==reservation.intent_id)
            return;
         // D14: a resting STR-16 stop order (or one whose outcome is being
         // proven from broker history) is tracked by ManageStr16Order.
         if(strategy_id=="STR16" && g_str16.active && g_str16.intent_id==reservation.intent_id)
            return;
         string unconfirmed="This strategy has a SUBMITTED/UNKNOWN reservation without a broker position ID. This chart instance is halted; review broker history and reconcile this instance before allowing new entries.";
         if(last_manager_error!=unconfirmed)
           {
            PrintFormat("%s UNCONFIRMED SUBMISSION REQUIRES THIS CHART'S HALT AND RECONCILIATION intent=%s state=%d",
                        strategy_id,reservation.intent_id,(int)reservation.state);
            string halt_reason="";
            bool halt_set=g_governor.EnableMasterKillSwitch(
                             "UNCONFIRMED_SUBMISSION_REQUIRES_OPERATOR_REVIEW",halt_reason);
            PrintFormat("%s ORPHAN SUBMISSION INSTANCE HALT: persisted=%s reason=%s",
                        strategy_id,(halt_set ? "YES" : "NO"),halt_reason);
            if(halt_set)
               last_manager_error=unconfirmed;
           }
         SetTradingStatusThrottled("UNCONFIRMED_SUBMISSION_"+strategy_id,
                                   strategy_id+": "+unconfirmed,30000);
         return;
        }
      last_manager_error="";
      if(!has_reservation)
        {
         // Flat with no remaining reservation: the close lifecycle is reconciled.
         reversal_latched=false;
         reversal_reason="";
        }
      if(has_reservation && reservation.position_identifier>0 &&
         (reservation.state==STR1_RESERVATION_VISIBLE ||
          reservation.state==STR1_RESERVATION_CLOSING ||
          reservation.state==STR1_RESERVATION_UNKNOWN))
        {
         string release_reason="";
         if(g_adapter.ReleaseAfterFlatHistory(reservation.intent_id,
                                              reservation.position_identifier,
                                              g_governor,release_reason))
           {
            PrintFormat("%s FLAT HISTORY RECONCILED intent=%s",
                        strategy_id,reservation.intent_id);
            // Keep new entries paused until the durable reservation is released.
            reversal_latched=false;
            reversal_reason="";
           }
         else if(release_reason!="")
            PrintFormat("%s FLAT HISTORY PENDING intent=%s reason=%s",
                        strategy_id,reservation.intent_id,release_reason);
        }
      return;
     }

   if(!has_reservation || reservation.position_identifier==0 ||
      reservation.position_identifier!=position_identifier)
     {
      string unmatched="OWNED_POSITION_WITHOUT_MATCHING_RESERVATION";
      if(last_manager_error!=unmatched)
         PrintFormat("%s OWNED POSITION HAS NO MATCHING DURABLE RESERVATION symbol=%s magic=%I64u position_id=%I64u. Keep server SL/TP; investigate manually.",
                     strategy_id,_Symbol,magic,position_identifier);
      last_manager_error=unmatched;
      SetTradingStatusThrottled("UNMATCHED_POSITION_"+strategy_id,
                                strategy_id+" position has no matching record on this chart; it keeps its broker stop-loss. Check the Experts log.",
                                30000);
      return;
     }
   last_manager_error="";

   if(reservation.state==STR1_RESERVATION_CLOSING)
     {
      // Never send a second close while the first outcome is unresolved. If
      // the close was accepted but the position is still open after the
      // confirmation timeout (for example an IOC close that the broker
      // reported as complete but left volume open), latch this chart's HALT
      // so the remaining exposure is not silently left unmanaged.
      if(reservation.updated_at>0 && now>reservation.updated_at &&
         now-reservation.updated_at>CfgCloseConfirmationTimeoutSeconds)
        {
         string stuck="CLOSE_ACCEPTED_BUT_POSITION_STILL_OPEN";
         if(last_manager_error!=stuck)
           {
            string halt_reason="";
            bool halt_set=g_governor.EnableMasterKillSwitch("CLOSE_NOT_CONFIRMED_POSITION_STILL_OPEN",halt_reason);
            PrintFormat("%s CLOSE NOT CONFIRMED: position_id=%I64u is still open %d s after the close request. This chart is HALTED (persisted=%s %s). The position keeps its broker stop-loss. Close it manually if appropriate, then run 'Reconcile' and 'Clear this chart's emergency stop'.",
                        strategy_id,position_identifier,(int)(now-reservation.updated_at),
                        (halt_set ? "YES" : "NO"),halt_reason);
            last_manager_error=stuck;
           }
         SetTradingStatusThrottled("CLOSE_NOT_CONFIRMED_"+strategy_id,
                                   strategy_id+" close was not confirmed and the position is still open. This chart is HALTED; review the position manually.",
                                   30000);
        }
      return;
     }
   if(reservation.state!=STR1_RESERVATION_VISIBLE &&
      !(g_overall_loss_limit_triggered &&
        reservation.state==STR1_RESERVATION_UNKNOWN))
      return; // Only the overall-loss emergency may close a durably identified UNKNOWN position.

   bool time_exit=(opened_at>0 && now>opened_at &&
                   now-opened_at>(long)max_hold_seconds);
   bool opposite_signal_exit=(signal.active &&
                              ((side==POSITION_TYPE_BUY && signal.direction<0) ||
                               (side==POSITION_TYPE_SELL && signal.direction>0)));
   bool tick_reversal_exit=reversal_latched;
   if(!time_exit && !opposite_signal_exit && !tick_reversal_exit)
      return;

   STR1_ExecutionReport report;
   string close_reason="";
   string exit_trigger=(time_exit ? "MAX_HOLD" :
                        (tick_reversal_exit ? "TICK_REVERSAL_CONFIRMED" : "OPPOSITE_SIGNAL"));
   ulong exit_decision_us=GetMicrosecondCount();
   MqlTick exit_tick=g_latest_tick;
   double exit_request_price=(side==POSITION_TYPE_BUY ? exit_tick.bid : exit_tick.ask);
   bool close_accepted=g_adapter.CloseOwnedPositionOnce(reservation.intent_id,g_policy,_Symbol,magic,
                                                        ticket,(ulong)CfgMaxEntryDeviationPoints,
                                                        max_quote_age_seconds,
                                                        g_governor,report,close_reason);
   WriteExecutionLatencyRow(strategy_id,reservation.intent_id,"EXIT",
                            (close_accepted ? "ACCEPTED" : "NOT_CONFIRMED"),
                            (side==POSITION_TYPE_BUY ? -1 : 1),
                            (close_accepted ? exit_trigger : exit_trigger+":"+close_reason),
                            report.trade_retcode,g_last_tick_callback_us,exit_decision_us,
                            exit_decision_us,0,report.order_send_call_us,0,
                            exit_request_price,report.fill_price,
                            TS_PriceToTicks(exit_tick.ask-exit_tick.bid,g_trade_tick_size),
                            report.requested_volume,report.filled_volume);
   if(close_accepted)
      PrintFormat("%s EXIT REQUEST ACCEPTED intent=%s ticket=%I64u reason=%s",
                  strategy_id,reservation.intent_id,ticket,exit_trigger);
   else
      PrintFormat("%s EXIT NOT CONFIRMED intent=%s state=%d reason=%s",
                  strategy_id,reservation.intent_id,(int)report.state,close_reason);
  }

void ManageAllStrategyPositions(void)
  {
   int max_quote_age_seconds=(int)MathMax(1.0,MathCeil((double)CfgMaxEntryQuoteAgeMs/1000.0));
   ManageStrategyPosition("STR1",g_str01_magic_number,g_str01_signal,
                          InpMaxHoldSeconds,max_quote_age_seconds,
                          g_last_str01_reservation_check_ms,g_str01_last_manager_error,
                          g_str01_pending_confirmation,g_str01_reversal_exit_latched,
                          g_str01_reversal_exit_latched,g_str01_reversal_exit_reason);
   ManageStrategyPosition("STR2",g_str02_magic_number,g_str02_signal,
                          InpMaxHoldSeconds,max_quote_age_seconds,
                          g_last_str02_reservation_check_ms,g_str02_last_manager_error,
                          g_str02_pending_confirmation,g_str02_reversal_exit_latched,
                          g_str02_reversal_exit_latched,g_str02_reversal_exit_reason);
   for(int k=0;k<ArraySize(g_slots);k++)
      ManageStrategyPosition(g_slots[k].id,g_slots[k].magic,g_slots[k].signal,
                             g_slots[k].max_hold_seconds,max_quote_age_seconds,
                             g_slots[k].last_reservation_check_ms,g_slots[k].last_manager_error,
                             g_slots[k].pending,g_slots[k].reversal_latched,
                             g_slots[k].reversal_latched,g_slots[k].reversal_reason);
  }

int OnInit(void)
  {
   g_policy_update_required=false;
   g_policy_update_message="";
   g_overall_loss_baseline_time=0;
   g_last_overall_loss_check_ms=0;
   g_overall_loss_net_pnl=0.0;
   g_overall_loss_check_ready=false;
   g_overall_loss_limit_triggered=false;
   g_overall_loss_check_error="";
   g_maintenance_action_message="";
   g_status_throttle_key="";
   g_status_throttle_last_ms=0;
   ZeroMemory(g_str01_pending_confirmation);
   ZeroMemory(g_str02_pending_confirmation);
   string input_error="";
   if(!ValidInputs(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!IsSupportedSymbol(_Symbol))
     {
      PrintFormat("DUAL EA INIT FAILED: chart symbol '%s' is not supported. Use the exact Tickmill Market Watch EURUSD or XAUUSD symbol.",
                  _Symbol);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(!ResolveInitialStopTicks(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(MQLInfoInteger(MQL_TESTER))
     {
      Print("DUAL EA INIT FAILED: this first build is for a connected Tickmill DEMO terminal, not Strategy Tester.");
      return(INIT_FAILED);
     }

   g_company=AccountInfoString(ACCOUNT_COMPANY);
   g_server=AccountInfoString(ACCOUNT_SERVER);
   g_currency=AccountInfoString(ACCOUNT_CURRENCY);
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO ||
      StringFind(g_company,"Tickmill")<0 || g_server!="Tickmill-Demo")
     {
      PrintFormat("DUAL EA INIT FAILED: Tickmill-Demo account required. company=%s server=%s mode=%d",
                  g_company,g_server,(int)AccountInfoInteger(ACCOUNT_TRADE_MODE));
      return(INIT_FAILED);
     }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("DUAL EA INIT FAILED: a hedging account is required so STR-01 and STR-02 can own separate positions on the same symbol.");
      return(INIT_FAILED);
     }
   if(!ResolveChartInstanceIdentity(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_PARAMETERS_INCORRECT);
     }
   // Acquire the exclusive instance lease before touching any persistent
   // ledger, policy, legacy migration or HALT state. A duplicate identity
   // must not mutate the state owned by the already-running chart.
   if(!AcquireChartInstanceLease(input_error))
     {
      PrintFormat("DUAL EA INIT FAILED: %s",input_error);
      return(INIT_FAILED);
     }
   ResetLastError();
   if(!SymbolSelect(_Symbol,true))
     {
      PrintFormat("DUAL EA INIT FAILED: could not select chart symbol %s in Market Watch, error=%d",
                  _Symbol,GetLastError());
      return(INIT_FAILED);
     }

   g_trade_tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(!MathIsValidNumber(g_trade_tick_size) || g_trade_tick_size<=0.0)
     {
      Print("DUAL EA INIT FAILED: broker trade tick size is unavailable.");
      return(INIT_FAILED);
     }

   // Report the exact per-symbol execution contract before any signal exists.
   // This makes a broker-mode incompatibility visible at attach time instead
   // of leaving the owner to wait for a candidate before seeing the blocker.
   long symbol_execution_mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE);
   long symbol_filling_modes=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   bool market_execution=(symbol_execution_mode==SYMBOL_TRADE_EXECUTION_MARKET);
   bool fok_available=((symbol_filling_modes & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK);
   bool ioc_available=((symbol_filling_modes & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC);
   ENUM_ORDER_TYPE_FILLING selected_fill_mode=ORDER_FILLING_FOK;
   bool pre_fill_deviation_enforced=false;
   string preflight_reason="";
   bool entry_execution_compatible=g_adapter.GetSupportedFillMode(
      _Symbol,selected_fill_mode,pre_fill_deviation_enforced,preflight_reason);
   string selected_fill_name=(entry_execution_compatible ?
                             (selected_fill_mode==ORDER_FILLING_IOC ? "IOC" : "FOK") :
                             "UNSUPPORTED");
   PrintFormat("BROKER SYMBOL PREFLIGHT: symbol=%s execution_mode=%d filling_modes=%d FOK_available=%s IOC_available=%s selected_fill=%s pre_fill_deviation_enforced=%s post_fill_deviation_guard=YES entry_compatible=%s",
               _Symbol,(int)symbol_execution_mode,(int)symbol_filling_modes,
               (fok_available ? "YES" : "NO"),
               (ioc_available ? "YES" : "NO"),
               selected_fill_name,
               (pre_fill_deviation_enforced ? "YES" : "NO"),
               (entry_execution_compatible ? "YES" : "NO"));
   if(market_execution && entry_execution_compatible &&
      selected_fill_mode==ORDER_FILLING_IOC)
      Print("BROKER SYMBOL EXECUTION NOTE: Market Execution uses broker-supported IOC because FOK is unavailable. IOC may partially fill; a partial entry or close remains UNKNOWN, latches this chart instance's HALT and requires operator reconciliation for this instance. No automatic retry or silent resizing is performed. Verify the server-side initial SL; no fixed TP is sent.");
   else if(market_execution && entry_execution_compatible)
      Print("BROKER SYMBOL EXECUTION NOTE: Market Execution uses broker-supported FOK. The broker chooses the fill price; this chart's entry-deviation guard is checked after execution and is not a guaranteed pre-fill cap. Any post-fill price/risk breach triggers persistent HALT and manual reconciliation; the server-side initial SL must be present.");
   else if(!entry_execution_compatible)
      PrintFormat("BROKER SYMBOL ENTRY BLOCK: %s",preflight_reason);

   if(!g_tick_buffer.Init(CfgTickBufferCapacity))
     {
      PrintFormat("DUAL EA INIT FAILED: could not allocate the requested tick buffer (%d points).",
                  CfgTickBufferCapacity);
      return(INIT_FAILED);
     }
   g_tick_cursor.Init(CfgCursorGroupLimit);
   if(ArrayResize(g_tick_copy,0)!=0)
     {
      Print("DUAL EA INIT FAILED: tick-history batch array could not be reset.");
      return(INIT_FAILED);
     }
   ZeroMemory(g_latest_tick);
   ResetSTR02TickSetup();

   string reason="";
   if((InpMaintenanceAction==TS_MAINT_LEGACY_RECONCILE) ||
      (InpMaintenanceAction==TS_MAINT_LEGACY_CLEAR_HALT) ||
      (InpMaintenanceAction==TS_MAINT_LEGACY_AUDIT))
     {
      if(InpAllowNewTrades || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        {
         Print("LEGACY MIGRATION BLOCKED: turn OFF this chart's 'Allow NEW trades on this chart' input and the MT5 global Algo Trading button before running legacy account reconciliation.");
         return(INIT_FAILED);
        }
      string legacy_reason="";
      bool legacy_init_ok=(InpMaintenanceAction==TS_MAINT_LEGACY_AUDIT ?
                           g_legacy_governor.InitLegacyAuditOnly(legacy_reason) :
                           g_legacy_governor.Init(legacy_reason));
      if(!legacy_init_ok)
        {
         PrintFormat("LEGACY MIGRATION FAILED: old account ledger could not be opened: %s",legacy_reason);
         return(INIT_FAILED);
        }
      if(InpMaintenanceAction==TS_MAINT_LEGACY_AUDIT)
        {
         string audit_report="",audit_reason="";
         if(g_legacy_governor.AuditLegacyMigrationState(audit_report,audit_reason))
            PrintFormat("LEGACY MIGRATION AUDIT (READ ONLY): %s",audit_report);
         else
            PrintFormat("LEGACY MIGRATION AUDIT FAILED (NO RECORDS CHANGED): %s",audit_reason);
         g_maintenance_action_message="Read-only legacy audit completed. No old HALT markers or reservations were cleared or released. Review the LEGACY MIGRATION AUDIT log, then set One-time maintenance action back to None.";
        }
      if(InpMaintenanceAction==TS_MAINT_LEGACY_RECONCILE)
        {
         string old_str01_reason="",old_str02_reason="";
         bool old_str01_ok=g_legacy_governor.ReconcileUnconfirmedSubmission(
                              _Symbol,8600101,
                              "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                              CfgUnconfirmedSubmissionGraceSeconds,old_str01_reason);
         bool old_str02_ok=g_legacy_governor.ReconcileUnconfirmedSubmission(
                              _Symbol,8600201,
                              "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                              CfgUnconfirmedSubmissionGraceSeconds,old_str02_reason);
         PrintFormat("LEGACY RESERVATION MIGRATION: symbol=%s STR-01=%s (%s); STR-02=%s (%s)",
                     _Symbol,(old_str01_ok?"ACTION_COMPLETE":"NOT_RESOLVED"),old_str01_reason,
                     (old_str02_ok?"ACTION_COMPLETE":"NOT_RESOLVED"),old_str02_reason);
         g_maintenance_action_message="Legacy reservations were checked for "+_Symbol+
                                      ". Review both Experts results; visible positions or uncertain fills remain blocked until history is reconciled. Set One-time maintenance action back to None before continuing.";
        }
      if(InpMaintenanceAction==TS_MAINT_LEGACY_CLEAR_HALT)
        {
         string clear_legacy_reason="";
         if(g_legacy_governor.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",
                                                    clear_legacy_reason))
            g_maintenance_action_message="Legacy account-wide HALT cleared after the old ledger and broker account passed the legacy clear checks. Set One-time maintenance action back to None.";
         else
            g_maintenance_action_message="Legacy account-wide HALT was NOT cleared: "+clear_legacy_reason;
         PrintFormat("LEGACY HALT MIGRATION: %s",g_maintenance_action_message);
        }
     }

   ulong registry_magics[];
   ArrayResize(registry_magics,ArraySize(g_slots));
   for(int k=0;k<ArraySize(g_slots);k++) registry_magics[k]=g_slots[k].magic;
   if(!g_governor.Init(g_instance_id,g_str01_magic_number,g_str02_magic_number,registry_magics,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: chart-instance risk ledger unavailable: %s",reason);
      return(INIT_FAILED);
     }
   if(!g_governor.CheckLegacySharedState(reason))
     {
      PrintFormat("DUAL EA INIT FAILED: legacy account-wide TickScalper state still needs reconciliation before this independent chart can start: %s. Do not delete the old ledger or force-clear HALT.",
                  reason);
      Print("LEGACY MIGRATION STEPS: with old entries and Algo Trading OFF, run the read-only legacy audit; reconcile each old symbol from broker history; clear the old account-wide stop only after every reservation is RELEASED and the whole account has no open positions or orders.");
      return(INIT_FAILED);
     }

   if((InpMaintenanceAction==TS_MAINT_RECONCILE_UNCONFIRMED))
     {
      bool ea_master_enabled=InpAllowNewTrades;
      bool terminal_algo_enabled=(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
      bool chart_algo_permission=(bool)MQLInfoInteger(MQL_TRADE_ALLOWED);
      if(ea_master_enabled || terminal_algo_enabled)
         g_maintenance_action_message=StringFormat(
            "Unconfirmed submission recovery NOT run. EA Inputs > Allow NEW trades on this chart=%s; MT5 main-toolbar Algo Trading=%s; this chart's EA trade permission=%s. Set the first two to OFF, then reinitialise this chart.",
            (ea_master_enabled ? "ON" : "OFF"),
            (terminal_algo_enabled ? "ON" : "OFF"),
            (chart_algo_permission ? "ON" : "OFF"));
      else
        {
         string str01_reason="",str02_reason="";
         bool str01_ok=g_governor.ReconcileUnconfirmedSubmission(
                          _Symbol,g_str01_magic_number,
                          "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                          CfgUnconfirmedSubmissionGraceSeconds,str01_reason);
         bool str02_ok=g_governor.ReconcileUnconfirmedSubmission(
                          _Symbol,g_str02_magic_number,
                          "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                          CfgUnconfirmedSubmissionGraceSeconds,str02_reason);
         PrintFormat("UNCONFIRMED SUBMISSION RECONCILIATION: symbol=%s STR1=%s (%s); STR2=%s (%s)",
                     _Symbol,(str01_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),str01_reason,
                     (str02_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),str02_reason);
         for(int k=0;k<ArraySize(g_slots);k++)
           {
            string slot_reason="";
            bool slot_ok=g_governor.ReconcileUnconfirmedSubmission(
                            _Symbol,g_slots[k].magic,
                            "CONFIRM_UNCONFIRMED_SUBMISSION_HISTORY_REVIEWED",
                            CfgUnconfirmedSubmissionGraceSeconds,slot_reason);
            PrintFormat("UNCONFIRMED SUBMISSION RECONCILIATION: symbol=%s %s=%s (%s)",
                        _Symbol,g_slots[k].id,(slot_ok ? "ACTION_COMPLETE" : "NOT_RESOLVED"),slot_reason);
           }
         g_maintenance_action_message="This chart's submission reconciliation was attempted for "+_Symbol+
                                      ". Read both strategy results. Any located position/deal remains reserved until flat history is proven. Set One-time maintenance action back to None.";
        }
     }

   if((InpMaintenanceAction==TS_MAINT_CLEAR_HALT))
     {
      bool ea_master_enabled=InpAllowNewTrades;
      bool terminal_algo_enabled=(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
      bool chart_algo_permission=(bool)MQLInfoInteger(MQL_TRADE_ALLOWED);
      if(ea_master_enabled || terminal_algo_enabled)
         g_maintenance_action_message=StringFormat(
            "Emergency HALT NOT cleared. EA Inputs > Allow NEW trades on this chart=%s; MT5 main-toolbar Algo Trading=%s; this chart's EA trade permission=%s. Set the first two to OFF, then reinitialise this chart. The EA Common tab 'Allow Algo Trading' checkbox is separate from the Inputs switch.",
            (ea_master_enabled ? "ON" : "OFF"),
            (terminal_algo_enabled ? "ON" : "OFF"),
            (chart_algo_permission ? "ON" : "OFF"));
      else if(!g_governor.ClearMasterKillSwitch("CLEAR_STR1_ACCOUNT_KILL_SWITCH",reason))
         g_maintenance_action_message="This chart's emergency HALT was NOT cleared: "+reason+
                                      ". Resolve this instance's cause and reconcile its positions, orders and reservations first.";
      else
         g_maintenance_action_message="This chart's emergency HALT cleared. Set One-time maintenance action back to None before allowing new trades.";
      PrintFormat("EMERGENCY HALT MAINTENANCE: %s",g_maintenance_action_message);
     }

   double reference_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   bool policy_binding_exists=false,legacy_policy=false;
   if(!g_governor.LoadBoundPolicyReferenceEquity(reference_equity,
                                                  policy_binding_exists,
                                                  legacy_policy,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: saved risk policy could not be read: %s",reason);
      return(INIT_FAILED);
     }
   // Keep the current saved equity reference when only the risk settings change.
   // Reset it only with the one-time maintenance action "Reset starting equity".
   if(!(InpMaintenanceAction==TS_MAINT_RESET_EQUITY) && !policy_binding_exists)
      reference_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double previously_bound_reference_equity=reference_equity;
   if((InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
      reference_equity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(!MathIsValidNumber(reference_equity) || reference_equity<=0.0)
     {
      Print("DUAL EA INIT FAILED: reference equity is unavailable.");
      return(INIT_FAILED);
     }
   BuildRiskPolicy(reference_equity);
   if(legacy_policy && !(InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
      Print("RISK POLICY UPDATE REQUIRED: the saved policy is an older format. Rebind once while flat before enabling new entries.");
   if(legacy_policy && !(InpMaintenanceAction==TS_MAINT_APPLY_SETTINGS) &&
      !(InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
     {
      g_policy_update_required=true;
      g_policy_update_message="This chart's saved risk policy uses an older format. Apply this chart's updated policy while its own positions/orders are flat and entries are OFF.";
     }
   bool risk_policy_rebound=false;
   if((InpMaintenanceAction==TS_MAINT_APPLY_SETTINGS) || (InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
     {
      if(InpAllowNewTrades || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        {
         g_policy_update_required=true;
         g_policy_update_message="Account policy was NOT applied. Turn OFF this chart's 'Allow NEW trades on this chart' input and the MT5 global Algo Trading button first.";
         if((InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
            BuildRiskPolicy(previously_bound_reference_equity);
        }
      else if(!g_governor.RebindAccountRiskPolicy(g_policy,
                                                   "REBIND_STR1_ACCOUNT_RISK_POLICY",reason))
        {
         g_policy_update_required=true;
         g_policy_update_message="This chart's risk settings were NOT applied: "+reason+
                                 ". This chart must have no owned pending orders, positions or active reservations.";
         if((InpMaintenanceAction==TS_MAINT_RESET_EQUITY))
            BuildRiskPolicy(previously_bound_reference_equity);
        }
      else
        {
         risk_policy_rebound=true;
         g_policy_update_message="This chart's policy applied. Set One-time maintenance action back to None (this restarts the EA) this chart before enabling entries.";
         PrintFormat("CHART INSTANCE POLICY APPLIED: instance=%s starting equity=%.2f %s; daily loss limit=%.2f%%; risk/trade=%.2f%%; margin budget=%.2f%%; cost allowance=%.2f %s/lot.",
                     g_instance_id,g_policy.reference_equity,g_currency,
                     InpDailyLossLimitPercent,InpRiskPerTradePercent,
                     InpMaxMarginPercent,InpCostAllowancePerLot,g_currency);
        }
     }

   g_instance_policy_ready=(!legacy_policy && !g_policy_update_required) || risk_policy_rebound;
   if(!(InpMaintenanceAction==TS_MAINT_APPLY_SETTINGS) && !(InpMaintenanceAction==TS_MAINT_RESET_EQUITY) &&
      policy_binding_exists && !legacy_policy)
     {
      if(!g_governor.CheckAccountRiskPolicyBinding(g_policy,reason))
        {
         g_policy_update_required=true;
         g_instance_policy_ready=false;
         g_policy_update_message="This chart's risk settings differ from its saved policy binding. Apply this chart's policy while this instance's positions/orders are flat and entries are OFF.";
         if(reason!="")
            PrintFormat("CHART INSTANCE POLICY UPDATE REQUIRED: %s (%s)",g_policy_update_message,reason);
        }
     }
   if(g_instance_policy_ready)
     {
      if(!g_governor.LoadOrCreateInstanceLossBaseline(
            g_policy,(InpMaintenanceAction==TS_MAINT_RESET_EQUITY),
            !policy_binding_exists,g_overall_loss_baseline_time,reason))
        {
         g_overall_loss_check_error=reason;
         PrintFormat("DUAL EA INIT FAILED: this chart's 20%% loss protection could not be initialized: %s. New entries remain blocked.",
                     reason);
         return(INIT_FAILED);
        }
      PrintFormat("CHART LOSS BASELINE: instance=%s starting equity=%.2f %s baseline_time=%s overall_loss_cap=%.2f%% (%.2f %s).",
                  g_instance_id,g_policy.reference_equity,g_currency,
                  TimeToString(g_overall_loss_baseline_time,TIME_DATE|TIME_SECONDS),
                  InpMaxOverallLossPercent,g_policy.max_overall_loss_currency,g_currency);
     }
   else
     {
      g_overall_loss_check_error="CHART_POLICY_MAINTENANCE_REQUIRED";
      g_overall_loss_check_ready=false;
     }

   if(!g_governor.GetLastStrategyIntentTime(_Symbol,"STR1",g_str01_magic_number,
                                           g_last_str01_entry,reason) ||
      !g_governor.GetLastStrategyIntentTime(_Symbol,"STR2",g_str02_magic_number,
                                           g_last_str02_entry,reason))
     {
      PrintFormat("DUAL EA INIT FAILED: prior strategy cooldown state could not be read: %s",reason);
      return(INIT_FAILED);
     }
   datetime server_now=TimeTradeServer();
   ulong monotonic_now=GetTickCount64();
   if(server_now>0 && g_last_str01_entry>0 && server_now>=g_last_str01_entry)
     {
      ulong elapsed=(ulong)(server_now-g_last_str01_entry)*1000;
      if(elapsed<(ulong)CfgSTR01CooldownMilliseconds)
         g_last_str01_entry_local_ms=monotonic_now-elapsed;
     }
   if(server_now>0 && g_last_str02_entry>0 && server_now>=g_last_str02_entry)
     {
      ulong elapsed=(ulong)(server_now-g_last_str02_entry)*1000;
      if(elapsed<(ulong)CfgSTR02CooldownMilliseconds)
         g_last_str02_entry_local_ms=monotonic_now-elapsed;
     }
   for(int k=0;k<ArraySize(g_slots);k++)
     {
      datetime slot_last=0;
      if(!g_governor.GetLastStrategyIntentTime(_Symbol,g_slots[k].id,g_slots[k].magic,slot_last,reason))
        {
         PrintFormat("DUAL EA INIT FAILED: prior %s cooldown state could not be read: %s",g_slots[k].id,reason);
         return(INIT_FAILED);
        }
      if(server_now>0 && slot_last>0 && server_now>=slot_last)
        {
         ulong elapsed=(ulong)(server_now-slot_last)*1000;
         if(elapsed<(ulong)g_slots[k].cooldown_ms)
            g_slots[k].last_entry_local_ms=monotonic_now-elapsed;
        }
     }

   ClearStrategySignal(g_str01_signal,"WARMING_UP_TICK_IMPULSE_BUFFER");
   ClearStrategySignal(g_str02_signal,"WARMING_UP_TICK_PULLBACK_BUFFER");
   if(!EventSetMillisecondTimer(CfgManagementTimerIntervalMilliseconds))
     {
      PrintFormat("DUAL EA INIT FAILED: management timer could not start at %d ms error=%d",
                  CfgManagementTimerIntervalMilliseconds,GetLastError());
      ReleaseChartInstanceLease();
      return(INIT_FAILED);
     }

   g_initialised=true;
   UpdateBrokerClock();
   g_str16_last_orphan_scan_ms=0;
   ReconcileStr16Orphans();
   RefreshStatusRiskView(true);
   UpdateStatusPanel();
   PrintFormat("TICKSCALPER INDEPENDENT CHART EA v1.1.0 READY run=%s instance=%s symbol=%s STR01_magic=%I64u STR02_magic=%I64u company=%s server=%s login=%I64d mode=DEMO margin_mode=HEDGING STR01=%s STR02=%s chart_entries=%s",
               CfgRunId,g_instance_id,_Symbol,g_str01_magic_number,g_str02_magic_number,
               g_company,g_server,AccountInfoInteger(ACCOUNT_LOGIN),
               (InpUseSTR1 ? "ON" : "OFF"),(InpUseSTR2 ? "ON" : "OFF"),
               (InpAllowNewTrades ? "ON" : "OFF"));
   Print("PRIVATE OWNER DEMO BUILD: Each chart tracks only its own trades, lifetime loss, risk budget, ledger and HALT. Charts do not synchronize risk state or margin reservations; each independently reads the broker's current free margin.");
   PrintFormat("CHART INSTANCE LOSS LIMITS: daily=%.2f%% (%.2f %s); lifetime=%.2f%% (%.2f %s); per-trade=%.2f%% (%.2f %s). Instance=%s",
               InpDailyLossLimitPercent,g_policy.max_daily_loss_currency,g_currency,
               InpMaxOverallLossPercent,g_policy.max_overall_loss_currency,g_currency,
               InpRiskPerTradePercent,g_policy.max_trade_risk_currency,g_currency,g_instance_id);
   PrintFormat("CHART INSTANCE RISK POLICY: starting equity=%.2f %s; max open risk=%.2f %s (two strategies x per-trade limit); per-strategy risk=%.2f %s; margin budget=%.2f%%; max positions=%d; cost allowance=%.2f %s/lot",
               g_policy.reference_equity,g_currency,g_policy.max_total_open_risk_currency,g_currency,
               g_policy.max_strategy_open_risk_currency,g_currency,
               InpMaxMarginPercent,CfgMaxOpenPositions,InpCostAllowancePerLot,g_currency);
   PrintFormat("CHART-LOCAL SETTINGS: lot=sized to risk, max %.2f; risk/trade=%.2f%% (%.2f %s); spread=%.1f trade ticks; quote age=%d ms; deviation=%d points; initial SL input=%.1f (0=AUTO), effective initial SL=%.1f trade ticks; trail activate/distance/step=%.1f/%.1f/%.1f trade ticks; max hold=%d sec; reversal exit=%s; costs reviewed=%s",
               g_policy.max_order_volume_lots,InpRiskPerTradePercent,g_policy.max_trade_risk_currency,g_currency,
               InpMaxSpreadTicks,CfgMaxEntryQuoteAgeMs,CfgMaxEntryDeviationPoints,
               InpStopLossTicks,g_initial_stop_ticks,InpTrailStartTicks,InpTrailDistanceTicks,
               CfgTrailingStepTicks,InpMaxHoldSeconds,(InpExitOnReversal ? "ON" : "OFF"),
               (InpCostsChecked ? "YES" : "NO"));
   PrintFormat("TICK REVERSAL EXIT PROFILE: enabled=%s lookback=%d; adverse displacement=%.1f trade ticks; persistence=%.2f; adverse velocity=%.1f ticks/sec; max spread=%.1f ticks; retry=%d ms",
               (InpExitOnReversal ? "YES" : "NO"),CfgReversalExitLookbackChanges,
               CfgReversalExitMinAdverseDisplacementTicks,CfgReversalExitMinDirectionalPersistence,
               CfgReversalExitMinAdverseVelocityTicksPerSecond,CfgReversalExitMaxSpreadTicks,
               CfgReversalExitRetryIntervalMs);
   PrintFormat("TICK STRATEGIES: STR1 lookback=%d displacement=%.1f persistence=%.2f velocity=%.1f ticks/sec; STR2 lookback=%d impulse=%.1f pullback=%.1f..%.1f resume=%.1f ticks",
               CfgSTR01LookbackChanges,CfgSTR01MinDisplacementTicks,CfgSTR01MinDirectionalPersistence,
               CfgSTR01MinVelocityTicksPerSecond,CfgSTR02LookbackChanges,CfgSTR02MinImpulseTicks,
               CfgSTR02MinPullbackTicks,CfgSTR02MaxPullbackTicks,CfgSTR02ResumeTicks);
   PrintFormat("INSTANCE IDENTIFIERS: id=%s magic_STR01=%I64u magic_STR02=%I64u; no cross-chart risk or margin reservations are shared.",
               g_instance_id,g_str01_magic_number,g_str02_magic_number);
   for(int k=0;k<ArraySize(g_slots);k++)
      PrintFormat("REGISTRY MODULE %s (%s): %s magic=%I64u hold=%d s cooldown=%d ms trail=%s sessions=%s",
                  g_slots[k].id,g_slots[k].title,(g_slots[k].enabled ? "ON" : "OFF"),g_slots[k].magic,
                  g_slots[k].max_hold_seconds,g_slots[k].cooldown_ms,
                  (g_slots[k].trail_distance_ticks>0.0 && g_slots[k].trail_start_ticks>=0.0 ?
                   StringFormat("%.1f/%.1f ticks",g_slots[k].trail_start_ticks,g_slots[k].trail_distance_ticks) : "none (server SL/TP)"),
                  EnumToString(SessionPresetFor(g_slots[k].id)));
   PrintFormat("STR16 PROFILE: bands=%s timeframe=M%d filter=%.1f stop=%.1f offset=%.1f trail=%.1f ticks; mode=%s expiry=%d ms; server backstop=%d s; spread gate=%s",
               EnumToString(InpSTR16Bands),(int)InpSTR16Timeframe,CfgSTR16RangeFilterTicks,CfgSTR16StopTicks,
               CfgSTR16OrderOffsetTicks,CfgSTR16TrailDistanceTicks,(CfgSTR16HardMode ? "HARD" : "REF"),
               (int)CfgSTR16OrderExpiryMs,CfgSTR16BackstopExpirySeconds,
               (CfgSTR16SpreadGateTicks>0.0 ? DoubleToString(CfgSTR16SpreadGateTicks,1) : "off"));
   PrintFormat("SESSION GATING: STR1=%s STR2=%s; Tue-Thu only=%s; US news pause=%s (FOMC dates cover 2026 only). New entries only; open trades are always managed.",
               EnumToString(InpSessionsSTR1),EnumToString(InpSessionsSTR2),
               (InpTuesdayToThursdayOnly ? "YES" : "NO"),(InpAvoidUSNewsTimes ? "YES" : "NO"));
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   // D14: never leave a resting stop order working without the EA. The
   // reservation is released from broker history on the next start.
   if(g_str16.active && g_str16.ticket>0 && OrderSelect(g_str16.ticket))
     {
      uint rc=0;
      string cr="";
      bool ok=g_adapter.CancelPendingOnce(g_str16.ticket,rc,cr);
      PrintFormat("STR16 RESTING ORDER CANCEL ON EA STOP ticket=%I64u accepted=%s retcode=%u %s. The reservation is released from broker history on the next start.",
                  g_str16.ticket,(ok ? "YES" : "NO"),rc,cr);
     }
   g_initialised=false;
   ReleaseChartInstanceLease();
   Comment("");
   if(g_str01_pending_confirmation.active || g_str02_pending_confirmation.active)
      PrintFormat("EA REMOVED WITH UNCONFIRMED SUBMISSION: STR1=%s intent=%s; STR2=%s intent=%s. Reconcile broker order/deal history before clearing the durable reservation.",
                  (g_str01_pending_confirmation.active ? "YES" : "NO"),
                  g_str01_pending_confirmation.intent.intent_id,
                  (g_str02_pending_confirmation.active ? "YES" : "NO"),
                  g_str02_pending_confirmation.intent.intent_id);
   PrintFormat("TICKSCALPER DUAL DEMO EA STOPPED symbol=%s reason=%d. Existing positions retain broker-side SL/TP; reconcile them before removing the test EA permanently.",
               _Symbol,reason);
  }

void OnTick(void)
  {
   if(!g_initialised || !TerminalInfoInteger(TERMINAL_CONNECTED))
      return;

   // OnTick is only a notification and can be coalesced. Recover the entire
   // available tick range, then replay every bid/ask update in exact order.
   g_last_tick_callback_us=GetMicrosecondCount();
   CheckPendingTradeConfirmations();
   if(g_instance_policy_ready)
      CheckOverallLossLimit();
   if(g_overall_loss_limit_triggered)
     {
      ManageStr16Order();
      ManageAllStrategyPositions();
      return;
     }

   // Risk reduction is deliberately prioritised ahead of feature processing.
   UpdateTrailingStopsForChart();

   int accepted_ticks=0;
   string collect_reason="";
   if(!CollectFreshTickBatch(accepted_ticks,collect_reason))
     {
      if(collect_reason!="")
         SetTradingStatusThrottled("TICK_FEED_INCOMPLETE_"+_Symbol,
                                   "Tick history is not clean for "+_Symbol+" ("+collect_reason+"). New entries are paused until the feed is reconciled.",
                                   2000);
      return;
     }

   string process_reason="";
   if(!ProcessFreshTickBatch(accepted_ticks,process_reason))
     {
      SetTradingStatus("Tick replay failed closed for "+_Symbol+": "+process_reason+
                       ". New entries are disabled until the EA is reinitialised and tick history is recovered.");
      return;
     }
   if(accepted_ticks<=0)
      return;

   // Evaluate reversal on the just-replayed quotes. A confirmed signal is latched
   // and uses the same durable-reservation-validated one-shot close path.
   UpdateTickReversalExitSignals();
   if(AnyReversalExitLatched())
      ManageAllStrategyPositions();

   // One submission opportunity per strategy per recovered batch. Signals
   // from intermediate quotes must still be fresh against the live snapshot.
   if(g_instance_lease_handle==INVALID_HANDLE)
     {
      SetTradingStatus("This chart's exclusive instance lease is unavailable. New entries remain disabled.");
      return;
     }
   TryOpenStrategyTrade("STR1",g_str01_magic_number,g_str01_signal,
                        CfgSTR01CooldownMilliseconds,g_last_str01_entry_local_ms,
                        g_str01_pending_confirmation);
   TryOpenStrategyTrade("STR2",g_str02_magic_number,g_str02_signal,
                        CfgSTR02CooldownMilliseconds,g_last_str02_entry_local_ms,
                        g_str02_pending_confirmation);
   for(int k=0;k<ArraySize(g_slots);k++)
      if(g_slots[k].enabled)
         TryOpenStrategyTrade(g_slots[k].id,g_slots[k].magic,g_slots[k].signal,
                              g_slots[k].cooldown_ms,g_slots[k].last_entry_local_ms,
                              g_slots[k].pending);
   // Resting STR-16 order: trail toward price, expire, cancel, detect fills.
   ManageStr16Order();
  }

void OnTimer(void)
  {
   if(!g_initialised)
      return;

   UpdateBrokerClock();
   CheckPendingTradeConfirmations();
   // Trailing remains active for identified UNKNOWN fills because it only
   // tightens an existing server-side SL and does not submit new exposure.
   UpdateTrailingStopsForChart();

   if(TerminalInfoInteger(TERMINAL_CONNECTED))
      UpdateTickReversalExitSignals();

   if(TerminalInfoInteger(TERMINAL_CONNECTED))
     {
      RefreshInstanceRiskPolicy();
      CheckOverallLossLimit();
      ManageStr16Order();
      ManageAllStrategyPositions();
      RefreshStatusRiskView();
     }

   if((InpMaintenanceAction==TS_MAINT_CLEAR_HALT) || (InpMaintenanceAction==TS_MAINT_RECONCILE_UNCONFIRMED) ||
      (InpMaintenanceAction==TS_MAINT_LEGACY_RECONCILE) || (InpMaintenanceAction==TS_MAINT_LEGACY_CLEAR_HALT) ||
      (InpMaintenanceAction==TS_MAINT_LEGACY_AUDIT) || g_maintenance_action_message!="")
      SetTradingStatus(g_maintenance_action_message!="" ? g_maintenance_action_message :
                       "One-time maintenance is active for this chart. Set One-time maintenance action back to None before allowing new trades.");
   else if((InpMaintenanceAction==TS_MAINT_APPLY_SETTINGS) || (InpMaintenanceAction==TS_MAINT_RESET_EQUITY) || g_policy_update_required)
      SetTradingStatus(g_policy_update_message!="" ? g_policy_update_message :
                       "This chart's policy maintenance is required with this chart's entries OFF and its own positions/orders flat.");
   else if(!InpAllowNewTrades)
      SetTradingStatus("New trades are OFF on this chart. Existing positions continue to be managed.");
   else
     {
      string permission_reason="";
      if(!TradingPermissionsReady(permission_reason))
         SetTradingStatus(permission_reason);
      else if(!InpCostsChecked)
         SetTradingStatus("Commission and fees for this symbol have not been confirmed on this chart.");
      else if(!g_instance_policy_ready)
         SetTradingStatus("This chart's protection settings are not ready. Check the Experts log.");
      else if(g_overall_loss_limit_triggered)
         SetTradingStatus("This chart reached its overall loss limit. Its own trades are being closed; new entries remain blocked until manual review.");
      else if(g_status_halt_active)
         SetTradingStatus("This chart's emergency stop (HALT) is active. Review the Experts log before clearing it.");
      else if(DailyLossLimitReachedForStatus())
         SetTradingStatus("This chart reached its daily loss limit. New trades resume on the next broker-server day.");
     }
   UpdateStatusPanel();
  }

//+------------------------------------------------------------------+
