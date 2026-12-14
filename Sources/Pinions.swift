import simd
import Foundation

private struct WingSurface {
    let lead,trail:[V]
    let inboard,outboard:V
    let thickness:Float
    init(_ pose:AvianWingPose,_ side:Float,_ depth:Float,_ sickle:Bool) {
        let z=pose.tip-pose.wrist
        let chord=pose.wrist-pose.wristTrail
        let plane=pose.outerNormal
        let outward=avianSafeNorm(cross(plane,chord))*side
        let elbow=pose.elbow+0.16*chord
        let knuckle=pose.wrist+0.07*chord
        let hand=pose.wrist+z*0.47+chord*0.177
        let tr=pose.wristTrail+z*0.431-chord*0.171-outward*length(z)*0.026
        if sickle {
            let ridge=avianMix(pose.elbow,avianMix(pose.shoulder,pose.wrist,0.46),0.87)+chord*0.22
            let wrist=pose.wrist+chord*0.36
            let scythe=pose.wrist+z*0.534+chord*0.653
            lead=[pose.shoulder,ridge,wrist,scythe,pose.tip]
            let primary=pose.wristTrail-chord*0.495
            // The inner webs meet the long outer vanes without the deep
            // V-shaped notch characteristic of an over-folded carpal joint.
            let fan=avianMix(primary,pose.tip,0.482)-chord*0.046
            trail=[pose.axilla+chord*0.251,pose.elbowTrail+chord*0.138,primary,fan,pose.tip]
        } else {
            lead=[pose.shoulder,elbow,knuckle,hand,pose.tip]
            trail=[pose.axilla,pose.elbowTrail,pose.wristTrail-chord*0.116,tr,pose.tip]
        }
        inboard=pose.innerNormal
        outboard=pose.outerNormal
        thickness=depth*(0.48+0.52*pose.open)
    }
    func sample(_ v:[V],_ u:Float)->V {
        let t=sat(u)*4
        let j=min(3,Int(t))
        let a=v[max(0,j-1)],b=v[j],c=v[j+1],d=v[min(4,j+2)]
        let x=t-Float(j),h=x*x
        return avianMix(b,c,h*(3-2*x))+((c-a)*(x-h)-(d-b)*h)*(0.5*(1-x))
    }
    func normal(_ s:Float)->V {
        avianSafeNorm(avianMix(inboard,outboard,smooth(0.31,0.71,s)))
    }
    func surface(_ s:Float,_ t:Float,_ lift:Float)->V {
        let depth=thickness*(1-0.82*smooth(0.16,0.74,s))*(1-smooth(0.61,1,s))
        let bend=4*t*(1-t)*(1.2-0.51*t)
        return avianMix(sample(lead,s),sample(trail,s),t)+normal(s)*(depth*bend*lift)
    }
}

extension Mesh {
    // Retain the shoulder/elbow/wrist/tip solve from the skeleton. The
    // proximal wing has thickness. The trailing edge and hand are overlapping
    // vanes, each attached to its own point along the moving joints.
    func remiges(_ wing:AvianWingPose,side:Float,upperColor:V,lowerColor:V,
                 trailingColor:V,primaryColor:V,tipSpotColor:V?=nil,
                 thickness:Float,primaryCount:Int,primarySpanStart:Float,
                 material:Float,detail:Bool,sickle:Bool=false) {
        let span=length(wing.tip-wing.shoulder)
        let level=birdLevel(span*1.33)
        if level==0 || !detail || wing.open<0.53 {
            drawAvianWing(wing,side:side,upperColor:upperColor,lowerColor:lowerColor,
                          trailingColor:trailingColor,primaryColor:primaryColor,tipSpotColor:tipSpotColor,
                          thickness:thickness,primaryCount:primaryCount,primarySpanStart:primarySpanStart,
                          material:material,detail:detail)
            return
        }
        let panel=WingSurface(wing,side,thickness,sickle)
        let count=level==2 ? 54:21,rows=level==2 ? 13:6
        let margin=UInt32(rows+1)
        let white=tipSpotColor ?? trailingColor
        for surface:Float in [1,-1] {
            for i in 0...count {
                let s=Float(i)/Float(count)
                let axis=panel.normal(s)
                let pigment=surface>0 ? upperColor:lowerColor
                let distal=smooth(primarySpanStart,0.94,s)
                for j in 0...rows {
                    let t=Float(j)/Float(rows)
                    let y=(sickle ? 0.943:0.826)*t
                    let push:Float=surface>0 ? 0.98:-0.24
                    let point=panel.surface(s,y,push)
                    let chord=panel.sample(panel.trail,s)-panel.sample(panel.lead,s)
                    let n=avianSafeNorm(axis*surface+avianSafeNorm(chord)*(0.42*(t-0.44)))
                    let color=avianMix(pigment,primaryColor,distal*(surface>0 ? 0.89:0.59))
                    let k=start
                    add(point,n,color,36,s,y)
                    if i>0 && j>0 {face(k-margin-1,k-1,k,k-margin)}
                }
            }
        }
        for row in 0..<(level==2 ? 3:2) {
            let n=row==0 ? (sickle ? 25:20):21
            for j in 0..<n {
                let f=Float(j)/Float(n-1)
                let u=0.031+0.969*f
                let hand=smooth(0.24,0.92,u)
                let reach=u*(row==0 ? 1:row==1 ? 0.88:0.78)
                let startU=reach*(1-hand*(row==0 ? 0.311:0.116))
                let seed=Float(j)*4.71+Float(row)*0.417
                let nrm=panel.normal(startU)
                let anchor=panel.surface(startU,row==0 ? 0.41:0.134,0.771)
                let extent:Float=sickle ? 0.971:1.057
                let t:Float=row==0 ? extent+0.009*sin(seed*1.68):row==1 ? 0.736:0.48
                let end=panel.surface(reach,t,row==0 ? 0.53:1.17)
                let core=end-anchor
                // The outermost vane narrows in the chord direction.
                // It cannot widen the tip beyond the wrist-to-tip solve.
                let spanAxis=avianSafeNorm(cross(nrm,south))*side
                let direction=j==n-1 ? spanAxis:avianSafeNorm(core)
                let across=avianSafeNorm(cross(direction,nrm))*side
                let width=span*(sickle ? 0.031-0.017*hand:0.041-0.009*hand)
                let distal=smooth(primarySpanStart-0.039,primarySpanStart+0.149,u)
                let body=avianMix(upperColor,primaryColor,distal)
                let rim=row==0 ? avianMix(white,body,distal*0.78+0.194):body*1.15
                let marked=tipSpotColor != nil && row==0 && u>0.824
                let band:Float=marked ? 0.89:row==0 ? 0.127:0.043
                let lift:Float=row==0 ? 0.23:row==1 ? 0.31:0.484
                let bow=nrm*(thickness*lift)
                quill(anchor,end,width*across,bow,nrm,body,marked ? white:rim,band,level,seed,0.867-0.54*hand)
            }
        }
    }
}
