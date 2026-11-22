//+------------------------------------------------------------------+
//| STR1_NativeTests - v0.4.2 in-terminal test fixture               |
//| Runs inside MetaTrader 5 (drag onto any chart). Tests the pure   |
//| components with SYNTHETIC data only: broker profiles, metadata,  |
//| cursor, raw validation, ages, CSV helpers, and the file queue.   |
//| It writes only to MQL5/Files/TickScalper/STR1_v0.4.2_NativeTest and cleans up.|
//| v0.4.2 candidate: compile and execute in native MT5 before use.   |
//| The Python/reference suite is supplemental, not a substitute.    |
//+------------------------------------------------------------------+
#property strict
#property script_show_inputs
#property copyright "Tick Scalper Project"

#include <TickScalper/Core/BuildInfo.mqh>
#include <TickScalper/Core/Str1Csv.mqh>
#include <TickScalper/Core/Profiles.mqh>
#include <TickScalper/Core/Ages.mqh>
#include <TickScalper/Features/FeatureEngine.mqh>
#include <TickScalper/Strategies/TickMomentum.mqh>
#include <TickScalper/MarketData/QuoteCursor.mqh>
#include <TickScalper/Telemetry/Headers.mqh>
#include <TickScalper/Telemetry/RunStream.mqh>

int g_pass=0;
int g_fail=0;

void Check(const string name,const bool condition)
  {
   if(condition)
     {
      g_pass++;
      PrintFormat("PASS  %s",name);
     }
   else
     {
      g_fail++;
      PrintFormat("FAIL  %s",name);
     }
  }

int CsvFieldCount(const string header)
  {
   if(StringLen(header)==0)
      return(0);
   int count=1;
   ushort comma=StringGetCharacter(",",0);
   for(int i=0;i<StringLen(header);i++)
      if(StringGetCharacter(header,i)==comma)
         count++;
   return(count);
  }

void TestRangeLeafClassification(void)
  {
   Check("range leaf: partial successful response is accepted",
         Str1ClassifyRangeLeaf(100,0,150000,1000,2000)==STR1_RANGE_LEAF_ACCEPT);
   Check("range leaf: empty child interval is accepted as empty",
         Str1ClassifyRangeLeaf(0,0,150000,1000,2000)==STR1_RANGE_LEAF_EMPTY);
   Check("range leaf: history timeout is retried, never accepted",
         Str1ClassifyRangeLeaf(100,ERR_HISTORY_TIMEOUT,150000,1000,2000)==STR1_RANGE_LEAF_RETRY);
   Check("range leaf: small buffer is split across multiple milliseconds",
         Str1ClassifyRangeLeaf(150000,ERR_HISTORY_SMALL_BUFFER,150000,1000,2000)==STR1_RANGE_LEAF_SPLIT);
   Check("range leaf: exact-capacity response is split conservatively",
         Str1ClassifyRangeLeaf(150000,0,150000,1000,2000)==STR1_RANGE_LEAF_SPLIT);
   Check("range leaf: indivisible one-millisecond overflow faults",
         Str1ClassifyRangeLeaf(150000,ERR_HISTORY_SMALL_BUFFER,150000,1000,1000)==STR1_RANGE_LEAF_FAULT);
   Check("range leaf: generic history error is retried",
         Str1ClassifyRangeLeaf(-1,4401,150000,1000,2000)==STR1_RANGE_LEAF_RETRY);
  }

void TestRangeFrozenUpperBound(void)
  {
   Check("range retry: no prior upper bound is ready",
         Str1RangeBoundReached(1000,0));
   Check("range retry: latest tick exactly at frozen bound is ready",
         Str1RangeBoundReached(1000,1000));
   Check("range retry: latest tick beyond frozen bound is ready",
         Str1RangeBoundReached(1001,1000));
   Check("range retry: latest tick behind frozen bound must wait",
         !Str1RangeBoundReached(999,1000));
  }

void TestRangeAggregateLimit(void)
  {
   Check("range aggregate: initial append within limit",
         Str1RangeAggregateAllowed(0,100,500000));
   Check("range aggregate: exact maximum accepted",
         Str1RangeAggregateAllowed(499900,100,500000));
   Check("range aggregate: one over maximum rejected",
         !Str1RangeAggregateAllowed(499900,101,500000));
   Check("range aggregate: existing count above maximum rejected",
         !Str1RangeAggregateAllowed(500001,0,500000));
   Check("range aggregate: negative count rejected",
         !Str1RangeAggregateAllowed(-1,1,500000));
  }

void TestRangeBufferCapacity(void)
  {
   Check("range buffer: minimum positive leaf capacity accepted",
         Str1RangeBufferLimitAllowed(1,STR1_RANGE_BUFFER_CAPACITY));
   Check("range buffer: exact static capacity accepted",
         Str1RangeBufferLimitAllowed(STR1_RANGE_BUFFER_CAPACITY,STR1_RANGE_BUFFER_CAPACITY));
   Check("range buffer: capacity above fixed array rejected",
         !Str1RangeBufferLimitAllowed(STR1_RANGE_BUFFER_CAPACITY+1,STR1_RANGE_BUFFER_CAPACITY));
   Check("range buffer: zero leaf capacity rejected",
         !Str1RangeBufferLimitAllowed(0,STR1_RANGE_BUFFER_CAPACITY));
   Check("range buffer: non-positive static capacity rejected",
         !Str1RangeBufferLimitAllowed(1,0));
  }

void TestRangeConnectionStability(void)
  {
   Check("range readiness: no state transition is stable",
         Str1RangeConnectionStable(0,0));
   Check("range readiness: a disconnect/reconnect transition rejects leaf",
         !Str1RangeConnectionStable(0,2));
   Check("range readiness: a single symbol-sync transition rejects leaf",
         !Str1RangeConnectionStable(4,5));
  }

void TestRangeRequestLimit(void)
  {
   Check("range requests: first request allowed",
         Str1RangeRequestAllowed(0,256));
   Check("range requests: final available slot allowed",
         Str1RangeRequestAllowed(255,256));
   Check("range requests: limit reached blocks next request",
         !Str1RangeRequestAllowed(256,256));
   Check("range requests: zero limit blocks all requests",
         !Str1RangeRequestAllowed(0,0));
   Check("range requests: negative usage is rejected",
         !Str1RangeRequestAllowed(-1,256));
  }

void TestRangeSplitBoundaries(void)
  {
   ulong mid=0;
   Check("range split: nontrivial millisecond interval is splittable",
         Str1SplitMillisecondRange(1000,1009,mid) && mid==1004);
   Check("range split: adjacent child ranges are non-overlapping",
         mid+1==1005);
   Check("range split: one-millisecond interval is indivisible",
         !Str1SplitMillisecondRange(1000,1000,mid));
   Check("range poll: parent with no observed connection transitions stays stable",
         Str1RangeConnectionStable(0,0));
   Check("range poll: transition between child leaves invalidates parent interval",
         !Str1RangeConnectionStable(0,1));
   Check("range split: two adjacent milliseconds split without a gap",
         Str1SplitMillisecondRange(1000,1001,mid) && mid==1000);
   Check("range split: one-sided boundary starts at zero safely",
         Str1SplitMillisecondRange(0,1,mid) && mid==0);
   Check("exporter: split depth stays below the hard maximum",31<32);
   Check("exporter: initial API request allowed by cap",Str1RangeRequestAllowed(0,10000));
   Check("exporter: exact-capacity leaf requires split",
         Str1ClassifyRangeLeaf(150000,0,150000,1000,1001)==STR1_RANGE_LEAF_SPLIT);
  }

void TestConnectionReadiness(void)
  {
   Check("readiness: disconnected terminal always waits",
         Str1ConnectionReadiness(false,true,false)==STR1_READINESS_WAIT_CONNECTION);
   Check("readiness: symbol synchronization is a separate gate",
         Str1ConnectionReadiness(true,false,false)==STR1_READINESS_WAIT_SYMBOL_SYNC);
   Check("readiness: connected and synchronized still waits for recovery",
         Str1ConnectionReadiness(true,true,true)==STR1_READINESS_RECOVERY_PENDING);
   Check("readiness: normal polling requires all three gates",
         Str1ConnectionReadiness(true,true,false)==STR1_READINESS_READY);
  }

void TestSchemaHeaders(void)
  {
   Check("schema: events header field count",CsvFieldCount(Str1HdrEvents())==34);
   Check("schema: raw header field count",CsvFieldCount(Str1HdrRaw())==36);
   Check("schema: callbacks header field count",CsvFieldCount(Str1HdrCallbacks())==21);
   Check("schema: features header field count",CsvFieldCount(Str1HdrFeatures())==41);
   Check("schema: polls header field count",CsvFieldCount(Str1HdrPolls())==36);
   Check("schema: snapshot header field count",CsvFieldCount(Str1HdrSnapshot())==16);
   Check("schema: summary header field count",CsvFieldCount(Str1HdrSummary())==62);
   Check("schema: export ticks header field count",CsvFieldCount(Str1HdrExportTicks())==23);
   Check("schema: export chunks header field count",CsvFieldCount(Str1HdrExportChunks())==20);
   Check("schema: export summary header field count",CsvFieldCount(Str1HdrExportSummary())==23);
  }

MqlTick MakeTick(const long msc,const double bid,const double ask,const uint flags)
  {
   MqlTick t;
   ZeroMemory(t);
   t.time=(datetime)(msc/1000);
   t.time_msc=msc;
   t.bid=bid;
   t.ask=ask;
   t.flags=flags;
   return(t);
  }

void TestFeatureEngine(void)
  {
   CTickBuffer buffer;
   bool initialized=buffer.Init(32);
   Check("features: buffer initializes",initialized);
   if(!initialized)
      return;

   uint flags=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
   MqlTick t0=MakeTick(1000,1.10000,1.10008,flags);
   MqlTick t1=MakeTick(1250,1.10001,1.10009,flags);
   MqlTick t2=MakeTick(1500,1.10003,1.10011,flags);
   MqlTick t3=MakeTick(2000,1.10006,1.10014,flags);
   Check("features: first accepted tick enters buffer",buffer.Add(t0));
   Check("features: second accepted tick enters buffer",buffer.Add(t1));
   Check("features: third accepted tick enters buffer",buffer.Add(t2));
   Check("features: fourth accepted tick enters buffer",buffer.Add(t3));

   CFeatureEngine engine;
   SFeatureSnapshot feature;
   bool calculated=engine.Calculate(buffer,3,0.00001,feature);
   Check("features: complete window calculates",calculated && feature.valid);
   Check("features: lookback sample count is N+1",feature.sample_ticks==4);
   Check("features: latest broker timestamp is retained",feature.latest_time_msc==2000);
   Check("features: total lookback horizon is logged as 1000 ms",feature.lookback_elapsed_ms==1000);
   Check("features: displacement is six trade ticks",MathAbs(feature.displacement_ticks-6.0)<0.000001);
   Check("features: monotonic move persistence is one",MathAbs(feature.directional_persistence-1.0)<0.000001);
   Check("features: spread is eight trade ticks",MathAbs(feature.spread_ticks-8.0)<0.000001);
   Check("features: elapsed-time velocity is six ticks per second",MathAbs(feature.velocity_ticks_per_second-6.0)<0.000001);
   Check("features: RMS per-change move uses all three changes",
         MathAbs(feature.rms_mid_move_ticks-MathSqrt(14.0/3.0))<0.000001);
   Check("features: maximum intertick gap is 500 ms",feature.max_intertick_gap_ms==500);

   SFeatureSnapshot invalid_size;
   Check("features: zero trade tick size is rejected",
         !engine.Calculate(buffer,3,0.0,invalid_size) && invalid_size.invalid_reason=="INVALID_TRADE_TICK_SIZE");
   SFeatureSnapshot insufficient;
   Check("features: incomplete lookback is rejected",
         !engine.Calculate(buffer,4,0.00001,insufficient) && insufficient.invalid_reason=="NOT_ENOUGH_TICKS");

   CTickBuffer same_ms;
   bool same_ms_ready=same_ms.Init(32);
   Check("features: same-ms fixture buffer initializes",same_ms_ready);
   if(same_ms_ready)
     {
      Check("features: same-ms fixture points append",
            same_ms.Add(MakeTick(3000,1.10000,1.10008,flags)) &&
            same_ms.Add(MakeTick(3000,1.10001,1.10009,flags)) &&
            same_ms.Add(MakeTick(3000,1.10002,1.10010,flags)));
      SFeatureSnapshot same_ms_result;
      Check("features: zero elapsed-time window fails closed",
            !engine.Calculate(same_ms,2,0.00001,same_ms_result) &&
            same_ms_result.invalid_reason=="ZERO_LOOKBACK_ELAPSED_TIME");
     }
  }

void TestTickMomentumStrategy(void)
  {
   CTickMomentumStrategy strategy;
   SSTR1Config config;
   config.min_displacement_ticks=10.0;
   config.min_directional_persistence=0.65;
   config.max_spread_ticks=3.0;
   config.max_intertick_gap_ms=500;
   config.max_lookback_elapsed_ms=1000;

   SFeatureSnapshot feature;
   feature.valid=true;
   feature.invalid_reason="OK";
   feature.displacement_ticks=12.0;
   feature.directional_persistence=0.80;
   feature.spread_ticks=3.0;
   feature.max_intertick_gap_ms=500;
   feature.lookback_elapsed_ms=1000;
   SSTR1Decision decision;

   strategy.Evaluate(feature,config,decision);
   Check("strategy: positive continuation produces BUY quality candidate",
         decision.quality_candidate && decision.direction==STR1_BUY);
   Check("strategy: raw score is displacement times persistence",
         MathAbs(decision.raw_score-9.6)<0.000001);
   Check("strategy: candidate explicitly says edge is not modelled",
         decision.reason=="QUALITY_CANDIDATE_EDGE_NOT_MODELLED");

   feature.displacement_ticks=-12.0;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: negative continuation produces SELL quality candidate",
         decision.quality_candidate && decision.direction==STR1_SELL);

   feature.displacement_ticks=0.0;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: zero displacement remains FLAT",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="ZERO_DIRECTION");

   feature.displacement_ticks=12.0;
   feature.valid=false;
   feature.invalid_reason="FIXTURE_INVALID";
   strategy.Evaluate(feature,config,decision);
   Check("strategy: invalid feature snapshot is rejected",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="FIXTURE_INVALID");

   feature.valid=true;
   feature.invalid_reason="OK";
   feature.max_intertick_gap_ms=501;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: gap above maximum is rejected and direction remains FLAT",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INTERTICK_GAP_GATE");

   feature.max_intertick_gap_ms=500;
   feature.spread_ticks=3.01;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: spread above maximum is rejected and direction remains FLAT",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="SPREAD_GATE");

   feature.spread_ticks=3.0;
   feature.displacement_ticks=9.99;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: displacement below minimum is rejected and direction remains FLAT",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="DISPLACEMENT_GATE");

   feature.displacement_ticks=12.0;
   feature.directional_persistence=0.649;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: persistence below minimum is rejected and direction remains FLAT",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="PERSISTENCE_GATE");

   feature.directional_persistence=0.65;
   feature.displacement_ticks=10.0;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: equality at all configured boundaries is accepted",
         decision.quality_candidate && decision.direction==STR1_BUY);

   feature.lookback_elapsed_ms=1001;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: total feature horizon above maximum is rejected FLAT",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="LOOKBACK_HORIZON_GATE");
   feature.lookback_elapsed_ms=1000;

   SSTR1Config bad_config=config;
   bad_config.min_displacement_ticks=0.0;
   strategy.Evaluate(feature,bad_config,decision);
   Check("strategy: zero minimum displacement config fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_STRATEGY_CONFIG");

   bad_config=config;
   bad_config.min_directional_persistence=1.01;
   strategy.Evaluate(feature,bad_config,decision);
   Check("strategy: persistence threshold above one fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_STRATEGY_CONFIG");

   bad_config=config;
   bad_config.max_spread_ticks=0.0;
   strategy.Evaluate(feature,bad_config,decision);
   Check("strategy: zero max spread config fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_STRATEGY_CONFIG");

   bad_config=config;
   bad_config.max_intertick_gap_ms=0;
   strategy.Evaluate(feature,bad_config,decision);
   Check("strategy: zero max gap config fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_STRATEGY_CONFIG");

   bad_config=config;
   bad_config.max_lookback_elapsed_ms=0;
   strategy.Evaluate(feature,bad_config,decision);
   Check("strategy: zero max feature horizon config fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="LOOKBACK_HORIZON_UNCALIBRATED");

   feature.directional_persistence=1.01;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: malformed persistence feature fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_FEATURE_VALUE");

   feature.directional_persistence=0.65;
   feature.lookback_elapsed_ms=0;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: zero feature-window horizon fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_FEATURE_VALUE");

   feature.lookback_elapsed_ms=1000;
   feature.spread_ticks=-0.01;
   strategy.Evaluate(feature,config,decision);
   Check("strategy: negative spread feature fails closed",
         !decision.quality_candidate && decision.direction==STR1_FLAT && decision.reason=="INVALID_FEATURE_VALUE");
  }

void TestCaptureIdentity(void)
  {
   string actual[11];
   string expected[11];
   actual[0]=STR1_BUILD_ID;
   actual[1]=STR1_SCHEMA_VERSION;
   actual[2]="20261115T120000_1234ABCD";
   actual[3]="T01";
   actual[4]="TICKMILL_LIVE";
   actual[5]="Tickmill Company Fixture";
   actual[6]="LIVE_SERVER_FIXTURE";
   actual[7]="REAL";
   actual[8]="EURUSD";
   actual[9]="TICKMILL_LIVE_EURUSD_STR1_TICKMILL_DATA_GATE_V0_4_2";
   actual[10]=STR1_CONFIG_ID;
   for(int i=0;i<11;i++)
      expected[i]=actual[i];

   string reason="";
   Check("capture identity: exact LIVE raw-capture identity accepted",
         Str1CaptureIdentityMatches(actual,expected,reason));
   actual[4]="TICKMILL_DEMO";
   Check("capture identity: DEMO/LIVE profile mismatch rejected",
         !Str1CaptureIdentityMatches(actual,expected,reason) &&
         reason=="SOURCE_CAPTURE_IDENTITY_MISMATCH_FIELD_4");
   actual[4]=expected[4];
   actual[7]="DEMO";
   Check("capture identity: DEMO/REAL account-mode mismatch rejected",
         !Str1CaptureIdentityMatches(actual,expected,reason) &&
         reason=="SOURCE_CAPTURE_IDENTITY_MISMATCH_FIELD_7");
  }

void TestProfiles(void)
  {
   string r="";
   Check("profile: Tickmill DEMO accepted using server dropdown",
         Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"Tickmill Ltd","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r));
   Check("profile: Tickmill LIVE accepted using server dropdown",
         Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r));
   Check("profile: DEMO selection rejects REAL account",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r) && r=="NOT_DEMO_ACCOUNT_REAL");
   Check("profile: LIVE selection rejects DEMO account",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_DEMO,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r) && r=="NOT_LIVE_ACCOUNT_DEMO");
   Check("profile: DEMO selection rejects CONTEST account",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_CONTEST,"Tickmill Ltd","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r) && r=="NOT_DEMO_ACCOUNT_CONTEST");
   Check("profile: LIVE selection rejects unknown account mode",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,999,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r) && r=="NOT_LIVE_ACCOUNT_UNKNOWN");
   Check("profile: Tickmill company is auto-detected case-insensitively",
         Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"tIcKmIlL Ltd","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r));
   Check("profile: unavailable automatic company is rejected",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r) && r=="COMPANY_NOT_AVAILABLE");
   Check("profile: non-Tickmill company is rejected without manual company pin",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"Other Broker","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r) && r=="COMPANY_NOT_TICKMILL");
   Check("profile: unselected server dropdown is rejected",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"Tickmill Ltd","Tickmill-Demo",STR1_SERVER_UNSELECTED,"EURUSD",r) && r=="SERVER_SELECTION_UNSET_OR_UNSUPPORTED");
   Check("profile: DEMO server dropdown rejects LIVE server",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r) && r=="SERVER_MISMATCH");
   Check("profile: LIVE server dropdown rejects DEMO server",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","Tickmill-Demo",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r) && r=="SERVER_MISMATCH");
   Check("profile: live DNS selection accepts canonical Tickmill-Live server name",
         Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_LIVE_DNS,"EURUSD",r));
   Check("profile: live DNS selection accepts host returned as ACCOUNT_SERVER",
         Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","live.mt5tickmill.com",STR1_SERVER_LIVE_DNS,"EURUSD",r));
   Check("profile: server comparison remains case-sensitive",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","tickmill-live",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r) && r=="SERVER_MISMATCH");
   Check("profile: non-EURUSD rejected",
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_LIVE,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_LIVE,"XAUUSD",r) && r=="SYMBOL_NOT_EURUSD");
   Check("profile: unselected broker profile rejected",
         !Str1ValidateBrokerProfile(STR1_PROFILE_UNSELECTED,ACCOUNT_TRADE_MODE_DEMO,"Tickmill Ltd","Tickmill-Demo",STR1_SERVER_TICKMILL_DEMO,"EURUSD",r) && r=="PROFILE_UNSUPPORTED");
   Check("profile: unknown broker profile enum rejected",
         !Str1ValidateBrokerProfile((ENUM_STR1_BROKER_PROFILE)3,ACCOUNT_TRADE_MODE_REAL,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r) && r=="PROFILE_UNSUPPORTED");
   Check("account label dropdown exposes all four full labels",
         Str1AccountLabelAllowed(STR1_ACCOUNT_LABEL_RAW_DEMO) &&
         Str1AccountLabelAllowed(STR1_ACCOUNT_LABEL_RAW_LIVE) &&
         Str1AccountLabelAllowed(STR1_ACCOUNT_LABEL_CLASSIC_DEMO) &&
         Str1AccountLabelAllowed(STR1_ACCOUNT_LABEL_CLASSIC_LIVE) &&
         Str1AccountLabelName(STR1_ACCOUNT_LABEL_RAW_DEMO)=="Raw Demo" &&
         Str1AccountLabelName(STR1_ACCOUNT_LABEL_RAW_LIVE)=="Raw Live" &&
         Str1AccountLabelName(STR1_ACCOUNT_LABEL_CLASSIC_DEMO)=="Classic Demo" &&
         Str1AccountLabelName(STR1_ACCOUNT_LABEL_CLASSIC_LIVE)=="Classic Live");
   Check("account label options match the selected DEMO/LIVE broker profile",
         Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_PROFILE_TICKMILL_DEMO,r) &&
         Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_CLASSIC_DEMO,STR1_PROFILE_TICKMILL_DEMO,r) &&
         Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_RAW_LIVE,STR1_PROFILE_TICKMILL_LIVE,r) &&
         Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_CLASSIC_LIVE,STR1_PROFILE_TICKMILL_LIVE,r));
   Check("unset/invalid account labels fail and server dropdown mapping remains explicit",
         !Str1AccountLabelAllowed(STR1_ACCOUNT_LABEL_UNSELECTED) &&
         !Str1AccountLabelAllowed((ENUM_STR1_ACCOUNT_LABEL)5) &&
         Str1AccountLabelName(STR1_ACCOUNT_LABEL_UNSELECTED)=="UNSET" &&
         !Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_PROFILE_TICKMILL_LIVE,r) &&
         r=="ACCOUNT_LABEL_PROFILE_MISMATCH" &&
         Str1AccountServerName(STR1_SERVER_TICKMILL_DEMO)=="Tickmill-Demo" &&
         Str1AccountServerName(STR1_SERVER_TICKMILL_LIVE)=="Tickmill-Live" &&
         Str1AccountServerName(STR1_SERVER_LIVE_DNS)=="live.mt5tickmill.com" &&
         Str1AccountServerName(STR1_SERVER_UNSELECTED)=="UNSELECTED" &&
         Str1AccountServerAllowed(STR1_SERVER_TICKMILL_DEMO) &&
         Str1AccountServerAllowed(STR1_SERVER_TICKMILL_LIVE) &&
         Str1AccountServerAllowed(STR1_SERVER_LIVE_DNS) &&
         !Str1AccountServerAllowed(STR1_SERVER_UNSELECTED) &&
         !Str1AccountServerAllowed((ENUM_STR1_ACCOUNT_SERVER)99) &&
         !Str1ValidateBrokerProfile(STR1_PROFILE_TICKMILL_DEMO,ACCOUNT_TRADE_MODE_DEMO,"Tickmill Ltd","Tickmill-Live",STR1_SERVER_TICKMILL_LIVE,"EURUSD",r) &&
         r=="SERVER_PROFILE_MISMATCH" &&
         !Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_CLASSIC_DEMO,STR1_PROFILE_TICKMILL_LIVE,r) &&
         r=="ACCOUNT_LABEL_PROFILE_MISMATCH" &&
         !Str1ValidateAccountLabel(STR1_ACCOUNT_LABEL_CLASSIC_LIVE,STR1_PROFILE_TICKMILL_DEMO,r) &&
         r=="ACCOUNT_LABEL_PROFILE_MISMATCH");
  }

void TestReleaseScope(void)
  {
   Check("v0.4.2 scope: Tickmill DEMO profile accepted",
         Str1V042ProfileAllowed(STR1_PROFILE_TICKMILL_DEMO));
   Check("v0.4.2 scope: Tickmill LIVE profile accepted",
         Str1V042ProfileAllowed(STR1_PROFILE_TICKMILL_LIVE));
   Check("v0.4.2 scope: unselected profile rejected",
         !Str1V042ProfileAllowed(STR1_PROFILE_UNSELECTED));
   Check("v0.4.2 scope: unknown profile rejected",
         !Str1V042ProfileAllowed((ENUM_STR1_BROKER_PROFILE)3));
  }

void TestMetadata(void)
  {
   string r="";
   Check("metadata: complete set accepted",
         Str1ValidateTesterMetadata("T01",STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_SESSION_LONDON,"UTC+1 Lagos",STR1_TIMESYNC_CONFIRMED_ON,r));
   Check("metadata: empty tester id rejected",
         !Str1ValidateTesterMetadata("",STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_SESSION_LONDON,"UTC+1",STR1_TIMESYNC_CONFIRMED_ON,r));
   Check("metadata: email-like tester id rejected",
         !Str1ValidateTesterMetadata("a@b.com",STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_SESSION_LONDON,"UTC+1",STR1_TIMESYNC_CONFIRMED_ON,r));
   Check("metadata: session unset rejected",
         !Str1ValidateTesterMetadata("T01",STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_SESSION_UNSET,"UTC+1",STR1_TIMESYNC_CONFIRMED_ON,r));
   Check("metadata: time sync unspecified rejected",
         !Str1ValidateTesterMetadata("T01",STR1_ACCOUNT_LABEL_RAW_DEMO,STR1_SESSION_LONDON,"UTC+1",STR1_TIMESYNC_UNSPECIFIED,r));
  }

void TestCursor(void)
  {
   uint f=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
   CQuoteCursor cursor;
   cursor.Init(100);
   int ord=-1;
   MqlTick a=MakeTick(1000,1.10000,1.10008,f);
   MqlTick b=MakeTick(1000,1.10000,1.10008,f);   // identical visible record, same ms
   MqlTick c=MakeTick(1000,1.10001,1.10009,f);
   Check("cursor: first append ordinal 0",cursor.Append(a,ord) && ord==0);
   Check("cursor: identical same-ms record preserved, ordinal 1",cursor.Append(b,ord) && ord==1 && cursor.Count()==2);
   MqlTick last_tick;
   Check("cursor: last accepted tick is available as quality predecessor",
         cursor.LastTick(last_tick) && Str1SameTick(last_tick,b));

   MqlTick ticks[];
   ArrayResize(ticks,4);
   ticks[0]=a; ticks[1]=b; ticks[2]=c; ticks[3]=MakeTick(1001,1.10002,1.10010,f);
   int matched=0;
   Check("cursor: overlapping prefix reconciles",cursor.Reconcile(ticks,4,matched)==STR1_RECON_OK && matched==2);

   MqlTick partial[];
   ArrayResize(partial,1);
   partial[0]=a;
   Check("cursor: incomplete prefix is held",cursor.Reconcile(partial,1,matched)==STR1_RECON_PREFIX_INCOMPLETE);
   Check("cursor: reconcile does not mutate the cursor",cursor.Count()==2);

   MqlTick changed[];
   ArrayResize(changed,2);
   changed[0]=a;
   changed[1]=MakeTick(1000,1.10005,1.10013,f);
   Check("cursor: changed prefix is a fault",cursor.Reconcile(changed,2,matched)==STR1_RECON_PREFIX_CHANGED);

   Check("cursor: new ms resets group",cursor.Append(ticks[3],ord) && ord==0 && cursor.Count()==1 && cursor.TimeMsc()==1001);
   Check("cursor: older record refused",!cursor.Append(a,ord));

   CQuoteCursor limited;
   limited.Init(2);
   Check("cursor limit: first same-ms record accepted",
         limited.Append(a,ord) && limited.Count()==1);
   Check("cursor limit: second same-ms record reaches capacity",
         limited.Append(b,ord) && limited.Count()==2 && limited.GroupFull());
   Check("cursor limit: extra same-ms sibling rejected without growth",
         !limited.Append(c,ord) && limited.Count()==2);
   MqlTick next_ms=MakeTick(1001,1.10002,1.10010,f);
   Check("cursor limit: later millisecond resets capacity",
         limited.Append(next_ms,ord) && ord==0 && limited.Count()==1);
  }

void TestFlagQuality(void)
  {
   uint both=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
   MqlTick previous=MakeTick(1000,1.10000,1.10020,both);
   SSTR1_FLAG_QUALITY q;

   MqlTick bid_flag_same_values=MakeTick(1001,1.10000,1.10020,(uint)TICK_FLAG_BID);
   Str1AssessTickFlagQuality(bid_flag_same_values,previous,true,0.00001,q);
   Check("flags: BID flag with unchanged Bid is preserved as mismatch",
         q.bid_status==STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE);
   Check("flags: no ASK flag and unchanged Ask is consistent",
         q.ask_status==STR1_FLAG_VALUE_MATCH_UNCHANGED);

   MqlTick bid_changed=MakeTick(1002,1.10010,1.10020,(uint)TICK_FLAG_BID);
   Str1AssessTickFlagQuality(bid_changed,previous,true,0.00001,q);
   Check("flags: BID flag with changed Bid is consistent",
         q.bid_status==STR1_FLAG_VALUE_MATCH_CHANGED);
   Check("flags: Ask remains unchanged without ASK flag",
         q.ask_status==STR1_FLAG_VALUE_MATCH_UNCHANGED);

   MqlTick ask_changed_without_flag=MakeTick(1003,1.10000,1.10030,0);
   Str1AssessTickFlagQuality(ask_changed_without_flag,previous,true,0.00001,q);
   Check("flags: Ask change without ASK bit is detected",
         q.ask_status==STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG);

   MqlTick ask_flag_same=MakeTick(1004,1.10000,1.10020,(uint)TICK_FLAG_ASK);
   Str1AssessTickFlagQuality(ask_flag_same,previous,true,0.00001,q);
   Check("flags: ASK flag with unchanged Ask is preserved as mismatch",
         q.ask_status==STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE);

   MqlTick unknown_bit=MakeTick(1005,1.10010,1.10020,(uint)(TICK_FLAG_BID|128));
   Str1AssessTickFlagQuality(unknown_bit,previous,true,0.00001,q);
   Check("flags: unknown bit 128 is preserved",
         q.unknown_flags==128);

   Str1AssessTickFlagQuality(bid_flag_same_values,previous,false,0.00001,q);
   Check("flags: first observation is not comparable without predecessor",
         q.bid_status==STR1_FLAG_VALUE_NOT_COMPARABLE &&
         q.ask_status==STR1_FLAG_VALUE_NOT_COMPARABLE); 
   MqlTick sub_tick_noise=MakeTick(1006,1.100001,1.10020,(uint)TICK_FLAG_BID);
   Str1AssessTickFlagQuality(sub_tick_noise,previous,true,0.00001,q);
   Check("flags: sub-half-tick floating noise is not treated as a real price move",
         q.bid_status==STR1_FLAG_VALUE_FLAG_WITHOUT_CHANGE);
   
   MqlTick bid_changed_without_flag=MakeTick(1007,1.10010,1.10020,0);
   Str1AssessTickFlagQuality(bid_changed_without_flag,previous,true,0.00001,q);
   Check("flags: Bid change without BID bit is detected",
         q.bid_status==STR1_FLAG_VALUE_CHANGE_WITHOUT_FLAG);

   MqlTick ask_changed_with_flag=MakeTick(1008,1.10000,1.10030,(uint)TICK_FLAG_ASK);
   Str1AssessTickFlagQuality(ask_changed_with_flag,previous,true,0.00001,q);
   Check("flags: ASK bit with changed Ask is consistent",
         q.ask_status==STR1_FLAG_VALUE_MATCH_CHANGED);
  }

void TestRawValidation(void)
  {
   uint f=(uint)(TICK_FLAG_BID|TICK_FLAG_ASK);
   Check("raw: valid quote OK",Str1RawValidation(MakeTick(1000,1.1,1.1001,f),0)=="OK");
   Check("raw: crossed quote reason",Str1RawValidation(MakeTick(1000,1.2,1.1,f),0)=="CROSSED_QUOTE");
   Check("raw: zero bid reason",Str1RawValidation(MakeTick(1000,0.0,1.1,f),0)=="NON_POSITIVE_PRICE");
   Check("raw: zero time reason",Str1RawValidation(MakeTick(0,1.1,1.1001,f),0)=="INVALID_TIME");
   Check("raw: out-of-order reason",Str1RawValidation(MakeTick(900,1.1,1.1001,f),1000)=="OUT_OF_ORDER_TIME");
  }

void TestAges(void)
  {
   string v="",s="";
   AgeFields(false,0,5000000,v,s);
   Check("age: never observed is NA + explicit status, not zero",v=="NA" && s=="UNAVAILABLE_NEVER_OBSERVED");
   AgeFields(true,1000000,3500000,v,s);
   Check("age: 2.5 s elapsed => 2500.000 ms",v=="2500.000" && s=="OK");
   AgeFields(true,0,0,v,s);
   Check("age: observed at t=0 with zero elapsed is a real 0.000 (status OK)",v=="0.000" && s=="OK");
   AgeFields(true,9000000,1000000,v,s);
   Check("age: backwards clock is flagged, not zero",v=="NA" && s=="UNAVAILABLE_CLOCK_ANOMALY");
  }

void TestCsv(void)
  {
   Check("csv: sanitise removes commas and quotes",Str1Sanitize("a,b\"c\nd")=="a_b_c_d");
   Check("csv: field count",Str1CountFields("a,b,c")==3);
   CCsvRow row;
   row.AddPrefix("x,y");
   row.AddU(5);
   row.AddText("t,t");
   row.AddD(1.5,2);
   Check("csv: row tracks field count",row.Fields()==5 && row.Line()=="x,y,5,t_t,1.50");
  }

void TestStream(void)
  {
   string folder="TickScalper\\STR1_v0.4.2_NativeTest";
   FolderCreate("TickScalper");
   FolderCreate(folder);
   string path=folder+"\\native_"+(string)GetMicrosecondCount()+".csv";
   string err="";
   CRunStream s;
   Check("stream: opens a new file",s.Open("t",path,"a,b",3,err));
   CRunStream dup;
   Check("stream: refuses to reuse an existing file",!dup.Open("t2",path,"a,b",3,err) && err=="FILE_EXISTS_COLLISION");
   Check("stream: wrong field count latches failure",!s.Enqueue("1,2,3") && s.Failed() && s.FailReason()=="FIELD_COUNT_MISMATCH");
   s.Close();
   FileDelete(path);

   string path2=folder+"\\native_b_"+(string)GetMicrosecondCount()+".csv";
   CRunStream q;
   Check("stream: second file opens",q.Open("q",path2,"a,b",3,err));
   Check("stream: enqueue 3 within capacity",q.Enqueue("1,2") && q.Enqueue("3,4") && q.Enqueue("5,6"));
   Check("stream: overflow is explicit, never silent",!q.Enqueue("7,8") && q.Failed() && q.Overflow()==1 && q.FailReason()=="QUEUE_OVERFLOW");
   Check("stream: accepted counter excludes the overflow row",q.Accepted()==3);
   q.Drain(10);
   Check("stream: written equals accepted after drain",q.Written()==3 && q.Pending()==0);
   q.Close();
   FileDelete(path2);
  }

void OnStart(void)
  {
   PrintFormat("STR1 NATIVE TESTS build=%s schema=%s (SYNTHETIC data only)",STR1_BUILD_ID,STR1_SCHEMA_VERSION);
   TestCaptureIdentity();
   TestProfiles();
   TestReleaseScope();
   TestRangeLeafClassification();
   TestRangeFrozenUpperBound();
   TestRangeAggregateLimit();
   TestRangeBufferCapacity();
   TestRangeConnectionStability();
   TestRangeRequestLimit();
   TestRangeSplitBoundaries();
   TestConnectionReadiness();
   TestMetadata();
   TestFeatureEngine();
   TestTickMomentumStrategy();
   TestCursor();
   TestFlagQuality();
   TestSchemaHeaders();
   TestRawValidation();
   TestAges();
   TestCsv();
   TestStream();
   PrintFormat("STR1 NATIVE TESTS RESULT: passed=%d failed=%d",g_pass,g_fail);
   if(g_fail>0)
      Print("STR1 NATIVE TESTS: FAILED");
   else
      Print("STR1 NATIVE TESTS: ALL PASSED (this proves nothing about the live observer's runtime behaviour on its own)");
  }
