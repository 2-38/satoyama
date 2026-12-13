import Foundation

/// The interval ends at the exact tick the player chose, even if the game
/// keeps running while the save panel or the renderer is open.
struct MovieTimeline: Codable {
    static let rate = 30
    static let day = 2_400
    let first, last, frames: Int

    init?(earliest: Int, through last: Int, days: Int, seconds: Int) {
        guard earliest >= 0, last > earliest, last < Int.max / 2,
              [0, 1, 3, 7].contains(days), [10, 30, 60].contains(seconds) else { return nil }
        self.last = last
        first = days == 0 ? earliest : max(earliest, last - days * Self.day)
        // Short lives play at natural speed, never slower.
        frames = min(seconds * Self.rate, min(600, last - first) * 3)
    }

    /// ceil(time), then the fraction since the preceding tick. Avoid rounding
    /// the last sample up into the future when working with a long history.
    func at(_ frame: Int) -> (tick: Int, fraction: Float) {
        precondition((0..<frames).contains(frame))
        let span = last - first, denominator = frames - 1
        let whole = span / denominator, tail = span % denominator * frame
        let floorTick = first + frame * whole + tail / denominator
        let remainder = tail % denominator
        if remainder == 0 { return (floorTick, 1) }
        return (floorTick + 1, Float(remainder) / Float(denominator))
    }

    static func stamp(_ tick: Int) -> String {
        let minute = ((tick % day + 800) % day) * 3 / 5
        return "\((tick + 800) / day + 1)日目 " + String(format:"%02d:%02d", minute / 60, minute % 60)
    }
}
