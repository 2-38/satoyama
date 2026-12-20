import MetalKit

extension Renderer {
    func descend(_ selection:Globe,_ elapsed:Float) {
        let t=sat(elapsed/10)
        transition=t
        var g=selection
        // At landing the map and the water plane have the same footprint.
        let distance=baySpan*0.89
        let zoom=6371*2.44*Double(baySpan)/(g.width*Double(distance)*2/2.14)
        g.zoom=selection.zoom*pow(zoom/selection.zoom,Double(smooth(0,0.42,t)))
        globe=t<0.54 ? g:nil
        let k=smooth(0.54,1,t)
        let c=volcanicView ? mountainView:coastalView
        camera=Camera(center:V(0,0,bayCenter)*(1-k)+c.center*k,yaw:c.yaw*k,pitch:1.568*(1-k)+c.pitch*k,radius:distance+(c.radius-distance)*k)
    }
}
extension Game {
    var defaultCamera:Camera {archive.world.setting.volcano ? mountainView:archive.region==nil ? overview:coastalView}
    func presentAtlas(){
        finishExcursion()
        guard creation==nil, replay==nil else{return}
        guard readonly || save() else {return}
        stopTalk()
        command(9);command(0)
        hudHidden=false;hud.isHidden=false
        creation=Globe();regionPreview=nil;creatingAt=nil
        if !testing {creation?.seed=UInt64.random(in:1...99_999_999)}
        updateAtlas()
    }
    func updateAtlas(){
        guard let g=creation else {return}
        renderer.globe=g;renderer.transition=0
        let r=g.terrain(Atlas.shared.data)
        regionPreview=r;renderer.tile=Atlas.shared.tile(r,renderer.device)
        requestID=UUID()
        let id=requestID
        regionMessage=g.preset != nil ? "同梱 10–30 m　気候平年値":"全球 2′　詳細データ取得中"
        if r.name=="広島湾" {regionMessage="選択域と周辺36×18 kmを圧縮・手前は創作の港"}
        refresh()
        guard g.preset==nil else {return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.52){ [weak self] in
            guard let self,self.requestID==id else{return}
            Task {
                do {
                    let detailed=try await Atlas.shared.detailed(g)
                    guard self.requestID==id else{return}
                    self.regionPreview=detailed
                    self.renderer.tile=Atlas.shared.tile(detailed,self.renderer.device)
                    self.regionMessage=(detailed.source ?? "")+(detailed.climate==nil ? "　気候欠損・簡易季節": "")
                    self.refresh()
                } catch {
                    if self.requestID==id { self.regionMessage="取得失敗　全球 2′・簡易季節　Rで再試行"; self.refresh() }
                }
            }
        }
    }
    func install(_ next:Archive) {
        finishExcursion();targetEra=nil
        if agentMode != 0 { localAccess(0) }
        stopTalk();showTalk=false;watchTalk=false;autoTalkEnd=nil;conversationReturn=nil;resetJournalSessionForWorldChange();archive=next;previous=next.world;follow=nil;speed=0;carry=0;replay=nil;tool=0
        closeDetails();summaryOpen=false
        if !testing {
            let opened=Date()
            let elapsed=archive.reopen(at:opened)
            if elapsed>0 {journalHeadline=JournalHeadline.resolve(in:archive,elapsed:elapsed)}
            returnThrough=CivilOrigin.instant(opened)
            previous=archive.world;frozen=false;last=0
            if creation==nil {say(archive.returnMessage(elapsed),7)}
        }
        renderer.underground=Subsurface();renderer.resetWeatherBlend();genealogy=nil;watchFerry=false;watchBird=false;observedSparrow=nil;wildlifeID=nil;inspectedLot=nil;releaseFollow();renderer.volcanicView=next.world.setting.volcano
        renderer.region(next.region,next.origin)
        renderer.camera=defaultCamera;renderer.preview = .zero
        if !testing {
            viewpointStore=ViewpointStore(directory:ViewpointStore.folder(beside:store.url))
        }
        reloadViewpoints()
        if !testing && !readonly {sceneryFeed.publish(archive,flush:true)}
    }
    func createSlot(_ next:Archive) throws {
        if testing {install(next);return}
        let folder=store.url.deletingLastPathComponent()
        let destination=Store(url:folder.appendingPathComponent(next.id.uuidString+".plist"))
        var fresh=next
        try destination.save(&fresh)
        // Change the active slot only after the new one is durable.
        store=destination
        UserDefaults.standard.set(destination.url.lastPathComponent,forKey:"currentSlot")
        readonly=false
        install(fresh)
    }
    func startNaturalHere() {
        guard creation==nil,replay==nil,readonly || save() else {return}
        let seed=UInt64.random(in:1...99_999_999)
        do {
            if testing {try createSlot(.natural(seed:seed,setting:world.setting,region:archive.region))}
            else {
                let other=try store.anotherWorld(archive,seed:seed)
                store=other.store
                UserDefaults.standard.set(store.url.lastPathComponent,forKey:"currentSlot")
                readonly=false
                install(other.archive)
            }
            hudHidden=false;hud.isHidden=false;renderer.showScale=true
            say("自然から始まる新しい世界　⌘O で前の世界に戻れます",8)
        } catch {say("新しい世界を保存できませんでした。今の世界を続けます",8)}
    }
    func beginWorld(at date:Date?=nil,zone:TimeZone = .current){
        guard let g=creation,let r=regionPreview else{return}
        requestID=UUID()
        var setting=Setting()
        setting.coastline=r.waterFraction>0.025 && r.waterFraction<0.998
        setting.volcano=volcanic
        setting.terrain=r.name=="広島湾" ? 1:r.name=="函館湾" ? 2:0
        setting.latitude=r.lat;setting.climate=r.climate
        setting.altitude=Float(r.heights.reduce(0){$0+max($1,0)})/Float(r.heights.count)
        // Legacy glass and terrain fixtures intentionally use classic time.
        // A dated study follows the same natural calendar as a new game.
        let next=testing && date==nil ? Archive(seed:g.seed,setting:setting,region:r):
            Archive.natural(seed:g.seed,setting:setting,region:r,at:date ?? Date(),zone:zone)
        do {try createSlot(next)}
        catch {regionMessage="作成先に保存できません";return}
        creatingAt=CACurrentMediaTime()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || reduceMotion { finishCreation() }
    }
    func finishCreation(){
        requestID=UUID()
        creation=nil;renderer.globe=nil;renderer.transition=0;creatingAt=nil
        renderer.resetWeatherBlend()
        renderer.camera=defaultCamera
        frozen=false;last=0
        refresh()
    }
    func planetKey(_ key:String,characters:String?=nil,keyCode:UInt16=0) {
        guard var g=creation else {return}
        if creatingAt != nil { if key==" " || key=="\r" {finishCreation()};return }
        let char=characters ?? key
        if char=="+" || char=="=" || keyCode==69 {
            g.width=min(2800,g.width*1.25)
            creation=g;updateAtlas();return
        }
        if char=="-" || keyCode==78 {
            g.width=max(3,g.width/1.25)
            creation=g;updateAtlas();return
        }
        switch key {
        case "1":g=Globe(seed:g.seed)
        case "2":g=Globe(lat:41.775,lon:140.681,seed:g.seed)
        case "3":volcanic.toggle()
        case "4":toggleMotion()
        case "r":break
        case "s":g.seed=UInt64.random(in:1...99999999)
        case "z":g.zoom=Double(6371*2.44*0.72)/g.width
        case "e":
            let alert=NSAlert();alert.messageText="緯度、経度、横幅 km、シード"
            let box=NSTextField(string:"\(g.lat), \(g.lon), \(g.width), \(g.seed)")
            box.frame=CGRect(x:0,y:0,width:370,height:28);alert.accessoryView=box
            alert.addButton(withTitle:"設定");alert.addButton(withTitle:"戻る")
            let answer=alert.runModal()
            window?.makeFirstResponder(self)
            if answer == .alertFirstButtonReturn {
                let parts=box.stringValue.split(separator:",").map{$0.trimmingCharacters(in:.whitespaces)}
                if parts.count==4,let lat=Double(parts[0]),let lon=Double(parts[1]),let width=Double(parts[2]),let seed=UInt64(parts[3]),abs(lat)<=90,abs(lon)<=180,(3...2800).contains(width) {
                    g.center(lat,lon);g.width=width;g.seed=seed
                } else {regionMessage="範囲を確認してください　幅3〜2800 km";refresh();return}
            }
        case "\r":beginWorld();return
        default:return
        }
        creation=g;updateAtlas()
    }
    func slotLabel(for path:URL)->String? {
        let vals=try? path.resourceValues(forKeys:[.contentModificationDateKey,.fileSizeKey])
        let mod=vals?.contentModificationDate ?? .distantPast
        let size=vals?.fileSize ?? -1
        if let cached=slotCache[path],cached.0==mod && cached.1==size {return cached.2}
        guard let a=try? Store(url:path).load() else {return nil}
        let mode=a.world.season==nil ? "従来の時間":a.world.settlement
        let label=(a.region?.name ?? "山里")+"・"+mode+"・\(a.world.day)日目・\(a.origin)"
        slotCache[path]=(mod,size,label)
        return label
    }
    func slots(_ sender:NSButton){
        let menu=NSMenu()
        func add(_ name:String,_ tag:Int)->NSMenuItem {
            let i=menu.addItem(withTitle:name,action:#selector(worldAction(_:)),keyEquivalent:"")
            i.target=self;i.tag=tag;return i
        }
        if !testing {
            let folder=store.url.deletingLastPathComponent()
            for path in (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey,.fileSizeKey])) ?? [] where path.pathExtension=="plist" {
                if let label=slotLabel(for:path){
                    let i=add(label,6)
                    i.representedObject=path
                    if path==store.url { i.state = .on }
                }
            }
        }
        if menu.items.isEmpty {_=add("保存した世界はありません",-1);menu.items[0].target=nil;menu.items[0].action=nil}
        menu.popUp(positioning:nil,at:.zero,in:sender)
        window?.makeFirstResponder(self)
    }
    @objc func worldAction(_ item:NSMenuItem){
        switch item.tag {
        case 1:presentAtlas()
        case 6:
            if let path=item.representedObject as? URL,path != store.url {
                guard readonly || save() else {return}
                let next=Store(url:path)
                if let a=try? next.load() {
                    store=next;readonly=false;install(a)
                    UserDefaults.standard.set(path.lastPathComponent,forKey:"currentSlot")
                }
            }
        default:command(15+item.tag)
        }
    }
}
