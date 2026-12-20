import simd
import Foundation

// Alternating steps keep a planted shoe fixed in world space while the
// hips pivot. On returning, play the same steps in the opposite order.
struct Pivot:Codable,Equatable {
    let yaw:Float
    let left,right:P      // each shoe's angle from the hips and lift in metres
    init(_ angle:Float,_ phase:Float) {
        let arc=angle*0.78
        let amount=smooth(0.12,0.98,abs(angle))
        func shoe(_ side:Float)->P {
            let off:Float=side*angle>=0 ? 0:1
            var travel:Float=0,rise:Float=0
            for i in 0..<3 {
                let u=sat(phase-off-2*Float(i))
                travel+=smooth(0,1,u)
                rise+=4*u*(1-u)
            }
            return P(arc*(travel/3),0.038*amount*rise)
        }
        let a=shoe(-1),b=shoe(1)
        let center=(a.x+b.x)*0.5
        yaw=center
        left=P(a.x-center,a.y)
        right=P(b.x-center,b.y)
    }
}

// The same deterministic samples drive close and distant faces, including
// a compacted saver lineage. Never advance the village's random generator.
struct FaceRhythm {
    let key:UInt32
    init(_ id:Int,_ event:Int=0) {
        key=UInt32(truncatingIfNeeded:id) &* 0x9e3779b1 &+ UInt32(truncatingIfNeeded:event) &* 0x85ebca6b
    }
    func value(_ i:Int)->Float {
        var k=key &+ UInt32(truncatingIfNeeded:i)
        k=(k ^ (k>>16)) &* 0x7feb352d
        k=(k ^ (k>>15)) &* 0x846ca68b
        return Float(k ^ (k>>16))/Float(UInt32.max)
    }
    // An expression can ease, then return. Timing and strength vary
    // between residents and between successive intervals. Each pulse
    // goes to zero at both ends, with no discontinuity at the seam.
    func pulse(_ t:Float,_ lane:Int)->Float {
        let span=3.2+1.3*value(-32-lane)
        let time=t+span*value(-39-lane)
        let index=Int(floor(time/span))
        let k=index*13+1091+lane*4
        let peak=0.89+(span-2.12)*value(k)
        let u=time-Float(index)*span-peak
        let rise=0.39+0.45*value(k+1),fall=0.53+0.63*value(k+2)
        return smooth(-rise,0,u)*smooth(fall,0,u)*value(k+3)
    }
    // Keep the spontaneous blink schedule. A nearby blink may move
    // towards a listener's response. Never insert an extra closure,
    // split a double blink, or retime a blink across a turn boundary.
    func phase(_ t:Float)->(bin:Int,time:Float,double:Bool) {
        let period:Float=3.71+1.84*value(-9)
        let block=t/period,bin=Int(floor(block))
        let start=0.41+value(bin*5+2)*(period-1.18)
        return (bin,(block-Float(bin))*period-start,value(bin*5+1)<0.132)
    }
    func adjustment(_ start:Float,_ cue:Float,_ now:Float)->Float? {
        let at=phase(start+cue)
        let original=cue-at.time
        guard !at.double,at.bin==phase(start+now).bin,abs(at.time)<0.43,(0.36...1.94).contains(original) else {return nil}
        return 0.74*at.time*(1-smooth(0.22,0.43,abs(at.time)))
    }
}

// A written line is the only available timing signal. Estimate mouth
// targets for known kana and blend neighbours over a short window. The
// fallback for kanji and numbers describes movement, never a reading.
struct SpeechPhrase {
    private struct Unit {
        var shape:V,duration:Float
        let closure:Float,pause:Bool
    }
    private let units:[Unit]
    let onset,end,scale:Float
    let pause:Float?
    private static let kana:[Character:V] = {
        // Jaw drive, rounding and spread. The I and O channels already
        // shorten the jaw's excursion. Check the *combined* opening.
        let rows:[(String,V)]=[
            ("あかがさざただなはばぱまやらわぁゃアカガサザタダナハバパマヤラワァャ",V(0.91,0,0.04)),
            ("えけげせぜてでねへべぺめれぇエケゲセゼテデネヘベペメレェ",V(0.78,0,0.43)),
            ("おこごそぞとどのほぼぽもよろをぉょオコゴソゾトドノホボポモヨロヲォョ",V(0.68,0.74,0)),
            ("いきぎしじちぢにひびぴみりぃイキギシジチヂニヒビピミリィ",V(0.61,0,0.82)),
            ("うくぐすずつづぬふぶぷむゆるぅゅウクグスズツヅヌフブプムユルゥュ",V(0.36,0.62,0)),
            ("んっンッ",V(0.21,0.03,0.05))]
        return Dictionary(uniqueKeysWithValues:rows.flatMap{row in row.0.map{($0,row.1)}})
    }()
    init(_ text:String,_ rhythm:FaceRhythm) {
        var line=[Unit](),total:Float=0
        var boundary:Float?
        let stops="、。…！？!?,."
        for (i,c) in text.prefix(48).enumerated() {
            let gap=stops.contains(c) || c.isWhitespace
            if gap && (line.isEmpty || line.last?.pause==true) {continue}
            let v=Self.kana[c]
            // A contracted sound (きょ) takes one interval. A long
            // vowel mark extends the previous target, with no attack.
            if let last=line.last,!last.pause {
                let j=line.count-1
                if c=="ー" {line[j].duration+=0.83;total+=0.83;continue}
                if let v,"ゃゅょャュョ".contains(c),last.shape.z>0.7 {
                    line[j].shape=0.17*last.shape+0.83*v
                    continue
                }
            }
            let labial="まみむめもばびぶべぼぱぴぷぺぽマミムメモバビブベボパピプペポ".contains(c)
            let coronal="たちつてとだぢづでどなにぬねのタチツテトダヂヅデドナニヌネノ".contains(c)
            let closure:Float=labial ? 1:coronal ? 0.28:0
            let shape=v ?? V(0.48+0.34*rhythm.value(80+i),0.16,0.12)
            let span:Float=gap ? 1.37:v==nil ? 1.23:0.88+0.23*rhythm.value(160+i)
            line.append(Unit(shape:shape,duration:span,closure:closure,pause:gap))
            total+=span
        }
        if line.last?.pause==true {total-=line.removeLast().duration}
        units=line
        onset=0.10+0.084*rhythm.value(12)
        let duration=min(1.91+0.087*rhythm.value(13),0.61+0.113*total)
        end=onset+duration
        scale=duration/max(1,total)
        var position=onset
        for u in line {
            let width=u.duration*scale
            if u.pause && boundary==nil {boundary=position+width*0.5}
            position+=width
        }
        pause=boundary
    }

    func shape(_ t:Float)->V {
        guard t>onset,t<end else {return .zero}
        var start=onset,total:Float=0,peak:Float=0,closed:Float=0,sum=V.zero
        for u in units {
            let width=scale*u.duration,center=start+0.5*width
            if u.pause {
                closed=max(closed,1-smooth(0.16*width,0.072+width*0.49,abs(t-center)))
            } else {
                let weight=1-smooth(0,max(0.117,1.13*width),abs(t-center))
                total+=weight;peak=max(peak,weight)
                sum+=weight*u.shape
                if u.closure>0 {
                    // A brief bilabial seal or a smaller reduction of
                    // jaw travel at a coronal onset. Under compression
                    // relax the gesture instead of snapping shut.
                    let seal=1-smooth(0.018,0.088,abs(t-start))
                    closed=max(closed,u.closure*seal*smooth(0.04,0.105,width))
                }
            }
            start+=width
        }
        let activity=smooth(onset,onset+0.11,t)*smooth(end,end-0.14,t)
        let v=sum/max(0.12,total)
        return V(v.x*(0.57+0.43*peak)*activity*(1-closed),v.y*activity,v.z*activity)
    }
}

// Both partners derive their timing from the saved event, never wall time.
// One turn takes 24 ticks. Give the listener a beat to react at the boundary.
struct ConversationPose:Codable,Equatable {
    var jaw:Float=0, brow:Float=0, pitch:Float=0, yaw:Float=0
    var gaze=P.zero,gesture:Float=0
    var warmth:Float=0, concern:Float=0, round:Float=0, wide:Float=0
    var engaged=false,looking=false
    var pivot:Pivot?
    var targetDistance:Float?
    var blinkShift:Float?

    // Rendering only. Gaze can continue past a comfortable neck
    // angle. Share a long glance between the eyes and head without
    // altering timing, the foot pivot or the recorded target.
    var coordinated:Self {
        var shared=self
        func ease(_ x:Float,_ free:Float,_ reach:Float)->Float {
            let a=abs(x)
            if a<=free {return x}
            let u=(a-free)/(reach-free)
            return copysign(free+(reach-free)*u/sqrt(1+u*u),x)
        }
        if engaged || looking {
            shared.yaw=ease(yaw,0.845,1.013)
            shared.pitch=ease(pitch,0.14,pitch<0 ? 0.327:0.38)
            if shared.yaw != yaw {
                let aim=0.014*sin(yaw-shared.yaw)
                shared.gaze.x=ease(gaze.x+aim,0.00293,0.0044)
            }
            if shared.pitch != pitch {
                let aim=0.014*sin(pitch-shared.pitch)
                shared.gaze.y=ease(gaze.y+aim,0.00249,aim<0 ? 0.00435:0.00348)
            }
        }
        return shared
    }

    // Only the visual trace of an earlier feeling is shared. Keep
    // variation in its intensity independent of the active exchange.
    func performed(_ t:Float,_ id:Int)->Self {
        var f=coordinated
        guard !engaged,!looking,warmth>0 || concern>0 else {return f}
        let habit=FaceRhythm(id)
        // A brow that is still active can interrupt a downcast look.
        // Follow that movement with a small change in head inclination.
        // Use continuous cues from the existing pose, never a mood label.
        let balance=sat(concern/max(0.0001,warmth+concern))
        let positive=warmth>0 ? habit.pulse(t+0.17,1):0
        let negative=concern>0 ? habit.pulse(t+0.17,2):0
        if warmth>0 {f.warmth*=0.99+0.17*habit.value(-58)+0.71*habit.pulse(t-0.05,1)}
        if concern>0 {f.concern*=0.86+0.24*habit.pulse(t-0.05,2)}
        f.brow*=0.87+0.52*(positive+(negative-positive)*balance)
        let alert=smooth(0.00032,0.00104,f.brow)
        let free=0.73+0.27*habit.value(-57)
        f.pitch=free*(0.23*alert*f.warmth-(0.137-0.117*alert)*f.concern)
        f.gaze.y = -0.014*sin(max(0,f.pitch))*0.72-(0.00251-0.00215*alert)*f.concern
        return f
    }

    init() {}
    init(_ w:World,_ a:Person,_ sub:Float,_ glance:Glance?=nil) {
        if let start=a.nearSince,let peer=a.visitID,let id=a.identity,
           let b=w.people.first(where:{$0.identity==peer}),b.nearSince==start,
           b.visitID==id,a.intent=="交流",b.intent=="交流",w.contactSamples>1,
           a.pace<0.12,b.pace<0.12,a.flee<=w.tick,b.flee<=w.tick,
           !w.hasObligation(id),!w.hasObligation(peer) {
            passingTalk(w,a,b,id,peer,start,sub)
            return
        }
        if let g=glance,let id=g.other(a),let partner=w.people.first(where:{$0.identity==id}) {
            let t=Float(w.tick-g.start)+sub-(id==g.one ? 2:0)
            let ease=smooth(0,4,t)*(1-smooth(11,19,t))
            let d=partner.p-a.p
            targetDistance=length(d)
            let turn=atan2(d.x,d.y)-a.heading
            yaw=min(0.85,max(-0.85,atan2(sin(turn),cos(turn))))*ease
            gaze.x=yaw*0.002
            pitch=0.035*ease
            looking=ease>0
            return
        }
        if let j=w.council,j.phase==12,let g=j.greeting,let id=a.identity,
           id==j.meeting.helper || id==j.meeting.receiver {
            let first=id==j.meeting.helper
            let angle=first ? g.helper:g.receiver
            let time=Float(w.tick-g.began)+sub-1
            let t=time-(first ? 0:1.5),remaining=Float(g.until-g.began)-time
            let ease=g.interrupted.map{1-smooth(0,4,time-Float($0-g.began))} ?? 1
            guard t>0,remaining>0,ease>0 else {return}
            // The eyes lead the turn. Keep the neck within a normal range
            // while the feet catch up, then nod in reply a moment later.
            let steps=Pivot(angle*ease,6*sat(min(t,remaining)/14))
            let face=angle*ease*smooth(0,10,t)*smooth(0,14,remaining)
            let rest=smooth(10,14,t)*smooth(8,14,remaining)*ease
            let at:Float=first ? 17:20
            let nod=1-smooth(0,3.1,abs(t-at))
            engaged=true
            pivot=steps
            yaw=min(0.82,max(-0.82,face-steps.yaw))
            gaze.x=min(0.002,max(-0.002,(face-steps.yaw)*0.0024))
            warmth=0.12+0.31*rest
            brow=0.0022*nod*rest
            let other=first ? j.meeting.receiver:j.meeting.helper
            if let partner=w.people.first(where:{$0.identity==other}) {
                let dy=w.footing(partner.p).y-w.footing(a.p).y
                    + 1.63*((w.resident(partner)?.stature(w.familyTime) ?? 1)-(w.resident(a)?.stature(w.familyTime) ?? 1))
                let d=distance(partner.p,a.p)
                targetDistance=sqrt(d*d+dy*dy)
                let direction=atan2(dy,max(0.45,d))
                pitch=rest*(min(0.38,max(-0.38,0.82*direction))-0.195*nod)
                gaze.y=rest*min(0.002,max(-0.002,0.004*direction))
            }
            gesture=(first ? 0.20:0.095)*nod*rest
            return
        }
        guard let j=w.council,j.phase==0 || j.phase==10,let id=a.identity,
              id==j.meeting.receiver || id==j.meeting.helper else {
            // The resting face carries a trace of the last feeling. Leave
            // conversational lip sync, eye contact and working hands alone.
            guard let l=w.resident(a)?.life,l.strength>0,l.mood != .calm,a.flee<=w.tick,
                  a.atCup==nil,!w.busyWalking(a) else {return}
            // Give each appraisal its own onset. A change in which one
            // is stronger must not reset the older one or snap the brow.
            func trace(_ mood:LifeMood,_ strength:Int,_ tick:Int)->F {
                let weight=Float(strength)*0.01*smooth(0,9,Float(w.tick-tick)+sub)
                let pose:F
                switch mood {
                case .joy:pose=F(0.30,0,0.0006,1)
                case .pride:pose=F(0.21,0,0.00091,1)
                case .worry:pose=F(0,0.70,0.00128,1)
                case .sadness:pose=F(0,0.84,0.00048,1)
                case .lonely:pose=F(0,0.53,0,1)
                case .calm:return .zero
                }
                return pose*weight
            }
            var expression=trace(l.mood,l.strength,l.feelingTick)
            if let other=l.otherFeeling {expression+=trace(other.mood,other.strength,other.tick)}
            let face=expression/max(1,expression.w)
            warmth=face.x;concern=face.y;brow=face.z
            return
        }
        let last=j.confirming(w.tick)
        let reply=w.tick-j.at>=24 && !last
        let speaker=reply ? j.meeting.helper:j.meeting.receiver
        let other=id==j.meeting.receiver ? j.meeting.helper:j.meeting.receiver
        guard let b=w.people.first(where:{$0.identity==other}) else {return}
        let delta=b.p-a.p
        let selfHeight=w.resident(a)?.stature(w.familyTime) ?? 1
        let otherHeight=w.resident(b)?.stature(w.familyTime) ?? 1
        let dy=w.footing(b.p).y-w.footing(a.p).y+1.633*(otherHeight-selfHeight)
        // Both eye planes are in front of the feet when facing each other.
        let d=max(0.44,length(delta)-0.101*(selfHeight+otherHeight))
        targetDistance=sqrt(d*d+dy*dy)
        let at=j.at+(last ? 48:reply ? 24:0)
        let t=(Float(w.tick-at)+sub)*0.1
        let nature=w.resident(a)?.personality ?? V(repeating:0.5)
        let words=last ? (j.finalLine ?? ""):reply ? j.answer.reply:j.answer.request
        let phrase=SpeechPhrase(words,FaceRhythm(speaker,at))
        let rhythm=FaceRhythm(id,at),habit=FaceRhythm(id)
        let speaking=speaker==id
        let decline=(last || (reply && j.finalLine==nil)) && !j.answer.agree
        func beat(_ peak:Float,_ rise:Float,_ fall:Float)->Float {
            smooth(peak-rise,peak,t)*smooth(peak+fall,peak,t)
        }
        let end=phrase.end
        let inside=phrase.pause.map{($0>0.30 && $0<end-0.35)} ?? false
        let pause=phrase.pause ?? end
        let response=inside && rhythm.value(2)<0.68 ? pause:end
        let accent=min(2.06,response+0.14+0.115*rhythm.value(3))
        let base=smooth(0,0.13,t)*smooth(2.4,2.23,t)
        engaged=true
        let direction=atan2(delta.x,delta.y)-a.heading
        let azimuth=atan2(sin(direction),cos(direction))
        let elevation=atan2(dy,d)
        yaw=azimuth*0.75
        pitch=elevation*0.75
        // A short shift within the face can be to an eye or towards
        // the mouth. Scale in metres at the other face, not in angles.
        let side:Float=rhythm.value(6)<0.5 ? -1:1
        let glance=0.32+0.24*rhythm.value(7)
        let back=max(glance+0.32,min(1.73,response+0.26))
        let brief=smooth(glance,glance+0.043,t)*smooth(back+0.046,back,t)
        let low=habit.value(-25)*0.68+rhythm.value(8)*0.32
        let cheek:Float=low<0.54 ? 0.012:0.064
        var aimX=azimuth+atan2(side*(0.025-0.045*brief)*base,d)
        var aimY=elevation-atan2(0.006+cheek*brief,d)
        var effort:Float=0
        if speaking {
            let mouth=phrase.shape(t)
            jaw=mouth.x;round=mouth.y;wide=mouth.z
            // Eyes arrive before the head. On the return the eyes
            // compensate while the head completes the slower movement.
            let start=0.04+0.10*rhythm.value(10)
            let resume=min(end-0.25,0.58+0.45*rhythm.value(11))
            let extent:Float=rhythm.value(12)<0.2 ? 0.041:0.117+0.094*rhythm.value(13)
            let away=smooth(start,start+0.058,t)*smooth(resume+0.066,resume,t)
            let head=smooth(start+0.063,start+0.37,t)*smooth(resume+0.39,resume+0.057,t)
            aimX+=side*extent*away;aimY-=0.27*extent*away
            yaw+=side*extent*0.38*head
            pitch-=0.14*extent*head
            let finish=beat(end-0.22,0.23,0.31)
            pitch+=0.021*finish
            let arch=beat(phrase.onset+0.15+0.25*rhythm.value(14),0.24,0.39)
            brow=0.00355*arch*(0.52+0.48*rhythm.value(15))+0.00175*finish*rhythm.value(16)
            let rest=inside ? beat(pause,0.15,0.18):0
            gesture=smooth(0.09,0.42,t)*smooth(end+0.09,end-0.34,t)*(0.62+0.38*nature.y)*(1-0.3*rest)
            effort=beat(end-0.54,0.55,0.71)
        } else {
            // A nod can acknowledge a clause without granting a request.
            // Sometimes a small brow motion is the only response.
            let nod=beat(accent,0.165+0.064*rhythm.value(4),0.26+0.065*rhythm.value(5))
            let follow=accent<1.57 && rhythm.value(9)<0.31 ? 0.46*beat(accent+0.37,0.153,0.22):0
            let dip=(nod+follow)*(0.056+0.065*rhythm.value(10))
            if rhythm.value(11)>0.135 {pitch-=dip;aimY-=dip*0.18}
            brow=(0.0012+0.00158*rhythm.value(12))*beat(accent-0.16,0.22,0.31)
            effort=beat(min(1.94,accent+0.25),0.51,0.57)
            blinkShift=habit.adjustment(Float(at-1)*0.1,min(2.07,response+0.12),t)
        }
        // A speaker's own expression and a delayed reaction must not
        // reproduce the same smile on both faces. No future turn is read.
        warmth=0.076
        if decline {
            concern=base*effort*(speaking ? 0.54:0.34)*(0.68+0.32*rhythm.value(20))
        } else {
            let peak:Float=speaking ? (reply ? 0.35:0.22):(reply ? 0.43:0.24)
            warmth+=base*effort*peak*(0.71+0.29*rhythm.value(20))
        }
        // A consonant closure takes precedence over the jaw release
        // of a broad smile. Leave the listener free to part the lips.
        if speaking {warmth-=max(0,warmth-0.26)*(1-smooth(0,0.19,jaw))}
        // Gaze offsets on the 14 mm rig. Undo the free-gaze bias once
        // and leave the existing neck limit to share any remaining turn.
        gaze.x=min(0.00335,max(-0.00335,0.014*sin(aimX-yaw)))
        gaze.y=min(0.00258,max(-0.00386,0.00034+0.014*sin(aimY-pitch)))
    }
}

extension ConversationPose {
    // An unscripted exchange has no transcript and no inferred words.
    // Place a glance before the speaker's hand movement. Bring the eyes
    // back before the listener's nod. Change roles only after the pause.
    private mutating func passingTalk(_ w:World,_ a:Person,_ b:Person,_ id:Int,
                                      _ peer:Int,_ start:Int,_ fraction:Float) {
        let total=Float(World.exchangeTicks(id,peer,start))*0.1
        let elapsed=(Float(w.tick-start)+fraction-1)*0.1
        let weight=smooth(0,0.27,elapsed)*smooth(total,total-0.31,elapsed)
        guard weight>0 else {return}
        let second=elapsed>=total*0.5
        let slice=elapsed-(second ? total*0.5:0)
        let t=slice*4.8/total
        let pair=FaceRhythm(min(id,peer),start)
        let first=(id<peer)==(pair.value(2)<0.5)
        let speaking=first != second
        let speaker=FaceRhythm(speaking ? id:peer,start)
        let habit=FaceRhythm(id)
        let extent=0.34+0.18*speaker.value(121)
        let finish=1.43+0.32*speaker.value(122)
        let pause=0.18+0.12*habit.value(42)
        let behind=b.p-a.p
        let h=w.resident(a)?.stature(w.familyTime) ?? 1
        let k=w.resident(b)?.stature(w.familyTime) ?? 1
        let height=1.633*(k-h)+w.footing(b.p).y-w.footing(a.p).y
        let range=max(0.44,length(behind)-0.101*(h+k))
        let angle=atan2(behind.x,behind.y)-a.heading
        let toward=atan2(sin(angle),cos(angle)),rise=atan2(height,range)
        var aim=toward,elevation=rise
        targetDistance=sqrt(range*range+height*height)
        engaged=true
        yaw=0.79*toward;pitch=0.73*rise
        if speaking {
            let outward=smooth(0.23,0.32,t)*smooth(finish-0.17,finish-0.26,t)
            let glance=smooth(0.32,0.55,t)*smooth(finish+0.05,finish-0.22,t)
            let offset=0.064+0.16*habit.value(40)
            aim+=offset*outward;elevation-=0.14*outward
            yaw+=offset*glance*0.63;pitch-=0.067*glance
            gesture=extent*smooth(0.39,0.86,t)*smooth(finish+0.08,finish-0.42,t)
            // Small articulated beats only. Audible speech and subtitles
            // are reserved for an actual recorded conversation.
            let beats=3+Int(speaker.value(32)*3)
            let x=sat((t-0.31)/(finish-0.31))*Float(beats)
            let jawBeat=sin(Float.pi*x)
            jaw=(0.11+0.19*speaker.value(Int(x)+51))*jawBeat*jawBeat
            jaw*=smooth(0.31,0.44,t)*smooth(finish,finish-0.15,t)
            round=jaw*0.45;wide=jaw*0.32
        } else {
            let mark=finish+pause
            let nod=smooth(mark-0.22,mark,t)*smooth(mark+0.29,mark,t)
            pitch-=(0.072+0.074*habit.value(41))*nod
            brow=0.0012*smooth(0.34,0.72,t)*smooth(mark,mark-0.4,t)
            blinkShift=habit.adjustment(Float(start-1)*0.1+(second ? total*0.5:0),mark*total/4.8,slice)
        }
        if let l=w.resident(a)?.life {
            func trace(_ mood:LifeMood,_ strength:Int)->P {
                switch mood {
                case .joy,.pride:return P(0.18,0)*Float(strength)*0.01
                case .worry,.sadness,.lonely:return P(0,0.42)*Float(strength)*0.01
                case .calm:return .zero
                }
            }
            var emotion=trace(l.mood,l.strength)
            if let other=l.otherFeeling {emotion+=trace(other.mood,other.strength)}
            warmth=emotion.x;concern=emotion.y
        }
        warmth+=0.068*weight*(1-smooth(0.1,0.35,concern))
        gaze=P(0.014*sin(aim-yaw),0.014*sin(elevation-pitch))*weight
        yaw*=weight;pitch*=weight;brow*=weight
    }
}
