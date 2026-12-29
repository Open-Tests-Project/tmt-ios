import Foundation
import OpenTestsKit
import Testing
@testable import TMTCore

let testEnvironment = RunEnvironment(
    app: "tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPad16,3", system: "iPadOS", systemVersion: "27.0",
    displayHz: 120, onsetClock: "frame", responseClock: "touch")

/// A session of the standard test in which every circle is tapped one second
/// after the one before, with one mistake in part B. Part B can stop after 20
/// circles: left there, or tried again with the pencil after its five minutes.
func session(seed: UInt32 = 5, participant: String = "P01", start: TimeInterval = 1_800_000_000,
             finishPartB: Bool = true, partBRunsOutOfTime: Bool = false,
             handUsed: TrailSessionRecord.Hand? = nil,
             writingHand: TrailSessionRecord.WritingHand? = nil,
             timePoint: String? = nil, environment: RunEnvironment = testEnvironment) throws -> TrailSessionRecord {
    let definition = try standard()
    let plan = try TrailPlan(definition: definition, language: "en", seed: seed)
    var runs: [TrailRun] = []
    for sheet in plan.sheets {
        var run = TrailRun(sheet: sheet, input: .tap)
        run.appeared(at: 50)
        var time = 50.0
        for (index, target) in sheet.targets.enumerated() {
            if sheet.partID == "B", !sheet.isPractice {
                if index == 3 {
                    time += 0.5
                    _ = run.tap(at: sheet.targets[6].point, time: time)
                }
                if index == 20, partBRunsOutOfTime {
                    _ = run.tap(at: target.point, time: 50 + 300.5, tool: .pencil)
                    break
                }
                if index == 20, !finishPartB { break }
            }
            time += sheet.partID == "B" ? 2 : 1
            _ = run.tap(at: target.point, time: time)
        }
        runs.append(run)
    }
    return TrailSessionRecord(
        runs: runs, participant: participant, startedAt: Date(timeIntervalSince1970: start),
        finishedAt: Date(timeIntervalSince1970: start + 200), 
        test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: "en"),
                    language: "en", fileSHA256: nil),
        settings: .init(input: .tap, seed: seed, seedFixed: true, marksReached: true, soundOnMistake: false,
                        soundOnReached: false, vibrationOnMistake: false, resultShown: false, countdownSeconds: 3),
        display: .init(sheetWidthPoints: 700, circleDiameter: 0.1, aspectRatio: 0.75, pointsPerInch: 132,
                       densityBasis: .deviceType),
        environment: environment, handUsed: handUsed, writingHand: writingHand, timePoint: timePoint)
}

@Test func theTimePointIsSavedWithoutSpacesAroundItAndLeftOutWhenEmpty() throws {
    let labelled = try session(timePoint: "  after ")
    #expect(labelled.timePoint == "after")
    let text = String(decoding: try labelled.jsonData(), as: UTF8.self)
    #expect(text.contains("\"timePoint\" : \"after\""))
    #expect(try TrailSessionRecord.load(from: labelled.jsonData()).timePoint == "after")

    for none in [nil, "", "  \n"] as [String?] {
        let record = try session(timePoint: none)
        #expect(record.timePoint == nil)
        #expect(!String(decoding: try record.jsonData(), as: UTF8.self).contains("timePoint"))
    }

    // Both tables carry it, in their last column but the sessions table's measurement version.
    let other = try session(participant: "P02", start: 1_800_000_500)
    let sessions = rows(TrailSessionRecord.sessionsCSV([labelled, other]))
    #expect(sessions[0].suffix(2) == ["time_point", "measurement_version"])
    #expect(sessions[1].suffix(2) == ["after", ""] && sessions[2].suffix(2) == ["", ""])
    let targets = rows(TrailSessionRecord.targetsCSV([labelled, other]))
    #expect(targets[0].last == "time_point")
    let ofLabelled = targets.dropFirst().filter { $0[1] == "P01" }, ofOther = targets.dropFirst().filter { $0[1] == "P02" }
    #expect(!ofLabelled.isEmpty && ofLabelled.allSatisfy { $0.last == "after" })
    #expect(!ofOther.isEmpty && ofOther.allSatisfy { $0.last == "" })
}

@Test func aSelectionByTimePointHoldsTheSessionsThatHaveIt() throws {
    let saved = [try session(timePoint: "before"), try session(participant: "P02", start: 1_800_000_500, timePoint: "after"),
                 try session(participant: "P03", start: 1_800_001_000)]
    func held(_ points: [String]) -> [String] {
        TrailSessionRecord.held(by: ExportSelection(timePoints: points), among: saved).map(\.participant)
    }
    #expect(held(["before"]) == ["P01"])
    #expect(held(["after", ""]) == ["P02", "P03"])
    #expect(held([""]) == ["P03"])
    #expect(held(["Before"]).isEmpty)
    #expect(TrailSessionRecord.held(by: ExportSelection(), among: saved).count == 3)
}

@Test func theMeasurementVersionIsSavedAndWrittenToTheSessionsTable() throws {
    var measured = testEnvironment
    measured.measurementVersion = 3
    let record = try session(environment: measured)
    #expect(String(decoding: try record.jsonData(), as: UTF8.self).contains("\"measurementVersion\" : 3"))
    #expect(try TrailSessionRecord.load(from: record.jsonData()).environment.measurementVersion == 3)

    // A session saved before the app wrote the number is read, and its column is empty.
    let earlier = try session(participant: "P02", start: 1_800_000_500)
    #expect(earlier.environment.measurementVersion == nil)
    #expect(!String(decoding: try earlier.jsonData(), as: UTF8.self).contains("measurementVersion"))
    #expect(try TrailSessionRecord.load(from: earlier.jsonData()) == earlier)
    let table = rows(TrailSessionRecord.sessionsCSV([record, earlier]))
    #expect(table[0].last == "measurement_version" && table[1].last == "3" && table[2].last == "")

    // The number the app saves is a whole number from 1.
    #expect(measurementVersion >= 1)
}

@Test func theHandsAreSavedWhenTheResearcherRecordedThem() throws {
    let record = try session(handUsed: .left, writingHand: .both)
    let table = rows(TrailSessionRecord.sessionsCSV([record, try session(participant: "P02", start: 1_800_000_500)]))
    let first = Dictionary(uniqueKeysWithValues: zip(table[0], table[1]))
    let second = Dictionary(uniqueKeysWithValues: zip(table[0], table[2]))
    #expect(first["hand_used"] == "left" && first["writing_hand"] == "both")
    #expect(second["hand_used"] == "" && second["writing_hand"] == "")
    let read = try TrailSessionRecord.load(from: record.jsonData())
    #expect(read.handUsed == .left && read.writingHand == .both)
    #expect(try TrailSessionRecord.load(from: session().jsonData()).handUsed == nil)
}

@Test func theSummaryGivesBothPartsTheirDifferenceAndTheirRatio() throws {
    let record = try session()
    #expect(record.sheets.count == 4)
    #expect(record.summary.parts.map(\.id) == ["A", "B"])
    #expect(record.summary.parts[0].totalMs == 25_000)
    #expect(record.summary.parts[1].totalMs == 50_500)
    #expect(record.summary.parts[1].mistakes == 1)
    #expect(record.summary.differenceMs == 25_500)
    #expect(record.summary.ratio == 2.02)
    #expect(abs(record.display.sheetHeightPoints - 933.333) < 0.001)
    #expect(record.display.circleDiameterPoints == 70)
    // 132 points to the inch: 70 points are 13.5 mm.
    #expect(record.display.circleDiameterMm == 13.5 && record.display.sheetWidthMm == 134.7)
    #expect(record.summary.parts[0].trailLength == record.sheets[1].sheet.trailLength)
    #expect(record.summary.parts[1].nearTrail == record.sheets[3].sheet.nearTrail)
}

@Test func withoutAKnownDensityThereAreNoMillimetres() {
    let display = TrailSessionRecord.Display(sheetWidthPoints: 700, circleDiameter: 0.1, aspectRatio: 0.75)
    #expect(display.pointsPerInch == nil && display.densityBasis == nil)
    #expect(display.circleDiameterMm == nil && display.sheetWidthMm == nil && display.sheetHeightMm == nil)
}

@Test func anUnfinishedPartHasNoTimeAndNoDifference() throws {
    let record = try session(finishPartB: false)
    #expect(record.summary.parts[1].completed == false)
    #expect(record.summary.parts[1].totalMs == nil)
    #expect(record.summary.differenceMs == nil && record.summary.ratio == nil)
    #expect(record.sheets[3].reachedMs.count == 20)
    #expect(record.summary.parts[1].reached == 20 && record.summary.parts[1].targets == 25)
    #expect(record.summary.parts[1].timedOut == false)
    #expect(record.summary.parts[0].reached == 25 && record.summary.parts[0].completed)
}

@Test func aPartThatRanOutOfTimeSaysSoAndHasNoTime() throws {
    let record = try session(partBRunsOutOfTime: true)
    let part = record.summary.parts[1]
    #expect(part.timedOut && !part.completed && part.reached == 20 && part.timeLimitSeconds == 300)
    #expect(part.totalMs == nil && record.summary.differenceMs == nil)
    // The touch that came too late is not in the data.
    #expect(record.sheets[3].taps.count == 21 && record.sheets[3].result.tools == [.finger])
    let table = rows(TrailSessionRecord.sessionsCSV([record]))
    let row = Dictionary(uniqueKeysWithValues: zip(table[0], table[1]))
    #expect(row["part_2_completed"] == "0" && row["part_2_timed_out"] == "1" && row["part_2_reached"] == "20")
    #expect(row["part_2_total_ms"] == "" && row["part_2_time_limit_s"] == "300")
    #expect(row["part_1_completed"] == "1" && row["part_1_timed_out"] == "0" && row["part_1_reached"] == "25")
}

@Test func aRecordReadsBackUnchanged() throws {
    let record = try session()
    let data = try record.jsonData()
    #expect(try TrailSessionRecord.load(from: data) == record)
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.contains("\"format\" : \"open-tests/trail-session\""))
    #expect(text.contains("\"startedAt\" : \"2027-01-15T08:00:00.000Z\""))
    #expect(text.contains("\"generator\" : \"untangle-2\""))
    #expect(text.contains("\"trailLengthBand\" : {"))
    #expect(text.contains("\"densityBasis\" : \"device-type\""))
    #expect(text.contains("\"tool\" : \"finger\"") && text.contains("\"reachMargin\" : 0.1"))
    #expect(text.contains("\"timeLimitSeconds\" : 300") && text.contains("\"countdownSeconds\" : 3"))

    let both = [try session(participant: "P02", start: 1_800_000_500), record]
    let all = try TrailSessionRecord.loadAll(from: TrailSessionRecord.jsonData(for: both))
    #expect(all.map(\.participant) == ["P01", "P02"])   // oldest first
}

@Test func recordsOfAnotherFormatAreRefused() throws {
    var record = try session()
    record.formatVersion = 2
    let data = try RecordCoding.encoder().encode(record)
    #expect(throws: TrailSessionRecord.RecordError.unsupportedFormat("open-tests/trail-session", 2)) {
        try TrailSessionRecord.load(from: data)
    }
    #expect(throws: TrailSessionRecord.RecordError.unsupportedFormat("open-tests/trail-session", 2)) {
        try TrailSessionRecord.loadAll(from: RecordCoding.encoder().encode([record]))
    }
    #expect(throws: (any Error).self) { try TrailSessionRecord.load(from: Data("[]".utf8)) }
}

/// Reads CSV text back into rows, with quoted fields.
func rows(_ csv: String) -> [[String]] {
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
    var characters = Array(csv)[...]
    while let character = characters.popFirst() {
        if quoted {
            if character == "\"" {
                if characters.first == "\"" { field.append("\""); characters.removeFirst() } else { quoted = false }
            } else { field.append(character) }
        } else if character == "\"" { quoted = true
        } else if character == "," { row.append(field); field = ""
        } else if character == "\n" { row.append(field); rows.append(row); row = []; field = ""
        } else { field.append(character) }
    }
    return rows
}

@Test func theSessionsFileHasOneRowPerSession() throws {
    let csv = TrailSessionRecord.sessionsCSV([try session(participant: "P02", start: 1_800_000_500), try session()])
    let table = rows(csv)
    #expect(table.count == 3)
    #expect(table[0] == TrailSessionRecord.sessionColumns)
    #expect(table.allSatisfy { $0.count == TrailSessionRecord.sessionColumns.count })
    let row = Dictionary(uniqueKeysWithValues: zip(table[0], table[1]))
    #expect(row["participant"] == "P01")
    #expect(row["input"] == "tap" && row["tools"] == "finger")
    #expect(row["countdown_s"] == "3" && row["reach_margin"] == "0.100")
    #expect(row["part_1_targets"] == "25" && row["part_1_reached"] == "25" && row["part_1_time_limit_s"] == "300")
    #expect(row["seed"] == "5" && row["seed_fixed"] == "1")
    #expect(row["part_1"] == "A" && row["part_1_total_ms"] == "25000.0" && row["part_1_mistakes"] == "0")
    #expect(row["part_2"] == "B" && row["part_2_total_ms"] == "50500.0" && row["part_2_mistakes"] == "1")
    #expect(row["difference_ms"] == "25500.0" && row["ratio"] == "2.0200")
    #expect(row["circle_diameter_pt"] == "70.0" && row["display_hz"] == "120")
    #expect(row["circle_diameter_mm"] == "13.5" && row["sheet_width_mm"] == "134.7" && row["sheet_height_mm"] == "179.6")
    #expect(row["density_basis"] == "device-type")
    let lengthA = try #require(Double(row["part_1_trail_length"]!)), lengthB = try #require(Double(row["part_2_trail_length"]!))
    #expect((5.95...6.25).contains(lengthA) && (5.95...6.25).contains(lengthB))
    #expect(Int(row["part_1_near_trail"]!) != nil && Int(row["part_2_near_trail"]!) != nil)
    #expect(row["test_file_sha256"] == "")
    #expect(row["device_model"] == "iPad16,3")
    #expect(row["duration_s"] == "200.0")
}

@Test func theTargetsFileHasOneRowPerCircle() throws {
    let record = try session(finishPartB: false)
    let table = rows(TrailSessionRecord.targetsCSV([record]))
    #expect(table[0] == TrailSessionRecord.targetColumns)
    #expect(table.count == 1 + 8 + 25 + 8 + 25)
    #expect(table.allSatisfy { $0.count == TrailSessionRecord.targetColumns.count })
    let named = table.dropFirst().map { Dictionary(uniqueKeysWithValues: zip(table[0], $0)) }

    let first = named[0]
    #expect(first["part"] == "A" && first["practice"] == "1" && first["position"] == "1" && first["label"] == "1")
    #expect(first["distance"] == "" && first["reached_ms"] == "1000.0" && first["segment_ms"] == "1000.0")
    #expect(Double(first["trail_length"]!)! > 1 && Int(first["near_trail"]!) != nil)
    let second = named[1]
    #expect(second["segment_ms"] == "1000.0")
    #expect(Double(second["distance"]!)! > 0.15)

    let partB = named.filter { $0["part"] == "B" && $0["practice"] == "0" }
    #expect(partB.count == 25)
    #expect(partB[1]["label"] == "A")
    // The mistake was made while the fourth circle was due, and cost half a second.
    #expect(partB[3]["mistakes_before"] == "1" && partB[3]["segment_ms"] == "2500.0")
    #expect(partB.filter { $0["mistakes_before"] == "1" }.count == 1)
    // The part stopped after 20 circles: the rest have no times.
    #expect(partB[19]["reached_ms"] != "" && partB[20]["reached_ms"] == "" && partB[20]["segment_ms"] == "")
    #expect(partB[24]["x"] != "")
}

@Test func sessionsAreKeptInTheSharedArchive() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let archive = RecordArchive<TrailSessionRecord>(directory: directory)
    let older = try session()
    let newer = try session(participant: "P02", start: 1_800_000_500)
    try archive.save(older)
    try archive.save(newer)
    #expect(archive.loadAll() == [newer, older])
    try archive.delete(id: older.id)
    #expect(archive.loadAll().map(\.participant) == ["P02"])
}

@Test func aDrawnSessionKeepsItsPath() throws {
    let definition = try standard()
    let sheet = try TrailPlan(definition: definition, language: "en", seed: 3).sheets[0]
    var run = TrailRun(sheet: sheet, input: .draw)
    run.appeared(at: 0)
    _ = run.strokeBegan(at: sheet.targets[0].point, time: 1)
    for (index, target) in sheet.targets.enumerated().dropFirst() {
        _ = run.strokeMoved(to: target.point, time: 1 + Double(index))
    }
    run.strokeEnded(at: 9)
    let entry = TrailSessionRecord.Sheet(run: run)
    #expect(entry.path.count == 8 && entry.taps.isEmpty)
    #expect(entry.strokeTools == [.finger] && entry.result.tools == [.finger])
    #expect(entry.result.completed && entry.result.pathLength != nil)
    let data = try RecordCoding.encoder().encode(entry)
    #expect(try RecordCoding.decoder().decode(TrailSessionRecord.Sheet.self, from: data) == entry)
}
