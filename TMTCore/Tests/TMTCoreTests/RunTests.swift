import Foundation
import Testing
@testable import TMTCore

/// Five circles with known places on a square sheet: the corners of a square
/// in trail order, and the fifth in the middle.
///
///     1 . . 2
///     . . 5 .      (5 is at the centre)
///     4 . . 3
func square(input: TrailInput = .tap) -> TrailRun {
    let places: [(String, Double, Double)] = [("1", 0.2, 0.2), ("2", 0.8, 0.2), ("3", 0.8, 0.8), ("4", 0.2, 0.8), ("5", 0.5, 0.5)]
    let sheet = TrailSheet(partID: "A", isPractice: false, seed: 0, sheetIndex: 0, aspectRatio: 1, circleDiameter: 0.1,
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
