import Foundation
import simd

extension Railway {
    // Lengths relative to the locomotive centre. The leading axle carries
    // the smokebox and is free to roll. Crank pins on the same side move
    // together. The other cylinder has a quarter turn of lead.
    enum Tank {
        static let center:Float=8.52
        static let funnel:Float=2.43
        static let radius:Float=0.6605
        static let drivers:[Float]=[-1.564,0.29]
        static let stroke:Float=0.492
        static let length:Float=1.579
        static func crank(_ run:Run,_ side:Float)->P {
            let a=run.distance/radius+(side>0 ? 0:Float.pi*0.5)
            return P(sin(a),cos(a))*(stroke*0.5)
        }
        static func pins(_ run:Run,_ side:Float)->(V,V,V) {
            let q=crank(run,side)
            let z=(run.line.rail+0.238)*side
            let rear=V(drivers[0]+q.x,radius+q.y,z)
            let front=V(drivers[1]+q.x,radius+q.y,z)
            let slide=V(front.x+sqrt(length*length-q.y*q.y),radius,z)
            return (rear,front,slide)
        }
    }

    // Heights are measured from the running surface. The trolley tracks
    // the wire from behind. A wide pan tolerates the lateral stagger.
    static func collector(_ run:Run)->V {
        var x:Float=run.line.express ? -5.49:-3.12
        if !run.line.express {
            for _ in 0..<3 {
                let wire=contact(run.x+x*run.direction,run.line)
                let h=wire.x-0.066-3.83
                x = -sqrt(3.355*3.355-h*h)
            }
        }
        let k=contact(run.x+x*run.direction,run.line)
        return V(x,k.x,k.y*run.direction)
    }
}

private let iron=rgb(0x363b40)
private let oxide=rgb(0x484949)
private let rubber=rgb(0x282d2f)
private let steel=rgb(0x929995)
private let nickel=rgb(0xbec3bd)
private let brass=rgb(0xe7af58)
private let chimney=rgb(0x343738)
private let maroon=rgb(0x883728)
private let peacock=rgb(0x205351)
private let bottle=rgb(0x1e4845)
private let navy=rgb(0x193b50)
private let jade=rgb(0x107681)
private let porcelain=rgb(0xe2e7e3)
private let visor=rgb(0x173444)
private let vermilion=rgb(0xd95132)
private let headlight=rgb(0xfde5ad)

extension Mesh {
    // Always retain the silhouette, including its shadows and reflection.
    // Add running gear, fittings and seats where the camera can see them.
    func railDetail(_ center:V,_ radius:Float)->Int {
        guard let lens=plumageView else {return 2}
        let displacement=center-lens.eye
        if !lens.sees(displacement,dot(displacement,lens.direction),radius) {return 0}
        let d=max(0,length(displacement)-radius)
        return d<14 ? 2:d<34 ? 1:0
    }

    func railwayStock(_ run:Railway.Run,_ w:World) {
        if run.line.closed {return}
        if run.line.steam {railVapour(run,w)}
        guard run.active else {return}
        let first=v.count,transparent=gauze?.v.count ?? 0
        base=run.world(.zero)
        right=east*run.direction
        forward=south*run.direction
        switch run.line.kind {
        case .steam:
            tank(run)
            for c:Float in [0,-8.52] {heritageCar(run,c)}
        case .electric:
            heritageCar(run,0)
            trolley(run)
        case .express:
            for s:Float in [1,-1] {rapid(run,s)}
            pantograph(run)
        case .none:break
        }
        // A consist can be longer than its tunnel. It recedes into the
        // dark beyond the portal; cap the invisible tail behind the liner.
        if abs(run.x)+run.line.half>Railway.mouth-0.6 {
            railTunnel(first)
            gauze?.railTunnel(transparent)
        }
        pose()
        gauze?.pose()
    }

    private func railTunnel(_ first:Int) {
        let end=Railway.lining-0.27
        v.withUnsafeMutableBufferPointer { points in
            for j in first..<points.count {
                let x=points[j].p.x
                if abs(x)<Railway.mouth-0.6 {continue}
                let shade=1-0.946*smooth(Railway.mouth-0.6,Railway.mouth+5.5,abs(x))
                let c=points[j].c
                points[j].c=F(c.xyz*shade,c.w)
                points[j].p.x=min(end,max(-end,x))
            }
        }
    }

    // Sash, meeting rail and lift. All the hardware lies on the cabin
    // side of the pane. Avoid adding the back of the next window twice
    // along each shared mullion.
    private func railJoinery(_ p:V,_ half:Float,_ s:Float,_ line:Railway.Line,_ close:Bool) {
        let side=south*s
        let ash=rgb(line.steam ? 0x9c6138:0x945c36)
        let heart=rgb(line.steam ? 0x59311d:0x482619)
        let trim=rgb(line.steam ? 0xe0a857:0xc59a62)
        let sill=p-side*0.068-up*0.421
        let cap=p-side*0.039+up*0.221
        let grip=cap-side*0.023-up*0.009
        let rim=half-0.054
        box(sill,V(half*2-0.006,0.051,0.082),ash,336)
        box(cap,V(half*2-0.124,0.035,0.037),ash,336)
        for edge:Float in [-1,1] {
            let jamb=p+east*((rim+0.021)*edge)-side*0.047
            box(jamb,V(0.064,0.883,0.028),ash,337)
            box(jamb-east*(edge*0.028)-side*0.013,V(0.013,0.813,0.018),heart,337)
            if close {
                let trimLine=jamb-side*0.017+east*(0.009*edge)
                extrusion(trimLine,up*0.409,east*0.011,side*0.008,0.006,ash*1.11,337,2)
                box(jamb+east*(0.025*edge)-side*0.018,V(0.008,0.818,0.011),heart,337)
            }
        }
        guard close else {return}
        extrusion(sill-side*0.043,east*(half-0.004),up*0.021,side*0.009,0.007,ash,336,3)
        box(sill+up*0.026-side*0.004,V(half*2-0.009,0.004,0.005),heart,336)
        box(sill+up*0.026-side*0.021,V(half*2-0.009,0.003,0.003),trim,112)
        // Brass finger lift, slotted screws and lower travel stops.
        for edge:Float in [-1,1] {
            let socket=grip+east*(edge*0.064)
            let pin=socket-side*0.026
            box(socket,V(0.039,0.027,0.012),trim,112)
            rod(socket,pin,0.009,0.006,trim,112,9)
            let stop=sill+east*(edge*(rim-0.006))+up*0.049
            extrusion(stop,side*0.017,east*0.023,up*0.024,0.007,trim,112,2)
            for y:Float in [-0.012,0.012] {
                let q=stop-side*0.017+up*y
                rod(q,q-side*0.003,0.0057,0.0047,heart,7,10)
                rod(q-side*0.003-up*0.0029,q-side*0.003+up*0.0029,0.0007,0.0007,iron,7,4)
            }
        }
        rod(grip-side*0.026-east*0.066,grip-side*0.026+east*0.066,0.007,0.007,trim,112,12)
    }

    // The express has a continuous soft gasket, a rolled shade, and a
    // radiused window reveal. Keep the same clear opening as the outer
    // rubber, with a second narrow lip inset into the jamb.
    private func expressReveal(_ pane:V,_ half:Float,_ s:Float) {
        let inward=south*(-s)
        let gasket=rgb(0x25343c),satin=rgb(0xb7c3c3),lining=rgb(0xdddacc)
        let center=pane+inward*0.043
        let radius:Float=0.123
        let width=half-0.045,height:Float=0.373
        var ring=[V](),normals=[V]()
        for k in 0..<4 {
            let a=(Float(k)+0.5)*Float.pi/2
            let offset=east*((width-radius)*(cos(a)>0 ? 1:-1))+up*((height-radius)*(sin(a)>0 ? 1:-1))
            for j in 0...7 {
                let q=(Float(k)+Float(j)/7)*Float.pi/2
                let n=east*cos(q)+up*sin(q)
                ring.append(center+offset+n*radius);normals.append(n)
            }
        }
        func strip(_ a:P,_ b:P,_ color:V,_ material:Float) {
            let d=b-a
            let first=start
            for j in ring.indices {
                let local=ring[j],n=normals[j]
                let normal=normalize(n*(-d.y)+inward*d.x)
                for v in [a,b] {add(local+n*v.x+inward*v.y,normal,color,material)}
            }
            for j in ring.indices {
                let i=first+UInt32(2*j),k=first+UInt32(2*((j+1)%ring.count))
                face(i,i+1,k+1,k)
            }
        }
        strip(P(0,-0.037),P(0,0.008),gasket,7)
        strip(P(0,0.008),P(0.009,0.013),gasket,7)
        strip(P(0.009,0.013),P(0.042,0.043),lining,105)
        strip(P(0.042,0.043),P(0.052,0.046),satin,63)
        strip(P(0.052,0.046),P(0.079,0.04),lining,105)
        strip(P(0.079,0.04),P(0.084,-0.008),lining,105)
        let ledge=center-up*0.445+inward*0.066
        extrusion(ledge,east*(half+0.087),up*0.022,inward*0.067,0.015,lining,105,3)
        box(ledge+inward*0.066,V(2*half+0.161,0.009,0.004),satin,63)
        let shade=center+up*0.425+inward*0.056
        extrusion(shade,east*(half+0.016),up*0.032,inward*0.024,0.017,lining,105,3)
        extrusion(shade-up*0.058,east*(half-0.035),up*0.014,inward*0.015,0.007,satin,63,2)
        box(shade-up*0.039,V(2*half-0.072,0.028,0.003),lining,105)
        extrusion(shade-up*0.073,east*0.074,up*0.016,inward*0.016,0.009,gasket,7,3)
    }

    private func railGlass(_ center:V,_ h:V,_ v:V,_ n:V,_ level:Int,_ smoke:Bool=false) {
        let pigment=smoke ? rgb(0x456376):rgb(0x7996a0)
        if level==0 {
            quad(center-h-v,center+h-v,center+h+v,center-h+v,pigment*0.63,109,n)
            return
        }
        let g=gauze ?? Mesh()
        gauze=g
        g.base=base;g.forward=forward;g.right=right
        let first=g.start
        let side=abs(dot(n,south))
        let alpha:Float=(smoke ? 0.141:0.081)+(1-side)*0.044
        for p in [center-h-v,center+h-v,center+h+v,center-h+v] {
            g.add(p,n,pigment,335,0,alpha)
        }
        g.face(first,first+1,first+2,first+3)
    }

    // A tyre has a polished running band, a separate inboard flange,
    // and a machined face. Leaving the centre open reveals the spokes.
    private func tyre(_ p:V,_ inner:Float,_ outer:Float,_ width:Float,_ color:V,_ count:Int) {
        let first=start
        for j in 0..<count {
            let a=Float(j)*tau/Float(count)
            let r=V(sin(a),cos(a),0)
            let x=p+r*inner,y=p+r*outer,z=south*(0.5*width)
            add(x-z,-r,color,7);add(x+z,-r,color,7)
            add(y-z,r,nickel,112);add(y+z,r,nickel,112)
            add(x-z,-south,color,7);add(y-z,-south,color,7)
            add(x+z,south,color,7);add(y+z,south,color,7)
            let k=first+UInt32(8*j),q=first+UInt32(8*((j+1)%count))
            for j:UInt32 in [0,2,4,6] {face(k+j,k+j+1,q+j+1,q+j)}
        }
    }

    private func wheelset(_ run:Railway.Run,_ x:Float,_ radius:Float,_ driver:Bool,_ level:Int) {
        let hub=V(x,radius,0),z=run.line.rail
        let n=level==2 ? (driver ? 40:28):level==1 ? 20:12
        let axle=south*(z+0.116)
        rod(hub-axle,hub+axle,0.078,0.078,iron,7,level==2 ? 12:7)
        let wheel=driver ? maroon:oxide
        for side:Float in [-1,1] {
            let outside=south*side
            let p=hub+outside*z
            if level==0 {
                rod(p-outside*0.052,p+outside*0.066,radius,radius,wheel,7,n)
                continue
            }
            let inner=radius-(driver ? 0.061:0.045)
            tyre(p+outside*0.017,inner,radius,0.107,steel,n)
            let flange=p-outside*(run.line.head*0.5+0.017)
            tyre(flange,inner-0.005,radius+0.024,0.022,oxide,n)
            if driver || run.line.steam {
                let phase=run.distance/radius+(side>0 ? 0:Float.pi*0.5)
                let spokes=driver ? 14:9
                for j in 0..<spokes {
                    let a=phase+tau*Float(j)/Float(spokes)
                    let along=V(sin(a),cos(a),0)
                    let span=V(cos(a),-sin(a),0)
                    block(p+along*(inner*0.5+0.046),along*(inner*0.5-0.029),span*(driver ? 0.027:0.021),outside*0.034,wheel,7)
                }
                if driver {
                    let pin=Railway.Tank.crank(run,side)
                    let k=V(pin.x,pin.y,0)
                    let arm=normalize(k)
                    block(p+k*0.5,k*0.5,cross(arm,south)*0.098,outside*0.057,wheel,7)
                    let counter=p-arm*0.491
                    block(counter,cross(arm,south)*0.242,arm*0.054,outside*0.04,maroon,105)
                }
            } else {
                rod(p-outside*0.027,p+outside*0.038,inner+0.014,inner+0.014,oxide,7,n)
                if level==2 {
                    for j in 0..<6 {
                        let a=run.distance/radius+Float(j)*tau/6
                        let pin=p+V(sin(a),cos(a),0)*0.219
                        rod(pin+outside*0.039,pin+outside*0.054,0.021,0.017,steel,7,6)
                    }
                }
            }
            let r:Float=driver ? 0.131:0.112
            rod(p-outside*0.058,p+outside*0.098,r,r,wheel,7,n/2)
            rod(p+outside*0.097,p+outside*0.128,0.078,0.071,steel,112,n/2)
        }
    }

    private func bogie(_ run:Railway.Run,_ x:Float,_ level:Int) {
        let modern=run.line.express
        let span:Float=modern ? 1.061:0
        let r:Float=modern ? 0.431:0.384
        let z=run.line.rail
        let center=V(x,r,0)
        let wheels:[Float]=modern ? [-1,1]:[0]
        for dx in wheels {wheelset(run,x+dx*span,r,false,level)}
        box(center+up*0.263,V(0.619,0.302,z*2),iron,7)
        for s:Float in [-1,1] {
            let axis=south*s
            let outer=center+axis*(z+0.228)
            let w=span+0.377
            box(outer+up*0.086,V(w*2,0.188,0.131),iron,7)
            if level<1 {continue}
            for dx in wheels {
                let p=outer+east*(dx*span)
                extrusion(p+up*0.044,south*0.106,east*0.158,up*0.179,0.042,oxide,7,2)
                rod(p+axis*0.105,p+axis*0.144,0.119,0.114,steel,7,10)
                rod(p+axis*0.145,p+axis*0.173,0.086,0.084,iron,7,10)
                for j in 0..<(modern ? 3:4) {
                    let h=p+up*(0.279+0.026*Float(j))
                    let length:Float=0.51-Float(j)*0.079
                    box(h,V(2*length,0.023,0.148),oxide,7)
                    if j==0 {
                        for a:Float in [-1,1] {
                            let mount=h+east*length*a
                            box(mount+up*0.069,V(0.076,0.164,0.156),iron,7)
                        }
                    }
                }
            }
            if modern {
                rod(outer+up*0.141,outer+up*0.492,0.244,0.233,iron,7,12)
                for k in 0...4 {
                    let spring=outer+up*(0.181+Float(k)*0.061)
                    rod(spring,spring+up*0.037,0.268,0.269,oxide,7,12)
                }
            }
        }
    }

    private func coupling(_ x:Float,_ side:Float,_ modern:Bool,_ level:Int) {
        let p=V(x,0.731,0)
        let axis=east*side
        box(p-axis*0.071,V(0.416,0.162,0.148),iron,7)
        if level>0 {
            box(p+axis*0.089,V(0.183,0.216,0.242),oxide,7)
            // Stagger the opposing hooks so they meet both the tank
            // and the coach draft gear without an open air gap.
            let hook=p+axis*0.201+south*(side*0.036)
            box(hook,V(0.123,0.126,0.072),rubber,7)
            box(hook+axis*0.043-south*(side*0.057),V(0.042,0.125,0.09),oxide,7)
            if modern {return}
            for s:Float in [-1,1] {
                let pin=p+south*(0.737*s)
                rod(pin-axis*0.218,pin+axis*0.073,0.114,0.106,iron,7,9)
                rod(pin+axis*0.074,pin+axis*0.134,0.146,0.146,oxide,7,11)
            }
        }
    }

    private func headlamp(_ point:V,_ axis:V,_ radius:Float,_ lit:Bool,_ level:Int) {
        let front=axis*radius
        let kind:Float=lit ? 110:7
        let shell=lit ? headlight:rgb(0x682d24)
        let n=level>1 ? 18:10
        rod(point-front,point+front*0.034,radius*0.876,radius,iron,7,n)
        rod(point,point+front*0.107,radius,radius*0.944,brass,112,n)
        rod(point+front*0.108,point+front*0.173,radius*0.852,radius*0.825,shell,kind,n)
        if lit && level>0 {
            let q=point+front*0.171
            oval(q,V(0.113,0.742,0.742)*radius,headlight,110,n)
        }
    }

    private func connectingBar(_ a:V,_ b:V,_ radius:Float,_ level:Int) {
        let x=(b-a)*0.5
        let y=normalize(cross(south,x))*radius
        let p=(a+b)*0.5
        block(p,x,y,south*0.026,steel,112)
        if level>1 {
            block(p,x*0.828,y*0.583,south*0.027,rubber,7)
            block(p,x*0.811,y*0.424,south*0.028,oxide,7)
        }
        for point in [a,b] {
            rod(point-south*0.035,point+south*0.035,0.084,0.084,steel,112,11)
            rod(point-south*0.039,point+south*0.039,0.059,0.059,oxide,7,10)
            rod(point-south*0.047,point+south*0.047,0.027,0.027,brass,7,6)
        }
    }

    private func valveGear(_ run:Railway.Run,_ level:Int) {
        let h=Railway.Tank.radius
        for x in Railway.Tank.drivers {wheelset(run,x,h,true,level)}
        wheelset(run,2.89,0.396,false,level)
        for side:Float in [-1,1] {
            let outward=south*side
            let cyl=V(2.896,h,side*1.002)
            rod(cyl-east*0.474,cyl+east*0.431,0.232,0.232,bottle,105,18)
            for a:Float in [-1,1] {
                let rim=cyl+east*(a>0 ? 0.413:-0.454)
                rod(rim-east*0.031,rim+east*0.032,0.251,0.251,iron,7,16)
                rod(rim+east*(a*0.032),rim+east*(a*0.058),0.206,0.205,oxide,7,16)
                if level>1 {
                    for k in 0..<10 {
                        let t=Float(k)*tau/10
                        let nut=rim+V(0,cos(t),sin(t))*0.17+east*(a*0.056)
                        rod(nut,nut+east*(a*0.028),0.016,0.016,steel,7,6)
                    }
                }
            }
            let (rear,pin,slide)=Railway.Tank.pins(run,side)
            let drive=V(slide.x,h,cyl.z)
            for a in [rear,pin] {
                rod(a-outward*0.216,a,0.059,0.059,oxide,7,9)
            }
            connectingBar(rear-outward*0.064,pin-outward*0.064,0.057,level)
            connectingBar(pin,slide,0.063,level)
            box((drive+slide)*0.5,V(0.221,0.174,0.242),steel,112)
            for offset:Float in [-0.104,0.104] {
                box(V(1.763,h+offset,drive.z),V(1.368,0.034,0.119),oxide,7)
            }
            rod(drive,V(2.496,h,cyl.z),0.048,0.048,nickel,112,9)
            box(V(2.921,h+0.317,cyl.z),V(0.657,0.195,0.312),oxide,7)
            if level>0 {
                let anchor=cyl+V(0.017,0.361,side*0.088)
                rod(anchor,anchor+up*0.612,0.076,0.064,iron,7,9)
                let pipe=V(2.844,1.467,side*0.552)
                rod(anchor+up*0.596,pipe,0.068,0.073,iron,7,9)
                let drain=cyl+V(-0.256,-0.177,0)
                rod(drain,drain-up*0.194,0.023,0.024,brass,7,7)
                box(V(1.19,1.047,side*0.994),V(0.117,0.782,0.123),iron,7)
            }
        }
    }

    private func tank(_ run:Railway.Run) {
        let shift=Railway.Tank.center
        let level=railDetail(run.world(V(shift,2,0)),4.91)
        base=run.world(V(shift,0,0))
        let count=level==2 ? 36:18
        let red=rgb(0xa33b28)
        let center=V(0,2.08,0)
        let front=center+east*3.295
        // Box frames, footplates and buffer beams.
        box(V(-0.135,1.015,0),V(7.49,0.482,0.893),iron,7)
        box(V(-0.107,1.377,0),V(7.801,0.108,2.442),iron,7)
        for side:Float in [-1,1] {
            box(V(3.798*side,0.824,0),V(0.192,0.354,2.343),red,105)
            coupling(4.012*side,side,false,level)
            for s:Float in [-1,1] {
                let b=V(3.654*side,1.168,s*0.893)
                box(b,V(0.132,0.346,0.133),iron,7)
                box(b-up*0.737,V(0.461,0.063,0.338),iron,7)
                box(b-up*0.483,V(0.084,0.486,0.122),iron,7)
                if level>0 {
                    rod(b+up*0.209,b+up*0.814,0.026,0.027,steel,7,8)
                    let pin=V(side*3.894,0.844,s*1.031)
                    rod(pin,pin+east*(side*0.019),0.047,0.047,iron,7,7)
                }
            }
        }
        valveGear(run,level)
        // Lagged boiler ahead of the cab, smokebox and hinged front door.
        rod(center-east*1.957,center+east*1.892,0.727,0.727,peacock,105,count)
        rod(center+east*1.878,front,0.749,0.749,chimney,105,count)
        for x:Float in [-1.598,-0.657,0.146,1.135,1.843,3.255] {
            let p=center+east*x
            let r:Float=x>1.9 ? 0.768:0.747
            rod(p-east*0.031,p+east*0.031,r,r,x>1.9 ? iron:brass,x>1.9 ? 7:112,count)
        }
        rod(front,front+east*0.048,0.689,0.673,oxide,7,count)
        rod(front+east*0.048,front+east*0.118,0.626,0.553,iron,7,count)
        rod(front+east*0.118,front+east*0.175,0.518,0.252,chimney,105,count)
        rod(front+east*0.171,front+east*0.24,0.123,0.093,brass,112,12)
        if level>0 {
            for q in 0..<16 {
                let a=Float(q)*tau/16
                let lock=front+V(0,sin(a),cos(a))*0.645
                rod(lock+east*0.046,lock+east*0.083,0.023,0.023,steel,7,6)
            }
            for side:Float in [-1,1] {
                let hinge=front+V(0.179,0.314*side,-0.283)
                box(hinge,V(0.044,0.068,0.687),oxide,7)
                let pin=hinge-south*0.301
                rod(pin-up*0.073,pin+up*0.073,0.048,0.047,steel,7,7)
            }
            let origin=front+east*0.244
            rod(origin-up*0.223,origin+up*0.225,0.021,0.022,steel,112,8)
            rod(origin-south*0.232,origin+south*0.231,0.022,0.021,steel,112,8)
        }
        let funnel=V(Railway.Tank.funnel,2.661,0)
        rod(funnel,funnel+up*0.236,0.386,0.217,chimney,105,count)
        rod(funnel+up*0.221,funnel+up*1.185,0.212,0.277,chimney,105,count)
        rod(funnel+up*1.184,funnel+up*1.294,0.277,0.338,brass,112,count)
        rod(funnel+up*1.293,funnel+up*1.385,0.338,0.334,chimney,105,count)
        rod(funnel+up*1.386,funnel+up*1.391,0.284,0.284,rubber,7,count)
        let dome=V(0.621,2.677,0)
        rod(dome,dome+up*0.27,0.472,0.348,peacock,105,count)
        rod(dome+up*0.259,dome+up*0.587,0.352,0.343,brass,112,count)
        oval(dome+up*0.587,V(0.343,0.231,0.343),brass,112,count)
        let sand=V(-0.967,2.623,0)
        rod(sand,sand+up*0.511,0.292,0.271,iron,7,16)
        oval(sand+up*0.49,V(0.268,0.093,0.268),oxide,7,16)
        let whistle=V(-1.384,2.677,0.092)
        rod(whistle,whistle+up*0.621,0.042,0.048,brass,7,9)
        rod(whistle+up*0.39,whistle+up*0.646,0.085,0.076,brass,112,10)
        let lamp=V(3.278,3.07,0)
        box(lamp-up*0.253,V(0.131,0.183,0.23),iron,7)
        headlamp(lamp+east*0.11,east,0.211,true,level)
        for s:Float in [-1,1] {
            let side=south*s
            let sideTank=V(-0.202,1.945,1.001*s)
            extrusion(sideTank,south*0.179,east*1.866,up*0.503,0.082,bottle,105,level>0 ? 3:1)
            let board=sideTank+side*0.185
            if level>0 {
                let number=board+side*0.015
                extrusion(number,side*0.019,east*0.269,up*0.14,0.031,brass,112,2)
                extrusion(number+side*0.021,side*0.004,east*0.247,up*0.119,0.018,rubber,105,2)
                railwayLabel("17",number+side*0.027,P(0.415,0.226),s,brass)
                for a:Float in [-1,1] {
                    box(board+up*(a*0.408),V(3.526,0.021,0.013),brass,112)
                    box(board+east*(a*1.758),V(0.02,0.82,0.011),brass,112)
                }
                for j in 0..<21 {
                    let x=Float(j)*0.176-1.76
                    for y:Float in [-0.466,0.463] {
                        let bolt=board+V(x,y,0)
                        rod(bolt,bolt+side*0.019,0.021,0.017,iron,7,6)
                    }
                }
                let rail=V(-1.512,2.638,0.847*s)
                rod(rail,rail+east*4.548,0.029,0.029,brass,112,8)
                for k in 0...5 {
                    let post=rail+east*(Float(k)*0.905)
                    rod(post,post-side*0.469,0.023,0.024,brass,7,7)
                }
                let hatch=V(1.232,2.448,1.01*s)
                rod(hatch,hatch+up*0.073,0.158,0.161,iron,7,12)
                rod(hatch+up*0.074,hatch+up*0.102,0.175,0.173,brass,112,12)
            }
        }
        steamCab(level)
        base=run.world(.zero)
    }

    private func steamCab(_ level:Int) {
        let lattice=rgb(0x8a5131)
        let glass=rgb(0x456671)
        box(V(-2.832,1.448,0),V(2.154,0.059,2.315),lattice,2)
        box(V(-3.622,1.869,0),V(0.586,0.844,2.239),bottle,105)
        for s:Float in [-1,1] {
            let side=south*s
            box(V(-2.067,2.024,s*1.111),V(0.792,1.111,0.091),peacock,105)
            box(V(-3.431,2.271,s*1.111),V(0.755,1.602,0.096),peacock,105)
            let surround=V(-2.109,2.987,s*1.119)
            for q:Float in [-1,1] {
                box(surround+east*(q*0.333),V(0.081,0.876,0.11),bottle,105)
                box(surround+up*(q*0.408),V(0.742,0.073,0.11),bottle,105)
                let handle=V(-2.762+q*0.301,1.431,s*1.216)
                rod(handle,handle+up*1.137,0.028,0.029,steel,112,8)
            }
            box(V(-3.422,3.014,s*1.112),V(0.737,0.893,0.092),bottle,105)
            box(V(-2.743,3.436,s*1.112),V(2.092,0.182,0.096),peacock,105)
            railGlass(surround,east*0.297,up*0.382,side,level)
            if level>0 {
                for j in 0...2 {
                    let step=V(-2.751,0.643+0.282*Float(j),1.094*s)
                    box(step,V(0.547,0.052,0.28),oxide,7)
                    for q:Float in [-1,1] {
                        box(step+V(0.238*q,0.146,-0.107*s),V(0.039,0.301,0.051),iron,7)
                    }
                }
                for j in 0...4 {
                    let coal=V(-3.621,2.294,Float(j)*0.203*s)
                    oval(coal,V(0.229,0.128,0.198),rubber,7,9,0.18)
                }
            }
        }
        for x:Float in [-3.716,-1.768] {
            box(V(x,2.448,0),V(0.094,2.067,2.238),peacock,105)
            let d:Float=x < -3 ? -1:1
            for s:Float in [-1,1] {
                let pane=V(x,3.007,s*0.68)
                rod(pane+east*(d*0.049),pane+east*(d*0.094),0.334,0.326,brass,112,21)
                rod(pane+east*(d*0.095),pane+east*(d*0.096),0.293,0.286,glass,109,21)
            }
        }
        box(V(-1.983,2.068,0),V(0.362,1.174,1.217),iron,7)
        if level>0 {
            for z:Float in [-0.4,0,0.4] {
                let dial=V(-2.174,2.36,z)
                rod(dial+east*0.036,dial-east*0.027,0.113,0.121,brass,112,13)
                rod(dial-east*0.028,dial-east*0.035,0.089,0.089,headlight,7,13)
                rod(dial-east*0.039,dial+V(-0.039,0.082,0.04),0.008,0.008,iron,7,5)
            }
        }
        archRoof(-2.749,1.226,1.257,3.462,0.286,iron,level)
    }

    private func archRoof(_ center:Float,_ length:Float,_ width:Float,_ rim:Float,_ rise:Float,_ color:V,_ level:Int) {
        let n=level==2 ? 18:10
        let axis=east*length
        let underside=up*0.069
        func ridge(_ j:Int)->V {
            let u=2*Float(j)/Float(n)-1
            return V(center,rim+rise*(1-u*u),u*width)
        }
        for j in 0..<n {
            let a=ridge(j),b=ridge(j+1)
            let normal=normalize(cross(b-a,east))
            quad(a-axis,a+axis,b+axis,b-axis,color,7,normal)
            quad(a-axis-underside,a+axis-underside,b+axis-underside,b-axis-underside,color*0.77,7,-normal)
            for side:Float in [-1,1] {
                let x=axis*side
                let bottom=V(center,rim-0.067,0)
                quad(a+x,b+x,bottom+x+south*b.z,bottom+x+south*a.z,color,7,east*side)
            }
        }
    }

    // Reconstruct the emission point at the time of release. The trail
    // can therefore remain above the bridge while the train slows down,
    // or hang for a moment after the chimney has gone inside a bore.
    private func railVapour(_ run:Railway.Run,_ w:World) {
        let d=run.direction
        let funnel=Railway.Tank.center+Railway.Tank.funnel
        let eye=plumageView?.eye ?? V(0,10,53)
        let detail=railDetail(run.world(V(funnel-4.2,5.2,0)),10.83)
        let wind:Float=Float(w.atmosphere?.wind ?? 0.3)
        let interval:Float=detail==0 ? 0.107:0.042
        let current=Int(floor(run.time/interval))
        let n=detail==0 ? 6:11
        var clouds=[(d:Float,p:V,r:Float,a:Float,color:V,phase:Float)]()
        for j in max(0,current-Int(2.52/interval))...max(0,current) {
            let t=Float(j)*interval
            let age=run.time-t
            if age<0 {continue}
            let motion=run.service.motion(t)
            let x=motion.x+d*funnel
            if abs(x)>Railway.mouth-0.39 {continue}
            let id=Float(j)
            let turn=(motion.x*d+run.service.end)/Railway.Tank.radius
            let beat=0.5+0.5*cos(turn*4)
            let flow=smooth(0.09,1.95,motion.y)
            let force=flow*(0.31+0.69*beat)
            let draw=1-exp(-age*5.26)
            let vx=motion.y*d*0.142*draw+(0.211+0.437*wind)*age
            let vy=age*(1.147+0.226*force+0.142*sin(id*1.01))+draw*(0.398+0.293*force)
            let vz=age*(-0.298*wind+0.127*cos(id*0.59))
            let p=V(x+vx,Railway.top+4.066+vy,Railway.track+vz)
            let r:Float=0.208+age*(0.249+0.081*sin(id*2.6))+draw*(0.16+0.271*force)
            let edge=(1-smooth(0.64,2.46,age))*smooth(0,0.067,age)
            let pulse:Float=flow*0.061+force*0.139+0.018
            let a=min(0.27,pulse*edge*(detail==0 ? 2.15:1))
            if a>0.003 {
                let base:Float=0.699+0.431*smooth(0.047,0.841,age)
                let color=rgb(0xf4f5f3)*(base+0.185*beat+0.08*sin(id*0.599))
                clouds.append((distance_squared(p,eye),p,r,a,color,id))
            }
            if detail>0 && age<0.765 && t>run.service.inbound.time+run.line.dwell && motion.y<1.475 {
                for side:Float in [-1,1] {
                    let v=V(x+d*(0.216-0.941*age),Railway.top+0.31+age*0.739,Railway.track+side*(1.022+age*0.383))
                    let alpha=smooth(0,0.46,motion.y)*(1-smooth(0.71,1.475,motion.y))
                    let amount=alpha*(1-smooth(0.28,0.765,age))*smooth(0,0.067,age)
                    if amount>0.01 {
                        clouds.append((distance_squared(eye,v),v,0.094+age*0.473,0.109*amount,rgb(0xfefefe),id))
                    }
                }
            }
        }
        if clouds.isEmpty {return}
        let g=gauze ?? Mesh()
        gauze=g
        g.pose()
        for q in clouds.sorted(by:{$0.d>$1.d}) {
            let towards=eye-q.p
            if length_squared(towards)<0.01 {continue}
            let front=normalize(towards)
            let right=normalize(cross(abs(front.y)>0.947 ? east:up,front))
            let across=cross(front,right)
            let k=g.start
            g.add(q.p+front*q.r*0.281,front,q.color,98,0,q.a)
            for j in 0..<n {
                let a=Float(j)*tau/Float(n)
                let v=right*cos(a)+across*sin(a)
                let radius=q.r*(0.992+0.126*cos(a*4+q.phase))
                let normal=normalize(v+front*0.383)
                g.add(q.p+v*radius,normal,q.color*0.904,98,0,0)
                g.i += [k,k+1+UInt32(j),k+1+UInt32((j+1)%n)]
            }
        }
    }

    // A recessed sliding leaf gets its own frame, glazed opening, split
    // gasket and handle. Only the platform side can open. A clear vestibule
    // extends all the way to the opposite door.
    private func trainDoor(_ run:Railway.Run,_ x:Float,_ s:Float,_ active:Bool,_ frame:V,_ level:Int) {
        let line=run.line,modern=run.line.express
        let width=line.opening
        let door=active && s==run.direction ? run.door:0
        let floor=line.floor
        let side=south*s
        let half=width*0.25
        let center=V(x,floor+1.029,(line.halfWidth-0.107)*s)
        let light=modern ? rgb(0xd9dfde):rgb(0xe3c7a0)
        let surround=modern ? rubber:latticeTint(run.line)
        let frameColor=modern ? rgb(0xdde1dc):frame
        let height:Float=modern ? 0.39:0.418
        box(center+V(0,1.048,0)+side*0.059,V(width+0.064,0.086,0.103),surround,7)
        box(center+V(0,-1.038,0)+side*0.026,V(width,0.018,0.166),steel,112)
        for d:Float in [-1,1] {
            let point=center+east*(d*(half+door*(half*2+0.023)))
            let pane=point+up*0.389
            let high=pane.y+height
            let low=pane.y-height
            let bottom=low-floor
            box(V(point.x,floor+bottom*0.5,point.z),V(half*2,bottom,0.039),frameColor,105)
            box(V(point.x,(high+floor+2.04)*0.5,point.z),V(half*2,floor+2.04-high,0.039),frameColor,105)
            for edge:Float in [-1,1] {
                let jamb=pane+east*(edge*(half-0.036))
                box(jamb,V(0.071,height*2,0.039),frameColor,105)
                if level>0 {
                    box(jamb-east*(edge*0.035),V(0.024,height*2,0.042),surround,7)
                    box(pane+up*(edge*height),V(half*2-0.136,0.023,0.046),surround,7)
                }
            }
            railGlass(pane,east*(half-0.057),up*height,side,level,modern)
            let split=point-east*(d*(half-0.008))
            box(split-up*0.011,V(0.017,2.038,0.045),rubber,7)
            if level>0 {
                box(point+up*0.904+side*0.021,V(half*1.469,0.025,0.007),light,112)
                let handle=point+V(-d*(half-0.057),-0.159,0)+side*0.031
                box(handle,V(0.046,0.214,0.02),modern ? rubber:brass,modern ? 7:112)
                let jamb=center+east*(d*(width*0.5+0.018))+side*0.049
                box(jamb,V(0.041,2.068,0.109),surround,7)
                if !modern {
                    let rail=jamb+east*(d*0.071)+side*0.048
                    rod(rail-up*0.431,rail+up*0.318,0.016,0.016,brass,112,8)
                    for off:Float in [-0.431,0.318] {
                        let base=rail+up*off
                        rod(base,base-side*0.054,0.016,0.016,brass,112,6)
                    }
                }
            }
        }
        let lintel=center+side*0.063+up*1.159
        box(lintel,V(width+0.034,0.213,0.074),frame,7)
        if modern {
            let light=door>0 ? rgb(0xf58b37):rgb(0x485961)
            box(lintel+side*0.041,V(0.283,0.042,0.023),light,door>0 ? 110:7)
        }
    }

    private func latticeTint(_ line:Railway.Line)->V {
        line.steam ? rgb(0x824b29):line.recovery ? rgb(0x584938):bottle
    }

    private func timberWindows(_ run:Railway.Run,_ a:Float,_ b:Float,_ n:Int,_ s:Float,_ level:Int) {
        let line=run.line
        let pine=latticeTint(line)
        let ivory=rgb(line.steam ? 0xbf804a:0xebe1bf)
        let body=line.steam ? maroon:line.recovery ? rgb(0x485f4f):peacock
        let floor=line.floor,side=south*s
        let span=b-a
        let at=V((a+b)*0.5,floor,(line.halfWidth-0.036)*s)
        box(at+up*0.424,V(span,0.851,0.072),body,105)
        box(at+up*1.963,V(span,0.437,0.074),ivory,105)
        box(at+up*0.865,V(span,0.066,0.078),ivory,105)
        box(at+up*0.087+side*0.038,V(span,0.038,0.011),pine,7)
        box(at+up*0.798+side*0.038,V(span,0.031,0.012),line.steam ? brass:ivory,7)
        let width=span/Float(n)
        let half=width*0.5
        for i in 0..<n {
            let p=V(a+width*(Float(i)+0.5),floor+1.316,at.z)
            let bare:Bool=line.recovery && i%7==2 && span>2 && s<0
            let stile:Float=n==1 ? 0.132:0.11
            for q:Float in [-1,1] {
                box(p+east*(q*(half-stile*0.25)),V(stile*0.5+0.001,0.868,0.072),ivory,105)
                if level>0 {
                    let depth=side*0.017
                    box(p+east*(q*(half-stile*0.5))+depth,V(0.035,0.861,0.054),pine,7)
                    box(p+up*(q*0.423)+depth,V(width-stile,0.043,0.058),pine,7)
                    if line.steam {
                        let rail=p+V(0,-0.863+q*0.229,0)+side*0.041
                        box(rail,V(width-0.14,0.026,0.016),rgb(0xab603c),7)
                        box(p+V(q*(half-0.079),-0.863,0)+side*0.043,V(0.027,0.468,0.012),rgb(0xab603c),7)
                    }
                }
            }
            if bare {
                for j in 0..<5 {
                    let h=p+up*(Float(j-2)*0.163)
                    box(h,V(width-stile,0.152,0.054),rgb(0x8d7652),2)
                }
            } else {
                railGlass(p,east*(half-stile*0.5),up*0.423,side,level)
                if level>1 && span>3 && n>1 {
                    railJoinery(p,half,s,line,plumageView.map{distance(base+rotate(p),$0.eye)<3.7} ?? true)
                }
                box(p+up*0.219,V(width-stile,0.043,0.048),pine,7)
            }
        }
        if level>0 {
            let glass=rgb(0x6f563a)
            box(at+up*0.849+side*0.038,V(span,0.039,0.037),pine,7)
            if n>1 {
                let badge=at+up*0.458+side*0.059
                box(badge,V(1.239,0.341,0.023),ivory,105)
                box(badge+side*0.014,V(1.194,0.304,0.009),line.steam ? maroon:bottle,105)
                railwayLabel("山あい線",badge+side*0.022,P(1.071,0.276),s,rgb(0xf5dfb6))
                let handle=at+up*1.857-side*0.443
                let stretch=east*(span*0.47)
                rod(handle-stretch,handle+stretch,0.018,0.018,brass,7,7)
                for j in 0..<n {
                    let grip=handle+east*((Float(j)+0.5)*width-span*0.5)
                    rod(grip,grip+up*0.292,0.012,0.013,glass,7,6)
                    rod(grip,grip-up*0.159,0.011,0.011,glass,7,6)
                    let q=grip-up*0.159
                    rod(q-east*0.061,q+east*0.061,0.015,0.015,brass,7,6)
                }
            }
        }
    }

    private func heritageCar(_ run:Railway.Run,_ x:Float) {
        let line=run.line
        let c:Float=line.steam ? 3.984:4.612
        let span:Float=line.steam ? 2.424:2.117
        let level=railDetail(run.world(V(x,1.85,0)),c+0.81)
        let floor=line.floor,w=line.halfWidth
        let body=line.steam ? maroon:line.recovery ? rgb(0x485f4f):peacock
        let ivory=rgb(line.steam ? 0xbc8148:0xeadeb5)
        let wooden=latticeTint(line)
        let roof=line.steam ? iron:rgb(0x8e8881)
        let plank=rgb(0x805437)
        let threshold=line.entrance
        let a=threshold-line.opening*0.5
        let b=threshold+line.opening*0.5
        base=run.world(V(x,0,0))
        box(V(0,floor-0.13,0),V(c*2-0.109,0.162,w*2-0.112),iron,7)
        box(V(0,floor-0.041,0),V(c*2,0.082,w*2),plank,2)
        box(V(0,0.649,0),V(2.175,0.259,1.128),oxide,7)
        for s:Float in [-1,1] {
            bogie(run,span*s,level)
            let side=south*s
            let end=east*s
            let p=V(c*s,floor,0)
            coupling((c+0.071)*s,s,false,level)
            box(V(0,floor-0.132,s*(w-0.117)),V(c*2-0.086,0.216,0.144),iron,7)
            timberWindows(run,-a,a,line.centralPanes,s,level)
            timberWindows(run,b,c,1,s,level)
            timberWindows(run,-c,-b,1,s,level)
            for sign:Float in [-1,1] {
                trainDoor(run,threshold*sign,s,x==0,wooden,level)
            }
            // Three separate end lights and a driver's controller beyond
            // the last door. Leave the centre of the saloon unobstructed.
            box(p+up*0.454,V(0.092,0.913,w*2),body,105)
            box(p+up*1.955,V(0.092,0.452,w*2),ivory,105)
            box(p+up*0.853+end*0.05,V(0.018,0.034,w*2),ivory,105)
            for j in 0..<3 {
                let q=p+V(0,1.309,(Float(j)-1)*w*0.6667)
                railGlass(q,south*(w/3),up*0.451,end,level)
                for d:Float in [-1,1] {
                    let post=q+south*(d*(w/3-0.03))
                    box(post,V(0.102,0.927,0.066),ivory,105)
                    if level>0 {
                        box(q+up*(d*0.421),V(0.107,0.034,w*0.66-0.022),wooden,105)
                    }
                }
                box(q+up*0.19,V(0.068,0.033,w*0.651),wooden,105)
            }
            if !line.steam {
                headlamp(p+up*0.564+end*0.169,end,0.162,s>0,level)
                box(p+V(0,-0.244,0),V(0.089,0.282,w*1.915),bottle,105)
                if level>0 {
                    let sign=p+end*0.052+up*1.942
                    box(sign,V(0.04,0.295,0.726),bottle,105)
                    railLettering(line.recovery ? "徐行":"普通",sign+end*0.024,P(0.626,0.258),end,ivory)
                    let guardBar=p+V(0,-0.672,0)+end*0.126
                    box(guardBar,V(0.074,0.097,w*1.791),oxide,7)
                    for j in 0...12 {
                        let r=guardBar+south*(Float(j-6)*0.162)
                        rod(r,r-end*0.146+up*0.367,0.025,0.025,iron,7,6)
                    }
                    let control=p-end*0.187+V(0,0.414,-0.437)
                    box(control,V(0.241,0.821,0.434),oxide,7)
                    rod(control+up*0.431,control+up*0.546,0.139,0.123,brass,112,10)
                    rod(control+up*0.526,control+V(-0.231*s,0.566,0.05),0.028,0.027,brass,112,7)
                }
            } else if s<0 && x<0 {
                for z:Float in [-0.889,0.889] {
                    let q=p+V(-0.117,0.572,z)
                    rod(q+east*0.089,q,0.101,0.101,iron,7,10)
                    rod(q,q-east*0.03,0.076,0.076,vermilion,110,10)
                }
            }
            if level>0 {
                let seating=V(0,floor,w-0.349)
                let bench=seating*V(1,1,s)
                let len=a*2-0.331
                box(bench+up*0.207,V(len,0.366,0.446),wooden,105)
                extrusion(bench+up*0.416,east*(len*0.5),up*0.041,south*0.253,0.036,maroon,105,2)
                box(bench+up*0.619+side*0.185,V(len,0.349,0.079),maroon,105)
                for q:Float in [-1,1] {
                    let arm=bench+east*q*len*0.499
                    box(arm+up*0.436,V(0.064,0.531,0.49),wooden,105)
                }
                box(V(0,floor+2.105,s*(w-0.387)),V(c*2,0.146,0.051),ivory,105)
                for j in 0...3 {
                    let lamp=V((Float(j)-1.5)*1.67,floor+2.087,0)
                    if s>0 {
                        rod(lamp,lamp+up*0.236,0.13,0.159,iron,7,9)
                        oval(lamp,V(0.152,0.106,0.152),headlight,110,10)
                    }
                }
            }
        }
        let rim=floor+2.184
        archRoof(0,c+0.102,w,rim,0.231,roof,level)
        if !line.steam {
            let clerestory=V(0,rim+0.282,0)
            box(clerestory,V(6.436,0.285,1.219),wooden,105)
            archRoof(0,3.323,0.684,rim+0.412,0.081,roof,level)
            if level>0 {
                for s:Float in [-1,1] {
                    for j in 0..<10 {
                        let spot=clerestory+V((Float(j)-4.5)*0.631,0.027,0.613*s)
                        box(spot,V(0.538,0.148,0.013),rgb(0x415455),109)
                    }
                }
            }
        } else {
            for j in 0...3 {
                let vent=V((Float(j)-1.5)*1.638,rim+0.221,0)
                rod(vent,vent+up*0.126,0.074,0.087,oxide,7,9)
                rod(vent+up*0.104,vent+up*0.173,0.149,0.057,steel,7,10)
            }
        }
        base=run.world(.zero)
    }

    private func trolley(_ run:Railway.Run) {
        let wire=Railway.collector(run)
        let tip=wire-up*0.066
        let post=V(0,3.83,0)
        let mount=post-up*0.204
        let radius:Float=0.066
        box(mount,V(0.72,0.123,0.617),iron,7)
        rod(mount,post,0.189,0.135,oxide,7,10)
        rod(post-south*0.191,post+south*0.191,0.116,0.117,iron,7,10)
        rod(post,tip,0.041,0.027,rubber,7,10)
        let axis=normalize(tip-post)
        for s:Float in [-1,1] {
            let lug=tip+south*s*0.046
            rod(tip-axis*0.174,lug,0.017,0.017,oxide,7,7)
            rod(lug,lug-south*s*0.037,radius,radius,brass,112,14)
            let spring=post+V(0.253,-0.044,s*0.172)
            rod(spring,post+axis*0.494+south*s*0.117,0.027,0.024,steel,7,7)
        }
        let tail=tip-axis*0.221
        let anchor=V(-4.52,3.114,0)
        // A retrieval cord bends slightly under its own weight.
        var a=tail
        for j in 1...5 {
            let u=Float(j)*0.2
            let b=tail+(anchor-tail)*u-up*(u*(1-u)*0.49)
            rod(a,b,0.009,0.009,oxide,7,5)
            a=b
        }
    }

    // Longitudinal stations loft a continuous shell. For each station
    // reuse one section for the painted flanks, the wrap-around glass and
    // the recessed lights. The two end cars share the same mould.
    private func nose(_ facing:Float,_ level:Int) {
        // distance from coupling, bottom, crown, half breadth
        let sections:[F]=[
            F(12.84,0.581,3.762,1.465),F(13.38,0.581,3.762,1.465),
            F(13.84,0.581,3.742,1.462),F(14.26,0.581,3.689,1.448),
            F(14.72,0.581,3.617,1.428),F(15.12,0.581,3.492,1.406),
            F(15.54,0.581,3.312,1.382),F(15.97,0.596,3.049,1.354),
            F(16.34,0.607,2.773,1.322),F(16.64,0.629,2.565,1.291),
            F(16.916,0.651,2.401,1.251),F(17.23,0.681,2.262,1.179),
            F(17.51,0.71,2.166,1.103),F(17.837,0.745,2.082,1.002),
            F(18.12,0.786,2.012,0.907),F(18.356,0.841,1.942,0.803),
            F(18.565,0.904,1.866,0.656),F(18.687,0.968,1.799,0.526),
            F(18.761,1.038,1.708,0.378),F(18.816,1.127,1.607,0.223),
            F(18.842,1.212,1.505,0.109),F(18.853,1.313,1.398,0.053)]
        // side fraction, normalized height, from floor pan to roof
        let shape:[P]=[
            P(0,0),P(0.721,0),P(0.856,0.009),P(0.928,0.027),
            P(0.971,0.059),P(0.994,0.1),P(1,0.156),P(1,0.326),P(1,0.349),
            P(1,0.386),P(1,0.424),P(1,0.47),P(1,0.522),P(1,0.589),
            P(0.999,0.661),P(0.998,0.714),P(0.996,0.757),P(0.991,0.798),
            P(0.974,0.845),P(0.951,0.883),P(0.914,0.916),P(0.855,0.946),
            P(0.773,0.966),P(0.659,0.981),P(0.548,0.989),P(0.422,0.995),
            P(0.248,0.999),P(0.047,1),P(0,1)]
        let dark=rgb(0x273948),ice=rgb(0xd5eefd)
        let last=sections.count-1,top=shape.count-1
        // Slide whole rings over the mould, instead of rounding a curved
        // colour boundary to the nearest vertex on each successive ring.
        let lower:[Float]=[13,13.5,14.1,14.86,13.972,13.431,13.423,13.806,
                          14.555,15.648,17.271,19.198,19.49,18.908,17.656,16.263,
                          15.096,14.33,13.851,13.47,13.2,13]
        func contour(_ x:Int,_ y:Int)->P {
            if y<7 || y>=26 {return shape[y]}
            if y<=11 {
                var q=shape[y]
                let fade=0.983*smooth(13,19,Float(x))
                q.y+=(0.38-q.y)*fade
                return q
            }
            let strength:Float=y<=13 ? Float(y-11)*0.5:Float(26-y)/13
            let u=Float(y)+(lower[x]-13)*strength
            let a=Int(floor(u))
            return shape[a]+(shape[a+1]-shape[a])*(u-Float(a))
        }
        func point(_ x:Int,_ y:Int,_ side:Float)->V {
            let section=sections[x],q=contour(x,y)
            let h=section.y+(section.z-section.y)*q.y
            return V(section.x*facing,h,side*section.w*q.x)
        }
        for side:Float in [-1,1] {
            // Share vertex normals across colour boundaries to preserve
            // the highlight as it sweeps up the nose into the roof.
            var normals=[V]()
            normals.reserveCapacity(sections.count*shape.count)
            for i in 0...last {
                for j in 0...top {
                    let ax=point(min(i+1,last),j,side)-point(max(0,i-1),j,side)
                    let ay=point(i,min(j+1,top),side)-point(i,max(0,j-1),side)
                    normals.append(normalize(cross(ax,ay))*(side*facing))
                }
            }
            for x in 0..<last {
                for y in 0..<top {
                    var paint=porcelain
                    var kind:Float=105
                    let surround=x>=3 && x<=10 && y>=13
                    let windscreen=x>=4 && x<=9 && y>=15 && y<top-1
                    if y<5 {paint=dark}
                    else if y==7 && x<19 {paint=vermilion}
                    else if y>=8 && y<=9 && x<19 {paint=jade}
                    else if y==10 && x<19 {paint=navy}
                    if surround {paint=navy}
                    if windscreen {paint=visor;kind=109}
                    let k=start
                    for (i,j) in [(x,y),(x+1,y),(x+1,y+1),(x,y+1)] {
                        let n=normals[i*shape.count+j]
                        add(point(i,j,side),n,paint,kind)
                    }
                    face(k,k+1,k+2,k+3)
                }
            }
            for y in 0..<top {
                let far=point(last,y,side),near=point(last,y+1,side)
                let tip=V(facing*18.858,1.355,0)
                let k=start
                for point in [far,near,tip] {add(point,east*facing,porcelain,105)}
                i += [k,k+1,k+2]
            }
            // Conform running lights and wipers to the triangulated
            // surface. Use the same diagonal as face(), including at
            // the staggered transition from the cab to the nose.
            func accessory(_ x:Float,_ y:Float,_ offset:Float)->V {
                let a=min(last-1,Int(floor(x))),b=min(top-1,Int(floor(y)))
                let h=x-Float(a),v=y-Float(b)
                let xi=h>v ? a+1:a,yi=h>v ? b:b+1
                func lifted(_ i:Int,_ j:Int)->V {
                    let n=normals[i*shape.count+j]
                    return point(i,j,side)+n*offset
                }
                let p=lifted(a,b)*(1-max(h,v))+lifted(a+1,b+1)*min(h,v)
                return p+lifted(xi,yi)*abs(h-v)
            }
            func line(_ u:Float,_ lo:Float,_ hi:Float,_ h:Float)->(V,V) {
                let x=10.71+5.751*u
                let bend=sin(Float.pi*u)
                let center:Float=0.786+0.137*u-0.081*bend
                let width:Float=0.011+0.074*sqrt(max(0,bend))
                // Express the LED ribbon in fractions of the body height.
                // The material changes are independent of the windscreen.
                func at(_ edge:Float)->V {
                    let i=Int(x)
                    let target=center+width*edge
                    var low:Float=0.47
                    for j in 12...25 {
                        let a=contour(i,j).y,b=contour(i+1,j).y
                        let high=a+(b-a)*(x-Float(i))
                        if high>=target {
                            let p=Float(j-1)+sat((target-low)/(high-low))
                            return accessory(x,p,h)
                        }
                        low=high
                    }
                    return accessory(x,25,h)
                }
                return (at(lo),at(hi))
            }
            let lens=facing>0 ? ice:rgb(0xee3b2a)
            for (startU,endU,lo,hi,height,color,kind):(Float,Float,Float,Float,Float,V,Float) in [
                (0,1,-1,1,0.018,navy,105),
                (0.033,0.931,-0.761,0.68,0.026,rubber,109),
                (0.098,0.887,-0.511,-0.135,0.035,lens,110),
                (0.152,0.816,0.011,0.403,0.035,lens,110)] {
                var (p,q)=line(startU,lo,hi,height)
                for j in 1...25 {
                    let u=startU+(endU-startU)*(Float(j)/25)
                    let (r,s)=line(u,lo,hi,height)
                    let n=normalize(cross(r-p,q-p))*side*facing
                    quad(p,r,s,q,color,kind,n)
                    p=r;q=s
                }
            }
            if level>0 {
                let arm=accessory(9.938,24.37,0.046)
                let blade=accessory(7.483,22.14,0.069)
                rod(arm,blade,0.022,0.019,rubber,7,8)
                let a=accessory(7.482,20.053,0.042)
                let b=accessory(7.482,23.209,0.042)
                rod(a,blade,0.023,0.022,rubber,7,7)
                rod(blade,b,0.022,0.023,rubber,7,7)
                // Shallow access seam at the coupling hatch.
                for j in 13...20 {
                    let p=accessory(Float(j),11.89,0.013)
                    let q=accessory(Float(j+1),11.89,0.013)
                    rod(p,q,0.008,0.008,steel,7,5)
                }
            }
        }
    }

    private func expressRoof(_ d:Float,_ level:Int) {
        let length:Float=12.618
        let x:Float=d*6.534
        let start=V(x,3.114,0)
        let axis=east*(length*0.5)
        let ribs:[P]=[P(1.452,3.113),P(1.428,3.268),P(1.394,3.391),P(1.339,3.499),
                      P(1.251,3.593),P(1.132,3.656),P(0.965,3.703),P(0.803,3.728),
                      P(0.618,3.746),P(0.363,3.757),P(0,3.762)]
        for s:Float in [-1,1] {
            for j in ribs.indices {
                let q=ribs[j],k=self.start
                let span=ribs[min(ribs.count-1,j+1)]-ribs[max(0,j-1)]
                let n=normalize(V(0,-span.x,s*span.y))
                let p=V(x,q.y,q.x*s)
                let body=j==0 ? navy:porcelain
                add(p-axis,n,body,105)
                add(p+axis,n,body,105)
                if j>0 {face(k-2,k-1,k+1,k)}
            }
            if level>0 {
                box(start+V(0,0.111,s*0.56),V(length,0.043,0.957),rgb(0xbec2bc),7)
                box(start+V(0,0.076,s*0.688),V(length,0.026,0.094),rgb(0xebf5ee),110)
                box(start+V(0,0.018,s*1.196),V(length,0.156,0.309),rgb(0x86979e),7)
            }
        }
        let cabinet=V(9.695*d,3.822,0)
        extrusion(cabinet,up*0.093,east*1.917,south*0.746,0.18,rgb(0xa3afac),105,3)
        if level>0 {
            for j in 0..<2 {
                let fan=cabinet+east*((Float(j)-0.5)*1.587)
                rod(fan+up*0.09,fan+up*0.102,0.553,0.538,iron,7,24)
                for k in -6...6 {
                    let a:Float=Float(k)*0.075
                    let length=sqrt(0.279-a*a)
                    box(fan+V(a,0.116,0),V(0.014,0.02,2*length),nickel,7)
                }
            }
        }
    }

    private func expressSide(_ run:Railway.Run,_ d:Float,_ s:Float,_ level:Int) {
        let line=run.line,side=south*s
        let w=line.halfWidth,anchor:Float=0.227
        let a=line.entrance-line.opening*0.5
        let b=line.entrance+line.opening*0.5
        let end:Float=12.844
        let bottom:Float=2.051,window:Float=0.893
        let sill=bottom+0.5*window
        let dark=rgb(0x274454)
        let rubber=rgb(0x142a36)
        let length=end-anchor
        let flank=V((end+anchor)*0.5*d,1.006,s*(w-0.041))
        box(flank,V(length,0.222,0.068),porcelain,105)
        box(flank-up*0.125,V(length,0.029,0.065),navy,105)
        for (left,right):(Float,Float) in [(anchor,a),(b,end)] {
            let x=(left+right)*0.5*d,len=right-left
            let p=V(x,0,s*(w-0.039))
            let panels:[(Float,Float,V)]=[
                (1.111,1.618,porcelain),(1.618,1.691,vermilion),
                (1.691,1.931,jade),(1.931,bottom,navy),
                (bottom+window,3.124,navy)]
            for (low,high,paint) in panels {
                box(p+up*((low+high)*0.5),V(len,high-low,0.078),paint,105)
            }
            if left==anchor {
                box(p+up*sill,V(len,window,0.078),porcelain,105)
                if level>0 {
                    let marker=p+up*2.537+side*0.042
                    extrusion(marker,side*0.014,east*0.448,up*0.139,0.042,rubber,7,2)
                    let face=marker+side*0.019
                    let gold=rgb(0xf1c26c)
                    railwayLabel(run.pass ? "急行":"普通",face+east*(0.156*s),P(0.469,0.197),s,gold,110)
                    railwayLabel(d>0 ? "01":"02",face-east*(0.237*s),P(0.251,0.194),s,rgb(0x88c9cb),110)
                }
                continue
            }
            let width=len/7
            for j in 0..<7 {
                let pane=V((left+(Float(j)+0.5)*width)*d,sill,p.z)
                let half=width*0.373
                for edge:Float in [-1,1] {
                    let seam=pane+east*(edge*width*0.4365)
                    box(seam,V(width*0.1274,window,0.078),navy,105)
                    let strip=pane+up*(edge*0.424)
                    box(strip,V(half*2,0.046,0.079),dark,105)
                    if level>0 {
                        box(pane+east*(edge*(half-0.022)),V(0.049,window,0.076),rubber,7)
                        box(pane+up*(edge*0.391),V(half*2,0.034,0.072),rubber,7)
                        for k:Float in [-1,1] {
                            let corner=pane+V(edge*(half-0.069),k*0.351,0)
                            let h=V(edge*0.057,k*0.059,0)
                            let u=V(-edge*0.092,k*0.093,0)
                            block(corner+h*0.47,h*0.51,u*0.366,south*0.038,rubber,7)
                        }
                    }
                }
                railGlass(pane,east*(half+0.002),up*0.406,side,level,true)
                if level>1 && (plumageView.map{distance(base+rotate(pane),$0.eye)<5.92} ?? true) {
                    expressReveal(pane,half,s)
                }
                if level>0 {
                    // Seat pairs, an aisle through the middle, and a small
                    // white headrest cover visible through the tinted glass.
                    for z:Float in [0.535,1.039] {
                        let base=V(pane.x-0.096,line.floor,z*s)
                        let tone=j%2==0 ? jade:rgb(0x216171)
                        box(base+up*0.193,V(0.337,0.388,0.329),iron,7)
                        box(base+up*0.416,V(0.461,0.103,0.45),tone,105)
                        let back=base+V(-0.26,0.81,0)
                        block(back,east*0.061,V(-0.053,0.429,0),south*0.219,tone,105)
                        box(back+V(-0.039,0.326,0),V(0.169,0.213,0.332),porcelain,105)
                        box(base+V(0,0.674,s*0.235),V(0.475,0.07,0.045),oxide,7)
                    }
                }
            }
        }
        trainDoor(run,d*line.entrance,s,true,porcelain,level)
    }

    private func rapid(_ run:Railway.Run,_ d:Float) {
        let level=railDetail(run.world(V(d*9.391,2.16,0)),9.88)
        let floor=run.line.floor
        let height=V(d*6.534,floor-0.075,0)
        box(height,V(12.628,0.15,2.781),rgb(0x777f80),105)
        let ceiling=V(d*12.802,2.123,0)
        box(ceiling,V(0.077,2.101,2.77),rgb(0x7d9397),105)
        box(V(d*11.897,0.917,0),V(6.173,0.168,2.61),iron,7)
        let base=V(d*7.943,0.714,0)
        extrusion(base,east*3.401,up*0.271,south*1.335,0.129,iron,7,3)
        for x:Float in [2.459,13.715] {bogie(run,x*d,level)}
        for s:Float in [-1,1] {
            expressSide(run,d,s,level)
            let flank=south*s*1.322
            if level>0 {
                for k in 0...4 {
                    let intake=base+flank+east*(Float(k-2)*1.343)
                    box(intake,V(1.274,0.395,0.056),oxide,7)
                    if k%2==1 {
                        for j in 0..<5 {
                            let blade=intake+V(0,Float(j-2)*0.06,0.041*s)
                            box(blade,V(1.09,0.031,0.044),iron,7)
                        }
                    }
                }
            }
        }
        let noseLevel=railDetail(run.world(V(d*15.813,2.07,0)),4.117)
        nose(d,noseLevel)
        expressRoof(d,level)
        let end=V(d*0.246,2.226,0)
        extrusion(end,east*0.027,up*1.298,south*1.407,0.232,navy,105,4)
        if d>0 {
            extrusion(V(0,2.227,0),east*0.218,up*1.239,south*1.196,0.169,rubber,7,3)
            if level>0 {
                for j in -3...3 {
                    let crease=V(Float(j)*0.058,2.227,0)
                    extrusion(crease,east*0.013,up*1.265,south*1.245,0.17,oxide,7,2)
                }
            }
        }
    }

    private func pantograph(_ run:Railway.Run) {
        let wire=Railway.collector(run)
        let collector=V(wire.x,wire.y-0.114,0)
        let mount=V(collector.x,3.965,0)
        let height=(collector.y-mount.y)*0.5
        let reach=sqrt(0.932*0.932-height*height)
        box(mount-up*0.024,V(1.994,0.066,1.212),iron,7)
        for d:Float in [-1,1] {
            let tip=collector+east*(d*0.121)
            let strip=tip+up*0.097
            box(strip,V(0.062,0.034,1.323),rubber,7)
            box(tip+up*0.065,V(0.073,0.033,1.403),steel,112)
            for side:Float in [-1,1] {
                let horn=tip+V(0,0.057,0.692*side)
                let end=horn+V(0,-0.043,side*0.104)
                rod(horn,end,0.027,0.024,steel,112,7)
                rod(end,end+V(0,-0.113,side*0.101),0.024,0.019,steel,112,7)
                let foot=mount+V(d*0.698,-0.203,side*0.479)
                rod(foot,foot+up*0.177,0.061,0.058,steel,7,8)
                for j in 0...2 {
                    let line=foot+up*(Float(j)*0.056+0.018)
                    rod(line,line+up*0.032,0.094,0.067,porcelain,7,8)
                }
                let bearing=mount+south*(side*0.222)
                let join=bearing+V(d*reach,height,0)
                let pivot=collector+south*(side*0.26)
                rod(bearing,join,0.034,0.032,iron,7,8)
                rod(join,pivot,0.027,0.026,iron,7,8)
                rod(join-south*0.054,join+south*0.054,0.074,0.074,steel,7,8)
                rod(pivot,tip+V(0,0.043,side*0.436),0.018,0.02,oxide,7,7)
            }
            rod(mount+V(d*reach,height,-0.234),mount+V(d*reach,height,0.234),0.028,0.029,iron,7,8)
        }
        rod(collector-south*0.487,collector+south*0.487,0.031,0.031,oxide,7,8)
    }
}
