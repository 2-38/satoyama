import simd
import Foundation
extension Mesh {
    func human(_ a:Person,_ j:Int,_ modern:Bool,_ t:Float,_ detail:Bool) {
        let first=v.count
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
            let shoulder=V(s*0.173+shift,y+0.493,-swing*0.032)
            let elbow=shoulder+V(s*0.055,-0.28,-swing*0.14)
            var wrist=elbow+V(-s*0.019,work ? 0.02+sin(t*6)*0.16:-0.242,work ? 0.29:0.075-swing*0.139)
            if a.pace<0.08 && (a.intent=="ごはん" || a.intent=="水飲み") && s>0 {
                wrist=shoulder+V(-0.13,0.04+0.085*sin(t*3),0.17)
            }
            sweep([(shoulder+up*0.055-east*s*0.04,0.051,0.079),(shoulder,0.076,0.094),
                   (shoulder*0.55+elbow*0.45,0.079,0.083),(elbow+up*0.045,0.083,0.089),
                   (elbow,0.081,0.085),(elbow-up*0.042,0.086,0.088),
                   (elbow*0.44+wrist*0.56,0.08,0.074),(wrist+up*0.034,0.063,0.062),
                   (wrist,0.06,0.056)],shirt,9,16,0.006)
            let hand=normalize(wrist-elbow)
            let side=normalize(cross(hand,east))
            let across=cross(side,hand)
            if detail { asset(j%3==1 ? "femaleHand":"maleHand",wrist,simd_float3x3(columns:(side*s,-hand,across)),0.88) }
            else { oval(wrist+hand*0.068,V(0.034,0.082,0.052),skin) }
        }
        let old=base
        base+=rotate(body)
        loft([(-0.105,0.234,0.148,0),(0.14,0.178,0.119,0),(0.34,0.193,0.134,0),(0.49,0.225,0.116,0),(0.55,0.191,0.107,0),(0.59,0.083,0.082,0)],shirt,9,24,0.007)
        loft([(0.078,0.203,0.14,0),(0.18,0.192,0.134,0)],modern ? hair:rgb(0xb99863),9,20)
        for s:Float in [-1,1] {
            let v=V(s*0.067,0.595,0.078), b=V(-s*0.085,0.18,0.141)
            let mid=V(s*0.019,0.438,0.145)
            for (a,b) in [(v,mid),(mid,b)] {
                let w=east*s*0.038
                quad(a,a+w,b+w,b,linen,9,south)
                rod(a+w,b+w,0.004,0.004,shirt*1.35,9,5)
            }
        }
        loft([(0.54,0.102,0.091,0),(0.573,0.098,0.09,0),(0.599,0.084,0.084,0)],shirt*0.77,9,26)
        portrait(j%3==1,detail,t,!modern && j%3 != 1)
        base=old
        rescale(first,V(repeating:(j%3==1 ? 0.899:0.965)+0.041*(a.trait-0.5)))
    }
    func life(_ world:World,_ fraction:Float,_ eye:V) {
        let time=world.seconds+(fraction-1)*0.1
        fauna(world,eye,time)
        regional(world,time)
        for (j,a) in world.people.enumerated(){
            pose(pos(a.p),a.heading)
            let close=distance(base,eye)<7
            if a.species==0 { human(a,j,world.era>=3,time,close) }
            else { mammal(a.species==1 ? "dog":"cat",(a.species==1 ? 0.72:0.56)*(a.pet?.growth(world.tick) ?? 1),a.gait,a.pace,a.intent=="ごはん" || a.intent=="水飲み" ? 1:0,time,close) }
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
