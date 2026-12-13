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
        return [p.mother,p.father].filter{f[$0] != nil}.map{($0,"親 #"+String($0))}+children.map{($0,"子 #"+String($0))}
    }
    func text(_ w:World)->String {
        func scores(_ v:V)->String { [v.x,v.y,v.z].map{String(Int($0*100))}.joined(separator:"　  ") }
        if group==0,let entries=w.lineage?.members,entries.indices.contains(id) {
            let m=entries[id]
            let status=m.alive ? (m.home<0 ? "仮住まい":"住居 "+String(m.home+1)):m.died != nil ? "故人":"転出"
            let names:([Int])->String={ids in ids.isEmpty ? "—":ids.map{entries[$0].name}.joined(separator:"・")}
            let pair=m.unions.map{$0.partner}
            return """
            家系図　　第\(m.generation)世代　#\(id+1)
            \(names(m.parents))
            │
            \(m.name)　\(m.age(w.tick))歳　\(status)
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
        let summary=s.cohorts(p.kind).suffix(4).map{ g in
            "第\(g.0)世代　\(g.1)体　\(g.2*100/g.1)%　\(g.3)体"
        }.joined(separator:"\n")
        return """
        \(title)　#\(id)　\(live ? "生存":"記録")　\(p.genes.mutated ? "変異あり":"")
        第\(p.generation)世代　色素指数 \(Int(p.pigment*100))
        親　\(p.mother==0 ? "創始個体":"#"+String(p.mother)+" ・ #"+String(p.father))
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
    func selectFamily(_ s:Selection) {
        genealogy=s;journal=false;census=false;wildlifeID=nil;follow=nil;tool=0
        renderer.underground.mode=0
        if s.group==2 {wildlifeID=s.id}
        else {
            follow=world.people.firstIndex{ s.group==1 ? $0.pet?.id==s.id:$0.identity==s.id }
        }
        if let j=follow {
            let a=world.people[j],height=world.resident(a)?.stature(world.tick) ?? 0.37
            renderer.camera=Camera(center:pos(a.p)+up*height,yaw:a.heading,pitch:0.14,radius:height*2.44+0.68)
        }
        refresh()
    }
    func familyMenu(){
        guard let s=genealogy else {return}
        let menu=NSMenu()
        for (id,name) in s.relatives(world){
            let item=menu.addItem(withTitle:name,action:#selector(showRelative(_:)),keyEquivalent:"")
            item.tag=id;item.target=self
        }
        if menu.items.isEmpty {say("現在、記録に親族はいません");return}
        menu.popUp(positioning:nil,at:NSPoint(x:bounds.width-270,y:bounds.height-200),in:self)
    }
    @objc func showRelative(_ sender:NSMenuItem){
        if let s=genealogy {selectFamily(Selection(group:s.group,id:sender.tag))}
    }
    func familyToggle(){
        if genealogy != nil {genealogy=nil;refresh();return}
        if let id=wildlifeID {selectFamily(Selection(group:2,id:id));return}
        let j=follow ?? world.people.firstIndex{$0.species==0} ?? 0
        guard world.people.indices.contains(j) else {return}
        let a=world.people[j]
        if let id=a.pet?.id {selectFamily(Selection(group:1,id:id))}
        else if let id=a.identity {selectFamily(Selection(group:0,id:id))}
    }
}
