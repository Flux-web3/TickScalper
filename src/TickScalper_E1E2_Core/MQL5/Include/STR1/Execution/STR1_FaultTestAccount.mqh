//+------------------------------------------------------------------+
//| STR1_FaultTestAccount.mqh                                        |
//| TEST ONLY. Disposable accounts for the offline fault scripts.    |
//| Empty unless STR1_FAULT_INJECTION is defined. The numbers below  |
//| are arbitrary test data, not recommended or approved risk limits. |
//+------------------------------------------------------------------+
#ifndef STR1_FAULT_TEST_ACCOUNT_MQH
#define STR1_FAULT_TEST_ACCOUNT_MQH
#ifdef STR1_FAULT_INJECTION

#include "STR1_PolicySetup.mqh"

#define STR1_FAULT_ROOT "TickScalper\\FaultTest"

// Makes the disposable account for this seed the current one; returns its key.
string STR1_FaultUseAccount(const string seed)
  {
   g_str1_faults.sim_identity=1;
   g_str1_test_identity.company=STR1_SETUP_COMPANY;
   g_str1_test_identity.server=STR1_SETUP_SERVER;
   g_str1_test_identity.currency=STR1_SETUP_CURRENCY;
   g_str1_test_identity.login=(long)(STR1_Hash64(seed)%1000000000000000)+1;
   g_str1_test_identity.trade_mode=ACCOUNT_TRADE_MODE_DEMO;
   return STR1_AccountKeyFor(g_str1_test_identity);
  }

void STR1_FaultPolicy(STR1_RiskPolicy &policy)
  {
   ZeroMemory(policy);
   policy.policy_id="FAULT_POLICY";
   policy.expected_company=g_str1_test_identity.company;
   policy.expected_server=g_str1_test_identity.server;
   policy.expected_account_currency=g_str1_test_identity.currency;
   policy.expected_account_login=g_str1_test_identity.login;
   policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO;
   policy.master_enabled=true;
   policy.max_trade_risk_currency=11.0;
   policy.max_order_volume_lots=0.01;
   policy.max_total_open_risk_currency=22.0;
   policy.max_symbol_open_risk_currency=13.0;
   policy.max_strategy_open_risk_currency=14.0;
   policy.max_margin_use_percent_equity=1.5;
   policy.max_daily_loss_currency=33.0;
   policy.max_open_positions=1;
   policy.commission_reserve_per_lot=7.0;
   policy.swap_reserve_per_lot=1.0;
   policy.slippage_reserve_per_lot=2.0;
   policy.other_fee_reserve_per_lot=0.5;
   policy.max_entry_deviation_points=50;
  }

// Runs the real setup code for the seed's account.
bool STR1_FaultEstablish(const string seed,string &reason)
  {
   STR1_FaultUseAccount(seed);
   STR1_RiskPolicy policy;
   STR1_FaultPolicy(policy);
   CSTR1PolicySetup setup;
   return setup.Commit(STR1_FAULT_ROOT,policy,true,STR1_PolicyFingerprintText(policy),
                       STR1_SETUP_PHRASE,reason);
  }

#endif // STR1_FAULT_INJECTION
#endif // STR1_FAULT_TEST_ACCOUNT_MQH
