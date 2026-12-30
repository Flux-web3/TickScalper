//+------------------------------------------------------------------+
//| STR1_SetupAudit.mqh                                              |
//| Read-only side of the explicit account-initialisation evidence.  |
//| This file never creates, changes or deletes anything. Only       |
//| STR1_PolicySetup.mqh (the owner's setup tool) writes these files. |
//+------------------------------------------------------------------+
#ifndef STR1_SETUP_AUDIT_MQH
#define STR1_SETUP_AUDIT_MQH

#include "STR1_ExecutionContracts.mqh"

// One CR LF record per file, 28 fields:
// schema|stage|setup_id|tool_version|account_key|company|server|currency|mode|
// policy_id|13 limits (fingerprint order)|fingerprint|classification|
// server_time|local_time|checksum
#define STR1_SETUP_SCHEMA "STR1SETUP1"
#define STR1_SETUP_FIELDS 28
#define STR1_SETUP_LIMITS 13
#define STR1_SETUP_EVIDENCE_ABSENT    0
#define STR1_SETUP_EVIDENCE_COMMITTED 1
#define STR1_SETUP_EVIDENCE_INVALID   2

struct STR1_AccountIdentity
  {
   string company;
   string server;
   string currency;
   long   login;
   long   trade_mode;
  };

struct STR1_SetupPaths
  {
   string account_key;
   string risk_folder;
   string pending_folder;
   string setup_folder;
   string ledger;
   string ledger_lock;
   string kill;
   string halt;
   string policy;
   string journal;
   string journal_lock;
   string intent;
   string audit;
   string instance;
   string run;             // run register
   string charts;          // chart register
   // The next four are in this terminal's MQL5\Files, not in Common\Files.
   string witness_ledger;
   string witness_journal;
   string witness_run;
   string witness_charts;
  };

struct STR1_SetupRecord
  {
   string   stage;
   string   setup_id;
   string   tool_version;
   string   account_key;
   string   company;
   string   server;
   string   currency;
   string   mode;
   string   policy_id;
   string   limits[STR1_SETUP_LIMITS];
   string   fingerprint;
   string   classification;
   datetime server_time;
   datetime local_time;
  };

void STR1_BuildSetupPaths(const string root,const string key,STR1_SetupPaths &paths)
  {
   paths.account_key=key;
   paths.risk_folder=root+"\\SharedRisk";
   paths.pending_folder=root+"\\PendingOrders";
   paths.setup_folder=root+"\\PolicySetup";
   paths.ledger=paths.risk_folder+"\\"+key+".events";
   paths.ledger_lock=paths.risk_folder+"\\"+key+".lock";
   paths.kill=paths.risk_folder+"\\"+key+".kill";
   paths.halt=paths.risk_folder+"\\"+key+".halt";
   paths.policy=paths.risk_folder+"\\"+key+".policy";
   paths.journal=paths.pending_folder+"\\"+key+".events";
   paths.journal_lock=paths.pending_folder+"\\"+key+".lock";
   paths.intent=paths.setup_folder+"\\"+key+".intent";
   paths.audit=paths.setup_folder+"\\"+key+".audit";
   paths.instance=root+"\\DemoHarness\\"+key+".instance";
   paths.run=root+"\\Runs\\"+key+".events";
   paths.charts=root+"\\ChartRisk\\"+key+".events";
   string local=root+"\\Witness\\"+key;
   paths.witness_ledger=local+".ledger";
   paths.witness_journal=local+".journal";
   paths.witness_run=local+".run";
   paths.witness_charts=local+".charts";
  }

#ifdef STR1_FAULT_INJECTION
STR1_AccountIdentity g_str1_test_identity;
#endif

void STR1_ReadAccountIdentity(STR1_AccountIdentity &identity)
  {
#ifdef STR1_FAULT_INJECTION
   if(g_str1_faults.sim_identity!=0)
     {
      identity=g_str1_test_identity;
      return;
     }
#endif
   identity.company=AccountInfoString(ACCOUNT_COMPANY);
   identity.server=AccountInfoString(ACCOUNT_SERVER);
   identity.currency=AccountInfoString(ACCOUNT_CURRENCY);
   identity.login=AccountInfoInteger(ACCOUNT_LOGIN);
   identity.trade_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
  }

string STR1_AccountKeyFor(const STR1_AccountIdentity &identity)
  {
   return (string)STR1_Hash64(identity.company+"|"+identity.server+"|"+
                              (string)identity.login+"|"+identity.currency);
  }

// The 13 limits in fingerprint order, formatted exactly as the governor does.
void STR1_PolicyLimitTexts(const STR1_RiskPolicy &policy,string &limits[])
  {
   ArrayResize(limits,STR1_SETUP_LIMITS);
   limits[0]=DoubleToString(policy.max_trade_risk_currency,12);
   limits[1]=DoubleToString(policy.max_order_volume_lots,12);
   limits[2]=DoubleToString(policy.max_total_open_risk_currency,12);
   limits[3]=DoubleToString(policy.max_symbol_open_risk_currency,12);
   limits[4]=DoubleToString(policy.max_strategy_open_risk_currency,12);
   limits[5]=DoubleToString(policy.max_margin_use_percent_equity,12);
   limits[6]=DoubleToString(policy.max_daily_loss_currency,12);
   limits[7]=(string)policy.max_open_positions;
   limits[8]=DoubleToString(policy.commission_reserve_per_lot,12);
   limits[9]=DoubleToString(policy.swap_reserve_per_lot,12);
   limits[10]=DoubleToString(policy.slippage_reserve_per_lot,12);
   limits[11]=DoubleToString(policy.other_fee_reserve_per_lot,12);
   limits[12]=(string)policy.max_entry_deviation_points;
  }

string STR1_FingerprintFromTexts(const string policy_id,const string company,
                                 const string server,const string currency,
                                 const long login,const string mode,
                                 const string &limits[])
  {
   string serialized=policy_id+"|"+company+"|"+server+"|"+currency+"|"+
                     (string)login+"|"+mode;
   for(int i=0;i<STR1_SETUP_LIMITS;i++) serialized+="|"+limits[i];
   return (string)STR1_Hash64(serialized);
  }

string STR1_PolicyFingerprintText(const STR1_RiskPolicy &policy)
  {
   string limits[];
   STR1_PolicyLimitTexts(policy,limits);
   return STR1_FingerprintFromTexts(policy.policy_id,policy.expected_company,
                                    policy.expected_server,
                                    policy.expected_account_currency,
                                    policy.expected_account_login,
                                    (string)policy.expected_account_mode,limits);
  }

string STR1_SetupRecordLine(const STR1_SetupRecord &record)
  {
   string line=string(STR1_SETUP_SCHEMA)+"|"+record.stage+"|"+record.setup_id+"|"+
               record.tool_version+"|"+record.account_key+"|"+record.company+"|"+
               record.server+"|"+record.currency+"|"+record.mode+"|"+record.policy_id;
   for(int i=0;i<STR1_SETUP_LIMITS;i++) line+="|"+record.limits[i];
   line+="|"+record.fingerprint+"|"+record.classification+"|"+
         StringFormat("%I64d",(long)record.server_time)+"|"+
         StringFormat("%I64d",(long)record.local_time);
   return line+"|"+(string)STR1_Hash64(line);
  }

bool STR1_ParseSetupRecord(const string line,STR1_SetupRecord &record,string &reason)
  {
   reason="";
   string fields[];
   int count=StringSplit(line,(ushort)StringGetCharacter("|",0),fields);
   if(count<1 || fields[0]!=STR1_SETUP_SCHEMA)
     {
      reason=STR1_CLASS_UNSUPPORTED_SCHEMA+"SETUP_RECORD_SCHEMA";
      return false;
     }
   if(count!=STR1_SETUP_FIELDS)
     {
      reason=STR1_CLASS_CORRUPT+"SETUP_RECORD_WIDTH_"+(string)count;
      return false;
     }
   record.stage=fields[1];
   record.setup_id=fields[2];
   record.tool_version=fields[3];
   record.account_key=fields[4];
   record.company=fields[5];
   record.server=fields[6];
   record.currency=fields[7];
   record.mode=fields[8];
   record.policy_id=fields[9];
   for(int i=0;i<STR1_SETUP_LIMITS;i++) record.limits[i]=fields[10+i];
   record.fingerprint=fields[23];
   record.classification=fields[24];
   record.server_time=(datetime)StringToInteger(fields[25]);
   record.local_time=(datetime)StringToInteger(fields[26]);
   // Rebuilding the line proves canonical numbers and the checksum together.
   if(STR1_SetupRecordLine(record)!=line)
     {
      reason=STR1_CLASS_CORRUPT+"SETUP_RECORD_CHECKSUM_OR_FORM";
      return false;
     }
   if((record.stage!="INTENT" && record.stage!="COMMITTED") ||
      !STR1_IsSafeToken(record.setup_id,6,48) ||
      !STR1_IsSafeToken(record.tool_version,1,24) ||
      !STR1_IsSafeToken(record.account_key,1,48) ||
      !STR1_IsSafeToken(record.policy_id,3,32) ||
      !STR1_IsSafeToken(record.fingerprint,1,24) ||
      !STR1_IsSafeToken(record.classification,3,48) ||
      record.company=="" || record.server=="" || record.currency=="" ||
      record.server_time<=0 || record.local_time<=0)
     {
      reason=STR1_CLASS_CORRUPT+"SETUP_RECORD_FIELDS_INVALID";
      return false;
     }
   return true;
  }

// Shared read of a file that must hold exactly one strict record.
bool STR1_ReadSingleRecordFile(const string path,string &line,string &reason)
  {
   reason="";
   line="";
   if(!FileIsExist(path,FILE_COMMON))
     {
      reason=STR1_CLASS_MISSING+"FILE_NOT_FOUND";
      return false;
     }
   int handle=INVALID_HANDLE;
   for(int attempt=0;attempt<STR1_FILE_LOCK_ATTEMPTS;attempt++)
     {
      ResetLastError();
      handle=FileOpen(path,FILE_READ|FILE_BIN|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ);
      if(handle!=INVALID_HANDLE) break;
      Sleep(STR1_FILE_LOCK_RETRY_MS);
     }
   if(handle==INVALID_HANDLE)
     {
      reason=STR1_CLASS_CORRUPT+"FILE_OPEN_FAILED error="+(string)GetLastError();
      return false;
     }
   string records[];
   bool ok=STR1_ReadStrictRecords(handle,records,reason);
   FileClose(handle);
   if(!ok) return false;
   if(ArraySize(records)!=1)
     {
      reason=(ArraySize(records)==0?STR1_CLASS_EMPTY_UNPROVEN:STR1_CLASS_CORRUPT)+
             "EXPECTED_ONE_RECORD_FOUND_"+(string)ArraySize(records);
      return false;
     }
   line=records[0];
   return true;
  }

bool STR1_ReadPolicyBindingFile(const string path,string &fingerprint,
                                string &policy_id,string &reason)
  {
   fingerprint="";
   policy_id="";
   string line="";
   if(!STR1_ReadSingleRecordFile(path,line,reason)) return false;
   string fields[];
   int count=StringSplit(line,(ushort)StringGetCharacter("|",0),fields);
   if(count!=3 || fields[0]!="STR1POLICY1" ||
      !STR1_IsSafeToken(fields[1],1,24) || !STR1_IsSafeToken(fields[2],3,32))
     {
      reason=STR1_CLASS_CORRUPT+"ACCOUNT_POLICY_BINDING_SCHEMA_OR_CONTENT_INVALID";
      return false;
     }
   fingerprint=fields[1];
   policy_id=fields[2];
   return true;
  }

// True only when the terminal is connected and reports a flat account with no
// order and no trade deal since the given time. Balance entries are allowed.
// MT5 cannot prove that its local history is complete, so this result is never
// sufficient evidence on its own.
bool STR1_BrokerShowsNoActivitySince(const datetime from,string &reason)
  {
   reason="";
   datetime now=STR1_ServerTime();
   int positions=PositionsTotal(),orders=OrdersTotal();
   int history_orders=0,trade_deals=0;
   bool connected=(TerminalInfoInteger(TERMINAL_CONNECTED)!=0);
   bool selected=(now>0 && HistorySelect(from,now+86400));
   if(selected)
     {
      history_orders=HistoryOrdersTotal();
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0) { selected=false; break; }
         long type=HistoryDealGetInteger(deal,DEAL_TYPE);
         if(type==DEAL_TYPE_BUY || type==DEAL_TYPE_SELL) trade_deals++;
        }
     }
#ifdef STR1_FAULT_INJECTION
   if(g_str1_faults.sim_identity!=0) connected=true;
   if(g_str1_faults.sim_history_fail!=0) selected=false;
   history_orders+=g_str1_faults.sim_history_orders;
   trade_deals+=g_str1_faults.sim_history_deals;
   positions+=g_str1_faults.sim_exposure;
#endif
   if(!connected || !selected)
      reason="BROKER_HISTORY_UNAVAILABLE_CANNOT_PROVE_NO_ACTIVITY";
   else if(positions>0 || orders>0)
      reason="ACCOUNT_NOT_FLAT";
   else if(history_orders>0 || trade_deals>0)
      reason="BROKER_HISTORY_SHOWS_TRADING_ACTIVITY";
   return(reason=="");
  }

// Validates the whole initialisation evidence chain for one account:
// INTENT record, COMMITTED record, and the policy binding they describe.
// COMMITTED proves only that explicit setup finished. It says nothing about
// the health of the ledger or journal and authorises no trading.
int STR1_SetupEvidence(const STR1_SetupPaths &paths,const STR1_AccountIdentity &identity,
                       STR1_SetupRecord &audit,datetime &intent_time,string &reason)
  {
   reason="";
   intent_time=0;
   bool has_audit=FileIsExist(paths.audit,FILE_COMMON);
   bool has_intent=FileIsExist(paths.intent,FILE_COMMON);
   if(!has_audit)
     {
      if(has_intent || FileIsExist(paths.intent+".tmp",FILE_COMMON) ||
         FileIsExist(paths.audit+".tmp",FILE_COMMON))
        {
         reason="SETUP_INTERRUPTED_BEFORE_COMMIT_OWNER_REVIEW_REQUIRED";
         return STR1_SETUP_EVIDENCE_INVALID;
        }
      reason="SETUP_AUDIT_MISSING";
      return STR1_SETUP_EVIDENCE_ABSENT;
     }
   string line="",detail="";
   if(!STR1_ReadSingleRecordFile(paths.audit,line,detail) ||
      !STR1_ParseSetupRecord(line,audit,detail) || audit.stage!="COMMITTED")
     {
      reason="SETUP_AUDIT_MALFORMED "+detail;
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   STR1_SetupRecord intent;
   if(!STR1_ReadSingleRecordFile(paths.intent,line,detail) ||
      !STR1_ParseSetupRecord(line,intent,detail) || intent.stage!="INTENT")
     {
      reason="SETUP_INTENT_MISSING_OR_MALFORMED "+detail;
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   if(intent.setup_id!=audit.setup_id || intent.account_key!=audit.account_key ||
      intent.fingerprint!=audit.fingerprint || intent.policy_id!=audit.policy_id ||
      intent.server_time>audit.server_time)
     {
      reason="SETUP_AUDIT_DOES_NOT_MATCH_ITS_INTENT";
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   if(audit.account_key!=paths.account_key || audit.company!=identity.company ||
      audit.server!=identity.server || audit.currency!=identity.currency ||
      audit.mode!=(string)(int)identity.trade_mode)
     {
      reason="SETUP_AUDIT_ACCOUNT_IDENTITY_MISMATCH";
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   string limits[];
   ArrayResize(limits,STR1_SETUP_LIMITS);
   for(int i=0;i<STR1_SETUP_LIMITS;i++) limits[i]=audit.limits[i];
   if(STR1_FingerprintFromTexts(audit.policy_id,audit.company,audit.server,
                                audit.currency,identity.login,audit.mode,limits)!=
      audit.fingerprint)
     {
      reason="SETUP_AUDIT_FINGERPRINT_DOES_NOT_MATCH_ITS_VALUES";
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   string bound_fingerprint="",bound_policy_id="";
   if(!STR1_ReadPolicyBindingFile(paths.policy,bound_fingerprint,bound_policy_id,detail))
     {
      reason="SETUP_AUDIT_PRESENT_BUT_POLICY_BINDING_UNREADABLE "+detail;
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   if(bound_fingerprint!=audit.fingerprint || bound_policy_id!=audit.policy_id)
     {
      reason="SETUP_AUDIT_DOES_NOT_MATCH_POLICY_BINDING";
      return STR1_SETUP_EVIDENCE_INVALID;
     }
   intent_time=intent.server_time;
   return STR1_SETUP_EVIDENCE_COMMITTED;
  }

#endif // STR1_SETUP_AUDIT_MQH
