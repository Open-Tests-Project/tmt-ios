//
//  UITestSupport.swift
//  tmt
//
//  Lets the UI tests start every scenario from a clean app. Debug builds only.
//

import Foundation
import TMTCore

enum UITestSupport {
    /// With the launch argument `-UITestReset YES`, forgets the settings and
    /// deletes the saved sessions before the app reads them.
    @MainActor
    static func resetIfAsked() {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "UITestReset") else { return }
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        try? FileManager.default.removeItem(at: ResearchModel.sessionsDirectory)
        #endif
    }

    /// The definition a session should run. With the launch argument
    /// `-UITestShortSession YES` every sheet has 4 circles (and the practice
    /// sheets 3), so a UI test can play a whole session quickly. Such sheets
    /// have short trails, so the test's band for the trail's length is dropped.
    /// With `-UITestTimeLimit 2` the timed sheet of the first part ends after
    /// two seconds, and the other sheets have no limit.
    static func definitionForSession(_ definition: TrailDefinition) -> TrailDefinition {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "UITestShortSession") else { return definition }
        var short = definition
        let limit = UserDefaults.standard.double(forKey: "UITestTimeLimit")
        for index in short.parts.indices {
            short.parts[index].targets = 4
            short.parts[index].trailLength = nil
            if short.parts[index].practiceTargets > 0 { short.parts[index].practiceTargets = 3 }
            if limit >= 1 { short.parts[index].timeLimitSeconds = index == 0 ? limit : nil }
        }
        return short
        #else
        return definition
        #endif
    }

    /// Whether a session's sheets suit the UI tests. In a short session one
    /// scenario draws straight from circle 1 to circle 3 of the first sheet
    /// to make a mistake. On a sheet where circle 2 lies on that line the
    /// line reaches 2 and then 3, and there is no mistake; it happens now
    /// and then. Such a session is drawn again (see `StartView`). Always
    /// true outside short UI-test sessions.
    static func suitsTheTests(_ plan: TrailPlan) -> Bool {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "UITestShortSession"),
              let sheet = plan.sheets.first, sheet.targets.count >= 3 else { return true }
        let a = sheet.targets[0].point, p = sheet.targets[1].point, b = sheet.targets[2].point
        let abx = b.x - a.x, aby = b.y - a.y
        let t = min(1, max(0, ((p.x - a.x) * abx + (p.y - a.y) * aby) / (abx * abx + aby * aby)))
        let dx = p.x - (a.x + t * abx), dy = p.y - (a.y + t * aby)
        // Circle 2 is met at 0.6 of a diameter from its centre; leave room.
        return (dx * dx + dy * dy).squareRoot() > sheet.circleDiameter * 1.5
        #else
        return true
        #endif
    }
}
