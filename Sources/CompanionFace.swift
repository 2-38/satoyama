import simd

// The game's existing growth curve drives face development. The coefficients
// below are art direction, not measurements of a particular breed. Apply the
// same local deformation to skin, eyes, nose, whiskers and drinking contact.
struct CompanionSkull {
    let young: Float
    let cat: Bool
    init(_ cat:Bool, _ scale:Float) {
        self.cat=cat
        young=smooth(0.97,0.36,scale/(cat ? 0.56:0.72))
    }
    func local(_ p: V) -> V {
        if young<=0 {return p}
        let upper=smooth(0.005,0.084,p.y)
        let lower=smooth(-0.015,-0.062,p.y)
        let bridge=smooth(0.078,cat ? 0.151:0.20,p.z)
        let x=p.x*(1+0.18*young)
        let crown=upper*(1-0.74*smooth(0.088,0.20,p.y))
        let y=p.y*(1+young*(0.25*crown-0.09*lower))
        let z=p.z+(0.078-p.z)*bridge*(cat ? 0.14:0.30)*young
        return V(x,y,z)
    }
}

extension Mesh {
    // Model space in metres, before bone motion or inherited size. The two
    // eyelids, cornea, whisker roots and nose follow the same head transform.
    func companionFace(cat: Bool, skull:CompanionSkull, head: V, tilt: simd_float3x3, size: Float,
                       t: Float, light: Float, feeding: Float, detail: Bool) {
        func mark(_ p: V) -> V { (head + tilt*skull.local(p))*size }
        cornea(cat ? "cat":"dog",skull,head,tilt,size,t,light,feeding,detail)
        // A broad base tapers into the philtrum. The two alar folds
        // recess the leather around the nostrils instead of painting dots.
        let center = cat ? V(0,-0.045,0.131) : V(0,-0.051,0.204)
        let r = cat ? V(0.0163,0.0108,0.011) : V(0.025,0.0184,0.019)
        let width = detail ? 40 : 16, height = detail ? 20 : 8
        let nose = cat ? rgb(0xb46459) : rgb(0x3a3130)
        let k = start
        for j in 0...height {
            let y = sin((Float(j)/Float(height)-0.5)*Float.pi)
            let radial = sqrt(max(0,1-y*y))
            for l in 0...width {
                let az=Float(l)*tau/Float(width)-Float.pi
                let x=sin(az)*radial, z=cos(az)*radial
                let dx=(abs(x)-0.54)/0.235, dy=(y-0.028-0.37*(abs(x)-0.54))/0.216
                let pocket=exp(-dx*dx-dy*dy)*smooth(0.2,0.62,z)
                let groove=exp(-x*x*72)*smooth(0.48,-0.68,y)
                let lobe:Float = cat ? 0.55 : 0.27
                let q=V(x*(1+lobe*y),y-0.108*x*x,z-0.44*pocket-0.12*groove)
                let sign:Float=x<0 ? -1:1
                let n=normalize(V(x-1.8*sign*dx*pocket,y-lobe*x*x-1.8*dy*pocket,z))
                let col=nose*(1-0.9*pocket-0.28*groove)
                add(mark(center+q*r),tilt*n,col,43,x,y)
                if j>0 && l>0 {
                    let a = k+UInt32(j*(width+1)+l), b=a-UInt32(width+1)
                    face(b-1,b,a,a-1)
                }
            }
        }
        if detail {
            var random=RNG(seed:1238)
            for s:Float in [-1,1] {
                for j in 0..<(cat ? 11:6) {
                    let height=Float(j%6)-2.5
                    let first=j<6
                    let z:Float = cat ? 0.129 : 0.194
                    let x:Float = (first ? 0.031:0.042) + (cat ? 0:0.006)
                    let root=V(x*s,-0.064+height*0.0043,z-(first ? 0:0.009))
                    let length = random.r(0.85,1.07)*(cat ? 0.119:0.059)
                    let drop = random.r(0.13,0.20)
                    let rise = height*0.177 + random.r(-0.055,0.055)
                    let reach = (first ? 0.48:0.25) + random.r(-0.06,0.06)
                    let color = (cat ? rgb(0xcfc3ad) : rgb(0x8a755e))*random.r(0.84,1.12)
                    var o = mark(root)
                    for a in 1...5 {
                        let v=Float(a)/5
                        let step=V(s*v, v*(rise-drop*v),v*(reach-0.44*v))
                        let p=mark(root+step*length)
                        let radius = size*(cat ? 0.00053:0.00042)
                        rod(o,p,radius*(1.19-0.94*v),radius*(1-0.94*v),color,0,3)
                        o=p
                    }
                }
            }
        }
    }
}
