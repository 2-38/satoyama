import Foundation
import simd

// Model dimensions in metres. Each standard, pair of diagonals and
// walkway has a common phase origin in the plane of one storey of
// scaffold, independent of where the building's floor slabs happen to be.
struct Scaffold {
    static let span:Float=1.524, lift:Float=1.70, half:Float=0.305
    static let wall:Float=3.246, base:Float=0.164
    static let fixtures:[Piece]=[.jack,.archFrame,.bracePair,.walkPlate,.guardEnd,.starter,.screenNet,.screenHem]
    let m:Mesh, level:Int
    let metal=rgb(0x929b9d), cold=rgb(0x5e686e), rust=rgb(0x7a5334)
    let warning=rgb(0xe7942d), dark=rgb(0x353a3b)
    var spokes:Int {[4,6,10,22][level]}
    var steps:Int {[0,0,2,5][level]}
    init(_ m:Mesh,_ level:Int) {self.m=m;self.level=level}
    func tube(_ p:V,_ q:V,_ r:Float,_ color:V,_ count:Int=0) {
        m.rod(p,q,r,r,color,63,count>0 ? count:spokes)
    }
    // Swept wire on a smooth curve, e.g. screw threads and rolled edges.
    func path(_ points:[V],_ initial:V,_ radius:Float,_ tint:V,_ facets:Int) {
        var x=initial
        let stride=UInt32(facets)
        for k in points.indices {
            let tangent=normalize(points[min(k+1,points.count-1)]-points[max(0,k-1)])
            let y=normalize(cross(tangent,x))
            x=cross(y,tangent)
            let i=m.start
            for l in 0..<facets {
                let a=tau*Float(l)/Float(facets)
                let n=x*cos(a)+y*sin(a)
                m.add(points[k]+radius*n,n,tint,63)
                if k>0 {
                    let u=i+UInt32(l),v=i+UInt32((l+1)%facets)
                    m.face(u-stride,u,v,v-stride)
                }
            }
        }
    }
    // Leave a narrow seam between panels. The moving part starts
    // inboard of the reinforced hems, so the eyelets stay on the pipes.
    static let width:Float=0.757
    func net() {
        let nx=[5,13,42,102][level],ny=[4,12,36,76][level]
        for j in 0...ny {
            let ry=Float(j)/Float(ny)
            for i in 0...nx {
                let rx=Float(i)/Float(nx)
                let u=Self.width*(2*rx-1),v=Self.lift*ry
                let p=V(u,v,0)
                let k=m.start
                m.add(p,south,V(repeating:1),300,u,v)
                if i*j>0 {
                    let a=k-UInt32(nx+1)
                    m.face(a-1,a,k,k-1)
                }
            }
        }
    }
    func selvedge() {
        let band=rgb(0x415461),tie=rgb(0x958366)
        for s:Float in [-1,1] {
            let edge=east*(s*(Self.width-0.015))
            let center=edge+up*(Self.lift*0.5)
            m.box(center,V(0.03,Self.lift,0.003),band,301)
            if level==0 {continue}
            for j in 0...3 {
                let ring=edge+up*(0.2125+Float(j)*0.425)
                if level>1 {
                    var eye=[V]()
                    let n=level==3 ? 28:12
                    for k in 0...n {
                        let a=tau*Float(k)/Float(n)
                        eye.append(ring+V(cos(a),sin(a),0)*0.0092)
                    }
                    path(eye,south,0.00202,metal,level==3 ? 7:4)
                    tube(ring-south*0.0019,ring+south*0.0019,0.008,dark,12)
                }
                let anchor=ring+east*(s*0.020)-south*0.12
                if level<2 {
                    tube(anchor,ring+south*0.0027,0.0034,tie,4)
                    continue
                }
                // Two passes of a loop wrapping around the standard.
                var cord=[V]()
                for k in 0...8 {
                    let a=Float(k)*Float.pi/8
                    cord.append(ring+V(s*(0.012-0.012*cos(a)),0.0013,0.0058*sin(a)))
                }
                let n=level==3 ? 22:8
                for k in 0...n {
                    let a=Float(k)*Float.pi/Float(n)
                    cord.append(anchor+V(s*cos(a),-0.155,-sin(a))*0.024)
                }
                cord+=[ring+V(-s*0.003,-0.0008,-0.046),ring-up*0.0018,ring+south*0.0048]
                path(cord,up,0.00192,tie,level==3 ? 8:4)
                let end=ring+east*(s*0.024)
                for turn:Float in [-1,1] {
                    let center=end+up*(turn*0.0017)
                    let loop=(0...12).map { k in center+dir(tau*Float(k)/12)*0.0036 }
                    path(loop,up,0.00193,tie,level==3 ? 7:4)
                }
                let tail=end+east*(s*0.011)-up*0.043-south*0.031
                tube(end,tail,0.00197,tie,6)
            }
        }
    }
    func baseJack() {
        // Embed the foot slightly in the irregular soil. The plinth
        // remains visible on the low side of the parcel.
        m.extrusion(V(0,-0.009,0),up*0.043,east*0.098,south*0.105,0.008,rgb(0x947155),2,steps)
        m.extrusion(V(0,0.04,0),up*0.006,east*0.073,south*0.073,0.011,cold,63,steps)
        tube(up*0.046,up*0.166,0.0153,cold)
        guard level>0 else {return}
        tube(up*0.046,up*0.061,0.027,metal)
        tube(up*0.137,up*0.164,0.031,metal,6)
        tube(up*0.151-east*0.089,up*0.151+east*0.089,0.0063,cold)
        guard level>1 else {return}
        for x:Float in [-0.048,0.048] {
            for z:Float in [-0.048,0.048] {
                let root=V(x,0.046,z)
                tube(root,root+up*0.0021,0.0112,rust)
                tube(root+up*0.0021,root+up*0.009,0.0072,cold,6)
            }
        }
        let count=level==3 ? 340:140
        let helix=(0...count).map{ i -> V in
            let t=Float(i)/Float(count)
            return up*(0.062+0.074*t)+dir(tau*13*t)*0.01501
        }
        path(helix,south,0.00209,metal,level==3 ? 9:4)
        for x:Float in [-0.089,0.089] {
            let tip=V(x,0.151,0)
            let axis=east*(x<0 ? -1:1)
            tube(tip-axis*0.0046,tip+axis*0.0023,0.008,metal)
            m.rod(tip+axis*0.0023,tip+axis*0.0046,0.008,0.0056,metal,63,spokes)
        }
    }
    // Pins line up with the two bent tabs of the crossed diagonals.
    static let low:Float=0.2405,high:Float=1.4595
    func standard() {
        let h=Self.lift,w=Self.half
        let beam=up*(h-0.022)
        for s:Float in [-1,1] {
            let foot=south*(s*w)
            tube(foot,foot+up*h,0.02135,metal)
            if level==0 {continue}
            tube(foot,foot+up*0.084,0.024,cold)
            tube(foot+up*(h-0.439),beam+foot*0.32,0.0138,metal)
            for y in [Self.low,Self.high] {
                let p=foot+up*y,axis=south*s
                tube(p,p+axis*0.078,0.0086,cold)
                if level>1 {
                    tube(p+axis*0.019,p+axis*0.028,0.018,metal)
                    tube(p+axis*0.061,p+axis*0.064,0.0157,metal)
                    // Toggle hanging from the end of a captive pin.
                    m.extrusion(p+axis*0.069-up*0.012,up*0.024,east*0.0043,south*0.0024,0.0017,rust,63,steps)
                    tube(p+axis*0.072,p+axis*0.078,0.0051,metal)
                }
            }
            if level==3 {
                tube(foot+up*0.081,foot+up*0.086,0.0254,metal)
                let collar=(0...32).map{foot+up*0.083+dir(Float($0)*tau/32)*0.024}
                path(collar,up,0.0023,metal,7)
            }
        }
        tube(beam-south*w,beam+south*w,0.02135,metal)
        if level>0 {tube(beam-south*0.26-up*0.178,beam+south*0.26-up*0.178,0.0124,cold)}
    }
    func braces() {
        let a=Self.span*0.5
        let top=Self.high,low=Self.low
        for s:Float in [-1,1] {
            if level==0 && s<0 {continue}
            let out=south*s
            for sign:Float in [-1,1] {
                let depth=out*(Self.half+0.045+0.012*sign)
                let p=depth+V(sign*a,low,0),q=depth+V(-sign*a,top,0)
                let axis=normalize(q-p)
                if level<2 {
                    tube(p,q,0.011,cold)
                } else {
                    tube(p+axis*0.065,q-axis*0.065,0.0107,metal)
                    for end:Float in [-1,1] {
                        let o=end<0 ? p:q
                        let inward=axis*(-end)
                        let across=cross(inward,out)
                        m.extrusion(o+inward*0.029,inward*0.045,across*0.0158,out*0.0035,0.0025,metal,63,steps)
                        m.rod(o+inward*0.036,o+inward*0.078,0.0063,0.0106,metal,63,spokes)
                    }
                }
            }
            if level>0 {
                let bolt=out*(Self.half+0.045)+up*((top+low)/2)
                tube(bolt-out*0.028,bolt+out*0.027,0.0086,cold)
                tube(bolt+out*0.026,bolt+out*0.032,0.015,metal,6)
            }
        }
    }
    func endGuard() {
        let w=Self.half
        for t:Float in [-w,w] {
            let p=south*t
            tube(p,p+up*1.04,0.02135,metal)
            if level>0 {tube(p,p+up*0.129,0.024,cold)}
        }
        for h:Float in [0.526,1.015] {tube(up*h-south*w,up*h+south*w,0.017,metal)}
    }
    // The raised rims on the deck are real holes. Map each footprint
    // into a rectangle so adjacent cells share all outer boundaries.
    func treadHoles(_ w:Float,_ d:Float) {
        let row=10,col=32
        let sx=w/Float(col),sz=d/Float(row)
        let steps=12,stride=UInt32(steps)
        let radii:[P]=[P(0.0107,0),P(0.0096,0.0038),P(0.0083,0.0044),P(0.0063,0.0036),P(0.0061,-0.0026),P(0.01,-0.0033)]
        for j in 0..<row {
            for i in 0..<col {
                let c=V((2*Float(i)+1-Float(col))*sx,0.041,(2*Float(j)+1-Float(row))*sz)
                for ring in 0...7 {
                    let k=m.start
                    for index in 0..<steps {
                        let theta=Float(index)*tau/Float(steps)+0.78539816
                        let radial=dir(theta)
                        let edge=max(abs(radial.x),abs(radial.z))
                        let r:V,n:V
                        if ring==0 || ring==7 {
                            r=V(sx,0,sz)*radial/edge-up*(ring==0 ? 0:0.0033)
                            n=ring==0 ? up:-up
                        } else {
                            let profile=radii[ring-1]
                            r=radial*profile.x+up*profile.y
                            let delta=radii[min(5,ring)]-radii[max(0,ring-2)]
                            n=normalize(radial*delta.y-up*delta.x)
                        }
                        m.add(c+r,n,ring==4 || ring==5 ? cold:metal,63)
                        if ring>0 {
                            let u=k+UInt32(index),v=k+UInt32((index+1)%steps)
                            m.face(u-stride,v-stride,v,u)
                        }
                    }
                }
            }
        }
    }
    func walk() {
        let half=Self.span*0.5
        let w=half-0.037,d:Float=0.248
        if level==3 {treadHoles(w,d)}
        else {m.box(up*0.032,V(w*2,0.018,d*2),metal,299)}
        for s:Float in [-1,1] {
            let edge=south*(s*d)
            let dest=east*(s*w)
            m.extrusion(edge+up*0.015,east*w,up*0.026,south*0.004,0.002,metal,63,steps)
            m.extrusion(dest+up*0.015,south*d,up*0.026,east*0.005,0.002,metal,63,steps)
            let anchor=south*(0.204*s)
            if level>0 {
                let p=anchor+up*0.012
                for end:Float in [-1,1] {
                    let o=p+east*(end*half)
                    m.extrusion(o-east*(end*0.017),east*0.046,up*0.006,south*0.011,0.003,cold,63,steps)
                    m.extrusion(o+east*(end*0.027)-up*0.019,up*0.026,east*0.0043,south*0.011,0.003,cold,63,steps)
                }
                m.extrusion(anchor,east*w,south*0.013,up*0.009,0.003,cold,63,steps)
            }
        }
        if level>0 {
            for j:Float in [-1,0,1] {
                m.extrusion(east*(j*0.42),south*d,east*0.012,up*0.019,0.003,cold,63,steps)
            }
        }
        for h:Float in [0.53,1.016] {
            let p=V(0,h,0.302)
            tube(p-east*half,p+east*half,0.0167,metal)
        }
        let lip=V(0,0.124,0.264)
        m.extrusion(lip,east*w,up*0.08,south*0.007,0.003,warning,63,steps)
        if level>1 {
            for x:Float in [-w+0.034,w-0.034] {
                for h:Float in [-0.051,0.051] {
                    let p=lip+V(x,h,0.007)
                    tube(p,p+south*0.006,0.0086,cold,6)
                }
            }
        }
    }
}

// A cluster of four bars at a future column. The rib relief closes at
// two longitudinal seams. It is softened, then culled below one pixel.
extension Scaffold {
    func dowels() {
        let pitch:Float=0.013
        let width:Float=0.085
        for x:Float in [-width,width] {
            for z:Float in [-width,width] {
                let foot=V(x,-0.024,z)
                let length:Float=x*z>0 ? 0.874:1.086
                let tip=foot+up*length
                tube(foot,tip,0.00955,dark,spokes)
                let cap=rgb(0xe98625)
                if level>0 {
                    tube(tip-up*0.049,tip,0.019,cap)
                    m.rod(tip-up*0.013,tip+up*0.015,0.016,0.031,cap,63,spokes)
                    tube(tip+up*0.015,tip+up*0.019,0.031,warning)
                }
                if level>=2 {
                    // A pair of longitudinal ribs always reaches the cap.
                    for s:Float in [-1,1] {
                        let edge=foot+south*(0.0092*s)
                        m.extrusion(edge+up*(length*0.5),up*(length*0.5),south*0.0015,east*0.00112,0.0007,cold,63,steps)
                    }
                }
                if level<3 {continue}
                for k in 0..<Int((length-0.054)/pitch) {
                    let p=foot+up*(0.011+Float(k)*pitch)
                    for sign:Float in [-1,1] {
                        var arc=[V]()
                        for j in 0...12 {
                            let t=Float(j)/12
                            let radial=dir(Float.pi*t)*sign
                            arc.append(p+radial*0.00933+up*((t-0.5)*0.005))
                        }
                        path(arc,up,0.00152,rgb(0x55514a),5)
                    }
                }
            }
        }
        if level==0 {return}
        for i in 0..<5 {
            let o=V(0,Float(i)*0.154+0.078,0)
            for s:Float in [-1,1] {
                let a=o+east*(0.101*s)
                let b=o+south*(0.101*s)
                tube(a-south*0.101,a+south*0.101,0.0056,dark)
                tube(b-east*0.101,b+east*0.101,0.0056,dark)
            }
            if level<2 {continue}
            for x:Float in [-1,1] {
                for z:Float in [-1,1] {
                    let center=o+V(x*0.085,0,z*0.085)
                    let normal=V(x,0,z)*0.707107
                    let turns=level==2 ? 12:26
                    let curve=(0...turns).map{ j -> V in
                        let f=Float(j)*tau/Float(turns)
                        return center+normal*(0.005+0.018*cos(f))+up*(0.0123*sin(f))
                    }
                    path(curve,normal,0.0013,rust,level==2 ? 4:7)
                }
            }
        }
    }
}

// Staging is rebuilt from lot.work, including after a reverse seek.
// The older test mesh still obtains its silhouette from raiseBlock.
extension Mesh {
    func structuralFrame(_ kind:Use,_ plot:Int,_ count:Int,_ progress:Float,_ color:V) {
        let built=min(count,Int(progress*Float(count+1)))
        let closed=max(0,built-1)
        let pitch:Float=2.85
        let top=Float(built)*pitch
        let mortar=rgb(0xbdb8ae)
        let edge=rgb(0x958a74)
        let gray=rgb(0x858f91)
        let ochre=rgb(0xf0a43e)
        let white=V(repeating:1)
        let form:Float=297
        extrusion(V(0,0.005,0),east*3.28,up*0.103,south*2.811,0.019,mortar,form,3)
        if closed>0 {
            // Completed structural bays have precast infill with real
            // openings. Keep temporary boards behind the unglazed bays.
            var glazing=RNG(seed:UInt64(18872+plot))
            for f in 0..<closed {
                let y=Float(f)*pitch
                let tone=f==closed-1 ? mortar:color
                let finish:Float=f==closed-1 ? form:64
                for s:Float in [-1,1] {
                    for side in [false,true] {
                        let dir=side ? east*s:south*s
                        let tangent=cross(up,dir)
                        let width:Float=side ? 1.01:1.21
                        let depth:Float=side ? 3.17:2.71
                        let limit:Float=side ? 2.71:3.17
                        let span:Float=side ? 0.914:plot%2==0 ? 1.118:0.862
                        let h:Float=side ? (plot%2==0 ? 1.51:2.08):(plot%3==0 ? 1.48:1.986)
                        let low:Float=1.46-h/2
                        let base=up*y+dir*(depth-0.129)
                        block(base+up*((2.673+low+h)*0.5),tangent*limit,up*((2.673-low-h)*0.5),dir*0.13,tone,finish)
                        block(base+up*(low*0.5),tangent*limit,up*(low*0.5),dir*0.13,tone,finish)
                        for window in -2...2 {
                            let j=Float(window)
                            let center=base+tangent*(width*j)+up*1.46
                            for sign:Float in [-1,1] {
                                let reach:Float=sign*j==2 ? limit-2*width:width*0.5
                                let lateral=(reach+span*0.5)*0.5
                                block(center+tangent*(lateral*sign),tangent*((reach-span*0.5)*0.5),up*(h*0.5),dir*0.13,tone,finish)
                            }
                            let seed=glazing.r()
                            let glass=rgb([0x415969,0x465756,0x36485b][plot%3])*glazing.r(0.86,1.14)
                            if (f<closed-1 && kind != .mill) || seed<0.384 {
                                let point=center+dir*0.129
                                for type in [Piece.windowBay,.pane] {
                                    fit(type,point,tangent*(span/1.118),up*(h/1.594),dir,glass,
                                        size:h,bounds:1.491,phase:seed,offset:j,info:0)
                                }
                            } else {
                                for rail:Float in [-0.28,0.11] {
                                    block(center-up*rail,tangent*(0.51*span),up*0.042,dir*0.023,edge,2)
                                }
                            }
                        }
                    }
                }
            }
        }
        let columns:[Float]=[-2.98,-1.04,1.04,2.98]
        for f in 0..<built {
            let y=Float(f)*pitch
            extrusion(up*(y+2.78),east*3.26,up*0.095,south*2.81,0.014,f<closed-1 ? color*0.86:mortar,form,3)
            guard f>=closed else {continue}
            for s:Float in [-1,1] {
                for x in columns {
                    let p=V(x,y+1.34,s*2.53)
                    extrusion(p,up*1.346,east*0.146,south*0.147,0.012,mortar,form,4)
                }
                extrusion(V(s*2.98,y+1.34,0),up*1.346,east*0.146,south*0.147,0.012,mortar,form,4)
                extrusion(V(0,y+2.484,s*2.52),east*3.13,up*0.205,south*0.18,0.009,mortar*0.94,form,3)
                extrusion(V(s*2.98,y+2.503,0),south*2.358,up*0.182,east*0.153,0.008,mortar,form,3)
            }
        }
        if built>0 {box(V(-0.66,top*0.5,0.51),V(2.27,top,1.96),mortar,form)}
        let y=top+(built>0 ? 0.025:0.108)
        let more=built<count && progress>0.029
        for s:Float in [-1,1] {
            if more {
                for x in columns {
                    fit(.starter,V(x,y,s*2.53),east,up,south,white,size:0.648,bounds:1.151)
                }
                fit(.starter,V(s*2.98,y,0),east,up,south,white,size:0.648,bounds:1.151)
            }
            let end=up*y+south*(2.737*s)
            let side=up*y+east*(3.178*s)
            for k in -2...2 {
                let start=end+east*(1.587*Float(k))
                // The end row carries both corner rails.
                let posts=abs(k)==2 ? [start]:[start,side+south*(1.36*Float(k))]
                for o in posts {
                    box(o+up*0.018,V(0.115,0.036,0.115),gray,63)
                    rod(o+up*0.036,o+up*1.083,0.024,0.024,gray,63,10)
                    rod(o+up*1.083,o+up*1.104,0.026,0.026,ochre,63,10)
                }
            }
            for h:Float in [0.55,1.043] {
                let a=end+up*h+south*(0.025*s)
                let b=side+up*h+east*(0.024*s)
                rod(a-east*3.202,a+east*3.202,0.022,0.022,ochre,63,11)
                rod(b-south*2.768,b+south*2.768,0.021,0.021,ochre,63,11)
            }
        }
        // Timber on two square bearers, resting on the last finished slab.
        for x:Float in [-0.579,1.734] {
            box(V(x,y+0.048,0.96),V(0.112,0.096,0.54),edge,2)
        }
        stack(V(0.58,y+0.086,0.82),3.55,timber,4)
        if built==0 {return}
        let levels=max(1,Int(ceil((top-Scaffold.base)/Scaffold.lift)))
        let w=Scaffold.span
        for sign:Float in [-1,1] {
            let z=south*sign,x=east*sign
            for post in -2...2 {
                let foot=x*(Float(post)*w)+z*Scaffold.wall
                for side:Float in [-1,1] {
                    let origin=foot+z*(side*Scaffold.half)
                    fit(.jack,origin,x,up,z,white,size:0.265,bounds:0.257)
                }
                for course in 0..<levels {
                    let p=foot+up*(Scaffold.base+Float(course)*Scaffold.lift)
                    let peak=p+up*Scaffold.lift
                    fit(.archFrame,p,x,up,z,white,size:1,bounds:1.79)
                    if course+1==levels {fit(.guardEnd,peak,x,up,z,white,size:0.637,bounds:1.14)}
                    if post==2 {continue}
                    let q=p+x*(w*0.5)
                    let variation=0.951+0.034*sin(Float(post*31+course*127+plot*43)*sign)
                    // Leave a delivery opening on the street side.
                    if sign<0 || post != -1 {
                        let mount=q+z*0.425
                        let phase=Float(post*3+plot+9)*0.387+Float(course)*0.76
                        fit(.screenNet,mount,x,up,z,rgb(0x465868)*variation,size:1.296,bounds:1.92,phase:phase)
                        fit(.screenHem,mount,x,up,z,white*variation,size:0.937,bounds:1.92)
                    }
                    fit(.bracePair,q,x,up,z,white*variation,size:1.52,bounds:1.815)
                    fit(.walkPlate,q+up*Scaffold.lift,x,up,z,white*variation,size:1.048,bounds:1.387)
                }
            }
        }
    }
}
