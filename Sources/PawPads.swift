import Foundation
import simd

// The four skin lobes are part of each rigged surface, see Art/domestic.py.
// Reuse the pad and claw meshes in local paw space. Their shaped undersides
// enter the same pitch table as the furred skin before the IK solve.
struct PawPads {
    let scale:Float,side:Float
    let center:V
    static let feet:[QuadBone]=[.frontPawL,.frontPawR,.hindPawL,.hindPawR]
    init(_ bone:QuadBoneDef,_ fore:Bool,_ cat:Bool) {
        scale=cat ? 0.838:1
        side=bone.tail.x>0 ? 1:-1
        center=V(bone.tail.x,0,fore ? bone.tail.z:bone.head.z+(cat ? 0.018:0.008))
    }
    func sample(_ p:V)->V {center+p*V(side,1,1)*scale}

    // A small convex contact envelope for the sole and gait probes. Cover
    // roll on either side of a sloping path as well as toe-off.
    static func contour(_ paw:Piece)->[V] {
        let points=paw.shape(2).v.map { $0.p.xyz }
        var extremal=Set<Int>()
        for tilt in -10...12 {
            let a=Float(tilt)*0.044
            for bank:Float in [-0.22,-0.04,0,0.04,0.22] {
                let axis=V(bank,-cos(a),sin(a))
                var best:Float = -.infinity,leader=0
                for (index,v) in points.enumerated() {
                    let d=dot(v,axis)
                    if d>best {best=d;leader=index}
                }
                extremal.insert(leader)
            }
        }
        return extremal.sorted().map{points[$0]}
    }
    static let canine=contour(.dogPads)
    static let feline=contour(.catPads)
}

extension Mesh {
    func fitPaws(_ rig:QuadRig,_ pose:QuadPose,_ size:Float,_ cat:Bool) {
        for (f,foot) in PawPads.feet.enumerated() {
            let i=foot.rawValue
            let pivot=PawPads(rig.bones[i],f<2,cat)
            let turn=pose.rot[i],p=turn*pivot.center+pose.off[i]
            let s=size*pivot.scale
            let a=turn.columns.0*(s*pivot.side),b=turn.columns.1*s,c=turn.columns.2*s
            fit(cat ? .catPads:.dogPads,p*size,a,b,c,V(repeating:1),size:s*0.091,bounds:s*0.094)
            if f<2 {
                // The carpal pad is on the back of the wrist. Pivot it at
                // the distal radius instead of dragging it with the toes.
                let j=(f==0 ? QuadBone.radiusL:QuadBone.radiusR).rawValue
                let t=pose.rot[j],at=t*rig.bones[j].tail+pose.off[j]
                fit(.wristPad,at*size,t.columns.0*(s*pivot.side),t.columns.1*s,t.columns.2*s,
                    cat ? V(1.72,1.34,1.31):V(repeating:1),size:0.031*s,bounds:0.052*s)
            }
        }
    }

    private func cushion(_ level:Int, _ center:V,_ radii:V,_ skin:V,_ digit:Float,
                         _ kind:Int=0) {
        let slices=[2,4,8,16][level]
        let claw=kind==2
        func shape(_ d:V)->V {
            var q=d
            if claw {
                let taper:Float=1.04-0.31*d.z
                q.x=q.x*taper+digit*(0.17*d.z+0.088)
                q.y=q.y*taper-(0.42*d.z*d.z+0.32*d.z)
                q.z=d.z+0.057*d.y
            } else {
                if kind==1 {
                    // The metacarpal pad is wider at the heel and
                    // pinched between the three rear lobes.
                    q.x*=1-0.32*d.z-0.08*d.y
                    q.z+=0.073*cos(d.x*9.58)*(1-smooth(-0.94,0.12,d.z))
                    q.y+=0.051*cos(d.x*8.92)*smooth(-0.02,-0.90,d.z)
                } else {
                    q.x+=0.111*digit*d.z
                    q.z-=0.067*digit*d.x
                }
                if d.y<0 {q.y*=1.248-0.248*d.y*d.y}
            }
            return center+q*radii
        }
        for (a,b,c) in [(east,up,south),(up,south,east),(south,east,up)] {
            for sign:Float in [-1,1] {
                for row in 0...slices {
                    for col in 0...slices {
                        let u=2*Float(col)/Float(slices)-1,w=2*Float(row)/Float(slices)-1
                        let d=normalize(a*sign+b*(u*sign)+c*w)
                        let t=normalize(cross(d,abs(d.y)<0.89 ? up:east))
                        let y=cross(d,t)
                        let h:Float=0.009
                        let du=shape(normalize(d+t*h))-shape(normalize(d-t*h))
                        let dv=shape(normalize(d+y*h))-shape(normalize(d-y*h))
                        let n=normalize(cross(du,dv))
                        let k=start
                        let intensity:Float=claw ? 0.66+0.53*d.z:0.69-0.27*d.y+0.09*d.z
                        let q=shape(d)
                        add(q,n,skin*intensity,claw ? 133:132,q.x+0.31*q.y,q.z+0.61*q.y)
                        if col>0 && row>0 {
                            let j=k-UInt32(slices+1)
                            face(j-1,j,k,k-1)
                        }
                    }
                }
            }
        }
    }

    func pawSole(_ level:Int,_ cat:Bool) {
        let neutral=cat ? rgb(0x784d52):rgb(0x403637)
        cushion(level,V(0,0.0149,-0.011),V(0.0257,0.0093,0.0265),neutral,0,1)
        for (j,z) in ([0.031,0.041,0.039,0.028] as [Float]).enumerated() {
            let side=Float(j)-1.5,outer=abs(side)>1
            let pad=cat && j==2 ? rgb(0xb97779):neutral
            let x=side*0.0196
            let p=V(x,0.0143,z+0.004)
            cushion(level,p,V(outer ? 0.0088:0.0094,0.00865,0.0138),pad,side)
            if !cat {
                let horn=j==0 ? rgb(0x6f5c4a):rgb(0x473b34)
                cushion(level,V(x,0.0197,z+0.0214),V(0.00362,0.0043,0.0105),horn,side,2)
            }
        }
    }

    func carpalPad(_ level:Int) {
        cushion(level,V(0,0.008,-0.02295),V(0.0105,0.0115,0.0064),rgb(0x796761),0,1)
    }
}
