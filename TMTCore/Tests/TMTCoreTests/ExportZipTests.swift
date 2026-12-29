import Foundation
import OpenTestsKit
import Testing
@testable import TMTCore

// The export as a researcher takes it away: which saved sessions a selection
// holds, by the shared cases (`trail-making/export/selection-cases.json`),
// and the one zip, made here from the shared example sessions.
//
// The shared repository's scripts/check_zip.py says whether a zip is one any
// reader opens and whether its tables are those the reference writes. To
// give it a zip made by this core:
//     TMT_WRITE_ZIP=/some/folder swift test --filter theZipCanBeWrittenForTheSharedCheck
//     python3 ../open-tests-spec/scripts/check_zip.py /some/folder/tmt-export-*.zip

private func shared(_ name: String, _ kind: String) throws -> Data {
    try Data(contentsOf: try #require(Bundle.module.url(forResource: name, withExtension: kind)))
}

private func savedSessions() throws -> [TrailSessionRecord] {
    try TrailSessionRecord.loadAll(from: shared("export-sessions", "json"))
}

private let rome: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    return calendar
}()

private let app = RunEnvironment(
    app: "org.open-tests.tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPad16,3", system: "iPadOS",
    systemVersion: "27.0", displayHz: 120, onsetClock: "frame", responseClock: "touch")

private let exported = Date(timeIntervalSince1970: 1_800_345_900)   // 2027-01-19T08:05:00Z

@Suite("Export zip")
struct ExportZipTests {
    @Test func aSelectionHoldsTheSessionsTheSharedCasesSay() throws {
        let saved = try savedSessions()
        let document = try #require(JSONSerialization.jsonObject(
            with: shared("export-selection-cases", "json")) as? [String: Any])
        #expect(document["format"] as? String == "open-tests/trail-selection-cases")
        #expect(document["formatVersion"] as? Int == 1)
        let cases = try #require(document["cases"] as? [[String: Any]])
        #expect(cases.count == 19)
        // Seven of them choose by time point, with the empty text for a session that has none.
        #expect(cases.filter { ($0["selection"] as? [String: Any])?["timePoints"] != nil }.count == 7)
        for item in cases {
            let name = try #require(item["name"] as? String)
            let written = try #require(item["selection"])
            let selection = try #require(ExportSelection(json: written), "\(name)")
            let expected = try #require(item["sessions"] as? [Int])
            let held = Set(TrailSessionRecord.held(by: selection, among: saved).map(\.id))
            let places = saved.indices.filter { held.contains(saved[$0].id) }
            #expect(places == expected, "\(name)")
        }
    }

    @Test func theZipHoldsWhatTheExportIsTheTablesAndTheSessions() throws {
        let saved = try savedSessions()
        let selection = ExportSelection(tests: ["trail-making"])
        let held = TrailSessionRecord.held(by: selection, among: saved)
        #expect(held.count == 2)
        // Given newest first, as the app keeps them: the export is oldest first.
        let bundle = try TrailSessionRecord.export(saved.reversed(), selection: selection, environment: app,
                                                   at: exported, calendar: rome)
        #expect(bundle.name == "tmt-export-20270119-0905.zip")
        let files = try #require(Zip.files(of: bundle.data))
        #expect(files.map(\.name) == [
            "tmt-export-20270119-0905.json", "tmt-sessions-20270119-0905.csv",
            "tmt-targets-20270119-0905.csv", "tmt-sessions-20270119-0905.json",
        ])
        #expect(files[1].data == Data(TrailSessionRecord.sessionsCSV(held).utf8))
        #expect(files[2].data == Data(TrailSessionRecord.targetsCSV(held).utf8))
        #expect(try TrailSessionRecord.loadAll(from: files[3].data).map(\.id) == held.map(\.id))

        let about = try #require(JSONSerialization.jsonObject(with: files[0].data) as? [String: Any])
        #expect(about["format"] as? String == "open-tests/trail-export")
        #expect(about["app"] as? String == "org.open-tests.tmt")
        #expect(about["sessions"] as? Int == 2)
        #expect(about["savedSessions"] as? Int == 4)
        let written = try #require(about["selection"])
        #expect(ExportSelection(json: written) == selection)
    }

    /// With every session asked for, the tables are the shared examples,
    /// byte for byte, and the selection is written as `{}`.
    @Test func everySessionGivesTheSharedTables() throws {
        let saved = try savedSessions()
        let bundle = try TrailSessionRecord.export(saved, environment: app, at: exported, calendar: rome)
        let files = try #require(Zip.files(of: bundle.data))
        #expect(files[1].data == (try shared("export-sessions", "csv")))
        #expect(files[2].data == (try shared("export-targets", "csv")))
        let about = try #require(JSONSerialization.jsonObject(with: files[0].data) as? [String: Any])
        #expect((about["selection"] as? [String: Any])?.isEmpty == true)
        #expect(about["sessions"] as? Int == 4)
        #expect(about["savedSessions"] as? Int == 4)
    }

    @Test func aSelectionThatHoldsNoSessionGivesNoExport() throws {
        let saved = try savedSessions()
        #expect(throws: ExportBundle.Failure.noSession) {
            try TrailSessionRecord.export(saved, selection: ExportSelection(tests: ["another-test"]),
                                          environment: app, at: exported, calendar: rome)
        }
    }

    @Test func theZipCanBeWrittenForTheSharedCheck() throws {
        guard let folder = ProcessInfo.processInfo.environment["TMT_WRITE_ZIP"] else { return }
        let saved = try savedSessions()
        let selections = [
            ExportSelection(),
            ExportSelection(tests: ["trail-making-short", "trail-making-short-el"],
                            from: Timestamp.date("2027-01-16T10:05:00.000Z"),
                            before: Timestamp.date("2027-01-17T00:00:00.000Z")),
        ]
        for (place, selection) in selections.enumerated() {
            // A minute apart, so that the two zips have names of their own.
            let bundle = try TrailSessionRecord.export(saved, selection: selection, environment: app,
                                                       at: exported.addingTimeInterval(Double(place) * 60), calendar: rome)
            try bundle.data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(bundle.name))
        }
    }
}
