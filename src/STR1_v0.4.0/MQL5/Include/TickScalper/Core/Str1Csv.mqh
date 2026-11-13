#ifndef TICKSCALPER_STR1CSV_MQH
#define TICKSCALPER_STR1CSV_MQH

// ASCII-only CSV helpers. Free text is sanitised so a row can never contain a
// comma, quote or line break, and so the ANSI byte count equals the string length.

string Str1Upper(const string value)
  {
   string result=value;
   StringToUpper(result);
   return(result);
  }

bool Str1ContainsIgnoreCase(const string value,const string token)
  {
   if(token=="")
      return(true);
   return(StringFind(Str1Upper(value),Str1Upper(token))>=0);
  }

bool Str1EqualsIgnoreCase(const string a,const string b)
  {
   return(Str1Upper(a)==Str1Upper(b));
  }

bool Str1StartsWithIgnoreCase(const string value,const string prefix)
  {
   if(prefix=="")
      return(true);
   return(StringFind(Str1Upper(value),Str1Upper(prefix))==0);
  }

string Str1Trim(const string value)
  {
   string result=value;
   StringTrimLeft(result);
   StringTrimRight(result);
   return(result);
  }

string Str1Sanitize(const string value,const int max_len=64)
  {
   string out="";
   int n=StringLen(value);
   if(n>max_len)
      n=max_len;
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(value,i);
      bool ok=((c>='0' && c<='9') || (c>='A' && c<='Z') || (c>='a' && c<='z') ||
               c==' ' || c=='_' || c=='-' || c=='.' || c==':' || c=='+' || c=='/' || c=='(' || c==')' || c=='=' || c==';' || c=='|');
      if(ok)
         out+=CharToString((uchar)c);
      else
         out+="_";
     }
   return(out);
  }

string Str1Num(const double value,const int digits)
  {
   if(!MathIsValidNumber(value))
      return("NA");
   return(DoubleToString(value,digits));
  }

int Str1CountFields(const string line)
  {
   int n=StringLen(line);
   if(n<=0)
      return(0);
   int fields=1;
   for(int i=0;i<n;i++)
      if(StringGetCharacter(line,i)==',')
         fields++;
   return(fields);
  }

class CCsvRow
  {
private:
   string m_line;
   int    m_fields;
public:
                     CCsvRow(void) { m_line=""; m_fields=0; }
   void              Reset(void) { m_line=""; m_fields=0; }
   void              AddPrefix(const string prefix)
     {
      m_line=prefix;
      m_fields=Str1CountFields(prefix);
     }
   void              AddRaw(const string value)
     {
      if(m_fields>0)
         m_line+=",";
      m_line+=value;
      m_fields++;
     }
   void              AddText(const string value,const int max_len=96) { AddRaw(Str1Sanitize(value,max_len)); }
   void              AddU(const ulong value) { AddRaw((string)value); }
   void              AddL(const long value) { AddRaw((string)value); }
   void              AddD(const double value,const int digits) { AddRaw(Str1Num(value,digits)); }
   void              AddB(const bool value) { AddRaw(value ? "1" : "0"); }
   string            Line(void) const { return(m_line); }
   int               Fields(void) const { return(m_fields); }
  };

#endif // TICKSCALPER_STR1CSV_MQH
