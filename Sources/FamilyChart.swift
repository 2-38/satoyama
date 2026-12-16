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
        game?.window?.makeFirstResponder(game)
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
        let n=FamilyPortrait.side
        let pixels=FamilyPortrait.rgba(person,tick)
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        let cg=CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:4*n,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
        let pic=NSImage(cgImage:cg,size:NSSize(width:n,height:n))
        if cache.count>150 {cache.removeAll()}
        cache[key]=pic
        return pic
    }
}
