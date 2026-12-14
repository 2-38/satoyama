import simd
import Foundation

// One trunk-to-tip sweep keeps the silhouette continuous even when
// the camera is on the underside. Parallel transport avoids flipped bark.
private struct Knot {
    var p:V
    var r:Float
    init(_ p:V,_ r:Float) {self.p=p;self.r=r}
}

extension Mesh {
    private func cambium(_ path:[Knot],_ level:Int) {
        let sides=[7,15,34,74][level], steps=[2,4,8,15][level]
        var axis=east,distance:Float=0
        var prev=path[0].p
        func tangent(_ j:Int)->V {
            let a=path[max(j-1,0)].p,b=path[j].p,c=path[min(path.count-1,j+1)].p
            if j==0 {return avianSafeNorm(c-b)}
            if j==path.count-1 {return avianSafeNorm(b-a)}
            return avianSafeNorm(avianSafeNorm(b-a)+avianSafeNorm(c-b))
        }
        for j in 1..<path.count {
            let a=path[j-1],b=path[j]
            let step=length(b.p-a.p)
            let left=tangent(j-1)*step
            let right=tangent(j)*step
            for i in (j==1 ? 0:1)...steps {
                let f=Float(i)/Float(steps)
                let h=f*f,k=1-f
                let smoothStep=h*(3-2*f)
                let p=avianMix(a.p,b.p,smoothStep)+left*(f*k*k)-right*(k*h)
                let t=(b.p-a.p)*(6*f*k)+left*(k*(1-3*f))+right*(f*(3*f-2))
                let dir=avianSafeNorm(t)
                if i==0 {axis=abs(dir.y)>0.824 ? east:up}
                axis=avianSafeNorm(axis-dir*dot(axis,dir))
                let lateral=avianSafeNorm(cross(dir,axis))
                let r=a.r+(b.r-a.r)*smoothStep
                distance+=length(p-prev)
                prev=p
                let u=distance*5.461
                let taper=(a.r-b.r)/step
                for w in 0...sides {
                    let v=Float(w%sides)/Float(sides)
                    let rad=tau*v
                    let grain=rad+0.059*sin(5*u+4*rad)
                    let pith=0.067*sin(4*grain+2*u)*sin(u*4.73)+0.033*sin(8*rad+7*u)
                    let seam=0.012*cos(17*grain+u*3.55)
                    let normal=axis*cos(rad)+lateral*sin(rad)
                    let point=p+normal*r*(1+pith+seam)
                    let bend=(axis*sin(rad)-lateral*cos(rad))*(0.179*cos(8*rad+7*u)-0.137*sin(17*grain+u*3.55))
                    let n=avianSafeNorm(normal+dir*taper+bend)
                    let idx=start
                    let stain=0.934+0.066*sin(rad*13+u*5.6)
                    add(point,n,V(repeating:stain),103,Float(w)/Float(sides),distance)
                    if (j>1 || i>0) && w>0 {
                        let q=idx-UInt32(sides+1)
                        face(q-1,q,idx,idx-1)
                    }
                }
            }
        }
        let k=start
        let end=path[path.count-1].p
        add(end,tangent(path.count-1),V(repeating:1),103,0.5,distance)
        for w in 0..<UInt32(sides) {self.i += [k,k-1-w,k-2-w]}
    }
    func divingPerch(_ level:Int) {
        let root=V(2.674,1.2713,5.2)
        let path=[
            Knot(V(3.27,0.42,5.133)-root,0.047),
            Knot(V(3.12,0.734,5.238)-root,0.037),
            Knot(V(2.932,1.024,5.289)-root,0.031),
            Knot(V(2.766,1.216,5.309)-root,0.0221),
            Knot(V(0.029,-0.014,0.083),0.0166),
            Knot(V(0,0,0.048),0.013),
            Knot(V(0,0,0.024),0.0127),
            Knot(V(0,0,-0.024),0.01245),
            Knot(V(0,0,-0.054),0.0116),
            Knot(V(-0.063,0.008,-0.153),0.0072),
            Knot(V(-0.153,-0.029,-0.286),0.0038),
            Knot(V(-0.201,-0.046,-0.397),0.0012)]
        cambium(path,level)
    }
    func branchPerch(_ level:Int,_ winter:Bool) {
        let a=winter ? V(-0.84,-0.13,-0.50):V(-0.57,-0.13,-0.35)
        let b=V(-0.081,0,0)
        let c=avianMix(a,b,0.59)+V(0,-0.024,0.036)
        let path=[
            Knot(a,0.028),Knot(avianMix(a,c,0.5)+up*0.035,0.021),
            Knot(c,0.017),Knot(avianMix(c,b,0.5)+V(0.023,0.003,0.038),0.012),
            Knot(b,0.0091),Knot(V(-0.048,0,0),0.0081),
            Knot(V(0.038,0,0),0.00795),Knot(V(0.058,0,0),0.0079),
            Knot(V(0.079,0.003,-0.026),0.0066),
            Knot(V(0.099,0.011,-0.094),0.0048),
            Knot(V(0.112,0.015,-0.218),0.00147)]
        cambium(path,level)
    }
}
