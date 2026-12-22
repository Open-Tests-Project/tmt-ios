//
//  StartView.swift
//  tmt
//

import SwiftUI
import TMTCore

/// The first screen: what the test is, who is taking it, and the way into it.
struct StartView: View {
    @Environment(AppModel.self) private var model
    @Environment(ResearchModel.self) private var research
    @State private var participantCode = ""
    @State private var showsInfo = false
    @State private var showsSettings = false
    @State private var session: SessionModel?
    @State private var sheetsFailed = false
    @FocusState private var codeFieldFocused: Bool

    var body: some View {
        let strings = model.strings
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.title)
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                        if let about = model.texts.about {
                            Text(about)
                                .foregroundStyle(.readableSecondary)
                        }
                        if research.isEnabled {
                            ResearchBadge(text: strings.researchMode)
                                .padding(.top, 6)
                        }
                    }

                    if research.isEnabled {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(strings.participantCode)
                                .font(.headline)
                            TextField(strings.participantCodePrompt, text: $participantCode)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(uiColor: .separator)))
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.characters)
                                .submitLabel(.done)
                                .focused($codeFieldFocused)
                                .onSubmit { codeFieldFocused = false }
                                .accessibilityLabel(strings.participantCode)
                                .accessibilityIdentifier("participantCode")
                        }
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbarBackground(.visible, for: .navigationBar)
            .hardTopScrollEdge()
            .safeAreaInset(edge: .bottom) {
                Button(action: start) {
                    Text(strings.start)
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: 420)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("startButton")
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showsSettings = true
                    } label: {
                        Label(strings.settings, systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsInfo = true
                    } label: {
                        Label(strings.showInfo, systemImage: "info.circle")
                    }
                    .accessibilityIdentifier("info")
                }
            }
            .navigationDestination(isPresented: $showsInfo) {
                InfoView()
            }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
        .fullScreenCover(item: $session) { session in
            SessionView(session: session, onClose: { self.session = nil })
        }
        .alert(strings.sheetsCannotBeMade, isPresented: $sheetsFailed) {
            Button(strings.ok) {}
        } message: {
            Text(strings.sheetsCannotBeMadeHint)
        }
    }

    private func start() {
        codeFieldFocused = false
        let definition = UITestSupport.definitionForSession(model.definition)
        // A sheet number may, rarely, give no usable sheet. A session that
        // draws its own number draws another; the study's number is the
        // researcher's to change.
        for _ in 0..<5 {
            let settings = research.settingsForNextSession()
            if let session = try? SessionModel(definition: definition, language: model.language,
                                               participant: research.isEnabled ? participantCode : "",
                                               settings: settings) {
                self.session = session
                return
            }
            if settings.seedFixed { break }
        }
        sheetsFailed = true
    }
}

extension SessionModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}

/// Tells whoever holds the device that sessions are being saved.
struct ResearchBadge: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "tray.and.arrow.down")
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.tint.opacity(0.15), in: Capsule())
            .foregroundStyle(.tint)
            .accessibilityIdentifier("researchBadge")
    }
}

extension View {
    /// Content that scrolls under the toolbar fades out behind a hard edge
    /// instead of showing through the glass buttons (iOS 26 and later; earlier
    /// versions draw the bar background).
    @ViewBuilder
    func hardTopScrollEdge() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            self
        }
    }
}

extension ShapeStyle where Self == Color {
    /// Like `.secondary`, but dark enough for a 4.5:1 contrast on the
    /// background in light and dark mode.
    static var readableSecondary: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(white: 0.74, alpha: 1) : UIColor(white: 0.36, alpha: 1)
        })
    }
}

#Preview("English") {
    StartView()
        .environment(AppModel(preferredLanguages: ["en"]))
        .environment(ResearchModel())
}
