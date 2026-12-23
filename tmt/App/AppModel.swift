//
//  AppModel.swift
//  tmt
//

import Foundation
import Observation
import TMTCore
import UIKit

/// The tests the app can give, the one it gives, and the language it speaks.
@MainActor
@Observable
final class AppModel {
    /// The test with 25 circles on each sheet.
    static let fullTestID = "trail-making"
    /// The short form, with 13 larger circles: what fits a phone's screen.
    static let shortTestID = "trail-making-short"
    private static let testKey = "test"

    let tests: [TrailDefinition]
    /// The id of the test a session runs. The choice is remembered.
    var testID: String {
        didSet { defaults.set(testID, forKey: Self.testKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let preferredLanguages: [String]

    var definition: TrailDefinition { tests.first { $0.id == testID } ?? tests[0] }
    /// A language code of the definition, such as "en" or "it".
    var language: String { definition.language(for: preferredLanguages) }
    var texts: TrailDefinition.Texts { definition.texts[language]! }
    var strings: AppStrings { AppStrings.for(language) }
    var title: String { definition.displayName(in: language) }

    /// - Parameter isPhone: a phone starts with the short form, whose circles
    ///   are large enough for its screen; anything larger with the full test.
    init(tests: [TrailDefinition] = AppModel.bundledTests(),
         defaults: UserDefaults = .standard,
         isPhone: Bool = UIDevice.current.userInterfaceIdiom == .phone,
         preferredLanguages: [String] = Locale.preferredLanguages) {
        self.tests = tests
        self.defaults = defaults
        self.preferredLanguages = preferredLanguages
        let chosen = defaults.string(forKey: Self.testKey)
        let usual = isPhone ? Self.shortTestID : Self.fullTestID
        self.testID = [chosen, usual].compactMap { $0 }.first { id in tests.contains { $0.id == id } } ?? tests[0].id
    }

    nonisolated static func bundledTests() -> [TrailDefinition] {
        do {
            return try TrailDefinition.bundledIDs.map(TrailDefinition.bundled)
        } catch {
            // The definitions ship inside the app and are checked by TMTCore's tests.
            fatalError("A bundled test definition is unusable: \(error)")
        }
    }
}
