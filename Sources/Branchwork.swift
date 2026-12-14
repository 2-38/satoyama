import Foundation
import simd

// Local z runs along the chord, x is the crook. Each endpoint is shared
// exactly by its junction, even when parent and child use different levels.
// All levels sample the bend at the halfway point as well.
extension Mesh {
    func twigMesh(_ level:Int) {
        let sides=[3,5,9,19][level],steps=[2,4,10,22][level]
        let stride=UInt32(sides+1)
        let first=start
        for i in 0...steps {
            let t=Float(i)/Float(steps)
            for j in 0...sides {
                let s=Float(j)/Float(sides)
                let a=tau*s
                let flutes=0.031*sin(4*a+2.1*t)+0.024*cos(5*a-2.9*t)
                let spur=0.092*pow(max(0,cos(a-1.1)),4)*exp(-pow((t-0.44)*13,2))
                let r=1+0.31*pow(1-t,8)+flutes+spur
                let c=V(cos(a),sin(a),0)
                var q=c*r
                q.z=t
                let n=normalize(c+V(-c.y,c.x,0)*(0.16*sin(4*a+t)))
                let k=start
                add(q,n,V(repeating:0.87+0.21*t),139,s,t)
                if i>0 && j>0 {face(k-stride-1,k-stride,k,k-1)}
            }
        }
        // A short tapered crown at either end fills the outside of a
        // fork when two axes meet at an acute angle.
        if level>0 {
            for end in 0...1 {
                let cap=start,base=first+UInt32(end*steps)*stride
                let t=Float(end)
                add(V(0,0,end==0 ? -0.61:1.57),south*(end==0 ? -1:1),
                    V(repeating:0.87+0.21*t),139,0.5,t)
                for j in 0..<UInt32(sides) {
                    let k=base+j
                    if end==0 {i += [cap,k+1,k]} else {i += [cap,k,k+1]}
                }
            }
        }
    }

    // Curvature, taper and the two flex values travel with the instance.
    // A wind gust uses exactly the same phase at adjoining ends.
    private func twig(_ from:V,_ to:V,_ r:Float,_ s:Float,_ tone:V,
                      _ root:Float,_ tip:Float,_ bend:Float,_ axis:V) {
        let chord=to-from
        let len=length(chord)
        guard len>0.0001 else {return}
        let d=chord/len
        let p=axis-d*dot(d,axis)
        let n=length_squared(p)<0.000001 ? normalize(cross(d,abs(d.y)<0.85 ? up:east)):normalize(p)
        let thick=min(r,len*0.28)
        let reach=1.53*thick+abs(bend)+max(root,tip)*2.3
        fit(.limb,from,n*thick,cross(d,n)*thick,chord,tone,
            size:min(len,thick*31),bounds:len+reach,phase:bend,wind:tip*0.407,
            offset:root*0.407,info:max(0.17,min(1.07,s/r)))
    }

    private func endLeaves(_ origin:V,_ vector:V,_ tone:V,_ width:Float,_ lean:Float,
                           _ root:Float,_ tip:Float) {
        let stem=normalize(vector)
        let x=normalize(cross(abs(stem.y)<0.985 ? up:east,stem))
        let n=cross(stem,x)
        let side=x*cos(lean)+n*sin(lean)
        let length=simd_length(vector)
        fit(.spray,origin,side*width,cross(stem,side)*length,vector,tone,size:length,
            bounds:1.34*length+2.3*(root+tip),wind:tip*0.407,offset:root*0.407)
    }

    // Each lateral forks from a different internode on the parent. Shorter
    // shoots on the underside give way to longer fans around the rim.
    func leafFan(_ p:V,_ size:V,_ color:V,_ clusters:Int,_ rng:inout RNG,
                 _ lead:V?,_ deep:Float?) {
        var tree=rng
        for _ in 0..<(6*clusters) {_=rng.r()}
        let length=size.x
        let height=size.y
        let shrub=lead==nil
        let twist=tree.r(0,tau)
        let axis=lead ?? normalize(up+dir(twist)*0.21)
        let angle=lead.map{atan2($0.x,$0.z)} ?? twist
        let wood=shrub ? rgb(0x89664a):rgb(0x735443)
        var location=shrub ? p-up*(deep ?? (height*1.1)):p
        var nextWind:Float=shrub ? 0:0.012
        let count=max(2,min(6,(clusters+4)/5))
        let radius=length*(shrub ? 0.056:0.014)
        var remaining=clusters
        let sign:Float=tree.r()<0.5 ? 1:-1
        for j in 0..<count {
            let t=Float(j+1)/Float(count)
            let side=Float(j)*sign*2.398+angle+tree.r(-0.467,0.467)
            let spread=shrub ? side:angle+sin(side-angle+0.63)*1.64
            let d=dir(spread)
            let principal=shrub ? up*((t*1.34-0.73)*height):axis*(length*t*0.62)
            let turn=shrub ? dir(side)*0.081:d*0.113
            let q=p+principal+turn*length
            let flex:Float=shrub ? 0.017*t*t:0.012+0.012*t
            let r=radius*(1.16-0.76*t)
            let m=length*(shrub ? 0.128:0.092)
            twig(location,q,r+radius/Float(count),r,wood,nextWind,flex,m*tree.r(0.08,0.25),d)
            location=q;nextWind=flex
            let group=remaining/(count-j)
            remaining-=group
            let lateral=d*tree.r(0.56,0.89)+up*tree.r(0.18,0.67)
            let shoot=normalize(lateral+(shrub ? up*0.21:axis*0.19))
            let reach=tree.r(0.49,0.87)*length
            var branch=q
            var current=flex
            for k in 0..<group {
                let f=Float(k+1)/Float(group)
                let s:Float=k & 1==0 ? 1:-1
                let x=cross(up,d)*s
                let arc=height*tree.r(0.088,0.216)
                let knuckle=q+shoot*(reach*f)+up*(arc*(f*f-f))+x*length*0.023
                let deflection=flex+0.011*f
                let taper=length*(shrub ? 0.021:0.0097)
                let breadth=taper*(1.04-0.741*f)
                twig(branch,knuckle,breadth+taper/Float(group),breadth,wood,current,deflection,length*0.009,-up)
                branch=knuckle;current=deflection
                let final=k==group-1
                let sunward=tree.r(-0.27,0.31)
                let bearing=normalize(shoot*(final ? 1:0.54)+x*(final ? 0.19:0.81)+up*sunward)
                let reach=length*tree.r(0.424,0.722)
                let tone=color*tree.r(0.75,1.16)*(0.817+0.153*t+0.116*f)
                let tilt=tree.r(-0.61,0.61)
                endLeaves(knuckle,bearing*reach,tone,reach*tree.r(0.76,1.04),tilt,current,
                          min(0.033,reach*0.071))
            }
        }
    }

    func mainLimb(_ start:V,_ middle:V,_ scale:Float,_ d:V) {
        let tone=V(0.919,0.836,0.788)
        let outward=cross(up,d)
        twig(start,middle,0.088*scale,0.055*scale,tone,0,0,0.048*scale,outward)
    }
    func crownFork(_ middle:V,_ end:V,_ d:V,_ scale:Float,_ col:V,_ rng:inout RNG) {
        var branch=middle
        let timber=V(0.887,0.851,0.768)
        var top:Float=0.055*scale
        for j in 0..<4 {
            let growth=dir(rng.r(0,tau))*0.8+up*rng.r(0,0.85)
            let split=(Float(j)+rng.r(0.45,0.97))*0.25
            let off=cross(up,d)*sin(split*Float.pi)*(scale*0.095)
            let p=middle+(end-middle)*split+off
            let diameter=(0.055-0.037*split)*scale
            twig(branch,p,top,diameter,timber,0,0,0.009*scale,up)
            top=diameter*0.896;branch=p
            let fan=normalize(growth+d*(0.109+0.42*split))
            let tip=p+fan*((0.63+0.19*split)*scale)
            let elbow=p+fan*(0.397*scale)-up*0.07*scale
            twig(p,elbow,0.023*scale,0.014*scale,timber,0,0.004,0.027*scale,cross(up,fan))
            twig(elbow,tip,0.014*scale,0.011*scale,timber,0.004,0.012,0.012*scale,d)
            leafFan(tip,V(0.98,0.62,0.98)*scale,col,27,&rng,fan,nil)
        }
    }
}
