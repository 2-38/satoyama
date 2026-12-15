import AppKit
import simd

final class FamilyChart:NSControl {
    var cache=[String:NSImage]()
    weak var game:Game?
    var hit=[(NSRect,Int)]()
    var rows:(CGFloat,CGFloat) {
        guard let game,let id=game.genealogy?.id,let f=game.world.lineage?.members,f.indices.contains(id) else {return (0,0)}
        let m=f[id]
        return (m.parents.isEmpty ? 186:m.parents.contains(where:{!f[$0].parents.isEmpty}) ? 0:93,m.children.isEmpty ? 93:0)
    }
    var contentHeight:CGFloat {490-rows.0-rows.1}
    override var isFlipped:Bool {true}
    override func mouseDown(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        if let id=hit.first(where:{$0.0.contains(p)})?.1 {
            game?.selectFamily(Selection(group:0,id:id))
        }
    }
    override func draw(_ rect:NSRect) {
        guard let game,let id=game.genealogy?.id,let f=game.world.lineage?.members,f.indices.contains(id) else {return}
        let tick=game.world.familyTime,m=f[id]
        hit=[]
        func ink(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ c:NSColor = .white) {
            let a=NSAttributedString(string:s,attributes:[.font:NSFont.systemFont(ofSize:size,weight:.medium),.foregroundColor:c])
            a.draw(at:NSPoint(x:x-a.size().width/2,y:y))
        }
        func line(_ points:[NSPoint],_ color:NSColor = .lightGray) {
            color.setStroke()
            let l=NSBezierPath();l.lineWidth=1.35;l.move(to:points[0])
            points.dropFirst().forEach{l.line(to:$0)};l.stroke()
        }
        func face(_ person:Resident,_ x:CGFloat,_ y:CGFloat) {
            likeness(person,tick).draw(in:NSRect(x:x-19,y:y-21,width:38,height:38),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        }
        func node(_ i:Int,_ x:CGFloat,_ y:CGFloat) {
            let person=f[i],r=NSRect(x:x-47,y:y-21,width:94,height:70)
            hit.append((r,i))
            (i==id ? NSColor(calibratedRed:0.10,green:0.29,blue:0.24,alpha:1):NSColor(calibratedWhite:0.22,alpha:1)).setFill()
            NSBezierPath(roundedRect:r,xRadius:8,yRadius:8).fill()
            face(person,x,y)
            ink(person.name,x,y+15,13)
            ink("#\(i+1)  \(person.age(tick))歳"+(person.alive ? "":person.died != nil ? " 故":" 転出"),x,y+31,12.5,.white)
        }
        func branch(_ x:CGFloat,_ y:CGFloat,_ cx:CGFloat) {
            line([NSPoint(x:x,y:y+49),NSPoint(x:x,y:y+60),NSPoint(x:cx,y:y+60),NSPoint(x:cx,y:y+72)])
        }
        ink("家系図　 第\(m.generation)世代　｜　1日で2歳進む",210,9,14)
        let (offset,lower)=rows
        let mate=m.partner ?? m.unions.last?.partner
        let center:CGFloat=mate==nil ? 210:155
        for (i,parent) in m.parents.enumerated() {
            let x:CGFloat=i==0 ? 110:310
            for (j,g) in f[parent].parents.enumerated() {
                let gx=x+(j==0 ? -50:50);node(g,gx,58);branch(gx,58,x)
            }
            node(parent,x,151-offset);branch(x,151-offset,center)
        }
        node(id,center,244-offset)
        if let mate {
            line([NSPoint(x:202,y:256-offset),NSPoint(x:218,y:256-offset)],.systemOrange)
            node(mate,265,244-offset)
        }
        for (j,i) in m.children.prefix(4).enumerated() {
            let x=210+100*(CGFloat(j)-CGFloat(min(m.children.count,4)-1)/2)
            branch(center,244-offset,x);node(i,x,337-offset)
        }
        let p=m.personality,b=m.inherited.temperament
        let foot=398-offset-lower
        ink("生来 → 現在",66,foot,13,.white)
        for (j,label) in ["好奇心","社交性","慎重さ"].enumerated(){
            let x:CGFloat=158+CGFloat(j)*99
            ink(label,x,foot,13)
            ink("\(Int(b[j]*100)) → \(Int(p[j]*100))",x,foot+21,13)
        }
        ink("世帯 \(m.household+1)　\(m.origin)　子 \(m.children.count)人　　Enter で親族を選択",210,foot+53,13)
    }
}

// Small orthographic portraits share the in-world pose mesh and trait morphs.
// Off-screen or deceased members need no active world actor or GPU command queue.
extension FamilyChart {
    func likeness(_ person:Resident,_ tick:Int)->NSImage {
        let age=person.age(tick)
        let key="\(game!.archive.id)-\(person.id)-\(age<18 ? age:18+(age-18)/4)"
        if let pic=cache[key] {return pic}
        let m=Mesh()
        let t=person.died ?? person.departed ?? tick
        let a=Person(species:0,p:.zero,goal:.zero,identity:person.id)
        // Choose an open-eyed instant before the earliest blink.
        m.human(a,person.id,true,0.18,true,person,t)
        let n=112
        var z=[Float](repeating:-10,count:n*n)
        var pixels=[UInt8](repeating:0,count:4*n*n)
        let growth=person.stature(t),young=1-smooth(0,16,Float(person.age(t)))
        let frame=HeadProfile(person,t,young,growth)
        let scale=390/frame.apparent
        let origin=growth*(1.63-0.14*young)
        let light=normalize(V(-0.54,0.71,0.9))
        let points=m.v.map { q in V(q.p.x*scale+56,56-(q.p.y-origin)*scale,q.p.z) }
        for j in stride(from:0,to:m.i.count,by:3) {
            let i=Int(m.i[j]),k=Int(m.i[j+1]),l=Int(m.i[j+2])
            let p=points[i],q=points[k],r=points[l]
            let lo=simd_min(p,simd_min(q,r)),hi=simd_max(p,simd_max(q,r))
            if lo.y>=112 || hi.y<0 || lo.x>=112 || hi.x<0 || !lo.x.isFinite || !lo.y.isFinite {continue}
            let u=q-p,v=r-p,det=u.x*v.y-u.y*v.x
            if abs(det)<0.0001 {continue}
            for y in max(0,Int(lo.y))...min(n-1,Int(hi.y)) {
                for x in max(0,Int(lo.x))...min(n-1,Int(hi.x)) {
                    let dx=Float(x)-p.x,dy=Float(y)-p.y
                    let b=(dx*v.y-dy*v.x)/det,c=(dy*u.x-dx*u.y)/det,a=1-b-c
                    if min(a,b,c)<0 {continue}
                    let index=y*n+x,depth=a*p.z+b*q.z+c*r.z
                    if z[index]>=depth {continue}
                    z[index]=depth
                    let q0=m.v[i],q1=m.v[k],q2=m.v[l]
                    let normal=q0.n.xyz*a+q1.n.xyz*b+q2.n.xyz*c
                    let lightness=0.64+0.54*max(0,dot(normal,light))
                    var value=(q0.c.xyz*a+q1.c.xyz*b+q2.c.xyz*c)*lightness
                    if q0.n.w==30 {
                        // For eyes, RGB stores a viewing axis. Use the same
                        // iris coordinates as Metal, even for deceased kin.
                        let uv=a*P(q0.p.w,q0.c.w)+b*P(q1.p.w,q1.c.w)+c*P(q2.p.w,q2.c.w)
                        let radius=length(uv)
                        let sclera=smooth(0.9,1.12,radius)
                        let pigment=V(0.073,0.043,0.033)+V(0.16,0.098,0.064)*smooth(0.35,0.69,radius)
                        let white=V(0.81,0.75,0.68)*(1-0.22*smooth(1.1,2.1,abs(uv.x)))
                        value=(pigment*(1-sclera)+white*sclera)*(0.72+0.18*sat(normal.z))
                        value+=V(repeating:0.45*(1-smooth(0.10,0.33,length(uv-P(-0.30,0.25)))))
                    } else if q0.n.w>30.5 && q0.n.w<31.5 {
                        let x=q0.p.w*a+q1.p.w*b+q2.p.w*c
                        let d=abs(x-(x*4).rounded()*0.25)
                        let y=q0.c.w*a+q1.c.w*b+q2.c.w*c
                        let brow=(d-0.033)*52
                        let y0:Float=0.014-0.00415*brow*brow+0.00042*brow
                        let density=(1-smooth(0.0,0.0034,abs(y-y0)))*(1-smooth(0.66,1.1,abs(brow)))
                        value*=1-0.49*density
                    } else if q0.n.w==38 {
                        let grain=q0.p.w*a+q1.p.w*b+q2.p.w*c
                        value*=1.17+0.12*sin(grain*2.45)
                    }
                    for h in 0...2 {pixels[index*4+h]=UInt8(sat(value[h])*255)}
                    pixels[index*4+3]=255
                }
            }
        }
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        let cg=CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:4*n,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
        let pic=NSImage(cgImage:cg,size:NSSize(width:n,height:n))
        if cache.count>150 {cache.removeAll()}
        cache[key]=pic
        return pic
    }
}
