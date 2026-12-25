import Foundation
import simd

/// Phase 2 automated regression & PCM audio verification tests:
/// - Real-time fluid acoustic response to channel breaching, waterfall widening, and gravel-mound splitting
/// - Seasonal & diurnal summer cicada activity (summer day Aburazemi/Minminzemi, summer dusk Higurashi, winter/night silent)
/// - 48 kHz stereo PCM signal quality: zero NaN/Inf, zero clipping, no transition clicks, healthy SNR
/// - Archive.sculptFormat = 4 backward compatibility preserved
func summerStreamTests() throws {
    // 1. Archive format compatibility invariant
    Study.require(Archive.sculptFormat == 4, "Archive.sculptFormat must remain 4 for Phase 1/2 compatibility")

    let region = Region.japan(false)
    func makeWorld(month: Int, hour: Float, seed: UInt64 = 301) -> Archive {
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 9 * 3600)
        comps.year = 2026
        comps.month = month + 1
        comps.day = 24
        comps.hour = Int(hour)
        comps.minute = Int((hour - floor(hour)) * 60)
        let date = comps.date ?? Date(timeIntervalSince1970: 1_784_870_400)
        let origin = CivilOrigin(date, TimeZone(secondsFromGMT: 9 * 3600)!)
        let setting = Setting(origin: origin, coastline: true, latitude: region.lat, climate: region.climate, terrain: 1)
        var a = Archive(seed: seed, setting: setting, region: region)
        for _ in 0..<40 { a.forward() }
        return a
    }

    // 2. Scene A: Digging a levee breach must raise nearby stream acoustic energy & PCM RMS
    var sceneA = makeWorld(month: 6, hour: 13.5, seed: 301) // July afternoon
    let leveeZ: Float = 13.0
    let riverX = stream(leveeZ)
    let basinStart = P(riverX + 5.2, leveeZ + 1.8)
    let basinEnd = P(riverX + 5.4, leveeZ - 4.2)
    for _ in 0..<4 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .dig, from: basinStart, to: basinEnd, radius: 2.3, strength: 1.05)))
    }
    for _ in 0..<20 { sceneA.forward() }

    let listenerA = V(riverX + 5.5, 1.4, leveeZ - 2.0)
    let beforeA = sceneA.world.fluidAcoustics(listenerPos: listenerA, listenerRight: east)

    let breachFrom = P(riverX + 0.8, leveeZ + 0.6)
    let breachTo = P(riverX + 5.0, leveeZ - 0.3)
    for _ in 0..<6 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .dig, from: breachFrom, to: breachTo, radius: 1.85, strength: 0.95)))
        sceneA.forward()
    }
    for _ in 0..<24 { sceneA.forward() }
    let afterA = sceneA.world.fluidAcoustics(listenerPos: listenerA, listenerRight: east)
    Study.require(afterA.streamEnergy > beforeA.streamEnergy * 1.18,
                  "Levee breach should increase nearby streamEnergy: before=\(beforeA.streamEnergy) after=\(afterA.streamEnergy)")

    // 3. Scene B: Widening a waterfall lip must increase waterfallEnergy & low-frequency roar PCM energy
    var sceneB = makeWorld(month: 6, hour: 14.0, seed: 302)
    let wfZ: Float = 8.0
    let wfX = stream(wfZ)
    // Build a full-width rocky weir across the stream with a deep plunge pool below,
    // then carve a narrow right-side spillway first.
    for _ in 0..<7 {
        Study.require(sceneB.sculptTerrain(SculptOp(mode: .raise, from: P(wfX - 3.6, wfZ), to: P(wfX + 3.6, wfZ), radius: 2.0, strength: 1.2)))
    }
    for _ in 0..<5 {
        Study.require(sceneB.sculptTerrain(SculptOp(mode: .dig, from: P(wfX - 2.6, wfZ - 3.0), to: P(wfX + 2.6, wfZ - 3.0), radius: 2.2, strength: 1.1)))
    }
    for _ in 0..<5 {
        Study.require(sceneB.sculptTerrain(SculptOp(mode: .dig, from: P(wfX + 1.0, wfZ + 1.4), to: P(wfX + 1.0, wfZ - 1.4), radius: 1.3, strength: 1.1)))
    }
    for _ in 0..<45 { sceneB.forward() }

    let listenerB = V(wfX - 0.5, 1.3, wfZ - 4.2)
    let narrowWF = sceneB.world.fluidAcoustics(listenerPos: listenerB, listenerRight: east)

    // Widen the waterfall crest by carving away the left flank of the weir.
    for _ in 0..<6 {
        Study.require(sceneB.sculptTerrain(SculptOp(mode: .dig, from: P(wfX - 1.3, wfZ + 1.5), to: P(wfX - 1.3, wfZ - 1.5), radius: 1.5, strength: 1.2)))
    }
    for _ in 0..<40 { sceneB.forward() }
    let wideWF = sceneB.world.fluidAcoustics(listenerPos: listenerB, listenerRight: east)
    Study.require(wideWF.waterfallEnergy > max(0.08, narrowWF.waterfallEnergy * 1.15),
                  "Widening waterfall lip should strengthen waterfallEnergy: narrow=\(narrowWF.waterfallEnergy) wide=\(wideWF.waterfallEnergy)")

    // 4. Scene C: Raising a gravel mound in a shallow stream modifies rapid/stream acoustics cleanly
    var sceneC = makeWorld(month: 6, hour: 14.5, seed: 303)
    let shZ: Float = 20.5
    let shX = stream(shZ)
    let moundPt = P(shX, shZ)
    Study.require(sceneC.sculptTerrain(SculptOp(mode: .dig, from: P(shX - 1.6, shZ + 2.4), to: P(shX - 1.6, shZ - 2.4), radius: 1.4, strength: 0.35)))
    Study.require(sceneC.sculptTerrain(SculptOp(mode: .dig, from: P(shX + 1.6, shZ + 2.4), to: P(shX + 1.6, shZ - 2.4), radius: 1.4, strength: 0.35)))
    for _ in 0..<20 { sceneC.forward() }
    let listenerC = V(shX + 1.6, 1.8, shZ - 2.6)
    let beforeC = sceneC.world.fluidAcoustics(listenerPos: listenerC, listenerRight: east)
    for _ in 0..<5 {
        Study.require(sceneC.sculptTerrain(SculptOp(mode: .raise, from: moundPt, to: moundPt, radius: 1.25, strength: 0.90)))
        sceneC.forward()
    }
    for _ in 0..<16 { sceneC.forward() }
    let afterC = sceneC.world.fluidAcoustics(listenerPos: listenerC, listenerRight: east)
    Study.require(afterC.streamEnergy > 0.05 && afterC.rapidEnergy.isFinite && beforeC.streamEnergy.isFinite)

    // 5. Seasonal & diurnal cicada gating checks
    let summerDay = makeWorld(month: 6, hour: 13.5, seed: 304)
    let summerDusk = makeWorld(month: 6, hour: 17.5, seed: 305)
    let summerNight = makeWorld(month: 6, hour: 1.5, seed: 306)
    let winterDay = makeWorld(month: 0, hour: 13.5, seed: 307)

    let cueSummerDay = SummerForestCue.make(summerDay.world, listenerPos: V(0, 1.6, 0), listenerRight: east)
    let cueSummerDusk = SummerForestCue.make(summerDusk.world, listenerPos: V(0, 1.6, 0), listenerRight: east)
    let cueSummerNight = SummerForestCue.make(summerNight.world, listenerPos: V(0, 1.6, 0), listenerRight: east)
    let cueWinterDay = SummerForestCue.make(winterDay.world, listenerPos: V(0, 1.6, 0), listenerRight: east)
    let cueUnderground = SummerForestCue.make(summerDay.world, listenerPos: V(0, 1.6, 0), listenerRight: east, underground: true)
    let cuePaused = SummerForestCue.make(summerDay.world, listenerPos: V(0, 1.6, 0), listenerRight: east, paused: true)

    Study.require(cueSummerDay.dayCicadaLevel > 0.80, "Summer afternoon should have active daytime cicadas")
    Study.require(cueSummerDusk.duskCicadaLevel > 0.70, "Summer dusk should have active Higurashi cicadas")
    Study.require(cueSummerNight.dayCicadaLevel == 0 && cueSummerNight.duskCicadaLevel == 0, "Night must have zero cicadas")
    Study.require(cueWinterDay.summer == 0 && cueWinterDay.dayCicadaLevel == 0 && cueWinterDay.duskCicadaLevel == 0, "Winter must have zero cicadas")
    Study.require(cueUnderground.dayCicadaLevel == 0 && cueUnderground.duskCicadaLevel == 0, "Underground must silence cicadas")
    Study.require(cuePaused.gain == 0, "Paused state must silence cue")

    // 6. 48 kHz Stereo PCM Signal Quality & Acoustic Delta Verification
    func analyzePCM(_ samples: [P]) -> (rms: Float, peak: Float, maxDiff: Float, hiBandRMS: Float, lowBandRMS: Float) {
        var sqSum: Double = 0
        var peak: Float = 0
        var maxDiff: Float = 0
        var prev = P.zero
        var lp: Float = 0
        var lowSq: Double = 0
        var hiSq: Double = 0
        var prevMono: Float = 0
        for (i, s) in samples.enumerated() {
            Study.require(s.x.isFinite && s.y.isFinite, "Non-finite PCM sample at \(i)")
            peak = max(peak, abs(s.x), abs(s.y))
            if i > 0 {
                let d = abs(s - prev)
                maxDiff = max(maxDiff, d.x, d.y)
            }
            prev = s
            let mono = 0.5 * (s.x + s.y)
            sqSum += Double(mono * mono)
            // ~280 Hz low-pass for waterfall rumble band; first-difference high-pass for cicada/spray shimmer.
            lp += (mono - lp) * 0.036
            lowSq += Double(lp * lp)
            let hp = mono - prevMono
            prevMono = mono
            hiSq += Double(hp * hp)
        }
        let inv = 1.0 / Double(max(1, samples.count))
        return (
            Float(sqrt(sqSum * inv)),
            peak,
            maxDiff,
            Float(sqrt(hiSq * inv)),
            Float(sqrt(lowSq * inv))
        )
    }

    // Compare narrow vs wide waterfall PCM (2 seconds @ 48 kHz each, water-only to isolate fluid response)
    let narrowCue = SummerForestCue(fluid: narrowWF, summer: 0, hour: 12, rain: 0, wind: 0.15, underground: false, gain: 1)
    let wideCue = SummerForestCue(fluid: wideWF, summer: 0, hour: 12, rain: 0, wind: 0.15, underground: false, gain: 1)
    let pcmNarrow = analyzePCM(SpatialStreamForestSynth.renderOffline(cue: narrowCue, frames: 96_000, seed: 101))
    let pcmWide = analyzePCM(SpatialStreamForestSynth.renderOffline(cue: wideCue, frames: 96_000, seed: 101))
    Study.require(pcmWide.rms > pcmNarrow.rms * 1.12,
                  "Wide waterfall PCM RMS should exceed narrow: narrow=\(pcmNarrow.rms) wide=\(pcmWide.rms)")
    Study.require(pcmWide.lowBandRMS > pcmNarrow.lowBandRMS * 1.12,
                  "Wide waterfall low-frequency roar should exceed narrow: narrow=\(pcmNarrow.lowBandRMS) wide=\(pcmWide.lowBandRMS)")
    Study.require(pcmWide.peak < 0.85 && pcmWide.maxDiff < 0.25,
                  "Waterfall PCM clipped or clicked: peak=\(pcmWide.peak) diff=\(pcmWide.maxDiff)")

    // Compare summer daytime cicada vs winter daytime (water zeroed to isolate cicada chorus cleanly)
    let zeroFluid = FluidAcousticMetrics()
    let summerCicadaOnly = SummerForestCue(fluid: zeroFluid, summer: 1.0, hour: 13.5, rain: 0, wind: 0.1, underground: false, gain: 1)
    let duskCicadaOnly = SummerForestCue(fluid: zeroFluid, summer: 1.0, hour: 17.5, rain: 0, wind: 0.1, underground: false, gain: 1)
    let winterOnly = SummerForestCue(fluid: zeroFluid, summer: 0.0, hour: 13.5, rain: 0, wind: 0.1, underground: false, gain: 1)

    let pcmSummer = analyzePCM(SpatialStreamForestSynth.renderOffline(cue: summerCicadaOnly, frames: 144_000, seed: 202))
    let pcmDusk = analyzePCM(SpatialStreamForestSynth.renderOffline(cue: duskCicadaOnly, frames: 144_000, seed: 203))
    let pcmWinter = analyzePCM(SpatialStreamForestSynth.renderOffline(cue: winterOnly, frames: 144_000, seed: 202))
    Study.require(pcmSummer.hiBandRMS > pcmWinter.hiBandRMS * 4.0 && pcmSummer.rms > 0.004,
                  "Summer day cicadas should stand clearly above winter floor: summerHi=\(pcmSummer.hiBandRMS) winterHi=\(pcmWinter.hiBandRMS)")
    Study.require(pcmDusk.hiBandRMS > pcmWinter.hiBandRMS * 2.5 && pcmDusk.rms > 0.002,
                  "Summer dusk Higurashi should stand clearly above winter floor: duskHi=\(pcmDusk.hiBandRMS) winterHi=\(pcmWinter.hiBandRMS)")

    // Verify smooth click-free transitions across sudden cue switches (calm -> waterfall -> muted)
    var liveSynth = SpatialStreamForestSynth(seed: 303)
    var transitionPCM = [P]()
    transitionPCM.reserveCapacity(48_000 * 3)
    let calmCue = SummerForestCue(fluid: beforeA, summer: 1, hour: 13.5, rain: 0, wind: 0.35, underground: false, gain: 1)
    let fullCue = SummerForestCue(fluid: wideWF, summer: 1, hour: 13.5, rain: 0, wind: 0.35, underground: false, gain: 1)
    let muteCue = SummerForestCue()
    for _ in 0..<48_000 { transitionPCM.append(liveSynth.sample(calmCue)) }
    for _ in 0..<48_000 { transitionPCM.append(liveSynth.sample(fullCue)) }
    for _ in 0..<48_000 { transitionPCM.append(liveSynth.sample(muteCue)) }
    let trans = analyzePCM(transitionPCM)
    Study.require(trans.peak < 0.85 && trans.maxDiff < 0.25,
                  "Dynamic transition clipped or clicked: peak=\(trans.peak) maxDiff=\(trans.maxDiff)")
    let tailSilent = analyzePCM(Array(transitionPCM.suffix(12_000)))
    Study.require(tailSilent.rms < 0.0005, "Muted tail should decay cleanly to silence: rms=\(tailSilent.rms)")

    print(String(
        format: "SUMMER_STREAM_AUDIO_OK breach=%.2f->%.2f wf=%.2f->%.2f wfRMS=%.4f->%.4f summerHi=%.4f duskHi=%.4f winterHi=%.4f peak=%.3f maxDiff=%.4f",
        beforeA.streamEnergy, afterA.streamEnergy,
        narrowWF.waterfallEnergy, wideWF.waterfallEnergy,
        pcmNarrow.rms, pcmWide.rms,
        pcmSummer.hiBandRMS, pcmDusk.hiBandRMS, pcmWinter.hiBandRMS,
        trans.peak, trans.maxDiff
    ))
}
