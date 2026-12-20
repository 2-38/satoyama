import Foundation
import simd

// Canonical 28-bone quadruped skeleton layout shared between Art/quadrupeds.py (.rig)
// and runtime pose solving / SIMD skinning.
enum QuadBone: Int, CaseIterable {
    case pelvis = 0
    case lumbar = 1
    case thorax = 2
    case neckLower = 3
    case neckUpper = 4
    case head = 5
    case earL = 6
    case earR = 7
    case scapulaL = 8
    case humerusL = 9
    case radiusL = 10
    case frontPawL = 11
    case scapulaR = 12
    case humerusR = 13
    case radiusR = 14
    case frontPawR = 15
    case femurL = 16
    case tibiaL = 17
    case metatarsusL = 18
    case hindPawL = 19
    case femurR = 20
    case tibiaR = 21
    case metatarsusR = 22
    case hindPawR = 23
    case tail0 = 24
    case tail1 = 25
    case tail2 = 26
    case tail3 = 27
    static let count = 28
}

struct QuadBoneDef {
    let parent: Int
    let head: V
    let tail: V
    let radius: Float
    let length: Float
    let dir: V
}

struct QuadSkinVertex {
    let j0: UInt8, j1: UInt8, j2: UInt8, j3: UInt8
    let w0: Float, w1: Float, w2: Float, w3: Float
}

final class QuadRig {
    let bones: [QuadBoneDef]
    let skin: [QuadSkinVertex]
    // Lowest point below the toe marker as the pad rolls off the ground.
    // Derived once for each mesh under rigLock. Stored in bind units so
    // the same samples serve a juvenile, an adult and both screen scales.
    private var soles = [[Float]]()
    fileprivate private(set) var contours = [[V]]()
    private func fitPads(_ surface: Surface, _ name:String) {
        guard surface.vertices.count == skin.count else { return }
        for bone in [QuadBone.frontPawL, .frontPawR, .hindPawL, .hindPawR] {
            let b = bone.rawValue
            var points = skin.indices.filter { Int(skin[$0].j0) == b && skin[$0].w0 > 0.5 }
                .map { surface.vertices[$0].p.xyz - bones[b].tail }
            if name=="dogNear" || name=="catNear" {
                let cat=name=="catNear"
                let sole=PawPads(bones[b],soles.count<2,cat)
                let hull=(cat ? PawPads.feline:PawPads.canine).map{sole.sample($0)-bones[b].tail}
                contours.append(hull)
                points+=hull
            }
            let clearance:Float=(name=="catNear" || name=="dogNear") ? 0.00048:0.001
            let heights: [Float] = (-8...10).map { step in
                let a = Float(step) * 0.05, py = cos(a), pz = sin(a)
                var h: Float = -0.016
                for p in points { h = max(h, p.z * pz - p.y * py) }
                return points.isEmpty ? 0.004 : min(0.026, h + clearance)
            }
            soles.append(heights)
        }
    }
    func sole(_ slot: Int, _ angle: Float) -> Float {
        guard soles.count == 4 else { return 0.004 }
        let f = max(0,min(18,angle*20+8))
        let k = min(17,Int(f)), h = soles[slot]
        return h[k] + (h[k+1]-h[k]) * (f-Float(k))
    }

    private static let rigLock = NSLock()
    private static var cache = [String: QuadRig?]()

    private init(bones: [QuadBoneDef], skin: [QuadSkinVertex]) {
        self.bones = bones
        self.skin = skin
    }

    static func get(_ name: String) -> QuadRig? {
        rigLock.lock()
        defer { rigLock.unlock() }
        if let entry = cache[name] { return entry }
        guard let url = satoyamaBundle.url(forResource: name, withExtension: "rig", subdirectory: "Assets"),
              let data = try? Data(contentsOf: url),
              data.count >= 16 else {
            cache[name] = .some(nil)
            return nil
        }
        let result=decode(data)
        result?.fitPads(Surface.get(name),name)
        cache[name] = .some(result)
        return result
    }
    static func decode(_ data:Data) -> QuadRig? {
        data.withUnsafeBytes { raw in
            guard raw.count >= 16,
                  raw[0] == 0x52, raw[1] == 0x49, raw[2] == 0x47, raw[3] == 0x31 else {
                return nil
            }
            let boneCount = Int(raw.loadUnaligned(fromByteOffset: 4, as: UInt32.self))
            let vertexCount = Int(raw.loadUnaligned(fromByteOffset: 8, as: UInt32.self))
            let boneOffset = 16
            let skinOffset = boneOffset + boneCount * 32
            guard boneCount == QuadBone.count, vertexCount>0, raw.count == skinOffset + vertexCount * 8,
                  raw.loadUnaligned(fromByteOffset:12,as:UInt32.self)==0 else {
                return nil
            }
            var bones = [QuadBoneDef]()
            bones.reserveCapacity(boneCount)
            for b in 0..<boneCount {
                let off = boneOffset + b * 32
                let parent = Int(raw.loadUnaligned(fromByteOffset: off, as: Int32.self))
                let hx = raw.loadUnaligned(fromByteOffset: off + 4, as: Float.self)
                let hy = raw.loadUnaligned(fromByteOffset: off + 8, as: Float.self)
                let hz = raw.loadUnaligned(fromByteOffset: off + 12, as: Float.self)
                let tx = raw.loadUnaligned(fromByteOffset: off + 16, as: Float.self)
                let ty = raw.loadUnaligned(fromByteOffset: off + 20, as: Float.self)
                let tz = raw.loadUnaligned(fromByteOffset: off + 24, as: Float.self)
                let rad = raw.loadUnaligned(fromByteOffset: off + 28, as: Float.self)
                let h = V(hx, hy, hz), t = V(tx, ty, tz)
                let delta = t - h
                let len = simd_length(delta)
                guard (b==0 ? parent == -1:0..<b ~= parent),len.isFinite,len>1e-5,len<10,rad.isFinite,rad>0 else {return nil}
                bones.append(QuadBoneDef(parent: parent, head: h, tail: t, radius: rad, length: len, dir: delta / len))
            }
            var skin = [QuadSkinVertex]()
            skin.reserveCapacity(vertexCount)
            let inv255: Float = 1.0 / 255.0
            for k in 0..<vertexCount {
                let off = skinOffset + k * 8
                let j0 = raw[off], j1 = raw[off + 1], j2 = raw[off + 2], j3 = raw[off + 3]
                guard max(j0,j1,j2,j3)<UInt8(boneCount),
                      raw[off+4]>=raw[off+5], raw[off+5]>=raw[off+6], raw[off+6]>=raw[off+7],
                      Int(raw[off+4])+Int(raw[off+5])+Int(raw[off+6])+Int(raw[off+7])==255 else {return nil}
                let w0 = Float(raw[off + 4]) * inv255
                let w1 = Float(raw[off + 5]) * inv255
                let w2 = Float(raw[off + 6]) * inv255
                let w3 = Float(raw[off + 7]) * inv255
                skin.append(QuadSkinVertex(j0: j0, j1: j1, j2: j2, j3: j3, w0: w0, w1: w1, w2: w2, w3: w3))
            }
            return QuadRig(bones: bones, skin: skin)
        }
    }
}

// Non-persisted render-layer locomotion state (never saved in World/Archive).
// Keeps gait cycle phase synchronized to actual world displacement across speed,
// body size (puppy/leveret to adult), and drinking approach without foot sliding.
struct QuadMotionState {
    var lastTime: Float
    var lastBase: V
    var lastHeading: Float
    var lastGait: Float
    var cycle: Float          // radians
    var smoothSpeed: Float
    var turnRate: Float
    var tailYaw: Float
    var tailYawVel: Float
    var tailPitch: Float
    var tailPitchVel: Float
}

// Each renderer owns its pose history. A saver on a second display,
// an offscreen replay or a paused preview cannot advance a live gait.
final class QuadMotionCache {
    struct Key:Hashable {
        let species:Int
        let identity:Int
    }
    var states = [Key: QuadMotionState]()
}

// Output of the quadruped skeleton solver in bind-space metres (before multiplying by `size`).
struct QuadPose {
    var rot: [simd_float3x3]    // 28 bone rotations (bind -> posed)
    var pos: [V]                // 28 posed joint origins (bind space)
    var tip: [V]                // 28 posed joint tips (bind space)
    var off: [V]                // 28 precomputed skinning offsets: pos[b] - rot[b] * bindHead[b]
    var pawWorld: [V]           // 4 posed paw pad positions in world space (LF, RF, LH, RH)
    var pawGrounded: [Bool]     // 4 stance flags (LF, RF, LH, RH)
    var headPos: V              // posed skull origin (bind space)
    var headRot: simd_float3x3  // posed skull rotation
    var earScale: Float         // genetic ear length multiplier (1.0 = neutral)
}

enum QuadSolver {
    @inline(__always)
    static func rotX(_ a: Float) -> simd_float3x3 {
        simd_float3x3(simd_quatf(angle: a, axis: east))
    }

    @inline(__always)
    static func rotY(_ a: Float) -> simd_float3x3 {
        simd_float3x3(simd_quatf(angle: a, axis: up))
    }

    @inline(__always)
    static func rotZ(_ a: Float) -> simd_float3x3 {
        simd_float3x3(simd_quatf(angle: a, axis: south))
    }

    // Twist-free bone basis rotation mapping bindDir -> posedDir while preserving lateral alignment.
    @inline(__always)
    static func boneRotation(_ bindDir: V, _ posedDir: V, _ bindLat: V = east, _ posedLat: V = east) -> simd_float3x3 {
        let by = normalize(bindDir)
        var bx = bindLat - by * dot(bindLat, by)
        if length_squared(bx) < 1e-6 { bx = cross(by, abs(by.z) < 0.9 ? south : up) }
        bx = normalize(bx)
        let bz = cross(bx, by)
        let mBind = simd_float3x3(columns: (bx, by, bz))

        let py = normalize(posedDir)
        var px = posedLat - py * dot(posedLat, py)
        if length_squared(px) < 1e-6 { px = cross(py, abs(py.z) < 0.9 ? south : up) }
        px = normalize(px)
        let pz = cross(px, py)
        let mPosed = simd_float3x3(columns: (px, py, pz))
        return mPosed * mBind.transpose
    }

    // Exact analytic 2-bone IK preserving both bone lengths L1 and L2.
    static func solve2BoneIK(root: V, target: V, l1: Float, l2: Float, pole: V) -> (mid: V, end: V) {
        let diff = target - root
        let rawDist = simd_length(diff)
        let minD = abs(l1 - l2) + 0.004
        let maxD = (l1 + l2) * 0.996
        let d = max(minD, min(maxD, rawDist))
        let u = rawDist > 1e-6 ? diff / rawDist : V(0, -1, 0)
        let cosA = max(-1, min(1, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)))
        let sinA = sqrt(max(0, 1 - cosA * cosA))
        var p = pole - u * dot(pole, u)
        if length_squared(p) < 1e-6 {
            p = cross(east, u)
            if length_squared(p) < 1e-6 { p = cross(south, u) }
        }
        let v = normalize(p)
        let mid = root + (u * cosA + v * sinA) * l1
        let end = root + u * d
        return (mid, end)
    }

    // Deterministic hash in [0, 1) for natural episodic glances & ear twitches (no RNG draw).
    @inline(__always)
    private static func hash01(_ seed: Int, _ idx: Int) -> Float {
        var k = UInt32(truncatingIfNeeded: seed) &* 0x9e3779b1 &+ UInt32(truncatingIfNeeded: idx) &* 0x85ebca6b
        k = (k ^ (k >> 16)) &* 0x7feb352d
        k = (k ^ (k >> 15)) &* 0x846ca68b
        return Float(k ^ (k >> 16)) / Float(UInt32.max)
    }

    // Smooth episodic look angle: holds steady gaze, then glances smoothly between pauses.
    private static func episodicLook(_ t: Float, _ id: Int, _ period: Float, _ amp: Float) -> Float {
        let block = t / period
        let bin = Int(floor(block))
        let frac = block - Float(bin)
        func val(_ b: Int) -> Float {
            let r = hash01(id, b * 3 + 1)
            // 55% of intervals stay near center; 45% glance gently left or right
            if r < 0.55 { return (r / 0.55 - 0.5) * 0.18 * amp }
            return (hash01(id, b * 3 + 2) * 2 - 1) * amp
        }
        let prev = val(bin - 1), cur = val(bin)
        let start = 0.08 + hash01(id, bin * 3 + 3) * 0.25
        let blend = smooth(start, start + 0.16, frac)
        return prev + (cur - prev) * blend
    }

    // Evaluate one foot's stance/swing trajectory given cycle fraction u in [0, 1).
    // Stance covers [0, duty): foot translates linearly backward from +strideHalf to -strideHalf
    // so world foot velocity cancels body forward speed identically (zero foot sliding).
    private struct FootSample {
        let zOffset: Float
        let yLift: Float
        let pawPitch: Float
        let grounded: Bool
        let stanceProgress: Float  // 0..1 during stance, -1 in swing
        let swingProgress: Float   // 0..1 during swing, -1 in stance
    }

    private static func sampleFoot(u rawU: Float, duty: Float, strideHalf: Float, lift: Float, drive: Float) -> FootSample {
        let u = rawU - floor(rawU)
        if drive < 0.001 {
            return FootSample(zOffset: 0, yLift: 0, pawPitch: 0, grounded: true, stanceProgress: 0.5, swingProgress: -1)
        }
        if u < duty {
            let s = u / max(0.05, duty) // 0 at touchdown -> 1 at lift-off
            let z = (1.0 - 2.0 * s) * strideHalf * drive
            // Flat through most of stance; toe push-off pitch ramps cleanly in final 25%
            let pushOff = smooth(0.72, 1.0, s) * 0.42 * drive
            let heelStrike = (1.0 - smooth(0.0, 0.12, s)) * (-0.12) * drive
            return FootSample(zOffset: z, yLift: 0, pawPitch: pushOff + heelStrike,
                              grounded: true, stanceProgress: s, swingProgress: -1)
        } else {
            let s = (u - duty) / max(0.05, 1.0 - duty) // 0 at lift-off -> 1 at touchdown
            // Smooth S-curve forward recovery
            let ease = s * s * (3 - 2 * s)
            let z = (-1.0 + 2.0 * ease) * strideHalf * drive
            let arc = pow(sin(Float.pi * s), 1.15)
            let y = arc * lift * drive
            // Natural wrist/ankle fold during swing, extending slightly before touchdown
            let pitch = (0.42 * (1.0 - smooth(0.0, 0.35, s))
                         - 0.28 * sin(Float.pi * s)
                         - 0.12 * smooth(0.78, 1.0, s)) * drive
            return FootSample(zOffset: z, yLift: y, pawPitch: pitch,
                              grounded: false, stanceProgress: -1, swingProgress: s)
        }
    }

    // Solve complete 28-bone pose for Dog, Cat, Fox, or Hare.
    static func solve(
        kind: String,
        rig: QuadRig,
        bodySize: Float,
        size: Float,
        gait: Float,
        pace: Float,
        eat: Float,
        t: Float,
        waterHeight: Float?,
        paved: Bool,
        paving: Paving.Plan?,
        base: V,
        right: V,
        forward: V,
        identity: Int,
        skull: CompanionSkull,
        coat: CompanionCoat,
        wildEarGene: Float = 0,
        cache: QuadMotionCache? = nil,
        flat: Bool = false
    ) -> QuadPose {
        let isDog = kind == "dog"
        let isCat = kind == "cat"
        let isFox = kind == "fox"
        let isHare = kind == "hare"
        let isPet = isDog || isCat
        let bones = rig.bones
        let heading = atan2(forward.x, forward.z)

        // Helper: sample terrain height in bind-space metres relative to base.y
        func groundYBind(_ localXZ: V) -> Float {
            if flat {return 0}
            let worldP = base + (right * localXZ.x + forward * localXZ.z) * size
            let h = Paving.height(P(worldP.x, worldP.z), paved, paving)
            return (h - base.y) / max(0.05, size)
        }

        // Roll the actual pad envelope across the grade. On a bank the
        // uphill toe makes first contact, not the pivot under the ankle.
        // Cap the adjustment at a step edge, preserving the wrist reach.
        func fittedSole(_ slot:Int,_ pitch:Float,_ yaw:Float,_ target:V,_ ground:Float)->Float {
            let flat=rig.sole(slot,pitch)
            if rig.contours.isEmpty {return flat}
            let turn=rotY(yaw*0.5)*rotX(pitch)
            var support:Float = -.infinity
            for local in rig.contours[slot] {
                let d=turn*local
                support=max(support,groundYBind(target+d)-d.y)
            }
            return max(flat-0.009,min(flat+0.011,support-ground+0.00034))
        }

        // Update / initialize continuous locomotion cycle & spring-damper tail state
        let speciesCode = isDog ? 1 : isCat ? 2 : isFox ? 3 : 4
        let cacheKey = QuadMotionCache.Key(species: speciesCode, identity: identity)
        var state: QuadMotionState
        var dt: Float = 0
        let cachedPrev = cache?.states[cacheKey]
        var repeated=false
        if let prev = cachedPrev,t==prev.lastTime,gait==prev.lastGait,
           base==prev.lastBase,heading==prev.lastHeading {
            state=prev
            repeated=true
        } else if let prev = cachedPrev,t>prev.lastTime && t-prev.lastTime<=0.25 &&
                  distance_squared(base,prev.lastBase)<1.96 {
            state = prev
            dt = t - prev.lastTime
            let dp = base - prev.lastBase
            let horizDist = hypot(dp.x, dp.z)
            let movedForward = dot(dp, forward)
            // Use actual world ground travel when moving so foot velocity matches terrain 1:1
            var effectiveSpeed = pace
            if dt > 0.0005 && horizDist > 0.00005 && horizDist < 0.8 {
                let actual = max(0, movedForward / dt)
                // If simulation reports pace > 0, blend strongly toward actual displacement speed
                effectiveSpeed = pace > 0.01 ? min(pace * 1.25, actual) : 0
            }
            let alpha = 1 - exp(-dt * 12.0)
            state.smoothSpeed += (effectiveSpeed - state.smoothSpeed) * alpha
            let dHead = atan2(sin(heading - prev.lastHeading), cos(heading - prev.lastHeading))
            let instTurn = max(-4.0, min(4.0, dHead / max(0.005, dt)))
            state.turnRate += (instTurn - state.turnRate) * (1 - exp(-dt * 8.0))
        } else {
            // Deterministic initialization (first frame, static study, or time jump)
            let initCycle: Float
            if isDog {
                initCycle = gait * (0.72 / max(0.18, size)) * 1.25
            } else if isCat {
                initCycle = gait * (0.56 / max(0.16, size)) * 1.05
            } else if isFox {
                initCycle = gait * (0.715 / max(0.20, size)) * 1.35
            } else {
                initCycle = gait * (0.55 / max(0.15, size)) * 1.65
            }
            state = QuadMotionState(
                lastTime: t, lastBase: base, lastHeading: heading, lastGait: gait,
                cycle: initCycle, smoothSpeed: pace, turnRate: 0,
                tailYaw: 0, tailYawVel: 0, tailPitch: 0, tailPitchVel: 0
            )
        }

        let speed = state.smoothSpeed
        let drive = sat(speed / (isDog ? 0.35 : isCat ? 0.28 : isFox ? 0.36 : 0.28))

        // Gait parameters & phase integration
        let dutyFront: Float
        let dutyHind: Float
        let strideHalfFront: Float
        let strideHalfHind: Float
        let liftFront: Float
        let liftHind: Float
        let offsets: (lf: Float, rf: Float, lh: Float, rh: Float) // cycle fractions [0, 1)
        var gallopWeight: Float = 0
        var trotWeight: Float = 0

        if isDog {
            // Froude-scaled speed: adapts gait transitions naturally from puppy to adult
            let vFroude = speed / sqrt(max(0.22, size / 0.72))
            trotWeight = smooth(0.85, 1.30, vFroude) * (1.0 - smooth(1.75, 2.25, vFroude))
            gallopWeight = smooth(1.75, 2.25, vFroude)
            let walkWeight = max(0, 1.0 - trotWeight - gallopWeight)

            let duty = walkWeight * 0.68 + trotWeight * 0.50 + gallopWeight * 0.36
            dutyFront = duty
            dutyHind = duty
            let sh = walkWeight * 0.132 + trotWeight * 0.160 + gallopWeight * 0.180
            strideHalfFront = sh
            strideHalfHind = sh
            let lf = walkWeight * 0.062 + trotWeight * 0.088 + gallopWeight * 0.112
            liftFront = lf
            liftHind = lf

            // Lateral-sequence walk (LH 0.00 -> LF 0.25 -> RH 0.50 -> RF 0.75)
            // -> Diagonal trot (LH 0.00, RF 0.98, RH 0.50, LF 0.48)
            // -> Asymmetric rotary gallop (LH 0.00, RH 0.16, LF 0.56, RF 0.72)
            let offLH: Float = 0.00
            let offLF = walkWeight * 0.25 + trotWeight * 0.48 + gallopWeight * 0.56
            let offRH = walkWeight * 0.50 + trotWeight * 0.50 + gallopWeight * 0.16
            let offRF = walkWeight * 0.75 + trotWeight * 0.98 + gallopWeight * 0.72
            offsets = (offLF, offRF, offLH, offRH)

            if dt > 0 && speed > 0.001 {
                let cycleDist = (2.0 * sh * size) / max(0.20, duty)
                state.cycle += (speed * dt / max(0.05, cycleDist)) * tau
            }
        } else if isCat {
            // Feline locomotion: silky low-slung lateral-sequence walk (high duty ~0.70, minimal lift),
            // transitioning smoothly into a light cat trot and agile rotary canter/gallop when fleeing.
            let vFroude = speed / sqrt(max(0.20, size / 0.56))
            trotWeight = smooth(1.25, 1.65, vFroude) * (1.0 - smooth(1.92, 2.35, vFroude))
            gallopWeight = smooth(1.92, 2.35, vFroude)
            let walkWeight = max(0, 1.0 - trotWeight - gallopWeight)

            let duty = walkWeight * 0.70 + trotWeight * 0.54 + gallopWeight * 0.36
            dutyFront = duty
            dutyHind = duty
            let sh = walkWeight * 0.124 + trotWeight * 0.148 + gallopWeight * 0.172
            strideHalfFront = sh
            strideHalfHind = sh
            let lf = walkWeight * 0.036 + trotWeight * 0.052 + gallopWeight * 0.084
            liftFront = lf
            liftHind = lf

            let offLH: Float = 0.00
            let offLF = walkWeight * 0.25 + trotWeight * 0.46 + gallopWeight * 0.56
            let offRH = walkWeight * 0.50 + trotWeight * 0.50 + gallopWeight * 0.17
            let offRF = walkWeight * 0.75 + trotWeight * 0.96 + gallopWeight * 0.73
            offsets = (offLF, offRF, offLH, offRH)

            if dt > 0 && speed > 0.001 {
                let cycleDist = (2.0 * sh * size) / max(0.20, duty)
                state.cycle += (speed * dt / max(0.05, cycleDist)) * tau
            }
        } else if isFox {
            // Red Fox canid locomotion: poised lateral-sequence walk -> brisk level single-track trot -> swift chase gallop.
            let vFroude = speed / sqrt(max(0.24, size / 0.715))
            trotWeight = smooth(0.78, 1.12, vFroude) * (1.0 - smooth(1.62, 1.95, vFroude))
            gallopWeight = smooth(1.62, 1.95, vFroude)
            let walkWeight = max(0, 1.0 - trotWeight - gallopWeight)

            let duty = walkWeight * 0.67 + trotWeight * 0.50 + gallopWeight * 0.35
            dutyFront = duty
            dutyHind = duty
            let sh = walkWeight * 0.135 + trotWeight * 0.172 + gallopWeight * 0.188
            strideHalfFront = sh
            strideHalfHind = sh
            let lf = walkWeight * 0.055 + trotWeight * 0.078 + gallopWeight * 0.106
            liftFront = lf
            liftHind = lf

            let offLH: Float = 0.00
            let offLF = walkWeight * 0.25 + trotWeight * 0.49 + gallopWeight * 0.56
            let offRH = walkWeight * 0.50 + trotWeight * 0.50 + gallopWeight * 0.16
            let offRF = walkWeight * 0.75 + trotWeight * 0.99 + gallopWeight * 0.72
            offsets = (offLF, offRF, offLH, offRH)

            if dt > 0 && speed > 0.001 {
                let cycleDist = (2.0 * sh * size) / max(0.20, duty)
                state.cycle += (speed * dt / max(0.05, cycleDist)) * tau
            }
        } else {
            // Japanese Hare: true half-bound / hopping gait!
            // Both hind legs push off almost synchronously (0.00, 0.03), followed by airborne
            // suspension, staggered forelimb touchdown (0.55, 0.63), and hind gather.
            let flee = smooth(1.05, 1.45, speed)
            dutyHind = 0.34 - 0.06 * flee
            dutyFront = 0.28 - 0.05 * flee
            strideHalfHind = 0.205 + 0.018 * flee
            // Match forelimb stance distance so forepaws also move at exact -speed during contact:
            // (2 * strideHalfFront / dutyFront) == (2 * strideHalfHind / dutyHind)
            strideHalfFront = strideHalfHind * (dutyFront / dutyHind)
            liftHind = 0.095 + 0.035 * flee
            liftFront = 0.105 + 0.035 * flee
            offsets = (lf: 0.55, rf: 0.63, lh: 0.00, rh: 0.035)

            if dt > 0 && speed > 0.001 {
                let cycleDist = (2.0 * strideHalfHind * size) / max(0.20, dutyHind)
                state.cycle += (speed * dt / max(0.05, cycleDist)) * tau
            }
        }

        let cycleTurn = state.cycle / tau // continuous cycle count
        let cycleU = cycleTurn - floor(cycleTurn)

        // Sample all 4 feet
        let fLF = sampleFoot(u: cycleTurn - offsets.lf, duty: dutyFront, strideHalf: strideHalfFront, lift: liftFront, drive: drive)
        let fRF = sampleFoot(u: cycleTurn - offsets.rf, duty: dutyFront, strideHalf: strideHalfFront, lift: liftFront, drive: drive)
        let fLH = sampleFoot(u: cycleTurn - offsets.lh, duty: dutyHind, strideHalf: strideHalfHind, lift: liftHind, drive: drive)
        let fRH = sampleFoot(u: cycleTurn - offsets.rh, duty: dutyHind, strideHalf: strideHalfHind, lift: liftHind, drive: drive)

        // Feeding / drinking factor
        let feeding = eat * (1.0 - drive)

        // --- Spine & Pelvis Biomechanics ---
        var pelvisPos = bones[QuadBone.pelvis.rawValue].head
        var pelvisPitch: Float = 0
        var pelvisRoll: Float = 0
        var pelvisYaw: Float = 0
        var lumbarPitch: Float = 0
        var lumbarRoll: Float = 0
        var lumbarYaw: Float = 0
        var thoraxPitch: Float = 0
        var thoraxRoll: Float = 0
        var thoraxYaw: Float = 0
        var hareAirLift: Float = 0
        var hareCrouch: Float = 0

        if isDog {
            // Terrain slope alignment between hind and front paw contacts
            let gF = 0.5 * (groundYBind(bones[QuadBone.frontPawL.rawValue].tail) + groundYBind(bones[QuadBone.frontPawR.rawValue].tail))
            let gH = 0.5 * (groundYBind(bones[QuadBone.hindPawL.rawValue].tail) + groundYBind(bones[QuadBone.hindPawR.rawValue].tail))
            let spanZ = max(0.30, bones[QuadBone.frontPawL.rawValue].tail.z - bones[QuadBone.hindPawL.rawValue].tail.z)
            let slopePitch = atan2(gH - gF, spanZ) // positive pitches front down when going downhill
            let avgGround = 0.5 * (gF + gH)

            // Natural gait vertical bounce (double frequency in walk/trot, single bounding arc in gallop)
            let walkBob = -0.008 * cos(state.cycle * 2.0) * (1.0 - gallopWeight)
            // Load the hind legs before take-off, allowing the toes to
            // remain in contact through the last part of extension.
            let gallopArc = (0.026 * sin(state.cycle - 0.5) - 0.009) * gallopWeight
            let breath = 0.0022 * sin(t * 2.6 + Float(identity & 63)) * (1.0 - drive * 0.5)
            pelvisPos.y += avgGround + (walkBob + gallopArc) * drive + breath

            // Lateral weight shift & roll toward supporting limb (replaces old snake horizontal wave!)
            let hindBalance = (fLH.grounded ? 1.0 as Float : 0.0) - (fRH.grounded ? 1.0 as Float : 0.0)
            let frontBalance = (fLF.grounded ? 1.0 as Float : 0.0) - (fRF.grounded ? 1.0 as Float : 0.0)
            let walkScale = (1.0 - gallopWeight * 0.6) * drive
            pelvisPos.x += 0.006 * sin(state.cycle) * walkScale
            pelvisRoll = (-0.032 * sin(state.cycle) - 0.012 * hindBalance) * walkScale
            thoraxRoll = (0.026 * sin(state.cycle + Float.pi * 0.5) - 0.014 * frontBalance) * walkScale
            lumbarRoll = -pelvisRoll * 0.45

            // Subtle pelvic/thoracic yaw with hind/front stride (anatomical hip/shoulder protraction)
            pelvisYaw = (fLH.zOffset - fRH.zOffset) * 0.14
            thoraxYaw = (fLF.zOffset - fRF.zOffset) * 0.12 + max(-0.22, min(0.22, state.turnRate * 0.10))
            lumbarYaw = (thoraxYaw - pelvisYaw) * 0.35

            // Sagittal spine flexion/extension: subtle in walk/trot, expressive gather/stretch in gallop
            let gallopFlex = sin(state.cycle + 0.9) * gallopWeight * drive
            pelvisPitch = slopePitch * 0.75 + (0.025 * sin(state.cycle * 2.0) * (1.0 - gallopWeight) * drive) + 0.11 * gallopFlex
            lumbarPitch = -0.15 * gallopFlex + 0.02 * cos(state.cycle * 2.0) * (1.0 - gallopWeight) * drive
            thoraxPitch = slopePitch * 0.25 - 0.08 * gallopFlex

            // Drinking / foraging posture adjustments (skeletal bow & rim clearance!)
            if feeding > 0.001 {
                let muzzle: Float = 0.62
                let back = feeding * max(0, 0.101 - (muzzle - 0.396) * bodySize)
                // Small puppies reaching up for a high bowl shift weight cleanly back onto hind legs;
                // adults leaning down to a low bowl bow their shoulders smoothly forward-down.
                if let wh = waterHeight {
                    let highBowl = smooth(0.055, 0.125, wh)
                    let shiftBack = (back / max(0.25, size)) * (0.65 + 0.65 * highBowl)
                    let targetYBind = wh / max(0.20, size)
                    let bowAmount = smooth(0.36, 0.05, targetYBind) * feeding
                    pelvisPos.z += (0.030 * bowAmount * (1.0 - highBowl)) - min(0.085, shiftBack)
                    pelvisPos.y -= 0.022 * bowAmount
                    thoraxPitch += 0.24 * bowAmount
                    lumbarPitch += 0.11 * bowAmount
                } else {
                    // Ground foraging
                    pelvisPos.y -= 0.020 * feeding
                    thoraxPitch += 0.22 * feeding
                    lumbarPitch += 0.09 * feeding
                }
            }
        } else if isCat {
            // Feline spine: stealthy low-slung carriage with ultra-low vertical oscillation (eliminates bounce!)
            let gF = 0.5 * (groundYBind(bones[QuadBone.frontPawL.rawValue].tail) + groundYBind(bones[QuadBone.frontPawR.rawValue].tail))
            let gH = 0.5 * (groundYBind(bones[QuadBone.hindPawL.rawValue].tail) + groundYBind(bones[QuadBone.hindPawR.rawValue].tail))
            let spanZ = max(0.28, bones[QuadBone.frontPawL.rawValue].tail.z - bones[QuadBone.hindPawL.rawValue].tail.z)
            let slopePitch = atan2(gH - gF, spanZ)
            let avgGround = 0.5 * (gF + gH)

            let stealthDrop = -0.010 * drive * (1.0 - gallopWeight)
            let walkBob = -0.0024 * cos(state.cycle * 2.0) * (1.0 - gallopWeight)
            let gallopArc = 0.026 * sin(state.cycle - 0.5) * gallopWeight
            let breath = 0.0018 * sin(t * 2.4 + Float(identity & 63)) * (1.0 - drive * 0.5)
            pelvisPos.y += avgGround + stealthDrop + (walkBob + gallopArc) * drive + breath

            let hindBalance = (fLH.grounded ? 1.0 as Float : 0.0) - (fRH.grounded ? 1.0 as Float : 0.0)
            let frontBalance = (fLF.grounded ? 1.0 as Float : 0.0) - (fRF.grounded ? 1.0 as Float : 0.0)
            let walkScale = (1.0 - gallopWeight * 0.6) * drive
            pelvisPos.x += 0.0035 * sin(state.cycle) * walkScale
            pelvisRoll = (-0.018 * sin(state.cycle) - 0.006 * hindBalance) * walkScale
            thoraxRoll = (0.015 * sin(state.cycle + Float.pi * 0.5) - 0.007 * frontBalance) * walkScale
            lumbarRoll = -pelvisRoll * 0.50

            // Supple feline hip/shoulder protraction yaw
            pelvisYaw = (fLH.zOffset - fRH.zOffset) * 0.16
            thoraxYaw = (fLF.zOffset - fRF.zOffset) * 0.14 + max(-0.24, min(0.24, state.turnRate * 0.12))
            lumbarYaw = (thoraxYaw - pelvisYaw) * 0.42

            // Level spine during walk/trot, supple arch/extension during canter/gallop
            let gallopFlex = sin(state.cycle + 0.85) * gallopWeight * drive
            pelvisPitch = slopePitch * 0.75 + (0.010 * sin(state.cycle * 2.0) * (1.0 - gallopWeight) * drive) + 0.13 * gallopFlex
            lumbarPitch = -0.18 * gallopFlex + 0.008 * cos(state.cycle * 2.0) * (1.0 - gallopWeight) * drive
            thoraxPitch = slopePitch * 0.25 - 0.09 * gallopFlex

            // Feline drinking & foraging posture (kitten tall-bowl rim clearance + adult smooth bow)
            if feeding > 0.001 {
                let muzzle: Float = 0.55
                let back = feeding * max(0, 0.101 - (muzzle - 0.396) * bodySize)
                if let wh = waterHeight {
                    let highBowl = smooth(0.055, 0.125, wh)
                    let shiftBack = (back / max(0.22, size)) * (0.70 + 0.70 * highBowl)
                    let targetYBind = wh / max(0.18, size)
                    let bowAmount = smooth(0.32, 0.04, targetYBind) * feeding
                    let highRim = smooth(0.20, 0.35, targetYBind) * feeding
                    pelvisPos.z += (0.026 * bowAmount * (1.0 - highBowl)) - min(0.115, shiftBack)
                    pelvisPos.y += -0.018 * bowAmount + 0.024 * highRim
                    lumbarPitch += 0.10 * bowAmount - 0.14 * highRim
                    thoraxPitch += 0.22 * bowAmount - 0.22 * highRim
                } else {
                    pelvisPos.y -= 0.018 * feeding
                    thoraxPitch += 0.20 * feeding
                    lumbarPitch += 0.08 * feeding
                }
            }
        } else if isFox {
            // Red Fox spine: crisp level canid topline in walk/trot, athletic stretch/gather in chase gallop
            let gF = 0.5 * (groundYBind(bones[QuadBone.frontPawL.rawValue].tail) + groundYBind(bones[QuadBone.frontPawR.rawValue].tail))
            let gH = 0.5 * (groundYBind(bones[QuadBone.hindPawL.rawValue].tail) + groundYBind(bones[QuadBone.hindPawR.rawValue].tail))
            let spanZ = max(0.30, bones[QuadBone.frontPawL.rawValue].tail.z - bones[QuadBone.hindPawL.rawValue].tail.z)
            let slopePitch = atan2(gH - gF, spanZ)
            let avgGround = 0.5 * (gF + gH)

            let walkBob = -0.0065 * cos(state.cycle * 2.0) * (1.0 - gallopWeight)
            let gallopArc = 0.036 * sin(state.cycle - 0.45) * gallopWeight
            let breath = 0.0020 * sin(t * 2.8 + Float(identity & 63)) * (1.0 - drive * 0.5)
            pelvisPos.y += avgGround + (walkBob + gallopArc) * drive + breath

            let hindBalance = (fLH.grounded ? 1.0 as Float : 0.0) - (fRH.grounded ? 1.0 as Float : 0.0)
            let frontBalance = (fLF.grounded ? 1.0 as Float : 0.0) - (fRF.grounded ? 1.0 as Float : 0.0)
            let walkScale = (1.0 - gallopWeight * 0.6) * drive
            pelvisPos.x += 0.005 * sin(state.cycle) * walkScale
            pelvisRoll = (-0.024 * sin(state.cycle) - 0.010 * hindBalance) * walkScale
            thoraxRoll = (0.022 * sin(state.cycle + Float.pi * 0.5) - 0.012 * frontBalance) * walkScale
            lumbarRoll = -pelvisRoll * 0.45

            pelvisYaw = (fLH.zOffset - fRH.zOffset) * 0.13
            thoraxYaw = (fLF.zOffset - fRF.zOffset) * 0.11 + max(-0.24, min(0.24, state.turnRate * 0.12))
            lumbarYaw = (thoraxYaw - pelvisYaw) * 0.35

            let gallopFlex = sin(state.cycle + 0.9) * gallopWeight * drive
            pelvisPitch = slopePitch * 0.75 + (0.018 * sin(state.cycle * 2.0) * (1.0 - gallopWeight) * drive) + 0.13 * gallopFlex
            lumbarPitch = -0.17 * gallopFlex + 0.014 * cos(state.cycle * 2.0) * (1.0 - gallopWeight) * drive
            thoraxPitch = slopePitch * 0.25 - 0.09 * gallopFlex

            if feeding > 0.001 {
                pelvisPos.y -= 0.022 * feeding
                thoraxPitch += 0.24 * feeding
                lumbarPitch += 0.10 * feeding
            }
        } else if isHare {
            let gF = 0.5 * (groundYBind(bones[QuadBone.frontPawL.rawValue].tail) + groundYBind(bones[QuadBone.frontPawR.rawValue].tail))
            let gH = 0.5 * (groundYBind(bones[QuadBone.hindPawL.rawValue].tail) + groundYBind(bones[QuadBone.hindPawR.rawValue].tail))
            let spanZ = max(0.25, bones[QuadBone.frontPawL.rawValue].tail.z - bones[QuadBone.hindPawL.rawValue].tail.z)
            let slopePitch = atan2(gH - gF, spanZ)
            let avgGround = 0.5 * (gF + gH)

            // True parabolic airborne hop synchronized to hind push-off [0..dutyHind] -> flight -> forelimb landing [0.55..0.85]
            let flee = smooth(1.05, 1.45, speed)
            let flightStart = dutyHind + offsets.rh
            let flightEnd = offsets.lf
            let inFlight: Float
            if cycleU >= flightStart && cycleU <= flightEnd {
                let s = (cycleU - flightStart) / max(0.05, flightEnd - flightStart)
                inFlight = 4.0 * s * (1.0 - s) // exact parabola peaking at 1.0
            } else {
                inFlight = 0
            }
            // The per-cycle travel and speed set the duration. For a
            // ballistic arc the height is g*duration²/8, in bind units.
            let interval=(flightEnd-flightStart)*2*strideHalfHind*size/(dutyHind*max(0.20,speed))
            let hopAmp = min(0.126+0.075*flee,1.22625*interval*interval/max(0.1,size))
            hareAirLift = inFlight * hopAmp * drive

            // Cozy crouched hare rest posture when stationary (wildcoat bind pose is already crouched)
            hareCrouch = (1.0 - drive)
            let breath = 0.0025 * sin(t * 3.1 + Float(identity & 63)) * (1.0 - drive * 0.5)
            // During push-off/gather pelvis dips slightly before launching upward
            let coilDip = -0.020 * sin(Float.pi * sat(cycleU / max(0.1, dutyHind))) * drive
            pelvisPos.y += avgGround + hareAirLift + coilDip - 0.006 * hareCrouch + breath

            // Characteristic lagomorph spine flexion (deeply rounded gather) & extension (stretched flight)
            // Extend during push-off and bring the shoulders down to meet
            // the first planted forepaw. The back rounds during recovery.
            let extendPhase = sin((cycleU - 0.016) * tau)
            let flexDrive = extendPhase * drive
            // Positive pitch rotates +z toward -y (nose down); negative pitches nose up!
            // At launch (u ~ 0.20), pelvis pitches nose-up (-), lumbar opens (-);
            // at forelimb landing/gather (u ~ 0.72), pelvis tucks under (+), lumbar rounds (+)
            pelvisPitch = slopePitch * 0.7 + (-0.22 * flexDrive) + 0.04 * hareCrouch
            lumbarPitch = (-0.26 * flexDrive) + 0.05 * hareCrouch
            thoraxPitch = slopePitch * 0.3 + (0.14 * flexDrive) - 0.04 * hareCrouch + 0.18 * feeding

            pelvisRoll = 0.015 * sin(state.cycle) * drive
            thoraxYaw = max(-0.24, min(0.24, state.turnRate * 0.12))
            lumbarYaw = thoraxYaw * 0.4
        }

        // Allocate 28-bone pose arrays
        var rot = Array(repeating: matrix_identity_float3x3, count: QuadBone.count)
        var pos = Array(repeating: V.zero, count: QuadBone.count)
        var tip = Array(repeating: V.zero, count: QuadBone.count)

        // Forward kinematics along spine: pelvis -> lumbar -> thorax
        let rPelvis = rotY(pelvisYaw) * rotX(pelvisPitch) * rotZ(pelvisRoll)
        rot[QuadBone.pelvis.rawValue] = rPelvis
        pos[QuadBone.pelvis.rawValue] = pelvisPos
        tip[QuadBone.pelvis.rawValue] = pelvisPos + rPelvis * (bones[QuadBone.pelvis.rawValue].tail - bones[QuadBone.pelvis.rawValue].head)

        let rLumbar = rPelvis * rotY(lumbarYaw) * rotX(lumbarPitch) * rotZ(lumbarRoll)
        let lumbarPos = tip[QuadBone.pelvis.rawValue]
        rot[QuadBone.lumbar.rawValue] = rLumbar
        pos[QuadBone.lumbar.rawValue] = lumbarPos
        tip[QuadBone.lumbar.rawValue] = lumbarPos + rLumbar * (bones[QuadBone.lumbar.rawValue].tail - bones[QuadBone.lumbar.rawValue].head)

        let rThorax = rLumbar * rotY(thoraxYaw) * rotX(thoraxPitch) * rotZ(thoraxRoll)
        let thoraxPos = tip[QuadBone.lumbar.rawValue]
        rot[QuadBone.thorax.rawValue] = rThorax
        pos[QuadBone.thorax.rawValue] = thoraxPos
        tip[QuadBone.thorax.rawValue] = thoraxPos + rThorax * (bones[QuadBone.thorax.rawValue].tail - bones[QuadBone.thorax.rawValue].head)

        // --- Neck & Head (Spatial Stabilization + Natural Glances + Exact Drinking IK) ---
        let neckBasePos = tip[QuadBone.thorax.rawValue]
        let bindHead = bones[QuadBone.head.rawValue].head
        let bindNeckLo = bones[QuadBone.neckLower.rawValue]
        let bindNeckHi = bones[QuadBone.neckUpper.rawValue]

        // Natural episodic look (replaces mechanical endless sine waves!)
        let lookPeriod: Float = isPet ? (isCat ? 4.3 : 3.8) : (isFox ? 3.2 : 2.9)
        let lookAmp: Float = isPet ? (isCat ? 0.15 : 0.14) : (isFox ? 0.18 : 0.22)
        let lookYawIdle = episodicLook(t, identity + 17, lookPeriod, lookAmp) * (1.0 - drive * 0.75) * (1.0 - feeding)
        let lookYawTurn = max(-0.35, min(0.35, state.turnRate * 0.22)) * drive
        let headYaw = lookYawIdle + lookYawTurn

        let headPos: V
        let headRot: simd_float3x3

        if isPet {
            let phase = Float(identity & 127) * 0.9314
            let lift: Float = 0.19 * skull.young * smooth(0.072, 0.130, waterHeight ?? 0)
            let idleNod = episodicLook(t, identity + 73, isCat ? 4.8 : 4.4, isCat ? 0.035 : 0.045) * (1.0 - feeding) * (1.0 - drive * 0.6)
            let sipMicro: Float = feeding > 0.5 ? 0.012 * sin(t * 3.0 + phase) * (1.0 - feeding * 0.5) : 0
            // Subtle natural head pitch nod during gallop (vestibulocollic reflex still stabilizes strongly)
            let gallopHeadNod = (pelvisPitch + lumbarPitch + thoraxPitch) * (isCat ? 0.22 : 0.28) * gallopWeight * (1.0 - feeding)
            let pitchAngle = feeding * (0.51 + lift) + idleNod + sipMicro + gallopHeadNod
            let tilt = rotY(headYaw) * rotX(pitchAngle)

            // Default FK head position from thorax, stabilized in space
            // Cats have extraordinary vestibulocollic stabilization (~86% vertical damping, sleek poised head)
            let fkHeadPos = neckBasePos + rThorax * (bindHead - bindNeckLo.head)
            let bindDeltaY = fkHeadPos.y - bindHead.y
            let dampY: Float = isCat ? 0.86 : 0.68
            let dampX: Float = isCat ? 0.35 : 0.55
            let prowlHeadDrop: Float = isCat ? (-0.010 * drive * (1.0 - gallopWeight) * (1.0 - feeding)) : 0
            var desiredHead = V(
                fkHeadPos.x * dampX,
                bindHead.y + prowlHeadDrop + bindDeltaY * (1.0 - dampY * drive * (1.0 - gallopWeight * 0.5)),
                fkHeadPos.z
            )

            // Ground foraging or water bowl drinking target
            let lowerLip = skull.lowerLip
            if let wh = waterHeight, feeding > 0.001 {
                let lip = tilt * lowerLip
                let clearance: Float = isCat ? 0.016 : 0.018
                let muzzle: Float = isCat ? 0.55 : 0.62
                let targetY = (wh + clearance + 0.002 * sin(24 * t)) / size - lip.y
                let targetZ = muzzle / coat.size - lip.z
                desiredHead.y += (targetY - desiredHead.y) * feeding
                desiredHead.z += (targetZ - desiredHead.z) * feeding
                desiredHead.x *= (1.0 - feeding)
            } else if feeding > 0.001 {
                let forageHead = bindHead + V(0, -(bindHead.y - 0.194), 0.117)
                desiredHead += (forageHead - desiredHead) * feeding
            }

            headPos = desiredHead
            headRot = tilt
        } else if isFox {
            // Fox head: alert, poised vulpine gaze with crisp trot stabilization & smooth ground dip when foraging/preying
            let idlePitch = episodicLook(t, identity + 59, 3.6, 0.06) * (1.0 - drive * 0.6) * (1.0 - feeding)
            let gallopHeadNod = (pelvisPitch + lumbarPitch + thoraxPitch) * 0.25 * gallopWeight * (1.0 - feeding)
            let foragePitch = feeding * 0.64
            let tilt = rotY(headYaw) * rotX(idlePitch + gallopHeadNod + foragePitch)

            let fkHeadPos = neckBasePos + rThorax * (bindHead - bindNeckLo.head)
            let bindDeltaY = fkHeadPos.y - bindHead.y
            var desiredHead = V(
                fkHeadPos.x * 0.45,
                bindHead.y + bindDeltaY * (1.0 - 0.76 * drive * (1.0 - gallopWeight * 0.5)),
                fkHeadPos.z
            )
            if feeding > 0.001 {
                let gHead = groundYBind(V(0, 0, 0.42))
                let foragePos = V(0, gHead + 0.175, bindHead.z + 0.115)
                desiredHead += (foragePos - desiredHead) * feeding
            }
            headPos = desiredHead
            headRot = tilt
        } else {
            // Hare head: alert high carriage at rest, spatially stabilized during hops, dips low when grazing
            let idlePitch = episodicLook(t, identity + 51, 3.3, 0.08) * (1.0 - drive) * (1.0 - feeding)
            let hopHeadPitch = -0.10 * sin(state.cycle - 0.4) * drive
            let grazePitch = feeding * 0.72
            let tilt = rotY(headYaw) * rotX(idlePitch + hopHeadPitch + grazePitch)

            let fkHeadPos = neckBasePos + rThorax * (bindHead - bindNeckLo.head)
            var desiredHead = fkHeadPos
            // Spatial stabilization during hop flight
            desiredHead.y -= hareAirLift * 0.18
            if feeding > 0.001 {
                let gHead = groundYBind(V(0, 0, 0.34))
                let grazePos = V(0, gHead + 0.125, bindHead.z + 0.095)
                desiredHead += (grazePos - desiredHead) * feeding
            }
            headPos = desiredHead
            headRot = tilt
        }

        // Solve 2-segment cervical chain (neckLower -> neckUpper -> head) seamlessly from neckBasePos to headPos.
        // Uses exact 2-bone length preservation when within bind reach, and smooth uniform axial distribution
        // when extending deeply during drinking so the neck joins thorax and skull with zero kink or tear.
        let neckChord = headPos - neckBasePos
        let neckDist = max(0.02, simd_length(neckChord))
        let l1 = bindNeckLo.length, l2 = bindNeckHi.length
        let neckMax = (l1 + l2) * 0.996
        let catHighRim: Float = (isCat && waterHeight != nil) ? smooth(0.20, 0.35, waterHeight! / max(0.18, size)) * feeding : 0
        let neckMid: V
        if neckDist < neckMax {
            let ik = solve2BoneIK(root: neckBasePos, target: headPos, l1: l1, l2: l2, pole: up)
            neckMid = ik.mid + up * (0.025 * catHighRim)
        } else {
            let frac = l1 / max(1e-5, l1 + l2)
            neckMid = neckBasePos + neckChord * frac + up * (0.010 * feeding + 0.060 * catHighRim)
        }
        let neckLat = normalize(rThorax * east * 0.5 + headRot * east * 0.5)

        func stretchAlongAxis(_ r: simd_float3x3, _ axis: V, _ scale: Float) -> simd_float3x3 {
            let s = max(0.85, min(1.38, scale))
            if abs(s - 1.0) < 0.002 { return r }
            let a = normalize(axis)
            let k = s - 1.0
            let stretch = simd_float3x3(columns: (
                V(1 + k * a.x * a.x, k * a.y * a.x, k * a.z * a.x),
                V(k * a.x * a.y, 1 + k * a.y * a.y, k * a.z * a.y),
                V(k * a.x * a.z, k * a.y * a.z, 1 + k * a.z * a.z)
            ))
            return stretch * r
        }

        let seg1 = neckMid - neckBasePos
        let seg2 = headPos - neckMid
        let rNeckLoBase = boneRotation(bindNeckLo.dir, seg1, east, neckLat)
        let rNeckHiBase = boneRotation(bindNeckHi.dir, seg2, east, neckLat)
        let rNeckLo = stretchAlongAxis(rNeckLoBase, seg1, simd_length(seg1) / max(1e-5, l1))
        let rNeckHi = stretchAlongAxis(rNeckHiBase, seg2, simd_length(seg2) / max(1e-5, l2))

        rot[QuadBone.neckLower.rawValue] = rNeckLo
        pos[QuadBone.neckLower.rawValue] = neckBasePos
        tip[QuadBone.neckLower.rawValue] = neckMid

        rot[QuadBone.neckUpper.rawValue] = rNeckHi
        pos[QuadBone.neckUpper.rawValue] = neckMid
        tip[QuadBone.neckUpper.rawValue] = headPos

        rot[QuadBone.head.rawValue] = headRot
        pos[QuadBone.head.rawValue] = headPos
        tip[QuadBone.head.rawValue] = headPos + headRot * (bones[QuadBone.head.rawValue].tail - bindHead)

        // --- Ears (Attached to Head Bone, Alert Natural Movement + Puppy/Kitten Skull Tracking) ---
        for (earIdx, s) in [(QuadBone.earL.rawValue, 1.0 as Float), (QuadBone.earR.rawValue, -1.0 as Float)] {
            let bEar = bones[earIdx]
            let localBind = bEar.head - bindHead
            let localScaled = isPet ? skull.local(localBind) : localBind
            let earPos = headPos + headRot * localScaled
            let earRotLocal: simd_float3x3
            if isPet {
                let twitch = episodicLook(t, identity + (s > 0 ? 101 : 211), isCat ? 2.5 : 2.7, isCat ? 0.12 : 0.10) * (1.0 - feeding * 0.7)
                let flick = pow(max(0, sin(t * (isCat ? 2.4 : 2.1) + Float(identity & 63) + (s > 0 ? 0 : 1.7))), 28) * 0.16
                let earPitch = -(isCat ? 0.08 : 0.06) * drive + 0.08 * feeding - flick
                let earRoll = s * (0.04 * drive - twitch * 0.5 - flick * 0.6)
                let earYaw = s * (twitch - 0.08 * feeding)
                earRotLocal = rotY(earYaw) * rotX(earPitch) * rotZ(earRoll)
            } else if isFox {
                // Fox ears: tall alert triangular radar ears, subtly scanning and sweeping back during chase gallop
                let scanYaw = episodicLook(t, identity + (s > 0 ? 127 : 251), 2.4, 0.20) * (1.0 - gallopWeight * 0.7)
                let flick = pow(max(0, sin(t * 2.3 + Float(identity & 63) + (s > 0 ? 0 : 1.9))), 28) * 0.14
                let earPitch = -0.18 * gallopWeight * drive - 0.05 * drive + 0.10 * feeding - flick
                let earRoll = -s * (0.07 * gallopWeight * drive + flick * 0.4)
                earRotLocal = rotY(scanYaw) * rotX(earPitch) * rotZ(earRoll)
            } else {
                // Hare ears: upright & gently scanning when alert/resting; swept back smoothly when fleeing!
                let flee = smooth(1.0, 1.45, speed)
                let scanYaw = episodicLook(t, identity + (s > 0 ? 131 : 257), 2.2, 0.24) * (1.0 - flee)
                let scanPitch = episodicLook(t, identity + (s > 0 ? 149 : 269), 2.9, 0.12) * (1.0 - flee)
                // Negative X rotation tilts +y toward -z (sweeping ears back cleanly!)
                let earPitch = -0.44 * flee - 0.12 * drive + 0.18 * feeding + scanPitch
                let earRoll = -s * (0.14 * flee - 0.04 * hareCrouch)
                earRotLocal = rotY(scanYaw) * rotX(earPitch) * rotZ(earRoll)
            }
            let rEar = headRot * earRotLocal
            rot[earIdx] = rEar
            pos[earIdx] = earPos
            tip[earIdx] = earPos + rEar * (bEar.tail - bEar.head)
        }

        // --- Forelimbs (Scapula Swing + Exact 2-Bone IK + Paw Pitch) ---
        let bodyFwd = normalize(V(rThorax[2].x, 0, rThorax[2].z))
        let bodyLat = normalize(V(rThorax[0].x, 0, rThorax[0].z))
        var pawWorld = Array(repeating: V.zero, count: 4)
        var pawGrounded = Array(repeating: true, count: 4)

        let foreSpecs: [(Int, Int, Int, Int, FootSample, Int)] = [
            (QuadBone.scapulaL.rawValue, QuadBone.humerusL.rawValue, QuadBone.radiusL.rawValue, QuadBone.frontPawL.rawValue, fLF, 0),
            (QuadBone.scapulaR.rawValue, QuadBone.humerusR.rawValue, QuadBone.radiusR.rawValue, QuadBone.frontPawR.rawValue, fRF, 1),
        ]

        for (iScap, iHum, iRad, iPaw, fs, footSlot) in foreSpecs {
            let bScap = bones[iScap], bHum = bones[iHum], bRad = bones[iRad], bPaw = bones[iPaw]
            // Dorsal scapula origin rides on thorax
            var scapOrigin = thoraxPos + rThorax * (bScap.head - bones[QuadBone.thorax.rawValue].head)

            // Target paw pad position in bind space
            var padTarget = bPaw.tail
            padTarget.z += fs.zOffset
            // Cats and red foxes naturally single-track (narrow stance toward centerline during walk/trot)
            if isCat {
                padTarget.x *= (1.0 - 0.22 * drive * (1.0 - gallopWeight * 0.5))
            } else if isFox {
                padTarget.x *= (1.0 - 0.18 * drive * (1.0 - gallopWeight * 0.6))
            }
            let gY = groundYBind(padTarget)
            let sole = fittedSole(footSlot,fs.pawPitch,thoraxYaw,padTarget,gY)
            if isHare && !fs.grounded {
                // During hare airborne launch, forelegs tuck under chest, then reach forward for landing!
                let tuckPhase = sin(Float.pi * sat(fs.swingProgress))
                padTarget.y = gY + sole + hareAirLift + fs.yLift + 0.032 * tuckPhase * drive
            } else {
                padTarget.y = gY + sole + (fs.grounded ? 0 : fs.yLift)
            }

            // Scapula swing rotates around dorsal pivot proportionally to forelimb protraction/retraction
            let scapSwing = -fs.zOffset * (isDog ? 1.15 : isCat ? 1.28 : isFox ? 1.12 : 1.35)
            let rScap = rThorax * rotX(scapSwing)
            var shoulderPos = scapOrigin + rScap * (bScap.tail - bScap.head)

            // Compute wrist target from paw pad & paw pitch (preserving exact L_frontPaw)
            let rPawTarget = rotY(thoraxYaw * 0.5) * rotX(fs.pawPitch)
            let pawVecPosed = rPawTarget * (bPaw.tail - bPaw.head)
            let wristTarget = padTarget - pawVecPosed

            // The scapula slides against the rib cage as a forelimb bears
            // weight. Protract it toward the planted pad before solving
            // the elbow. Keep its orientation and length, soften touchdown.
            let miss = wristTarget-shoulderPos
            let span = length(miss)
            let reach = (bHum.length+bRad.length)*0.994
            let transition:Float = 0.014
            if span > reach-transition && drive > 0.02 {
                let e = span-reach
                let soft = e>transition ? e:(e+transition)*(e+transition)/(4*transition)
                let limit = bScap.length * (isHare ? 0.567 : 0.485)
                let shift = miss * (min(soft, limit) * smooth(0, 0.42, drive) / span)
                scapOrigin += shift
                shoulderPos += shift
            }

            // Solve exact 2-bone IK (shoulder -> elbow -> wrist), elbow bends BACKWARD (-bodyFwd)
            let ik = solve2BoneIK(root: shoulderPos, target: wristTarget,
                                  l1: bHum.length, l2: bRad.length, pole: -bodyFwd)
            let elbowPos = ik.mid
            let wristPos = ik.end
            let actualPad = wristPos + pawVecPosed

            rot[iScap] = boneRotation(bScap.dir, shoulderPos - scapOrigin, east, bodyLat)
            pos[iScap] = scapOrigin
            tip[iScap] = shoulderPos

            rot[iHum] = boneRotation(bHum.dir, elbowPos - shoulderPos, east, bodyLat)
            pos[iHum] = shoulderPos
            tip[iHum] = elbowPos

            rot[iRad] = boneRotation(bRad.dir, wristPos - elbowPos, east, bodyLat)
            pos[iRad] = elbowPos
            tip[iRad] = wristPos

            rot[iPaw] = boneRotation(bPaw.dir, actualPad - wristPos, east, bodyLat)
            pos[iPaw] = wristPos
            tip[iPaw] = actualPad

            pawWorld[footSlot] = base + (right * actualPad.x + up * actualPad.y + forward * actualPad.z) * size
            pawGrounded[footSlot] = fs.grounded
        }

        // --- Hindlimbs (3-Segment Z-Structure: Femur -> Tibia -> Metatarsus -> HindPaw) ---
        let pelvisFwd = normalize(V(rPelvis[2].x, 0, rPelvis[2].z))
        let pelvisLat = normalize(V(rPelvis[0].x, 0, rPelvis[0].z))

        let hindSpecs: [(Int, Int, Int, Int, FootSample, Int)] = [
            (QuadBone.femurL.rawValue, QuadBone.tibiaL.rawValue, QuadBone.metatarsusL.rawValue, QuadBone.hindPawL.rawValue, fLH, 2),
            (QuadBone.femurR.rawValue, QuadBone.tibiaR.rawValue, QuadBone.metatarsusR.rawValue, QuadBone.hindPawR.rawValue, fRH, 3),
        ]

        for (iFem, iTib, iMeta, iPaw, fs, footSlot) in hindSpecs {
            let bFem = bones[iFem], bTib = bones[iTib], bMeta = bones[iMeta], bPaw = bones[iPaw]
            let hipPos = pelvisPos + rPelvis * (bFem.head - bones[QuadBone.pelvis.rawValue].head)

            var padTarget = bPaw.tail
            padTarget.z += fs.zOffset
            if isCat {
                padTarget.x *= (1.0 - 0.22 * drive * (1.0 - gallopWeight * 0.5))
            } else if isFox {
                padTarget.x *= (1.0 - 0.18 * drive * (1.0 - gallopWeight * 0.6))
            }
            if isHare {
                // At rest crouch, hind feet rest slightly forward under the haunches; during hop they swing wide & clear
                padTarget.z += 0.025 * hareCrouch
                if !fs.grounded {
                    // Route the long feet to the outside of the shorter front legs.
                    let arc = sin(Float.pi * sat(fs.swingProgress))
                    padTarget.x += (footSlot == 2 ? 0.037 : -0.037) * drive * arc * arc
                }
            }
            let gY = groundYBind(padTarget)
            let hindPawPitch: Float
            if isHare && fs.grounded {
                // Flat plantigrade toes on ground until final launch push-off
                hindPawPitch = smooth(0.65, 1.0, fs.stanceProgress) * 0.42 * drive
            } else if isHare {
                hindPawPitch = fs.pawPitch + 0.12 * drive * smooth(0.78, 1.0, fs.swingProgress)
            } else {
                hindPawPitch = fs.pawPitch
            }
            let sole = fittedSole(footSlot,hindPawPitch,pelvisYaw,padTarget,gY)
            if isHare && !fs.grounded {
                // The whole pelvis has already left the ground. Keep the
                // toes underneath it during recovery, clear of both thighs.
                padTarget.y = gY + sole + hareAirLift + fs.yLift * 0.45
            } else {
                padTarget.y = gY + sole + (fs.grounded ? 0 : fs.yLift)
            }

            // Ankle (metatarsophalangeal joint) at exact L_hindPaw from toes
            let rHPawTarget = rotY(pelvisYaw * 0.5) * rotX(hindPawPitch)
            let hpawVecPosed = rHPawTarget * (bPaw.tail - bPaw.head)
            let ankleTarget = padTarget - hpawVecPosed

            // Metatarsus orientation (controls hock angle of the Z-structure!)
            // Direction from ankle UP-BACK toward hock in bind space
            let bindAnkleToHock = normalize(bMeta.head - bMeta.tail)
            let bindMetaAngle = atan2(-bindAnkleToHock.z, bindAnkleToHock.y) // > 0 when hock is behind ankle

            var desiredMetaAngle = bindMetaAngle
            if isDog {
                // Opens (decreases angle) during push-off; folds slightly more during mid-swing
                if fs.grounded {
                    desiredMetaAngle -= smooth(0.55, 1.0, fs.stanceProgress) * 0.28 * drive
                } else {
                    desiredMetaAngle += sin(Float.pi * sat(fs.swingProgress)) * 0.25 * drive
                }
            } else if isCat {
                // Supple feline metatarsus: smooth subtle push-off extension and gentle low-lift swing fold
                if fs.grounded {
                    desiredMetaAngle -= smooth(0.55, 1.0, fs.stanceProgress) * 0.22 * drive
                } else {
                    desiredMetaAngle += sin(Float.pi * sat(fs.swingProgress)) * 0.20 * drive
                }
            } else if isFox {
                // Upright athletic canid hindlimb: crisp vertical metatarsus & high hock, never collapsing into a cat crouch
                if fs.grounded {
                    desiredMetaAngle -= smooth(0.55, 1.0, fs.stanceProgress) * 0.24 * drive
                } else {
                    desiredMetaAngle += sin(Float.pi * sat(fs.swingProgress)) * 0.20 * drive
                }
            } else {
                // Hare Z-leg mechanics:
                // - Rest crouch: wildcoat metatarsus rests nearly flat (plantigrade bindMetaAngle)
                // - Launch push-off: unfolds dramatically into digitigrade thrust!
                // - Mid-air tuck: folds smoothly under belly
                let crouchAngle: Float = bindMetaAngle
                if drive < 0.01 {
                    desiredMetaAngle = crouchAngle
                } else if fs.grounded {
                    // Rapidly unfold from crouched landing to digitigrade launch (0.38 rad)
                    let unfold = smooth(0.15, 0.95, fs.stanceProgress)
                    desiredMetaAngle = (crouchAngle - (crouchAngle - 0.38) * unfold) * drive + crouchAngle * hareCrouch
                } else {
                    // Trail extended right after launch, then fold into tight mid-air tuck
                    let tuck = smooth(0.125, 0.82, fs.swingProgress)
                    desiredMetaAngle = crouchAngle - (crouchAngle - 0.38) * (1.0 - tuck) * drive
                }
            }

            // Construct desired ankle->hock unit vector in sagittal plane, then smoothly open toward hip if needed
            let toHip = hipPos - ankleTarget
            let distHipAnkle = max(0.05, simd_length(toHip))
            let dirToHip = toHip / distHipAnkle

            var metaDir = normalize(V(0, cos(desiredMetaAngle), -sin(desiredMetaAngle)))
            // Rotate slightly with pelvis yaw
            metaDir = normalize(rotY(pelvisYaw * 0.5) * metaDir)

            // The heel lies on a sphere around the ankle and within reach
            // of the upper leg. Select the nearest feasible point on the
            // intersection, preserving the chosen side of the bend.
            let maxUpper = (bFem.length + bTib.length) * 0.988
            let a = bMeta.length
            let h = distHipAnkle
            let required = min(1,(h*h+a*a-maxUpper*maxUpper)/(2*a*h))
            let alignment = dot(dirToHip,metaDir)
            if alignment < required {
                let lateral=metaDir-dirToHip*alignment
                let side = length_squared(lateral)>1e-9 ? normalize(lateral):-pelvisFwd
                metaDir = normalize(dirToHip*required+side*sqrt(max(0,1-required*required)))
            }
            var hockTarget = ankleTarget + metaDir * bMeta.length
            // Keep calcaneal hock strictly above terrain surface
            let hockGround = groundYBind(hockTarget)
            let minHockY = hockGround + (isHare ? 0.036 : isCat ? 0.038 : isFox ? 0.068 : 0.044)
            if hockTarget.y < minHockY {
                let dy = max(-bMeta.length*0.98,min(bMeta.length * 0.98, minHockY - ankleTarget.y))
                let dz = -sqrt(max(0, bMeta.length * bMeta.length - dy * dy))
                hockTarget = ankleTarget + V(0, dy, dz)
            }

            // Solve exact 2-bone IK (hip -> stifle -> hock), stifle bends FORWARD (+pelvisFwd)!
            let ik = solve2BoneIK(root: hipPos, target: hockTarget,
                                  l1: bFem.length, l2: bTib.length, pole: pelvisFwd)
            let stiflePos = ik.mid
            let hockPos = ik.end
            // Maintain exact metatarsus & hindPaw lengths from solved hockPos
            let axis = ankleTarget - hockPos
            let actualMetaDir = length_squared(axis)>1e-9 ? normalize(axis):-metaDir
            let actualAnkle = hockPos + actualMetaDir * bMeta.length
            let actualPad = actualAnkle + hpawVecPosed

            rot[iFem] = boneRotation(bFem.dir, stiflePos - hipPos, east, pelvisLat)
            pos[iFem] = hipPos
            tip[iFem] = stiflePos

            rot[iTib] = boneRotation(bTib.dir, hockPos - stiflePos, east, pelvisLat)
            pos[iTib] = stiflePos
            tip[iTib] = hockPos

            rot[iMeta] = boneRotation(bMeta.dir, actualAnkle - hockPos, east, pelvisLat)
            pos[iMeta] = hockPos
            tip[iMeta] = actualAnkle

            rot[iPaw] = boneRotation(bPaw.dir, actualPad - actualAnkle, east, pelvisLat)
            pos[iPaw] = actualAnkle
            tip[iPaw] = actualPad

            pawWorld[footSlot] = base + (right * actualPad.x + up * actualPad.y + forward * actualPad.z) * size
            pawGrounded[footSlot] = fs.grounded
        }

        // --- Tail Chain (Pelvis -> Tail0 -> Tail1 -> Tail2 -> Tail3 with Spring-Damper Lag) ---
        let wagTargetYaw: Float
        let wagTargetPitch: Float
        if isDog {
            // Natural gentle wag when walking/friendly, quiet relaxed sway at rest (not constant mechanical shear)
            let phase = Float(identity & 127) * 0.9314
            let wagEnvelope = 0.25 + 0.75 * drive
            let wagWave = sin(t * 4.2 + phase) * 0.14 * wagEnvelope + sin(state.cycle + 0.3) * 0.08 * drive
            wagTargetYaw = wagWave - state.turnRate * 0.18
            wagTargetPitch = -0.06 * drive + 0.08 * feeding - 0.10 * gallopWeight * drive
        } else if isCat {
            // Sinuous feline tail: high poised question-mark at rest, lowering smoothly with S-wave in walk/run
            let phase = Float(identity & 127) * 0.9314
            let sway = sin(t * 1.65 + phase) * (0.14 + 0.06 * drive) + sin(state.cycle + 0.5) * 0.05 * drive
            wagTargetYaw = sway - state.turnRate * 0.22
            // Negative rotX lowers the upright cat tail backward toward horizontal counterbalance
            wagTargetPitch = -0.14 * drive - 0.28 * gallopWeight * drive + 0.04 * sin(t * 1.2 + phase)
        } else if isFox {
            // Long bushy fox brush: trails sleekly behind, lifting slightly toward horizontal during energetic trot/gallop
            let phase = Float(identity & 127) * 0.9314
            wagTargetYaw = sin(t * 1.8 + phase) * 0.06 * (1.0 - drive * 0.4) - state.turnRate * 0.24
            // Positive rotX lifts -z tail upward toward horizontal
            wagTargetPitch = 0.10 * drive + 0.12 * gallopWeight * drive - 0.04 * feeding + 0.03 * sin(state.cycle - 0.4) * drive
        } else {
            wagTargetYaw = -state.turnRate * 0.12
            wagTargetPitch = -0.18 * sin(state.cycle - 0.5) * drive + 0.06 * hareCrouch
        }

        if dt > 0 {
            let stiffness: Float = isDog ? 36.0 : isCat ? 24.0 : isFox ? 28.0 : 48.0
            let damping: Float = isDog ? 8.5 : isCat ? 6.8 : isFox ? 7.5 : 10.5
            // At 4x in the saver a displayed frame can span 200 ms.
            // Bound each integration step so the tail doesn't overshoot.
            let steps=max(1,Int(ceil(dt*60-0.0001)))
            let interval=dt/Float(steps)
            for _ in 0..<steps {
                let accY = (wagTargetYaw - state.tailYaw) * stiffness - state.tailYawVel * damping
                state.tailYawVel += accY * interval
                state.tailYaw += state.tailYawVel * interval
                let accP = (wagTargetPitch - state.tailPitch) * stiffness - state.tailPitchVel * damping
                state.tailPitchVel += accP * interval
                state.tailPitch += state.tailPitchVel * interval
            }
        } else if !repeated {
            state.tailYaw = wagTargetYaw
            state.tailPitch = wagTargetPitch
        }

        let tailBones = [QuadBone.tail0.rawValue, QuadBone.tail1.rawValue, QuadBone.tail2.rawValue, QuadBone.tail3.rawValue]
        var parentRot = rPelvis
        var parentAnchor = pelvisPos + rPelvis * (bones[tailBones[0]].head - bones[QuadBone.pelvis.rawValue].head)
        for (idx, tb) in tailBones.enumerated() {
            let b = bones[tb]
            // Progressive phase lag along chain segments
            let gain = Float(idx + 1) * (isCat ? 0.30 : isFox ? 0.24 : 0.28)
            let lag = Float(idx) * (isCat ? 0.85 : 0.35)
            let phase = Float(identity & 63)
            let extraYaw: Float
            if isDog {
                extraYaw = sin(t * 4.2 - lag + phase) * 0.03 * drive
            } else if isCat {
                // Traveling sinuous feline S-wave from base to tip
                extraYaw = sin(t * 1.85 - lag + phase) * (0.08 + 0.05 * drive)
            } else if isFox {
                extraYaw = sin(state.cycle - lag) * 0.035 * drive
            } else {
                extraYaw = 0
            }
            let extraPitch: Float = isCat ? (cos(t * 1.65 - lag + phase) * 0.035) : (isFox ? sin(state.cycle * 2.0 - lag) * 0.025 * drive : 0)
            let segYaw = state.tailYaw * gain + extraYaw
            let segPitch = state.tailPitch * gain + extraPitch
            let segRot = parentRot * rotY(segYaw) * rotX(segPitch)
            rot[tb] = segRot
            pos[tb] = parentAnchor
            let endPt = parentAnchor + segRot * (b.tail - b.head)
            tip[tb] = endPt
            parentRot = segRot
            parentAnchor = endPt
        }

        // Precompute skinning translation offsets: pos[b] - rot[b] * bindHead[b]
        // For dog/cat ears under puppy/kitten skull scaling, match the pre-skinned bindHead adjustment.
        var off = Array(repeating: V.zero, count: QuadBone.count)
        for b in 0..<QuadBone.count {
            var bindOrigin = bones[b].head
            if isPet && skull.young > 0 && (b == QuadBone.earL.rawValue || b == QuadBone.earR.rawValue) {
                bindOrigin = bindHead + skull.local(bindOrigin - bindHead)
            }
            off[b] = pos[b] - rot[b] * bindOrigin
        }

        // Save cache
        if let cache,!repeated {
            state.lastTime = t
            state.lastBase = base
            state.lastHeading = heading
            state.lastGait = gait
            if cache.states.count>256 {
                cache.states=cache.states.filter {t >= $0.value.lastTime && t-$0.value.lastTime<=0.25}
            }
            cache.states[cacheKey]=state
        }

        let earScale: Float = isPet ? (1.0 + coat.ear * 0.65) : (1.0 + wildEarGene * 0.35)
        return QuadPose(rot: rot, pos: pos, tip: tip, off: off,
                        pawWorld: pawWorld, pawGrounded: pawGrounded,
                        headPos: headPos, headRot: headRot, earScale: earScale)
    }
}
