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
    @State private var handUsed: TrailSessionRecord.Hand?
    @State private var writingHand: TrailSessionRecord.WritingHand?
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
                            if let timePoint = research.currentTimePoint {
                                Text("\(strings.timePoint): \(timePoint)")
                                    .font(.footnote)
                                    .foregroundStyle(.readableSecondary)
                                    .accessibilityIdentifier("timePointNote")
                            }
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

                    if research.asksForHand {
                        VStack(alignment: .leading, spacing: 4) {
                            HandRow(label: strings.handUsed, identifier: "handUsed") {
                                Picker(strings.handUsed, selection: $handUsed) {
                                    Text(strings.notRecorded).tag(TrailSessionRecord.Hand?.none)
                                    Text(strings.left).tag(TrailSessionRecord.Hand?.some(.left))
                                    Text(strings.right).tag(TrailSessionRecord.Hand?.some(.right))
                                }
                            }
                            HandRow(label: strings.writingHand, identifier: "writingHand") {
                                Picker(strings.writingHand, selection: $writingHand) {
                                    Text(strings.notRecorded).tag(TrailSessionRecord.WritingHand?.none)
                                    Text(strings.left).tag(TrailSessionRecord.WritingHand?.some(.left))
                                    Text(strings.right).tag(TrailSessionRecord.WritingHand?.some(.right))
                                    Text(strings.both).tag(TrailSessionRecord.WritingHand?.some(.both))
                                }
                            }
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
                        .foregroundStyle(.onButton)
                        .frame(maxWidth: 420)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.button)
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
            SessionView(session: session, onClose: {
                self.session = nil
                // The next participant's hands are not the last one's.
                handUsed = nil
                writingHand = nil
            })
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
                                               handUsed: research.asksForHand ? handUsed : nil,
                                               writingHand: research.asksForHand ? writingHand : nil,
                                               timePoint: research.currentTimePoint,
                                               settings: settings),
               settings.seedFixed || UITestSupport.suitsTheTests(session.plan) {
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

/// A question about a hand, for the researcher: its words and a menu of answers.
private struct HandRow<Menu: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let label: String
    let identifier: String
    @ViewBuilder let menu: Menu

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout())
        layout {
            Text(label)
                .font(.headline)
                .accessibilityHidden(true)   // the menu carries the same words
            if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
            menu
                .pickerStyle(.menu)
                .accessibilityIdentifier(identifier)
        }
    }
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
    /// The navigation bar keeps its title and buttons while the content
    /// scrolls. Where a device shrinks the bar on scrolling (the folding
    /// iPhone does, from iOS 27), a button in it, such as the settings' Done,
    /// would be out of sight until the content is scrolled back to the top.
    @ViewBuilder
    func barStaysWhenScrolling() -> some View {
        // Xcode 26 (Swift 6.3) does not know this modifier at all. GitHub tests
        // iOS 18 and 26 with it; the version for the store is made with Xcode 27.
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            self
        }
        #else
        self
        #endif
    }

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
    /// The fill of a large button: the same dark green in light and dark mode.
    static var button: Color { Color(uiColor: Design.button) }

    /// The words on a large button: white, in light and dark mode.
    static var onButton: Color { Color(uiColor: Design.onButton) }

    /// Like `.secondary`, but dark enough for a 4.5:1 contrast on the
    /// background in light and dark mode.
    static var readableSecondary: Color { .interface(.textSecondary) }
}

#Preview("English") {
    StartView()
        .environment(AppModel(preferredLanguages: ["en"]))
        .environment(ResearchModel())
}
