import Foundation
import simd

let bark=rgb(0x634331), stone=rgb(0x999388), timber=rgb(0x77452b)
extension Mesh {
    func terrain(_ coastal:Bool=false){
        let surface=coastal ? beach:ground
        groundGrid=SoilGrid(vertex:v.count,index:i.count,coast:coastal)
        let radius=SoilGrid.radius
        func axis(_ j:Int)->Float {
            Float(j)*SoilGrid.pitch
        }
        for j in -radius...radius {
            for l in -radius...radius {
                let p=P(axis(l),axis(j)), d:Float=0.12
                let dx=surface(p+P(d,0))-surface(p-P(d,0)), dz=surface(p+P(0,d))-surface(p-P(0,d))
                let near=abs(p.y+0.07*sin(p.x*2.8))<1.21+0.12*cos(p.x*1.41) && abs(p.x)<12
                let n=normalize(V(-dx,d*2,-dz))
                let shade=0.88+0.12*sin(p.x*1.8+p.y)*cos(p.y)
                let k=start, w=UInt32(radius*2+1)
                // Keep one continuous surface through the dune line. Material
                // 1 blends turf into sand in metres, independent of grid rows.
                add(V(p.x,surface(p),p.y),n,V(near ? 1:0,shade,max(smooth(1.7,2.65,bank(p)),smooth(31,32,abs(p.y)))),1)
                if j > -radius && l > -radius { face(k-w-1,k-w,k,k-1) }
            }
        }
    }
    func blade(_ root:V,_ tip:V,_ width:V,_ col:V,_ sway:Float) {
        let n=normalize(up*0.8+normalize(width)*0.32)
        let k=start
        add(root-width,n,col*0.55,4)
        add(root+width,n,col*0.55,4)
        add(tip,n,col,4,sway)
        i += [k,k+1,k+2]
    }
    func foliage(_ p:V,_ size:V,_ color:V,_ clusters:Int,_ rng:inout RNG,depth:Float?=nil) {
        if instanced {leafFan(p,size,color,clusters,&rng,nil,depth);return}
        for _ in 0..<clusters {
            let d=dir(rng.r(0,tau)), y=rng.r(-0.85,0.95)
            let o=p+(d*sqrt(1-y*y)+up*y)*size*rng.r(0.32,1)
            let a=dir(rng.r(0,tau)), n=normalize(d+up*(1.1+y))
            let c=color*rng.r(0.76,1.19)*(0.88+y*0.21)
            let r=size.x*rng.r(0.36,0.73)
            let axis=normalize(o-p+up*0.17)
            let tip=o+axis*r*0.57, stem=o-axis*r*0.5
            let width=normalize(cross(axis,a+up*0.6))*r*0.47
            let k=start
            add(stem-width,n,c,14,0.023,1)
            add(stem+width,n,c,14.4,0.023,1)
            add(tip+width,n,c,14.4,0.064,0)
            add(tip-width,n,c,14,0.064,0)
            face(k,k+1,k+2,k+3)
            if length(stem-p)>0.18 { rod(p,stem,0.005,0.002,bark,23,3) }
        }
    }
    func maple(_ p:V,_ scale:Float,_ col:V,_ rng:inout RNG){
        let fork=p+V(0.22,1.32,0.12)*scale
        if instanced {baseOfTree(p,fork,0.24*scale,false)}
        else {
            rod(p-up*0.3,fork,0.26*scale,0.135*scale,bark,23)
            rod(fork,fork+up*2.45*scale,0.146*scale,0.053*scale,bark,23)
        }
        for j in 0..<11 {
            let d=dir(Float(j)*2.4), reach=scale*rng.r(1.2,2.25)
            let start=fork+up*scale*Float(j)*0.215
            let mid=start+(up*rng.r(0.52,0.92)+d*0.62)*scale
            let end=fork+d*reach+up*scale*(1.25+Float(j)*0.22)
            if instanced {
                mainLimb(start,mid,scale,d)
                crownFork(mid,end,d,scale,col,&rng)
                continue
            }
            rod(start,mid,scale*0.088,scale*0.056,bark,23)
            rod(mid,end,scale*0.056,scale*0.021,bark,23)
            for _ in 0..<4 {
                let tip=end+(dir(rng.r(0,tau))*0.8+up*rng.r(0,0.85))*scale
                rod(end+(mid-end)*rng.r(0,0.5),tip,0.023*scale,0.006*scale,bark,23,5)
                foliage(tip,V(0.98,0.62,0.98)*scale,col,27,&rng)
            }
        }
    }
    func cedar(_ p:V,_ h:Float,_ rng:inout RNG,_ far:Bool){
        // Keep the original random stream (tint + three draws per shoot)
        // so the vegetation, stones and paths after this tree stay put.
        var tree=rng
        let col=rgb(0x3f633b)*rng.r(0.62,1.28)

        let startHeight=tree.r(0.16,0.36)
        let width=tree.r(0.84,1.18)
        let twist=tree.r(-0.62,0.62),orientation=tree.r(0,tau)
        let bend=dir(orientation)*tree.r(0.006,0.046)*h
        let crown=tree.r(0.62,1.01)
        let count=far ? 61:102
        let top=p+up*h+bend
        let fork=p+(top-p)*0.62
        if instanced {baseOfTree(p,fork,h*0.018,true)}
        else {
            rod(p-up*min(1,h*0.14),fork,h*0.018,h*0.005,bark,23,6)
            rod(fork,top,h*0.005,h*0.00055,bark,23,5)
        }
        func shoot(_ branch:Sugi,_ root:V,_ d:V,_ pitch:Float,_ roll:Float,_ r:Float,_ color:V,_ anchor:Float=0){
            let z=d*cos(pitch)+up*sin(pitch)
            let x=normalize(cross(up,z))*cos(roll)+cross(z,cross(up,d))*sin(roll)
            let y=cross(z,x)
            if instanced {
                let curve=branch.vertices[4][2]<1
                fit(curve ? .bough:.sugi,root,x*(1.23*r),y*r,z*r,color,
                    size:r,bounds:r*1.16+0.14,wind:min(r*0.053,0.067),offset:anchor,info:curve ? 22:21)
                return
            }
            let base=start
            for a in branch.vertices {
                let point=root+r*(x*(a[0]*1.23)+y*a[1]+z*a[2])
                let n=normalize(x*(a[3]/1.23)+y*a[4]+z*a[5])
                add(point,n,color*(0.73+a[2]*0.37),18+a[6]*0.4,anchor+min(r*0.053,0.067)*a[8],a[7])
            }
            for index in branch.indices {i.append(base+index)}
            // A tapered woody rib remains visible when the foliage is edge on.
            if !far {
                let span=min(0.014,r*0.024)
                for axis in [x,y] {
                    let k=start
                    let b=branch.vertices[4]
                    let reach:Float=b[2]==1 ? 0.48:1
                    let tip=root+(z*b[2]+y*b[1])*r*reach
                    let wind=anchor+min(r*0.053,0.067)*b[8]*reach
                    let n=cross(z,axis)
                    add(root-axis*span,n,bark,23,anchor)
                    add(root+axis*span,n,bark,23,anchor)
                    add(tip+axis*span*0.36,n,bark,23,wind)
                    add(tip-axis*span*0.36,n,bark,23,wind)
                    face(k,k+1,k+2,k+3)
                }
            }
        }
        for j in 0..<count {
            let t=(Float(j)+tree.r(0,0.88))/Float(count)
            let level=startHeight+(1-startHeight)*t
            let r=h*width*pow(1-t,crown)*rng.r(0.167,0.307)+h*0.018
            let branch=far || t>0.65 || j%4 != 0 ? Sugi.distant:Sugi.near
            let pitch=rng.r(-0.55,0.19)+0.29*t*t
            let d=dir(orientation+Float(j)*2.4+tree.r(-0.31,0.31))
            let root=p+(top-p)*level
            let roll=tree.r(-0.41,0.41)+twist*(1-t)
            let color=col*rng.r(0.81,1.16)*(0.77+0.36*t)
            shoot(branch,root,d,pitch,roll,r,color)
            if !far && t>0.46 && tree.r()<0.49 {
                let z=d*cos(pitch)+up*sin(pitch)
                let axis=cross(up,d)
                let y=cross(z,axis*cos(roll)+cross(z,axis)*sin(roll))
                let mid=branch.vertices[4]
                let u=tree.r(0.13,0.33)/mid[2]
                let offshoot=root+(z*mid[2]+y*mid[1])*r*u
                let side=normalize(d+cross(up,d)*tree.r(-1.4,1.4))
                shoot(Sugi.distant,offshoot,side,tree.r(0.34,1.17),-roll,r*tree.r(0.43,0.74),color*1.12,min(r*0.053,0.067)*mid[8]*u)
            }
        }
        if !far {
            for j in 0..<12 {
                let t=Float(j)/12
                let root=p+(top-p)*(0.84+0.15*t)
                shoot(Sugi.distant,root,dir(Float(j)*2.4+orientation),tree.r(0.43,1.36),tree.r(-0.6,0.6),h*(0.09-0.07*t)*tree.r(0.74,1.13),col*1.18)
            }
        }
    }
    func grasses(_ p:P,_ h:Float,_ rng:inout RNG,lift:Float=0){
        let base=pos(p)+up*lift-up*0.025, color=rgb(0x9eaf46)*rng.r(0.7,1.15)
        if instanced {
            let angle=rng.r(0,tau),ripe=rng.r()<0.14
            // Preserve all subsequent tree, stone and flower placements.
            for _ in 2..<(7*5) {_=rng.r()}
            tussock(base,h,color,angle,ripe && h>0.17)
            return
        }
        for _ in 0..<7 {
            let d=dir(rng.r(0,tau)), o=base+d*rng.r(0,0.08)
            blade(o,o+(up*rng.r(0.4,1)+d*rng.r(0.05,0.55))*h,cross(up,d)*rng.r(0.009,0.022),color,0.05*h)
        }
    }
    static let riverMaples=[(P(-3.3,-4.5),0x829d42),(P(3.4,9.4),0x798b36),(P(2.7,-12),0x72983e),(P(-2.9,14),0x9b5d2d),(P(-3,-20),0x669832),(P(3.19,18),0x93a533)]
    func nature(_ coastal:Bool=false,_ basin:Bool=false,unbuilt:Bool=false,recordCedar:((P)->Void)?=nil){
        var rng=RNG()
        diorama(coastal,basin,recordCedar:recordCedar)
        if coastal && instanced {
            BankDaisy.turf(self,BankDaisy.site,0.623)
            BankDaisy.turf(self,BankDaisy.clump,0.631)
            BankDaisy.turf(self,Ringless.bed,0.512,0.497)
            Ringless.mulch(self)
        }
        var stones=RNG(seed:881)
        shore(&stones,unbuilt:unbuilt)
        swales()
        for _ in 0..<1750 {
            let z=rng.r(-32,32), s:Float=rng.r()<0.5 ? -1:1
            let p=P(stream(z)+s*rng.r(1.34,2.59),z)
            if coastal && z < -29 {continue}
            if abs(z)<1.45 { continue }
            let r=rng.r(0.06,0.36)
            let safe=P(min(3.22,max(-3.22,p.x)),z)
            let size=V(r*1.26,r*rng.r(0.54,1.23),r)
            var seat=pos(safe)-up*(0.24*size.y)
            if instanced && !unbuilt {
                // Bed the foundation in the bank. Leave the same boulders
                // in their original positions before the bridge is built.
                let gap=distance(abs(safe),Shimizu.bank)
                if gap<0.266+1.24*size.x {
                    seat.y=min(seat.y,0.701-1.24*size.y)
                }
            }
            rock(streamSeat(seat,size),size,stone*rng.r(0.62,1.19),0.98,3)
        }
        for _ in 0..<4600 {
            let z=rng.r(-30,30), s:Float=rng.r()<0.5 ? -1:1
            let p=P(stream(z)+s*rng.r(1.95,3.35),z)
            if abs(z)<1.6 || abs(p.x)>3.72 { continue }
            let h=rng.r(0.15,0.64)
            let gap=distance(abs(p),Shimizu.bank)
            let clip=instanced && !unbuilt
            let cut=clip ? min(h,max(0.026,(gap-0.303)*1.1)):h
            // Do not let tall blades emerge through the two granite
            // perches. Consume the same draws even on the short edge.
            let nearest=min(RiverTurtle.pond.clearance(p),RiverTurtle.slider.clearance(p))
            let bladeHeight=max(0.017,1.014*(nearest-0.209))
            // At the split log the long oat heads lean toward the centre.
            // Keep the grass short on the two edges without deleting it.
            let logGap=distance(p,SunLizard.logCenter)
            let clearing=distance(p,CoilBank.shelf)
            let edges=max(0.024,0.926*min(logGap-0.208,clearing-0.437))
            let flowerGap=coastal ? min(distance(p,Papilio.xuthus.patch),distance(p,BankFlower.site)):2
            let lawn=coastal ? min(distance(p,BankDaisy.site),distance(p,BankDaisy.clump),distance(p,Ringless.bed)+0.164):2
            let verge=min(max(0.044,(flowerGap-0.129)*1.148),max(0.019,lawn-0.387))
            grasses(p,min(cut,bladeHeight,edges,verge),&rng)
            if rng.r()<0.025 {
                let bed=clip ? min(1,max(0.035,(gap-0.326)*1.24)):1
                let span=min(bed,max(0.035,min(logGap-0.243,clearing-0.413,flowerGap-0.279,lawn-0.483)*1.293))
                foliage(pos(p)+up*(0.34*span),V(0.65,0.44,0.65)*span,rgb(0x648631),26,&rng)
            }
        }
        for (p,c) in Self.riverMaples {
            let scale = rng.r(0.82,1.26)
            maple(pos(p),scale,rgb(c),&rng)
            if let tree = SparrowFlight.maples.firstIndex(of: p) {
                let fork = pos(p)+V(0.22,1.32,0.12)*scale
                let start = SparrowFlight.roost(tree*4) - up*0.018
                let end = SparrowFlight.roost(tree*4+3) - up*0.018
                let middle = fork+(start-fork)*0.56 - up*0.082
                let tip = end + V(p.x<0 ? 0.107:-0.126,0.11,p.y<0 ? 0.23:-0.23)
                rod(fork,middle,0.075,0.042,bark,23,8)
                rod(middle,start,0.048,0.018,bark,23,8)
                rod(start,end,0.018,0.018,bark,23,8)
                rod(end,tip,0.018,0.005,bark,23,6)
                rod(tip,tip+V(0.045,0.108,0.065),0.006,0.001,bark,23,5)
                rod(middle,middle+V(0.05,0.21,-0.23),0.021,0.004,bark,23,6)
            }
        }
        placeRiverFernsAndMossStones(coastal:coastal,unbuilt:unbuilt)
        if unbuilt {return}
        if instanced {timberBridge(&rng);return}
        for j in 0..<43 {
            let x=Float(j-21)*0.156
            let y=floorY(P(x,0))
            box(V(x,y-0.066,0),V(0.149,0.13,2.56),timber*rng.r(0.78,1.28),2)
        }
        for s:Float in [-1,1] {
            for j in -3...3 {
                let x=Float(j)*1.03
                let y=floorY(P(x,0))
                box(V(x,y+0.27,s*1.2),V(0.105,1.18,0.105),bark,23)
                box(V(x,y+0.88,s*1.2),V(0.135,0.052,0.135),rgb(0x374035),7)
                if j<3 {
                    for a:Float in [0.34,0.74] {
                        rod(V(x,y+a,s*1.2),V(x+1.03,floorY(P(x+1.03,0))+a,s*1.2),0.052,0.052,timber,2)
                    }
                }
            }
            box(V(0,0.36,s*1.06),V(6.75,0.25,0.19),bark,23)
        }
    }
}
