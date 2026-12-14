import MetalKit
extension Critter {
    func focus(_ t:Float, in w:World?=nil)->V {
        let phase=t*2+Float(id)
        var o=pos(p)
        switch species {
        case .fish:o.y=0.004
        case .heron:o.y=max(0.006,o.y)+0.38
        case .firefly:o.y=0.87+0.29*sin(phase)
        case .bat:o.y=3.85+0.78*cos(phase)
        case .sparrow:
            if let w { return FieldBird.sparrowCenter(w,self,t,size(w.wildTime)) }
            o.y += (flight?.height ?? (state != "休息" && pace>0 ? 1.6+sin(phase):0)) + FieldBird.sparrow.height
        case .butterfly:o.y+=state != "休息" ? 0.76+0.19*sin(phase*1.9):0.035
        case .hare,.fox:o.y+=species == .hare ? 0.18:0.32
        }
        return o
    }
}
extension Mesh {
    func butterfly(_ a:Critter,_ size:Float,_ phase:Float,_ near:Bool){
        let d=Divergence.traits(a)
        let amber=rgb(0xc55d0e)*(1-d.x)+rgb(0xd6e9ff)*d.x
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
                    let band=0.52+0.42*d.y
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
#if !SAVER
extension Game {
    func selectedBranch(_ w:World)->Branch? {
        let entries=w.ecology.lineages
        return entries.isEmpty ? nil:entries[guidePage%entries.count]
    }
    func registerName() {
        guard replay==nil,!testing,let b=selectedBranch(world) else {return}
        let alert=NSAlert()
        alert.messageText="架空種 #\(b.id) に名前をつける"
        let field=NSTextField(string:b.name)
        field.frame=NSRect(x:0,y:0,width:240,height:26)
        alert.accessoryView=field
        alert.addButton(withTitle:"決定");alert.addButton(withTitle:"取消")
        if alert.runModal() == .alertFirstButtonReturn {
            let name=String(field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).prefix(12))
            if !name.isEmpty {archive.rename(name,b.id);refresh();save()}
        }
    }
    func fieldGuide(_ w:World)->String {
        guard let d=w.ecology.divergence else {return "観察中"}
        let n=w.ecology.animals.filter{$0.species == .butterfly && $0.branch==nil}.count
        let status=w.tick<d.crossingAt ? "川で隔離":"両岸を往来"
        var title="\n蝶の系統樹　　"+status+"\n\n共通祖先　里の蝶　現在 "+String(n)+" 匹\n│\n"
        guard let b=selectedBranch(w) else {
            let count=w.ecology.animals.filter{$0.species == .butterfly && $0.p.x<0}.count
            return title+"西岸　\(count) 匹　　東岸　\(n-count) 匹\n\n両岸の成体 第\(d.observedGeneration)世代\n複数形質の差が続いた世代　\(d.streak)\n\nY 閉じる"
        }
        let kind=b.kind ?? .butterfly
        let entries=w.ecology.lineages
        let count=w.ecology.animals.filter{$0.species==kind && $0.branch==nil}.count
        title="\n系統樹　"+String(guidePage%entries.count+1)+" / "+String(entries.count)+"　 Q 次の系統\n\n共通祖先　"+kind.name+"　現存 "+String(count)+" 匹\n"
        if let parent=entries.first(where:{$0.id==b.ancestor}) {title+="└ "+parent.name+"　#"+String(parent.id)+"\n　"}
        title+="└ \(b.name)　ゲーム内架空種\n#\(b.id)　\(b.region)　\(w.season == nil ? (b.born+800)/2400+1:b.born/80+1)日目　 第\(b.generation)世代\n"
        title+=b.extinct.map{"\(w.season == nil ? ($0+800)/2400+1:$0/80+1)日目に絶滅"} ?? "現在 \(w.ecology.animals.filter{$0.branch==b.id}.count) 匹"
        let d0=b.differences
        title+="\n\n分岐時の形質差　新系統 − 祖先群\n色素　　斑紋　　探索\n"+String(format:"%+.2f　%+.2f　%+.2f",d0.x,d0.y,d0.z)
        title+="\n求愛受容率の比　\(Int(b.acceptance*100))%\n"+(kind == .fish ? "水中餌":"花蜜")+"の消費累計　\(Int(b.nectar))\nY 閉じる　Enter 命名　D 追跡"
        if kind == .butterfly {title+="\nX 左 祖先群　右 新系統　同寸比較"}
        return title
    }
}
func branchFilm(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.guide=true
    // Natural separation in the current simulation. The old seed-17
    // recording is still checked separately in splitRecovery().
    var w=World(seed:1)
    r.camera=Camera(center:V(0,1.18,10),yaw:Float.pi,pitch:0.19,radius:7.5)
    try movie(r,"divergence",300){i in
        for _ in 0..<161 {w.step()}
        if i%5==0 {g.archive.world=w;g.snapshotHUD()}
        return w
    }
    for _ in 0..<7200 {
        if w.hour>8 && w.hour<16 && !w.rain {break};w.step()
    }
    if let id=w.ecology.divergence?.branch?.id {
        g.archive.world=w
        g.snapshotHUD()
        print("observed split",w.tick,id,w.ecology.divergence!.branch!.born)
        r.compareLineage=id
        try capture(r,w,"matched.png")
        r.compareLineage=nil
    }
    for west in [false,true] {
        guard let a=w.ecology.animals.first(where:{$0.species == .butterfly && ($0.branch != nil)==west && $0.size(w.wildTime)>0.96}) else {print("missing",west);continue}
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

// Compare the nearest adult to each population mean on the same plane.
#endif
extension Mesh {
    func specimens(_ w:World,_ id:Int)->Bool {
        guard let b=w.ecology.lineages.first(where:{$0.id==id}),b.kind != .fish else {return false}
        func representative(_ branch:Int?)->Critter? {
            let group=w.ecology.animals.filter{$0.species == .butterfly && $0.branch==branch && $0.size(w.wildTime)>0.99}
            guard !group.isEmpty else {return nil}
            let mean=group.reduce(V.zero){$0+Divergence.traits($1)}/Float(group.count)
            return group.min{distance(Divergence.traits($0),mean)<distance(Divergence.traits($1),mean)}
        }
        guard var first=representative(b.ancestor),var second=representative(id) else {return false}
        first.state="比較";second.state="比較"
        pose()
        box(V(0,0.96,0),V(1,0.015,1),rgb(0x898575),9)
        for (a,x) in [(first,Float(-0.083)),(second,Float(0.017))] {
            pose(V(x,1,0),Float.pi)
            butterfly(a,1,-0.033,true)
        }
        pose()
        return true
    }
}
