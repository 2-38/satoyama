import Foundation
import simd

struct Answer:Codable {
    var ask:Bool,agree:Bool,request:String,reply:String
    var valid:Bool {
        if ask && (!request.contains("水") || (!request.contains("くれる") && !request.contains("もらえる")) || request.contains("行ってくる")) {return false}
        if reply.contains("くれる") || reply.contains("もらえる") {return false}
        if agree && (!ask || !reply.contains("水") || !reply.contains("くる") || reply.contains("くれる") || reply.contains("無理")) {return false}
        return [request,reply].allSatisfy { line in
            (3...48).contains(line.count) && !line.contains(where:{$0.isNewline || $0.isASCII && !$0.isNumber && !$0.isWhitespace}) &&
            line.range(of:"[ぁ-んァ-ン一-龯]",options:.regularExpression) != nil
        }
    }
}
struct Meeting:Codable {
    let started,helper,receiver:Int
    let site:P
    let text:String
}
struct Agreement:Codable {
    let meeting:Meeting,answer:Answer
    var phase=0,amount:Float=0
    var at=0,receipt=""
    var complete:Bool {phase>=4}
    var description:String {
        ["相談","水場へ","運搬中","手渡し","受け渡し完了","見送り","中止"][phase]
    }
}
extension World {
    func available(_ a:Person)->Bool {
        guard let m=resident(a),m.alive,m.age(tick)>=18,a.trip==nil,a.crossing==nil,a.flee<tick else {return false}
        return abs(a.p.x)>3.8 && abs(a.p.x)<13 && abs(a.p.y)<1.58
    }
    func meeting()->Meeting? {
        guard era>=1,water>=2,!activeHazard,council?.complete != false,hour>5,hour<20 else {return nil}
        let group=people.filter(available)
        for b in group.sorted(by:{$0.thirst>$1.thirst}) where b.thirst>0.26 {
            guard let a=group.filter({$0.identity != b.identity && $0.p.x*b.p.x>0 && distance($0.p,b.p)<3.8 && $0.thirst<0.86}).min(by:{distance($0.p,b.p)<distance($1.p,b.p)}),
                let x=resident(a),let y=resident(b) else {continue}
            func profile(_ m:Resident)->String {
                let v=m.personality
                return "\(m.name) \(m.age(tick))歳 好奇心\(Int(v.x*100)) 社交性\(Int(v.y*100)) 慎重さ\(Int(v.z*100))"
            }
            var prior="なし"
            if let old=council,[old.meeting.helper,old.meeting.receiver].contains(where:{$0==x.id || $0==y.id}) {
                prior=old.answer.reply+" "+old.description+" "+old.receipt
            }
            let relation=x.partner==y.id ? "夫婦":x.parents.contains(y.id) || y.parents.contains(x.id) ? "親子":x.household==y.household ? "同居":"近所"
            let recent=hazards.last.map{tick-$0.tick<1200} ?? false
            let context="""
            \(eras[era])。\(relation)の二人が道端で話す。水場まで\(Int(abs(a.p.x)-3)+1)メートル。
            先に話す人は\(profile(y)) 渇き\(Int(b.thirst*100))％。相手は\(profile(x)) 渇き\(Int(a.thirst*100))％。
            二人の知る備蓄は水\(Int(water))、食料\(Int(food))。最近の災害\(recent ? "あり":"なし")。前の約束と結果は\(prior)。
            """
            return Meeting(started:tick,helper:x.id,receiver:y.id,site:P(a.p.x>0 ? 4.08:-4.08,b.p.y<0 ? -1.28:1.28),text:context)
        }
        return nil
    }
    func permits(_ m:Meeting)->Bool {
        guard era>=1,!activeHazard,water>=2,tick>=m.started,tick-m.started<=160,(council?.meeting.started ?? -1)<m.started,council?.complete != false,
            let a=people.first(where:{$0.identity==m.helper}),let b=people.first(where:{$0.identity==m.receiver}),a.identity != b.identity,available(a),available(b) else {return false}
        return b.thirst>0.18 && distance(a.p,b.p)<5 && a.p.x*m.site.x>0 && b.p.x*m.site.x>0
    }
    mutating func assignmentStep(){
        guard var job=council,!job.complete else {return}
        let m=job.meeting
        guard !activeHazard,tick-m.started<480,
              let i=people.firstIndex(where:{$0.identity==m.helper}),
              let j=people.firstIndex(where:{$0.identity==m.receiver}),
              people[i].flee<tick,people[j].flee<tick,people[i].trip==nil,people[j].trip==nil else {
            water+=job.amount;job.amount=0;job.phase=6;job.at=tick;job.receipt="避難・不在・期限で中止、未使用分返却";council=job;return
        }
        let a=people[i].p,b=people[j].p
        if job.phase==0 && tick-job.at>=48 {job.phase=1;job.at=tick}
        if job.phase==1 && distance(a,m.site)<0.54 {
            if water<1 {
                job.phase=6;job.receipt="水場の在庫なし"
            } else {
                let before=water;water-=1;job.amount=1;job.phase=2
                job.receipt=String(format:"水場 %.1f → %.1f　携行 1",before,water)
            }
            job.at=tick
        } else if job.phase==2 && distance(a,b)<1.1 {
            job.phase=3;job.at=tick
        } else if job.phase==3 && tick-job.at>=21 {
            if distance(a,b)>1.36 { job.phase=2 }
            else {
                let before=people[j].thirst
                people[j].thirst=max(0,before-0.75*job.amount)
                job.amount=0;job.phase=4;job.at=tick
                job.receipt+="\n携行 0　渇き \(Int(before*100)) → \(Int(people[j].thirst*100))％"
                people[i].experience=sat(people[i].experience+0.07)
            }
        }
        if !job.complete {
            people[i].intent=job.phase==0 ? (tick-job.at<24 ? "聞く":"返事"):job.phase==1 ? "水汲み":job.phase==2 ? "水を運ぶ":"水を渡す"
            people[j].intent=job.phase==0 ? (tick-job.at<24 ? "頼む":"聞く"):job.phase==3 ? "受け取る":"水を待つ"
            people[i].goal=job.phase==1 ? m.site:job.phase==2 ? b:a
            people[j].goal=b
            for k in [i,j] {
                people[k].next=tick+2
                if job.phase==0 || job.phase==3 || k==j {
                    let d=k==j ? a-b:b-a
                    people[k].heading=atan2(d.x,d.y)
                }
            }
        }
        council=job
    }
}
extension Archive {
    mutating func resolve(_ m:Meeting,_ a:Answer)->Bool {
        guard a.valid,world.permits(m) else {return false}
        let accepted=a.ask && a.agree
        let job=Agreement(meeting:m,answer:a,phase:accepted ? 0:5,at:world.tick)
        let event=Event(tick:world.tick,kind:10,p:m.site,agreement:job)
        commands.append(event);world.act(event)
        record(8,accepted ? "水を届ける約束をしました":"相談して今回は見送りました")
        return true
    }
}
