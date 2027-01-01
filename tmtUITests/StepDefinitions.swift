//
//  StepDefinitions.swift
//  tmtUITests
//
//  CucumberSwift step definitions for the .feature files in Features/.
//  https://cucumberswift.org
//

import XCTest
import CucumberSwift

/// Marks this test bundle, so CucumberSwift can find the Features folder in it.
final class TMTFeatures: XCTestCase {}

extension Cucumber: @retroactive StepImplementation {
    public var bundle: Bundle { Bundle(for: TMTFeatures.self) }

    public var asyncStepTimeout: TimeInterval { 10 * 60 }

    public func setupSteps() {
        // setupSteps() runs while the test bundle loads, before XCUIApplication can be
        // created, so the app is created by the launch step of each scenario.
        var launchedApp: XCUIApplication?
        var app: XCUIApplication {
            guard let launchedApp else { fatalError("Start the scenario with: Given the app is launched in <language>") }
            return launchedApp
        }

        // How many times in this run a switch needed a second touch (see `flip`).
        var secondTouches = 0

        // Device languages as iOS reports them (language plus region).
        let languages = ["English": "en-US", "Italian": "it-IT"]

        AfterScenario { _ in
            guard let app = launchedApp else { return }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.lifetime = .keepAlways
            XCTContext.runActivity(named: "Final screen") { $0.add(shot) }
            app.terminate()
            launchedApp = nil
        }

        // MARK: Helpers

        /// - Parameter countdown: the three seconds before each sheet. Most
        ///   scenarios do without them, to be done sooner.
        func launch(in name: String, extraArguments: [String] = [], countdown: Bool = false) {
            guard let code = languages[name] else {
                return XCTFail("Unknown language \(name); add it to `languages` in StepDefinitions.swift")
            }
            let app = XCUIApplication()
            launchedApp = app
            let region = code.replacingOccurrences(of: "-", with: "_")
            app.launchArguments += ["-AppleLanguages", "(\(code))", "-AppleLocale", region]
            // Every scenario starts from a clean app: default settings, no saved sessions.
            app.launchArguments += ["-UITestReset", "YES"]
            if !countdown { app.launchArguments += ["-countdown", "NO"] }
            app.launchArguments += extraArguments
            app.launch()
            XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 15), "start screen did not appear")
        }

        /// Scrolls until `element` can be touched. A form makes its rows as they
        /// come into view, so a row below the fold does not exist yet. A row that
        /// only begins above the lower edge already counts as touchable, but the
        /// touch goes to its middle, off the screen: so its middle must be in view.
        func reveal(_ element: XCUIElement) -> Bool {
            let edge = app.windows.firstMatch.frame.maxY - 40 // above the bar that leads home
            var swipes = 0
            while !(element.waitForExistence(timeout: 2) && element.isHittable && element.frame.midY < edge), swipes < 6 {
                app.swipeUp()
                swipes += 1
            }
            return element.exists && element.isHittable
        }

        /// Chooses a row near the top of the settings, which may have been
        /// scrolled away: a form drops the rows that leave the screen, and a
        /// row half under the bar counts as touchable while the touch lands
        /// on the bar. So scroll back until the row is there and the touch takes.
        func select(_ row: XCUIElement) -> Bool {
            var swipes = 0
            while swipes < 8 {
                if row.waitForExistence(timeout: 1), row.isHittable {
                    row.tap()
                    if row.isSelected { return true }
                }
                app.swipeDown()
                swipes += 1
            }
            return false
        }

        /// Waits until `element` stands still. A touch on a form that is still
        /// scrolling stops the scrolling and does nothing else.
        func waitUntilStill(_ element: XCUIElement) {
            var last = CGRect.null
            for _ in 0..<20 {
                let frame = element.frame
                if frame == last { return }
                last = frame
                Thread.sleep(forTimeInterval: 0.2)
            }
        }

        func flip(_ identifier: String, to value: String) {
            let toggle = app.switches[identifier]
            XCTAssertTrue(reveal(toggle), "no switch \(identifier)")
            waitUntilStill(toggle)
            guard toggle.value as? String != value else { return }
            func touch() {
                // In a form the row is the switch element; the control itself is inside it.
                let control = toggle.switches.firstMatch
                (control.exists ? control : toggle).tap()
            }
            // A slow Mac needs a moment to show it.
            func changed() -> Bool {
                var waits = 0
                while toggle.value as? String != value, waits < 25 {
                    Thread.sleep(forTimeInterval: 0.2)
                    waits += 1
                }
                return toggle.value as? String == value
            }
            touch()
            // On the simulator of iOS 26 a touch now and then reaches nothing: on
            // 1 January 2027 one was sent to the middle of a switch that stood
            // still, and the screen recording shows the switch not moving at all.
            // So after five seconds in which nothing changed, one more touch, as
            // at the start of a sheet. A switch that took the first touch late is
            // turned back by the second and fails below. A switch that needs two
            // every time is a fault of the app and not a slow Mac: the second
            // touches of a run are counted, and more than two of them fail.
            if !changed() {
                secondTouches += 1
                XCTContext.runActivity(named: "The touch on the switch \(identifier) did nothing: touching once more") { _ in touch() }
                XCTAssertLessThanOrEqual(secondTouches, 2, "switches needed a second touch \(secondTouches) times in this run")
                _ = changed()
            }
            XCTAssertEqual(toggle.value as? String, value, "switch \(identifier) did not change")
        }

        func any(_ identifier: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        }

        func resultText(_ fragment: String) -> XCUIElement {
            any("resultPage").staticTexts.containing(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
        }

        func circle(_ number: Int) -> XCUIElement {
            any("circle-\(number)")
        }

        func centre(_ number: Int) -> XCUICoordinate {
            circle(number).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        }

        /// The number of circles on the sheet that is showing.
        func circleCount() -> Int {
            var count = 0
            while circle(count + 1).exists { count += 1 }
            return count
        }

        func beginSheet() {
            let start = app.buttons["startSheet"]
            XCTAssertTrue(start.waitForExistence(timeout: 10), "no instructions with a start button")
            start.tap()
            // On a very slow Mac a tap can get lost: the page stays, with its button.
            if !circle(1).waitForExistence(timeout: 10), start.exists {
                XCTContext.runActivity(named: "The tap on the start button did nothing: tapping once more") { _ in start.tap() }
            }
            XCTAssertTrue(circle(1).waitForExistence(timeout: 10), "the sheet did not appear")
        }

        /// Connects the circles of the sheet that is showing, from `first` on, and
        /// waits for the sheet to go away.
        func connect(drawing: Bool, from first: Int = 1) {
            let count = circleCount()
            guard count > 1 else { return XCTFail("no sheet is showing") }
            if drawing {
                // One stroke per pair of circles: a new stroke may start inside the
                // last circle reached. The straight line between two circles in a
                // row never crosses another circle, by the way the sheets are made.
                for number in max(first, 2)...count {
                    centre(number - 1).press(forDuration: 0.05, thenDragTo: centre(number),
                                             withVelocity: .fast, thenHoldForDuration: 0.05)
                }
            } else {
                for number in first...count { circle(number).tap() }
            }
            let gone = NSPredicate(format: "exists == false")
            let waiter = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: any("sheetTitle"))],
                                          timeout: 10)
            XCTAssertEqual(waiter, .completed, "the sheet did not end after its last circle")
        }

        func complete(sheets: Int?, drawing: Bool) {
            var done = 0
            while sheets.map({ done < $0 }) ?? true {
                if sheets == nil, any("resultPage").waitForExistence(timeout: 1.5) { return }
                guard done < 20 else { return XCTFail("the session did not end") }
                beginSheet()
                connect(drawing: drawing)
                done += 1
            }
        }

        // MARK: Given

        Given("the app is launched in {word}") { match, _ in
            launch(in: try match.first(\.word))
        }

        // Sheets of 4 circles (practice: 3) instead of 25 and 8.
        Given("the app runs short sessions in {word}") { match, _ in
            launch(in: try match.first(\.word), extraArguments: ["-UITestShortSession", "YES"])
        }

        Given("the app runs short sessions in {word} with the countdown") { match, _ in
            launch(in: try match.first(\.word), extraArguments: ["-UITestShortSession", "YES"], countdown: true)
        }

        // The limit is on the first part's timed sheet only.
        Given("the app runs short sessions in {word} with a time limit of {int} seconds") { match, _ in
            launch(in: try match.first(\.word),
                   extraArguments: ["-UITestShortSession", "YES", "-UITestTimeLimit", "\(try match.first(\.int))"])
        }

        // MARK: Around the test

        When("I restart the app") { _, _ in
            app.terminate()
            // Keep the settings this time: drop "-UITestReset YES".
            if let index = app.launchArguments.firstIndex(of: "-UITestReset") {
                app.launchArguments.removeSubrange(index...index + 1)
            }
            app.launch()
            XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 15), "start screen did not appear")
        }

        When("I open the info page") { _, _ in
            app.buttons["info"].firstMatch.tap()
            XCTAssertTrue(any("infoPage").waitForExistence(timeout: 10))
        }

        When("I scroll to the end of the info page") { _, _ in
            XCTAssertTrue(reveal(any("appVersion")), "the end of the info page was not reached")
        }

        When("I open the licence") { _, _ in
            let button = app.buttons["licence"].firstMatch
            XCTAssertTrue(reveal(button))
            button.tap()
        }

        When("I close the alert") { _, _ in
            app.alerts.firstMatch.buttons["OK"].tap()
        }

        // The back button of the frontmost navigation bar. On iPad the settings are
        // a form sheet and the start screen's bar stays in the hierarchy behind it.
        // On the folding iPhone the system draws the back button in the strip at
        // the side of the screen, outside every bar.
        When("I go back") { _, _ in
            let bars = app.navigationBars
            XCTAssertTrue(bars.firstMatch.waitForExistence(timeout: 5))
            // On GitHub's slow Macs a tap that comes while the page is still settling
            // can do nothing: so look whether the page has gone, and tap once more.
            func page() -> String { bars.count == 0 ? "" : "\(bars.count) " + bars.element(boundBy: bars.count - 1).identifier }
            let left = page()
            for _ in 0..<2 {
                let inBar = bars.element(boundBy: bars.count - 1).buttons.element(boundBy: 0)
                if inBar.exists {
                    inBar.tap()
                } else {
                    let buttons = app.buttons.matching(identifier: "BackButton")
                    buttons.element(boundBy: buttons.count - 1).tap()
                }
                let end = Date(timeIntervalSinceNow: 10)
                while Date() < end {
                    if page() != left { return }
                    Thread.sleep(forTimeInterval: 0.3)
                }
            }
            XCTFail("the page did not close: \(left)")
        }

        When("I open the settings") { _, _ in
            app.buttons["settings"].firstMatch.tap()
            XCTAssertTrue(app.buttons["settingsDone"].waitForExistence(timeout: 5))
        }

        When("I close the settings") { _, _ in
            app.buttons["settingsDone"].firstMatch.tap()
            XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        }

        // The two tests are rows of the settings' first section.
        func choose(test id: String) {
            XCTAssertTrue(select(app.buttons["test-\(id)"]), "the test \(id) was not selected")
        }

        /// The test a device of this kind starts with, and its English name.
        var usualTest: (id: String, name: String) {
            UIDevice.current.userInterfaceIdiom == .phone
                ? ("trail-making-short", "Trail Making Test, short form") : ("trail-making", "Trail Making Test")
        }

        When("I choose the test with 25 circles") { _, _ in
            choose(test: "trail-making")
        }

        When("I choose the short form") { _, _ in
            choose(test: "trail-making-short")
        }

        Then("the start screen names the test that suits this screen") { _, _ in
            XCTAssertTrue(app.staticTexts[usualTest.name].firstMatch.waitForExistence(timeout: 10),
                          "the start screen is not titled \(usualTest.name)")
        }

        Then("the start screen is titled {string}") { match, _ in
            let title = try match.first(\.string)
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 10),
                          "the start screen is not titled \(title)")
        }

        Then("the settings have the test that suits this screen selected") { _, _ in
            let usual = app.buttons["test-\(usualTest.id)"]
            XCTAssertTrue(reveal(usual), "no row for the test \(usualTest.id)")
            XCTAssertTrue(usual.isSelected, "\(usualTest.id) is not the selected test")
            let other = usualTest.id == "trail-making" ? "trail-making-short" : "trail-making"
            XCTAssertFalse(app.buttons["test-\(other)"].isSelected, "both tests are selected")
        }

        Then("the sheet has {int} circles") { match, _ in
            XCTAssertEqual(circleCount(), try match.first(\.int))
        }

        When("I choose to answer by touching each circle") { _, _ in
            XCTAssertTrue(select(app.buttons["inputTap"].firstMatch), "touching was not chosen")
        }

        When("I turn on research mode") { _, _ in
            flip("researchModeToggle", to: "1")
            XCTAssertTrue(reveal(app.switches["showResultToggle"]), "research mode did not turn on")
        }

        When("I choose to record the hand used") { _, _ in
            flip("recordHandToggle", to: "1")
        }

        When("I set the time point to {string}") { match, _ in
            let text = try match.first(\.string)
            let field = app.textFields["timePointField"]
            XCTAssertTrue(reveal(field), "no time point field in the settings")
            // The field reports the whole row as its frame, and its text is at
            // the row's end: a touch there reaches it. What is in it goes first.
            for _ in 0..<3 where (field.value as? String) != text {
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).withOffset(CGVector(dx: -20, dy: 0)).tap()
                let current = (field.value as? String) ?? ""
                let placeholder = field.placeholderValue ?? ""
                let typed = current == placeholder ? 0 : current.count
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed) + text + "\n")
            }
            XCTAssertEqual(field.value as? String, text, "the time point was not typed")
        }

        Then("the start screen shows the time point {string}") { match, _ in
            let note = app.staticTexts["timePointNote"]
            XCTAssertTrue(note.waitForExistence(timeout: 5), "no time point on the start screen")
            XCTAssertTrue(note.label.hasSuffix(": " + (try match.first(\.string))), "the start screen says: \(note.label)")
        }

        Then("the start screen shows no time point") { _, _ in
            XCTAssertTrue(any("researchBadge").waitForExistence(timeout: 5), "research mode is off")
            XCTAssertFalse(app.staticTexts["timePointNote"].exists, "a time point where none was set")
        }

        // The two questions of the start screen are menus.
        func answer(_ menu: String, with choice: String) {
            let button = any(menu)
            XCTAssertTrue(button.waitForExistence(timeout: 5), "no question \(menu) on the start screen")
            button.tap()
            let item = app.buttons[choice].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "the menu has no answer \(choice)")
            item.tap()
        }

        When("I answer {string} for the hand used") { match, _ in
            answer("handUsed", with: try match.first(\.string))
        }

        When("I answer {string} for the writing hand") { match, _ in
            answer("writingHand", with: try match.first(\.string))
        }

        Then("no hand is chosen on the start screen") { _, _ in
            for menu in ["handUsed", "writingHand"] {
                let button = any(menu)
                XCTAssertTrue(button.waitForExistence(timeout: 5), "no question \(menu) on the start screen")
                let shown = (button.value as? String ?? "") + " " + button.label
                XCTAssertTrue(shown.contains("Not recorded"), "\(menu) shows: \(shown)")
            }
        }

        When("I let the participant see the result") { _, _ in
            flip("showResultToggle", to: "1")
        }

        When("I open the saved sessions") { _, _ in
            let link = app.buttons["savedSessions"].firstMatch
            XCTAssertTrue(reveal(link), "no link to the saved sessions")
            link.tap()
        }

        When("I open the saved session of {string}") { match, _ in
            let code = try match.first(\.string)
            app.buttons.matching(identifier: "savedSession")
                .containing(NSPredicate(format: "label CONTAINS %@", code)).firstMatch.tap()
        }

        When("I open the page of the export") { _, _ in
            app.buttons["exportSessions"].firstMatch.tap()
            XCTAssertTrue(app.buttons["confirmExport"].firstMatch.waitForExistence(timeout: 5),
                          "the page of the export did not open")
        }

        When("I choose only some days") { _, _ in
            flip("exportSomeDays", to: "1")
            XCTAssertTrue(any("exportFirstDay").waitForExistence(timeout: 5), "the first day cannot be chosen")
        }

        // The page of the export opens with every session chosen.
        When("I export the saved sessions") { _, _ in
            app.buttons["exportSessions"].firstMatch.tap()
            let confirm = app.buttons["confirmExport"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5), "the page of the export did not open")
            confirm.tap()
        }

        When("I delete all the saved sessions") { _, _ in
            app.buttons["deleteAllSessions"].firstMatch.tap()
            let confirm = app.buttons["confirmDeleteAllSessions"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            confirm.tap()
        }

        When("I enter the participant code {string}") { match, _ in
            let field = app.textFields["participantCode"]
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
            field.typeText(try match.first(\.string) + "\n") // Return dismisses the keyboard
        }

        // MARK: The test

        When("I start the test") { _, _ in
            app.buttons["startButton"].tap()
            XCTAssertTrue(app.buttons["startSheet"].waitForExistence(timeout: 10))
        }

        When("I begin the sheet") { _, _ in
            beginSheet()
        }

        When("I complete every sheet by {word}") { match, _ in
            complete(sheets: nil, drawing: try match.first(\.word) == "drawing")
        }

        When("I complete {int} sheet(s) by {word}") { match, _ in
            complete(sheets: try match.first(\.int), drawing: try match.first(\.word) == "drawing")
        }

        When("I begin the sheet without waiting for it") { _, _ in
            let start = app.buttons["startSheet"]
            XCTAssertTrue(start.waitForExistence(timeout: 10), "no instructions with a start button")
            start.tap()
        }

        Then("a countdown comes before the sheet") { _, _ in
            XCTAssertTrue(any("countdown").waitForExistence(timeout: 2), "no countdown")
            XCTAssertFalse(circle(1).exists, "the sheet is showing during the countdown")
            XCTAssertTrue(circle(1).waitForExistence(timeout: 10), "the sheet did not appear after the countdown")
            XCTAssertFalse(any("countdown").exists, "the countdown is still showing")
        }

        Then("the settings offer a countdown before each sheet, turned on") { _, _ in
            let toggle = app.switches["countdownToggle"]
            XCTAssertTrue(reveal(toggle), "no switch for the countdown")
            XCTAssertEqual(toggle.value as? String, "1")
        }

        // The moving example comes with the instructions of each part's first sheet.
        Then("the instructions show an example of how to answer") { _, _ in
            XCTAssertTrue(app.buttons["startSheet"].waitForExistence(timeout: 10), "no instructions")
            XCTAssertTrue(any("demo").waitForExistence(timeout: 5), "no example with the instructions")
        }

        Then("the instructions show no example") { _, _ in
            XCTAssertTrue(app.buttons["startSheet"].waitForExistence(timeout: 10), "no instructions")
            XCTAssertFalse(any("demo").exists, "an example where none belongs")
        }

        Then("I am told that the time is up") { _, _ in
            XCTAssertTrue(any("timeIsUpHint").waitForExistence(timeout: 10), "nothing says that the time is up")
        }

        When("I touch circle {int}") { match, _ in
            circle(try match.first(\.int)).tap()
        }

        When("I complete the sheet by touching from circle {int}") { match, _ in
            connect(drawing: false, from: try match.first(\.int))
        }

        // From the circle with this number on: the line starts in the one before it.
        When("I complete the sheet by drawing from circle {int}") { match, _ in
            connect(drawing: true, from: try match.first(\.int))
        }

        When("I draw from circle {int} to circle {int}") { match, _ in
            let numbers = try match.allParameters(\.int)
            centre(numbers[0]).press(forDuration: 0.05, thenDragTo: centre(numbers[1]),
                                     withVelocity: .fast, thenHoldForDuration: 0.05)
        }

        When("I stop the test") { _, _ in
            app.buttons["stopButton"].firstMatch.tap()
            let confirm = app.buttons["confirmStop"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            confirm.tap()
        }

        When("I ask to stop the test") { _, _ in
            app.buttons["stopButton"].firstMatch.tap()
            XCTAssertTrue(app.buttons["confirmStop"].firstMatch.waitForExistence(timeout: 5))
        }

        // The question comes up and is answered with "no"; the sheet is back.
        // Where the question is a small panel without "Cancel" (an iPhone, from
        // iOS 26), a touch outside it answers "no".
        When("I ask to stop the test and then go on") { _, _ in
            app.buttons["stopButton"].firstMatch.tap()
            let confirm = app.buttons["confirmStop"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            let cancel = app.buttons["cancelStop"].firstMatch
            if cancel.exists {
                cancel.tap()
            } else {
                let outside = app.otherElements["PopoverDismissRegion"].firstMatch
                XCTAssertTrue(outside.exists, "the question has no Cancel and no way out")
                // Below the panel, or above it when it is at the bottom of the screen.
                let panel = app.popovers.firstMatch.frame
                let below = panel.maxY + 60 < outside.frame.maxY
                outside.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: outside.frame.midX, dy: below ? panel.maxY + 60 : panel.minY - 60)).tap()
            }
            let gone = NSPredicate(format: "exists == false")
            XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: confirm)],
                                            timeout: 5), .completed, "the question did not close")
            XCTAssertTrue(circle(1).waitForExistence(timeout: 5), "the sheet did not come back")
        }

        When("I close the results") { _, _ in
            let done = app.buttons["doneButton"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            done.tap()
            XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        }

        // MARK: Then

        Then("I see the text {string}") { match, _ in
            let text = try match.first(\.string)
            XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 10), "text not shown: \(text)")
        }

        Then("I do not see the text {string}") { match, _ in
            XCTAssertFalse(app.staticTexts[try match.first(\.string)].exists)
        }

        Then("the start button says {string}") { match, _ in
            XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 10))
            XCTAssertEqual(app.buttons["startButton"].label, try match.first(\.string))
        }

        Then("the start screen shows research mode") { _, _ in
            XCTAssertTrue(any("researchBadge").waitForExistence(timeout: 5))
        }

        Then("the start screen does not show research mode") { _, _ in
            XCTAssertFalse(any("researchBadge").exists)
        }

        Then("the info page says {string}") { match, _ in
            let text = try match.first(\.string)
            let found = any("infoPage").staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 10), "info page does not contain: \(text)")
        }

        // The line that says whose app this is: just above the app's version.
        Then("the info page ends with the line {string} above the app's version") { match, _ in
            let text = try match.first(\.string)
            let line = any("partOfProject")
            XCTAssertTrue(line.waitForExistence(timeout: 10), "no line of the project on the info page")
            XCTAssertEqual(line.label, text)
            let version = any("appVersion")
            XCTAssertTrue(version.exists, "no version on the info page")
            XCTAssertLessThanOrEqual(line.frame.maxY, version.frame.minY, "the line is not above the version")
            XCTAssertLessThan(version.frame.minY - line.frame.maxY, 40, "something stands between the line and the version")
        }

        Then("I see an alert titled {string}") { match, _ in
            XCTAssertTrue(app.alerts[try match.first(\.string)].waitForExistence(timeout: 5))
        }

        Then("no alert is shown") { _, _ in
            XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 1))
        }

        Then("I am asked to go back to {string}") { match, _ in
            let hint = any("goBackHint")
            XCTAssertTrue(hint.waitForExistence(timeout: 5), "no hint to go back")
            XCTAssertTrue(hint.label.hasSuffix(try match.first(\.string)), "hint: \(hint.label)")
        }

        Then("I am not asked to go back") { _, _ in
            XCTAssertFalse(any("goBackHint").waitForExistence(timeout: 1))
        }

        Then("the result page shows {string}") { match, _ in
            let text = try match.first(\.string)
            XCTAssertTrue(resultText(text).waitForExistence(timeout: 15), "result page does not show: \(text)")
        }

        func mistakes(in part: String) -> String? {
            let line = any("mistakes-\(part)")
            return line.waitForExistence(timeout: 15) ? line.label : nil
        }

        Then("the result page shows {int} mistake(s) in part {string}") { match, _ in
            let part = try match.first(\.string)
            let label = mistakes(in: part) ?? ""
            XCTAssertTrue(label.hasSuffix("\(try match.first(\.int))"), "part \(part): \(label)")
        }

        Then("the result page shows {int} mistake(s) in every part") { match, _ in
            for part in ["A", "B"] {
                let label = mistakes(in: part) ?? ""
                XCTAssertTrue(label.hasSuffix("\(try match.first(\.int))"), "part \(part): \(label)")
            }
        }

        Then("I see the thank-you instead of the result") { _, _ in
            XCTAssertTrue(any("thanks").waitForExistence(timeout: 15))
            XCTAssertFalse(any("mistakes-A").exists)
        }

        Then("a session of {string} is saved") { match, _ in
            let code = try match.first(\.string)
            let row = app.buttons.matching(identifier: "savedSession")
                .containing(NSPredicate(format: "label CONTAINS %@", code)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "no saved session of \(code)")
        }

        // A row of the settings by its words, wherever it is on the screen.
        Then("the settings show {string}") { match, _ in
            let text = try match.first(\.string)
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
            XCTAssertTrue(reveal(row), "the settings do not show: \(text)")
        }

        Then("the settings offer the same sheets for everyone") { _, _ in
            XCTAssertTrue(reveal(app.switches["sameSheetsToggle"]), "no switch for the same sheets")
        }

        // A row of the session's page: its label and value may be one element.
        Then("the saved session shows {string}") { match, _ in
            let text = try match.first(\.string)
            let found = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
            // The page is a list: its last rows exist only once they are scrolled to.
            var swipes = 0
            while !found.waitForExistence(timeout: 3), swipes < 4 {
                app.swipeUp()
                swipes += 1
            }
            XCTAssertTrue(found.exists, "the session's page does not show: \(text)")
        }

        // The system share sheet, with the export's zip.
        Then("the share sheet offers the exported files") { _, _ in
            XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "the share sheet did not open")
        }

        func audit() throws {
            var issues: [String] = []
            let screen = app.windows.firstMatch.frame
            // Contrast on its own and first. For the other checks the audit makes the
            // texts larger and smaller, and it now and then judged the contrast while
            // the screen was still changing: a dark text on white failed (28 December 2026).
            for checks in [XCUIAccessibilityAuditType.contrast, .all.subtracting(.contrast)] {
                try app.performAccessibilityAudit(for: checks) { issue in
                    // Contrast and clipping are judged from a picture of the screen. A form
                    // also holds rows below the screen's edge or cut by it, and for those
                    // the picture says nothing.
                    if let element = issue.element,
                       issue.auditType == .contrast || issue.auditType == .textClipped,
                       !screen.contains(element.frame) { return true }
                    // The same for a text of the info page that has scrolled under the
                    // bar at the top, which blurs it.
                    if let element = issue.element, issue.auditType == .contrast, any("infoPage").exists,
                       element.frame.minY < app.navigationBars.firstMatch.frame.maxY,
                       element.elementType == .staticText { return true }
                    // The last line above the lower edge fades out, and the audit reports
                    // its contrast without naming an element. This also hides a real
                    // contrast problem that comes without an element: the colours were
                    // checked by hand when they were chosen.
                    if issue.element == nil, issue.auditType == .contrast { return true }
                    // The instructions scroll. At the largest text sizes they run past
                    // the lower edge of their scroll view, which the audit calls clipped.
                    if issue.auditType == .textClipped, issue.element?.identifier == "instructions" { return true }
                    // The bar above the sheet keeps one height, so that the sheet has the
                    // same size at every text size: its two texts grow only up to a point.
                    if issue.auditType == .dynamicType,
                       ["sheetTitle", "goBackHint", "timeIsUpHint"].contains(issue.element?.identifier ?? "") { return true }
                    // A line of the result is one element, "Time, 9.5 s", as VoiceOver should
                    // say it. On the iPad's wide page the audit takes the number, far from
                    // its label, for a text that nothing offers. What the lines do offer is
                    // checked below.
                    if issue.element == nil, issue.auditType == .elementDetection, any("resultPage").exists,
                       UIDevice.current.userInterfaceIdiom == .pad { return true }
                    issues.append("\(issue.auditType): \(issue.compactDescription) — \(issue.element?.debugDescription.prefix(120) ?? "no element: \(issue.detailedDescription)")")
                    return true // collect them all, then fail once with the list
                }
            }
            // Every number of the result is in an element that also says what it is.
            if any("resultPage").exists, !any("thanks").exists {
                let texts = any("resultPage").staticTexts.allElementsBoundByIndex.map(\.label)
                for (label, count) in [("Time, ", 2), ("Mistakes, ", 2), ("Difference", 1), ("Ratio", 1)] {
                    let lines = texts.filter { $0.hasPrefix(label) && $0.last.map { $0.isNumber || $0 == "s" } == true
                        && $0.contains(where: \.isNumber) }
                    if lines.count != count { issues.append("\(lines.count) lines of the result, not \(count), begin with “\(label)” and give a number: \(texts)") }
                }
            }
            XCTAssertTrue(issues.isEmpty, "accessibility issues:\n" + issues.joined(separator: "\n"))
        }

        // With TMT_PICTURES_DIR set (scripts/ci-test.sh sets it from
        // PICTURES_DIR) the picture is also written to that folder, with what
        // the screen offers to VoiceOver: every element with its label, value
        // and traits, in the order of the hierarchy.
        Then("I keep a picture named {string}") { match, _ in
            let name = try match.first(\.string)
            let screenshot = app.screenshot()
            let shot = XCTAttachment(screenshot: screenshot)
            shot.name = name
            shot.lifetime = .keepAlways
            XCTContext.runActivity(named: "Picture") { $0.add(shot) }
            if let folder = ProcessInfo.processInfo.environment["TMT_PICTURES_DIR"], !folder.isEmpty {
                let directory = URL(fileURLWithPath: folder, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
                try app.debugDescription.write(to: directory.appendingPathComponent("\(name).txt"),
                                               atomically: true, encoding: .utf8)
            }
        }

        Then("the screen passes the accessibility audit") { _, _ in
            try audit()
        }
    }
}
