import Foundation
import simd

// Sparse positional and normal differences in the neutral head's local frame.
private struct Expression {
    struct Delta {
        let index:Int, position:V, normal:V
    }
    let channels:[[Delta]]
    init(_ name:String) {
        let url=satoyamaBundle.url(forResource:name,withExtension:"pose",subdirectory:"Assets")!
        let data=try! Data(contentsOf:url)
        channels=data.withUnsafeBytes { bytes in
            let words=bytes.bindMemory(to:Int16.self)
            var i=0
            let result=(0..<7).map{ _ -> [Delta] in
                let count=Int(words[i])
                i+=1
                return (0..<count).map{ _ in
                    defer {i+=7}
                    let p=V(Float(words[i+1]),Float(words[i+2]),Float(words[i+3]))
                    let n=V(Float(words[i+4]),Float(words[i+5]),Float(words[i+6]))
                    return Delta(index:Int(words[i]),position:p*0.00005,normal:n/4096)
                }
            }
            precondition(i==words.count)
            return result
        }
    }
    static let male=Expression("male"),female=Expression("female")
}
// Time and identity drive these movements. Revisiting an exchange, or
// looking at a saved scene, does not draw from the simulation's RNG.
struct EyeMotion {
    let gaze:P,blink:Float,lids:Float
    init(_ t:Float,_ id:Int,_ turn:ConversationPose,_ service:ServicePose?) {
        func sample(_ i:Int)->Float {
            var k=UInt32(truncatingIfNeeded:id) &* 0x9e3779b1 &+ UInt32(truncatingIfNeeded:i)
            k = (k ^ (k>>16)) &* 0x7feb352d
            k = (k ^ (k>>15)) &* 0x846ca68b
            return Float(k ^ (k>>16)) / Float(UInt32.max)
        }
        let period:Float=3.71+1.84*sample(-9)
        let block=t/period
        let bin=Int(floor(block))
        let time=(block-Float(bin))*period
        let away=time-(0.41+sample(bin*5+2)*(period-1.18))
        func close(_ q:Float)->Float {
            smooth(-0.098,0,q)*(1-smooth(0.036,0.173,q))
        }
        blink=max(close(away),sample(bin*5+1)<0.132 ? 0.82*close(away-0.39):0)
        let shift=t/(1.065+0.124*sample(100))
        let anchor=Int(floor(shift))
        func look(_ k:Int)->P {
            P((sample(k*4+11)-0.5)*0.0037,(sample(k*4+12)-0.5)*0.00184)
        }
        let travel=look(anchor)-look(anchor-1)
        let saccade=smooth(0,0.095,shift-Float(anchor)-(0.14+sample(anchor*4+13)*0.568))
        var whereTo=look(anchor-1)+saccade*travel
        if turn.looking || turn.engaged {whereTo=turn.gaze+whereTo*0.27}
        var down:Float=0
        if let service {
            let u=service.elapsed
            switch service.phase {
            case 8: down=smooth(0,3,u)*(1-smooth(8,12,u))
            case 3: down=smooth(0,6,u)
            case 4: down=1-smooth(0,service.giving ? 9:13,u)
            default: break
            }
        }
        whereTo.y-=0.00062+0.00348*down
        gaze=whereTo
        let rest:Float=0.036+max(0,-gaze.y)*28+0.022*turn.warmth
        lids=rest+(1-rest)*blink
    }
}

extension Mesh {
    func express(_ name:String,_ origin:V,_ basis:simd_float3x3,_ turn:ConversationPose,_ t:Float,_ eyes:EyeMotion) {
        let head=Surface.get(name), strands=Surface.get(name+"Lids")
        let pose=name=="male" ? Expression.male:Expression.female
        let close=eyes.lids*(name=="male" ? 0.615:0.649)
        let smile=turn.engaged ? turn.warmth:0.13+0.078*sin(t*1.33)
        let weights=[close,smile,turn.concern,turn.jaw*(1-turn.round-turn.wide)*0.77,turn.round*turn.jaw,turn.wide*turn.jaw,turn.brow*114]
        let first=start
        asset(name,origin,basis)
        asset(name+"Lids",origin,basis)
        let axes=simd_float3x3(columns:(right,up,forward))*basis
        for (j,w) in weights.enumerated() where w>0.001 {
            for d in pose.channels[j] {
                let k=Int(first)+d.index
                v[k].p+=F(axes*d.position*w,0)
                v[k].n+=F(axes*d.normal*w,0)
            }
        }
        // Keep the lash line outside a spherical cornea. Applying a full
        // unit of the source blink moves the upper lid past the lower one.
        // Limit the travel and bend it around the globe instead.
        for d in pose.channels[0] where d.position.y < -0.001 {
            let k=Int(first)+d.index
            let q=v[k].p.xyz-(base+rotate(origin))
            let local=axes.transpose*q
            let x=abs(local.x)-(name=="male" ? 0.0317:0.0315)
            let y=local.y-0.00015
            let pad:Float=0.01499
            let cover=pad*pad-x*x-y*y
            if cover>0 && local.z>0.008 {
                let rim=sqrt(cover)+(name=="male" ? 0.00219:0.00119)
                v[k].p+=F(axes.columns.2*max(0,rim-local.z),0)
            }
        }
        assert(v.count==Int(first)+head.vertices.count+strands.vertices.count)
    }
}
