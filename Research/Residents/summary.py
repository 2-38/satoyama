"""Tabulate actual speech (not silence or the separate confirmation) and frame timing."""
import sys,re,json,statistics as st
from pathlib import Path
for loc in sys.argv[1:]:
    p=Path(loc)
    active=adopted=spoken=silent=finished=valid=attempts=0
    lat=[];log=[]
    for line in (p/'choices.log').read_text().splitlines():
        if not log and not line.startswith('controlled '):continue
        if line.startswith('controlled '):
            attempts+=1
            rec={'case':line[11:],'calls':[]};log.append(rec)
        if line.startswith('trace '):rec['calls'].append(json.loads(line[6:]))
        if line.startswith('model agreed '):rec['modelAgreedBeforeSchedule']=line.split()[2]=='true'
        if line.startswith('latency '):
            rec['seconds']=float(line.split()[1]);lat.append(rec['seconds'])
        if line.startswith('accepted '):
            valid+=1
            a=rec['answer']=json.loads(line[9:])
            if a.get('silent'):silent+=1
            else:
                active+=a['agree']
                adopted+=a['fullLines'];spoken+=2
        if line.startswith('confirmation '):rec['gameConfirmation']=line[13:]
        if 'result' in rec and 'replay' not in rec['result']:rec['result']+='\n'+line
        if line.startswith('result '):
            rec['result']=line[7:]
            finished+=int(any(word in line for word in ['受け渡し完了','散歩を終えました']))
    (p/'dialogue.json').write_text(json.dumps(log,ensure_ascii=False,indent=2))
    print(p.name,attempts,'applied',valid,'silent',silent,'agreed',active,'completed cooperation',finished,'full',adopted,'fallback',spoken-adopted,'median seconds',round(st.median(lat),3) if lat else None)
    rss=[int(x.split()[1]) for x in (p/'rss.tsv').read_text().splitlines()]
    print('server peak sampled RSS MiB',max(rss)//1024)
    if (p/'frames.log').is_file():
        frames=(p/'frames.log').read_text()
        for mode in ['off','infer','after']:
            values=[line.split() for line in frames.splitlines() if '-'+mode+' ' in line]
            if values:print(mode,values[0][1],*[round(st.median(float(x[i].split('/')[-1]) for x in values),2) for i in [4,7,9]])
