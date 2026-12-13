import MetalKit
extension Critter {
    func focus(_ t:Float)->V {
        let phase=t*2+Float(id)
        var o=pos(p)
        switch species {
        case .fish:o.y=0.004
        case .heron:o.y=max(0.006,o.y)+0.38
        case .firefly:o.y=0.87+0.29*sin(phase)
        case .bat:o.y=3.85+0.78*cos(phase)
        case .sparrow:o.y+=(state != "休息" && pace>0 ? 1.6+sin(phase):0.02)+0.09
        case .butterfly:o.y+=state != "休息" ? 0.76+0.19*sin(phase*1.9):0.035
        case .hare,.fox:o.y+=species == .hare ? 0.18:0.32
        }
        return o
    }
}
extension Mesh {
    func butterfly(_ a:Critter,_ size:Float,_ phase:Float,_ near:Bool){
        let d=Divergence.traits(a)
        let amber=rgb(0xffbd4e)*(1-d.x)+rgb(0xe0ecff)*d.x
        let edge=rgb(0x392727)
        let flap=a.state=="休息" ? 1.23:0.38+0.91*sin(phase*13)
        if near {oval(.zero,V(0.002,0.002,0.014)*size,edge,9,8)}
        for s:Float in [-1,1] {
            let x=V(s*cos(flap),sin(flap),0)*size
            let n=V(-s*sin(flap),cos(flap),0)
            let z=south*size
            if near {rod(z*0.009,z*0.024+x*0.008,0.00033,0.00018,edge,9,4)}
            for front in [true,false] {
                func ray(_ i:Int)->V {
                    let u=Float(i)/(near ? 22:7)
                    let h=sin(u*3.14159)
                    let w:Float=front ? 0.041:0.028
                    let l:Float=front ? 0.025:-0.021
                    return x*(w*pow(max(0,h),0.5))+z*(l*u+(front ? 0.013:-0.006)*h)
                }
                for k in 0..<(near ? 22:7) {
                    let l=ray(k),r=ray(k+1)
                    let band=0.68+0.26*d.y
                    quad(.zero,l*band,r*band,.zero,amber,9,n)
                    quad(l*band,l,r,r*band,edge,9,n)
                    if near && k%3==0 {
                        let p=(l+r)*0.5
                        rod(.zero,p*band,0.00022,0.00009,edge,9,3)
                        oval(p*((1+band)*0.5)+n*0.0001,V(repeating:0.0007+0.00065*d.y)*size,rgb(0xffecd1),9,5)
                    }
                }
            }
        }
    }
}
extension Game {
    func registerName() {
        guard replay==nil,!testing,let b=world.ecology.divergence?.branch else {return}
        let alert=NSAlert()
        alert.messageText="架空種 #\(b.id) に名前をつける"
        let field=NSTextField(string:b.name)
        field.frame=NSRect(x:0,y:0,width:240,height:26)
        alert.accessoryView=field
        alert.addButton(withTitle:"決定");alert.addButton(withTitle:"取消")
        if alert.runModal() == .alertFirstButtonReturn {
            let name=String(field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).prefix(12))
            if !name.isEmpty {archive.rename(name);refresh();save()}
        }
    }
    func fieldGuide(_ w:World)->String {
        guard let d=w.ecology.divergence else {return "観察中"}
        let n=w.ecology.animals.filter{$0.species == .butterfly && $0.branch==nil}.count
        let status=w.tick<d.crossingAt ? "川で隔離":"両岸を往来"
        var title="\n蝶の系統樹　　"+status+"\n\n共通祖先　里の蝶　現在 "+String(n)+" 匹\n│\n"
        guard let b=d.branch else {
            return title+"東岸と西岸の花畑\n\n両岸の成体 第\(d.observedGeneration)世代\n複数形質の差が続いた世代　\(d.streak)\n\nY 閉じる"
        }
        title+="└ \(b.name)　ゲーム内架空種\n#\(b.id)　西岸　\((b.born+800)/2400+1)日目　 第\(b.generation)世代\n"
        title+=b.extinct.map{"\(($0+800)/2400+1)日目に絶滅"} ?? "現在 \(w.ecology.animals.filter{$0.branch==b.id}.count) 匹"
        let d0=b.differences
        title+="\n\n分岐時の平均との差　西 − 東\n色素　　斑紋　　探索\n"+String(format:"%+.2f　%+.2f　%+.2f",d0.x,d0.y,d0.z)
        title+="\n求愛受容率の比　\(Int(b.acceptance*100))%\n花蜜の消費累計　\(Int(b.nectar))\n\nY 閉じる　Enter 命名　D 追跡"
        return title
    }
}
func branchFilm(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.guide=true
    var w=World(seed:17)
    r.camera=Camera(center:V(0,0.62,9),yaw:0.12,pitch:0.86,radius:14)
    try movie(r,"divergence",300){i in
        for _ in 0..<161 {w.step()}
        if i%5==0 {g.archive.world=w;g.snapshotHUD()}
        return w
    }
    for _ in 0..<7200 {
        if w.hour>8 && w.hour<16 && !w.rain {break};w.step()
    }
    for west in [false,true] {
        guard let a=w.ecology.animals.first(where:{$0.species == .butterfly && ($0.branch != nil)==west && $0.size(w.tick)>0.96}) else {print("missing",west);continue}
        let name=west ? "descendant":"ancestor"
        g.archive.world=w;g.wildlifeID=a.id;g.snapshotHUD()
        r.camera=Camera(center:a.focus(w.seconds-0.1),yaw:0.32,pitch:1.03,radius:0.24)
        try capture(r,w,name+".png")
        try movie(r,name,150){i in
            if i%3==0 {w.step()}
            r.fraction=Float(i%3)/3
            let t=w.seconds+(r.fraction-1)*0.1
            if let b=w.ecology.animals.first(where:{$0.id==a.id}) {
                r.camera.center=b.focus(t)
            }
            if i%8==0 {g.archive.world=w;g.snapshotHUD()}
            return w
        }
    }
}
