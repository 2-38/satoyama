import AppKit

extension Game {
    // Only the present's local record can take part in a handoff.
    var canUseVillageSync: Bool {
        !testing && !villageSyncRunning && !readonly && creation == nil && watchPanel == nil &&
            replay == nil && jump == nil && pendingMoment == nil && activeMovie?.job == nil
    }

    func chooseVillageSyncFolder() {
        guard canUseVillageSync, let window else { return }
        let panel = NSOpenPanel()
        panel.title = "村の同期フォルダを選ぶ"
        panel.message = "MacとiPhone・iPadで同じiCloud Driveフォルダを選んでください。"
        panel.prompt = "選ぶ"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self, let url = panel.url else { return }
            do {
                let bookmark = try VillageSync.remember(url)
                UserDefaults.standard.set(bookmark, forKey: VillageSync.preference)
                self.say("同期フォルダを選びました", 6)
            } catch { self.villageSyncError(error) }
        }
    }

    func handOffVillage() {
        guard canUseVillageSync, !hasUnappliedAbsence else { return }
        let sync: VillageSync
        do { sync = try VillageSync.configured() }
        catch { villageSyncError(error); return }
        if targetEra != nil { stopCalendar(arrived: false) }
        frozen = true
        stopTalk()
        excludeReplayBrowseTimeFromWallClock(at: Date())
        guard save() else { return }
        villageSyncRunning = true
        let checkpoint = archive
        say("村の記録を照合中", 30)
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.villageSyncRunning = false; self.refresh() }
            do {
                let entry = try await VillageSync.work { try sync.publish(checkpoint) }
                self.say(entry.label + "を同期フォルダに保存しました", 10)
            } catch { self.villageSyncError(error) }
        }
    }

    func listSharedVillages() {
        guard canUseVillageSync, let window else { return }
        let sync: VillageSync
        do { sync = try VillageSync.configured() }
        catch { villageSyncError(error); return }
        villageSyncRunning = true
        Task { @MainActor [weak self, weak window] in
            guard let self else { return }
            do {
                let library = try await VillageSync.work { try sync.listing() }
                self.villageSyncRunning = false
                guard self.canUseVillageSync, let window else { return }
                self.selectSharedVillage(library, sync: sync, in: window)
            } catch {
                self.villageSyncRunning = false
                self.villageSyncError(error)
            }
        }
    }

    private func selectSharedVillage(_ library: VillageSync.Library, sync: VillageSync, in window: NSWindow) {
        let panel = NSAlert()
        panel.messageText = "同期した村を開く"
        let waiting = library.pending > 0 ? "・まだ届いていない村が\(library.pending)件" : ""
        let damaged = library.damaged > 0 ? "・読み取れない村が\(library.damaged)件" : ""
        guard !library.entries.isEmpty else {
            panel.informativeText = "届いた村はありません\(waiting)\(damaged)。他の端末で保存した後、少し待って開き直してください。"
            panel.addButton(withTitle: "閉じる")
            panel.beginSheetModal(for: window)
            return
        }
        panel.informativeText = "続きから遊ぶ村を選びます。別々に進めた村は「写しとして開く」で両方残せます\(waiting)\(damaged)。"
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 28))
        picker.addItems(withTitles: library.entries.map(\.title))
        panel.accessoryView = picker
        panel.addButton(withTitle: "開く")
        panel.addButton(withTitle: "写しとして開く")
        panel.addButton(withTitle: "キャンセル").keyEquivalent = "\u{1b}"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn,
                  library.entries.indices.contains(picker.indexOfSelectedItem) else { return }
            self?.openSharedVillage(library.entries[picker.indexOfSelectedItem], sync: sync,
                                    asCopy: response == .alertSecondButtonReturn)
        }
    }

    private func openSharedVillage(_ entry: VillageSync.Entry, sync: VillageSync, asCopy: Bool) {
        guard canUseVillageSync, !hasUnappliedAbsence else { return }
        guard !entry.branched || asCopy else { villageSyncError(VillageSync.Problem.conflict); return }
        if targetEra != nil { stopCalendar(arrived: false) }
        frozen = true
        stopTalk()
        villageSyncRunning = true
        let original = store.url
        say("村の記録を照合中", 30)
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let received = try await VillageSync.work { try sync.receive(entry.revision, asCopy: asCopy) }
                self.villageSyncRunning = false
                // The player can switch villages while the file arrives.
                // Apply this result only to the world that requested it.
                guard self.canUseVillageSync, self.store.url == original, !self.hasUnappliedAbsence,
                      self.save() else { return }
                let result = try VillageSync.install(received, in: original.deletingLastPathComponent(), asCopy: asCopy)
                self.store = result.store
                self.install(result.archive, resumingClock: false)
                UserDefaults.standard.set(result.store.url.lastPathComponent, forKey: "currentSlot")
                self.say(asCopy ? "写しを開きました" : result.keptLocal ? "この端末の続きから再開しました" : "同期した村を開きました", 7)
                self.refresh()
            } catch {
                self.villageSyncRunning = false
                self.villageSyncError(error)
            }
        }
    }

    private func villageSyncError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ??
            "同期フォルダにアクセスできません。場所を選び直すか、少し待って開いてください。"
        say(message, 12)
        guard let window, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "村の同期"
        alert.informativeText = message
        alert.addButton(withTitle: "閉じる")
        alert.beginSheetModal(for: window)
    }
}
