import Foundation
import simd

// Local metres with the street at +Z. Retain the entrance side when a
// second storey goes on. The upper rooms step back over the living room,
// leaving a lower roof above the genkan and a run of balcony at the front.
private struct HouseFloor {
    let center:V, halfWidth:Float, halfDepth:Float, height:Float
    var plate:Float {center.y+height}
    var front:Float {center.z+halfDepth}
}

private struct DetachedHome {
    enum Front:Int {case lap,plaster,brick,cedar}
    let front:Front
    let two:Bool
    let hand:Float, pitch:Float, phase:Float
    let stucco:V, siding:V, cedar:V, metal:V, roof:V
    let tile:Bool, hip:Bool
    let silver=rgb(0xa5a7a1),seal=rgb(0x343333),mortar=rgb(0xb1ada4)
    let ground=HouseFloor(center:up*0.32,halfWidth:2.94,halfDepth:1.94,height:2.46)
    let upper:HouseFloor
    init(_ plot:Int,_ high:Bool,_ seed:RNG,_ site:P) {
        two=high
        // Stagger frontage types across both banks and successive blocks.
        // Mix the palette and roof separately, so neighbours with similar
        // colours can still have different carpentry and roof outlines.
        front=[Front.lap,.plaster,.brick,.cedar][(plot+plot/6+plot/12)%4]
        var r=seed
        var side:Float=r.r()<0.5 ? 1:-1
        // Leave room for a future lamp even before the lane is paved.
        let street:Float=site.y>0 ? -1:1
        for lamp in Paving.lampPositions {
            let dx=(copysign(lamp,site.x)-site.x)*street
            if abs(dx)<2.87 {side=dx<0 ? 1:-1}
        }
        hand=side
        upper=HouseFloor(center:V(-0.55*side,3.02,-0.29),halfWidth:2.35,halfDepth:1.65,height:2.55)
        phase=r.r()
        let variant=(Int(r.r(0,5))+front.rawValue)%5
        let lime=[0xe5dac3,0xede6d8,0xdac29d,0xd6d5c9,0xe1c9ae]
        let accent=[0x92664d,0x53585e,0xa27d66,0x5c777b,0x705b51]
        let wood=[0x966338,0xa47651,0x87543b,0x9b7053,0x744935]
        stucco=rgb(lime[variant])*r.r(0.94,1.03)
        siding=rgb(accent[Int(r.r(0,5))])
        cedar=rgb(wood[variant])
        metal=rgb(high ? 0x443f3b:0x61574a)*r.r(0.85,1.18)
        let choice=r.r()
        tile = !high && (front == .brick || (front != .plaster && choice<0.71))
        hip = high && (front == .lap || (front != .cedar && choice<0.48))
        pitch=r.r(tile ? 0.37:0.34,tile ? 0.421:0.448)
        let glaze=[0x4a5053,0x48565c,0x66473c,0x384b56,0x565758]
        let steel=[0x42484b,0x314555,0x604743,0x405254,0x434145]
        roof=rgb((tile ? glaze:steel)[Int(r.r(0,5))])*r.r(0.95,1.13)
    }

    var top:HouseFloor {two ? upper:ground}
    var roofWidth:Float {two ? 2.78:3.35}
    var roofDepth:Float {two ? 2.11:2.39}
    var eaves:Float {top.plate+0.06}
    var landing:Float {1.69*hand}
    var deck:Float {-0.74*hand}
    var lowEdge:V {V(3.34*hand,3.116,0)}
    var flashing:V {V(1.783*hand,3.634,0)}

    // Shared with picking. A hipped roof has the same fall on all four
    // faces. The short return over the entrance pitches away from upstairs.
    func height(_ p:P,_ t:Float)->Float? {
        if t<0.23 {return abs(p.x)<3 && abs(p.y)<2.06 ? 0.41:nil}
        let x=abs(p.x-top.center.x),z=abs(p.y-top.center.z)
        if t>=0.5 && x<=roofWidth+0.045 && z<=roofDepth+0.145 {
            let run=min(roofDepth-z,hip ? roofWidth-x:roofDepth)
            let cap:Float=tile ? (z<0.12 ? 0.285:0.097):(z<0.096 ? 0.107:0.036)
            return eaves+run*pitch+cap
        }
        if two {
            if t>=0.5 && hand*p.x>=1.79 && hand*p.x<=3.39 && abs(p.y)<=2.43 {
                return flashing.y+0.02-(hand*p.x-1.783)*0.333
            }
            if t>=0.88 && abs(p.x-deck)<1.63 && (upper.front...2.49).contains(p.y) {return 4.16}
            if t>=0.39 && x<upper.halfWidth && z<upper.halfDepth {return upper.plate}
            if abs(p.x)<3.12 && abs(p.y)<2.09 {return 3.02}
        }
        if abs(p.x-landing)<0.96 && p.y>ground.front && p.y<2.86 {return 2.58}
        if abs(p.x)<ground.halfWidth && abs(p.y)<ground.halfDepth {return ground.plate}
        return nil
    }

    func build(_ m:Mesh,_ progress:Float,_ renewal:Float?) {
        // An occupied ground floor keeps doors, glazing and an intact
        // ceiling even while the roof is open or the upper frame is bare.
        let occupied=renewal != nil
        let strip=(renewal ?? 1)<0.5
        let t=strip ? 1:renewal ?? progress
        let closed=occupied || t>=0.77
        let complete = !occupied && t>=1
        let cement=rgb(0x9e9d97)
        m.box(up*0.009,V(5.85,0.14,3.85),cement,297)
        if t<0.12 {
            for s:Float in [-1,1] {
                m.box(V(0,0.096,1.96*s),V(5.99,0.202,0.046),cedar,2)
                m.box(V(2.96*s,0.096,0),V(0.046,0.202,3.87),cedar,2)
                for i in -2...2 {
                    let p=V(1.44*Float(i),0,2.01*s)
                    m.box(p+up*0.162,V(0.045,0.39,0.047),cedar*0.74,2)
                    m.rod(p+up*0.076-south*(0.19*s),p+up*0.389-south*(0.19*s),0.012,0.012,metal,63,6)
                }
            }
            m.stack(V(0,0.073,0),3.65,cedar,4)
            return
        }
        m.box(up*0.192,V(5.78,0.244,3.80),cement,297)
        m.box(up*0.318,V(5.935,0.043,3.941),metal,63)
        for sign:Float in [-1,1] {
            let o=V(1.841*sign,0.19,-1.906)
            m.box(o,V(0.43,0.123,0.018),seal,63)
            for k in -1...1 {m.box(o+V(0,0.032*Float(k),-0.011),V(0.433,0.012,0.012),silver,63)}
        }
        if !complete {
            let work=renewal ?? t
            let rows=1+Int(4*(strip ? work*2:1-work))
            m.stack(V(-0.81*hand,-0.003,-2.57),2.13,cedar,rows)
            if occupied || t>=0.24 {
                m.homeScaffold(work,hand:hand,tall:two && t>=0.40)
            }
        }
        guard t>=0.23 else {return}
        if t<0.39 {frame(m,ground);return}
        enclose(m,ground,above:false,glazed:closed)
        if closed {
            if complete {apron(m)}
            entrance(m)
        }
        if two {
            m.box(up*2.866,V(6.17,0.18,4.113),stucco*0.75,64)
            m.box(up*2.987,V(6.222,0.067,4.157),metal,63)
            if t<0.67 {frame(m,upper)}
            else {enclose(m,upper,above:true,glazed:t>=0.78)}
        }
        guard t>=0.50 else {return}
        let cover=strip ? 1-smooth(0.11,0.51,renewal ?? 0):smooth(0.50,0.88,t)
        mainRoof(m,top,cover)
        if two {annex(m)}
        if cover<1 {return}
        drainage(m,top)
        if two {balcony(m,complete)}
        if complete {
            utilities(m)
            pots(m)
        }
    }

    func frame(_ m:Mesh,_ floor:HouseFloor) {
        let x=floor.halfWidth-0.083,z=floor.halfDepth-0.079
        let h=floor.height,o=floor.center
        for sign:Float in [-1,1] {
            let a=o+south*(z*sign)
            for i in -2...2 {
                let foot=a+east*(Float(i)*x/2)
                m.box(foot+up*(h*0.5),V(0.13,h,0.132),cedar*1.24,2)
                if i == -2 || i==1 {
                    let direction=V(x*0.5,h-0.14,0)
                    let mid=foot+up*0.071+direction*0.5+south*(0.081*sign)
                    m.block(mid,direction*0.5,normalize(cross(south,direction))*0.049,south*0.019,cedar,2)
                }
            }
            m.box(a+up*(h-0.062),V(2*x+0.15,0.172,0.153),cedar,2)
            m.box(o+V(sign*x,h-0.064,0),V(0.154,0.169,2*z-0.15),cedar,2)
        }
        for i in -3...3 {
            m.box(o+V(Float(i)*x/4,h-0.052,0),V(0.07,0.135,2*z-0.15),cedar,2)
        }
    }
}

extension Mesh {
    func detachedHome(_ plot:Int,_ two:Bool,_ t:Float,_ renewal:Float?,_ seed:RNG) {
        DetachedHome(plot,two,seed,P(base.x,base.z)).build(self,t,renewal)
    }
}

extension World {
    func detachedRoofHeight(at j:Int,local p:P)->Float? {
        let lot=lots[j],style=visibleHomeStyle(at:j)
        guard style == .modern || style == .twoStorey else {return nil}
        var rng=landRandom(216+j)
        _=lot.resolvedHomeStyle(first:season?.camp==j,rng:&rng)
        let t=lot.renewal.flatMap{$0.progress>=0.5 ? $0.progress:nil} ?? constructed(lot,j)
        return DetachedHome(j,style == .twoStorey,rng,site(j)).height(p,t)
    }
}

private extension DetachedHome {
    // The wide openings take pairs of sliding sashes. The wall is split
    // around the rough opening, so glass looks through into the room even
    // at grazing angles. Facing axes have unit length for plane reflections.
    struct Opening {
        let x:Float, width:Float, bottom:Float, height:Float
        var pairs=1
        var entry=false
        var left:Float {x-width*0.5}
        var right:Float {x+width*0.5}
    }

    func openings(_ face:V,_ above:Bool)->[Opening] {
        if face.z>0 {
            if above {
                return [Opening(x:deck-upper.center.x,width:2.77,bottom:0.081,height:1.965,pairs:2)]
            }
            let wide=Opening(x:-hand*1.104,width:two ? 2.64:2.83,bottom:0.129,height:two ? 1.946:1.75,pairs:2)
            let entry=Opening(x:landing,width:two ? 1.127:1.51,bottom:0.018,height:2.072,entry:true)
            return hand>0 ? [wide,entry]:[entry,wide]
        }
        if face.z<0 {
            let a=Opening(x:above ? -1.192:-1.46,width:1.42,bottom:0.922,height:1.054)
            let b=Opening(x:above ? 1.089:1.21,width:above ? 1.26:0.89,bottom:above ? 0.924:1.28,height:above ? 1.052:0.70)
            return [a,b]
        }
        let high=face.x*hand>0 && !above
        return [Opening(x:high ? 0.32:-0.16,width:high ? 1.087:1.51,bottom:high ? 1.226:0.82,height:high ? 0.726:1.14)]
    }

    func enclose(_ m:Mesh,_ f:HouseFloor,above:Bool,glazed:Bool) {
        let wall:Float=0.184
        let wide=f.halfWidth,deep=f.halfDepth
        let finish:V
        switch front {
        case .lap:finish=two && !above ? siding:stucco
        case .plaster:finish=above ? siding:stucco
        case .brick:finish=two && !above ? rgb(0xae7758):stucco
        case .cedar:finish=above ? cedar*1.35:stucco
        }
        let tiled=front == .brick && !above
        let timbered=front == .cedar && above
        let material:Float=tiled && two ? 205:timbered ? 208:64
        let outside=glazed ? finish:rgb(0xc6a276)
        let room:Piece=above ? .suite:.sitting
        let roomSeed=above ? 1-phase:phase
        if glazed && m.instanced {
            let x=east*(hand*(wide-wall+0.019)/2.933),z=south*((deep-wall+0.019)/2.466)
            let shade=rgb(above ? 0xfff0de:0xfff7ef)
            m.fit(room,f.center-up*0.027,x,up*(f.height/2.66),z,shade,
                  size:0.747,bounds:4.71,phase:roomSeed,offset:above ? 0:3)
        }
        m.box(f.center+up*(f.height-0.025),V(2*wide-0.011,0.05,2*deep-0.011),outside*0.68,64)
        m.box(f.center+up*0.033,V(2*wide-0.021,0.066,2*deep-0.021),cedar,2)
        for face in [south,-south,east,-east] {
            let x=cross(up,face)
            let o=f.center+face*(face.x==0 ? deep:wide)
            let span=face.x==0 ? wide:deep-wall
            func panel(_ a:Float,_ b:Float,_ low:Float,_ high:Float) {
                guard b-a>0.001,high-low>0.001 else {return}
                let c=o+x*((a+b)/2)
                let half=x*((b-a)/2)
                let point=c+up*((low+high)/2)-face*(wall*0.5)
                m.block(point,half,up*((high-low)/2),face*(wall*0.5),outside,glazed ? material:2)
                if !glazed {
                    for y:Float in [0.27,1.87] where y>low && y<high {
                        m.block(c+up*y+face*0.014,half,up*0.043,face*0.015,cedar,2)
                    }
                    return
                }
                if timbered {
                    let n=max(1,Int(round((b-a)/0.145)))
                    for i in 1..<n {
                        let u=a+(b-a)*Float(i)/Float(n)
                        let p=o+x*u+up*((low+high)*0.5)+face*0.008
                        m.block(p,x*0.012,up*((high-low)/2),face*0.012,cedar,208)
                    }
                } else if tiled && !two {
                    let top=min(high,0.638)
                    guard top-low>0.026 else {return}
                    m.block(c+up*((low+top)/2)+face*0.009,half,up*((top-low)/2),face*0.017,siding,205)
                    m.block(c+up*top+face*0.017,half,up*0.021,face*0.027,metal,63)
                } else if front == .plaster && !above || tiled {
                    return
                } else if two {
                    // Shadow and lap of each fibre-cement course.
                    for k in 1...12 {
                        let y=Float(k)*0.192
                        if y<low+0.007 || y>high-0.007 {continue}
                        m.block(c+up*y+face*0.003,half,up*0.005,face*0.005,finish*0.658,64)
                    }
                } else {
                    // Timber wainscot stops at the tall sash and entrance.
                    let top=min(high,0.588)
                    guard top-low>0.037 else {return}
                    let n=max(1,Int(round((b-a)/0.134))),w=(b-a)/Float(n)
                    for j in 0..<n {
                        let u=a+(Float(j)+0.5)*w
                        let p=o+x*u+up*((low+top)/2)+face*0.012
                        m.block(p,x*(w*0.484),up*((top-low)/2),face*0.016,cedar*(0.86+0.075*sin(19*u)),208)
                    }
                    m.block(c+up*top+face*0.021,half,up*0.018,face*0.028,metal,63)
                }
            }
            var cursor = -span
            for bay in openings(face,above) {
                panel(cursor,bay.left,0,f.height)
                panel(bay.left,bay.right,0,bay.bottom)
                panel(bay.left,bay.right,bay.bottom+bay.height,f.height)
                cursor=bay.right
                let c=o+x*bay.x+up*(bay.bottom+bay.height*0.5)
                if !glazed {
                    m.block(c-face*0.072,x*(bay.width*0.51),up*0.045,face*0.024,cedar,2)
                } else if !bay.entry {
                    sash(m,bay,c,x,face,roomSeed)
                }
            }
            panel(cursor,span,0,f.height)
            if glazed && face.x != 0 {
                for sign:Float in [-1,1] {
                    let a=o+x*(sign*(deep-wall*0.5))+up*f.height*0.5
                    m.block(a,x*(wall*0.51),up*f.height*0.5,face*0.014,two ? finish:metal,two ? 64:63)
                }
            }
        }
    }

    func sash(_ m:Mesh,_ bay:Opening,_ c:V,_ x:V,_ face:V,_ room:Float) {
        let count=bay.pairs,w=bay.width/Float(count),h=bay.height
        let street=face.z>0
        let frame=two ? metal:rgb(0x736858)
        for k in 0..<count {
            let offset=Float(k)-Float(count-1)*0.5
            let p=c+x*(w*offset)
            let a=x*(w/(count==1 ? 1.06:1.191)),b=up*(h/1.498)
            let u=abs(sin(p.x*2.11+p.z*1.709+room*17.39))
            let tint=rgb(two ? 0x354953:0x515b58)*(0.8+0.373*u)
            if m.instanced {
                let blind = !street && u<0.49
                for part in [blind ? Piece.blindBay:.windowBay,.pane] {
                    m.fit(part,p,a,b,face,tint,size:h,bounds:1.62,phase:u,offset:offset,info:room)
                }
                if !blind {
                    let cloth=rgb(room<0.42 ? 0xf6e4c2:room<0.69 ? 0xc5ccc4:0xe9d6c7)
                    m.fit(street || u>0.64 ? .drape:.curtain,p,a,b,face,cloth,size:w*0.342,bounds:1.56,phase:room)
                }
            } else {
                m.block(p-face*0.097,x*(w*0.5),up*(h*0.5),face*0.027,tint,11)
                m.block(p-face*0.028,x*0.024,up*(h*0.5),face*0.052,frame,63)
            }
        }
        if count==2 {
            // Leave a full mullion between pairs. Their projecting sills
            // and rain hoods must never share a coplanar lip.
            m.block(c-face*0.073,x*(0.055*w),up*(h*0.5+0.012),face*0.1,frame,63)
            for s:Float in [-1,1] {
                let jamb=c+x*(s*(w-0.027))-face*0.077
                m.block(jamb,x*0.052,up*(h*0.5+0.014),face*0.098,frame,63)
            }
        }
        for sign:Float in [-1,1] {
            let p=c+x*(sign*(bay.width*0.5+0.036))
            m.block(p+face*0.021,x*0.033,up*(h*0.5+0.065),face*0.035,frame,63)
            let q=c+up*(sign*(h*0.5+0.04))
            m.block(q+face*0.024,x*(bay.width*0.5+0.076),up*0.034,face*0.028,frame,63)
        }
        if !two && street {
            let head=c+up*(h*0.5+0.157)
            m.block(head+face*0.087,x*(bay.width*0.5+0.142),up*0.104,face*0.093,metal,63)
            for j in -2...2 {
                let lip=head+face*0.183+up*(0.034*Float(j))
                m.block(lip,x*(bay.width*0.5+0.12),up*0.008,face*0.007,silver*0.72,63)
            }
            if front == .brick || front == .cedar {
                // Rolled reed shade in front of the outer sash.
                let p=V(c.x-hand*0.664,2.246,2.125)
                for i in 0..<19 {
                    let q=p-up*(Float(i)*0.024)
                    m.rod(q-east*0.681,q+east*0.681,0.011,0.011,cedar*(1.31+0.098*sin(Float(i))),2,6)
                }
                for s:Float in [-1,1] {
                    let tie=p+east*(s*0.528)+south*0.013
                    m.rod(tie-up*0.447,tie+up*0.146,0.009,0.009,seal,2,6)
                }
            } else {
                let pocket=V(-hand*2.776,c.y,2.034)
                m.box(pocket,V(0.297,1.892,0.203),metal,63)
                for j in -2...2 {
                    m.box(pocket+V(0.054*Float(j),0,0.103),V(0.039,1.823,0.032),cedar,208)
                }
            }
        }
    }
}

private extension DetachedHome {
    func entrance(_ m:Mesh) {
        let kit=PanelShop(m,1)
        let o=V(landing,ground.center.y+0.018,ground.front),side=east*hand
        let w:Float=two ? 0.564:0.755
        // Two risers and a tiled porch. The back of the landing meets the
        // concrete foundation. The projecting nose stays inside the yard.
        m.box(V(landing,0.064,2.269),V(1.756,0.243,0.77),mortar,297)
        m.box(V(landing,0.229,2.128),V(1.626,0.142,0.489),mortar*0.84,64)
        let tile=rgb(front == .cedar ? 0x827b70:front == .brick ? 0xad805e:0xb69d7e)
        for j in -2...2 {
            let x=landing+Float(j)*0.322
            for k in 0...2 {
                let p=V(x,k<2 ? 0.315:0.199,k==2 ? 2.505:2.052+0.22*Float(k))
                m.box(p,V(0.317,0.032,k==2 ? 0.28:0.215),tile*(0.98+0.05*sin(23*x+Float(k))),163)
            }
        }
        m.box(o+V(0,0.008,0.01),V(2*w+0.083,0.031,0.197),silver,63)
        m.box(o+V(0,1.042,-0.094),V(2*w+0.031,2.094,0.071),seal,63)
        for s:Float in [-1,1] {
            m.box(o+V(w*s,1.045,0.009),V(0.075,2.15,0.117),metal,63)
        }
        m.box(o+up*2.071,V(2*w+0.094,0.087,0.14),metal,63)
        if two {
            if front == .cedar || front == .plaster {
                for k in 0..<13 {
                    let p=o+up*(0.108+0.154*Float(k))
                    m.box(p,V(1.034,0.15,0.076),metal*(1.38+0.072*sin(12.71*Float(k))),63)
                }
                for k in 0..<3 {
                    let p=o+V(0,1.311+Float(k)*0.226,0.044)
                    m.box(p,V(0.182,0.183,0.027),seal,63)
                    m.box(p+south*0.016,V(0.141,0.139,0.013),rgb(0xb7bbb3),5)
                }
            } else {
                for k in -4...4 {
                    let p=o+side*(0.115*Float(k))+up*1.029
                    m.box(p,V(0.111,1.993,0.082),cedar*(1.04+0.061*sin(12.71*Float(k))),208)
                }
                let light=o+side*0.343+V(0,1.15,0.048)
                m.box(light,V(0.119,1.587,0.027),seal,63)
                m.box(light+south*0.016,V(0.086,1.546,0.012),rgb(0xa7b2ac),5)
            }
            let h=o-side*0.398+V(0,1,0.117)
            m.rod(h-up*0.304,h+up*0.304,0.018,0.018,seal,63,12)
            for a:Float in [-0.254,0.254] {
                m.rod(h+up*a,h+up*a-south*0.087,0.014,0.014,silver,63,9)
            }
        } else {
            // A glazed pair of lattice doors and transom in dark bronze.
            for s:Float in [-1,1] {
                let leaf=o+side*(s*0.36)+south*(s*0.018)
                m.box(leaf+up*1.041,V(0.715,2.024,0.051),rgb(0x878676),5)
                m.box(leaf+V(0,0.169,0.032),V(0.714,0.29,0.039),metal,63)
                for i in -4...4 {
                    let p=leaf+V(Float(i)*0.082,1.147,0.048)
                    m.box(p,V(abs(i)==4 ? 0.044:0.017,1.807,0.054),metal,63)
                }
                for h:Float in [0.301,1.038,1.758] {
                    m.box(leaf+V(0,h,0.057),V(0.721,0.052,0.062),metal,63)
                }
            }
            let lock=o+side*0.059+V(0,0.957,0.109)
            m.box(lock,V(0.07,0.219,0.032),silver,63)
            m.box(lock+south*0.018,V(0.039,0.174,0.006),seal,63)
        }
        let cap=o+V(0,2.25,0.39)
        m.box(cap,V(1.86,0.092,0.893),metal,63)
        m.box(cap-up*0.054,V(1.797,0.027,0.812),cedar,2)
        m.box(cap+V(0,0.01,0.455),V(1.866,0.061,0.022),silver*0.82,63)
        for s:Float in [-1,1] {
            let corner=cap+V(s*0.811,-0.042,0.148)
            m.rod(corner,corner-V(0,0.286,0.55),0.022,0.022,metal,63,8)
        }
        if front == .cedar || front == .brick {
            let post=V(landing+hand*0.784,0.311,2.259)
            m.box(post+up*1.106,V(0.102,2.212,0.104),cedar,208)
            m.box(post+up*0.089,V(0.124,0.178,0.122),metal,63)
        }
        let lamp=o+side*(w+0.183)+V(0,1.672,0.068)
        kit.stamp(lamp,east,up,V(0.172,0.276,0.162),0.028,metal,63)
        kit.stamp(lamp+south*0.071,east,up,V(0.141,0.207,0.054),0.016,rgb(0xffdfa5),6)
        let bell=o-side*(w+0.147)+V(0,1.032,0.04)
        kit.stamp(bell,east,up,V(0.115,0.207,0.094),0.012,seal,63)
        m.rod(bell+up*0.042+south*0.046,bell+up*0.042+south*0.052,0.023,0.02,silver,63,10)
        m.box(bell+V(0,-0.054,0.051),V(0.062,0.031,0.014),silver,63)
        let post=o+side*(w+0.224)+V(0,0.821,0.075)
        let color=two ? metal:rgb(front == .brick ? 0x355156:0x923e30)
        kit.stamp(post,east,up,V(0.34,0.317,0.181),0.014,color,63)
        m.box(post+V(0,0.087,0.093),V(0.277,0.03,0.006),seal,63)
        m.box(post+V(0,0.121,0.094),V(0.313,0.018,0.056),color*1.21,63)
        m.box(post+V(0,-0.014,0.092),V(0.124,0.047,0.008),silver,63)
    }

    func balcony(_ m:Mesh,_ occupied:Bool) {
        let half:Float=1.593
        let o=V(deck,3.051,upper.front+1.047)
        m.box(o-V(0,0.104,0.488),V(3.261,0.203,1.156),stucco*0.8,64)
        m.box(o-V(0,0.045,0.48),V(3.298,0.064,1.198),metal,63)
        for j in 0..<7 {
            let z=0.028+Float(j)*0.146
            m.box(o-south*z-up*0.009,V(3.181,0.018,0.14),silver*0.76,63)
        }
        func rail(_ p:V,_ axis:V,_ face:V) {
            if m.instanced {
                m.fit(.balustrade,p,axis,up,face,V(repeating:1),size:0.921,bounds:1.29)
            } else {
                m.block(p+up*1.077,axis*0.532,up*0.026,face*0.033,silver,63)
                for j in -5...4 {
                    m.block(p+axis*(Float(j)*0.1062)+up*0.54,axis*0.012,up*0.531,face*0.024,metal,63)
                }
            }
        }
        for j in -1...1 {rail(o+east*(Float(j)*1.062),east,south)}
        for s:Float in [-1,1] {
            let post=o+east*(s*half)
            rail(post-south*0.531,-south*s,east*s)
            let end=post-south*1.062
            for h:Float in [0.093,1.07] {m.box(end+up*h,V(0.103,0.093,0.076),metal,63)}
            let leg=post-V(0,0.197,0.183)
            m.rod(leg,leg-V(0,0.342,0.311),0.033,0.033,metal,63,9)
        }
        let screened=front == .cedar || front == .brick
        if screened {
            // Short timber privacy screen fastened outside the thin rail.
            // Leave a ventilation gap under the cap and alongside the posts.
            for j in -1...1 {
                let center=o+east*(Float(j)*1.062)
                for i in 0..<7 {
                    let q=center+V(0,0.174+0.114*Float(i),0.058)
                    m.box(q,V(1.034,0.084,0.037),cedar*(1.15+0.082*sin(3.41*Float(i+j))),2)
                }
                for s:Float in [-1,1] {
                    m.box(center+V(s*0.441,0.523,0.033),V(0.031,0.854,0.033),metal,63)
                }
            }
        }
        if m.instanced && occupied {
            let hue=rgb(phase<0.35 ? 0xe4d6b7:phase<0.75 ? 0xa5b7bc:0xcc9780)
            if !screened {
                m.fit(.airing,o+up*1.1,east,up,south,hue,size:0.654,bounds:0.991,phase:phase*tau,info:phase)
            }
            let p=o+V(-hand*1.092,0,-0.494)
            let view=m.rotate(east*hand+south*0.127)
            m.fit(.potted,p,east*0.73,up*0.73,south*0.73,V(repeating:1),size:0.591,bounds:1.26,
                  phase:phase,info:atan2(view.x,view.z))
        }
    }
}

private extension DetachedHome {
    func mainRoof(_ m:Mesh,_ f:HouseFloor,_ cover:Float) {
        let w=roofWidth,d=roofDepth,rise=pitch*d
        let center=V(f.center.x,eaves,f.center.z)
        let ridge=center+up*rise
        let end=hip ? w-d:w
        let lining=cover<1 ? rgb(0x41758c):roof*0.67
        m.box(center-up*0.089,V(w*2-0.063,0.157,d*2-0.043),stucco*0.78,64)
        for s:Float in [-1,1] {
            if !hip {
                let side=east*s
                let edge=center+side*w
                let k=m.start
                for p in [edge-south*d,edge+south*d,edge+up*rise] {m.add(p,side,stucco*0.87,64)}
                m.i += [k,k+1,k+2]
                m.box(edge-up*0.072,V(0.053,0.152,2*d),metal,63)
                let vent=edge+up*(rise*0.31)
                m.box(vent,V(0.041,0.214,0.624),seal,63)
                for j in -2...2 {
                    m.box(vent+side*0.033+up*(0.038*Float(j)),V(0.044,0.016,0.641),metal*1.37,63)
                }
            }
            for face in hip ? [south*s,east*s]:[south*s] {
                let x=cross(up,face),normal=normalize(up+face*pitch)
                let across=face.z==0 ? d:w
                let edge=center+face*(face.z==0 ? w:d)
                let axis=up*pitch-face
                let half=hip ? across-d:across
                let high=edge+axis*d
                if half>0 {
                    m.quad(edge-x*across,edge+x*across,high+x*half,high-x*half,lining,63,normal)
                } else {
                    let k=m.start
                    for p in [edge-x*across,edge+x*across,high] {m.add(p,normal,lining,63)}
                    m.i += [k,k+1,k+2]
                }
                m.block(edge-up*0.073,x*across,up*0.075,face*0.025,metal,63)
                m.block(edge-up*0.139+face*0.021,x*across,up*0.012,face*0.017,silver*0.69,63)
                if tile && m.instanced {
                    let n=Int(round(w*2/0.265))
                    let length=hypot(d,rise),rows=Int(round(length/0.235))
                    let run=length/Float(rows),span=w*2/Float(n),slope=normalize(axis)
                    for j in 0..<Int(round(Float(rows)*cover)) {
                        for i in 0..<n {
                            let p=edge+x*(Float(i)*span-w)+slope*(Float(j)*run-0.055)
                            let u=sin(phase*79+Float(i)*5.93+Float(j)*9.89)
                            m.fit(j==0 ? .eaveTile:.pantile,p,x*(span/0.265),normal,slope*(run/0.235),
                                  roof*(0.996+0.062*u),size:span,bounds:0.477,phase:u*tau)
                        }
                    }
                } else {
                    // Folded steel strips. Trim the uphill end to the hip
                    // instead of running the seams through the next face.
                    let count=Int(round(2*across/0.382))
                    let span=2*across/Float(count)
                    for i in 0..<Int(round(Float(count)*cover)) {
                        let a=Float(i)*span-across,b=a+span
                        let lenA=hip ? min(d,max(0,across-abs(a))):d
                        let lenB=hip ? min(d,max(0,across-abs(b))):d
                        let l=edge+x*a+normal*0.008,r=edge+x*b+normal*0.008
                        let tint=roof*(1+0.035*sin(53*phase+Float(i)*32))
                        m.quad(l,r,r+axis*lenB,l+axis*lenA,tint,63,normal)
                        if lenA>0.045 {
                            let mid=l+axis*lenA*0.5+normal*0.013
                            m.block(mid,x*0.009,normal*0.016,axis*lenA*0.5,tint*0.79,63)
                            m.block(mid+normal*0.015,x*0.014,normal*0.004,axis*lenA*0.5,tint*1.16,63)
                        }
                    }
                }
                if face.z != 0 {
                    for sign:Float in [-1,1] {
                        let a=edge+x*(sign*w),b=high+x*(sign*end)
                        let dir=normalize(b-a),across=normalize(cross(dir,up))
                        let n=cross(across,dir)
                        let post=(a+b)*0.5+n*(tile ? 0.032:0.012)
                        m.block(post,across*(hip ? 0.067:0.034),n*(tile ? 0.083:0.046),(b-a)*0.5,roof,63)
                    }
                }
            }
        }
        if cover<1 {return}
        if tile {
            m.box(ridge+up*0.066,V(2*w,0.153,0.205),roof*0.81,7)
            let n=Int(2*w/0.29),width=2*w/Float(n)
            for i in 0..<n {
                let p=ridge+V((Float(i)+0.5)*width-w,0.122,0)
                if m.instanced {
                    m.fit(.crownTile,p,east*(width/0.298),up,south,roof,size:0.303,bounds:0.331,phase:Float(i))
                } else {m.rod(p-east*width/2,p+east*width/2,0.126,0.13,roof,7,10)}
            }
            for s:Float in [-1,1] {
                let p=ridge+V(s*w,0.123,0)
                m.rod(p,p+east*(s*0.043),0.138,0.131,roof,7,20)
            }
        } else {
            m.box(ridge+up*0.029,V(2*end+0.07,0.102,0.186),roof*0.85,63)
            m.box(ridge+up*0.083,V(2*end+0.079,0.023,0.208),roof*1.13,63)
        }
    }

    func annex(_ m:Mesh) {
        let edge=lowEdge,high=flashing
        let d=high-edge,n=normalize(V(hand*0.518,1.557,0))
        let o=(high+edge)/2
        // Close the entrance wing with a sloping cheek on either end.
        // Its height follows the metal sheet all the way back to the wall.
        let inner:Float=1.794,outer:Float=2.938
        let near=V(inner*hand,3.0,0),far=V(outer*hand,3.0,0)
        let a=near+up*0.573,b=far+up*0.192
        for s:Float in [-1,1] {
            let z=south*(s*ground.halfDepth)
            m.quad(near+z,far+z,b+z,a+z,siding,64,south*s)
            m.quad(near+z,near,a,a+z,siding,64,-east*hand)
        }
        let z=south*ground.halfDepth
        m.quad(far-z,far+z,b+z,b-z,siding,64,east*hand)
        m.box(V(1.805*hand,3.635,0),V(0.073,0.153,4.701),metal,63)
        m.block(o-n*0.061,d*0.5,n*0.059,south*2.322,metal,63)
        m.block(o+n*0.004,d*0.5,n*0.011,south*2.342,roof,63)
        m.box(edge-up*0.069,V(0.056,0.157,4.701),metal,63)
        for j in -6...6 {
            m.block(o+south*(Float(j)*0.383)+n*0.026,d*0.5,n*0.019,south*0.016,roof*1.15,63)
        }
        for sign:Float in [-1,1] {
            m.block(o+south*(2.335*sign),d*0.5,n*0.057,south*0.021,roof,63)
        }
    }

    func drainage(_ m:Mesh,_ f:HouseFloor) {
        let kit=PanelShop(m,1)
        for s:Float in [-1,1] {
            let edge=V(f.center.x,eaves-0.095,f.center.z+s*(roofDepth+0.081))
            // A U-channel, rolled lip and fall pipe offset around the eave.
            m.box(edge-up*0.048,V(roofWidth*2,0.028,0.123),metal,63)
            for q:Float in [-1,1] {
                let a=edge+south*(0.055*q)
                m.box(a,V(2*roofWidth,0.092,0.011),metal,63)
                m.rod(a-east*roofWidth+up*0.044,a+east*roofWidth+up*0.044,0.009,0.009,metal*1.23,63,8)
            }
            let x=hand*(two ? -2.762:s*2.899)
            let inlet=V(x,edge.y,edge.z)
            let pipe=V(x,0,s*(ground.halfDepth+0.078))
            let upperPipe=two && s>0 ? V(x,0,f.front+0.078):pipe
            let head=upperPipe+up*(edge.y-0.35)
            let shoe=pipe-up*0.06
            m.rod(inlet-up*0.149,inlet-up*0.037,0.047,0.084,metal,63,10)
            var line=[inlet-up*0.114,inlet-up*0.158,head+up*0.035,head]
            if two && s>0 {
                line += [upperPipe+up*3.231,upperPipe+up*3.155,pipe+up*3.081,pipe+up*3.021]
            }
            kit.cord(line+[shoe],0.037,metal,63,9)
            for h:Float in two ? [0.31,2.278,3.48,5.03]:[0.31,2.278] {
                let p=(h>3 ? upperPipe:pipe)+up*h
                m.rod(p,p+up*0.031,0.045,0.045,silver*0.78,63,10)
                let span:Float=0.085
                m.box(p+V(0,0.016,-s*span/2),V(0.034,0.024,span+0.015),metal,63)
            }
        }
    }
}

private extension DetachedHome {
    func utilities(_ m:Mesh) {
        let kit=PanelShop(m,1)
        let unit=V(-hand*1.219,0.466,-2.236)
        // Rotate the roof condenser onto its side so the fan blows out
        // through the back fence. Feet sit on a pair of precast bearers.
        for sign:Float in [-1,1] {
            m.box(unit+V(sign*0.265,-0.399,0),V(0.112,0.195,0.438),mortar,297)
        }
        if m.instanced {
            m.fit(.outdoor,unit,east,-south,up*0.857,V(repeating:1),size:0.704,bounds:0.738)
        } else {
            m.box(unit,V(0.78,0.606,0.38),silver,64)
            m.rod(unit-south*0.18,unit-south*0.206,0.254,0.254,metal,63,12)
        }
        let pipe=V(-hand*0.516,0.329,-2.006)
        let joint=pipe+up*(two ? 4.856:2.272)
        let link=unit+east*(0.373*hand)-up*0.135
        kit.cord([link,link+east*(hand*0.12),pipe,pipe+up*0.082,joint,joint+south*0.089],0.032,mortar,63,10)
        for k in 0..<(two ? 4:2) {
            let p=pipe+up*(0.593+Float(k)*1.119)
            m.box(p+south*0.011,V(0.071,0.029,0.124),silver,63)
        }
        let meter=V(2.576*hand,1.467,-2.02)
        kit.stamp(meter,east,up,V(0.255,0.378,0.181),0.024,silver,63)
        m.box(meter-south*0.097,V(0.185,0.12,0.025),seal,63)
        m.box(meter+V(0,0.017,-0.112),V(0.128,0.043,0.011),rgb(0x939f8d),63)
        let riser=meter+up*1.134
        let terminal=V(pipe.x,riser.y,pipe.z)
        m.box(terminal,V(0.119,0.113,0.143),seal,63)
        kit.cord([meter-up*1.514,meter-up*0.149],0.019,metal,63,8)
        kit.cord([meter+up*0.184,riser,riser+south*0.09],0.019,metal,63,8)
        for i in 0..<2 {
            var line=[V]()
            for j in 0...14 {
                let a=Float(j)/14
                let sag=(0.49+0.116*Float(i))*a*(1-a)
                line.append(riser+(terminal-riser)*a+V(0,-sag,-0.02*Float(i)))
            }
            kit.cord(line,0.008,seal,63,6)
        }
    }

    var sillStep:Float {two ? 0.228:0.304}

    func apron(_ m:Mesh) {
        // The outer flag ends at 2.99 m. Even the most forward parcel
        // leaves the whole walking strip and the gutter at the curb clear.
        let gravel=rgb(0xbdb4a9),edge=rgb(0x8b847a)
        m.box(V(0,-0.018,0),V(6.031,0.111,5.018),gravel,3)
        m.box(V(-0.632*hand,-0.02,2.722),V(2.764,0.109,0.426),gravel,3)
        m.box(V(landing,-0.022,2.744),V(1.88,0.114,0.47),gravel,3)
        // The step under the sliding doors doubles as a plant shelf.
        let x = -hand*1.104
        let stonework=front == .brick || front == .lap
        let height=sillStep-0.048
        m.box(V(x,height*0.5,2.176),V(2.886,height,0.521),edge,297)
        if stonework {
            for i in -2...2 {
                let o=V(x+Float(i)*0.593,sillStep-0.025,2.211)
                m.box(o,V(0.585,0.05,0.536),mortar*(1+0.092*cos(Float(i)*4.51)),163)
            }
        } else {
            for i in 0..<4 {
                let p=V(x,sillStep-0.025,2.038+0.131*Float(i))
                m.box(p,V(2.948,0.05,0.124),cedar*(1+0.054*cos(Float(i)*5.11)),2)
            }
        }
        for i in -2...2 {
            let q=V(landing+Float(i)*0.342,0.027,2.824)
            m.box(q,V(0.335,0.091,0.328),mortar*(1+0.083*cos(phase+Float(i)*3.094)),163)
        }
        for i in 0..<5 {
            let q=V(hand*(0.53-Float(i)*0.541),0.017,2.689)
            m.box(q,V(0.521,0.076,0.328),mortar*(0.718+0.088*sin(Float(i)*1.73)),163)
        }
        let lid=V(0.592*hand,0.041,2.205)
        m.rod(lid-up*0.052,lid,0.169,0.165,edge,163,20)
        guard m.instanced else {return}
        m.fit(.accessCover,lid,east*0.445,up*0.726,south*0.445,V(repeating:1),size:0.241,bounds:0.208)
        var grit=RNG(seed:UInt64(phase*1048576)+19)
        for i in 0..<157 {
            let front=i<91
            let x=front ? grit.r(-1.97,0.728):grit.r(-2.99,2.99)
            let z=front ? grit.r(2.49,2.914):grit.r(-2.482,-1.986)
            if front && z>2.496 && z<2.866 && x > -1.895 {continue}
            let r=grit.r(0.011,0.034),face=dir(grit.r(0,tau))
            let p=V(x*hand,front ? 0.034:0.037,z)
            m.fit(.shingle,p,cross(up,face)*(r*0.81),up*(r*0.413),face*r,stone*grit.r(0.6,1.17),
                  size:r*2,bounds:r*1.62,phase:grit.r(0,tau))
        }
    }

    func pots(_ m:Mesh) {
        if !m.instanced {return}
        let ledge=sillStep
        for i in 0..<(phase<0.48 ? 1:2) {
            let p=V(hand*(-2.181+0.438*Float(i)),ledge,2.237)
            let s:Float=i==0 ? 0.739:0.512
            let face=dir(phase*tau+Float(i)*2)
            m.fit(.potted,p,cross(up,face)*s,up*s,face*s,V(1.05,1.026,0.92),size:0.81*s,bounds:1.7*s,
                  phase:phase,info:atan2(m.forward.x,m.forward.z)+hand*0.146)
        }
    }
}

extension Mesh {
    // A short run of the same scaffold components as a large job. The
    // traditional porch is occupied, so the crew works from the rear.
    func homeScaffold(_ t:Float,hand:Float=1,tall:Bool=false,rear:Bool=false,cottage:Bool=false,wood:Bool=false) {
        let z:Float=rear ? -1:1
        let origin=V(rear ? 0:-0.607*hand,0,rear ? (cottage ? -2.43:-2.623):2.724)
        let x=east*(z*0.91),out=south*(z*(rear && !cottage ? 0.439:0.474))
        let y=up*(cottage ? 0.76:0.88)
        let courses=tall ? 3:1
        let white=V(repeating:1)
        let bays=t<0.1 || t>0.87 ? 1:2
        let base=Scaffold.base
        // The post-town carpenters still lash roundwood standards.
        if wood || !instanced {
            let color=wood ? timber:stone
            let material:Float=wood ? 2:63
            for i in 0...bays {
                let a=origin+x*(Float(i-1)*Scaffold.span)
                let frame=a+up*base
                for s:Float in [-1,1] {
                    let foot=a+out*(Scaffold.half*s)
                    let top=frame+out*(Scaffold.half*s)+y*(Float(courses)*Scaffold.lift+0.97)
                    rod(foot-up*0.07,top,0.043,0.033,color,material,8)
                }
                for level in 1...courses {
                    let p=frame+y*(Float(level)*Scaffold.lift)
                    rod(p-out*0.438,p+out*0.438,0.039,0.039,color,material,7)
                    guard i<bays else {continue}
                    let next=x*Scaffold.span
                    let rail=p+y*0.887+out*Scaffold.half
                    rod(rail,rail+next,0.028,0.028,color,material,7)
                    rod(p-y*1.49+out*Scaffold.half,p+next+out*Scaffold.half,0.023,0.023,color,material,7)
                    for sign:Float in [-1,1] {
                        let o=p+up*0.061+out*(sign*0.139)+next*0.5
                        block(o,next*0.498,up*0.026,out*0.134,timber,2)
                    }
                    if wood {
                        for k in 0...3 {
                            let q=p+out*Scaffold.half+up*(Float(k)*0.013-0.021)
                            rod(q,q+up*0.011,0.056,0.056,rgb(0xba935d),2,9)
                        }
                    }
                }
            }
            return
        }
        for i in 0...bays {
            let foot=origin+x*(Float(i-1)*Scaffold.span)
            for s:Float in [-1,1] {
                let leg=foot+out*(s*Scaffold.half)
                fit(.jack,leg,x,up,out,white,size:0.246,bounds:0.273)
            }
            for level in 0..<courses {
                let p=foot+up*base+y*(Float(level)*Scaffold.lift)
                let top=p+y*Scaffold.lift
                fit(.archFrame,p,x,y,out,white,size:1,bounds:1.7)
                if level+1==courses {fit(.guardEnd,top,x,y,out,white,size:0.637,bounds:1.02)}
                guard i<bays else {continue}
                let mid=p+x*(Scaffold.span*0.5)
                fit(.bracePair,mid,x,y,out,white,size:1.52,bounds:1.815)
                fit(.walkPlate,mid+y*Scaffold.lift,x,y,out,white,size:1.048,bounds:1.387)
                if t>=0.15 && t<0.81 && (i==0 || level>0) {
                    let cover=mid+out*0.425
                    fit(.screenNet,cover,x,y,out,rgb(0x466779),size:1.296,bounds:1.92,phase:tall ? 0.37:2.38)
                    fit(.screenHem,cover,x,y,out,white,size:0.937,bounds:1.92)
                }
            }
        }
    }

    func tileRepair(_ t:Float) {
        guard t>=0.16 && t<0.86 else {return}
        // A weather sheet held down by battens on the existing ceramic
        // rolls. Its width follows the strip of roof currently in hand.
        let a=V(0,2.83,3.34),slope=normalize(V(0,1.84,-3.34))
        let n=normalize(V(0,3.34,1.84))
        let width:Float=t<0.5 ? 0.474+1.34*t:0.497+2.22*(0.91-t)
        let p=a+east*(t<0.5 ? -1.24:0.562)+slope*1.764+n*0.112
        roofSheet(p,slope,n,width,1.72,t<0.5 ? rgb(0x426781):rgb(0xab956d))
    }

    func roofSheet(_ p:V,_ slope:V,_ n:V,_ width:Float,_ run:Float,_ color:V) {
        block(p,east*width,n*0.012,slope*run,color,9)
        for k in -1...1 {
            let o=p+east*(Float(k)*(width-0.076))+n*0.031
            block(o,east*0.041,n*0.021,slope*(run+0.019),timber,2)
            for s:Float in [-1,1] {
                let a=o+slope*((run-0.066)*s)
                rod(a+n*0.018,a+n*0.026,0.012,0.012,rgb(0x67645c),63,7)
            }
        }
    }
}
