import AppKit

/// One count per species, with an action only where the camera can follow
/// a living, observable animal. The regional count describes a wider area.
final class EcologyInspector: NSView {
    private let heading=NSTextField(labelWithString:"生態系")
    private let caption=NSTextField(labelWithString:"")
    private let detail=NSTextField(labelWithString:"村で見られる生き物")
    private let label=NSTextField(labelWithString:"個体数")
    private let separator=NSBox()
    private let total=NSTextField(labelWithString:"")
    private let resources=NSTextField(labelWithString:"")
    private let scroll=NSScrollView()
    private let doc=Game.FlippedDocView()
    let species=Species.allCases.map{ _ in AnimalButton(frame:.zero) }
    override var isFlipped:Bool {true}
    override func scrollWheel(with event:NSEvent) { scroll.scrollWheel(with:event) }

    final class AnimalButton: NSButton {
        private let count=NSTextField(labelWithString:"")
        private let actionMark=NSImageView()
        private let rule=NSBox()
        private let activity=NSTextField(labelWithString:"")
        override init(frame:NSRect) {
            super.init(frame:frame)
            alignment = .left
            isBordered=false
            actionMark.image=VillageControl.symbol("chevron.forward")
            actionMark.contentTintColor = .secondaryLabelColor
            actionMark.imageScaling = .scaleProportionallyUpOrDown
            rule.boxType = .separator
            for child in [count,activity,actionMark,rule] as [NSView] {
                child.setAccessibilityElement(false)
                addSubview(child)
            }
            activity.textColor = .inspectorCaption
            activity.alignment = .right
            count.alignment = .right
        }
        required init?(coder:NSCoder){fatalError()}
        override func hitTest(_ point:NSPoint)->NSView? {super.hitTest(point)==nil ? nil:self}

        func update(_ kind:Species,_ observed:[Critter],frame rect:NSRect,scale k:CGFloat) {
            frame=rect
            title=kind.name
            let available=observed.contains(where:\.canObserve)
            isEnabled=available
            let state=observed.isEmpty ? "不在":available ? "":"休息中"
            activity.stringValue=state
            activity.font = .systemFont(ofSize:12*k)
            activity.frame=NSRect(x:rect.width-186*k,y:bounds.midY-9*k,width:100*k,height:18*k)
            count.stringValue=String(observed.count)
            count.font = .monospacedDigitSystemFont(ofSize:14*k,weight:.medium)
            count.frame=NSRect(x:rect.width-77*k,y:bounds.midY-10*k,width:50*k,height:20*k)
            actionMark.frame=NSRect(x:rect.width-17*k,y:bounds.midY-6*k,width:12*k,height:12*k)
            actionMark.isHidden = !available
            rule.frame=NSRect(x:0,y:0,width:rect.width,height:1)
            font = .systemFont(ofSize:14*k,weight:.medium)
            let help=available ? "観察する":state
            setAccessibilityLabel("\(kind.name)、\(observed.count)、\(help)")
            toolTip=available ? kind.name+"を観察する":kind.name+"は現在"+state+"です"
        }
    }

    func prepare(_ game:Game) {
        setAccessibilityLabel("生態系")
        for field in [heading,caption,detail,label,total,resources] {
            addSubview(field)
            field.textColor = field===heading || field===total ? .labelColor:.inspectorCaption
        }
        label.alignment = .right
        scroll.drawsBackground=false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller=true
        scroll.autohidesScrollers=true
        scroll.documentView=doc
        scroll.setAccessibilityLabel("生き物を選んで観察")
        addSubview(scroll)
        separator.boxType = .separator
        addSubview(separator)
        for (b,kind) in zip(species,Species.allCases) {
            b.tag=120+kind.rawValue
            b.target=game
            b.action=#selector(Game.choose(_:))
            doc.addSubview(b)
        }
    }

    func update(_ world:World,_ space:NSRect,scale k:CGFloat) {
        let w=382*k,h=min(450*k,space.height)
        frame=NSRect(x:space.maxX-w,y:space.maxY-h,width:w,height:h)
        let inset=18*k,width=w-2*inset
        heading.font = .systemFont(ofSize:18*k,weight:.semibold)
        heading.frame=NSRect(x:inset,y:12*k,width:84*k,height:26*k)
        caption.font = .systemFont(ofSize:13*k)
        caption.stringValue="地域個体群  \(world.community.values.filter{$0>0.072}.count)種"
        caption.frame=NSRect(x:94*k,y:17*k,width:width-120*k,height:20*k)
        detail.font = .systemFont(ofSize:12*k)
        detail.frame=NSRect(x:inset,y:51*k,width:205*k,height:18*k)
        label.font=detail.font
        label.frame=NSRect(x:w-inset-123*k,y:51*k,width:80*k,height:18*k)
        scroll.frame=NSRect(x:inset,y:74*k,width:width,height:h-151*k)
        let eco=world.ecology
        let row=37*k
        let rowWidth=max(1,min(scroll.contentSize.width,width-16))
        doc.frame=NSRect(x:0,y:0,width:scroll.contentSize.width,height:row*CGFloat(species.count))
        let observed=Dictionary(grouping:eco.animals,by:\.species)
        for (i,s) in Species.allCases.enumerated() {
            let rect=NSRect(x:0,y:CGFloat(i)*row,width:rowWidth,height:row)
            species[i].update(s,observed[s] ?? [],frame:rect,scale:k)
        }
        separator.frame=NSRect(x:inset,y:h-71*k,width:width,height:1)
        total.frame=NSRect(x:inset,y:h-59*k,width:width,height:20*k)
        resources.frame=NSRect(x:inset,y:h-36*k,width:width,height:20*k)
        total.font = .monospacedDigitSystemFont(ofSize:13*k,weight:.medium)
        resources.font = .monospacedDigitSystemFont(ofSize:12*k,weight:.regular)
        total.stringValue="出生 \(eco.count.births)　捕食 \(eco.count.caught)　餓死 \(eco.count.starved)　老衰 \(eco.count.aged)"
        total.toolTip=total.stringValue
        resources.stringValue="草 \(Int(eco.grass))　水生餌 \(Int(eco.plankton))"
    }
}
