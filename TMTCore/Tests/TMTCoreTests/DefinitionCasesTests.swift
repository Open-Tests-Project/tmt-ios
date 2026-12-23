import Foundation
import Testing
@testable import TMTCore

/// The shared cases: test files every app must refuse, each with what is wrong
/// with it, and files every app must accept. The file comes from the shared
/// repository (`trail-making/cases/definition-cases.json`) and is the same for
/// every platform.
struct DefinitionCases: Decodable {
    struct Case: Decodable {
        var name: String
        var base: String?
        var changes: [Change]?
        var text: String?
        var problems: [[String: JSONValue]]
    }

    struct Change: Decodable {
        var set: String?
        var to: JSONValue?
        var remove: String?
    }

    var codes: [String: String]
    var cases: [Case]
}

/// Any JSON value, kept as it was written.
enum JSONValue: Decodable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    /// The value as `JSONSerialization` wants it.
    var plain: Any {
        switch self {
        case .null: NSNull()
        case let .bool(value): value
        case let .number(value): value == value.rounded() && abs(value) < 1e15 ? Int(value) as Any : value as Any
        case let .string(value): value
        case let .array(values): values.map(\.plain)
        case let .object(members): members.mapValues(\.plain)
        }
    }

    /// The value as it stands in a problem: "13" for 13, the text for a text.
    var word: String {
        switch self {
        case let .string(value): value
        case let .number(value): value == value.rounded() ? String(Int(value)) : String(value)
        case let .bool(value): String(value)
        default: "?"
        }
    }
}

/// Puts `value` at a JSON Pointer (RFC 6901), or removes what is there when
/// `value` is nil.
private func change(_ node: Any, at steps: ArraySlice<String>, to value: Any?) throws -> Any {
    struct BadPointer: Error {}
    guard let step = steps.first else { throw BadPointer() }
    let rest = steps.dropFirst()
    if var members = node as? [String: Any] {
        if rest.isEmpty {
            members[step] = value
        } else {
            guard let child = members[step] else { throw BadPointer() }
            members[step] = try change(child, at: rest, to: value)
        }
        return members
    }
    guard var items = node as? [Any], let index = Int(step), index <= items.count else { throw BadPointer() }
    if rest.isEmpty {
        if let value {
            if index == items.count { items.append(value) } else { items[index] = value }
        } else {
            guard index < items.count else { throw BadPointer() }
            items.remove(at: index)
        }
    } else {
        guard index < items.count else { throw BadPointer() }
        items[index] = try change(items[index], at: rest, to: value)
    }
    return items
}

private func steps(_ pointer: String) -> ArraySlice<String> {
    ArraySlice(pointer.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map {
        $0.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
    })
}

extension DefinitionCases.Case {
    /// The file the case describes.
    func file() throws -> Data {
        if let text { return Data(text.utf8) }
        let bundled = try TrailDefinition.bundled(try #require(base))
        var document = try JSONSerialization.jsonObject(with: JSONEncoder().encode(bundled))
        for step in changes ?? [] {
            if let pointer = step.set {
                // "to": null arrives here as no value at all.
                document = try change(document, at: steps(pointer), to: (step.to ?? .null).plain)
            } else {
                document = try change(document, at: steps(try #require(step.remove)), to: nil)
            }
        }
        return try JSONSerialization.data(withJSONObject: document)
    }

    /// What the case expects, one line for each problem, sorted.
    var expected: [String] {
        problems.map { problem in
            let code = problem["code"]?.word ?? "?"
            // How an app words what it could not read is its own.
            let values = code == "unreadable" ? [:] : problem.filter { $0.key != "code" }.mapValues(\.word)
            return line(code, values)
        }.sorted()
    }
}

private func line(_ code: String, _ values: [String: String]) -> String {
    ([code] + values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }).joined(separator: " ")
}

extension TrailDefinition.Problem {
    /// The problem under its shared code, with the values that say where it is.
    var shared: String {
        switch self {
        case .unreadable: line("unreadable", [:])
        case let .notATrailDefinition(format): line("notATrailDefinition", ["format": format])
        case let .unsupportedVersion(version): line("unsupportedVersion", ["version": String(version)])
        case .missingID: line("missingID", [:])
        case .missingVersion: line("missingVersion", [:])
        case .noParts: line("noParts", [:])
        case let .repeatedPart(part): line("repeatedPart", ["part": part])
        case let .defaultLanguageWithoutTexts(language): line("defaultLanguageWithoutTexts", ["language": language])
        case let .missingName(language): line("missingName", ["language": language])
        case let .partWithoutSeries(part): line("partWithoutSeries", ["part": part])
        case let .unknownSeries(part, series): line("unknownSeries", ["part": part, "series": series])
        case let .seriesNeedsNumbersOrLabels(series): line("seriesNeedsNumbersOrLabels", ["series": series])
        case let .seriesTooShort(part, series, language, needed):
            line("seriesTooShort", ["part": part, "series": series, "language": language, "needed": String(needed)])
        case let .tooFewTargets(part): line("tooFewTargets", ["part": part])
        case let .practiceOutOfRange(part): line("practiceOutOfRange", ["part": part])
        case let .repeatedLabel(part, language, label):
            line("repeatedLabel", ["part": part, "language": language, "label": label])
        case let .labelTooLong(part, language, label):
            line("labelTooLong", ["part": part, "language": language, "label": label])
        case let .missingPartTexts(part, language): line("missingPartTexts", ["part": part, "language": language])
        case let .emptyText(language, text): line("emptyText", ["language": language, "text": text])
        case .sheetShapeOutOfRange: line("sheetShapeOutOfRange", [:])
        case .circleSizeOutOfRange: line("circleSizeOutOfRange", [:])
        case .reachMarginOutOfRange: line("reachMarginOutOfRange", [:])
        case let .timeLimitOutOfRange(part): line("timeLimitOutOfRange", ["part": part])
        case let .trailLengthOutOfOrder(part): line("trailLengthOutOfOrder", ["part": part])
        case let .sheetCannotBeMade(part, targets):
            line("sheetCannotBeMade", ["part": part, "targets": String(targets)])
        case let .trailLengthCannotBeMet(part): line("trailLengthCannotBeMet", ["part": part])
        }
    }

    var code: String { String(shared.prefix { $0 != " " }) }
}

/// Everything wrong with a file, as the shared cases name it: the list of
/// `problems()` when the file can be read as a definition, otherwise the one
/// reason `load` gives.
private func found(in file: Data) -> [String] {
    do {
        _ = try TrailDefinition.load(from: file)
        return []
    } catch let first as TrailDefinition.Problem {
        guard let definition = try? JSONDecoder().decode(TrailDefinition.self, from: file),
              definition.format == TrailDefinition.format,
              definition.formatVersion == TrailDefinition.currentFormatVersion else {
            return [first.shared]
        }
        return definition.problems().map(\.shared).sorted()
    } catch {
        return ["an error that is not a Problem: \(error)"]
    }
}

private func sharedCases() throws -> DefinitionCases {
    let url = try #require(Bundle.module.url(forResource: "definition-cases", withExtension: "json"))
    return try JSONDecoder().decode(DefinitionCases.self, from: Data(contentsOf: url))
}

@Test func everySharedCaseIsRefusedOrAcceptedAsItSays() throws {
    let shared = try sharedCases()
    #expect(shared.cases.count >= 40)
    #expect(shared.cases.filter(\.problems.isEmpty).count >= 8)
    for item in shared.cases {
        #expect(found(in: try item.file()) == item.expected, "\(item.name)")
    }
}

@Test func theSharedCasesAndTheCoreKnowTheSameProblems() throws {
    let shared = try sharedCases()
    // One of each kind, so that a problem added to the core without a shared
    // code, or a code no app can give, is noticed here.
    let all: [TrailDefinition.Problem] = [
        .notATrailDefinition(""), .unsupportedVersion(0), .unreadable(""), .missingID, .missingVersion, .noParts,
        .repeatedPart(""), .defaultLanguageWithoutTexts(""), .missingName(language: ""), .partWithoutSeries(""),
        .unknownSeries(part: "", series: ""), .seriesNeedsNumbersOrLabels(""),
        .seriesTooShort(part: "", series: "", language: "", needed: 0), .tooFewTargets(part: ""),
        .practiceOutOfRange(part: ""), .repeatedLabel(part: "", language: "", label: ""),
        .labelTooLong(part: "", language: "", label: ""), .missingPartTexts(part: "", language: ""),
        .emptyText(language: "", text: ""), .sheetShapeOutOfRange, .circleSizeOutOfRange, .reachMarginOutOfRange,
        .timeLimitOutOfRange(part: ""), .trailLengthOutOfOrder(part: ""), .sheetCannotBeMade(part: "", targets: 0),
        .trailLengthCannotBeMet(part: ""),
    ]
    #expect(Set(all.map(\.code)) == Set(shared.codes.keys))
    // Every code is met by at least one case.
    let met = Set(shared.cases.flatMap { $0.problems.compactMap { $0["code"]?.word } })
    #expect(met == Set(shared.codes.keys))
}
