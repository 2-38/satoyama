import SwiftUI
import AVFAudio

@main
struct SatoyamaMobile: App {
    #if MOBILE_STUDY && targetEnvironment(simulator)
    @StateObject private var game = MobileGame(seed: 81)
    #else
    @StateObject private var game = MobileGame()
    #endif

    var body: some Scene {
        WindowGroup { VillageRoot(game: game) }
    }
}

extension Color {
    static let evergreen = Color(red: 0.065, green: 0.39, blue: 0.32)
    static let villageAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.43, green: 0.93, blue: 0.81, alpha: 1)
            : UIColor(red: 0.04, green: 0.35, blue: 0.29, alpha: 1)
    })
}

struct VillageRoot: View {
    @ObservedObject var game: MobileGame
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            VillageView(game: game, active: phase == .active)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            if game.session == nil {
                Landing(game: game)
            } else if game.controlsHidden {
                VStack {
                    HStack {
                        Spacer()
                        Button("操作を表示", systemImage: "eye") { game.controlsHidden = false }
                            .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.large)
                    }
                    Spacer()
                }.padding(.horizontal, 16)
            } else {
                VillageControls(game: game)
            }
            if let mark = game.mark {
                Circle().stroke(.white, lineWidth: 2.5)
                    .frame(width: 32, height: 32).shadow(radius: 2)
                    .position(x: CGFloat(mark.x), y: CGFloat(mark.y))
                    .ignoresSafeArea().allowsHitTesting(false)
            }
            if let mark = game.disasterMark {
                Image(systemName: "scope")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 3)
                    .position(x: CGFloat(mark.x), y: CGFloat(mark.y))
                    .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            }
            if let problem = game.graphicsError {
                ContentUnavailableView("景色を表示できません", systemImage: "mountain.2",
                                       description: Text(problem))
                    .background(.regularMaterial)
            } else if let status = game.status {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(status).font(.subheadline.weight(.medium))
                }.padding(.horizontal, 18).padding(.vertical, 12)
                    .glassEffect(in: .capsule).allowsHitTesting(false)
            }
        }
        .tint(.primary)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: game.session == nil)
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notice in
            game.audio.interruption(notice)
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in
            game.audio.reset()
        }
        .onChange(of: phase, initial: true) { _, value in game.active(value) }
        .task {
            await game.refreshShelf()
            #if MOBILE_STUDY && targetEnvironment(simulator)
            await VillageWalkthrough.run(game)
            #endif
        }
        .sheet(item: $game.sheet) { section in
            VillagePages(game: game, page: section).tint(.villageAccent)
        }
        .alert("村の記録", isPresented: Binding(get: { game.sheet == nil && game.problem != nil }, set: { if !$0 { game.problem = nil } })) {
            Button("閉じる", role: .cancel) { game.problem = nil }
        } message: { Text(game.problem ?? "") }
    }
}

private struct Landing: View {
    @ObservedObject var game: MobileGame
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let short = vertical == .compact
        ZStack {
            LinearGradient(colors: [.black.opacity(0.32), .clear, .clear, .black.opacity(0.15)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Text("里山")
                        .font(.system(size: short ? 31 : 40, weight: .semibold, design: .serif))
                        .tracking(4).foregroundStyle(.white).shadow(color: .black.opacity(0.42), radius: 8, y: 2)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        game.show(.library)
                    } label: {
                        if type.isAccessibilitySize {
                            Image(systemName: "books.vertical").accessibilityLabel("村の記録")
                        } else {
                            Label("村の記録", systemImage: "books.vertical")
                                .font(.subheadline.weight(.semibold)).lineLimit(1)
                        }
                    }
                    .buttonStyle(.glass).controlSize(.large)
                    Button("遊び方", systemImage: "questionmark") { game.show(.help) }
                        .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.large)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Spacer(minLength: 0)
                if type.isAccessibilitySize {
                    ViewThatFits(in: .vertical) {
                        choice(short).fixedSize(horizontal: false, vertical: true)
                        ScrollView { choice(short) }
                            .scrollBounceBehavior(.basedOnSize)
                    }
                } else { choice(short) }
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, short ? 12 : 20)
            .padding(.top, short ? 5 : 12)
            .padding(.bottom, short ? 2 : 14)
        }
        .disabled(game.busy)
    }

    @ViewBuilder private var places: some View {
        ForEach(MobileLand.allCases) { place in
            Button { game.choose(place) } label: {
                Label(place.name, systemImage: game.land == place ? "checkmark.circle.fill" : "circle")
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(game.land == place ? .isSelected : [])
        }
    }

    private func choice(_ short: Bool) -> some View {
        VStack(alignment: .leading, spacing: short ? 10 : 16) {
            let stacked = type.isAccessibilitySize && !short
            let heading = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                  : AnyLayout(HStackLayout(spacing: 8))
            heading {
                Text("新しい村").font(.headline).accessibilityAddTraits(.isHeader)
                if !stacked { Spacer(minLength: 0) }
                Menu {
                    Picker("村の時刻", selection: $game.afternoon) {
                        Text("昼の13時").tag(true)
                        Text("現在の日本時間").tag(false)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if short && type.isAccessibilitySize {
                            Text(game.afternoon ? "13時" : "現在")
                        } else {
                            Label(game.afternoon ? "昼の13時" : "日本時間", systemImage: game.afternoon ? "sun.max" : "clock")
                        }
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.subheadline).foregroundStyle(.primary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(minHeight: 44).contentShape(.rect)
                }.tint(.primary).accessibilityLabel("開始時刻").accessibilityValue(game.afternoon ? "昼の13時" : "日本時間")
            }
            if type.isAccessibilitySize {
                if short {
                    // Keep the call to action visible on a landscape phone.
                    // If both names won't fit at this type size, stack them
                    // inside the scrollable version of the card.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 24) { places }
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                        VStack(spacing: 6) { places }
                    }
                } else {
                    places
                }
            } else {
                Picker("場所", selection: Binding(get: { game.land }, set: { game.choose($0) })) {
                    ForEach(MobileLand.allCases) { Text($0.name).tag($0) }
                }.pickerStyle(.segmented)
            }
            if !short {
                Text(game.land.caption).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                game.start()
            } label: {
                if type.isAccessibilitySize {
                    Text("始める").font(.headline).frame(maxWidth: .infinity)
                        .accessibilityLabel(game.land.name + "で始める")
                } else {
                    Label(game.land.name + "で始める", systemImage: "leaf.fill")
                        .font(.headline).frame(maxWidth: .infinity)
                }
            }.buttonStyle(.glassProminent).controlSize(.large).tint(.evergreen)
                .disabled(!game.showingScene)
        }
        .padding(short ? 15 : 21)
        .frame(maxWidth: short ? (type.isAccessibilitySize ? 500 : 366) : 410)
        .glassEffect(.regular, in: .rect(cornerRadius: 32))
    }
}
