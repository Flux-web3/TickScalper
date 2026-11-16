#ifndef TICKSCALPER_PROFILES_MQH
#define TICKSCALPER_PROFILES_MQH

#include <TickScalper/Core/BuildInfo.mqh>
#include <TickScalper/Core/Str1Csv.mqh>

// Explicit broker environment. DEMO and LIVE remain separate supported profiles.
enum ENUM_STR1_BROKER_PROFILE
  {
   STR1_PROFILE_UNSELECTED=0,
   STR1_PROFILE_TICKMILL_DEMO=1,
   STR1_PROFILE_TICKMILL_LIVE=2
  };

// This is the label shown for the selected Tickmill account. Raw/Classic is
// declared metadata because MT5 does not expose that product classification through
// a standard ACCOUNT_* property. The DEMO/LIVE part is cross-checked against profile.
enum ENUM_STR1_ACCOUNT_LABEL
  {
   STR1_ACCOUNT_LABEL_UNSELECTED=0, // Select account label
   STR1_ACCOUNT_LABEL_RAW_DEMO=1,   // Raw Demo
   STR1_ACCOUNT_LABEL_RAW_LIVE=2,   // Raw Live
   STR1_ACCOUNT_LABEL_CLASSIC_DEMO=3, // Classic Demo
   STR1_ACCOUNT_LABEL_CLASSIC_LIVE=4 // Classic Live
  };

// Select the server entry used for this MT5 login. Tickmill's live account email
// permits either Tickmill-Live from the server list or live.mt5tickmill.com as
// a manually entered connection host. AccountInfoString(ACCOUNT_SERVER) may
// report the canonical server name after either connection method.
enum ENUM_STR1_ACCOUNT_SERVER
  {
   STR1_SERVER_UNSELECTED=0,       // Select account server
   STR1_SERVER_TICKMILL_DEMO=1,    // Tickmill-Demo
   STR1_SERVER_TICKMILL_LIVE=2,    // Tickmill-Live
   STR1_SERVER_LIVE_DNS=3          // live.mt5tickmill.com (alternative live host)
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

bool Str1V042ProfileAllowed(const ENUM_STR1_BROKER_PROFILE profile)
  {
   return(profile==STR1_PROFILE_TICKMILL_DEMO || profile==STR1_PROFILE_TICKMILL_LIVE);
  }

// Compatibility alias retained for the inherited native release-scope fixture.
bool Str1V041ProfileAllowed(const ENUM_STR1_BROKER_PROFILE profile)
  {
   return(Str1V042ProfileAllowed(profile));
  }

string Str1ProfileName(const ENUM_STR1_BROKER_PROFILE profile)
  {
   if(profile==STR1_PROFILE_TICKMILL_DEMO)
      return("TICKMILL_DEMO");
   if(profile==STR1_PROFILE_TICKMILL_LIVE)
      return("TICKMILL_LIVE");
   return("UNSELECTED");
  }

string Str1AccountLabelName(const ENUM_STR1_ACCOUNT_LABEL value)
  {
   if(value==STR1_ACCOUNT_LABEL_RAW_DEMO)
      return("Raw Demo");
   if(value==STR1_ACCOUNT_LABEL_RAW_LIVE)
      return("Raw Live");
   if(value==STR1_ACCOUNT_LABEL_CLASSIC_DEMO)
      return("Classic Demo");
   if(value==STR1_ACCOUNT_LABEL_CLASSIC_LIVE)
      return("Classic Live");
   return("UNSET");
  }

bool Str1AccountLabelAllowed(const ENUM_STR1_ACCOUNT_LABEL value)
  {
   return(value==STR1_ACCOUNT_LABEL_RAW_DEMO ||
          value==STR1_ACCOUNT_LABEL_RAW_LIVE ||
          value==STR1_ACCOUNT_LABEL_CLASSIC_DEMO ||
          value==STR1_ACCOUNT_LABEL_CLASSIC_LIVE);
  }

bool Str1ValidateAccountLabel(const ENUM_STR1_ACCOUNT_LABEL label,
                             const ENUM_STR1_BROKER_PROFILE profile,
                             string &reason)
  {
   reason="";
   if(!Str1AccountLabelAllowed(label))
     {
      reason="ACCOUNT_LABEL_UNSET_OR_UNSUPPORTED";
      return(false);
     }
   if(!Str1V042ProfileAllowed(profile))
     {
      reason="ACCOUNT_LABEL_PROFILE_UNSELECTED_OR_UNSUPPORTED";
      return(false);
     }
   bool label_is_demo=(label==STR1_ACCOUNT_LABEL_RAW_DEMO ||
                       label==STR1_ACCOUNT_LABEL_CLASSIC_DEMO);
   bool profile_is_demo=(profile==STR1_PROFILE_TICKMILL_DEMO);
   if(label_is_demo!=profile_is_demo)
     {
      reason="ACCOUNT_LABEL_PROFILE_MISMATCH";
      return(false);
     }
   return(true);
  }

bool Str1AccountServerAllowed(const ENUM_STR1_ACCOUNT_SERVER value)
  {
   return(value==STR1_SERVER_TICKMILL_DEMO ||
          value==STR1_SERVER_TICKMILL_LIVE ||
          value==STR1_SERVER_LIVE_DNS);
  }

string Str1AccountServerName(const ENUM_STR1_ACCOUNT_SERVER value)
  {
   if(value==STR1_SERVER_TICKMILL_DEMO)
      return("Tickmill-Demo");
   if(value==STR1_SERVER_TICKMILL_LIVE)
      return("Tickmill-Live");
   if(value==STR1_SERVER_LIVE_DNS)
      return("live.mt5tickmill.com");
   return("UNSELECTED");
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

// Company is read from ACCOUNT_COMPANY at runtime: no redundant manual input.
// The selected server is verified against the actual ACCOUNT_SERVER value.
// The DNS option is accepted as the live connection alias confirmed by Tickmill;
// after login the terminal may identify the canonical server as Tickmill-Live.
bool Str1ValidateBrokerProfile(const ENUM_STR1_BROKER_PROFILE profile,
                               const long account_trade_mode,
                               const string company,
                               const string server,
                               const ENUM_STR1_ACCOUNT_SERVER selected_server,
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
   if(company=="")
     {
      reason="COMPANY_NOT_AVAILABLE";
      return(false);
     }
   if(!Str1ContainsIgnoreCase(company,STR1_COMPANY_TOKEN_TICKMILL))
     {
      reason="COMPANY_NOT_TICKMILL";
      return(false);
     }
   if(!Str1AccountServerAllowed(selected_server))
     {
      reason="SERVER_SELECTION_UNSET_OR_UNSUPPORTED";
      return(false);
     }
   if((profile==STR1_PROFILE_TICKMILL_DEMO && selected_server!=STR1_SERVER_TICKMILL_DEMO) ||
      (profile==STR1_PROFILE_TICKMILL_LIVE && selected_server==STR1_SERVER_TICKMILL_DEMO))
     {
      reason="SERVER_PROFILE_MISMATCH";
      return(false);
     }
   if(server=="")
     {
      reason="SERVER_NOT_AVAILABLE";
      return(false);
     }
   bool server_matches=false;
   if(selected_server==STR1_SERVER_TICKMILL_DEMO)
      server_matches=(server=="Tickmill-Demo");
   else if(selected_server==STR1_SERVER_TICKMILL_LIVE)
      server_matches=(server=="Tickmill-Live");
   else if(selected_server==STR1_SERVER_LIVE_DNS)
      server_matches=(server=="Tickmill-Live" || server=="live.mt5tickmill.com");
   if(!server_matches)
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
                                const ENUM_STR1_ACCOUNT_LABEL account_label,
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
   if(!Str1AccountLabelAllowed(account_label))
     {
      reason="ACCOUNT_LABEL_UNSET_OR_UNSUPPORTED";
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
