import simd
import Foundation

// The millwork is a separate batch so orbiting in a room never invalidates
// the exterior parcel in the renderer. The hidden face of the section
// may change, the physical alignment of the boards and fittings must not.
struct RoomCut: Equatable {
    let shell: RoomShell
    let walls:Int
    let tea, cupboard, pantry, bookcase, blackout:Bool
    let side:Float
    let computer:HomeDesk?
    init(_ plan:RoomPlan,_ eye:V) {
        shell=plan.shell
        walls=shell.cut(eye)
        tea=plan.tea
        blackout=plan.blackout
        side=plan.furnitureSide
        computer=plan.computer
        let w=shell.width,d=shell.depth
        let x=side*(w-0.815)
        cupboard=plan.free(P(x,d-0.24),P(1.50,0.49)) && !shell.lobby && (!shell.upper || !shell.stairs)
        bookcase = !shell.lobby && computer==nil && plan.free(P(side*(w-0.20),-d+0.74),P(0.41,1.41))
        pantry=plan.free(P(-side*(w-0.2),-d+0.74),P(0.41,1.41)) && !shell.old && !shell.lobby && !shell.stairs
    }
    var lamp:V {
        V(side*min(1.56,shell.width-0.38),shell.height-0.28,-0.39)
    }
}

// Material numbers shared with the room section of Scene.msl. No exterior
// timber is repurposed, so paper stays dry and mats do not sway in wind.
enum Millwork {
    static let cedar:Float=310, post:Float=311, grainZ:Float=312
    static let plaster:Float=313, straw:Float=314, rush:Float=315, braid:Float=316
    static let paper:Float=317, porcelain:Float=318, linen:Float=319
    static let iron:Float=320, brass:Float=321, stone:Float=322
    static let lamp:Float=323, painting:Float=324, needles:Float=325
    static let enamel:Float=326, rug:Float=327, ember:Float=328
}

struct Joinery {
    let m:Mesh
    let cut:RoomCut
    var s:RoomShell {cut.shell}
    var oak:V {s.old ? rgb(0x915a36):rgb(0xbe8454)}
    var dark:V {s.old ? rgb(0x52321f):rgb(0x784c31)}
    var wood:V {s.old ? rgb(0x6d442c):rgb(0xa87448)}
    var pale:V {s.old ? rgb(0xdbc398):rgb(0xf1e7d7)}
    var iron:V {rgb(0x403d36)}
    var metal:V {rgb(0xb2905b)}
    var cloth:V {
        let colors=[0x455b68,0x816148,0x496555,0x874b36]
        return rgb(colors[Int((s.seed/3)%4)])
    }
    var side:Float {cut.side}

    func shell(_ w:World) {
        let b=s.width,d=s.depth,h=s.height
        if s.upper {
            // The real building remains below the section. Discard its
            // ceiling, upper storeys and roof, including instanced props.
            let j=s.visit.lot
            m.accessibleEntry=true
            m.build(j,w)
            m.entranceHall(w.threshold(at:j),false,openBack:s.stairs)
            var triangles=[UInt32]()
            let limit=s.center.y-0.011
            for k in stride(from:0,to:m.i.count,by:3) {
                let a=m.i[k],b=m.i[k+1],c=m.i[k+2]
                if s.stairs {
                    // Replace the uncut horizontal roof and ceiling of
                    // the lower prefab with the real, perforated slab.
                    let va=m.v[Int(a)],vb=m.v[Int(b)],vc=m.v[Int(c)]
                    let y=va.p.y-s.center.y
                    if y > -0.37 && abs(va.n.y)>0.99 && abs(vb.n.y)>0.99 &&
                        abs(vc.n.y)>0.99 && length(va.p.xyz-vc.p.xyz)>3.5 {continue}
                }
                if max(m.v[Int(a)].p.y,m.v[Int(b)].p.y,m.v[Int(c)].p.y)<=limit {
                    triangles.append(a);triangles.append(b);triangles.append(c)
                }
            }
            m.i=triangles
            m.parts.removeAll{$0.transform.anchor.y>=limit-0.19 || s.stairs && $0.shape == .sitting}
            if s.stairs {
                let drop=HouseStair(s).shift
                m.pose(s.center,s.angle)
                floorMember(drop+up*2.569,V(6.17,0.205,4.113),pale*0.76,313)
                floorMember(drop+up*2.656,V(6.22,0.065,4.157),rgb(0x575854),320)
            }
        }
        m.pose(s.center,s.angle)
        let rise=s.center.y-0.56
        let height=s.upper ? 0.19:max(0.18,rise+0.09)
        let toe=s.upper ? 0.17:0.13
        let baseSpan=V(b*2+Float(toe)*2,height,2*d+Float(toe)*2)
        floorMember(-up*(height*0.5+0.032),baseSpan,s.old ? rgb(0x53493e):rgb(0xa09e96),322)
        floorMember(-up*0.039,V(2*b+0.15,0.028,2*d+0.15),dark,310)
        if !s.upper {
            let z=d+0.073
            let ends=s.landing
            let front=V(s.gate,0,z)
            m.box(front+V(0,-0.049,0.5*ends),V(2*s.gateHalf+0.158,0.094,ends+0.13),oak,s.old ? 310:322)
            let span=s.step-ends
            if span>0.01 {
                let dist=rise*0.744
                m.box(front+V(0,-dist,ends+span/2),V(2*s.gateHalf+0.164,rise*0.57,span),
                      s.old ? wood:rgb(0xa09c8f),s.old ? 310:322)
            }
            if s.tiled {
                for k in 0..<7 {
                    let pl=V(0,-0.053,z+0.073+0.127*Float(k))
                    m.box(pl,V(b*2+0.36,0.075,0.1235),wood*(1+0.035*sin(Float(k)*12)),310)
                }
            }
            let threshold=front+V(0,0.012,0.079)
            m.box(threshold,V(2*s.gateHalf+0.126,0.024,0.226),oak,310)
        }
        floors()
        // Each wall is expressed in a common right-handed frame. The
        // direction towards the centre of the room is local +Z.
        for wall in 0..<4 {
            let back=wall==2,street=wall==0
            let span=wall%2==0 ? b:d
            let run=wall%2==0 ? d:b
            let rot=s.angle+Float(wall)*(.pi/2)+(.pi as Float)
            let at=s.center-dir(rot)*run
            m.pose(at,rot)
            let open=cut.walls & (1<<wall) != 0
            let stop=street && !s.upper ? -s.gate:0
            let gate=street && !s.upper ? s.gateHalf:0
            func skirt(_ low:Float,_ high:Float) {
                guard high-low>0.01 else {return}
                let width=high-low
                m.box(V((low+high)/2,0.078,-0.027),V(width,0.17,0.135),wood,310)
                m.box(V((low+high)/2,0.16,0.033),V(width,0.023,0.038),oak,310)
                if open {
                    m.box(V((low+high)/2,0.175,-0.027),V(width,0.014,0.127),pale*0.8,310)
                }
            }
            let full=span+0.084
            if gate>0 {
                skirt(-full,stop-gate)
                skirt(stop+gate,full)
            } else {skirt(-full,full)}
            if open {continue}
            func fill(_ x0:Float,_ x1:Float,_ y0:Float,_ y1:Float) {
                guard x1>x0,y1>y0 else {return}
                m.box(V((x0+x1)/2,(y0+y1)/2,-0.057),V(x1-x0,y1-y0,0.115),pale,313)
            }
            let edge=span+0.035
            m.box(V(0,h-0.065,0),V(full*2,0.135,0.158),wood,310)
            m.box(V(0,h-0.159,0.028),V(full*2,0.025,0.067),oak,310)
            for sign:Float in [-1,1] {
                m.box(V(sign*span,h*0.5,-0.014),V(0.127,h+0.018,0.138),wood,311)
            }
            if gate>0 {
                fill(-edge,stop-gate,0,h);fill(stop+gate,edge,0,h)
                fill(stop-gate,stop+gate,s.gateHeight,h)
                for sign:Float in [-1,1] {
                    m.box(V(stop+sign*(gate+0.026),s.gateHeight/2,0.004),
                          V(0.077,s.gateHeight,0.166),dark,311)
                }
                m.box(V(stop,s.gateHeight,0),V(2*gate+0.15,0.081,0.15),dark,310)
                continue
            }
            // The wall beside the head of the bedding has a recessed
            // shoji or sash. On side walls the sill clears the dresser.
            let width=back ? min(1.23,b*0.56):min(0.73,span*0.46)
            let low:Float=back ? 0.55:1.09
            let high=h-0.26
            let middle:Float=back ? 0:-0.08
            fill(-edge,middle-width,0,h);fill(middle+width,edge,0,h)
            fill(middle-width,middle+width,0,low)
            fill(middle-width,middle+width,high,h)
            if high-low>0.12 {window(middle,width,low,high,back)}
            if back {
                let x=side*(width+span)*0.5
                picture(x,min(0.66,span-width-0.25),h)
                if s.old {
                    let gap=span-width
                    for z in 0...2 {
                        let pt=V(-side*(span-0.29*gap),0.80+Float(z)*0.396,0.077)
                        m.box(pt,V(0.59*gap,0.032,0.163),wood,310)
                        teaJar(pt+up*0.016,z,0.84)
                    }
                }
            }
        }
        m.pose(s.center,s.angle)
        if cut.walls & 16==0 {
            floorMember(V(0,h+0.071,0),V(2*b+0.18,0.136,2*d+0.18),s.old ? oak:pale,s.old ? 310:313)
            if s.old {
                for i in -3...3 {
                    m.box(V(Float(i)*b/3,h-0.047,0),V(0.093,0.12,d*2),dark,312)
                }
            }
        }
        lamp()
        contents()
        m.pose()
    }

    func floors() {
        let b=s.width,d=s.depth
        var rng=RNG(seed:s.seed &+ 911)
        let strip=s.lobby ? 0.57:0.154
        let count=Int(ceil(2*d/Float(strip)))
        let pitch=2*d/Float(count)
        let tone=s.old ? oak*0.87:s.lobby ? rgb(0xbcb39d):rgb(0xc99968)
        for k in 0..<count {
            let z=Float(k)*pitch+pitch/2-d
            let run:Float=s.lobby ? 0.62:rng.r(1.54,2.39)
            var x:Float = -b-0.08
            var end=x+run*(s.lobby ? 1:rng.r(0.22,1))
            while x<b+0.079 {
                end=min(b+0.08,end)
                let color=tone*rng.r(0.89,1.04)
                if end-x>0.003 {
                    floorMember(V((x+end)/2,-0.018,z),V(end-x-0.002,0.036,pitch-0.0018),color,s.lobby ? 322:310)
                }
                x=end;end+=run
            }
        }
        if s.lobby {return}
        if !s.upper {
            let w=s.gateHalf+0.127
            for k in 0..<3 {
                let a=V(s.gate,0.001,d-0.115-Float(k)*0.227)
                m.box(a,V(w*2,0.002,0.223),s.old ? rgb(0x887664):rgb(0x8b8985),322)
            }
            m.box(V(s.gate,0.008,d-0.695),V(w*2+0.053,0.016,0.047),oak,310)
        }
        if s.old || s.upper && !s.apartments {
            let w=min(1.045,(b-0.114-(s.stairs ? HouseStair.clearance/2:0))*0.5)
            let offset:Float=s.stairs ? -s.hand*0.399:0
            let edge=s.stairs ? 0.754-d:0.036-d
            let unit=min(1.04,(d*2-0.79)/3)
            let col=rgb(s.old ? 0xc6b577:0xc7bc83)
            func mat(_ x:Int,_ z:Int,_ along:Bool) {
                let dx:Float=along ? w*2:w,dz:Float=along ? unit:2*unit
                let center=V(offset+(Float(x)-2)*w+dx/2,0.005,edge+Float(z)*unit+dz/2)
                m.box(center,V(dx-0.006,0.009,dz-0.006),col*rng.r(0.94,1.03),along ? 314:315)
                for k:Float in [-1,1] {
                    let delta=along ? south: east
                    let size=along ? V(dx-0.005,0.011,0.038):V(0.038,0.011,dz-0.005)
                    m.box(center+delta*(k*0.5*((along ? dz:dx)-0.041)),size,cloth*0.73,316)
                }
            }
            mat(0,0,false);mat(1,0,true);mat(3,0,false)
            mat(1,1,true);mat(0,2,true);mat(2,2,true)
        }
    }
}

private extension Joinery {
    func window(_ mid:Float,_ radius:Float,_ lo:Float,_ hi:Float,_ broad:Bool) {
        let h=hi-lo,half=(lo+hi)/2
        let frame=s.old ? dark:rgb(0x4d4c47)
        let mat:Float=s.old ? 311:320
        for sign:Float in [-1,1] {
            m.box(V(mid+radius*sign,half,0),V(0.088,h+0.113,0.171),frame,mat)
            m.box(V(mid,half+sign*(h/2),0),V(radius*2+0.076,0.077,0.163),frame,s.old ? 310:320)
        }
        m.extrusion(V(mid,lo-0.019,0.082),east*(radius+0.128),up*0.033,south*0.10,0.009,oak,310,4)
        if cut.blackout {
            // A removable inner shade overlaps all four edges of the sash.
            // Real cloth keeps the opening dark even from within the room.
            let shade=rgb(0x252932)
            let x0=mid-radius-0.046
            let n=max(32,Int(radius*97))
            let start=m.start
            for j in 0...n {
                let f=Float(j)/Float(n)
                let x=x0+(radius*2+0.092)*f
                let theta=x*26+0.16*sin(x*6)
                let z:Float=0.103+0.011*sin(theta)
                let nrm=normalize(V(-0.286*cos(theta),0,1))
                m.add(V(x,lo-0.005,z),nrm,shade,319)
                m.add(V(x,hi+0.035,z),nrm,shade,319)
                if j>0 {
                    let v=start+UInt32(2*j)
                    m.face(v-2,v,v+1,v-1)
                }
            }
            for y in [lo+0.015,hi+0.025] {
                m.rod(V(x0-0.018,y,0.123),V(mid+radius+0.064,y,0.123),0.013,0.013,wood,310)
            }
            return
        }
        if s.old {
            let leaves=broad ? 4:2
            let pitch=radius*2/Float(leaves)
            for i in 0..<leaves {
                let x=mid-radius+(Float(i)+0.5)*pitch
                let z:Float=i%2==0 ? 0.014:-0.019
                m.box(V(x,half,z-0.008),V(pitch-0.007,h,0.011),rgb(0xf2e7cb),317)
                for sign:Float in [-1,1] {
                    m.box(V(x+sign*(pitch/2-0.011),half,z+0.017),V(0.023,h,0.035),wood,311)
                }
                for j in 1...3 {
                    m.box(V(x+Float(j-2)*pitch/4,half,z+0.012),V(0.009,h,0.016),oak,311)
                }
                let bars=max(3,Int(h/0.205))
                for j in 1..<bars {
                    m.box(V(x,lo+Float(j)*h/Float(bars),z+0.011),V(pitch-0.008,0.013,0.022),oak,310)
                }
            }
        } else {
            // Keep the line of sight through the real aperture, including
            // trees, shuttered neighbours, rain and traffic outside.
            m.box(V(mid,half,0),V(0.053,h,0.055),frame,320)
            for sign:Float in [-1,1] {
                m.box(V(mid+sign*0.023,half,0.041),V(0.014,0.25,0.032),metal,321)
                m.box(V(mid+sign*(radius-0.055),half,0.012),V(0.026,h,0.044),rgb(0x87837b),320)
            }
            let y=hi+0.067
            m.rod(V(mid-radius-0.125,y,0.104),V(mid+radius+0.125,y,0.104),0.014,0.014,frame,320,12)
            for side:Float in [-1,1] {
                let length=hi-max(0.13,lo-0.097)
                let shift=V(mid+side*(radius+0.076),y-0.037,0.147)
                let first=m.start
                for j in 0...19 {
                    let f=Float(j)/19
                    for k in 0...48 {
                        let a=Float(k)/48
                        let theta=Float(k)*0.654+0.67*f+0.34*sin(a*19.7+f*3)
                        let puff=sin(theta)
                        let waist=sin(f*Float.pi)
                        let x:Float=0.294+0.094*f-waist*waist*0.107
                        let p=V(-side*x*a,-length*f-0.007*f*puff,0.024*puff+0.012*waist)
                        let n=normalize(V(side*2.4*cos(theta),-0.019,1))
                        m.add(shift+p,n,rgb(0xd8cec1)*(0.90+0.068*puff),319)
                        if k>0 && j>0 {
                            let q=first+UInt32(j*49+k)
                            m.face(q-50,q-49,q,q-1)
                        }
                    }
                }
                for k in 0...5 {
                    let p=shift-east*(side*Float(k)*0.058)
                    m.rod(p,p+V(0,0.04,-0.042),0.006,0.007,metal,321,8)
                }
            }
        }
        if broad {
            let p=V(mid+0.65,lo+0.015,0.089)
            flower(p,0.72,seed:49)
        }
    }

    func picture(_ x:Float,_ width:Float,_ height:Float) {
        guard width>0.16 else {return}
        let h=min(height-0.53,s.old ? 1.35:0.86)
        let o=V(x,height-0.23-h*0.5,0.024)
        let w=width*0.49
        m.box(o,V(width,h,0.022),s.old ? cloth:dark,s.old ? 319:310)
        for side:Float in [-1,1] {
            let p=o+up*(side*h*0.5)
            m.rod(p-east*(w+0.036),p+east*(w+0.036),0.015,0.015,dark,310,12)
        }
        let q=o+south*0.012
        let a=east*w*0.844,b=up*(h*(s.old ? 0.348:0.43))
        m.add(q-a-b,south,pale,324,0,0)
        m.add(q+a-b,south,pale,324,1,0)
        m.add(q+a+b,south,pale,324,1,1)
        m.add(q-a+b,south,pale,324,0,1)
        let z=m.start
        m.face(z-4,z-3,z-2,z-1)
    }
    func lamp() {
        let o=cut.lamp
        let col=s.old ? rgb(0xf7d196):rgb(0xf2e6d5)
        if cut.walls & 16 == 0 {
            let top=V(o.x,s.height,o.z)
            m.rod(top,o,0.006,0.006,iron,320,9)
        } else {
            // Keep a physical attachment to the wall when the ceiling is
            // open. Do not hang an object from empty space in the cut.
            if cut.walls & 4 != 0 {return}
            let wall=V(o.x,s.height-0.125,-s.depth+0.03)
            let p=V(o.x,wall.y,o.z)
            m.box(wall,V(0.11,0.19,0.074),dark,311)
            m.rod(wall,p,0.016,0.011,iron,320,8)
            m.rod(p,o,0.005,0.005,iron,320,8)
        }
        m.oval(o,V(0.135,0.113,0.135),col,323,28)
        for i in -6...6 {
            let a=Float(i)*0.145,y=0.113*sin(a),r=0.1355*cos(a)
            m.rod(o+up*(y-0.0019),o+up*(y+0.0019),r,r,rgb(0xaf926a),319,32)
        }
        for side:Float in [-1,1] {
            let p=o+up*(0.104*side)
            m.rod(p-up*0.009,p+up*0.009,0.059,0.059,dark,310,16)
        }
    }
    func teaJar(_ base:V,_ variant:Int,_ scale:Float) {
        let glazes=[0x644e39,0x638588,0xc6bc9d,0x36575c]
        let col=rgb(glazes[variant%4])
        var point=base
        var radius:Float=0.043*scale
        for (height,r) in [(0.022,0.061),(0.063,0.066),(0.087,0.062),(0.110,0.039),(0.118,0.040)] {
            let a=base+up*(Float(height)*scale)
            let b=Float(r)*scale
            m.rod(point,a,radius,b,col,318,24)
            point=a;radius=b
        }
        m.rod(point,point+up*(0.014*scale),radius*1.13,radius*1.08,wood,310,24)
        m.oval(point+up*(0.016*scale),V(0.013,0.015,0.013)*scale,dark,310)
    }
    func flower(_ p:V,_ size:Float,seed:UInt64) {
        var r=RNG(seed:s.seed &+ seed)
        let blue=rgb(0x507070)
        m.rod(p,p+up*(size*0.136),0.063*size,0.09*size,blue,318,24)
        m.rod(p+up*size*0.136,p+up*size*0.149,0.094*size,0.096*size,rgb(0x90a49b),318,24)
        let root=p+up*size*0.15
        m.rod(root-up*0.01,root,0.078*size,0.083*size,rgb(0x392219),313,18)
        for j in 0..<15 {
            let toward=dir(r.r(0,tau))
            let end=root+(toward*r.r(0.078,0.158)+up*r.r(0.092,0.34))*size
            let stem=root+(end-root)*0.5+up*0.026
            m.rod(root,stem,0.0029*size,0.002*size,rgb(0x525b2e),325,6)
            m.rod(stem,end,0.002*size,0.0013*size,rgb(0x60753e),325,6)
            let y=normalize(end-stem)
            let wing=normalize(cross(y,toward))*0.024*size
            let tip=end+y*0.046*size
            let mid=(stem+tip)*0.5+up*0.012*size
            let tone=rgb(0x68803c)*r.r(0.75,1.2)
            for k:Float in [-1,1] {
                let flank=mid+wing*k-up*0.008*size
                let light=normalize(up+k*wing*16)
                m.quad(stem,flank,tip,mid,tone,325,light)
            }
            if j%4==0 {
                let petal=j==8 ? rgb(0xe4c575):rgb(0xe9e4ce)
                for k in 0..<5 {
                    let q=tip+dir(Float(k)*tau/5)*0.009*size
                    m.oval(q,V(0.009,0.004,0.010)*size,petal,319,8)
                }
                m.oval(tip,V(repeating:0.005*size),rgb(0xe1ac3f),318)
            }
        }
    }
}

private extension Joinery {
    func contents() {
        if s.lobby {
            landing()
            return
        }
        if let desk=cut.computer {homeComputer(desk)}
        if cut.bookcase {cabinet(side,true)}
        if cut.pantry {cabinet(-side,false)}
        if cut.cupboard {kitchen()}
        if cut.tea {
            if s.style == .thatch {hearth()} else {table()}
        }
        if s.stairs {staircase()}
    }
    func landing() {
        let d=s.depth
        let back=V(0,0,-d+0.24)
        // Parcel boxes, nameplates without names, a bench and an elevator.
        let gate=back-east*1.75
        m.box(gate+up*1.18,V(1.74,2.36,0.46),rgb(0x545958),320)
        for k:Float in [-1,1] {
            let o=gate+V(k*0.344,1.06,0.237)
            m.box(o,V(0.675,2.11,0.031),k>0 ? rgb(0x969793):rgb(0x8a8e8b),320)
            m.box(o+V(0.287*k,0,0.018),V(0.022,1.95,0.005),rgb(0xb0b2a7),320)
        }
        let button=gate+V(0.754,1.12,0.238)
        m.box(button,V(0.119,0.216,0.039),dark,320)
        m.rod(button,button+south*0.034,0.047,0.044,rgb(0xd8b668),321,22)
        let mail=back+east*1.06
        m.box(mail+up*0.88,V(2.29,1.76,0.36),iron,320)
        for k in -2...2 {
            for j in 0..<4 {
                let p=mail+V(Float(k)*0.44,0.528+Float(j)*0.34,0.188)
                m.box(p,V(0.425,0.327,0.024),rgb(0x89928f),320)
                m.box(p+V(0,0.073,0.016),V(0.344,0.038,0.023),iron,320)
                m.box(p+V(-0.096,-0.054,0.019),V(0.112,0.041,0.018),pale,319)
                m.rod(p+V(0.126,-0.057,0),p+V(0.126,-0.057,0.047),0.027,0.02,metal,321,10)
            }
        }
        flower(mail+V(0.1,1.768,0.024),1.10,seed:405)
        let c=V(2.63,0.42,0.625)
        m.extrusion(c,up*0.045,east*0.28,south*1.07,0.012,oak,312,4)
        for side:Float in [-1,1] {
            let x=c+south*side*0.84
            m.box(x-up*0.22,V(0.36,0.43,0.074),wood,311)
        }
    }
    func cabinet(_ wall:Float,_ books:Bool) {
        m.pose(s.map(V(wall*(s.width-0.18),0,-s.depth+0.766)),s.angle-wall*(.pi/2))
        defer {m.pose(s.center,s.angle)}
        let col=books ? wood:rgb(0xb09778)
        m.box(V(0,0.46,0),V(1.331,0.888,0.295),col*0.717,310)
        for i:Float in [-1,1] {
            m.box(V(i*0.654,0.471,0),V(0.039,0.887,0.334),col,311)
        }
        for j in 0...3 {
            m.box(V(0,0.069+0.272*Float(j),0.026),V(1.371,0.035,0.361),col,310)
        }
        m.box(V(0,0.466,0.174),V(0.053,0.82,0.044),dark,311)
        var r=RNG(seed:s.seed &+ 543)
        for j in 0...2 {
            let y=0.087+Float(j)*0.272
            for side:Float in [-1,1] {
                let p=V(side*0.324,y,0.172)
                if !books || j<1 {
                    m.box(p+up*0.113,V(0.587,0.222,0.054),oak*r.r(0.86,1.1),310)
                    m.box(p+V(0,0.132,0.051),V(0.17,0.021,0.038),iron,320)
                    m.box(p+V(0,0.14,0.058),V(0.164,0.006,0.038),metal,321)
                } else {
                    for q in 0..<11 {
                        let thick=r.r(0.027,0.044),h=r.r(0.135,0.227)
                        let color=[dark,cloth,pale,oak,rgb(0x40473c),rgb(0x894732)]
                        let base=p+V(-0.26+0.049*Float(q),0,0)
                        m.box(base+up*(h/2),V(thick,h,0.067),color[Int(r.r(0,5.998))],319)
                        m.box(base+V(0,h*0.68,0.037),V(0.021,0.044,0.004),pale,319)
                    }
                }
            }
        }
        if books {
            flower(V(-0.46,0.904,0),1.14,seed:41)
            for i in 0..<4 {
                let col=i%2==0 ? cloth:pale
                m.box(V(0.011,0.917+0.024*Float(i),0.02),V(0.296,0.023,0.242),col,319)
            }
            teaJar(V(0.44,0.904,0.017),3,1.21)
        } else {
            for i in 0..<5 {
                teaJar(V(-0.48+Float(i)*0.234,0.904,0.017),i,r.r(0.71,1.25))
            }
        }
    }
    func kettle(_ base:V) {
        let enamel=s.old ? rgb(0x413e37):cloth
        let cap=base+up*0.17
        m.rod(base,base+up*0.048,0.098,0.138,enamel,320,32)
        m.oval(base+up*0.079,V(0.146,0.102,0.146),enamel,320,32,0.008)
        m.rod(cap-up*0.009,cap+up*0.007,0.104,0.099,dark,320,26)
        m.oval(cap+up*0.011,V(0.091,0.022,0.091),enamel,320,20)
        m.oval(cap+up*0.035,V(0.022,0.022,0.022),dark,310)
        let a=base+V(0.094,0.064,0)
        let spout=base+V(0.207,0.159,0)
        m.rod(a,spout,0.048,0.023,enamel,320,18)
        let end=base+V(0.238,0.183,0)
        m.rod(spout,end,0.023,0.026,enamel,320,18)
        m.rod(end,end+V(0.002,0.002,0),0.019,0.019,iron*0.24,320,18)
        var loop=[(V,Float,Float)]()
        for j in 0...24 {
            let a=Float(j)*Float.pi/24
            let t=0.012+0.004*sin(a)
            loop.append((base+V(0,0.115+0.182*sin(a),cos(a)*0.136),t,t))
        }
        m.sweep(loop,iron,320,12)
    }
    func kitchen() {
        let center=V(side*(s.width-0.81),0,s.depth-0.26)
        m.pose(s.map(center),s.angle+Float.pi)
        defer {m.pose(s.center,s.angle)}
        let h:Float=s.old ? 0.64:0.86,top=V(0,h,0)
        m.box(top/2,V(1.41,h,0.413),s.old ? rgb(0x9a7856):pale,s.old ? 313:326)
        m.extrusion(top,up*0.033,east*0.738,south*0.225,0.016,s.old ? dark:rgb(0x979d9c),s.old ? 310:320,5)
        for j:Float in [-1,1] {
            let p=V(j*0.35,h*0.47,0.217)
            m.box(p,V(0.685,h*0.78,0.029),s.old ? wood:rgb(0x67746c),s.old ? 310:326)
            let a=p+V(-j*0.19,h*0.264,0.04)
            m.rod(a-east*0.073,a+east*0.073,0.012,0.012,metal,321,12)
        }
        m.rod(top+V(-0.466,0,0),top+V(-0.466,0.073,0),0.163,0.161,iron,320,26)
        kettle(top+V(-0.466,0.074,0))
        if s.old {
            teaJar(top+V(0.482,0.033,0.034),0,2.16)
            teaJar(top+V(0.123,0.033,-0.015),2,1.30)
        } else {
            m.extrusion(top+V(0.305,0.032,0.04),up*0.009,east*0.247,south*0.132,0.054,iron,320,4)
            m.extrusion(top+V(0.305,0.041,0.04),up*0.001,east*0.213,south*0.111,0.042,rgb(0x576466),320,5)
            let tap=top+V(0.29,0.017,-0.138)
            let points=[V.zero,V(0,0.18,0),V(0,0.243,0.019),V(0,0.273,0.078),V(0,0.245,0.13),V(0,0.19,0.146)]
            m.sweep(points.map{(tap+$0,0.014,0.014)},rgb(0xbab9ae),321,14)
        }
    }

    func hearth() {
        let center=V(0,0.041,-0.415)
        m.box(center,V(0.94,0.07,0.82),dark,310)
        m.box(center+up*0.035,V(0.817,0.017,0.707),rgb(0x49403a),322)
        for sign:Float in [-1,1] {
            m.box(center+V(sign*0.432,0.026,0),V(0.071,0.054,0.81),wood,312)
            m.box(center+V(0,0.026,sign*0.378),V(0.93,0.054,0.064),wood,310)
        }
        var rand=RNG(seed:s.seed &+ 903)
        for _ in 0..<23 {
            let p=V(rand.r(-0.248,0.248),0.058,rand.r(-0.21,0.21))
            m.oval(center+p,V(rand.r(0.027,0.076),rand.r(0.015,0.042),0.036),
                   rgb(0x3c3832)*rand.r(0.58,1.13),322,10,0.17)
        }
        for j in 0..<3 {
            let a=center+dir(Float(j)*tau/3)*0.117
            m.rod(a+up*0.048,a+up*0.198,0.015,0.019,iron,320,12)
            m.rod(a+up*0.176,center+up*0.177,0.012,0.012,iron,320,12)
        }
        kettle(center+up*0.188)
        cushion(center.x+0.807,center.z,0)
        cushion(center.x-0.807,center.z,1)
    }
    func cushion(_ x:Float,_ z:Float,_ variant:Int) {
        let o=V(x,0.053,z)
        let color=variant==0 ? cloth:cloth*1.19
        // Rolled seam and tufted top surface, slightly dished at the tie.
        m.extrusion(o,up*0.027,east*0.264,south*0.25,0.053,color*0.86,319,8)
        m.oval(o+up*0.019,V(0.264,0.054,0.251),color,327,28,0.009)
        m.oval(o+up*0.072,V(0.017,0.006,0.014),cloth*0.66,316)
    }
    func table() {
        let o=V(0,0.34,-0.412)
        for x:Float in [-1,1] {
            for z:Float in [-1,1] {
                let p=V(x*0.506,0.004,o.z+z*0.272)
                m.rod(p,p+V(-x*0.042,0.338,-z*0.025),0.027,0.036,wood,311,12)
            }
        }
        m.extrusion(o,up*0.032,east*0.631,south*0.357,0.052,wood,310,8)
        m.extrusion(o+up*0.036,up*0.012,east*0.642,south*0.363,0.06,oak,310,9)
        let top=o+up*0.049
        m.box(top+east*0.221,V(0.432,0.006,0.51),cloth,316)
        for sign:Float in [-1,1] {
            let p=top+V(0.22,0.008,sign*0.141)
            m.rod(p,p+up*0.007,0.087,0.086,dark,310,20)
            m.teaCup(p+up*0.052,0,0.55,0.985)
            cushion(0,o.z+sign*0.725,sign>0 ? 0:1)
        }
        kettle(top-east*0.32)
        flower(top+V(-0.057,0,-0.197),0.72,seed:318)
    }
}

private extension Joinery {
    // Slabs and strips are split around the same opening, even with
    // the camera looking up at the ceiling from below the stairs.
    func floorMember(_ at:V,_ size:V,_ color:V,_ material:Float) {
        if !s.stairs || !s.upper && at.y<1 {m.box(at,size,color,material);return}
        let a=at-size/2,b=at+size/2
        let stairs=HouseStair(s)
        let x=max(a.x,stairs.well.x-HouseStair.clearance/2)
        let y=min(b.x,stairs.well.x+HouseStair.clearance/2)
        let z=max(a.z,stairs.back),w=min(b.z,stairs.front)
        if y<=x || w<=z {m.box(at,size,color,material);return}
        func board(_ x0:Float,_ x1:Float,_ z0:Float,_ z1:Float) {
            if x1-x0<0.001 || z1-z0<0.001 {return}
            m.box(V((x0+x1)/2,at.y,(z0+z1)/2),V(x1-x0,size.y,z1-z0),color,material)
        }
        board(a.x,x,a.z,b.z)
        board(y,b.x,a.z,b.z)
        board(x,y,a.z,z)
        board(x,y,w,b.z)
    }

    func staircase() {
        let flight=HouseStair(s),n=HouseStair.steps
        let step=HouseStair.going,height=HouseStair.riser,half=HouseStair.half
        func edge(_ j:Int)->V {flight.local(flight.edge(j))}
        let run=edge(n)-edge(1)
        let line=normalize(run)
        let divisor=normalize(cross(east,line))
        let far:Float=s.hand
        let railOffset=east*(far*(half-0.017))
        // The stringers carry each tread, including the one that meets
        // the upstairs floor. Their bottom edge meets the lower floor.
        for sign:Float in [-1,1] {
            let center=(edge(n)+edge(1))/2+east*(half-0.014)*sign-up*0.115
            m.block(center,east*0.018,divisor*0.074,line*(length(run)/2+0.087),wood,312)
        }
        for k in 1...n {
            let o=edge(k),lip=HouseStair.nosing
            let tint:Float=k%2==0 ? 1.0:0.953
            m.box(o-up*(0.5*height),V(half*2-0.027,height-0.005,0.019),wood*0.89,310)
            if k<n {
                m.box(o-up*0.017-south*((step-lip)*0.5),V(half*2,0.034,step+lip),oak*tint,310)
            } else {
                m.box(o-up*0.013+south*0.010,V(half*2,0.026,0.021),oak,310)
            }
            m.rod(o+V(-half,-0.011,lip),o+V(half,-0.011,lip),0.009,0.009,oak*1.04,310,8)
        }
        func rail(_ begin:V,_ end:V,_ parts:Int,_ lift:Float) {
            for i in 0...parts {
                let at=begin+(end-begin)*(Float(i)/Float(parts))
                let main=i==0 || i==parts
                let width:Float=main ? 0.044:0.017
                m.box(at+up*(lift/2-0.007),V(width,lift+0.014,width),main ? dark:iron,main ? 311:320)
            }
            m.rod(begin+up*lift,end+up*lift,0.031,0.031,dark,310,12)
        }
        rail(edge(1)-railOffset,edge(n)-railOffset,n-1,0.786)
        if s.upper {
            let head=edge(n)-railOffset
            let post=V(head.x,0,flight.front)
            // Protect the long open edge and the short return by the
            // window. The rear remains clear for the landing.
            m.box((head+post)/2-up*0.027,V(0.05,0.064,post.z-head.z+0.03),dark,312)
            m.box(flight.well+south*(flight.front-flight.well.z)-up*0.014,
                  V(half*2,0.05,0.059),dark,310)
            rail(head,post,19,0.894)
            rail(post,post+railOffset*2,7,0.894)
        }
    }
}

// Use the shorter fragment program strictly inside the section. Split
// existing ranges in place so shadow and mirror passes draw the exact
// same triangles, in order. The lower façade, threshold and anything
// crossing the cut retain the full scene shader.
extension RoomCut {
    func classified(_ mesh:Mesh,_ ranges:[DrawRange])->[DrawRange] {
        let s=shell
        let keep=mesh.v.map { v -> Bool in
            guard v.n.w>=310 && v.n.w<=328 else {return false}
            let q=s.local(v.p.xyz)
            return q.y > -0.20 && q.y<s.height+0.07 && abs(q.x)<s.width+0.17 && abs(q.z)<s.depth+0.17
        }
        func local(_ k:Int)->Bool {
            keep[Int(mesh.i[k])] && keep[Int(mesh.i[k+1])] && keep[Int(mesh.i[k+2])]
        }
        var pieces=[DrawRange]()
        for r in ranges {
            var first=r.start,inside=local(first)
            func finish(_ end:Int) {
                pieces.append(DrawRange(start:first,end:end,low:r.low,high:r.high,masked:r.masked,
                                         basin:r.basin,soil:r.soil,surface:inside ? .millwork:r.surface))
            }
            for k in stride(from:first+3,to:r.end,by:3) where local(k) != inside {
                finish(k);inside.toggle();first=k
            }
            finish(r.end)
        }
        return pieces
    }
}
