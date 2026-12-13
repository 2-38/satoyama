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
extension Mesh {
    func express(_ name:String,_ origin:V,_ basis:simd_float3x3,_ turn:ConversationPose,_ t:Float) {
        let head=Surface.get(name), strands=Surface.get(name+"Lids")
        let pose=name=="male" ? Expression.male:Expression.female
        let blink=1-smooth(0.008,0.093,abs(sin(t*0.83)))
        let smile=turn.engaged ? turn.warmth:0.13+0.078*sin(t*1.33)
        let weights=[blink*0.97,smile,turn.concern,turn.jaw*(1-turn.round-turn.wide)*0.77,turn.round*turn.jaw,turn.wide*turn.jaw,turn.brow*114]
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
        assert(v.count==Int(first)+head.vertices.count+strands.vertices.count)
    }
}
