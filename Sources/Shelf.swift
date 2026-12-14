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
}
