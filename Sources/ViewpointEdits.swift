import Foundation

/// Complete per-world viewpoint state persisted atomically as one snapshot.
/// Keeps registered bookmarks, 1–3 ordered tour stops, and explicit saver
/// sharing consistent across edits, undo/redo, rollback, and reload.
struct ViewpointSnapshot: Equatable {
    var bookmarks: [ViewpointBookmark]
    var tourIDs: [UUID]
    var shareTourWithSaver: Bool

    static let empty = ViewpointSnapshot(bookmarks: [], tourIDs: [], shareTourWithSaver: false)

    func sanitized() -> ViewpointSnapshot {
        var seenBookmarkIDs = Set<UUID>()
        var cleanBookmarks = [ViewpointBookmark]()
        for bm in bookmarks {
            guard seenBookmarkIDs.insert(bm.id).inserted else { continue }
            cleanBookmarks.append(bm)
            if cleanBookmarks.count >= ViewpointBook.maxBookmarks { break }
        }
        let validIDs = Set(cleanBookmarks.map(\.id))
        var seenTourIDs = Set<UUID>()
        var cleanTourIDs = [UUID]()
        for id in tourIDs {
            guard validIDs.contains(id), seenTourIDs.insert(id).inserted else { continue }
            cleanTourIDs.append(id)
            if cleanTourIDs.count >= SceneryTourSchedule.maxStops { break }
        }
        let cleanShare = cleanTourIDs.isEmpty ? false : shareTourWithSaver
        return ViewpointSnapshot(
            bookmarks: cleanBookmarks,
            tourIDs: cleanTourIDs,
            shareTourWithSaver: cleanShare
        )
    }
}

enum ViewpointEditKind: Equatable {
    case register
    case overwrite
    case rename
    case remove
    case removeAll

    var undoMenuTitle: String {
        switch self {
        case .register: return "視点の登録を取り消す"
        case .overwrite: return "視点の上書きを取り消す"
        case .rename: return "視点名の変更を取り消す"
        case .remove: return "視点の削除を取り消す"
        case .removeAll: return "視点の全削除を取り消す"
        }
    }

    var redoMenuTitle: String {
        switch self {
        case .register: return "視点の登録をやり直す"
        case .overwrite: return "視点の上書きをやり直す"
        case .rename: return "視点名の変更をやり直す"
        case .remove: return "視点の削除をやり直す"
        case .removeAll: return "視点の全削除をやり直す"
        }
    }

    var undoneNotice: String {
        switch self {
        case .register: return "視点の登録を取り消しました"
        case .overwrite: return "視点の上書きを取り消しました"
        case .rename: return "視点名の変更を取り消しました"
        case .remove: return "視点の削除を取り消しました"
        case .removeAll: return "視点の全削除を取り消しました"
        }
    }

    var redoneNotice: String {
        switch self {
        case .register: return "視点の登録をやり直しました"
        case .overwrite: return "視点の上書きをやり直しました"
        case .rename: return "視点名の変更をやり直しました"
        case .remove: return "視点の削除をやり直しました"
        case .removeAll: return "視点の全削除をやり直しました"
        }
    }
}

struct ViewpointUndoEntry: Equatable {
    let kind: ViewpointEditKind
    let before: ViewpointSnapshot
    let after: ViewpointSnapshot
    let tourSelectionGeneration: UInt64

    /// Build the target snapshot for Undo without resurrecting an explicitly disabled
    /// saver share or rewinding an unrelated later change to tour stop order.
    func resolvedUndoTarget(from current: ViewpointSnapshot, currentTourGeneration: UInt64) -> ViewpointSnapshot {
        let nextTourIDs = (currentTourGeneration == tourSelectionGeneration) ? before.tourIDs : current.tourIDs
        let nextShare = current.shareTourWithSaver
        return ViewpointSnapshot(
            bookmarks: before.bookmarks,
            tourIDs: nextTourIDs,
            shareTourWithSaver: nextShare
        ).sanitized()
    }

    /// Build the target snapshot for Redo with the same consent and order invariants.
    func resolvedRedoTarget(from current: ViewpointSnapshot, currentTourGeneration: UInt64) -> ViewpointSnapshot {
        let nextTourIDs = (currentTourGeneration == tourSelectionGeneration) ? after.tourIDs : current.tourIDs
        let nextShare = current.shareTourWithSaver
        return ViewpointSnapshot(
            bookmarks: after.bookmarks,
            tourIDs: nextTourIDs,
            shareTourWithSaver: nextShare
        ).sanitized()
    }
}

/// Bounded per-world undo/redo stack for viewpoint bookmark edits.
/// Cleared on world switch or reload; mutations only commit after disk save succeeds.
struct ViewpointEditStack {
    static let capacity = 50
    private(set) var undoStack = [ViewpointUndoEntry]()
    private(set) var redoStack = [ViewpointUndoEntry]()
    private(set) var tourSelectionGeneration: UInt64 = 0

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var nextUndo: ViewpointUndoEntry? { undoStack.last }
    var nextRedo: ViewpointUndoEntry? { redoStack.last }

    mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
        tourSelectionGeneration = 0
    }

    mutating func markTourSelectionChanged() {
        tourSelectionGeneration &+= 1
    }

    mutating func record(kind: ViewpointEditKind, before: ViewpointSnapshot, after: ViewpointSnapshot) {
        guard before.bookmarks != after.bookmarks || before.tourIDs != after.tourIDs else { return }
        let entry = ViewpointUndoEntry(
            kind: kind,
            before: before,
            after: after,
            tourSelectionGeneration: tourSelectionGeneration
        )
        undoStack.append(entry)
        if undoStack.count > Self.capacity {
            undoStack.removeFirst(undoStack.count - Self.capacity)
        }
        redoStack.removeAll()
    }

    @discardableResult
    mutating func commitUndo() -> ViewpointUndoEntry? {
        guard let entry = undoStack.popLast() else { return nil }
        redoStack.append(entry)
        if redoStack.count > Self.capacity {
            redoStack.removeFirst(redoStack.count - Self.capacity)
        }
        return entry
    }

    @discardableResult
    mutating func commitRedo() -> ViewpointUndoEntry? {
        guard let entry = redoStack.popLast() else { return nil }
        undoStack.append(entry)
        if undoStack.count > Self.capacity {
            undoStack.removeFirst(undoStack.count - Self.capacity)
        }
        return entry
    }
}
