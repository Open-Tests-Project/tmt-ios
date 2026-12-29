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
    /// The researcher's label for when in a study the session takes place, when there is one.
    let timePoint: String?
    let settings: TrailSessionRecord.Settings
    let plan: TrailPlan
    let startedAt = Date()
    /// The size of the app's window and the text size setting when the session started.
    let windowSize = RunEnvironment.currentWindowSize
    let textScale = RunEnvironment.currentTextScale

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
    /// What interrupted the sheet that is showing, on the clock of the
    /// touches: what is over, and what is going on now with when it began.
    @ObservationIgnored private var interruptions: [(kind: TrailRun.Interruption.Kind, from: TimeInterval,
                                                     to: TimeInterval)] = []
    @ObservationIgnored private var ongoing: [TrailRun.Interruption.Kind: TimeInterval] = [:]
    /// The last interruption that ended is the question about stopping that
    /// was asked last (see `stop`).
    @ObservationIgnored private var lastEndedIsTheStopQuestion = false

    init(definition: TrailDefinition, language: String, participant: String,
         handUsed: TrailSessionRecord.Hand? = nil, writingHand: TrailSessionRecord.WritingHand? = nil,
         timePoint: String? = nil, settings: TrailSessionRecord.Settings) throws {
        self.definition = definition
        self.language = language
        self.participant = participant
        self.handUsed = handUsed
        self.writingHand = writingHand
        self.timePoint = timePoint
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
        forgetInterruptions()
        step = .sheet(index)
    }

    // MARK: Interruptions

    /// The time now, on the clock of the touches.
    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Something took the sheet from the participant: the question about
    /// stopping came up, or the app is no longer in front. The sheet's clock
    /// runs on; the interruption is saved with the sheet. Nothing is noted
    /// between sheets, where no clock runs.
    func interruptionBegan(_ kind: TrailRun.Interruption.Kind, at time: TimeInterval = SessionModel.now) {
        if kind == .stopQuestion { lastEndedIsTheStopQuestion = false }
        guard case .sheet = step, ongoing[kind] == nil else { return }
        ongoing[kind] = time
    }

    /// The sheet is back: the question was answered with "no", or the app is
    /// in front again.
    func interruptionEnded(_ kind: TrailRun.Interruption.Kind, at time: TimeInterval = SessionModel.now) {
        guard let from = ongoing.removeValue(forKey: kind) else { return }
        interruptions.append((kind, from, time))
        lastEndedIsTheStopQuestion = kind == .stopQuestion
    }

    private func forgetInterruptions() {
        interruptions = []
        ongoing = [:]
        lastEndedIsTheStopQuestion = false
    }

    /// The run with the sheet's interruptions written into it. One that is
    /// still going on when the sheet ends is kept up to that moment.
    private func withInterruptions(_ run: TrailRun, endingAt time: TimeInterval) -> TrailRun {
        var run = run
        for interruption in interruptions {
            run.interrupted(interruption.kind, from: interruption.from, to: interruption.to)
        }
        for (kind, from) in ongoing.sorted(by: { $0.value < $1.value }) {
            run.interrupted(kind, from: from, to: time)
        }
        forgetInterruptions()
        return run
    }

    /// The sheet changed: a circle was reached, a mistake was made, the line moved.
    func update(_ run: TrailRun) {
        current = run
        let label = run.needsReturn ? run.sheet.targets[run.nextIndex - 1].label : nil
        if label != returnLabel { returnLabel = label }
        if run.timedOut != timeIsUp { timeIsUp = run.timedOut }
    }

    /// The sheet is over: its last circle was reached, or its time ran out.
    func complete(_ run: TrailRun, at time: TimeInterval = SessionModel.now) {
        guard case let .sheet(index) = step, run.sheet.sheetIndex == index else { return }
        runs.append(withInterruptions(run, endingAt: time))
        current = nil
        returnLabel = nil
        timeIsUp = false
        if index + 1 < plan.sheets.count {
            step = .instructions(index + 1)
        } else {
            finish()
        }
    }

    /// The test was stopped. A sheet that was being worked on is kept as it
    /// stands. The question that led here is not an interruption of the
    /// sheet: it is how the session ended. It is taken out whether the view
    /// has already said that the question closed or not.
    func stop(at time: TimeInterval = SessionModel.now) {
        if ongoing.removeValue(forKey: .stopQuestion) == nil, lastEndedIsTheStopQuestion,
           interruptions.last?.kind == .stopQuestion {
            interruptions.removeLast()
        }
        if let current { runs.append(withInterruptions(current, endingAt: time)) }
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
        var environment = environment
        // What the participant saw is what was there at the start, not at the end.
        if environment.windowWidth == nil, environment.windowHeight == nil, let windowSize {
            environment.windowWidth = Double(windowSize.width)
            environment.windowHeight = Double(windowSize.height)
        }
        if environment.textScale == nil { environment.textScale = textScale }
        return TrailSessionRecord(
            runs: runs, participant: participant.trimmingCharacters(in: .whitespacesAndNewlines),
            startedAt: startedAt, finishedAt: finishedAt ?? Date(),
            test: .init(id: definition.id, version: definition.version, name: definition.displayName(in: language),
                        language: language),
            settings: settings,
            display: .init(sheetWidthPoints: sheetWidthPoints, circleDiameter: definition.sheet.circleDiameter,
                           aspectRatio: definition.sheet.aspectRatio, pointsPerInch: density?.pointsPerInch,
                           densityBasis: density?.basis),
            environment: environment, handUsed: handUsed, writingHand: writingHand, timePoint: timePoint)
    }
}
