import Foundation
import simd
import Metal
import Compression

extension Renderer {
    static func windowLight(_ device:MTLDevice)throws->MTLTexture {
        let x=184,y=80,z=156*4
        let bytes=x*y*z*4
        guard let url=satoyamaBundle.url(forResource:"Home",withExtension:"light",subdirectory:"Assets"),
              let source=try? Data(contentsOf:url,options:.mappedIfSafe), !source.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let d=MTLTextureDescriptor()
        d.textureType = .type3D;d.pixelFormat = .rgba8Unorm;d.storageMode = .shared
        d.width=x;d.height=y;d.depth=z;d.usage = .shaderRead
        guard let volume=device.makeTexture(descriptor:d) else {throw CocoaError(.fileReadUnknown)}
        let grid=UnsafeMutablePointer<UInt8>.allocate(capacity:bytes+1)
        defer {grid.deallocate()}
        let count=source.withUnsafeBytes { raw in
            compression_decode_buffer(grid,bytes+1,raw.bindMemory(to:UInt8.self).baseAddress!,source.count,nil,COMPRESSION_ZLIB)
        }
        guard count==bytes else {throw CocoaError(.fileReadCorruptFile)}
        volume.replace(region:MTLRegionMake3D(0,0,0,x,y,z),mipmapLevel:0,slice:0,withBytes:grid,bytesPerRow:x*4,bytesPerImage:x*y*4)
        return volume
    }
}


/// A clear floor 5.82 m wide. The divider sits in the pier between two
/// side windows. Dimensions are in the local coordinates of one storey.
struct FlatPlan {
    let shop:PanelShop
    var m:Mesh {shop.m}
    var lod:Int {shop.level}
    let cedar=rgb(0x946747),oak=rgb(0xcb9c6c),walnut=rgb(0x724934)
    let metal=rgb(0x403e36),linen=rgb(0xe8dbbb),chalk=rgb(0xefe8da)
    let scarlet=rgb(0xa24d37),indigo=rgb(0x41565e),moss=rgb(0x768060)
    init(_ mesh:Mesh,_ level:Int) {shop=PanelShop(mesh,level)}
    func board(_ o:V,_ size:V,_ tone:V,_ kind:Float=184,_ edge:Float=0.008) {
        if lod<2 || edge==0 {
            m.box(o,size,tone,kind)
        } else {
            let r=min(edge,min(size.x,min(size.y,size.z))*0.42)
            m.extrusion(o,east*(size.x/2),up*(size.y/2),south*(size.z/2),r,tone,kind,lod==2 ? 1:4)
        }
    }
    func pole(_ a:V,_ b:V,_ r:Float,_ tint:V,_ kind:Float=184) {
        m.rod(a,b,r,r,tint,kind,shop.steps(4,6,10,18))
    }
    func shell(_ back:Bool,lobby:Bool) {
        m.box(up*0.076,V(5.866,0.104,4.932),oak,187)
        m.box(up*2.651,V(5.866,0.051,4.932),chalk,183)
        if lobby {return}
        m.box(V(0,1.37,-0.505),V(5.862,2.51,0.068),linen,183)
        if lod>0 {
            for side:Float in [-1,1] {
                let z:Float = -0.505+side*0.038
                m.box(V(0,0.184,z),V(5.84,0.117,0.039),cedar,184)
                m.box(V(0,2.593,z),V(5.84,0.069,0.042),walnut,184)
                let x:Float=back ? 0.18:-0.29
                m.box(V(x,1.201,z),V(0.847,2.151,0.036),walnut,184)
                board(V(x,1.19,z+side*0.011),V(0.78,2.104,0.034),cedar,184)
                if lod>1 {
                    let p=V(x+0.288,1.12,z+side*0.032)
                    m.box(p,V(0.035,0.136,0.013),metal,189)
                    pole(p,p+south*(side*0.054),0.014,metal,189)
                    pole(p+south*(side*0.054),p+south*(side*0.054)-east*0.09,0.012,metal,189)
                }
            }
        }
    }
    func pendant(_ x:Float,_ z:Float,_ h:Float,_ r:Float,_ spun:Bool) {
        let p=V(x,h,z)
        let wire=V(x,2.63,z)
        if lod>0 {
            pole(wire,p+up*(r*0.541),0.006,metal,189)
            pole(wire-up*0.052,wire,0.056,walnut)
        }
        if lod<2 {
            m.rod(p-up*r*0.48,p+up*r*0.63,r,r*(spun ? 0.37:0.79),linen,186,lod==0 ? 6:12)
            return
        }
        let profile:[P]=spun ?
            [P(-0.45,0.953),P(-0.401,0.975),P(-0.27,0.94),P(0.13,0.793),P(0.44,0.565),P(0.615,0.265),P(0.66,0.096)]:
            [P(-0.467,0.876),P(-0.4,0.915),P(0.09,0.867),P(0.613,0.822),P(0.653,0.802)]
        shop.spun(p,up,profile.map{$0*r},linen,186,shop.steps(6,12,24,48))
        pole(p+up*(0.48*r),p+up*(0.79*r),0.037,walnut)
        m.oval(p-up*0.016,V(0.05,0.068,0.05),chalk,186,shop.steps(4,5,8,16))
        if lod==3 {
            for j in 0..<profile.count-1 {
                let q=profile[j]*r
                let ring=p+up*q.x
                let t=[P(-0.001,q.y-0.0002),P(-0.002,q.y+0.001),P(0,q.y+0.003),P(0.002,q.y+0.001)]
                shop.spun(ring,up,t,cedar,184,48)
            }
        }
    }
    func tea(_ p:V,_ color:V) {
        if lod==1 {
            m.rod(p,p+up*0.093,0.034,0.046,color,189,7)
        } else if lod>1 {
            let line=[P(0,0.023),P(0.006,0.023),P(0.013,0.032),P(0.061,0.039),P(0.078,0.042),
                      P(0.079,0.039),P(0.069,0.038),P(0.011,0.024)]
            shop.spun(p,up,line,color,189,lod==2 ? 12:32)
            m.rod(p+up*0.055,p+up*0.063,0.035,0.036,rgb(0x705225),189,lod==2 ? 12:28)
        }
    }
    func chair(_ x:Float,_ z:Float,_ side:Float,_ cloth:V) {
        let p=V(x,0.128,z)
        let back=south*side
        board(p+up*0.422,V(0.396,0.048,0.379),oak)
        board(p+up*0.459,V(0.381,0.042,0.343),cloth,185,0.021)
        for end:Float in [-1,1] {
            let o=p+east*(end*0.161)
            pole(o-back*0.173,o+up*0.405-back*0.129,0.017,cedar)
            pole(o+back*0.155,o+up*0.436+back*0.125,0.019,cedar)
            pole(o+up*0.404+back*0.125,o+up*0.824+back*0.205,0.016,cedar)
        }
        board(p+up*0.79+back*0.187,V(0.414,0.095,0.041),oak,184,0.017)
    }
    func dining(_ o:V,_ cloth:V) {
        board(o+up*0.824,V(1.418,0.048,0.785),oak,184,0.015)
        for side:Float in [-1,1] {
            for face:Float in [-1,1] {
                let a=o+V(0.618*side,0,0.312*face)
                board(a+up*0.466,V(0.051,0.679,0.051),walnut)
                if lod==0 {continue}
                chair(o.x+side*0.373,o.z+face*(0.536+side*face*0.045),face,cloth)
                if lod>1 {
                    let at=o+V(side*0.345,0.849,face*0.191)
                    board(at,V(0.451,0.004,0.241),linen,185)
                    let dish=[P(0.002,0.064),P(0.005,0.068),P(0.008,0.083),P(0.017,0.104),P(0.021,0.106),P(0.023,0.105),P(0.019,0.099),P(0.008,0.066),P(0.008,0.0001)]
                    shop.spun(at,up,dish,chalk,189,lod==2 ? 14:36)
                    tea(at+V(0.164*face,0.002,-0.069*face),face<0 ? moss:indigo)
                    if lod==3 {
                        for k:Float in [-1,1] {
                            let d=at+V(0.146*face+0.004*k,0.006,0.051*face)
                            pole(d+south*0.107,d-south*0.107,0.0021,walnut)
                        }
                    }
                }
            }
        }
    }
}

extension FlatPlan {
    // A stuffed cotton cover has a seam around the four corners.
    // Tension at that seam draws the fabric into slight gathers.
    func pillow(_ seat:V,_ side:Float) {
        let p=seat+V(0.144*side,0.376,0.004)
        let a=normalize(V(1,side*0.11,0))
        let b=normalize(V(-side*0.11,1,-0.317))
        let c=cross(a,b)
        let color=side<0 ? linen:scarlet
        let count=lod==3 ? 42:12
        func surface(_ u:Float,_ v:Float,_ sign:Float)->V {
            let border=max(abs(u),abs(v))
            let w=max(0,(1-u*u)*(1-v*v))
            let pleat=0.006*sin(17.2*u+5.2*v)*sin(13.4*v-2.56*u)
            let r=0.119*pow(w,0.407)+pleat*smooth(0.52,0.844,border)*(1-smooth(0.907,1,border))
            let x=0.185*u*(1-0.069*v*v),y=0.179*v*(1-0.074*u*u)
            return p+a*x+b*y+c*(sign*(r+0.003))
        }
        for sign:Float in [-1,1] {
            let first=m.start
            for j in 0...count {
                let v=Float(j)*2/Float(count)-1
                for i in 0...count {
                    let u=Float(i)*2/Float(count)-1
                    let s=surface(u,v,sign)
                    let dx=surface(u+0.001,v,sign)-surface(u-0.001,v,sign)
                    let dy=surface(u,v+0.001,sign)-surface(u,v-0.001,sign)
                    m.add(s,normalize(cross(dx,dy))*sign,color,185)
                    if i>0 && j>0 {
                        let k=first+UInt32(j*(count+1)+i),l=k-UInt32(count+1)
                        m.face(k-1,k,l,l-1)
                    }
                }
            }
        }
        var piping=[V]()
        for face in 0...3 {
            for j in 0..<count {
                let t=Float(j)*2/Float(count)-1
                let u:Float=face==0 ? t:face==1 ? 1:face==2 ? -t:-1
                let v:Float=face==0 ? -1:face==1 ? t:face==2 ? 1:-t
                piping.append(surface(u,v,0))
            }
        }
        shop.cord(piping,0.0047,color*0.85,185,lod==3 ? 10:5,facet:a,loop:true)
    }
    func bench(_ p:V,_ cloth:V) {
        let w:Float=1.688
        let o=p+up*0.42
        board(o,V(w,0.253,0.701),cloth*0.74,185,0.071)
        board(o+V(0,0.241,-0.306),V(w,0.556,0.163),cloth,185,0.063)
        for side:Float in [-1,1] {
            board(o+east*(side*0.776)+up*0.132,V(0.171,0.414,0.707),cloth,185,0.054)
            if lod==0 {continue}
            for k:Float in [-1,1] {
                let pad=p+V(0.682*side,0,0.27*k)
                pole(pad+up*0.128,pad+up*0.33,0.028,walnut)
            }
            let seat=o+east*(side*0.349)
            board(seat+V(0,0.139,0.054),V(0.691,0.134,0.594),cloth*1.1,185,0.064)
            board(seat+V(0,0.343,-0.198),V(0.691,0.341,0.132),cloth*1.02,185,0.067)
            if lod>1 {
                pillow(seat,side)
            }
        }
    }
    func lounge(_ spare:Bool) {
        let seat=V(-1.448,0,0.067)
        board(seat+V(0,0.137,0.89),V(2.226,0.018,1.451),spare ? linen:rgb(0xcfb798),185,0)
        bench(seat,spare ? indigo:moss)
        let desk=seat+south*1.193
        board(desk+up*0.537,V(1.096,0.032,0.587),cedar)
        for side:Float in [-1,1] {
            board(desk+V(side*0.453,0.332,0),V(0.045,0.394,0.429),walnut)
        }
        if lod>0 {
            let book=desk+V(-0.175,0.57,0.018)
            board(book,V(0.346,0.036,0.225),scarlet,185)
            board(book+up*0.001,V(0.342,0.026,0.229),linen,185)
            tea(desk+V(0.236,0.553,-0.033),chalk)
        }
        printOnWall(V(-1.426,1.694,-0.447))
        pendant(-2.212,0.343,2.102,0.177,false)
        dining(V(1.353,0,0.994),spare ? moss:indigo)
        pendant(1.353,0.994,1.921,0.323,!spare)
        shelves(V(1.786,0,-0.265),1,false)
    }
    func printOnWall(_ o:V) {
        board(o,V(1.272,0.827,0.057),walnut,184)
        board(o+south*0.021,V(1.232,0.787,0.023),chalk,183,0)
        let first=m.start
        for k in [P(-1,-1),P(1,-1),P(1,1),P(-1,1)] {
            let p=o+V(k.x*0.524,k.y*0.318,0.035)
            m.add(p,south,chalk,188,k.x,k.y)
        }
        m.face(first,first+1,first+2,first+3)
    }
    func shelves(_ o:V,_ face:Float,_ tall:Bool) {
        let count=tall ? 5:3
        let h=Float(count)*0.339
        let mid=o+up*(0.128+0.5*h)
        if lod==0 {
            m.box(mid,V(1.268,h,0.332),cedar,184)
            return
        }
        for side:Float in [-1,1] {
            board(mid+east*(side*0.622),V(0.026,h,0.332),cedar)
        }
        m.box(mid-south*(face*0.163),V(1.22,h,0.019),walnut*0.48,184)
        var rng=RNG(seed:tall ? 721:107)
        let covers=[moss,linen,indigo,cedar,chalk,scarlet,walnut]
        for j in 0...count {
            let bottom=o+up*(0.14+Float(j)*0.339)
            board(bottom,V(1.221,0.026,0.321),cedar)
            if j==count {continue}
            var x:Float = -0.604
            let end:Float=j%2==0 ? 0.314:0.556
            while x<end {
                let w:Float=lod==1 ? rng.r(0.14,0.205):rng.r(0.029,0.073)
                let h=rng.r(0.178,0.281)
                let tone=covers[min(covers.count-1,Int(rng.r()*Float(covers.count)))]
                let p=bottom+V(x+w*0.5,0.013+0.5*h,face*rng.r(0.013,0.039))
                m.box(p,V(w,h,0.206),tone,185)
                if lod==3 {
                    m.box(p+south*(0.003*face),V(w*0.893,h-0.003,0.198),linen,183)
                    m.box(p+V(0,h*0.284,face*0.104),V(w*0.895,0.014,0.003),oak,184)
                    m.box(p+V(0,-h*0.343,face*0.104),V(w*0.984,0.004,0.003),linen,183)
                }
                x+=w+0.002
            }
        }
        if lod>1 {
            let at=o+V(-0.28,h+0.154,0)
            let curve=[P(0,0.049),P(0.066,0.097),P(0.126,0.099),P(0.183,0.05),P(0.232,0.031),P(0.253,0.038)]
            shop.spun(at,up,curve,indigo,189,lod==2 ? 14:36)
            for j in 0...3 {
                let dir=V(sin(Float(j)*3.86),0,cos(Float(j)*3.86))
                let top=at+up*rng.r(0.47,0.733)+dir*0.148
                pole(at+up*0.214,top,0.0028,moss)
                if lod==2 {m.oval(top,V(0.063,0.061,0.06),j==2 ? scarlet:linen,185,8);continue}
                for i in 0..<9 {
                    let phi=Float(i)*2.397
                    let end=top+V(0.044*sin(phi),0.043*sin(phi*4),0.044*cos(phi))
                    pole(top,end,0.0013,moss)
                    m.oval(end,V(0.024,0.022,0.025),j==2 ? scarlet:linen,185,10,0.066)
                }
                let mid=(top+at+up*0.21)*0.5
                m.oval(mid+dir*0.026,V(0.023,0.064,0.018),moss*0.63,185,10)
            }
        }
    }
    func room(_ spare:Bool) {
        let p=V(-1.457,0,-1.522)
        board(p+up*0.273,V(2.031,0.293,1.263),walnut)
        board(p+up*0.474,V(1.992,0.205,1.246),chalk,185,0.063)
        board(p+V(0.257,0.569,0),V(1.53,0.18,1.332),spare ? indigo:linen,185,0.074)
        board(p+V(-1.008,0.47,0),V(0.061,0.688,1.267),cedar)
        if lod>0 {
            for side:Float in [-1,1] {
                m.oval(p+V(-0.759,0.633,side*0.273),V(0.199,0.088,0.248),chalk,185,lod==1 ? 8:24)
            }
            board(p+V(-0.41,0.618,0),V(0.122,0.123,1.319),chalk,185,0.032)
        }
        pendant(0.44,-1.528,2.214,0.243,true)
        shelves(V(1.991,0,-0.733),-1,true)
    }
    func lobby() {
        for x:Float in [-1.56,1.56] {
            pendant(x,0.861,2.161,0.222,true)
        }
        // Reception bench and a wall of pigeonholes beside the main door.
        bench(V(-1.46,0,0.243),indigo)
        printOnWall(V(-1.426,1.694,-0.447))
        let base=V(1.544,0.128,-0.289)
        board(base+up*1.006,V(1.567,2.02,0.371),metal,189)
        if lod>0 {
            for j in 0..<5 {
                for k in 0..<4 {
                    let box=base+V(Float(k)*0.376-0.564,0.638+0.288*Float(j),0.206)
                    board(box,V(0.369,0.282,0.029),oak)
                    m.box(box+V(0,0.045,0.017),V(0.27,0.027,0.004),walnut,189)
                    if lod==3 {
                        board(box+V(-0.105,-0.03,0.018),V(0.062,0.03,0.004),linen,183)
                        pole(box+V(0.121,-0.067,0.015),box+V(0.121,-0.067,0.037),0.014,metal,189)
                    }
                }
            }
        }
        hall()
    }
    func hall() {
        let doors=V(-0.29,1.378,-1.31)
        board(doors,V(1.917,2.50,1.542),metal,189)
        for side:Float in [-1,1] {
            board(doors+V(0.357*side,-0.17,0.775),V(0.705,2.158,0.041),oak,184)
            board(doors+V(0.769*side,-0.153,0.811),V(0.093,2.194,0.051),walnut)
        }
        if lod>0 {
            board(doors+V(0.827,-0.214,0.832),V(0.092,0.182,0.036),metal,189)
            pole(doors+V(0.827,-0.214,0.844),doors+V(0.827,-0.214,0.867),0.016,linen,186)
        }
        pendant(1.721,-1.528,2.198,0.242,true)
    }
    func workroom() {
        for sign:Float in [-1,1] {
            let o=V(1.41*sign,0,0.86)
            board(o+up*0.934,V(1.973,0.097,0.889),cedar)
            for a:Float in [-1,1] {
                for k:Float in [-1,1] {board(o+V(a*0.866,0.53,k*0.327),V(0.099,0.799,0.092),metal,189)}
            }
            if lod>0 {
                for j in 0..<6 {
                    let p=o+V(0.26*Float(j)-0.628,0.981,0)
                    m.rod(p,p+up*0.28,0.107,0.107,j%2==0 ? indigo:moss,185,lod==3 ? 28:9)
                    pole(p+up*0.28,p+up*0.334,0.044,oak)
                    if lod==3 {
                        for k in 0..<31 {
                            let at=p+up*Float(k)*0.009
                            m.rod(at,at+up*0.006,0.108,0.108,j%2==0 ? indigo*1.27:moss*1.27,185,30)
                        }
                    }
                }
            }
            pendant(o.x,o.z,2.149,0.281,true)
        }
        shelves(V(1.991,0,-0.733),-1,true)
        shelves(V(-1.721,0,-0.733),-1,false)
        pendant(0.44,-1.528,2.214,0.243,true)
    }
}

extension Mesh {
    func flatInterior(_ lod:Int,_ kind:Piece) {
        let plan=FlatPlan(self,lod)
        plan.shell(kind == .sitting,lobby:kind == .lobby)
        switch kind {
        case .lobby:plan.lobby()
        case .workroom:plan.workroom()
        default:plan.lounge(kind == .sitting);plan.room(kind == .sitting)
        }
    }
    func glassUnit() {
        let first=start
        for p in [P(-1,-1),P(1,-1),P(1,1),P(-1,1)] {
            add(V(0.536*p.x,0.756*p.y,-0.128),south,V(repeating:1),62,p.x,p.y)
        }
        face(first,first+1,first+2,first+3)
    }
    func veil(_ lod:Int,_ drawn:Bool) {
        let count=[5,18,54,162][lod]
        let rows=[1,3,9,24][lod]
        for side:Float in [-1,1] {
            func pleat(_ t:Float,_ a:Float)->V {
                let spread:Float=drawn ? 0.513:0.168-0.061*sin(.pi*t)
                let open=0.009*cos(12.566*a)*(t*t)
                let reach=0.546-a*(spread+open)
                let gust=0.0016*sin(t*6.28+3*a)
                let depth=0.019*cos(36.12*a+gust*121)+0.0057*sin(8.3*a)
                return V(side*reach,0.802-1.596*t+0.006*sin(42.3*a)*t,-0.201+depth)
            }
            let first=start
            for j in 0...rows {
                let t=Float(j)/Float(rows)
                for k in 0...count {
                    let a=Float(k)/Float(count)
                    let across=pleat(t,a+0.001)-pleat(t,a-0.001)
                    let down=pleat(t+0.001,a)-pleat(t-0.001,a)
                    let n=normalize(cross(across,down))*side
                    add(pleat(t,a),n,V(repeating:1),191,a,t)
                    if k>0 && j>0 {
                        let b=first+UInt32(j*(count+1)+k),c=b-UInt32(count+1)
                        face(b-1,b,c,c-1)
                    }
                }
            }
        }
    }
}

// Use the same small reflection target as the washbasin. One facade can
// span hundreds of panes and all of them project to the same plane.
// The normal is horizontal. The unused y component carries the blend.
struct WindowPlane {
    let axis:V
    let offset:Float
    var reflection:M {
        let n=F(axis,0)
        var t=matrix_identity_float4x4
        t.columns.0-=n*(2*axis.x)
        t.columns.2-=n*(2*axis.z)
        t.columns.3+=n*(2*offset)
        return t
    }
    func relation(_ low:V,_ high:V)->Int {
        let center=(low+high)*0.5
        let distance=dot(center,axis)-offset
        let radius=dot(abs(axis),(high-low)*0.5)+0.001
        return distance>radius ? 1:distance < -radius ? -1:0
    }
}
