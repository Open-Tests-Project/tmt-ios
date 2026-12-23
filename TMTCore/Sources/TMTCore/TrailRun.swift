import Foundation

/// How the participant answers.
public enum TrailInput: String, Codable, Sendable, CaseIterable {
    /// Touching each circle.
    case tap
    /// Drawing a line through the circles.
    case draw
}

/// What touched the screen.
public enum TrailTool: String, Codable, Sendable {
    /// A finger, or a stylus without electronics: the screen cannot tell them apart.
    case finger
    /// Apple Pencil.
    case pencil
    /// The pointer of a mouse or trackpad.
    case pointer
    /// The circle was activated through an assistive technology such as VoiceOver.
    case assistive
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
///
/// **The margin.** The circle that is due is reached a little outside its
/// edge, by the sheet's `reachMargin`, and so is the circle the line has to
/// come back to: a touch or a line that stops just short of the circle it was
/// aimed at counts. A mistake needs the wrong circle itself to be entered.
///
/// **The time limit.** A sheet with a limit ends when the limit has passed
/// since it appeared. Nothing that happens later counts, by the time stamps
/// of the touches and not by when the app noticed.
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
        /// The sheet's time limit has passed: the sheet is over, unfinished.
        case timeRanOut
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
        /// Index of the circle touched, if any. The circle that was due
        /// counts as touched within its margin.
        public var target: Int?
        public var tool: TrailTool
    }

    public struct PathPoint: Codable, Sendable, Equatable {
        /// Strokes count from 1; a new stroke begins each time the finger touches down.
        public var stroke: Int
        public var ms: Double
        public var x: Double
        public var y: Double
    }

    /// The sheet was taken from the participant while its clock ran on (see
    /// SPEC.md, "Interruptions").
    public struct Interruption: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable {
            /// The question "Stop the test?" was open, and the answer was to go on.
            case stopQuestion = "stop-question"
            /// The app was not in front.
            case appInactive = "app-inactive"
        }

        public var kind: Kind
        public var fromMs: Double
        public var toMs: Double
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
    /// Drawing: what drew each stroke, in order (stroke 1 first).
    public private(set) var strokeTools: [TrailTool] = []
    /// The time limit passed before the last circle was reached.
    public private(set) var timedOut = false
    /// The times the sheet was interrupted, in the order they were told.
    public private(set) var interruptions: [Interruption] = []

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
    /// Finished, or out of time: nothing more can happen on the sheet.
    public var isOver: Bool { isFinished || timedOut }
    /// Drawing: whether the line has to come back to the last correct circle
    /// before it can go on: after a mistake, until it has, and during a
    /// stroke that started somewhere it could not go on from.
    public var needsReturn: Bool {
        guard input == .draw, nextIndex > 0, !isOver else { return false }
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

    // MARK: Time limit

    /// The sheet's time limit has passed. The app calls this when its own
    /// clock says so and no touch has said it first. Returns whether this
    /// ended the sheet.
    @discardableResult
    public mutating func timeRanOut() -> Bool {
        guard !isOver else { return false }
        timedOut = true
        lastPoint = nil
        liftPoint = nil
        attached = false
        return true
    }

    /// Ends the sheet when `time` is at or past its limit.
    private mutating func runsOut(at time: TimeInterval) -> Bool {
        guard let limit = sheet.timeLimitSeconds, let onset, time - onset >= limit else { return false }
        return timeRanOut()
    }

    // MARK: Interruptions

    /// The sheet was interrupted from `start` to `end`, on the clock of the
    /// touches. The clock does not stop for it. Only what lies inside the
    /// sheet's own time is kept: from its appearance to its last circle or
    /// to the end of its time limit, when one of those has come.
    public mutating func interrupted(_ kind: Interruption.Kind, from start: TimeInterval, to end: TimeInterval) {
        guard onset != nil else { return }
        let from = max(0, ms(start))
        var to = ms(end)
        if isFinished, let last = reachedMs.last {
            to = min(to, last)
        } else if timedOut, let limit = sheet.timeLimitSeconds {
            to = min(to, limit * 1000)
        }
        guard to > from else { return }
        interruptions.append(Interruption(kind: kind, fromMs: from, toMs: to))
    }

    // MARK: The margin

    /// The circle that is due and the one to come back to are met at the
    /// margin; every other circle at its edge.
    private func meetingRadius(_ index: Int) -> Double {
        index == nextIndex || index == nextIndex - 1 ? sheet.reachRadius : sheet.radius
    }

    /// The circle a point is in. In the margin of the circle that is due, or
    /// of the one to come back to, it is in that circle.
    private func circle(at point: SheetPoint, returning: Bool) -> Int? {
        if let hit = sheet.target(at: point) { return hit }
        if sheet.reaches(point, target: nextIndex) { return nextIndex }
        if returning, sheet.reaches(point, target: nextIndex - 1) { return nextIndex - 1 }
        return nil
    }

    // MARK: Tapping

    public mutating func tap(at point: SheetPoint, time: TimeInterval, tool: TrailTool = .finger) -> Outcome {
        guard input == .tap, !isOver else { return .none }
        if onset == nil { onset = time }
        if runsOut(at: time) { return .timeRanOut }
        let hit = circle(at: point, returning: false)
        taps.append(Tap(ms: ms(time), x: point.x, y: point.y, target: hit, tool: tool))
        guard let hit else { return .none }
        if hit == nextIndex { return reach(at: time) }
        guard hit > nextIndex else { return .none }
        mistakes.append(Mistake(ms: ms(time), target: hit, expected: nextIndex))
        return .mistake(hit)
    }

    // MARK: Drawing

    /// The finger touched down. Returns what the touch itself did.
    public mutating func strokeBegan(at point: SheetPoint, time: TimeInterval,
                                     tool: TrailTool = .finger) -> Outcome {
        guard input == .draw, !isOver else { return .none }
        if onset == nil { onset = time }
        if runsOut(at: time) { return .timeRanOut }
        stroke += 1
        strokeTools.append(tool)
        path.append(PathPoint(stroke: stroke, ms: ms(time), x: point.x, y: point.y))
        lastPoint = point
        lastTime = time
        let hit = circle(at: point, returning: true)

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
        guard input == .draw, !isOver, let start = lastPoint else { return [] }
        if runsOut(at: time) { return [.timeRanOut] }
        path.append(PathPoint(stroke: stroke, ms: ms(time), x: point.x, y: point.y))
        let startTime = lastTime
        lastPoint = point
        lastTime = time

        // The line is followed from one circle met to the next, because
        // reaching a circle changes which circle is met at its margin. A
        // straight line enters a circle once at most.
        var outcomes: [Outcome] = []
        var from = start
        var fromTime = startTime
        var met: Set<Int> = []
        while !isFinished {
            var first: (t: Double, index: Int)?
            for (index, target) in sheet.targets.enumerated() where !met.contains(index) {
                guard let t = Self.entry(into: target.point, radius: meetingRadius(index), from: from, to: point)
                else { continue }
                if first == nil || (t, index) < (first!.t, first!.index) { first = (t, index) }
            }
            guard let first else { break }
            met.insert(first.index)
            let when = fromTime + first.t * (time - fromTime)
            from = SheetPoint(x: from.x + first.t * (point.x - from.x), y: from.y + first.t * (point.y - from.y))
            fromTime = when
            if nextIndex > 0, first.index == nextIndex - 1 {
                // Back in the last correct circle: the line may go on.
                attached = true
                mustReturn = false
                continue
            }
            guard attached, !mustReturn else { continue }
            let outcome = enter(first.index, at: when)
            if outcome != .none { outcomes.append(outcome) }
        }
        return outcomes
    }

    /// The finger was lifted (or the touch was cancelled).
    public mutating func strokeEnded(at time: TimeInterval) {
        guard input == .draw, let point = lastPoint else { return }
        if nextIndex > 0, !isOver {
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
        /// The sheet's time limit passed before the last circle. The time
        /// limit itself is in the sheet; it is never given as a time taken.
        public var timedOut: Bool
        /// Circles reached: all of them on a completed sheet.
        public var reached: Int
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
        /// Times the sheet was interrupted, and for how long in all. Time
        /// that two interruptions share is counted once.
        public var interruptions: Int
        public var interruptedMs: Double
        /// The straight lines from the first circle to the last, in sheet widths.
        public var trailLength: Double
        /// Drawing: the length of the line that was drawn, in sheet widths.
        public var pathLength: Double?
        /// What touched the screen on this sheet, in the order of first use.
        public var tools: [TrailTool]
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
        var tools: [TrailTool] = []
        for tool in input == .draw ? strokeTools : taps.map(\.tool) where !tools.contains(tool) {
            tools.append(tool)
        }
        // The length of the interruptions put together.
        var interrupted = 0.0
        var covered = -Double.infinity
        for interruption in interruptions.sorted(by: { $0.fromMs < $1.fromMs }) where interruption.toMs > covered {
            interrupted += interruption.toMs - max(interruption.fromMs, covered)
            covered = interruption.toMs
        }
        return Result(
            completed: isFinished, timedOut: timedOut, reached: reachedMs.count, totalMs: last, firstTargetMs: first,
            fromFirstMs: last.flatMap { last in first.map { ((last - $0) * 10).rounded() / 10 } },
            mistakes: mistakes.count, lifts: liftsMs.count,
            misses: taps.filter { $0.target == nil }.count,
            interruptions: interruptions.count, interruptedMs: (interrupted * 10).rounded() / 10,
            trailLength: sheet.trailLength, pathLength: drawn, tools: tools)
    }
}
