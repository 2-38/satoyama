import numpy as np, requests,json,re,time
from pathlib import Path
base='https://thredds.northwestknowledge.net/thredds/dodsC/TERRACLIMATE_ALL/data/'
session=requests.Session()
def get(suffix):
    for n in range(4):
        try:
            r=session.get(base+suffix,timeout=30);r.raise_for_status()
            return r.text
        except requests.RequestException:
            time.sleep(n+1)
    raise RuntimeError(suffix)
out={}
for field in ['tmax','tmin','ppt']:
    meta=get('TerraClimate_'+field+'_2019.nc.das')
    def find(key,fallback):
        r=re.search(key+r' ([-0-9.]+);',meta)
        return float(r.group(1)) if r else fallback
    scale=find('scale_factor',1)
    offset=find('add_offset',0)
    for name,i,j in [('hiroshima',1415,9373),('hakodate',1191,9622)]:
        years=[]
        for year in range(1991,2021):
            cache=Path('/tmp/terra-'+name+field+str(year))
            if not cache.exists():
                raw=get(f'TerraClimate_{field}_{year}.nc.ascii?{field}[0:1:11][{i}][{j}]')
                cache.write_text(raw)
            raw=cache.read_text()
            y=np.array([float(x) for x in re.findall(r'\[\d+\]\[0\], (-?\d+)',raw)])*scale+offset
            assert len(y)==12 and min(y)>-90 and max(y)<2000,(name,year,y)
            years.append(y)
        out.setdefault(name,{})[field]=np.mean(years,axis=0).round(2).tolist()
        print(name,field,out[name][field],flush=True)
json.dump(out,open('Assets/climate.json','w'))
