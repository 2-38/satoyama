import AppKit

/// The same actions serve the main menu, the customization palette and
/// the toolbar's overflow menu. Keep file access out of toolbar validation.
private enum VillageItem: Int, CaseIterable {
    case new = 25, open = 16, back = 200, forward = 201, register = 202
    case small = 35, movie = 46, settings = 24, save = 14, overview = 9, sculpt = 385, disasters = 370

    var identifier: NSToolbarItem.Identifier {
        .init("run.kan.satoyama.village.\(rawValue)")
    }

    var description: (title: String, symbol: String, hint: String) {
        switch self {
        case .new:      ("新しい世界", "globe.asia.australia", "地球儀で場所を選ぶ（⌘N）")
        case .open:     ("世界を開く", "folder", "保存した世界を開く（⌘O）")
        case .back:     ("戻る", "chevron.backward", "前の視点に戻る（⌘[）")
        case .forward:  ("進む", "chevron.forward", "次の視点に進む（⌘]）")
        case .register: ("視点を登録", "bookmark", "この視点を登録（⌘D）")
        case .small:    ("小窓", "pip.enter", "小窓で見る（⇧⌘P）")
        case .movie:    ("書き出す", "square.and.arrow.up", "タイムラプスを書き出す")
        case .settings: ("設定", "gearshape", "里山の設定（⌘,）")
        case .save:     ("保存", "square.and.arrow.down", "世界を保存（⌘S）")
        case .overview: ("全景", "mountain.2", "全景を見る（G）")
        case .sculpt:   ("地形", "paintbrush.pointed", "地形を掘る・盛る・ならす（6 / 7 / 8）")
        case .disasters: ("災害", "burst", "爆発・隕石・津波を起こす")
        }
    }
}

private final class VillagePicker: NSMenuToolbarItem {
    weak var game: Game?
    override func validate() {
        isEnabled = game?.toolbarAllows(tag) == true
    }
}

extension Game: NSToolbarDelegate, NSToolbarItemValidation {
    func installVillageToolbar(in window: NSWindow) {
        let bar = NSToolbar(identifier: "run.kan.satoyama.village")
        bar.displayMode = .iconOnly
        bar.allowsUserCustomization = true
        bar.autosavesConfiguration = !testing
        bar.delegate = self
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unifiedCompact
        window.toolbar = bar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [VillageItem.new.identifier, VillageItem.open.identifier, .flexibleSpace,
         VillageItem.back.identifier, VillageItem.forward.identifier, VillageItem.register.identifier,
         .space, VillageItem.sculpt.identifier, VillageItem.disasters.identifier, VillageItem.small.identifier,
         VillageItem.movie.identifier, .space, VillageItem.settings.identifier]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        VillageItem.allCases.map(\.identifier) + [.space, .flexibleSpace]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let action = VillageItem.allCases.first(where: { $0.identifier == identifier }) else {return nil}
        let item: NSToolbarItem
        let description = action.description
        if action == .open || action == .disasters || action == .sculpt {
            let picker = VillagePicker(itemIdentifier:identifier)
            picker.game = self
            let menuTitle = action == .open ? "保存した世界" : action == .sculpt ? "地形" : "災害"
            picker.menu = NSMenu(title: menuTitle)
            picker.menu.delegate = self
            picker.menu.autoenablesItems = false
            item = picker
        } else {
            item = NSToolbarItem(itemIdentifier:identifier)
            item.target = self
            item.action = #selector(useToolbar(_:))
        }
        item.tag = action.rawValue
        item.label = description.title
        item.paletteLabel = description.title
        item.toolTip = description.hint
        item.image = NSImage(systemSymbolName:description.symbol,accessibilityDescription:description.title)
        item.isBordered = true
        return item
    }

    fileprivate func toolbarAllows(_ tag: Int) -> Bool {
        guard window?.attachedSheet == nil, watchPanel == nil,
              VillageItem(rawValue:tag) != nil else { return false }
        if tag == VillageItem.disasters.rawValue { return canUseDisasterTools }
        if tag == VillageItem.sculpt.rawValue { return canUseSculptTools }
        let item = NSMenuItem()
        item.tag = tag
        return validateMenuItem(item)
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        if item.tag == VillageItem.movie.rawValue {
            let next = activeMovie?.job != nil ? "書き出しの進み具合を表示" : VillageItem.movie.description.hint
            if item.toolTip != next { item.toolTip = next }
        }
        return toolbarAllows(item.tag)
    }

    @objc private func useToolbar(_ item: NSToolbarItem) {
        guard validateToolbarItem(item) else {return}
        command(item.tag)
    }
}
