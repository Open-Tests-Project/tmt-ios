//
//  SessionModel.swift
//  tmt
//

import Foundation
import Observation
import OpenTestsKit
import TMTCore

/// One session from the first instructions to the end: which page is showing,
/// and the sheets that have been worked on.
@MainActor
@Observable
final class SessionModel {
    enum Step: Equatable {
        /// The text before the sheet with this index.
        case instructions(Int)
        /// The seconds counted down before the sheet with this index appears.
        case countdown(Int)
        case sheet(Int)
        case finished
    }

    struct Page {
        var title: String
        var isPractice: Bool
        /// How to answer; shown before the first sheet of each part.
        var how: String?
        /// The sheet's first labels, for the moving example that goes with `how`.
        var example: [String]?
        var text: String
    }

    let definition: TrailDefinition
    let language: String
    let participant: String
    let handUsed: TrailSessionRecord.Hand?
    let writingHand: TrailSessionRecord.WritingHand?
    let settings: TrailSessionRecord.Settings
    let plan: TrailPlan
    let startedAt = Date()

    private(set) var step: Step = .instructions(0)
    private(set) var runs: [TrailRun] = []
    private(set) var finishedAt: Date?
    /// Drawing: the label of the circle the line has to come back to, if any.
    private(set) var returnLabel: String?
    /// The sheet that is showing has run out of time.
    private(set) var timeIsUp = false
    /// A pencil has been used in this session. From then on only the pencil
    /// counts: the hand that holds it rests on the screen.
    @ObservationIgnored var pencilSeen = false
    /// The sheet being worked on, as it stands; kept for a session that is stopped.
    @ObservationIgnored private var current: TrailRun?
    /// The width of the sheet on screen, in points, once it has been laid out.
    @ObservationIgnored var sheetWidthPoints: Double = 0

    init(definition: TrailDefinition, language: String, participant: String,
         handUsed: TrailSessionRecord.Hand? = nil, writingHand: TrailSessionRecord.WritingHand? = nil,
         settings: TrailSessionRecord.Settings) throws {
        self.definition = definition
        self.language = language
        self.participant = participant
        self.handUsed = handUsed
        self.writingHand = writingHand
        self.settings = settings
        self.plan = try TrailPlan(definition: definition, language: language, seed: settings.seed)
    }

    var texts: TrailDefinition.Texts { definition.texts[language]! }

    func page(for index: Int) -> Page {
        let sheet = plan.sheets[index]
        let part = texts.parts[sheet.partID]!
        let labels = sheet.targets.map(\.label)
        let firstOfPart = index == 0 || plan.sheets[index - 1].partID != sheet.partID
        return Page(
            title: part.title, isPractice: sheet.isPractice,
            how: firstOfPart ? (settings.input == .tap ? texts.howToTap : texts.howToDraw) : nil,
            example: firstOfPart ? Array(labels.prefix(3)) : nil,
            text: TrailDefinition.fill(sheet.isPractice ? part.practice : part.trial, labels: labels))
    }

    /// The participant read the instructions: count down, when the session
    /// does, and then show the sheet.
    func begin() {
        guard case let .instructions(index) = step else { return }
        if settings.countdownSeconds > 0 {
            step = .countdown(index)
        } else {
            showSheet()
        }
    }

    /// Shows the sheet the instructions or the countdown were for.
    func showSheet() {
        let index: Int
        switch step {
        case let .instructions(next), let .countdown(next): index = next
        case .sheet, .finished: return
        }
        current = nil
        returnLabel = nil
        timeIsUp = false
        step = .sheet(index)
    }

    /// The sheet changed: a circle was reached, a mistake was made, the line moved.
    func update(_ run: TrailRun) {
        current = run
        let label = run.needsReturn ? run.sheet.targets[run.nextIndex - 1].label : nil
        if label != returnLabel { returnLabel = label }
        if run.timedOut != timeIsUp { timeIsUp = run.timedOut }
    }

    /// The sheet is over: its last circle was reached, or its time ran out.
    func complete(_ run: TrailRun) {
        guard case let .sheet(index) = step, run.sheet.sheetIndex == index else { return }
        runs.append(run)
        current = nil
        returnLabel = nil
        timeIsUp = false
        if index + 1 < plan.sheets.count {
            step = .instructions(index + 1)
        } else {
            finish()
        }
    }

    /// The test was stopped. A sheet that was being worked on is kept as it stands.
    func stop() {
        if let current { runs.append(current) }
        current = nil
        returnLabel = nil
        finish()
    }

    private func finish() {
        finishedAt = Date()
        step = .finished
    }

    /// Whether anything was done that is worth saving.
    var hasData: Bool { !runs.isEmpty }

    /// - Parameter density: the screen's points per inch, when known, for the
    ///   sizes in millimetres.
    func record(environment: RunEnvironment, density: ScreenDensity? = nil) -> TrailSessionRecord {
        TrailSessionRecord(
            runs: runs, participant: participant.trimmingCharacters(in: .whitespacesAndNewlines),
            startedAt: startedAt, finishedAt: finishedAt ?? Date(),
            test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: language),
                        language: language),
            settings: settings,
            display: .init(sheetWidthPoints: sheetWidthPoints, circleDiameter: definition.sheet.circleDiameter,
                           aspectRatio: definition.sheet.aspectRatio, pointsPerInch: density?.pointsPerInch,
                           densityBasis: density?.basis),
            environment: environment, handUsed: handUsed, writingHand: writingHand)
    }
}
