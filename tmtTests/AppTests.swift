//
//  AppTests.swift
//  tmtTests
//
//  The app's own logic: which settings a session gets, how a session moves
//  from page to page, and what is saved and exported. The test itself (sheets,
//  touches, times, files) is tested in TMTCore.
//

import Foundation
import OpenTestsKit
import Testing
import TMTCore
@testable import tmt

@MainActor
private func freshResearch() -> (ResearchModel, UserDefaults, URL) {
    let name = "tmt-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    let directory = FileManager.default.temporaryDirectory.appending(path: name, directoryHint: .isDirectory)
    return (ResearchModel(defaults: defaults, directory: directory), defaults, directory)
}

private let environment = RunEnvironment(
    app: "tmt", appVersion: "1.0", appBuild: "1", deviceModel: "iPad16,3", system: "iPadOS", systemVersion: "26.0",
    displayHz: 120, onsetClock: RunEnvironment.onsetClock, responseClock: RunEnvironment.responseClock)

/// Connects every circle of the sheet by touching, one second apart.
private func finishedRun(_ sheet: TrailSheet) -> TrailRun {
    var run = TrailRun(sheet: sheet, input: .tap)
    run.appeared(at: 100)
    for (index, target) in sheet.targets.enumerated() {
        _ = run.tap(at: target.point, time: 101 + Double(index))
    }
    return run
}

@MainActor
private func session(participant: String = "P-1", settings: TrailSessionRecord.Settings) throws -> SessionModel {
    try SessionModel(definition: AppModel.bundledTest(), language: "en", participant: participant, settings: settings)
}

@MainActor
@Suite struct AppModelTests {
    @Test func speaksTheDeviceLanguageWhenTheTestHasIt() {
        #expect(AppModel(preferredLanguages: ["it-IT", "en-US"]).language == "it")
        #expect(AppModel(preferredLanguages: ["en-GB"]).language == "en")
    }

    @Test func fallsBackToTheTestsDefaultLanguage() {
        let model = AppModel(preferredLanguages: ["ja-JP"])
        #expect(model.language == model.definition.defaultLanguage)
        #expect(!model.title.isEmpty)
    }

    @Test func theAppTextsFillTheirPlaceholders() {
        for strings in [AppStrings.english, AppStrings.italian] {
            #expect(AppStrings.fill(strings.goBack, ["label": "7"]).contains("7"))
            #expect(AppStrings.fill(strings.circle, ["label": "B"]).hasSuffix("B"))
            #expect(!AppStrings.fill(strings.goBack, ["label": "7"]).contains("{"))
        }
        #expect(AppStrings.english.seconds(25349, language: "en") == "25.3 s")
        #expect(AppStrings.italian.seconds(25349, language: "it") == "25,3 s")
    }
}

@MainActor
@Suite struct ResearchModelTests {
    @Test func startsWithDrawingAndResearchModeOff() {
        let (research, _, _) = freshResearch()
        #expect(research.input == .draw)
        #expect(research.marksReached)
        #expect(!research.soundOnReached && !research.soundOnMistake && !research.vibrationOnMistake)
        #expect(!research.isEnabled)
        #expect(research.showsResult)
        #expect(research.sessions.isEmpty)
    }

    @Test func remembersItsSettings() {
        let (research, defaults, directory) = freshResearch()
        research.input = .tap
        research.marksReached = false
        research.soundOnMistake = true
        research.isEnabled = true
        research.showsResultToParticipant = true
        research.sameSheets = true
        research.seed = 4_294_967_295

        let again = ResearchModel(defaults: defaults, directory: directory)
        #expect(again.input == .tap)
        #expect(!again.marksReached)
        #expect(again.soundOnMistake)
        #expect(again.isEnabled && again.showsResultToParticipant && again.sameSheets)
        #expect(again.seed == 4_294_967_295)
    }

    @Test func hidesTheResultOnlyInResearchMode() {
        let (research, _, _) = freshResearch()
        research.showsResultToParticipant = false
        #expect(research.showsResult)
        research.isEnabled = true
        #expect(!research.showsResult)
        #expect(!research.settingsForNextSession().resultShown)
        research.showsResultToParticipant = true
        #expect(research.showsResult)
    }

    @Test func givesEverySessionTheStudysSheetsOnlyWhenAsked() {
        let (research, _, _) = freshResearch()
        research.sameSheets = true
        research.seed = 12345
        // Outside research mode the study's number is not used.
        #expect(!research.settingsForNextSession().seedFixed)

        research.isEnabled = true
        let fixed = research.settingsForNextSession()
        #expect(fixed.seedFixed && fixed.seed == 12345)

        research.sameSheets = false
        let seeds = Set((0..<20).map { _ in research.settingsForNextSession().seed })
        #expect(seeds.count > 15)
        #expect(!research.settingsForNextSession().seedFixed)
    }

    @Test func savesSessionsOnlyInResearchMode() throws {
        let (research, defaults, directory) = freshResearch()
        let session = try session(settings: research.settingsForNextSession())
        session.showSheet()
        session.complete(finishedRun(session.plan.sheets[0]))
        let record = session.record(environment: environment)

        #expect(!research.save(record))
        #expect(research.sessions.isEmpty)

        research.isEnabled = true
        #expect(research.save(record))
        #expect(research.sessions.map(\.id) == [record.id])
        #expect(ResearchModel(defaults: defaults, directory: directory).sessions.map(\.id) == [record.id])

        research.delete([record])
        #expect(research.sessions.isEmpty)
    }

    @Test func exportsTwoTablesAndTheFullRecords() throws {
        let (research, _, _) = freshResearch()
        research.isEnabled = true
        let session = try session(settings: research.settingsForNextSession())
        for sheet in session.plan.sheets {
            session.showSheet()
            session.complete(finishedRun(sheet))
        }
        research.save(session.record(environment: environment))

        var components = DateComponents()
        (components.year, components.month, components.day, components.hour, components.minute) = (2026, 12, 22, 9, 5)
        let files = try research.exportFiles(now: Calendar.current.date(from: components)!)
        #expect(files.map(\.lastPathComponent) == [
            "tmt-sessions-20261222-0905.csv", "tmt-targets-20261222-0905.csv", "tmt-sessions-20261222-0905.json",
        ])
        let sessions = try String(contentsOf: files[0], encoding: .utf8)
        #expect(sessions.split(separator: "\r\n").count == 2 || sessions.split(separator: "\n").count == 2)
        #expect(sessions.contains("P-1"))
        let loaded = try TrailSessionRecord.loadAll(from: Data(contentsOf: files[2]))
        #expect(loaded.map(\.id) == research.sessions.map(\.id))

        research.deleteAll()
        #expect(research.sessions.isEmpty)
    }
}

@MainActor
@Suite struct SessionModelTests {
    private let settings = TrailSessionRecord.Settings(
        input: .draw, seed: 7, seedFixed: true, marksReached: true, soundOnMistake: false, soundOnReached: false,
        vibrationOnMistake: false, resultShown: true)

    @Test func goesFromInstructionsToSheetToTheNextInstructions() throws {
        let session = try session(settings: settings)
        #expect(session.plan.sheets.count == 4)
        #expect(session.step == .instructions(0))
        for (index, sheet) in session.plan.sheets.enumerated() {
            #expect(session.step == .instructions(index))
            session.showSheet()
            #expect(session.step == .sheet(index))
            session.complete(finishedRun(sheet))
        }
        #expect(session.step == .finished)
        #expect(session.runs.count == 4)

        let record = session.record(environment: environment)
        #expect(record.participant == "P-1")
        #expect(record.settings.seed == 7)
        #expect(record.summary.parts.map(\.id) == ["A", "B"])
        #expect(record.summary.parts.allSatisfy { $0.completed })
    }

    @Test func aSheetCompletesOnlyOnce() throws {
        let session = try session(settings: settings)
        session.showSheet()
        let run = finishedRun(session.plan.sheets[0])
        session.complete(run)
        session.complete(run)   // a late callback of the sheet that is gone
        #expect(session.runs.count == 1)
        #expect(session.step == .instructions(1))
    }

    @Test func saysHowToAnswerBeforeTheFirstSheetOfEachPart() throws {
        let session = try session(settings: settings)
        let pages = session.plan.sheets.indices.map(session.page(for:))
        #expect(pages.map(\.isPractice) == [true, false, true, false])
        #expect(pages.map { $0.how != nil } == [true, false, true, false])
        #expect(pages[0].how == session.texts.howToDraw)
        #expect(pages.allSatisfy { !$0.text.contains("{") })
        #expect(pages[2].text.contains("1") && pages[2].text.contains("A"))
    }

    @Test func aStoppedSessionKeepsTheSheetAsItStood() throws {
        let session = try session(settings: settings)
        session.stop()
        #expect(session.step == .finished)
        #expect(!session.hasData)

        let second = try self.session(settings: settings)
        second.showSheet()
        second.complete(finishedRun(second.plan.sheets[0]))
        second.showSheet()
        var run = TrailRun(sheet: second.plan.sheets[1], input: .tap)
        run.appeared(at: 10)
        _ = run.tap(at: run.sheet.targets[0].point, time: 11)
        second.update(run)
        second.stop()
        #expect(second.runs.count == 2)
        let record = second.record(environment: environment)
        #expect(record.summary.parts.first?.completed == false)
        #expect(record.summary.differenceMs == nil)
    }

    @Test func asksTheLineBackAfterAMistake() throws {
        let session = try session(settings: settings)
        session.showSheet()
        let sheet = session.plan.sheets[0]
        var run = TrailRun(sheet: sheet, input: .draw)
        run.appeared(at: 0)
        _ = run.strokeBegan(at: sheet.targets[0].point, time: 1)
        session.update(run)
        #expect(session.returnLabel == nil)
        _ = run.strokeMoved(to: sheet.targets[2].point, time: 2)
        session.update(run)
        #expect(session.returnLabel == sheet.targets[0].label)
        _ = run.strokeMoved(to: sheet.targets[0].point, time: 3)
        session.update(run)
        #expect(session.returnLabel == nil)
    }

    private func session(settings: TrailSessionRecord.Settings) throws -> SessionModel {
        try tmtTests.session(settings: settings)
    }
}
