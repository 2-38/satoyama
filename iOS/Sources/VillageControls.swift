import SwiftUI

private extension DisasterKind {
    var symbol: String {
        switch self {
        case .explosion: return "burst.fill"
        case .meteor, .heavyMeteor, .giantMeteor: return "sparkle"
        case .tsunami: return "water.waves"
        }
    }

}

struct VillageControls: View {
    @ObservedObject var game: MobileGame
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.dynamicTypeSize) private var type
    private var world: World { game.world }

    var body: some View {
        if let session = game.session {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    clock
                    Spacer(minLength: 0)
                    options
                }
                if let text = game.message {
                    Text(text).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                        .padding(.horizontal, 15).padding(.vertical, 10)
                        .glassEffect(in: .rect(cornerRadius: 19)).allowsHitTesting(false)
                }
                Spacer(minLength: 0)
                if let mode = game.sculptMode {
                    sculptControls(mode)
                } else if let disaster = game.disaster {
                    disasterControls(disaster)
                } else if let item = game.gift {
                    HStack(spacing: 12) {
                        Label(item.title + "を置く場所をタップ", systemImage: item.symbol)
                            .font(.callout.weight(.medium))
                        Button("やめる", systemImage: "xmark") { game.gift = nil }
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }
                    .padding(.leading, 20).padding(.trailing, 4)
                    .glassEffect(in: .capsule)
                } else if game.showingScene && session.through == nil {
                    if game.reviewProgress == nil,
                       let event = world.activeSandboxDisaster, let kind = DisasterKind(rawValue: event.kind) {
                        Label(kind.title + "・" + kind.stage(at: world.tick - event.tick), systemImage: kind.symbol)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .glassEffect(in: .capsule)
                    }
                    if let subject = game.lens.subject { inspection(subject) }
                    else if let stop = session.goal?.stop {
                        Button(stop.title + "・停止", systemImage: "pause.fill", action: game.togglePause)
                            .buttonStyle(.glass).controlSize(.large)
                    } else if !game.reviewing && !type.isAccessibilitySize && world.season?.settled == nil {
                        let step: VillageSession.Stop = world.isWilderness ? .arrival : .firstHome
                        Button(step.title, systemImage: "forward.end.fill") { game.advance(to: step) }
                            .font(.subheadline.weight(.medium))
                            .buttonStyle(.glass).controlSize(.large)
                    }
                    transport(session)
                }
            }
            // Keep the playfield usable on a phone. The expanded sheets
            // and VoiceOver still present all details at the requested size.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 14)
            .padding(.top, vertical == .compact ? 4 : 8)
            .padding(.bottom, vertical == .compact ? 0 : 8)
        }
    }

    private var clock: some View {
        Button { game.show(.water) } label: {
            HStack(spacing: 10) {
                Image(systemName: world.rain ? "cloud.rain.fill" : "mountain.2.fill")
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(world.day)日目　\(world.clockLabel)")
                        .font(.subheadline.bold().monospacedDigit())
                    if type.isAccessibilitySize {
                        Text("\(game.regionName)・\(world.population)人")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("\(game.regionName)・\(world.settlement)・\(world.population)人")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.72)
            }
            .padding(.horizontal, 15).padding(.vertical, 9)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel("\(game.regionName)、\(world.day)日目、\(world.clockLabel)、\(world.settlement)、\(world.population)人")
        .accessibilityHint("食料と水の記録を開きます")
        .disabled(game.reviewProgress != nil)
    }

    private var options: some View {
        Menu {
            Section {
                Button("川の上へ", systemImage: "scope") { game.homeView() }
                Button("湾を見渡す", systemImage: "mountain.2") { game.homeView(bay: true) }
                Toggle("環境音", systemImage: game.soundEnabled ? "speaker.wave.2" : "speaker.slash",
                       isOn: $game.soundEnabled)
                Button("操作を隠す", systemImage: "eye.slash") { game.controlsHidden = true }
                Button("遊び方", systemImage: "questionmark.circle") { game.show(.help) }
            }
            Section {
                Button("食料と水", systemImage: "drop") { game.show(.water) }
                if !game.reviewing {
                    Button("地形を彫る", systemImage: "paintbrush.pointed") { game.beginSculpt(.dig) }
                        .disabled(!game.canSculpt)
                    Menu("災害", systemImage: "exclamationmark.triangle") {
                        Button(DisasterKind.explosion.actionTitle, systemImage: DisasterKind.explosion.symbol) {
                            game.prepareDisaster(.explosion)
                        }
                        Section("隕石の大きさ") {
                            ForEach(DisasterKind.allCases.filter(\.isMeteor), id: \.self) { kind in
                                Button(kind.actionTitle, systemImage: kind.symbol) { game.prepareDisaster(kind) }
                            }
                        }
                        Button(world.setting.coastline ? DisasterKind.tsunami.actionTitle : "津波（海のある村で使えます）",
                               systemImage: DisasterKind.tsunami.symbol) { game.prepareDisaster(.tsunami) }
                            .disabled(!world.setting.coastline)
                    }
                    .disabled(!game.canStageDisaster)
                    Button("今すぐ保存", systemImage: "square.and.arrow.down") { game.save() }
                        .disabled(!game.ready)
                    if game.folderConnected {
                        Button("保存して引き継ぐ", systemImage: "arrow.up.circle") { Task { await game.handOff() } }
                            .disabled(!game.ready)
                    }
                }
                Button("保存して場所選びに戻る", systemImage: "arrow.backward.circle") { game.leave() }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title3.weight(.semibold)).frame(width: 46, height: 46)
                .contentShape(.circle)
        }
        .tint(.primary)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("村のメニュー")
    }

    private func sculptControls(_ mode: SculptMode) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(SculptMode.allCases, id: \.self) { m in
                    Button {
                        game.sculptMode = m
                    } label: {
                        Label(m.title, systemImage: m.symbol)
                            .font(.subheadline.weight(m == mode ? .semibold : .regular))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(m == mode ? .accentColor : .secondary)
                }
                Spacer(minLength: 4)
                Button("完了", systemImage: "xmark", action: game.endSculpt)
                    .labelStyle(.iconOnly).buttonStyle(.plain)
                    .frame(width: 40, height: 40).contentShape(.rect)
            }
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Text(String(format: "径 %.1fm", game.sculptRadius))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Slider(value: $game.sculptRadius, in: SculptOp.minRadius...SculptOp.maxRadius)
                }
                HStack(spacing: 6) {
                    Text(String(format: "強 %d%%", Int((game.sculptStrength * 100).rounded())))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Slider(value: $game.sculptStrength, in: SculptOp.minStrength...SculptOp.maxStrength)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassEffect(in: .rect(cornerRadius: 22))
    }

    private func disasterControls(_ kind: DisasterKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(kind.title, systemImage: kind.symbol).font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("やめる", systemImage: "xmark", action: game.cancelDisaster)
                    .labelStyle(.iconOnly).buttonStyle(.plain)
                    .frame(width: 44, height: 44).contentShape(.rect)
            }
            Text(disasterInstruction(kind))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("中央を選ぶ", systemImage: "scope", action: game.aimDisasterAtCenter)
                    .buttonStyle(.glass).controlSize(.large)
                    .accessibilityHint("画面の中央を発生場所に選びます")
                Spacer(minLength: 0)
                Button("発生させる", role: .destructive, action: game.confirmDisaster)
                    .buttonStyle(.glassProminent).controlSize(.large).tint(.red)
                    .disabled(game.disasterTarget == nil || !game.canStageDisaster)
                    .accessibilityLabel(kind.title + "を発生させる")
            }
            .labelStyle(.titleOnly)
        }
        .padding(.horizontal, 16).padding(.bottom, 12)
        .frame(maxWidth: 390)
        .glassEffect(in: .rect(cornerRadius: 24))
    }

    private func disasterInstruction(_ kind: DisasterKind) -> String {
        if game.disasterTarget == nil {
            return kind == .tsunami ? "沖から来る波を向ける場所をタップ" : "発生させる場所をタップ"
        }
        if kind.leavesCrater {
            return "広い範囲に被害が及び、地面にクレーターが残ります。時間を等速で進めます。"
        }
        return "村が被害を受ける場合があります。時間を等速で進めます。"
    }

    @ViewBuilder private func transport(_ session: VillageSession) -> some View {
        if game.reviewing {
            HStack(spacing: 10) {
                if game.reviewProgress == nil {
                    Button("観察", systemImage: "binoculars") { game.show(.observe) }
                        .buttonStyle(.glass).controlSize(.large)
                }
                Button("現在へ", systemImage: "clock.arrow.circlepath", action: game.present)
                    .buttonStyle(.glassProminent).controlSize(.large)
            }
        } else {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 10) {
                    HStack(spacing: 0) {
                        Button(action: game.togglePause) {
                            Image(systemName: session.paused ? "play.fill" : "pause.fill")
                                .frame(width: 44, height: 51).contentShape(.rect)
                        }.accessibilityLabel(session.paused ? "再生" : "一時停止")
                        Divider().frame(height: 20)
                        Button { game.show(.clock) } label: {
                            HStack(spacing: 3) {
                                Text(Season.speedLabel(session.rate, short: true))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .minimumScaleFactor(0.7).lineLimit(1)
                                Image(systemName: "chevron.up").font(.caption2)
                            }
                            .padding(.horizontal, 10).frame(minWidth: 47, minHeight: 51)
                            .contentShape(.rect)
                        }
                        .accessibilityLabel("時間の速さ")
                        .accessibilityValue(Season.speedLabel(session.rate))
                    }
                    .padding(.horizontal, 5).buttonStyle(.plain)
                    .glassEffect(.regular, in: .capsule)
                    HStack(spacing: 0) {
                        Menu {
                            ForEach(VillageSession.Gift.allCases, id: \.self) { gift in
                                Button(gift.title + "を置く", systemImage: gift.symbol) { game.prepare(gift) }
                            }
                            Button("食料と水", systemImage: "chart.xyaxis.line") { game.show(.water) }
                        } label: { glyph("世話", "hand.raised.fill") }
                            .tint(.primary)
                        Button { game.show(.observe) } label: { glyph("観察", "binoculars") }
                        Button { game.show(.journal) } label: { glyph("記録", "book") }
                    }
                    .buttonStyle(.plain).padding(.horizontal, 6)
                    .glassEffect(.regular, in: .capsule)
                }.frame(maxWidth: 385)
            }
        }
    }

    private func glyph(_ name: String, _ icon: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium))
            if !type.isAccessibilitySize {
                Text(name).font(.caption2.weight(.medium)).lineLimit(1)
            }
        }
        .frame(minWidth: 44, maxWidth: 68, minHeight: 51)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel(name)
    }

    @ViewBuilder private func sceneControls(_ mode: VillageSight, _ route: SightCamera) -> some View {
        let views = mode.views(in: world)
        Menu {
            ForEach(views.indices, id: \.self) { index in
                Button {
                    game.selectSight(index)
                } label: {
                    if route.index == index { Label(views[index], systemImage: "checkmark") }
                    else { Text(views[index]) }
                }
            }
        } label: {
            HStack(spacing: 7) {
                if !type.isAccessibilitySize { Image(systemName: mode.icon) }
                VStack(alignment: .leading) {
                    Text(mode.title).font(.subheadline.bold())
                    if views.indices.contains(route.index) {
                        Text(mode == .orbit ? (route.voyage?.stage ?? views[route.index]) : views[route.index])
                            .font(.caption)
                    }
                }
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }.frame(minHeight: 44)
        }.accessibilityHint("視点を切り替えます")
        if mode == .orbit {
            Button {
                game.toggleJourney()
            } label: {
                Image(systemName: route.travelling ? "pause.circle" : "play.circle")
                    .font(.title2).frame(width: 44, height: 44).contentShape(.rect)
            }.accessibilityLabel(route.travelling ? "宇宙旅行を止める" : "宇宙旅行を再生")
            Button {
                game.nextStage()
            } label: {
                Image(systemName: "forward.end").frame(width: 44, height: 44).contentShape(.rect)
            }.accessibilityLabel(SpaceVoyage.next(route.seconds).1 + "に進む")
        }
    }

    private func inspection(_ subject: TouchLens.Subject) -> some View {
        HStack(spacing: 10) {
            switch subject {
            case .sight(let mode):
                if let route = game.lens.sightCamera {
                    sceneControls(mode, route)
                }
            case .resident(let id):
                if let resident = world.lifeMember(id) {
                    Button {
                        game.lifeID = id
                        game.show(.life)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "person.fill")
                            VStack(alignment: .leading) {
                                Text(resident.name).font(.headline)
                                Text("\(resident.age(world.familyTime))歳　" + (resident.life?.mood.label ?? "暮らし"))
                                    .font(.caption)
                            }
                            Image(systemName: "chevron.right").font(.caption2)
                        }
                    }
                    .accessibilityHint("この人の人生を表示")
                }
            case .animal(let id):
                if let animal = world.ecology.animals.first(where: { $0.id == id }) {
                    VStack(alignment: .leading) {
                        Text(animal.species.name).font(.headline)
                        Text(animal.state).font(.caption)
                    }
                }
            case .home(let visit):
                if let shell = RoomShell(world, visit) {
                    Text(shell.style?.label ?? (shell.kind == .tower ? "高層住宅" : "集合住宅")).font(.subheadline.bold())
                    if shell.levels > 1 {
                        Menu {
                            ForEach(0..<shell.levels, id: \.self) { level in
                                Button("\(level + 1)階") {
                                    game.focus(.home(HouseVisit(lot: visit.lot, floor: level)))
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text("\(visit.floor + 1)階")
                                Image(systemName: "chevron.up.chevron.down").font(.caption2)
                            }.frame(minWidth: 44, minHeight: 44)
                        }.tint(.primary)
                    }
                }
            }
            Button(action: game.disengage) {
                Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(.circle)
            }.accessibilityLabel("観察を終える")
        }
        .buttonStyle(.plain).lineLimit(1).minimumScaleFactor(0.78)
        .padding(.leading, 20).padding(.trailing, 4).padding(.vertical, 4)
        .glassEffect(in: .capsule)
    }
}
