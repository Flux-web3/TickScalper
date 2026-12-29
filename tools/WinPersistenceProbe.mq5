// Isolated persistence probe. No trade function, no account, no TickScalper file.
// All files are under Common\Files\WINX. The mode is read from WINX\mode.txt.
#property strict
string g_out="";
void L(const string s) { g_out+=s+"\r\n"; Print(s); }
string P(const string n) { return "WINX\\"+n; }
bool Has(const string n) { return FileIsExist(P(n),FILE_COMMON); }
// A created marker file is visible by name in the system-call trace.
void Mark(const string n) { int h=FileOpen(P("MARK_"+n),FILE_WRITE|FILE_BIN|FILE_COMMON); if(h!=INVALID_HANDLE) { FileWriteInteger(h,1); FileClose(h); } }
string Q(const int db,const string sql)
  {
   ResetLastError();
   int r=DatabasePrepare(db,sql);
   if(r==INVALID_HANDLE) return "ERR"+(string)GetLastError();
   string v="",all="";
   while(DatabaseRead(r)) for(int c=0;c<DatabaseColumnsCount(r);c++) if(DatabaseColumnText(r,c,v)) all+=(all==""?"":",")+v;
   DatabaseFinalize(r);
   return(all==""?"<none>":all);
  }
string X(const int db,const string sql) { ResetLastError(); bool ok=DatabaseExecute(db,sql); return (string)ok+"/"+(string)GetLastError(); }
int Open(const string n) { return DatabaseOpen(P(n),DATABASE_OPEN_READWRITE|DATABASE_OPEN_CREATE|DATABASE_OPEN_COMMON); }
string Settings(const int db) { return "journal_mode="+Q(db,"PRAGMA journal_mode")+" synchronous="+Q(db,"PRAGMA synchronous")+" busy_timeout="+Q(db,"PRAGMA busy_timeout")+" locking_mode="+Q(db,"PRAGMA locking_mode"); }
string Side(const string n) { return "wal="+(string)Has(n+"-wal")+" shm="+(string)Has(n+"-shm")+" journal="+(string)Has(n+"-journal"); }
bool Txn(const int db,const string v,const bool commit=true)
  {
   bool a=DatabaseTransactionBegin(db),b=DatabaseExecute(db,"INSERT INTO s(v) VALUES('"+v+"')");
   return a && b && (commit?DatabaseTransactionCommit(db):DatabaseTransactionRollback(db));
  }
void Probe(void)
  {
   Mark("A_open");  int h=FileOpen(P("plain.txt"),FILE_READ|FILE_WRITE|FILE_BIN|FILE_ANSI|FILE_COMMON);
   Mark("B_write"); FileWriteString(h,"line1\r\n");
   Mark("C_flush"); FileFlush(h);
   Mark("D_close"); FileClose(h);
   Mark("E_move");  L("FileMove new target="+(string)FileMove(P("plain.txt"),FILE_COMMON,P("moved.txt"),FILE_COMMON));
   Mark("F_gv");    GlobalVariableSet("WINX_GV",1); GlobalVariablesFlush();
   Mark("G_dbopen"); int db=Open("t.sqlite");
   L("open="+(string)(db!=INVALID_HANDLE)+" err="+(string)GetLastError()); if(db==INVALID_HANDLE) return;
   L("sqlite_version="+Q(db,"select sqlite_version()"));
   L("compile_options="+Q(db,"PRAGMA compile_options"));
   L("default "+Settings(db));
   L("database_list="+Q(db,"PRAGMA database_list"));
   L("create="+X(db,"CREATE TABLE s(id INTEGER PRIMARY KEY,v TEXT)")+" sidecars "+Side("t.sqlite"));
   Mark("H_commit_default"); L("commit default="+(string)Txn(db,"default"));
   Mark("I_normal"); L("set NORMAL="+X(db,"PRAGMA synchronous=NORMAL")+" now="+Q(db,"PRAGMA synchronous"));
   Mark("J_commit_normal"); L("commit normal="+(string)Txn(db,"normal"));
   Mark("K_full"); L("set FULL="+X(db,"PRAGMA synchronous=FULL")+" now="+Q(db,"PRAGMA synchronous"));
   Mark("L_commit_full"); L("commit full="+(string)Txn(db,"full"));
   Mark("M_rollback"); L("rollback="+(string)Txn(db,"rolled_back",false)+" rows="+Q(db,"select group_concat(v) from s"));
   Mark("N_checkpoint"); L("checkpoint="+Q(db,"PRAGMA wal_checkpoint(TRUNCATE)"));
   L("set EXTRA="+X(db,"PRAGMA synchronous=EXTRA")+" busy="+X(db,"PRAGMA busy_timeout=250")+" now "+Settings(db));
   DatabaseClose(db); Mark("O_closed"); L("after close sidecars "+Side("t.sqlite"));
   db=Open("t.sqlite"); L("reopened "+Settings(db)+" rows="+Q(db,"select group_concat(v) from s"));
   L("to DELETE="+Q(db,"PRAGMA journal_mode=DELETE")); L("set FULL="+X(db,"PRAGMA synchronous=FULL"));
   Mark("P_commit_delete_full"); L("commit delete/full="+(string)Txn(db,"delete_full"));
   Mark("Q_extra"); L("set EXTRA="+X(db,"PRAGMA synchronous=EXTRA"));
   Mark("R_commit_delete_extra"); L("commit delete/extra="+(string)Txn(db,"delete_extra"));
   Mark("S_end"); DatabaseClose(db);
   db=Open("t.sqlite"); L("reopened after DELETE "+Settings(db)+" integrity="+Q(db,"PRAGMA integrity_check"));
   // full database, simulated by a page limit
   L("page limit="+Q(db,"PRAGMA max_page_count=4")); int n=0; while(n<2000 && Txn(db,"fill_0123456789012345678901234567890123456789")) n++;
   L("full after="+(string)n+" err="+(string)GetLastError()+" rollback="+(string)DatabaseTransactionRollback(db)+" rows="+Q(db,"select count(*)-5 from s")+" integrity="+Q(db,"PRAGMA integrity_check"));
   DatabaseClose(db);
   // damaged file
   FileCopy(P("t.sqlite"),FILE_COMMON,P("bad.sqlite"),FILE_COMMON|FILE_REWRITE);
   h=FileOpen(P("bad.sqlite"),FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON); FileSeek(h,4096,SEEK_SET); for(int i=0;i<1024;i++) FileWriteInteger(h,-1); FileClose(h);
   db=Open("bad.sqlite"); L("damaged open="+(string)(db!=INVALID_HANDLE)+" integrity="+StringSubstr(Q(db,"PRAGMA integrity_check"),0,120)+" read="+Q(db,"select count(*) from s")+" insert="+X(db,"INSERT INTO s(v) VALUES('z')")); if(db!=INVALID_HANDLE) DatabaseClose(db);
   db=Open("time.sqlite"); DatabaseExecute(db,"PRAGMA synchronous=FULL"); DatabaseExecute(db,"CREATE TABLE s(id INTEGER PRIMARY KEY,v TEXT)");
   ulong t=GetMicrosecondCount(); for(int i=0;i<200;i++) Txn(db,"t"); L("200 commits us="+(string)(GetMicrosecondCount()-t)+" "+Settings(db)); DatabaseClose(db);
   h=FileOpen(P("time.txt"),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON); t=GetMicrosecondCount(); for(int i=0;i<200;i++) { FileWriteString(h,"x\r\n"); FileFlush(h); } L("200 FileFlush us="+(string)(GetMicrosecondCount()-t)); FileClose(h);
  }
string Locks(int &db,int &h)
  {
   ResetLastError(); h=FileOpen(P("own.lock"),FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON); string s="file_lock="+(string)(h!=INVALID_HANDLE)+"/"+(string)GetLastError();
   db=Open("two.sqlite"); s+=" db_open="+(string)(db!=INVALID_HANDLE)+" write_lock="+X(db,"BEGIN IMMEDIATE");
   GlobalVariableTemp("WINX_MUTEX"); return s+" global_variable_mutex="+(string)GlobalVariableSetOnCondition("WINX_MUTEX",1,0);
  }
void OnStart()
  {
   string mode=""; int m=FileOpen(P("mode.txt"),FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ); if(m!=INVALID_HANDLE) { mode=FileReadString(m); FileClose(m); }
   L("mode="+mode+" build="+(string)TerminalInfoInteger(TERMINAL_BUILD)+" os="+TerminalInfoString(TERMINAL_OS_VERSION)+" login_present="+(string)(AccountInfoInteger(ACCOUNT_LOGIN)!=0)+" connected="+(string)TerminalInfoInteger(TERMINAL_CONNECTED));
   int db=INVALID_HANDLE,h=INVALID_HANDLE;
   if(mode=="probe") Probe();
   if(mode=="hold")
     {
      db=Open("two.sqlite"); L("create="+X(db,"CREATE TABLE s(id INTEGER PRIMARY KEY,v TEXT)")+" committed="+(string)Txn(db,"committed")); DatabaseClose(db);
      L(Locks(db,h)); L("uncommitted insert="+X(db,"INSERT INTO s(v) VALUES('uncommitted')")+" "+Side("two.sqlite"));
     }
   if(mode=="rival") { L(Locks(db,h)); L("reader sees="+Q(db,"select group_concat(v) from s")); }
   if(mode=="recover") { L("before open "+Side("two.sqlite")); L(Locks(db,h)); L("rows="+Q(db,"select group_concat(v) from s")+" integrity="+Q(db,"PRAGMA integrity_check")); }
   if(mode=="readonly") { db=Open("t.sqlite"); L("open="+(string)(db!=INVALID_HANDLE)+"/"+(string)GetLastError()+" insert="+X(db,"INSERT INTO s(v) VALUES('ro')")); }
   int o=FileOpen(P("result_"+mode+".txt"),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON); FileWriteString(o,g_out); FileClose(o);
   if(mode=="hold") while(!IsStopped()) Sleep(200); // killed by the runner
  }
