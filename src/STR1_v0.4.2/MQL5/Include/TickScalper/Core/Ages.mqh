#ifndef TICKSCALPER_AGES_MQH
#define TICKSCALPER_AGES_MQH

// Monotonic age formatting. GetMicrosecondCount() is relative to program start,
// so a value of zero is a legitimate timestamp and can never mean "unknown".
// Unknown is reported explicitly as value="NA" plus a status string.
void AgeFields(const bool seen,const ulong last_us,const ulong now_us,string &value,string &status)
  {
   if(!seen)
     {
      value="NA";
      status="UNAVAILABLE_NEVER_OBSERVED";
      return;
     }
   if(now_us<last_us)
     {
      value="NA";
      status="UNAVAILABLE_CLOCK_ANOMALY";
      return;
     }
   value=DoubleToString((double)(now_us-last_us)/1000.0,3);
   status="OK";
  }

#endif // TICKSCALPER_AGES_MQH
