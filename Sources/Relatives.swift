import MetalKit
struct Selection {
    var group:Int // people, pets, wildlife
    var id:Int
    func relatives(_ w:World)->[(Int,String)] {
        if group==0,let entries=w.lineage?.members,entries.indices.contains(id) {
            let m=entries[id]
            return (m.parents.map{($0,"親")}+m.unions.map{($0.partner,"配偶者")}+m.children.map{($0,"子")}).map{($0.0,$0.1+"　"+entries[$0.0].name)}
        }
        let stock=group==1 ? w.kennel?.stock:w.ecology.stock
        guard let p=stock?.family[id],let f=stock?.family else {return []}
        let children=f.values.filter{$0.mother==id || $0.father==id}.map{$0.id}.sorted()
        let parents=[(p.mother,"母"),(p.father,"父")].filter{f[$0.0] != nil}
        return parents.map{($0.0,$0.1+" #"+String($0.0))}+children.map{($0,"子 #"+String($0))}
    }
    func text(_ w:World)->String {
        func scores(_ v:V)->String { [v.x,v.y,v.z].map{String(Int($0*100))}.joined(separator:"　  ") }
        if group==0,let entries=w.lineage?.members,entries.indices.contains(id) {
            let m=entries[id]
            let status:String
            if !m.alive {status=m.died != nil ? "故人":"転出"}
            else if w.shelterNote(m) != nil {
                status=w.builtDoor(m.home) ? "一時滞在 #\(m.home+1)":"野営地"
            } else {status=m.home<0 ? "仮住まい":"住居 "+String(m.home+1)}
            let names:([Int])->String={ids in ids.isEmpty ? "—":ids.map{entries[$0].name}.joined(separator:"・")}
            let pair=m.unions.map{$0.partner}
            return """
            家系図　　第\(m.generation)世代　#\(id+1)
            \(names(m.parents))
            │
            \(m.name)　\(m.age(w.familyTime))歳　\(status)
            配偶者歴　\(names(pair))
            │
            子　\(names(m.children))

            \(m.origin)　世帯 \(m.household+1)
            　　 好奇心　社交性　慎重さ
            先天　\(scores(m.inherited.temperament))
            現在　\(scores(m.personality))

            K 閉じる　Enter 親族を選ぶ
            """
        }
        let stock=group==1 ? w.kennel?.stock:w.ecology.stock
        guard let p=stock?.family[id],let s=stock else {return "記録なし"}
        let title=group==1 ? (p.kind==1 ? "犬":"猫"):Species.allCases[p.kind].name
        let wild=w.ecology.animals.first{$0.id==id}
        let live=group==1 ? w.people.contains{$0.pet?.id==id}:wild != nil
        var status=live ? "生存":"記録"
        if group==2,let a=wild,a.species == .sparrow {status=SparrowNesting.stageLabel(w,a)}
        let nestLine=(group==2 && p.kind==Species.sparrow.rawValue) ? SparrowNesting.summaryLine(w,id).map{"\n"+$0} ?? "":""
        let summary=s.cohorts(p.kind).suffix(4).map{ g in
            "第\(g.0)世代　\(g.1)体　\(g.2*100/g.1)%　\(g.3)体"
        }.joined(separator:"\n")
        return """
        \(title)　#\(id)　\(status)　\(p.genes.mutated ? "変異あり":"")\(nestLine)
        第\(p.generation)世代　色素指数 \(Int(p.pigment*100))
        親　\(p.mother==0 ? "初代":"母 #"+String(p.mother)+"　父 #"+String(p.father))
        子　\(p.offspring)体
        探索　社交性　警戒心
        \(scores(p.genes.temperament))

        各世代の出生累計・色素50超・変異
        \(summary)

        K 閉じる　Enter 親子を選ぶ
        """
    }
}
extension Game {
    func nextSparrow(reverse:Bool) {
        guard watchBird, birdSlot==4, genealogy==nil, !showTalk, !guide else {return}
        let w=world
        let ids=w.ecology.animals.filter {FieldBird.inView($0,w) || $0.id==observedSparrow}.map(\.id).sorted()
        guard let i=ids.firstIndex(where:{$0==observedSparrow}),ids.count>1 else {
            say("ほかに観察できるスズメはいません")
            refresh()
            return
        }
        observedSparrow=ids[(i+(reverse ? ids.count-1:1))%ids.count]
        until=0
        refresh()
    }
    func selectFamily(_ s:Selection) {
        recordViewpointBeforeJump()
        releaseFollow()
        genealogy=s;journal=false;census=false;wildlifeID=nil;inspectedLot=nil;tool=0
        renderer.underground.mode=0
        watchFerry=false;watchBird=false;observedSparrow=nil;watchTalk=false
        if s.group==2 {
            if let a=world.ecology.animals.first(where:{$0.id==s.id}) {
                if a.species == .sparrow && Watch.slots(world).contains(4) && FieldBird.inView(a,world) {
                    observedSparrow=s.id;birdSlot=4;watchBird=true
                    renderer.camera=Watch.view(world,world.seconds,4,a)
                } else {
                    if a.canObserve {wildlifeID=s.id;renderer.camera=renderer.wildlifeLens(a,world)}
                }
            }
        } else {
            follow=world.people.firstIndex{ s.group==1 ? $0.pet?.id==s.id:$0.identity==s.id }
        }
        if let j=follow {
            let a=world.people[j],height=world.resident(a)?.stature(world.familyTime) ?? 0.37
            transitionCamera(to:Camera(center:pos(a.p)+up*height,yaw:a.heading,pitch:0.14,radius:height*2.44+0.68))
        }
        refresh()
    }
    func familyChoices()->NSMenu {
        let menu=NSMenu()
        guard let s=genealogy else {return menu}
        for (id,name) in s.relatives(world){
            let item=menu.addItem(withTitle:name,action:#selector(showRelative(_:)),keyEquivalent:"")
            item.tag=id;item.target=self
        }
        return menu
    }
    func familyMenu(){
        guard genealogy != nil else {return}
        let menu=familyChoices()
        if menu.items.isEmpty {say("現在、記録に親族はいません");return}
        menu.popUp(positioning:nil,at:NSPoint(x:bounds.width-270,y:bounds.height-200),in:self)
    }
    @objc func showRelative(_ sender:NSMenuItem){
        if let s=genealogy {selectFamily(Selection(group:s.group,id:sender.tag))}
    }
    func familyToggle(){
        if genealogy != nil {genealogy=nil;refresh();return}
        if watchBird {
            if birdSlot==4,let id=observedSparrow,world.ecology.stock?.family[id] != nil {
                selectFamily(Selection(group:2,id:id))
            } else {
                say("この鳥には個体の家系記録がありません")
            }
            return
        }
        if let id=wildlifeID {selectFamily(Selection(group:2,id:id));return}
        let j=follow ?? world.people.firstIndex{$0.species==0} ?? 0
        guard world.people.indices.contains(j) else {
            if world.isWilderness {say("V で動物を選んでから K で家系をたどれます")}
            return
        }
        let a=world.people[j]
        if let id=a.pet?.id {selectFamily(Selection(group:1,id:id))}
        else if let id=a.identity {selectFamily(Selection(group:0,id:id))}
    }
}
