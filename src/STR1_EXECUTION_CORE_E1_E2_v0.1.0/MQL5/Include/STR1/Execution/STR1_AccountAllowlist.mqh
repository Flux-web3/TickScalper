#ifndef STR1_ACCOUNT_ALLOWLIST_MQH
#define STR1_ACCOUNT_ALLOWLIST_MQH

// Project-owner maintained MT5 login allowlist.
// Add new authorised logins here, then rebuild and redistribute the EA.
bool STR1_IsAccountLoginAllowlisted(const long login)
  {
   if(login<=0) return false;
   switch(login)
     {
      case 25397846:
      case 25397488:
      case 25397487:
      case 25397446:
      case 25398651:
      case 25399329:
      case 25399270:
         return true;
     }
   return false;
  }

#endif // STR1_ACCOUNT_ALLOWLIST_MQH
