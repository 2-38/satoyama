import AppKit

extension Game {
    private var sceneTop: CGFloat {
        let titleInset: CGFloat
        if let window, window.styleMask.contains(.fullSizeContentView),
           window.contentView === self, window.contentLayoutRect.height > 0 {
            titleInset = max(0, bounds.maxY - window.contentLayoutRect.maxY)
        } else {
            titleInset = 0
        }
        return bounds.height - max(safeAreaInsets.top, titleInset) - 16
    }

    // Reflow the three groups independently. Width comes from the active
    // tool and the clock label (which can grow past day 10,000).
    private func alignControls(_ k: CGFloat) {
        let past = replay != nil
        let land = renderer.underground.mode == 0 && tool < 3
        let modern = world.season != nil && !world.setting.volcano
        let h = ceil(46*k), pad = ceil(5*k), item = h - 2*pad
        let gap = round(10*k)
        let width = bounds.width - 28
        let time = controls.leading.body
        let care = controls.trailing.body
        var positions = [CGFloat](repeating: pad, count: 3)
        var shown = Set<Int>()
        func place(_ id: Int, _ w: CGFloat, _ group: Int, icon: Bool = false) {
            guard let b = buttons[id] else {return}
            shown.insert(id)
            if b.isHidden { b.isHidden = false }
            VillageControl.size(b,k,id == 902 ? 11 : 13)
            if b.image != nil && !b.title.isEmpty {
                let mode: NSControl.ImagePosition = icon ? .imageOnly : .imageLeading
                if b.imagePosition != mode { b.imagePosition = mode }
            }
            let rect = NSRect(x:positions[group],y:pad,width:ceil(w*k),height:item)
            if b.frame != rect { b.frame = rect }
            positions[group] = rect.maxX + (id == 7 ? 0 : 2)
        }
        let clockFont = NSFont.monospacedDigitSystemFont(ofSize:13*k,weight:.medium)
        let titleWidth = ceil(((buttons[40]?.title ?? "") as NSString).size(withAttributes:[.font:clockFont]).width / k)
        let clock = max(past ? 164 : 134, titleWidth + 43)
        let rate: CGFloat = effectiveRate >= 3600 && !expressCalendar ? 71 : 43
        let compact = width/k < clock + rate + (tool == 0 ? 640 : 715)
        place(40, clock, 0)
        place(6, 36, 0)
        place(7, rate, 0)
        place(902, 26, 0)
        if past {
            let available = width - positions[0] - 2*gap - 116*k
            scrub.frame = NSRect(x:12*k,y:(h - 28*k)/2,width:max(80,min(300*k,available-24*k)),height:28*k)
            positions[1] = scrub.frame.maxX + 12*k - pad + 2
            place(8,94,2)
        } else if land {
            place(8,36,0)
            place(900,76,1)
            place(343,74,1)
            place(11,99,1)
            if modern { place(352,74,1) }
            place(1,compact ? 38:73,2,icon:compact)
            place(2,compact ? 38:57,2,icon:compact)
            if tool > 0 { place(0,compact ? 36:68,2,icon:compact) }
        } else {
            place(0,tool >= 3 ? 150:112,2)
        }
        for id in [0,1,2,8,11,343,352,900] where !shown.contains(id) {
            if let b = buttons[id], !b.isHidden { b.isHidden = true }
        }
        if let b = buttons[8] {
            let body = past ? care:time
            if b.superview !== body { body.addSubview(b) }
        }
        let widths = positions.map { $0 > pad ? $0 + pad - 2 : 0 }
        controls.position(center:bounds.midX,bottom:16,height:h,gap:gap,widths:widths)
        VillageControl.selection(buttons[40],summaryOpen)
        VillageControl.selection(buttons[343],showLife)
        VillageControl.selection(buttons[11],journal)
        VillageControl.selection(buttons[352],showHorizons)
        for j in [1,2] {
            VillageControl.selection(buttons[j],tool==j)
        }
    }

    // A search editor with committed text can release focus on a deliberate
    // click. The keyboard and menu guards remain strict during text input.
    var finishedJournalQuery: Bool {
        guard journal, let editor = journalPanel.queryField.currentEditor() as? NSTextView,
              window?.firstResponder === editor else { return false }
        return !editor.hasMarkedText() && !isMainGameWindowBlocked
    }

    func validateShelf() {
        let transfer = finishedJournalQuery && pendingMoment == nil && jump == nil
        let life = canOpenLifePanel || transfer
        let eras = canOpenHorizons || (transfer && canGoOut && world.season != nil)
        if let b = buttons[343], b.isEnabled != life { b.isEnabled = life }
        if let b = buttons[352], b.isEnabled != eras { b.isEnabled = eras }
    }

    private func alignGlobe(_ k: CGFloat) {
        let h = ceil(46*k), pad = ceil(5*k)
        var widths = [CGFloat]()
        func group(_ nodes: [(Int,CGFloat)]) {
            var x = pad
            for (id,width) in nodes {
                guard let b = globeButtons[id] else { continue }
                VillageControl.size(b,k)
                b.frame = NSRect(x:x,y:pad,width:ceil(width*k),height:h-2*pad)
                x = b.frame.maxX + 2
            }
            widths.append(x - 2 + pad)
        }
        group([(916,76)])
        group([(911,91),(912,91),(913,104),(914,85)])
        group([(915,158)])
        globeBar.position(center:bounds.midX,bottom:16,height:h,gap:10*k,widths:widths)
        for (id,location) in [(911,"広島湾"),(912,"函館湾")] {
            guard let b=globeButtons[id] else {continue}
            let selected = regionPreview?.name == location
            if selected != (b.image != nil) {
                b.image=selected ? VillageControl.symbol("checkmark"):nil
                b.imagePosition=selected ? .imageLeading:.noImage
            }
            VillageControl.selection(b,selected)
        }
        VillageControl.selection(globeButtons[913],volcanic)
    }

    func alignGlass() {
        guard guiScale>0 else { return }
        let k = min(guiScale,max(1,bounds.height/720))
        let maxY = sceneTop, edge: CGFloat = 16
        if !controls.isHidden { alignControls(k) }
        if !globeBar.isHidden { alignGlobe(k) }
        top.frame = NSRect(x:edge,y:maxY-40*k,width:200*k,height:40*k)
        buttons[28]?.frame=top.bounds
        if let b=buttons[28] { VillageControl.size(b,k) }
        if !info.isHidden {
            info.update(self,left:edge,top:top.isHidden ? maxY : top.frame.minY-10,k:min(k,1.15))
        }
        let villageSummary = !info.isHidden && creation == nil
        buttons[901]?.isHidden = !villageSummary
        buttons[340]?.isHidden = !villageSummary
        if villageSummary {
            buttons[901]?.frame = NSRect(x:info.frame.maxX-40,y:info.frame.maxY-40,width:32,height:32)
            let s = min(k,1.15)
            buttons[340]?.frame = NSRect(x:info.frame.minX+16*s,y:info.frame.minY+12*s,
                                         width:info.frame.width-32*s,height:32*s)
            if let b=buttons[340] { VillageControl.size(b,s) }
        }

        let baseBarMaxY = !globeBar.isHidden ? globeBar.frame.maxY : (!controls.isHidden ? controls.frame.maxY : 16)
        let showSculpt = creation == nil && replay == nil && renderer.underground.mode == 0 && armedSculpt != nil
        sculptPalette.isHidden = !showSculpt
        if showSculpt {
            sculptPalette.sync(mode: armedSculpt, radius: sculptRadius, strength: sculptStrength)
            sculptPalette.layoutBar(centerX: bounds.midX, bottom: baseBarMaxY + ceil(10 * k), maxWidth: bounds.width - 28, scale: k)
        }
        let activeBarMaxY = showSculpt ? sculptPalette.frame.maxY : baseBarMaxY
        let font = NSFont.systemFont(ofSize:13*k,weight:.medium)
        note.font=font
        let natural = ceil(max(note.cell?.cellSize.width ?? 0,
                               (note.stringValue as NSString).size(withAttributes:[.font:font]).width)) + 14*k
        let noteWidth = max(1,min(bounds.width-76,max(60*k,natural)))
        let needed = note.cell?.cellSize(forBounds:NSRect(x:0,y:0,width:noteWidth,height:160*k)).height ?? 0
        let noteHeight = min(64*k,max(18*k,ceil(needed)))
        note.frame = NSRect(x:round((bounds.width-noteWidth)/2),y:activeBarMaxY+17,width:noteWidth,height:noteHeight)
        let barHeight = note.isHidden ? activeBarMaxY : note.frame.maxY+8
        let space = NSRect(x:edge,y:barHeight+12,width:max(1,bounds.width-2*edge),height:max(1,maxY-barHeight-12))
        if !chart.isHidden {
            let ch=chart.contentHeight
            let scale=min(k,space.height/ch)
            chart.frame=NSRect(x:space.maxX-420*scale,y:maxY-ch*scale,width:420*scale,height:ch*scale)
            chart.bounds=NSRect(x:0,y:0,width:420,height:ch)
        }
        if !ecologyInspector.isHidden {ecologyInspector.update(world,space,scale:min(k,1.15))}
        logScroll.isHidden=log.isHidden
        if !log.isHidden {
            let w:CGFloat = min(382*k, space.width)
            let contentW = w-48
            let needed=ceil(log.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:contentW,height:4000)).height)+34
            let visibleH=min(space.height,max(90,needed))
            logScroll.frame=NSRect(x:space.maxX-w,y:maxY-visibleH,width:w,height:visibleH)
            let docH=max(visibleH,needed)
            logDoc.frame=NSRect(x:0,y:0,width:w,height:docH)
            log.frame=NSRect(x:18,y:14,width:contentW,height:docH-25)
        }
        if !conversationPanel.isHidden { conversationPanel.update(self,space,min(k,1.2)) }
        if !journalPanel.isHidden { journalPanel.update(self,available:space,scale:min(k,1.15)) }
        if !horizonPanel.isHidden { horizonPanel.update(self,space,min(k,1.15)) }
        if !waterBudgetPanel.isHidden { waterBudgetPanel.update(self,space,min(k,1.2)) }
        if !lineagePanel.isHidden { lineagePanel.update(self,available:space,scale:min(k,1.15)) }
        if !lifePanel.isHidden { lifePanel.update(self,available:space,scale:min(k,1.15)) }

        let details:[NSView]=[journalPanel,lineagePanel,lifePanel,horizonPanel,waterBudgetPanel,conversationPanel,chart,ecologyInspector,logScroll]
        let active = details.first { !$0.isHidden }
        buttons[41]?.isHidden = active == nil
        for (view,plate) in plates {
            setGlassVisible(!view.isHidden, plate, in: hud)
            guard !view.isHidden else { continue }
            let rect = view === note ? view.frame.insetBy(dx:-16*k,dy:-8) : view.frame
            let corner = (view === note || view === top || view === sculptPalette) ? rect.height/2 : 23
            plate.fit(rect, radius:corner, inCanvas:true)
            if view === active, let b=buttons[41] {
                if b.superview !== plate.body { plate.body.addSubview(b) }
                b.frame = NSRect(x:rect.maxX-40,y:rect.maxY-40,width:32,height:32)
            }
        }
    }

    func applyMaterial(solidTest: Bool = false, contrastTest: Bool = false) {
        let ws=NSWorkspace.shared
        let solid = solidTest || ws.accessibilityDisplayShouldReduceTransparency
        let contrast = contrastTest || ws.accessibilityDisplayShouldIncreaseContrast
        if let primary=globeButtons[915] {
            if solid {
                VillageControl.primary(primary)
                globeBar.trailing.tintColor=nil
            } else {
                VillageControl.prepare(primary,label:"この場所に新しい世界を作成（Return）",icon:"plus",title:"ここに村を作る")
                primary.contentTintColor=nil
                globeBar.trailing.tintColor = .controlAccentColor
            }
        }
        hover?.applyMaterial(opaque:solid,contrast:contrast)
        for plate in plates.map(\.1) + controls.groups + globeBar.groups {
            plate.material(opaque:solid,contrast:contrast,reducedMotion:reduceMotion)
        }
    }
    func panel(_ view: NSView, passthrough: Bool = false) {
        let plate = GlassIsland(interactive: view === top || view === sculptPalette)
        plate.body.addSubview(view)
        plates.append((view,plate))
        if passthrough { hud.passthroughViews.append(plate) }
    }
    @objc func pickSpeed(_ button: NSButton) {
        showSpeedPopup(button)
    }

    func installShelves() {
        globeBar.isHidden = true
        controls.setAccessibilityLabel("村の操作")
        globeBar.setAccessibilityLabel("世界の作成")
        func add(_ container: NSView, _ id: Int, _ label: String, _ icon: String = "", _ title: String = "") {
            let b:NSButton
            if id == 7 {
                let sb = SpeedButton(title:title,target:self,action:#selector(choose(_:)))
                sb.onRightClick={ [weak self] btn in self?.showSpeedPopup(btn) }
                b = sb
            } else {
                b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            }
            VillageControl.prepare(b,label:label,icon:icon,title:title)
            b.tag=id
            container.addSubview(b)
            if id >= 911 { globeButtons[id]=b } else { buttons[id]=b }
        }
        let timeline = controls.leading.body
        add(timeline,40,"村の統計と水収支","chart.bar","時刻")
        add(timeline,6,"一時停止","pause.fill")
        add(timeline,7,"進行速度","","×1")
        add(timeline,902,"時間の進み方を選ぶ","chevron.down")
        buttons[902]?.action = #selector(pickSpeed(_:))
        add(timeline,8,"過去を再生（T）","clock.arrow.circlepath")
        let explore = controls.middle.body
        add(explore,900,"観察する対象と視点を選ぶ","binoculars","観察")
        add(explore,343,"住民の人生（N）","person.2","住民")
        add(explore,11,"できごと（J）","book.closed","できごと")
        add(explore,352,"時代と交通（Z）","tram","時代")
        let care = controls.trailing.body
        add(care,1,"食べ物を置く（1）","takeoutbag.and.cup.and.straw","食事")
        add(care,2,"水を置く（2）","drop","水")
        add(care,0,"操作を解除","xmark","解除")
        add(top,28,"外部AI連携を停止","stop.circle","外部AIを停止")
        if let b=buttons[28] { b.contentTintColor = .systemRed }
        add(hud,41,"詳細を閉じる（Esc）","xmark")
        if let holder=plates.first(where: { $0.0 === info })?.1 {
            add(holder.body,901,"統計を閉じる（Esc）","xmark")
            add(holder.body,340,"7日間の水収支を開く","drop","水収支を見る")
            buttons[340]?.isBordered = true
            buttons[340]?.showsBorderOnlyWhileMouseInside = false
        }
        add(globeBar.leading.body,916,"元の世界に戻る（Esc）","chevron.backward","戻る")
        let options = globeBar.middle.body
        add(options,911,"広島湾を選ぶ（1）","", "広島湾")
        add(options,912,"函館湾を選ぶ（2）","", "函館湾")
        add(options,913,"火山を切り替える（3）","mountain.2","火山なし")
        add(options,914,"座標と範囲を入力（E）","mappin.and.ellipse","座標…")
        add(globeBar.trailing.body,915,"この場所に新しい世界を作成（Return）","plus","ここに村を作る")
        scrub.target=self
        scrub.action=#selector(seek)
        scrub.isContinuous=true
        scrub.setAccessibilityLabel("過去の時点")
        explore.addSubview(scrub)
    }
}
