import Foundation

/// A complete trail-making test as data: the `open-tests/trail-definition`
/// format, version 1.
///
/// A test has one or more parts. Each part is a sheet of circles to connect in
/// order; the order comes from one series (1, 2, 3 …) or from several taken in
/// turn (1, A, 2, B …). The sheets themselves are not in the file: they are
/// generated (see `SheetGenerator`) from the rules in `sheet`.
public struct TrailDefinition: Codable, Sendable, Equatable {
    public static let format = "open-tests/trail-definition"
    public static let currentFormatVersion = 1

    public var format: String
    public var formatVersion: Int
    public var id: String
    /// Change it when a test that has already collected data changes.
    public var version: String
    /// The test's name in each language.
    public var name: [String: String]
    /// The licence of the texts in this file.
    public var license: String
    public var sources: [String]
    /// Used when none of the participant's languages is available.
    public var defaultLanguage: String
    /// The series the parts draw their labels from, by name.
    public var series: [String: Series]
    public var parts: [Part]
    public var sheet: SheetRules
    /// What the participant reads, in each language.
    public var texts: [String: Texts]

    /// An ordered list of labels: counting numbers, or labels written out for
    /// each language (letters differ between alphabets).
    public struct Series: Codable, Sendable, Equatable {
        /// The series is the numbers from this one upwards.
        public var numbersFrom: Int?
        /// The labels in order, by language. The key `"*"` serves every
        /// language that has no list of its own.
        public var labels: [String: [String]]?

        public init(numbersFrom: Int) {
            self.numbersFrom = numbersFrom
            self.labels = nil
        }

        public init(labels: [String: [String]]) {
            self.numbersFrom = nil
            self.labels = labels
        }

        /// The first `count` labels, or nil when the series is shorter.
        func labels(_ count: Int, language: String) -> [String]? {
            if let numbersFrom {
                return (0..<count).map { String(numbersFrom + $0) }
            }
            guard let list = labels?[language] ?? labels?["*"], list.count >= count else { return nil }
            return Array(list.prefix(count))
        }
    }

    public struct Part: Codable, Sendable, Equatable {
        public var id: String
        /// Names of the series to take labels from, in turn.
        public var series: [String]
        /// Circles on the sheet.
        public var targets: Int
        /// Circles on the practice sheet shown before it; 0 for no practice.
        public var practiceTargets: Int
        /// When given, every timed sheet of the part has a trail whose length
        /// is inside this band. Parts that are to be compared (A and B) should
        /// have the same band.
        public var trailLength: LengthBand?
        /// When given, the timed sheet of the part ends this many seconds
        /// after it appeared, finished or not. Practice sheets have no limit.
        public var timeLimitSeconds: Double?

        public init(id: String, series: [String], targets: Int, practiceTargets: Int,
                    trailLength: LengthBand? = nil, timeLimitSeconds: Double? = nil) {
            self.id = id
            self.series = series
            self.targets = targets
            self.practiceTargets = practiceTargets
            self.trailLength = trailLength
            self.timeLimitSeconds = timeLimitSeconds
        }
    }

    /// The shortest and the longest trail a sheet may have, both included, in
    /// units of the sheet's width. The length is that of the straight lines
    /// from the first circle to the last.
    public struct LengthBand: Codable, Sendable, Equatable {
        public var from: Double
        public var to: Double

        public init(from: Double, to: Double) {
            self.from = from
            self.to = to
        }

        var range: ClosedRange<Double>? { from <= to ? from...to : nil }
    }

    public struct SheetRules: Codable, Sendable, Equatable {
        /// The sheet's width divided by its height. The sheet keeps this shape
        /// on every device and is scaled to fit the screen.
        public var aspectRatio: Double
        /// A circle's diameter, in units of the sheet's width.
        public var circleDiameter: Double
        /// How far outside its edge the circle that is due is still reached,
        /// in units of the circle's diameter; nothing when absent. A touch or
        /// a line that stops just short of the circle then counts. A wrong
        /// circle is a mistake only when the circle itself is entered.
        public var reachMargin: Double?

        public init(aspectRatio: Double, circleDiameter: Double, reachMargin: Double? = nil) {
            self.aspectRatio = aspectRatio
            self.circleDiameter = circleDiameter
            self.reachMargin = reachMargin
        }
    }

    public struct Texts: Codable, Sendable, Equatable {
        /// One sentence about the test, for lists of tests.
        public var about: String?
        /// How to answer by touching each circle, and what happens on a mistake.
        public var howToTap: String
        /// How to answer by drawing a line, and what happens on a mistake.
        public var howToDraw: String
        /// By part id.
        public var parts: [String: PartTexts]
        /// Shown when the last sheet is done.
        public var finished: String
    }

    /// Instructions of one part. `{sequence}` is replaced by the first labels
    /// of the sheet ("1, A, 2, B, 3, C"), `{first}` and `{last}` by its first
    /// and last label.
    public struct PartTexts: Codable, Sendable, Equatable {
        public var title: String
        /// Before the practice sheet.
        public var practice: String
        /// Before the sheet that is timed.
        public var trial: String
    }
}

// MARK: - Labels

extension TrailDefinition {
    public var languages: [String] { texts.keys.sorted() }

    /// The best language for the participant: the first of `preferred` that
    /// the test has (comparing the language code only), else the default.
    public func language(for preferred: [String]) -> String {
        for candidate in preferred {
            let code = candidate.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? candidate
            if texts[candidate] != nil { return candidate }
            if texts[code] != nil { return code }
        }
        return defaultLanguage
    }

    public func displayName(in language: String) -> String {
        name[language] ?? name[defaultLanguage] ?? id
    }

    /// The labels of a sheet in trail order: the part's series taken in turn.
    public func labels(for part: Part, count: Int, language: String) throws -> [String] {
        guard !part.series.isEmpty else { throw Problem.partWithoutSeries(part.id) }
        var lists: [[String]] = []
        for (turn, name) in part.series.enumerated() {
            guard let series = series[name] else { throw Problem.unknownSeries(part: part.id, series: name) }
            // The series that come first in the turn may need one label more.
            let needed = max(0, count - turn + part.series.count - 1) / part.series.count
            guard let list = series.labels(needed, language: language) else {
                throw Problem.seriesTooShort(part: part.id, series: name, language: language, needed: needed)
            }
            lists.append(list)
        }
        return (0..<count).map { lists[$0 % lists.count][$0 / lists.count] }
    }

    /// The instruction text with its placeholders filled in. `{sequence}` is
    /// the start of the trail: up to six labels, and never the last two, so
    /// that "… and so on, up to …" still has somewhere to go.
    public static func fill(_ text: String, labels: [String]) -> String {
        let shown = min(6, max(2, labels.count - 2))
        return text.replacingOccurrences(of: "{sequence}", with: labels.prefix(shown).joined(separator: ", "))
            .replacingOccurrences(of: "{first}", with: labels.first ?? "")
            .replacingOccurrences(of: "{last}", with: labels.last ?? "")
    }
}

// MARK: - Reading and checking

extension TrailDefinition {
    /// What is wrong with a definition, in words a researcher can act on.
    public enum Problem: Error, Equatable, CustomStringConvertible {
        case notATrailDefinition(String)
        case unsupportedVersion(Int)
        case unreadable(String)
        case missingID
        case missingVersion
        case noParts
        case repeatedPart(String)
        case defaultLanguageWithoutTexts(String)
        case missingName(language: String)
        case partWithoutSeries(String)
        case unknownSeries(part: String, series: String)
        case seriesNeedsNumbersOrLabels(String)
        case seriesTooShort(part: String, series: String, language: String, needed: Int)
        case tooFewTargets(part: String)
        case practiceOutOfRange(part: String)
        case repeatedLabel(part: String, language: String, label: String)
        case labelTooLong(part: String, language: String, label: String)
        case missingPartTexts(part: String, language: String)
        case emptyText(language: String, text: String)
        case sheetShapeOutOfRange
        case circleSizeOutOfRange
        case reachMarginOutOfRange
        case timeLimitOutOfRange(part: String)
        case trailLengthOutOfOrder(part: String)
        case sheetCannotBeMade(part: String, targets: Int)
        case trailLengthCannotBeMet(part: String)

        public var description: String {
            switch self {
            case let .notATrailDefinition(format):
                "This is not a trail-making test file (its format is \"\(format)\")."
            case let .unsupportedVersion(version):
                "The file uses version \(version) of the format; this app reads version \(TrailDefinition.currentFormatVersion)."
            case let .unreadable(detail):
                "The file could not be read: \(detail)"
            case .missingID: "The test has no id."
            case .missingVersion: "The test has no version."
            case .noParts: "The test has no parts."
            case let .repeatedPart(id): "Two parts have the id \"\(id)\"."
            case let .defaultLanguageWithoutTexts(language):
                "The default language \"\(language)\" has no texts."
            case let .missingName(language): "The test has no name in \"\(language)\"."
            case let .partWithoutSeries(part): "Part \(part) names no series."
            case let .unknownSeries(part, series):
                "Part \(part) uses the series \"\(series)\", which the file does not define."
            case let .seriesNeedsNumbersOrLabels(series):
                "The series \"\(series)\" needs either numbersFrom or labels, not both and not neither."
            case let .seriesTooShort(part, series, language, needed):
                "Part \(part) needs \(needed) labels from the series \"\(series)\" in \"\(language)\", and it has fewer."
            case let .tooFewTargets(part): "Part \(part) needs at least 2 circles."
            case let .practiceOutOfRange(part):
                "The practice of part \(part) needs 0 circles (no practice) or between 2 and the number of circles of the part."
            case let .repeatedLabel(part, language, label):
                "In part \(part), the label \"\(label)\" appears twice in \"\(language)\"."
            case let .labelTooLong(part, language, label):
                "In part \(part), the label \"\(label)\" in \"\(language)\" is empty or longer than 3 characters."
            case let .missingPartTexts(part, language):
                "Part \(part) has no texts in \"\(language)\"."
            case let .emptyText(language, text):
                "The text \"\(text)\" is empty in \"\(language)\"."
            case .sheetShapeOutOfRange:
                "The sheet's aspectRatio must be between 0.5 and 2."
            case .circleSizeOutOfRange:
                "The sheet's circleDiameter must be between 0.04 and 0.2 of its width."
            case .reachMarginOutOfRange:
                "The sheet's reachMargin must be between 0 and 0.2 of a circle's diameter."
            case let .timeLimitOutOfRange(part):
                "The timeLimitSeconds of part \(part) must be at least 1."
            case let .trailLengthOutOfOrder(part):
                "The trailLength of part \(part) needs a positive \"from\" that is not larger than its \"to\"."
            case let .sheetCannotBeMade(part, targets):
                "A sheet with \(targets) circles of this size cannot be made (part \(part)): use fewer or smaller circles."
            case let .trailLengthCannotBeMet(part):
                "No sheet of part \(part) has a trail inside its trailLength band, or too few have: widen the band or move it (scripts/reference_layout.py survey prints the lengths of many sheets)."
            }
        }
    }

    /// Reads a definition and checks it. Throws the first `Problem` when the
    /// file is not a definition at all; use `problems()` for the full list.
    public static func load(from data: Data) throws -> TrailDefinition {
        struct Header: Decodable { var format: String?; var formatVersion: Int? }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else {
            throw Problem.unreadable("it is not a JSON object")
        }
        guard header.format == format else { throw Problem.notATrailDefinition(header.format ?? "") }
        guard header.formatVersion == currentFormatVersion else {
            throw Problem.unsupportedVersion(header.formatVersion ?? 0)
        }
        let definition: TrailDefinition
        do {
            definition = try JSONDecoder().decode(TrailDefinition.self, from: data)
        } catch let error as DecodingError {
            throw Problem.unreadable(Self.describe(error))
        }
        if let first = definition.problems().first { throw first }
        return definition
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
        }
        switch error {
        case let .keyNotFound(key, context):
            let place = path(context)
            return "\"\(key.stringValue)\" is missing" + (place.isEmpty ? "" : " in \(place)")
        case let .typeMismatch(_, context), let .valueNotFound(_, context):
            return "\(path(context)) has the wrong kind of value"
        case let .dataCorrupted(context):
            return context.debugDescription
        @unknown default:
            return String(describing: error)
        }
    }

    /// Everything that is wrong, in the order a reader would fix it. Empty
    /// for a test that can be run.
    public func problems() -> [Problem] {
        var found: [Problem] = []
        if id.trimmingCharacters(in: .whitespaces).isEmpty { found.append(.missingID) }
        if version.trimmingCharacters(in: .whitespaces).isEmpty { found.append(.missingVersion) }
        if texts[defaultLanguage] == nil { found.append(.defaultLanguageWithoutTexts(defaultLanguage)) }
        if !(0.5...2.0).contains(sheet.aspectRatio) { found.append(.sheetShapeOutOfRange) }
        if !(0.04...0.2).contains(sheet.circleDiameter) { found.append(.circleSizeOutOfRange) }
        let sheetIsSound = found.allSatisfy { $0 != .sheetShapeOutOfRange && $0 != .circleSizeOutOfRange }
        // Circles are at least one and a half diameters apart, so up to 0.2 the
        // margins of two circles in a row cannot meet.
        if let margin = sheet.reachMargin, !(0...0.2).contains(margin) { found.append(.reachMarginOutOfRange) }

        for (name, series) in series.sorted(by: { $0.key < $1.key })
        where (series.numbersFrom == nil) == (series.labels == nil) {
            found.append(.seriesNeedsNumbersOrLabels(name))
        }
        if parts.isEmpty { found.append(.noParts) }
        var seen: Set<String> = []
        for part in parts where !seen.insert(part.id).inserted {
            found.append(.repeatedPart(part.id))
        }

        for language in languages {
            let text = texts[language]!
            if (name[language] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                found.append(.missingName(language: language))
            }
            for (key, value) in [("howToTap", text.howToTap), ("howToDraw", text.howToDraw), ("finished", text.finished)]
            where value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                found.append(.emptyText(language: language, text: key))
            }
        }

        for part in parts {
            if part.targets < 2 { found.append(.tooFewTargets(part: part.id)) }
            if part.practiceTargets != 0, !(2...max(2, part.targets)).contains(part.practiceTargets) {
                found.append(.practiceOutOfRange(part: part.id))
            }
            for language in languages {
                guard let partTexts = texts[language]!.parts[part.id] else {
                    found.append(.missingPartTexts(part: part.id, language: language))
                    continue
                }
                let needed = part.practiceTargets == 0
                    ? [("title", partTexts.title), ("trial", partTexts.trial)]
                    : [("title", partTexts.title), ("practice", partTexts.practice), ("trial", partTexts.trial)]
                for (key, value) in needed where value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    found.append(.emptyText(language: language, text: "\(part.id).\(key)"))
                }
                guard part.targets >= 2 else { continue }
                do {
                    let labels = try labels(for: part, count: part.targets, language: language)
                    var used: Set<String> = []
                    for label in labels {
                        if label.isEmpty || label.count > 3 {
                            found.append(.labelTooLong(part: part.id, language: language, label: label))
                        }
                        if !used.insert(label).inserted {
                            found.append(.repeatedLabel(part: part.id, language: language, label: label))
                        }
                    }
                } catch let problem as Problem {
                    if !found.contains(problem) { found.append(problem) }
                } catch {}
            }
            if let limit = part.timeLimitSeconds, !(limit >= 1) {
                found.append(.timeLimitOutOfRange(part: part.id))
            }
            var bandIsSound = true
            if let band = part.trailLength, !(band.from > 0 && band.from <= band.to) {
                found.append(.trailLengthOutOfOrder(part: part.id))
                bandIsSound = false
            }
            // One sheet of each size is made, to learn now and not in front
            // of a participant that the circles do not fit; and three sheets
            // inside the band, to learn the same about the band.
            if sheetIsSound, part.targets >= 2 {
                var fits = true
                for count in Set([part.targets, part.practiceTargets]).sorted() where count >= 2 {
                    let seed = SheetGenerator.sheetSeed(seed: 0, sheet: 0)
                    if (try? SheetGenerator.points(seed: seed, count: count, aspectRatio: sheet.aspectRatio,
                                                   circleDiameter: sheet.circleDiameter)) == nil {
                        found.append(.sheetCannotBeMade(part: part.id, targets: count))
                        if count == part.targets { fits = false }
                    }
                }
                if fits, bandIsSound, let band = part.trailLength {
                    let met = (0..<3).allSatisfy { sheet in
                        (try? SheetGenerator.points(
                            seed: SheetGenerator.sheetSeed(seed: 0, sheet: sheet), count: part.targets,
                            aspectRatio: self.sheet.aspectRatio, circleDiameter: self.sheet.circleDiameter,
                            trailLength: band.range)) != nil
                    }
                    if !met { found.append(.trailLengthCannotBeMet(part: part.id)) }
                }
            }
        }
        return found
    }
}

// MARK: - Bundled tests

extension TrailDefinition {
    /// The full test, with 25 circles on each sheet, and the short form with
    /// 13 larger ones for small screens. They are two tests: their times
    /// cannot be compared.
    public static let bundledIDs = ["trail-making", "trail-making-short"]

    public static func bundled(_ id: String) throws -> TrailDefinition {
        guard let url = Bundle.module.url(forResource: id, withExtension: "json") else {
            throw Problem.unreadable("no bundled test \"\(id)\"")
        }
        return try load(from: Data(contentsOf: url))
    }
}
