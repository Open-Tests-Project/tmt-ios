//
//  TMTApp.swift
//  tmt
//

import SwiftUI

@main
struct TMTApp: App {
    @State private var model: AppModel
    @State private var research: ResearchModel

    init() {
        UITestSupport.resetIfAsked()
        _model = State(initialValue: AppModel())
        _research = State(initialValue: ResearchModel())
    }

    var body: some Scene {
        WindowGroup {
            StartView()
                .environment(model)
                .environment(research)
        }
    }
}
