import Foundation

/// When the strip next needs a frame: every frame while anything moves, else only when a dozer's zzz changes.
enum Pacing {
    static let zzzBeat = 0.8

    /// Seconds to the next tick, or nil when there's nothing left to draw; `frame` is one frame's length.
    static func delay(moving: Bool, dozing clocks: [Double], frame: Double) -> Double? {
        if moving { return frame }
        guard let next = clocks.map({ zzzBeat - $0.truncatingRemainder(dividingBy: zzzBeat) }).min() else { return nil }
        return min(max(next, frame), zzzBeat)
    }

    /// The longest step the simulation takes in one tick, so a stall doesn't make critters jump.
    static func maxStep(after delay: Double) -> Double {
        max(0.1, delay + 0.1)
    }
}
