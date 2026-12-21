import MetalKit
import CoreText

// The charging phone uses the same clock and the same rendered service as
// the village. Cache the public readout, never a person's data or activity.
// The camera image is a separate live surface and never enters this cache.
struct PhoneReadout:Equatable {
    let page:VillagePhone.Page
    let time:String,days:Int,weather:String
    let night:Bool,entersAir:Bool
    let from:String,to:String
    let showing:String,kind:String
    let marker:Int,east:Bool
    let note:String,value:String,unit:String
    let sub:String

    init?(_ phone:VillagePhone,_ w:World,_ fraction:Float) {
        page=phone.page
        time=w.clockLabel
        days=w.day
        entersAir=w.horizons.airShuttle
        night=abs(w.hour-12)>w.daylight*0.5
        if w.rain {weather="雨"}
        else {weather=(w.atmosphere?.cloud ?? 0)>2.5 ? "くもり":"晴れ"}
        let posts=Lookout.stations(w)
        switch page {
        case .rail:
            guard let trip=Railway.run(w,fraction),!trip.line.closed else {return nil}
            from="西山";to="東山"
            let departure=VillagePhone.Departure(trip)
            east=trip.direction>0
            let inView=abs(trip.x)<=Railway.mouth
            marker=inView ? Int((trip.x/Railway.mouth*150).rounded()):999
            let direction=east ? "東行き":"西行き"
            if !inView {kind=trip.active ? "トンネル内":"列車待ち"}
            else {kind=(trip.pass ? "通過便　":"普通　")+direction}
            if !inView {showing=trip.active ? "トンネルを通過中":"次の列車を待っています"}
            else if trip.pass {showing="駅を通過する便"}
            else if trip.stopped {
                if trip.dwell<0.56 {showing="到着"}
                else if trip.dwell>trip.line.dwell-0.87 {showing="発車準備"}
                else if trip.dwell>trip.line.dwell-1.76 {showing="ドアが閉まります"}
                else {showing="乗り降り"}
            } else if Railway.bridge.contains(trip.x) {showing="鉄橋を通過中"}
            else {showing=trip.dwell<0 ? "山あい駅へ":"山あい駅を出発"}
            let waiting=departure.arrives>0
            note=waiting ? "次の停車便の到着まで":"発車まで"
            value=String(Int(ceil(max(0,waiting ? departure.arrives:departure.leaves))))
            unit="秒"
            sub=(departure.east ? "東行き":"西行き")+"  ・  等速での目安"
        case .air:
            guard entersAir else {return nil}
            let flight=AirShuttle(w,fraction)
            from="駅";to=flight.coast ? "浜":"上空"
            east = !flight.returning
            showing=flight.status
            kind=flight.coast ? "連絡便":"周遊便"
            let travel=AirShuttle.station
            let end=flight.coast ? AirShuttle.harbour:AirShuttle.overlook
            let d=P(end.x-travel.x,end.z-travel.z)
            let p=P(flight.base.x-travel.x,flight.base.z-travel.z)
            marker=Int(((sat(dot(p,d)/dot(d,d))*2-1)*150).rounded())
            let rest=flight.seconds<=12.5 || flight.seconds>=67
            if flight.coast {
                if rest {
                    let depart=flight.seconds>=67 ? AirShuttle.leg+12.5:12.5
                    note="離陸まで"
                    value=String(Int(ceil(depart-flight.seconds)))
                } else {
                    note="着陸まで"
                    value=String(Int(ceil(67-flight.seconds)))
                }
                unit="秒";sub="駅と浜の往復  ・  等速での目安"
            } else {
                note="現在の速さ"
                value=String(Int((3.6*flight.speed).rounded()))
                unit="km/h";sub="村の上を巡り、駅に戻ります"
            }
        case .street:
            guard let i=posts.firstIndex(of:phone.post) else {return nil}
            showing="街頭カメラ"
            kind="村の風景"
            note=phone.post.title
            sub="固定のカメラから見える範囲"
            value=String(i+1)+" / "+String(posts.count)
            marker=0;east=true;unit="";from="";to=""
        }
    }
}

struct PhoneDisplay {
    private var recent:PhoneReadout?
    private(set) var image:MTLTexture?
    mutating func load(_ device:MTLDevice,_ phone:VillagePhone,_ world:World,_ fraction:Float)->Bool {
        guard let info=PhoneReadout(phone,world,fraction) else {return false}
        if info==recent && image != nil {return true}
        guard let texture=PhoneArt.paint(device,draw:{$0.compose(info)}) else {return false}
        recent=info;image=texture
        return true
    }
}

// Draw at twice layout resolution into a fresh shared texture. Old textures
// remain immutable while a previous command buffer is reading them.
private struct PhoneArt {
    let c:CGContext
    typealias Color=UInt32
    let wood:Color=0x133d39,ink:Color=0x11312e,slate:Color=0x426764
    let jade:Color=0x086756,orange:Color=0xb0481b,cream:Color=0xf9f8f1
    static func paint(_ device:MTLDevice,draw:(PhoneArt)->Void)->MTLTexture? {
        let w=800,h=1680
        let s=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        s.usage = .shaderRead;s.storageMode = .shared
        let bitmap=CGBitmapInfo.byteOrder32Little.rawValue|CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let frame=device.makeTexture(descriptor:s),
              let canvas=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                   space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:bitmap),
              let pixels=canvas.data else {return nil}
        canvas.translateBy(x:0,y:CGFloat(h))
        canvas.scaleBy(x:2,y:-2)
        draw(PhoneArt(c:canvas))
        frame.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:pixels,bytesPerRow:w*4)
        return frame
    }
    func color(_ hex:Color)->CGColor {
        CGColor(red:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,
                blue:CGFloat(hex&255)/255,alpha:1)
    }
    func fill(_ frame:CGRect,_ r:CGFloat,_ hex:Color) {
        c.setFillColor(color(hex))
        if r==0 {c.fill(frame)}
        else {c.addPath(CGPath(roundedRect:frame,cornerWidth:r,cornerHeight:r,transform:nil));c.fillPath()}
    }
    func dot(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ hex:Color) {
        c.setFillColor(color(hex))
        c.fillEllipse(in:CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius))
    }
    func line(_ points:[CGPoint],_ width:CGFloat,_ hex:Color) {
        c.setStrokeColor(color(hex));c.setLineWidth(width);c.setLineJoin(.round);c.setLineCap(.round)
        c.addLines(between:points);c.strokePath()
    }
    func text(_ string:String,_ x:CGFloat,_ y:CGFloat,_ pts:CGFloat,_ hex:Color,
              _ align:CGFloat=0,_ strong:Bool=true) {
        let name=strong ? "HiraginoSans-W6":"HiraginoSans-W4"
        let font=CTFontCreateWithName(name as CFString,pts,nil)
        let str=NSAttributedString(string:string,attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):color(hex)])
        let line=CTLineCreateWithAttributedString(str)
        let box=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        c.textMatrix=CGAffineTransform(scaleX:1,y:-1)
        c.textPosition=CGPoint(x:x-align*box.width-box.minX,y:y+box.midY)
        CTLineDraw(line,c)
    }
    func banner(_ info:PhoneReadout) {
        let night=info.night
        fill(CGRect(x:0,y:0,width:400,height:186),0,night ? 0x11243a:0x145253)
        if night {
            for k in 0..<18 {
                dot(CGFloat(194+31*k%211),CGFloat(36+59*k%85),k%3==0 ? 1.6:1,0xa5c9ce)
            }
        }
        dot(311,98,26,info.weather=="晴れ" ? 0xffdc95:0xb5c7c3)
        if night {dot(303,88,22,0x11243a)}
        if info.weather != "晴れ" {
            for i in 0..<5 {dot(CGFloat(268+i*16),105,CGFloat(11+(i*7)%10),0x7ba5a8)}
        }
        for j in 0...2 {
            let k=CGFloat(j)
            c.move(to:CGPoint(x:95,y:184))
            for i in 0...80 {
                let x=100+CGFloat(i)*4
                let y=152+14*k-0.23*(x-100)+13*sin(k*2+x/37)+3*sin(x/8+k*1.8)
                c.addLine(to:CGPoint(x:x,y:y))
            }
            c.addLine(to:CGPoint(x:420,y:184));c.closePath()
            let colors:[Color]=night ? [0x284260,0x193854,0x102d42]:[0x408484,0x286762,0x0d443e]
            c.setFillColor(color(colors[j]));c.fillPath()
        }
        text(info.time,30,35,21,cream)
        fill(CGRect(x:159,y:18,width:82,height:22),11,0x071414)
        dot(230,29,5,0x2a3b46)
        text(info.weather,322,35,18,cream,1)
        fill(CGRect(x:336,y:26,width:32,height:16),5,cream)
        fill(CGRect(x:339,y:29,width:26,height:10),2,wood)
        fill(CGRect(x:340,y:30,width:20,height:8),2,0x92dfb2)
        fill(CGRect(x:370,y:31,width:3,height:6),1,cream)
        text("山あい駅",26,91,36,cream)
        text("\(info.days)日目の村",28,133,19,0xd5f2e4,0,false)
        let tabs=VillagePhone.tabs
        fill(tabs,27,0xdeebe4)
        let pages:[VillagePhone.Page]=info.entersAir ? [.rail,.street,.air]:[.rail,.street]
        let step=tabs.width/CGFloat(pages.count)
        for (i,page) in pages.enumerated() {
            let x=tabs.minX+step*CGFloat(i)
            let chosen=info.page==page
            if chosen {fill(CGRect(x:x+3,y:tabs.minY+3,width:step-6,height:tabs.height-6),24,jade)}
            text(page.title,x+step*0.5,tabs.midY,19.5,chosen ? cream:wood,0.5)
        }
    }

    func vehicle(_ x:CGFloat,_ y:CGFloat,_ plane:Bool,east:Bool) {
        c.saveGState();defer {c.restoreGState()}
        c.translateBy(x:x,y:y)
        c.scaleBy(x:east ? 1:-1,y:1)
        if plane {
            fill(CGRect(x:-22,y:-9,width:44,height:19),9,ink)
            fill(CGRect(x:6,y:-6,width:11,height:9),4,0xa7dacd)
            for dx:CGFloat in [-14,10] {
                fill(CGRect(x:dx-2,y:-14,width:4,height:9),1,ink)
                fill(CGRect(x:dx-11,y:-17,width:22,height:4),2,ink)
            }
            fill(CGRect(x:-13,y:11,width:24,height:3),1.5,wood)
        } else {
            let body=CGMutablePath()
            body.move(to:CGPoint(x:-24,y:0));body.addLine(to:CGPoint(x:-24,y:-21))
            body.addLine(to:CGPoint(x:3,y:-21))
            body.addCurve(to:CGPoint(x:26,y:-2),control1:CGPoint(x:12,y:-21),control2:CGPoint(x:24,y:-9))
            body.addLine(to:CGPoint(x:24,y:0));body.closeSubpath()
            c.addPath(body);c.setFillColor(color(wood));c.fillPath()
            for j in 0..<4 {fill(CGRect(x:-20+j*8,y:-17,width:6,height:7),1,0xc9e8df)}
            fill(CGRect(x:-24,y:-7,width:46,height:4),1,0xf1ab62)
        }
    }

    func map(_ info:PhoneReadout) {
        let air=info.page == .air
        text(air ? "電動の小型機":"山あい線",27,256,22,slate)
        text(info.kind,373,256,20,jade,1)
        fill(CGRect(x:20,y:287,width:360,height:142),19,0xe3ece6)
        let y:CGFloat=365
        let stop=200+150*CGFloat(Railway.stop/Railway.mouth)
        func mark(_ x:CGFloat,_ title:String) {
            dot(x,y,8.5,jade);dot(x,y,4,cream)
            text(title,x,y+33,19,ink,0.5)
        }
        if air {
            for i in 0...30 {
                let f=CGFloat(i)/30
                dot(50+300*f,y-sin(f*CGFloat.pi)*40,2.7,0x4c9381)
            }
        } else {
            let a=200+150*CGFloat(Railway.bridge.lowerBound/Railway.mouth)
            let b=200+150*CGFloat(Railway.bridge.upperBound/Railway.mouth)
            line([CGPoint(x:a+4,y:y-62),CGPoint(x:b-6,y:y+53)],22,0x87bebc)
            fill(CGRect(x:50,y:y-3,width:300,height:6),1,jade)
            mark(stop,"駅")
            text("鉄橋",(a+b)*0.5+28,y+33,18,ink,0.5)
        }
        mark(50,info.from);mark(350,info.to)
        if info.marker<=150 {
            let dx=CGFloat(info.marker)
            let altitude:CGFloat=air ? sin((dx+150)/300*CGFloat.pi)*40+9:0
            vehicle(200+dx,y-4-altitude,air,east:info.east)
        }
        text(info.showing,26,478,28,ink)
        text(info.note,27,542,22,slate)
        text(info.value,28,607,64,orange)
        text(info.unit,info.value.count==1 ? 84:133,618,24,orange)
        text(info.sub,28,668,19,slate,0,false)
    }
    func camera(_ info:PhoneReadout) {
        text(info.showing,27,243,22,slate)
        fill(VillagePhone.movie,0,ink)
        text(info.note,200,527,31,ink,0.5)
        text(info.value,200,598,23,jade,0.5)
        for x:CGFloat in [72,328] {
            let sign:CGFloat=x>200 ? 1:-1
            dot(x,598,30,0xdeebe4)
            line([CGPoint(x:x-5*sign,y:588),CGPoint(x:x+5*sign,y:598),
                  CGPoint(x:x-5*sign,y:608)],4,wood)
        }
        text(info.sub,200,665,19,slate,0.5,false)
    }
    func compose(_ info:PhoneReadout) {
        fill(CGRect(x:0,y:0,width:400,height:840),0,cream)
        banner(info)
        if info.page == .street {camera(info)} else {map(info)}
        fill(VillagePhone.action,35,jade)
        text(info.page.action,193,VillagePhone.action.midY,25,cream,0.5)
        line([CGPoint(x:329,y:728),CGPoint(x:337,y:736),CGPoint(x:329,y:744)],3.5,cream)
        fill(CGRect(x:146,y:812,width:108,height:5),2.5,ink)
    }
}

// Only a foreground interior has a handset surface. The drawing is derived
// from the owner's memories as they stand in the world currently on screen.
struct HandsetNotes {
    struct Face:Equatable {
        let note:VillageNote,kind:LifeEvent
        let name,clock:String
        let day:Int
        var author:Bool {kind == .sentNews || kind == .readReply}
        var answered:Bool {kind == .sentReply || kind == .readReply}
    }
    private var textures=[Int:(Face,MTLTexture)]()
    var activeIDs:Set<Int> {Set(textures.keys)}

    mutating func screens(_ device:MTLDevice,_ w:World,_ room:RoomPlan?,_ eye:V,_ fraction:Float)
        ->[(DeskScreen,MTLTexture)] {
        guard let room,w.horizons.smartphone else {
            if !textures.isEmpty {textures.removeAll()}
            return []
        }
        var kept=[Int:(Face,MTLTexture)](),draws=[(DeskScreen,MTLTexture)]()
        for seat in room.mats {
            let p=w.people[seat.index]
            guard p.passage?.inside==true,let resident=w.resident(p),
                  let event=resident.life?.memories.last(where:{$0.note != nil}),
                  event.day==w.day,event.tick<=w.tick,let note=event.note,
                  let other=w.lifeMember(event.other),
                  let action=RoomActivity(room,w,seat,fraction),action.choice == .smartphone,
                  action.interest>0.96,!action.arriving else {continue}
            let pose=DomesticPose(w,seat.index,fraction,action.settled,action.resting,
                                  activity:action.choice,intensity:action.interest)
            guard let screen=DeskScreen(handheld:pose,seat,room.shell),
                  distance(eye,screen.center)<4,dot(eye-screen.center,screen.normal)>0.007 else {continue}
            let face=Face(note:note,kind:event.kind,name:other.name,clock:w.clockLabel,day:event.day)
            let id=resident.id
            if let entry=textures[id],entry.0==face {kept[id]=entry}
            else if let texture=PhoneArt.paint(device,draw:{$0.composeLetter(face)}) {
                kept[id]=(face,texture)
            }
            if let frame=kept[id]?.1 {draws.append((screen,frame))}
        }
        textures=kept
        return draws
    }
}

private extension PhoneArt {
    func composeLetter(_ face:HandsetNotes.Face) {
        let white:Color=0xf8f7ef,lime:Color=0xcce4ba
        fill(CGRect(x:0,y:0,width:400,height:840),0,0x102d35)
        // A small dusk landscape on the message paper.
        dot(320,301,31,0xf9d899)
        dot(331,286,25,0x102d35)
        for j in 0..<3 {
            c.move(to:CGPoint(x:0,y:500))
            for i in 0...80 {
                let x=CGFloat(i*5)
                let h=270+72*CGFloat(j)+x*0.06
                let m=h+30*sin(x/77+CGFloat(j)*1.8)+12*sin(x/33)-3*sin(x*0.7)
                c.addLine(to:CGPoint(x:x,y:m))
            }
            c.addLine(to:CGPoint(x:400,y:840));c.addLine(to:CGPoint(x:0,y:840));c.closePath()
            let hills:[Color]=[0x20525b,0x153c43,0x0e242a]
            c.setFillColor(color(hills[j]));c.fillPath()
        }
        text(face.clock,30,35,21,white)
        fill(CGRect(x:159,y:18,width:82,height:22),11,0x06141b)
        dot(230,29,5,0x304250)
        fill(CGRect(x:332,y:26,width:35,height:16),5,white)
        fill(CGRect(x:335,y:29,width:29,height:10),2,wood)
        fill(CGRect(x:336,y:30,width:21,height:8),2,lime)
        fill(CGRect(x:368,y:31,width:3,height:6),1,white)
        line([CGPoint(x:43,y:86),CGPoint(x:30,y:99),CGPoint(x:43,y:112)],4,white)
        text(face.name,200,102,32,white,0.5)
        for i in 0..<3 {dot(342+CGFloat(i)*11,99,3.1,white)}
        fill(CGRect(x:20,y:148,width:360,height:1.5),0,0x386268)
        text("\(face.note.day)日目",200,202,21,0xc7dcd5,0.5)
        func words(_ lines:[String],_ mine:Bool,_ y:CGFloat) {
            let x:CGFloat=mine ? 78:22
            let paper:Color=mine ? lime:white
            fill(CGRect(x:x,y:y,width:300,height:130),28,paper)
            let tail=x+(mine ? 298:2)
            dot(tail,y+27,10,paper)
            dot(tail+(mine ? 8:-8),y+20,5,paper)
            for (i,s) in lines.enumerated() {
                text(s,x+20,y+44+CGFloat(i)*43,25,ink,0,false)
            }
        }
        words(face.note.message,face.author,263)
        if face.answered {
            text(face.day==face.note.day ? "返信":"\(face.day)日目に"+(face.author ? "読んだ返事":"返信"),
                 200,458,20,0xc7dcd5,0.5,false)
            words(face.note.reply,!face.author,508)
        }
        fill(CGRect(x:22,y:702,width:356,height:68),34,0x254049)
        text("メッセージ",48,736,22,0xb5ccc5,0,false)
        dot(341,736,23,0x8dcac3)
        line([CGPoint(x:331,y:738),CGPoint(x:341,y:727),CGPoint(x:351,y:738)],3,ink)
        line([CGPoint(x:341,y:727),CGPoint(x:341,y:747)],3,ink)
        fill(CGRect(x:134,y:806,width:132,height:6),3,white)
    }
}
