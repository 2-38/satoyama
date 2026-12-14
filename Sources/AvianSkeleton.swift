import Foundation
import simd

// Common anatomical avian skeleton primitives shared across Satoyama's birds:
//   - 3-segment wing (shoulder -> humerus -> elbow -> radius/ulna -> wrist -> manus -> tip)
//     with asymmetric downstroke extension, carpal-folded upstroke recovery, glide dihedral/M-arch,
//     dive sweep, and folded-wing Z-tuck.
//   - 3-segment avian leg (hip -> femur -> knee -> tibiotarsus -> intertarsal ankle ->
//     tarsometatarsus -> foot + 4 articulated toes) solved with exact bone-length-preserving
//     analytical 2-bone IK and backward intertarsal bend.
//   - S-curve cervical spine chain with arc-length-aware coiling, strike uncoiling,
//     head stabilization and walking head-bob.
//   - Articulated tail fan with spread, pitch, fork and spring-damped wagging.

@inline(__always)
func avianSafeNorm(_ v: V, fallback: V = up) -> V {
    let l2 = length_squared(v)
    return l2 > 1e-10 ? v / sqrt(l2) : fallback
}

@inline(__always)
func avianMix(_ a: V, _ b: V, _ t: Float) -> V {
    a + (b - a) * t
}

@inline(__always)
func avianFract(_ x: Float) -> Float {
    x - floor(x)
}

/// Smoothly looped spring-damped oscillation over cycle u in [0, 1).
/// Used for wagtail tail pumps and kingfisher perched tail bobs.
func avianDampedPump(_ u: Float, beats: Float = 2.5, decay: Float = 5.2) -> Float {
    let x = sat(u)
    let env = smooth(0, 0.06, x) * (1 - smooth(0.84, 1.0, x))
    return env * exp(-decay * x) * sin(x * tau * beats)
}

struct AvianFrame {
    let origin, right, up, forward: V
    func point(_ local: V) -> V { origin + right * local.x + up * local.y + forward * local.z }
    func dir(_ local: V) -> V { right * local.x + up * local.y + forward * local.z }

    static func look(origin: V, forward: V, upHint: V = V(0, 1, 0)) -> AvianFrame {
        let f = avianSafeNorm(forward, fallback: south)
        var r = cross(upHint, f)
        if length_squared(r) < 1e-8 { r = cross(east, f) }
        r = avianSafeNorm(r, fallback: east)
        let u = avianSafeNorm(cross(f, r), fallback: V(0, 1, 0))
        return AvianFrame(origin: origin, right: r, up: u, forward: f)
    }
}

// MARK: - 3-Segment Avian Leg + Analytical 2-Bone IK

enum AvianTuckStyle {
    case tuckUnder   // Passerines, kingfishers, swallows: folded beneath belly
    case trailBack   // Gulls, herons in flight: extended back beneath tail
}

struct AvianToe {
    let mid, tip: V
    let claw: V?
}

struct AvianLegPose {
    let hip, knee, ankle, foot: V
    let toes: [AvianToe]
}

struct AvianLegSpec {
    let femur: Float
    let tibiotarsus: Float
    let tarsometatarsus: Float
    let toeInner, toeMiddle, toeOuter, hallux: Float
    let toeSpread: Float
    let tuckStyle: AvianTuckStyle

    /// Exact bone-length-preserving analytical 2-bone IK from knee -> ankle -> foot.
    /// The pole vector defaults to -south (backward) so the avian intertarsal joint
    /// ("heel") bends backward anatomically.
    func solve(side: Float, hip: V, footTarget: V,
               tuck: Float = 0, toeCurl: Float = 0, gripCurl: Float = 0,
               femurAngle: Float = 0.62, poleHint: V = -south,
               clawScale: Float = 0) -> AvianLegPose {
        // 1. Short forward-down femur inside flank plumage.
        let fPitch = femurAngle + 0.25 * tuck
        let fDir = avianSafeNorm(V(side * 0.08, -cos(fPitch), sin(fPitch)), fallback: -up)
        let knee = hip + fDir * femur

        // 2. Blend foot target into flight tuck when airborne.
        let tuckedFoot: V
        switch tuckStyle {
        case .tuckUnder:
            tuckedFoot = hip + V(side * femur * 0.15, -tibiotarsus * 0.36, -tarsometatarsus * 0.45)
        case .trailBack:
            tuckedFoot = hip + V(side * femur * 0.12, -tibiotarsus * 0.28, -(tibiotarsus * 0.72 + tarsometatarsus * 0.85))
        }
        var foot = avianMix(footTarget, tuckedFoot, sat(tuck))

        // 3. Analytical 2-bone IK (knee -> intertarsal ankle -> foot).
        let l1 = max(1e-4, tibiotarsus)
        let l2 = max(1e-4, tarsometatarsus)
        let delta = foot - knee
        let rawD = length(delta)
        let minD = abs(l1 - l2) + 1e-4
        let maxD = (l1 + l2) * 0.9992
        let axis = avianSafeNorm(delta, fallback: -up)
        let d = min(max(rawD, minD), maxD)
        if rawD > maxD {
            foot = knee + axis * maxD
        } else if rawD < minD {
            foot = knee + axis * minD
        }
        // Backward-pointing pole orthogonalized against knee->foot axis.
        var pole = poleHint - axis * dot(poleHint, axis)
        if length_squared(pole) < 1e-8 {
            pole = -south - axis * dot(-south, axis)
        }
        pole = avianSafeNorm(pole, fallback: -south)
        let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let h = sqrt(max(0, l1 * l1 - a * a))
        let ankle = knee + axis * a + pole * h

        // 4. Four articulated toes (3 forward + 1 rear hallux).
        let curl = sat(toeCurl)
        let grip = max(-0.5, min(1.2, gripCurl))
        let splay = toeSpread * (1 - 0.52 * curl) * (1 - 0.35 * tuck)
        let specs: [(Float, Float, Bool)] = [
            (-splay, toeInner, true),
            (0, toeMiddle, true),
            (splay, toeOuter, true),
            (0, hallux, false)
        ]
        var toes = [AvianToe]()
        toes.reserveCapacity(4)
        for (angle, len, front) in specs {
            let signZ: Float = front ? 1 : -1
            let dx = sin(angle) * len
            let dz = cos(angle) * len * signZ
            let tuckZ: Float = tuck * (-len * (front ? 0.85 : 0.25))
            // Keep toes flat on ground when curl == 0 && grip == 0 && tuck == 0.
            let midDrop = -len * (0.22 * curl + 0.14 * max(0, grip) + 0.10 * tuck)
            let tipDrop = -len * (0.64 * curl + 0.56 * max(0, grip) + 0.22 * tuck)
            let shrink = 1 - 0.26 * curl - 0.16 * max(0, grip)
            let mid = foot + V(dx * 0.52, midDrop, dz * 0.54 * shrink + tuckZ * 0.45)
            let tip = foot + V(dx * shrink, tipDrop, dz * shrink + tuckZ)
            let claw: V?
            if clawScale > 0 {
                let cLen = len * clawScale
                let cDrop = grip > 0.1 ? -cLen * 0.72 : -cLen * 0.18
                claw = tip + V(dx * 0.08, cDrop, signZ * cLen * (grip > 0.1 ? 0.45 : 0.88))
            } else {
                claw = nil
            }
            toes.append(AvianToe(mid: mid, tip: tip, claw: claw))
        }
        return AvianLegPose(hip: hip, knee: knee, ankle: ankle, foot: foot, toes: toes)
    }
}

/// Asymmetric wading/walking gait for birds (66% stance, 34% swing lift).
struct AvianGaitSample {
    let footZ: Float
    let lift: Float
    let toeCurl: Float
    let stance: Float
}

func avianStealthGait(phase: Float, amp: Float, stride: Float, liftHeight: Float) -> AvianGaitSample {
    let u = avianFract(phase / tau)
    let duty: Float = 0.66
    if u < duty {
        // Planted stance: foot moves backward relative to advancing body at constant ground height.
        let s = u / duty
        let z = (0.5 - s) * stride * amp
        return AvianGaitSample(footZ: z, lift: 0, toeCurl: 0, stance: 1)
    } else {
        // Swing phase: smooth lift, gather toes, advance forward, gently open before touchdown.
        let w = (u - duty) / (1 - duty)
        let advance = smooth(0, 1, w)
        let z = (-0.5 + advance) * stride * amp
        let arch = pow(max(0, sin(w * .pi)), 1.35)
        let curl = sin(w * .pi) * smooth(0.05, 0.25, amp)
        return AvianGaitSample(footZ: z, lift: arch * liftHeight * amp, toeCurl: curl, stance: 0)
    }
}

// MARK: - 3-Segment Avian Wing Kinematics

struct AvianWingPose {
    let shoulder, elbow, wrist, tip: V
    let axilla, elbowTrail, wristTrail: V
    let innerNormal, outerNormal: V
    let open: Float
}

struct AvianWingSpec {
    let halfSpan: Float          // Distance from midline (x=0) to primary tip at reference pose
    let innerChord: Float        // Chord at root / secondaries
    let wristChord: Float        // Chord at carpal joint
    let humerusFrac: Float       // Fraction of wing reach from shoulder -> elbow
    let forearmFrac: Float       // Fraction of wing reach from elbow -> wrist
    let sweepBack: Float         // Natural primary sweep back at reference pose
    let elbowBack: Float         // Slight posterior offset of elbow

    /// Solves anatomical 3-segment wing joints:
    /// - Downstroke (upstrokeVel < 0): full carpal extension, strong downward push.
    /// - Upstroke (upstrokeVel > 0): carpal joint (wrist) folds inward & lifts while manus lags.
    /// - Glide (glide -> 1): inner dihedral + optional outer anhedral (gull M-profile) + bank coupling.
    /// - Dive sweep (diveSweep -> 1): high-speed swept-back dart posture (kingfisher).
    /// - Reference pose (open=1, beat=0, upstrokeVel=0, glide=0, bank=0, diveSweep=0):
    ///   outermost tip.x == side * halfSpan with sub-millimetre precision.
    func solve(side: Float, shoulder: V,
               open: Float, beat: Float, upstrokeVel: Float,
               glide: Float = 0, bank: Float = 0,
               dihedral: Float = 0.22, anhedral: Float = 0.16,
               diveSweep: Float = 0,
               foldElbow: V, foldWrist: V, foldTip: V) -> AvianWingPose {
        let ext = sat(open)
        let g = sat(glide)
        let sw = sat(diveSweep)
        let reach = max(1e-4, halfSpan - abs(shoulder.x))

        // Asymmetric carpal flexion on upstroke recovery; extended on downstroke power stroke.
        let upVel = max(0, upstrokeVel) * (1 - g)
        let down = max(0, -upstrokeVel) * (1 - g)
        let carpalFold = upVel * 0.24
        let flapGain = 1 - g * 0.86

        // Inner wing elevation (shoulder -> elbow -> wrist).
        let baseInnerAngle = beat * 0.56 * flapGain + g * dihedral + side * bank + upVel * 0.12 - sw * 0.18
        // Outer wing (manus) lags on upstroke, arches slightly down in gull M-glide, and loads up on downstroke.
        let outerAngle = baseInnerAngle - upVel * 0.42 + down * 0.14 - g * anhedral - side * bank * 0.08

        let lHum = reach * humerusFrac * (1 - carpalFold * 0.18) * (1 - sw * 0.42)
        let lArm = reach * forearmFrac * (1 - carpalFold * 0.34) * (1 - sw * 0.48)
        let lHand = max(1e-4, reach - lHum - lArm) * (1 - carpalFold * 0.12) * (1 - sw * 0.18)

        let ci = cos(baseInnerAngle), si = sin(baseInnerAngle)
        let co = cos(outerAngle), so = sin(outerAngle)

        // Elbow sits slightly behind shoulder; forearm sweeps slightly forward to carpal wrist.
        let humZ = -elbowBack * (1 + sw * 1.4 + upVel * 0.35)
        let armZ = elbowBack * 1.18 * (1 - sw * 1.65) - sw * reach * 0.26
        let handZ = -sweepBack - upVel * reach * 0.14 - sw * reach * 0.62 - g * reach * 0.05

        let spreadElbow = shoulder + V(side * lHum * ci, lHum * si - lHum * 0.04 * sw, humZ)
        let spreadWrist = spreadElbow + V(side * lArm * ci, lArm * si + lArm * 0.05 * g, armZ)
        let spreadTip = spreadWrist + V(side * lHand * co, lHand * so, handZ)

        // Blend cleanly between folded flank Z-posture and extended/swept flight posture.
        let elbow = avianMix(foldElbow, spreadElbow, ext)
        let wrist = avianMix(foldWrist, spreadWrist, ext)
        let tip = avianMix(foldTip, spreadTip, ext)

        // Pronation/supination twists the trailing edge down on upstroke and up on downstroke.
        let twist = (down * 0.12 - upVel * 0.16) * innerChord * ext
        let chordScale = (0.35 + 0.65 * ext) * (1 - 0.32 * sw)
        let axilla = shoulder + V(-side * innerChord * 0.06, -innerChord * 0.08, -innerChord * 1.05 * chordScale)
        let elbowTrail = elbow + V(0, twist * 0.7 - innerChord * 0.06 * ext, -innerChord * 0.96 * chordScale)
        let wristTrail = wrist + V(0, twist - wristChord * 0.05 * ext, -wristChord * chordScale)

        let innerNormal = avianSafeNorm(V(-side * si, ci, 0.08 * down - 0.12 * upVel), fallback: up)
        let outerNormal = avianSafeNorm(V(-side * so, co, 0.10 * down - 0.16 * upVel), fallback: up)

        return AvianWingPose(
            shoulder: shoulder, elbow: elbow, wrist: wrist, tip: tip,
            axilla: axilla, elbowTrail: elbowTrail, wristTrail: wristTrail,
            innerNormal: innerNormal, outerNormal: outerNormal, open: ext
        )
    }
}

// MARK: - S-Curve Cervical Spine Chain + Head Stabilization

struct AvianNeckPose {
    let rings: [(V, Float, Float)]
    let head: V
    let frame: AvianFrame
}

struct AvianNeckSpec {
    let segments: Int
    let baseRadiusX, baseRadiusY: Float
    let midRadiusX, midRadiusY: Float
    let topRadiusX, topRadiusY: Float

    /// Builds an anatomical avian S-curve cervical spine from `base` to `headTarget`.
    /// `coil` (0..1) retracts the mid-neck backward into an S-tension (heron hunting / resting).
    /// `strike` (0..1) uncoils the S-curve smoothly forward-downward.
    func solve(base: V, headTarget: V,
               coil: Float = 0, strike: Float = 0,
               sDepth: Float = 0.08, sHeight: Float = 0.46,
               headYaw: Float = 0, headPitch: Float = 0, headRoll: Float = 0,
               lateralSway: Float = 0) -> AvianNeckPose {
        let c = sat(coil), st = sat(strike)
        let span = headTarget - base
        let uncoil = 1 - st * 0.88
        // Lower cervical bulge curves forward-down; upper cervical bend pulls back-up (classic bird S-neck).
        let p0 = base
        let p1 = base + span * V(0.3, 0.34, 0.56) + V(lateralSway * 0.35, -sDepth * 0.28 * (0.4 + c), sDepth * (0.68 + 0.55 * c) * uncoil)
        let p2 = base + span * V(0.7, 0.72 + 0.06 * sHeight, 0.42) + V(lateralSway * 0.65, sDepth * 0.24 * (0.5 + c), -sDepth * (0.76 + 0.68 * c) * uncoil)
        let p3 = headTarget

        let count = max(3, segments)
        var rings = [(V, Float, Float)]()
        rings.reserveCapacity(count + 1)
        for j in 0...count {
            let t = Float(j) / Float(count)
            let omt = 1 - t
            let pt = p0 * (omt * omt * omt)
                + p1 * (3 * omt * omt * t)
                + p2 * (3 * omt * t * t)
                + p3 * (t * t * t)
            let rx: Float
            let ry: Float
            if t < 0.5 {
                let u = t * 2
                rx = baseRadiusX + (midRadiusX - baseRadiusX) * u
                ry = baseRadiusY + (midRadiusY - baseRadiusY) * u
            } else {
                let u = (t - 0.5) * 2
                rx = midRadiusX + (topRadiusX - midRadiusX) * u
                ry = midRadiusY + (topRadiusY - midRadiusY) * u
            }
            rings.append((pt, rx, ry))
        }

        // Compute oriented head frame with independent yaw, pitch, and horizon-stabilizing roll.
        let cy = cos(headYaw), sy = sin(headYaw)
        let cp = cos(headPitch), sp = sin(headPitch)
        let fwd = avianSafeNorm(V(sy * cp, -sp, cy * cp), fallback: south)
        let rollUp = avianSafeNorm(V(sin(headRoll), cos(headRoll), 0), fallback: up)
        let frame = AvianFrame.look(origin: headTarget, forward: fwd, upHint: rollUp)
        return AvianNeckPose(rings: rings, head: headTarget, frame: frame)
    }
}

// MARK: - Display-Only Smooth Heron Strike & Stalking State

/// Rendering-only smoother for heron hunting/striking transitions.
/// Never serialized into saves; resets cleanly on time jumps or single-frame captures.
final class AvianMotion {
    static let shared = AvianMotion()
    private struct HeronState {
        var coil: Float
        var strike: Float
        var wing: Float
        var lastT: Float
    }
    private let lock = NSLock()
    private var herons = [Int: HeronState]()

    /// Returns smooth (coil, strike, wingBalance, swallow) in [0, 1] with zero 1-tick head teleports.
    func heronMotion(id: Int, state: String, target: Int, nextTick: Int,
                     distanceToGoal: Float, pace: Float, t: Float) -> (coil: Float, strike: Float, wing: Float, swallow: Float) {
        var targetCoil: Float = 0
        var targetStrike: Float = 0
        var targetWing: Float = smooth(0.85, 1.35, pace) * 0.28
        var swallow: Float = 0

        if state == "追跡" && target > 0 {
            // Stalking approach: gradually coil S-neck as heron nears fish; subtle crouched poise.
            targetCoil = smooth(2.2, 0.82, distanceToGoal) * 0.88
            targetWing = max(targetWing, targetCoil * 0.16)
        } else if state == "捕食" || (state == "追跡" && target == 0) {
            // Attack window set in Ecology.swift: next = frame + 36 (3.6 seconds).
            let remaining = Float(nextTick) * 0.1 - t
            let elapsed = max(0, min(3.6, 3.6 - remaining))
            // 0.00..0.34s: tight final coil (anticipation / 溜め)
            // 0.34..0.54s: rapid, smooth darting spear strike down to water
            // 0.54..0.96s: grab/hold at water surface
            // 0.96..2.05s: smooth recoil & upright return
            // 2.05..3.60s: calm recovery (swallow if caught) -> seamlessly matches neutral at 3.6s
            let preCoil = smooth(0.0, 0.30, elapsed) * (1 - smooth(0.34, 0.52, elapsed))
            let down = smooth(0.34, 0.54, elapsed) * (1 - smooth(0.96, 1.95, elapsed))
            let postCoil = smooth(0.90, 1.35, elapsed) * (1 - smooth(1.45, 2.35, elapsed)) * 0.36
            targetCoil = max(preCoil, postCoil)
            targetStrike = down
            // Counterbalance wing flare during strike and immediate recoil.
            let flare = smooth(0.28, 0.46, elapsed) * (1 - smooth(0.85, 1.65, elapsed))
            targetWing = max(targetWing, flare * 0.72)
            if state == "捕食" {
                swallow = smooth(1.55, 2.05, elapsed) * (1 - smooth(2.55, 3.20, elapsed))
            }
        } else if state == "逃走" || state == "警戒" {
            targetCoil = 0.22
            targetWing = max(targetWing, 0.35 * smooth(0.2, 1.0, pace))
        }

        lock.lock()
        defer { lock.unlock() }
        if var prev = herons[id] {
            let dt = t - prev.lastT
            if dt > 0.0005 && dt < 0.45 {
                // Fast strike rate on lunge, gentle damping on coil/recovery -> never teleports in 1 tick.
                let strikeRate: Float = targetStrike > prev.strike ? 14.0 : 5.5
                let coilRate: Float = 6.0
                let wingRate: Float = 6.5
                prev.coil += (targetCoil - prev.coil) * (1 - exp(-dt * coilRate))
                prev.strike += (targetStrike - prev.strike) * (1 - exp(-dt * strikeRate))
                prev.wing += (targetWing - prev.wing) * (1 - exp(-dt * wingRate))
                prev.lastT = t
                herons[id] = prev
                return (prev.coil, prev.strike, prev.wing, swallow)
            }
        }
        // Single-frame capture or non-contiguous jump: use exact analytic pose.
        herons[id] = HeronState(coil: targetCoil, strike: targetStrike, wing: targetWing, lastT: t)
        return (targetCoil, targetStrike, targetWing, swallow)
    }
}

// MARK: - Mesh Builders for Avian Skeleton Parts

extension Mesh {
    /// Renders an articulated 3-segment avian leg + 4 toes.
    func drawAvianLeg(_ leg: AvianLegPose,
                      hipRadius: Float, kneeRadius: Float, ankleRadius: Float,
                      footRadius: Float, toeRadius: Float,
                      legColor: V, toeColor: V, clawColor: V? = nil,
                      thighColor: V? = nil, thighSize: V? = nil,
                      material: Float = 0, segments: Int = 6,
                      includeFemur: Bool = false) {
        if includeFemur {
            rod(leg.hip, leg.knee, hipRadius, kneeRadius, thighColor ?? legColor, material, segments)
        }
        if let tc = thighColor, let ts = thighSize {
            let mid = avianMix(leg.ankle, leg.knee, 0.72)
            oval(mid, ts, tc, 15, max(6, segments + 2))
        }
        // Tibiotarsus (knee -> backward ankle) and Tarsometatarsus (ankle -> foot).
        rod(leg.knee, leg.ankle, kneeRadius, ankleRadius, legColor, material, segments)
        rod(leg.ankle, leg.foot, ankleRadius * 0.92, footRadius, legColor, material, segments)
        // Subtle intertarsal joint knuckle so bends look organic.
        oval(leg.ankle, V(repeating: ankleRadius * 1.15), legColor * 0.94, material, max(5, segments))
        let toeSegs = max(4, segments - 1)
        for toe in leg.toes {
            rod(leg.foot, toe.mid, toeRadius, toeRadius * 0.78, toeColor, material, toeSegs)
            rod(toe.mid, toe.tip, toeRadius * 0.78, toeRadius * 0.45, toeColor * 0.93, material, toeSegs)
            if let claw = toe.claw {
                rod(toe.tip, claw, toeRadius * 0.45, toeRadius * 0.08, clawColor ?? rgb(0x28211c), material, 4)
            }
        }
    }

    /// Renders a 3D cambered 3-segment avian wing with leading-edge covert thickness,
    /// secondary trailing edge and individually slotted fanned primary feathers.
    func drawAvianWing(_ wing: AvianWingPose, side: Float,
                       upperColor: V, lowerColor: V, trailingColor: V,
                       primaryColor: V, tipSpotColor: V? = nil,
                       thickness: Float, primaryCount: Int = 5,
                       primarySpanStart: Float = 0.56,
                       material: Float = 15,
                       detail: Bool = true) {
        let nIn = wing.innerNormal
        let nOut = wing.outerNormal
        let tH = thickness * (0.45 + 0.55 * wing.open)

        // Cambered airfoil rib helper: creates an upper cambered arc & lower underside between lead and trail.
        func camberedSpan(_ leadA: V, _ trailA: V, _ leadB: V, _ trailB: V,
                          _ nA: V, _ nB: V, _ thickA: Float, _ thickB: Float,
                          _ topCol: V, _ botCol: V) {
            let midA = avianMix(leadA, trailA, 0.34) + nA * thickA
            let midB = avianMix(leadB, trailB, 0.34) + nB * thickB
            let lowA = avianMix(leadA, trailA, 0.38) - nA * (thickA * 0.25)
            let lowB = avianMix(leadB, trailB, 0.38) - nB * (thickB * 0.25)
            // Upper cambered surface (2 chordwise strips)
            quad(leadA, leadB, midB, midA, topCol * 1.03, material, nA)
            quad(midA, midB, trailB, trailA, topCol * 0.96, material, nA)
            // Underside surface (reverse winding for downward-facing normal)
            quad(leadA, lowA, lowB, leadB, botCol * 0.95, material, -nA)
            quad(lowA, trailA, trailB, lowB, botCol, material, -nA)
        }

        // 1. Inner wing: shoulder -> elbow (humerus + tertials)
        camberedSpan(wing.shoulder, wing.axilla, wing.elbow, wing.elbowTrail,
                     nIn, nIn, tH * 1.15, tH * 0.95, upperColor, lowerColor)

        // 2. Forearm: elbow -> wrist (radius/ulna + secondaries)
        camberedSpan(wing.elbow, wing.elbowTrail, wing.wrist, wing.wristTrail,
                     nIn, nOut, tH * 0.95, tH * 0.72, upperColor, lowerColor)

        // 3. Trailing white/pale secondary fringe
        let fringe = (wing.elbowTrail - wing.elbow) * 0.11
        quad(wing.axilla, wing.elbowTrail, wing.elbowTrail + fringe, wing.axilla + fringe * 1.15,
             trailingColor, material, nIn)
        quad(wing.elbowTrail, wing.wristTrail, wing.wristTrail + fringe * 0.75, wing.elbowTrail + fringe,
             trailingColor, material, nOut)

        // 4. Outer hand covert section: wrist -> outer primary base
        let outerLead = avianMix(wing.wrist, wing.tip, primarySpanStart)
        let outerTrail = avianMix(wing.wristTrail, wing.tip, primarySpanStart * 0.72)
        camberedSpan(wing.wrist, wing.wristTrail, outerLead, outerTrail,
                     nOut, nOut, tH * 0.72, tH * 0.34, upperColor, lowerColor)

        // 5. Slotted primary feathers radiating from outer hand to tip
        let count = max(3, primaryCount)
        let wingAxis = wing.tip - wing.wrist
        let chordVec = wing.wristTrail - wing.wrist
        for i in 0..<count {
            let u = Float(i) / Float(count)
            let v = Float(i + 1) / Float(count)
            let baseA = avianMix(outerLead, outerTrail, u)
            let baseB = avianMix(outerLead, outerTrail, min(1, u + 0.88 / Float(count)))
            // Outer primary (i==0) hits exact wing.tip so wingspan matches BirdForm to <1mm.
            let featherTip: V
            if i == 0 {
                featherTip = wing.tip
            } else {
                let shorten = u * (0.20 + 0.36 * u)
                let sweep = chordVec * (u * 0.42)
                featherTip = wing.tip - wingAxis * shorten + sweep + nOut * (tH * 0.25 * (1 - u))
            }
            let tipEdge = featherTip + (baseB - baseA) * 0.56
            let midA = avianMix(baseA, featherTip, 0.58) + nOut * (tH * 0.16)
            let midB = avianMix(baseB, tipEdge, 0.58) + nOut * (tH * 0.16)
            let nearA = avianMix(baseA, featherTip, 0.86)
            let nearB = avianMix(baseB, tipEdge, 0.86)
            let pCol = primaryColor * (0.94 + 0.08 * Float(i % 2))
            let endCol = (tipSpotColor != nil && i < 2) ? tipSpotColor! : pCol

            quad(baseA, baseB, midB, midA, pCol, material, nOut)
            quad(midA, midB, nearB, nearA, pCol * 0.96, material, nOut)
            quad(nearA, nearB, tipEdge, featherTip, endCol, material, nOut)
            if detail {
                // Underside of primary so backlit/banked views have clean normals.
                quad(baseA, midA, midB, baseB, pCol * 0.84, material, -nOut)
                quad(midA, featherTip, tipEdge, midB, endCol * 0.86, material, -nOut)
            }
            _ = v
        }
    }

    /// Renders an articulated avian tail fan with overlapping rectrices, pitch, spread, and optional fork.
    func drawAvianTail(root: V, length: Float, rootWidth: Float, tipWidth: Float,
                       pitch: Float, spread: Float = 0, fork: Float = 0,
                       color: V, bandColor: V? = nil, bandRange: (Float, Float)? = nil,
                       feathers: Int = 5, material: Float = 15) {
        let cp = cos(pitch), sp = sin(pitch)
        let dirBack = V(0, sp, -cp)
        let norm = avianSafeNorm(V(0, cp, sp), fallback: up)
        let half = max(2, feathers)
        for j in 0..<half {
            let u = Float(j) / Float(half - 1) // 0 = center, 1 = outer edge
            for s: Float in [-1, 1] {
                if j == 0 && s > 0 && half % 2 == 1 { continue }
                let xRoot = s * u * rootWidth * 0.5
                let xTip = s * u * tipWidth * (0.5 + 0.55 * spread)
                // Forked tail (swallow): center feathers shorter than outer streamers.
                let fLen = length * (1 - fork * (1 - u * u))
                let halfW = (tipWidth / Float(half)) * (0.58 + 0.14 * spread)
                let a = root + V(xRoot, -u * 0.002, 0)
                let b = root + V(xTip, 0, 0) + dirBack * fLen
                let sideW = east * halfW
                let tone = color * (0.86 + 0.14 * u)
                if let band = bandColor, let (b0, b1) = bandRange {
                    let p1 = avianMix(a, b, b0)
                    let p2 = avianMix(a, b, b1)
                    quad(a - sideW * 0.65, a + sideW * 0.65, p1 + sideW * 0.88, p1 - sideW * 0.88, tone, material, norm)
                    quad(p1 - sideW * 0.88, p1 + sideW * 0.88, p2 + sideW * 0.96, p2 - sideW * 0.96, band, material, norm)
                    quad(p2 - sideW * 0.96, p2 + sideW * 0.96, b + sideW * 0.72, b - sideW * 0.72, tone, material, norm)
                } else {
                    quad(a - sideW * 0.65, a + sideW * 0.65, b + sideW * 0.78, b - sideW * 0.78, tone, material, norm)
                }
            }
        }
    }

    /// Skeletal Great Egret / Heron renderer:
    /// - 3-segment avian wading legs with exact 2-bone analytical IK, stealth lift and toe gathering.
    /// - Multi-segment S-curve cervical spine with smooth coiling, spear strike, recovery and walking head-bob.
    /// - Sculpted folded 3-segment wings that unfurl for balance during strikes or brisk movement.
    func heron(_ a: Critter, _ k: Float, _ t: Float, _ close: Bool) {
        let white = rgb(0xe6ebe7)
        let plume = rgb(0xd7e0dc)
        let shade = rgb(0xc8d2ce)
        let legCol = rgb(0x323732)
        let billCol = rgb(0xe0a224)
        let loreCol = rgb(0x889948)
        let irisCol = rgb(0xe6c840)
        let pupilCol = rgb(0x131514)

        let distGoal = distance(a.p, a.goal)
        let motion = AvianMotion.shared.heronMotion(
            id: a.id, state: a.state, target: a.target, nextTick: a.next,
            distanceToGoal: distGoal, pace: a.pace, t: t
        )
        let coil = motion.coil
        let strike = motion.strike
        let wingOpen = motion.wing
        let swallow = motion.swallow
        let resting = a.state == "休息"

        // Stealthy wading gait (asymmetric 66% stance / 34% swing with toe curl).
        let walkAmp = smooth(0.05, 0.45, a.pace) * (1 - strike * 0.85) * (resting ? 0 : 1)
        let leftGait = avianStealthGait(phase: a.phase, amp: walkAmp, stride: 0.23 * k, liftHeight: 0.088 * k)
        let rightGait = avianStealthGait(phase: a.phase + .pi, amp: walkAmp, stride: 0.23 * k, liftHeight: 0.088 * k)

        // Lateral weight shift over stance foot + hunting crouch & lunge pitch.
        let weightShift = (rightGait.stance - leftGait.stance) * 0.015 * k * walkAmp
        let strideBounce = (leftGait.lift + rightGait.lift) * 0.075
        let crouch = coil * 0.044 * k + strike * 0.098 * k + (resting ? 0.025 * k : 0)
        let bodyCenter = V(weightShift, 0.505 * k - crouch + strideBounce, strike * 0.065 * k - coil * 0.02 * k)
        let bodyPitch: Float = -0.15 + 0.26 * coil + 0.52 * strike + 0.04 * sin(a.phase * 2) * walkAmp
        let cp = cos(bodyPitch), sp = sin(bodyPitch)
        let bFwd = V(0, -sp, cp)
        let bUp = V(0, cp, sp)
        func bodyPt(_ local: V) -> V { bodyCenter + east * local.x + bUp * local.y + bFwd * local.z }

        // 1. 3-segment wading legs + analytical 2-bone IK + 4 articulated toes.
        let legSpec = AvianLegSpec(
            femur: 0.092 * k,
            tibiotarsus: 0.258 * k,
            tarsometatarsus: 0.246 * k,
            toeInner: 0.055 * k,
            toeMiddle: 0.074 * k,
            toeOuter: 0.058 * k,
            hallux: 0.042 * k,
            toeSpread: 0.46,
            tuckStyle: .trailBack
        )
        let segs = close ? 8 : 6
        for side: Float in [-1, 1] {
            let g = side < 0 ? leftGait : rightGait
            let hip = bodyCenter + V(side * 0.050 * k, -0.048 * k, -0.016 * k)
            // Resting heron can lightly tuck one leg if fully idle; otherwise both planted.
            let restLift: Float = (resting && side > 0) ? 0.12 * k : 0
            let footTarget = V(side * 0.056 * k + weightShift * 0.12,
                               0.004 * k + g.lift + restLift,
                               g.footZ - (resting && side > 0 ? 0.03 * k : 0))
            let femurPitch: Float = 0.58 + 0.16 * coil + 0.22 * strike - 0.14 * (g.footZ / max(0.05, 0.23 * k))
            let leg = legSpec.solve(
                side: side, hip: hip, footTarget: footTarget,
                tuck: 0, toeCurl: max(g.toeCurl, resting && side > 0 ? 0.75 : 0),
                gripCurl: 0, femurAngle: femurPitch, clawScale: 0.16
            )
            // Tapered feathered upper thigh flowing organically from pelvis into slender wading leg.
            rod(leg.hip + up * (0.012 * k), avianMix(leg.knee, leg.ankle, 0.32),
                0.040 * k, 0.016 * k, white * 0.97, 15, segs)
            drawAvianLeg(
                leg,
                hipRadius: 0.028 * k, kneeRadius: 0.016 * k, ankleRadius: 0.0110 * k,
                footRadius: 0.0085 * k, toeRadius: 0.0048 * k,
                legColor: legCol, toeColor: legCol * 1.08, clawColor: rgb(0x1f211e),
                thighColor: nil, thighSize: nil,
                material: 0, segments: segs
            )
        }

        // 2. Sculpted torso & layered plumage.
        let torsoRings: [(V, Float, Float)] = [
            (bodyPt(V(0, -0.025, -0.255) * k), 0.026 * k, 0.020 * k),
            (bodyPt(V(0, -0.010, -0.175) * k), 0.082 * k, 0.072 * k),
            (bodyPt(V(0,  0.008, -0.055) * k), 0.118 * k, 0.122 * k),
            (bodyPt(V(0,  0.012,  0.085) * k), 0.114 * k, 0.126 * k),
            (bodyPt(V(0,  0.002,  0.195) * k), 0.082 * k, 0.090 * k),
            (bodyPt(V(0, -0.012,  0.245) * k), 0.042 * k, 0.044 * k)
        ]
        sweep(torsoRings, white, 15, close ? 12 : 9)
        // Soft scapular back mantle
        oval(bodyPt(V(0, 0.055, -0.02) * k), V(0.112, 0.082, 0.215) * k, plume, 15, close ? 12 : 8)

        // 3. Articulated tail fan (spreads slightly during strike balance).
        let tailRoot = bodyPt(V(0, -0.008, -0.225) * k)
        drawAvianTail(
            root: tailRoot, length: 0.145 * k, rootWidth: 0.068 * k, tipWidth: 0.115 * k,
            pitch: -bodyPitch - 0.12 + strike * 0.18,
            spread: wingOpen * 0.65, fork: 0,
            color: plume, feathers: close ? 5 : 3, material: 15
        )

        // 4. 3-Segment Wings: neatly folded at rest/stalking, flaring for balance during strike/fast stride.
        let wingSpec = AvianWingSpec(
            halfSpan: 0.64 * k,
            innerChord: 0.165 * k,
            wristChord: 0.135 * k,
            humerusFrac: 0.31,
            forearmFrac: 0.34,
            sweepBack: 0.12 * k,
            elbowBack: 0.05 * k
        )
        for side: Float in [-1, 1] {
            let shoulder = bodyPt(V(side * 0.095, 0.058, 0.075) * k)
            let foldElbow = bodyPt(V(side * 0.122, 0.010, -0.085) * k)
            let foldWrist = bodyPt(V(side * 0.116, 0.042, 0.095) * k)
            let foldTip = bodyPt(V(side * 0.048, -0.012, -0.295) * k)
            if wingOpen > 0.03 {
                let flapPhase = t * 9.5 + Float(a.id) * 1.3
                let beat = 0.28 + 0.26 * sin(flapPhase)
                let vel = cos(flapPhase) * 0.65
                let wPose = wingSpec.solve(
                    side: side, shoulder: shoulder,
                    open: wingOpen, beat: beat, upstrokeVel: vel,
                    glide: 0.25, bank: 0, dihedral: 0.24, anhedral: 0.06,
                    diveSweep: 0,
                    foldElbow: foldElbow, foldWrist: foldWrist, foldTip: foldTip
                )
                drawAvianWing(
                    wPose, side: side,
                    upperColor: white, lowerColor: shade, trailingColor: white * 1.02,
                    primaryColor: plume, thickness: 0.018 * k,
                    primaryCount: close ? 6 : 4, primarySpanStart: 0.56,
                    material: 15, detail: close
                )
            }
            let foldAlpha = 1 - smooth(0.08, 0.38, wingOpen)
            if foldAlpha > 0.02 {
                // Sculpted folded wing shell + layered covert & primary tips on flank.
                let wCenter = bodyPt(V(side * 0.106, 0.018, -0.042) * k)
                oval(wCenter, V(0.032, 0.088, 0.205) * k * foldAlpha, white * 0.99, 15, close ? 10 : 7)
                let layerCount = close ? 5 : 3
                for j in 0..<layerCount {
                    let u = Float(j) / Float(max(1, layerCount - 1))
                    let pA = bodyPt(V(side * (0.118 - 0.010 * u), 0.056 - 0.088 * u, 0.085 - 0.06 * u) * k)
                    let pB = bodyPt(V(side * (0.052 + 0.028 * u), 0.004 - 0.042 * u, -0.305 + 0.095 * u) * k)
                    rod(pA, pB, 0.017 * k * foldAlpha, 0.005 * k * foldAlpha,
                        j % 2 == 0 ? white : plume, 15, 5)
                }
            }
        }

        // 5. S-Curve Cervical Spine + Walking Head-Bob + Smooth Coiling -> Strike -> Recovery.
        let neckBase = bodyPt(V(0, 0.032, 0.175) * k)
        // Avian hold-and-thrust walking head bob (2 cycles per stride = 1 per step).
        let bobU = avianFract(a.phase / Float.pi)
        let headBobZ: Float
        if bobU < 0.62 {
            headBobZ = (0.5 - bobU / 0.62) * 0.048 * k * walkAmp
        } else {
            headBobZ = (-0.5 + smooth(0.62, 1.0, bobU)) * 0.048 * k * walkAmp
        }

        let idleScan = sin(t * 0.78 + Float(a.id) * 2.13) * 0.28 * (1 - coil * 0.85) * (1 - strike)
        let headRest = V(weightShift * 0.45, 0.895 * k + 0.012 * k * sin(t * 1.9 + Float(a.id)), 0.205 * k + headBobZ)
        let headCoiled = V(weightShift * 0.35, 0.725 * k, 0.145 * k)
        let headStruck = V(weightShift * 0.20, 0.185 * k, 0.485 * k)
        let preStrike = avianMix(headRest, headCoiled, coil)
        let headTarget = avianMix(preStrike, headStruck, strike) + V(0, 0.045 * swallow * k, -0.02 * swallow * k)

        let headPitch: Float = 0.06 + 0.24 * coil + 0.86 * strike - 0.42 * swallow + (resting ? 0.18 : 0)
        let neckSpec = AvianNeckSpec(
            segments: close ? 8 : 6,
            baseRadiusX: 0.068 * k, baseRadiusY: 0.072 * k,
            midRadiusX: 0.034 * k, midRadiusY: 0.042 * k,
            topRadiusX: 0.028 * k, topRadiusY: 0.034 * k
        )
        let neck = neckSpec.solve(
            base: neckBase, headTarget: headTarget,
            coil: coil + (resting ? 0.35 : 0), strike: strike,
            sDepth: 0.125 * k, sHeight: 0.48,
            headYaw: idleScan, headPitch: headPitch, headRoll: 0,
            lateralSway: sin(idleScan) * 0.025 * k
        )
        sweep(neck.rings, white, 15, close ? 10 : 7)

        // 6. Sculpted Head, Occipital Plume, Lores, Eyes and Two-Part Dagger Bill.
        let hf = neck.frame
        let headRings: [(V, Float, Float)] = [
            (hf.point(V(0, 0.004, -0.038) * k), 0.022 * k, 0.024 * k),
            (hf.point(V(0, 0.010,  0.002) * k), 0.037 * k, 0.039 * k),
            (hf.point(V(0, 0.011,  0.044) * k), 0.031 * k, 0.032 * k),
            (hf.point(V(0, 0.004,  0.078) * k), 0.017 * k, 0.018 * k)
        ]
        sweep(headRings, white, 15, close ? 10 : 7)
        // Delicate white breeding/nape crest plumes streaming off back of crown.
        rod(hf.point(V(0, 0.032, -0.012) * k), hf.point(V(0, 0.012, -0.118) * k), 0.010 * k, 0.0012 * k, plume, 15, 5)
        rod(hf.point(V(0, 0.024, -0.018) * k), hf.point(V(0, -0.005, -0.102) * k), 0.008 * k, 0.0010 * k, white, 15, 5)

        // Upper and lower mandibles (dagger bill parts slightly on strike/swallow).
        let gape = (strike * 0.022 + swallow * 0.016) * k
        let billRoot = hf.point(V(0, 0.004, 0.066) * k)
        let upperTip = hf.point(V(0, -0.006 + gape * 0.45, 0.258) * k)
        let lowerRoot = hf.point(V(0, -0.008, 0.062) * k)
        let lowerTip = hf.point(V(0, -0.014 - gape, 0.244) * k)
        rod(billRoot, upperTip, 0.017 * k, 0.0016 * k, billCol, 0, close ? 8 : 6)
        rod(lowerRoot, lowerTip, 0.013 * k, 0.0014 * k, billCol * 0.90, 0, close ? 7 : 5)

        // Lores and expressive golden eyes.
        for side: Float in [-1, 1] {
            oval(hf.point(V(side * 0.024, 0.006, 0.056) * k), V(0.011, 0.008, 0.020) * k, loreCol, 15, 6)
            let eyePos = hf.point(V(side * 0.032, 0.014, 0.036) * k)
            oval(eyePos, V(repeating: 0.0088 * k), irisCol, 0, 8)
            oval(eyePos + hf.right * (side * 0.0045 * k) + hf.forward * (0.002 * k), V(repeating: 0.0052 * k), pupilCol, 22, 6)
        }
    }
}
