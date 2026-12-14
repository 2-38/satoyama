import AppKit

extension Game {
    /// Only this process's windows are requested by captureOwnWindow.
    func handbookStudy() {
        guard testing, let bar = NSApp.mainMenu, let win = window else { return }
        let info = Bundle.main
        for key in ["CFBundleIconName", "CFBundleIconFile", "CFBundleVersion", "CFBundleShortVersionString", "CFBundleName"] {
            let value = Study.value(info.object(forInfoDictionaryKey: key) as? String, "missing " + key)
            Study.require(!value.isEmpty)
            print("info", key, value)
        }
        let icon = NSWorkspace.shared.icon(forFile: info.bundlePath)
        for s in [16, 32, 64, 256] {
            let rep = Study.value(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: s, pixelsHigh: s,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0),"missing image buffer")
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            icon.draw(in: NSRect(x: 0, y: 0, width: s, height: s))
            NSGraphicsContext.restoreGraphicsState()
            let png = Study.value(rep.representation(using: .png, properties: [:]), "PNG encoding failed")
            Study.run { try png.write(to: URL(fileURLWithPath: "workspace-\(s).png")) }
        }
        frozen = true
        let tick = world.tick
        let commands = archive.commands.count
        let makeEvent: (String, NSEvent.ModifierFlags) -> NSEvent = { key, mods in
            Study.value(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
                windowNumber: win.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key,
                isARepeat: false, keyCode: 8),"no key event")
        }
        let previousTalk = useTalk
        for key in ["c","a","v","3","4"] {
            keyDown(with: makeEvent(key, .command))
            Study.require(useTalk == previousTalk && !showTalk && tool == 0 && wildlifeID == nil)
        }
        let app = Study.value(bar.items.first?.submenu,"missing app menu")
        guard let item = app.items.first(where: { $0.action == #selector(NSApplication.orderFrontStandardAboutPanel(_:)) }),
              let help = NSApp.helpMenu else { Study.fail("Incomplete menus") }
        let oldWindows = NSApp.windows.map { $0.windowNumber }
        app.performActionForItem(at: app.index(of: item))
        DispatchQueue.main.asyncAfter(deadline: .now()+0.9) { [self] in
            guard let about = NSApp.windows.first(where: { $0.isVisible && !oldWindows.contains($0.windowNumber) && $0.canBecomeKey }) else {
                print("Missing panel", NSApp.windows.map { $0.title })
                NSApp.terminate(nil)
                return
            }
            captureOwnWindow("about",subject: about)
            DispatchQueue.main.asyncAfter(deadline: .now()+0.7) { [self] in
                about.close()
                handbook.verifyAllPages()
                for (i, name) in ["里山の遊び方","暮らしと自然","素材とライセンス"].enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now()+Double(i)*1.2) { [self] in
                        let h = help.indexOfItem(withTitle: name)
                        Study.require(h >= 0)
                        help.performActionForItem(at: h)
                        handbook.verify(i)
                        if i == 1 { handbook.window.setContentSize(NSSize(width: 400, height: 480)) }
                        if i == 2 {
                            handbook.window.setContentSize(NSSize(width: 660, height: 520))
                            handbook.window.appearance = NSAppearance(named: .darkAqua)
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now()+0.4) { [self] in
                            handbook.verify(i)
                            captureOwnWindow("read-\(i)",subject: handbook.window)
                        }
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now()+4.4) { [self] in
                    handbook.window.close()
                    Study.require(world.tick == tick && archive.commands.count == commands && frozen)
                    print("handbook-ok", tick, commands, useTalk)
                    NSApp.terminate(nil)
                }
            }
        }
    }
}
