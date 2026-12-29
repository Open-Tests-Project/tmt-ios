//
//  ResearchModel.swift
//  tmt
//
//  How a session is run, and the sessions saved on this device. With research
//  mode off the app saves nothing.
//

import Foundation
import Observation
import OpenTestsKit
import TMTCore

@MainActor
@Observable
final class ResearchModel {
    private enum Key {
        static let input = "input"
        static let marksReached = "marksReached"
        static let soundOnReached = "soundOnReached"
        static let soundOnMistake = "soundOnMistake"
        static let vibrationOnMistake = "vibrationOnMistake"
        static let countdown = "countdown"
        static let isEnabled = "researchMode"
        static let showsResult = "researchShowsResult"
        static let sameSheets = "researchSameSheets"
        static let recordsHand = "researchRecordsHand"
        static let timePoint = "researchTimePoint"
        static let seed = "researchSeed"
    }

    // MARK: How to answer, for every session

    var input: TrailInput {
        didSet { defaults.set(input.rawValue, forKey: Key.input) }
    }
    var marksReached: Bool {
        didSet { defaults.set(marksReached, forKey: Key.marksReached) }
    }
    var soundOnReached: Bool {
        didSet { defaults.set(soundOnReached, forKey: Key.soundOnReached) }
    }
    var soundOnMistake: Bool {
        didSet { defaults.set(soundOnMistake, forKey: Key.soundOnMistake) }
    }
    var vibrationOnMistake: Bool {
        didSet { defaults.set(vibrationOnMistake, forKey: Key.vibrationOnMistake) }
    }
    /// Whether a few seconds are counted down between the instructions and
    /// each sheet, so that the participant is looking when the clock starts.
    var countdown: Bool {
        didSet { defaults.set(countdown, forKey: Key.countdown) }
    }
    /// How long the countdown lasts, in seconds.
    static let countdownSeconds = 3

    // MARK: Research mode

    /// Saves every session on the device.
    var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Key.isEnabled) }
    }
    /// Whether a participant sees the result at the end, in research mode.
    var showsResultToParticipant: Bool {
        didSet { defaults.set(showsResultToParticipant, forKey: Key.showsResult) }
    }
    /// Whether every session shows the sheets made from `seed`.
    var sameSheets: Bool {
        didSet { defaults.set(sameSheets, forKey: Key.sameSheets) }
    }
    var seed: UInt32 {
        didSet { defaults.set(Int(seed), forKey: Key.seed) }
    }
    /// Whether the start screen asks the researcher which hand the
    /// participant uses and which they write with.
    var recordsHand: Bool {
        didSet { defaults.set(recordsHand, forKey: Key.recordsHand) }
    }

    /// The researcher's label for when in a study the sessions take place
    /// ("before", "after", "2"), saved with every session from now on. Empty
    /// for none.
    var timePoint: String {
        didSet { defaults.set(timePoint, forKey: Key.timePoint) }
    }

    /// Newest first.
    private(set) var sessions: [TrailSessionRecord] = []

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let archive: RecordArchive<TrailSessionRecord>
    @ObservationIgnored private let exports: URL

    init(defaults: UserDefaults = .standard, directory: URL = ResearchModel.sessionsDirectory,
         exports: URL = ResearchModel.exportsDirectory) {
        self.defaults = defaults
        self.exports = exports
        self.archive = RecordArchive(directory: directory)
        self.input = defaults.string(forKey: Key.input).flatMap(TrailInput.init) ?? .draw
        self.marksReached = defaults.object(forKey: Key.marksReached) as? Bool ?? true
        self.soundOnReached = defaults.bool(forKey: Key.soundOnReached)
        self.soundOnMistake = defaults.bool(forKey: Key.soundOnMistake)
        self.vibrationOnMistake = defaults.bool(forKey: Key.vibrationOnMistake)
        self.countdown = defaults.object(forKey: Key.countdown) == nil || defaults.bool(forKey: Key.countdown)
        self.isEnabled = defaults.bool(forKey: Key.isEnabled)
        self.showsResultToParticipant = defaults.bool(forKey: Key.showsResult)
        self.sameSheets = defaults.bool(forKey: Key.sameSheets)
        self.seed = UInt32(clamping: defaults.integer(forKey: Key.seed))
        self.recordsHand = defaults.bool(forKey: Key.recordsHand)
        self.timePoint = defaults.string(forKey: Key.timePoint) ?? ""
        self.sessions = archive.loadAll()
        removeExports()
    }

    static var sessionsDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Sessions", directoryHint: .isDirectory)
    }

    /// Where an export is written for the share sheet: a temporary folder,
    /// which is in no backup.
    static var exportsDirectory: URL {
        FileManager.default.temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory)
    }

    /// Removes the last export. Its zip holds saved sessions, so it does not
    /// outlive the sessions deleted in the app, nor the app's last run.
    private func removeExports() {
        try? FileManager.default.removeItem(at: exports)
    }

    // MARK: What a session should do

    /// Whether the result screen shows the times. Always, outside research mode.
    var showsResult: Bool { !isEnabled || showsResultToParticipant }

    /// Whether the start screen asks for the hands.
    var asksForHand: Bool { isEnabled && recordsHand }

    /// The time point the next session is saved with, when there is one.
    var currentTimePoint: String? {
        let label = timePoint.trimmingCharacters(in: .whitespacesAndNewlines)
        return isEnabled && !label.isEmpty ? label : nil
    }

    /// The settings of the next session. Outside research mode, and when the
    /// study does not fix the sheets, the session draws its own seed.
    func settingsForNextSession() -> TrailSessionRecord.Settings {
        let fixed = isEnabled && sameSheets
        return TrailSessionRecord.Settings(
            input: input, seed: fixed ? seed : UInt32.random(in: 0...UInt32.max), seedFixed: fixed,
            marksReached: marksReached, soundOnMistake: soundOnMistake, soundOnReached: soundOnReached,
            vibrationOnMistake: vibrationOnMistake, resultShown: showsResult,
            countdownSeconds: countdown ? Self.countdownSeconds : 0)
    }

    // MARK: Saved sessions

    /// Saves a session. Does nothing outside research mode. Returns whether
    /// the session was written.
    @discardableResult
    func save(_ record: TrailSessionRecord) -> Bool {
        guard isEnabled else { return false }
        do {
            try archive.save(record)
            sessions = archive.loadAll()
            return true
        } catch {
            return false
        }
    }

    func delete(_ records: [TrailSessionRecord]) {
        for record in records {
            try? archive.delete(id: record.id)
        }
        sessions = archive.loadAll()
        removeExports()
    }

    func deleteAll() {
        try? archive.deleteAll()
        sessions = archive.loadAll()
        removeExports()
    }

    // MARK: Export

    /// The saved sessions a selection holds, newest first.
    func sessions(heldBy selection: ExportSelection) -> [TrailSessionRecord] {
        TrailSessionRecord.held(by: selection, among: sessions)
    }

    /// Writes the export of the sessions a selection holds, all of them when
    /// it has no part, as one zip in a new temporary folder, and returns the
    /// zip. Throws when the selection holds no session.
    func exportZip(_ selection: ExportSelection = ExportSelection(), environment: RunEnvironment,
                   now: Date = Date(), timeZone: TimeZone = .current) throws -> URL {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let bundle = try TrailSessionRecord.export(sessions, selection: selection, environment: environment,
                                                   at: now, calendar: calendar)

        removeExports()   // earlier exports
        try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        let url = exports.appending(path: bundle.name)
        try bundle.data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
