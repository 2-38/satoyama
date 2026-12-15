import Foundation
import simd

// The two layovers are already in the simulation. Use the interval
// after the previous passengers disembark to turn in clear water.
// This pose neither consumes supplies nor changes the saved phase.
struct Passage {
    static let quay=Camera(center:V(-11.04,1.658,-48.73),yaw:0.583,pitch:0.219,radius:9.53)
    static func camera(_ w:World,_ fraction:Float)->Camera {
        let leg=Passage(w,w.seconds+(fraction-1)*0.1)
        let sail=w.era<3
        return Camera(center:leg.center+up*(sail ? 1.58:1.12),yaw:-0.52,pitch:0.167,radius:sail ? 5.96:5.17)
    }
    let center:V
    let yaw,speed:Float
    let cant:simd_float3x3
    init(_ world:World,_ t:Float) {
        let sub=min(1,max(-1,(t-world.seconds)*10))
        var phase=Float(world.ferry.phase)
        if let calendar=world.season {
            let part=Float(calendar.elapsed % Season.pulse)+sub*Float(calendar.span)
            phase+=part/Float(Season.pulse)
        } else {
            phase+=sub
        }
        let home=phase>=400
        let leg=sat((phase-(home ? 400:55))/275)
        let f=home ? 1-smooth(0,1,leg):smooth(0,1,leg)
        let swing=smooth(342,378,phase)+smooth(690,745,phase)
        let angle=Float.pi*swing
        let slope=(3.60/16)*6*f*(1-f)
        yaw = -Float.pi/2-angle-atan(slope)
        speed=4*leg*(1-leg)
        // Follow the longest two waves sampled by the sea shader.
        let x=5-16*f
        let z = -40.28-3.60*smooth(0,1,f)+1.65*sin(angle)
        let a=0.59*x+1.91*z-4.04*t
        let b = -1.16*x+0.86*z-3.46*t+0.9
        let k=world.rain ? Float(1.31):1
        let y=world.tide+k*(0.014*sin(a)+0.012*sin(b))-min(0.021,world.ferry.cargo*0.0028)
        center=V(x,y,z)
        let dx=k*(0.012*cos(a)-0.015*cos(b))
        let dz=k*(0.020*cos(a)+0.011*cos(b))
        cant=simd_float3x3(simd_quatf(from:up,to:normalize(V(-dx,1,-dz))))
    }
}

extension Mesh {
    func ferryBoat(_ w:World,_ t:Float) {
        let leg=Passage(w,t)
        let modern=w.era>=3
        let first=v.count,model=parts.count,hair=pelts.count,face=patches.count
        // Apply the same rigid heel, pitch and heave to the deck, every
        // fitting and each part of both riders, including the hair guides.
        pose(leg.center,leg.yaw)
        fit(modern ? .motorLaunch:.wabune,.zero,east,up,south,V(repeating:1),size:4.38,bounds:3.89)
        let amount=min(7,max(0,Int(w.ferry.cargo)))
        for j in 0..<amount {
            let x=Float(j%2)*0.283-0.1415, z=1.063+0.298*Float((j/2)%2)
            let color=V(repeating:1.03+0.16*sin(4.17*Float(j)))
            fit(.freight,V(x,0.475+0.258*Float(j/4),z),east,up,south,color,size:0.289,bounds:0.26,phase:Float(j))
        }
        for j in 0..<min(2,w.ferry.passengers) {
            let s:Float=j==0 ? -1:1
            let seat=V(0.295*s,0.241,-1.42)
            let p=leg.center+cross(up,dir(leg.yaw))*seat.x+up*seat.y+dir(leg.yaw)*seat.z
            var close=true
            if let view=plumageView {
                let offset=p+up*0.71-view.eye
                let depth=dot(offset,view.direction)
                close=view.sees(offset,depth,1.27) && depth < view.scale*0.0047
            }
            pose(p,leg.yaw+0.039*s)
            let rider=Person(species:0,p:.zero,goal:.zero)
            human(rider,6+j,modern,t,close,seated:true)
        }
        pose()
        let tilt=leg.cant
        func position(_ p:V)->V {leg.center+tilt*(p-leg.center)}
        func rotated(_ d:F)->F {F(tilt*d.xyz,d.w)}
        for j in model..<parts.count {
            let part=parts[j]
            var m=part.transform
            m.anchor=F(position(m.anchor.xyz),m.anchor.w)
            m.x=rotated(m.x);m.y=rotated(m.y);m.z=rotated(m.z)
            parts[j]=Fitting(shape:part.shape,transform:m,size:part.size,radius:part.radius)
        }
        for j in first..<v.count {
            v[j].p=F(position(v[j].p.xyz),v[j].p.w)
            v[j].n=rotated(v[j].n)
            if v[j].n.w==30 {v[j].c=rotated(v[j].c)}
        }
        for j in hair..<pelts.count {
            let p=pelts[j]
            pelts[j]=Pelt(start:p.start,faces:p.faces,root:F(position(p.root.xyz),p.root.w),
                          direction:rotated(p.direction),kind:p.kind)
        }
        for j in face..<patches.count {
            let patch=patches[j]
            patches[j]=Relief(range:patch.range,center:position(patch.center),width:patch.width,
                              guideStart:patch.guideStart,guideCount:patch.guideCount,roots:patch.roots,
                              kind:patch.kind,scale:patch.scale,whiskers:patch.whiskers,cilia:patch.cilia,colour:patch.colour)
        }
    }
}
