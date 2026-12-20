import Foundation

// A short look-ahead for the optional express button on the timeline. Only
// the main thread owns the real village. A result is a value snapshot, never
// an action on that village, a file, an observer, a notice or the screen saver.
final class CalendarRun {
    let slot:UUID
    let destination:Int
    private let buffer=Buffer()

    // A worker can be parked here while the window is hidden. It only retains
    // its buffer, not the game or even the handle used to cancel the run.
    private final class Buffer:@unchecked Sendable {
        private let gate=NSCondition()
        private var cancelled=false
        private var accepted=0
        private var offered:Archive?
        func cancel() {
            gate.lock();defer {gate.unlock()}
            cancelled=true;offered=nil;gate.broadcast()
        }
        func take()->Archive? {
            gate.lock();defer {gate.unlock()}
            guard !cancelled,let value=offered,let season=value.world.season else {return nil}
            accepted=season.elapsed
            offered=nil
            gate.signal()
            return value
        }
        func simulate(_ initial:Archive,to destination:Int) {
            var state=initial
            guard let origin=state.world.season?.elapsed else {return}
            var cursor=origin
            while cursor<destination {
                gate.lock()
                while !cancelled && cursor-max(origin,accepted)>=Season.day*5 {gate.wait()}
                let stop=cancelled
                gate.unlock()
                if stop {return}
                autoreleasepool {
                    // Bound cancellation latency and preserve the exact step
                    // boundaries of Game.performSteps even across an action.
                    for _ in 0..<24 {
                        let amount=min(Season.pulse,destination-cursor)
                        if amount<=0 {break}
                        state.advanceCalendar(amount,reset:false)
                        cursor+=amount
                    }
                }
                gate.lock()
                if !cancelled {offered=state}
                gate.unlock()
            }
        }
    }

    init(_ initial:Archive,to day:Int) {
        slot=initial.id
        destination=day*Season.day
        ReplayWorker.run("chronology",quality:.userInitiated) {[buffer,destination] in
            buffer.simulate(initial,to:destination)
        }
    }
    func take()->Archive? {buffer.take()}
    deinit {buffer.cancel()}
}
