import simd
import Foundation

// Both partners derive their timing from the saved event, never wall time.
// One turn takes 24 ticks. Give the listener a beat to react at the boundary.
struct ConversationPose:Codable {
    var jaw:Float=0, brow:Float=0, pitch:Float=0, yaw:Float=0
    var gaze=P.zero,gesture:Float=0
    var warmth:Float=0, concern:Float=0, round:Float=0, wide:Float=0
    var engaged=false,looking=false
    init() {}
    init(_ w:World,_ a:Person,_ sub:Float,_ glance:Glance?=nil) {
        if let g=glance,let id=g.other(a),let partner=w.people.first(where:{$0.identity==id}) {
            let t=Float(w.tick-g.start)+sub-(id==g.one ? 2:0)
            let ease=smooth(0,4,t)*(1-smooth(11,19,t))
            let d=partner.p-a.p
            let turn=atan2(d.x,d.y)-a.heading
            yaw=min(0.85,max(-0.85,atan2(sin(turn),cos(turn))))*ease
            gaze.x=yaw*0.002
            pitch=0.035*ease
            looking=ease>0
            return
        }
        guard let j=w.council,j.phase==0 || j.phase==10,let id=a.identity,
              id==j.meeting.receiver || id==j.meeting.helper else {return}
        let last=j.confirming(w.tick)
        let reply=w.tick-j.at>=24 && !last
        let speaker=reply ? j.meeting.helper:j.meeting.receiver
        let other=id==j.meeting.receiver ? j.meeting.helper:j.meeting.receiver
        guard let b=w.people.first(where:{$0.identity==other}) else {return}
        let delta=b.p-a.p
        let d=max(0.4,length(delta))
        let dy=w.footing(b.p).y-w.footing(a.p).y+1.63*((w.resident(b)?.stature(w.tick) ?? 1)-(w.resident(a)?.stature(w.tick) ?? 1))
        let age=Float(w.tick-j.at-(last ? 48:reply ? 24:0))+sub
        let nature=w.resident(a)?.personality ?? V(repeating:0.5)
        let t=age*0.1
        engaged=true
        yaw=atan2(sin(atan2(delta.x,delta.y)-a.heading),cos(atan2(delta.x,delta.y)-a.heading))*0.75
        pitch=atan2(dy,d)*0.75
        gaze.y=min(0.002,max(-0.002,dy/d*0.003))
        let words=last ? (j.finalLine ?? ""):reply ? j.answer.reply:j.answer.request
        let punctuation=words.firstIndex(where:{"、。…".contains($0)})
        let pause=punctuation.map{Float(words.distance(from:words.startIndex,to:$0))/Float(max(1,words.count))*1.95+0.14} ?? -1
        let ease=smooth(0.09,0.42,t)*(1-smooth(1.74,2.17,t))
        func beat(_ at:Float,_ width:Float)->Float {
            let u=abs(t-at)/width
            return u<1 ? 0.5+0.5*cos(u*Float.pi):0
        }
        let decline=(last || (reply && j.finalLine==nil)) && !j.answer.agree
        let response=beat(1.83,0.5)+0.45*beat(0.48,0.43)
        warmth=0.11+(decline ? 0:response*(reply ? 0.46:0.26))
        concern=decline ? 0.74*ease:0
        if speaker==id {
            // Text timing only. Round and spread the lips for nearby kana.
            let glyphs=Array(words)
            let cursor=min(Float(max(0,glyphs.count-1)),max(0,(t-0.1)/2)*Float(glyphs.count))
            for i in glyphs.indices {
                let amount=max(0,1-abs(cursor-Float(i)))
                if "おこそとのほもよろをうくすつぬふむゆるごぞどぶぷ".contains(glyphs[i]) {round+=amount*0.92}
                if "いきしちにひみりえけせてねへめれぎじびでげ".contains(glyphs[i]) {wide+=amount*0.87}
            }
            let syllable=(0.28+0.72*abs(sin(t*13.7+0.85*sin(t*7.4))))
            jaw=syllable*smooth(0.08,0.24,t)*(1-smooth(1.89,2.15,t))*(1-0.9*beat(pause,0.135))
            let away=(1-smooth(0.39,1.52,t))*ease*(0.28+0.72*nature.z)
            let sign:Float=id%3==0 ? -1:1
            yaw+=sign*away*0.16
            gaze.x=sign*away*0.0027
            pitch+=0.036*beat(1.94,0.32)-0.05*away
            brow=0.004*(beat(0.4,0.29)+beat(1.86,0.26))
            gesture=ease*(0.62+0.38*nature.y)*(1-0.3*beat(pause,0.18))
        } else {
            let late=1.94+0.16*nature.z
            let nod=beat(late,0.225)+(nature.y>0.65 ? 0.58*beat(late+0.31,0.153):0)
            pitch-=nod*0.145+0.045*beat(pause+0.17,0.17)
            brow=0.0028*beat(late-0.25,0.34)
            gaze.y+=nod*0.0012
        }
    }
}
