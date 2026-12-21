import Foundation
import simd

// A single local frame is shared by the wrists, the surface being touched,
// the gaze target, and the marks on that surface. Everything here is derived
// from the seated pose and the display clock. No village state is advanced.
struct IndoorDevice {
    let kind:DomesticActivity
    let side,phase,open,unit,lit:Float
    let palmScale,wide:Float
    let canvas:Panel
    let base:Panel?
    let leftLeaf,rightLeaf:Panel?
    let lookAt,follow:V
    let motion:Motion
    let cursor:Bool
    private let elbowHint:V?

    static func minimumAge(_ activity:DomesticActivity)->Int {
        switch activity {
        case .smartphone,.notebook:return Horizons.phoneAge
        case .letter,.book:return 6
        case .idle:return 0
        }
    }
    static func progress(_ intensity:Float)->Float {
        // The room supplies a smoothstep. Undo it before distributing the
        // interval between reaching, lifting, unfolding and letting go.
        if intensity<=0 {return 0}
        if intensity>=1 {return 1}
        return 0.5-sin(asin(1-2*intensity)/3)
    }
    static func collect(_ u:Float)->Float {
        smooth(0,0.267,u)*smooth(0.633,0.315,u)
    }

    struct Panel {
        let p,x,y,n:V
        let w,h,t:Float
        init(_ p:V,_ x:V,_ y:V,_ width:Float,_ height:Float,_ depth:Float) {
            self.p=p;self.x=x;self.y=y;self.n=normalize(cross(y,x))
            self.w=width;self.h=height;self.t=depth
        }
        func at(_ a:Float,_ b:Float,_ c:Float=0)->V {p+x*a+y*b+n*c}
        func local(_ a:V)->V {
            let q=a-p
            return V(dot(q,x),dot(q,y),dot(q,n))
        }
    }

    struct Hand {
        var wrist,toward,palm:V
        var curl,weight:Float
        var pole:V
        var arc=V.zero
        init(_ p:V,_ direction:V,_ n:V,_ bend:Float,_ weight:Float,_ side:Float) {
            wrist=p;toward=normalize(direction)
            palm=normalize(n-toward*dot(n,toward))
            curl=bend;self.weight=weight
            pole=V(side*0.112,-0.265,-0.145)
        }
        func blended(_ next:Hand,_ u:Float)->Hand {
            if u==0 {return self}
            if u==1 {return next}
            var q=self
            q.wrist+=(next.wrist-wrist)*u
            let start=simd_float3x3(columns:(palm,toward,cross(palm,toward)))
            let end=simd_float3x3(columns:(next.palm,next.toward,cross(next.palm,next.toward)))
            let frame=simd_float3x3(simd_slerp(simd_quatf(start),simd_quatf(end),u))
            q.palm=frame.columns.0;q.toward=frame.columns.1
            q.curl+=(next.curl-curl)*u;q.weight+=(next.weight-weight)*u
            q.pole+=(next.pole-pole)*u
            return q
        }
    }

    struct Motion {
        let read,group:P
        let scroll,touch,drag,reach,stroke,press:Float
        let item,line,count:Int
        let first,second:P
        let sway,tilt:Float

        init(_ id:Int,_ time:Double,_ vertical:Bool) {
            let rhythm=FaceRhythm(id,177)
            let t=Float(time)
            // Reading has dwells, short forward jumps and a return to
            // the start of the next column. The head follows the column
            // more slowly than the eyes follow the successive lines.
            let dwell=0.246+0.074*rhythm.value(7)
            let a=time/Double(dwell)+Double(rhythm.value(49)*6)+0.147*sin(time*2.15)
            let i=Int(floor(a))
            func focus(_ i:Int)->P {
                let k=((i%30)+30)%30
                let along=Float(k%6)*0.133-0.329+(rhythm.value(i*31+1)-0.5)*0.071
                let across=Float(k/6)*0.163-0.321
                return vertical ? P(across,-along):P(-along,-across)
            }
            let u=Float(a-Double(i))
            let duration:Float=i%6==0 ? 0.239:0.113
            let weight=smooth(0,duration,u)
            read=focus(i-1)+(focus(i)-focus(i-1))*weight
            let line=Int(floor(a/6))*6
            let weightHead=smooth(0.19,1.98,Float(a-Double(line)))
            let near=focus(line-4)
            group=near+(focus(line+2)-near)*weightHead
            let span=4.61+1.27*rhythm.value(23)
            let v=time/Double(span)+Double(rhythm.value(55))
            let page=Int(floor(v))
            let event=1.27+(span-2.72)*rhythm.value(page*13+7)
            let local=Float(v-Double(page))*span-event
            scroll=smooth(-0.243,0.407,local)
            drag=smooth(-0.258,0.225,local)*smooth(1.04,0.438,local)
            touch=smooth(-0.464,-0.251,local)*smooth(0.431,0.233,local)
            reach=smooth(-1.117,-0.484,local)*smooth(1.275,0.535,local)
            item=page
            // Each index moves to the next key while the other hand
            // strikes. Keep the old location throughout key travel.
            let beat=0.182+0.057*rhythm.value(22)
            let pause=0.513*sin(time*0.697+Double(rhythm.value(14))*6)
            let cycle=time/Double(beat)+Double(rhythm.value(57)*13)+0.089*sin(time*4.313)+pause
            let k=Int(floor(cycle)),tick=Float(cycle-Double(k))
            let step=((k%17)+17)%17
            stroke=k%2==0 ? 1:-1
            press=step>=11 ? 0:smooth(0.02,0.48,tick)*smooth(0.89,0.56,tick)
            self.line=(k-step)/17
            count=min(11,step+(tick>=0.458 ? 1:0))
            func destination(_ i:Int)->P {
                let lane=min(2,Int(3*rhythm.value(1000+13*i)))
                let row=min(2,Int(3*rhythm.value(1001+13*i)))
                let a=(Float(lane)+1.5)*(0.877/14)
                let b=0.058+Float(row)*0.084
                return P(a,b)
            }
            func path(_ parity:Int)->P {
                let beat=Int(floor((cycle-Double(parity))*0.5))*2+parity
                let go=smooth(0.914,1.953,Float(cycle-Double(beat)))
                let initial=destination(beat)
                return initial+(destination(beat+2)-initial)*go
            }
            first=path(0);second=path(1)
            sway=0.0031*sin(t*1.18)+0.0043*rhythm.pulse(t,8)
            tilt=0.019*sin(t*1.602+0.72)+0.061*rhythm.pulse(t*0.48,4)
        }
    }

    // A heavy case must turn edge on to pass between the ribs and the
    // next bedding. The elbow goes behind the case, then under it. These
    // are guide positions for a unit body, not baked joint positions. The
    // wrists and both arm lengths are resolved for the actual panel below.
    private struct Lift {
        let p,angles,pole:V
        init(_ center:V,_ yawPitchRoll:V,_ hint:V) {
            p=center;angles=yawPitchRoll;pole=hint
        }
        static let computer=[
            Lift(V(0.267,0.053,-0.671),V(-1.556,0.191,0),V(0.081,0.032,-0.294)),
            Lift(V(0.320,0.190,-0.627),V(-1.546,1.183,-0.009),V(0.065,0.095,-0.277)),
            Lift(V(0.245,0.289,-0.529),V(-0.676,1.754,-0.465),V(0.089,0.087,-0.271)),
            Lift(V(0.351,0.271,-0.294),V(0.293,1.743,-0.962),V(0.009,-0.021,-0.269)),
            Lift(V(0.297,0.399,-0.022),V(0.360,0.843,-0.642),V(-0.030,-0.131,-0.246)),
            Lift(V(0.148,0.467,0.169),V(0.244,0.359,-0.298),V(0.008,-0.229,-0.215))
        ]
        static let book=[
            Lift(V(0.265,0.054,-0.672),V(-1.560,0.233,0),V(0.073,0.048,-0.286)),
            Lift(V(0.318,0.175,-0.592),V(-1.547,1.172,-0.004),V(0.074,0.095,-0.266)),
            Lift(V(0.307,0.286,-0.381),V(-0.571,1.301,-0.194),V(0.074,0.036,-0.225)),
            Lift(V(0.312,0.395,-0.098),V(-0.121,0.595,-0.103),V(0.048,-0.080,-0.235)),
            Lift(V(0.235,0.499,0.147),V(0.023,-0.034,-0.042),V(0.042,-0.174,-0.219)),
            Lift(V(0.110,0.580,0.319),V(0.002,-0.560,-0.067),V(0.090,-0.259,-0.210))
        ]

        static func at(_ u:Float,_ desk:Bool,_ side:Float,_ goal:V,_ angle:Float)->Lift {
            let path=desk ? computer:book
            let reflect=V(side,1,1),mirror=V(side,1,side)
            let last=Lift(goal*reflect,V(0,angle,0),
                          desk ? V(0.112,-0.265,-0.145):V(0.247,-0.238,-0.116))
            let phase=sat((u-0.240)/0.432)*6
            let row=min(Int(phase),5),t=phase-Float(row)
            let a=path[row],b=row==5 ? last:path[row+1]
            let before=path[max(0,row-1)],after=row>=4 ? last:path[row+2]
            func arc(_ v:V,_ w:V,_ first:V,_ final:V)->V {
                let start=(w-first)*(0.5*t*(1-t)*(1-t))
                let end=(final-v)*(row==5 ? 0:0.5*t*t*(t-1))
                return v+(w-v)*(t*t*(3-2*t))+start+end
            }
            // Slide the closed object out through the side before
            // lifting. Keep the pillow and the mattress where they are.
            let pick=smooth(0.137,0.240,u)
            let lift=smooth(0.192,0.240,u)
            let stored=V(0.082,0.013,-0.735)
            let facing=V(-1.555,0,0)
            let p=arc(a.p,b.p,before.p,after.p)
            let angles=arc(a.angles,b.angles,before.angles,after.angles)
            let pole=arc(a.pole,b.pole,before.pole,after.pole)
            var position=stored+(p-stored)*pick
            position.y=stored.y+(p.y-stored.y)*lift
            return Lift(position*reflect,(facing+(angles-facing)*lift)*mirror,pole*reflect)
        }
    }

    init(_ d:DomesticPose,_ kind:DomesticActivity,_ u:Float,_ seconds:Double,_ female:Bool) {
        self.kind=kind
        let side=d.handed,unit=1/d.size
        let moving=Motion(d.id,seconds,kind == .book || kind == .letter)
        let behind=kind == .notebook || kind == .book
        let active=smooth(0.715,1,u)
        let open=smooth(behind ? 0.622:0.498,behind ? 0.883:0.794,u)
        self.phase=u;self.open=open;self.side=side;self.unit=unit
        self.lit=(kind == .notebook || kind == .smartphone) ? smooth(0.53,0.92,open):0
        self.motion=moving
        self.cursor=true
        self.palmScale=female ? 0.821:1
        self.wide=d.wide

        let desk=kind == .notebook
        let kL=d.knee(-1),kR=d.knee(1),support=(kL+kR)*0.5
        let out=0.114*d.youth+0.074*(1-d.size)
        let chest=V(0.014*side+moving.sway,0.619+0.004*d.inhale,0.382+out)
        let cradle=V(0.057*side+moving.sway,0.619+0.003*d.inhale,0.378+out)
        let lap=V(0,support.y+0.0845,support.z+0.050)
        let goal=desk ? lap:kind == .smartphone ? cradle:chest
        var center:V
        var x=east,y=south
        if behind {
            let lift=Lift.at(u,desk,side,goal,desk ? 0:-0.973-moving.tilt*active)
            let low=V(0.026*side,-0.184,-0.247)
            elbowHint=low+(lift.pole-low)*smooth(0.199,0.294,u)
            center=lift.p
            if desk {
                // The case is the same size for a smaller reader. Move
                // it farther out while the shoulder passes the near edge.
                let past=smooth(0.335,0.402,u)*smooth(0.533,0.461,u)
                center.x+=side*max(0,unit-1.08)*0.081*past
            }
            let a=lift.angles
            let turn=QuadSolver.rotY(a.x)*QuadSolver.rotX(a.y)*QuadSolver.rotZ(a.z)
            x=turn*east;y=turn*south
        } else {
            elbowHint=nil
            let emerge=smooth(0.128,0.293,u)
            let outer=V(0.066+0.103*emerge,0.258,0.016+0.079*emerge)
            let pocket=d.seat+d.frame*V(side*outer.x,outer.y,outer.z)
            let above=d.seat+d.frame*V(0.178*side,0.50,0.136)
            let pull=smooth(0.246,0.492,u)
            let hold=smooth(0.441,0.799,u)
            center=pocket+(above-pocket)*pull
            center+=(goal-center)*hold
            let angle=0.129+0.506*hold+moving.tilt*active
            let turn=QuadSolver.rotY(side*(0.282*(1-hold)+0.113*hold))*QuadSolver.rotX(angle)
            x=turn*east;y=turn*up
        }
        var surface:Panel,deck:Panel?,left:Panel?,right:Panel?
        switch kind {
        case .notebook:
            let width=0.302*unit,height=0.211*unit
            let board=Panel(center,x,y,width,height,0.010*unit)
            deck=board
            surface=Self.lid(board,unit,open)
        case .smartphone:
            surface=Panel(center,x,y,0.071*unit,0.146*unit,0.008*unit)
        case .letter,.book:
            let book=kind == .book
            let span=min(1.31,unit)
            let w:Float=(book ? 0.271:0.18)*span,h:Float=(book ? 0.189:0.164)*span
            let thick:Float=(book ? 0.0081:0.00083)*span
            let normal=normalize(cross(y,x))
            let spine=center-x*(0.25*w*side*(1-open))
            let baseline=book ? 0.149:0.035
            func leaf(_ sign:Float)->Panel {
                let close=side==sign ? 0:1-open
                let theta=(Float.pi-0.019)*close+Float(baseline)*open
                let horizontal=x*cos(theta)+normal*(sin(theta)*sign)
                let at=spine+horizontal*(w*0.25*sign)+normal*(thick*close)
                return Panel(at,horizontal,y,w*0.5,h,thick)
            }
            left=leaf(-1);right=leaf(1)
            surface=Panel(center,x,y,w,h,thick)
        case .idle:preconditionFailure("inactive hands have no object")
        }
        self.base=deck
        self.leftLeaf=left;self.rightLeaf=right
        self.canvas=surface
        let onPage=desk ? moving.read*P(0.746,0.67)+P(0.079,-0.003):moving.read
        let scan=surface.at(onPage.x*surface.w,onPage.y*surface.h,surface.t*0.5)
        let scanTarget=desk ? scan+(lap-scan)*(0.267*FaceRhythm(d.id,61).pulse(d.time,7)):scan
        let visual=behind ? V(side*0.296,0.135,-0.322):V(side*0.188,0.338,0.052)
        let slow=surface.at(moving.group.x*surface.w*0.204,moving.group.y*surface.h*0.207)
        let at=surface.p+(slow-surface.p)*active
        follow=visual+(at-visual)*smooth(0.266,0.74,u)
        lookAt=follow+(scanTarget-follow)*active
    }


    private static func lid(_ deck:Panel,_ unit:Float,_ open:Float)->Panel {
        let hinge=deck.at(0,deck.h*0.5-0.005*unit,0.011*unit)
        let angle=1.922*open
        let along=deck.n*sin(angle)-deck.y*cos(angle)
        let h=deck.h-0.009*unit
        return Panel(hinge+along*(h*0.5),deck.x,along,deck.w,h,0.005*unit)
    }

    // A parked device shares just the case and display with the portable
    // version. A key cannot descend on its own, nor can a document advance.
    private static var deskBase:Panel {Panel(up*0.005,east,south,0.302,0.211,0.010)}
    static var deskDisplay:Panel {lid(deskBase,1,1)}
    static var dockedPhone:Panel {
        // Rest on the lower rim and the slight raised camera bezel.
        let angle:Float=0.00994
        let center=up*(0.004+0.073*sin(angle))
        return Panel(center,east,south*cos(angle)+up*sin(angle),0.071,0.146,0.008)
    }
    fileprivate init?(_ kind:DomesticActivity,_ lid:Float,_ power:Bool,_ id:Int,_ seconds:Double) {
        guard kind == .notebook || kind == .smartphone else {return nil}
        let opening:Float=kind == .notebook ? sat(lid):1
        self.kind=kind;side=1;phase=0;open=opening;unit=1;elbowHint=nil
        palmScale=1;wide=1
        lit=power ? smooth(0.53,0.92,opening):0
        motion=Motion(id,0,false)
        leftLeaf=nil;rightLeaf=nil
        if kind == .notebook {
            let deck=Self.deskBase
            base=deck;canvas=Self.lid(deck,1,opening)
        } else {
            base=nil;canvas=Self.dockedPhone
        }
        lookAt=canvas.p;follow=canvas.p
        cursor=seconds.truncatingRemainder(dividingBy:1)<0.59
    }

    func look(_ head:inout ConversationPose,_ d:DomesticPose) {
        // Pivot and neutral lens positions are the same as in human().
        let center=V(0,0.639,0.021*wide)
        let direction=d.frame.transpose*(follow-d.seat)-center
        let across=length(P(direction.x,direction.z))
        let yaw=min(0.709,max(-0.709,atan2(direction.x,max(0.024,direction.z))*0.874))
        let pitch=max(-0.684,atan2(direction.y-0.061,across)*0.753)
        let weight=smooth(0,0.182,phase)
        head.yaw+=(yaw-head.yaw)*weight
        head.pitch+=(pitch-head.pitch)*weight
        let turn=QuadSolver.rotY(head.yaw)*QuadSolver.rotX(-head.pitch)
        let eye=center+turn*V(0,0.081,0.068*wide)
        let offset=d.frame.transpose*(lookAt-d.seat)-eye
        let gaze=turn.transpose*normalize(offset)
        // EyeMotion already contributes -0.62 mm of resting gaze and
        // +0.28 mm at the lens. Keep just the residual displacement here.
        let desired=P(min(0.0037,max(-0.0037,gaze.x*0.014)),
                      min(0.00205,max(-0.00390,gaze.y*0.014+0.00034)))
        head.gaze+=(desired-head.gaze)*weight
        let distance=max(0.273,min(1.14,length(offset)*d.size))
        head.targetDistance=0.56+(distance-0.56)*weight
    }

    private func leaf(_ s:Float)->Panel {
        (s<0 ? leftLeaf:rightLeaf) ?? canvas
    }
    private func holding(_ page:Panel,_ s:Float)->Hand {
        let span=palmScale*wide
        let horizontal=page.w*0.5-0.027*span
        let depth=page.t*0.5+0.019*span
        let offset:Float=kind == .smartphone ? 0.024:0.009
        let support=max(0.084*span,page.h*0.5-0.034*unit)
        let along:Float=kind == .notebook ? support:page.h*0.5+offset
        let shift=kind == .notebook ? 0:0.0024*sin(motion.tilt*32+s)*open
        let lift:Float=kind == .book && s != side ? 0.045*(1-open):0
        let wrist=page.at(s*horizontal,-along+shift+lift,-depth)
        return Hand(wrist,page.y-page.x*(0.089*s),page.n,0.179,1,s)
    }

    // Measured centres of the distal pulp on the two existing hand meshes
    // after the crease rotations below. Position the pad, not the nail.
    private func fingertip(_ point:V,_ direction:V,_ normal:V,_ s:Float,_ scroll:Bool)->Hand {
        var h=Hand(point,direction,normal,0.217,1,s)
        let tip:V
        if scroll {
            tip=palmScale<1 ? V(0.0150,0.1554,-0.0266):V(0.0139,0.1559,-0.0266)
        } else {
            tip=palmScale<1 ? V(0.0310,0.1470,-0.0273):V(0.0312,0.1474,-0.0303)
        }
        let lateral=cross(h.toward,h.palm)*s
        h.wrist-=(h.palm*tip.x+h.toward*tip.y+lateral*tip.z)*(wide*palmScale)
        return h
    }
    // The keyboard can only move once the hand has let go of the lid.
    private var pressure:Float {motion.press*smooth(0.925,0.996,phase)}

    private func key(_ s:Float)->P {
        let q=s>0 ? motion.first:motion.second
        return P(s*q.x,q.y)
    }
    func touchPoint(_ s:Float)->V {
        if let deck=base {
            let p=key(s)
            let press=motion.stroke==s ? pressure:0
            let z=deck.t*0.5+(0.00257-0.00091*press)*unit+0.0084*(1-press)
            return deck.at(p.x*deck.w,p.y*deck.h,z)
        }
        let x=canvas.w*(0.104*s+motion.tilt*0.47)
        let y=canvas.h*(0.302*motion.drag-0.181)
        let z=canvas.t*0.5+0.00084+0.026*(1-motion.touch)
        return canvas.at(x,y,z)
    }
    private func tap(_ s:Float)->Hand {
        if let deck=base {
            let direction=deck.y-deck.x*(0.213*s)-deck.n*0.247
            return fingertip(touchPoint(s),direction,-deck.n,s,false)
        }
        let direction=canvas.y*0.29-canvas.x*(0.58*s)-canvas.n*0.785
        let palm = -canvas.y*0.895-canvas.x*(s*0.037)-canvas.n*0.488
        return fingertip(touchPoint(s),direction,palm,s,true)
    }

    func hand(_ s:Float)->Hand {
        let main=side==s,u=phase
        let behind=kind == .notebook || kind == .book
        var weight=main ? smooth(0,behind ? 0.289:0.229,u):smooth(0.487,0.661,u)
        var h:Hand
        if let deck=base {
            if main {
                // Slide the supporting fingers out around the outside
                // edge before bringing the hand above the keyboard.
                let grip=holding(deck,s)
                let away=smooth(0.588,0.714,u)
                let raise=smooth(0.666,0.793,u)
                let resume=smooth(0.748,0.925,u)
                let final=tap(s)
                h=grip.blended(final,smooth(0.654,0.843,u))
                let edge=deck.at(s*(0.5*deck.w+0.102),-deck.h*0.322,-0.025)
                let around=grip.wrist+(edge-grip.wrist)*away+deck.n*(0.119*raise)
                h.wrist=around+(final.wrist-around)*resume
                if let elbowHint {h.pole=elbowHint}
            } else {
                weight=smooth(0.506,0.649,u)
                let corner=canvas.at(s*(canvas.w*0.5-0.064*unit),canvas.h*0.5)
                let direction=deck.y*0.591-deck.x*(s*0.76)-deck.n*0.276
                let raise=fingertip(corner+deck.n*0.003,direction,-deck.n,s,false)
                let release=smooth(0.82,1,u)
                h=raise.blended(tap(s),release)
                h.wrist+=V(s*0.037,0.053,-0.009)*sin(.pi*release)
                let low=V(s*0.104,-0.224,-0.119)
                h.pole=low+(h.pole-low)*release
            }
        } else {
            if kind == .smartphone && !main {
                weight*=motion.reach
                h=tap(s)
            } else {
                h=holding(leaf(s),s)
            }
            let out:Float=kind == .smartphone ? 0.304:0.247
            let high=V(s*out,-0.238,-0.116)
            h.pole+=(high-h.pole)*smooth(0.43,0.7,u)
            if main,let elbowHint {h.pole=elbowHint}
        }
        h.arc=main ? V((behind ? 0.091:0.075)*s,0.047,0):V(0.073*s,0.068,0.108)
        if !main && (kind == .book || kind == .letter) {h.arc=V(0.057*s,0.087,-0.074)}
        h.weight=weight
        return h
    }

    struct Digits {
        let scale,amount,grip:Float
        let flex:F

        // Both hands have the same rest topology. Share the crease axes
        // between neighbouring vertices so webs do not split. The distal
        // joints turn first. The thumb opposes the fingers over the rim.
        func bend(_ original:V,_ normal:V,_ point:inout V,_ direction:inout V) {
            var p=original/scale,n=normal
            let d = -p.y
            let thumb=smooth(0.006,0.023,p.x)*(1-smooth(-0.034,-0.019,p.z))
            let pad=smooth(0.008,0.030,p.x)*(1-smooth(-0.050,-0.018,p.z))
            let m=smooth(-0.0218,-0.01335,p.z+0.001*smooth(0.097,0.123,d))
            let r=smooth(0.001,0.007,p.z-0.0038*smooth(0.095,0.126,d))
            let l=smooth(0.019,0.027,p.z-0.255*max(0,d-0.091))
            let index=1-m,middle=m*(1-r),ring=r*(1-l)
            let bend=dot(flex,F(index,middle,ring,l))*(1-thumb)
            let across=0.008*index-0.002*middle-0.009*ring-0.007*l
            p.z+=across*(1-0.36*grip)*(1-thumb)*smooth(0.079,0.152,d)
            let baseline:Float = -0.003-0.006*middle-0.011*ring-0.008*l
            func curl(_ pivot:Float,_ radians:Float) {
                let weight=smooth(pivot-0.008,pivot+0.008,d)
                guard weight>0 else {return}
                let a=bend*weight*radians,c=cos(a),s=sin(a)
                let x=p.x-baseline,y=p.y+pivot
                p.x=baseline+x*c-y*s;p.y = -pivot+x*s+y*c
                let nx=n.x
                n.x=nx*c-n.y*s;n.y=nx*s+n.y*c
            }
            curl(0.140+0.007*middle-0.023*l,0.548)
            curl(0.113+0.007*middle-0.016*l,1.12)
            curl(0.079+0.002*middle-0.007*l,0.754)
            p.z+=pad*0.018*smooth(0.020,0.100,d)+grip*thumb*0.010*smooth(0.061,0.092,d)
            p.x-=pad*0.009
            point+=(p*scale-point)*amount
            direction=normalize(direction+(n-direction)*amount)
        }
    }
    func flex(_ s:Float)->Digits? {
        let main=s==side
        let amount=hand(s).weight
        guard amount>0 else {return nil}
        let grip=F(0.109,0.142,0.251,0.319)
        let poised=F(0.222,0.232,0.362,0.518)
        let turn:Float
        let values:F
        if kind == .smartphone && !main {
            let point=F(0.055,0.82,0.926,0.928)
            let loose=F(0.31,0.66,0.781,0.843)
            values=loose+(point-loose)*smooth(0.63,1,amount)
            turn=0
        } else if kind == .notebook {
            turn=main ? smooth(0.843,0.654,phase):0
            values=poised+(grip-poised)*turn
        } else {
            values=grip;turn=1
        }
        return Digits(scale:palmScale,amount:amount,grip:turn,flex:values)
    }

    // The distant camera keeps a palm, four separate fingers and the
    // opposing thumb. Use the same grip and crease rotations at both LODs.
    func compact(_ m:Mesh,_ arm:DomesticPose.Arm,_ side:Float,_ skin:V) {
        let wrist=arm.wrist,forward=arm.fingers
        let normal=normalize(arm.palm-forward*dot(arm.palm,forward))
        let lateral=cross(forward,normal)*side
        let move=flex(side),k=palmScale
        let back=normalize(arm.elbow-wrist)
        m.sweep([(wrist+back*0.031,0.021,0.024),(wrist,0.022,0.027),
                 (wrist+forward*(0.047*k),0.021*k,0.041*k),
                 (wrist+forward*(0.079*k)-normal*(0.004*k),0.016*k,0.043*k),
                 (wrist+forward*(0.104*k)-normal*(0.006*k),0.008*k,0.028*k)],
                skin,20,8,transport:normal)
        func joint(_ x:Float,_ d:Float,_ z:Float,_ r:Float)->(V,Float,Float) {
            let rest=V(x,-d,z)*(0.001*k)
            var v=rest,n=east
            move?.bend(rest,east,&v,&n)
            let q=wrist+normal*v.x-forward*v.y+lateral*v.z
            return (q,0.001*k*r,0.001*k*r)
        }
        let sizes:[[F]]=[
            [F(-3,79,-24,11),F(-2,111,-31,10),F(3,137,-36,8),F(8,152,-36,6.8),F(10,157,-37,1)],
            [F(-6,78,-5,11),F(-8,114,-7,10),F(-6,141,-4,8),F(-4,163,-2,6.8),F(-3,169,-1,1)],
            [F(-9,77,14,11),F(-14,109,17,10),F(-12,137,23,8),F(-10,152,26,6.8),F(-10,158,26,1)],
            [F(-8,72,26,9),F(-13,93,35,8),F(-11,107,39,7),F(-9,121,43,6.4),F(-7,127,44,1)],
            [F(11,35,-21,15),F(24,54,-37,13),F(36,70,-51,11),F(44,86,-56,9),F(44,94,-61,1)]
        ]
        for digit in sizes {
            let path=digit.map{joint($0.x,$0.y,$0.z,$0.w)}
            m.sweep(path,skin,20,6,transport:normal)
        }
    }

    // As the forearm settles, gather the cloth below the lip of the
    // object instead of allowing a cuff to cut the bottom corner.
    func cuff(_ m:Mesh,_ first:Int,_ d:DomesticPose,_ side:Float) {
        let strength=hand(side).weight
        guard strength>0 else {return}
        let panel=base ?? leaf(side)
        let x=panel.w*0.5,y=panel.h*0.5,z=panel.t*0.5
        for j in first..<m.v.count {
            let v=m.v[j].p
            let point=d.bed(v.xyz)
            let a=panel.local(point)
            if abs(a.x)>x+0.024 || abs(a.z)>z+0.036 || a.y < -y-0.006 {continue}
            let vertical=smooth(z+0.036,z+0.005,abs(a.z))
            let across=smooth(x+0.024,x+0.002,abs(a.x))
            let band=smooth(0.043,-y*0.55,a.y)
            let shift=max(0,a.y+y+0.0025)*vertical*across*band*strength
            var changed=point-panel.y*shift
            if base != nil && phase>0.803 {
                let near=smooth(0.010,0,abs(a.y-shift)-y)
                let clear=smooth(-0.006,0.001,a.z)*smooth(0.803,0.941,phase)
                changed+=panel.n*(max(0,z+0.003-a.z)*across*near*clear)
            }
            if point != changed {m.v[j].p=F(d.local(changed),v.w)}
        }
    }

    // Compress the pulp on either side of the shell. Project around the
    // edge with a continuous transition, never switching sides on a single
    // frame. Only the leading hand wraps around a closed notebook.
    func seat(_ m:Mesh,_ first:Int,_ d:DomesticPose,_ side:Float) {
        let support=side==self.side
        let grip=kind != .notebook && (kind != .smartphone || support)
        let holding:Float,tapping:Float,opening:Float
        if base != nil {
            holding=support ? smooth(0.158,0.242,phase)*smooth(0.717,0.661,phase):0
            tapping=smooth(support ? 0.748:0.797,support ? 0.831:0.906,phase)
            opening=support ? 0:smooth(0.571,0.641,phase)*smooth(0.941,0.899,phase)
        } else if grip {
            let close=kind == .book ? smooth(0.502,0.59,phase):smooth(0.538,0.655,phase)
            holding=support ? smooth(0.158,0.242,phase):close
            tapping=0;opening=0
        } else {
            holding=0;opening=0;tapping=smooth(0.79,0.993,hand(side).weight)
        }
        guard holding>0 || tapping>0 || opening>0 else {return}
        let panel=base ?? leaf(side)
        let limit=panel.t*0.5,edge=panel.w*0.5,end=panel.h*0.5
        let angle=key(side)
        let back = -limit-(kind == .book ? 0.00157:0.00012)
        let layer=kind == .notebook ? 0.0089*unit:panel.t+panel.w*0.019
        let front=limit+0.00031+layer*(1-smooth(0.035,0.46,open))
        let pinch=0.0063*smooth(0.00845,0.00082,panel.t)
        let unfold=kind == .book ? smooth(0.567,0.629,phase)*smooth(0.412,0.121,open):0
        let root=d.local(hand(side).wrist)
        let axis=simd_float3x3(columns:(panel.x*side,panel.y,panel.n))
        let into=axis.transpose*d.frame
        let compact=m.v.count-first==8*5+5*6*5
        for i in first..<m.v.count {
            let p=m.v[i].p
            let before=d.bed(p.xyz)
            var after=before
            if opening>0 {
                let a=canvas.local(after),height=canvas.h*0.5
                let rim=smooth(0.013,0.003,abs(a.z)-canvas.t*0.5)
                let high=smooth(height-0.033,height-0.016,a.y)
                let on=smooth(0.011,0.001,abs(a.x)-canvas.w*0.5)
                after+=canvas.y*(max(0,height+0.0001-a.y)*opening*rim*high*on)
            }
            var q=panel.local(after)
            // While the free hand approaches, a distant finger may
            // already project over the leaf. Start compressing it only
            // within a fingertip's length of actual contact.
            let close=smooth(0.061,0.019,abs(q.z)-limit)
            let mask=holding>0 ?
                close*smooth(edge+0.028,edge+0.015,abs(q.x))*smooth(end+0.038,end+0.022,abs(q.y)):
                smooth(edge+0.013,edge,abs(q.x))*smooth(end+0.018,end,abs(q.y))
            if mask>0 {
                if holding>0 {
                    // The base of the thumb flares first, then the pad
                    // crosses the edge. Moving a broad web prevents a
                    // long triangle bridging two sides of a thin sheet.
                    let local=into*(p.xyz-root)/palmScale
                    let x=local.x-0.027,y=local.y,z=local.z-0.019
                    let lateral=smooth(-0.038,-0.006,z)*smooth(-0.054,-0.019,x)
                    let along=smooth(0.093,0.052,y)*smooth(0.009,0.041,y)
                    let web=lateral*along*smooth(0.049,-0.009,x)
                    q.x+=side*(0.0138*palmScale*web)
                    let pad=smooth(0.047,0.084,y)*smooth(0.127,0.103,y)
                    let curl=pad*smooth(-0.010,0.002,z)*smooth(-0.035,-0.015,x)
                    let arc=smooth(0.005,0.386,curl)*smooth(1,0.654,curl)
                    let height=q.z,outside=min(q.z,back)
                    q.z=outside+(max(q.z-pinch,front)-outside)*smooth(0.24,0.825,curl)
                    q.x+=side*max(0,edge+0.0031-side*q.x)*arc
                    let free=smooth(0.004,0.013,side*q.x-edge)*smooth(0.037,0.048,y)
                    q.z+=(height-q.z)*free
                    if compact {
                        // At distance the thumb has just five six-sided
                        // rings. Keep both ends of the middle link outside
                        // the rim. Otherwise the chord can cut a page even
                        // when every vertex lies beyond its surface.
                        let vertex=i-first-(8*5+4*6*5)
                        if (6..<18).contains(vertex) {
                            let gap=max(0,edge+0.00038-side*q.x)
                            q.x+=side*min(gap,0.034)
                        }
                        if vertex<12 {
                            q.z=min(back,q.z)
                        } else {
                            q.z=max(front,q.z)
                        }
                    }
                    if unfold>0 {
                        // Lift each thumb off the cover while the far leaf
                        // swings between the hands, then settle on the page.
                        let rim=min(0.029,max(0,edge+0.0031-side*q.x))
                        q.x+=side*rim*unfold*smooth(0.051,0.205,curl)
                    }
                    after+=(panel.at(q.x,q.y,q.z)-after)*(holding*mask)
                } else if tapping>0 {
                    let height:Float
                    if base != nil {
                        let close=abs(q.x-panel.w*angle.x)<panel.w*0.026 &&
                                  abs(q.y-panel.h*angle.y)<panel.h*0.035
                        let travel=close && motion.stroke==side ? pressure:0
                        height=limit+(0.00258-0.00091*travel)*unit
                    } else {height=limit+0.00081}
                    after+=panel.n*(max(0,height-q.z)*tapping*mask)
                }
            }
            if before != after {m.v[i].p=F(d.local(after),p.w)}
        }
    }
}

extension IndoorDevice {
    private struct Painter {
        let m:Mesh,plane:Panel,scale:Float,detail:Bool
        var w:Float {plane.w}
        var h:Float {plane.h}
        var t:Float {plane.t}
        func point(_ x:Float,_ y:Float,_ z:Float)->V {plane.at(x,y,z)*scale}
        func block(_ x:Float,_ y:Float,_ z:Float,_ width:Float,_ height:Float,_ depth:Float,
                   _ ink:V,_ material:Float=0) {
            let a=plane.x*(width*0.5*scale),b=plane.y*(height*0.5*scale)
            let c=plane.n*(depth*0.5*scale)
            m.block(point(x,y,z),a,b,-c,ink,material)
        }
        func tile(_ x:Float,_ y:Float,_ z:Float,_ width:Float,_ height:Float,
                  _ ink:V,_ material:Float=0) {
            let a=width*0.5,b=height*0.5
            let top=z>0
            let p=point(x-a,y-b,z),q=point(x-a,y+b,z)
            let r=point(x+a,y+b,z),s=point(x+a,y-b,z)
            if top {m.quad(p,q,r,s,ink,material,plane.n)}
            else {m.quad(s,r,q,p,ink,material,-plane.n)}
        }
        func stroke(_ a:P,_ b:P,_ z:Float,_ width:Float,_ ink:V,_ material:Float=0) {
            let d=normalize(b-a)*(width*0.5)
            let q=P(-d.y,d.x)
            func p(_ v:P)->V {point(v.x,v.y,z)}
            if z>0 {m.quad(p(a-q),p(a+q),p(b+q),p(b-q),ink,material,plane.n)}
            else {m.quad(p(a+q),p(a-q),p(b-q),p(b+q),ink,material,-plane.n)}
        }

        // These pen strokes are also the screen's type. Clip each line
        // against the scrolling viewport, including partially visible rows.
        func lettering(_ text:String,_ x:Float,_ y:Float,_ z:Float,_ size:Float,
                       _ width:Float,_ ink:V,_ material:Float=0,vertical:Bool=false,
                       hand:Bool=false,bottom:Float = -.infinity,top:Float = .infinity) {
            let forward:Float=z>0 ? -1:1
            for (j,ch) in text.enumerated() {
                guard let paths=IndoorDevice.ink[ch] else {continue}
                let field=FaceRhythm(j,Int(1000*x))
                let shift=hand ? (field.value(1)-0.5)*0.002:0
                let off=Float(j)*size
                let a=x+shift+(vertical ? 0:forward*off*1.21)
                let b=y-(vertical ? off*1.286:0)
                let strokeWidth=width*size*(hand ? 0.789+0.41*field.value(2):1)
                if b-size>top || b+size<bottom {continue}
                if !detail {
                    let h=max(0,min(top,b+size*0.362)-max(bottom,b-size*0.362))
                    if h>0 {tile(a,b,z,size*0.387,h,ink,material)}
                    continue
                }
                func coord(_ n:Int)->P {
                    let s=Float(n/10-4)*size*0.113
                    let t=Float(4-n%10)*size*0.123
                    return P(a+forward*s+(hand ? t*0.052:0),b+t)
                }
                for path in paths {
                    for (from,to) in zip(path,path.dropFirst()) {
                        var a=coord(from),b=coord(to)
                        if a.y>b.y {swap(&a,&b)}
                        if a.y>top || b.y<bottom {continue}
                        if a.y<bottom {a+=(b-a)*((bottom-a.y)/(b.y-a.y))}
                        if b.y>top {b+=(a-b)*((b.y-top)/(b.y-a.y))}
                        if length_squared(a-b)>0.0000000001 {
                            stroke(a,b,z,strokeWidth,ink,material)
                        }
                    }
                }
            }
        }


        // Continuous quarter circles on the machined rim and on the glass.
        func ring(_ width:Float,_ height:Float,_ radius:Float,_ parts:Int,
                  _ add:(P,P)->Void) {
            let e=P(width*0.5-radius,height*0.5-radius)
            for corner in 0..<4 {
                let center=P(corner==1 || corner==2 ? -e.x:e.x,corner<2 ? e.y:-e.y)
                for j in 0...parts {
                    let a=Float.pi*0.5*(Float(corner)+Float(j)/Float(parts))
                    let n=P(cos(a),sin(a))
                    add(center+n*radius,n)
                }
            }
        }
        func face(_ x:Float,_ y:Float,_ z:Float,_ width:Float,_ height:Float,_ radius:Float,
                  _ ink:V,_ material:Float=0) {
            let first=m.start,steps=detail ? 5:2
            let n=z>0 ? plane.n:-plane.n
            m.add(point(x,y,z),n,ink,material)
            ring(width,height,min(radius,min(width,height)*0.5),steps) { p,_ in
                m.add(point(x+p.x,y+p.y,z),n,ink,material)
            }
            for i in (first+1)..<m.start {
                let j=i+1==m.start ? first+1:i+1
                m.i.append(contentsOf:z>0 ? [first,j,i]:[first,i,j])
            }
        }
        func shell(_ radius:Float,_ trim:V,_ back:V,_ front:V,_ material:Float=0) {
            let bevel=min(0.0016,t*0.256)
            let steps=detail ? 6:2
            let points=UInt32(4*(steps+1))
            let first=m.start
            for j in 0...3 {
                let sign:Float=j<2 ? -1:1
                let lip=j==0 || j==3
                let z=sign*(0.5*t-(lip ? 0:bevel))
                let dye=trim*(lip ? 1.153:j==2 ? 0.91:0.838)
                ring(w,h,radius,steps) { p,n in
                    let q=p-n*(lip ? bevel:0)
                    let normal=plane.x*n.x+plane.y*n.y
                    let k=normalize(normal+plane.n*(sign*(lip ? 0.927:0.173)))
                    m.add(point(q.x,q.y,z),k,dye,material)
                }
                if j>0 {
                    let start=first+UInt32(j)*points
                    for i in 0..<points {
                        let l=start+i,r=start+(i+1)%points
                        m.face(l-points,l,r,r-points)
                    }
                }
            }
            face(0,0,-t*0.5,w-2*bevel,h-2*bevel,radius-bevel,back,material)
            face(0,0,t*0.5,w-2*bevel,h-2*bevel,radius-bevel,front,material)
        }
        func disc(_ x:Float,_ y:Float,_ z:Float,_ r:Float,_ ink:V,_ material:Float=0) {
            let n=z>0 ? plane.n:-plane.n
            let first=m.start,count:UInt32=detail ? 24:10
            m.add(point(x,y,z),n,ink,material)
            for j in 0..<count {
                let f=Float(j)/Float(count)*tau
                m.add(point(x+r*cos(f),y+r*sin(f),z),n,ink,material)
                let a=first+j+1,b=first+(j+1)%count+1
                m.i.append(contentsOf:z>0 ? [first,b,a]:[first,a,b])
            }
        }
    }

    func draw(_ m:Mesh,_ d:DomesticPose,_ detail:Bool) {
        draw(m,d.size,d.id,detail)
    }

    fileprivate func draw(_ m:Mesh,_ scale:Float,_ id:Int,_ detail:Bool) {
        if lit>0 {
            let phone=kind == .smartphone
            let center=canvas.at(0,0,canvas.t*0.5+0.0012*unit)*scale
            let x=canvas.x*(canvas.w*scale*(phone ? 0.464:0.476))
            let y=canvas.y*(canvas.h*scale*(phone ? 0.473:0.432))
            let glow:V=phone ? V(0.745,1.03,1.19):V(0.503,0.608,0.698)
            m.panelLight(center,x,y,canvas.n,glow*(lit*lit))
        }
        func on(_ p:Panel)->Painter {Painter(m:m,plane:p,scale:scale,detail:detail)}
        switch kind {
        case .smartphone:phone(on(canvas),id)
        case .notebook:
            if let base {
                keyboard(on(base))
                display(on(canvas))
            }
        case .book,.letter:
            if let leftLeaf,let rightLeaf {
                paper(on(leftLeaf),-1)
                paper(on(rightLeaf),1)
            }
        case .idle:break
        }
    }

    private func phone(_ g:Painter,_ id:Int) {
        let w=g.w,h=g.h,d=g.t*0.5
        let edge=rgb(0x687579),glass=rgb(0x172024)
        let finish=rgb([0x53696c,0x847771,0x5a6479,0x666558][id&3])
        g.shell(0.119*w,edge,finish,glass)
        let black=rgb(0x111719)
        g.face(0,0,d+0.00016,w*0.928,h*0.946,w*0.09,rgb(0x20393e)*lit,330)
        if g.detail {
            let lens=P(-w*0.292,h*0.384)
            g.disc(lens.x,lens.y,-d-0.00027,0.0088,edge)
            g.disc(lens.x,lens.y,-d-0.00048,0.0079,glass)
            g.disc(lens.x,lens.y,-d-0.00072,0.0051,rgb(0x2f3f45))
            g.disc(lens.x,lens.y,-d-0.00098,0.0038,black)
            g.disc(lens.x-0.0019,lens.y+0.0018,-d-0.00127,0.00093,rgb(0x8ea6ae))
            g.disc(lens.x+0.014,lens.y,-d-0.00049,0.0029,rgb(0xdfd9b8))
            g.block(0.5*w,0.211*h,0,0.0015,0.015,0.0026,finish*1.22)
            g.block(-0.5*w,0.176*h,0,0.0017,0.023,0.0027,finish*1.14)
            g.face(0,h*0.451,d+0.00038,w*0.251,0.0036,0.0017,black)
        }

        if lit==0 {return}
        let pale=rgb(0xd8e3df),mint=rgb(0x9ac4b0)
        let z=d+0.00039
        if g.detail {
            for j in 0..<3 {
                let bar:Float=0.0014+Float(j)*0.00069
                g.tile(w*0.335+Float(j)*0.00185,h*0.426+bar/2,z,0.00116,bar,pale*lit,330)
            }
            g.tile(-w*0.329,h*0.442,z,w*0.125,0.0018,mint*lit,330)
        }
        g.lettering("山の便り",0.191*w,h*0.369,z,0.038*h,0.078,pale*lit,330)
        for j in 0..<3 {
            g.tile(-0.329*w,h*(0.354+Float(j)*0.014),z,0.079*w,0.0036*h,pale*lit,330)
        }
        g.disc(w*0.333,h*0.37,z,0.0049,rgb(0xf2ba76)*lit,330)
        let top=0.302*h,bottom = -0.394*h
        for j in 0...4 {
            let item=motion.item+j
            let y=(0.196+0.204*(motion.scroll-Float(j)))*h
            let art=FaceRhythm(item,51)
            func stripe(_ x:Float,_ offset:Float,_ width:Float,_ height:Float,_ ink:V,_ layer:Float) {
                let lo=max(bottom,y+h*(offset-height*0.5)),hi=min(top,y+h*(offset+height*0.5))
                if hi-lo<0.00008 {return}
                g.tile(w*x,(lo+hi)*0.5,z+layer*0.00019,w*width,hi-lo,ink*lit,330)
            }
            stripe(0,0,0.823,0.181,rgb(0xdfdfce),0)
            let shade=rgb([0x648f82,0xd2946c,0x577792,0x8b9663][item&3])
            stripe(-0.244,0,0.264,0.148,shade,1)
            if g.detail {
                for k in 0..<7 {
                    let b:Float=0.034+art.value(k)*0.054
                    stripe(-0.356+0.0373*Float(k),-0.072+0.5*b,0.038,b,shade*0.739,2)
                }
                stripe(-0.198,0.037,0.071,0.028,rgb(0xf8dfac),2)
            }
            let subject=["山の月","白い花","川の水","木の下","水の音","雨の日","光と水","山の春"]
            let title=subject[item&7]
            g.lettering(title,0.303*w,y+0.041*h,z+0.00023,0.031*h,0.093,rgb(0x284c4a)*lit,330,
                        bottom:bottom,top:top)
            for k in 0..<3 {
                let line:Float=0.212+0.194*art.value(20+k)
                stripe(-0.075+line*0.5,0.004-0.022*Float(k),line,0.0074,rgb(0x78928c),1)
            }
        }
        g.tile(0,-0.438*h,z,w*0.236,0.0017,pale*lit,330)
    }

    // Simple stroke lettering for the keycaps, in a three-by-five grid.
    private static let keyRows=[
        "", " ZXCVBNM      ", " ASDFGHJKL    ", " QWERTYUIOP   ", " 1234567890   ", ""
    ].map {Array($0)}
    private static let keys:[Character:[[Int]]]=[
        "A":[[4,1,10,21,24],[2,22]],"B":[[4,0,10,21,12,23,14,4],[2,12]],
        "C":[[20,10,1,3,14,24]],"D":[[4,0,10,21,23,14,4]],
        "E":[[20,0,4,24],[2,12]],"F":[[20,0,4],[2,12]],"G":[[20,1,3,14,24,22,12]],
        "H":[[0,4],[20,24],[2,22]],"I":[[0,20],[10,14],[4,24]],"J":[[20,23,14,3]],
        "K":[[0,4],[20,2,24]],"L":[[0,4,24]],"M":[[4,0,12,20,24]],
        "N":[[4,0,24,20]],"O":[[10,21,23,14,3,1,10]],"P":[[4,0,10,21,12,2]],
        "Q":[[10,21,23,14,3,1,10],[12,24]],"R":[[4,0,10,21,12,2],[12,24]],
        "S":[[20,10,1,23,14,4]],"T":[[0,20],[10,14]],"U":[[0,3,14,23,20]],
        "V":[[0,14,20]],"W":[[0,4,12,24,20]],"X":[[0,24],[20,4]],
        "Y":[[0,12,20],[12,14]],"Z":[[0,20,4,24]],
        "1":[[1,10,14],[4,24]],"2":[[1,10,21,4,24]],"3":[[0,20,12,23,14,4]],
        "4":[[24,20,3,23]],"5":[[20,0,2,12,23,14,4]],"6":[[20,10,1,3,14,23,12,2]],
        "7":[[0,20,4]],"8":[[10,21,3,14,23,1,10]],"9":[[13,1,10,21,23,14,4]],
        "0":[[10,21,23,14,3,1,10]]
    ]
    private func cap(_ g:Painter,_ row:Int,_ col:Int,_ x:Float,_ y:Float,_ z:Float) {
        let ink=rgb(0xbcc7c4)
        let symbols=Self.keyRows[row]
        if symbols.indices.contains(col),let paths=Self.keys[symbols[col]] {
            func point(_ a:Int)->P {
                P(x+Float(1-a/10)*0.00113*unit,y+Float(2-a%10)*0.00078*unit)
            }
            for path in paths {
                for (a,b) in zip(path,path.dropFirst()) {
                    g.stroke(point(a),point(b),z,0.00043*unit,ink)
                }
            }
        } else {
            let w:Float=row==5 ? 0.003:0.0058
            g.tile(x,y,z,w*unit,0.00054*unit,ink)
            if row==5 || col%3==0 {
                g.tile(x,y+0.00118*unit,z,0.00118*unit,0.00084*unit,ink)
            }
        }
    }


    private func keyboard(_ g:Painter) {
        let w=g.w,h=g.h,z=g.t*0.5
        let finish=rgb(0x999e9c),edge=rgb(0x838e92)
        g.shell(0.0104,edge,finish,finish)
        let track = -0.284*h
        g.face(0,track,z+0.00021,w*0.392,h*0.318,0.005,edge*0.69)
        g.face(0,track,z+0.00044,w*0.389,h*0.314,0.0047,finish*0.966)
        g.face(0,h*0.184,z+0.00019,w*0.901,h*0.511,0.0035,rgb(0x444d50))
        let stride=0.877*w/14
        let press=key(motion.stroke)
        for row in 0..<6 {
            let y=(-0.026+Float(row)*0.084)*h
            let count=row==0 ? 9:14
            for col in 0..<count {
                let space=row==0 && col==4
                let shift:Float=row==0 && col>4 ? 5:0
                let x=(Float(col)+shift-6.5+(space ? 2.5:0))*stride
                let width=stride*(space ? 5.86:0.862)
                let height:Float=h*(row==5 ? 0.049:0.069)
                let near=abs(x-press.x*w)<stride*0.492 && abs(y-press.y*h)<h*0.031
                let depth=(near ? 0.00091*pressure*unit:0)
                let key=rgb(row==5 ? 0x373e42:0x283034)
                if g.detail {
                    g.block(x,y,z+0.0013*unit-depth,width,height,0.0022*unit,key)
                    if !space {cap(g,row,col,x,y,z+0.00255*unit-depth)}
                } else {
                    g.tile(x,y,z+0.0023*unit-depth,width,height,key)
                }
            }
        }
        for sign:Float in [-1,1] {
            let a=sign*(w*0.5-0.052),b=sign*(w*0.5-0.014)
            g.m.rod(g.point(a,0.479*h,z+0.004),g.point(b,0.479*h,z+0.004),
                    0.0045,0.0045,edge,0,12,lateral:g.plane.y)
        }
    }

    private func display(_ g:Painter) {
        let w=g.w,h=g.h,z=g.t*0.5
        let back=rgb(0x788588)
        g.shell(0.0081,rgb(0x657175),back,rgb(0x151b1d))
        g.disc(0,h*0.469,z+0.00024,0.0017,rgb(0x485154))
        func tile(_ x:Float,_ y:Float,_ width:Float,_ height:Float,_ c:V,_ layer:Float) {
            g.tile(x*w,y*h,z+0.00019*(1+layer),width*w,height*h,c*lit,330)
        }
        tile(0,0,0.951,0.863,rgb(0x233c43),0)
        if lit==0 {return}
        tile(0.091,-0.032,0.746,0.739,rgb(0xdedecf),1)
        tile(-0.224,0.384,0.346,0.016,rgb(0xb2d0cd),1)
        for j in 0..<6 {
            let y:Float=0.241-Float(j)*0.084
            let active=j==((motion.item%6)+6)%6
            if active {tile(-0.381,y,0.151,0.052,rgb(0x617a75),1)}
            let x:Float=0.062+0.034*Float(j%3)/3
            tile(-0.425+x/2,y,x,0.0113,rgb(0xcbd5c9),2)
        }
        g.lettering("山の中の小さな川",0.351*w,0.23*h,z+0.00065,0.051*h,0.073,rgb(0x2b4a46)*lit,330)
        tile(-0.076,0.167,0.152,0.008,rgb(0x6a8680),2)
        tile(-0.033,-0.055,0.262,0.365,rgb(0x80a6aa),2)
        g.disc(-0.078*w,0.038*h,z+0.00074,0.0119,rgb(0xf5d09b)*lit,330)
        let cols=g.detail ? 32:9
        for k in 0..<cols {
            let u=(Float(k)+0.5)/Float(cols)
            let x:Float = -0.164+u*0.262
            let y:Float=0.169+0.063*sin(8.29*u+2.48)+0.012*cos(33*u)
            let b:Float=0.081+0.042*cos(6.79*u-1.213)
            tile(x,-0.237+y*0.5,0.263/Float(cols),y,rgb(0x58736c),4)
            tile(x,-0.237+b*0.5,0.263/Float(cols),b,rgb(0x355654),5)
        }
        // A press advances the text. A completed line moves up once
        // after the pause. Only the insertion point moves during entry.
        let notes=["川の上には小さな月の光","木の下には小さな花二つ",
                   "山の上にも小さな春の光","雨の中にも川の水の音。",
                   "川の水には山と白い花。","木の下に雨、山の上に月",
                   "山の中には春の水の音。","川の中にも春の光ひとつ"]
        let size=h*0.0278
        for k in 0...4 {
            let y:Float=0.08-0.074*Float(k)
            let line=notes[(motion.line+k-4)&7]
            let visible=k==4 ? String(line.prefix(motion.count)):line
            g.lettering(visible,0.391*w,y*h,z+0.00076,size,0.09,rgb(0x364f48)*lit,330)
        }
        let caret:Float=0.391-(Float(motion.count)-0.5)*size*1.21/w
        if cursor {tile(caret,-0.216,0.0037,0.033,rgb(0x367969),2)}
        tile(0.097,-0.327,0.547,0.0039,rgb(0x90a097),2)
    }


    // Short original lines, written as a few pen paths in a 9×9 square.
    // The reader looks into +z, so the columns run from -x to +x.
    private static let ink:[Character:[[Int]]]=[
        "山":[[13,17,77],[40,47],[73,78]],
        "中":[[12,16],[12,72,75,15],[40,48]],
        "木":[[3,83],[40,48],[43,26,7],[43,66,87]],
        "下":[[1,81],[41,48],[43,74]],
        "上":[[40,47],[43,73],[7,87]],
        "川":[[10,15,8],[41,47],[70,78]],
        "水":[[40,48,37],[3,23,15,7],[42,65,87],[72,54]],
        "月":[[10,16,8],[10,70,78,68],[13,73],[15,75]],
        "小":[[40,48,37],[23,5],[63,85]],
        "日":[[10,18],[10,70,77,17],[14,74]],
        "白":[[40,32],[12,18],[12,72,77,17],[15,75]],
        "花":[[1,81],[20,22],[60,62],[33,5],[24,28],[53,58,78,87],[84,55]],
        "出":[[12,14,74,72],[40,47],[5,8,88,85]],
        "雨":[[0,80],[2,8],[2,82,88,78],[40,48],[14,25],[16,27],[54,65],[56,67]],
        "春":[[11,71],[22,62],[3,83],[50,33,5],[53,85],[25,28,68,65,25],[26,66]],
        "音":[[40,41],[11,71],[21,33],[61,53],[3,83],[15,18],[15,75,78,18],[16,76]],
        "光":[[40,44],[11,23],[71,63],[4,84],[34,27,8],[54,58,78,87]],
        "子":[[10,70,42],[42,56,48,37],[4,84]],
        "一":[[4,84]],"二":[[12,72],[6,86]],
        "い":[[12,15,27,35],[62,74,75]],
        "の":[[41,36,17,4,21,61,83,86,67,48]],
        "は":[[11,7,16],[23,73],[50,57,47,26,35,55,77]],
        "な":[[2,42],[20,13,6],[61,82],[53,56,47,26,35,55,77]],
        "に":[[11,7,16],[32,72],[35,36,47,77]],
        "も":[[40,26,37,67,76,65],[12,52],[14,54]],
        "さ":[[3,73],[30,54,65,45],[15,17,57]],
        "ん":[[40,7,34,44,57,77,86]],
        "便":[[20,4],[13,18],[30,80],[32,35],[32,82,85,35],[33,83],[51,55,47,28],[36,58,88]],
        "り":[[11,14,13,22],[60,64,56,37]],
        "つ":[[3,31,61,82,84,66,37]],
        "と":[[20,33],[72,43,15,16,37,77]],
        "ひ":[[2,31,14,16,27,47,66,62,51,84]],
        "お":[[21,27,17,5,34,64,76,67,47],[3,42],[61,82]],
        "元":[[11,71],[3,83],[33,36,27,8],[53,58,78,87]],
        "気":[[20,3],[11,81],[23,63],[4,74,77,88,87],[24,57],[54,36,17]],
        "で":[[2,71,51,33,24,26,37,67],[53,64],[72,83]],
        "す":[[2,81],[50,55,46,35,34,44,55,47,28]],
        "か":[[3,42,53,56,47,37],[30,14,8],[62,84]],
        "。":[[6,16,17,7,6]],"、":[[5,27]]
    ]
    private func paper(_ g:Painter,_ sign:Float) {
        let book=kind == .book,w=g.w,h=g.h,t=g.t
        let cover=rgb(0x35474b),paper=rgb(book ? 0xddd1ae:0xe4d9bb)
        let top=t*0.5
        g.block(0,0,0,w,h,t,paper)
        if book {
            g.block(0,0,-top-0.0006,w+0.0014,h+0.002,0.0017,cover,9)
            let spine=sign*(0.011-w*0.5)
            let thread=rgb(0xc3ad83)
            g.tile(spine,0,-top-0.0016,0.0018,h*0.809,thread)
            for j in 0..<4 {
                let y=h*(Float(j)*0.268-0.402)
                g.tile(spine-sign*0.005,y,-top-0.0017,0.012,0.0018,thread)
                g.disc(spine,y,-top-0.0018,0.00141,thread*0.81)
            }
            if sign<0 {
                let label:Float=0.238*w
                g.tile(label,h*0.151,-top-0.0017,0.177*w,h*0.571,paper,9)
            }
            // A darker inner margin and a narrow line of reflected light
            // give the facing leaves distinct edges even in diffuse light.
            for j in 0..<5 {
                let d=Float(j)
                let x=sign*w*(-0.489+0.022*d)
                let gain=0.757+0.046*d
                g.tile(x,0,top+0.00008,0.022*w,h,paper*gain)
            }
            let faint=paper*0.667
            for v:Float in [-1,1] {g.tile(0,v*h*0.406,top+0.00012,0.806*w,0.0012,faint)}
            g.tile(0.403*sign*w,0,top+0.00012,0.0011,h*0.814,faint)
        } else {
            let seam=sign*(0.0011-w*0.5)
            g.tile(seam,0,top+0.00011,0.0021,h,paper*0.872)
            g.tile(0,0,top+0.00012,w,0.0016,paper*0.954)
            g.tile(0,0,-top-0.00011,w,0.0016,paper*0.933)
        }
        let lines=book ? (sign<0 ? ["山の中","木の下には","小さな川","水の音"]:
                                    ["川の中にも","月の光","山の上には","白い花"]):
                         (sign<0 ? ["お元気ですか","山の上にも","白い花"]:["小さな川に","月の光","水の音"])
        let dye=rgb(0x413c31)
        let step=w*0.757/Float(lines.count)
        for (i,line) in lines.enumerated() {
            let col=step*(Float(i)-Float(lines.count-1)*0.5)
            g.lettering(line,col,h*0.31,top+0.00029,min(step*0.62,h*0.096),0.063,dye,
                        vertical:true,hand:!book)
        }
        if book && sign<0 {
            g.lettering("山の月",w*0.238,h*0.296,-top-0.00194,w*0.116,0.063,dye,vertical:true)
        }
        if !book && sign>0 {
            g.tile(w*0.276,-0.329*h,top+0.00029,0.012,0.013,rgb(0xad5134))
            g.tile(w*0.276,-0.329*h,top+0.00048,0.0087,0.0097,paper)
            g.tile(w*0.276,-0.329*h,top+0.00064,0.0046,0.0074,rgb(0xad5134))
        }
    }
}

extension Mesh {
    // World coordinates of the centre of the footprint on the tabletop.
    // Facing points from the near edge to the hinge or the top of the phone.
    func householdTerminal(_ kind:DomesticActivity,at center:V,facing yaw:Float,
                           open:Float=1,powered:Bool=false,id:Int=0,seconds:Double=0,detail:Bool) {
        guard let terminal=IndoorDevice(kind,open,powered,id,seconds) else {return}
        let saved=(base,right,forward)
        defer {(base,right,forward)=saved}
        pose(center,yaw)
        terminal.draw(self,1,id,detail)
    }
}
