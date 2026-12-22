import Foundation
import OpenTestsKit

/// A finished session as research data: who took which test, on what device,
/// every sheet with its circles, and every touch with its time.
///
/// This is the `open-tests/trail-session` format, version 1. A record is
/// self-contained: it carries the sheets as they were shown, so the times and
/// the path can be analysed without the test definition or the generator.
public struct TrailSessionRecord: Codable, Sendable, Equatable, Identifiable, ArchivableRecord {
    public static let format = "open-tests/trail-session"
    public static let currentFormatVersion = 1

    public var format: String
    public var formatVersion: Int
    public var id: UUID
    /// The participant code the researcher typed. May be empty.
    public var participant: String
    /// Wall-clock times, kept to the millisecond. They place the session in
    /// the day; the times of the touches come from a monotonic clock instead.
    public var startedAt: Date
    public var finishedAt: Date
    public var test: Test
    public var settings: Settings
    /// Every sheet that was shown, practice sheets included, in order.
    public var sheets: [Sheet]
    public var summary: Summary
    public var display: Display
    public var environment: RunEnvironment

    public struct Test: Codable, Sendable, Equatable {
        public var id: String
        public var version: String
        public var name: String
        public var language: String
        /// SHA-256 of the file the test was loaded from, in lowercase
        /// hexadecimal, when known.
        public var fileSHA256: String?

        public init(id: String, version: String, name: String, language: String, fileSHA256: String? = nil) {
            self.id = id
            self.version = version
            self.name = name
            self.language = language
            self.fileSHA256 = fileSHA256
        }
    }

    /// How the session was run. Sessions run with different settings should
    /// not be pooled without thought, so every record says which it had.
    public struct Settings: Codable, Sendable, Equatable {
        public var input: TrailInput
        public var seed: UInt32
        /// Whether the study fixed the seed (everyone gets the same sheets) or
        /// the session drew its own.
        public var seedFixed: Bool
        /// Circles already reached change colour.
        public var marksReached: Bool
        public var soundOnMistake: Bool
        public var soundOnReached: Bool
        public var vibrationOnMistake: Bool
        /// Whether the participant saw the result at the end.
        public var resultShown: Bool

        public init(input: TrailInput, seed: UInt32, seedFixed: Bool, marksReached: Bool, soundOnMistake: Bool,
                    soundOnReached: Bool, vibrationOnMistake: Bool, resultShown: Bool) {
            self.input = input
            self.seed = seed
            self.seedFixed = seedFixed
            self.marksReached = marksReached
            self.soundOnMistake = soundOnMistake
            self.soundOnReached = soundOnReached
            self.vibrationOnMistake = vibrationOnMistake
            self.resultShown = resultShown
        }
    }

    public struct Sheet: Codable, Sendable, Equatable {
        public var sheet: TrailSheet
        public var result: TrailRun.Result
        /// For each circle reached, in trail order, when (ms since the sheet appeared).
        public var reachedMs: [Double]
        public var mistakes: [TrailRun.Mistake]
        public var liftsMs: [Double]
        public var taps: [TrailRun.Tap]
        public var path: [TrailRun.PathPoint]

        public init(run: TrailRun) {
            sheet = run.sheet
            result = run.result
            reachedMs = run.reachedMs
            mistakes = run.mistakes
            liftsMs = run.liftsMs
            taps = run.taps
            path = run.path
        }
    }

    /// The times of the sheets that count (not the practice ones).
    public struct Summary: Codable, Sendable, Equatable {
        public struct Part: Codable, Sendable, Equatable {
            public var id: String
            public var completed: Bool
            public var totalMs: Double?
            public var mistakes: Int
        }

        public var parts: [Part]
        /// For a test with two parts, both completed: the second part's time
        /// minus the first's (B − A), and divided by it (B / A).
        public var differenceMs: Double?
        public var ratio: Double?
    }

    /// The size of the sheet on the screen, in points, and of one circle.
    public struct Display: Codable, Sendable, Equatable {
        public var sheetWidthPoints: Double
        public var sheetHeightPoints: Double
        public var circleDiameterPoints: Double

        public init(sheetWidthPoints: Double, circleDiameter: Double, aspectRatio: Double) {
            self.sheetWidthPoints = sheetWidthPoints
            self.sheetHeightPoints = sheetWidthPoints / aspectRatio
            self.circleDiameterPoints = sheetWidthPoints * circleDiameter
        }
    }

    /// Builds the record from the runs of a session, in the order they were shown.
    public init(runs: [TrailRun], participant: String, startedAt: Date, finishedAt: Date, test: Test,
                settings: Settings, display: Display, environment: RunEnvironment, id: UUID = UUID()) {
        self.format = Self.format
        self.formatVersion = Self.currentFormatVersion
        self.id = id
        self.participant = participant
        self.startedAt = Timestamp.rounded(startedAt)
        self.finishedAt = Timestamp.rounded(finishedAt)
        self.test = test
        self.settings = settings
        self.sheets = runs.map(Sheet.init)
        self.display = display
        self.environment = environment

        let parts = sheets.filter { !$0.sheet.isPractice }.map {
            Summary.Part(id: $0.sheet.partID, completed: $0.result.completed, totalMs: $0.result.totalMs,
                         mistakes: $0.result.mistakes)
        }
        var difference: Double?
        var ratio: Double?
        if parts.count == 2, let first = parts[0].totalMs, let second = parts[1].totalMs, first > 0 {
            difference = ((second - first) * 10).rounded() / 10
            ratio = second / first
        }
        self.summary = Summary(parts: parts, differenceMs: difference, ratio: ratio)
    }

    public var durationSeconds: Double { finishedAt.timeIntervalSince(startedAt) }
}

// MARK: - JSON

extension TrailSessionRecord {
    public enum RecordError: Error, Equatable, CustomStringConvertible {
        case unsupportedFormat(String, Int)

        public var description: String {
            switch self {
            case let .unsupportedFormat(format, version):
                "unsupported session format \(format) version \(version)"
            }
        }
    }

    /// The record as a JSON document (dates in ISO 8601, UTC, with milliseconds).
    public func jsonData() throws -> Data {
        try RecordCoding.encoder().encode(self)
    }

    /// Several records as one JSON array, oldest first.
    public static func jsonData(for records: [TrailSessionRecord]) throws -> Data {
        try RecordCoding.encoder().encode(records.sorted { $0.startedAt < $1.startedAt })
    }

    public static func load(from data: Data) throws -> TrailSessionRecord {
        struct Header: Decodable { var format: String; var formatVersion: Int }
        let header = try RecordCoding.decoder().decode(Header.self, from: data)
        guard header.format == format, header.formatVersion == currentFormatVersion else {
            throw RecordError.unsupportedFormat(header.format, header.formatVersion)
        }
        return try RecordCoding.decoder().decode(TrailSessionRecord.self, from: data)
    }

    /// Reads an array written by `jsonData(for:)`.
    public static func loadAll(from data: Data) throws -> [TrailSessionRecord] {
        struct Header: Decodable { var format: String; var formatVersion: Int }
        let headers = try RecordCoding.decoder().decode([Header].self, from: data)
        if let other = headers.first(where: { $0.format != format || $0.formatVersion != currentFormatVersion }) {
            throw RecordError.unsupportedFormat(other.format, other.formatVersion)
        }
        return try RecordCoding.decoder().decode([TrailSessionRecord].self, from: data)
    }
}

// MARK: - CSV

extension TrailSessionRecord {
    public static let sessionColumns = [
        "session_id", "participant", "test_id", "test_version", "language", "started_at", "finished_at",
        "duration_s", "input", "seed", "seed_fixed",
        "part_1", "part_1_completed", "part_1_total_ms", "part_1_mistakes",
        "part_2", "part_2_completed", "part_2_total_ms", "part_2_mistakes",
        "difference_ms", "ratio",
        "marks_reached", "sound_on_mistake", "sound_on_reached", "vibration_on_mistake", "result_shown",
        "sheet_width_pt", "sheet_height_pt", "circle_diameter_pt",
        "device_model", "system", "system_version", "display_hz", "app_version", "app_build",
        "test_file_sha256",
    ]

    public static let targetColumns = [
        "session_id", "participant", "test_id", "test_version", "language", "started_at", "input",
        "part", "practice", "sheet", "generator", "seed",
        "position", "label", "x", "y", "distance",
        "reached_ms", "segment_ms", "mistakes_before",
    ]

    /// One row per session. The columns `part_1…` and `part_2…` hold the first
    /// two parts of the test (A and B in the standard test); a test with more
    /// parts has them all in the JSON file and in the targets file.
    public static func sessionsCSV(_ records: [TrailSessionRecord]) -> String {
        var rows = [sessionColumns]
        for record in records.sorted(by: { $0.startedAt < $1.startedAt }) {
            let settings = record.settings
            let environment = record.environment
            var row = [
                record.id.uuidString, record.participant, record.test.id, record.test.version,
                record.test.language, Timestamp.string(record.startedAt), Timestamp.string(record.finishedAt),
                CSV.number(record.durationSeconds, decimals: 1), settings.input.rawValue,
                String(settings.seed), CSV.flag(settings.seedFixed),
            ]
            for index in 0..<2 {
                if record.summary.parts.indices.contains(index) {
                    let part = record.summary.parts[index]
                    row += [part.id, CSV.flag(part.completed), CSV.number(part.totalMs, decimals: 1), String(part.mistakes)]
                } else {
                    row += ["", "", "", ""]
                }
            }
            row += [
                CSV.number(record.summary.differenceMs, decimals: 1), CSV.number(record.summary.ratio, decimals: 4),
                CSV.flag(settings.marksReached), CSV.flag(settings.soundOnMistake), CSV.flag(settings.soundOnReached),
                CSV.flag(settings.vibrationOnMistake), CSV.flag(settings.resultShown),
                CSV.number(record.display.sheetWidthPoints, decimals: 1),
                CSV.number(record.display.sheetHeightPoints, decimals: 1),
                CSV.number(record.display.circleDiameterPoints, decimals: 1),
                environment.deviceModel, environment.system, environment.systemVersion,
                CSV.number(environment.displayHz, decimals: 0), environment.appVersion, environment.appBuild,
                record.test.fileSHA256 ?? "",
            ]
            rows.append(row)
        }
        return CSV.text(rows)
    }

    /// One row per circle of every sheet, practice sheets included, in long
    /// format. `segment_ms` is the time since the circle before (for the first
    /// circle, since the sheet appeared); `distance` is the straight line from
    /// the circle before, in sheet widths; `mistakes_before` counts the
    /// mistakes made while this circle was the one due. A circle that was not
    /// reached has empty times.
    public static func targetsCSV(_ records: [TrailSessionRecord]) -> String {
        var rows = [targetColumns]
        for record in records.sorted(by: { $0.startedAt < $1.startedAt }) {
            for entry in record.sheets {
                let sheet = entry.sheet
                for (index, target) in sheet.targets.enumerated() {
                    let reached = entry.reachedMs.indices.contains(index) ? entry.reachedMs[index] : nil
                    let previous = index == 0 ? 0 : (entry.reachedMs.indices.contains(index - 1) ? entry.reachedMs[index - 1] : nil)
                    let segment = reached.flatMap { reached in previous.map { reached - $0 } }
                    let distance = index == 0 ? nil
                        : target.point.squaredDistance(to: sheet.targets[index - 1].point).squareRoot()
                    rows.append([
                        record.id.uuidString, record.participant, record.test.id, record.test.version,
                        record.test.language, Timestamp.string(record.startedAt), record.settings.input.rawValue,
                        sheet.partID, CSV.flag(sheet.isPractice), String(sheet.sheetIndex), sheet.generator,
                        String(sheet.seed),
                        String(index + 1), target.label, CSV.number(target.x, decimals: 4),
                        CSV.number(target.y, decimals: 4), CSV.number(distance, decimals: 4),
                        CSV.number(reached, decimals: 1), CSV.number(segment, decimals: 1),
                        String(entry.mistakes.filter { $0.expected == index }.count),
                    ])
                }
            }
        }
        return CSV.text(rows)
    }
}
