import Compression
import CryptoKit
import Foundation

// What a researcher takes off the device: which saved sessions, and the one
// zip that holds them. The rules are those of the shared specification
// ("The export"), which every platform follows with tools of its own; the
// selections are held to its cases and a zip to its check.
//
// The file needs nothing but the system, and is the same in every app of the
// project.

// MARK: - Which sessions

/// Which saved sessions an export holds. A part that is left out limits
/// nothing, so a selection with no part holds every session.
public struct ExportSelection: Equatable, Sendable {
    /// Ids of tests, compared as they are written.
    public var tests: [String]?
    /// Time points, where the empty text stands for a session that has none.
    /// Only a test that has time points gives this part.
    public var timePoints: [String]?
    /// A session is held from this instant…
    public var from: Date?
    /// …up to, and not including, this one.
    public var before: Date?

    public init(tests: [String]? = nil, timePoints: [String]? = nil, from: Date? = nil, before: Date? = nil) {
        self.tests = tests
        self.timePoints = timePoints
        self.from = from
        self.before = before
    }

    /// Whether the selection holds a session of this test, started then.
    public func holds(test: String, timePoint: String? = nil, startedAt: Date) -> Bool {
        if let tests, !tests.contains(test) { return false }
        if let timePoints, !timePoints.contains(timePoint ?? "") { return false }
        if let from, startedAt < from { return false }
        if let before, startedAt >= before { return false }
        return true
    }

    /// The two instants of the days a researcher picks, the first and the
    /// last included: the start of the first day, and the start of the day
    /// after the last one, in the calendar's time zone. What counts for a
    /// session is the instant it started, not the day written in it.
    public static func instants(firstDay: Date, lastDay: Date, calendar: Calendar) -> (from: Date, before: Date) {
        let from = calendar.startOfDay(for: firstDay)
        let last = calendar.startOfDay(for: lastDay)
        let before = calendar.date(byAdding: .day, value: 1, to: last) ?? last.addingTimeInterval(86_400)
        return (from, before)
    }

    /// The selection as the export's first file writes it: `{}` when every
    /// session was asked for.
    public var json: [String: Any] {
        var object: [String: Any] = [:]
        if let tests { object["tests"] = tests }
        if let timePoints { object["timePoints"] = timePoints }
        if let from { object["from"] = Instant.text(from) }
        if let before { object["before"] = Instant.text(before) }
        return object
    }

    /// Reads a selection as it is written. Nil for a part that is not one of
    /// these, a list that is not of texts each once, or a text that is not an
    /// instant.
    public init?(json: Any) {
        guard let object = json as? [String: Any],
              object.keys.allSatisfy({ ["tests", "timePoints", "from", "before"].contains($0) }) else { return nil }
        func texts(_ part: String) -> [String]?? {
            guard let value = object[part] else { return .some(nil) }
            guard let list = value as? [String], Set(list).count == list.count else { return nil }
            return list
        }
        func instant(_ part: String) -> Date?? {
            guard let value = object[part] else { return .some(nil) }
            guard let text = value as? String, let date = Instant.date(text) else { return nil }
            return date
        }
        guard let tests = texts("tests"), let timePoints = texts("timePoints"),
              let from = instant("from"), let before = instant("before") else { return nil }
        self.init(tests: tests, timePoints: timePoints, from: from, before: before)
    }
}

/// An instant as a saved session writes it: ISO 8601 in UTC with
/// milliseconds, such as `2027-01-15T08:00:00.000Z`.
private enum Instant {
    static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    static func text(_ date: Date) -> String {
        let total = milliseconds(date)
        let seconds = Int64((Double(total) / 1000).rounded(.down))
        let whole = Date(timeIntervalSince1970: Double(seconds)).formatted(.iso8601)
        return whole.dropLast() + String(format: ".%03dZ", Int(total - seconds * 1000))
    }

    static func date(_ text: String) -> Date? {
        let parsed = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
            ?? (try? Date.ISO8601FormatStyle().parse(text))
        return parsed.map { Date(timeIntervalSince1970: Double(milliseconds($0)) / 1000) }
    }
}

// MARK: - The zip

/// A zip written by hand, in the plainest form the format has, so that any
/// reader opens it: each file stored as it is or deflated, the checksum and
/// the sizes before the file's bytes, no extra field, no comment, no folder.
public enum Zip {
    public struct File: Sendable {
        public var name: String
        public var data: Data

        public init(name: String, data: Data) {
            self.name = name
            self.data = data
        }
    }

    /// The minute every file of the zip is dated with.
    public struct Minute: Equatable, Sendable {
        public var year: Int, month: Int, day: Int, hour: Int, minute: Int

        public init(year: Int, month: Int, day: Int, hour: Int, minute: Int) {
            (self.year, self.month, self.day, self.hour, self.minute) = (year, month, day, hour, minute)
        }

        /// The minute of a date, as the calendar reads it.
        public init(_ date: Date, calendar: Calendar) {
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            self.init(year: parts.year ?? 1980, month: parts.month ?? 1, day: parts.day ?? 1,
                      hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        }

        /// `yyyyMMdd-HHmm`, the stamp of an export's names.
        public var stamp: String {
            String(format: "%04d%02d%02d-%02d%02d", year, month, day, hour, minute)
        }
    }

    public enum Failure: Error, Equatable {
        /// A name is plain ASCII, with no folder, and not empty.
        case name(String)
        case nameTwice(String)
        /// A file, or the zip, is beyond what a zip without extensions holds.
        case tooLarge
        /// A zip cannot date a file before 1980 or after 2107.
        case time
    }

    public static func archive(_ files: [File], at minute: Minute) throws -> Data {
        guard (1980...2107).contains(minute.year), (1...12).contains(minute.month), (1...31).contains(minute.day),
              (0...23).contains(minute.hour), (0...59).contains(minute.minute) else { throw Failure.time }
        let time = UInt16(minute.hour << 11 | minute.minute << 5)
        let date = UInt16((minute.year - 1980) << 9 | minute.month << 5 | minute.day)
        guard files.count < 0xFFFF else { throw Failure.tooLarge }

        var seen: Set<String> = []
        var body = Data()
        var list = Data()
        for file in files {
            let name = Array(file.name.utf8)
            guard !name.isEmpty, name.count < 0xFFFF,
                  name.allSatisfy({ $0 >= 0x20 && $0 < 0x7F && $0 != UInt8(ascii: "/") && $0 != UInt8(ascii: "\\") })
            else { throw Failure.name(file.name) }
            guard seen.insert(file.name).inserted else { throw Failure.nameTwice(file.name) }
            guard file.data.count < 0xFFFF_FFFF, body.count < 0xFFFF_FFFF else { throw Failure.tooLarge }

            let deflated = deflated(file.data)
            let content = deflated ?? file.data
            // What stands before a file and what the list says of it differ
            // only in what the list adds.
            var about = Data()
            about.append(le: UInt16(20))                          // the version a reader needs: 2.0
            about.append(le: UInt16(0))                           // no flags
            about.append(le: UInt16(deflated == nil ? 0 : 8))     // stored, or deflated
            about.append(le: time)
            about.append(le: date)
            about.append(le: crc32(file.data))
            about.append(le: UInt32(content.count))
            about.append(le: UInt32(file.data.count))
            about.append(le: UInt16(name.count))
            about.append(le: UInt16(0))                           // no extra field

            let offset = UInt32(body.count)
            body.append(le: UInt32(0x0403_4B50))
            body.append(about)
            body.append(contentsOf: name)
            body.append(content)

            list.append(le: UInt32(0x0201_4B50))
            list.append(le: UInt16(20))                           // written by: 2.0
            list.append(about)
            list.append(le: UInt16(0))                            // no comment
            list.append(le: UInt16(0))                            // one disk
            list.append(le: UInt16(0))                            // nothing said of the content
            list.append(le: UInt32(0))                            // no attributes
            list.append(le: offset)
            list.append(contentsOf: name)
        }
        guard body.count < 0xFFFF_FFFF, list.count < 0xFFFF_FFFF,
              body.count + list.count < 0xFFFF_FFFF else { throw Failure.tooLarge }

        var zip = body
        zip.append(list)
        zip.append(le: UInt32(0x0605_4B50))
        zip.append(le: UInt16(0))
        zip.append(le: UInt16(0))
        zip.append(le: UInt16(files.count))
        zip.append(le: UInt16(files.count))
        zip.append(le: UInt32(list.count))
        zip.append(le: UInt32(body.count))
        zip.append(le: UInt16(0))                                 // no comment
        return zip
    }

    /// The files of a zip as `archive` writes it, in their order: nil for
    /// anything else. It is how the tests look into an export; the app only
    /// writes.
    public static func files(of zip: Data) -> [File]? {
        let bytes = [UInt8](zip)
        func le16(_ at: Int) -> Int? {
            at >= 0 && at + 2 <= bytes.count ? Int(bytes[at]) | Int(bytes[at + 1]) << 8 : nil
        }
        func le32(_ at: Int) -> Int? {
            guard let low = le16(at), let high = le16(at + 2) else { return nil }
            return low | high << 16
        }
        let end = bytes.count - 22
        guard end >= 0, le32(end) == 0x0605_4B50, let count = le16(end + 10), var entry = le32(end + 16) else { return nil }
        var files: [File] = []
        for _ in 0..<count {
            guard le32(entry) == 0x0201_4B50, let method = le16(entry + 10), let checksum = le32(entry + 16),
                  let packed = le32(entry + 20),
                  let size = le32(entry + 24), let nameLength = le16(entry + 28), let extra = le16(entry + 30),
                  let comment = le16(entry + 32), let local = le32(entry + 42),
                  entry + 46 + nameLength <= bytes.count,
                  le32(local) == 0x0403_4B50, let localName = le16(local + 26), let localExtra = le16(local + 28)
            else { return nil }
            let name = String(decoding: bytes[(entry + 46)..<(entry + 46 + nameLength)], as: UTF8.self)
            let start = local + 30 + localName + localExtra
            guard start + packed <= bytes.count else { return nil }
            let content = Data(bytes[start..<(start + packed)])
            let data: Data?
            switch method {
            case 0: data = content
            case 8: data = inflated(content, size: size)
            default: data = nil
            }
            guard let data, data.count == size, Int(crc32(data)) == checksum else { return nil }
            files.append(File(name: name, data: data))
            entry += 46 + nameLength + extra + comment
        }
        return files
    }

    /// The bytes deflated (RFC 1951), or nil when that makes them no smaller.
    static func deflated(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        var output = Data(count: data.count)
        let written = output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
                guard let to = destination.bindMemory(to: UInt8.self).baseAddress,
                      let from = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                // COMPRESSION_ZLIB is the bare deflate stream, without a header.
                return compression_encode_buffer(to, destination.count, from, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0, written < data.count else { return nil }
        return Data(output.prefix(written))
    }

    /// Deflated bytes as they were: `size` is their length.
    static func inflated(_ data: Data, size: Int) -> Data? {
        guard size > 0 else { return Data() }
        var output = Data(count: size)
        let written = output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
                guard let to = destination.bindMemory(to: UInt8.self).baseAddress,
                      let from = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(to, destination.count, from, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written == size ? output : nil
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    }

    /// The checksum a zip keeps of each file (CRC-32).
    static func crc32(_ data: Data) -> UInt32 {
        let table = crcTable
        var value: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { bytes in
            for byte in bytes {
                value = table[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8)
            }
        }
        return value ^ 0xFFFF_FFFF
    }
}

private extension Data {
    mutating func append(le value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8(value >> 8))
    }

    mutating func append(le value: UInt32) {
        for shift in stride(from: 0, to: 32, by: 8) {
            append(UInt8((value >> UInt32(shift)) & 0xFF))
        }
    }
}

// MARK: - The export

/// One export: the zip and its name.
public struct ExportBundle: Sendable {
    /// `<prefix>-export-<stamp>.zip`.
    public var name: String
    public var data: Data

    public enum Failure: Error, Equatable {
        /// A selection that holds no session gives no export.
        case noSession
    }

    /// Makes the zip of an export.
    ///
    /// - Parameters:
    ///   - prefix: The beginning of every name, such as `tmt`.
    ///   - format: What the first file calls itself, such as `open-tests/trail-export`.
    ///   - app: The app that makes the export, with its version and its
    ///     build, as a saved session names them.
    ///   - exportedAt: The moment of the export.
    ///   - calendar: The Gregorian calendar in the time zone of the device,
    ///     which gives the stamp of the names and the time of the files.
    ///   - selection: The selection as it was given.
    ///   - sessions: How many sessions the export holds.
    ///   - savedSessions: How many are saved on the device, held or not.
    ///   - tables: The other files in their order, each named by what it is,
    ///     such as `sessions.csv`: the name becomes `<prefix>-sessions-<stamp>.csv`.
    public static func make(prefix: String, format: String, app: String, appVersion: String, appBuild: String,
                            exportedAt: Date, calendar: Calendar, selection: ExportSelection,
                            sessions: Int, savedSessions: Int,
                            tables: [(name: String, data: Data)]) throws -> ExportBundle {
        guard sessions > 0 else { throw Failure.noSession }
        let minute = Zip.Minute(exportedAt, calendar: calendar)
        let stamp = minute.stamp
        let files = tables.map { table -> Zip.File in
            let dot = table.name.lastIndex(of: ".") ?? table.name.endIndex
            return Zip.File(name: "\(prefix)-\(table.name[..<dot])-\(stamp)\(table.name[dot...])", data: table.data)
        }
        let about: [String: Any] = [
            "format": format,
            "formatVersion": 1,
            "app": app,
            "appVersion": appVersion,
            "appBuild": appBuild,
            "exportedAt": Instant.text(exportedAt),
            "stamp": stamp,
            "selection": selection.json,
            "sessions": sessions,
            "savedSessions": savedSessions,
            "files": files.map { file -> [String: Any] in
                ["name": file.name, "bytes": file.data.count,
                 "sha256": SHA256.hash(data: file.data).map { String(format: "%02x", $0) }.joined()]
            },
        ]
        let first = Zip.File(
            name: "\(prefix)-export-\(stamp).json",
            data: try JSONSerialization.data(withJSONObject: about,
                                             options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]))
        return ExportBundle(name: "\(prefix)-export-\(stamp).zip", data: try Zip.archive([first] + files, at: minute))
    }
}
