"""Only query aggregated species counts, never collect point locations."""
import requests,json,sys,time,pathlib
s=requests.Session()
def fetch(area,loc):
    for cls in ['speciesKey']:
        args=dict(decimalLatitude=loc[0],decimalLongitude=loc[1],year='2000,2026',license='CC0_1_0',occurrenceStatus='PRESENT',hasGeospatialIssue='false',hasCoordinate='true',limit=0,facet=cls,facetLimit=1000)
        r=s.get('https://api.gbif.org/v1/occurrence/search',params=args,timeout=30)
        print(r.status_code,r.url,flush=True)
        d=r.json()['facets'][0]['counts']
        print(len(d),flush=True)
        out=[]
        for j,x in enumerate(d):
            key=x['name']
            p=pathlib.Path('/tmp/gbif'+key)
            if not p.exists():
                try:
                    t=s.get('https://api.gbif.org/v1/species/'+key,timeout=15)
                    t.raise_for_status();p.write_text(t.text)
                except requests.RequestException:continue
            info=json.loads(p.read_text())
            out.append({k:info.get(k) for k in ['key','canonicalName','taxonomicStatus','rank','family','class','order','kingdom','acceptedKey']})
            if j%20==0:json.dump(out,open('Research/'+area+'.json','w'),ensure_ascii=False,indent=1)
        json.dump(out,open('Research/'+area+'.json','w'),ensure_ascii=False,indent=1)
fetch('Hiroshima',['34.1,34.4','132.2,132.6'])
fetch('Hakodate',['41.60,41.9','140.45,140.85'])
