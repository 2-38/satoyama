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
    // A single hair can span many pixels along its length and only a
    // fraction of a pixel across. Carry its centreline and physical radius
    // to the translucent pass so subpixel tips can taper without breaking.
    private func vibrissa(_ arc:[V],_ root:Float,_ tip:Float,_ tint:V) {
        if !instanced {strand(arc,root,tip,tint,0,5);return}
        let g=gauze ?? Mesh()
        gauze=g
        g.base=base;g.right=right;g.forward=forward
        let end=arc.count-1
        for j in arc.indices {
            let axis=normalize(arc[min(end,j+1)]-arc[max(0,j-1)])
            let t=Float(j)/Float(end)
            let r=root*(1-t)+tip*t
            let k=g.start
            g.add(arc[j],axis,tint,97,-r,t)
            g.add(arc[j],axis,tint,97,r,t)
            if j>0 {g.face(k-2,k-1,k+1,k)}
        }
    }
    private func rhinarium(_ center:V,_ r:V,_ nose:V,_ lobe:Float,
                           _ head:V,_ tilt:simd_float3x3,_ skull:CompanionSkull,
                           _ size:Float,_ detail:Bool) {
        let width = detail ? 72 : 16, height = detail ? 38 : 8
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
                // The external nostril opens laterally through a narrow slit.
                let slit=(y+0.045+0.44*(abs(x)-0.56))/0.088
                let fold=smooth(0.49,0.81,abs(x))*exp(-slit*slit)*smooth(0.01,0.46,z)
                let top=1-0.105*smooth(0.37,1,y)
                let q=V(x*(1+lobe*y)*(1-0.058*fold),y*top-0.108*x*x,z-0.46*pocket-0.12*groove-0.113*fold)
                let sign:Float=x<0 ? -1:1
                let n=normalize(V(x-1.8*sign*dx*pocket,y-lobe*x*x-1.8*dy*pocket,z))
                let col=nose*max(0.05,1-0.9*pocket-0.28*groove-0.62*fold)
                add(((head+tilt*skull.local(center+q*r))*size),tilt*n,col,43,x,y)
                if j>0 && l>0 {
                    let a = k+UInt32(j*(width+1)+l), b=a-UInt32(width+1)
                    face(b-1,b,a,a-1)
                }
            }
        }
    }
    func wildMuzzle(_ hare:Bool,_ head:V,_ tilt:simd_float3x3,_ skull:CompanionSkull,
                    _ size:Float,_ t:Float,_ detail:Bool) {
        let muzzle:Float=hare ? 0.1535:0.214
        let y:Float=hare ? -0.047:-0.061
        let sniff:Float=hare ? 0.0018*sin(t*22) : 0.00057*sin(t*11.6)
        let center=V(0,y+sniff*0.3,muzzle+sniff)
        let extent=hare ? V(0.0112,0.0078,0.009) : V(0.0198,0.0139,0.0147)
        let colour=hare ? rgb(0x87544c):rgb(0x332d2a)
        rhinarium(center,extent,colour,hare ? 0.49:0.23,head,tilt,skull,size,detail)
        guard detail else {return}
        func mark(_ p:V)->V { (head+tilt*p)*size }
        var rng=RNG(seed:874)
        for s:Float in [-1,1] {
            for j in 0..<(hare ? 16:13) {
                let row=Float(j%5)-2
                let band=Float(j/5)
                let root=V(s*(hare ? 0.024:0.020), y-0.008+row*0.0038, muzzle-0.018-0.009*band-rng.r(-0.001,0.005))
                let tint=hare ? rgb(0xdac6a5):rgb(0x654b3c)
                let rise=rng.r(-0.014,0.014)+0.021*row
                let length=rng.r(0.067,hare ? 0.147:0.128)
                let sweep=rng.r(-0.128,0.097)-0.157*band
                let drop=rng.r(0.007,0.034)
                var nodes=[V]()
                for i in 0...14 {
                    let u=Float(i)/14
                    let q=V(s*length*(1-0.142*u*u),rise-drop*u+0.37*sniff,length*(sweep-0.25*u))
                    nodes.append(mark(root+u*q))
                }
                vibrissa(nodes,0.000226*size,0.000025*size,tint*rng.r(0.81,1.26))
            }
            // Supraorbital vibrissae above the upper lid.
            for j in 0..<4 {
                let root=hare ? V(s*0.076,0.028,0.053):V(s*0.047,0.021,0.072)
                let q=root + V(0,Float(j)*0.002,-0.004*Float(j))
                let d=V(s*rng.r(0.032,0.044),rng.r(0.019,0.043),rng.r(-0.024,0.003))
                vibrissa([mark(q),mark(q+d*0.51+up*0.004),mark(q+d)],0.00028*size,0.000033*size,rgb(0xab9274))
            }
        }
    }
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
        #if DETAIL_STUDY
        if measuringFace {contactMarks.append(base+rotate(mark(center)))}
        #endif
        rhinarium(center,r,cat ? rgb(0xb46459):rgb(0x3a3130),cat ? 0.55:0.27,head,tilt,skull,size,detail)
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
                    var arc=[mark(root)]
                    for a in 1...12 {
                        let v=Float(a)/12
                        let step=V(s*v,v*(rise-drop*v),v*(reach-0.44*v))
                        arc.append(mark(root+step*length))
                    }
                    vibrissa(arc,size*(cat ? 0.00046:0.00038),size*0.000038,color)
                }
            }
        }
    }
}
