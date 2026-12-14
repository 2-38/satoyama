import Foundation
import simd

// Evaluate both arms at each displayed sample. Mouth and rim are anatomical
// landmarks; skin contact is the minimum vertex-to-wall distance.
func handStudy(_ frames:[World]) {
    print("age frame hold release side upper_mm forearm_mm skin_to_cup_mm lip_to_rim_mm hat_clearance_mm center_height_above_water_mm")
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
            let mesh=Mesh(),fraction=Float(frame%3)/3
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
            mesh.human(a,resident.id,false,w.seconds+(fraction-1)*0.1,true,resident,w.tick,nil,ConversationPose(),fraction)
            guard let center=cup else {continue}
            let axis=normalize(V(0,1,-0.70*tilt))
            let rim=final(center+axis*0.044-cross(east,axis)*0.050)
            let mouth=final(body+V(0,0.653-0.033*youth,0.099))
            let brim=final(body+up*0.796)
            let clearance=brim.y-final(center+axis*0.044+cross(east,axis)*0.051).y
            if (visit.hold<=8 && visit.leaving==nil) || (visit.leaving ?? -1)>=11 {
                Study.require(abs(final(center).y-visit.height-0.022)<0.001)
            }
            let vertices=mesh.v.prefix{ $0.n.w != 31 && $0.n.w != 32 }
            var gap:Float=1
            for v in vertices where v.n.w==20 {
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
}
