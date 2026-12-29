import Foundation
import OpenTestsKit
import Testing
@testable import TMTCore

// The shared examples of the export: four saved sessions
// (`trail-making/export/sessions.json` in the shared repository) and the two
// tables every app must write from them, byte for byte (`sessions.csv`,
// `targets.csv`). The sessions were made by the touches scripted below, so
// these tests also hold the engine to what the examples say it records.
//
// To write the three files again after the format has changed:
//     TMT_WRITE_EXAMPLES=/some/folder swift test --filter theExamplesCanBeWrittenAgain
// then put them in the shared repository, commit there, and take them back
// with scripts/shared_files.py update.

private func when(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + seconds) }

/// Taps every circle of a sheet in order, `step` seconds apart, from `onset`.
private func tapped(_ sheet: TrailSheet, onset: TimeInterval, step: TimeInterval, upTo count: Int? = nil) -> TrailRun {
    var run = TrailRun(sheet: sheet, input: .tap)
    run.appeared(at: onset)
    for (index, target) in sheet.targets.prefix(count ?? sheet.targets.count).enumerated() {
        _ = run.tap(at: target.point, time: onset + step * Double(index + 1))
    }
    return run
}

/// P01: the 25-circle test, tapped with a finger on a tablet. In part B one
/// touch lands on no circle and one on a circle out of turn, and the sheet is
/// interrupted twice: the question about stopping is answered with "no"
/// (30.0 to 33.2 s), and before it is answered a system message takes the
/// app from the front (32.0 to 41.0 s). Together they last 11 s. The session
/// lasted 265.650 s, which the sessions table writes as 265.7.
private func tappedOnATablet() throws -> TrailSessionRecord {
    let definition = try TrailDefinition.bundled("trail-making")
    let plan = try TrailPlan(definition: definition, language: "en", seed: 2026)
    var runs: [TrailRun] = []
    for sheet in plan.sheets {
        if sheet.partID == "B", !sheet.isPractice {
            var run = TrailRun(sheet: sheet, input: .tap)
            run.appeared(at: 10)
            var time = 10.0
            for (index, target) in sheet.targets.enumerated() {
                if index == 4 {
                    time += 0.75
                    // Just outside the due circle's margin: on no circle.
                    let beside = SheetPoint(x: target.x + sheet.reachRadius * 1.25, y: target.y)
                    try #require(sheet.target(at: beside) == nil && !sheet.reaches(beside, target: index))
                    try #require(run.tap(at: beside, time: time) == .none)
                }
                if index == 9 {
                    time += 1.25
                    try #require(run.tap(at: sheet.targets[12].point, time: time) == .mistake(12))
                }
                time += index == 11 ? 14 : 2.5
                _ = run.tap(at: target.point, time: time)
            }
            run.interrupted(.stopQuestion, from: 10 + 30, to: 10 + 33.2)
            run.interrupted(.appInactive, from: 10 + 32, to: 10 + 41)
            runs.append(run)
        } else {
            runs.append(tapped(sheet, onset: 10, step: sheet.partID == "A" ? 1.25 : 2))
        }
    }
    return TrailSessionRecord(
        runs: runs, participant: "P01", startedAt: when(0), finishedAt: when(265.650),
        test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: "en"),
                    language: "en"),
        settings: .init(input: .tap, seed: 2026, seedFixed: true, marksReached: true, soundOnMistake: false,
                        soundOnReached: false, vibrationOnMistake: false, resultShown: false, countdownSeconds: 3),
        display: .init(sheetWidthPoints: 700, circleDiameter: 0.1, aspectRatio: 0.75, pointsPerInch: 132,
                       densityBasis: .deviceType),
        environment: .init(app: "tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPad16,3", system: "iPadOS",
                           systemVersion: "27.0", displayHz: 120, onsetClock: "frame", responseClock: "touch",
                           windowWidth: 834, windowHeight: 1210, textScale: 1, measurementVersion: 1),
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, handUsed: .left, writingHand: .right,
        timePoint: "before")
}

/// Draws a line from where it is to each of these circles in turn, one move
/// each, `step` seconds apart, and requires each move to reach its circle.
private func draw(_ run: inout TrailRun, to indices: ClosedRange<Int>, from time: inout TimeInterval,
                  step: TimeInterval) throws {
    for index in indices {
        time += step
        let outcomes = run.strokeMoved(to: run.sheet.targets[index].point, time: time)
        try #require(outcomes == [index == run.sheet.targets.count - 1 ? .finished : .reached(index)])
    }
}

/// K-07, "pilot": the 25-circle test in Italian, drawn. Part A: the finger
/// is lifted after the tenth circle and an Apple Pencil goes on. Part B: the
/// line enters a wrong circle, comes back and goes on; after fifteen circles
/// a call takes the app from the front, and the five minutes end during it.
/// The interruption is kept up to the end of the sheet's time.
private func drawnUntilTheTimeRanOut() throws -> TrailSessionRecord {
    let definition = try TrailDefinition.bundled("trail-making")
    let plan = try TrailPlan(definition: definition, language: "it", seed: 77)
    var runs: [TrailRun] = []
    for sheet in plan.sheets {
        var run = TrailRun(sheet: sheet, input: .draw)
        run.appeared(at: 20)
        var time = 21.5
        let last = sheet.targets.count - 1
        try #require(run.strokeBegan(at: sheet.targets[0].point, time: time) == .reached(0))
        if sheet.isPractice {
            try draw(&run, to: 1...last, from: &time, step: 0.9)
            run.strokeEnded(at: time + 0.1)
        } else if sheet.partID == "A" {
            try draw(&run, to: 1...9, from: &time, step: 1.1)
            run.strokeEnded(at: time + 0.2)
            time += 1.6
            try #require(run.strokeBegan(at: sheet.targets[9].point, time: time, tool: .pencil) == .none)
            try draw(&run, to: 10...last, from: &time, step: 1.1)
            run.strokeEnded(at: time + 0.1)
        } else {
            try draw(&run, to: 1...5, from: &time, step: 2.4)
            // A straight line to a later circle that meets no other on its way.
            let wrong = try #require((7...last).first { index in
                var trial = run
                return trial.strokeMoved(to: sheet.targets[index].point, time: time + 1) == [.mistake(index)]
            })
            time += 1
            try #require(run.strokeMoved(to: sheet.targets[wrong].point, time: time) == [.mistake(wrong)])
            try #require(run.needsReturn)
            time += 1.3
            try #require(run.strokeMoved(to: sheet.targets[5].point, time: time).isEmpty && !run.needsReturn)
            try draw(&run, to: 6...14, from: &time, step: 2.4)
            run.strokeEnded(at: time + 0.3)
            let ended = run.timeRanOut()
            try #require(time + 0.3 < 20 + 41 && ended)
            run.interrupted(.appInactive, from: 20 + 41, to: 20 + 330)
        }
        runs.append(run)
    }
    return TrailSessionRecord(
        runs: runs, participant: "K-07, \"pilot\"", startedAt: when(5400.25), finishedAt: when(5400.25 + 412),
        test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: "it"),
                    language: "it"),
        settings: .init(input: .draw, seed: 77, seedFixed: false, marksReached: true, soundOnMistake: true,
                        soundOnReached: false, vibrationOnMistake: true, resultShown: true, countdownSeconds: 3),
        // 620.45 is there for the rounding: a computer holds a little less
        // than it, and the tables write it from its short text, half to the
        // even digit, as 620.4. C would write 620.5.
        display: .init(sheetWidthPoints: 620.45, circleDiameter: 0.1, aspectRatio: 0.75, pointsPerInch: 163,
                       densityBasis: .knownModel),
        environment: .init(app: "tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPad16,1", system: "iPadOS",
                           systemVersion: "27.0", displayHz: 60, onsetClock: "frame", responseClock: "touch"),
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!, timePoint: "after")
}

/// No participant code: the short form on a phone, stopped by the researcher
/// during the practice of part B. Part B has no timed sheet, so the session
/// has one part. The screen's density and its refresh rate are not known.
private func stoppedOnAPhone() throws -> TrailSessionRecord {
    let definition = try TrailDefinition.bundled("trail-making-short")
    let plan = try TrailPlan(definition: definition, language: "en", seed: 4_000_000_000)
    let runs = [
        tapped(plan.sheets[0], onset: 5, step: 1.5),
        tapped(plan.sheets[1], onset: 5, step: 1.7),
        tapped(plan.sheets[2], onset: 5, step: 2.1, upTo: 3),
    ]
    return TrailSessionRecord(
        runs: runs, participant: "", startedAt: when(93_600), finishedAt: when(93_600 + 95.3),
        test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: "en"),
                    language: "en",
                    fileSHA256: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"),
        settings: .init(input: .tap, seed: 4_000_000_000, seedFixed: false, marksReached: false, soundOnMistake: true,
                        soundOnReached: true, vibrationOnMistake: false, resultShown: true, countdownSeconds: 0),
        display: .init(sheetWidthPoints: 370, circleDiameter: 0.19, aspectRatio: 0.55),
        environment: .init(app: "tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPhone17,3", system: "iOS",
                           systemVersion: "27.0", displayHz: nil, onsetClock: "frame", responseClock: "touch"),
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000003")!)
}

/// Π-01: a researcher's own test, the short form with Greek letters, tapped
/// to the end on a phone.
private func aTestInAnotherAlphabet() throws -> TrailSessionRecord {
    var definition = try TrailDefinition.bundled("trail-making-short")
    definition.id = "trail-making-short-el"
    definition.version = "0.1.0"
    definition.name = ["en": "Trail making, short form, Greek letters"]
    definition.series["letters"] = .init(labels: ["*": ["α", "β", "γ", "δ", "ε", "ζ", "η", "θ", "ι", "κ", "λ", "μ"]])
    definition.texts["it"] = nil
    try #require(definition.problems().isEmpty)
    let plan = try TrailPlan(definition: definition, language: "en", seed: 31)
    let runs = plan.sheets.map { tapped($0, onset: 8, step: $0.partID == "A" ? 1.4 : 2.3) }
    return TrailSessionRecord(
        runs: runs, participant: "Π-01", startedAt: when(93_900), finishedAt: when(93_900 + 120.049),
        test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: "en"),
                    language: "en",
                    fileSHA256: "2c26b46b68ffc68ff99b453c1d30413413422d706483bfa0f98a5e886266e7ae"),
        settings: .init(input: .tap, seed: 31, seedFixed: true, marksReached: true, soundOnMistake: false,
                        soundOnReached: false, vibrationOnMistake: false, resultShown: false, countdownSeconds: 3),
        display: .init(sheetWidthPoints: 370, circleDiameter: 0.19, aspectRatio: 0.55, pointsPerInch: 153.33,
                       densityBasis: .deviceType),
        // A later measurement version than the first session's, and no time point.
        environment: .init(app: "tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPhone17,3", system: "iOS",
                           systemVersion: "27.0", displayHz: 120, onsetClock: "frame", responseClock: "touch",
                           windowWidth: 402, windowHeight: 874, textScale: 1.35, measurementVersion: 2),
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000004")!)
}

/// The four example sessions, not in the order they were run.
func exampleSessions() throws -> [TrailSessionRecord] {
    [try stoppedOnAPhone(), try tappedOnATablet(), try aTestInAnotherAlphabet(), try drawnUntilTheTimeRanOut()]
}

private func shared(_ name: String, _ kind: String) throws -> Data {
    try Data(contentsOf: try #require(Bundle.module.url(forResource: name, withExtension: kind)))
}

@Test func theEngineRecordsWhatTheSharedExamplesSay() throws {
    let examples = try TrailSessionRecord.loadAll(from: shared("export-sessions", "json"))
    let made = try exampleSessions().sorted { $0.startedAt < $1.startedAt }
    #expect(examples.map(\.participant) == ["P01", "K-07, \"pilot\"", "", "Π-01"])
    #expect(examples == made)

    // What the examples are there to show.
    let drawn = examples[1]
    #expect(drawn.tools == [.finger, .pencil] && drawn.sheets[1].strokeTools == [.finger, .pencil])
    #expect(drawn.sheets[1].liftsMs.count == 1 && drawn.sheets[3].mistakes.count == 1)
    #expect(drawn.summary.parts[1].timedOut && drawn.summary.parts[1].reached == 15)
    #expect(drawn.summary.parts[1].totalMs == nil && drawn.summary.differenceMs == nil)
    #expect(examples[0].sheets[3].result.misses == 1 && examples[0].sheets[3].result.mistakes == 1)
    #expect(examples[0].sheets[3].interruptions.map(\.kind) == [.stopQuestion, .appInactive])
    #expect(examples[0].sheets[3].result.interruptions == 2 && examples[0].summary.parts[1].interruptedMs == 11000)
    #expect(drawn.sheets[3].interruptions == [.init(kind: .appInactive, fromMs: 41000, toMs: 300_000)])
    #expect(drawn.summary.parts[1].interruptedMs == 259_000 && drawn.summary.parts[0].interruptedMs == 0)
    #expect(examples[2].summary.parts.map(\.id) == ["A"] && examples[2].sheets.count == 3)
    #expect(examples[2].display.circleDiameterMm == nil && examples[2].environment.displayHz == nil)
    #expect(examples[3].sheets[3].sheet.targets[1].label == "α")
    // Two sessions have a time point and two a measurement version; one has both.
    #expect(examples.map(\.timePoint) == ["before", "after", nil, nil])
    #expect(examples.map(\.environment.measurementVersion) == [1, nil, nil, 2])
}

@Test func theSharedExamplesGiveTheSharedTables() throws {
    let examples = try TrailSessionRecord.loadAll(from: shared("export-sessions", "json"))
    // Whatever order the sessions come in, the tables are the same.
    for records in [examples, examples.reversed()] {
        #expect(TrailSessionRecord.sessionsCSV(records) == String(decoding: try shared("export-sessions", "csv"), as: UTF8.self))
        #expect(TrailSessionRecord.targetsCSV(records) == String(decoding: try shared("export-targets", "csv"), as: UTF8.self))
    }
}

@Test func theSessionsFileTheAppWritesHoldsWhatTheSharedOneHolds() throws {
    // Not byte for byte: another platform may order the fields and write the
    // numbers in its own way. The same values, read back.
    let file = try shared("export-sessions", "json")
    let written = try TrailSessionRecord.jsonData(for: TrailSessionRecord.loadAll(from: file).reversed())
    let one = try JSONSerialization.jsonObject(with: file) as? NSArray
    let other = try JSONSerialization.jsonObject(with: written) as? NSArray
    #expect(one != nil && one == other)
}

@Test func theExamplesCanBeWrittenAgain() throws {
    guard let folder = ProcessInfo.processInfo.environment["TMT_WRITE_EXAMPLES"] else { return }
    let directory = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let records = try exampleSessions()
    try TrailSessionRecord.jsonData(for: records).write(to: directory.appendingPathComponent("sessions.json"))
    try Data(TrailSessionRecord.sessionsCSV(records).utf8).write(to: directory.appendingPathComponent("sessions.csv"))
    try Data(TrailSessionRecord.targetsCSV(records).utf8).write(to: directory.appendingPathComponent("targets.csv"))
}
