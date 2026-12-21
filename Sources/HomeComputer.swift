import Foundation
import simd

// Furnish a particular home. Unlike an upper apartment, the lobby has
// neither a living room nor an owner. Only the private cutaway requests a
// station; Scenery does not publish its contents or a user's screen.
struct HomeDesk:Equatable {
    enum Computer {case crt,portable,notebook}
    let model:Computer
    let phone,on:Bool
    let spot:V
    let heading:Float
    let code:Int
    static let surface:Float=0.726
    static let terminalOffset=P(-0.053,0.081)
    static let phoneOffset=V(0.334,0,0.113)
    static let phoneAngle:Float=0.155
    static let extent=P(0.81,1.397)

    init?(_ w:World,_ shell:RoomShell,_ layout:HouseLayout,_ side:Float) {
        let era=w.horizons
        guard era.computer != .none,!shell.lobby,!(shell.stairs && shell.upper) else {return nil}
        let family=layout.occupants.filter {i in
            w.people[i].species==0 && (shell.stairs || layout.floor(for:i)==shell.visit.floor)
        }
        guard !family.isEmpty else {return nil}
        model=era.computer == .desktop ? .crt:era.streetCamera ? .notebook:.portable
        phone=era.smartphone
        heading=shell.angle-side*(.pi/2)
        code=Int(shell.seed % 557)
        on=family.contains { i in
            let person=w.people[i]
            guard person.passage?.inside==true,let member=w.resident(person),
                  let (schedule,minute)=w.night(member) else {return false}
            return minute<schedule.bed
        }
        spot=V(side*(shell.width-0.417),0,-shell.depth+0.843)
    }
    func overlaps(_ seat:RoomMat)->Bool {
        let delta=abs(P(spot.x,spot.z)-P(seat.point.x,seat.point.z))
        let pad=(Self.extent+seat.size)*0.5+P(repeating:0.046)
        return delta.x<pad.x && delta.y<pad.y
    }
    func lens(_ shell:RoomShell,_ chapter:Horizons.Chapter)->Camera {
        let narrow=chapter == .phone && phone
        let bulky=model == .crt
        let delta=narrow ? Self.phoneOffset+dir(Self.phoneAngle)*0.015+up*0.010:
            bulky ? V(-0.062,0.162,0.065):V(-0.058,0.079,0.023)
        let forward=dir(heading),right=cross(up,forward)
        let center=shell.map(spot)+up*(Self.surface+delta.y)+forward*delta.z+right*delta.x
        let radius:Float=narrow ? 0.218:bulky ? 0.729:0.524
        let tilt:Float=narrow ? 1.351:bulky ? 0.309:0.483
        return Camera(center:center,yaw:heading+(narrow ? Self.phoneAngle:0.314),pitch:tilt,radius:radius)
    }
}

extension Joinery {
    func homeComputer(_ desk:HomeDesk) {
        let origin=s.map(desk.spot)
        let height=HomeDesk.surface
        m.pose(origin,desk.heading)
        defer {m.pose(s.center,s.angle)}
        let oak=wood*1.16
        let trim=dark*0.85
        // A shallow pedestal, tea-stained top, modesty board and two
        // dovetailed drawers. Leave knee space to push the stool in.
        m.extrusion(V(0,height-0.018,0),up*0.018,south*0.352,east*0.659,0.017,oak,310,5)
        m.extrusion(V(0,height-0.041,0),up*0.006,south*0.345,east*0.651,0.012,trim,310,4)
        for sign:Float in [-1,1] {
            for back:Float in [-1,1] {
                let c=V(sign*0.603,0.351,back*0.286)
                m.box(c,V(0.052,0.689,0.047),wood,311)
                m.box(c-up*0.333,V(0.054,0.015,0.05),dark,320)
            }
            m.box(V(sign*0.603,0.139,0),V(0.04,0.046,0.572),wood,312)
        }
        m.box(V(0,0.507,-0.297),V(1.194,0.312,0.021),dark,310)
        m.box(V(0.469,0.462,-0.008),V(0.292,0.420,0.551),trim,311)
        for j in 0..<3 {
            let front=V(0.469,0.327+0.133*Float(j),0.272)
            m.box(front,V(0.263,0.125,0.025),oak,310)
            for x:Float in [-0.043,0.043] {
                let a=front+V(x,0.013,0.012)
                m.rod(a,a+south*0.028,0.006,0.004,metal,321,12)
            }
            m.rod(front+V(-0.047,0.013,0.04),front+V(0.047,0.013,0.04),0.005,0.005,metal,321,12)
        }
        let bottom=V(-0.076,0,0.173)
        for sign:Float in [-1,1] {
            for back:Float in [-1,1] {
                let edge=V(sign,0,back)
                m.rod(bottom+edge*0.153,bottom+edge*0.117+up*0.411,0.017,0.024,dark,311,8)
            }
            m.box(bottom+V(0,0.163,sign*0.139),V(0.284,0.024,0.024),wood,310)
        }
        m.extrusion(bottom+up*0.409,up*0.019,south*0.164,east*0.175,0.027,wood,310,6)
        m.extrusion(bottom+up*0.442,up*0.015,south*0.166,east*0.177,0.034,cloth,319,6)
        m.pose(origin+up*height,desk.heading)
        switch desk.model {
        case .crt:homeCRT(desk)
        case .portable:portableComputer(desk)
        case .notebook:workStation(desk)
        }
        writingSet(desk)
    }
    private func writingSet(_ desk:HomeDesk) {
        // Stitched account books, linen bookmark and a pencil pot.
        var y:Float=0
        for j in 0...2 {
            let ink=[cloth,dark,rgb(0x613626)][j]
            let page=V(-0.477+0.008*Float(j),y+0.012,-0.053-Float(j)*0.016)
            m.box(page,V(0.195,0.02,0.261),pale*0.955,317)
            m.box(page-east*0.099,V(0.011,0.024,0.27),ink,319)
            for sign:Float in [-1,1] {
                m.box(page+up*(0.011*sign),V(0.202,0.002,0.27),ink,319)
            }
            m.box(page+V(0.063,0,0.144),V(0.009,0.0012,0.036),cloth,319)
            m.box(page+up*0.01225,V(0.142,0.00045,0.09),pale,317)
            for q in 0..<5 {
                m.box(page+V(0,0.01255,Float(q-2)*0.014),V(0.117,0.00016,0.0007),iron,326)
            }
            y+=0.024
        }
        let pot=V(0.519,0,-0.226)
        m.rod(pot,pot+up*0.093,0.047,0.044,cloth,318,28)
        m.rod(pot+up*0.093,pot+up*0.0939,0.04,0.04,dark*0.35,320,28)
        for k in 0..<7 {
            let a=Float(k)*2.399
            let dir=V(sin(a),0,cos(a))
            let from=pot+dir*0.023+up*0.088
            let to=pot+up*(0.142+0.009*Float(k))+dir*0.044
            let tip=normalize(to-from)
            m.rod(from,to,0.0045,0.0045,k%2==0 ? rgb(0xca7c18):wood,326,6)
            m.rod(to,to+tip*0.014,0.0045,0.0009,pale*0.931,310,6)
            m.rod(to+tip*0.014,to+tip*0.017,0.0009,0.00027,iron,320,6)
        }
    }

    // Lay down the phosphor as short runs on the same curved face as its
    // glass. The entire display, including the little skyline, is geometry.
    private func terminal(_ o:V,_ half:V,_ rise:V,_ out:V,_ curvature:Float,_ desk:HomeDesk) {
        let tint=desk.model == .crt
        let ink=tint ? rgb(0x9cf8a0):rgb(0x203a43)
        let glass=tint ? rgb(0x10221b):rgb(0xaeb5a3)
        let active=desk.on
        if active {
            // Put the planar light just outside the curved phosphor coating.
            m.panelLight(o+out*(curvature*1.52+0.0012),half,rise,out,
                         tint ? V(0.067,0.29,0.123):V(0.44,0.49,0.38))
        }
        let paper=active ? glass:(tint ? rgb(0x272c2c):rgb(0x747970))
        let material:Float=active ? 330:326
        func point(_ x:Float,_ y:Float,_ lift:Float)->V {
            let curve=curvature*(1.52-x*x-0.52*y*y)
            return o+half*x+rise*y+out*(curve+lift)
        }
        let count=tint ? 32:1
        for j in 0..<count {
            let y=2*Float(j)/Float(count)-1,next=2*Float(j+1)/Float(count)-1
            for k in 0..<count {
                let x=2*Float(k)/Float(count)-1,right=2*Float(k+1)/Float(count)-1
                m.quad(point(x,y,0),point(right,y,0),point(right,next,0),point(x,next,0),paper,material)
            }
        }
        guard active else {return}
        let letters:[Character:[Int]]=[
            "S":[15,16,16,14,1,1,30], "A":[14,17,17,31,17,17,17],
            "T":[31,4,4,4,4,4,4], "O":[14,17,17,17,17,17,14],
            "Y":[17,17,10,4,4,4,4], "M":[17,27,21,21,17,17,17],
            "R":[30,17,17,30,20,18,17], "E":[31,16,16,30,16,16,31],
            "D":[30,17,17,17,17,17,30], ">":[16,8,4,2,4,8,16],
            "1":[4,12,4,4,4,4,14], "0":[14,17,19,21,25,17,14],
            ".":[0,0,0,0,0,12,12], "_":[0,0,0,0,0,0,31]
        ]
        func line(_ x:Float,_ y:Float,_ width:Float,_ h:Float,_ color:V) {
            let k=Int(ceil(width/0.098))
            for i in 0..<k {
                let l=x+width*Float(i)/Float(k),r=x+width*Float(i+1)/Float(k)
                let a=point(l,y,0.00045),b=point(r,y,0.00045)
                let c=point(r,y+h,0.00045),d=point(l,y+h,0.00045)
                m.quad(a,b,c,d,color,330,out)
            }
        }
        func type(_ text:String,_ x:Float,_ y:Float) {
            for (i,key) in text.enumerated() {
                guard let rows=letters[key] else {continue}
                let l=x+0.121*Float(i)
                for (j,row) in rows.enumerated() {
                    var start=0
                    for z in 0...5 {
                        if z<5 && row & (16>>z) != 0 {continue}
                        if start<z {
                            line(l+0.0202*Float(start),y-0.029*Float(j),0.0202*Float(z-start),0.024,ink)
                        }
                        start=z+1
                    }
                }
            }
        }
        type("SATOYAMA  1.0",-0.858,0.765)
        line(-0.87,0.513,1.74,0.012,ink)
        for i in 0..<57 {
            let a=Float(i)+Float(desk.code)
            let h=0.176+0.081*sin(a*0.19)+0.061*sin(a*0.715)+0.088*cos(a*0.073)
            line(-0.854+0.030*Float(i),-0.145,0.024,max(0.028,h),ink)
        }
        line(-0.87,-0.205,1.74,0.012,ink)
        type("READY",-0.858,-0.309)
        type("> _",-0.858,-0.598)
    }

    private func keyboard(_ base:V,_ count:Int,_ pitch:Float,_ desktop:Bool) {
        let light=rgb(0xdedbc7),control=rgb(0x958e7d),dark=rgb(0x433f38)
        let w=Float(count)*pitch
        // Normal, modifier and cursor clusters have different key widths.
        for j in 0..<6 {
            let row=base+V(-w*0.5,0,(Float(j)-2.5)*pitch)
            var i=0
            while i<count {
                let size:Int
                if j==5 && i==4 {size=6}
                else if i==0 && (j==3 || j==4) {size=2}
                else if i==count-2 && (j==1 || j==3 || j==4) {size=2}
                else {size=1}
                let width=pitch*Float(size)-0.0021
                let o=row+V((Float(i)+Float(size)*0.5)*pitch,0,0)
                let modifier=i==0 || i==count-1 || j==0 || (j==5 && i != 4) || size==2
                let color=desktop && j==0 && i==0 ? rgb(0x98402c):modifier ? control:light
                let top:Float=desktop ? 0.0066:0.0046
                m.extrusion(o,up*top,south*(pitch*0.43),east*(width*0.5),0.0023,color*0.82,326,2)
                m.extrusion(o+up*top,up*0.001,south*(pitch*0.37),east*(width*0.468),0.0024,color,326,2)
                if size<4 {
                    let p=o+V(-width*0.20,top+0.00108,-0.001)
                    m.box(p,V(0.001,0.00014,0.0039),dark,326)
                    m.box(p+V(0.0017,0,-0.00136),V(0.0028,0.00014,0.0012),dark,326)
                }
                i+=size
            }
        }
    }

    private func homeCRT(_ desk:HomeDesk) {
        let plastic=rgb(0xd4ceb5),bezel=rgb(0xdfd8c2)
        let shadow=rgb(0x545048),gap=rgb(0x1c211d)
        let tower=V(-0.065,0,-0.113)
        m.extrusion(tower+up*0.039,south*0.197,east*0.213,up*0.038,0.006,plastic,326,5)
        m.extrusion(tower+V(0,0.04,0.197),south*0.003,east*0.21,up*0.032,0.005,bezel,326,5)
        for j in 0..<2 {
            let slot=tower+V(0.085,0.027+Float(j)*0.029,0.202)
            m.box(slot,V(0.17,0.025,0.008),shadow,326)
            m.box(slot+south*0.004,V(0.143,0.003,0.002),gap,320)
            m.box(slot+V(0.025,-0.004,0.008),V(0.009,0.014,0.011),iron,320)
        }
        let switchAt=tower+V(-0.165,0.04,0.205)
        m.box(switchAt,V(0.03,0.018,0.01),shadow,326)
        m.box(switchAt+V(0.043,0,0.001),V(0.009,0.004,0.004),desk.on ? rgb(0x79e98b):gap,desk.on ? 330:326)
        for j in 0..<9 {
            m.box(tower+V(-0.082+Float(j)*0.006,0.041,0.2),V(0.0027,0.024,0.0009),shadow,320)
        }
        m.rod(tower+up*0.078,tower+up*0.103,0.120,0.108,shadow,326,32)
        let head=tower+V(0,0.249,0.053)
        m.extrusion(head-south*0.074,south*0.17,east*0.177,up*0.147,0.028,plastic*0.9,326,7)
        m.extrusion(head+south*0.092,south*0.004,east*0.179,up*0.15,0.019,shadow,320,6)
        m.extrusion(head+south*0.109,south*0.014,east*0.182,up*0.151,0.017,bezel,326,7)
        for sign:Float in [-1,1] {
            for j in 0..<19 {
                let o=head+V(sign*0.177,0.084,Float(j)*0.011-0.184)
                m.box(o,V(0.0006,0.067,0.0056),shadow,320)
            }
        }
        let mask=head+V(0,0.009,0.124)
        m.extrusion(mask,south*0.002,east*0.155,up*0.115,0.019,shadow,320,9)
        m.extrusion(mask+south*0.003,south*0.001,east*0.15,up*0.111,0.017,gap,320,9)
        terminal(mask+south*0.0043,east*0.141,up*0.106,south,0.0072,desk)
        for i in 0...2 {
            let knob=mask+V(0.096+0.022*Float(i),-0.136,0)
            m.rod(knob,knob+south*0.012,0.008,0.008,shadow,320,18)
            m.rod(knob+south*0.012,knob+south*0.013,0.007,0.007,plastic,326,18)
        }
        let keys=V(-0.066,0.014,0.237)
        m.extrusion(keys,up*0.013,south*0.086,east*0.215,0.011,plastic,326,6)
        m.box(keys+up*0.013,V(0.408,0.001,0.121),gap,320)
        keyboard(keys+up*0.020,21,0.019,true)
        m.sweep([V(0.147,0.017,0.223),V(0.193,0.008,0.239),V(0.234,0.003,0.187),
                 V(0.228,0.003,0.114),V(0.168,0.004,0.039),V(0.146,0.026,0.018)].map{($0,0.0028,0.0028)},shadow,320,10)
    }

    private func portableComputer(_ desk:HomeDesk) {
        let body=V(-0.035,0,0.039)
        let ivory=rgb(0xd2cbbc),stone=rgb(0xb0a99c),groove=rgb(0x3a3b36)
        m.extrusion(body+up*0.012,up*0.011,south*0.116,east*0.159,0.014,stone,326,6)
        m.extrusion(body+up*0.023,up*0.002,south*0.116,east*0.159,0.014,groove,326,6)
        m.extrusion(body+up*0.032,up*0.008,south*0.116,east*0.16,0.015,ivory,326,6)
        m.box(body+V(0,0.04,0.015),V(0.292,0.002,0.114),groove,326)
        keyboard(body+V(0,0.045,0.015),16,0.0177,false)
        for i in 0..<4 {
            m.box(body+V(-0.123+Float(i)*0.014,0.0404,-0.063),V(0.009,0.001,0.004),
                  i==0 && desk.on ? rgb(0x7bee86):groove,i==0 && desk.on ? 330:326)
        }
        for j in 0..<23 {
            m.box(body+V(0.159,0.031,-0.071+0.003*Float(j)),V(0.0021,0.009,0.0015),groove,320)
        }
        let hinge=body+V(0,0.051,-0.096)
        let vertical=normalize(up-south*0.372),n=cross(east,vertical)
        for sign:Float in [-1,1] {
            m.rod(hinge+east*(sign*0.101),hinge+east*(sign*0.147),0.016,0.016,stone,326,18)
        }
        let panel=hinge+vertical*0.112
        m.extrusion(panel,n*0.011,east*0.157,vertical*0.109,0.013,ivory,326,6)
        m.extrusion(panel+n*0.011,n*0.001,east*0.13,vertical*0.086,0.006,groove,320,4)
        terminal(panel+n*0.0122,east*0.122,vertical*0.079,n,0,desk)
        m.block(panel+n*0.012-vertical*0.094,east*0.017,vertical*0.002,n*0.001,groove,320)
        let plug=body+V(-0.157,0.019,-0.076)
        m.box(plug-east*0.012,V(0.029,0.014,0.016),groove,320)
        m.sweep([plug-east*0.026,V(-0.245,0.005,-0.041),V(-0.302,0.004,-0.137),
                 V(-0.241,0.004,-0.277),V(-0.191,0.004,-0.345),V(-0.202,-0.013,-0.374),
                 V(-0.196,-0.205,-0.387)].map{($0,0.0031,0.0031)},groove,320,12)
    }

    private func workStation(_ desk:HomeDesk) {
        let base=m.base,x=m.right,z=m.forward
        // Device +Z points away from the typist, towards the lid hinge.
        let angle=desk.heading+Float.pi
        let computer=base+x*HomeDesk.terminalOffset.x+z*HomeDesk.terminalOffset.y
        m.householdTerminal(.notebook,at:computer,facing:angle,open:1,powered:desk.on,id:desk.code,detail:true)
        guard desk.phone else {return}
        let at=HomeDesk.phoneOffset,caseAngle=HomeDesk.phoneAngle
        let phone=base+x*at.x+z*at.z
        let power=rgb(0xe0dfd7)
        m.householdTerminal(.smartphone,at:phone,facing:angle+caseAngle,powered:true,id:desk.code,detail:true)
        let plug=at+dir(caseAngle)*0.073+up*0.004
        let other=V(0.099,0.006,0.018)
        m.rod(plug,plug+dir(caseAngle)*0.016,0.0037,0.0037,power,326,12)
        // The charging lead comes back to the port on the right edge.
        m.sweep([plug+dir(caseAngle)*0.012,plug+dir(caseAngle)*0.038,V(0.358,0.002,0.263),
                 V(0.302,0.002,0.281),V(0.238,0.002,0.204),V(0.226,0.002,0.101),
                 V(0.193,0.002,0.031),V(0.155,0.0025,0.018),other+east*0.017].map{($0,0.0018,0.0018)},power,326,10)
        m.box(other+east*0.009,V(0.022,0.006,0.012),power,326)
    }
}
