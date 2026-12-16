import Foundation
import simd

// Evaluate both arms at each displayed sample. Mouth and rim are anatomical
// landmarks; skin contact is the minimum vertex-to-wall distance.
func handStudy(_ frames:[World]) {
    print("age frame hold release side upper_mm forearm_mm skin_to_cup_mm lip_to_rim_mm hat_clearance_mm center_height_above_water_mm")
    var tested=0,maxRadius:Float=0,minDepth:Float=1
    for age in [4,12,22,74] {
        for (frame,w) in frames.prefix(174).enumerated() {
            let a=w.people[0]
            guard var resident=w.resident(a) else {continue}
            resident.born=w.tick-age*yearTicks
            if age<12 {
                var child=w
                child.lineage?.members[resident.id]=resident
                Study.require(!child.eligible(a))
                if frame==0 {print("under 12 cannot take a cup independently")}
                continue
            }
            guard let visit=a.atCup else {continue}
            let size=resident.stature(w.familyTime),youth=1-smooth(0,16,Float(age))
            let mesh=Mesh(strands:true),fraction=Float(frame%3)/3
            var arms=[(Float,V,V,V)](),cup:V?,tilt:Float=0,body=V.zero
            func final(_ q:V)->V {
                var p=q
                p.x*=1+0.084*youth;p.z*=1+0.084*youth
                p.y-=min(p.y,0.9)*youth*0.155
                return p*size
            }
            mesh.handTrace={side,a,b,c,v,t,base in
                arms.append((side,final(a),final(b),final(c)))
                cup=v;tilt=t;body=base
            }
            mesh.human(a,resident.id,false,w.seconds+(fraction-1)*0.1,true,resident,w.familyTime,nil,ConversationPose(),fraction)
            let hands=mesh.patches.filter{$0.kind==118}
            Study.require(hands.count==2 && arms.count==2)
            for (hand,arm) in zip(hands,arms) {
                let dir=normalize(arm.3-arm.2)
                let first=Int(Study.value(mesh.i[hand.range].min()))
                Study.require(hand.range.count==3316*3 && first+1669<=mesh.v.count)
                let ring=Array(1413...1429)+[1585,1589,1623]
                for k in ring {
                    let p=(arm.3-mesh.v[first+k].p.xyz)/size
                    let under=dot(p,dir),radius=length(p-dir*under)
                    Study.require(under>0.027 && radius<0.031)
                    maxRadius=max(maxRadius,radius);minDepth=min(minDepth,under)
                }
                tested+=1
            }
            guard let center=cup else {continue}
            let axis=normalize(V(0,1,-0.70*tilt))
            let rim=final(center+axis*0.04451-cross(east,axis)*0.05089)
            // Sample the finished lower lip. This is the central vertex
            // of both CC0 heads; it follows speech, age and inherited traits.
            let head=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
            let mouth=mesh.v[head+513].p.xyz
            let brim=final(body+up*0.796)
            let clearance=brim.y-final(center+axis*0.044+cross(east,axis)*0.051).y
            if (visit.hold<=8 && visit.leaving==nil) || (visit.leaving ?? -1)>=11 {
                Study.require(abs(final(center).y-visit.height-0.022)<0.001)
            }
            let vertices=mesh.v.prefix{ $0.n.w != 31 && $0.n.w != 32 }
            var gap:Float=1
            for v in vertices where v.n.w==20 || abs(v.n.w-118)<0.1 {
                let delta=v.p.xyz-final(center)
                let h=dot(delta,axis)/size
                let wall=max(-0.044,min(0.044,h))
                let radius=length(delta-axis*dot(delta,axis))/size
                gap=min(gap,length(P(radius-(0.042+0.18*wall),h-wall))*size)
            }
            for (side,a,b,c) in arms {
                let upper=distance(a,b),lower=distance(b,c)
                Study.require(abs(upper/size-0.296)<0.0001 && abs(lower/size-0.268)<0.0001)
                if visit.hold==17 && visit.leaving==nil {Study.require(distance(rim,mouth)<0.009)}
                let values=[upper,lower,gap,distance(rim,mouth),clearance,final(center).y-visit.height].map{String(format:"%.2f",$0*1000)}
                print(age,frame,visit.hold,visit.leaving ?? -1,Int(side),values.joined(separator:" "))
            }
        }
    }
    print("wrist checks",tested,"minimum depth",minDepth,"maximum radius",maxRadius)
    Study.require(tested>0)
}

// Use the grasp pose itself to frame the shot, including the crouch.
func wristStudy(_ r:Renderer,_ frames:[World]) throws {
    for frame in [6,15,18,22,26,33,40,52,69,103,119,139,159,171] {
        let w=frames[frame],a=w.people[0]
        let m=Mesh(),f=Float(frame%3)/3
        var wrist=V.zero
        m.handTrace={side,_,_,hand,_,_,_ in if side>0 {wrist=hand}}
        m.life(w,f,w.footing(a.p))
        let size=w.resident(a)?.stature(w.familyTime) ?? 1
        let center=w.footing(a.p)+(wrist+V(-0.048,0.018,0.021))*size
        r.camera=Camera(center:center,yaw:1.09,pitch:0.156,radius:0.355)
        r.fraction=f
        try capture(r,w,"wrist-\(frame).png",1920,1080)
        if [22,40,52,119].contains(frame) {
            r.camera.yaw = -0.38
            r.camera.pitch = -0.14
            try capture(r,w,"grasp-\(frame).png",1920,1080)
        }
    }
}
