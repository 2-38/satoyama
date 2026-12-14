import Foundation
import simd

let coastalView=Camera(center:V(0,-4,-23),yaw:-0.23,pitch:0.65,radius:156)
extension Region {
    var hasHiroshimaHinterland:Bool {
        name=="広島湾" && width==16 && abs(lat-34.261)+abs(lon-132.409)<0.00001
    }
}
// Preserve the saved 16 × 8 km selection. The display mesh alone adds
// surroundings to carry the islands south to the fictional harbour.
struct BayRelief {
    let columns:Int,rows:Int
    let elevation:[Float]
    let centerZ,span:Float
    init(_ region:Region) {
        if region.hasHiroshimaHinterland,
           let file=satoyamaBundle.url(forResource:"hiroshima",withExtension:"coast",subdirectory:"Assets"),
           let data=try? Data(contentsOf:file),data.count==1152*864*4 {
            columns=648;rows=324;centerZ = -76;span=32
            // 36 × 18 km. The selected area occupies [180,468) × [0,144).
            var values=[Float]();values.reserveCapacity(648*324)
            func sample(_ x:Int,_ y:Int)->Float {
                let i=((396+y)*1152+414+x)*4
                let water=Float(data[i+2])/255
                let h=max(0,Float(Int16(bitPattern:UInt16(data[i]) | UInt16(data[i+1])<<8)))
                return water>=0.5 ? -1:max(0,h)
            }
            for y in 0..<324 {
                for x in 0..<648 {
                    if (180..<468).contains(x) && y<144 {
                        values.append(Float(region.heights[y*288+x-180]))
                    } else {
                        values.append(sample(x/2,y/2))
                    }
                }
            }
            elevation=values
        } else {
            columns=288;rows=144;centerZ = -66;span=72
            elevation=region.heights.map(Float.init)
        }
    }
}
extension Mesh {
    func coastline(_ region:BayRelief,_ seed:UInt64){
        var rng=RNG(seed:seed)
        box(V(0,-2.25,-60),V(72.72,2.76,48),rgb(0xae7849),2)
        box(V(0,-0.81,-60),V(72,0.24,48),rgb(0xc1a064),3)
        for s:Float in [-1,1] {
            box(V(s*36.15,-0.93,-60),V(0.84,0.24,48),rgb(0xae7849),2)
            box(V(s*36.39,-1.12,-60),V(0.12,0.075,48),rgb(0xd4aa68),2)
        }
        box(V(0,-0.93,-84),V(72.85,0.24,0.84),timber,2)
        let nx=region.columns,ny=region.rows
        let peak=max(230,region.elevation.max() ?? 1)
        let relief:Float=region.span==72 ? 8:4.8
        func point(_ x:Int,_ y:Int)->V {
            let i=max(0,min(x,nx-1)),j=max(0,min(y,ny-1))
            let h=region.elevation[j*nx+i]
            let edge=smooth(0,Float(nx)/24,Float(min(min(x,nx-x),min(y,ny-y))))
            let z = -84+36*Float(y)/Float(ny)
            let side = -36+72*Float(x)/Float(nx)
            let height=h<0 ? -0.45:0.23+h*relief/peak*edge
            return V(side,height,z)
        }
        let stride=UInt32(nx+1)
        for y in 0...ny {
            for x in 0...nx {
                let p=point(x,y)
                let n=normalize(cross(point(x,y+1)-point(x,y-1),point(x+1,y)-point(x-1,y)))
                let c=p.y<0.4 ? rgb(0xdac794):rgb(0x73944c)*rng.r(0.84,1.1)
                let k=start
                add(p,n,c,3)
                if y>0 && x>0 {face(k-stride-1,k-stride,k,k-1)}
            }
        }
        for j in 0..<nx {
            for y in [0,ny] {
                let a=point(j,y),b=point(j+1,y)
                quad(a,b,V(b.x,-1,b.z),V(a.x,-1,a.z),timber,19,south)
            }
        }
        for j in 0..<ny {
            for x in [0,nx] {
                let a=point(x,j),b=point(x,j+1)
                quad(a,b,V(b.x,-1,b.z),V(a.x,-1,a.z),timber,19,east)
            }
        }
        for _ in 0..<370 {
            let p=point(Int(rng.r(1,Float(nx-1))),Int(rng.r(1,Float(ny-1))))
            if p.y>0.5 { cedar(p,rng.r(0.37,1.01)*region.span/72,&rng,true) }
        }
    }
    func pier(_ wide:Bool) {
        var rng=RNG(seed:124)
        for q in [V(5,0,-31.5),V(-11,0,-48)]{
            if wide && q.z < -40 {continue}
            let d:Float=q.z < -40 ? 1:-1
            for j in 0..<(d<0 ? 48:18) {
                let o=q+south*Float(j)*0.16*d
                box(o+up*0.44,V(2.86,0.16,0.153),timber*rng.r(0.87,1.2),2)
                if j%6==0 {
                    for s:Float in [-1,1] { rod(o+east*1.28*s-up*0.42,o+east*1.28*s+up*0.76,0.084,0.085,bark,2) }
                }
            }
        }
        if wide {return}
        for j in 0..<5 {
            let p=V(-14+Float(j)*1.48,0.27,-48.74)
            box(p-up*0.12,V(1.52,0.83,2.48),stone,3)
            box(p+up*0.64,V(1.22,0.96,1.56),rgb(0xe2d1b3))
            box(p+up*1.14,V(1.31,0.19,1.69),rgb(0x525659),7)
            box(p+V(0,0.68,0.79),V(0.73,0.48,0.06),rgb(0xfcc47f),5)
        }
    }
    func ferryBoat(_ w:World,_ t:Float) {
        let f=w.ferry.fraction
        let q=V(5-16*f,w.tide+0.062+sin(t*2.6)*0.052,-40-4*f)
        pose(q,w.ferry.phase<400 ? -1.815:1.326)
        let white=rgb(0xeee6cf)
        let hull=w.era<3 ? timber:rgb(0x214e6e)
        for j in 0..<22 {
            let u=Float(j)/22
            let r=0.72*pow(max(0.015,sin((0.058+u*0.942)*Float.pi)),0.52)
            box(V(0,0.159,u*3.74-1.9),V(r*2,0.45+0.22*u*u,0.175),hull,2)
        }
        if w.era<3 {
            rod(up*0.4,up*3.09,0.045,0.023,bark)
            quad(V(0,0.79,0),V(0,0.81,1.48),V(0,1.29,1.25),V(0,3,0),white,9,east)
        } else {
            box(V(0,0.85,-0.37),V(1.15,0.94,1.67),white)
            box(V(0,1.04,-0.37),V(1.18,0.38,1.7),rgb(0x35576a),11)
            box(V(0,1.4,-0.37),V(1.24,0.1,1.86),white)
            rod(V(0,1.4,0),V(0,2.26,0),0.034,0.023,bark)
        }
        for j in 0..<Int(w.ferry.cargo) {
            box(V(Float(j%3)*0.29-0.32,0.61+Float(j/3)*0.27,0.82),V(0.25,0.25,0.27),rgb(0xc68a49),2)
        }
        for j in 0..<w.ferry.passengers {
            let o=V(Float(j)*0.51-0.26,0.48,-1.29)
            rod(o,o+up*0.65,0.164,0.187,rgb(0x933d34))
            for s:Float in [-1,1] {rod(o+east*s*0.11,o+east*s*0.11+south*0.42,0.08,0.065,bark)}
            oval(o+up*0.78,V(0.095,0.126,0.115),rgb(0xe2ae7a))
        }
        pose()
    }
    func marine(_ w:World,_ t:Float) {
        if w.hasHarbour {ferryBoat(w,t)}
        let slots=Watch.slots(w)
        for j in 0..<6 {
            let kind=w.community.values.isEmpty ? 0:(w.community.north ? 1+j%2:1)
            if kind != 0 && !slots.contains(kind) {continue}
            let f=Watch.flight(t,j)
            pose(f.point,f.heading)
            gull(kind,f.bank,f.beat*f.glide,f.glide*cos(t*15.4+Float(j)*3.47),gliding:1-f.glide)
        }
        pose()
    }
    func gull(_ kind:Int,_ bank:Float,_ beat:Float,_ delay:Float,gliding:Float=0) {
        let band=kind==1,large=kind==2
        let length:Float=band ? 0.470:large ? 0.610:0.595
        let half:Float=band ? 0.600:large ? 0.675:0.626
        let bodyScale=length/0.595
        let start=v.count
        let white=rgb(0xeeeade),dark=rgb(0x21232a)
        let slate=rgb(band ? 0x494e5a:large ? 0x5e646f:0x999e9e)
        let under=rgb(0xe3e0d6)
        let bill=rgb(0xd9a635),red=rgb(0xc43721)
        let legCol=rgb(large ? 0xd5a09a:0xe1b53e)

        // Sculpted gull body + mantle + smooth S-neck connecting torso to head.
        oval(.zero,V(0.075,0.081,0.195),white,15,12)
        oval(V(0,0.038,-0.033),V(0.077,0.057,0.164),slate,15,12)

        // Smooth S-neck with horizon-stabilizing counter-roll against flight bank.
        let neckSpec=AvianNeckSpec(segments:5,baseRadiusX:0.056,baseRadiusY:0.054,
                                   midRadiusX:0.045,midRadiusY:0.045,topRadiusX:0.040,topRadiusY:0.042)
        let headPos=V(0,0.044+0.008*gliding-0.006*beat,0.163)
        let neck=neckSpec.solve(base:V(0,0.016,0.088),headTarget:headPos,
                                coil:0.22+0.15*gliding,strike:0,sDepth:0.018,
                                headYaw:bank*0.22,headPitch:0.04*beat,headRoll:-bank*0.55)
        sweep(neck.rings,white,15,10)
        oval(headPos,V(0.057,0.061,0.074),white,15,12)

        // Species-accurate bill (black-tailed subterminal dark+red bands; slaty-backed red gonys spot).
        let a=V(0,0.04,0.218),b=V(0,0.035,0.273),c=V(0,0.034,0.292)
        rod(a,b,0.016,0.012,bill,0,8)
        rod(b,c,0.012,0.011,band ? dark:bill,0,8)
        rod(c,V(0,0.025,0.307),0.011,0.002,band ? red:bill,0,8)
        if large {oval(V(0,0.026,0.286),V(0.011,0.006,0.008),red,0,8)}

        // Articulated tail fan with pitch coupling to wingbeat and spread during turns/gliding.
        let tailPitch:Float = -0.14*beat + 0.08*gliding
        let tailSpread:Float = sat(abs(bank)*1.4 + gliding*0.35)
        drawAvianTail(
            root:V(0,0.010,-0.130), length:0.157, rootWidth:0.078, tipWidth:0.198,
            pitch:tailPitch, spread:tailSpread, fork:0,
            color:white, bandColor:band ? dark:nil, bandRange:band ? (0.64,0.90):nil,
            feathers:5, material:15
        )

        // Eyes + 3-segment flight-tucked legs with webbed feet beneath undertail coverts.
        let legSpec=AvianLegSpec(
            femur:0.042, tibiotarsus:0.068, tarsometatarsus:0.064,
            toeInner:0.024, toeMiddle:0.030, toeOuter:0.025, hallux:0.008,
            toeSpread:0.32, tuckStyle:.trailBack
        )
        for s:Float in [-1,1] {
            oval(V(0.053*s,0.051,0.183),V(repeating:0.008),dark,22,6)
            let hip=V(s*0.029,-0.040,-0.052)
            let footTarget=V(s*0.032,-0.054,-0.194)
            let leg=legSpec.solve(side:s,hip:hip,footTarget:footTarget,tuck:1.0,toeCurl:0.2)
            drawAvianLeg(leg,hipRadius:0.009,kneeRadius:0.007,ankleRadius:0.0055,
                         footRadius:0.004,toeRadius:0.0022,
                         legColor:legCol,toeColor:legCol,material:0,segments:5)
            oval(leg.foot-south*0.014,V(0.011,0.0035,0.019),legCol,0,6)
        }
        rescale(start,V(repeating:bodyScale))

        // Roll torso/tail/legs smoothly with flight bank (zero when bank == 0).
        let bodyRoll=bank*0.72
        if abs(bodyRoll)>1e-4 {
            let cr=cos(bodyRoll), sr=sin(bodyRoll)
            for j in start..<v.count {
                let d=v[j].p.xyz-base
                let lx=dot(d,right), ly=d.y, lz=dot(d,forward)
                let rx=lx*cr-ly*sr, ry=lx*sr+ly*cr
                v[j].p=F(base+right*rx+up*ry+forward*lz,v[j].p.w)
                let n=v[j].n.xyz
                let nx=dot(n,right), ny=n.y, nz=dot(n,forward)
                v[j].n=F(right*(nx*cr-ny*sr)+up*(nx*sr+ny*cr)+forward*nz,v[j].n.w)
            }
        }

        // 3-Segment Skeletal Gull Wings:
        // - Gliding: coastal gull M-arch (inner dihedral + outer anhedral) with bank roll.
        // - Flapping: full carpal extension on downstroke, wrist flexion & hand lag on upstroke.
        let chord:Float=large ? 0.168:0.128
        let wingSpec=AvianWingSpec(
            halfSpan:half,
            innerChord:chord,
            wristChord:chord*0.72,
            humerusFrac:0.25,
            forearmFrac:0.28,
            sweepBack:0.24*half,
            elbowBack:0.036*bodyScale
        )
        let cr=cos(bodyRoll), sr=sin(bodyRoll)
        for s:Float in [-1,1] {
            let sh0=V(0.038*s,0.042,0.064)*bodyScale
            let shoulder=V(sh0.x*cr-sh0.y*sr, sh0.x*sr+sh0.y*cr, sh0.z)
            let foldElbow=V(0.065*s,0.012,-0.04)*bodyScale
            let foldWrist=V(0.058*s,0.032,0.06)*bodyScale
            let foldTip=V(0.025*s,0.015,-0.22)*bodyScale
            let wPose=wingSpec.solve(
                side:s, shoulder:shoulder,
                open:1.0, beat:beat, upstrokeVel:delay,
                glide:gliding, bank:bank,
                dihedral:0.24, anhedral:0.32,
                diveSweep:0,
                foldElbow:foldElbow, foldWrist:foldWrist, foldTip:foldTip
            )
            drawAvianWing(
                wPose, side:s,
                upperColor:slate, lowerColor:under, trailingColor:white,
                primaryColor:dark, tipSpotColor:white,
                thickness:chord*0.11, primaryCount:5,
                primarySpanStart:band ? 0.52:0.62,
                material:15, detail:true
            )
        }
    }
}
