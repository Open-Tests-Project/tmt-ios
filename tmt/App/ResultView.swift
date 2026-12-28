//
//  ResultView.swift
//  tmt
//
//  The end of a session: the times, or only a thank-you when the study hides
//  them from the participant.
//

import SwiftUI
import TMTCore

struct ResultView: View {
    let session: SessionModel
    let record: TrailSessionRecord?
    let strings: AppStrings
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if session.settings.resultShown, let record {
                        Text(strings.result)
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                        ForEach(record.summary.parts, id: \.id) { part in
                            PartResult(title: session.texts.parts[part.id]?.title ?? part.id, part: part,
                                       strings: strings, language: session.language)
                        }
                        if let difference = record.summary.differenceMs, let ratio = record.summary.ratio {
                            VStack(alignment: .leading, spacing: 8) {
                                ResultLine(label: strings.difference,
                                           value: strings.seconds(difference, language: session.language))
                                ResultLine(label: strings.ratio,
                                           value: ratio.formatted(.number.precision(.fractionLength(2))
                                               .locale(Locale(identifier: session.language))))
                            }
                        }
                        Text(strings.caveat)
                            .font(.callout)
                            .foregroundStyle(.readableSecondary)
                            .accessibilityIdentifier("caveat")
                    } else if !session.settings.resultShown {
                        Text(session.texts.finished)
                            .font(.title2)
                            .accessibilityIdentifier("thanks")
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(24)
            }
            .accessibilityIdentifier("resultPage")
            Button(action: onClose) {
                Text(strings.done)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.onButton)
                    .frame(maxWidth: 420)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.button)
            .controlSize(.large)
            .accessibilityIdentifier("doneButton")
            .padding(24)
        }
    }
}

private struct PartResult: View {
    let title: String
    let part: TrailSessionRecord.Summary.Part
    let strings: AppStrings
    let language: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            ResultLine(label: strings.time,
                       value: part.totalMs.map { strings.seconds($0, language: language) } ?? strings.notCompleted)
            ResultLine(label: strings.mistakes, value: "\(part.mistakes)", valueID: "mistakes-\(part.id)")
        }
    }
}

/// A label and its value; the value goes underneath at the largest text sizes.
/// The two are one element for VoiceOver. Xcode's accessibility audit warns
/// about that on the iPad's wide layout; the UI tests check the element itself.
private struct ResultLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let label: String
    let value: String
    var valueID = ""

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(label)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
            Text(value)
                .font(.body.monospacedDigit().weight(.semibold))
        }
        // One element for VoiceOver: "Time, 9.5 s", not two to find one after the other.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(valueID)
    }
}
