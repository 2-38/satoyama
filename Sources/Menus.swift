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
        _=group("世界",[(25,"地球儀から新規作成…","n"),(49,"同じ土地で自然から始める","n"),(16,"保存した世界を開く…","o"),(14,"保存","s"),(-1,"",""),(40,"世界の統計",""),(11,"できごと　J",""),(26,"住民の相談　A",""),(30,"外部AI連携を停止","")])
        let edit=group("編集",[])
        edit.addItem(withTitle:"取り消す",action:Selector(("undo:")),keyEquivalent:"z")
        edit.addItem(withTitle:"やり直す",action:Selector(("redo:")),keyEquivalent:"Z")
        edit.addItem(.separator())
        edit.addItem(withTitle:"カット",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"コピー",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"ペースト",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"すべてを選択",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        _=group("時間",[(6,"一時停止　Space",""),(7,"倍率を切り替える　F","")]+Season.rates.enumerated().map{(60+$0.offset,Season.speedLabel($0.element),"")}+[(-1,"",""),(8,"過去を再生　T",""),(46,"タイムラプスを書き出す…","")])
        let care=group("世話",[(0,"鑑賞に戻る　0",""),(1,"食べ物を置く　1",""),(2,"水を置く　2",""),(5,"天気を変える　5",""),(-1,"","")])
        let danger=NSMenu(title:"破壊")
        care.addItem(withTitle:"破壊",action:nil,keyEquivalent:"").submenu=danger
        populate(danger,[(3,"解体する場所を選ぶ　3",""),(4,"隕石の落下地点を選ぶ　4","")])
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

final class Preferences:NSObject {
    unowned let game:Game
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:492,height:622),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    let conversation=NSButton(),mute=NSButton(),motion=NSButton(),feed=NSButton(),notifications=NSButton()
    let invertZoom=NSButton(),trackpadScroll=NSPopUpButton()
    let access=NSPopUpButton(),models=NSPopUpButton()
    let inspectSaver=NSButton()
    var preview:SaverPreview?
    let transferBar=NSProgressIndicator(),verifyBar=NSProgressIndicator()
    let action=NSButton(),remove=NSButton(),detail=NSTextField(labelWithString:""),status=NSTextField(labelWithString:"")
    init(_ game:Game){
        self.game=game
        super.init()
        window.title="里山の設定";window.isReleasedWhenClosed=false;window.center()
        let view=window.contentView!
        func label(_ text:String,_ y:CGFloat,_ bold:Bool=false){
            let field=NSTextField(labelWithString:text)
            field.font = .systemFont(ofSize:bold ? 14:13,weight:bold ? .semibold:.regular)
            field.textColor = .labelColor
            field.frame=NSRect(x:26,y:y,width:442,height:22)
            view.addSubview(field)
        }
        func button(_ b:NSButton,_ name:String,_ id:Int,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ check:Bool=true){
            if check {b.setButtonType(.switch)} else {b.bezelStyle = .rounded}
            b.title=name;b.tag=id;b.target=self;b.action=#selector(apply(_:))
            b.frame=NSRect(x:x,y:y,width:w,height:32);b.setAccessibilityLabel(name)
            view.addSubview(b)
        }
        let dy:CGFloat=86
        label("音と表示",494+dy,true)
        button(mute,"消音",13,26,456+dy,96)
        button(motion,"視差を軽減",27,162,456+dy,132)
        button(notifications,"通知の種類…",12,310,456+dy,154,false)
        button(feed,"スクリーンセーバーに景色を自動反映",37,26,421+dy,282)
        button(inspectSaver,"プレビュー…",0,310,421+dy,154,false)
        inspectSaver.setAccessibilityLabel("スクリーンセーバーをプレビュー")
        inspectSaver.toolTip="Macの設定を変えずに、表示される景色を別のウインドウで確認します"
        label("オフにすると共有した景色を削除し、内蔵の景色に戻ります。",398+dy)
        label("カメラとトラックパッド",440,true)
        label("2本指スクロール",408)
        trackpadScroll.frame=NSRect(x:146,y:403,width:166,height:30)
        trackpadScroll.addItems(withTitles:["パン（平行移動）","ズーム"])
        trackpadScroll.target=self;trackpadScroll.action=#selector(apply(_:))
        trackpadScroll.setAccessibilityLabel("トラックパッドの2本指スクロール")
        view.addSubview(trackpadScroll)
        button(invertZoom,"ズーム方向を反転",0,322,403,152)
        label("ピンチで拡大縮小、2本指ひねりで回転、矢印キーで移動できます。",377)
        label("住民の会話",342,true)
        button(conversation,"農村から端末内で相談",21,26,305,212)
        models.frame=NSRect(x:234,y:305,width:232,height:32)
        models.addItems(withTitles:ResidentModel.allCases.map{$0.title+"  "+$0.size})
        models.target=self;models.action=#selector(apply(_:));models.setAccessibilityLabel("住民の会話モデル");view.addSubview(models)
        for (field,y) in [(detail,275),(status,249)] {
            field.frame=NSRect(x:26,y:y,width:442,height:22)
            field.font = .systemFont(ofSize:13)
            view.addSubview(field)
        }
        for progress in [transferBar,verifyBar] {
        progress.isIndeterminate=false;progress.minValue=0;progress.maxValue=1
        progress.style = .bar;progress.frame=NSRect(x:26,y:236,width:432,height:14)
        progress.setAccessibilityLabel("会話モデルの準備");view.addSubview(progress)
        }
        button(action,"再試行",0,21,201,124,false)
        button(remove,"削除して切る",0,154,201,164,false)
        label("取得中やオフの間も、住民は日課を続けます。",174)
        label("外部AI連携",131,true)
        access.frame=NSRect(x:21,y:89,width:210,height:32)
        access.addItems(withTitles:game.agentModes);access.setAccessibilityLabel("外部AIの操作権限")
        access.target=self;access.action=#selector(apply(_:));view.addSubview(access)
        button(NSButton(),"MCP 起動コマンドをコピー",29,235,89,234,false)
        label("このMacの CLI と MCP に許可する操作です。起動時は常に切です。",58)
        label("「全操作」では建物の解体や隕石の落下も許可します。",33)
    }
    @objc func apply(_ sender:NSControl){
        if sender===models {game.chooseModel(ResidentModel.allCases[models.indexOfSelectedItem])}
        else if sender===trackpadScroll {
            game.trackpadScrollPans = trackpadScroll.indexOfSelectedItem == 0
            if !game.testing {UserDefaults.standard.set(game.trackpadScrollPans,forKey:"satoyama-trackpad-pan")}
        }
        else if sender===invertZoom {
            game.invertZoom = invertZoom.state == .on
            if !game.testing {UserDefaults.standard.set(game.invertZoom,forKey:"satoyama-invert-zoom")}
        }
        else if sender===remove {game.removeModel()}
        else if sender===action {
            if game.probeTask != nil || !game.useTalk {game.toggleTalk()}
            else {game.retryModel()}
        }
        else if sender===access {game.command(30+access.indexOfSelectedItem)}
        else if sender===inspectSaver {previewSaver()}
        else if sender===feed {game.command(feed.state == .on ? 37:38)}
        else {game.command(sender.tag)}
        sync()
    }
    func sync(){
        conversation.state=game.useTalk ? .on:.off
        conversation.isEnabled=game.replay==nil && game.creation==nil && !game.readonly
        let choice=game.residentChoice
        models.selectItem(at:choice.rawValue);models.isEnabled=conversation.isEnabled
        let busy=game.probeTask != nil
        let partial=game.partialBytes
        let installed=FileManager.default.fileExists(atPath:choice.file(game.modelFolder).path)
        let left=max(0,choice.bytes-Int64(partial))
        let remaining=left<10_000_000 ? "10 MB未満":String(format:"%.2f GB",Double(left)/1e9)
        let repair=game.modelRecovery.damaged || game.modelRecovery.repairing
        transferBar.isHidden = !busy || game.verifying
        verifyBar.isHidden = !busy || !game.verifying
        NSAnimationContext.runAnimationGroup { context in
            context.duration=0;context.allowsImplicitAnimation=false
            (game.verifying ? verifyBar:transferBar).doubleValue=game.modelFraction
        }
        if game.modelReady {detail.stringValue="このMacだけで推論します。会話を切ってもモデルは残ります。"}
        else if busy && game.verifying {detail.stringValue="モデルの内容を確認しています。"}
        else if repair && !busy {detail.stringValue="新しいファイルを照合してから、古いファイルを置き換えます。"}
        else if partial>0 {detail.stringValue=choice.source+(left==0 ? " · 照合待ち":" · 残り "+remaining)}
        else if installed && !repair {detail.stringValue="保存済み · "+choice.source}
        else {detail.stringValue=(repair ? "再取得先　":"初回に自動取得　")+choice.source}
        if game.replay != nil {status.stringValue="過去再生中は停止"}
        else if game.readonly {status.stringValue="世界を読み込めないため会話を停止しています"}
        else if busy {
            status.stringValue=game.modelStatus+String(format:"   %.2f / %@",game.modelFraction*Double(choice.bytes)/1e9,choice.size)
        } else if game.talkTask != nil {status.stringValue=game.prefixReady ? "端末内で相談中":"このMacで会話の準備中"}
        else if !game.modelStatus.isEmpty {status.stringValue=game.modelStatus}
        else if partial>0 {status.stringValue="取得を中断しました。次回は続きから取得します。"}
        else {status.stringValue=game.useTalk ? "準備中":"会話は切です"}
        action.isHidden=game.modelReady
        action.title=busy ? (game.verifying ? "確認を中止":"取得を中断"):game.useTalk ? (repair ? "再取得":"再試行"):partial>0 ? "取得を再開":"会話を入れる"
        action.isEnabled=conversation.isEnabled && !game.modelReady
        remove.isEnabled=conversation.isEnabled && !busy && (installed || partial>0)
        remove.title=game.useTalk ? "会話を切りモデルを削除":"モデルを削除"
        remove.frame=NSRect(x:game.modelReady ? 21:154,y:201,width:205,height:32)
        remove.isHidden=busy
        action.setAccessibilityLabel(action.title);remove.setAccessibilityLabel(remove.title)
        mute.state=game.sound.muted ? .on:.off
        motion.state=game.reduceMotion ? .on:.off
        motion.isEnabled = !game.systemReducesMotion
        motion.toolTip=game.systemReducesMotion ? "Macの設定で視差効果を減らしています":"視点の移動を抑えます。スクリーンセーバーにも反映します。"
        feed.state=game.sceneryFeed.enabled ? .on:.off
        feed.isEnabled=game.replay==nil && !game.readonly && game.creation==nil
        trackpadScroll.selectItem(at:game.trackpadScrollPans ? 0:1)
        invertZoom.state=game.invertZoom ? .on:.off
        access.selectItem(at:game.agentMode)
    }
    func show(){sync();window.makeKeyAndOrderFront(nil)}
}
