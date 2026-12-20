import AppKit

// One native glass surface for the conversation controls. Keep the spoken
// lines on the same surface, aligned by speaker and ordered by time.
final class ConversationPanel:NSView {
    let title=NSTextField(labelWithString:"")
    let state=NSTextField(labelWithString:"")
    let speakers=(0..<3).map{ _ in NSTextField(labelWithString:"") }
    let words=(0..<3).map{ _ in NSTextField(wrappingLabelWithString:"") }
    let detail=NSTextField(wrappingLabelWithString:"")
    let track=NSButton(),play=NSButton()
    let divider=NSBox()
    override var isFlipped:Bool {true}

    func prepare(_ game:Game) {
        for field in [title,state]+speakers+words+[detail] {
            field.textColor = .labelColor
            field.font = .systemFont(ofSize:14,weight:.regular)
            field.alignment = .left
            field.isSelectable=false
            addSubview(field)
        }
        title.font = .systemFont(ofSize:16,weight:.semibold)
        state.font = .systemFont(ofSize:13,weight:.medium)
        for f in speakers {f.font = .systemFont(ofSize:13,weight:.medium)}
        for f in words {f.font = .systemFont(ofSize:15)}
        for f in words+[detail] {
            f.lineBreakMode = .byWordWrapping
            f.maximumNumberOfLines=0
        }
        divider.boxType = .separator
        addSubview(divider)
        for (id,b) in [(47,track),(48,play)] {
            b.tag=id
            b.target=game
            b.action = #selector(Game.choose(_:))
            b.bezelStyle = .push
            b.imagePosition = .imageLeading
            b.controlSize = .regular
            addSubview(b)
        }
        setAccessibilityLabel("住民の相談")
    }
    private func button(_ b:NSButton,_ text:String,_ icon:String,_ hint:String) {
        b.isHidden=false
        if b.title != text {
            b.title=text
            b.setAccessibilityLabel(text)
            b.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)
            b.toolTip=hint
        }
    }

    // Lay out the visible rows at reading size first. Very short windows
    // can scale the complete view without losing the final line.
    func update(_ game:Game,_ available:NSRect,_ scale:CGFloat) {
        let w=game.world
        let c=Conversation(w,game.archive.commands)
        let groupWidth:CGFloat=364, inset:CGFloat=19
        let span=groupWidth-inset*2
        var y:CGFloat=14
        func place(_ field:NSTextField,_ text:String,_ width:CGFloat,extra:CGFloat=0) {
            field.isHidden=false
            if field.stringValue != text {field.stringValue=text}
            let size=field.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:width,height:1600))
            field.frame=NSRect(x:inset,y:y,width:width,height:ceil(size.height)+2)
            y+=field.frame.height+extra
        }
        for f in speakers+words {f.isHidden=true}
        detail.isHidden=true;state.isHidden=true;track.isHidden=true;play.isHidden=true
        let past=game.replay != nil
        let strong=NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let secondary=NSColor.white.withAlphaComponent(strong ? 1:0.82)
        state.textColor=secondary
        let heading=c?.title ?? "住民の相談"
        let header=y
        place(title,heading,span-30)
        title.toolTip=c?.engine.map{"端末内で生成　"+$0}
        if let c {
            if c.start != nil {
                let stamp=String(c.day)+"日目 "+c.startClock
                state.stringValue=stamp
                state.setAccessibilityLabel("相談を始めた時刻　"+stamp)
                state.toolTip="相談を始めた時刻"
                state.isHidden=false
                let x=title.frame.minX+ceil(title.intrinsicContentSize.width)+11
                state.frame=NSRect(x:x,y:header+3,width:groupWidth-41-x,height:title.frame.height-3)
            }
            y+=10
            if c.silent {
                place(detail,c.detail+"は声をかけませんでした。",span)
            } else {
                for (i,l) in c.lines.enumerated() {
                    let speaking=i==c.active
                    let label=speakers[i]
                    label.textColor=speaking ? .labelColor:secondary
                    label.font = .systemFont(ofSize:13,weight:.semibold)
                    let suffix=speaking ? "　発言中":""
                    place(label,l.name+suffix,span)
                    let phrase=words[i]
                    phrase.toolTip=l.generated.map { $0 ? (c.engine ?? "端末モデル")+"の台詞":"ゲームが補った台詞" }
                    phrase.setAccessibilityHelp(phrase.toolTip)
                    place(phrase,l.text,span,extra:i<c.lines.count-1 ? 8:0)
                }
                if c.active==nil {
                    var result=c.status
                    switch c.phase {
                    case 11,12:
                        if let time=w.council?.meeting.hourLabel {result=time+"に橋のたもとで待ち合わせ"}
                    case 13:result="川沿いを散歩中"
                    case 6:if !c.detail.isEmpty {result=c.detail}
                    case 14,15:break
                    default:
                        if !c.detail.isEmpty {result+="\n"+c.detail}
                    }
                    if let time=c.endClock {result=time+"　"+result}
                    y+=10
                    place(detail,result,span)
                }
            }
            if c.tracked && (c.finished==nil || game.watchTalk) {
                if game.watchTalk {button(track,"追跡をやめる","viewfinder","追跡をやめる（D）")}
                else {button(track,"二人を追う","viewfinder","二人を追う（D）")}
            }
            if game.canReview(c) {
                button(play,"会話を見返す","arrow.counterclockwise","会話の始まりから等速で再生")
            } else if past && game.jump==nil && game.archive.beforeRendezvous(w) != nil {
                button(play,"約束の頃へ","forward.end","記録を待ち合わせか中止の直前まで進める")
            }
        } else {
            y+=9
            let explanation:String
            if past {explanation="この時点では、まだ相談はありません。"}
            else if !game.useTalk {explanation="住民の会話はオフです。設定で端末内のモデルを選べます。"}
            else {explanation="農村に育つと、近くの住民同士で食事や水を頼んだり、散歩に誘ったりします。等速か4倍速で見守ってください。"}
            place(detail,explanation,span)
        }
        let buttons=[track,play].filter{!$0.isHidden}
        divider.isHidden=buttons.isEmpty
        if !buttons.isEmpty {
            y+=13
            divider.frame=NSRect(x:inset,y:y,width:span,height:1)
            y+=10
            var edge=groupWidth-inset+5
            for b in buttons.reversed() {
                let width=min(158,ceil(b.fittingSize.width)+8)
                edge-=width
                b.frame=NSRect(x:edge,y:y,width:width,height:32)
                edge-=5
            }
            y+=41
        } else {y+=16}
        let k=max(0.1,min(scale,available.width/groupWidth,available.height/y))
        let content=NSSize(width:groupWidth*k,height:y*k)
        frame=NSRect(x:available.maxX-content.width,y:available.maxY-content.height,width:content.width,height:content.height)
        bounds=NSRect(x:0,y:0,width:groupWidth,height:y)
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
