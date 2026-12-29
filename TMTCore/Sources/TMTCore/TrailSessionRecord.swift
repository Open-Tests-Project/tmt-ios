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
    /// The researcher's label for when in a study the session took place
    /// ("before", "after", "2"), when there is one. Never empty, and without
    /// spaces around it.
    public var timePoint: String?
    /// The hand the participant answered with and the hand they write with,
    /// when the researcher recorded them. Whether the test was taken with
    /// the writing hand follows from the two.
    public var handUsed: Hand?
    public var writingHand: WritingHand?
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

    public enum Hand: String, Codable, Sendable, CaseIterable {
        case left, right
    }

    public enum WritingHand: String, Codable, Sendable, CaseIterable {
        case left, right
        /// Writes with either hand.
        case both
    }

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
        /// Seconds counted down on screen before each sheet appeared; 0 for none.
        public var countdownSeconds: Int

        public init(input: TrailInput, seed: UInt32, seedFixed: Bool, marksReached: Bool, soundOnMistake: Bool,
                    soundOnReached: Bool, vibrationOnMistake: Bool, resultShown: Bool, countdownSeconds: Int = 0) {
            self.input = input
            self.seed = seed
            self.seedFixed = seedFixed
            self.marksReached = marksReached
            self.soundOnMistake = soundOnMistake
            self.soundOnReached = soundOnReached
            self.vibrationOnMistake = vibrationOnMistake
            self.resultShown = resultShown
            self.countdownSeconds = countdownSeconds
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
        public var interruptions: [TrailRun.Interruption]
        public var path: [TrailRun.PathPoint]
        /// Drawing: what drew each stroke of `path`, stroke 1 first.
        public var strokeTools: [TrailTool]

        public init(run: TrailRun) {
            sheet = run.sheet
            result = run.result
            reachedMs = run.reachedMs
            mistakes = run.mistakes
            liftsMs = run.liftsMs
            taps = run.taps
            interruptions = run.interruptions
            path = run.path
            strokeTools = run.strokeTools
        }
    }

    /// The times of the sheets that count (not the practice ones).
    public struct Summary: Codable, Sendable, Equatable {
        public struct Part: Codable, Sendable, Equatable {
            public var id: String
            public var completed: Bool
            /// The sheet's time limit passed before the last circle.
            public var timedOut: Bool
            /// Circles reached, of `targets`.
            public var reached: Int
            public var targets: Int
            /// The sheet's time limit, when it had one.
            public var timeLimitSeconds: Double?
            public var totalMs: Double?
            public var mistakes: Int
            /// For how long the sheet was interrupted, in all. It is part of
            /// `totalMs`, not taken out of it.
            public var interruptedMs: Double
            /// The sheet's trail length, in sheet widths, and how crowded its
            /// trail is (see `TrailSheet`): what to adjust for when sheets differ.
            public var trailLength: Double
            public var nearTrail: Int
        }

        public var parts: [Part]
        /// For a test with two parts, both completed: the second part's time
        /// minus the first's (B − A), and divided by it (B / A).
        public var differenceMs: Double?
        public var ratio: Double?
    }

    /// The size of the sheet on the screen and of one circle: in points, and
    /// in millimetres when the screen's density is known.
    public struct Display: Codable, Sendable, Equatable {
        /// Where the screen's density comes from.
        public enum DensityBasis: String, Codable, Sendable {
            /// Looked up for this device model.
            case knownModel = "known-model"
            /// The usual density of this kind of device; a new kind of device
            /// may differ. The device model is saved, so it can be checked.
            case deviceType = "device-type"
        }

        public var sheetWidthPoints: Double
        public var sheetHeightPoints: Double
        public var circleDiameterPoints: Double
        /// Points per inch of the screen as it was set up (display zoom changes it).
        public var pointsPerInch: Double?
        public var densityBasis: DensityBasis?
        public var sheetWidthMm: Double?
        public var sheetHeightMm: Double?
        public var circleDiameterMm: Double?

        public init(sheetWidthPoints: Double, circleDiameter: Double, aspectRatio: Double,
                    pointsPerInch: Double? = nil, densityBasis: DensityBasis? = nil) {
            self.sheetWidthPoints = sheetWidthPoints
            self.sheetHeightPoints = sheetWidthPoints / aspectRatio
            self.circleDiameterPoints = sheetWidthPoints * circleDiameter
            if let pointsPerInch, pointsPerInch > 0, let densityBasis {
                func millimetres(_ points: Double) -> Double { (points / pointsPerInch * 25.4 * 10).rounded() / 10 }
                self.pointsPerInch = pointsPerInch
                self.densityBasis = densityBasis
                self.sheetWidthMm = millimetres(sheetWidthPoints)
                self.sheetHeightMm = millimetres(sheetHeightPoints)
                self.circleDiameterMm = millimetres(circleDiameterPoints)
            }
        }
    }

    /// Builds the record from the runs of a session, in the order they were shown.
    public init(runs: [TrailRun], participant: String, startedAt: Date, finishedAt: Date, test: Test,
                settings: Settings, display: Display, environment: RunEnvironment, id: UUID = UUID(),
                handUsed: Hand? = nil, writingHand: WritingHand? = nil, timePoint: String? = nil) {
        self.format = Self.format
        self.formatVersion = Self.currentFormatVersion
        self.id = id
        self.participant = participant
        let label = timePoint?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.timePoint = label.isEmpty ? nil : label
        self.handUsed = handUsed
        self.writingHand = writingHand
        self.startedAt = Timestamp.rounded(startedAt)
        self.finishedAt = Timestamp.rounded(finishedAt)
        self.test = test
        self.settings = settings
        self.sheets = runs.map(Sheet.init)
        self.display = display
        self.environment = environment

        let parts = sheets.filter { !$0.sheet.isPractice }.map {
            Summary.Part(id: $0.sheet.partID, completed: $0.result.completed, timedOut: $0.result.timedOut,
                         reached: $0.result.reached, targets: $0.sheet.targets.count,
                         timeLimitSeconds: $0.sheet.timeLimitSeconds, totalMs: $0.result.totalMs,
                         mistakes: $0.result.mistakes, interruptedMs: $0.result.interruptedMs,
                         trailLength: $0.sheet.trailLength,
                         nearTrail: $0.sheet.nearTrail)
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

    /// What touched the screen during the session, in the order of first use.
    public var tools: [TrailTool] {
        var tools: [TrailTool] = []
        for tool in sheets.flatMap(\.result.tools) where !tools.contains(tool) { tools.append(tool) }
        return tools
    }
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

// MARK: - The export

extension TrailSessionRecord {
    /// What the first file of an export calls itself.
    public static let exportFormat = "open-tests/trail-export"

    /// The saved sessions a selection holds.
    public static func held(by selection: ExportSelection, among saved: [TrailSessionRecord]) -> [TrailSessionRecord] {
        saved.filter { selection.holds(test: $0.test.id, timePoint: $0.timePoint, startedAt: $0.startedAt) }
    }

    /// The zip a researcher takes away: what the export is, the two tables
    /// and the sessions as they were saved, for the sessions the selection
    /// holds among those saved on the device. Throws
    /// `ExportBundle.Failure.noSession` when it holds none.
    ///
    /// `calendar` is the Gregorian calendar in the time zone of the device.
    public static func export(_ saved: [TrailSessionRecord], selection: ExportSelection = ExportSelection(),
                              environment: RunEnvironment, at moment: Date, calendar: Calendar) throws -> ExportBundle {
        let held = held(by: selection, among: saved)
        return try ExportBundle.make(
            prefix: "tmt", format: exportFormat, app: environment.app, appVersion: environment.appVersion,
            appBuild: environment.appBuild, exportedAt: moment, calendar: calendar,
            selection: selection, sessions: held.count, savedSessions: saved.count,
            tables: [
                ("sessions.csv", Data(sessionsCSV(held).utf8)),
                ("targets.csv", Data(targetsCSV(held).utf8)),
                ("sessions.json", try jsonData(for: held)),
            ])
    }
}

// MARK: - CSV

extension TrailSessionRecord {
    public static let sessionColumns = [
        "session_id", "participant", "test_id", "test_version", "language", "started_at", "finished_at",
        "duration_s", "input", "tools", "hand_used", "writing_hand", "seed", "seed_fixed",
        "part_1", "part_1_completed", "part_1_timed_out", "part_1_reached", "part_1_targets", "part_1_time_limit_s",
        "part_1_total_ms", "part_1_mistakes", "part_1_interrupted_ms", "part_1_trail_length",
        "part_1_near_trail",
        "part_2", "part_2_completed", "part_2_timed_out", "part_2_reached", "part_2_targets", "part_2_time_limit_s",
        "part_2_total_ms", "part_2_mistakes", "part_2_interrupted_ms", "part_2_trail_length",
        "part_2_near_trail",
        "difference_ms", "ratio",
        "marks_reached", "sound_on_mistake", "sound_on_reached", "vibration_on_mistake", "result_shown",
        "countdown_s", "reach_margin",
        "sheet_width_pt", "sheet_height_pt", "circle_diameter_pt",
        "sheet_width_mm", "sheet_height_mm", "circle_diameter_mm", "density_basis",
        "device_model", "system", "system_version", "display_hz", "app_version", "app_build",
        "window_width", "window_height", "text_scale",
        "test_file_sha256", "time_point", "measurement_version",
    ]

    public static let targetColumns = [
        "session_id", "participant", "test_id", "test_version", "language", "started_at", "input",
        "part", "practice", "sheet", "generator", "seed", "trail_length", "near_trail",
        "position", "label", "x", "y", "distance",
        "reached_ms", "segment_ms", "mistakes_before", "time_point",
    ]

    /// One row per session. The columns `part_1…` and `part_2…` hold the first
    /// two parts of the test (A and B in the standard test); a test with more
    /// parts has them all in the JSON file and in the targets file. A part
    /// that was not completed has an empty time, never the time limit:
    /// `timed_out` and `reached` say how it ended. `interrupted_ms` is time
    /// inside the part's time, not taken out of it. `tools` lists what touched
    /// the screen ("finger", or "finger pencil" when both did); `hand_used`
    /// and `writing_hand` are empty unless the researcher recorded them, and so
    /// is `time_point` unless the researcher set one; `measurement_version` is
    /// empty for a session saved before the app wrote it. The lengths
    /// are in sheet widths, `reach_margin` in circle diameters; the sizes in
    /// millimetres are empty when the screen's density is not known.
    public static func sessionsCSV(_ records: [TrailSessionRecord]) -> String {
        var rows = [sessionColumns]
        for record in records.sorted(by: { $0.startedAt < $1.startedAt }) {
            let settings = record.settings
            let environment = record.environment
            var row = [
                record.id.uuidString, record.participant, record.test.id, record.test.version,
                record.test.language, Timestamp.string(record.startedAt), Timestamp.string(record.finishedAt),
                Timestamp.seconds(from: record.startedAt, to: record.finishedAt), settings.input.rawValue,
                record.tools.map(\.rawValue).joined(separator: " "),
                record.handUsed?.rawValue ?? "", record.writingHand?.rawValue ?? "",
                String(settings.seed), CSV.flag(settings.seedFixed),
            ]
            for index in 0..<2 {
                if record.summary.parts.indices.contains(index) {
                    let part = record.summary.parts[index]
                    row += [part.id, CSV.flag(part.completed), CSV.flag(part.timedOut), String(part.reached),
                            String(part.targets), CSV.number(part.timeLimitSeconds, decimals: 0),
                            CSV.number(part.totalMs, decimals: 1), String(part.mistakes),
                            CSV.number(part.interruptedMs, decimals: 1),
                            CSV.number(part.trailLength, decimals: 4), String(part.nearTrail)]
                } else {
                    row += Array(repeating: "", count: 11)
                }
            }
            row += [
                CSV.number(record.summary.differenceMs, decimals: 1), CSV.number(record.summary.ratio, decimals: 4),
                CSV.flag(settings.marksReached), CSV.flag(settings.soundOnMistake), CSV.flag(settings.soundOnReached),
                CSV.flag(settings.vibrationOnMistake), CSV.flag(settings.resultShown),
                String(settings.countdownSeconds),
                CSV.number(record.sheets.first?.sheet.reachMargin, decimals: 3),
                CSV.number(record.display.sheetWidthPoints, decimals: 1),
                CSV.number(record.display.sheetHeightPoints, decimals: 1),
                CSV.number(record.display.circleDiameterPoints, decimals: 1),
                CSV.number(record.display.sheetWidthMm, decimals: 1),
                CSV.number(record.display.sheetHeightMm, decimals: 1),
                CSV.number(record.display.circleDiameterMm, decimals: 1),
                record.display.densityBasis?.rawValue ?? "",
                environment.deviceModel, environment.system, environment.systemVersion,
                CSV.number(environment.displayHz, decimals: 0), environment.appVersion, environment.appBuild,
                CSV.number(environment.windowWidth, decimals: 1), CSV.number(environment.windowHeight, decimals: 1),
                CSV.number(environment.textScale, decimals: 2),
                record.test.fileSHA256 ?? "", record.timePoint ?? "",
                environment.measurementVersion.map(String.init) ?? "",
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
                        String(sheet.seed), CSV.number(sheet.trailLength, decimals: 4), String(sheet.nearTrail),
                        String(index + 1), target.label, CSV.number(target.x, decimals: 4),
                        CSV.number(target.y, decimals: 4), CSV.number(distance, decimals: 4),
                        CSV.number(reached, decimals: 1), CSV.number(segment, decimals: 1),
                        String(entry.mistakes.filter { $0.expected == index }.count),
                        record.timePoint ?? "",
                    ])
                }
            }
        }
        return CSV.text(rows)
    }
}
