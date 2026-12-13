import requests,json,os,re
session=requests.Session()
for area,x,y in [('Hiroshima',132.2,34.1),('Hakodate',140.45,41.6)]:
    raw=json.load(open('Research/'+area+'.json'))
    byname={r['canonicalName']:r for r in raw if r.get('rank')=='SPECIES' and r.get('taxonomicStatus')=='ACCEPTED'}
    params=dict(geometry=f'POLYGON(({x} {y},{x+.4} {y},{x+.4} {y+.3},{x} {y+.3},{x} {y}))',fields='scientificName,license,order,class,kingdom,taxonRank,dataset_id',size=5000,startdate='2000-01-01')
    try:
        info=session.get('https://api.obis.org/v3/occurrence',params=params,timeout=40).json()['results']
        obis={a['scientificName']:a for a in info if 'zero' in a.get('license','') and a.get('taxonRank','').lower()=='species'}
        print('OBIS CC0',len(obis),flush=True)
        json.dump(obis,open('Research/OBIS'+area+'.json','w'),indent=1)
        for k,v in list(obis.items())[:120]:
            byname.setdefault(k,v)
    except Exception as e:print(e)
    out=[]
    for name,r in byname.items():
        if not re.match('^[A-Z][a-z]+ [a-z]+$',name):continue
        fn='/tmp/col-'+name
        try:
            if not os.path.exists(fn):
                u=session.get('https://api.checklistbank.org/dataset/317052/nameusage/search',params={'q':name,'limit':6},timeout=10)
                u.raise_for_status()
                open(fn,'w').write(u.text)
            matches=json.load(open(fn))['result']
            ids=set()
            for a in matches:
                m=a['usage']
                if m['status']=='accepted' and m['name']['rank']=='species' and m['name']['scientificName']==name:ids.add(a['id'])
            if len(ids)!=1:continue
            out.append(dict(name=name,id=ids.pop(),group=r.get('class') or 'unclassified',order=r.get('order') or 'unknown',marine='license' in r))
            if len(out)%20==0:print(area,len(out),flush=True)
        except Exception as e: print(name,e)
    json.dump(out,open('Assets/'+area+'Species.json','w'),ensure_ascii=False,indent=1)
    print(area,len(out),flush=True)
