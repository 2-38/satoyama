import SwiftUI
import UniformTypeIdentifiers

/// An explicit export is the only way a file leaves the app container.
struct VillageDocument: FileDocument {
    static let readableContentTypes = [UTType.propertyList]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw VillageTransfer.Problem.unreadable }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Cancellation is checked on the large-stack replay thread. No partial
/// record is ever inserted on an interrupted or unsuccessful replay.
final class VillageImport: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    private var progress = 0

    func cancel() { lock.lock(); stopped = true; lock.unlock() }

    func poll() -> (Int, Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (progress, stopped)
    }

    func update(_ value: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { throw CancellationError() }
        progress = value
    }

    func rebuild(_ url: URL) async throws -> Archive {
        try await withCheckedThrowingContinuation { completion in
            ReplayWorker.run("mobile.import", quality: .userInitiated) { [self] in
                do {
                    let data = try VillageTransfer.read(url)
                    let copy = try VillageTransfer.rebuild(data, progress: update)
                    completion.resume(returning: copy)
                } catch {
                    completion.resume(throwing: error)
                }
            }
        }
    }
}

struct VillageLibrary: View {
    @ObservedObject var game: MobileGame
    @State private var importing = false
    @State private var choosingSyncFolder = false
    @State private var exporting = false
    @State private var filename = ""
    @State private var document: VillageDocument?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        List {
            if !game.shelfList.cards.isEmpty {
                Section {
                    ForEach(game.shelfList.cards) { card in
                        row(card)
                    }
                } header: {
                    Text("続きから")
                } footer: {
                    Text("開いた村だけに留守中の時間を反映します。村のデータはこの端末に保存します。")
                }
            }
            syncRows
            Section {
                Button("ファイルから取り込む", systemImage: "square.and.arrow.down") {
                    choosingSyncFolder = false
                    importing = true
                }
            } header: {
                Text("記録の写し")
            } footer: {
                Text("最初からv13で始めた広島湾・函館湾の記録（.plist）を選びます。村を最初から再現して照合し、保存時点から別の村として遊べます。以後の変更は同期しません。")
            }
            if game.shelfList.unavailable > 0 {
                Text("読み取れない記録が\(game.shelfList.unavailable)件あります。ファイルは残してあります。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if !game.shelfList.cards.isEmpty {
                Text("書き出したファイルには住民の名前や人生の記録が含まれます。自分の端末間で使ってください。")
                    .font(.footnote).foregroundStyle(.secondary).listRowBackground(Color.clear)
            }
        }
        .disabled(game.busy)
        .overlay {
            if let job = game.importJob {
                TimelineView(.periodic(from: Date(), by: 0.25)) { _ in
                    let (value, stopped) = job.poll()
                    VStack(spacing: 15) {
                        Text(stopped ? "中止しています" : "村を照合中　\(value)%").font(.headline)
                        ProgressView(value: Double(value), total: 100)
                        Button("中止する", role: .cancel) { job.cancel() }
                            .buttonStyle(.glass).disabled(stopped)
                    }
                    .padding(24)
                    .frame(maxWidth: 300)
                    .glassEffect(in: .rect(cornerRadius: 28))
                }
            } else if game.busy {
                ProgressView().padding(22).glassEffect(in: .circle)
            }
        }
        .task { if game.folderConnected { await game.refreshSync() } }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [choosingSyncFolder ? .folder : .propertyList]) { result in
            switch result {
            case .success(let url):
                if choosingSyncFolder { Task { await game.connectSyncFolder(url) } }
                else { Task { await game.takeCopy(from: url) } }
            case .failure(let error): handle(error)
            }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .propertyList,
                      defaultFilename: filename) { result in
            document = nil
            if case .failure(let error) = result { handle(error) }
        }
    }

    private var syncRows: some View {
        Section {
            if game.folderConnected {
                ForEach(game.sharedVillages.entries) { entry in
                    HStack {
                        Button(entry.branched ? entry.title + "を写しで開く" : entry.title, systemImage: "arrow.down.circle") {
                            Task { await game.openShared(entry, asCopy: entry.branched) }
                        }.accessibilityHint(entry.branched ? "別の村として開く" : "同じ村の続きから開く")
                        Spacer(minLength: 0)
                        Menu("同期した村の操作", systemImage: "ellipsis.circle") {
                            Button("写しとして開く", systemImage: "plus.square.on.square") {
                                Task { await game.openShared(entry, asCopy: true) }
                            }
                        }.labelStyle(.iconOnly)
                    }.buttonStyle(.borderless)
                }
                if game.sharedVillages.pending > 0 {
                    Text("届いていない記録があります。少し待って更新してください。")
                }
                if game.sharedVillages.damaged > 0 {
                    Text("読み取れない記録があります。元の記録は残してあります。")
                }
                if game.sharedVillages.entries.isEmpty && game.sharedVillages.pending == 0 && game.sharedVillages.damaged == 0 {
                    Text("届いた村はありません").foregroundStyle(.secondary)
                }
                Button("更新", systemImage: "arrow.clockwise") { Task { await game.refreshSync() } }
            }
            Button(game.folderConnected ? "フォルダを選び直す" : "同期フォルダを選ぶ", systemImage: "folder") {
                choosingSyncFolder = true
                importing = true
            }
            if game.folderConnected {
                Button("同期フォルダとの接続を解除", systemImage: "link.badge.minus") { game.disconnectSyncFolder() }
            }
        } header: {
            Text("同期した村")
        } footer: {
            Text(game.syncMessage ?? "両方の端末で同じiCloud Driveフォルダを選びます。村の操作メニューで「保存して引き継ぐ」を押すと、住民の記録を含む村の続きが届きます。")
        }
    }

    private func handle(_ error: Error) {
        if (error as? CocoaError)?.code != .userCancelled {
            game.problem = "ファイルにアクセスできませんでした。保存場所を確認してください。"
        }
    }

    private func row(_ card: VillageCard) -> some View {
        let vertical = type.isAccessibilitySize
        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                              : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button {
                Task { await game.open(card.id) }
            } label: {
                HStack(spacing: 10) {
                    if !vertical {
                        Image(systemName: card.location == "函館湾" ? "snowflake" : "water.waves")
                            .font(.title2).frame(width: 29)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(card.location)　\(card.day)日目").font(.headline)
                        Text("\(card.phase)・\(card.population)人").font(.subheadline)
                        Text(card.saved, format: .dateTime.year().month().day().hour().minute().second())
                            .foregroundStyle(.secondary).font(.caption)
                    }.foregroundStyle(Color(uiColor: .label))
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill").font(.subheadline)
                }.padding(.vertical, 4).contentShape(.rect)
            }.accessibilityHint("この村で続けます")
            if game.folderConnected {
                Button {
                    Task { await game.handOff(slot: card.id) }
                } label: {
                    if vertical { Label("引き継ぐ", systemImage: "arrow.up.circle") }
                    else {
                        Image(systemName: "arrow.up.circle").frame(width: 44, height: 44).contentShape(.rect)
                    }
                }.accessibilityLabel("\(card.location) \(card.day)日目を引き継ぐ")
            }
            Button {
                Task {
                    if let data = await game.exportCopy(card.id) {
                        filename = "里山-\(card.location)-\(card.day)日目-\(card.id.uuidString.prefix(6))"
                        document = VillageDocument(data: data)
                        exporting = true
                    }
                }
            } label: {
                if vertical {
                    Label("書き出す", systemImage: "square.and.arrow.up")
                } else {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(.rect)
                }
            }
            .accessibilityLabel("\(card.location) \(card.day)日目の写しを書き出す")
        }
        .buttonStyle(.borderless)
    }
}
