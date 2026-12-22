import SwiftUI
import Charts

struct VillagePages: View {
    @ObservedObject var game: MobileGame
    let page: VillageSheet

    private var title: String {
        switch page {
        case .library: return "村の記録"
        case .clock: return "時間"
        case .observe: return "観察"
        case .journal: return "できごと"
        case .life: return game.world.lifeMember(game.lifeID)?.name ?? "人生"
        case .water: return "食料と水"
        case .help: return "遊び方"
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch page {
                case .library: VillageLibrary(game: game)
                case .clock: clock
                case .observe: ObserverPage(game: game)
                case .journal: JournalPage(game: game)
                case .life: ResidentPage(game: game, id: game.lifeID)
                case .water: BudgetPage(world: game.world, replay: game.reviewing)
                case .help: help
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", systemImage: "xmark") { game.sheet = nil }
                        .disabled(game.busy)
                }
            }
        }
        .presentationDetents(page == .library || page == .life || page == .help || page == .water || page == .journal
                             ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(game.busy)
        .alert("村の記録", isPresented: Binding(get: { game.problem != nil }, set: { if !$0 { game.problem = nil } })) {
            Button("閉じる", role: .cancel) { game.problem = nil }
        } message: { Text(game.problem ?? "") }
    }

    private var clock: some View {
        List {
            Section {
                ForEach(VillageSession.Stop.allCases.filter { !$0.reached(in: game.world) }, id: \.self) { stop in
                    Button { game.advance(to: stop) } label: {
                        Label(stop.title, systemImage: "forward.end")
                    }
                }
            } header: {
                Text("早送りして止める")
            } footer: {
                Text("途中でも左下の一時停止で止められます。")
            }
            Section("速さを選んで再生") {
                ForEach(Season.rates, id: \.self) { rate in
                    Button {
                        game.play(rate)
                    } label: {
                        HStack {
                            Text(rate == 1 ? "等速" : Season.speedLabel(rate))
                            Spacer()
                            if game.session?.rate == rate { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
        }
    }

    private var help: some View {
        List {
            Section("はじめの一歩") {
                hint("leaf", "場所を選ぶ", "広島湾か函館湾を選びます。毎回違う森が育ち、前の村は「村の記録」に残ります。")
                hint("clock", "最初の人を待つ", "はじめは野生の土地です。「人が来るまで」で早送りし、「家が建つまで」で集落の始まりを見届けましょう。")
            }
            Section("村に近づく") {
                hint("hand.draw", "視点を動かす", "1本指で回転、2本指で平行移動。指を広げると拡大します。地面をタップすると、その場所が中心になります。")
                hint("binoculars", "暮らしを見る", "住民や動物をタップすると追いかけます。住民の名前を押すと人生が開きます。家をタップすると室内を見られます。追跡中は指を広げて拡大し、×で元の視点に戻れます。")
                hint("tram", "景色を選ぶ", "「観察」の「景色」から川の中や、時代に応じた乗り物を見られます。画面下の名前を押して視点を切り替えます。")
                hint("drop", "世話をする", "「世話」から食事か水を選び、開けた地面をタップします。左上の時刻を押すと備蓄を確認できます。")
                hint("exclamationmark.triangle", "災害を起こす", "村のメニューの「災害」で種類を選び、景色をタップして場所を決めます。隕石は3種類あり、大型隕石と巨大隕石は地面にクレーターを残します。「発生させる」を押すと時間が等速になります。")
            }
            Section("時間と保存") {
                hint("book", "過去を見る", "「記録」からできごとや日付を選べます。過去では観察だけができ、「現在へ」で元の村に戻れます。")
                hint("speaker.wave.2", "環境音", "村のメニューで音を切り替えます。一時停止中、早送り中、パネルや過去を見ているときは静かになります。")
                hint("square.and.arrow.down", "続きを遊ぶ", "村は定期的に自動保存されます。右上のメニューで保存して戻り、次は「村の記録」から開きます。留守中も等速で時間が進みます。")
            }
        }
    }

    private func hint(_ symbol: String, _ heading: String, _ detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 5) {
                Text(heading).font(.headline)
                Text(detail).foregroundStyle(.secondary).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        } icon: { Image(systemName: symbol) }.padding(.vertical, 5)
    }
}

private struct ObserverPage: View {
    @ObservedObject var game: MobileGame
    @State private var section = 0
    var world: World { game.world }

    var body: some View {
        VStack(spacing: 0) {
            Picker("観察する対象", selection: $section) {
                Text("住民").tag(0)
                Text("動物").tag(1)
                Text("家").tag(2)
                Text("景色").tag(3)
            }.pickerStyle(.segmented).padding(.horizontal, 20).padding(.vertical, 9)
            List {
                switch section {
                case 0: people
                case 1: animals
                case 2: homes
                default: sights
                }
                Section("眺める") {
                    Button("川の上", systemImage: "water.waves") { game.homeView() }
                    if !world.isWilderness {
                        Button("集落", systemImage: "house") { game.homeView(camp: true) }
                    }
                    Button("湾を見渡す", systemImage: "mountain.2") { game.homeView(bay: true) }
                }
            }
        }
    }

    @ViewBuilder private var sights: some View {
        Section("この時代の景色") {
            ForEach(VillageSight.allCases.filter { $0.available(in: world) }) { sight in
                Button {
                    game.focus(.sight(sight))
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(sight.title).font(.headline)
                            Text(sight.views(in: world).joined(separator: "・"))
                                .font(.caption).foregroundStyle(Color(uiColor: .secondaryLabel))
                        }.padding(.vertical, 3)
                    } icon: { Image(systemName: sight.icon) }
                }
            }
        }
        let later = VillageSight.allCases.filter { !$0.available(in: world) && $0.chapter != nil }
        if !later.isEmpty {
            Section {
                ForEach(later) { sight in
                    if let chapter = sight.chapter {
                        LabeledContent {
                            Text("\(chapter.rawValue + 1)日目以降")
                        } label: {
                            Label(sight.title, systemImage: sight.icon)
                        }.font(.subheadline)
                    }
                }
            } header: {
                Text("これからの景色")
            } footer: {
                Text("村が工業・電化の時代に入り、それぞれの日を迎えると見られます。宇宙旅行は架空の未来の話です。")
            }
        }
    }

    @ViewBuilder private var people: some View {
        let residents = world.people.filter { $0.species == 0 }.compactMap { world.resident($0) }
        if residents.isEmpty {
            waiting("まだ住民はいません", .arrival)
        } else {
            Section("名前を選ぶと人生と記憶を読めます") {
                ForEach(residents, id: \.id) { resident in
                    NavigationLink {
                        ResidentPage(game: game, id: resident.id)
                            .navigationTitle(resident.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(resident.name)　\(resident.age(world.familyTime))歳").font(.headline)
                            if let life = resident.life {
                                Text(life.mood.label + "・" + life.goal.label)
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 2)
                    }
                }
            }
        }
    }

    @ViewBuilder private var animals: some View {
        let population = world.ecology.animals.filter(\.canObserve)
        if population.isEmpty { Text("今見られる動物はいません") }
        ForEach(Species.allCases, id: \.self) { species in
            let family = population.filter { $0.species == species }
            if !family.isEmpty {
                DisclosureGroup("\(species.name)　\(family.count)匹") {
                    ForEach(family, id: \.id) { animal in
                        Button {
                            game.focus(.animal(animal.id))
                        } label: {
                            HStack {
                                Text("\(animal.species.name) #\(animal.id)")
                                Spacer()
                                Text(animal.state).font(.subheadline).foregroundStyle(.secondary)
                                Image(systemName: "scope")
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var homes: some View {
        let lots = world.lots.indices.compactMap { HouseLayout(world, $0) }
        if lots.isEmpty { waiting("見学できる家はまだありません", .firstHome) }
        ForEach(lots, id: \.lot) { layout in
            let visit = HouseVisit(lot: layout.lot, floor: layout.bestFloor(world))
            if let shell = RoomShell(world, visit) {
                Button {
                    game.focus(.home(visit))
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(shell.style?.label ?? (shell.kind == .tower ? "高層住宅" : "集合住宅"))
                            Text("区画\(layout.lot + 1)・\(shell.levels)階建て")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: shell.apartments ? "building.2" : "house") }
                }
            }
        }
    }

    private func waiting(_ note: String, _ stop: VillageSession.Stop) -> some View {
        Section {
            Text(note).foregroundStyle(.secondary)
            if game.ready && !stop.reached(in: world) {
                Button(stop.title, systemImage: "forward.end") { game.advance(to: stop) }
            }
        }
    }
}

private struct ResidentPage: View {
    @ObservedObject var game: MobileGame
    let id: Int?
    var world: World { game.world }

    var body: some View {
        if let member = world.lifeMember(id) {
            List {
                Section {
                    LabeledContent("年齢", value: "\(member.age(world.familyTime))歳")
                    if member.alive {
                        Button("この人を見る", systemImage: "scope") { game.focus(.resident(member.id)) }
                    }
                }
                if let life = member.life {
                    Section("今の気持ち") {
                        Label(life.mood.label, systemImage: "heart")
                        Text(life.moodReason).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Section("目標") {
                        Text(life.goal.label).font(.headline)
                        Text(life.goalReason).font(.subheadline).foregroundStyle(.secondary)
                        ProgressView(value: Double(min(life.progress, life.target)), total: Double(max(life.target, 1)))
                            .accessibilityLabel("目標の達成度")
                    }
                    Section("人生の願い") {
                        Text(life.purpose.label)
                        Text(life.purposeProgress).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !life.memories.isEmpty {
                        Section("思い出") {
                            ForEach(life.memories.indices.reversed(), id: \.self) { index in
                                let entry = life.memories[index]
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("\(entry.day)日目").font(.caption).foregroundStyle(.secondary)
                                        Text(entry.text(in: world))
                                    }
                                    Spacer()
                                    if !game.reviewing && JournalCatalog.replayability(forTick: entry.tick, in: game.archive) == .exact {
                                        Button("この時を見る", systemImage: "clock.arrow.circlepath") {
                                            game.review(entry.tick)
                                        }.labelStyle(.iconOnly).buttonStyle(.borderless).controlSize(.large)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView("この時代の住民ではありません", systemImage: "person")
        }
    }
}

private struct JournalPage: View {
    @ObservedObject var game: MobileGame
    @State private var selectedDay = 1.0
    @State private var query = ""

    var body: some View {
        let archive = game.archive
        let today = archive.world.day
        let catalog = JournalCatalog.build(archive: archive, horizonTick: archive.world.tick,
                                           filter: JournalFilter(query: query))
        List {
            if let timeline = SeasonTimeline(archive.world, archive.commands), query.isEmpty {
                let when = min(archive.world.tick, timeline.frame(at: (Int(selectedDay) - 1) * Season.day))
                Section {
                    if today > 1 {
                        Slider(value: $selectedDay, in: 1...Double(today), step: 1)
                            .accessibilityLabel("振り返る日")
                            .accessibilityValue("\(Int(selectedDay))日目")
                    }
                    Button(timeline.stamp(when) + "を見る", systemImage: "clock.arrow.circlepath") {
                        game.review(when)
                    }.disabled(JournalCatalog.replayability(forTick: when, in: archive) != .exact)
                } header: {
                    Text("日付を選ぶ")
                } footer: {
                    Text("過去を見ている間、現在の村は一時停止します。")
                }
            }
            Section {
                if catalog.entries.isEmpty {
                    Text(query.isEmpty ? "できごとが増えると、ここに並びます。" : "該当する記録がありません。")
                        .foregroundStyle(.secondary)
                }
                ForEach(catalog.entries, id: \.number) { entry in
                    Button {
                        game.review(entry.tick)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.stampLabel + "・" + entry.categoryName)
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(entry.title).foregroundStyle(.primary)
                                if let reason = entry.replayability.explanation {
                                    Text(reason).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if entry.replayability.isReplayable { Image(systemName: "clock.arrow.circlepath") }
                        }.padding(.vertical, 3)
                    }.disabled(!entry.replayability.isReplayable)
                }
            } header: { Text("できごとから振り返る") }
        }
        .searchable(text: $query, prompt: "できごとを検索")
    }
}

private struct BudgetPage: View {
    let world: World
    let replay: Bool

    var body: some View {
        let budget = world.waterBudgetReport(replay: replay)
        let history = budget.entries.map(\.record).sorted { $0.day < $1.day }
        List {
            Section("\(world.day)日目　\(world.clockLabel)" + (replay ? "・過去" : "")) {
                LabeledContent("食料", value: world.food, format: .number.precision(.fractionLength(1)))
                LabeledContent("村の水", value: world.water, format: .number.precision(.fractionLength(1)))
            }
            if history.count > 1 {
                Section("水の備蓄・直近\(history.count)日") {
                    Chart(history, id: \.day) { item in
                        LineMark(x: .value("日", String(item.day)), y: .value("村の水", item.endWater))
                            .foregroundStyle(Color.teal)
                        PointMark(x: .value("日", String(item.day)), y: .value("村の水", item.endWater))
                            .foregroundStyle(item.pondReleaseIn > 0 ? Color.orange : Color.teal)
                    }
                    .chartXAxis { AxisMarks(values: history.map { String($0.day) }) }
                    .chartYScale(domain: 0...max(20, (history.map(\.endWater).max() ?? 0) * 1.08))
                    .frame(height: 144).padding(.vertical, 6)
                    Text("オレンジはため池からの放流日。今日の値は集計途中です。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section(budget.headline) {
                Text(budget.summary).font(.callout)
                ForEach(budget.entries, id: \.record.day) { entry in
                    DisclosureGroup("\(entry.record.day)日目") {
                        Text(entry.detail).font(.footnote.monospacedDigit()).textSelection(.enabled)
                    }
                }
            }
        }
    }
}
