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
                InstructionsPage(page: session.page(for: index), input: session.settings.input, strings: strings,
                                 stop: { confirmsStop = true }, start: session.begin)
            case let .countdown(index):
                underBar(index, strings: strings) {
                    // Starts again when the question about stopping is answered with "no".
                    CountdownView(seconds: session.settings.countdownSeconds, label: strings.getReady,
                                  isPaused: confirmsStop, done: session.showSheet)
                }
            case let .sheet(index):
                underBar(index, strings: strings) {
                    SheetView(sheet: session.plan.sheets[index], session: session, strings: strings)
                        .id(index)
                        .ignoresSafeArea(edges: .bottom)
                }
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

    /// The bar above a sheet, and under it the sheet or the countdown to it.
    private func underBar(_ index: Int, strings: AppStrings, @ViewBuilder content: () -> some View) -> some View {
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
                if session.timeIsUp {
                    BarHint(text: strings.timeIsUp, identifier: "timeIsUpHint")
                } else if let label = session.returnLabel {
                    BarHint(text: AppStrings.fill(strings.goBack, ["label": label]), identifier: "goBackHint")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            content()
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

/// A few words at the end of the bar above the sheet.
private struct BarHint: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.tint.opacity(0.15), in: Capsule())
            .accessibilityIdentifier(identifier)
    }
}

/// The seconds before a sheet appears: time to look at where it will be. The
/// sheet's clock starts when the sheet shows, after the count.
private struct CountdownView: View {
    let seconds: Int
    let label: String
    let isPaused: Bool
    let done: () -> Void
    @State private var remaining = 0

    var body: some View {
        VStack(spacing: 8) {
            Text(label)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.readableSecondary)
            Text("\(remaining > 0 ? remaining : seconds)")
                .font(.system(size: 120, weight: .bold, design: .rounded).monospacedDigit())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("countdown")
        .task(id: isPaused) {
            remaining = seconds
            guard !isPaused else { return }
            for second in stride(from: seconds, to: 0, by: -1) {
                remaining = second
                AccessibilityNotification.Announcement("\(second)").post()
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            done()
        }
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
    let input: TrailInput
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
                    // The texts have one identifier between them; the example
                    // has its own, so it stands outside their group.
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
                    .accessibilityIdentifier("instructions")
                    if let example = page.example, example.count >= 2 {
                        DemoView(labels: example, input: input,
                                 description: AppStrings.fill(input == .tap ? strings.exampleTap : strings.exampleDraw,
                                                              ["sequence": example.joined(separator: ", ")]))
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(24)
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
