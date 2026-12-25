import Foundation
import simd

struct Ambience {
    var rng=RNG(), low:Float=0, wind:Float=0, phase:Float=0, seconds:Float=0, slow:Float=0, water:Float=0
    mutating func sample(_ level:F,_ coast:Float,_ synthBirds:Bool=true,_ creekScale:Float=1)->Float {
        let noise=rng.r(-1,1)
        low+=(noise-low)*0.15;water+=(low-water)*0.085;wind+=(low-wind)*0.015;slow+=(wind-slow)*0.009
        let chirp=seconds.truncatingRemainder(dividingBy:7.63)
        let syllable=chirp.truncatingRemainder(dividingBy:0.23)
        phase+=(level.z==1 ? 0.33-0.18*syllable*syllable*25:0.54)
        if phase>tau {phase-=tau}
        let birds:Float=(synthBirds && chirp<0.69) ? sin(phase)*sin(syllable*13.66)*0.011:0
        let creek=water*0.041*level.x*creekScale*(1+0.22*sin(seconds*1.7))
        let surf=(wind*0.064+water*0.019)*coast*(0.68+0.29*sin(seconds*1.28))
        let sound=surf+creek+noise*level.y*0.014+wind*0.064*min(1,level.x*3)+birds*min(1,level.x*6)+slow*level.w*5
        seconds+=1/48000; if seconds>76.3 { seconds=0 }
        return sound
    }
}

/// Snapshot of real-time fluid acoustics and summer forest environment parameters
/// driving the spatial stream, waterfall, breeze, and seasonal cicada synthesizer.
struct SummerForestCue: Equatable {
    var fluid = FluidAcousticMetrics()
    var summer: Float = 0       // 0 in winter/late autumn, 1 in peak July-August
    var hour: Float = 12
    var rain: Float = 0
    var wind: Float = 0.35
    var underground: Bool = false
    var gain: Float = 0         // master fade/mute/pause/outside gain

    /// Aburazemi & Minminzemi daytime summer cicada chorus intensity [0, 1].
    /// Strictly zero in winter (summer == 0), at night, in heavy rain, or underground.
    var dayCicadaLevel: Float {
        guard gain > 0.001, !underground, summer > 0.15, rain < 0.65 else { return 0 }
        let morningRise = smooth(7.4, 9.0, hour)
        let eveningDrop = 1 - smooth(15.6, 17.2, hour)
        let sunWindow = morningRise * eveningDrop
        let rainAtten = 1 - smooth(0.10, 0.65, rain)
        return sat(summer * sunWindow * rainAtten)
    }

    /// Higurashi (evening cicada) intensity [0, 1] at summer dawn and dusk.
    /// Strictly zero in winter, midday, deep night, heavy rain, or underground.
    var duskCicadaLevel: Float {
        guard gain > 0.001, !underground, summer > 0.15, rain < 0.65 else { return 0 }
        let dawn = smooth(4.9, 5.5, hour) * (1 - smooth(6.9, 7.8, hour)) * 0.72
        let dusk = smooth(15.8, 16.9, hour) * (1 - smooth(18.7, 19.8, hour))
        let rainAtten = 1 - smooth(0.10, 0.65, rain)
        return sat(summer * max(dawn, dusk) * rainAtten)
    }

    static func summerIntensity(month: Int, latitude: Double) -> Float {
        let local = (month + (latitude < 0 ? 6 : 0)) % 12
        switch local {
        case 6, 7: return 1.0     // July, August
        case 5: return 0.68       // June (early summer)
        case 8: return 0.72       // September (late summer / higurashi)
        default: return 0.0       // Spring, Autumn, Winter (no summer cicadas)
        }
    }

    static func make(_ world: World, listenerPos: V, listenerRight: V,
                     fade: Float = 1, paused: Bool = false, underground: Bool = false) -> SummerForestCue {
        let activeGain: Float = paused ? 0 : max(0, min(1, fade))
        guard activeGain > 0.0005 else { return SummerForestCue() }
        let metrics = world.fluidAcoustics(listenerPos: listenerPos, listenerRight: listenerRight)
        let summer = summerIntensity(month: world.month, latitude: world.setting.latitude)
        let wind = max(0.12, min(1.5, Float(world.atmosphere?.wind ?? 0.4)))
        return SummerForestCue(
            fluid: metrics,
            summer: summer,
            hour: world.hour,
            rain: world.rain ? 1 : 0,
            wind: wind,
            underground: underground,
            gain: activeGain
        )
    }
}

/// Real-time 48 kHz stereo physical-modeling synthesizer for:
/// 1. Babbling clear mountain stream (multi-band flow + Minnaert pebble bubbles)
/// 2. Cascading waterfall roar & frothy curtain spray (plunge rumble + bright mist hiss)
/// 3. Summer forest breeze & seasonal Japanese cicadas (Aburazemi, Minminzemi, Higurashi)
struct SpatialStreamForestSynth {
    static let sampleRate: Float = 48_000

    private struct BubbleVoice {
        var phase: Float = 0
        var freq: Float = 2200
        var freqRise: Float = 1.00018
        var amp: Float = 0
        var decay: Float = 0.996
        var panL: Float = 0.7
        var panR: Float = 0.7
    }

    private var rng: RNG
    private var t: Double = 0

    // Slewed control state (eliminates clicks/pops during sculpting, camera jumps, or mute).
    private var sGain: Float = 0
    private var sStream: Float = 0
    private var sStreamPan: Float = 0
    private var sRapid: Float = 0
    private var sFall: Float = 0
    private var sFallPan: Float = 0
    private var sProx: Float = 0.35
    private var sDayCicada: Float = 0
    private var sDuskCicada: Float = 0
    private var sWind: Float = 0.3
    private var sUnderground: Float = 0

    // Filter state (L & R decorrelated channels).
    private var bodyL: Float = 0, bodyR: Float = 0
    private var midL: Float = 0, midR: Float = 0, midLoL: Float = 0, midLoR: Float = 0
    private var hiL: Float = 0, hi2L: Float = 0, hiR: Float = 0, hi2R: Float = 0, hiLoL: Float = 0, hiLoR: Float = 0
    private var fallLp1L: Float = 0, fallLp2L: Float = 0, fallLp1R: Float = 0, fallLp2R: Float = 0
    private var sprayHiL: Float = 0, spraySmL: Float = 0, sprayLoL: Float = 0
    private var sprayHiR: Float = 0, spraySmR: Float = 0, sprayLoR: Float = 0
    private var windLp1L: Float = 0, windLp2L: Float = 0, windLp1R: Float = 0, windLp2R: Float = 0
    private var cicNoiseL: Float = 0, cicSmL: Float = 0, cicBandL: Float = 0
    private var cicNoiseR: Float = 0, cicSmR: Float = 0, cicBandR: Float = 0

    // Minnaert resonant pebble bubbles (4 concurrent voices).
    private var b0 = BubbleVoice()
    private var b1 = BubbleVoice()
    private var b2 = BubbleVoice()
    private var b3 = BubbleVoice()
    private var nextBubble: Int = 240

    // Cicada oscillators (continuous phase to avoid drift/clicks).
    private var aburaPhaseL: Float = 0
    private var aburaPhaseR: Float = 1.7
    private var minminPhase: Float = 0
    private var higurashiPhase: Float = 0

    init(seed: UInt64 = 0x5A70_2026) {
        self.rng = RNG(seed: seed)
    }

    @inline(__always)
    private static func equalPowerPan(_ pan: Float) -> (l: Float, r: Float) {
        let clamped = max(-1, min(1, pan))
        let angle = (clamped * 0.5 + 0.5) * (Float.pi * 0.5)
        return (cos(angle), sin(angle))
    }

    private static func stepBubble(_ v: inout BubbleVoice) -> (Float, Float) {
        guard v.amp > 0.00015 else { return (0, 0) }
        v.phase += tau * v.freq / Self.sampleRate
        if v.phase > tau { v.phase -= tau }
        v.freq = min(6200, v.freq * v.freqRise)
        let s = sin(v.phase) * v.amp
        v.amp *= v.decay
        return (s * v.panL, s * v.panR)
    }

    private mutating func spawnBubble(energy: Float, pan: Float, proximity: Float) {
        let freq = rng.r(1250, 3400) * (0.85 + 0.25 * proximity)
        let amp = (0.012 + 0.022 * min(1.5, energy)) * rng.r(0.55, 1.15) * (0.45 + 0.55 * proximity)
        let spreadPan = max(-1, min(1, pan + rng.r(-0.42, 0.42)))
        let p = Self.equalPowerPan(spreadPan)
        let voice = BubbleVoice(
            phase: 0,
            freq: freq,
            freqRise: 1.0 + rng.r(0.00010, 0.00028),
            amp: amp,
            decay: rng.r(0.9925, 0.9972),
            panL: p.l,
            panR: p.r
        )
        if b0.amp <= b1.amp && b0.amp <= b2.amp && b0.amp <= b3.amp { b0 = voice }
        else if b1.amp <= b2.amp && b1.amp <= b3.amp { b1 = voice }
        else if b2.amp <= b3.amp { b2 = voice }
        else { b3 = voice }
    }

    mutating func sample(_ cue: SummerForestCue) -> P {
        let dt = 1.0 / Self.sampleRate
        let slew: Float = 0.00055 // ~38 ms smooth exponential ramp
        let fastSlew: Float = 0.0011

        sGain += (cue.gain - sGain) * fastSlew
        sStream += (cue.fluid.streamEnergy - sStream) * slew
        sStreamPan += (cue.fluid.streamPan - sStreamPan) * slew
        sRapid += (cue.fluid.rapidEnergy - sRapid) * slew
        sFall += (cue.fluid.waterfallEnergy - sFall) * slew
        sFallPan += (cue.fluid.waterfallPan - sFallPan) * slew
        sProx += (cue.fluid.proximity - sProx) * slew
        sDayCicada += (cue.dayCicadaLevel - sDayCicada) * slew
        sDuskCicada += (cue.duskCicadaLevel - sDuskCicada) * slew
        sWind += (cue.wind - sWind) * slew
        sUnderground += ((cue.underground ? 1 : 0) - sUnderground) * slew

        t += Double(dt)
        if t > 3600.0 { t -= 3600.0 }
        let tf = Float(t)

        guard sGain > 0.0001 else { return .zero }

        let nL = rng.r(-1, 1)
        let nR = rng.r(-1, 1)

        // --- 1. Babbling Clear Stream & Rapid Stone-Chatter (せせらぎ) ---
        bodyL += (nL - bodyL) * 0.045
        bodyR += (nR - bodyR) * 0.045

        midL += (nL - midL) * 0.22
        midLoL += (midL - midLoL) * 0.06
        let midBandL = midL - midLoL

        midR += (nR - midR) * 0.22
        midLoR += (midR - midLoR) * 0.06
        let midBandR = midR - midLoR

        let hiCut = 0.24 + 0.16 * sProx
        hiL += (nL - hiL) * hiCut
        hi2L += (hiL - hi2L) * 0.34
        hiLoL += (hi2L - hiLoL) * 0.11
        let hiBandL = hi2L - hiLoL

        hiR += (nR - hiR) * hiCut
        hi2R += (hiR - hi2R) * 0.34
        hiLoR += (hi2R - hiLoR) * 0.11
        let hiBandR = hi2R - hiLoR

        // Organic stream flow undulation (gentle riffle swells).
        let swellL = 0.84 + 0.16 * sin(tf * 1.45 + 0.3 * sin(tf * 0.52))
        let swellR = 0.84 + 0.16 * sin(tf * 1.38 + 1.9 + 0.3 * cos(tf * 0.47))

        let streamPanEP = Self.equalPowerPan(sStreamPan * 0.72)
        let streamRawL = (bodyL * 0.088 + midBandL * 0.095 + hiBandL * (0.036 + 0.044 * sProx)) * sStream * swellL
        let streamRawR = (bodyR * 0.088 + midBandR * 0.095 + hiBandR * (0.036 + 0.044 * sProx)) * sStream * swellR
        let rapidChatterL = (midBandL * 0.058 + hiBandL * 0.068) * sRapid * (0.78 + 0.22 * sin(tf * 3.7))
        let rapidChatterR = (midBandR * 0.058 + hiBandR * 0.068) * sRapid * (0.78 + 0.22 * cos(tf * 3.4))

        var outL = (streamRawL + rapidChatterL) * (0.45 + 0.78 * streamPanEP.l)
        var outR = (streamRawR + rapidChatterR) * (0.45 + 0.78 * streamPanEP.r)

        // Minnaert sparkling pebble bubbles triggered proportionally to stream + rapid energy.
        let bubbleDrive = sStream * 0.65 + sRapid * 1.15
        if bubbleDrive > 0.04 && sUnderground < 0.85 {
            nextBubble -= 1
            if nextBubble <= 0 {
                spawnBubble(energy: bubbleDrive, pan: sStreamPan, proximity: sProx)
                let rate = max(3.0, min(42.0, 5.0 + 18.0 * bubbleDrive))
                let meanSamples = Self.sampleRate / rate
                nextBubble = max(90, Int(meanSamples * rng.r(0.45, 1.65)))
            }
        }
        let sb0 = Self.stepBubble(&b0), sb1 = Self.stepBubble(&b1), sb2 = Self.stepBubble(&b2), sb3 = Self.stepBubble(&b3)
        let bubAtten = 1 - 0.82 * sUnderground
        outL += (sb0.0 + sb1.0 + sb2.0 + sb3.0) * bubAtten
        outR += (sb0.1 + sb1.1 + sb2.1 + sb3.1) * bubAtten

        // --- 2. Cascading Waterfall Roar & Curtain Mist Spray (滝の轟音と飛沫) ---
        if sFall > 0.002 {
            // Deep plunge-pool rumble (2-pole ~160 Hz LP).
            fallLp1L += (nL - fallLp1L) * 0.032
            fallLp2L += (fallLp1L - fallLp2L) * 0.024
            fallLp1R += (nR - fallLp1R) * 0.032
            fallLp2R += (fallLp1R - fallLp2R) * 0.024

            // Frothy falling curtain hiss & mist spray (smooth 2-pole band-limited 1.0..5.2 kHz).
            sprayHiL += (nL - sprayHiL) * (0.28 + 0.14 * sProx)
            spraySmL += (sprayHiL - spraySmL) * 0.32
            sprayLoL += (spraySmL - sprayLoL) * 0.09
            let sprayL = spraySmL - sprayLoL

            sprayHiR += (nR - sprayHiR) * (0.28 + 0.14 * sProx)
            spraySmR += (sprayHiR - spraySmR) * 0.32
            sprayLoR += (spraySmR - sprayLoR) * 0.09
            let sprayR = spraySmR - sprayLoR

            let surgeL = 0.86 + 0.14 * sin(tf * 0.68 + 0.4 * sin(tf * 1.9))
            let surgeR = 0.86 + 0.14 * sin(tf * 0.63 + 1.4 + 0.4 * cos(tf * 1.7))
            let fallPanEP = Self.equalPowerPan(sFallPan * 0.68)
            let sprayAir = 1 - 0.78 * sUnderground

            let fallL = (fallLp2L * 0.28 + midBandL * 0.088 + sprayL * 0.072 * sprayAir) * sFall * surgeL
            let fallR = (fallLp2R * 0.28 + midBandR * 0.088 + sprayR * 0.072 * sprayAir) * sFall * surgeR
            outL += fallL * (0.48 + 0.76 * fallPanEP.l)
            outR += fallR * (0.48 + 0.76 * fallPanEP.r)
        }

        // --- 3. Summer Forest Leaf Breeze ---
        let breezeAmp = (0.18 + 0.82 * cue.summer) * (1 - 0.85 * sUnderground) * min(1.2, sWind)
        if breezeAmp > 0.02 {
            windLp1L += (nL - windLp1L) * 0.095
            windLp2L += (windLp1L - windLp2L) * 0.020
            windLp1R += (nR - windLp1R) * 0.095
            windLp2R += (windLp1R - windLp2R) * 0.020
            let gustL = 0.55 + 0.45 * sin(tf * 0.23 + 0.6 * sin(tf * 0.09))
            let gustR = 0.55 + 0.45 * sin(tf * 0.21 + 1.7 + 0.5 * cos(tf * 0.11))
            outL += (windLp1L - windLp2L) * 0.032 * breezeAmp * gustL
            outR += (windLp1R - windLp2R) * 0.032 * breezeAmp * gustR
        }

        // --- 4. Seasonal Japanese Summer Cicadas (アブラゼミ / ミンミンゼミ / ヒグラシ) ---
        if sDayCicada > 0.002 {
            // Smooth 2-pole band-limited sizzling Aburazemi canopy bed (3.5..6.5 kHz).
            cicNoiseL += (nL - cicNoiseL) * 0.38
            cicSmL += (cicNoiseL - cicSmL) * 0.40
            cicBandL += (cicSmL - cicBandL) * 0.20
            let sizzleL = cicSmL - cicBandL

            cicNoiseR += (nR - cicNoiseR) * 0.38
            cicSmR += (cicNoiseR - cicSmR) * 0.40
            cicBandR += (cicSmR - cicBandR) * 0.20
            let sizzleR = cicSmR - cicBandR

            aburaPhaseL += tau * 4280.0 * dt
            if aburaPhaseL > tau { aburaPhaseL -= tau }
            aburaPhaseR += tau * 4610.0 * dt
            if aburaPhaseR > tau { aburaPhaseR -= tau }

            let pulseL = 0.65 + 0.35 * sin(tf * 145.0)
            let pulseR = 0.65 + 0.35 * sin(tf * 158.0 + 1.1)
            let swellAburaL = 0.55 + 0.45 * smooth(-0.3, 0.85, sin(tf * 0.42 + 0.5))
            let swellAburaR = 0.55 + 0.45 * smooth(-0.3, 0.85, sin(tf * 0.37 + 2.4))

            let aburaL = (sizzleL * 0.62 + sin(aburaPhaseL) * 0.16 * sizzleL * 2.2) * pulseL * swellAburaL
            let aburaR = (sizzleR * 0.62 + sin(aburaPhaseR) * 0.16 * sizzleR * 2.2) * pulseR * swellAburaR

            // Rhythmic Minminzemi phrase ("miiin-min-min-min-miiin") repeating every 9.2 s.
            let cycle = tf.truncatingRemainder(dividingBy: 9.2)
            var minminEnv: Float = 0
            if cycle > 0.4 && cycle < 4.2 {
                let u = cycle - 0.4
                let phraseEnv = smooth(0.0, 0.35, u) * (1 - smooth(3.15, 3.80, u))
                // 5 distinct rhythmic syllables with bright ~17 Hz wing vibrato.
                let syl = max(0, sin(u * Float.pi * 2.65))
                let vib = 0.62 + 0.38 * sin(u * tau * 17.5)
                minminEnv = phraseEnv * (0.28 + 0.72 * pow(syl, 0.75)) * vib
            }
            let minFreq: Float = 4180.0 + 180.0 * sin(tf * 17.5)
            minminPhase += tau * minFreq * dt
            if minminPhase > tau { minminPhase -= tau }
            let minminSig = (sin(minminPhase) * 0.68 + sin(minminPhase * 0.5) * 0.22 + sin(minminPhase * 1.5) * 0.10) * minminEnv

            let dayGain = sDayCicada * 0.056
            outL += (aburaL * 0.72 + minminSig * 0.58) * dayGain
            outR += (aburaR * 0.72 + minminSig * 0.34) * dayGain
        }

        if sDuskCicada > 0.002 {
            // Higurashi evening chime ("kana-kana-kana-kana...") repeating every 7.6 s.
            let cyc = tf.truncatingRemainder(dividingBy: 7.6)
            var higuSig: Float = 0
            if cyc > 0.3 && cyc < 4.1 {
                let u = cyc - 0.3
                let overall = smooth(0.0, 0.25, u) * (1 - smooth(3.1, 3.8, u))
                // Gently decelerating double-note alternation ("ka-na").
                let beatPos = u * (5.6 - 0.35 * u)
                let frac = beatPos - floor(beatPos)
                let noteEnv = smooth(0.0, 0.08, frac) * exp(-frac * 3.8)
                let isSecond = frac > 0.46
                let freq: Float = isSecond ? 3440.0 : 4120.0
                higurashiPhase += tau * freq * dt
                if higurashiPhase > tau { higurashiPhase -= tau }
                higuSig = (sin(higurashiPhase) * 0.78 + sin(higurashiPhase * 2.0) * 0.14) * noteEnv * overall
            }
            let duskGain = sDuskCicada * 0.052
            outL += higuSig * duskGain * 0.44
            outR += higuSig * duskGain * 0.82
        }

        // Apply master gain & gentle underground low-pass attenuation.
        let master = sGain * (1 - 0.72 * sUnderground)
        let l = outL * master
        let r = outR * master
        let safeL = l.isFinite ? (abs(l) > 0.78 ? 0.78 * tanh(l / 0.78) : l) : 0
        let safeR = r.isFinite ? (abs(r) > 0.78 ? 0.78 * tanh(r / 0.78) : r) : 0
        return P(safeL, safeR)
    }

    /// Deterministic offline stereo 48 kHz PCM rendering helper for automated verification and video muxing.
    static func renderOffline(cue: SummerForestCue, frames: Int, seed: UInt64 = 0x5A70_2026) -> [P] {
        var synth = SpatialStreamForestSynth(seed: seed)
        var out = [P](repeating: .zero, count: max(0, frames))
        for i in 0..<out.count {
            out[i] = synth.sample(cue)
        }
        return out
    }
}
