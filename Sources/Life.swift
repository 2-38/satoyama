import simd
import Foundation
extension Mesh {
    func human(_ a:Person,_ j:Int,_ modern:Bool,_ t:Float,_ detail:Bool) {
        let skin=rgb(0xd69b74)*(0.9+0.14*a.trait), hair=rgb(0x241b17)
        let shirt=rgb([0x29456c,0x8f4034,0x9e813e,0x4b6858,0x585471,0xc9c7ae][j%6])
        let pants=rgb(0x283041), linen=rgb(0xebe2c8)
        let amp=sat(a.pace), g=a.gait
        let bob=0.013*sin(t*3+Float(j))*0.24-0.018*cos(g*2)*amp
        let work=a.intent=="普請" && a.pace<0.1
        let y=0.913+bob, shift=sin(g)*0.03*amp
        let body=V(shift,y,0)
        for s:Float in [-1,1] {
            let phase=g+(s<0 ? .pi:0), x=0.088*s
            let swing=sin(phase)*amp
            let z=(cos(phase)<0 ? asin(sin(phase))*0.191:0.30*sin(phase))*amp, lift=max(0,cos(phase))*0.113*amp
            let foot=base+rotate(V(x,0,z))
            let ankle=V(x,0.084+lift+floorY(P(foot.x,foot.z))-base.y,z)
            let hip=body+east*x
            let axis=normalize(hip-ankle)
            let bend=sqrt(max(0.002,0.417*0.417-length_squared(hip-ankle)*0.25))
            let knee=(ankle+hip)*0.5+normalize(cross(east,axis))*bend
            sweep([(hip+up*0.06,0.099,0.116),(hip,0.102,0.118),
                   (hip*0.56+knee*0.44,0.092,0.104),(knee+up*0.055,0.079,0.085),
                   (knee,0.084,0.09),(knee-up*0.05,0.076,0.081),
                   (knee*0.62+ankle*0.38,0.079,0.087),(ankle+up*0.066,0.054,0.058),
                   (ankle,0.055,0.054)],pants,9,16,0.005)
            oval(ankle+V(0,-0.032,0.044),V(0.062,0.054,0.136),modern ? hair:linen,9)
            oval(ankle+V(0,-0.064,0.049),V(0.069,0.022,0.143),bark,2)
            let shoulder=V(s*0.183+shift,y+0.509,0)
            let elbow=shoulder+V(s*0.055,-0.28,-swing*0.14)
            var wrist=elbow+V(-s*0.019,work ? 0.02+sin(t*6)*0.16:-0.242,work ? 0.29:0.075-swing*0.139)
            if a.pace<0.08 && (a.intent=="ごはん" || a.intent=="水飲み") && s>0 {
                wrist=shoulder+V(-0.13,0.04+0.085*sin(t*3),0.17)
            }
            sweep([(shoulder+up*0.068-east*s*0.04,0.042,0.062),(shoulder,0.092,0.109),
                   (shoulder*0.55+elbow*0.45,0.089,0.098),(elbow+up*0.045,0.083,0.089),
                   (elbow,0.094,0.098),(elbow-up*0.042,0.086,0.088),
                   (elbow*0.44+wrist*0.56,0.08,0.074),(wrist+up*0.034,0.063,0.062),
                   (wrist,0.06,0.056)],shirt,9,16,0.006)
            oval(wrist-up*0.065,V(0.044,0.087,0.052),skin)
            if detail { oval(wrist+V(-s*0.033,-0.057,0.04),V(0.021,0.048,0.019),skin) }
        }
        let old=base
        base+=rotate(body)
        loft([(-0.105,0.234,0.148,0),(0.14,0.178,0.119,0),(0.34,0.193,0.134,0),(0.49,0.225,0.116,0),(0.55,0.191,0.107,0),(0.59,0.083,0.082,0)],shirt,9,24,0.007)
        loft([(0.078,0.203,0.14,0),(0.18,0.192,0.134,0)],modern ? hair:rgb(0xb99863),9,20)
        for s:Float in [-1,1] {
            let v=V(s*0.092,0.57,0.057), b=V(-s*0.085,0.18,0.134)
            quad(v,v+east*s*0.04,b+east*s*0.04,b,linen,9,south)
        }
        rod(up*0.54,up*0.69,0.072,0.069,skin)
        base+=rotate(V(0,0.71,0.012))
        loft([(-0.088,0.04,0.05,0.044),(-0.05,0.088,0.088,0.022),(0.021,0.104,0.109,0.012),(0.117,0.105,0.11,0),(0.167,0.069,0.079,0)],skin)
        oval(V(0,0.105,-0.02),V(0.119,0.113,0.131),hair,9,14)
        if j%3==1 { oval(V(0,0.122,-0.134),V(0.077,0.082,0.078),hair,9) }
        for s:Float in [-1,1] {
            oval(V(s*0.102,0.012,0),V(0.019,0.035,0.021),skin)
            oval(V(s*0.045,0.032,0.11),V(0.021,0.008,0.007),hair)
            if detail { rod(V(s*0.024,0.054,0.114),V(s*0.071,0.058,0.086),0.006,0.004,hair) }
        }
        oval(V(0,0.005,0.119),V(0.017,0.025,0.018),skin)
        oval(V(0,-0.037,0.11),V(0.025,0.004,0.007),rgb(0x853d35))
        if !modern && j%3 != 1 {
            let straw=rgb(0xdcae5e)
            rod(up*0.164,up*0.33,0.33,0.054,straw,9,32)
            rod(up*0.153,up*0.167,0.33,0.33,rgb(0x986735),9,32)
            if detail {
                for j in 1..<9 {
                    let r=0.33-Float(j)*0.031
                    let o=up*(0.164+Float(j)*0.0185)
                    rod(o,o+up*0.004,r,r,straw*0.84,9,32)
                }
            }
        }
        base=old
    }
    func animal(_ a:Person,_ j:Int,_ t:Float,_ detail:Bool) {
        let cat=a.species==2, k:Float=cat ? 0.66:1
        let coat=cat ? rgb(j%3==0 ? 0x595047:0xb7834c):rgb(0xd28a42), cream=rgb(0xf6e6c8), dark=rgb(0x251917)
        let amp=sat(a.pace), g=a.gait
        let h=((cat ? 0.362:0.425)+amp*0.013*sin(2*g))*k
        let fur:Float=cat ? 16:15
        let spine=V(0,h,0)
        let shape:[(Float,Float,Float,Float)]=[(-0.36,0,0.025,0.055),(-0.31,0,0.11,0.138),(-0.22,0,0.137,0.158),(-0.088,0.009,0.122,0.137),(0.048,0,0.14,0.165),(0.166,0,0.151,0.194),(0.255,0.02,0.143,0.174),(0.323,0.044,0.094,0.102)]
        let sections=shape.map{(spine+V(0,$0.1,$0.0)*k,$0.2*k*(cat ? 0.87:1),$0.3*k)}
        sweep(sections,coat,fur,18)
        oval(spine+V(0,-0.097,0.178)*k,V(0.119,0.111,0.14)*k,cream,15,14)
        for f:Float in [-1,1] {
            for s:Float in [-1,1] {
                let phase=g+(s*f<0 ? .pi:0)
                let hip=V(s*0.089*k,h,f*0.218*k)
                let paw=V(s*0.089,0.045+max(0,cos(phase))*0.089*amp,f*0.218+0.16*sin(phase)*amp)*k
                let step=base+rotate(paw)
                let ankle=paw+up*(floorY(P(step.x,step.z))-base.y)
                let joint=(hip+ankle)*0.5+south*(f>0 ? -0.041:0.045)*k
                let hock=(joint+ankle)*0.5-south*(f>0 ? 0.014:0.063)*k
                let sizes:[(V,Float,Float)]=[(hip+up*0.087*k,0.042,0.066),(hip,0.066,0.093),
                    ((hip+joint)*0.5,0.064,0.081),(joint,0.043,0.052),(hock,0.033,0.033),(ankle,0.026,0.026)]
                sweep(sizes.map{($0.0,$0.1*k,$0.2*k)},coat,fur,10)
                oval(ankle+south*0.016*k,V(0.043,0.04,0.064)*k,cream,15)
            }
        }
        var tail=V(0,h,-0.29*k)
        for i in 1...11 {
            let u=Float(i)/11
            let q=V(0.09*sin(t*3+u*2)*u*k,h+k*(cat ? 0.52*u:0.15*(1-cos(u*4.9))),(-0.29-(cat ? 0.18*u:0.157*sin(u*4.9)))*k)
            let r=k*(cat ? 0.027:0.052)
            rod(tail,q,r,r,i>8 ? cream:coat,9)
            tail=q
        }
        let eating=(a.intent=="ごはん" || a.intent=="水飲み") ? 1-amp:0
        let head=V(0,h+k*(0.181+0.013*sin(t*3)-eating*(cat ? 0.307:0.378)),k*(0.336+eating*0.114))
        rod(V(0,h,0.22*k),head,0.143*k,0.124*k,coat,9)
        oval(head,V(0.165,0.156,0.161)*k,coat,fur,16)
        let snout:Float=cat ? 0.131:0.193
        for s:Float in [-1,1] {
            let ear=head+V(s*0.097,0.088,0)*k
            rod(ear,ear+V(0.031*s,0.154,-0.021)*k,0.075*k,0.006*k,coat,9,7)
            rod(ear+south*0.032*k,ear+V(0.027*s,0.129,0.006)*k,0.046*k,0.002*k,rgb(0xb57161),9,6)
            oval(head+V(0.051*s,-0.059,snout*0.72)*k,V(0.081,0.069,0.084)*k,cream,9,12)
            let eye=head+V(s*0.069,0.021,0.145)*k
            oval(eye,V(0.021,0.021,0.016)*k,cat ? rgb(0x95a25b):dark)
            if cat { oval(eye+south*0.013*k,V(0.006,0.017,0.004)*k,dark) }
            oval(eye+V(-0.006,0.007,0.016)*k,V(repeating:0.004*k),cream)
            if detail && cat {
                for l in -1...1 {
                    let o=head+V(s*0.084,-0.052,0.158)*k
                    rod(o,o+V(s*0.15,0.047*Float(l),0.019)*k,0.0018,0.0004,cream,0,3)
                }
            }
        }
        oval(head+V(0,-0.031,snout+0.031)*k,V(0.037,0.026,0.021)*k,dark)
    }
    func life(_ world:World,_ fraction:Float) {
        let time=world.seconds+(fraction-1)*0.1
        for (j,a) in world.people.enumerated(){
            pose(pos(a.p),a.heading)
            if a.species==0 { human(a,j,world.era>=3,time,true) }
            else { animal(a,j,time,true) }
        }
        pose()
        for g in world.gifts {
            let o=pos(g.p)
            rod(o,o+up*0.093,0.21,0.26,bark,2,20)
            rod(o+up*0.093,o+up*0.1,0.217,0.217,g.kind==1 ? rgb(0xf8d988):rgb(0x46b6ed),0,20)
            if g.kind==1 { for i in 0..<9 { oval(o+up*0.124+dir(Float(i)*2.4)*0.12,V(0.057,0.053,0.057),rgb(0xf6bd67)) } }
        }
    }
}
