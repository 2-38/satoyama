import MetalKit
extension Critter {
    var canObserve:Bool {state != "休息" || (species != .firefly && species != .bat)}
    var tracksInFlight:Bool {
        species == .firefly || species == .bat || species == .butterfly || species == .sparrow
    }
    var closestLens:Float {
        switch species {
        case .firefly:return 0.041
        case .butterfly:return 0.079
        case .bat:return 0.153
        case .sparrow:return 0.16
        case .fish:return 0.093
        default:return 0.24
        }
    }
    func inspection(_ w:World,_ t:Float,_ roots:[P]=[],_ cover:[F]=[])->Camera {
        let f=size(w.wildTime)
        let preset:V
        switch species {
        case .firefly:preset=V(1.24,0.19,0.074)
        case .bat:preset=V(0.63,0.36,0.365)
        case .butterfly:preset=V(0.45,0.96,0.154)
        case .fish:preset=V(1.18,0.029,0.207)
        case .heron:preset=V(0.86,0.13,1.83)
        case .sparrow:preset=V(0.87,0.23,0.333)
        case .fox:preset=V(0.93,0.22,1.64)
        case .hare:preset=V(0.97,0.24,0.865)
        }
        let center=focus(t,in:w)
        var view=Camera(center:center,yaw:heading+preset.x,pitch:preset.y,radius:max(closestLens,f*preset.z))
        if species == .fish {
            // Face the deep channel on the outside of a bend so a
            // boulder at the bank cannot cover the subject on entry.
            let angle=view.yaw
            func score(_ c:Camera)->Float {
                let bank=abs(c.eye.x-stream(c.eye.z))
                let conflict=w.ecology.animals.filter{$0.species == .fish && $0.id != id}.reduce(Float(0)) { value,a in
                    let d=a.p-P(c.eye.x,c.eye.z)
                    return value+max(0,0.14-length(d))*6
                }
                return 2.61*max(0,bank-0.956)+conflict
            }
            var best=score(view)
            for turn:Float in [-2.36,0.67,-3.03] {
                var c=view;c.yaw=angle+turn
                let cost=score(c)
                if cost+0.001<best {view=c;best=cost}
            }
        }
        // Evaluate only on entry. Subsequent orbit and scroll gestures belong
        // to the player, even if an animal overtakes the subject later.
        if species == .hare || species == .fox || species == .sparrow || species == .heron {
            let here=P(center.x,center.z)
            let neighbors=w.ecology.animals.filter{$0.id != id && $0.canObserve && distance_squared(here,$0.p)<9}
            let trees=roots.filter{distance_squared(here,$0)<9}
            func score(_ c:Camera)->Float {
                let axis=(c.eye-center)/c.radius
                let ray=P(axis.x,axis.z)
                var penalty:Float=0
                for tree in trees {
                    let diff=tree-here
                    let d=dot(ray,diff)/max(0.01,dot(ray,ray))
                    if d>0 {penalty+=36*(1-smooth(0.16,0.41,distance(here+ray*min(d,c.radius),tree)))}
                }
                func blocker(_ mid:V,_ r:Float) {
                    let d=dot(axis,mid-center)
                    guard d > -r*0.6 && d<c.radius+r else {return}
                    let clear=distance(mid,center+axis*max(0,min(d,c.radius)))
                    penalty+=(0.75+2.5*sat(d/c.radius))*(1-smooth(r*0.8,r+c.radius*0.36,clear))
                }
                for section in cover { blocker(section.xyz,section.w) }
                for a in neighbors {
                    switch a.species {
                    case .hare,.fox:
                        let k:Float=a.size(w.wildTime)*(a.species == .hare ? 0.125:0.194)
                        let mid=a.focus(t,in:w)
                        blocker(mid,k)
                        blocker(mid+dir(a.heading)*k,k*0.77)
                        blocker(mid-dir(a.heading)*k,k*0.84)
                    case .heron:blocker(a.focus(t,in:w),0.24)
                    default:break
                    }
                }
                for a in w.people where distance_squared(here,a.p)<9 {
                    let h:Float=a.species==0 ? 1.65:0.56
                    let base=pos(a.p)
                    for k:Float in [0.19,0.50,0.84] {blocker(base+up*(h*k),0.24)}
                }
                for u:Float in [0.27,0.61,1] {
                    let p=center+axis*(c.radius*u)
                    if p.y<ground(P(p.x,p.z))+0.02 {penalty+=25}
                }
                return penalty
            }
            var best=score(view)
            for add:Float in [0,0.29,0.53] where best>0.01 {
                for yaw in [-preset.x,0.43,-0.43,1.41,-1.41,preset.x] {
                    let trial=Camera(center:center,yaw:heading+yaw,pitch:preset.y+add,radius:view.radius)
                    let value=score(trial)+0.27*add+0.2*abs(abs(yaw)-preset.x)
                    if value<best {best=value;view=trial}
                }
            }
        }
        return view
    }
    func wadingPoint(_ w:World,_ scale:Float,_ paving:Paving.Plan?=nil)->V {
        var o=w.footing(p,paving)
        let edge=p.x-stream(p.y)
        let water=1-smooth(1.64,1.86,abs(edge))
        o.x-=edge*(0.343*water*smooth(0.44,1.57,abs(edge)))
        o.y=max(-0.118*scale,ground(P(o.x,o.z))) * water + o.y*(1-water)
        return o
    }
    func focus(_ t:Float, in w:World?=nil)->V {
        let phase=t*2+Float(id)
        var o=pos(p)
        switch species {
        case .fish:o.y=w.map{swimmingLevel(t,size($0.wildTime)*frameScale)} ?? 0.004
        case .heron:
            if let w {
                let k=size(w.wildTime)*frameScale
                return wadingPoint(w,k)+up*(0.524*k)+dir(heading)*(0.052*k)
            }
            o.y=max(0.006,o.y)+0.38
        case .firefly:o.y=0.87+0.29*sin(phase)
        case .bat:o.y=3.85+0.78*cos(phase)+0.022*(w.map{size($0.wildTime)} ?? 0)
        case .sparrow:
            if let w { return FieldBird.sparrowCenter(w,self,t,size(w.wildTime)) }
            o.y += (flight?.height ?? (state != "休息" && pace>0 ? 1.6+sin(phase):0)) + FieldBird.sparrow.height
        case .butterfly:o.y+=state != "休息" ? 0.76+0.19*sin(phase*1.9):0.035
        case .hare,.fox:
            let k=w.map{size($0.wildTime)} ?? 1
            o.y+=(species == .hare ? 0.149:0.279)*k
            if w != nil {o+=dir(heading)*(species == .hare ? 0.039:0.064)*k}
        }
        return o
    }
}
#if !SAVER
extension Renderer {
    func wildlifeLens(_ a:Critter,_ w:World)->Camera {
        let mid=a.focus(w.seconds,in:w)
        var objects=[F]()
        let range:Float=a.species == .fox || a.species == .heron ? 2.1:1.0
        if a.species == .fox || a.species == .hare || a.species == .sparrow || a.species == .heron {
            for j in w.lots.indices where distance_squared(w.site(j),a.p)<121 {
                guard let parts=tiles[j]?.1.parts else {continue}
                for section in parts.chunks where distance(mid,section.center)<section.radius+range {
                    for i in section.start..<section.end {
                        let item=parts.items[i],p=item.transform.anchor.xyz
                        guard distance(p,mid)<item.radius+range else {continue}
                        switch item.shape {
                        case .pebble:objects.append(F(p,item.radius*0.81))
                        case .bough,.sugi,.spray:
                            objects.append(F(p+item.transform.z.xyz*0.5,item.size*0.53))
                        default:break
                        }
                    }
                }
            }
        }
        return a.inspection(w,w.seconds,groveRoots,objects)
    }
    // Check the same attached foliage that is actually in the scene. Tree
    // bases alone cannot distinguish a bare trunk from a bat inside a crown.
    func wildlifeEntry(_ choices:[Critter],_ w:World)->Int {
        guard let kind=choices.first?.species, choices.count>1,
              kind == .bat || kind == .fox || kind == .hare || kind == .sparrow else {return 0}
        let roots=groveRoots
        func obstruction(_ a:Critter)->Float {
            let r=a.size(w.wildTime)*(kind == .fox ? 0.41:kind == .hare ? 0.29:0.16)
            var cost:Float=0
            for q in roots {
                let d=distance(a.p,q)
                cost+=2*(1-smooth(r+0.16,r+0.65,d))
                if kind == .bat {cost+=0.4*(1-smooth(0,3.1,d))}
            }
            if kind != .bat {
                for b in w.ecology.animals where b.id != a.id && (b.species == .fox || b.species == .hare) {
                    let margin:Float=r+(b.species == .fox ? 0.57:0.36)
                    cost+=2*(1-smooth(margin*0.55,margin,distance(a.p,b.p)))
                }
            }
            let mid=a.focus(w.seconds,in:w)
            for j in w.lots.indices where distance_squared(w.site(j),a.p)<100 {
                guard let parts=tiles[j]?.1.parts else {continue}
                for section in parts.chunks where distance(mid,section.center)<section.radius+r+0.37 {
                    for k in section.start..<section.end {
                        let item=parts.items[k]
                        let p=item.transform.anchor.xyz
                        switch item.shape {
                        case .pebble:
                            cost+=1.5*(1-smooth(0,r+item.radius*0.88,distance(mid,p)))
                        case .bough,.sugi,.spray:
                            let tip=p+item.transform.z.xyz*0.5
                            let span=item.size*0.65+r
                            cost+=0.6*(1-smooth(span*0.24,span+0.15,distance(tip,mid)))
                        default:continue
                        }
                    }
                }
            }
            return cost
        }
        var index=0,least=Float.infinity
        for (k,a) in choices.enumerated() {
            let cost=obstruction(a)
            if cost<least {least=cost;index=k}
            if cost==0 {break}
        }
        return index
    }
}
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
        for (a,x) in [(first,Float(-0.053)),(second,Float(0.053))] {
            pose(V(x,1,0),Float.pi)
            fritillary(a,a.frameScale,-0.033,0.187)
        }
        pose()
        return true
    }
}
