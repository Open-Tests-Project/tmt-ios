//
//  DemoView.swift
//  tmt
//
//  A small moving example of how to answer, shown with the instructions
//  before the first sheet of each part: three circles, and a finger that
//  connects them in order. On paper the examiner shows this by pointing.
//

import SwiftUI
import TMTCore

/// Where the example stands at one moment of its loop.
struct DemoFrame: Equatable {
    /// The finger's place along the trail: 0 at the first circle, 1 at the
    /// second, and so on up to the last.
    var progress: Double
    /// How many circles have been reached.
    var reached: Int
    /// Whether the finger is on the screen. Always, when drawing; when
    /// touching, only while it is on a circle.
    var fingerDown: Bool

    /// - Parameters:
    ///   - phase: from 0 at the start of the loop to 1 at its end.
    ///   - circles: how many circles the example has (two or more).
    init(phase: Double, circles: Int, input: TrailInput) {
        let steps = Double(max(1, circles - 1))
        // A short wait on the first circle, the way along the trail, and a
        // longer rest at the end, so that the finished trail can be seen.
        let start = 0.12, end = 0.72
        let along = min(1, max(0, (phase - start) / (end - start)))
        progress = along * steps
        let started = phase >= start / 2
        reached = started ? min(circles, Int(progress + 1e-9) + 1) : 0
        switch input {
        case .draw:
            fingerDown = started
        case .tap:
            // On a circle for the first and last fifth of each step.
            let within = progress - progress.rounded(.down)
            fingerDown = started && (within < 0.2 || within > 0.8 || along >= 1)
        }
    }

    /// The example as it ends: everything connected. Shown without motion.
    static func finished(circles: Int, input: TrailInput) -> DemoFrame {
        DemoFrame(phase: 1, circles: circles, input: input)
    }
}

struct DemoView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The first labels of the sheet to come: two or three.
    let labels: [String]
    let input: TrailInput
    /// What the picture shows, in words.
    let description: String

    private static let period = 4.5
    private static let places = [CGPoint(x: 0.16, y: 0.68), CGPoint(x: 0.5, y: 0.3), CGPoint(x: 0.84, y: 0.66)]

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let frame = reduceMotion
                ? DemoFrame.finished(circles: labels.count, input: input)
                : DemoFrame(phase: time.truncatingRemainder(dividingBy: Self.period) / Self.period,
                            circles: labels.count, input: input)
            Canvas { context, size in
                draw(frame, in: &context, size: size, showsFinger: !reduceMotion)
            }
        }
        .frame(maxWidth: 420)
        .frame(height: 170)
        .background(.instrument(.page), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.instrument(.outline)))
        .accessibilityElement()
        .accessibilityLabel(description)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("demo")
    }

    private func draw(_ frame: DemoFrame, in context: inout GraphicsContext, size: CGSize, showsFinger: Bool) {
        let centres = Self.places.prefix(labels.count).map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        guard centres.count >= 2 else { return }
        let radius = min(size.height * 0.2, 32)

        // The finger's place along the trail.
        let segment = min(centres.count - 2, Int(frame.progress))
        let within = frame.progress - Double(segment)
        let finger = CGPoint(x: centres[segment].x + (centres[segment + 1].x - centres[segment].x) * within,
                             y: centres[segment].y + (centres[segment + 1].y - centres[segment].y) * within)

        // The line: as far as the finger when drawing, from circle to circle when touching.
        var line = Path()
        if frame.reached > 0 {
            line.move(to: centres[0])
            for centre in centres.prefix(frame.reached).dropFirst() { line.addLine(to: centre) }
            if input == .draw, frame.reached < centres.count { line.addLine(to: finger) }
        }
        context.stroke(line, with: .color(.instrument(.line)),
                       style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

        for (index, centre) in centres.enumerated() {
            let circle = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius,
                                                width: radius * 2, height: radius * 2))
            let fill: Color = index < frame.reached ? .instrument(.reached) : .instrument(.page)
            context.fill(circle, with: .color(fill))
            context.stroke(circle, with: .color(.instrument(.ink)), lineWidth: Design.size(.circleOutline))
            context.draw(Text(labels[index]).font(.system(size: radius * 0.95, weight: .semibold))
                .foregroundStyle(.instrument(.ink)), at: centre)
        }

        // The finger: a grey disc where it touches, light enough for the
        // label under it to stay readable; a ring when it is lifted.
        guard showsFinger else { return }
        let tip = Path(ellipseIn: CGRect(x: finger.x - radius * 0.6, y: finger.y - radius * 0.6,
                                         width: radius * 1.2, height: radius * 1.2))
        if frame.fingerDown {
            context.fill(tip, with: .color(.instrument(.ink).opacity(0.22)))
        }
        context.stroke(tip, with: .color(.instrument(.ink).opacity(0.4)), lineWidth: 2)
    }
}
