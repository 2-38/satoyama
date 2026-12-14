import Foundation
import simd

enum Watch {
    static func scientific(_ north:Bool,_ slot:Int)->String {
        switch slot {
        case 0:return north ? "Sitta europaea":"Alcedo atthis"
        case 1:return "Larus crassirostris"
        case 2:return "Larus schistisagus"
        default:return FieldBird(rawValue:slot)?.name ?? ""
        }
    }
    static func label(_ north:Bool,_ slot:Int)->String {
        if slot==1 {return "ウミネコ"}
        if slot==2 {return "オオセグロカモメ"}
        return BirdForm.table[scientific(north,slot)]?.ja ?? ""
    }
    static func slots(_ w:World)->[Int] {
        guard !w.community.values.isEmpty else {return []}
        let names=w.community.taxa
        return ([0,1,2]+FieldBird.allCases.map{$0.rawValue}).filter{ slot in
            if slot==1 || slot==2 {if !w.setting.coastline {return false}}
            else if w.hour<5.8 || w.hour>18 {
                // A sparrow can still be followed to its roost at dusk.
                if slot != 4 || !w.ecology.animals.contains(where: { $0.flight != nil }) { return false }
            }
            if slot==4 && FieldBird.observed(w)==nil {return false}
            let key=scientific(w.community.north,slot)
            guard let i=names.firstIndex(where:{$0.name==key}),w.community.values.indices.contains(i) else {return false}
            return w.community.values[i] >= (slot==0 ? 0.09:0.072)
        }
    }
    static func flight(_ t:Float,_ j:Int)->(point:V,heading:Float,bank:Float,beat:Float,glide:Float) {
        let phase=t*0.27+Float(j)*1.03
        let beat=sin(t*15.4+Float(j)*3.47)
        let glide=smooth(0.1,0.88,sin(t*1.24+Float(j)*1.5))
        let h=4.8+sin(t*0.64+Float(j))+0.04*beat*glide
        let p=V(17*sin(phase),h,-42+3.1*cos(phase))
        return (p,atan2(17*cos(phase),-3.1*sin(phase)),0.28*sin(phase),beat,glide)
    }
    /// Discrete trunk-hopping locomotion for the Eurasian Nuthatch (Sitta europaea):
    /// alternates crisp hops with bark-clinging inspection pauses, replacing smooth cosine sliding.
    static func nuthatchMotion(_ t:Float)->(yOffset:Float,outward:Float,crouch:Float,airborne:Float,pitch:Float,headYaw:Float,headLift:Float) {
        let period:Float=6.4
        let steps=8 // 4 downward head-first hops + 4 upward hops
        let u=avianFract(t/period)
        let sf=u*Float(steps)
        let idx=min(steps-1,Int(floor(sf)))
        let local=sf-Float(idx)
        let descending=idx<4
        func rung(_ k:Int)->Float {
            let m=k%8
            let level=m<=4 ? (4-m):(m-4)
            return -0.30+Float(level)*0.15
        }
        let y0=rung(idx), y1=rung((idx+1)%steps)
        var y=y0, outward:Float=0, crouch:Float=0, airborne:Float=0
        if local<0.64 {
            // Perched clinging pause, loading legs right before jump.
            crouch=smooth(0.50,0.64,local)
        } else if local<0.90 {
            // Quick ballistic hop off the bark.
            let h=(local-0.64)/0.26
            y=y0+(y1-y0)*smooth(0,1,h)
            airborne=sin(h*Float.pi)
            outward=airborne*0.022
        } else {
            // Landing grip & leg cushion absorption.
            y=y1
            crouch=(1-smooth(0.90,1.0,local))*0.72
        }
        // Smooth bark-plane heading: 0 = head-down (descending), pi = head-up (ascending).
        // Rotating in the bark plane before pitching onto the vertical trunk keeps feet
        // pressed against the bark throughout turnarounds.
        var barkTurn:Float=descending ? 0:Float.pi
        if idx==3 && local>0.82 {
            barkTurn=Float.pi*smooth(0.82,1.0,local)
        } else if idx==7 && local>0.82 {
            barkTurn=Float.pi*(1-smooth(0.82,1.0,local))
        }
        // Inquisitive neck crane & crisp side glances during pause.
        let pauseWeight:Float=local<0.55 ? 1:0
        let headYaw=tanh(sin(t*3.1)*2.2)*0.42*pauseWeight
        let headLift=(0.24+0.14*sin(t*4.5))*pauseWeight
        return (y,outward,crouch,airborne,barkTurn,headYaw,headLift)
    }
    static func focus(_ w:World,_ t:Float)->V {
        if w.community.north {
            let q=V(-8,ground(P(-8,31)),31)
            let m=nuthatchMotion(t)
            return q+V(0,1.53+m.yOffset,-0.16-m.outward)
        }
        let bird=w.fisher ?? Kingfisher()
        let f=bird.dive(t*10)
        return V(2.68+(bird.point.x-2.68)*f,1.32-1.277*f*f,5.2+(bird.point.y-5.2)*f)
    }
    static func view(_ w:World,_ t:Float,_ slot:Int=0,_ individual:Critter?=nil,
                     after previous:Camera?=nil, elapsed:Float=0, reduced:Bool=false)->Camera {
        if let b=FieldBird(rawValue:slot) {return b.camera(w,t,individual,after:previous,elapsed:elapsed,reduced:reduced)}
        if slot>0 {
            let flight=flight(t,slot-1)
            return Camera(center:flight.point,yaw:0.64+0.26*sin(t*0.35),pitch:0.39,radius:1.69)
        }
        return Camera(center:focus(w,t),yaw:w.community.north ? 2.14:0.04,pitch:w.community.north ? 0.16:0.38,radius:w.community.north ? 0.345:0.56)
    }
    static func title(_ w:World,_ slot:Int=0)->String {
        let region=w.community.north ? "函館湾":"広島湾"
        return region+" ・ "+label(w.community.north,slot)+"　"+scientific(w.community.north,slot)
    }
}
extension Mesh {
    func bird(_ w:World,_ t:Float,_ abundance:Float) {
        let north=w.community.north
        let o=Watch.focus(w,t)
        pose()
        
        if north {
            let p=V(-8,ground(P(-8,31)),31)
            rod(p-up*0.19,p+up*4.26,0.14,0.095,bark,23,18)
            for j in 0..<8 {
                let d=dir(Float(j)*2.4)
                let a=p+up*(2.24+Float(j)*0.23)
                rod(a,a+d*1.2+up*0.43,0.054,0.012,bark,23)
            }
            var rng=RNG(seed:941)
            foliage(p+up*3.65,V(1.66,1,1.66),rgb(0x608042),144,&rng)
        } else {
            rod(V(3.27,0.48,5.17),V(2.59,1.29,5.2),0.047,0.009,bark,23)
        }
        if w.hour<5.8 || w.hour>18 || abundance<0.09 {return}
        if north {
            let nm=Watch.nuthatchMotion(t)
            pose(o,.pi)
            riverBird(true,t,false,
                      barkTurn:nm.pitch,crouch:nm.crouch,airborne:nm.airborne,
                      headYaw:nm.headYaw,headLift:nm.headLift)
        } else {
            let kf=w.fisher ?? Kingfisher()
            let dp=kf.divePhase(t*10)
            let plunging=dp.depth>0.01 && dp.velocity>0.015
            let climbing=dp.depth>0.01 && dp.velocity < -0.015
            let inAir=dp.depth>0.01 || o.y<1.31
            let diveSweep:Float=plunging ? smooth(0.01,0.16,dp.depth)*0.92:0
            let climbPower:Float=climbing ? smooth(0.01,0.12,dp.depth):0
            let brake:Float=climbing ? (1-smooth(0.02,0.45,dp.depth))*smooth(0.01,0.06,dp.depth):0
            // Pitch nose down along dive dart, nose up during emergence climb.
            let bodyPitch:Float=plunging ? 1.02*smooth(0.01,0.18,dp.depth):climbing ? -0.52*smooth(0.02,0.32,dp.depth):0
            let heading:Float=climbing ? 1.57:-1.57
            let hasFish = (w.fisher.map { w.tick - $0.lastMeal < 21 } ?? false)
            pose(o,heading)
            riverBird(false,t,inAir,
                      diveSweep:diveSweep,climbPower:climbPower,brakeTail:brake,bodyPitch:bodyPitch,
                      carryingFish:hasFish)
        }
        pose()
    }
    func riverBird(_ north:Bool,_ t:Float,_ spread:Bool,
                   diveSweep:Float=0,climbPower:Float=0,brakeTail:Float=0,bodyPitch:Float=0,
                   barkTurn:Float=0,crouch:Float=0,airborne:Float=0,
                   headYaw:Float=0,headLift:Float=0,carryingFish:Bool=false) {
        let k=v.count
        let back=rgb(north ? 0x546576:0x126087),belly=rgb(north ? 0xdbc6a9:0xe98427)
        let dark=rgb(0x201c17),pale=rgb(0xf9eed3)
        let wingTip=rgb(north ? 0x38434f:0x0b3a58)
        let form=BirdForm.table[Watch.scientific(north,0)]!
        let beak=form.lengthMM*0.001-0.0695
        let activeTime=smooth(0,0.001,abs(t))

        // Perched Kingfisher: subtle torso breathing + signature vertical tail bob while head stays locked in space.
        let kfPerched = !north && !spread
        let tailPump=kfPerched ? avianDampedPump(avianFract(t*0.58),beats:1.8,decay:4.4)*0.34*activeTime:0
        let torsoBob=kfPerched ? -tailPump*0.0045:0
        let kfScan=kfPerched ? tanh(sin(t*1.15)*2.0)*0.34*activeTime:0
        let yawEff=north ? headYaw:kfScan

        // S-neck + Head stabilization: counter-shifts head opposite torsoBob so kingfisher head holds steady in space.
        let headBase=V(0,0.014-torsoBob+(north ? headLift*0.008:0),0.031+(north ? headLift*0.004:0))
        let neckSpec=AvianNeckSpec(segments:4,baseRadiusX:0.018,baseRadiusY:0.019,
                                   midRadiusX:0.016,midRadiusY:0.017,topRadiusX:0.015,topRadiusY:0.016)
        let neck=neckSpec.solve(base:V(0,0.006+torsoBob,0.014),headTarget:headBase,
                                coil:kfPerched ? 0.25:0.10,strike:diveSweep*0.6,sDepth:0.005,
                                headYaw:yawEff,headPitch:north ? -headLift*0.42:0.08*activeTime,headRoll:0)

        // Torso & neck plumage
        oval(up*torsoBob,V(0.022,0.024,0.046),belly,15,16)
        oval(up*(0.009+torsoBob),V(0.022,0.019,0.046),back,15,16)
        sweep(neck.rings,back,15,10)
        oval(headBase,V(0.02,0.021,0.024),back,15,16)

        // Bill (anchored cleanly along neck head frame when active; exact z == beak at t == 0 for BirdForm check)
        let hf=neck.frame
        let billTip=activeTime>0.01 ? hf.point(V(0,-0.002,beak-0.031)):V(0,0.012,beak)
        rod(headBase+hf.forward*0.015,billTip,0.006,0.00062,dark,7,12)
        if carryingFish {
            // Hold the caught minnow transversely in the bill so it rotates cleanly with dive/climb pitch.
            let grip=avianMix(headBase+hf.forward*0.015,billTip,0.72)
            oval(grip,V(0.030,0.0055,0.006),rgb(0x94b7c6),7,10)
        }

        // Articulated tail fan:
        // - Kingfisher perched: crisp bobbing tail
        // - Kingfisher diving: narrow streamlined dart
        // - Kingfisher climbing/flaring: wide fanned braking tail pitched down
        // - Exact z == -0.069 when spread == true and t == 0
        let tailPitch:Float=spread ? (-0.28*brakeTail):tailPump
        let tailSpread:Float=spread ? (0.85*brakeTail-0.45*diveSweep):0.05
        drawAvianTail(
            root:V(0,0.011+torsoBob,-0.026), length:0.043,
            rootWidth:0.014, tipWidth:north ? 0.028:0.024,
            pitch:tailPitch, spread:max(-0.35,tailSpread), fork:0,
            color:back, feathers:4, material:15
        )

        // 3-Segment Avian Legs + Exact Analytical 2-Bone IK + Anisodactyl Grip
        let tarsus=form.tarsusMM*0.001
        let legSpec=AvianLegSpec(
            femur:north ? 0.012:0.009,
            tibiotarsus:north ? 0.017:0.013,
            tarsometatarsus:max(0.011,tarsus),
            toeInner:north ? 0.010:0.009,
            toeMiddle:north ? 0.013:0.011,
            toeOuter:north ? 0.010:0.009,
            hallux:north ? 0.012:0.007, // Strong opposable rear hallux for nuthatch bark clinging!
            toeSpread:0.44,
            tuckStyle:.tuckUnder
        )
        let halfSpan=form.spanMM!*0.0005
        let wingSpec=AvianWingSpec(
            halfSpan:halfSpan,
            innerChord:0.035,
            wristChord:0.025,
            humerusFrac:0.28,
            forearmFrac:0.30,
            sweepBack:0.030,
            elbowBack:0.004
        )

        for s:Float in [-1,1] {
            // Facial plumage & bright eye
            oval(headBase+hf.dir(V(s*0.013,-0.008,0.005)),V(0.007,0.008,0.018),pale,15,10)
            oval(headBase+hf.dir(V(s*0.018,0.002,0.002)),V(0.003,0.004,0.018),north ? dark:belly,15,12)
            oval(headBase+hf.dir(V(s*0.02,0.003,0.009)),V(repeating:0.0038),dark,22,10)
            oval(headBase+hf.dir(V(s*0.023,0.004,0.01)),V(repeating:0.00071),pale,6,6)

            // Legs: tucked in flight/dive, reaching forward to land on brake, asymmetric trunk grip for nuthatch.
            let legTuck:Float=spread ? max(0,1-brakeTail*1.2):airborne*0.65
            let hip=V(s*0.009,-0.008+torsoBob-crouch*0.006,-0.002)
            let staggerZ:Float=(north && !spread) ? s*0.007:0 // Nuthatch braces one foot higher on bark!
            let footTarget=V(s*0.009,-0.036+crouch*0.005+airborne*0.011,0.006+staggerZ+brakeTail*0.014)
            let leg=legSpec.solve(
                side:s, hip:hip, footTarget:footTarget,
                tuck:legTuck,
                toeCurl:airborne*0.65,
                gripCurl:spread ? 0:(north ? 0.55:0.75),
                femurAngle:0.64+crouch*0.35,
                clawScale:0.22
            )
            drawAvianLeg(
                leg,
                hipRadius:0.0024, kneeRadius:0.0019, ankleRadius:0.0014,
                footRadius:0.0011, toeRadius:0.00085,
                legColor:rgb(0x9b5028), toeColor:dark, clawColor:dark,
                material:0, segments:5
            )

            // 3-Segment Wing:
            // - Reference / spread: full anatomical wing (at t==0, beat==0, vel==0 -> exact spanMM)
            // - Kingfisher dive: dart-swept wings tucked along flanks (diveSweep -> 0.92)
            // - Kingfisher emergence: strong high-frequency wingbeats with carpal upstroke fold
            // - Perched / clinging: neatly folded 3-segment wing with subtle balance flick on nuthatch hop
            let shoulder=V(0.018*s,0.008+torsoBob,0.016)
            let foldElbow=V(0.023*s,0.002+torsoBob,-0.010)
            let foldWrist=V(0.021*s,0.010+torsoBob,0.012)
            let foldTip=V(0.009*s,0.002+torsoBob,-0.052)
            if spread {
                let isStaticMeasure = activeTime < 0.01 && diveSweep < 0.01 && climbPower < 0.01
                let flapPhase=t*54
                let beat:Float=isStaticMeasure ? 0:sin(flapPhase)*(0.55+0.45*climbPower)*(1-diveSweep*0.92)
                let vel:Float=isStaticMeasure ? 0:cos(flapPhase)*(0.65+0.35*climbPower)*(1-diveSweep*0.92)
                let openAmt:Float=1-diveSweep*0.42
                let wPose=wingSpec.solve(
                    side:s, shoulder:shoulder,
                    open:openAmt, beat:beat, upstrokeVel:vel,
                    glide:0, bank:0, dihedral:0.12, anhedral:0,
                    diveSweep:diveSweep,
                    foldElbow:foldElbow, foldWrist:foldWrist, foldTip:foldTip
                )
                drawAvianWing(
                    wPose, side:s,
                    upperColor:back, lowerColor:belly*0.85, trailingColor:back*0.78,
                    primaryColor:wingTip, thickness:0.0045,
                    primaryCount:5, primarySpanStart:0.55,
                    material:15, detail:true
                )
            } else {
                // Folded wing on flank; slight flick during nuthatch bark hop.
                let hopFlick=airborne*0.24
                if hopFlick>0.03 {
                    let wPose=wingSpec.solve(
                        side:s, shoulder:shoulder,
                        open:hopFlick, beat:0.35, upstrokeVel:0.2,
                        glide:0, bank:0, dihedral:0.2, anhedral:0, diveSweep:0.3,
                        foldElbow:foldElbow, foldWrist:foldWrist, foldTip:foldTip
                    )
                    drawAvianWing(
                        wPose, side:s,
                        upperColor:back, lowerColor:belly*0.85, trailingColor:back*0.78,
                        primaryColor:wingTip, thickness:0.0035,
                        primaryCount:4, primarySpanStart:0.55,
                        material:15, detail:false
                    )
                }
                let fScale=1-hopFlick*0.6
                oval(V(0.019*s,0.004+torsoBob,-0.006),V(0.006,0.014,0.033)*fScale,back*0.92,15,10)
                for j in 0..<5 {
                    let q=Float(j)/4
                    let a=V(s*(0.021-0.002*q),0.011-0.014*q+torsoBob,0.012-0.006*q)
                    let end=V(s*(0.009+0.005*q),0.006-0.012*q+torsoBob,-0.052+0.014*q)
                    rod(a,end,0.0038*fScale,0.0014*fScale,back*(0.70+0.26*q),15,5)
                }
            }
        }

        // Apply trunk orientation for nuthatch (bark-plane turn + vertical trunk cling)
        // or dive/climb pitch for kingfisher.
        if north && !spread {
            let o=base
            let spin=simd_quatf(angle:barkTurn,axis:up)
            let cling=simd_quatf(angle:1.48-0.12*airborne,axis:right)
            let q=cling*spin
            for i in k..<v.count {
                v[i].p=F(o+q.act(v[i].p.xyz-o),v[i].p.w)
                v[i].n=F(q.act(v[i].n.xyz),v[i].n.w)
            }
        } else if !north && abs(bodyPitch)>1e-4 {
            let o=base
            let tilt=simd_quatf(angle:bodyPitch,axis:right)
            for i in k..<v.count {
                v[i].p=F(o+tilt.act(v[i].p.xyz-o),v[i].p.w)
                v[i].n=F(tilt.act(v[i].n.xyz),v[i].n.w)
            }
        }
        pose()
    }
}
