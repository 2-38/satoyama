"""Measure encoded luma, not panel nits. Source window content only."""
import sys, subprocess, numpy as np
source=sys.argv[1]
fmt="rgb24" if "--rgb" in sys.argv else "gray"
flt="fps=4,scale=320:180:flags=area,format="+fmt
p=subprocess.run(["ffmpeg","-threads","2","-v","error","-i",source,"-vf",flt,
                  "-f","rawvideo","-"],stdout=subprocess.PIPE,check=True)
pixels=np.frombuffer(p.stdout,np.uint8)
if fmt=="rgb24":
    # Use chunks to avoid a second full-resolution RGB copy.
    pieces=[]
    for frame in pixels.reshape(-1,180,320,3):
        r,g,b=frame.astype(np.uint16).transpose(2,0,1)
        pieces.append(((54*r+183*g+19*b+128)>>8).astype(np.uint8))
    y=np.stack(pieces)
else:
    y=pixels.reshape(-1,180,320)
print(fmt,source,len(y),"samples",len(y)/4,"seconds")
def report(y):
    static=[]
    for i in range(0,len(y)-59,4):
        static.append((float((np.ptp(y[i:i+60],axis=0)<=8).mean()),i/4))
    print("15s range <=8 mean/max fraction, worst start s",np.mean([a[0] for a in static]),max(static))
    high=np.zeros(y.shape[1:],np.int32)
    longest=0
    for a in y:
        high=(high+1)*(a>=180)
        longest=max(longest,high.max())
    # Binary search longest qualifying interval anywhere. Every possible
    # frame start, using rolling min/max via prefix/suffix scans by blocks.
    def exists(n):
        if n<=1:return True
        x=y.reshape(len(y),-1)
        for i in range(0,len(y)-n+1,n):
            block=x[i:i+n]
            tail=x[i+n:i+n*2-1]
            lo=np.minimum.accumulate(block[::-1],axis=0)[::-1]
            hi=np.maximum.accumulate(block[::-1],axis=0)[::-1]
            if np.any(hi[0]-lo[0]<=8):return True
            if len(tail):
                mn=np.minimum(lo[1:1+len(tail)],np.minimum.accumulate(tail,axis=0))
                mx=np.maximum(hi[1:1+len(tail)],np.maximum.accumulate(tail,axis=0))
                if np.any(mx-mn<=8):return True
        return False
    a,b=1,len(y)+1
    while b-a>1:
        m=(a+b)//2
        if exists(m):a=m
        else:b=m
    print("longest range <=8 seconds",a/4,"longest >=180 seconds",longest/4,
          "max luma",y.max(),"max pixel mean",y.mean(axis=0).max(),
          "per minute means",[round(y[j:j+240].mean(),2) for j in range(0,len(y),240)])
report(y)
