//
//  SessionView.swift
//  tmt
//
//  A session on screen: the instructions before each sheet, the sheet, and
//  the end.
//

import OpenTestsKit
import SwiftUI
import TMTCore

struct SessionView: View {
    @Environment(ResearchModel.self) private var research
    let session: SessionModel
    let onClose: () -> Void
    @State private var confirmsStop = false
    @State private var record: TrailSessionRecord?

    var body: some View {
        let strings = AppStrings.for(session.language)
        Group {
            switch session.step {
            case let .instructions(index):
                InstructionsPage(page: session.page(for: index), strings: strings,
                                 stop: { confirmsStop = true }, start: session.showSheet)
            case let .sheet(index):
                sheet(index, strings: strings)
            case .finished:
                ResultView(session: session, record: record, strings: strings, onClose: onClose)
            }
        }
        .onChange(of: session.step) { _, step in
            guard step == .finished else { return }
            if session.hasData {
                let record = session.record(environment: .current, density: .current)
                self.record = record
                research.save(record)
            } else {
                // Stopped before the first sheet: there is nothing to show or to save.
                onClose()
            }
        }
        .confirmationDialog(strings.stopTestQuestion, isPresented: $confirmsStop, titleVisibility: .visible) {
            Button(strings.stopTest, role: .destructive, action: session.stop)
                .accessibilityIdentifier("confirmStop")
            Button(strings.cancel, role: .cancel) {}
        } message: {
            Text(strings.stopTestWarning)
        }
    }

    private func sheet(_ index: Int, strings: AppStrings) -> some View {
        let sheet = session.plan.sheets[index]
        let page = session.page(for: index)
        return VStack(spacing: 0) {
            // The bar keeps one height whatever the text size and whether or not
            // the hint shows, so that the sheet under it always has the same
            // size on a given device and never moves under the finger.
            HStack(spacing: 12) {
                StopButton(label: strings.stopTest) { confirmsStop = true }
                Text(page.isPractice ? "\(page.title) · \(strings.practice)" : page.title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier("sheetTitle")
                Spacer(minLength: 0)
                if let label = session.returnLabel {
                    Text(AppStrings.fill(strings.goBack, ["label": label]))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.tint.opacity(0.15), in: Capsule())
                        .accessibilityIdentifier("goBackHint")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            SheetView(sheet: sheet, session: session, strings: strings)
                .id(index)
                .ignoresSafeArea(edges: .bottom)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

private struct StopButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .tint(.primary)
        .accessibilityLabel(label)
        .accessibilityIdentifier("stopButton")
    }
}

private struct InstructionsPage: View {
    let page: SessionModel.Page
    let strings: AppStrings
    let stop: () -> Void
    let start: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                StopButton(label: strings.stopTest, action: stop)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        if page.isPractice {
                            Text(strings.practice)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.readableSecondary)
                                .textCase(.uppercase)
                        }
                        Text(page.title)
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text(page.text)
                        .font(.title3)
                    if let how = page.how {
                        Text(how)
                            .font(.title3)
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(24)
                .accessibilityIdentifier("instructions")
            }
            Button(action: start) {
                Text(page.isPractice ? strings.startPractice : strings.startSheet)
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: 420)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("startSheet")
            .padding(24)
        }
    }
}
