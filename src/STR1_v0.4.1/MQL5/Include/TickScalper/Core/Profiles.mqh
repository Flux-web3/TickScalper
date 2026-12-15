#ifndef TICKSCALPER_PROFILES_MQH
#define TICKSCALPER_PROFILES_MQH

#include <TickScalper/Core/BuildInfo.mqh>
#include <TickScalper/Core/Str1Csv.mqh>

// This read-only observer supports two explicitly selected Tickmill MT5 environments:
// DEMO and LIVE. The account mode must match the selected profile; contest/unknown fail closed.
enum ENUM_STR1_BROKER_PROFILE
  {
   STR1_PROFILE_UNSELECTED=0,
   STR1_PROFILE_TICKMILL_DEMO=1,
   STR1_PROFILE_TICKMILL_LIVE=2
  };

enum ENUM_STR1_SESSION_LABEL
  {
   STR1_SESSION_UNSET=0,
   STR1_SESSION_ASIA_QUIET=1,
   STR1_SESSION_LONDON=2,
   STR1_SESSION_LONDON_NY_OVERLAP=3,
   STR1_SESSION_LATE_NY=4,
   STR1_SESSION_ROLLOVER=5
  };

enum ENUM_STR1_TIMESYNC
  {
   STR1_TIMESYNC_UNSPECIFIED=0,
   STR1_TIMESYNC_CONFIRMED_ON=1,
   STR1_TIMESYNC_NOT_CONFIRMED=2
  };

// Both environments require explicit selection and exact terminal company/server pins.
// Account mode is independently checked by Str1ValidateBrokerProfile().
bool Str1V041ProfileAllowed(const ENUM_STR1_BROKER_PROFILE profile)
  {
   return(profile==STR1_PROFILE_TICKMILL_DEMO || profile==STR1_PROFILE_TICKMILL_LIVE);
  }

string Str1ProfileName(const ENUM_STR1_BROKER_PROFILE profile)
  {
   if(profile==STR1_PROFILE_TICKMILL_DEMO)
      return("TICKMILL_DEMO");
   if(profile==STR1_PROFILE_TICKMILL_LIVE)
      return("TICKMILL_LIVE");
   return("UNSELECTED");
  }

string Str1ProfileCompanyToken(const ENUM_STR1_BROKER_PROFILE profile)
  {
   if(profile==STR1_PROFILE_TICKMILL_DEMO || profile==STR1_PROFILE_TICKMILL_LIVE)
      return(STR1_COMPANY_TOKEN_TICKMILL);
   return("");
  }

string Str1SessionName(const ENUM_STR1_SESSION_LABEL label)
  {
   if(label==STR1_SESSION_ASIA_QUIET)
      return("ASIA_QUIET");
   if(label==STR1_SESSION_LONDON)
      return("LONDON");
   if(label==STR1_SESSION_LONDON_NY_OVERLAP)
      return("LONDON_NY_OVERLAP");
   if(label==STR1_SESSION_LATE_NY)
      return("LATE_NY");
   if(label==STR1_SESSION_ROLLOVER)
      return("ROLLOVER");
   return("UNSET");
  }

string Str1TimeSyncName(const ENUM_STR1_TIMESYNC value)
  {
   if(value==STR1_TIMESYNC_CONFIRMED_ON)
      return("CONFIRMED_ON");
   if(value==STR1_TIMESYNC_NOT_CONFIRMED)
      return("NOT_CONFIRMED");
   return("UNSPECIFIED");
  }

string Str1AccountModeName(const long mode)
  {
   if(mode==ACCOUNT_TRADE_MODE_DEMO)
      return("DEMO");
   if(mode==ACCOUNT_TRADE_MODE_CONTEST)
      return("CONTEST");
   if(mode==ACCOUNT_TRADE_MODE_REAL)
      return("REAL");
   return("UNKNOWN");
  }

// Pure function: no terminal calls, so the native test script can drive it.
bool Str1ValidateBrokerProfile(const ENUM_STR1_BROKER_PROFILE profile,
                               const long account_trade_mode,
                               const string company,
                               const string expected_company,
                               const string server,
                               const string expected_server,
                               const string symbol,
                               string &reason)
  {
   reason="";
   if(!Str1V041ProfileAllowed(profile))
     {
      reason="PROFILE_UNSUPPORTED";
      return(false);
     }
   if(profile==STR1_PROFILE_TICKMILL_DEMO && account_trade_mode!=ACCOUNT_TRADE_MODE_DEMO)
     {
      reason="NOT_DEMO_ACCOUNT_"+Str1AccountModeName(account_trade_mode);
      return(false);
     }
   if(profile==STR1_PROFILE_TICKMILL_LIVE && account_trade_mode!=ACCOUNT_TRADE_MODE_REAL)
     {
      reason="NOT_LIVE_ACCOUNT_"+Str1AccountModeName(account_trade_mode);
      return(false);
     }
   if(expected_company=="")
     {
      reason="COMPANY_NOT_PINNED";
      return(false);
     }
   if(expected_company!=company)
     {
      reason="COMPANY_MISMATCH";
      return(false);
     }
   if(!Str1ContainsIgnoreCase(company,Str1ProfileCompanyToken(profile)))
     {
      reason="COMPANY_NOT_TICKMILL";
      return(false);
     }
   if(expected_server=="")
     {
      reason="SERVER_NOT_PINNED";
      return(false);
     }
   if(expected_server!=server)
     {
      reason="SERVER_MISMATCH";
      return(false);
     }
   if(!Str1StartsWithIgnoreCase(symbol,STR1_REQUIRED_SYMBOL_PREFIX))
     {
      reason="SYMBOL_NOT_EURUSD";
      return(false);
     }
   return(true);
  }

// Verifies that a profile-labelled CopyTicksRange export is bound to the exact
// raw_quotes.csv source capture. Identity fields are compared byte-for-byte.
// The caller supplies the first 11 data fields in canonical STR1_ID_FIELDS order.
bool Str1CaptureIdentityMatches(const string &actual[],const string &expected[],string &reason)
  {
   reason="";
   if(ArraySize(actual)!=11 || ArraySize(expected)!=11)
     {
      reason="SOURCE_CAPTURE_IDENTITY_FIELD_COUNT_INVALID";
      return(false);
     }
   for(int i=0;i<11;i++)
     {
      if(actual[i]!=expected[i])
        {
         reason="SOURCE_CAPTURE_IDENTITY_MISMATCH_FIELD_"+IntegerToString(i);
         return(false);
        }
     }
   return(true);
  }

bool Str1IsValidTesterId(const string tester_id)
  {
   int n=StringLen(tester_id);
   if(n<2 || n>32)
      return(false);
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(tester_id,i);
      bool ok=((c>='0' && c<='9') || (c>='A' && c<='Z') || (c>='a' && c<='z') || c=='_' || c=='-');
      if(!ok)
         return(false);
     }
   return(true);
  }

bool Str1ValidateTesterMetadata(const string tester_id,
                                const string account_type_label,
                                const ENUM_STR1_SESSION_LABEL session_label,
                                const string timezone_label,
                                const ENUM_STR1_TIMESYNC time_sync,
                                string &reason)
  {
   reason="";
   if(!Str1IsValidTesterId(Str1Trim(tester_id)))
     {
      reason="TESTER_ID_MISSING_OR_INVALID";
      return(false);
     }
   string account_type=Str1Trim(account_type_label);
   if(account_type=="" || StringLen(account_type)>40)
     {
      reason="ACCOUNT_TYPE_LABEL_MISSING";
      return(false);
     }
   if(session_label==STR1_SESSION_UNSET)
     {
      reason="SESSION_LABEL_MISSING";
      return(false);
     }
   string tz=Str1Trim(timezone_label);
   if(tz=="" || StringLen(tz)>40)
     {
      reason="TIMEZONE_LABEL_MISSING";
      return(false);
     }
   if(time_sync==STR1_TIMESYNC_UNSPECIFIED)
     {
      reason="OS_TIME_SYNC_STATUS_MISSING";
      return(false);
     }
   return(true);
  }

#endif // TICKSCALPER_PROFILES_MQH
