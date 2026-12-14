import Foundation

func movieTimelineTests() {
    func plan(_ first: Int, _ last: Int, _ days: Int = 0, _ seconds: Int = 10) -> MovieTimeline? {
        MovieTimeline(earliest: first, through: last, days: days, seconds: seconds)
    }
    Study.require(plan(0, 0) == nil && plan(5, 4) == nil && plan(-1, 20) == nil)
    Study.require(plan(0, 42, -1) == nil && plan(0, 42, 0, 10_000) == nil)
    Study.require(plan(0, 1)!.frames == 3 && plan(0, 99)!.frames == 297)
    Study.require(plan(0, 4_801, 1)!.first == 2_401 && plan(3_000, 4_801, 1)!.first == 3_000)
    Study.require(plan(0, 7_201, 3)!.first == 1 && plan(500, 17_300, 7)!.first == 500)
    Study.require(MovieTimeline.stamp(0) == "1日目 08:00")
    Study.require(MovieTimeline.stamp(1_599) == "1日目 23:59")
    Study.require(MovieTimeline.stamp(1_600) == "2日目 00:00")
    var checks = 0
    for last in [1,2,10,31,99,100,101,599,600,601,2333,2400,2_001_233,Int.max/3] {
        for seconds in [10, 30, 60] {
            let t = plan(0, last, 0, seconds)!
            Study.require(t.at(0) == (0,1) && t.at(t.frames-1) == (last,1))
            var previous = (-1, Float(0))
            for i in 0..<t.frames {
                let p = t.at(i)
                Study.require(p.tick >= t.first && p.tick <= t.last && p.fraction > 0 && p.fraction <= 1)
                Study.require((p.tick,p.fraction) > previous)
                previous = p
                if last <= 2_001_233 {
                    let position = Double(p.tick-1) + Double(p.fraction)
                    Study.require(abs(position - Double(i * last) / Double(t.frames-1)) < 1e-6)
                }
                checks += 1
            }
        }
    }
    for seconds in [10, 30, 60] {
        let limit = 2400 * seconds
        Study.require(plan(0, limit, 0, seconds)!.album == nil)
        for first in [0, 399, 401, 1599, 2200, 99119] {
            for span in [limit + 1, limit * 3, Int.max / 4] {
                let t = plan(first, first + span, 0, seconds)!
                let a = t.album!
                Study.require(a.ticks.first == first && a.ticks.last == first + span)
                Study.require(a.ticks.count == seconds + 1)
                Study.require(a.ticks.dropFirst().dropLast().allSatisfy { $0 % 2400 == 400 })
                Study.require(zip(a.ticks, a.ticks.dropFirst()).allSatisfy { $0 < $1 })
                Study.require(a.dissolve(0) == (0, 0) && a.dissolve(t.frames - 1) == (seconds - 1, 1))
                var previous: Float = 0
                for frame in 0..<t.frames {
                    let (i, weight) = a.dissolve(frame)
                    let sample = Float(i) + weight
                    Study.require(sample >= previous && sample - previous < 0.068)
                    previous = sample
                }
            }
        }
    }
    print("movie timeline, endpoints and coverage OK", checks)
}
