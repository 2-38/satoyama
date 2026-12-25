import AppKit

extension Game:NSMenuItemValidation,NSMenuDelegate {
    func cachedCloseLooks(_ subject:CloseLook)->[Camera] {
        let lotsKey=world.lots.reduce(0) { ($0 &* 31) &+ $1.key }
        let month=world.season?.month ?? -1
        let key=(archive.id,world.tick,world.era,world.rain,renderer.coast != nil,month,lotsKey)
        if let cache=closeLookCache,
           cache.id==key.0 && cache.tick==key.1 && cache.era==key.2 && cache.rain==key.3 && cache.coast==key.4 && cache.month==key.5 && cache.lotsKey==key.6 {
            if let hit=cache.items[subject] {return hit}
            let result=renderer.closeLooks(world,subject)
            closeLookCache?.items[subject]=result
            return result
        }
        let result=renderer.closeLooks(world,subject)
        closeLookCache=(key.0,key.1,key.2,key.3,key.4,key.5,key.6,[subject:result])
        return result
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        if menu.title=="災害" {
            populateDisasterMenu(menu)
            return
        }
        if menu.title=="地形" {
            populateSculptMenu(menu)
            return
        }
        if menu.title=="保存した世界" {
            populateVillageSlots(menu)
            return
        }
        if menu.title=="登録した視点" {
            populateSavedViewpointsMenu(menu,includeShortcuts:menu===savedViewpointsMenu)
            return
        }
        if menu.title=="登録視点の巡回" {
            populateViewpointTourMenu(menu)
            return
        }
        if menu.title=="野生動物を選ぶ" {
            for kind in Species.allCases {
                let group=world.ecology.animals.filter{$0.species==kind}
                let count=group.filter(\.canObserve).count
                let nestTag=kind == .sparrow ? (SparrowNesting.menuSuffix(world) ?? ""):""
                let reason=count>0 ? "　"+String(count)+nestTag:group.isEmpty ? "　不在":"　休息中"
                let item=menu.addItem(withTitle:kind.name+reason,action:#selector(menuCommand(_:)),keyEquivalent:"")
                item.target=self;item.tag=120+kind.rawValue
            }
            // Regional visitors have no persistent individual ID. Keep
            // them separate from the counted groups above.
            var first=true
            for subject in CloseLook.allCases where subject.visitor && !cachedCloseLooks(subject).isEmpty {
                if first {menu.addItem(.separator());first=false}
                let item=menu.addItem(withTitle:subject.title,action:#selector(menuCommand(_:)),keyEquivalent:"")
                item.target=self;item.tag=subject.rawValue
            }
            return
        }
        if menu.title=="小さな景色" {
            for subject in CloseLook.allCases where !subject.visitor && !cachedCloseLooks(subject).isEmpty {
                let item=menu.addItem(withTitle:subject.title,action:#selector(menuCommand(_:)),keyEquivalent:"")
                item.tag=subject.rawValue;item.target=self
            }
            if menu.items.isEmpty {menu.addItem(withTitle:"今は観察できる場所がありません",action:nil,keyEquivalent:"")}
            return
        }
        if menu.title=="港を眺める" {
            if !world.setting.coastline || !world.hasHarbour {
                let hint=world.setting.coastline ? "港ができると渡し船が通います":"海のある世界で観察できます"
                menu.addItem(withTitle:hint,action:nil,keyEquivalent:"")
                return
            }
            for (id,title) in [(50,"渡し船を追う"),(51,"対岸の作業場")] {
                if id==51 && world.setting.volcano {continue}
                let entry=menu.addItem(withTitle:title,action:#selector(menuCommand(_:)),keyEquivalent:"")
                entry.target=self;entry.tag=id
            }
            return
        }
        let slots=Watch.slots(world)
        if slots.isEmpty {menu.addItem(withTitle:"現在観察できる地域の鳥はいません",action:nil,keyEquivalent:"")}
        for slot in slots {
            let suffix=slot==4 ? (SparrowNesting.menuSuffix(world) ?? ""):""
            let item=menu.addItem(withTitle:Watch.label(world.community.north,slot)+suffix,action:#selector(menuCommand(_:)),keyEquivalent:"")
            item.target=self;item.tag=100+slot
        }
    }
    func installMenus(){
        guard let bar=NSApp.mainMenu,let app=bar.items.first?.submenu else{return}
        func populate(_ menu:NSMenu,_ entries:[(Int,String,String)]) {
            for (id,label,key) in entries {
                if id<0 {menu.addItem(.separator());continue}
                let item=menu.addItem(withTitle:label,action:#selector(menuCommand(_:)),keyEquivalent:key)
                item.target=self;item.tag=id
                if id==35 || id==49 {item.keyEquivalentModifierMask=[.command,.shift]}
            }
        }
        app.removeAllItems()
        app.addItem(withTitle:"里山について",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        app.addItem(.separator())
        populate(app,[(24,"設定…",","),(-1,"","")])
        let services=NSMenu(title:"サービス")
        app.addItem(withTitle:services.title,action:nil,keyEquivalent:"").submenu=services
        NSApp.servicesMenu=services
        app.addItem(.separator())
        app.addItem(withTitle:"里山を隠す",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"ほかを隠す",action:#selector(NSApplication.hideOtherApplications(_:)),keyEquivalent:"h").keyEquivalentModifierMask=[.command,.option]
        app.addItem(withTitle:"すべてを表示",action:#selector(NSApplication.unhideAllApplications(_:)),keyEquivalent:"")
        app.addItem(.separator())
        app.addItem(withTitle:"里山を終了",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        func group(_ name:String,_ entries:[(Int,String,String)]) -> NSMenu {
            let m=NSMenu(title:name)
            bar.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu=m
            populate(m,entries);return m
        }
        let worldMenu=group("世界",[(25,"地球儀から新規作成…","n"),(49,"同じ土地で自然から始める","n"),(16,"保存した世界を開く…","o"),(14,"保存","s"),(-1,"",""),(40,"世界の統計",""),(11,"できごと　J",""),(26,"住民の相談　A",""),(30,"外部AI連携を停止","")])
        let sync=NSMenu(title:"村の同期")
        worldMenu.addItem(withTitle:"村の同期",action:nil,keyEquivalent:"").submenu=sync
        populate(sync,[(360,"同期フォルダを選ぶ…",""),(361,"保存して引き継ぐ",""),
                       (362,"同期した村を開く…","")])
        let edit=group("編集",[])
        edit.addItem(withTitle:"取り消す",action:Selector(("undo:")),keyEquivalent:"z")
        edit.addItem(withTitle:"やり直す",action:Selector(("redo:")),keyEquivalent:"Z")
        edit.addItem(.separator())
        edit.addItem(withTitle:"カット",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"コピー",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"ペースト",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"すべてを選択",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        _=group("時間",[(6,"一時停止　Space",""),(7,"倍率を切り替える　F","")]+Season.rates.enumerated().map{(60+$0.offset,Season.speedLabel($0.element),"")}+[(-1,"",""),(8,"過去を再生　T",""),(46,"タイムラプスを書き出す…","")])
        _=group("世話",[(0,"鑑賞に戻る　0",""),(1,"食べ物を置く　1",""),(2,"水を置く　2",""),(5,"天気を変える　5","")])
        let sculptMenu=group("地形",[])
        populateSculptMenu(sculptMenu)
        let disasters=group("災害",[])
        populateDisasterMenu(disasters)
        populate(disasters,[(-1,"",""),(3,"小規模な解体　3",""),(4,"小規模な隕石　4","")])
        let observe=group("観察",[])
        func addObserve(_ id:Int,_ label:String,_ key:String="",_ mods:NSEvent.ModifierFlags=[.command]) {
            let item=observe.addItem(withTitle:label,action:#selector(menuCommand(_:)),keyEquivalent:key)
            item.target=self;item.tag=id
            if !key.isEmpty {item.keyEquivalentModifierMask=mods}
        }
        func addObserveSub(_ title:String)->NSMenu {
            let sub=NSMenu(title:title)
            sub.delegate=self
            observe.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu=sub
            return sub
        }
        addObserve(200,"前の視点へ戻る","[")
        addObserve(201,"次の視点へ進む","]")
        observe.addItem(.separator())
        addObserve(202,"この視点を登録","d")
        let savedViews=addObserveSub("登録した視点")
        savedViewpointsMenu=savedViews
        populateSavedViewpointsMenu(savedViews,includeShortcuts:true)
        let tourViews=addObserveSub("登録視点の巡回")
        viewpointTourMenu=tourViews
        populateViewpointTourMenu(tourViews)
        observe.addItem(.separator())
        addObserve(9,"全景　G")
        addObserve(10,"橋のそば　R")
        addObserve(42,"住民を追う　L")
        addObserve(343,"住民の人生　N")
        addObserve(52,"住民や犬猫の顔を見る　⇧L")
        addObserve(20,"野生動物を追う　V")
        _=addObserveSub("野生動物を選ぶ")
        addObserve(43,"野鳥を追う　O")
        _=addObserveSub("野鳥を選ぶ")
        _=addObserveSub("港を眺める")
        _=addObserveSub("小さな景色")
        observe.addItem(.separator())
        addObserve(23,"家系図　K")
        addObserve(22,"図鑑　Y")
        addObserve(19,"生態系　B")
        observe.addItem(.separator())
        addObserve(17,"地下断面　U")
        addObserve(18,"洞窟　I")
        addObserve(44,"水の経路　W")
        addObserve(340,"水収支（7日）")
        addObserve(341,"ため池・水路を見る")
        addObserve(342,"住まいを見る")
        addObserve(344,"家の中を見る　E")
        addObserve(346,"渓流と水中　⇧R")
        addObserve(352,"時代と交通　Z")
        for mode in TownLens.allCases {addObserve(mode.rawValue,mode.action)}
        addObserve(345,"階を移る　⇧E")
        let win=group("表示",[(35,"小窓に切り替える","p"),(15,"操作を隠す　H",""),(13,"消音　M",""),(45,"描画速度　P",""),(353,"周囲の山や海を描く",""),(-1,"","")])
        win.addItem(withTitle:"ツールバーを表示",action:#selector(NSWindow.toggleToolbarShown(_:)),keyEquivalent:"t").keyEquivalentModifierMask=[.option,.command]
        win.addItem(withTitle:"ツールバーをカスタマイズ…",action:#selector(NSWindow.runToolbarCustomizationPalette(_:)),keyEquivalent:"")
        win.addItem(.separator())
        win.addItem(withTitle:"ウインドウを閉じる",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let help=group("ヘルプ",[])
        for (page,label,key) in [(0,"里山の遊び方","?"),(1,"暮らしと自然",""),(2,"素材とライセンス","")] {
            let item=help.addItem(withTitle:label,action:#selector(Handbook.openPage(_:)),keyEquivalent:key)
            item.tag=page
            item.target=handbook
        }
        NSApp.helpMenu=help
    }
    func validateMenuItem(_ item:NSMenuItem)->Bool {
        if let handled=validateViewpointEditMenuItem(item) {return handled}
        let id=item.tag
        if let key=NSApp.keyWindow,key !== window,id != 24 && id != 30 && id != 35 {return false}
        let editingText=hasActiveTextInput
        if let kind=DisasterKind.menuTool(id) {
            item.state=armedDisaster==kind ? .on:.off
            return canUseDisasterTools && (kind != .tsunami || world.setting.coastline)
        }
        if let mode=SculptMode.menuTool(id) {
            item.state=armedSculpt==mode ? .on:.off
            return canUseSculptTools
        }
        if (360...362).contains(id) {
            guard canUseVillageSync && !editingText else { return false }
            return id==360 || VillageSync.hasFolder && !hasUnappliedAbsence &&
                (id==362 || archive.world.season != nil)
        }
        if id==200 {
            item.state = .off
            return !editingText && creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && viewpoints.history.canGoBack
        }
        if id==201 {
            item.state = .off
            return !editingText && creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && viewpoints.history.canGoForward
        }
        if id==202 {
            item.state = .off
            return !editingText && !preferences.window.isKeyWindow && canRegisterViewpoint
        }
        if (210..<(210+ViewpointBook.maxBookmarks)).contains(id) {
            let idx=id-210
            let active=currentViewpointPose().flatMap { viewpoints.activeIndex(for:$0,in:world) }
            item.state = active==idx ? .on:.off
            return !editingText && creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && viewpoints.bookmarks.indices.contains(idx)
        }
        if (230..<(230+ViewpointBook.maxBookmarks)).contains(id) {
            let idx=id-230
            item.state = .off
            return !editingText && creation==nil && watchPanel==nil && replay==nil && !preferences.window.isKeyWindow && renderer.underground.mode==0 && !readonly && viewpoints.bookmarks.indices.contains(idx) && currentViewpointPose() != nil
        }
        if (250..<(250+ViewpointBook.maxBookmarks)).contains(id) {
            let idx=id-250
            item.state = .off
            return !editingText && creation==nil && watchPanel==nil && replay==nil && !preferences.window.isKeyWindow && !readonly && viewpoints.bookmarks.indices.contains(idx)
        }
        if (270..<(270+ViewpointBook.maxBookmarks)).contains(id) {
            let idx=id-270
            item.state = .off
            return !editingText && creation==nil && watchPanel==nil && replay==nil && !preferences.window.isKeyWindow && !readonly && viewpoints.bookmarks.indices.contains(idx)
        }
        if id==290 {
            item.state = .off
            return !editingText && creation==nil && watchPanel==nil && replay==nil && !preferences.window.isKeyWindow && !readonly && !viewpoints.bookmarks.isEmpty
        }
        if id==46 {
            let ongoing = activeMovie?.job != nil
            item.title = ongoing ? "書き出しの進み具合を表示" : "タイムラプスを書き出す…"
            return ongoing || (creation==nil && watchPanel==nil && world.tick > (archive.migration?.world.tick ?? 0))
        }
        if let subject=CloseLook(rawValue:id) {
            item.state=watchingSite==subject ? .on:.off
            return creation==nil && watchPanel==nil && !preferences.window.isKeyWindow &&
                   !cachedCloseLooks(subject).isEmpty
        }
        if let kind=Species(rawValue:id-120) {
            let a=world.ecology.animals.filter{$0.species==kind && $0.canObserve}
            item.state=a.contains{$0.id==wildlifeID} ? .on:.off
            return creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && !a.isEmpty
        }
        if id==50 || id==51 {
            item.state=watchFerry && id==50 ? .on:.off
            return creation==nil && watchPanel==nil && !preferences.window.isKeyWindow &&
                world.setting.coastline && world.hasHarbour && (id==50 || !world.setting.volcano)
        }
        if id==43 {return creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && !Watch.slots(world).isEmpty}
        if (100...109).contains(id) {
            item.state=watchBird && birdSlot==id-100 ? .on:.off
            return creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && Watch.slots(world).contains(id-100)
        }
        if id==24 {return true}
        if id==30 {return agentMode != 0}
        if id==35 {item.title=watchPanel==nil ? "小窓に切り替える":"通常の表示に戻る";return creation==nil}
        if id==10 {item.title=world.hasBridge ? "橋のそば　R":"川のそば　R"}
        if id==42 && world.population==0 {return false}
        if id==52 {
            item.title=portraitMode && follow != nil ? "次の住民や犬猫の顔を見る　⇧L":"住民や犬猫の顔を見る　⇧L"
            if world.people.isEmpty {return false}
        }
        if (60...67).contains(id) && !rates.indices.contains(id-60) {item.state = .off;return false}
        if id==6 {item.title=frozen ? "再開　Space":"一時停止　Space"}
        if id==8 {item.title=replay==nil ? "過去を再生　T":"現在へ戻る　T"}
        if id==15 {item.title=hudHidden ? "操作を表示　H":"操作を隠す　H"}
        if id==346 {item.state=excursion?.river != nil ? .on:.off;return canGoOut}
        if let lens=TownLens(rawValue:id) {
            item.state=excursion?.town==lens ? .on:.off
            return canGoOut && world.horizons.reached(lens.gate)
        }
        if id==353 {
            item.state=renderer.showLandscape ? .on:.off
            return creation==nil && renderer.underground.mode==0 && world.season != nil &&
                   !world.setting.volcano && excursion?.town==nil && renderer.compareLineage==nil
        }
        if id==352 {item.state=showHorizons ? .on:.off;return canOpenHorizons}
        if id==344 {
            item.title = excursion?.home==nil ? "家の中を見る　E":"外に戻る　E"
            item.state = excursion?.home==nil ? .off:.on
            return canVisitRoom
        }
        if id==345 {return canChangeStorey}
        if id==342 {
            item.state = .off
            return canObserveHomes
        }
        if id==343 {
            item.state = showLife ? .on:.off
            return canOpenLifePanel
        }
        if id==341 {
            item.state = .off
            return creation==nil && watchPanel==nil && !preferences.window.isKeyWindow && world.waterworksSpec.active
        }
        let checked=[11:journal,13:sound.muted,19:census,22:guide,23:genealogy != nil,26:showTalk,40:summaryOpen,44:renderer.showWater,45:stats,340:showWaterBudget]
        item.state=(checked[id] ?? (id==tool || id==60+speed)) ? .on:.off
        if creation != nil || watchPanel != nil || preferences.window.isKeyWindow {return false}
        if replay != nil && [0,1,2,3,4,5,14,16,25,49].contains(id) {return false}
        return !(renderer.underground.mode != 0 && (1...4).contains(id))
    }
}

// Keep the floating menu short enough to browse at the minimum window
// height. Use the regular menu's actions and its dynamic submenus.
extension Game {
    func speedChoices() -> NSMenu {
        let menu=NSMenu(title:"時間の進み方")
        menu.autoenablesItems=false
        for (index,rate) in rates.enumerated() {
            if Int(rate)==3600 {menu.addItem(.separator())}
            let label=index==0 ? "等速":Season.speedLabel(Int(rate))
            let item=menu.addItem(withTitle:label,action:#selector(menuCommand(_:)),keyEquivalent:"")
            item.target=self
            item.tag=60+index
            item.state = !expressCalendar && speed==index ? .on:.off
        }
        return menu
    }

    func observationChoices() -> NSMenu {
        let main=NSMenu(title:"観察")
        func entry(_ menu:NSMenu,_ id:Int,_ name:String,_ icon:String="") {
            let item=menu.addItem(withTitle:name,action:#selector(menuCommand(_:)),keyEquivalent:"")
            item.tag=id
            item.target=self
            if !icon.isEmpty {item.image=VillageControl.symbol(icon)}
            item.isEnabled=validateMenuItem(item)
            if id==42 {item.state=follow != nil && !portraitMode ? .on:.off}
            if id==20 {item.state=wildlifeID != nil ? .on:.off}
        }
        func group(_ name:String,_ icon:String,live:Bool=false) -> NSMenu {
            let menu=NSMenu(title:name)
            if live {menu.delegate=self}
            let item=main.addItem(withTitle:name,action:nil,keyEquivalent:"")
            item.image=VillageControl.symbol(icon)
            item.submenu=menu
            return menu
        }
        entry(main,9,"全景　G","mountain.2")
        entry(main,10,"川のそば　R","water.waves")
        entry(main,42,"住民を追う　L","figure.walk")
        entry(main,344,"家の中を見る　E","house")
        main.addItem(.separator())
        let people=group("住民と暮らし","person.2")
        entry(people,343,"住民の人生　N")
        entry(people,26,"住民の相談　A")
        entry(people,23,"家系図　K")
        entry(people,52,"顔を見る　⇧L")
        entry(people,342,"住まいを見る")
        if canChangeStorey {entry(people,345,"階を移る　⇧E")}
        let nature=group("生き物と進化","leaf")
        entry(nature,20,"野生動物を追う　V")
        entry(nature,43,"野鳥を追う　O")
        entry(nature,19,"生態系　B")
        entry(nature,22,"図鑑　Y")
        _=group("野生動物を選ぶ","pawprint",live:true)
        _=group("野鳥を選ぶ","bird",live:true)
        _=group("小さな景色","magnifyingglass",live:true)
        _=group("港を眺める","ferry",live:true)
        let streams=group("水と地形","drop")
        entry(streams,346,"渓流と水中　⇧R")
        entry(streams,340,"水収支（7日）")
        entry(streams,341,"ため池・水路を見る")
        entry(streams,44,"水の経路　W")
        entry(streams,17,"地下断面　U")
        entry(streams,18,"洞窟　I")
        let transport=group("時代と交通","tram")
        entry(transport,352,"年表　Z")
        for lens in TownLens.allCases where world.horizons.reached(lens.gate) {
            entry(transport,lens.rawValue,lens.action)
        }
        main.addItem(.separator())
        entry(main,11,"できごと　J","book.closed")
        let history=group("視点の操作","viewfinder")
        entry(history,200,"前の視点へ戻る　⌘[")
        entry(history,201,"次の視点へ進む　⌘]")
        entry(history,202,"この視点を登録　⌘D")
        _=group("登録した視点","bookmark",live:true)
        _=group("登録視点の巡回","play.circle",live:true)
        return main
    }

    private func displayChoices(_ menu:NSMenu,at sender:NSButton) {
        guard !testing,let window,sender.window===window else {return}
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:sender.bounds.height+6),in:sender)
        window.makeFirstResponder(self)
    }
    func showSpeedPopup(_ sender:NSButton) { displayChoices(speedChoices(),at:sender) }
    func showObservePopup(_ sender:NSButton) { displayChoices(observationChoices(),at:sender) }
}
