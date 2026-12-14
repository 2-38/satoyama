import MetalKit

// Exercise the real meshes, input and kinship paths without modifying the
// archive to manufacture a relative or teleporting either bird.
func sparrowForms(_ r:Renderer) throws {
    let sparrow=FieldBird.sparrow
    var samples=0
    var billGap:Float=100
    for detail in [false,true] {
        for age:Float in [0,0.55,1] {
            for frame in 0..<61 {
                let t=Float(frame)/60
                let spread:Float=frame==0 ? 1:smooth(0.32,0.7,t)
                let flight=SparrowFlight(height:spread*1.4,spread:spread)
                let m=Mesh()
                m.treeSparrow(t,0.89*sin(t*48),spread>0,true,flight,age:age,near:detail)
                Study.require(!m.i.isEmpty && m.i.count%3==0 && Int(Study.value(m.i.max()))<m.v.count)
                Study.require(m.v.allSatisfy{length_squared($0.p).isFinite && length_squared($0.c).isFinite && abs(length_squared($0.n.xyz)-1)<0.001})
                samples+=1
                if frame==0 {
                    let z=m.v.map{$0.p.z},x=m.v.map{$0.p.x}
                    let length=(Study.value(z.max())-Study.value(z.min()))*1000
                    let span=(Study.value(x.max())-Study.value(x.min()))*1000
                    print("reference mm",detail,age,length,span,"triangles",m.i.count/3)
                    fflush(stdout)
                    Study.require(abs(length-sparrow.form.lengthMM)<1 && abs(span-Study.value(sparrow.form.spanMM))<1)
                }
                if spread==0 {
                    // Both feet stay in contact during the entire feeding
                    // stroke. Count only toe vertices, not the lowered bill.
                    for side:Float in [-1,1] {
                        let toes=m.v.filter{$0.p.x*side>0.003 && abs($0.p.z)<0.018}
                        let gap=Study.value(toes.map{$0.p.y}.min(),"missing toes")+sparrow.height
                        Study.require(abs(gap)<0.001)
                    }
                    let front=m.v.filter{$0.p.z>0.035 && abs($0.p.x)<0.002}
                    if let low=front.map({$0.p.y}).min() {billGap=min(billGap,low+sparrow.height)}
                }
            }
        }
    }
    print("tested poses",samples,"nearest bill to ground mm",billGap*1000)
    fflush(stdout)
    Study.require(abs(billGap)<0.002)
    _=NSApplication.shared
    let g=Game(r,true)
    g.isPaused=true;g.stillUI=true
    g.resize()
    let region=Region.japan(false)
    let setting=Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:1)
    g.archive=Archive(seed:81,setting:setting,region:region)
    r.region(region,81)
    let enc=JSONEncoder()
    enc.outputFormatting = .sortedKeys
    func press(_ s:String,_ shift:Bool=false) {
        let e=Study.value(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:shift ? [.shift]:[],timestamp:0,windowNumber:0,context:nil,characters:s,charactersIgnoringModifiers:s,isARepeat:false,keyCode:0),"no key event")
        g.keyDown(with:e)
    }
    g.command(100);press("k")
    Study.require(g.genealogy==nil && g.watchBird && g.birdSlot==0 && g.note.stringValue.contains("記録"))
    // Independently read upward faces of the asphalt mesh, including
    // the white lines. Test where the legs meet the pavement, prior to
    // the small intentional penetration of the claw tips.
    let road=Mesh()
    road.streets(3)
    let tops=stride(from:0,to:road.v.count,by:4).compactMap { j -> (V,V)? in
        guard j+3<road.v.count else {return nil}
        let a=road.v[j],b=road.v[j+2]
        guard a.n.y>0.99,(a.n.w==0 || a.n.w==3),(0.58...0.62).contains(a.p.y) else {return nil}
        return (simd_min(a.p.xyz,b.p.xyz),simd_max(a.p.xyz,b.p.xyz))
    }
    Study.require(tops.count==48)
    func elevation(_ p:P)->Float {
        var y=floorY(p)
        for (lo,hi) in tops where p.x>=lo.x && p.x<=hi.x && p.y>=lo.z && p.y<=hi.z {y=max(y,hi.y)}
        return y
    }
    var oldDepth:Float=0,newDepth:Float=0
    var grounded=0
    func sample(_ w:World) {
        guard w.era>=3 else {return}
        for b in w.ecology.animals where b.species == .sparrow && b.flight?.height==0 {
            let feet=FieldBird.sparrowCenter(w,b,w.seconds,b.size(w.wildTime))
            let scale=b.size(w.wildTime)*(b.genes.map{0.93+0.14*$0[2]} ?? 1)
            let y=elevation(b.p)
            if y==floorY(b.p) {continue}
            oldDepth=max(oldDepth,y-floorY(b.p))
            newDepth=max(newDepth,abs(y-(feet.y-sparrow.height*scale)))
            grounded+=1
        }
    }
    var count=0
    for tick in [0,1250,2400,2920,4850,6430] {
        while g.world.tick<tick {g.archive.forward();sample(g.world)}
        let w=g.world
        let initial=try enc.encode(w)
        guard Watch.slots(w).contains(4) else { continue }
        g.command(104)
        let first=g.observedSparrow
        let initialBranch=r.underground.branch
        press("\t")
        let second=g.observedSparrow
        press("\u{19}",true)
        Study.require(first != nil && first != second && g.observedSparrow==first && r.underground.branch==initialBranch)
        let ids=w.ecology.animals.filter{FieldBird.inView($0,w) || $0.id==first}.map(\.id)
        var seen=Set<Int>()
        for _ in ids {
            let id=Study.value(g.observedSparrow)
            Study.require(seen.insert(id).inserted)
            guard let a=w.ecology.animals.first(where:{$0.id==id}) else {Study.fail()}
            if a.mother>0,ids.contains(a.mother),ids.contains(a.father) {
                press("k")
                func check(_ expected:Int) {
                    Study.require(g.genealogy?.group==2 && g.genealogy?.id==expected)
                    Study.require(g.observedSparrow==expected && g.watchBird && g.birdSlot==4)
                    Study.require(g.follow==nil && g.wildlifeID==nil && g.note.stringValue.contains("#\(expected)"))
                    let bird=Study.value(w.ecology.animals.first{$0.id==expected})
                    let focus=FieldBird.sparrowCenter(w,bird,w.seconds,bird.size(tick))
                    Study.require(distance(focus,r.camera.center)<1e-5)
                }
                func jump(_ id:Int,_ role:String) {
                    let item=Study.value(g.familyChoices().items.first{$0.tag==id})
                    Study.require(item.title.hasPrefix(role))
                    g.showRelative(item);check(id)
                }
                check(id)
                if count<2 || (w.hour>6 && w.hour<18 && count%2==0) {
                    r.fraction=1;r.reportHUD=nil
                    try capture(r,w,"bird-\(tick)-\(id).png",1600,900)
                    g.snapshotHUD()
                    try capture(r,w,"family-\(tick)-\(id).png",1600,900)
                    r.reportHUD=nil
                }
                jump(a.mother,"母");jump(id,"子")
                jump(a.father,"父");jump(id,"子")
                print("round trip",tick,id,a.mother,a.father,a.state)
                count+=1
                press("k")
                Study.require(g.genealogy==nil && g.observedSparrow==id)
            }
            press("\t")
        }
        Study.require(Set(ids)==seen && first==g.observedSparrow)
        let end=try enc.encode(g.world)
        Study.require(end==initial)
        print("unchanged",tick,"individuals",seen.count)
        fflush(stdout)
    }
    print("paved samples",grounded,"max ankle offset mm before",oldDepth*1000,"after",newDepth*1000)
    fflush(stdout)
    Study.require(count>0 && grounded>0 && oldDepth>0.02 && newDepth<0.0001)
    g.command(18)
    let before=r.underground.branch
    press("\t")
    Study.require(r.underground.branch != before)
    g.command(42);press("k")
    Study.require(g.genealogy?.group==0 && !g.watchBird)
    print("complete",samples,"poses,",count,"family visits, human and underground OK")
}
