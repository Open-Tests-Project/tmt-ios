//
//  SavedSessionsView.swift
//  tmt
//
//  The sessions saved in research mode: look at one, export them all, delete.
//

import SwiftUI
import TMTCore

struct SavedSessionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ResearchModel.self) private var research
    @State private var export: ExportedFiles?
    @State private var exportFailed = false
    @State private var confirmsDeleteAll = false

    private struct ExportedFiles: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    var body: some View {
        let strings = model.strings
        Group {
            if research.sessions.isEmpty {
                ContentUnavailableView(strings.noSessions, systemImage: "tray",
                                       description: Text(strings.noSessionsHint))
            } else {
                List {
                    ForEach(research.sessions) { record in
                        NavigationLink {
                            SessionDetailView(record: record)
                        } label: {
                            SessionRow(record: record, strings: strings)
                        }
                        .accessibilityIdentifier("savedSession")
                    }
                    .onDelete { offsets in
                        research.delete(offsets.map { research.sessions[$0] })
                    }
                }
                .accessibilityIdentifier("savedSessionsList")
            }
        }
        .navigationTitle(strings.savedSessions)
        .navigationBarTitleDisplayMode(.inline)
        .barStaysWhenScrolling()
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(strings.export, systemImage: "square.and.arrow.up", action: exportAll)
                    .disabled(research.sessions.isEmpty)
                    .accessibilityIdentifier("exportSessions")
                Button(strings.deleteAll, systemImage: "trash", role: .destructive) {
                    confirmsDeleteAll = true
                }
                .disabled(research.sessions.isEmpty)
                .accessibilityIdentifier("deleteAllSessions")
            }
        }
        .sheet(item: $export) { files in
            ActivityView(items: files.urls)
        }
        .alert(strings.exportFailed, isPresented: $exportFailed) {
            Button(strings.ok) {}
        }
        .confirmationDialog(strings.deleteAllQuestion, isPresented: $confirmsDeleteAll, titleVisibility: .visible) {
            Button(strings.deleteAll, role: .destructive) { research.deleteAll() }
                .accessibilityIdentifier("confirmDeleteAllSessions")
            Button(strings.cancel, role: .cancel) {}
        } message: {
            Text(strings.deleteAllWarning)
        }
    }

    private func exportAll() {
        do {
            export = ExportedFiles(urls: try research.exportFiles())
        } catch {
            exportFailed = true
        }
    }
}

extension TrailSessionRecord {
    /// "A 25.3 s · B 50.5 s", with "–" for a part that was not completed.
    func timesLine(_ strings: AppStrings) -> String {
        summary.parts.map { part in
            "\(part.id) " + (part.totalMs.map { strings.seconds($0, language: test.language) } ?? "–")
        }.joined(separator: " · ")
    }
}

private struct SessionRow: View {
    let record: TrailSessionRecord
    let strings: AppStrings

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(record.participant.isEmpty ? strings.unknownParticipant : record.participant)
                .font(.headline)
            Text(record.timesLine(strings))
                .font(.subheadline.monospacedDigit())
            Text(record.startedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.readableSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SessionDetailView: View {
    @Environment(AppModel.self) private var model
    let record: TrailSessionRecord

    var body: some View {
        let strings = model.strings
        let environment = record.environment
        List {
            Section {
                LabeledContent(strings.participant,
                               value: record.participant.isEmpty ? strings.unknownParticipant : record.participant)
                LabeledContent(strings.test, value: "\(record.test.name) \(record.test.version)")
                LabeledContent(strings.language, value: record.test.language)
                LabeledContent(strings.started,
                               value: record.startedAt.formatted(date: .abbreviated, time: .standard))
                LabeledContent(strings.duration,
                               value: Duration.seconds(record.durationSeconds.rounded())
                                   .formatted(.time(pattern: .minuteSecond)))
                LabeledContent(strings.answering,
                               value: record.settings.input == .tap ? strings.inputTap : strings.inputDraw)
                if let hand = record.handUsed {
                    LabeledContent(strings.handUsed, value: hand == .left ? strings.left : strings.right)
                }
                if let hand = record.writingHand {
                    LabeledContent(strings.writingHand,
                                   value: hand == .left ? strings.left : hand == .right ? strings.right : strings.both)
                }
                if !record.tools.isEmpty {
                    LabeledContent(strings.answeredWith,
                                   value: record.tools.map(strings.name(of:)).joined(separator: ", "))
                }
                LabeledContent(strings.sheetNumber, value: "\(record.settings.seed)")
            }
            Section(strings.sheets) {
                ForEach(record.sheets, id: \.sheet.sheetIndex) { entry in
                    LabeledContent(
                        entry.sheet.isPractice ? "\(entry.sheet.partID) · \(strings.practice)" : entry.sheet.partID,
                        value: (entry.result.totalMs.map { strings.seconds($0, language: record.test.language) }
                            ?? (entry.result.timedOut ? strings.timeRanOut : strings.notCompleted))
                            + " · \(strings.mistakes): \(entry.result.mistakes)"
                            + (entry.result.interruptions > 0
                                ? " · \(strings.interruptions): \(entry.result.interruptions)" : ""))
                }
            }
            Section {
                LabeledContent(strings.device, value: environment.deviceModel)
                LabeledContent(environment.system, value: environment.systemVersion)
                LabeledContent(strings.sheetSize,
                               value: "\(Int(record.display.sheetWidthPoints)) × \(Int(record.display.sheetHeightPoints)) pt")
                if let millimetres = record.display.circleDiameterMm {
                    LabeledContent(strings.circleSize, value: millimetres.formatted(
                        .number.precision(.fractionLength(1)).locale(Locale(identifier: record.test.language))) + " mm")
                }
                LabeledContent(strings.appVersion, value: "\(environment.appVersion) (\(environment.appBuild))")
            }
        }
        .navigationTitle(strings.session)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The system share sheet, for saving the exported files or sending them on.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
