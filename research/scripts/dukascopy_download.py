import concurrent.futures as cf, datetime as dt, os, subprocess, sys
OUT=sys.argv[1]
start=dt.date(2026,10,5); days=[start+dt.timedelta(d) for d in range(54)]
days=[d for d in days if d.weekday() in (1,2,3)]
jobs=[]
for sym in ("EURUSD","XAUUSD"):
    for d in days:
        for h in range(7,18):
            url=f"https://datafeed.dukascopy.com/datafeed/{sym}/{d.year}/{d.month-1:02d}/{d.day:02d}/{h:02d}h_ticks.bi5"
            path=f"{OUT}/{sym}/{d:%Y%m%d}_{h:02d}.bi5"
            jobs.append((url,path))
def get(j):
    url,path=j
    if os.path.exists(path): return 0
    os.makedirs(os.path.dirname(path),exist_ok=True)
    import time
    for k in range(6):
        if k: time.sleep(2*k)
        r=subprocess.run(["curl","-sS","--http1.1","-A","Mozilla/5.0","-o",path+".tmp","-w","%{http_code}",url],capture_output=True,text=True)
        if r.stdout=="200": os.replace(path+".tmp",path); return 0
    return 1
with cf.ThreadPoolExecutor(2) as ex: fails=sum(ex.map(get,jobs))
print("jobs",len(jobs),"fails",fails)
