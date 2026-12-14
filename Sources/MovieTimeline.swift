import Foundation

/// The interval ends at the exact tick the player chose, even if the game
/// keeps running while the save panel or the renderer is open.
struct MovieTimeline: Codable {
    static let rate = 30
    static let day = 2_400
    let first, last, frames: Int
    let calendar:SeasonTimeline?

    init?(earliest: Int, through last: Int, days: Int, seconds: Int, calendar:SeasonTimeline?=nil) {
        guard earliest >= 0, last > earliest, last < Int.max / 2,
              [0, 1, 3, 7].contains(days), [10, 30, 60].contains(seconds) else { return nil }
        self.last = last
        self.calendar=calendar
        if let calendar {
            let end=calendar.elapsed(at:last)
            first=days==0 ? earliest:max(earliest,calendar.frame(at:end-days*Season.day))
            guard last>first else {return nil}
            frames=min(seconds*Self.rate,min(600,end-calendar.elapsed(at:first))*3)
            return
        }
        first = days == 0 ? earliest : max(earliest, last - days * Self.day)
        // Short lives play at natural speed, never slower.
        frames = min(seconds * Self.rate, min(600, last - first) * 3)
    }

    /// ceil(time), then the fraction since the preceding tick. Avoid rounding
    /// the last sample up into the future when working with a long history.
    func at(_ frame: Int) -> (tick: Int, fraction: Float) {
        precondition((0..<frames).contains(frame))
        if let calendar {
            if frame==0 {return (first,1)}
            if frame==frames-1 {return (last,1)}
            let start=calendar.elapsed(at:first)
            let duration=calendar.elapsed(at:last)-start
            let denominator=frames-1
            let q=duration*frame
            let target=start+(q+denominator-1)/denominator
            let index=calendar.frame(at:target)
            let prior=calendar.elapsed(at:index-1)
            let fraction=Double(q-(prior-start)*denominator)/Double((calendar.elapsed(at:index)-prior)*denominator)
            return (index,Float(fraction))
        }
        let span = last - first, denominator = frames - 1
        let whole = span / denominator, tail = span % denominator * frame
        let floorTick = first + frame * whole + tail / denominator
        let remainder = tail % denominator
        if remainder == 0 { return (floorTick, 1) }
        return (floorTick + 1, Float(remainder) / Float(denominator))
    }

    /// Keep ordinary clips continuous. Beyond one day per second the sky
    /// would flash, or alias into an arbitrary hour. Show actual noon views
    /// between the exact start and end instants instead.
    var album: MovieAlbum? {
        let count = frames / Self.rate
        guard count>=2 else {return nil}
        if let calendar {
            guard calendar.elapsed(at:last)-calendar.elapsed(at:first)>count*Season.day else {return nil}
        } else if last-first<=count*Self.day {return nil}
        return MovieAlbum(timeline: self, seconds: count)
    }

    static func stamp(_ tick: Int) -> String {
        let minute = ((tick % day + 800) % day) * 3 / 5
        return "\((tick + 800) / day + 1)日目 " + String(format:"%02d:%02d", minute / 60, minute % 60)
    }
}

struct MovieAlbum {
    let ticks: [Int]
    private let lastFrame: Int

    fileprivate init(timeline: MovieTimeline, seconds: Int) {
        var times = [timeline.first]
        lastFrame = timeline.frames - 1
        let day = MovieTimeline.day
        for i in 1..<seconds {
            let near = timeline.at(lastFrame * i / seconds).tick
            if let clock=timeline.calendar {
                let at=clock.start+clock.elapsed(at:near)
                let noon=at/Season.day*Season.day+12*Season.hour-clock.start
                let frame=clock.frame(at:noon)
                times.append(max(times.last ?? timeline.first,min(timeline.last,frame)))
                continue
            }
            // Classic worlds start at 08:00. Noon is 400 ticks later.
            times.append((near + 800) / day * day + 400)
        }
        times.append(timeline.last)
        ticks = times
    }

    func dissolve(_ frame: Int) -> (index: Int, amount: Float) {
        let position = frame * (ticks.count - 1)
        let index = min(ticks.count - 2, position / lastFrame)
        let portion = Float(position - index * lastFrame) / Float(lastFrame)
        let v = min(1, max(0, (portion - 0.12) / 0.76))
        return (index, v * v * (3 - 2 * v))
    }
}
