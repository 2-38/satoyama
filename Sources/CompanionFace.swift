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
    var lowerLip:V {local(cat ? V(0,-0.085,0.125):V(0,-0.093,0.173))}
    var nose:V {cat ? V(0,-0.045,0.131):V(0,-0.048,0.191)}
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
                       t: Float, light: Float, feeding: Float, detail: Bool,coat:CompanionCoat) {
        func mark(_ p: V) -> V { (head + tilt*skull.local(p))*size }
        cornea(cat ? "cat":"dog",skull,head,tilt,size,t,light,feeding,detail,coat:coat)
        // A broad base tapers into the philtrum. The two alar folds
        // recess the leather around the nostrils instead of painting dots.
        let center = skull.nose
        let r = cat ? V(0.0163,0.0108,0.011) : V(0.0274,0.0202,0.0206)
        #if DETAIL_STUDY
        if measuringFace {contactMarks.append(base+rotate(mark(center)))}
        #endif
        rhinarium(center,r,cat ? rgb(0xb46459):rgb(0x3a3130),cat ? 0.55:0.27,head,tilt,skull,size,detail)
        guard detail else {return}
        // Staggered follicles. Each root sits 2–4 mm INSIDE the pad in
        // the generated bind mesh. Project through the growth transform
        // before tapering, so that the whole fan follows a kitten's snout.
        var random=RNG(seed:1238)
        let breath=sin(t*3.49)
        let sniff=sin(t*14.5+0.35*breath)*smooth(-0.3,0.85,sin(t*1.91))
        for s:Float in [-1,1] {
            let angle=sin(t*2.04+s)*0.047+0.034*sniff
            for (i,anchor) in Self.padRoots.enumerated() {
                if !cat && (i==3 || i==7 || i==10 || i==11) {continue}
                let z=cat ? anchor.z:anchor.w
                let root=0.001*V(s*anchor.x,anchor.y,z-3)
                let height=(anchor.y+61)*0.040
                let length=random.r(0.8,1.08)*(cat ? 0.127:0.062)
                let sag=random.r(0.16,0.36)+0.045*breath
                let rise=height+random.r(-0.12,0.13)+angle+0.22*feeding
                let reach=0.52-(anchor.x-28)*0.015+random.r(-0.11,0.08)+angle-0.15*feeding
                let curl=random.r(0.37,0.58)
                let tint = cat ? rgb(i%4==0 ? 0xa89581:0xe0d5c6):rgb(i%3==0 ? 0x584131:0x9a8367)
                var arc=[mark(root)]
                for a in 1...17 {
                    let v=Float(a)/17
                    let step=V(s*v*(1-0.12*v*v),v*(rise-sag*v),v*(reach-curl*v))
                    arc.append(mark(root+step*length))
                }
                let width=size*random.r(0.000241,0.000373)
                vibrissa(arc,width,size*0.000023,tint*random.r(0.87,1.11))
            }
            for (j,p) in [V(49,29,94),V(56,30,93),V(62,30,92)].enumerated() {
                let root=V(p.x*s,p.y,p.z)*0.001
                let span:Float=(cat ? 0.078:0.051)*random.r(0.81,1.07)
                let bend=random.r(0.38,0.62)
                var arc=[V]()
                for k in 0...12 {
                    let a=Float(k)/12
                    let lean=0.40+0.17*Float(j)
                    let q=V(s*lean,1-0.29*a+angle,bend-a*0.86)
                    arc.append(mark(root+q*(a*span)))
                }
                vibrissa(arc,0.000247*size,0.000021*size,cat ? rgb(0xb8aea0):rgb(0x735444))
            }
        }
    }

    // Columns are |x|, y and surface depth z on cat and dog, in bind mm.
    static let padRoots:[F] = [
        F(27,-53,139,187),F(29,-60,140,187),F(31,-66,139,186),F(29,-72,138,183),
        F(36,-51,135,182),F(36,-57,137,184),F(39,-64,136,183),F(38,-70,135,182),
        F(44,-53,131,178),F(47,-60,129,178),F(45,-67,130,178),F(50,-57,124,175),
        F(51,-63,122,174)
    ]
}
