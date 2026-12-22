//
//  AppModel.swift
//  tmt
//

import Foundation
import Observation
import TMTCore

/// The test the app gives and the language it speaks.
@MainActor
@Observable
final class AppModel {
    private(set) var definition: TrailDefinition
    /// A language code of the definition, such as "en" or "it".
    private(set) var language: String

    var texts: TrailDefinition.Texts { definition.texts[language]! }
    var strings: AppStrings { AppStrings.for(language) }
    var title: String { definition.displayName(in: language) }

    init(definition: TrailDefinition = AppModel.bundledTest(),
         preferredLanguages: [String] = Locale.preferredLanguages) {
        self.definition = definition
        self.language = definition.language(for: preferredLanguages)
    }

    nonisolated static func bundledTest() -> TrailDefinition {
        do {
            return try TrailDefinition.bundled(TrailDefinition.bundledIDs[0])
        } catch {
            // The definition ships inside the app and is checked by TMTCore's tests.
            fatalError("The bundled test definition is unusable: \(error)")
        }
    }
}
