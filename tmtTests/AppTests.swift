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
import UIKit
@testable import tmt

@MainActor
private func freshResearch() -> (ResearchModel, UserDefaults, URL) {
    let name = "tmt-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    let directory = FileManager.default.temporaryDirectory.appending(path: name, directoryHint: .isDirectory)
    return (ResearchModel(defaults: defaults, directory: directory, exports: directory.appendingPathExtension("exports")), defaults, directory)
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
    try SessionModel(definition: AppModel.bundledTests()[0], language: "en", participant: participant,
                     settings: settings)
}

private func freshDefaults() -> UserDefaults {
    let name = "tmt-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

@MainActor
@Suite struct AppModelTests {
    @Test func speaksTheDeviceLanguageWhenTheTestHasIt() {
        #expect(AppModel(defaults: freshDefaults(), preferredLanguages: ["it-IT", "en-US"]).language == "it")
        #expect(AppModel(defaults: freshDefaults(), preferredLanguages: ["en-GB"]).language == "en")
    }

    @Test func fallsBackToTheTestsDefaultLanguage() {
        let model = AppModel(defaults: freshDefaults(), preferredLanguages: ["ja-JP"])
        #expect(model.language == model.definition.defaultLanguage)
        #expect(!model.title.isEmpty)
    }

    @Test func aPhoneStartsWithTheShortFormAndAnIPadWithTheFullTest() {
        let phone = AppModel(defaults: freshDefaults(), isPhone: true, preferredLanguages: ["en"])
        #expect(phone.testID == AppModel.shortTestID)
        #expect(phone.definition.parts.map(\.targets) == [13, 13])
        #expect(phone.title == "Trail Making Test, short form")

        let pad = AppModel(defaults: freshDefaults(), isPhone: false, preferredLanguages: ["en"])
        #expect(pad.testID == AppModel.fullTestID)
        #expect(pad.definition.parts.map(\.targets) == [25, 25])
        #expect(pad.tests.map(\.id) == [AppModel.fullTestID, AppModel.shortTestID])
    }

    @Test func theResearchersChoiceOfTestIsRemembered() {
        let defaults = freshDefaults()
        let phone = AppModel(defaults: defaults, isPhone: true, preferredLanguages: ["it"])
        phone.testID = AppModel.fullTestID
        #expect(phone.definition.id == AppModel.fullTestID)
        #expect(AppModel(defaults: defaults, isPhone: true, preferredLanguages: ["it"]).testID == AppModel.fullTestID)
        // A choice that names no test of this app is ignored.
        defaults.set("another-test", forKey: "test")
        #expect(AppModel(defaults: defaults, isPhone: true, preferredLanguages: ["it"]).testID == AppModel.shortTestID)
    }

    @Test func theSizeOfTheScreenComesFromWhatIsPublishedAboutTheDevice() {
        // An 11-inch iPad: 264 pixels to the inch, two to the point.
        #expect(ScreenDensity.of(model: "iPad16,3", isPad: true, isPhone: false, scale: 2, nativeScale: 2)
            == ScreenDensity(pointsPerInch: 132, basis: .deviceType))
        // A phone with three pixels to the point; a zoomed display has more pixels to the point.
        let phone = ScreenDensity.of(model: "iPhone17,1", isPad: false, isPhone: true, scale: 3, nativeScale: 3)
        #expect(phone?.basis == .deviceType && abs(phone!.pointsPerInch - 153.33) < 0.01)
        let zoomed = ScreenDensity.of(model: "iPhone17,1", isPad: false, isPhone: true, scale: 3, nativeScale: 3.65625)
        #expect(abs(zoomed!.pointsPerInch - 125.81) < 0.01)
        #expect(ScreenDensity.of(model: "iPhone14,6", isPad: false, isPhone: true, scale: 2, nativeScale: 2)?
            .pointsPerInch == 163)
        // The mini models differ from their kind and are looked up.
        #expect(ScreenDensity.of(model: "iPad14,1", isPad: true, isPhone: false, scale: 2, nativeScale: 2)
            == ScreenDensity(pointsPerInch: 163, basis: .knownModel))
        #expect(ScreenDensity.of(model: "iPhone14,4", isPad: false, isPhone: true, scale: 3, nativeScale: 3)?
            .basis == .knownModel)
        // Another kind of device: no guess.
        #expect(ScreenDensity.of(model: "Mac16,1", isPad: false, isPhone: false, scale: 2, nativeScale: 2) == nil)
    }

    @Test func aTimeJustBelowZeroIsWrittenAsZero() {
        #expect(AppStrings.english.seconds(-30, language: "en") == "0.0 s")
        #expect(AppStrings.english.seconds(-60, language: "en") == "-0.1 s")
        #expect(AppStrings.english.seconds(9449, language: "en") == "9.4 s")
        #expect(AppStrings.italian.seconds(9450, language: "it") == "9,5 s")
    }

    /// The end of the info page: where the code is, where to report a problem,
    /// an address for who does not use GitHub, and the project.
    @Test func theInfoPageEndsWithItsLinks() {
        let repository = "https://github.com/Open-Tests-Project/tmt-ios"
        for strings in [AppStrings.english, AppStrings.italian] {
            func links(_ text: String) -> [String] {
                AttributedString(appText: text).runs.compactMap { $0.link?.absoluteString }
            }
            #expect(links(strings.openSource) == [repository])
            #expect(links(strings.reportProblem) == ["\(repository)/issues", "\(repository)/pulls"])
            #expect(links(strings.contact) == ["mailto:zsimolabs@gmail.com"])
            #expect(links(strings.partOfProject) == ["https://github.com/Open-Tests-Project"])
            // The address itself is what is read, not a word that hides it.
            #expect(String(AttributedString(appText: strings.contact).characters).contains("zsimolabs@gmail.com"))
        }
    }

    @Test func theAppTextsFillTheirPlaceholders() {
        for strings in [AppStrings.english, AppStrings.italian] {
            #expect(AppStrings.fill(strings.goBack, ["label": "7"]).contains("7"))
            #expect(AppStrings.fill(strings.circle, ["label": "B"]).hasSuffix("B"))
            #expect(!AppStrings.fill(strings.goBack, ["label": "7"]).contains("{"))
            #expect(Set([TrailTool.finger, .pencil, .pointer, .assistive].map(strings.name(of:))).count == 4)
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
        #expect(research.countdown && research.settingsForNextSession().countdownSeconds == 3)
        #expect(!research.isEnabled)
        #expect(research.showsResult)
        #expect(research.sessions.isEmpty)
    }

    @Test func remembersItsSettings() {
        let (research, defaults, directory) = freshResearch()
        research.input = .tap
        research.marksReached = false
        research.soundOnMistake = true
        research.countdown = false
        research.isEnabled = true
        research.showsResultToParticipant = true
        research.sameSheets = true
        research.seed = 4_294_967_295
        research.recordsHand = true
        research.timePoint = "after"

        let again = ResearchModel(defaults: defaults, directory: directory, exports: directory.appendingPathExtension("exports"))
        #expect(again.timePoint == "after" && again.currentTimePoint == "after")
        #expect(again.input == .tap)
        #expect(!again.marksReached)
        #expect(again.soundOnMistake)
        #expect(!again.countdown && again.settingsForNextSession().countdownSeconds == 0)
        #expect(again.isEnabled && again.showsResultToParticipant && again.sameSheets)
        #expect(again.seed == 4_294_967_295)
        #expect(again.recordsHand && again.asksForHand)
    }

    @Test func aRecordSaysHowLargeTheWindowAndTheTextWereAtTheStart() throws {
        let (research, _, _) = freshResearch()
        let session = try tmtTests.session(settings: research.settingsForNextSession())
        // The tests run inside the app, which has a window.
        let window = try #require(session.windowSize)
        #expect(window.width > 300 && window.height > 300)
        #expect(session.textScale > 0.5 && session.textScale < 4)
        #expect(session.textScale == (session.textScale * 100).rounded() / 100)

        let record = session.record(environment: environment)
        #expect(record.environment.windowWidth == Double(window.width))
        #expect(record.environment.windowHeight == Double(window.height))
        #expect(record.environment.textScale == session.textScale)

        // An environment that already says them is kept as it is.
        var said = environment
        said.windowWidth = 402
        said.windowHeight = 874
        said.textScale = 1.35
        let kept = session.record(environment: said).environment
        #expect(kept.windowWidth == 402 && kept.windowHeight == 874 && kept.textScale == 1.35)
    }

    @Test func asksForTheHandOnlyInResearchModeAndWhenTheStudyDoes() throws {
        let (research, _, _) = freshResearch()
        #expect(!research.recordsHand && !research.asksForHand)
        research.recordsHand = true
        #expect(!research.asksForHand)   // not outside research mode
        research.isEnabled = true
        #expect(research.asksForHand)

        let session = try SessionModel(definition: AppModel.bundledTests()[0], language: "en", participant: "P-9",
                                       handUsed: .left, writingHand: .right,
                                       settings: research.settingsForNextSession())
        let record = session.record(environment: environment)
        #expect(record.handUsed == .left && record.writingHand == .right)
        let plain = try tmtTests.session(settings: research.settingsForNextSession())
        #expect(plain.record(environment: environment).handUsed == nil)
    }

    @Test func theTimePointIsSavedWithTheSessionsOfResearchMode() throws {
        let (research, _, _) = freshResearch()
        #expect(research.timePoint.isEmpty && research.currentTimePoint == nil)
        research.timePoint = "  before "
        #expect(research.currentTimePoint == nil)   // not outside research mode
        research.isEnabled = true
        #expect(research.currentTimePoint == "before")
        research.timePoint = "   "
        #expect(research.currentTimePoint == nil)   // only spaces: none

        research.timePoint = "before"
        let session = try SessionModel(definition: AppModel.bundledTests()[0], language: "en", participant: "P-9",
                                       timePoint: research.currentTimePoint,
                                       settings: research.settingsForNextSession())
        #expect(session.record(environment: environment).timePoint == "before")
        let plain = try tmtTests.session(settings: research.settingsForNextSession())
        #expect(plain.record(environment: environment).timePoint == nil)

        // The export can choose by it, and the sessions without one are a choice of their own.
        research.save(session.record(environment: environment))
        research.save(plain.record(environment: environment))
        #expect(research.sessions(heldBy: ExportSelection(timePoints: ["before"])).map(\.timePoint) == ["before"])
        #expect(research.sessions(heldBy: ExportSelection(timePoints: [""])).map(\.timePoint) == [nil])
        #expect(research.sessions(heldBy: ExportSelection()).count == 2)
    }

    @Test func aSessionSavesTheAppsMeasurementVersion() throws {
        #expect(RunEnvironment.current.measurementVersion == measurementVersion)
        let (research, _, _) = freshResearch()
        let record = try tmtTests.session(settings: research.settingsForNextSession()).record(environment: .current)
        #expect(record.environment.measurementVersion == measurementVersion)
        let row = TrailSessionRecord.sessionsCSV([record]).split(separator: "\n").map { $0.split(separator: ",", omittingEmptySubsequences: false) }
        #expect(row[0].last == "measurement_version" && row[1].last == Substring(String(measurementVersion)))
    }

    /// A session on its first sheet, with one circle touched two seconds
    /// after the sheet appeared at `onset`.
    private func onTheFirstSheet(onset: TimeInterval) throws -> (SessionModel, TrailRun) {
        let (research, _, _) = freshResearch()
        let session = try tmtTests.session(settings: research.settingsForNextSession())
        session.begin()
        session.showSheet()
        var run = TrailRun(sheet: session.plan.sheets[0], input: session.settings.input)
        run.appeared(at: onset)
        if session.settings.input == .tap {
            _ = run.tap(at: run.sheet.targets[0].point, time: onset + 2)
        } else {
            _ = run.strokeBegan(at: run.sheet.targets[0].point, time: onset + 2)
            run.strokeEnded(at: onset + 2.1)
        }
        session.update(run)
        return (session, run)
    }

    /// The interruptions saved with a sheet, each as "kind from to" in milliseconds.
    private func saved(_ run: TrailRun) -> [String] {
        run.interruptions.map { "\($0.kind.rawValue) \(Int($0.fromMs)) to \(Int($0.toMs))" }
    }

    @Test func aQuestionAboutStoppingThatIsAnsweredWithNoIsSavedWithTheSheet() throws {
        let (session, run) = try onTheFirstSheet(onset: 100)
        session.interruptionBegan(.stopQuestion, at: 103)
        session.interruptionEnded(.stopQuestion, at: 104.5)
        session.interruptionBegan(.appInactive, at: 110)
        session.interruptionEnded(.appInactive, at: 112)
        session.interruptionEnded(.appInactive, at: 113)   // nothing was going on
        session.complete(run, at: 120)
        #expect(saved(session.runs[0]) == [
            "stop-question 3000 to 4500", "app-inactive 10000 to 12000",
        ])
        let record = session.record(environment: environment)
        #expect(record.sheets[0].result.interruptions == 2 && record.sheets[0].result.interruptedMs == 3500)

        // Between sheets no clock runs, and nothing is noted; the next sheet starts clean.
        session.interruptionBegan(.stopQuestion, at: 121)
        session.interruptionEnded(.stopQuestion, at: 122)
        session.begin()
        session.showSheet()
        var next = TrailRun(sheet: session.plan.sheets[1], input: session.settings.input)
        next.appeared(at: 130)
        session.update(next)
        session.stop(at: 131)
        #expect(session.runs.count == 2 && session.runs[1].interruptions.isEmpty)
    }

    @Test func theQuestionThatEndsInAStopIsNotAnInterruption() throws {
        // The view may say that the question closed before or after it says "stop".
        for closesFirst in [false, true] {
            let (session, _) = try onTheFirstSheet(onset: 100)
            session.interruptionBegan(.stopQuestion, at: 103)
            session.interruptionEnded(.stopQuestion, at: 104)   // answered with "no"
            session.interruptionBegan(.stopQuestion, at: 106)
            if closesFirst { session.interruptionEnded(.stopQuestion, at: 107) }
            session.stop(at: 107)
            if !closesFirst { session.interruptionEnded(.stopQuestion, at: 107) }
            #expect(session.step == .finished)
            #expect(saved(session.runs[0]) == ["stop-question 3000 to 4000"],
                    "closes first: \(closesFirst)")
        }
    }

    @Test func anInterruptionThatIsGoingOnWhenTheSheetEndsIsKeptUpToThere() throws {
        let (session, run) = try onTheFirstSheet(onset: 100)
        session.interruptionBegan(.appInactive, at: 105)
        // The sheet ends while the app is still not in front, as it does
        // when its time runs out during a call.
        session.complete(run, at: 109)
        #expect(saved(session.runs[0]) == ["app-inactive 5000 to 9000"])
        session.interruptionEnded(.appInactive, at: 111)   // belongs to no sheet any more
        #expect(session.runs.count == 1)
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
        #expect(ResearchModel(defaults: defaults, directory: directory, exports: directory.appendingPathExtension("exports")).sessions.map(\.id) == [record.id])

        research.delete([record])
        #expect(research.sessions.isEmpty)
    }

    @Test func exportsOneZipOfTheSessionsChosen() throws {
        let (research, defaults, directory) = freshResearch()
        research.isEnabled = true
        let session = try session(settings: research.settingsForNextSession())
        for sheet in session.plan.sheets {
            session.showSheet()
            session.complete(finishedRun(sheet))
        }
        let record = session.record(environment: environment)
        research.save(record)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        var components = DateComponents()
        (components.year, components.month, components.day, components.hour, components.minute) = (2026, 12, 22, 9, 5)
        let now = try #require(calendar.date(from: components))
        let url = try research.exportZip(environment: environment, now: now, timeZone: calendar.timeZone)
        #expect(url.lastPathComponent == "tmt-export-20261222-0905.zip")
        let files = try #require(Zip.files(of: Data(contentsOf: url)))
        #expect(files.map(\.name) == [
            "tmt-export-20261222-0905.json", "tmt-sessions-20261222-0905.csv",
            "tmt-targets-20261222-0905.csv", "tmt-sessions-20261222-0905.json",
        ])
        let sessions = String(decoding: files[1].data, as: UTF8.self)
        #expect(sessions.split(separator: "\r\n").count == 2 || sessions.split(separator: "\n").count == 2)
        #expect(sessions.contains("P-1"))
        let loaded = try TrailSessionRecord.loadAll(from: files[3].data)
        #expect(loaded.map(\.id) == research.sessions.map(\.id))
        let about = try #require(JSONSerialization.jsonObject(with: files[0].data) as? [String: Any])
        #expect(about["app"] as? String == environment.app)
        #expect(about["sessions"] as? Int == 1)
        #expect(about["savedSessions"] as? Int == 1)
        #expect((about["selection"] as? [String: Any])?.isEmpty == true)

        // The day the session started holds it; the day after holds nothing,
        // and what holds nothing gives no export.
        let day = ExportSelection.instants(firstDay: record.startedAt, lastDay: record.startedAt, calendar: calendar)
        let thatDay = ExportSelection(tests: [record.test.id], from: day.from, before: day.before)
        #expect(research.sessions(heldBy: thatDay).map(\.id) == [record.id])
        let chosen = try research.exportZip(thatDay, environment: environment, now: now, timeZone: calendar.timeZone)
        let chosenFiles = try #require(Zip.files(of: Data(contentsOf: chosen)))
        let chosenAbout = try #require(JSONSerialization.jsonObject(with: chosenFiles[0].data) as? [String: Any])
        let written = try #require(chosenAbout["selection"])
        #expect(ExportSelection(json: written) == thatDay)
        // One export at a time is kept: the earlier zip is gone.
        #expect(try FileManager.default.contentsOfDirectory(atPath: chosen.deletingLastPathComponent().path).count == 1)

        let dayAfter = ExportSelection(from: day.before)
        #expect(research.sessions(heldBy: dayAfter).isEmpty)
        #expect(throws: ExportBundle.Failure.noSession) {
            try research.exportZip(dayAfter, environment: environment, now: now, timeZone: calendar.timeZone)
        }

        // The zip holds saved sessions, so it does not stay on the device
        // longer than they do: it goes when the app starts again, and when
        // a session or all of them are deleted in the app.
        func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }
        #expect(isThere(chosen))
        _ = ResearchModel(defaults: defaults, directory: directory, exports: directory.appendingPathExtension("exports"))
        #expect(!isThere(chosen))
        let second = try research.exportZip(environment: environment, now: now, timeZone: calendar.timeZone)
        #expect(isThere(second))
        research.delete([record])
        #expect(!isThere(second))
        research.save(record)
        let third = try research.exportZip(environment: environment, now: now, timeZone: calendar.timeZone)
        #expect(isThere(third))

        research.deleteAll()
        #expect(research.sessions.isEmpty)
        #expect(!isThere(third))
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

        session.sheetWidthPoints = 700
        let record = session.record(environment: environment,
                                    density: ScreenDensity(pointsPerInch: 132, basis: .deviceType))
        #expect(record.display.circleDiameterMm == 13.5)
        #expect(session.record(environment: environment).display.circleDiameterMm == nil)
        #expect(record.test.id == AppModel.fullTestID)
        #expect(record.sheets.filter { !$0.sheet.isPractice }.allSatisfy { $0.sheet.trailLengthBand != nil })
        #expect(record.participant == "P-1")
        #expect(record.settings.seed == 7)
        #expect(record.summary.parts.map(\.id) == ["A", "B"])
        #expect(record.summary.parts.allSatisfy { $0.completed })
    }

    @Test func countsDownBeforeEachSheetWhenTheSessionDoes() throws {
        var counting = settings
        counting.countdownSeconds = 3
        let session = try session(settings: counting)
        session.begin()
        #expect(session.step == .countdown(0))
        session.begin()   // a second touch on the button changes nothing
        #expect(session.step == .countdown(0))
        session.showSheet()
        #expect(session.step == .sheet(0))
        session.complete(finishedRun(session.plan.sheets[0]))
        #expect(session.step == .instructions(1))
        #expect(session.record(environment: environment).settings.countdownSeconds == 3)

        // Without a countdown the sheet comes at once.
        let plain = try self.session(settings: settings)
        plain.begin()
        #expect(plain.step == .sheet(0))

        // Stopped during the countdown: nothing was done, nothing to save.
        let stopped = try self.session(settings: counting)
        stopped.begin()
        stopped.stop()
        #expect(stopped.step == .finished && !stopped.hasData)
    }

    @Test func aSheetThatRunsOutOfTimeGivesWayToTheNext() throws {
        let session = try session(settings: settings)
        session.showSheet()
        session.complete(finishedRun(session.plan.sheets[0]))
        session.showSheet()
        let sheet = session.plan.sheets[1]
        #expect(sheet.timeLimitSeconds == 300)
        var run = TrailRun(sheet: sheet, input: .tap)
        run.appeared(at: 0)
        _ = run.tap(at: sheet.targets[0].point, time: 2)
        session.update(run)
        #expect(!session.timeIsUp)
        let ended = run.timeRanOut()
        session.update(run)
        #expect(ended && session.timeIsUp)
        session.complete(run)
        #expect(session.step == .instructions(2) && !session.timeIsUp)

        session.stop()
        let part = try #require(session.record(environment: environment).summary.parts.first)
        #expect(part.timedOut && !part.completed && part.reached == 1 && part.totalMs == nil)
    }

    @Test func onceAPencilIsUsedOnlyThePencilCounts() {
        var gate = TouchGate()
        #expect(gate.began(.finger) == .begin)
        #expect(gate.began(.finger) == .ignore)   // a second finger while the first is down
        gate.ended()
        #expect(gate.began(.finger) == .begin)
        // The pencil lands while the hand is on the screen: it takes over.
        #expect(gate.began(.pencil) == .replace)
        #expect(gate.pencilSeen)
        #expect(gate.began(.finger) == .ignore)
        gate.ended()
        // From now on the hand is not an answer, on this sheet or the next.
        #expect(gate.began(.finger) == .ignore)
        #expect(gate.began(.pencil) == .begin)
        #expect(gate.began(.pencil) == .ignore)
        var next = TouchGate(pencilSeen: gate.pencilSeen)
        #expect(next.began(.finger) == .ignore)
        #expect(next.began(.pencil) == .begin)

        #expect(SheetSurface.tool(of: .direct) == .finger)
        #expect(SheetSurface.tool(of: .pencil) == .pencil)
        #expect(SheetSurface.tool(of: .indirectPointer) == .pointer)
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

    @Test func theMovingExampleGoesFromTheFirstCircleToTheLast() {
        // Drawing: the finger stays down and the line follows it.
        let waiting = DemoFrame(phase: 0, circles: 3, input: .draw)
        #expect(waiting.progress == 0 && waiting.reached == 0 && !waiting.fingerDown)
        let onFirst = DemoFrame(phase: 0.1, circles: 3, input: .draw)
        #expect(onFirst.progress == 0 && onFirst.reached == 1 && onFirst.fingerDown)
        let halfway = DemoFrame(phase: 0.42, circles: 3, input: .draw)
        #expect(abs(halfway.progress - 1) < 1e-9 && halfway.reached == 2 && halfway.fingerDown)
        let between = DemoFrame(phase: 0.5, circles: 3, input: .draw)
        #expect(between.progress > 1 && between.progress < 2 && between.reached == 2)
        let done = DemoFrame(phase: 0.9, circles: 3, input: .draw)
        #expect(done.progress == 2 && done.reached == 3)
        #expect(DemoFrame.finished(circles: 3, input: .draw) == DemoFrame(phase: 1, circles: 3, input: .draw))

        // Touching: the finger is lifted between two circles.
        #expect(DemoFrame(phase: 0.1, circles: 3, input: .tap).fingerDown)
        #expect(!DemoFrame(phase: 0.27, circles: 3, input: .tap).fingerDown)
        #expect(DemoFrame(phase: 0.42, circles: 3, input: .tap).fingerDown)
        #expect(DemoFrame(phase: 0.9, circles: 3, input: .tap).fingerDown)

        // Two circles: one step.
        #expect(DemoFrame(phase: 0.9, circles: 2, input: .draw).progress == 1)
        #expect(DemoFrame(phase: 0.9, circles: 2, input: .draw).reached == 2)
    }

    @Test func saysHowToAnswerBeforeTheFirstSheetOfEachPart() throws {
        let session = try session(settings: settings)
        let pages = session.plan.sheets.indices.map(session.page(for:))
        #expect(pages.map(\.isPractice) == [true, false, true, false])
        #expect(pages.map { $0.how != nil } == [true, false, true, false])
        #expect(pages[0].how == session.texts.howToDraw)
        // The example shows the first circles of the sheet that follows.
        #expect(pages.map { $0.example != nil } == [true, false, true, false])
        #expect(pages[0].example == ["1", "2", "3"] && pages[2].example == ["1", "A", "2"])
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

/// The app's colours are those of the shared design tokens.
@MainActor
@Suite("Design tokens")
struct DesignTests {
    private func parts(_ colour: UIColor, dark: Bool) -> [CGFloat] {
        let resolved = colour.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    /// The accent is a colour of the asset catalogue, where the system looks
    /// for it; it has to be the one the tokens name for trail making.
    @Test(arguments: [false, true])
    func theAccentOfTheCatalogueIsTheTokens(dark: Bool) throws {
        let catalogue = try #require(UIColor(named: "AccentColor"))
        // The catalogue writes three decimals; half an eighth bit is the room.
        for (found, wanted) in zip(parts(catalogue, dark: dark), parts(Design.accent, dark: dark)) {
            #expect(abs(found - wanted) < 0.002)
        }
    }

    @Test func aLargeButtonIsTheSameOnADarkDevice() {
        #expect(parts(Design.button, dark: true) == parts(Design.accent, dark: false))
        #expect(parts(Design.onButton, dark: true) == [1, 1, 1, 1])
    }

    @Test func aColourOfTheSheetIsTheSameOnADarkDevice() {
        let line = Design.instrument(.line)
        #expect(parts(line, dark: false) == parts(line, dark: true))
        // What is not opaque in the tokens is not opaque on the sheet.
        #expect(parts(line, dark: false)[3] == CGFloat(DesignTokens.bundled.colour(.line).alpha))
    }

    @Test func aColourAroundTheSheetFollowsTheDevice() {
        let text = Design.interface(.textSecondary)
        #expect(parts(text, dark: false) != parts(text, dark: true))
    }
}
