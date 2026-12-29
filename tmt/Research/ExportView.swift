//
//  ExportView.swift
//  tmt
//
//  What a researcher takes off the device: all the saved sessions, or those
//  of some tests, some time points and some days, as one zip handed to the system's share
//  sheet. The app sends nothing by itself.
//

import OpenTestsKit
import SwiftUI
import TMTCore

struct ExportView: View {
    @Environment(AppModel.self) private var model
    @Environment(ResearchModel.self) private var research
    @Environment(\.dismiss) private var dismiss

    /// The tests left out. None, until the researcher takes one away.
    @State private var leftOut: Set<String> = []
    /// The time points left out, the empty text for the sessions without one.
    @State private var timePointsLeftOut: Set<String> = []
    @State private var someDays = false
    @State private var firstDay = Date()
    @State private var lastDay = Date()
    @State private var exported: ExportedZip?
    @State private var failed = false

    private struct ExportedZip: Identifiable {
        let id = UUID()
        let url: URL
    }

    private struct SavedTest: Identifiable {
        let id: String
        let name: String
        let sessions: Int
    }

    /// The tests that have saved sessions, by name.
    private var tests: [SavedTest] {
        Dictionary(grouping: research.sessions, by: \.test.id)
            .map { SavedTest(id: $0.key, name: $0.value[0].test.name, sessions: $0.value.count) }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    private struct SavedTimePoint: Identifiable {
        /// The time point as it is saved; the empty text for the sessions without one.
        let id: String
        let sessions: Int
    }

    /// The time points that have saved sessions, the sessions without one first.
    private var timePoints: [SavedTimePoint] {
        Dictionary(grouping: research.sessions, by: { $0.timePoint ?? "" })
            .map { SavedTimePoint(id: $0.key, sessions: $0.value.count) }
            .sorted { $0.id < $1.id }
    }

    /// The days that have saved sessions, the first and the last.
    private var days: ClosedRange<Date> {
        let started = research.sessions.map(\.startedAt)
        let first = started.min() ?? Date()
        return first...(started.max() ?? first)
    }

    /// The selection as the choices give it. A choice that leaves nothing
    /// out gives no part, so that the export says it holds everything.
    private var selection: ExportSelection {
        var selection = ExportSelection()
        if !leftOut.isEmpty {
            selection.tests = tests.map(\.id).filter { !leftOut.contains($0) }
        }
        if !timePointsLeftOut.isEmpty {
            selection.timePoints = timePoints.map(\.id).filter { !timePointsLeftOut.contains($0) }
        }
        if someDays {
            let instants = ExportSelection.instants(firstDay: min(firstDay, lastDay), lastDay: max(firstDay, lastDay),
                                                    calendar: .current)
            (selection.from, selection.before) = (instants.from, instants.before)
        }
        return selection
    }

    var body: some View {
        let strings = model.strings
        let held = research.sessions(heldBy: selection).count
        NavigationStack {
            Form {
                if tests.count > 1 {
                    Section(strings.exportTests) {
                        ForEach(tests) { test in
                            Toggle(isOn: Binding(
                                get: { !leftOut.contains(test.id) },
                                set: { isIn in
                                    if isIn { leftOut.remove(test.id) } else { leftOut.insert(test.id) }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(test.name)
                                    Text("\(test.id) · \(test.sessions)")
                                        .font(.caption)
                                        .foregroundStyle(.interface(.textSecondary))
                                }
                            }
                            .accessibilityIdentifier("exportTest-\(test.id)")
                        }
                    }
                }
                if timePoints.count > 1 {
                    Section(strings.timePoints) {
                        ForEach(timePoints) { point in
                            Toggle(isOn: Binding(
                                get: { !timePointsLeftOut.contains(point.id) },
                                set: { isIn in
                                    if isIn { timePointsLeftOut.remove(point.id) } else { timePointsLeftOut.insert(point.id) }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(point.id.isEmpty ? strings.timePointNone : point.id)
                                    Text("\(point.sessions)")
                                        .font(.caption)
                                        .foregroundStyle(.interface(.textSecondary))
                                }
                            }
                            .accessibilityIdentifier("exportTimePoint-\(point.id)")
                        }
                    }
                }
                Section(strings.exportDays) {
                    Toggle(strings.exportSomeDays, isOn: $someDays)
                        .accessibilityIdentifier("exportSomeDays")
                    if someDays {
                        DatePicker(strings.exportFirstDay, selection: $firstDay, in: days, displayedComponents: .date)
                            .accessibilityIdentifier("exportFirstDay")
                        DatePicker(strings.exportLastDay, selection: $lastDay, in: days, displayedComponents: .date)
                            .accessibilityIdentifier("exportLastDay")
                    }
                }
                Section {
                    LabeledContent(strings.exportSessions, value: AppStrings.fill(
                        strings.exportCount, ["held": "\(held)", "saved": "\(research.sessions.count)"]))
                        .accessibilityIdentifier("exportCount")
                } footer: {
                    Text(held == 0 ? strings.exportNone : strings.exportAbout)
                }
            }
            .navigationTitle(strings.export)
            .navigationBarTitleDisplayMode(.inline)
            .barStaysWhenScrolling()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(strings.cancel) { dismiss() }
                        .accessibilityIdentifier("cancelExport")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(strings.export, action: export)
                        .disabled(held == 0)
                        .accessibilityIdentifier("confirmExport")
                }
            }
            // When the share sheet goes, the export is done with.
            .sheet(item: $exported, onDismiss: { dismiss() }) { zip in
                ActivityView(items: [zip.url])
            }
            .alert(strings.exportFailed, isPresented: $failed) {
                Button(strings.ok) {}
            }
        }
        .onAppear {
            firstDay = days.lowerBound
            lastDay = days.upperBound
        }
    }

    private func export() {
        do {
            exported = ExportedZip(url: try research.exportZip(selection, environment: .current))
        } catch {
            failed = true
        }
    }
}
