"""Build study from copies in .build/lab. Leave the regular targets unchanged."""
from pathlib import Path
import shutil
lab=Path.cwd()
assert lab.name=='lab' and lab.parent.name=='.build'
src=lab.parent.parent
dest=lab/'trial'
dest.mkdir(exist_ok=True)
for d in ['Sources','Bridge','Assets']:shutil.copytree(src/d,dest/d,dirs_exist_ok=True)
for p in ['project.yml','build.sh']:shutil.copy2(src/p,dest/p)
shutil.copy2(lab/'Lab.swift',dest/'Sources')
p=dest/'Sources/LocalTalk.swift'
s=p.read_text()
s=s[:s.index('            let full=')]+'''            Lab.request(self.session,handle,m.text+"\\n"+prompt,schema,decision){ line in
                if let line {done(line)} else {end(nil)}
            }
'''+s[s.index('        }\n        // A second wording'):]
p.write_text(s)
p=dest/'Sources/ChoiceStudy.swift'
s=p.read_text().replace('for need in ["散歩","水","食事"] {','for need in ["散歩","水","食事","初対面","再会","恩返し","遅番"] {').replace('for busy in [false,true] {','''for busy in [false,true] {
            let walk = !["水","食事"].contains(need)
            if busy && !["散歩","水","食事"].contains(need){continue}''').replace('if need != "散歩"','if need=="遅番" {a.world.people[x].intent="通勤"}\n            if !walk').replace('guard let m=need=="散歩"','guard var m=walk')
s=s.replace('            print("controlled"', '''            // Held-out histories are counterfactual descriptions, not observations.
            let memory=["初対面":"初対面。これまでに会ったことはない","再会":"以前も散歩した（17時の約束）","恩返し":"相手が招待者に水の差し入れをした"]
            if let prior=memory[need] {
                var text=m.text.replacingOccurrences(of:"最近の約束なし",with:prior)
                if need=="初対面" {text=text.replacingOccurrences(of:"近所の知人",with:"近所の二人")}
                precondition(text.contains(prior))
                m=Meeting(started:m.started,helper:m.helper,receiver:m.receiver,site:m.site,text:text,rendezvous:m.rendezvous,slots:m.slots,firstStyle:m.firstStyle,secondStyle:m.secondStyle)
            }
            print("controlled"''').replace('            if response.silent','''            print("accepted",String(data:try JSONEncoder().encode(response),encoding:.utf8)!)
            if response.silent''')
p.write_text(s)
