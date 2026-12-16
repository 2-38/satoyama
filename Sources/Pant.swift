import simd
import Foundation

// Facial deformation stays subordinate to the solved head transform.
// The hinge centre coincides with the root of the aperture in domestic.py.
// All positions are head-local, before age, growth and genes are applied.
struct Pant {
    static let axis=V(0,-0.069,0.11)
    let effort,wind,angle:Float
    let turn:simd_float3x3
    init(_ active:Bool,_ t:Float,_ day:Float,_ pace:Float,_ feeding:Float) {
        // Repeatable short breaths, with an occasional pause to listen.
        let phase=sin(t*0.723-0.47)+0.19*sin(t*1.57)
        let burst=smooth(0.23,0.86,phase)
        let exertion=smooth(0.15,0.70,pace)
        let strength=max(burst*smooth(0.2,0.86,day),exertion*(0.46+0.54*burst))
        effort=active ? strength*(1-smooth(0,0.38,feeding)):0
        wind=cos(t*11.6+0.49*sin(2.6*t))
        angle=effort*(0.577+0.077*wind+0.042*exertion)
        turn=QuadSolver.rotX(angle)
    }
    func bend(_ x:V)->V { Self.axis+turn*(x-Self.axis) }
}

extension Mesh {
    func panting(_ jaw:Pant, _ skull:CompanionSkull, _ head:V, _ tilt:simd_float3x3, _ size:Float) {
        guard jaw.effort>0.01 else {return}
        let flex=jaw.effort
        func point(_ q:V)->V {size*(head+tilt*skull.local(q))}
        // Tooth roots sit behind the lips. Smaller, rounder incisors
        // bridge the gap between the two curved canine teeth.
        let milk=rgb(0xbaab91)
        for s:Float in [-1,1] {
            for j in 0..<7 {
                let tip=j==3
                let x:Float = [0.0045,0.0131,0.021,0.0305,0.038,0.043,0.046][j]
                let z:Float = [0.155,0.154,0.152,0.147,0.139,0.131,0.123][j]
                let h:Float=tip ? 0.0092:j<3 ? 0.0012:0.0049
                let radius:Float=tip ? 0.0045:j<3 ? 0.0038:0.00396
                let y:Float = -0.085+0.022*smooth(0.174,0.084,z)
                let start=V(s*x,y+0.004,z)
                let grow=V(0,-h*flex-0.004,tip ? -0.0035:-0.00062)
                var nodes=[(V,Float,Float)]()
                for k in 0...8 {
                    let u=Float(k)/8
                    let taper:Float=tip ? (1-0.89*u*u):(1-0.28*u-0.55*pow(u,6))
                    let r=radius*taper*size
                    let q=start+grow*u+V(0,0,tip ? 0.0012*sin(Float.pi*u):0)
                    nodes.append((point(q),r,r*1.11))
                }
                sweep(nodes,milk,22,12)
            }
        }
        // A mobile tongue follows the lower jaw behind the incisors.
        // As the jaw opens, the tapered tip reaches beyond the lip
        // and drops under its own weight. At rest it recedes inside.
        let appear=smooth(0.055,0.41,flex)
        if appear<=0 {return}
        let stretch=smooth(0.24,0.95,flex)
        let extensionZ:Float=0.049+(0.064+0.004*jaw.wind)*stretch
        func path(_ u:Float)->V {
            let drape=stretch*max(0,(u-0.405)/0.595)
            let x:Float=0.0047*stretch*u*u*(0.78+0.24*jaw.wind)
            let z:Float=0.107+extensionZ*u-0.027*pow(drape,2.04)
            let h:Float = -0.085+0.022*smooth(0.174,0.084,z)
            let lower=jaw.bend(V(x,h,z))
            let mix:Float=0.54+0.13*smooth(0.22,0.725,u)
            let y:Float=h+(lower.y-h)*mix+stretch*(0.0018*sin(5*u)-0.046*drape*drape*(0.965+0.079*jaw.wind))
            return V(x,y,z)
        }
        let n=48, m=40
        var last=start
        for j in 0...n {
            let u=Float(j)/Float(n)
            let drop=smooth(0.28,1,u)*u*u
            let q=path(u),axis=normalize(path(u+0.001)-path(u-0.001))
            let normal=normalize(cross(axis,V(1,0.145*u*u*stretch,0)))
            let across=cross(normal,axis)
            let r:Float=0.0255+0.002*sin(Float.pi*u)-0.0021*drop
            let round=sqrt(max(0.0007,1-pow(max(0,(u-0.763)/0.237),2)))
            let w=r*round*appear
            let thick:Float=(0.0085-0.0022*drop)*round*appear
            let row=start
            for k in 0..<m {
                let b=Float(k)*tau/Float(m)
                let side=cos(b),top=sin(b)
                let groove=exp(-side*side*41)*smooth(0,0.71,top)
                let dy=thick*(top-0.39*groove+side*side*0.28)
                let along:Float=0.19*smooth(0.79,1,u)+0.86*smooth(0.97,1,u)
                let direction=normalize((across*(0.32*side-1.48*side*groove)+normal*top)*round+axis*along)
                let pink=rgb(0x52202a)+(rgb(0xcc6b73)-rgb(0x52202a))*smooth(0.10,0.88,u)
                let tone:Float=(0.97-0.175*groove+0.045*top)*(0.53+0.47*appear)
                add(point(q+across*(w*side)+normal*dy),tilt*direction,pink*tone,131,side,u)
                if j>0 {
                    let a=UInt32(k),b=UInt32((k+1)%m)
                    face(last+a,last+b,row+b,row+a)
                }
            }
            last=row
        }
    }
}
