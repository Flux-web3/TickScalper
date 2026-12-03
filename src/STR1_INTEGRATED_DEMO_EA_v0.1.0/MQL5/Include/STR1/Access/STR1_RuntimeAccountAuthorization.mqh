#ifndef STR1_RUNTIME_ACCOUNT_AUTHORIZATION_MQH
#define STR1_RUNTIME_ACCOUNT_AUTHORIZATION_MQH

// Runtime authorization is deliberately remote and default-deny.
// Account additions/revocations are stored server-side; this EA does not embed account IDs.
#define STR1_RUNTIME_AUTH_URL "https://mviixxdgkwjbkqnsozkr.supabase.co/functions/v1/tickscalper-authorize"
#define STR1_RUNTIME_AUTH_PROTOCOL "STR1AUTH1"

bool STR1_AuthProductSupported(const string product)
  {
   return(product=="STR01" || product=="STR02" ||
          product=="E0_TEST" || product=="E3_OBSERVER");
  }

string STR1_AuthUrlEncode(const string value)
  {
   uchar bytes[];
   int count=StringToCharArray(value,bytes,0,WHOLE_ARRAY,CP_UTF8);
   if(count<=1)
      return("");
   string encoded="";
   for(int i=0;i<count-1;i++)
     {
      int c=(int)bytes[i];
      bool safe=((c>=48 && c<=57) || (c>=65 && c<=90) ||
                 (c>=97 && c<=122) || c==45 || c==46 ||
                 c==95 || c==126);
      if(safe)
         encoded+=CharToString((uchar)c);
      else
         encoded+="%"+StringFormat("%02X",c);
     }
   return(encoded);
  }

string STR1_RuntimeProductForStrategy(const string strategy_id)
  {
   if(strategy_id=="STR1" || strategy_id=="STR-01" || strategy_id=="STR01")
      return("STR01");
   if(strategy_id=="STR2" || strategy_id=="STR-02" || strategy_id=="STR02")
      return("STR02");
   return("");
  }

// Fresh request every call. No local positive cache: revocations take effect
// on the next entry check. This function must never be used for position closes.
bool STR1_RuntimeAuthorizeAccount(const long expected_login,
                                  const string product,
                                  string &reason)
  {
   reason="";
   if(MQLInfoInteger(MQL_TESTER))
     {
      reason="RUNTIME_ACCOUNT_AUTH_NOT_AVAILABLE_IN_STRATEGY_TESTER";
      return(false);
     }

   long login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   string company=AccountInfoString(ACCOUNT_COMPANY);
   string server=AccountInfoString(ACCOUNT_SERVER);
   long account_mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);

   if(login<=0 || expected_login<=0 || login!=expected_login)
     {
      reason="ACCOUNT_LOGIN_CONFIRMATION_MISMATCH";
      return(false);
     }
   if(account_mode!=ACCOUNT_TRADE_MODE_DEMO)
     {
      reason="DEMO_ACCOUNT_REQUIRED";
      return(false);
     }
   if(StringFind(company,"Tickmill")<0 || server!="Tickmill-Demo")
     {
      reason="TICKMILL_DEMO_BROKER_IDENTITY_REQUIRED";
      return(false);
     }
   if(!STR1_AuthProductSupported(product))
     {
      reason="RUNTIME_AUTH_PRODUCT_UNSUPPORTED";
      return(false);
     }

   string request_id=StringFormat("S1_%I64u_%I64u",
                                  GetMicrosecondCount(),GetTickCount64());
   string body="version=1&request_id="+STR1_AuthUrlEncode(request_id)+
               "&account_login="+(string)login+
               "&company="+STR1_AuthUrlEncode(company)+
               "&server="+STR1_AuthUrlEncode(server)+
               "&account_mode=DEMO&product="+STR1_AuthUrlEncode(product);

   char request_data[];
   int written=StringToCharArray(body,request_data,0,WHOLE_ARRAY,CP_UTF8);
   if(written<=1)
     {
      reason="RUNTIME_AUTH_REQUEST_ENCODING_FAILED";
      return(false);
     }
   ArrayResize(request_data,written-1);

   char response_data[];
   string response_headers="";
   string headers="Content-Type: application/x-www-form-urlencoded\r\n"+
                  "Cache-Control: no-store\r\n";
   ResetLastError();
   int http_status=WebRequest("POST",STR1_RUNTIME_AUTH_URL,headers,5000,
                              request_data,response_data,response_headers);
   if(http_status<0)
     {
      int error=GetLastError();
      reason="RUNTIME_AUTH_WEBREQUEST_FAILED_"+IntegerToString(error)+
             "; add the authorization URL to MT5 Tools > Options > Expert Advisors";
      return(false);
     }

   string response=CharArrayToString(response_data,0,ArraySize(response_data),CP_UTF8);
   StringReplace(response,"\0","");
   string fields[];
   int field_count=StringSplit(response,10,fields); // LF
   if(field_count!=7)
     {
      reason="RUNTIME_AUTH_RESPONSE_FORMAT_INVALID";
      return(false);
     }
   for(int i=0;i<field_count;i++)
     {
      StringTrimLeft(fields[i]);
      StringTrimRight(fields[i]);
     }

   if(http_status!=200 ||
      fields[0]!=STR1_RUNTIME_AUTH_PROTOCOL ||
      fields[1]!="ALLOW" ||
      fields[2]!=request_id ||
      fields[3]!=(string)login ||
      fields[4]!=product ||
      fields[6]!="1")
     {
      reason="RUNTIME_ACCOUNT_NOT_AUTHORIZED_OR_SERVICE_DENIED";
      return(false);
     }

   long expiry=StringToInteger(fields[5]);
   long now=(long)TimeGMT();
   if(expiry<=now || expiry>now+60)
     {
      reason="RUNTIME_AUTH_RESPONSE_EXPIRED_OR_INVALID";
      return(false);
     }
   return(true);
  }

#endif // STR1_RUNTIME_ACCOUNT_AUTHORIZATION_MQH
