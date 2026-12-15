import Foundation
import simd

// Keep the saved conversational pose untouched. A broad smile relaxes
// the jaw even between syllables. Combine the excursions before driving
// both the hinge of the lower arch and the lower facial blend shapes.
extension ConversationPose {
    var partedSmile:Float {
        smooth(0.305,0.892,warmth)*(1-0.88*round*jaw)
    }
    func articulated(_ age:Int)->Self {
        var result=self
        // The strongest positive reply opens into a smile. Preserve
        // quiet, concerned and already broad expressions.
        let rise=smooth(0.273,0.55,warmth)*(1-smooth(0.55,0.816,warmth))
        result.warmth+=0.149*rise*(1-concern)
        let lower=0.201-0.057*smooth(31,76,Float(age))
        result.jaw+=lower*result.partedSmile*(1-jaw)
        return result
    }
}

// The two arches have separate rigid frames. Four local reference points
// take the same blend as the face for inherited proportions, looking at a
// neighbour, and leaning towards a cup. Do not blend individual crowns.
extension Mesh {
    func mouthAxes(_ female:Bool,_ turn:ConversationPose,_ t:Float) -> Int {
        let nod=simd_float3x3(simd_quatf(angle:turn.engaged ? 0:0.053*sin(t*1.4),axis:up))
        let center=V(0,female ? -0.06865:-0.07676,female ? 0.01426:0.01737)
        let start=v.count
        for d in [V.zero,east*0.012,up*0.008,south*0.006] {
            add(V(0,0.72,0.087)+nod*(center+d),nod*south,.zero,143)
        }
        return start
    }

    func mountMouth(_ k:Int,_ female:Bool,_ turn:ConversationPose,_ youth:Float,_ age:Int) {
        let o=v[k].p.xyz
        let x=(v[k+1].p.xyz-o)/0.012
        let y=(v[k+2].p.xyz-o)/0.008
        let z=(v[k+3].p.xyz-o)/0.006
        let basis=simd_float3x3(columns:(x,y,z))
        let small=(female ? 0.947:1)*(1-0.19*youth)
        let rim=(2.12-0.84*smooth(31,76,Float(age)))*small
        let round=turn.round,wide=turn.wide
        // Fit the measured displacement of the two lower labial rows in
        // the A, O and I channels. The lip can round without the incisors
        // following the soft tissue out through the upper row.
        let hinge=turn.jaw*(11.22-5.57*round-7.63*wide)
        let draw=turn.jaw*(3.99-4.46*round-1.46*wide)
        let angle=hinge/88
        let rest=V(0,-rim,0)
        let opening=turn.jaw*(1-0.83*round)+0.32*turn.warmth
        let r=simd_float3x3(simd_quatf(angle:angle,axis:east))
        func attach(_ shape:Piece,_ mm:V,_ frame:simd_float3x3) {
            let a=frame.columns
            let factor=max(length(a.0),max(length(a.1),length(a.2)))*small
            let t=Placement(anchor:F(o+basis*mm*0.001,opening),x:F(a.0*small,0),
                            y:F(a.1*small,0),z:F(a.2*small,0),tint:F(repeating:1))
            parts.append(Fitting(shape:shape,transform:t,size:0.046*factor,radius:0.038*factor))
        }
        attach(.upperTeeth,rest,basis)
        attach(.lowerTeeth,rest+V(0,1.17-hinge,-2.51-draw),basis*r)
    }

    // Millimetres about the central incisal edge. Crown widths and
    // heights are based on Table 1 of doi:10.2186/jjps.34.757.
    func incisors(_ level:Int,_ top:Bool) {
        let sides=[8,14,32,72][level],rings=[5,10,22,54][level]
        let radius:Float=top ? 23.8:20.9
        let sign:Float=top ? 1:-1
        let gauge:[Float]=top ? [8.2,6.9,7.8,6.5]:[5.3,5.3,6.8,6.6]
        let length:[Float]=top ? [9.5,8.8,9.5,8.1]:[8.7,8.7,10.6,8.8]
        let depth:[Float]=top ? [6.9,6.6,7.9,7.4]:[5.8,5.8,7.9,6.9]
        let lift:[Float]=top ? [0,0.611,0.13,1.36]:[0,0.17,-0.02,0.24]
        for side:Float in [-1,1] {
            var run:Float=0
            for tooth in gauge.indices {
                let width=gauge[tooth]
                let center=run+width*0.5
                let canine=tooth==2
                let shade:Float=(top ? 1:0.748)*(1-Float(tooth)*0.145)
                let base=V(0.909,0.832,0.744)*shade
                let length=length[tooth],depth=depth[tooth]
                let tilt=0.012*sin(center*1.6+side*0.31)
                func enamel(_ a:Float,_ t:Float)->V {
                    let exponent:Float=canine ? 0.775:0.608
                    let s=sin(a),c=cos(a)
                    let x=s*pow(max(abs(s),0.001),exponent-1)
                    let z=c*pow(max(abs(c),0.001),exponent-1)
                    let bowl=smooth(0,0.084,t)
                    let lip=smooth(0,0.156,t)
                    let edge=0.119*(1-bowl)+0.21*smooth(0.51,1,t)
                    let span=0.505*width*(1-edge)*(0.969+0.031*z)
                    let angle=(side*center+x*span+t*tilt*9)/radius
                    let tip=canine ? 1.32*x*x:0.343*x*x*x*x+0.075*sin(x*9.51+side)
                    let notch=(tip+lift[tooth]+tilt*x*width)*(1-t)
                    let height=sign*(length*t+notch)
                    let shoulder=0.57*sin(t*3.46)-0.64*t*t
                    let section=0.68+0.73*lip+(depth-1.41)*smooth(0.27,0.92,t)
                    let face=0.33*(bowl-1)+shoulder-0.24*x*x
                    let ridges=0.06*sin(7.8*x+t*1.1)*lip*(1-t)
                    let curve=radius+face-0.5*(1-z)*section+ridges
                    return V(sin(angle)*curve,height,cos(angle)*curve-radius)
                }
                let bottom=start
                for row in 0...rings {
                    let t=Float(row)/Float(rings)
                    for j in 0..<sides {
                        let a=tau*Float(j)/Float(sides)
                        let p=enamel(a,t)
                        let across=enamel(a+0.005,t)-enamel(a-0.005,t)
                        let along=enamel(a,t+0.005)-enamel(a,t-0.005)
                        let n=normalize(cross(across,along)*sign)
                        let shade=0.66+0.34*smooth(-0.76,0.66,n.z)
                        add(p*0.001,n,base*shade,141,sin(a),t)
                        if row>0 {
                            let k=bottom+UInt32(row*sides+j),b=bottom+UInt32(row*sides+(j+1)%sides)
                            let off=UInt32(sides)
                            if top {face(k-off,b-off,b,k)} else {face(k-off,k,b,b-off)}
                        }
                    }
                }
                for edge in 0...1 {
                    let t=Float(edge)
                    let mid=start
                    let station=bottom+UInt32(edge*rings*sides)
                    let p=(enamel(0,t)+enamel(Float.pi,t))*0.5
                    add(p*0.001,up*(sign*(2*t-1)),base*0.845,141,0,t)
                    for j in 0..<sides {
                        let k=station+UInt32(j),b=station+UInt32((j+1)%sides)
                        if top == (edge==1) {i += [mid,k,b]} else {i += [mid,b,k]}
                    }
                }
                run+=width
            }
        }
        if !top {
            // A grooved surface tucked behind the lower teeth. Its root
            // stays deeper than the visible central fold during vowels.
            let across=[10,18,38,96][level],along=[7,13,32,72][level]
            func tongue(_ u:Float,_ t:Float)->V {
                let x=14.6*u
                let z = -3.13-16.14*t-5.4*u*u
                let h=1.78*t+5.65*sin(3.1*t)-4.21*u*u
                let groove=0.752*exp(-91*u*u)*smooth(0.08,0.47,t)
                let y = -0.15+h-groove-6.32*(1-smooth(0,0.19,t))
                return V(x,y,z)
            }
            let step=UInt32(across+1)
            for row in 0...along {
                let t=Float(row)/Float(along)
                for j in 0...across {
                    let u=2*Float(j)/Float(across)-1
                    let p=tongue(u,t)
                    let a=tongue(u+0.004,t)-tongue(u-0.004,t)
                    let b=tongue(u,t+0.004)-tongue(u,t-0.004)
                    let k=start
                    add(p*0.001,normalize(cross(a,b)),V(0.675,0.258,0.296),142,u,t)
                    if j>0 && row>0 {face(k-step-1,k-step,k,k-1)}
                }
            }
        }
    }
}
