import Foundation

// Auditable daily water budget record for v10 worlds (dynamics >= 10).
// Every mutation to village water and physical pond storage is recorded as it
// happens so opening balance + accounted net matches closing balance to float precision.
struct WaterDayRecord: Codable, Equatable {
    var day: Int
    var calendarMonth: Int
    var partial: Bool = false

    var startWater: Float
    var endWater: Float

    // Village water inflows (water stock units, 0...180)
    var riverSpringIn: Float = 0
    var streamFetchIn: Float = 0
    var rainCatchIn: Float = 0
    var pondReleaseIn: Float = 0
    var giftIn: Float = 0
    var settlementIn: Float = 0
    var unbackedIn: Float = 0

    // Village water outflows (water stock units)
    var domesticOut: Float = 0
    var autoIrrigationOut: Float = 0
    var manualIrrigationOut: Float = 0
    var storageEvapOut: Float = 0
    var settlementOut: Float = 0
    var hazardOut: Float = 0

    // Clamping / unmet adjustments so day-over-day delta closes exactly
    var overflowClamped: Float = 0
    var shortfallUnmet: Float = 0

    // Physical pond & canal flows (basin-depth units; multiply by Waterworks.villagePerBasin for village eq.)
    var pondStart: Float = 0
    var pondEnd: Float = 0
    var pondCapacity: Float = 0
    var pondRainIn: Float = 0
    var pondSlopeIn: Float = 0
    var pondEvapOut: Float = 0
    var pondSeepOut: Float = 0
    var pondSpillOut: Float = 0
    var pondReleasePhys: Float = 0
    var canalLossPhys: Float = 0

    init(day: Int, calendarMonth: Int, partial: Bool = false, water: Float, pond: Float = 0, pondCapacity: Float = 0) {
        self.day = day
        self.calendarMonth = calendarMonth
        self.partial = partial
        self.startWater = water
        self.endWater = water
        self.pondStart = pond
        self.pondEnd = pond
        self.pondCapacity = pondCapacity
    }

    var totalIn: Float {
        riverSpringIn + streamFetchIn + rainCatchIn + pondReleaseIn + giftIn + settlementIn + unbackedIn
    }
    var totalOut: Float {
        domesticOut + autoIrrigationOut + manualIrrigationOut + storageEvapOut + settlementOut + hazardOut
    }
    var actualDelta: Float { endWater - startWater }
    var accountedNet: Float { totalIn - totalOut - overflowClamped + shortfallUnmet }
    var residual: Float { actualDelta - accountedNet }

    var pondTotalIn: Float { pondRainIn + pondSlopeIn }
    var pondTotalOut: Float { pondEvapOut + pondSeepOut + pondSpillOut + pondReleasePhys }
    var pondDelta: Float { pondEnd - pondStart }
    var pondAccountedNet: Float { pondTotalIn - pondTotalOut }
    var pondResidual: Float { pondDelta - pondAccountedNet }
    // Net water diverted from downstream stream/river (inflow captured minus spillway overflow returned).
    var downstreamNetDiversionPhys: Float { pondRainIn + pondSlopeIn - pondSpillOut }
}

enum WaterFlowKind {
    case gift
    case settlement
    case domestic
    case manualIrrigation
    case hazard
}

struct WaterLedger: Codable, Equatable {
    static let maxHistoryDays = 7

    var startedDay: Int
    var startedClock: String
    var current: WaterDayRecord
    var days: [WaterDayRecord]

    init(day: Int, calendarMonth: Int, clock: String, water: Float, pond: Float, pondCapacity: Float, partial: Bool) {
        self.startedDay = day
        self.startedClock = clock
        self.current = WaterDayRecord(
            day: day,
            calendarMonth: calendarMonth,
            partial: partial,
            water: water,
            pond: pond,
            pondCapacity: pondCapacity
        )
        self.days = []
    }

    // Close the previous day and open the new day on calendar rollover.
    // Guarantees previous.endWater == next.startWater and previous.pondEnd == next.pondStart.
    mutating func rolloverIfNeeded(day: Int, calendarMonth: Int, water: Float, pond: Float, pondCapacity: Float) {
        guard day != current.day else {
            current.calendarMonth = calendarMonth
            current.pondCapacity = pondCapacity
            return
        }
        current.endWater = water
        current.pondEnd = pond
        days.append(current)
        if days.count > Self.maxHistoryDays {
            days.removeFirst(days.count - Self.maxHistoryDays)
        }
        current = WaterDayRecord(
            day: day,
            calendarMonth: calendarMonth,
            partial: false,
            water: water,
            pond: pond,
            pondCapacity: pondCapacity
        )
    }

    // Most recent days (up to 7, newest first), including today's live accumulating day.
    func recentDays(limit: Int = 7) -> [WaterDayRecord] {
        var all = days
        all.append(current)
        return Array(all.suffix(limit).reversed())
    }

    // Record physical pond catchment pulse flows (rain, slope runoff, evaporation, seepage, spillway).
    mutating func recordPondCatchment(
        rainIn: Float,
        slopeIn: Float,
        evapOut: Float,
        seepOut: Float,
        spillOut: Float,
        pondAfter: Float,
        pondCapacity: Float
    ) {
        current.pondRainIn += max(0, rainIn)
        current.pondSlopeIn += max(0, slopeIn)
        current.pondEvapOut += max(0, evapOut)
        current.pondSeepOut += max(0, seepOut)
        current.pondSpillOut += max(0, spillOut)
        current.pondEnd = pondAfter
        current.pondCapacity = pondCapacity
    }

    mutating func recordPondRelease(grossPhys: Float, canalLossPhys: Float, pondAfter: Float, pondCapacity: Float) {
        current.pondReleasePhys += max(0, grossPhys)
        current.canalLossPhys += max(0, canalLossPhys)
        current.pondEnd = pondAfter
        current.pondCapacity = pondCapacity
    }

    // Apply a full pulse budget to village water and record exact inflows, outflows, overflow, and shortfall.
    mutating func applyPulseBudget(
        _ water: inout Float,
        maxCap: Float = 180,
        riverSpringIn: Float,
        streamFetchIn: Float,
        rainCatchIn: Float,
        pondReleaseIn: Float,
        unbackedIn: Float = 0,
        domesticOut: Float,
        autoIrrigationOut: Float,
        storageEvapOut: Float
    ) {
        current.riverSpringIn += max(0, riverSpringIn)
        current.streamFetchIn += max(0, streamFetchIn)
        current.rainCatchIn += max(0, rainCatchIn)
        current.pondReleaseIn += max(0, pondReleaseIn)
        current.unbackedIn += max(0, unbackedIn)
        current.domesticOut += max(0, domesticOut)
        current.autoIrrigationOut += max(0, autoIrrigationOut)
        current.storageEvapOut += max(0, storageEvapOut)

        let net = (riverSpringIn + streamFetchIn + rainCatchIn + pondReleaseIn + unbackedIn)
            - (domesticOut + autoIrrigationOut + storageEvapOut)
        let raw = water + net
        if raw > maxCap {
            current.overflowClamped += raw - maxCap
            water = maxCap
        } else if raw < 0 {
            current.shortfallUnmet += -raw
            water = 0
        } else {
            water = raw
        }
        current.endWater = water
    }

    // Apply a discrete inflow (e.g., player gift, camp arrival, cancelled consultation refund).
    mutating func applyInflow(_ water: inout Float, amount: Float, kind: WaterFlowKind, clampCap: Float? = nil) {
        let a = max(0, amount)
        guard a > 0 else { return }
        switch kind {
        case .gift: current.giftIn += a
        case .settlement, .domestic, .manualIrrigation, .hazard: current.settlementIn += a
        }
        let raw = water + a
        if let cap = clampCap, raw > cap {
            current.overflowClamped += raw - cap
            water = cap
        } else {
            water = raw
        }
        current.endWater = water
    }

    // Apply a discrete outflow (e.g., manual watering, birth/construction, hazard, consultation).
    mutating func applyOutflow(_ water: inout Float, amount: Float, kind: WaterFlowKind, floor: Float = 0) {
        let a = max(0, amount)
        guard a > 0 else { return }
        let raw = water - a
        let actual: Float
        if raw < floor {
            actual = max(0, water - floor)
            let unmet = a - actual
            water = min(water, floor)
            if floor <= 0 {
                // True stock exhaustion: record full demand and unmet shortfall.
                addOutflow(a, kind: kind)
                current.shortfallUnmet += unmet
            } else {
                // Voluntary reserve floor (e.g., irrigation floor 8.0): record only what was actually drawn.
                addOutflow(actual, kind: kind)
            }
        } else {
            actual = a
            water = raw
            addOutflow(actual, kind: kind)
        }
        current.endWater = water
    }

    private mutating func addOutflow(_ amount: Float, kind: WaterFlowKind) {
        guard amount > 0 else { return }
        switch kind {
        case .domestic: current.domesticOut += amount
        case .manualIrrigation: current.manualIrrigationOut += amount
        case .hazard: current.hazardOut += amount
        case .settlement, .gift: current.settlementOut += amount
        }
    }
}

/// Presentation only. Preserve the complete report for exports and audits,
/// and give the inspector structured day boundaries without parsing the text.
struct WaterBudgetReport {
    struct Amount {
        let label: String
        let value: String
        init(_ label: String, _ value: String) {
            self.label=label
            self.value=value
        }
        var text: String { label + " " + value }
    }
    struct Entry {
        let record: WaterDayRecord
        let incoming, outgoing: [Amount]
        let balance: String
        let notes: [String]
        let detail: String
    }
    let headline: String
    let summary: String
    let entries: [Entry]
    var hasMeasurements: Bool { !entries.isEmpty }
    var detail: String {
        ([summary] + entries.map(\.detail)).joined(separator: "\n")
    }
}

extension World {
    // Pure Japanese 7-day water budget summary used by both the main-game panel
    // and headless verification tests. Never invents data for pre-v10 or classic worlds.
    func waterBudgetReport(replay: Bool = false) -> WaterBudgetReport {
        guard let ledger = waterLedger, hasWaterworks else {
            let reason: String
            if season == nil {
                reason = "クラシック形式の世界には7日間の水収支実測記録がありません。\n現在の備蓄は \(String(format: "%.1f", water)) / 180 です。"
            } else if replay {
                reason = "この過去時点（\(day)日目 \(clockLabel)）は水収支記録の導入前です。\nこの時点には実測内訳がありません（当時の備蓄 \(String(format: "%.1f", water)) / 180）。"
            } else {
                reason = "旧形式の世界です。時間を1刻み進めると水収支の実測記録とため池・水路が有効になります（現在の備蓄 \(String(format: "%.1f", water)) / 180）。"
            }
            return WaterBudgetReport(headline:"水収支　実測記録なし",summary:reason,entries:[])
        }

        let spec = waterworksSpec
        let pondEq = pondVolumeVillageEq
        let pondCapEq = pondCapacityVillageEq
        let fillPct = Int((pondFillRatio * 100).rounded())
        let pondLine: String
        if spec.active {
            let spilling = (atmosphere?.pondSpill ?? 0) > 1e-6
            let releasing = (atmosphere?.pondRelease ?? 0) > 1e-6
            let flowState: String
            if spilling && releasing { flowState = "余水吐から越流中・水路へ放流中" }
            else if spilling { flowState = "満水・余水吐から越流中" }
            else if releasing { flowState = "水路へ放流中" }
            else if reservoir.pondStored <= 1e-6 { flowState = "枯渇（実流入待ち）" }
            else if pondFillRatio >= 0.95 { flowState = "満水付近・貯水待機中" }
            else if pondFillRatio < 0.20 { flowState = "残量少・貯水待機中" }
            else { flowState = "貯水待機中" }
            pondLine = "ため池：\(spec.stage.label)\n貯水 \(String(format: "%.1f", pondEq)) / \(String(format: "%.1f", pondCapEq))（\(fillPct)%・\(flowState)）"
        } else {
            pondLine = "ため池：\(spec.stage.label)（農村の時代から整備）"
        }

        let head = String(format: "村の備蓄 %.1f / 180（%d日目 %@）", water, day, clockLabel)
        var lines: [String] = []
        lines.append(pondLine)
        if ledger.startedDay > 1 || ledger.current.partial || ledger.days.contains(where: { $0.partial }) {
            lines.append("記録開始：\(ledger.startedDay)日目 \(ledger.startedClock)（初日は開始時点からの途中集計）")
        }
        if isWilderness {
            lines.append("まだ住民が訪れていないため、生活・農業の消費はありません。")
        }

        let recent = ledger.recentDays(limit: 7)
        lines.append("")
        lines.append("直近\(recent.count)日間の日別内訳（村の備蓄・前日差）")

        func clean(_ v: Float, _ tol: Float) -> Float {
            abs(v) < tol ? 0 : v
        }
        func fmtSigned(_ v: Float) -> String {
            let c = clean(v, 0.005)
            return c == 0 ? "0.00" : String(format: "%+.2f", c)
        }
        func fmtResidual(_ v: Float) -> String {
            String(format: "%.3f", clean(v, 0.0005))
        }
        func fmtMag2(_ v: Float) -> String {
            String(format: "%.2f", clean(max(0, v), 0.005))
        }
        func fmtPondIn(_ v: Float) -> String {
            let c = clean(max(0, v), 0.05)
            return c == 0 ? "0.0" : String(format: "+%.1f", c)
        }
        func fmtPondOut(_ v: Float) -> String {
            let c = clean(max(0, v), 0.05)
            return c == 0 ? "0.0" : String(format: "-%.1f", c)
        }

        let summary = lines.joined(separator: "\n")
        var entries = [WaterBudgetReport.Entry]()
        for r in recent {
            lines.removeAll(keepingCapacity: true)
            let tag = r.day == day ? "進行中" : (r.partial ? "途中" : "完了")
            lines.append(String(
                format: "■ %d日目（%d月・%@） %.1f → %.1f（差 %@ / 残差 %@）",
                r.day, r.calendarMonth, tag,
                clean(r.startWater, 0.05), clean(r.endWater, 0.05),
                fmtSigned(r.actualDelta), fmtResidual(r.residual)
            ))
            var inParts = [
                WaterBudgetReport.Amount("川・湧水", fmtMag2(r.riverSpringIn)),
                WaterBudgetReport.Amount("水汲み", fmtMag2(r.streamFetchIn)),
                WaterBudgetReport.Amount("雨水", fmtMag2(r.rainCatchIn))
            ]
            if r.pondReleaseIn > 0.0005 || r.pondCapacity > 0 {
                inParts.append(WaterBudgetReport.Amount("ため池放流", fmtMag2(r.pondReleaseIn)))
            }
            if r.giftIn > 0.0005 { inParts.append(WaterBudgetReport.Amount("贈り物", fmtMag2(r.giftIn))) }
            if r.settlementIn > 0.0005 { inParts.append(WaterBudgetReport.Amount("開拓・返却", fmtMag2(r.settlementIn))) }
            let inTot = clean(max(0, r.totalIn), 0.005)
            let inLead = inTot == 0 ? "0.00" : String(format: "+%.2f", inTot)
            lines.append("  入 \(inLead)｜\(inParts.map(\.text).joined(separator: " / "))")

            var outParts = [
                WaterBudgetReport.Amount("生活", fmtMag2(r.domesticOut)),
                WaterBudgetReport.Amount("自動灌漑", fmtMag2(r.autoIrrigationOut)),
                WaterBudgetReport.Amount("手作業", fmtMag2(r.manualIrrigationOut)),
                WaterBudgetReport.Amount("蒸発", fmtMag2(r.storageEvapOut))
            ]
            if r.settlementOut > 0.0005 { outParts.append(WaterBudgetReport.Amount("転入・普請", fmtMag2(r.settlementOut))) }
            if r.hazardOut > 0.0005 { outParts.append(WaterBudgetReport.Amount("災害・解体", fmtMag2(r.hazardOut))) }
            let outTot = clean(max(0, r.totalOut), 0.005)
            let outLead = outTot == 0 ? "0.00" : String(format: "-%.2f", outTot)
            lines.append("  出 \(outLead)｜\(outParts.map(\.text).joined(separator: " / "))")

            let notesOffset = lines.count
            if r.overflowClamped > 0.0005 || r.shortfallUnmet > 0.0005 {
                let ov = clean(max(0, r.overflowClamped), 0.005)
                let sh = clean(max(0, r.shortfallUnmet), 0.005)
                let ovStr = ov == 0 ? "0.00" : String(format: "-%.2f", ov)
                let shStr = sh == 0 ? "0.00" : String(format: "+%.2f", sh)
                lines.append("  上限超過 \(ovStr) / 不足未達 \(shStr)")
            }
            if r.pondCapacity > 0 || r.pondTotalIn > 0 || r.pondTotalOut > 0 {
                let k = Float(Waterworks.villagePerBasin)
                lines.append(String(
                    format: "  池 %.1f→%.1f（雨%@ 斜面%@｜蒸発%@ 浸透%@ 放流%@ 越流%@）",
                    clean(r.pondStart * k, 0.05), clean(r.pondEnd * k, 0.05),
                    fmtPondIn(r.pondRainIn * k), fmtPondIn(r.pondSlopeIn * k),
                    fmtPondOut(r.pondEvapOut * k), fmtPondOut(r.pondSeepOut * k),
                    fmtPondOut(r.pondReleasePhys * k), fmtPondOut(r.pondSpillOut * k)
                ))
            }
            let balance = String(format: "%d月・%@　備蓄 %.1f → %.1f　残差 %@",
                                 r.calendarMonth, tag, clean(r.startWater, 0.05), clean(r.endWater, 0.05),
                                 fmtResidual(r.residual))
            entries.append(.init(record:r, incoming:inParts, outgoing:outParts, balance:balance,
                                 notes:lines.dropFirst(notesOffset).map { $0.trimmingCharacters(in:.whitespaces) },
                                 detail:lines.joined(separator:"\n")))
        }
        return WaterBudgetReport(headline:head,summary:summary,entries:entries)
    }
}
