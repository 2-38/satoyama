import Foundation
import simd

/// Metres above the ground, metres per second, bank in radians and wing
/// extension. Only updated on simulation ticks, never by a camera or a draw.
struct SparrowFlight: Codable, Equatable {
    var height: Float = 0
    var vertical: Float = 0
    var bank: Float = 0
    var spread: Float = 0

    var validPose: Bool {
        (0...4).contains(height) && abs(vertical) <= 3 && abs(bank) <= 1 && (0...1).contains(spread)
    }

    func between(_ other: SparrowFlight, _ ratio: Float) -> SparrowFlight {
        SparrowFlight(height: height + (other.height - height) * ratio,
                      vertical: vertical + (other.vertical - vertical) * ratio,
                      bank: bank + (other.bank - bank) * ratio,
                      spread: spread + (other.spread - spread) * ratio)
    }

    /// Display-only ground hopping and landing cushion kinematics derived from flight state.
    /// Does not modify simulation state or save/replay trajectories.
    func groundKinematics(pace: Float, foraging: Bool, time: Float, phase: Float)
        -> (hopLift: Float, hopForward: Float, crouch: Float, pitch: Float, legTuck: Float, landingReach: Float) {
        let roost = height > 1.95 && spread < 0.1
        var hopLift: Float = 0
        var hopForward: Float = 0
        var crouch: Float = 0
        var pitch: Float = 0
        var legTuck: Float = 0

        // Two-footed sparrow hopping on the ground (during short ground movement or between foraging pecks).
        let onGround = !roost && height < 0.02 && spread < 0.08
        if onGround {
            let movingAmp = smooth(0.04, 0.22, pace)
            // When foraging on the ground, interleave 2 crisp two-footed hops every ~2.8 s between peck bursts.
            let cycle = time * 0.36 + phase * 0.19
            let cFrac = cycle - floor(cycle)
            let burst = foraging ? (smooth(0.58, 0.62, cFrac) * (1 - smooth(0.88, 0.94, cFrac))) : 0
            let hopAmp = max(movingAmp, burst)
            if hopAmp > 0.001 {
                let f = time * 4.3 + phase * 0.37
                let u = f - floor(f)
                let stepSign: Float = Int(floor(f)) % 2 == 0 ? 1 : -1
                if u < 0.24 {
                    let c = smooth(0, 0.24, u)
                    crouch = c * hopAmp
                    pitch = 0.18 * c * hopAmp
                    hopForward = -0.012 * stepSign * burst
                } else if u < 0.72 {
                    let h = (u - 0.24) / 0.48
                    let arc = sin(h * Float.pi)
                    hopLift = arc * 0.024 * hopAmp
                    legTuck = arc * 0.58 * hopAmp
                    pitch = (0.14 - 0.22 * h) * hopAmp
                    hopForward = (-0.012 + 0.024 * smooth(0, 1, h)) * stepSign * burst
                } else {
                    let c = 1 - smooth(0.72, 1.0, u)
                    crouch = c * 0.90 * hopAmp
                    pitch = 0.13 * c * hopAmp
                    hopForward = 0.012 * stepSign * burst
                }
            }
        }
        // Touchdown shock absorption while wings fold right after landing on ground or branch.
        let touchdown = (!roost && height < 0.045 && spread > 0.01)
            ? smooth(0.01, 0.35, spread) * (1 - smooth(0.65, 0.98, spread)) * (1 - smooth(0.004, 0.045, height))
            : 0
        crouch = min(1, crouch + touchdown * 0.92)
        pitch += touchdown * 0.14
        // Anticipatory leg extension while descending onto ground/perch.
        let landingReach: Float = (vertical < -0.05 && height > 0.005 && height < 0.18)
            ? smooth(-0.05, -0.35, vertical) * (1 - smooth(0.04, 0.18, height))
            : 0
        return (hopLift, hopForward, crouch, pitch, legTuck, landingReach)
    }

    mutating func rise(_ moving: Bool, _ remaining: Float, _ turn: Float, _ seconds: Float, _ id: Int,
                       _ obstacle: Float, _ roost: Float?) {
        // Use the remaining glide path to flare. A suddenly abandoned goal
        // (e.g. dusk) still needs a descent even when horizontal speed is zero.
        let cruising = 1.49 + 0.14 * sin(seconds * 2.6 + Float(id))
        let support = roost ?? 0
        var desired = min(cruising, max(0, remaining - 0.04) * 0.94)
        if let roost {
            // Clear birds already settled on the near end of a branch,
            // then fold down into the assigned gap from above.
            desired = roost + 0.36 * smooth(0, 0.23, remaining)
        }
        desired = moving ? max(desired, obstacle) : support
        let limit = min(1.86, sqrt(max(0, 13 * height)))
        let rate = min(1.74, max(-limit, 4.5 * (desired - height)))
        vertical += min(0.73, max(-0.73, rate - vertical))
        height = max(0, height + 0.1 * vertical)
        if !moving && abs(height - support) < 0.009 { height = support; vertical = 0 }
        let extended = moving || abs(height - support) > 0.012
        spread += min(0.55, max(-0.37, (extended ? 1 : 0) - spread))
        let target = smooth(0.03, 0.39, height) * min(0.43, max(-0.43, turn * 1.3))
        bank += (target - bank) * 0.43
        if !extended { bank = 0 }
    }

    // Adjacent birds can share a maple without occupying the same twig.
    static let maples = [P(-3.3,-4.5), P(3.4,9.4), P(2.7,-12), P(-2.9,14)]
    static func roost(_ seat: Int) -> V {
        let index = max(0, min(maples.count*4-1, seat))
        let p = maples[index/4]
        let j = Float(index%4)
        let z = p.y + (p.y < 0 ? 1 : -1)*(0.37 + j*0.251)
        return V(p.x < 0 ? -3.94 : 3.94, 2.73 + 0.037*j + 0.032*Float(index/4), z)
    }

    // The inner two blocks either side of the bridge can grow tall
    // buildings. Use the field margin, paths between eaves and the river.
    static func passage(_ x: Float) -> Int {
        let d = abs(x)
        if d <= 4.10 { return x < 0 ? -1 : 1 }
        if d >= 12.02 && d <= 12.98 { return x < 0 ? -2 : 2 }
        return 0
    }

    static func landing(_ point: P) -> P {
        let x = min(12.92, max(-12.92, point.x))
        let side: Float = x < 0 ? -1 : 1
        switch abs(passage(x)) {
        case 1: return P(side * min(4.04, max(3.85, abs(x))), min(28, max(-28, point.y)))
        case 2: return P(x, min(5.3, max(-5.3, point.y)))
        default: return P(x, min(1.07, max(-1.07, point.y)))
        }
    }

    static func guide(_ p: P, _ goal: P) -> P {
        let column = passage(p.x)
        // Fly along the bridge to the bank before turning upstream.
        // Leaving the deck too early would switch the support height
        // from the deck to the riverbed in one tick.
        if column == passage(goal.x) && column != 0 && (abs(p.x) >= 3.81 || abs(p.y) > 1.07) { return goal }
        // Exit one alley before turning across the bridge, then enter
        // the next alley. These are waypoints, not teleports.
        if abs(p.y) > 1.07 { return P(p.x, p.y > 0 ? 0.82 : -0.82) }
        if abs(goal.y) > 1.07 { return P(goal.x, goal.y > 0 ? 0.82 : -0.82) }
        return goal
    }
}

extension Critter {
    mutating func startFlightPath() {
        p = SparrowFlight.landing(p)
        goal = SparrowFlight.landing(goal)
        flight = SparrowFlight()
    }
}

extension Ecology {
    mutating func startFlightPaths(resuming time: Float? = nil) {
        for j in animals.indices where animals[j].species == .sparrow {
            if let time {
                // Continue from the legacy height and fly out of old destinations
                // instead of projecting a saved bird instantaneously onto the path.
                let a = animals[j]
                let moving = a.state != "休息" && a.pace > 0
                animals[j].flight = SparrowFlight(height: moving ? 1.6 + sin(2*time + Float(a.id)) : 0,
                                                   spread: moving ? 1 : 0)
                animals[j].goal = SparrowFlight.landing(a.goal)
            } else { animals[j].startFlightPath() }
        }
    }
}

extension Critter {
    mutating func choosePerch(_ flock: [Critter]) -> Float? {
        guard state == "休息" else { perch = nil; return nil }
        if perch == nil {
            let occupied = Set(flock.compactMap { $0.perch })
            var best: Float = .infinity
            for slot in 0..<(SparrowFlight.maples.count*4) where !occupied.contains(slot) {
                let seat = SparrowFlight.roost(slot)
                let d = distance_squared(P(seat.x, seat.z), p)
                if d < best { best = d; perch = slot }
            }
        }
        guard let perch else { return nil }
        let seat = SparrowFlight.roost(perch)
        goal = P(seat.x,seat.z)
        return seat.y - floorY(goal)
    }

    // A chick cannot start in midair when a parent happens to be flying.
    // Use an available fork in a nearby tree, including siblings born this tick.
    mutating func hatch(by parent: Critter, around others: [Critter]) {
        startFlightPath()
        state = "休息"
        if let elevation = choosePerch(others) {
            p = goal
            heading = (p.x > 0 ? -1 : 1) * .pi/2
            flight = SparrowFlight(height: elevation)
        } else {
            heading = parent.heading
        }
    }

    // Consider walkers and pets in front of the bird, including those moving
    // toward the landing site. No new random choices or changes to pedestrians.
    mutating func allowSpace(_ people: [Person], _ birds: [Critter], _ roosting: Bool) -> Float {
        var altitude: Float = 0
        var unsafe = false
        let target = SparrowFlight.guide(p, goal)
        let delta = target - p
        let heading = delta / max(0.01, length(delta))
        let end = p + heading * min(length(delta), 1.68)
        for walker in people where walker.travel == nil && distance_squared(walker.p, p) < 16 {
            let human = walker.species == 0
            let other = walker.goal - walker.p
            let travel = other * min(1, max(0, walker.pace) / max(0.01,length(other)))
            let relative = end-p-travel
            let t = sat(dot(walker.p-p, relative) / max(0.001, length_squared(relative)))
            let approach = walker.p-p-relative*t
            let near = distance_squared(walker.p,p)
            if length_squared(approach) < 0.74 || near < 1.32 {
                altitude = max(altitude, human ? 2.11 : 0.79)
            }
            if !roosting && distance_squared(p,goal) < 1.5 {
                let limit = 0.85 + 0.43*temper.z
                if near < limit*limit || distance_squared(walker.p + travel*0.75,goal) < 0.73 {
                    unsafe = true
                }
            }
        }
        if !roosting && !unsafe && distance_squared(p,goal) < 0.5 {
            unsafe = birds.contains {
                $0.species == .sparrow && $0.id < id && ($0.flight?.height ?? 0) < 0.37 &&
                (distance_squared($0.p,goal) < 0.063 || distance_squared($0.p,p) < 0.019)
            }
        }
        if unsafe {
            var best: Float = -.infinity
            let side: Float = p.x < 0 ? -1 : 1
            let bank = abs(p.y) > 1.12
            for dx: Float in [-3.1, -1.8, 1.8, 3.1] {
                for z: Float in [-0.91, 0.89] {
                    let candidate = bank ? P(p.x, p.y+dx+z*0.54) : P(side*min(12.82,max(3.94,abs(p.x)+dx)),z)
                    let point = SparrowFlight.landing(candidate)
                    let d = distance_squared(point,p)
                    if d < 1.8 { continue }
                    var clearance: Float = 5
                    for walker in people where walker.travel == nil {
                        clearance = min(clearance, distance_squared(walker.p, point))
                    }
                    for b in birds where b.species == .sparrow && b.id != id {
                        clearance = min(clearance, 7*distance_squared(b.p, point))
                    }
                    let score = clearance - 0.034*d
                    if score > best { best = score; goal = point }
                }
            }
            state = "警戒"
        }
        return altitude
    }
}

extension Critter {
    /// Local steering inside the open strip. The nominal stop on a branch
    /// is fixed. An approaching bird may bank around one already sitting there.
    mutating func steer(from start: P, people: [Person], flock: [Critter]) {
        guard let f = flight else { return }
        if perch != nil && pace == 0 {
            // The branch runs north/south. Face across it at rest and
            // keep the feet either side of the body over the branch.
            let target:Float = (p.x > 0 ? -1 : 1) * .pi/2 + 0.086*sin(Float(id))
            let delta = target - heading
            heading += min(0.43,max(-0.43,atan2(sin(delta),cos(delta))))
            if f.spread == 0 { return }
        }
        var nearby = [(P, Float)]()
        if f.height < 1.94 {
            for person in people where person.travel == nil && distance_squared(person.p, p) < 0.85 {
                let human = person.species == 0
                if !human && f.height > 0.72 { continue }
                // A resident evacuating can run 26.5 cm in a tick. Leave
                // extra room to turn when the next step exceeds walking speed.
                let stride = min(0.265, max(0, person.pace*0.1))
                let velocity = P(sin(person.heading), cos(person.heading)) * stride
                let r:Float = (human ? 0.49 : 0.46) + max(0, stride-0.13)
                nearby.append((person.p, r-0.065))
                nearby.append((person.p + velocity, r))
            }
        }
        for other in flock where other.id != id && other.species == .sparrow && distance_squared(other.p,p) < 0.18 {
            guard let g = other.flight else { continue }
            let elevation = g.height + (other.id < id ? 0 : g.vertical*0.1)
            if abs(elevation - f.height) > 0.16 {continue}
            let limit:Float = f.spread > 0.1 || g.spread > 0.1 ? 0.22 : 0.136
            nearby.append((other.p,limit))
            if other.id > id && other.pace > 0 {
                let velocity = P(sin(other.heading),cos(other.heading))*0.1*other.pace
                nearby.append((other.p+velocity,limit))
            }
        }
        if nearby.isEmpty { return }
        func risk(_ point:P) -> Float {
            var sum:Float = 0
            for (o,r) in nearby {
                let intrusion = max(0,r-distance(o,point))
                sum += intrusion * intrusion
            }
            return sum
        }
        let planned = p
        var best = risk(p)
        if best < 0.0001 {return}
        for option in 0...16 {
            let angle = Float(option) * tau / 16
            let stride:Float = option==16 ? 0 : (option % 2 == 0 ? 0.193 : 0.143)
            let point = start + stride*P(sin(angle),cos(angle))
            if abs(point.y)>1.12 && (SparrowFlight.passage(point.x)==0 || abs(point.x) < (perch == nil ? 3.81 : 3.50)) {continue}
            var value = risk(point) + 0.019*distance_squared(point, planned)
            if perch != nil && abs(point.x) < 4.11 && abs(point.y) > 1.12 {
                // Take the river side to pass slower birds on approach.
                value += 0.009*max(0,abs(point.x)-3.65)*min(1,distance(goal,point))
            }
            if value < best {best=value;p=point}
        }
        pace = distance(p,start)*10
    }
}

extension World {
    func spaceAtEntry(_ entry: P) -> P {
        func occupied(_ point: P) -> Bool {
            ecology.animals.contains {
                guard let f = $0.flight else { return false }
                return f.height < 1.94 && distance_squared(point,$0.p) < 0.34
            }
        }
        guard occupied(entry) else { return entry }
        for offset: Float in [0.86,-0.86,1.55,-1.55,2.25,-2.25] {
            let p = Walkway.project(entry + P(offset,0),era)
            if p.x*entry.x <= 0 || !Walkway.clear(p) || occupied(p) { continue }
            if !people.contains(where: { $0.travel == nil && distance_squared($0.p, p)<0.41 }) { return p }
        }
        return entry
    }
}
