//+------------------------------------------------------------------+
//| STR1_PolicySetup.mqh                                             |
//| Explicit, owner-run first initialisation of one DEMO account.    |
//| The only code that creates a ledger, a journal, a first policy   |
//| binding or the setup audit. It never replaces, changes or removes |
//| an existing file, and contains no trade or HALT operation.       |
//+------------------------------------------------------------------+
#ifndef STR1_POLICY_SETUP_MQH
#define STR1_POLICY_SETUP_MQH

#include "STR1_SetupAudit.mqh"
#include "STR1_EvidenceLog.mqh"

#define STR1_SETUP_TOOL_VERSION "1.000"
#define STR1_SETUP_PHRASE "BIND_STR1_POLICY_FOR_THIS_DEMO_ACCOUNT"
#define STR1_SETUP_COMPANY "Tickmill Ltd"
#define STR1_SETUP_SERVER "Tickmill-Demo"
#define STR1_SETUP_CURRENCY "USD"
#define STR1_SETUP_CLASSIFICATION "NEW_ACCOUNT_OWNER_DECLARED"

class CSTR1PolicySetup
  {
private:
   int m_instance_handle;
   int m_ledger_lock_handle;
   int m_journal_lock_handle;

   bool Positive(const double value) { return(MathIsValidNumber(value) && value>0.0); }
   bool NotNegative(const double value) { return(MathIsValidNumber(value) && value>=0.0); }

   void ReleaseLocks(void)
     {
      if(m_journal_lock_handle!=INVALID_HANDLE) FileClose(m_journal_lock_handle);
      if(m_ledger_lock_handle!=INVALID_HANDLE) FileClose(m_ledger_lock_handle);
      if(m_instance_handle!=INVALID_HANDLE) FileClose(m_instance_handle);
      m_journal_lock_handle=INVALID_HANDLE;
      m_ledger_lock_handle=INVALID_HANDLE;
      m_instance_handle=INVALID_HANDLE;
     }

   int OpenExclusive(const string path)
     {
      return FileOpen(path,FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
     }

   // Absent means proven absent; an unreadable or blocked path is not absent.
   bool Absent(const string path)
     {
      ResetLastError();
      return(!FileIsExist(path,FILE_COMMON) && GetLastError()==ERR_FILE_NOT_EXIST);
     }

   bool FileHoldsExactly(const string path,const string content)
     {
      int handle=FileOpen(path,FILE_READ|FILE_BIN|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE) return false;
      ulong size=FileSize(handle);
      bool same=(size==(ulong)StringLen(content));
      if(same && size>0)
         same=(FileReadString(handle,(int)size)==content);
      FileClose(handle);
      return same;
     }

   // Creates one file: write a temporary file, read it back, then move it to a
   // name that must still be free. FileMove without FILE_REWRITE refuses an
   // existing destination. A leftover temporary file is reported by the next
   // run and never removed here.
   bool CreateNewFile(const string path,const string content,const int stage,string &reason)
     {
      string temporary=path+".tmp";
      if(!Absent(path) || !Absent(temporary))
        {
         reason="SETUP_REFUSES_TO_REPLACE_EXISTING_FILE "+path;
         return false;
        }
      ResetLastError();
      int handle=FileOpen(temporary,FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
      if(handle==INVALID_HANDLE)
        {
         reason="SETUP_TEMPORARY_FILE_OPEN_FAILED error="+(string)GetLastError();
         return false;
        }
      uint written=(content==""?0:FileWriteString(handle,content));
      FileFlush(handle);
      FileClose(handle);
      if(written!=(uint)StringLen(content) || !FileHoldsExactly(temporary,content))
        {
         reason="SETUP_TEMPORARY_FILE_WRITE_OR_READBACK_FAILED "+temporary;
         return false;
        }
      STR1_CRASH_POINT(stage)
      ResetLastError();
      if(!FileMove(temporary,FILE_COMMON,path,FILE_COMMON))
        {
         reason="SETUP_MOVE_REFUSED_DESTINATION_NOT_FREE error="+(string)GetLastError()+" "+path;
         return false;
        }
      if(!FileHoldsExactly(path,content))
        {
         reason="SETUP_FINAL_READBACK_FAILED "+path;
         return false;
        }
      STR1_CRASH_POINT(stage+1)
      return true;
     }

   // In this terminal's own folder: ties the account to this installation.
   bool CreateWitness(const string path,string &reason)
     {
      CSTR1Witness witness;
      witness.SetPath(path);
      if(witness.Create()) return true;
      reason="SETUP_WITNESS_NOT_CREATED "+path;
      return false;
     }

   bool CommitUnderInstanceLock(const STR1_SetupPaths &paths,const STR1_RiskPolicy &policy,
                                const STR1_AccountIdentity &identity,string &reason)
     {
      STR1_SetupRecord record;
      record.stage="INTENT";
      record.setup_id="SETUP_"+StringFormat("%I64d",(long)TimeLocal())+"_"+
                      (string)GetTickCount();
      record.tool_version=STR1_SETUP_TOOL_VERSION;
      record.account_key=paths.account_key;
      record.company=identity.company;
      record.server=identity.server;
      record.currency=identity.currency;
      record.mode=(string)(int)identity.trade_mode;
      record.policy_id=policy.policy_id;
      string limits[];
      STR1_PolicyLimitTexts(policy,limits);
      for(int i=0;i<STR1_SETUP_LIMITS;i++) record.limits[i]=limits[i];
      record.fingerprint=STR1_PolicyFingerprintText(policy);
      record.classification=STR1_SETUP_CLASSIFICATION;
      record.server_time=STR1_ServerTime();
      record.local_time=TimeLocal();
      if(record.server_time<=0)
        {
         reason="SETUP_SERVER_TIME_UNAVAILABLE";
         return false;
        }
      if(!CreateNewFile(paths.intent,STR1_SetupRecordLine(record)+"\r\n",1,reason)) return false;

      m_ledger_lock_handle=OpenExclusive(paths.ledger_lock);
      m_journal_lock_handle=OpenExclusive(paths.journal_lock);
      if(m_ledger_lock_handle==INVALID_HANDLE || m_journal_lock_handle==INVALID_HANDLE)
        {
         reason="SETUP_LEDGER_OR_JOURNAL_LOCK_UNAVAILABLE";
         return false;
        }
      STR1_CRASH_POINT(3)
      if(!CreateNewFile(paths.ledger,"",4,reason)) return false;
      if(!CreateNewFile(paths.journal,"",6,reason)) return false;
      if(!CreateNewFile(paths.policy,"STR1POLICY1|"+record.fingerprint+"|"+
                        record.policy_id+"\r\n",8,reason)) return false;
      if(!CreateWitness(paths.witness_ledger,reason) || !CreateWitness(paths.witness_journal,reason) ||
         !CreateWitness(paths.witness_run,reason) || !CreateWitness(paths.witness_charts,reason)) return false;
      record.stage="COMMITTED";
      record.server_time=STR1_ServerTime();
      record.local_time=TimeLocal();
      if(!CreateNewFile(paths.audit,STR1_SetupRecordLine(record)+"\r\n",10,reason)) return false;

      STR1_SetupRecord verified;
      datetime intent_time=0;
      if(STR1_SetupEvidence(paths,identity,verified,intent_time,reason)!=
         STR1_SETUP_EVIDENCE_COMMITTED)
        {
         reason="SETUP_FINAL_EVIDENCE_CHECK_FAILED "+reason;
         return false;
        }
      return true;
     }

public:
   CSTR1PolicySetup(void)
     {
      m_instance_handle=INVALID_HANDLE;
      m_ledger_lock_handle=INVALID_HANDLE;
      m_journal_lock_handle=INVALID_HANDLE;
     }
   ~CSTR1PolicySetup(void) { ReleaseLocks(); }

   // Every field is checked by name. Nothing is defaulted, rounded or adjusted.
   bool ValidatePolicyValues(const STR1_RiskPolicy &p,string &reason)
     {
      reason="";
      if(!STR1_IsSafeToken(p.policy_id,3,32)) reason="policy_id";
      else if(p.expected_company!=STR1_SETUP_COMPANY) reason="expected_company";
      else if(p.expected_server!=STR1_SETUP_SERVER) reason="expected_server";
      else if(p.expected_account_currency!=STR1_SETUP_CURRENCY) reason="expected_account_currency";
      else if(p.expected_account_login<=0) reason="expected_account_login";
      else if(p.expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO) reason="expected_account_mode";
      else if(!Positive(p.max_trade_risk_currency)) reason="max_trade_risk_currency";
      else if(!Positive(p.max_order_volume_lots) || p.max_order_volume_lots>0.01) reason="max_order_volume_lots";
      else if(!Positive(p.max_total_open_risk_currency)) reason="max_total_open_risk_currency";
      else if(!Positive(p.max_symbol_open_risk_currency)) reason="max_symbol_open_risk_currency";
      else if(!Positive(p.max_strategy_open_risk_currency)) reason="max_strategy_open_risk_currency";
      else if(!Positive(p.max_margin_use_percent_equity) || p.max_margin_use_percent_equity>4.0) reason="max_margin_use_percent_equity";
      else if(!Positive(p.max_daily_loss_currency)) reason="max_daily_loss_currency";
      else if(p.max_open_positions<1 || p.max_open_positions>2) reason="max_open_positions";
      else if(!NotNegative(p.commission_reserve_per_lot)) reason="commission_reserve_per_lot";
      else if(!NotNegative(p.swap_reserve_per_lot)) reason="swap_reserve_per_lot";
      else if(!NotNegative(p.slippage_reserve_per_lot)) reason="slippage_reserve_per_lot";
      else if(!NotNegative(p.other_fee_reserve_per_lot)) reason="other_fee_reserve_per_lot";
      else if(p.max_entry_deviation_points<0) reason="max_entry_deviation_points";
      if(reason=="") return true;
      reason="SETUP_VALUE_MISSING_OR_INVALID "+reason;
      return false;
     }

   bool ValidateIdentity(const STR1_RiskPolicy &p,const STR1_AccountIdentity &identity,string &reason)
     {
      reason="";
      if(identity.trade_mode!=ACCOUNT_TRADE_MODE_DEMO) reason="SETUP_REQUIRES_DEMO_ACCOUNT";
      else if(identity.company!=p.expected_company) reason="SETUP_ACCOUNT_COMPANY_MISMATCH";
      else if(identity.server!=p.expected_server) reason="SETUP_ACCOUNT_SERVER_MISMATCH";
      else if(identity.currency!=p.expected_account_currency) reason="SETUP_ACCOUNT_CURRENCY_MISMATCH";
      else if(identity.login<=0 || identity.login!=p.expected_account_login) reason="SETUP_ACCOUNT_LOGIN_MISMATCH";
      else if(MQLInfoInteger(MQL_TESTER)) reason="SETUP_NOT_ALLOWED_IN_STRATEGY_TESTER";
      if(reason!="") return false;
#ifdef STR1_FAULT_INJECTION
      if(g_str1_faults.sim_identity!=0) return true;
#endif
      if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
         reason="SETUP_REQUIRES_HEDGING_ACCOUNT";
      return(reason=="");
     }

   // Any trace of earlier use or of an unfinished setup is refused, by name.
   bool ConfirmNoExistingState(const STR1_SetupPaths &paths,string &reason)
     {
      string found="";
      string targets[];
      ArrayResize(targets,11);
      targets[0]=paths.intent;
      targets[1]=paths.audit;
      targets[2]=paths.policy;
      targets[3]=paths.ledger;
      targets[4]=paths.journal;
      targets[5]=paths.kill;
      targets[6]=paths.halt;
      targets[7]=paths.ledger_lock;
      targets[8]=paths.journal_lock;
      targets[9]=paths.run;
      targets[10]=paths.charts;
      for(int i=0;i<ArraySize(targets);i++)
        {
         if(!Absent(targets[i])) found+=" "+targets[i];
         if(i<5 && !Absent(targets[i]+".tmp")) found+=" "+targets[i]+".tmp";
        }
      string witnesses[]={paths.witness_ledger,paths.witness_journal,paths.witness_run,paths.witness_charts};
      for(int i=0;i<ArraySize(witnesses);i++)
        {
         ResetLastError();
         if(FileIsExist(witnesses[i]) || GetLastError()!=ERR_FILE_NOT_EXIST) found+=" "+witnesses[i];
        }
      if(found=="") return true;
      bool interrupted=((!Absent(paths.intent) || !Absent(paths.intent+".tmp")) &&
                        Absent(paths.audit));
      reason=(interrupted?"SETUP_PREVIOUS_RUN_INTERRUPTED_OWNER_REVIEW_REQUIRED":
                          "SETUP_REFUSES_EXISTING_STATE")+found;
      return false;
     }

   // All checks, no writes.
   bool Check(const string root,const STR1_RiskPolicy &policy,
              const bool owner_declares_never_used,STR1_SetupPaths &paths,
              STR1_AccountIdentity &identity,string &reason)
     {
      reason="";
      STR1_ReadAccountIdentity(identity);
      if(!ValidatePolicyValues(policy,reason)) return false;
      if(!ValidateIdentity(policy,identity,reason)) return false;
      STR1_BuildSetupPaths(root,STR1_AccountKeyFor(identity),paths);
      if(!ConfirmNoExistingState(paths,reason)) return false;
      if(!STR1_BrokerShowsNoActivitySince(0,reason)) return false;
      if(!owner_declares_never_used)
        {
         reason="SETUP_OWNER_DECLARATION_ACCOUNT_NEVER_USED_REQUIRED";
         return false;
        }
      return true;
     }

   string Describe(const STR1_RiskPolicy &p,const STR1_SetupPaths &paths)
     {
      string login=(string)p.expected_account_login;
      string masked=(StringLen(login)>3?"***"+StringSubstr(login,StringLen(login)-3):"***");
      // Limits are shown exactly as they enter the fingerprint.
      string limits[];
      STR1_PolicyLimitTexts(p,limits);
      string labels[]={"Max trade risk","Max order volume (lots)","Max total open risk",
                       "Max symbol open risk","Max strategy open risk",
                       "Max margin use (% of equity)","Max daily loss","Max open positions",
                       "Commission reserve per lot","Swap reserve per lot",
                       "Slippage reserve per lot","Other fee reserve per lot",
                       "Max entry deviation (points)"};
      string text="Account: "+p.expected_company+" / "+p.expected_server+" / "+
                  p.expected_account_currency+" / login "+masked+" / DEMO\n"+
                  "Policy id: "+p.policy_id+"\n";
      for(int i=0;i<STR1_SETUP_LIMITS;i++) text+=labels[i]+": "+limits[i]+"\n";
      text+="Master enabled: not stored by this tool\n";
      text+="Fingerprint: "+STR1_PolicyFingerprintText(p)+"\n";
      text+="Target: "+paths.policy;
      if(p.max_trade_risk_currency>p.max_total_open_risk_currency ||
         p.max_trade_risk_currency>p.max_symbol_open_risk_currency ||
         p.max_trade_risk_currency>p.max_strategy_open_risk_currency)
         text+="\nWARNING: trade risk is above a total, symbol or strategy limit.";
      if(p.max_symbol_open_risk_currency>p.max_total_open_risk_currency ||
         p.max_strategy_open_risk_currency>p.max_total_open_risk_currency)
         text+="\nWARNING: a symbol or strategy limit is above the total limit.";
      return text;
     }

   bool Confirmed(const STR1_RiskPolicy &policy,const string typed_fingerprint,
                  const string typed_phrase,string &reason)
     {
      reason="";
      if(typed_phrase!=STR1_SETUP_PHRASE) reason="SETUP_CONFIRMATION_PHRASE_MISMATCH";
      else if(typed_fingerprint!=STR1_PolicyFingerprintText(policy))
         reason="SETUP_TYPED_FINGERPRINT_DOES_NOT_MATCH_CURRENT_VALUES";
      return(reason=="");
     }

   bool Commit(const string root,const STR1_RiskPolicy &policy,
               const bool owner_declares_never_used,const string typed_fingerprint,
               const string typed_phrase,string &reason)
     {
      STR1_SetupPaths paths;
      STR1_AccountIdentity identity;
      if(!Confirmed(policy,typed_fingerprint,typed_phrase,reason)) return false;
      if(!Check(root,policy,owner_declares_never_used,paths,identity,reason)) return false;
      m_instance_handle=OpenExclusive(paths.instance);
      if(m_instance_handle==INVALID_HANDLE)
        {
         reason="SETUP_HARNESS_OR_ANOTHER_SETUP_IS_RUNNING";
         return false;
        }
      // Same checks again, now that no harness or second setup can interfere.
      bool ok=Check(root,policy,owner_declares_never_used,paths,identity,reason) &&
              CommitUnderInstanceLock(paths,policy,identity,reason);
      ReleaseLocks();
      if(!ok && reason=="") reason="SETUP_STOPPED_BEFORE_COMPLETION";
      return ok;
     }
  };

#endif // STR1_POLICY_SETUP_MQH
