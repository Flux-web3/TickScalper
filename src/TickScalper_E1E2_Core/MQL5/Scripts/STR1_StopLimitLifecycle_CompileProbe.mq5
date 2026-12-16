//+------------------------------------------------------------------+
//| STR1_StopLimitLifecycle_CompileProbe.mq5                          |
//| Native compile probe only. Does not initialise or mutate ledgers.  |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property description "Compile-only Stop-Limit lifecycle contracts; no trade calls."

#include <STR1/Execution/STR1_ExecutionContracts.mqh>
#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>
#include <STR1/Execution/STR1_ExecutionAdapter.mqh>
#include <STR1/Execution/STR1_PendingOrderJournal.mqh>
#include <STR1/Execution/STR1_PendingStopLimitAdapter.mqh>

void OnStart()
  {
   Print("STR1 STOP-LIMIT LIFECYCLE COMPILE PROBE",
         " execution_contract=",STR1_EXEC_CONTRACT_VERSION,
         " schema=",STR1_EXEC_SCHEMA_VERSION,
         " pending_journal_schema=",STR1_PENDING_JOURNAL_SCHEMA,
         " pending_adapter_class_ready=true",
         " stop_limit_entry_kind=",STR1_ENTRY_STOP_LIMIT,
         " compile_only=true",
         " journal_init_not_called=true",
         " no_order_check=true",
         " no_order_send=true",
         " no_cancel=true",
         " no_position_modify_or_close=true");
  }
//+------------------------------------------------------------------+
