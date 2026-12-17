import Foundation
import simd
import Metal

// An interpolated display surface for the model bay. The 288 x 144 input
// remains the authoritative land/water mask. The depth outside the beach
// is a visual approximation, not charted bathymetry.
struct Shelf {
    let width,rows:Int
    let pitch:Float
    let heights,forest:[Float]
    init(_ site:BayRelief) {
        let nx=site.columns,ny=site.rows
        let sample=72/Float(nx)
        let high=site.elevation.max() ?? 0
        let relief=(site.span==72 ? Float(5.95):3.52)/max(230,high)
        let n=site.elevation.count
        var depth=[Float](repeating:48,count:n)
        let land=site.elevation.map{$0>=0}
        // Two chamfer sweeps estimate distance to land or to the waterline.
        // The half-cell convention keeps both sides of a narrow channel.
        for j in 0..<ny {
            for k in 0..<nx {
                let i=j*nx+k
                if k>0 && land[i] != land[i-1] {depth[i]=0.5;depth[i-1]=0.5}
                if j>0 && land[i] != land[i-nx] {depth[i]=0.5;depth[i-nx]=0.5}
            }
        }
        for i in 0..<n {
            if i%nx>0 {depth[i]=min(depth[i],depth[i-1]+1)}
            if i>=nx {
                depth[i]=min(depth[i],depth[i-nx]+1)
                if i%nx>0 {depth[i]=min(depth[i],depth[i-nx-1]+1.414)}
                if i%nx<nx-1 {depth[i]=min(depth[i],depth[i-nx+1]+1.414)}
            }
        }
        for i in (0..<n).reversed() {
            if i%nx<nx-1 {depth[i]=min(depth[i],depth[i+1]+1)}
            if i+nx<n {
                depth[i]=min(depth[i],depth[i+nx]+1)
                if i%nx>0 {depth[i]=min(depth[i],depth[i+nx-1]+1.414)}
                if i%nx<nx-1 {depth[i]=min(depth[i],depth[i+nx+1]+1.414)}
            }
        }
        var y=[Float](repeating:0,count:n)
        var wood=y
        for i in 0..<n {
            let d=depth[i]*sample
            if !land[i] {
                y[i] = -min(0.583,0.052+0.37*d)
                continue
            }
            let k=i%nx,j=i/nx
            let rim=Float(min(min(k,nx-1-k),min(j,ny-1-j)))*sample
            let edge=smooth(0,3,rim)
            let a=site.elevation[i]*relief*(0.17+0.83*edge)
            let beach=min(0.205,0.062+0.338*d)
            y[i]=beach+min(1.31*d,a)*(0.65+0.35*smooth(0.02,0.72,d))
            if site.cover.isEmpty {wood[i]=0.39+0.56*smooth(0,0.419,a)}
            else {
                // WorldCover 2021, major non-water class. The coverage
                // affects natural colours, not the existence of settlements.
                switch site.cover[i] {
                case 10,95:wood[i]=0.998
                case 20:wood[i]=0.76
                case 30,90:wood[i]=0.409
                case 40:wood[i]=0.286
                case 50:wood[i]=0.162
                case 60,70:wood[i]=0.034
                default:wood[i]=0.32+0.46*smooth(0.01,0.297,a)
                }
            }
        }
        func soft(_ source:[Float])->[Float] {
            var x=source,z=source
            for i in 0..<n where i%nx>0 && i%nx<nx-1 {
                x[i]=(source[i-1]+2*source[i]+source[i+1])*0.25
            }
            for i in nx..<(n-nx) {z[i]=(x[i-nx]+2*x[i]+x[i+nx])*0.25}
            return z
        }
        var smoothY=soft(soft(y)),canopy=soft(soft(wood))
        for i in 0..<n {
            let h=0.138*y[i]+0.862*smoothY[i]
            smoothY[i]=land[i] ? max(0.032,h):min(-0.032,h)
            if land[i] {canopy[i]=0.723*canopy[i]+0.277*wood[i]}
        }
        // Insert a midpoint in the coarser bay. The edge cell is repeated
        // along the wood frame so no sliver is left at the south/east lip.
        let mult=nx==288 ? 2:1
        let w=nx*mult,h=ny*mult
        width=w+1;rows=h+1;pitch=72/Float(w)
        func dense(_ a:[Float])->[Float] {
            var v=[Float]();v.reserveCapacity((w+1)*(h+1))
            for z in 0...h {
                let j=min(ny-1,z/mult),b=min(ny-1,j+1)
                for x in 0...w {
                    let k=min(nx-1,x/mult),r=min(nx-1,k+1)
                    var q=a[j*nx+k]
                    if x%mult>0 {q=0.5*(q+a[j*nx+r])}
                    if z%mult>0 {
                        var t=a[b*nx+k]
                        if x%mult>0 {t=0.5*(t+a[b*nx+r])}
                        q=(t+q)*0.5
                    }
                    v.append(q)
                }
            }
            return v
        }
        heights=dense(smoothY);forest=dense(canopy)
    }

    func point(_ x:Int,_ z:Int)->V {
        V(Float(x)*pitch-36,heights[z*width+x],Float(z)*pitch-84)
    }
    func bed(_ device:MTLDevice)->MTLTexture? {
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r16Float,
                                                               width:width,height:rows,mipmapped:false)
        descriptor.usage = .shaderRead;descriptor.storageMode = .shared
        guard let texture=device.makeTexture(descriptor:descriptor) else {return nil}
        heights.map(Float16.init).withUnsafeBytes {
            texture.replace(region:MTLRegionMake2D(0,0,width,rows),mipmapLevel:0,
                            withBytes:$0.baseAddress!,bytesPerRow:width*2)
        }
        return texture
    }
    func tile(_ m:Mesh,_ seed:UInt64) {
        var rng=RNG(seed:seed ^ 0x4f3d21cd)
        let stride=UInt32(width)
        let start=m.start
        let dark=rgb(0x344628),mid=rgb(0x727a39)
        let pale=rgb(0xa4935f)
        m.v.reserveCapacity(m.v.count+heights.count)
        m.i.reserveCapacity(m.i.count+(width-1)*(rows-1)*6)
        for z in 0..<rows {
            for x in 0..<width {
                let j=z*width+x,p=point(x,z)
                let a=point(min(x+1,width-1),z)-point(max(x-1,0),z)
                let b=point(x,min(z+1,rows-1))-point(x,max(z-1,0))
                let n=normalize(cross(b,a))
                let f=forest[j]
                let v=smooth(0.19,0.89,f)
                let marsh=smooth(0.046,0.279,f)
                let c=pale*(1-marsh)+mid*marsh*(1-v)+dark*v
                m.add(p,n,c*rng.r(0.944,1.056),114,f,n.y)
                if x==0 || z==0 {continue}
                let k=UInt32(j)+start
                let a0=point(x-1,z-1),a1=point(x-1,z),b0=point(x,z-1)
                // Pick the shorter diagonal. The same triangles carry
                // vegetation, so a steep ridge cannot float above its roots.
                let main=abs(p.y-a0.y)<=abs(a1.y-b0.y)
                if main {m.face(k-stride-1,k-stride,k,k-1)}
                else {m.face(k-stride,k,k-1,k-stride-1)}
                if max(max(a0.y,a1.y),max(b0.y,p.y)) < -0.159 {continue}
                if min(min(x,width-x),min(z,rows-z))<3 {continue}
                let x0=rng.r(),v0=rng.r()
                var q=V.zero
                if main {
                    q=a0*(1-max(x0,v0))+p*min(x0,v0)
                    q+=(x0>v0 ? b0:a1)*abs(x0-v0)
                } else {
                    q=x0+v0<1 ? a0*(1-x0-v0)+b0*x0+a1*v0:p*(x0+v0-1)+a1*(1-x0)+b0*(1-v0)
                }
                let rock=1-smooth(0.463,0.777,n.y)
                let beach=1-smooth(0.059,0.263,abs(q.y))
                let cover=smooth(0.074,0.746,f)
                let grove=0.523+0.238*sin(3.33*q.x+q.z)+0.211*cos(q.z*4.32+q.x*2.38)
                let cliff=rock*(1-0.88*cover)*(1.1-grove)
                if rng.r() < beach*0.135+cliff*0.098 {
                    let reach=rng.r(0.034,0.124)*(0.682+0.44*rock)
                    let h=reach*rng.r(0.57,1.53)
                    let z=dir(rng.r(-0.77,0.12)+sin(q.x*0.813+0.39*q.z))
                    let tint=V(1.05,1.059,1.1)*rng.r(0.843,1.34)
                    m.fit(.reef,q-up*(0.45*h),cross(up,z)*reach,up*h,z*reach*1.21,
                          tint,size:reach*2,bounds:2.36*reach,phase:rng.r(0,tau))
                } else if q.y>0.11 && n.y>0.26 {
                    let density=(0.027+0.253*cover+0.169*rock*cover)*(0.328+1.03*grove)
                    if rng.r()<density {
                        let h=rng.r(0.159,0.311)*(0.613+0.419*cover)*(0.858+0.22*grove)
                        let z=dir(rng.r(0,tau))
                        let pine=rng.r() > 0.786-0.203*rock
                        let girth=h*(pine ? rng.r(0.273,0.486):rng.r(0.509,0.736))
                        let spring=0.81*rng.r(0,1)+0.19*grove
                        let cold=V(0.173,0.232,0.127),fresh=V(0.352,0.397,0.155)
                        let tint=(cold+(fresh-cold)*spring)*(pine ? 0.863:1)
                        m.fit(pine ? .shorePine:.oakCopse,q-up*0.037,
                              cross(up,z)*girth,up*h,z*girth,tint,size:1.13*girth,
                              bounds:h*1.32,phase:rng.r(0,tau))
                    }
                }
            }
        }
        for x in 0..<(width-1) {
            for z in [0,rows-1] {
                let a=point(x,z),b=point(x+1,z)
                let inner=z>0
                m.quad(a,b,V(b.x,-0.9,b.z),V(a.x,-0.9,a.z),inner ? V(repeating:0.844):timber,
                       inner ? 116:19,south*(inner ? 1:-1))
            }
        }
        for z in 0..<(rows-1) {
            for x in [0,width-1] {
                let a=point(x,z),b=point(x,z+1)
                m.quad(a,b,V(b.x,-0.9,b.z),V(a.x,-0.9,a.z),timber,19,east*(x==0 ? -1:1))
            }
        }
    }

    // Render-only organic coastal apron beyond the diorama cut-off edges.
    // Gated by vistaBlend(u) in vertex shaders so zoomed-out tabletop views
    // keep the exact wooden box silhouette while in-world vistas see natural
    // headlands, coves and submerged shoals instead of straight ruler cuts.
    func outerShore(_ m:Mesh,_ seed:UInt64) {
        struct RimSample {
            let pos:V
            let out:V
            let wood:Float
            let maxReach:Float
            let insideBay:Bool
            let arc:Float
        }
        var rng=RNG(seed:seed ^ 0x6b2a91e5)
        let dark=rgb(0x344628),mid=rgb(0x727a39),pale=rgb(0xa4935f)

        func coveNoise(_ s:Float,_ salt:Float)->Float {
            let a=0.5+0.5*sin(s*0.17+salt*1.7+0.85*sin(s*0.071-salt))
            let b=0.5+0.5*sin(s*0.41-salt*2.3+0.62*cos(s*0.23+salt*0.9))
            let c=0.5+0.5*sin(s*1.03+salt*3.1)
            let d=0.5+0.5*cos(s*2.21-salt*1.3)
            return 0.44*a+0.30*b+0.17*c+0.09*d
        }
        func knollNoise(_ p:V)->Float {
            let a=0.5+0.5*sin(p.x*0.31+p.z*0.27+0.7*cos(p.x*0.13-p.z*0.19))
            let b=0.5+0.5*cos(p.x*0.79-p.z*0.64+0.5*sin(p.x*0.43+p.z*0.51))
            return 0.62*a+0.38*b
        }
        func emitStrip(_ samples:[RimSample],_ salt:Float) {
            guard samples.count>=2 else {return}
            let rings=10
            let cols=samples.count
            let rowsOut=rings+1
            // Smooth land-reach profile along the rim so headlands round naturally at waterlines.
            var rawReach=[Float](repeating:0,count:cols)
            for i in 0..<cols {
                let s=samples[i]
                let h0=s.pos.y
                if h0<=0.008 {continue}
                let landFactor=smooth(0.008,0.095,h0)
                let wave=0.22+0.98*pow(coveNoise(s.arc,salt),1.12)
                rawReach[i]=landFactor*s.maxReach*wave
            }
            // Two gentle smoothing passes along the rim prevent pinched spikes where land meets water.
            var reach=rawReach
            for _ in 0..<2 {
                var next=reach
                for i in 1..<(cols-1) {
                    next[i]=0.25*reach[i-1]+0.5*reach[i]+0.25*reach[i+1]
                }
                reach=next
            }
            // Build displaced grid (cols × rowsOut).
            var pts=[V](repeating:.zero,count:cols*rowsOut)
            var woods=[Float](repeating:0,count:cols*rowsOut)
            for i in 0..<cols {
                let s=samples[i]
                let h0=max(0,s.pos.y)
                let L=reach[i]
                let targetY:Float=s.insideBay ? -0.69:-0.27
                for r in 0...rings {
                    let u=Float(r)/Float(rings)
                    let idx=i*rowsOut+r
                    if r==0 {
                        pts[idx]=s.pos
                        woods[idx]=s.wood
                        continue
                    }
                    let xz=s.pos+s.out*(L*u)
                    let landFade=pow(max(0,1-u/0.82),1.32)
                    let knoll:Float = s.insideBay ? 0:
                        (0.06+0.34*smooth(0.06,0.52,h0))*(0.32+0.68*knollNoise(xz))*sin(u*Float.pi)*(1-u)*smooth(0.02,0.14,h0)
                    let sub=smooth(0.66,1.0,u)
                    let y = L>0.01 ? (h0*landFade+knoll+targetY*sub) : s.pos.y
                    pts[idx]=V(xz.x,y,xz.z)
                    let blotch=knollNoise(V(xz.x*1.7+3.1,0,xz.z*1.7-2.4))-0.5
                    woods[idx]=max(0,min(1,s.wood*(1-0.28*u)+0.34*blotch*smooth(0.05,0.55,u)))
                }
            }
            // Skip strips that never rise above water.
            if !reach.contains(where:{$0>0.05}) {return}
            let start=m.start
            for i in 0..<cols {
                for r in 0...rings {
                    let idx=i*rowsOut+r
                    let p=pts[idx]
                    let i0=max(0,i-1),i1=min(cols-1,i+1)
                    let r0=max(0,r-1),r1=min(rings,r+1)
                    let ds=pts[i1*rowsOut+r]-pts[i0*rowsOut+r]
                    let dr=pts[i*rowsOut+r1]-pts[i*rowsOut+r0]
                    var n=cross(ds,dr)
                    let len=length(n)
                    if len<1e-5 {n=up} else {n/=len; if n.y<0 {n = -n}}
                    let f=woods[idx]
                    let v=smooth(0.19,0.89,f)
                    let marsh=smooth(0.046,0.279,f)
                    let c=pale*(1-marsh)+mid*marsh*(1-v)+dark*v
                    m.add(p,n,c*rng.r(0.944,1.056),297,f,n.y)
                }
            }
            // Emit quads and matching coastal trees/reefs strictly where apron extends outward.
            for i in 1..<cols {
                if reach[i-1]<=0.05 && reach[i]<=0.05 {continue}
                for r in 1...rings {
                    let k00=start+UInt32((i-1)*rowsOut+(r-1))
                    let k01=start+UInt32((i-1)*rowsOut+r)
                    let k10=start+UInt32(i*rowsOut+(r-1))
                    let k11=start+UInt32(i*rowsOut+r)
                    let a0=pts[(i-1)*rowsOut+(r-1)],a1=pts[(i-1)*rowsOut+r]
                    let b0=pts[i*rowsOut+(r-1)],p=pts[i*rowsOut+r]
                    let main=abs(p.y-a0.y)<=abs(a1.y-b0.y)
                    if main {m.face(k00,k10,k11,k01)}
                    else {m.face(k10,k11,k01,k00)}
                    if !m.instanced || r==rings {continue}
                    let minY=min(min(a0.y,a1.y),min(b0.y,p.y))
                    let maxY=max(max(a0.y,a1.y),max(b0.y,p.y))
                    if maxY < 0.08 {continue}
                    // Exact quad area (sum of both triangles) scaled to Shelf.tile cell density (pitch*pitch).
                    let area = main ? 0.5*(length(cross(b0-a0,p-a0))+length(cross(p-a0,a1-a0)))
                                    : 0.5*(length(cross(b0-a0,a1-a0))+length(cross(p-b0,a1-b0)))
                    let uMid=(Float(r)-0.5)/Float(rings)
                    // Match Shelf.tile density seamlessly across the old boundary, then feather organically
                    // toward the outer shoreline using 2D noise so no straight density line appears.
                    let center=(a0+a1+b0+p)*0.25
                    let lobe=knollNoise(V(center.x*0.95-1.4,0,center.z*0.95+2.1))
                    let organicFade=1-smooth(0.32+0.36*lobe,0.88,uMid)
                    let cellScale=min(42.0,area/max(0.008,pitch*pitch))*(0.22+0.78*organicFade)
                    let tries=max(1,Int(ceil(cellScale)))
                    let probScale=cellScale/Float(tries)
                    let f=0.25*(woods[(i-1)*rowsOut+(r-1)]+woods[(i-1)*rowsOut+r]+woods[i*rowsOut+(r-1)]+woods[i*rowsOut+r])
                    var nq=cross(b0-a0,a1-a0)
                    let nl=length(nq)
                    if nl<1e-5 {nq=up} else {nq/=nl; if nq.y<0 {nq = -nq}}
                    let rock=1-smooth(0.463,0.777,nq.y)
                    let cover=smooth(0.074,0.746,f)
                    for _ in 0..<tries {
                        let x0=rng.r(),v0=rng.r()
                        // Exact barycentric sample on the rendered triangles so roots & rocks stay 100% grounded.
                        var q=V.zero
                        if main {
                            q=a0*(1-max(x0,v0))+p*min(x0,v0)+(x0>v0 ? b0:a1)*abs(x0-v0)
                        } else {
                            q=x0+v0<1 ? a0*(1-x0-v0)+b0*x0+a1*v0:p*(x0+v0-1)+a1*(1-x0)+b0*(1-v0)
                        }
                        // Ensure anchor stays strictly outside the box (or south of -48 on south cape)
                        // so tabletop vistaBlend(u)==0 clips 100% of apron flora cleanly.
                        let outside = abs(q.x)>36.02 || q.z < -84.02 || q.z > -47.98
                        if !outside {continue}
                        let beach=1-smooth(0.059,0.263,abs(q.y))
                        let grove=0.523+0.238*sin(3.33*q.x+q.z)+0.211*cos(q.z*4.32+q.x*2.38)
                        let cliff=rock*(1-0.88*cover)*(1.1-grove)
                        if q.y>0.09 && minY>0.0 && rng.r() < (beach*0.135+cliff*0.098)*probScale {
                            let sz=rng.r(0.034,0.124)*(0.682+0.44*rock)
                            let h=sz*rng.r(0.57,1.53)
                            let zd=dir(rng.r(-0.77,0.12)+sin(q.x*0.813+0.39*q.z))
                            let tint=V(1.05,1.059,1.1)*rng.r(0.843,1.34)
                            m.fit(.reef,q-up*(0.45*h),cross(up,zd)*sz,up*h,zd*sz*1.21,
                                  tint,size:sz*2,bounds:2.36*sz,phase:rng.r(0,tau))
                        } else if q.y>0.15 && minY>0.015 && nq.y>0.26 {
                            let density=(0.027+0.253*cover+0.169*rock*cover)*(0.328+1.03*grove)*probScale
                            if rng.r()<density {
                                let h=rng.r(0.159,0.311)*(0.613+0.419*cover)*(0.858+0.22*grove)
                                let zd=dir(rng.r(0,tau))
                                let pine=rng.r() > 0.786-0.203*rock
                                let girth=h*(pine ? rng.r(0.273,0.486):rng.r(0.509,0.736))
                                let spring=0.81*rng.r(0,1)+0.19*grove
                                let cold=V(0.173,0.232,0.127),fresh=V(0.352,0.397,0.155)
                                let tint=(cold+(fresh-cold)*spring)*(pine ? 0.863:1)
                                m.fit(pine ? .shorePine:.oakCopse,q-up*0.048,
                                      cross(up,zd)*girth,up*h,zd*girth,tint,size:1.13*girth,
                                      bounds:h*1.32,phase:rng.r(0,tau))
                            }
                        }
                    }
                }
            }
        }

        // Subsample stride along rim (~0.5 m spacing keeps geometry lightweight while curves stay smooth).
        let step=max(1,Int(round(0.5/pitch)))
        func sampleIndices(_ count:Int)->[Int] {
            var idx=[Int]()
            var v=0
            while v<count-1 {idx.append(v);v+=step}
            if idx.last != count-1 {idx.append(count-1)}
            return idx
        }
        let xIdx=sampleIndices(width)
        let zIdx=sampleIndices(rows)

        // 1) One continuous watertight outer perimeter:
        //    SW south lip -> SW corner -> West -> NW corner -> North -> NE corner -> East -> SE corner -> SE south lip.
        var outer=[RimSample]()
        var arc:Float=0
        var prevPos:V?
        func appendOuter(_ p:V,_ out:V,_ wood:Float,_ reachCap:Float,_ inside:Bool=false) {
            if let prev=prevPos {arc+=length(p-prev)}
            prevPos=p
            outer.append(RimSample(pos:p,out:out,wood:wood,maxReach:reachCap,insideBay:inside,arc:arc))
        }
        // SW south headland lip (z = -48, x from -19.5 down to -36, clear of boathouses & kelp).
        for x in xIdx.reversed() where x>0 {
            let p=point(x,rows-1)
            if p.x > -19.5 {continue}
            let w=forest[(rows-1)*width+x]
            let harborFade=smooth(-19.5,-23.5,p.x)
            let cap=(2.2+2.4*smooth(0.04,0.52,p.y))*harborFade
            appendOuter(p,V(0,0,1),w,cap,true)
        }
        // SW corner fan around (-36, -48) smoothly transitioning south lip -> west headland.
        do {
            let p=point(0,rows-1),w=forest[(rows-1)*width]
            let southCap=2.2+2.4*smooth(0.04,0.52,p.y)
            let westCap=6.4+8.6*smooth(0.04,0.62,p.y)
            for k in 0..<6 {
                let t=Float(k)/6.0
                let ang=t*Float.pi*0.5
                let out=V(-sin(ang),0,cos(ang))
                let cap=southCap+(westCap-southCap)*smooth(0,1,t)
                arc+=0.55
                outer.append(RimSample(pos:p,out:out,wood:w,maxReach:cap,insideBay:k<=1,arc:arc))
            }
            prevPos=p
        }
        // West edge (x = 0, z from rows-1 down to 0)
        for z in zIdx.reversed() {
            let p=point(0,z),w=forest[z*width]
            let cap=6.4+8.6*smooth(0.04,0.62,p.y)
            appendOuter(p,V(-1,0,0),w,cap)
        }
        // NW corner fan around (-36, -84)
        do {
            let p=point(0,0),w=forest[0],cap=6.4+8.6*smooth(0.04,0.62,p.y)
            for k in 1..<6 {
                let ang=Float(k)*Float.pi*0.5/6.0
                arc+=0.55
                outer.append(RimSample(pos:p,out:V(-cos(ang),0,-sin(ang)),wood:w,maxReach:cap,insideBay:false,arc:arc))
            }
            prevPos=p
        }
        // North edge (z = 0, x from 0 to width-1)
        for x in xIdx {
            let p=point(x,0),w=forest[x]
            let cap=5.8+8.2*smooth(0.04,0.62,p.y)
            appendOuter(p,V(0,0,-1),w,cap)
        }
        // NE corner fan around (+36, -84)
        do {
            let p=point(width-1,0),w=forest[width-1],cap=6.4+8.6*smooth(0.04,0.62,p.y)
            for k in 1..<6 {
                let ang=Float(k)*Float.pi*0.5/6.0
                arc+=0.55
                outer.append(RimSample(pos:p,out:V(sin(ang),0,-cos(ang)),wood:w,maxReach:cap,insideBay:false,arc:arc))
            }
            prevPos=p
        }
        // East edge (x = width-1, z from 0 to rows-1)
        for z in zIdx {
            let p=point(width-1,z),w=forest[z*width+width-1]
            let cap=6.4+8.6*smooth(0.04,0.62,p.y)
            appendOuter(p,V(1,0,0),w,cap)
        }
        // SE corner fan around (+36, -48) smoothly transitioning east headland -> south lip.
        do {
            let p=point(width-1,rows-1),w=forest[(rows-1)*width+width-1]
            let eastCap=6.4+8.6*smooth(0.04,0.62,p.y)
            let southCap=2.2+2.4*smooth(0.04,0.52,p.y)
            for k in 1...6 {
                let t=Float(k)/6.0
                let ang=t*Float.pi*0.5
                let out=V(cos(ang),0,sin(ang))
                let cap=eastCap+(southCap-eastCap)*smooth(0,1,t)
                arc+=0.55
                outer.append(RimSample(pos:p,out:out,wood:w,maxReach:cap,insideBay:k>=5,arc:arc))
            }
            prevPos=p
        }
        // SE south headland lip (z = -48, x from 36 down to 21.5, clear of ferry & kelp).
        for x in xIdx.reversed() where x<width-1 {
            let p=point(x,rows-1)
            if p.x < 21.5 {break}
            let w=forest[(rows-1)*width+x]
            let harborFade=smooth(21.5,25.5,p.x)
            let cap=(2.2+2.4*smooth(0.04,0.52,p.y))*harborFade
            appendOuter(p,V(0,0,1),w,cap,true)
        }
        emitStrip(outer,1.37)
    }
}
