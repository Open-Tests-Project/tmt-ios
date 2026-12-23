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
        case sheet(Int)
        case finished
    }

    struct Page {
        var title: String
        var isPractice: Bool
        /// How to answer; shown before the first sheet of each part.
        var how: String?
        var text: String
    }

    let definition: TrailDefinition
    let language: String
    let participant: String
    let settings: TrailSessionRecord.Settings
    let plan: TrailPlan
    let startedAt = Date()

    private(set) var step: Step = .instructions(0)
    private(set) var runs: [TrailRun] = []
    private(set) var finishedAt: Date?
    /// Drawing: the label of the circle the line has to come back to, if any.
    private(set) var returnLabel: String?
    /// The sheet being worked on, as it stands; kept for a session that is stopped.
    @ObservationIgnored private var current: TrailRun?
    /// The width of the sheet on screen, in points, once it has been laid out.
    @ObservationIgnored var sheetWidthPoints: Double = 0

    init(definition: TrailDefinition, language: String, participant: String,
         settings: TrailSessionRecord.Settings) throws {
        self.definition = definition
        self.language = language
        self.participant = participant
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
            text: TrailDefinition.fill(sheet.isPractice ? part.practice : part.trial, labels: labels))
    }

    /// The participant read the instructions: show the sheet.
    func showSheet() {
        guard case let .instructions(index) = step else { return }
        current = nil
        returnLabel = nil
        step = .sheet(index)
    }

    /// The sheet changed: a circle was reached, a mistake was made, the line moved.
    func update(_ run: TrailRun) {
        current = run
        let label = run.needsReturn ? run.sheet.targets[run.nextIndex - 1].label : nil
        if label != returnLabel { returnLabel = label }
    }

    /// The last circle of the sheet was reached.
    func complete(_ run: TrailRun) {
        guard case let .sheet(index) = step, run.sheet.sheetIndex == index else { return }
        runs.append(run)
        current = nil
        returnLabel = nil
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
            environment: environment)
    }
}
