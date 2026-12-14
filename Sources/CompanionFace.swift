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
        let clock = t / (cat ? 5.76 : 4.38)
        let beat = (clock - floor(clock)) - 0.439
        let blink = smooth(cat ? -0.061 : -0.029, 0, beat) * (1-smooth(0.008, cat ? 0.088 : 0.046, beat))
        let lid = max(blink, feeding * 0.35)
        let glancing = sin(t*1.46+2.4) * 0.87 + sin(t*0.79) * 0.29
        let horizon = P(0.00185*glancing, 0.00083*sin(2.04*t) - 0.002*feeding)
        let eyeX:Float = cat ? 0.043 : 0.046
        let radius:Float = cat ? 0.0202 : 0.0176
        let globe:Float = cat ? 0.0248 : 0.023
        let irisR:Float = cat ? 0.0194 : 0.0143
        let columns = detail ? 24 : 10, rows = detail ? 12 : 6
        let pupil:Float = (cat ? 0.73-0.381*light : 0.74-0.125*light)+0.055*skull.young
        let colorID:Float = (cat ? 42 : 41)+pupil*0.31
        for s:Float in [-1,1] {
            for j in 0...columns {
                let u = 2*Float(j)/Float(columns)-1
                let x = radius*u
                let arch = pow(max(0,1-u*u),cat ? 0.70 : 0.77)
                let axis = (cat ? 0.0022 : 0.0037)*u
                let seam = axis - arch*(cat ? 0.0028 : 0.0016)
                let top = (cat ? 0.0118 : 0.0088)*arch*(1+(cat ? 0.05 : 0.27)*u)
                let bottom = cat ? -0.014*sqrt(max(0,1-u*u)) : -0.0083*arch*(1-0.18*u)
                let high = seam*lid+(axis+top)*(1-lid)
                let low = seam*lid+(axis+bottom)*(1-lid)
                let span=UInt32(rows+9)
                for l in -4...rows+4 {
                    let y=low + (high-low)*sat(Float(l)/Float(rows))
                    let z=sqrt(max(0.000005,globe*globe-x*x-y*y))
                    let normal=normalize(V(s*(x+0.10*z),y,z))
                    let depth = 0.1049 + z-globe - 0.186*x
                    var p=V(s*(eyeX+x),y,depth)
                    if l>=0 && l<=rows {
                        let uv = (P(s*x,y)-horizon)/irisR
                        add(mark(p),tilt*normal,V(0,Float(l)/Float(rows),abs(u)),colorID,uv.x,uv.y)
                    } else {
                        // The free margin follows the eye. The outside of each
                        // fold goes back under the fur as the eye shuts.
                        let upLid=l>rows
                        let ring=upLid ? l-rows : -l
                        let lip:Float=upLid ? 1 : -1
                        let taper:Float = 0.40+0.60*arch
                        let edge:Float = upLid ? 0.0021 : 0.00125
                        let wide:Float = cat ? 0.025 : 0.020
                        let upper=axis + lip*wide*taper
                        let d = upper - y
                        let b = (ring==1 ? 0.43 : 1) * edge * taper
                        p.y += ring<3 ? b*lip : d*(ring==3 ? 0.73 : 1.35)
                        p.x += s*u*(ring<3 ? 0.001 : ring==3 ? 0.005 : 0.010)
                        let near:Float = depth + (ring==1 ? 0.0015 : 0.001)
                        p.z = ring < 3 ? near : (ring==3 ? 0.094-0.046*x : 0.073)
                        // Keep the upper fold over the centre during closure.
                        if ring==3 && upLid {p.z+=lid*0.007*arch}
                        let n = normalize(normal+V(s*x*16,lip*(ring==1 ? -0.38 : 0.52),0.24))
                        // A single material per triangle. In particular the
                        // narrow wet rim must never interpolate through IDs
                        // for skin, cloth or hair when meeting the iris.
                        let uv=(P(s*x,y)-horizon)/irisR
                        add(mark(p),tilt*n,V(Float(ring)*0.25,upLid ? 1:0,abs(u)),colorID,uv.x,uv.y)
                    }
                    if j>0 && l > -4 {
                        let a=start-1
                        if s>0 {face(a-span-1,a-1,a,a-span)}
                        else {face(a-span-1,a-span,a,a-1)}
                    }
                }
            }
        }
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
