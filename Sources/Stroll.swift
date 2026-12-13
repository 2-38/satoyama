import Foundation
import simd

extension World {
    func invitation()->Meeting? {
        guard era>=1,food>24,water>24,hour>=9,hour<15.4,!activeHazard,!rain,council?.complete != false else {return nil}
        let appointment=tick-tick%2400+900
        if memory?.contains(where:{$0.meeting.rendezvous==appointment})==true {return nil}
        let local=people.filter{available($0) && max($0.thirst,$0.hunger)<0.79}
        var best:Meeting?,rank:Float = -1
        for a in local {
            for b in local where a.identity != b.identity && a.p.x*b.p.x>0 && distance(a.p,b.p)<3.9 {
                guard let x=resident(a),let y=resident(b) else {continue}
                let last=memory?.last{Set([$0.meeting.helper,$0.meeting.receiver])==Set([x.id,y.id]) && ($0.phase==4 || $0.phase==14)}
                let relatives=x.partner==y.id || x.parents.contains(y.id) || y.parents.contains(x.id)
                let score:Float=(last==nil ? 0:last?.meeting.helper==x.id ? 4:2)+(relatives ? 1:0)+y.personality.y
                if rank>=score {continue}
                let old=last.map{$0.phase==14 ? "以前も散歩した":($0.meeting.helper==x.id ? "相手が招待者に":"招待者が相手に")+$0.meeting.item+"の差し入れをした"} ?? "最近の約束なし"
                let prior=["荷運び","普請","通勤","畑仕事"].contains(a.intent)
                let text="""
                \(eras[era])の晴れた日。\(relatives ? "家族":"近所の知人")。\(old)。
                招待者 社交性\(Int(100*y.personality.y))。夕方は自由時間。
                返事をする人 社交性\(Int(100*x.personality.y)) 慎重さ\(Int(100*x.personality.z))。
                返事をする人の予定は\(prior ? "先約あり、作業が夕方まで続きそう":"夕方は空いている")。
                """
                best=Meeting(started:tick,helper:x.id,receiver:y.id,site:P(b.p.x>0 ? 4.06:-4.06,1.28),text:text,rendezvous:appointment,firstStyle:y.voice,secondStyle:x.voice)
                rank=score
            }
        }
        return best
    }

    mutating func stroll(_ job:inout Agreement,_ target:Int) {
        let m=job.meeting
        guard !activeHazard,(!rain || tick<target-74),tick<target+720,let i=people.firstIndex(where:{$0.identity==m.helper}),
              let j=people.firstIndex(where:{$0.identity==m.receiver}),people[i].flee<tick,people[j].flee<tick,
              people[i].trip==nil,people[j].trip==nil else {
            job.phase=6;job.at=tick;job.receipt="天候・避難・不在・期限で中止"
            return
        }
        let a=people[i].p,b=people[j].p
        if job.phase==10 {
            if tick-job.at>=48 {
                job.phase=job.answer.agree ? 11:15;job.at=tick
                people[i].next=tick;people[j].next=tick
                job.receipt=job.answer.agree ? "17時　橋のたもと":""
            } else {
                people[i].intent=tick-job.at<24 ? "聞く":"返事"
                people[j].intent=tick-job.at<24 ? "頼む":"聞く"
                people[i].goal=a;people[j].goal=b
                people[i].heading=atan2(b.x-a.x,b.y-a.y);people[j].heading=people[i].heading + .pi
                people[i].next=tick+2;people[j].next=tick+2
            }
            return
        }
        if job.phase==11 && tick<target-74 {return}
        if job.phase==11 {job.phase=12;job.at=tick}
        let p=m.site
        let side:Float=p.x>0 ? 1:-1
        if job.phase==12 && tick>=target && distance(a,p)<1.95 && distance(b,p)<1.95 && distance(a,b)<2.1 {
            job.phase=13;job.at=tick
            job.receipt="再会　川沿いを二人で散歩"
        }
        if job.phase==13 && tick-job.at>=88 && distance(a,b)<2.6 && min(a.y,b.y)>4.7 {
            job.phase=14;job.at=tick
            for id in [m.helper,m.receiver] {
                if let y=lineage?.members[id].change.y {lineage?.members[id].change.y=min(0.24,y+0.024)}
            }
            let key=String(min(m.helper,m.receiver))+"-"+String(max(m.helper,m.receiver))
            var links=bonds ?? [:]
            links[key,default:0]+=1;bonds=links
            job.receipt="再会　二人の散歩 "+String(links[key]!)+" 回"

            people[i].next=tick;people[j].next=tick
            return
        }
        let z:Float=job.phase==13 ? min(8.43,p.y+Float(tick-job.at)*0.077):p.y
        for k in [i,j] {
            people[k].next=tick+2
            people[k].goal=P(side*(Walkway.bankX+(k==i ? 0.052:-0.05)),z+(k==i ? 0.43:-0.43))
            people[k].intent=job.phase==13 ? "二人で散歩":"待ち合わせ"
        }
    }
}
