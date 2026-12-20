import Foundation
import simd
import CoreText
import CoreGraphics

private let bedMetal=rgb(0x53473b)
private let railBlack=rgb(0x343a39)
private let handrail=rgb(0x657168)
private let slateRoof=rgb(0x4f5557)

extension Mesh {
    func railwayLandscape(_ line:Railway.Line,terminal:Bool=false) {
        railwayBoard(terminal)
        railwayPortals()
        railwayBridge(line)
        permanentWay(line)
        railStation(line)
        railwayWire(line)
    }

    private func railwayBoard(_ terminal:Bool) {
        let walnut=rgb(0xad784b),bronze=rgb(0xd2a46b)
        // Keep the new end-grain on the three exposed sides only. The
        // fourth edge butts against the original 72 m board.
        box(V(0,-2.253,47),V(144.70,2.744,22.1),walnut,2)
        for (y,w,h,c):(Float,Float,Float,V) in [(-3.58,0.49,0.18,bark),(-3.34,0.38,0.052,bronze),(-1.12,0.46,0.075,bronze),(-0.93,0.55,0.24,walnut)] {
            box(V(0,y,57.99),V(144+2*w,h,w*2),c,2)
            for s:Float in [-1,1] {
                box(V(s*72,y,47),V(2*w,h,22),c,2)
                box(V(s*54.32,y,36),V(35.36+2*w,h,2*w),c,2)
            }
        }
        for x:Float in [-71,-35,35,71] {
            box(V(x,-2.2,58.375),V(0.59,2.14,0.06),bronze,7)
            for y:Float in [-2.84,-1.58] {rod(V(x,y,58.4),V(x,y,58.46),0.088,0.067,railBlack,7,8)}
        }
        // Half-metre spacing outside, one shared, continuous fifth-metre
        // edge with the village itself. Exact integer cuts at both portals.
        var axis=(-144 ... -73).map{Float($0)*0.5}
        axis+=(-180 ... 180).map{Float($0)*0.2}
        axis+=(73 ... 144).map{Float($0)*0.5}
        var cliffs=[UInt32]()
        let pitch=UInt32(axis.count)
        for row in 0...44 {
            let z=36+Float(row)*0.5
            for (col,x) in axis.enumerated() {
                let p=P(x,z),h=Railway.elevation(p)
                let dx=Railway.elevation(p+P(0.17,0))-Railway.elevation(p-P(0.17,0))
                let dz=Railway.elevation(p+P(0,0.17))-Railway.elevation(p-P(0,0.17))
                let normal=normalize(V(-dx,0.34,-dz))
                let color=V(0,0.84+0.1*normal.y,0.32+0.66*normal.y)
                let k=start
                add(V(x,h,z),normal,color,1)
                if col==0 || row==0 {continue}
                let across=abs(0.5*(axis[col-1]+x))
                if abs(across-49.75)<0.001 && abs(z-0.25-Railway.track)<=5.5 {continue}
                let a=v[Int(k-pitch-1)].p.y,b=v[Int(k-1)].p.y
                let d=v[Int(k-pitch)].p.y
                if max(abs(a-b),abs(d-h))>0.966 || max(abs(a-d),abs(b-h))>2*(x-axis[col-1]) {
                    cliffs.append(k)
                } else {
                    face(k-pitch-1,k-1,k,k-pitch)
                }
            }
        }
        // Grass projects down the y axis. Give steep cuts a separate rock
        // face using the very same corners, with a vertical texture axis.
        for k in cliffs {
            let a=v[Int(k-pitch-1)].p.xyz,b=v[Int(k-1)].p.xyz
            let c=v[Int(k)].p.xyz,d=v[Int(k-pitch)].p.xyz
            let n=normalize(cross(b-d,c-a))
            let vein=0.73+0.248*sin(a.x*0.94+a.z*0.272+a.y*0.699)
            quad(a,b,c,d,stone*vein,24,n)
        }
        func skirt(_ p:P,_ q:P,_ n:V) {
            let a=V(p.x,-1,p.y),b=V(q.x,-1,q.y)
            quad(a,b,V(q.x,Railway.elevation(q),q.y),V(p.x,Railway.elevation(p),p.y),rgb(0x765539),19,n)
        }
        for j in 1..<axis.count {
            let left=axis[j-1],right=axis[j]
            skirt(P(left,58),P(right,58),south)
            if left>=36 || right <= -36 {skirt(P(left,36),P(right,36),-south)}
        }
        for s:Float in [-1,1] {
            for j in 0..<44 {
                let z=36+0.5*Float(j)
                skirt(P(72*s,z),P(72*s,z+0.5),east*s)
            }
        }
        railwayFoliage(terminal)
    }

    private func railwayFoliage(_ terminal:Bool) {
        var plants=RNG(seed:658941)
        // Keep the close observation corridor and both station throats
        // free. The mountain skyline, not a ring over the lens, carries
        // the tallest trees.
        let trees:[P]=[P(-65,42),P(-56,46),P(-52,48),P(-61,52.5),P(60,47),
                       P(54,42),P(55,49),P(65,44),P(62,51),P(43,38),P(24,38),
                       P(18,55.8),P(-9,56.3),P(-1,55.5),P(35,55),P(47,53)]
        for p in trees {
            // Replant the cedar behind the platform clear of the new deck.
            let p=terminal && p.x == -9 ? P(28,55.4):p
            let h=Railway.elevation(p)
            let height=min(21.3-h,plants.r(4.2,7.6))
            if height>2.25 {
                if instanced {cedar(V(p.x,h-0.16,p.y),height,&plants,true)}
                else {rod(V(p.x,h-0.1,p.y),V(p.x,h+height,p.y),0.43,0.08,rgb(0x58734c),0,6)}
            }
        }
        // Veins break up the exposed mountain cuts. Keep every outcrop
        // clear of the inner arch and plant small cedars on the shoulders.
        var talus=RNG(seed:702881)
        for along:Float in [-1,1] {
            for side:Float in [-1,1] {
                for k in 0..<15 {
                    let x=(51.723+Float(k)*1.09+talus.r(-0.238,0.238))*along
                    let ledge=5.419+0.753*sin(0.611*x)
                    let z=Railway.track+side*(ledge+talus.r(-0.472,0.529))
                    let y=Railway.elevation(P(x,z))
                    let root=V(x,y,z)
                    let size=V(talus.r(0.75,1.353),talus.r(0.934,2.491),talus.r(0.596,0.883))
                    oval(root,size,stone*talus.r(0.423,1.041),24,8,0.223)
                    let shoulder=root+up*(size.y*0.893)+south*(side*size.z*0.315)
                    let shrub=V(talus.r(0.691,1.294),talus.r(0.429,0.872),talus.r(0.471,0.939))
                    foliage(shoulder,shrub,rgb(0x526236)*talus.r(0.772,1.156),8,&talus)
                    if k%3==0 {
                        let tree=V(x,y-0.113,z)
                        let height=min(21.148-y,talus.r(3.985,6.336))
                        if instanced {cedar(tree,height,&talus,true)}
                        else {rod(tree,tree+up*height,0.32,0.064,rgb(0x526d41),0,7)}
                    }
                }
            }
        }
        for _ in 0..<121 {
            let side:Float=talus.r()<0.5 ? -1:1
            let along:Float=talus.r()<0.5 ? -1:1
            let x=along*talus.r(51.5,67.1)
            let z=Railway.track+side*talus.r(5.877,side>0 ? 10.87:8.18)
            let h=talus.r(0.428,1.421)
            let rock=V(x,Railway.elevation(P(x,z)),z)
            let bush=V(1.037*h,0.837*h,0.761*h)
            let leaf=(talus.r()<0.161 ? rgb(0x96854d):rgb(0x536a36))*talus.r(0.683,1.167)
            foliage(rock+up*h*0.344,bush,leaf,8,&talus)
        }
        var groundCover=RNG(seed:154328)
        for _ in 0..<780 {
            let p=P(groundCover.r(-71.4,71.4),groundCover.r(36.6,57.3))
            if p.x >= -46 && p.x < -3 && p.y>=46.1 || abs(p.x+30)<2.08 {continue}
            if abs(p.x)<50 && abs(p.y-Railway.track)<2.4 {continue}
            if abs(p.x)>48 && abs(p.x)<51 {continue}
            if abs(p.x-Railway.creek(p.y))<1.8 {continue}
            let v=V(p.x,Railway.elevation(p),p.y)
            if p.y<39 || p.y>53 || abs(p.x)>51 {
                let h=groundCover.r(0.24,0.91)
                let points=V(h*1.12,h*0.86,h)
                let tint=groundCover.r()<0.077 ? rgb(0xa49b44):rgb(0x526a36)
                foliage(v+up*(h*0.39),points,tint,9,&groundCover)
            } else {
                let angle=groundCover.r(0,tau)
                let tint=rgb(0x708445)*groundCover.r(0.74,1.22)
                for j in 0..<5 {
                    let across=dir(angle+Float(j)*1.26)
                    blade(v,v+up*groundCover.r(0.13,0.32)+across*0.115,cross(up,across)*0.025,tint,0.014)
                }
            }
        }
        // A shallow upland seep above the irrigation catchment. The sea
        // and the village river retain their own water level and simulation.
        // Cut a continuous sheet against the sloping bed. Both ends
        // disappear below dry ground, as do the outer edges at each bend.
        let tint=rgb(0x25524a)
        for j in 0...152 {
            let z=37.75+Float(j)*0.125
            let y:Float=0.21+0.029*(z-37.75)/19
            let k=start
            for side:Float in [-1,1] {
                let x=Railway.creek(z)+side*2.387
                let n=normalize(V(0.037*cos(z*2.49+x),1,0.049*sin(z*2.33)))
                add(V(x,y,z),n,tint,109)
            }
            if j>0 {face(k-2,k,k+1,k-1)}
        }
        var grit=RNG(seed:165)
        for j in 0..<78 {
            let z=37.78+Float(j)*0.242
            for side:Float in [-1,1] {
                let p=P(Railway.creek(z)+side*grit.r(0.798,2.189),z)
                let h=grit.r(0.097,0.428)
                let root=V(p.x,Railway.elevation(p),p.y)
                oval(root,V(h,h*0.76,h*0.85),stone*grit.r(0.69,1.2),24,6,0.18)
            }
        }
        for _ in 0..<95 {
            let z=grit.r(38.71,55.36),side:Float=grit.r()<0.5 ? -1:1
            let p=P(Railway.creek(z)+side*grit.r(0.71,1.97),z)
            let v=V(p.x,Railway.elevation(p),z)
            let leaf=(grit.r()<0.147 ? rgb(0x81803b):rgb(0x4e6c32))*grit.r(0.73,1.31)
            let h=grit.r(0.154,0.48)
            for j in 0..<10 {
                let along=dir(2.397*Float(j))
                let root=v+along*grit.r(0,0.109)-up*0.043
                let tip=root+up*(h*grit.r(0.48,1.09))+along*grit.r(0.072,0.169)
                blade(root,tip,cross(up,along)*0.031,leaf,0.016)
            }
        }
    }

    private func railwayPortals() {
        let z=Railway.track,h=Railway.top
        var brick=RNG(seed:22423)
        for s:Float in [-1,1] {
            let x=s*Railway.mouth
            let spring=h+3.28
            let radius:Float=2.78
            let crown:Float=12.34
            let rear=Railway.lining*s
            let soot=rgb(0x343337)
            let wall=rgb(0x7d6553)
            let limestone=rgb(0xb6aa95)
            let inside=rgb(0x130f0e)
            // The bore has a true curved intrados, a black inner end and
            // a separate voussoir ring over the recessed brick face.
            func vault(_ fraction:Float,_ gap:Float,_ recess:Float)->V {
                let angle=fraction*Float.pi
                return V(x+recess*s,spring+sin(angle)*(radius+gap),z+cos(angle)*(radius+gap))
            }
            for q in 0..<34 {
                let a=Float(q)/34,b=Float(q+1)/34
                let l=vault(a,0,-0.24),r=vault(b,0,-0.24)
                let n=normalize(V(0,spring-l.y,z-l.z))
                quad(l,r,V(rear,r.y,r.z),V(rear,l.y,l.z),soot,7,n)
                let m=vault(a,0,-0.03),k=vault(b,0,-0.03)
                quad(m,k,V(k.x,crown,k.z),V(m.x,crown,m.z),wall,228,-east*s)
                let t:Float=q==16 || q==17 ? 0.67:0.53
                let lo=vault(a+0.0005,0,-0.28),hi=vault(b-0.0005,0,-0.28)
                let cap=vault(b-0.0005,t,-0.28),edge=vault(a+0.0005,t,-0.28)
                quad(lo,hi,cap,edge,limestone*brick.r(0.81,1.14),228,-east*s)
                quad(edge,cap,cap+east*(0.248*s),edge+east*(0.248*s),limestone,228,-n)
            }
            for side:Float in [-1,1] {
                let y=(h-0.5+spring)*0.5
                box(V((x+rear)*0.5,y,z+side*(radius+0.1)),V(17.3,spring-h+0.5,0.2),inside)
                let flank=z+side*(radius+1.52)
                box(V(x+0.68*s,6.28,flank),V(1.42,12.12,3.04),wall,228)
                for j in 0..<20 {
                    let top=crown-0.32-Float(j)*0.61
                    for i in 0..<4 {
                        let odd=j%2==1
                        if !odd && i==3 {break}
                        let end=odd && (i==0 || i==3)
                        let shift=odd ? (i==0 ? 0.25:i==3 ? 2.75:Float(i)):Float(i)+0.5
                        let size=(end ? Float(0.5):1)*1.01
                        box(V(x-0.079*s,top,z+side*(radius+1.01*shift)),V(0.125,0.586,size-0.015),wall*brick.r(0.84,1.24),228)
                    }
                }
                for i in 0..<7 {
                    box(V(x-0.18*s,spring-0.27-0.552*Float(i),z+side*(radius+0.274)),V(0.24,0.539,0.574),limestone,228)
                }
                box(V(x-0.26*s,spring-0.126,z+side*(radius+0.29)),V(0.27,0.22,0.68),limestone,228)
                box(V(x-0.33*s,7.06,z+side*5.08),V(0.61,10.8,0.72),wall,228)
                box(V(x-0.347*s,crown+0.184,z+side*5.08),V(0.701,0.271,0.793),wall,228)
                box(V(x-0.35*s,crown+0.46,z+side*5.08),V(0.83,0.3,0.94),limestone,228)
            }
            // Close the exposed face between the arch cap and the ridge.
            for row in 0..<23 {
                let a:Float=39.5+Float(row)*0.5,b=a+0.5
                let lo=V(x,crown,a),hi=V(x,crown,b)
                let l=V(x,Railway.elevation(P(x,a)),a)
                let h=V(x,Railway.elevation(P(x,b)),b)
                quad(lo,hi,h,l,stone,24,-east*s)
            }
            let outward = -east*s
            let cap=V(x-0.13*s,crown,z)
            box(cap,V(0.67,0.26,11.72),limestone,228)
            let tablet=cap+outward*0.17-up*0.517
            box(tablet,V(0.141,0.829,2.881),limestone,228)
            box(tablet+outward*0.078,V(0.028,0.702,2.73),railBlack,7)
            railLettering(s>0 ? "東山隧道":"西山隧道",tablet+outward*0.098,P(2.511,0.537),outward,rgb(0xe9d397))
            // Retaining walls fan out beyond the pilasters. Each step
            // returns into the earth, with a pale weather cap on top.
            for side:Float in [-1,1] {
                let start=V(x,0,z+side*5.379)
                let axis=normalize(outward*2.418+south*(side*2.293))
                let span=normalize(cross(up,axis))
                for j in 0..<9 {
                    let p=start+axis*(Float(j)*0.362+0.18)
                    let height=10.407-1.083*Float(j)
                    block(p+up*(height*0.5),axis*0.181,up*(height*0.5),span*0.315,wall*brick.r(0.81,1.13),228)
                    block(p+up*(height+0.124),axis*0.203,up*0.119,span*0.406,limestone,228)
                }
            }
            box(V(rear-0.63*s,8.08,z),V(0.14,7.14,5.74),rgb(0x08090a))
        }
    }

    private func railwayBridge(_ line:Railway.Line) {
        let z=Railway.track,y=Railway.top
        let paint=rgb(line.steam ? 0x564938:line.express ? 0x426760:0x763d2e)
        let shadows=paint*0.69
        let highlight=paint*1.24
        let bolt=rgb(0x655950)
        var masonry=RNG(seed:51234)
        // Two abutments with stepped returns and a pair of bearings at
        // each end. Cross-girders support the longitudinals under the ties.
        for d:Float in [-1,1] {
            let end=7+10*d
            box(V(end+d*0.42,2.25,z),V(1.15,4.35,6.65),stone*0.68,24)
            for row in 0..<10 {
                let center=0.488+Float(row)*0.402
                for i in 0..<8 {
                    let odd=row%2==0
                    if !odd && i==7 {break}
                    let half=odd && (i==0 || i==7)
                    let offset=odd ? (i==0 ? -3.25:i==7 ? 3.25:Float(i)-3.5):Float(i)-3
                    let size=(half ? Float(0.5):1)*0.94-0.012
                    box(V(end-d*0.22,center,z+0.94*offset),V(0.34,0.385,size),stone*masonry.r(0.76,1.14),24)
                }
                for side:Float in [-1,1] {
                    let width=0.87+0.39*Float(10-row)
                    let leave=end+d*(0.5*width-0.27)
                    box(V(leave,center,z+side*3.34),V(width,0.391,0.44),stone*masonry.r(0.74,1.1),24)
                }
            }
            box(V(end,4.48,z),V(1.19,0.29,6.91),stone*1.12,168)
            for side:Float in [-1,1] {
                let b=V(end-d*0.24,4.693,z+side*1.94)
                box(b,V(0.51,0.121,0.53),railBlack,7)
                rod(b-south*0.299+up*0.087,b+south*0.299+up*0.087,0.084,0.084,bolt,7,9)
            }
        }
        // A deck truss. Keep the longitudinal tension chords below the
        // running rail so the wheel contact remains visible from the side.
        let base=y-0.381,low=base-1.81
        for s:Float in [-1,1] {
            let u=z+1.94*s
            let outside=u+0.158*s
            let finish=V(7,base,u)
            for h:Float in [base,low] {
                let high=h==base
                let l:Float=high ? 19.6:15.6
                box(V(7,h,u),V(l,0.243,0.12),paint,7)
                for v:Float in [-1,1] {
                    box(V(7,h+0.119*v,u),V(l,0.038,0.29),v>0 ? highlight:shadows,7)
                }
            }
            for i in 0...10 {
                let a=Float(i)*1.946-2.73
                let upper=V(a,base,u)
                if i>0 && i<10 {
                    let lower=V(a,low,u)
                    box((upper+lower)*0.5,V(0.129,base-low,0.179),paint,7)
                    if i<9 {
                        let brace=V(1.946,0,0)
                        let inner=i<5 ? lower+brace:lower
                        let outer=i<5 ? upper:upper+brace
                        let b=outer-inner
                        block((outer+inner)*0.5,b*0.505,normalize(cross(b,south))*0.061,south*0.11,paint,7)
                    }
                    box(lower+south*(s*0.127),V(0.418,0.379,0.053),highlight,7)
                    for v:Float in [-1,1] {
                        for k:Float in [-1,1] {
                            let p=V(a+v*0.14,low+k*0.129,outside)
                            rod(p,p+south*(s*0.022),0.029,0.021,bolt,7,5)
                        }
                    }
                } else {
                    let b=V(i==0 ? 1.946:-1.946,low-base,0)
                    block(upper+b*0.5,b*0.512,normalize(cross(b,south))*0.104,south*0.136,paint,7)
                }
                box(upper+south*(s*0.127),V(0.407,0.353,0.049),paint*1.13,7)
                for v:Float in [-1,1] {
                    for k:Float in [-1,1] {
                        let p=V(a+v*0.139,base+k*0.127,outside)
                        rod(p,p+south*(s*0.022),0.029,0.021,bolt,7,5)
                    }
                }
                box(upper+up*0.532,V(0.055,0.98,0.055),railBlack,7)
                if i<10 {
                    for h:Float in [0.52,0.995] {
                        rod(upper+up*h,upper+V(1.948,h,0),0.022,0.022,handrail,7,6)
                    }
                }
            }
            for i in 0..<5 {
                let h:Float=0.211
                box(finish+V(0,0.10,-s*(0.251+h*Float(i))),V(19.60,0.074,h-0.01),timber,2)
            }
            let longitudinal=z+line.rail*s
            box(V(7,base-0.147,longitudinal),V(20.1,0.47,0.13),paint,7)
            for dy:Float in [0.063,-0.357] {
                box(V(7,base+dy,longitudinal),V(20.1,0.052,0.271),highlight,7)
            }
        }
        for i in 0...10 {
            let x=Float(i)*1.946-2.73
            box(V(x,base-0.18,z),V(0.218,0.38,3.93),shadows,7)
            if i>0 && i<10 {
                box(V(x,low,z),V(0.181,0.133,3.934),shadows,7)
                if i<9 {
                    let a=V(x,low,z-1.91),b=V(x+1.946,low,z+1.91)
                    block((a+b)*0.5,(b-a)*0.5,up*0.051,normalize(cross(up,b-a))*0.052,shadows,7)
                }
            }
        }
    }

    private func permanentWay(_ line:Railway.Line) {
        let height=Railway.top,z=Railway.track
        // The running rail continues inside each bore. Only the shoulders
        // and ballast stop at the deck bridge. Tie seats line up to a mm.
        for (a,b):(Float,Float) in [(-66.6,-3),(17,66.6)] {
            let base=height-0.45,crest=height-0.232
            let gravel=rgb(line.express ? 0x857f78:0x63564a)
            quad(V(a,crest,z-1.39),V(a,crest,z+1.39),V(b,crest,z+1.39),V(b,crest,z-1.39),gravel,3,up)
            for s:Float in [-1,1] {
                let inner=z+s*1.39,outer=z+s*2.07
                quad(V(a,crest,inner),V(b,crest,inner),V(b,base,outer),V(a,base,outer),gravel,3,normalize(V(0,0.68,0.218*s)))
            }
        }
        var r=RNG(seed:117)
        let width:Float=line.express ? 2.52:2.13
        for j in -109...109 {
            let x=Float(j)*0.606
            let span=Railway.bridge.contains(x)
            let concrete=line.express && !span
            let color=concrete ? rgb(0xa4a29b):rgb(0x5b4532)
            let tie=V(x,height-0.223,z)
            let visible=abs(x)<50.8
            box(tie,V(0.228,0.134,width),color*r.r(0.88,1.12),concrete ? 7:2)
            if !visible {continue}
            for s:Float in [-1,1] {
                let fixed=tie+V(0,0.074,s*line.rail)
                box(fixed,V(0.176,0.014,0.236),bedMetal,7)
                for t:Float in [-1,1] {
                    let point=fixed+south*(t*0.087)
                    box(point+up*0.013,V(0.07,0.028,0.036),railBlack,7)
                    let down=point+up*0.027
                    rod(down,down+up*0.019,0.0192,0.0171,bedMetal,7,6)
                }
            }
        }
        for s:Float in [-1,1] {
            let u=z+line.rail*s
            // Head, web and broad foot. The flange runs on the inner side.
            box(V(0,height-0.1465,u),V(133,0.019,0.132),bedMetal,7)
            box(V(0,height-0.091,u),V(133,0.092,0.021),bedMetal,7)
            extrusion(V(0,height-0.0225,u),east*66.5,up*0.0225,south*(line.head*0.5),0.005,rgb(0x929794),112,2)
            let guardZ=z+s*(line.rail-0.225)
            box(V(7,height-0.096,guardZ),V(21.61,0.121,0.061),bedMetal,7)
            for d:Float in [-1,1] {
                let a=V(7+d*10.78,height-0.096,guardZ)
                let b=a+V(d*1.73,0,-s*(line.rail-0.317))
                block((a+b)*0.5,(b-a)*0.5,up*0.06,normalize(cross(b-a,up))*0.03,bedMetal,7)
            }
        }
        for _ in 0..<970 {
            let x=r.r(-50,50)
            if Railway.bridge.contains(x) {continue}
            let offset=r.r(1.11,1.94)*(r.r()<0.5 ? 1:-1)
            if x > -44 && x < -4 && offset>line.lip {continue}
            let h=height-0.241-max(0,abs(offset)-1.39)*0.32
            let p=V(x,h,z+offset)
            let size=r.r(0.027,0.075)
            // Angular granite chips along the two shoulders.
            let a=p+V(-size,0,-size*0.55),b=p+V(0,size*0.82,0)
            let c=p+V(size*0.73,0,size*0.55),d=p+V(size*0.81,0,-size)
            let k=start
            let tint=rgb(0x918880)*r.r(0.57,1.27)
            for pt in [a,b,c,d] {add(pt,normalize(pt-p+up*size),tint,7)}
            i += [k,k+1,k+2,k+3,k+1,k+2,k+1,k+3,k]
        }
    }

    private func railStation(_ line:Railway.Line) {
        let y=Railway.top+line.floor-0.019
        let z=Railway.track+line.lip
        let depth:Float=50.87-z
        let center=V(-24,y,z+depth*0.5)
        let wood=rgb(0x88644b),paint=rgb(0x425849),rock=rgb(0x888579)
        let stonework=line.express ? rgb(0xb6b3aa):rgb(0x918b7e)
        let concrete=rgb(0x7b7a73)
        let deck=line.steam ? wood:stonework
        let trim=line.steam ? timber:concrete
        let lip=line.express ? rgb(0xe8b246):rgb(0xe6d6b8)
        // A real underpass with a 3 m clear span, daylight visible at
        // both ends. The slope is cut by elevation(), not left inside it.
        let passage=V(-30,0.59,45.47)
        box(passage,V(3.61,0.14,18.93),stonework,24)
        box(V(-30,4.465,46.58),V(4.42,0.683,8.93),concrete,168)
        for s:Float in [-1,1] {
            let wall=passage+V(s*1.59,1.719,1.43)
            box(wall,V(0.36,3.75,8.46),rock,24)
            for j in 0..<21 {
                let along=36.32+Float(j)*0.754
                let height=max(0.42,min(4.11,Railway.elevation(P(-30+2*s,along))))-0.48
                box(V(wall.x,0.509+height*0.5,along),V(0.427,max(0.21,height),0.739),stonework,24)
            }
            for i in 0..<5 {
                let step=V(-30,1.046+0.737*Float(i),42.29)
                box(step+east*(s*1.79),V(0.88,0.718,0.74),rock,168)
            }
            box(V(-30+s*0.76,4.162,42.11),V(1.54,0.21,0.58),stonework,168)
            box(V(-30+1.21*s,0.713,45.45),V(0.18,0.172,18.4),stonework,168)
        }
        for j in 0..<8 {
            let location=V(-30,4.07,42.44+1.174*Float(j))
            box(location,V(3.07,0.17,0.163),railBlack,7)
        }
        // Walk up beside the rear platform wall. Its top landing is at the
        // same height as the station hall and the train doors.
        let n=34,rise=(y-0.66)/Float(n)
        let step:Float=0.308
        let first:Float = -28.41
        for j in 0..<n {
            let x=first+(Float(j)+0.5)*step
            let h=rise*Float(j+1)
            box(V(x,0.55+h*0.5,54.24),V(step+0.003,h+0.18,2.62),rock,24)
            box(V(x,h+0.63,54.24),V(step-0.004,0.06,2.67),stonework,168)
        }
        for s:Float in [-1,1] {
            let a=V(first,1.674,54.24+s*1.26)
            let b=a+V(step*Float(n),rise*Float(n),0)
            rod(a,b,0.041,0.041,paint,7,8)
            for j in 0...9 {
                let h=a+(b-a)*(Float(j)/9)
                rod(h-up*1.14,h,0.042,0.042,paint,7,6)
            }
        }
        let last=first+Float(n)*step
        box(V(last+1.64,y-0.29,53.2),V(3.28,0.58,4.83),stonework,24)
        box(V(last+1.62,y*0.5,53.2),V(3.14,y,4.41),rock,24)
        // Platform risers, kerbs, edging and tactile warning strip.
        box(center-up*0.778,V(40,1.39,depth),rock,24)
        for j in 0..<50 {
            let x=Float(j)*0.8-43.6
            let tone=1+0.081*sin(Float(j)*32.1)
            box(V(x,y-0.053,z+depth*0.5),V(0.793,0.106,depth),deck*tone,line.steam ? 2:7)
            box(V(x,y-0.101,z+0.047),V(0.789,0.192,0.094),trim*tone,line.steam ? 2:168)
            box(V(x,y+0.004,z+0.22),V(0.796,0.009,0.092),lip,7)
            if line.express {
                box(V(x,y+0.006,z+0.71),V(0.787,0.012,0.309),lip*0.83,7)
                for k in 0..<10 {
                    let a=x+(Float(k)-4.5)*0.075
                    for row in 0..<3 {
                        let t=V(a,y+0.009,z+0.61+0.094*Float(row))
                        rod(t,t+up*0.008,0.021,0.014,lip,7,5)
                    }
                }
            }
            if j%4==0 {
                box(V(x,y-0.81,z+0.049),V(0.183,1.34,0.147),railBlack,7)
                box(V(x,y-0.372,50.79),V(0.154,0.84,0.17),trim,7)
            }
        }
        // A narrow veranda below the station facade, set back clear of the
        // village-facing camera. Keep the centre free for the stair landing.
        box(V(Railway.hall.x,y-0.18,54.09),V(12.53,0.36,6.55),deck,line.steam ? 2:7)
        for a:Float in [-43.73,-39.98,-36.06,-31.86] {
            for b:Float in [51.36,56.34] {
                let height=y-Railway.elevation(P(a,b))
                box(V(a,y-height*0.5-0.14,b),V(0.452,height+0.12,0.451),concrete,168)
                box(V(a,y-0.42,b),V(0.632,0.3,0.644),trim,7)
            }
        }
        for (i,j):(Float,Float) in [(-44,-39.03),(-36.47,-17.95),(-14.61,-4)] {
            let n=max(1,Int((j-i)/1.78))
            for k in 0...n {
                let x=i+Float(k)*(j-i)/Float(n)
                box(V(x,y+0.52,50.69),V(0.071,1.12,0.07),paint,7)
            }
            for h:Float in [0.42,0.991] {
                box(V((i+j)*0.5,y+h,50.69),V(j-i,0.072,0.077),paint,7)
            }
        }
        // The station stands on a raised foundation. Guard the rear
        // veranda and stair landing, but keep both boarding aisles open.
        func fence(_ a:P,_ b:P) {
            let delta=b-a
            let n=max(1,Int(ceil(length(delta)/1.671)))
            let p=V(a.x,y,a.y),q=V(b.x,y,b.y)
            for j in 0...n {
                let foot=p+(q-p)*(Float(j)/Float(n))
                box(foot+up*0.509,V(0.063,1.086,0.064),paint,7)
            }
            for h:Float in [0.422,1.022] {
                rod(p+up*h,q+up*h,0.038,0.038,paint,7,7)
            }
        }
        for x:Float in [-43.926,-4.074] {
            fence(P(x,z+0.574),P(x,50.676))
        }
        for x:Float in [-43.926,-31.591] {
            fence(P(x,50.778),P(x,57.276))
        }
        fence(P(-43.926,57.276),P(-31.591,57.276))
        fence(P(-17.899,50.727),P(-17.899,52.976))
        fence(P(-14.731,50.727),P(-14.731,55.539))
        fence(P(-17.901,55.539),P(-14.731,55.539))
        railwayHouse(y,line)
        railwayFurnishings(y,line)
    }

    private func railwayHouse(_ y:Float,_ line:Railway.Line) {
        let wood=rgb(0x865232),frame=rgb(0x553827),plaster=rgb(0xe1d6b5)
        let glass=rgb(0x384d52),door=rgb(0x2f5048),ridge=rgb(0x384340)
        let black=rgb(0x291c15),cream=rgb(0xeee6cf)
        let x=Railway.hall.x,z=Railway.hall.y
        let level=y+1.55
        let roofY=y+3.02
        // The ticket hall is open front-to-back in the centre. Shutter
        // boards replace its lit windows when the line stops operating.
        for s:Float in [-1,1] {
            let near=z+1.578*s
            box(V(x+s*4.89,level,z),V(0.153,3.15,3.31),plaster,7)
            for side:Float in [-1,1] {
                let b=V(x+side*3.012,level,near)
                box(b,V(3.69,3.05,0.12),plaster,7)
                for k in 0..<11 {
                    let head=b+V(Float(k-5)*0.315,0,s*0.062)
                    box(head-up*1.13,V(0.306,0.896,0.061),wood,2)
                }
                let opening=b+V(0,0.081,s*0.085)
                box(opening,V(2.92,1.359,0.11),frame,2)
                for k in 0..<5 {
                    let a=opening+V(Float(k-2)*0.558,0,s*0.063)
                    if line.closed {
                        box(a,V(0.554,1.204,0.078),wood,2)
                    } else {
                        box(a,V(0.529,1.211,0.022),glass,109)
                        box(a+south*(s*0.029),V(0.037,1.225,0.041),door)
                        box(a+V(0,0.203,0.027*s),V(0.546,0.042,0.032),frame,2)
                    }
                }
                box(opening+V(0,-0.694,s*0.164),V(3.02,0.103,0.449),wood,2)
                box(V(x+side*1.095,level,near+0.083*s),V(0.18,3.12,0.24),door,7)
                box(V(x+side*4.895,level,near+0.084*s),V(0.191,3.12,0.231),door,7)
            }
            if line.closed {
                box(V(x,level,near),V(2.012,3.178,0.176),frame,2)
                for q:Float in [-1,1] {
                    let beam=V(1.01*q,0.97,0)
                    block(V(x,level,near+0.172*s),beam,normalize(cross(south,beam))*0.085,south*0.034,wood,2)
                }
            }
            box(V(x,roofY-0.115,near+0.122*s),V(10.1,0.3,0.242),frame,2)
            let sign=V(x,y+2.701,z+s*1.814)
            box(sign,V(2.32,0.62,0.124),wood,2)
            box(sign+south*(s*0.079),V(2.208,0.524,0.047),cream,7)
            railwayLabel("山あい駅",sign+south*(s*0.107),P(1.82,0.404),s,black)
            // Slate ridges, fascia, tile rolls and rafters.
            let slope=V(0,-0.588,1.034*s)
            let normal=normalize(V(0,1.034,0.588*s))
            let ridgeTop=V(x,roofY+1.134,z)
            let center=ridgeTop+slope
            block(center,east*5.53,normal*0.107,slope,slateRoof,56)
            box(center+slope,V(11.16,0.199,0.137),wood,2)
            for j in 0..<46 {
                let offset=east*(Float(j)*0.24-5.41)
                let a=ridgeTop+normal*0.099+offset
                rod(a,a+slope*2.032,0.061,0.067,slateRoof,56,6)
                if j%3==0 {
                    block(center+offset-normal*0.165,east*0.075,normal*0.091,slope,frame,2)
                }
            }
            for j in 1...8 {
                box(ridgeTop+slope*(Float(j)*0.247)+normal*0.127,V(11.07,0.027,0.036),ridge,56)
            }
            let end=V(x+s*4.91,roofY,z)
            // Two triangles below the gable.
            for edge:Float in [-1,1] {
                let k=start
                for p in [end,end+up*1.126,end+south*(1.788*edge)] {add(p,east*s,plaster,7)}
                i += [k,k+1,k+2]
            }
            box(end+up*0.547,V(0.144,1.15,0.144),frame,2)
        }
        box(V(x,roofY+1.207,z),V(11.24,0.219,0.267),ridge,56)
        // Interior partitions and the ticket window.
        for s:Float in [-1,1] {
            let wall=V(x+s*1.134,level,z-s*0.816)
            box(wall-up*0.972,V(0.144,1.142,1.512),frame,2)
            box(wall+up*0.342,V(0.113,1.49,1.512),plaster,7)
            box(wall-up*0.237-south*(0.051*s),V(0.169,0.95,0.805),black,7)
            box(wall+V(0,-0.713,-0.051*s),V(0.512,0.074,1.096),wood,2)
            box(V(x+s*1.134,level+1.148,z),V(0.144,0.741,3.146),plaster,7)
            box(V(x+s*1.134,level,z+s*1.426),V(0.144,3.02,0.274),frame,2)
        }
    }

    func railwayLabel(_ text:String,_ at:V,_ size:P,_ side:Float,_ color:V,_ material:Float=0) {
        railLettering(text,at,size,south*side,color,material)
    }
    func railLettering(_ text:String,_ at:V,_ size:P,_ normal:V,_ color:V,_ material:Float=0) {
        guard let letters=railInk[text] else {return}
        let spacing=min(size.x/letters.size.x,size.y/letters.size.y)
        let along=cross(up,normal)*spacing,down=up*(-spacing)
        let start=at-(along*letters.size.x+down*letters.size.y)*0.5
        func xy(_ point:P)->V {start+along*point.x+down*point.y}
        for s in letters.spans {
            quad(xy(s.a),xy(s.b),xy(s.c),xy(s.d),color,material,normal)
        }
    }

    private func railwayFurnishings(_ y:Float,_ line:Railway.Line) {
        let bronze=rgb(0x836037),black=rgb(0x262f2c),cream=rgb(0xf3ecce)
        let body=rgb(line.express ? 0x396d68:0x493e33)
        let shade=rgb(0x7f9486)
        let z=Railway.track
        // The clock and the bilingual place name are opposite the platform,
        // so passengers and signs remain unobstructed during a stop.
        let board=V(-23,y+1.87,z-2.73)
        let pine=rgb(0x225146),rust=rgb(0xa94e32)
        for dx:Float in [-1.08,1.08] {
            box(board+V(dx,-1.28,0),V(0.098,3.85,0.124),body,7)
        }
        box(board,V(3.01,1.149,0.119),body,7)
        let name=board+south*0.073
        box(name,V(2.901,1.048,0.023),cream,7)
        box(name+V(0,-0.444,0.013),V(2.9,0.141,0.009),line.closed ? rust:pine,7)
        railwayLabel("山あい",name+V(0,0.242,0.017),P(2.17,0.488),1,black)
        railwayLabel("YAMAAI",name+V(0,-0.176,0.017),P(1.22,0.227),1,pine)
        let center=V(-26.32,y+2.021,z-2.58)
        box(center-up*1.22,V(0.102,3.94,0.142),body,7)
        rod(center-south*0.13,center+south*0.082,0.524,0.524,bronze,7,36)
        rod(center+south*0.086,center+south*0.121,0.463,0.466,cream,7,36)
        for i in 0..<60 {
            let angle=Float(i)*tau/60
            let r=V(sin(angle),cos(angle),0)
            let tick=i%5==0
            let p=center+r*(tick ? 0.377:0.409)+south*0.13
            block(p,normalize(cross(r,south))*(tick ? 0.017:0.005),r*(tick ? 0.051:0.017),south*0.008,black)
        }
        for x:Float in [-41.67,-32.16,-12.4,-5.41] {
            let mast=V(x,y,z-2.81)
            let metal=line.express ? handrail:bronze
            rod(mast-up*2.4,mast+up*3.43,0.072,0.048,metal,7,9)
            rod(mast-up*2.4,mast+up*0.39,0.137,0.093,railBlack,7,8)
            let lantern=mast+V(0,3.19,0.408)
            rod(mast+up*3.404,lantern+up*0.218,0.038,0.039,metal,7,8)
            rod(lantern+up*0.186,lantern+up*0.298,0.284,0.084,body,7,12)
            let light=rgb(line.express ? 0xe5f1e6:0xfbdca2)
            rod(lantern-up*0.129,lantern+up*0.18,0.112,0.163,line.closed ? shade:light,line.closed ? 7:110,10)
            rod(lantern-up*0.151,lantern-up*0.106,0.143,0.151,metal,7,12)
        }
        // Keep the shades ahead of the rear handrail and above the
        // landing, with a clear view between the station and the train.
        for j in -2...2 {
            let x=Float(j)*9-24
            let lamp=V(x,y+4.456,49.71)
            let pole=V(x,y+5.359,52.981)
            let ground=V(x,min(y,Railway.elevation(P(x,pole.z))-0.14),pole.z)
            let paint=line.express ? handrail:body
            let foot=line.express ? railBlack:timber
            let edge=V(x,pole.y,49.598)
            rod(ground,pole+up*0.142,0.104,0.072,foot,line.express ? 7:2,10)
            rod(pole-up*0.097,pole+up*0.081,0.113,0.103,paint,7,9)
            rod(pole,edge,0.073,0.043,paint,7,9)
            rod(pole-up*0.954,pole-south*1.89,0.041,0.038,paint,7,8)
            rod(pole-up*1.038,pole-up*0.938,0.091,0.093,paint,7,9)
            rod(lamp+up*0.181,lamp+up*0.923,0.042,0.041,paint,7,8)
            rod(lamp+up*0.081,lamp+up*0.264,0.324,0.093,body,7,15)
            let light=line.express ? rgb(0xf2f1e7):rgb(0xfddea2)
            oval(lamp,V(0.158,0.18,0.158),line.closed ? shade:light,line.closed ? 7:110,12)
            rod(lamp-up*0.177,lamp-up*0.142,0.088,0.103,paint,7,9)
        }
        for x:Float in [-40.14,-9.4] {
            let bench=V(x,y,49.85)
            for a:Float in [-0.883,0.883] {
                for s:Float in [-1,1] {
                    box(bench+V(a,s>0 ? 0.479:0.228,s*0.211),V(0.081,s>0 ? 0.967:0.455,0.081),railBlack,7)
                }
                box(bench+V(a,0.412,0),V(0.098,0.092,0.565),body,7)
            }
            for j in 0..<4 {
                let board=rgb(0x9a623b)
                box(bench+V(0,0.474,Float(j)*0.141-0.206),V(2.404,0.046,0.129),board,2)
                if j<3 {
                    box(bench+V(0,0.621+0.13*Float(j),0.172),V(2.404,0.106,0.046),board,2)
                }
            }
        }
        // Two different physical situations: locked boarding points, then
        // spare sleepers, bracing and the limited reopening.
        if line.closed || line.recovery {
            let onWall=V(-23,y+1.196,z+1.87)
            let sign=V(2.184,0.673,0.126)
            let label=line.closed ? "旅客運休":"徐行"
            let color=line.closed ? rust:bronze
            if line.closed {
                for q:Float in [-1,1] {
                    let foot=onWall+V(0.891*q,-1.19,0)
                    box(foot+up*0.614,V(0.099,1.24,0.104),body,2)
                    box(foot+up*0.066,V(0.128,0.129,0.672),body,2)
                }
                box(onWall,sign,cream,7)
                railwayLabel(label,onWall+south*0.071,P(1.908,0.497),1,color)
                for j in 0..<5 {
                    let x=Float(j-2)*3.7-23.0
                    box(V(x,y+0.48,z+1.82),V(3.684,0.167,0.12),rust,7)
                    box(V(x,y+0.465,z+1.82),V(0.123,0.98,0.141),timber,2)
                    for k in 0..<7 {
                        let p=V(x+(Float(k)-3)*0.521,y+0.48,z+1.89)
                        block(p,V(0.092,0,0),V(0.077,0.08,0),south*0.011,cream,7)
                    }
                }
            } else {
                let site=V(-8.24,y+1.114,z-2.52)
                box(site,sign*0.71,cream,7)
                box(site-up*1.005,V(0.124,2.08,0.103),timber,2)
                railwayLabel(label,site+south*0.057,P(1.28,0.36),1,color)
            }
            for j in 0..<4 {
                for k in 0..<(4-j/2) {
                    let pile=V(-34.0,y+0.087+0.171*Float(j),z+2.19+0.24*Float(k))
                    box(pile,V(2.217,0.167,0.232),timber*(0.92+0.07*Float(j)),2)
                }
            }
        }
    }

    private func railwayWire(_ line:Railway.Line) {
        guard line.powered else {return}
        let z=Railway.track
        let copper=rgb(0x615044),white=rgb(0xd4d2bd)
        let support=rgb(0x515754),porcelain=rgb(0xa6b7a8)
        let black=rgb(0x393f39),brown=rgb(0x6a4a30)
        func contact(_ x:Float)->V {
            let p=Railway.contact(x,line)
            return V(x,Railway.top+p.x+0.012,z+p.y)
        }
        // The portal vault itself supports the last spans. Stay off the
        // truss and leave the edge of the station clear for passengers.
        for j in 1..<(Railway.posts.count-1) {
            let x=Float(Railway.posts[j])
            let point=contact(x)
            let repaired=(line.recovery || line.closed) && x == -18
            let metal=line.express || repaired
            let head=V(x,point.y+(line.express ? 1.389:0.589),z-2.45)
            let foot=V(x,Railway.top-2.13,head.z)
            let elbow=head-up*0.26
            let tip=V(x,elbow.y,z+0.36)
            let stem=V(x,elbow.y,point.z)
            box(foot-up*0.79,V(0.537,3.02,0.684),bedMetal,24)
            rod(foot,head,metal ? 0.158:0.146,0.092,metal ? handrail:timber,metal ? 7:2,10)
            rod(foot,foot+up*1.57,0.208,0.193,railBlack,7,10)
            rod(head-up*0.082,head+up*0.037,0.103,0.087,black,7,10)
            for q in 0..<2 {
                let ring=elbow-up*Float(q)*1.147
                rod(ring-up*0.072,ring+up*0.072,0.142,0.142,railBlack,7,10)
            }
            if repaired {
                let a=foot+V(-0.74,0,-0.14)
                rod(a,head-up*0.819,0.118,0.072,brown,2,8)
                for y in 0..<4 {
                    let b=head-up*(Float(y)*0.09+0.914)
                    rod(b,b+up*0.056,0.177,0.176,railBlack,7,10)
                }
            }
            box((elbow+tip)*0.5,V(0.088,0.116,tip.z-elbow.z+0.21),metal ? support:brown,metal ? 7:2)
            rod(elbow-up*1.147,tip-south*0.51,0.043,0.046,support,7,7)
            if line.express {
                let anchor=V(x,point.y+0.27,elbow.z)
                let steady=anchor+V(0,-0.129,1.785)
                rod(anchor,steady,0.034,0.027,support,7,7)
                rod(steady,point,0.025,0.02,railBlack,7,7)
                for j in 0...5 {
                    let p=elbow+south*(0.336+0.061*Float(j))
                    rod(p,p+south*0.048,0.121,0.071,porcelain,7,8)
                }
            }
            let low=point+up*(line.express ? 0.93:0)
            rod(low,stem,0.021,0.025,support,7,8)
            for j in 0...2 {
                let p=stem-up*(0.079+0.047*Float(j))
                rod(p,p+up*0.037,0.082,0.047,white,7,9)
            }
        }
        for j in 1..<Railway.posts.count {
            let a=Float(Railway.posts[j-1]),b=Float(Railway.posts[j])
            func wire(_ fraction:Float)->(V,V) {
                var p=contact(a+(b-a)*fraction)
                let bow=4*fraction*(1-fraction)
                if line.closed && a == -18 {p.y-=1.365*bow}
                let messenger=p+up*(0.93-0.518*bow)
                return (p,messenger)
            }
            var (start,above)=wire(0)
            for k in 1...10 {
                let (end,higher)=wire(Float(k)*0.1)
                rod(start,end,0.012,0.012,copper,7,5)
                if line.express {
                    rod(above,higher,0.009,0.009,black,7,5)
                    if k%2==0 && k<10 {rod(end,higher,0.006,0.006,support,7,4)}
                }
                start=end;above=higher
            }
        }
        for s:Float in [-1,1] {
            let point=contact(s*Railway.mouth)
            rod(point,point+east*(s*16.25),0.012,0.012,copper,7,5)
            rod(point,point+up*1.02,0.025,0.021,support,7,7)
        }
    }
}

// Tessellate the original outlines once, separately for each letter. A
// station board can occupy the entire window, so a mask sampled at sign-
// making scale would show stairsteps on the kana. Intersect each horizontal
// band with the flattened outline using the nonzero winding rule. Horizontal
// edges only terminate bands; the two end points of every cut are retained.
private struct RailType {
    struct Strip {
        let a,b,c,d:P
    }
    struct Edge {
        let a,b:P
        var wind:Int {a.y<b.y ? 1:-1}
        func x(_ y:Float)->Float {
            if y==a.y {return a.x}
            if y==b.y {return b.x}
            return a.x+(b.x-a.x)*((y-a.y)/(b.y-a.y))
        }
    }
    let size:P
    let spans:[Strip]

    private static func glyph(_ path:CGPath,_ origin:P,_ tolerance:Float)->[Strip] {
        var edges=[Edge]()
        var cursor=P.zero,first=P.zero
        func draw(_ p:P) {
            if cursor.y != p.y {edges.append(Edge(a:cursor,b:p))}
            cursor=p
        }
        func curve(_ a:P,_ b:P,_ c:P,_ d:P,_ level:Int=0) {
            let u=b-(a*2+d)/3,v=c-(a+d*2)/3
            if level>=9 || max(dot(u,u),dot(v,v))<=tolerance*tolerance {
                draw(d)
                return
            }
            let ab=(a+b)*0.5,bc=(b+c)*0.5,cd=(c+d)*0.5
            let s=(ab+bc)*0.5,t=(bc+cd)*0.5,m=(s+t)*0.5
            curve(a,ab,s,m,level+1)
            curve(m,t,cd,d,level+1)
        }
        path.applyWithBlock { e in
            let op=e.pointee
            func p(_ k:Int)->P {
                let v=op.points[k]
                return origin+P(Float(v.x),-Float(v.y))
            }
            switch op.type {
            case .moveToPoint:cursor=p(0);first=cursor
            case .addLineToPoint:draw(p(0))
            case .addQuadCurveToPoint:
                let a=cursor,b=p(0),c=p(1)
                curve(a,(a+b*2)/3,(c+b*2)/3,c)
            case .addCurveToPoint:curve(cursor,p(0),p(1),p(2))
            case .closeSubpath:draw(first)
            @unknown default:break
            }
        }
        let levels=Set(edges.flatMap{[$0.a.y,$0.b.y]}).sorted()
        var result=[Strip]()
        for (y,z) in zip(levels,levels.dropFirst()) where z-y>0.00001 {
            let mid=(y+z)*0.5
            var visible=edges.filter{min($0.a.y,$0.b.y)<=y && max($0.a.y,$0.b.y)>=z}
            visible.sort{$0.x(mid)<$1.x(mid)}
            var n=0
            var left:P = .zero
            for edge in visible {
                if n==0 {left=P(edge.x(y),edge.x(z))}
                n+=edge.wind
                if n==0 {
                    result.append(Strip(a:P(left.x,y),b:P(left.y,z),c:P(edge.x(z),z),d:P(edge.x(y),y)))
                }
            }
        }
        return result
    }

    init?(_ text:String,_ dots:CGFloat) {
        let font=CTFontCreateWithName("HiraginoSans-W6" as CFString,dots,nil)
        let attr=NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):font])
        let line=CTLineCreateWithAttributedString(attr)
        let rect=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        guard !rect.isEmpty && rect.width<800 else {return nil}
        size=P(Float(ceil(rect.width)+4),Float(ceil(rect.height)+4))
        let base=P(2-Float(rect.minX),size.y-2+Float(rect.minY))
        var ink=[Strip]()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let attributes=CTRunGetAttributes(run) as NSDictionary
            let face=attributes[kCTFontAttributeName] as! CTFont
            for i in 0..<CTRunGetGlyphCount(run) {
                let range=CFRange(location:i,length:1)
                var index=CGGlyph(),position=CGPoint.zero
                CTRunGetGlyphs(run,range,&index)
                CTRunGetPositions(run,range,&position)
                guard let outline=CTFontCreatePathForGlyph(face,index,nil) else {continue}
                let offset=P(Float(position.x),-Float(position.y))
                ink+=Self.glyph(outline,base+offset,dots>30 ? 0.031:0.13)
            }
        }
        guard !ink.isEmpty else {return nil}
        spans=ink
    }
}
private let railInk:[String:RailType]={
    var ink=[String:RailType]()
    for s in ["山あい駅","山あい","YAMAAI","旅客運休","徐行","東山隧道","西山隧道","日射","空の便","浜のりば"] {ink[s]=RailType(s,44)}
    for s in ["17","山あい線","普通","急行","01","02"] {ink[s]=RailType(s,23)}
    return ink
}()
