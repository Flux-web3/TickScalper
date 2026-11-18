//+------------------------------------------------------------------+
//| STR1_ExecutionCore_CompileProbe.mq5                               |
//| Compile-time include and object probe only; sends no orders.       |
//+------------------------------------------------------------------+
#property strict
#property version "0.10"
#property script_show_inputs
#property description "Compile probe for E1/E2 shared execution core; no trade calls."

#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>

void OnStart()
  {
   CSTR1AccountRiskGovernor governor;
   CSTR1ExecutionAdapter adapter;
   string reason="";

   // Initialises/validates the account-scoped reservation ledger only.
   // This script intentionally never evaluates an intent or submits an order.
   if(!governor.Init(reason))
     {
      Print("STR1 E1/E2 COMPILE PROBE: governor init failed: ",reason);
      return;
     }

   Print("STR1 E1/E2 COMPILE PROBE PASS: schema=",STR1_EXEC_SCHEMA_VERSION,
         " contract=",STR1_EXEC_CONTRACT_VERSION,
         " company=",AccountInfoString(ACCOUNT_COMPANY),
         " server=",AccountInfoString(ACCOUNT_SERVER),
         " mode=",AccountInfoInteger(ACCOUNT_TRADE_MODE),
         " account_currency=",AccountInfoString(ACCOUNT_CURRENCY),
         " adapter_object_ready=true",
         " order_execution=NOT_CALLED");
  }
//+------------------------------------------------------------------+
