"""Independently relabel each prompt. Store raw output, timing and key separately."""
from pathlib import Path
import json,sys,secrets,string
folder=Path(sys.argv[1])
private=Path(sys.argv[2])
out=Path(sys.argv[3])
paths=sorted(folder.glob('*/free.jsonl'))
assert paths
index={}
for file in paths:
    for line in file.read_text().splitlines():
        row=json.loads(line)
        ident=(row['group'],row['case'],row['seed'])
        by_model=index.setdefault(ident,{})
        assert file.parent.name not in by_model
        by_model[file.parent.name]=row
models=[p.parent.name for p in paths]
private.mkdir(exist_ok=False)
out.mkdir(exist_ok=False)
for group in ['panel','extra']:
    results=[];speed=[];key=[]
    for (kind,case,seed),rows in sorted(index.items()):
        if kind!=group:continue
        sample=next(iter(rows.values()))
        order=list(models)
        if group=='panel' and len(sys.argv)>4:
            extra={x["case"]:x for x in json.load(open(sys.argv[4]))}
            assert len(extra)==8 and case in extra
            rows["AFM"]=extra[case]
            order.append("AFM")
        secrets.SystemRandom().shuffle(order)
        assert len(order)<=len(string.ascii_uppercase)
        for label,model in zip(string.ascii_uppercase,order):
            r=rows.get(model,{})
            id=dict(case=case,seed=seed,anonymous=label)
            if model=='AFM':
                spoken=r.get('line')
            else:
                try:spoken=json.loads(r.get('raw',''))['line']
                except (ValueError,KeyError,TypeError):spoken=None
            results.append(dict(**id,prompt=sample['prompt'],line=spoken))
            speed.append(dict(**id,seconds=r.get('seconds')))
            key.append(dict(**id,model=model))
    assert len({(x['case'],x['seed']) for x in results})==(8 if group=='panel' else 24)
    for path,data in [(out/group,results),(private/(group+'-timing'),speed),(private/(group+'-key'),key)]:
        path.with_suffix('.json').write_text(json.dumps(data,ensure_ascii=False,indent=2))
