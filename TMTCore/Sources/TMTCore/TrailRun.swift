import Foundation

/// How the participant answers.
public enum TrailInput: String, Codable, Sendable, CaseIterable {
    /// Touching each circle.
    case tap
    /// Drawing a line through the circles.
    case draw
}

/// One sheet being worked on: it takes the touches, decides what each one
/// means, and keeps everything that will be saved.
///
/// The app passes positions in sheet units (see `SheetPoint`) and the system's
/// own time stamp of each touch, in seconds. Times are stored in milliseconds
/// since the sheet appeared.
///
/// **Tapping.** A touch inside the next circle reaches it. A touch inside a
/// circle further along the trail is a mistake; the participant goes on by
/// touching the right one. A touch on a circle already reached, or outside
/// every circle, changes nothing (the latter is counted as a miss).
///
/// **Drawing.** The line reaches the next circle by entering it. Entering a
/// circle further along the trail is a mistake, and after a mistake the line
/// must come back to the last correct circle before it can go on. The finger
/// may be lifted: the line goes on from a touch inside the last correct
/// circle, or within one circle diameter of where the finger was lifted.
/// A stroke that starts anywhere else reaches nothing. Before the first
/// circle is reached, a stroke may start anywhere.
public struct TrailRun: Sendable {
    public enum Outcome: Equatable, Sendable {
        /// Nothing changed.
        case none
        /// The circle with this index was reached.
        case reached(Int)
        /// The last circle was reached: the sheet is done.
        case finished
        /// The circle with this index was touched or entered out of turn.
        case mistake(Int)
        /// Drawing only: this stroke cannot reach anything, because it did not
        /// start from the last correct circle or from where the finger was lifted.
        case detached
    }

    public struct Mistake: Codable, Sendable, Equatable {
        public var ms: Double
        /// Index of the circle touched or entered out of turn.
        public var target: Int
        /// Index of the circle that was due.
        public var expected: Int
    }

    public struct Tap: Codable, Sendable, Equatable {
        public var ms: Double
        public var x: Double
        public var y: Double
        /// Index of the circle touched, if any.
        public var target: Int?
    }

    public struct PathPoint: Codable, Sendable, Equatable {
        /// Strokes count from 1; a new stroke begins each time the finger touches down.
        public var stroke: Int
        public var ms: Double
        public var x: Double
        public var y: Double
    }

    public let sheet: TrailSheet
    public let input: TrailInput
    /// When the sheet appeared, on the clock of the touches.
    public private(set) var onset: TimeInterval?
    /// For each circle reached so far, when.
    public private(set) var reachedMs: [Double] = []
    public private(set) var mistakes: [Mistake] = []
    public private(set) var taps: [Tap] = []
    public private(set) var path: [PathPoint] = []
    /// Drawing: when the finger was lifted after the first circle and before the last.
    public private(set) var liftsMs: [Double] = []

    // Drawing state.
    private var stroke = 0
    private var lastPoint: SheetPoint?
    private var lastTime: TimeInterval = 0
    private var attached = false
    private var mustReturn = false
    private var liftPoint: SheetPoint?

    public init(sheet: TrailSheet, input: TrailInput) {
        self.sheet = sheet
        self.input = input
    }

    /// Index of the circle that is due next.
    public var nextIndex: Int { reachedMs.count }
    public var isFinished: Bool { reachedMs.count == sheet.targets.count }
    /// Drawing: whether the line has to come back to the last correct circle
    /// before it can go on: after a mistake, until it has, and during a
    /// stroke that started somewhere it could not go on from.
    public var needsReturn: Bool {
        guard input == .draw, nextIndex > 0, !isFinished else { return false }
        return mustReturn || (lastPoint != nil && !attached)
    }

    /// The sheet is on screen. Call once, with the time of the frame that showed it.
    public mutating func appeared(at time: TimeInterval) {
        if onset == nil { onset = time }
    }

    private func ms(_ time: TimeInterval) -> Double {
        ((time - (onset ?? time)) * 1000 * 10).rounded() / 10
    }

    private mutating func reach(at time: TimeInterval) -> Outcome {
        reachedMs.append(ms(time))
        return isFinished ? .finished : .reached(reachedMs.count - 1)
    }

    // MARK: Tapping

    public mutating func tap(at point: SheetPoint, time: TimeInterval) -> Outcome {
        guard input == .tap, !isFinished else { return .none }
        if onset == nil { onset = time }
        let hit = sheet.target(at: point)
        taps.append(Tap(ms: ms(time), x: point.x, y: point.y, target: hit))
        guard let hit else { return .none }
        if hit == nextIndex { return reach(at: time) }
        guard hit > nextIndex else { return .none }
        mistakes.append(Mistake(ms: ms(time), target: hit, expected: nextIndex))
        return .mistake(hit)
    }

    // MARK: Drawing

    /// The finger touched down. Returns what the touch itself did.
    public mutating func strokeBegan(at point: SheetPoint, time: TimeInterval) -> Outcome {
        guard input == .draw, !isFinished else { return .none }
        if onset == nil { onset = time }
        stroke += 1
        path.append(PathPoint(stroke: stroke, ms: ms(time), x: point.x, y: point.y))
        lastPoint = point
        lastTime = time
        let hit = sheet.target(at: point)

        if nextIndex == 0 {
            attached = true
        } else if hit == nextIndex - 1 {
            attached = true
            mustReturn = false
        } else if !mustReturn, let liftPoint,
                  liftPoint.squaredDistance(to: point) <= sheet.circleDiameter * sheet.circleDiameter {
            attached = true
        } else {
            attached = false
        }
        liftPoint = nil
        guard attached, !mustReturn else { return .detached }
        guard let hit else { return .none }
        return enter(hit, at: time)
    }

    /// The finger moved. A fast move can pass through more than one circle
    /// between two samples, so every circle the straight line from the last
    /// position enters is handled, in the order it is met.
    public mutating func strokeMoved(to point: SheetPoint, time: TimeInterval) -> [Outcome] {
        guard input == .draw, !isFinished, let from = lastPoint else { return [] }
        path.append(PathPoint(stroke: stroke, ms: ms(time), x: point.x, y: point.y))
        let fromTime = lastTime
        lastPoint = point
        lastTime = time

        var entries: [(t: Double, index: Int)] = []
        for (index, target) in sheet.targets.enumerated() {
            if let t = Self.entry(into: target.point, radius: sheet.radius, from: from, to: point) {
                entries.append((t, index))
            }
        }
        entries.sort { ($0.t, $0.index) < ($1.t, $1.index) }

        var outcomes: [Outcome] = []
        for entry in entries where !isFinished {
            let when = fromTime + entry.t * (time - fromTime)
            if nextIndex > 0, entry.index == nextIndex - 1 {
                // Back in the last correct circle: the line may go on.
                attached = true
                mustReturn = false
                continue
            }
            guard attached, !mustReturn else { continue }
            let outcome = enter(entry.index, at: when)
            if outcome != .none { outcomes.append(outcome) }
        }
        return outcomes
    }

    /// The finger was lifted (or the touch was cancelled).
    public mutating func strokeEnded(at time: TimeInterval) {
        guard input == .draw, let point = lastPoint else { return }
        if nextIndex > 0, !isFinished {
            liftsMs.append(ms(time))
        }
        liftPoint = attached && !mustReturn ? point : nil
        lastPoint = nil
        attached = false
    }

    private mutating func enter(_ index: Int, at time: TimeInterval) -> Outcome {
        if index == nextIndex { return reach(at: time) }
        guard index > nextIndex else { return .none }
        mistakes.append(Mistake(ms: ms(time), target: index, expected: nextIndex))
        if nextIndex > 0 { mustReturn = true }
        return .mistake(index)
    }

    /// Where along the line from `a` to `b` (0 at `a`, 1 at `b`) it enters the
    /// circle, or nil when it does not, or when `a` is already inside.
    static func entry(into centre: SheetPoint, radius: Double, from a: SheetPoint, to b: SheetPoint) -> Double? {
        let fx = a.x - centre.x
        let fy = a.y - centre.y
        let c = fx * fx + fy * fy - radius * radius
        guard c > 0 else { return nil }
        let dx = b.x - a.x
        let dy = b.y - a.y
        let aa = dx * dx + dy * dy
        guard aa > 0 else { return nil }
        let half = fx * dx + fy * dy
        let discriminant = half * half - aa * c
        guard discriminant >= 0 else { return nil }
        let t = (-half - discriminant.squareRoot()) / aa
        return (0...1).contains(t) ? t : nil
    }
}

// MARK: - Result

extension TrailRun {
    /// What one sheet gave.
    public struct Result: Codable, Sendable, Equatable {
        public var completed: Bool
        /// From the sheet's appearance to the last circle. This is the time
        /// that corresponds to the paper test, where the clock starts at
        /// "begin". Missing when the sheet was not completed.
        public var totalMs: Double?
        /// From the sheet's appearance to the first circle.
        public var firstTargetMs: Double?
        /// From the first circle to the last.
        public var fromFirstMs: Double?
        public var mistakes: Int
        /// Drawing: times the finger was lifted between the first and the last circle.
        public var lifts: Int
        /// Tapping: touches outside every circle.
        public var misses: Int
        /// The straight lines from the first circle to the last, in sheet widths.
        public var trailLength: Double
        /// Drawing: the length of the line that was drawn, in sheet widths.
        public var pathLength: Double?
    }

    public var result: Result {
        var drawn: Double?
        if input == .draw {
            var total = 0.0
            for (a, b) in zip(path, path.dropFirst()) where a.stroke == b.stroke {
                total += SheetPoint(x: a.x, y: a.y).squaredDistance(to: SheetPoint(x: b.x, y: b.y)).squareRoot()
            }
            drawn = total
        }
        let first = reachedMs.first
        let last = isFinished ? reachedMs.last : nil
        return Result(
            completed: isFinished, totalMs: last, firstTargetMs: first,
            fromFirstMs: last.flatMap { last in first.map { ((last - $0) * 10).rounded() / 10 } },
            mistakes: mistakes.count, lifts: liftsMs.count,
            misses: taps.filter { $0.target == nil }.count,
            trailLength: sheet.trailLength, pathLength: drawn)
    }
}
