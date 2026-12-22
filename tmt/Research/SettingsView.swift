//
//  SettingsView.swift
//  tmt
//
//  The researcher's screen: how participants answer, research mode and its
//  options, and the way to the saved sessions.
//

import SwiftUI
import TMTCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ResearchModel.self) private var research
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var research = research
        let strings = model.strings
        NavigationStack {
            Form {
                Section {
                    ForEach([TrailInput.draw, .tap], id: \.self) { input in
                        Button {
                            research.input = input
                        } label: {
                            HStack {
                                Text(input == .tap ? strings.inputTap : strings.inputDraw)
                                    .foregroundStyle(Color.primary)
                                Spacer()
                                if research.input == input {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .accessibilityAddTraits(research.input == input ? .isSelected : [])
                        .accessibilityIdentifier(input == .tap ? "inputTap" : "inputDraw")
                    }
                } header: {
                    Text(strings.answering)
                } footer: {
                    Text(strings.answeringFooter).foregroundStyle(.readableSecondary)
                }

                Section {
                    Toggle(strings.marksReached, isOn: $research.marksReached)
                        .accessibilityIdentifier("marksReachedToggle")
                    Toggle(strings.soundOnReached, isOn: $research.soundOnReached)
                    Toggle(strings.soundOnMistake, isOn: $research.soundOnMistake)
                    Toggle(strings.vibrationOnMistake, isOn: $research.vibrationOnMistake)
                } header: {
                    Text(strings.feedback)
                } footer: {
                    Text(strings.feedbackFooter).foregroundStyle(.readableSecondary)
                }

                Section {
                    Toggle(strings.researchMode, isOn: $research.isEnabled)
                        .accessibilityIdentifier("researchModeToggle")
                } footer: {
                    Text(strings.researchModeFooter).foregroundStyle(.readableSecondary)
                }

                if research.isEnabled {
                    Section {
                        Toggle(strings.showResult, isOn: $research.showsResultToParticipant)
                            .accessibilityIdentifier("showResultToggle")
                    } footer: {
                        Text(strings.showResultFooter).foregroundStyle(.readableSecondary)
                    }

                    Section {
                        Toggle(strings.sameSheets, isOn: $research.sameSheets)
                            .accessibilityIdentifier("sameSheetsToggle")
                        if research.sameSheets {
                            LabeledContent(strings.sheetNumber) {
                                TextField(strings.sheetNumber, value: $research.seed,
                                          format: .number.grouping(.never))
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("seedField")
                            }
                        }
                    } footer: {
                        Text(strings.sameSheetsFooter).foregroundStyle(.readableSecondary)
                    }
                }

                // Sessions stay reachable after research mode is switched off,
                // so that saved data can always be exported or deleted.
                if research.isEnabled || !research.sessions.isEmpty {
                    Section {
                        NavigationLink {
                            SavedSessionsView()
                        } label: {
                            LabeledContent(strings.savedSessions, value: "\(research.sessions.count)")
                        }
                        .accessibilityIdentifier("savedSessions")
                    }
                }
            }
            .navigationTitle(strings.settings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(strings.done) { dismiss() }
                        .accessibilityIdentifier("settingsDone")
                }
            }
        }
    }
}
