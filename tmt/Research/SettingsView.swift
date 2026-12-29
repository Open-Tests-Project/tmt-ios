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
                    ForEach(model.tests, id: \.id) { test in
                        Button {
                            model.testID = test.id
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(test.displayName(in: model.language))
                                        .foregroundStyle(Color.primary)
                                    Text(AppStrings.fill(strings.circlesOnEachSheet,
                                                         ["count": "\(test.parts.map(\.targets).max() ?? 0)"]))
                                        .font(.footnote)
                                        .foregroundStyle(.readableSecondary)
                                }
                                Spacer()
                                if model.testID == test.id {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .accessibilityAddTraits(model.testID == test.id ? .isSelected : [])
                        .accessibilityIdentifier("test-\(test.id)")
                    }
                } header: {
                    Text(strings.test)
                } footer: {
                    Text(strings.testFooter).foregroundStyle(.readableSecondary)
                }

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
                    Toggle(strings.countdown, isOn: $research.countdown)
                        .accessibilityIdentifier("countdownToggle")
                } footer: {
                    Text(strings.countdownFooter).foregroundStyle(.readableSecondary)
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

                    Section {
                        Toggle(strings.recordHand, isOn: $research.recordsHand)
                            .accessibilityIdentifier("recordHandToggle")
                    } footer: {
                        Text(strings.recordHandFooter).foregroundStyle(.readableSecondary)
                    }

                    Section {
                        LabeledContent(strings.timePoint) {
                            TextField(strings.timePointNone, text: $research.timePoint)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .accessibilityLabel(strings.timePoint)
                                .accessibilityIdentifier("timePointField")
                        }
                    } footer: {
                        Text(strings.timePointFooter).foregroundStyle(.readableSecondary)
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
            .barStaysWhenScrolling()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(strings.done) { dismiss() }
                        .accessibilityIdentifier("settingsDone")
                }
            }
        }
    }
}
