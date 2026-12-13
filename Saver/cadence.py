"""Compare visibility, command completion, and media PTS, in seconds."""
import sys, pathlib, numpy as np, subprocess, json
folder=pathlib.Path(sys.argv[1])
log=(folder/"test.log").read_text().splitlines()
def report(k,x):
    times=np.array(x)
    if len(x)<2 or times.max()==0:
        print(k,"unavailable",len(times));return
    d=np.diff(times)
    print(k,len(times),"p50/95/99/max ms",np.round(np.percentile(d,[50,95,99,100])*1000,2),"gaps >=150 ms",(d>=.15).sum(),"max at s",round(float(times[d.argmax()]-times[0]),3))
def trace(name):
    x={}
    for row in log:
        if row.startswith("trace "):
            x={}
            size=int(row.split()[1])
        if row.startswith(name+" "):
            _,n,t=row.split()
            x[int(n)]=float(t)
        if row=="endtrace":
            report(str(size)+" "+name,[x[k] for k in sorted(x)])
for key in ["draw","gpu","completed","presented"]:
    trace(key)
if (folder/"saver.mp4").is_file():
    data=subprocess.check_output(["ffprobe","-v","error","-select_streams","v","-show_entries","packet=pts_time","-of","json",str(folder/"saver.mp4")])
    report("recording pts", sorted(float(p["pts_time"]) for p in json.loads(data)["packets"]))
if (folder/"source.log").exists():
    src=np.asarray([list(map(float,x.split()[1:])) for x in (folder/"source.log").read_text().splitlines() if x.startswith("source ")])
    pos=np.asarray([list(map(float,x.split()[1:])) for x in log if x.startswith("position ")])
    if not len(src) or not len(pos):sys.exit(0)
    pos=pos[(pos[:,0]>src[0,0]+3)&(pos[:,0]<src[-1,0]+2.6)]
    if not len(pos):sys.exit(0)
    ideal=np.column_stack([np.interp(pos[:,0]-2.65,src[:,0],src[:,j]) for j in (2,3)])
    error=np.linalg.norm(pos[:,2:4]-ideal,axis=1)
    print("resident samples",len(pos),"error m p50/95/max",np.percentile(error,[50,95,100]),"moving",np.sum(pos[:,5]>.1))
