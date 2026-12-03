#ifndef STR1_ACCOUNT_ALLOWLIST_MQH
#define STR1_ACCOUNT_ALLOWLIST_MQH

// Project-owner maintained MT5 login allowlist.
// Add new authorised logins here, then rebuild and redistribute the EA.
// Use long comparisons: switch can narrow MT5's long ACCOUNT_LOGIN value.
bool STR1_IsAccountLoginAllowlisted(const long login)
  {
   if(login<=0) return false;
   if(login==25397846) return true;
   if(login==25397488) return true;
   if(login==25397487) return true;
   if(login==25397446) return true;
   if(login==25398651) return true;
   if(login==25399329) return true;
   if(login==25399270) return true;
   return false;
  }

#endif // STR1_ACCOUNT_ALLOWLIST_MQH
