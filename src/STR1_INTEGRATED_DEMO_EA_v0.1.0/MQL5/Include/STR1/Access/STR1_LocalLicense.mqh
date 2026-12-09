#ifndef STR1_LOCAL_LICENSE_MQH
#define STR1_LOCAL_LICENSE_MQH

// Offline, owner-signed per-account licence.
// The public key is compiled into the EA. The private key never ships to testers.
// License and signature files live in: MQL5/Files/TickScalper/
#define STR1_LICENSE_PAYLOAD_PATH "TickScalper\\license.lic"
#define STR1_LICENSE_SIGNATURE_PATH "TickScalper\\license.sig"
#define STR1_LICENSE_FORMAT "TICKSCALPER_LICENSE_V1"
#define STR1_LICENSE_KEY_ID "TS-RSA-01"
// RSA-3072 public key; a 3072-bit signature is 384 bytes.
#define STR1_LICENSE_RSA_BYTES 384
#define STR1_LICENSE_MAX_PAYLOAD_BYTES 2048
#define STR1_LICENSE_CLOCK_ROLLBACK_TOLERANCE_SEC 120

#import "advapi32.dll"
int CryptAcquireContextW(ulong &provider,string container,string provider_name,uint provider_type,uint flags);
int CryptImportKey(ulong provider,uchar &data[],uint data_length,ulong import_key,uint flags,ulong &key);
int CryptCreateHash(ulong provider,uint algorithm,ulong key,uint flags,ulong &hash);
int CryptHashData(ulong hash,uchar &data[],uint data_length,uint flags);
int CryptVerifySignatureW(ulong hash,uchar &signature[],uint signature_length,ulong key,string description,uint flags);
int CryptDestroyHash(ulong hash);
int CryptDestroyKey(ulong key);
int CryptReleaseContext(ulong provider,uint flags);
#import

string g_str1_license_id="";
string g_str1_license_products="";
string g_str1_license_reason="";
long   g_str1_license_login=0;
long   g_str1_license_valid_from=0;
long   g_str1_license_expires=0;
long   g_str1_license_last_utc=0;
bool   g_str1_license_loaded=false;
bool   g_str1_license_active=false;
bool   g_str1_license_str01=false;
bool   g_str1_license_str02=false;
bool   g_str1_license_e0=false;
bool   g_str1_license_e3=false;
string g_str1_license_product="";

string STR1_LicensePublicKeyBlobHex()
  {
   return("060200000024000052534131000C000001000100A3422E61A02D685FC8D153D888F42A66DC2D1BD77EF1DB30A95208F3544F3DCD85D210B75824485890B2EE6AF54013FF6DF8F3CDF7C742390E74B3DEF287DEF43D01C32BC6DA3B3BAC85B8DCF2F858787C9EF47000AF8B6D30C69558E3D3B66D41F269EF0321E0A7776B20CDF36119AB9058E35D6B738E07FB0DC827C0E7888BB151FCDC5FFE582786FD169B1E215FA860DACF36A25760D56C899D6891107882E9FD5AE4AE8DE8BD22322FA21C8FFE05E856E2182A11138D92752611B84DD3044210FB9BDB1341635B31E667E85255DFB22D34E7E505BCBA07685122A713ADB4517DE0D03E6263329D1D9DC479B0866B93BB0AEE303020DEBE706D159ADC39CEB8722AA40764110CA7BA7243F0D12CD3BF26EA1A65672B2A119C51D8F3CAEB606968D5552C4C8DCFE9EB6CD44DB27222E6191D35A2D82AA3743E158371138D4879C6D633C305AACB180EF1B5BDEA690552FF90FF4C0D033EE0473D75FB165CCFC5DA515C3C7F658DA2E383C19E2FBEE2F0834A24EFF28D91C7F83E98460CC6B8");
  }

int STR1_LicenseHexNibble(const ushort c)
  {
   if(c>=48 && c<=57) return((int)c-48);
   if(c>=65 && c<=70) return((int)c-65+10);
   if(c>=97 && c<=102) return((int)c-97+10);
   return(-1);
  }

bool STR1_LicenseHexToBytes(const string hex,uchar &bytes[])
  {
   int length=StringLen(hex);
   if(length<=0 || (length%2)!=0)
      return(false);
   int count=length/2;
   if(ArrayResize(bytes,count)!=count)
      return(false);
   for(int i=0;i<count;i++)
     {
      int high=STR1_LicenseHexNibble(StringGetCharacter(hex,i*2));
      int low=STR1_LicenseHexNibble(StringGetCharacter(hex,i*2+1));
      if(high<0 || low<0)
         return(false);
      bytes[i]=(uchar)(high*16+low);
     }
   return(true);
  }

bool STR1_LicenseReadBinary(const string path,uchar &data[],int &data_size)
  {
   data_size=0;
   int handle=FileOpen(path,FILE_READ|FILE_BIN);
   if(handle==INVALID_HANDLE)
      return(false);
   ulong size=FileSize(handle);
   if(size==0 || size>(ulong)STR1_LICENSE_MAX_PAYLOAD_BYTES)
     {
      FileClose(handle);
      return(false);
     }
   if(ArrayResize(data,(int)size)!=(int)size)
     {
      FileClose(handle);
      return(false);
     }
   uint read=FileReadArray(handle,data,0,(uint)size);
   FileClose(handle);
   if(read!=(uint)size)
      return(false);
   data_size=(int)read;
   return(true);
  }

bool STR1_LicenseVerifySignature(uchar &payload[],const int payload_size,
                                 uchar &signature[],string &reason)
  {
   reason="";
   if(payload_size<=0 || payload_size>STR1_LICENSE_MAX_PAYLOAD_BYTES ||
      ArraySize(signature)!=STR1_LICENSE_RSA_BYTES)
     {
      reason="LICENSE_PAYLOAD_OR_SIGNATURE_SIZE_INVALID";
      return(false);
     }

   uchar public_blob[];
   if(!STR1_LicenseHexToBytes(STR1_LicensePublicKeyBlobHex(),public_blob) ||
      ArraySize(public_blob)!=404)
     {
      reason="LICENSE_PUBLIC_KEY_BLOB_INVALID";
      return(false);
     }

   ulong provider=0,key=0,hash=0;
   bool acquired=false,imported=false,hashed=false,verified=false;
   if(CryptAcquireContextW(provider,NULL,"Microsoft Enhanced RSA and AES Cryptographic Provider",
                           24,0xF0000000)!=0)
     {
      acquired=true;
      if(CryptImportKey(provider,public_blob,(uint)ArraySize(public_blob),0,0,key)!=0)
        {
         imported=true;
         if(CryptCreateHash(provider,0x0000800C,0,0,hash)!=0)
           {
            hashed=(CryptHashData(hash,payload,(uint)payload_size,0)!=0);
            if(hashed)
               verified=(CryptVerifySignatureW(hash,signature,(uint)ArraySize(signature),
                                                key,NULL,0)!=0);
           }
        }
     }

   if(hash!=0) CryptDestroyHash(hash);
   if(key!=0) CryptDestroyKey(key);
   if(provider!=0) CryptReleaseContext(provider,0);

   if(!acquired) reason="WINDOWS_CRYPTO_PROVIDER_UNAVAILABLE";
   else if(!imported) reason="LICENSE_PUBLIC_KEY_IMPORT_FAILED";
   else if(!hashed) reason="LICENSE_SHA256_HASH_FAILED";
   else if(!verified) reason="LICENSE_SIGNATURE_INVALID";
   return(verified);
  }

bool STR1_LicenseParsePayload(const string payload_text,
                              string &license_id,long &login,
                              string &company,string &server,
                              string &account_mode,string &products,
                              long &valid_from,long &expires,
                              string &reason)
  {
   reason="";
   if(StringFind(payload_text,"\r")>=0 || StringFind(payload_text,"\0")>=0)
     {
      reason="LICENSE_PAYLOAD_CONTAINS_INVALID_LINE_ENDING_OR_NUL";
      return(false);
     }
   string lines[];
   int count=StringSplit(payload_text,10,lines);
   if(count!=10)
     {
      reason="LICENSE_PAYLOAD_FIELD_COUNT_INVALID";
      return(false);
     }
   string expected[10]={"format","key_id","license_id","account_login","company","server",
                        "account_mode","products","valid_from_epoch","expires_at_epoch"};
   string values[10];
   for(int i=0;i<10;i++)
     {
      int sep=StringFind(lines[i],"=");
      if(sep<=0 || StringSubstr(lines[i],0,sep)!=expected[i])
        {
         reason="LICENSE_PAYLOAD_FIELD_ORDER_OR_NAME_INVALID";
         return(false);
        }
      values[i]=StringSubstr(lines[i],sep+1);
      if(values[i]=="")
        {
         reason="LICENSE_PAYLOAD_EMPTY_FIELD";
         return(false);
        }
     }
   if(values[0]!=STR1_LICENSE_FORMAT)
     {
      reason="LICENSE_FORMAT_UNSUPPORTED";
      return(false);
     }
   if(values[1]!=STR1_LICENSE_KEY_ID)
     {
      reason="LICENSE_KEY_ID_MISMATCH";
      return(false);
     }
   if(StringLen(values[2])<16 || StringLen(values[2])>64)
     {
      reason="LICENSE_ID_INVALID";
      return(false);
     }
   login=StringToInteger(values[3]);
   if(login<=0 || (string)login!=values[3])
     {
      reason="LICENSE_ACCOUNT_LOGIN_INVALID";
      return(false);
     }
   valid_from=StringToInteger(values[8]);
   expires=StringToInteger(values[9]);
   if(valid_from<=0 || expires<=valid_from)
     {
      reason="LICENSE_VALIDITY_WINDOW_INVALID";
      return(false);
     }
   license_id=values[2];
   company=values[4];
   server=values[5];
   account_mode=values[6];
   products=values[7];
   return(true);
  }

bool STR1_LicenseContainsProduct(const string products,const string requested)
  {
   if(requested=="")
      return(false);
   string items[];
   int count=StringSplit(products,',',items);
   if(count<=0)
      return(false);
   for(int i=0;i<count;i++)
     {
      StringTrimLeft(items[i]);
      StringTrimRight(items[i]);
      if(items[i]==requested)
         return(true);
     }
   return(false);
  }

string STR1_LocalProductForStrategy(const string strategy_id)
  {
   if(strategy_id=="STR1" || strategy_id=="STR-01" || strategy_id=="STR01")
      return("STR01");
   if(strategy_id=="STR2" || strategy_id=="STR-02" || strategy_id=="STR02")
      return("STR02");
   return("");
  }

string STR1_LocalLicenseClockKey(const long login)
  {
   return("TSLC1_"+(string)login);
  }

bool STR1_LocalLicenseRefresh(string &reason)
  {
   reason="";
   if(!g_str1_license_loaded)
     {
      reason="LICENSE_NOT_INITIALIZED";
      g_str1_license_active=false;
      return(false);
     }
   long now=(long)TimeGMT();
   if(now<=0)
     {
      reason="UTC_CLOCK_UNAVAILABLE";
      g_str1_license_active=false;
      return(false);
     }
   if(g_str1_license_last_utc>0 &&
      now+STR1_LICENSE_CLOCK_ROLLBACK_TOLERANCE_SEC<g_str1_license_last_utc)
     {
      reason="LOCAL_CLOCK_ROLLBACK_DETECTED";
      g_str1_license_active=false;
      return(false);
     }
   if(now<g_str1_license_valid_from)
     {
      reason="LICENSE_NOT_YET_VALID";
      g_str1_license_active=false;
      return(false);
     }
   if(now>=g_str1_license_expires)
     {
      reason="LICENSE_EXPIRED";
      g_str1_license_active=false;
      return(false);
     }

   long previous_last_utc=g_str1_license_last_utc;
   long watermark=(previous_last_utc>now ? previous_last_utc : now);
   if(previous_last_utc<=0 || watermark-previous_last_utc>=60)
     {
      string clock_key=STR1_LocalLicenseClockKey(g_str1_license_login);
      ResetLastError();
      if(GlobalVariableSet(clock_key,(double)watermark)==0)
        {
         reason="LOCAL_CLOCK_GUARD_PERSIST_FAILED error="+(string)GetLastError();
         g_str1_license_active=false;
         return(false);
        }
      GlobalVariablesFlush();
      if(!GlobalVariableCheck(clock_key) ||
         (long)GlobalVariableGet(clock_key)!=watermark)
        {
         reason="LOCAL_CLOCK_GUARD_PERSIST_READBACK_FAILED";
         g_str1_license_active=false;
         return(false);
        }
     }
   // Keep the highest observed UTC watermark, even during the allowed
   // rollback tolerance. Never lower it when the local clock moves backwards.
   g_str1_license_last_utc=watermark;
   g_str1_license_active=true;
   return(true);
  }

// Run once during OnInit. Trade handlers read only the in-memory active flag.
// Expiry is enforced by calling STR1_LocalLicenseRefresh() from the 1-second
// timer; no file I/O or cryptography is performed on ticks or order sends.
bool STR1_LocalLicenseInitialize(const long expected_login,const string product,
                                 string &reason)
  {
   reason="";
   g_str1_license_loaded=false;
   g_str1_license_active=false;
   g_str1_license_str01=false;
   g_str1_license_str02=false;
   g_str1_license_e0=false;
   g_str1_license_e3=false;
   g_str1_license_id="";
   g_str1_license_products="";
   g_str1_license_login=0;
   g_str1_license_valid_from=0;
   g_str1_license_expires=0;
   g_str1_license_last_utc=0;
   g_str1_license_product=product;

   if(MQLInfoInteger(MQL_TESTER))
     {
      reason="OFFLINE_DEMO_LICENSE_REQUIRES_LIVE_TICKMILL_DEMO_TERMINAL";
      return(false);
     }
   if(expected_login<=0 || (long)AccountInfoInteger(ACCOUNT_LOGIN)!=expected_login)
     {
      reason="LICENSE_ACCOUNT_LOGIN_MISMATCH";
      return(false);
     }
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
     {
      reason="LICENSE_DEMO_ACCOUNT_REQUIRED";
      return(false);
     }

   string terminal_company=AccountInfoString(ACCOUNT_COMPANY);
   string terminal_server=AccountInfoString(ACCOUNT_SERVER);
   if(StringFind(terminal_company,"Tickmill")<0 || terminal_server!="Tickmill-Demo")
     {
      reason="LICENSE_TICKMILL_DEMO_IDENTITY_REQUIRED";
      return(false);
     }

   uchar payload[],signature[];
   int payload_size=0,signature_size=0;
   if(!STR1_LicenseReadBinary(STR1_LICENSE_PAYLOAD_PATH,payload,payload_size))
     {
      reason="LICENSE_FILE_MISSING_OR_INVALID_SIZE";
      return(false);
     }
   if(!STR1_LicenseReadBinary(STR1_LICENSE_SIGNATURE_PATH,signature,signature_size) ||
      signature_size!=STR1_LICENSE_RSA_BYTES)
     {
      reason="LICENSE_SIGNATURE_FILE_MISSING_OR_INVALID_SIZE";
      return(false);
     }
   if(!STR1_LicenseVerifySignature(payload,payload_size,signature,reason))
      return(false);

   string text=CharArrayToString(payload,0,payload_size,CP_UTF8);
   string license_id="",company="",server="",account_mode="",products="";
   long login=0,valid_from=0,expires=0;
   if(!STR1_LicenseParsePayload(text,license_id,login,company,server,account_mode,
                                products,valid_from,expires,reason))
      return(false);

   if(login!=expected_login || login!=(long)AccountInfoInteger(ACCOUNT_LOGIN))
     {
      reason="LICENSE_IS_BOUND_TO_DIFFERENT_MT5_LOGIN";
      return(false);
     }
   if(company!="Tickmill" || server!="Tickmill-Demo" || account_mode!="DEMO" ||
      (company!=terminal_company && StringFind(terminal_company,company)<0) ||
      server!=terminal_server)
     {
      reason="LICENSE_BROKER_OR_ACCOUNT_MODE_MISMATCH";
      return(false);
     }
   if(!STR1_LicenseContainsProduct(products,product))
     {
      reason="LICENSE_PRODUCT_NOT_ENTITLED";
      return(false);
     }

   g_str1_license_id=license_id;
   g_str1_license_products=products;
   g_str1_license_str01=STR1_LicenseContainsProduct(products,"STR01");
   g_str1_license_str02=STR1_LicenseContainsProduct(products,"STR02");
   g_str1_license_e0=STR1_LicenseContainsProduct(products,"E0_TEST");
   g_str1_license_e3=STR1_LicenseContainsProduct(products,"E3_OBSERVER");
   g_str1_license_login=login;
   g_str1_license_valid_from=valid_from;
   g_str1_license_expires=expires;
   g_str1_license_loaded=true;

   string clock_key=STR1_LocalLicenseClockKey(login);
   long now=(long)TimeGMT();
   if(GlobalVariableCheck(clock_key))
     {
      long previous=(long)GlobalVariableGet(clock_key);
      if(now+STR1_LICENSE_CLOCK_ROLLBACK_TOLERANCE_SEC<previous)
        {
         reason="LOCAL_CLOCK_ROLLBACK_DETECTED";
         g_str1_license_loaded=false;
         return(false);
        }
      g_str1_license_last_utc=previous;
     }
   if(!STR1_LocalLicenseRefresh(reason))
     {
      g_str1_license_loaded=false;
      return(false);
     }
   return(true);
  }

bool STR1_LocalLicenseIsActive()
  {
   return(g_str1_license_loaded && g_str1_license_active);
  }

bool STR1_LocalLicenseIsActiveFor(const string product)
  {
   if(!STR1_LocalLicenseIsActive())
      return(false);
   if(product=="STR01") return(g_str1_license_str01);
   if(product=="STR02") return(g_str1_license_str02);
   if(product=="E0_TEST") return(g_str1_license_e0);
   if(product=="E3_OBSERVER") return(g_str1_license_e3);
   return(false);
  }

long STR1_LocalLicenseExpiryUtc()
  {
   return(g_str1_license_expires);
  }

#endif // STR1_LOCAL_LICENSE_MQH
