//+------------------------------------------------------------------+
//| STR1_LocalLicense_CompileProbe.mq5                                |
//| Compile-only: validates local licensing include and DLL imports. |
//+------------------------------------------------------------------+
#property strict
#property version "1.000"
#property script_show_inputs
#property description "Offline signed-license module compile probe. Does not read files or trade."

#include <STR1/Access/STR1_LocalLicense.mqh>

void OnStart()
  {
   Print("STR1_LOCAL_LICENSE_COMPILE_PROBE: module linked. Runtime verification occurs only at EA initialization.");
   Print("Cached licence state at probe start: ",STR1_LocalLicenseIsActive());
  }
