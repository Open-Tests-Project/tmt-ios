import Foundation
import Testing
@testable import TMTCore

/// Five circles with known places on a square sheet: the corners of a square
/// in trail order, and the fifth in the middle.
///
///     1 . . 2
///     . . 5 .      (5 is at the centre)
///     4 . . 3
func square(input: TrailInput = .tap, reachMargin: Double = 0, timeLimit: Double? = nil) -> TrailRun {
    let places: [(String, Double, Double)] = [("1", 0.2, 0.2), ("2", 0.8, 0.2), ("3", 0.8, 0.8), ("4", 0.2, 0.8), ("5", 0.5, 0.5)]
    let sheet = TrailSheet(partID: "A", isPractice: false, seed: 0, sheetIndex: 0, aspectRatio: 1, circleDiameter: 0.1,
                           reachMargin: reachMargin, timeLimitSeconds: timeLimit,
                           targets: places.map { TrailSheet.Target(label: $0.0, x: $0.1, y: $0.2) })
    return TrailRun(sheet: sheet, input: input)
}

func at(_ x: Double, _ y: Double) -> SheetPoint { SheetPoint(x: x, y: y) }

extension TrailRun {
    func centre(_ index: Int) -> SheetPoint { sheet.targets[index].point }
}

// MARK: Tapping

@Test func tappingTheCirclesInOrderFinishesTheSheet() {
    var run = square()
    run.appeared(at: 100)
    #expect(run.tap(at: run.centre(0), time: 101.5) == .reached(0))
    #expect(run.nextIndex == 1)
    #expect(run.tap(at: at(0.83, 0.22), time: 102) == .reached(1))   // inside, off centre
    #expect(run.tap(at: run.centre(2), time: 103) == .reached(2))
    #expect(run.tap(at: run.centre(3), time: 104) == .reached(3))
    #expect(!run.isFinished)
    #expect(run.tap(at: run.centre(4), time: 105.25) == .finished)
    #expect(run.isFinished)
    #expect(run.reachedMs == [1500, 2000, 3000, 4000, 5250])

    let result = run.result
    #expect(result.completed)
    #expect(result.totalMs == 5250)
    #expect(result.firstTargetMs == 1500)
    #expect(result.fromFirstMs == 3750)
    #expect(result.mistakes == 0 && result.misses == 0 && result.lifts == 0)
    #expect(result.pathLength == nil)
    #expect(abs(result.trailLength - (0.6 * 3 + 0.18.squareRoot())) < 1e-12)

    // Nothing counts after the end.
    #expect(run.tap(at: run.centre(0), time: 106) == .none)
    #expect(run.taps.count == 5)
}

@Test func aTapOutOfTurnIsAMistakeAndCostsOnlyTime() {
    var run = square()
    run.appeared(at: 0)
    #expect(run.tap(at: run.centre(0), time: 1) == .reached(0))
    #expect(run.tap(at: run.centre(2), time: 2) == .mistake(2))
    #expect(run.nextIndex == 1)
    #expect(run.tap(at: run.centre(1), time: 3) == .reached(1))
    #expect(run.mistakes == [.init(ms: 2000, target: 2, expected: 1)])
    // A circle already reached, and the empty sheet, change nothing.
    #expect(run.tap(at: run.centre(0), time: 3.5) == .none)
    #expect(run.tap(at: at(0.5, 0.2), time: 4) == .none)
    #expect(run.mistakes.count == 1)
    #expect(run.result.misses == 1)
    #expect(run.result.completed == false)
    #expect(run.result.totalMs == nil)
    #expect(run.taps.map(\.target) == [0, 2, 1, 0, nil])
}

@Test func aCircleIsHitUpToItsEdge() {
    let run = square()
    #expect(run.sheet.target(at: at(0.25, 0.2)) == 0)
    #expect(run.sheet.target(at: at(0.2501, 0.2)) == nil)
    #expect(run.sheet.target(at: at(0.5, 0.5)) == 4)
}

@Test func drawingInputIgnoresTapsAndTheOtherWayRound() {
    var drawing = square(input: .draw)
    #expect(drawing.tap(at: drawing.centre(0), time: 1) == .none)
    var tapping = square()
    #expect(tapping.strokeBegan(at: tapping.centre(0), time: 1) == .none)
    #expect(tapping.strokeMoved(to: tapping.centre(1), time: 2).isEmpty)
    #expect(tapping.nextIndex == 0 && drawing.nextIndex == 0)
}

// MARK: Drawing

@Test func oneLineThroughAllCirclesFinishesTheSheet() {
    var run = square(input: .draw)
    run.appeared(at: 10)
    #expect(run.strokeBegan(at: run.centre(0), time: 11) == .reached(0))
    #expect(run.strokeMoved(to: at(0.5, 0.2), time: 11.5).isEmpty)
    #expect(run.strokeMoved(to: run.centre(1), time: 12) == [.reached(1)])
    #expect(run.strokeMoved(to: run.centre(2), time: 13) == [.reached(2)])
    #expect(run.strokeMoved(to: run.centre(3), time: 14) == [.reached(3)])
    #expect(run.strokeMoved(to: run.centre(4), time: 15) == [.finished])
    run.strokeEnded(at: 15.2)

    // A circle is reached when the line enters it, between two samples: from
    // (0.5, 0.2) at 11.5 s to the centre at 12 s, the edge is met 5/6 of the way.
    #expect(abs(run.reachedMs[1] - (1500 + 500 * (0.25 / 0.3))) < 0.06)
    #expect(run.reachedMs[0] == 1000)
    let result = run.result
    #expect(result.completed && result.mistakes == 0 && result.lifts == 0)
    #expect(abs(result.pathLength! - result.trailLength) < 1e-12)
    #expect(run.path.count == 6 && run.path.allSatisfy { $0.stroke == 1 })
}

@Test func aFastLineThroughTwoCirclesReachesBothInOrder() {
    var run = square(input: .draw)
    run.appeared(at: 0)
    #expect(run.strokeBegan(at: at(0.05, 0.2), time: 1) == .none)
    // One sample to the far side: it passes circle 1 and then circle 2.
    #expect(run.strokeMoved(to: at(0.95, 0.2), time: 2) == [.reached(0), .reached(1)])
    #expect(run.reachedMs[0] < run.reachedMs[1])
}

@Test func enteringACircleOutOfTurnMeansGoingBack() {
    var run = square(input: .draw)
    run.appeared(at: 0)
    #expect(run.strokeBegan(at: run.centre(0), time: 1) == .reached(0))
    // Straight to circle 5 in the middle, which is not due.
    #expect(run.strokeMoved(to: run.centre(4), time: 2) == [.mistake(4)])
    #expect(run.needsReturn)
    // Going on to circle 2 from there does not count.
    #expect(run.strokeMoved(to: run.centre(1), time: 3).isEmpty)
    #expect(run.nextIndex == 1)
    // Back to circle 1, then to circle 2: now it does.
    #expect(run.strokeMoved(to: run.centre(0), time: 4).isEmpty)
    #expect(!run.needsReturn)
    #expect(run.strokeMoved(to: run.centre(1), time: 5) == [.reached(1)])
    #expect(run.mistakes.count == 1)
    #expect(run.mistakes[0].target == 4 && run.mistakes[0].expected == 1)
}

@Test func afterAMistakeLiftingDoesNotHelp() {
    var run = square(input: .draw)
    run.appeared(at: 0)
    _ = run.strokeBegan(at: run.centre(0), time: 1)
    #expect(run.strokeMoved(to: run.centre(4), time: 2) == [.mistake(4)])
    run.strokeEnded(at: 2.1)
    #expect(run.needsReturn)   // also while the finger is up
    // A new stroke where the finger was lifted is not attached to the trail.
    #expect(run.strokeBegan(at: run.centre(4), time: 3) == .detached)
    #expect(run.strokeMoved(to: run.centre(1), time: 4).isEmpty)
    run.strokeEnded(at: 4.1)
    // A new stroke from the last correct circle is.
    #expect(run.strokeBegan(at: run.centre(0), time: 5) == .none)
    #expect(!run.needsReturn)
    #expect(run.strokeMoved(to: run.centre(1), time: 6) == [.reached(1)])
    #expect(run.liftsMs == [2100, 4100])
}

@Test func theFingerMayBeLiftedAndTheLineGoesOnFromThere() {
    var run = square(input: .draw)
    run.appeared(at: 0)
    _ = run.strokeBegan(at: run.centre(0), time: 1)
    _ = run.strokeMoved(to: at(0.5, 0.2), time: 2)
    run.strokeEnded(at: 2.5)
    // Within one circle diameter of where it was lifted.
    #expect(run.strokeBegan(at: at(0.55, 0.26), time: 3) == .none)
    #expect(run.strokeMoved(to: run.centre(1), time: 4) == [.reached(1)])
    run.strokeEnded(at: 4.5)
    // Too far from where it was lifted, and not in the last correct circle.
    #expect(run.strokeBegan(at: at(0.8, 0.5), time: 5) == .detached)
    #expect(run.needsReturn)
    #expect(run.strokeMoved(to: run.centre(2), time: 6).isEmpty)
    // The same stroke comes back through circle 2 (the last correct one) and goes on.
    #expect(run.strokeMoved(to: run.centre(1), time: 7).isEmpty)
    #expect(run.strokeMoved(to: run.centre(2), time: 8) == [.reached(2)])
    #expect(run.result.lifts == 2)
    #expect(run.path.map(\.stroke).max() == 3)
    // The drawn length counts every stroke, not the gaps between strokes.
    #expect(abs(run.result.pathLength! - (0.3 + (0.0625 + 0.0036).squareRoot() + 0.3 + 0.6 + 0.6)) < 1e-9)
}

@Test func beforeTheFirstCircleAStrokeMayStartAnywhere() {
    var run = square(input: .draw)
    run.appeared(at: 0)
    // A stroke that ends before any circle is reached: its lift is not counted.
    #expect(run.strokeBegan(at: at(0.5, 0.8), time: 0.4) == .none)
    run.strokeEnded(at: 0.6)
    #expect(run.liftsMs.isEmpty)
    #expect(run.strokeBegan(at: at(0.5, 0.9), time: 1) == .none)
    // Entering circle 4 first is a mistake, but there is nowhere to go back to.
    #expect(run.strokeMoved(to: run.centre(3), time: 2) == [.mistake(3)])
    #expect(!run.needsReturn)
    #expect(run.strokeMoved(to: run.centre(0), time: 3) == [.reached(0)])
    run.strokeEnded(at: 3.1)
    #expect(run.mistakes.count == 1 && run.mistakes[0].target == 3 && run.mistakes[0].expected == 0)
    // The line met the circle's edge 0.05 before the end of a move of length √0.1.
    #expect(abs(run.mistakes[0].ms - (1000 + 1000 * (1 - 0.05 / 0.1.squareRoot()))) < 0.06)
    // A lift before the first circle is not counted; this one came after it.
    #expect(run.liftsMs == [3100])
}

@Test func theGeometryOfEnteringACircle() {
    let centre = at(0.5, 0.5)
    #expect(abs(TrailRun.entry(into: centre, radius: 0.1, from: at(0.1, 0.5), to: at(0.5, 0.5))! - 0.75) < 1e-12)
    #expect(TrailRun.entry(into: centre, radius: 0.1, from: at(0.1, 0.5), to: at(0.3, 0.5)) == nil)   // stops short
    #expect(TrailRun.entry(into: centre, radius: 0.1, from: at(0.1, 0.7), to: at(0.9, 0.7)) == nil)   // passes by
    #expect(TrailRun.entry(into: centre, radius: 0.1, from: at(0.5, 0.5), to: at(0.9, 0.5)) == nil)   // starts inside
    #expect(TrailRun.entry(into: centre, radius: 0.1, from: at(0.7, 0.5), to: at(0.9, 0.5)) == nil)   // moves away
    #expect(TrailRun.entry(into: centre, radius: 0.1, from: at(0.3, 0.3), to: at(0.3, 0.3)) == nil)   // no movement
}

// MARK: The margin

@Test func aTouchJustOutsideTheCircleThatIsDueReachesIt() {
    // A margin of 0.2 of the diameter: the circle of radius 0.05 is reached up to 0.07.
    var run = square(reachMargin: 0.2)
    run.appeared(at: 0)
    #expect(run.tap(at: at(0.269, 0.2), time: 1) == .reached(0))
    #expect(run.taps[0].target == 0)
    // Outside the margin: a touch on the empty sheet.
    #expect(run.tap(at: at(0.729, 0.2), time: 2) == .none)
    #expect(run.taps[1].target == nil)
    // The margin belongs only to the circle that is due: next to a circle
    // further along the trail it is no mistake, and next to one already
    // reached it is nothing.
    #expect(run.tap(at: at(0.8, 0.735), time: 3) == .none)
    #expect(run.tap(at: at(0.2, 0.265), time: 4) == .none)
    #expect(run.mistakes.isEmpty && run.result.misses == 3)
    // A mistake needs the wrong circle itself.
    #expect(run.tap(at: at(0.8, 0.752), time: 5) == .mistake(2))
    #expect(run.tap(at: at(0.735, 0.2), time: 6) == .reached(1))
}

@Test func aLineIsMetAtTheMarginOfTheCircleThatIsDue() {
    var run = square(input: .draw, reachMargin: 0.2)
    run.appeared(at: 0)
    #expect(run.strokeBegan(at: run.centre(0), time: 1) == .reached(0))
    // From the centre of circle 1 towards circle 2, stopping short of its
    // edge (0.75) but inside its margin (0.73): reached, where the margin begins.
    #expect(run.strokeMoved(to: at(0.74, 0.2), time: 2) == [.reached(1)])
    #expect(abs(run.reachedMs[1] - (1000 + 1000 * (0.53 / 0.54))) < 0.06)
    // The next sample starts inside the margin of circle 2, which is now the
    // one to come back to: nothing happens, and the line goes on to circle 3.
    #expect(run.strokeMoved(to: at(0.8, 0.5), time: 3).isEmpty)
    // Passing through the margin of circle 5, which is not due, is no mistake…
    #expect(run.strokeMoved(to: at(0.565, 0.5), time: 4).isEmpty)
    #expect(run.mistakes.isEmpty && !run.needsReturn)
    // …entering it is, and then the margin of circle 2 is enough to be back.
    #expect(run.strokeMoved(to: at(0.54, 0.5), time: 5) == [.mistake(4)])
    #expect(run.needsReturn)
    #expect(run.strokeMoved(to: at(0.8, 0.265), time: 6).isEmpty)
    #expect(!run.needsReturn)
    #expect(run.strokeMoved(to: at(0.8, 0.735), time: 7) == [.reached(2)])
}

@Test func oneFastMoveMeetsTwoCirclesAtTheirMargins() {
    var run = square(input: .draw, reachMargin: 0.2)
    run.appeared(at: 0)
    #expect(run.strokeBegan(at: at(0.05, 0.2), time: 1) == .none)
    // One sample that ends in the margin of circle 2 without entering it.
    #expect(run.strokeMoved(to: at(0.74, 0.2), time: 2) == [.reached(0), .reached(1)])
    #expect(abs(run.reachedMs[0] - (1000 + 1000 * (0.08 / 0.69))) < 0.06)
    #expect(abs(run.reachedMs[1] - (1000 + 1000 * (0.68 / 0.69))) < 0.06)
}

@Test func aStrokeMayStartInTheMarginOfTheLastCorrectCircle() {
    var run = square(input: .draw, reachMargin: 0.2)
    run.appeared(at: 0)
    _ = run.strokeBegan(at: run.centre(0), time: 1)
    _ = run.strokeMoved(to: at(0.5, 0.2), time: 2)
    run.strokeEnded(at: 2.1)
    #expect(run.strokeBegan(at: at(0.2, 0.135), time: 3) == .none)   // in the margin of circle 1
    #expect(!run.needsReturn)
    run.strokeEnded(at: 3.1)
    // Outside it, and more than a diameter from where the line was lifted.
    #expect(run.strokeBegan(at: at(0.2, 0.28), time: 4) == .detached)
}

// MARK: The time limit

@Test func aSheetEndsWhenItsTimeIsUp() {
    var run = square(timeLimit: 10)
    run.appeared(at: 100)
    #expect(run.tap(at: run.centre(0), time: 101) == .reached(0))
    #expect(run.tap(at: run.centre(1), time: 109.999) == .reached(1))
    // A touch at the limit or after it ends the sheet and does not count.
    #expect(run.tap(at: run.centre(2), time: 110) == .timeRanOut)
    #expect(run.timedOut && run.isOver && !run.isFinished)
    #expect(run.tap(at: run.centre(2), time: 111) == .none)
    #expect(run.taps.count == 2)
    let result = run.result
    #expect(!result.completed && result.timedOut && result.reached == 2)
    #expect(result.totalMs == nil)   // never the limit in place of a time
    let again = run.timeRanOut()
    #expect(again == false)   // already over
}

@Test func theAppsClockEndsASheetNobodyIsTouching() {
    var run = square(input: .draw, timeLimit: 10)
    run.appeared(at: 0)
    #expect(run.strokeBegan(at: run.centre(0), time: 1) == .reached(0))
    #expect(run.strokeMoved(to: at(0.5, 0.2), time: 2).isEmpty)
    let ended = run.timeRanOut()
    #expect(ended && run.timedOut && !run.needsReturn)
    // The finger is still down: what it does now changes nothing.
    #expect(run.strokeMoved(to: run.centre(1), time: 10.5).isEmpty)
    run.strokeEnded(at: 11)
    #expect(run.strokeBegan(at: run.centre(1), time: 12) == .none)
    #expect(run.nextIndex == 1 && run.path.count == 2 && run.liftsMs.isEmpty)
}

@Test func aLineThatIsStillMovingAtTheLimitStops() {
    var run = square(input: .draw, timeLimit: 10)
    run.appeared(at: 0)
    _ = run.strokeBegan(at: run.centre(0), time: 9)
    #expect(run.strokeMoved(to: run.centre(1), time: 10.2) == [.timeRanOut])
    #expect(run.result.reached == 1 && run.path.count == 1)
}

@Test func aFinishedSheetDoesNotRunOutOfTime() {
    var run = square(timeLimit: 10)
    run.appeared(at: 0)
    for index in 0..<5 { _ = run.tap(at: run.centre(index), time: Double(index + 1)) }
    #expect(run.isFinished)
    let ended = run.timeRanOut()
    #expect(!ended && !run.timedOut && run.result.completed && run.result.reached == 5)
}

// MARK: The tool

@Test func whatTouchedTheScreenIsKept() {
    var tapping = square()
    tapping.appeared(at: 0)
    _ = tapping.tap(at: tapping.centre(0), time: 1, tool: .pencil)
    _ = tapping.tap(at: at(0.5, 0.9), time: 2)
    _ = tapping.tap(at: tapping.centre(1), time: 3, tool: .pencil)
    #expect(tapping.taps.map(\.tool) == [.pencil, .finger, .pencil])
    #expect(tapping.result.tools == [.pencil, .finger])

    var drawing = square(input: .draw)
    drawing.appeared(at: 0)
    _ = drawing.strokeBegan(at: at(0.5, 0.9), time: 1)   // the hand, resting
    drawing.strokeEnded(at: 1.2)
    _ = drawing.strokeBegan(at: drawing.centre(0), time: 2, tool: .pencil)
    _ = drawing.strokeMoved(to: drawing.centre(1), time: 3)
    #expect(drawing.strokeTools == [.finger, .pencil])
    #expect(drawing.result.tools == [.finger, .pencil])
    #expect(square().result.tools.isEmpty)
}

@Test func aLineStraightAlongAGeneratedTrailMakesNoMistakes() throws {
    // The generator promises that a straight line from one circle to the next
    // touches no other circle. The engine and the generator must agree on that.
    let definition = try standard()
    for seed in UInt32(0)..<25 {
        let plan = try TrailPlan(definition: definition, language: "en", seed: seed)
        for sheet in plan.sheets {
            var run = TrailRun(sheet: sheet, input: .draw)
            run.appeared(at: 0)
            _ = run.strokeBegan(at: sheet.targets[0].point, time: 0.5)
            for (index, target) in sheet.targets.enumerated().dropFirst() {
                _ = run.strokeMoved(to: target.point, time: 0.5 + Double(index))
            }
            #expect(run.isFinished)
            #expect(run.mistakes.isEmpty, "seed \(seed) sheet \(sheet.sheetIndex)")
        }
    }
}

// MARK: Interruptions

@Test func anInterruptionIsSavedAndTheClockRunsOn() {
    var run = square()
    run.appeared(at: 100)
    #expect(run.tap(at: run.centre(0), time: 101) == .reached(0))
    run.interrupted(.stopQuestion, from: 102, to: 103.5)
    for index in 1...4 { _ = run.tap(at: run.centre(index), time: 104 + Double(index)) }
    #expect(run.isFinished)
    #expect(run.interruptions == [.init(kind: .stopQuestion, fromMs: 2000, toMs: 3500)])
    let result = run.result
    #expect(result.interruptions == 1 && result.interruptedMs == 1500)
    #expect(result.totalMs == 8000)   // nothing is taken out of the time
}

@Test func timeThatTwoInterruptionsShareIsCountedOnce() {
    var run = square()
    run.appeared(at: 0)
    run.interrupted(.stopQuestion, from: 30, to: 33.2)
    run.interrupted(.appInactive, from: 32, to: 41)
    run.interrupted(.appInactive, from: 50, to: 50.5)
    run.interrupted(.stopQuestion, from: 35, to: 36)   // inside the second
    #expect(run.result.interruptions == 4 && run.result.interruptedMs == 11500)
    #expect(square().result.interruptedMs == 0)
}

@Test func onlyWhatLiesInsideTheSheetsTimeIsKept() {
    // Before the sheet appeared nothing can interrupt it.
    var early = square()
    early.interrupted(.appInactive, from: 1, to: 2)
    #expect(early.interruptions.isEmpty)
    early.appeared(at: 10)
    early.interrupted(.appInactive, from: 9, to: 12)
    early.interrupted(.appInactive, from: 15, to: 15)
    early.interrupted(.appInactive, from: 16, to: 14)
    #expect(early.interruptions == [.init(kind: .appInactive, fromMs: 0, toMs: 2000)])

    // The time ran out during an interruption: it ends with the sheet's time.
    var late = square(timeLimit: 10)
    late.appeared(at: 100)
    let ended = late.timeRanOut()
    #expect(ended)
    late.interrupted(.appInactive, from: 104, to: 130)
    late.interrupted(.stopQuestion, from: 111, to: 112)   // after the sheet was over
    #expect(late.interruptions == [.init(kind: .appInactive, fromMs: 4000, toMs: 10000)])

    // The same after the last circle.
    var done = square()
    done.appeared(at: 0)
    for index in 0...4 { _ = done.tap(at: done.centre(index), time: Double(index + 1)) }
    done.interrupted(.stopQuestion, from: 4.5, to: 6)
    done.interrupted(.stopQuestion, from: 5.2, to: 6)
    #expect(done.interruptions == [.init(kind: .stopQuestion, fromMs: 4500, toMs: 5000)])
}
