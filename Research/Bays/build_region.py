"""Generate two 128 x 96 km regional samples. Uses numeric geographic rasters only.
Each cell records a land-surface height in metres, permanent-water fraction and main land cover.
Output order is north to south, then west to east. Bounds use the game's 111 km per degree.
"""
from contextlib import ExitStack
from pathlib import Path
from collections import Counter
from fetch import C, FOLDER, digest, bounds
import json, math
import numpy as np
import rasterio as rio
W,H,K=1152,864,8
CODES=[10,20,30,40,50,60,70,80,90,95,100]
def centers(start,end,count):
    return start+(np.arange(count,dtype=np.float64)+.5)*((end-start)/count)
def cells(datasets, xx, yy, dtype):
    result=np.zeros((len(yy),len(xx)),dtype=dtype)
    count=np.zeros_like(result,dtype=np.uint8)
    for ds in datasets:
        assert ds.transform.a>0 and ds.transform.e<0 and ds.transform.b==0 and ds.transform.d==0
        x=np.floor((xx-ds.transform.c)/ds.transform.a).astype(np.int32)
        y=np.floor((yy-ds.transform.f)/ds.transform.e).astype(np.int32)
        ix=np.flatnonzero((x>=0)&(x<ds.width)); iy=np.flatnonzero((y>=0)&(y<ds.height))
        if not(len(ix) and len(iy)):continue
        xa,xb=int(x[ix[0]]),int(x[ix[-1]])+1
        ya,yb=int(y[iy[0]]),int(y[iy[-1]])+1
        tile=ds.read(1,window=((ya,yb),(xa,xb)))
        result[iy[0]:iy[-1]+1,ix[0]:ix[-1]+1]=tile[np.ix_(y[iy]-ya,x[ix]-xa)]
        count[iy[0]:iy[-1]+1,ix[0]:ix[-1]+1]+=1
    if not np.all(count==1):raise ValueError("input coverage and alignment",np.unique(count,return_counts=True))
    return result
def build(key,sources):
    x0,y0,x1,y1=bounds(*C[key])
    xx=centers(x0,x1,W*K)
    yy=centers(y1,y0,H*K)
    info={}
    out=np.zeros((H,W),dtype=[('h','<i2'),('water','u1'),('class','u1')])
    counters=Counter()
    with ExitStack() as context:
        ds={t:[context.enter_context(rio.open(FOLDER/r['path'])) for r in sources if r["region"]==key and r["kind"]==t] for t in ('dem','cover')}
        for first in range(0,H,24):
            last=min(H,first+24)
            h=last-first
            y=yy[first*K:last*K]
            z=cells(ds['dem'],xx,y,np.float32)
            cover=cells(ds['cover'],xx,y,np.uint8)
            assert np.all(np.isfinite(z)) and z.max()<10000 and z.min()>-400
            assert set(np.unique(cover))<=set([0]+CODES)
            nodata=cover==0
            counters["cover_missing"]+=int(nodata.sum())
            counters["cover_missing_elevated"]+=int(np.count_nonzero(nodata&(z>.25)))
            # WorldCover omits some open ocean. Mark high voids unknown, never invent vegetation.
            water=(cover==80)|(nodata&(z<=.25))
            def total(a):
                return a.reshape(h,K,W,K).sum(axis=(1,3),dtype=np.float64)
            dry=total(~water)
            elev=total(np.where(water,0,np.maximum(0,z)))/np.maximum(1,dry)
            best=np.zeros(dry.shape,dtype=np.int16);dominant=np.zeros_like(best)
            for code in CODES:
                if code==80:continue
                ct=total(cover==code)
                dominant[ct>best]=code
                best=np.maximum(best,ct)
            out['water'][first:last]=np.rint((1-dry/(K*K))*255).astype(np.uint8)
            out['h'][first:last]=np.where(dry>0,np.rint(elev),-1).astype('<i2')
            out['class'][first:last]=np.where(dry>0,dominant,80).astype(np.uint8)
            if not first:print("first rows",key,flush=True)
    assert out.itemsize==4 and (out['h']<0).sum()==(out['water']==255).sum()
    dst=Path(key+'.coast')
    out.tofile(dst)
    info.update(name=key,centerLatLon=C[key],bounds=[x0,y0,x1,y1],columns=W,rows=H,km=[128,96],
        samplesPerCell=K**2,format="row-major north to south, west to east. Int16LE mean land surface in metres (-1 fully water), UInt8 water fraction scaled by 255, UInt8 most frequent nonwater ESA class (0 unknown, 80 fully water). Shore threshold is water >= 128.",
        lower=int(out['h'].min()),upper=int(out['h'].max()),waterFraction=float(out['water'].mean()/255),
        landClasses={str(int(c)):int(n) for c,n in zip(*np.unique(out['class'],return_counts=True))}, 
        voids=dict(counters),length=dst.stat().st_size,sha256=digest(dst))
    print(key,info["waterFraction"],info["upper"],info['voids'],info['sha256'],flush=True)
    return info
def run():
    records=json.loads(Path("coast-sources.json").read_text())
    assert len(records)==18 and all(r.get("sha256")==digest(FOLDER/r["path"]) for r in records)
    result={key:build(key,records) for key in C}
    Path("coast-info.json").write_text(json.dumps(result,indent=2,ensure_ascii=False)+'\n')
if __name__=='__main__':run()
