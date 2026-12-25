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

                // The end of the page is the same in every app of the project.
                Divider().padding(.vertical, 8)
                Text(markdown: strings.openSource)
                Text(markdown: strings.reportProblem)
                Text(markdown: strings.contact)
                    .accessibilityIdentifier("contact")
                ProjectLine(text: strings.partOfProject)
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsLicence = true
                } label: {
                    Label(strings.licence, systemImage: "doc.plaintext")
                }
                .accessibilityIdentifier("licence")
            }
        }
        .alert(strings.licenceAlertTitle, isPresented: $showsLicence) {
            Button(strings.ok) {}
        } message: {
            Text(strings.licenceAlertMessage)
        }
    }
}

/// The line that says whose app this is, with the project's picture. Only the
/// name looks like a link, but the whole line is one, tall enough to touch: a
/// link inside a small text is only as tall as its letters.
private struct ProjectLine: View {
    let text: String

    var body: some View {
        let line = AttributedString(appText: text)
        if let address = line.runs.lazy.compactMap(\.link).first {
            Link(destination: address) {
                HStack(spacing: 8) {
                    ProjectMark()
                    Text(Self.withoutLinks(line))
                }
                .font(.footnote)
                .foregroundStyle(.readableSecondary)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityIdentifier("partOfProject")
        }
    }

    /// The same words, with the name in the accent's colour and no link of its own.
    private static func withoutLinks(_ line: AttributedString) -> AttributedString {
        var plain = line
        for run in line.runs where run.link != nil {
            plain[run.range].link = nil
            plain[run.range].foregroundColor = .accentColor
        }
        return plain
    }
}

/// The project's picture: maroon above, the white band, navy below, with the
/// measures of the picture itself (the band from 38.25% to 49% of the height).
/// It grows with the text beside it.
private struct ProjectMark: View {
    @ScaledMetric(relativeTo: .footnote) private var side: CGFloat = 18
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: 0) {
            Color(uiColor: Design.projectMark.top).frame(height: side * 0.3825)
            Color(uiColor: Design.projectMark.band).frame(height: side * (0.49 - 0.3825))
            Color(uiColor: Design.projectMark.ground)
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.22, style: .continuous))
        // A hairline, so that the navy holds on a dark page.
        .overlay {
            RoundedRectangle(cornerRadius: side * 0.22, style: .continuous)
                .strokeBorder(.interface(.border), lineWidth: 1 / displayScale)
        }
        .accessibilityHidden(true)
    }
}

extension AttributedString {
    /// A text of the app with its links, keeping line breaks.
    init(appText markdown: String) {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        self = (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }
}

private extension Text {
    init(markdown: String) { self.init(AttributedString(appText: markdown)) }
}
