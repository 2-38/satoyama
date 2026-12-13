"""Check structured data and emit a compact side-by-side transcript for review."""
from pathlib import Path
import sys,json,statistics as stats

def conforms(trace):
    try: data=json.loads(trace['raw'])
    except ValueError:return False
    props=trace['schema']['properties']
    if type(data)!=dict or set(data)!=set(props):return False
    for key,rule in props.items():
        value=data[key]
        if type(value)!=dict(integer=int,boolean=bool,string=str)[rule['type']]:return False
        if value not in rule.get('enum',[value]):return False
    return True

def report(d):
    cases=json.load((d/'dialogue.json').open())
    checks=[]
    for x in cases:
        calls=x['calls']
        ok=sum(map(conforms,calls))
        decision=x.get('answer')
        row=dict(case=x['case'],seconds=x.get('seconds',0),ok=ok,count=len(calls),replayed=x.get('result','').endswith('replay true'))
        row.update(lines=[],confirm=x.get('gameConfirmation',''),retries=0)
        if decision and not decision.get('silent',False):
            row['status']='承諾' if decision['agree'] else '辞退'
            for field,src in [('request','firstGenerated'),('reply','replyGenerated')]:
                original=decision.get(src,False)
                row['lines'].append((original,decision[field]))
                if original:
                    assert any(conforms(c) and json.loads(c['raw']).get('line')==decision[field] for c in calls)
            row['retries']=max(0,sum('line' in c['schema']['properties'] for c in calls)-2)
        else:row['status']='発言なし' if decision else '未適用'
        row['result']=x.get('result','').replace(' replay true','').replace('\n','　')
        checks.append(row)
    return checks

root=Path(sys.argv[1])
data={f.parent.name:report(f.parent) for f in sorted(root.glob('*/dialogue.json'))}
assert len(data)>0
base=next(iter(data.values()))
assert all([r['case'] for r in group]==[r['case'] for r in base] for group in data.values())
print('# 住民の相談を比べる\n')
print('前半6件は同じ出会いからの条件比較、後半4件は仮定した初対面・前回の散歩・給水へのお礼・通勤です。各行はゲームで使われた発言です。括弧内にゲームの補完を明示し、承諾後の実際の中止も区別します。原文と入力は各フォルダの dialogue.json にあります。\n')
print('|モデル|形式適合 / 生成|再生一致 / 試験|全文 / 2人の発言|再試行|相談秒の中央値|')
print('|---|---:|---:|---:|---:|---:|')
for name,rows in data.items():
    def total(key):return sum(x[key] for x in rows)
    lines=[flag for row in rows for flag,line in row['lines']]
    print(f"|{name}|{total('ok')} / {total('count')}|{total('replayed')} / {len(rows)}|{sum(lines)} / {len(lines)}|{total('retries')}|{stats.median(row['seconds'] for row in rows):.2f}|")
for i,record in enumerate(base):
    case=record['case'].split()
    print('\n##',i+1,case[3],('普請中' if case[4]=='true' else '休憩中') if i<6 else '')
    for name,rows in data.items():
        row=rows[i]
        print('\n*',name,row['status'],f"（{row['seconds']:.2f}秒）")
        for j,(raw,line) in enumerate(row['lines']):
            print('  *',('誘い・依頼','返事')[j]+('' if raw else '（ゲーム補完）'),'「'+line+'」')
        if row['confirm']:print('  * 確認（ゲーム補完）','「'+row['confirm']+'」')
        print('  *',row['result'] or '行動なし')
