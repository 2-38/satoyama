import Foundation
import simd

enum RoadBed {
    static let plane:Float=0.597
    static let shoulders:Float=1.36
    static let drains:Set<Int>=[9,16,26]
    static func prunes(_ item:Fitting,_ plan:Paving.Plan?)->Bool {
        if !Parts.verge(item.shape) {return false}
        let p=P(item.transform.anchor.x,item.transform.anchor.z)
        let radius=item.shape == .sward || item.shape == .oat ? item.size*0.61:item.size*0.46
        if let plan {return plan.removesPlant(p,radius)}
        let bound=P(repeating:radius+0.046)
        if Paving.slabs.contains(where:{!$0.stripe && $0.overlaps(p,bound)}) {return true}
        if abs(abs(p.y-Walkway.row(p))-Walkway.lampOffset)<radius+0.23 {
            return Paving.lampPositions.contains{abs(abs(p.x)-$0)<radius+0.23}
        }
        return false
    }

    static func mirror(_ lens:ViewCone,_ plan:Paving.Plan?)->F {
        let h=lens.eye.y-plane
        guard h>0.009 && h<15 else {return .zero}
        // Limit each lens test to a five metre run. Large bounding
        // spheres turned on another render pass in unrelated portraits.
        var nearest:Float=19
        for slab in plan?.parts ?? Paving.slabs where !slab.stripe && slab.size.z==3.16 {
            var x=slab.center.x-0.5*slab.size.x
            let end=x+slab.size.x
            while x<end {
                let stop=min(end,x+4.7)
                let d=V((x+stop)*0.5,plane,slab.center.z)-lens.eye
                let r=length(P((stop-x)*0.5,1.58))
                if lens.sees(d,dot(d,lens.direction),r) {
                    nearest=min(nearest,length(d)-r)
                }
                x=stop
            }
        }
        return F(0,plane,0,smooth(18,6,nearest)*smooth(0.009,0.085,h)*smooth(15,7,h))
    }
}
extension Mesh {
    func pave(_ part:Paving.Slab) {
        if part.stripe {
            box(part.center,part.size,rgb(0xefe8cf),162)
            return
        }
        let lane=part.size.z==3.16
        let level=part.center.y+part.size.y*0.5
        // Recess the foundation under the individual inspection covers.
        // Intersecting paths stop 8.5 mm below the highway surface.
        let recess:Float=0.027
        box(part.center-up*(recess*0.5),part.size-up*recess,rgb(0x3f4142),163)
        let axis=lane ? east:south
        let crosswise=lane ? south:-east
        let width=lane ? RoadBed.shoulders*2:part.size.x
        let origin=V(part.center.x,level,part.center.z)
        let length=lane ? part.size.x:part.size.z
        let start=lane ? min(abs(origin.x)-length*0.5,30):0
        let heading:Float=lane && origin.x<0 ? -1:1
        let white=V(repeating:1)
        let begin=origin-axis*(length*0.5*heading)
        let first=Int(floor(start+0.0001)),last=Int(ceil(start+length-0.0001))
        for cell in first..<last {
            let a=max(start,Float(cell)),b=min(start+length,Float(cell+1))
            let run=b-a
            guard run>0.01 else {continue}
            let c=begin+axis*(((a+b)*0.5-start)*heading)
            fit(.tarmac,c,axis*run,up,crosswise*width,white,size:0.83,bounds:1.53)
            if !lane {continue}
            for side:Float in [-1,1] {
                let site=c+south*(side*1.47)
                let vent=RoadBed.drains.contains(cell)
                fit(vent ? .grate:.channel,site,east*run,up,south,white,
                    size:0.316,bounds:0.53)
            }
            if cell==18 {
                fit(.accessCover,c,east,up,south,white,size:0.55,bounds:0.327)
            }
        }
    }

    func tarmac(_ level:Int) {
        let a=[1,6,27,105][level],b=[1,16,72,288][level]
        let grey=V(repeating:1)
        let gap=UInt32(a+1)
        for j in 0...b {
            for i in 0...a {
                let x=Float(i)/Float(a)-0.5, z=Float(j)/Float(b)-0.5
                let k=start
                add(V(x,0,z),up,grey,161)
                if i>0 && j>0 {face(k-gap-1,k-1,k,k-gap)}
            }
        }
        for s:Float in [-1,1] {
            for p in [east,south] {
                let c=p*(s*0.5),side=cross(p,up)*(s*0.5)
                quad(c-side,c-side-up*0.027,c+side-up*0.027,c+side,rgb(0x333638),163,p*s)
            }
        }
    }

    // A shallow concrete channel with removable covers and iron gratings.
    // All four levels have exactly the same outside facets at the joins.
    func channel(_ level:Int,_ vent:Bool) {
        let press=PanelShop(self,level)
        let concrete=rgb(0x93918a),cast=rgb(0x504f4b)
        for s:Float in [-1,1] {
            box(V(0,-0.013,s*0.098),V(1,0.028,0.024),concrete,163)
        }
        if level==0 {
            box(V(0,-0.014,0),V(1,0.024,0.172),vent ? cast:concrete,vent ? 164:163)
            return
        }
        let corners=press.steps(1,1,2,5)
        for s:Float in [-1,1] {
            for i in 0...1 {
                let c=V(s*(0.499-Float(i)*0.5),-0.011,0)
                box(c,V(0.002,0.015,0.171),rgb(0x47433d),163)
            }
            let x=s*0.25
            if !vent {
                let y:Float=s>0 ? -0.012:-0.0115
                press.stamp(V(x,y,0),east,south,V(0.497,0.171,0.021),0.009,concrete,163,lip:0.003,corners)
                if level>1 {
                    for edge:Float in [-1,1] {
                        let p=V(x+edge*0.193,y+0.0103,0)
                        press.stamp(p,south,-east,V(0.071,0.015,0.0011),0.007,rgb(0x453f39),163,lip:0.0006)
                        press.stamp(p+up*0.00025,south,-east,V(0.065,0.011,0.001),0.005,rgb(0x262421),163)
                    }
                }
                continue
            }
            box(V(x,-0.024,0),V(0.5,0.006,0.171),rgb(0x1c2323),164)
            for sign:Float in [-1,1] {
                press.stamp(V(x,-0.011,sign*0.079),east,south,V(0.497,0.01,0.022),0.002,cast,164,lip:0.001,corners)
                box(V(x+sign*0.244,-0.011,0),V(0.009,0.022,0.15),cast,164)
                box(V(x,-0.014,sign*0.033),V(0.49,0.013,0.005),cast,164)
            }
            for j in -9...9 {
                let p=V(x+Float(j)*0.0245,-0.011,0)
                let v=0.86+0.17*cos(Float(j)*1.385)
                press.stamp(p,east,south,V(0.0077,0.151,0.021),0.0013,cast*v,164,lip:0.00087,corners)
                if level>1 {
                    for k in -4...4 {
                        let o=p+V(0,0.0106,Float(k)*0.016)
                        press.stamp(o,east,south,V(0.007,0.0033,0.0017),0.0008,cast*1.09,164,lip:0.00038,1)
                    }
                }
            }
        }
    }
    /// Cast rosette with an inset river and ridges, hand-drawn in metres.
    func manhole(_ level:Int) {
        let press=PanelShop(self,level)
        let n=press.steps(18,36,72,128)
        let iron=rgb(0x494944),worn=rgb(0x666661)
        let rim=[P(-0.008,0.321),P(0.0009,0.321),P(0.0014,0.316),P(0.0014,0.307),
                 P(0.0004,0.302),P(0.0004,0.298),P(0.0017,0.296),P(0.0017,0.0001)]
        press.spun(.zero,up,rim,iron,164,n)
        if level<1 {return}
        for r:Float in [0.102,0.112,0.253,0.269,0.287] {
            press.spun(.zero,up,[P(0.001,r+0.004),P(0.004,r+0.002),P(0.004,r-0.002),P(0.001,r-0.003)],worn,164,n)
        }
        let spacing=press.steps(0,12,18,24)
        for i in 0..<spacing {
            let a=dir(Float(i)*tau/Float(spacing))
            let q=cross(up,a)
            for sign:Float in [-1,1] {
                let right=normalize(q+sign*a*0.593),r=cross(right,up)
                let unseat=i%(spacing/2)==0
                let c=a*(unseat ? 0.221:0.185)+q*sign*0.015+up*0.00249
                let len:Float=unseat ? 0.045:0.099
                press.stamp(c,right,r,V(0.008,len,0.0032),0.0034,worn,164,lip:0.00072)
            }
            if i%(spacing/2)==0 {
                press.stamp(a*0.15+up*0.002,q,a,V(0.038,0.061,0.002),0.009,iron*0.53,164)
            }
        }
        if level>1 {
            let mountain=[V(-0.078,0.002,-0.012),V(-0.041,0.002,-0.053),V(-0.027,0.002,-0.042),
                          V(-0.005,0.002,-0.079),V(0.021,0.002,-0.047),V(0.038,0.002,-0.063),V(0.076,0.002,-0.015)]
            press.cord(mountain,0.00447,worn,164,9)
            for j in 0...2 {
                var line=[V]()
                for k in -16...16 {
                    let w=Float(j)*0.021
                    let x=(0.079-w*0.431)*Float(k)/16
                    line.append(V(x,0.0027,w+0.016+0.009*sin(56*x+Float(j)*0.97)))
                }
                press.cord(line,0.0037,worn,164,8)
            }
        }
    }
}
