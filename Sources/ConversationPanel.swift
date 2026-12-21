import AppKit

/// Keep the subject and the action bar stationary when a long exchange needs
/// scrolling. Only the lines visible at this instant are part of the document.
final class ConversationPanel: NSView {
    private final class Transcript: NSView {
        override var isFlipped: Bool { true }
    }
    private struct Message: Equatable {
        let id, age: Int
        let name, text: String
        let source: String?
        let speaking: Bool
    }
    private struct Reading: Equatable {
        let archive: UUID
        let header, icon, stamp, detail: String
        let engine: String?
        let messages: [Message]
        let track, watching, review, forward, seeking: Bool
        var offersSettings = false
    }

    let title = NSTextField(labelWithString: "")
    let state = NSTextField(labelWithString: "")
    let speakers = (0..<3).map { _ in NSTextField(labelWithString: "") }
    let words = (0..<3).map { _ in NSTextField(wrappingLabelWithString: "") }
    let detail = NSTextField(wrappingLabelWithString: "")
    let track = NSButton(), play = NSButton(), settings = NSButton()
    private weak var game: Game?
    let divider = NSBox()
    private let icon = NSImageView()
    private let faces = (0..<3).map { _ in ResidentPortrait() }
    private let separators = (0..<3).map { _ in NSBox() }
    private let scroll = PassiveScrollView()
    private let document = Transcript()
    private var last: Reading?
    private var lastSize = NSSize.zero
    private var lastScale: CGFloat = 0
    override var isFlipped: Bool { true }

    func prepare(_ game: Game) {
        self.game = game
        for field in [title, state] + speakers + words + [detail] {
            field.textColor = .labelColor
            field.font = .systemFont(ofSize: 14)
            field.alignment = .left
            field.isSelectable = false
            if field === title || field === state { addSubview(field) }
            else { document.addSubview(field) }
        }
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        state.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        for field in words + [detail] {
            field.lineBreakMode = .byWordWrapping
            field.maximumNumberOfLines = 0
        }
        for field in words { field.font = .systemFont(ofSize: 15) }
        icon.imageScaling = .scaleProportionallyDown
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        icon.contentTintColor = .controlAccentColor
        icon.setAccessibilityElement(false)
        addSubview(icon)
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.documentView = document
        scroll.setAccessibilityLabel("発言とその後")
        addSubview(scroll)
        for face in faces { document.addSubview(face) }
        for box in separators {
            box.boxType = .separator
            document.addSubview(box)
        }
        divider.boxType = .separator
        addSubview(divider)
        for button in [track, play, settings] {
            button.bezelStyle = .flexiblePush
            button.borderShape = .capsule
            button.contentTintColor = .labelColor
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.controlSize = .regular
            addSubview(button)
        }
        for (id, button) in [(47, track), (48, play)] {
            button.tag = id
            button.target = game
            button.action = #selector(Game.choose(_:))
        }
        settings.target = self
        settings.action = #selector(openSettings)
        setAccessibilityLabel("住民の相談")
    }

    @objc private func openSettings() {
        guard let game, game.showTalk, !settings.isHiddenOrHasHiddenAncestor, !game.hudHidden,
              !game.useTalk, !game.readonly, game.replay == nil, game.creation == nil, game.jump == nil,
              game.watchPanel == nil, !game.hasActiveTextInput, !game.isMainGameWindowBlocked else { return }
        game.preferences.select(.residents)
        if !game.testing { game.preferences.show() }
    }

    private func reading(_ game: Game) -> Reading {
        let w = game.world
        let past = game.replay != nil
        guard let c = Conversation(w, game.archive.commands) else {
            let help: String
            if past { help = "この時点では、まだ相談はありません。" }
            else if game.readonly { help = "世界を読み込めないため、住民の会話は停止中です。" }
            else if !game.useTalk { help = "住民の会話はオフです。\nこのMacで使う会話モデルを選べます。" }
            else { help = "農村に育つと、近くの住民同士で食事や水を頼んだり、散歩に誘ったりします。等速か4倍速で見守ってください。" }
            return Reading(archive: game.archive.id, header: "住民の相談", icon: "bubble.left.and.bubble.right",
                           stamp: "", detail: help, engine: nil, messages: [], track: false,
                           watching: false, review: false, forward: false, seeking: game.jump != nil,
                           offersSettings: !past && !game.useTalk && !game.readonly && game.creation == nil && game.jump == nil)
        }
        let lines = c.lines.enumerated().map { i, line in
            Message(id: line.id, age: w.lifeMember(line.id)?.age(w.familyTime) ?? 0,
                    name: line.name, text: line.text,
                    source: line.generated.map { $0 ? (c.engine ?? "端末モデル") + "の台詞" : "ゲームが補った台詞" },
                    speaking: i == c.active)
        }
        var result = ""
        if c.silent { result = c.detail + "は声をかけませんでした。" }
        else if c.active == nil {
            result = c.status
            switch c.phase {
            case 11, 12:
                if let time = w.council?.meeting.hourLabel { result = time + "に橋のたもとで待ち合わせ" }
            case 13: result = "川沿いを散歩中"
            case 6: if !c.detail.isEmpty { result = c.detail }
            case 14, 15: break
            default: if !c.detail.isEmpty { result += "\n" + c.detail }
            }
            if let time = c.endClock { result = time + "　" + result }
        }
        let icon = c.subject == "walk" ? "figure.walk" : c.subject == "meal" ? "fork.knife" : "drop"
        return Reading(archive: game.archive.id, header: c.title, icon: icon,
                       stamp: c.start == nil ? "" : "\(c.day)日目 \(c.startClock)", detail: result,
                       engine: c.engine, messages: lines, track: c.tracked && (c.finished == nil || game.watchTalk),
                       watching: game.watchTalk, review: game.canReview(c),
                       forward: past && game.jump == nil && game.archive.beforeRendezvous(w) != nil,
                       seeking: game.jump != nil)
    }

    private func button(_ button: NSButton, _ text: String, _ icon: String, _ hint: String) {
        button.isHidden = false
        button.title = text
        button.setAccessibilityLabel(text)
        button.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        button.toolTip = hint
    }

    func update(_ game: Game, _ available: NSRect, _ scale: CGFloat) {
        let value = reading(game)
        if value == last && lastSize == available.size && lastScale == scale {
            let point = NSPoint(x: available.maxX - frame.width, y: available.maxY - frame.height)
            if point != frame.origin { setFrameOrigin(point) }
            return
        }
        let muted = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            ? NSColor.labelColor : .inspectorCaption
        let k = max(0.1, min(scale, available.width / 356))
        let width = min(404, available.width / k)
        let inset: CGFloat = 18, span = width - inset * 2
        let head: CGFloat = 46
        icon.image = NSImage(systemSymbolName: value.icon, accessibilityDescription: nil)
        icon.frame = NSRect(x: inset, y: 12, width: 24, height: 22)
        title.stringValue = value.header
        title.toolTip = value.engine.map { "端末内で生成　" + $0 }
        let titleWidth = min(span - 58, ceil(title.intrinsicContentSize.width) + 1)
        title.frame = NSRect(x: icon.frame.maxX + 7, y: 12, width: titleWidth, height: 24)
        state.isHidden = value.stamp.isEmpty
        state.textColor = muted
        state.stringValue = value.stamp
        state.setAccessibilityLabel("相談を始めた時刻　" + value.stamp)
        state.toolTip = "相談を始めた時刻"
        state.frame = NSRect(x: title.frame.maxX + 11, y: 15, width: max(1, width - title.frame.maxX - 57), height: 20)

        track.isHidden = !value.track
        play.isHidden = !value.review && !value.forward
        if value.track {
            if value.watching { button(track, "追跡をやめる", "scope", "追跡をやめる（D）") }
            else { button(track, "二人を追う", "viewfinder", "二人を追う（D）") }
            track.bezelColor = value.watching ? .controlAccentColor : nil
            track.tintProminence = value.watching ? .secondary : .automatic
        }
        if value.review { button(play, "会話を見返す", "arrow.counterclockwise", "会話の始まりから等速で再生") }
        else if value.forward { button(play, "約束の頃へ", "forward.end", "記録を待ち合わせか中止の直前まで進める") }
        settings.isHidden = !value.offersSettings
        if value.offersSettings { button(settings, "会話の設定", "gearshape", "「住民の会話」の設定を開く") }
        let buttons = [track, play, settings].filter { !$0.isHidden }
        let bottom: CGFloat = buttons.isEmpty ? 15 : 61
        let limit = max(1, available.height / k - head - bottom)
        scroll.frame = NSRect(x: inset, y: head, width: span + 8, height: limit)
        let full = min(span, scroll.contentSize.width - 8)
        var y: CGFloat = 0
        func place(_ field: NSTextField, _ text: String, _ x: CGFloat) {
            field.isHidden = false
            field.stringValue = text
            let w = max(1, full - x)
            let size = field.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: w, height: 1600))
            field.frame = NSRect(x: x, y: y, width: w, height: ceil(size.height) + 2)
            y = field.frame.maxY
        }
        func separate(_ index: Int, _ x: CGFloat) {
            y += 9
            separators[index].isHidden = false
            separators[index].frame = NSRect(x: x, y: y, width: full - x, height: 1)
            y += 10
        }
        for line in separators { line.isHidden = true }
        for i in speakers.indices {
            let label = speakers[i], phrase = words[i]
            guard value.messages.indices.contains(i) else {
                label.isHidden = true
                label.stringValue = ""
                phrase.isHidden = true
                phrase.stringValue = ""
                phrase.toolTip = nil
                phrase.setAccessibilityHelp(nil)
                faces[i].show(game, nil)
                continue
            }
            let message = value.messages[i]
            let start: CGFloat = 47
            if i > 0 { separate(i - 1, start) }
            faces[i].frame = NSRect(x: 0, y: y + 1, width: 38, height: 38)
            faces[i].show(game, message.id, selected: message.speaking)
            label.textColor = message.speaking ? .labelColor : muted
            label.font = .systemFont(ofSize: 13, weight: .semibold)
            place(label, message.name + (message.speaking ? "　発言中" : ""), start)
            y += 2
            phrase.toolTip = message.source
            phrase.setAccessibilityHelp(message.source)
            place(phrase, message.text, start)
        }
        detail.isHidden = value.detail.isEmpty
        detail.stringValue = ""
        if !value.detail.isEmpty {
            if !value.messages.isEmpty { separate(value.messages.count - 1, 0) }
            detail.textColor = value.messages.isEmpty ? .labelColor : muted
            place(detail, value.detail, 0)
        }
        let visible = min(limit, y)
        scroll.frame.size.height = visible
        document.frame = NSRect(x: 0, y: 0, width: full, height: y)
        let offset = max(0, y - visible)
        let reading = last?.messages == value.messages && last?.detail == value.detail
        let desired = reading ? min(offset, scroll.contentView.bounds.minY) : offset
        scroll.contentView.scroll(to: NSPoint(x: 0, y: desired))
        scroll.reflectScrolledClipView(scroll.contentView)

        divider.isHidden = buttons.isEmpty
        if !buttons.isEmpty {
            divider.frame = NSRect(x: inset, y: scroll.frame.maxY + 9, width: span, height: 1)
            var end = width - inset + 3
            for b in buttons.reversed() {
                let w = min(166, ceil(b.fittingSize.width) + 10)
                end -= w
                b.frame = NSRect(x: end, y: divider.frame.maxY + 8, width: w, height: 32)
                end -= 5
            }
        }
        let height = min(available.height / k, head + visible + bottom)
        frame = NSRect(x: available.maxX - width * k, y: available.maxY - height * k,
                       width: width * k, height: height * k)
        bounds = NSRect(x: 0, y: 0, width: width, height: height)
        last = value
        lastSize = available.size
        lastScale = scale
    }
}

// While watching a recording, the live world never advances. T or the
// standard return button restores the viewer's original speed and framing.
struct ConversationReturn {
    let camera:Camera
    let speed:Int
    let paused:Bool
    let carry:Double
    let previous:World
    let follow:Int?
    let wild:Int?
    let ferry:Bool
    let bird:Bool
    let birdID:Int?
    let selectedBird:Int
    let underground:Subsurface
    let tracking:Bool

    init(_ game:Game) {
        camera=game.renderer.camera
        speed=game.speed;paused=game.frozen;carry=game.carry
        previous=game.previous;follow=game.follow;wild=game.wildlifeID
        ferry=game.watchFerry
        bird=game.watchBird;birdID=game.observedSparrow;selectedBird=game.birdSlot
        underground=game.renderer.underground
        tracking=game.watchTalk
    }

    func apply(_ game:Game) {
        game.renderer.camera=camera
        game.speed=speed;game.frozen=paused;game.carry=carry
        game.previous=previous;game.follow=follow;game.wildlifeID=wild
        game.watchFerry=ferry
        game.watchBird=bird;game.observedSparrow=birdID;game.birdSlot=selectedBird
        game.renderer.underground=underground
        game.showTalk=true;game.watchTalk=tracking
    }
}

extension Game {
    // Only a new, unsolicited panel should disappear on its own. Browsing,
    // following a pair or pausing leaves the reader in control.
    func revealConversation(at now:Double) {
        guard !hudHidden,!summaryOpen,!watchBird,!watchFerry,genealogy==nil,!guide,!census,!journal,!showLife,tool==0,
              renderer.underground.mode==0,follow==nil,wildlifeID==nil,watchPanel==nil,
              world.council?.answer.silent != true else {return}
        if !showTalk || autoTalkEnd != nil {autoTalkEnd=now+15}
        showTalk=true
    }
    func fadeConversation(at now:Double,hover:Bool) {
        guard showTalk,let end=autoTalkEnd else {return}
        if frozen || hover || world.council?.phase==0 || world.council?.phase==10 {
            autoTalkEnd=max(end,now+7)
        } else if now>=end {
            showTalk=false
            autoTalkEnd=nil
        }
    }
    func canReview(_ c:Conversation)->Bool {
        guard replay==nil,creation==nil,!c.silent,c.active==nil,let start=c.start,
              start>=0,start<archive.world.tick,start>=(archive.migration?.world.tick ?? 0) else {return false}
        if archive.world.season != nil {return true}
        let nearest=archive.snapshots.last(where:{$0.world.tick<=start})?.world.tick ?? archive.migration?.world.tick ?? 0
        return start-nearest<=1200
    }
    func trackConversation() {
        guard showTalk,let c=Conversation(world,archive.commands),c.tracked else {return}
        autoTalkEnd=nil
        watchTalk.toggle()
        if watchTalk {
            recordViewpointBeforeJump()
            releaseFollow();watchFerry=false;watchBird=false;wildlifeID=nil;inspectedLot=nil;renderer.underground.mode=0
        }
    }
    func reviewConversation() {
        guard showTalk,jump==nil else {return}
        if replay != nil {
            guard let target=archive.beforeRendezvous(world) else {return}
            jump=ReplayJump(archive,target,conversation:true)
            autoTalkEnd=nil
            refresh()
            return
        }
        guard let c=Conversation(world,archive.commands),canReview(c),let start=c.start else {return}
        let nearest=archive.snapshots.last(where:{$0.world.tick<=start})?.world.tick ?? 0
        let distant=archive.world.season != nil && start-nearest>1200
        var player=Playback(world:archive.world,index:archive.commands.count)
        if !distant {
            player=archive.past(start)
            guard let first=Conversation(player.world,archive.commands),first.start==start,!first.silent else {return}
        }
        stopTalk()
        viewpointTour.stop(keepResume: false)
        guard testing || readonly || save() else {return}
        autoTalkEnd=nil
        conversationReturn=ConversationReturn(self)
        replay=player
        if distant {jump=ReplayJump(archive,start,conversation:true)}
        speed=0;frozen=false;carry=0;previous=world
        follow=nil;watchFerry=false;watchBird=false;wildlifeID=nil;renderer.underground.mode=0
        tool=0;renderer.preview = .zero
        until=0;watchTalk = !distant
        resize()
    }
}
