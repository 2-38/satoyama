"""Public raster input for the two bays. Run in a private work directory."""
from pathlib import Path
import math,hashlib,sys,subprocess,json,os,datetime,concurrent.futures as cf
import rasterio as rio
C = {"hiroshima":(34.261,132.409),"hakodate":(41.775,140.681)}
FOLDER=Path("public-rasters")
def bounds(lat,lon,width=128,height=96):
    x=width*0.5/(111.*math.cos(math.radians(lat))); y=height*0.5/111.
    return (lon-x,lat-y,lon+x,lat+y)
def refs(key):
    x0,y0,x1,y1=bounds(*C[key])
    for kind,step in [('dem',1),('cover',3)]:
        for lat in range(math.floor(y0/step)*step,math.ceil(y1/step)*step,step):
            for lon in range(math.floor(x0/step)*step,math.ceil(x1/step)*step,step):
                if kind=='dem':
                    f=f'Copernicus_DSM_COG_10_N{lat:02}_00_E{lon:03}_00_DEM'
                    url=f'https://copernicus-dem-30m.s3.amazonaws.com/{f}/{f}.tif'
                else:
                    f=f'ESA_WorldCover_10m_2021_v200_N{lat:02}E{lon:03}_Map'
                    url=f'https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/{f}.tif'
                yield dict(region=key,kind=kind,lon=lon,lat=lat,url=url,path=f+'.tif')
def digest(p):
    h=hashlib.sha256()
    with p.open("rb") as src:
        for b in iter(lambda:src.read(1024**2),b''):h.update(b)
    return h.hexdigest()
def get(record):
    file=FOLDER/record['path']
    tmp=file.with_suffix('.tiff.partial')
    if not file.exists():
        status= subprocess.run(['curl','--proto','=https','-L','--silent','--show-error','--connect-timeout','15','--max-time','120','--retry','2','--max-filesize','180000000', '-w','%{response_code}', '-o', str(tmp), record['url']],capture_output=True,text=True)
        if status.stdout=='404' and not status.returncode:
            print('no coverage',record['path'],flush=True)
            tmp.unlink(missing_ok=True);return dict(record,missing=True)
        if status.returncode or status.stdout!='200': raise RuntimeError((record['path'],status.returncode,status.stdout,status.stderr[-100:]))
        tmp.rename(file)
    with rio.open(file) as r:
        assert r.crs.to_epsg()==4326 and r.count==1
        print(record['path'],r.width,r.height,file.stat().st_size,flush=True)
        return dict(record,shape=[r.height,r.width],size=file.stat().st_size,sha256=digest(file),bounds=tuple(r.bounds))
def run():
    FOLDER.mkdir(mode=0o700,exist_ok=True)
    work=[ref for key in C for ref in refs(key)]
    with cf.ThreadPoolExecutor(max_workers=3) as pool: data=list(pool.map(get,work))
    out=Path('coast-sources.json')
    if out.exists():
        assert json.loads(out.read_text())==json.loads(json.dumps(data)), "Source changed"
    else: out.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
    print('bytes',sum(r.get('size',0) for r in data))
if __name__=='__main__':run()
