import Foundation
import Testing
@testable import TMTCore

/// The shared cases of touches: sheets with scripted touches, each with what
/// an app answers to every touch and what a saved session then holds for the
/// sheet. The file comes from the shared repository
/// (`trail-making/cases/touch-cases.json`), which describes its format, and
/// is the same for every platform. They are the rules of SPEC.md, "What a
/// touch means", as cases.
struct TouchCases: Decodable {
    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Sheet: Decodable, Sendable {
            var aspectRatio: Double
            var circleDiameter: Double
            var reachMargin: Double?
            var timeLimitSeconds: Double?
            var circles: [[Double]]
        }

        var name: String
        var sheet: Sheet
        var input: TrailInput
        var events: [[String: JSONValue]]
        var saves: [String: JSONValue]

        var testDescription: String { name }
    }

    var format: String
    var formatVersion: Int
    var cases: [Case]

    static func load() throws -> TouchCases {
        let url = try #require(Bundle.module.url(forResource: "touch-cases", withExtension: "json"))
        return try JSONDecoder().decode(TouchCases.self, from: Data(contentsOf: url))
    }

    static let cases: [Case] = (try? load().cases) ?? []
}

extension JSONValue: @unchecked Sendable {}

private extension JSONValue {
    var number: Double? { if case let .number(value) = self { value } else { nil } }
    var string: String? { if case let .string(value) = self { value } else { nil } }
    var point: SheetPoint? {
        guard case let .array(values) = self, values.count == 2, let x = values[0].number, let y = values[1].number else { return nil }
        return SheetPoint(x: x, y: y)
    }
}

/// What the engine answers, as the cases write it.
private func word(_ outcome: TrailRun.Outcome) -> String {
    switch outcome {
    case .none: "none"
    case let .reached(index): "reached \(index)"
    case .finished: "finished"
    case let .mistake(index): "mistake \(index)"
    case .detached: "detached"
    case .timeRanOut: "timeRanOut"
    }
}

@Suite("Shared cases of touches on a sheet")
struct TouchCasesTests {
    @Test func theFileOfCasesIsRead() throws {
        let file = try TouchCases.load()
        #expect(file.format == "open-tests/trail-touch-cases")
        #expect(file.formatVersion == 1)
        #expect(file.cases.count == 42)
        #expect(Set(file.cases.map(\.name)).count == file.cases.count, "two cases have the same name")
        #expect(file.cases.filter { $0.input == .draw }.count == 27)
        #expect(file.cases.reduce(0) { $0 + $1.events.count } == 334)
    }

    @Test(arguments: TouchCases.cases)
    func everyTouchIsAnsweredAndSavedAsTheCaseSays(_ item: TouchCases.Case) throws {
        let targets = item.sheet.circles.enumerated().map { index, centre in
            TrailSheet.Target(label: String(index + 1), x: centre[0], y: centre[1])
        }
        let sheet = TrailSheet(partID: "A", isPractice: false, seed: 0, sheetIndex: 0,
                               aspectRatio: item.sheet.aspectRatio, circleDiameter: item.sheet.circleDiameter,
                               reachMargin: item.sheet.reachMargin ?? 0, timeLimitSeconds: item.sheet.timeLimitSeconds,
                               targets: targets)
        var run = TrailRun(sheet: sheet, input: item.input)

        for (number, event) in item.events.enumerated() {
            let place = "event \(number + 1)"
            func tool() throws -> TrailTool {
                guard let name = event["tool"]?.string else { return .finger }
                return try #require(TrailTool(rawValue: name), "\(place): tool \(name)")
            }
            /// What the event gave: one word for a tap, a down or a passed limit, a list for a move.
            var gave: JSONValue?
            if let time = event["appeared"]?.number {
                run.appeared(at: time)
            } else if let point = event["tap"]?.point {
                gave = .string(word(run.tap(at: point, time: try #require(event["at"]?.number), tool: try tool())))
            } else if let point = event["down"]?.point {
                gave = .string(word(run.strokeBegan(at: point, time: try #require(event["at"]?.number), tool: try tool())))
            } else if let point = event["move"]?.point {
                gave = .array(run.strokeMoved(to: point, time: try #require(event["at"]?.number)).map { .string(word($0)) })
            } else if let time = event["up"]?.number {
                run.strokeEnded(at: time)
            } else if let name = event["interrupted"]?.string {
                let kind = try #require(TrailRun.Interruption.Kind(rawValue: name), "\(place): interruption \(name)")
                run.interrupted(kind, from: try #require(event["from"]?.number), to: try #require(event["to"]?.number))
            } else if event["limitPassed"] == .bool(true) {
                gave = .string(run.timeRanOut() ? "timeRanOut" : "none")
            } else {
                Issue.record("\(place) is of no kind known here: \(event.keys.sorted())")
            }
            if gave != nil || event["gives"] != nil {
                #expect(gave == event["gives"], "\(place) gives")
            }
            if let goBack = event["goBack"] {
                #expect(.bool(run.needsReturn) == goBack, "\(place): whether the line has to go back")
            } else {
                #expect(item.input == .tap, "\(place): a sheet that is drawn on says goBack at every event")
            }
        }

        // The sheet as a session saves it, without the sheet's own description.
        let file = try JSONEncoder().encode(TrailSessionRecord.Sheet(run: run))
        var saved = try JSONDecoder().decode([String: JSONValue].self, from: file)
        saved["sheet"] = nil
        #expect(Set(saved.keys) == Set(item.saves.keys))
        for key in item.saves.keys.sorted() {
            #expect(saved[key] == item.saves[key], "saves \(key)")
        }
    }
}
