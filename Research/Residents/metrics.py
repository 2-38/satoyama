"""Aggregate the three GPU windows independently of language quality."""
import json,statistics as st,sys
from pathlib import Path

print('|名前|相談秒の中央値|発言ありの中央値|無発言|補完行|先約による強制辞退|成立|完了|RSS MiB|推論前 / 中 / 後 fps|同 フレーム p99 ms|同 GPU p99 ms|')
print('|---|---:|---:|---:|---:|---:|---:|---:|---:|---|---|---|')
for source in sorted(Path(sys.argv[1]).glob('*/dialogue.json')):
    path=source.parent
    rows=json.load(source.open())
    answers=[r for r in rows if 'answer' in r]
    spoken=[r for r in answers if r['answer']['ask']]
    forced=sum(1 for r in rows if r.get('modelAgreedBeforeSchedule') and r['case'].endswith('true'))
    total=sum(1 for r in spoken if r['answer']['agree'])
    success=sum(1 for r in spoken if r.get('result','').startswith(('散歩を終えました','受け渡し完了')))
    fallback=sum(2-r['answer']['fullLines'] for r in spoken)
    rss=max(int(s.split()[1]) for s in (path/'rss.tsv').read_text().splitlines())//1024
    lines=(path/'frames.log').read_text().splitlines()
    metrics=[]
    for index in (4,7,9):
        parts=[]
        for mode in ('off','infer','after'):
            sample=[line.split() for line in lines if line.startswith('trial-') and '-'+mode+' ' in line]
            assert len(sample)==3 and all(s[1]=='completed' for s in sample)
            parts.append('%.2f'%st.median(float(s[index].split('/')[-1]) for s in sample))
        metrics.append(' / '.join(parts))
    def median(items):return ('%.2f'%st.median(r['seconds'] for r in items)) if items else '—'
    print('|'+ '|'.join(map(str,[path.name,median(answers),median(spoken),len(answers)-len(spoken),fallback,forced,total,success,rss]+metrics))+'|')
