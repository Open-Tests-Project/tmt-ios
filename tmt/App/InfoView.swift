//
//  InfoView.swift
//  tmt
//

import SwiftUI

/// What the test is, what is different in this app, and the licence.
struct InfoView: View {
    @Environment(AppModel.self) private var model
    @State private var showsLicence = false

    /// The version and the build, as a saved session shows them: "1.0 (3)".
    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "") (\(info["CFBundleVersion"] as? String ?? ""))"
    }

    var body: some View {
        let strings = model.strings
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(strings.about, id: \.self) { Text($0) }
                Text(strings.howItWorksTitle)
                    .font(.title2.bold())
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                ForEach(strings.howItWorks, id: \.self) { Text($0) }
                Text(strings.caveat)
                    .foregroundStyle(.readableSecondary)
                Text(strings.openSource)
                    .font(.title2.bold())
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                Link(strings.sourceCode, destination: AppStrings.sourceURL)
                    .frame(minHeight: 44)
                Button(strings.licence) { showsLicence = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("licence")
                // Someone who reports a problem can say which app it was,
                // without opening a saved session to find out.
                Text("\(strings.appVersion) \(Self.version)")
                    .font(.footnote)
                    .foregroundStyle(.readableSecondary)
                    .accessibilityIdentifier("appVersion")
            }
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(24)
        }
        .accessibilityIdentifier("infoPage")
        .navigationTitle(strings.showInfo)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for: .navigationBar)
        .hardTopScrollEdge()
        .alert(strings.licenceAlertTitle, isPresented: $showsLicence) {
            Button(strings.ok) {}
        } message: {
            Text(strings.licenceAlertMessage)
        }
    }
}
