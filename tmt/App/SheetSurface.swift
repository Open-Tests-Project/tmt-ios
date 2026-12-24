//
//  SheetSurface.swift
//  tmt
//
//  The sheet on screen: it draws the circles and the line, and passes every
//  touch with the system's own time stamp to the run in TMTCore, which decides
//  what the touch means. Keep RunEnvironment's two clock descriptions in step
//  with this file.
//

import CoreText
import SwiftUI
import TMTCore
import UIKit

/// Which touches count: one at a time, and once a pencil has been used in the
/// session only the pencil, because the hand that holds it rests on the screen.
struct TouchGate: Equatable {
    enum Decision: Equatable {
        case ignore
        case begin
        /// A pencil came down while a finger was counting: the finger's
        /// stroke ends here and the pencil's begins.
        case replace
    }

    private(set) var pencilSeen: Bool
    private(set) var active: TrailTool?

    init(pencilSeen: Bool = false) {
        self.pencilSeen = pencilSeen
    }

    mutating func began(_ tool: TrailTool) -> Decision {
        if tool == .pencil {
            pencilSeen = true
            if let active, active != .pencil {
                self.active = .pencil
                return .replace
            }
        } else if pencilSeen {
            return .ignore
        }
        guard active == nil else { return .ignore }
        active = tool
        return .begin
    }

    mutating func ended() {
        active = nil
    }
}

final class SheetSurface: UIView {
    private(set) var run: TrailRun
    private let marksReached: Bool
    private let circleName: (String) -> String
    private let reachedWord: String
    /// What VoiceOver says when a wrong circle is touched. A reached circle
    /// says so by its value; a wrong one would otherwise say nothing.
    var wrongCircleWord: String?
    private let feedback: Feedback

    /// After every touch that changed the run.
    var onUpdate: ((TrailRun) -> Void)?
    /// When the sheet is over: the last circle was reached, or the time ran out.
    var onFinished: ((TrailRun) -> Void)?
    /// When a pencil touched the sheet for the first time.
    var onPencil: (() -> Void)?
    /// The width of the sheet in points, whenever it is laid out.
    var onLayout: ((Double) -> Void)?

    private var sheetRect = CGRect.zero
    private var activeTouch: UITouch?
    private var gate: TouchGate
    private var timeLimitStarted = false
    private var isOver = false
    private var mistakeIndex: Int?
    private var mistakeToken = 0
    private var onsetLink: CADisplayLink?

    init(run: TrailRun, settings: TrailSessionRecord.Settings, pencilSeen: Bool = false,
         circleName: @escaping (String) -> String, reachedWord: String) {
        self.run = run
        self.gate = TouchGate(pencilSeen: pencilSeen)
        self.marksReached = settings.marksReached
        self.circleName = circleName
        self.reachedWord = reachedWord
        self.feedback = Feedback(settings: settings)
        super.init(frame: .zero)
        backgroundColor = .systemGroupedBackground
        // Every touch arrives, so that a pencil can take over from the hand
        // that landed before it; the gate lets one through at a time.
        isMultipleTouchEnabled = true
        isOpaque = true
        contentMode = .redraw
        isAccessibilityElement = false
        accessibilityIdentifier = "sheet"
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: SheetSurface, _) in
            view.setNeedsDisplay()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Geometry

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = bounds.insetBy(dx: 8, dy: 8)
        guard area.width > 0, area.height > 0 else { return }
        let aspect = run.sheet.aspectRatio
        let width = min(area.width, area.height * aspect)
        let size = CGSize(width: width, height: width / aspect)
        sheetRect = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                           width: size.width, height: size.height)
        onLayout?(Double(sheetRect.width))
        rebuildAccessibility()
        startOnsetClockIfNeeded()
    }

    private func viewPoint(_ point: SheetPoint) -> CGPoint {
        CGPoint(x: sheetRect.minX + point.x * sheetRect.width, y: sheetRect.minY + point.y * sheetRect.width)
    }

    private func sheetPoint(_ point: CGPoint) -> SheetPoint {
        SheetPoint(x: (point.x - sheetRect.minX) / sheetRect.width, y: (point.y - sheetRect.minY) / sheetRect.width)
    }

    // MARK: Time

    /// The sheet's appearance is the time of the first frame after it was
    /// laid out in a window.
    private func startOnsetClockIfNeeded() {
        guard run.onset == nil, onsetLink == nil, window != nil, sheetRect.width > 0 else { return }
        let link = CADisplayLink(target: self, selector: #selector(firstFrame(_:)))
        let fastest = Float(UIScreen.main.maximumFramesPerSecond)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: fastest, maximum: fastest, preferred: fastest)
        link.add(to: .main, forMode: .common)
        onsetLink = link
    }

    @objc private func firstFrame(_ link: CADisplayLink) {
        run.appeared(at: link.targetTimestamp)
        link.invalidate()
        onsetLink = nil
        startTimeLimit()
    }

    /// The sheet ends when its limit has passed since it appeared, also when
    /// nobody is touching it. A touch that comes after the limit ends it too,
    /// by its own time stamp (see `TrailRun`).
    private func startTimeLimit() {
        guard !timeLimitStarted, let limit = run.sheet.timeLimitSeconds, let onset = run.onset else { return }
        timeLimitStarted = true
        let remaining = max(0, onset + limit - ProcessInfo.processInfo.systemUptime)
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining) { [weak self] in
            // Not for a sheet that has gone (the test was stopped) or is over.
            guard let self, self.window != nil, self.run.timeRanOut() else { return }
            self.handle([.timeRanOut])
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            onsetLink?.invalidate()
            onsetLink = nil
        }
    }

    // MARK: Touches

    static func tool(of type: UITouch.TouchType) -> TrailTool {
        switch type {
        case .pencil: .pencil
        case .indirectPointer, .indirect: .pointer
        default: .finger
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard sheetRect.width > 0, !isOver else { return }
        // The pencil first, when it lands together with the hand that holds it.
        for touch in touches.sorted(by: { $0.type == .pencil && $1.type != .pencil }) {
            let tool = Self.tool(of: touch.type)
            let decision = gate.began(tool)
            if tool == .pencil { onPencil?() }
            if decision == .ignore { continue }
            if decision == .replace { run.strokeEnded(at: touch.timestamp) }
            activeTouch = touch
            let point = sheetPoint(touch.preciseLocation(in: self))
            switch run.input {
            case .tap:
                handle([run.tap(at: point, time: touch.timestamp, tool: tool)])
            case .draw:
                handle([run.strokeBegan(at: point, time: touch.timestamp, tool: tool)])
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch), run.input == .draw else { return }
        // Every sample the system collected since the last event, not only the latest.
        var outcomes: [TrailRun.Outcome] = []
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            outcomes += run.strokeMoved(to: sheetPoint(sample.preciseLocation(in: self)), time: sample.timestamp)
        }
        handle(outcomes)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endStroke(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endStroke(touches)
    }

    private func endStroke(_ touches: Set<UITouch>) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        run.strokeEnded(at: touch.timestamp)
        activeTouch = nil
        gate.ended()
        handle([])
    }

    private func handle(_ outcomes: [TrailRun.Outcome]) {
        guard !isOver else { return }
        var finished = false
        for outcome in outcomes {
            switch outcome {
            case .reached:
                mistakeIndex = nil
                feedback.reached()
            case .finished:
                mistakeIndex = nil
                feedback.reached()
                finished = true
            case let .mistake(index):
                showMistake(index)
                feedback.mistake()
                // Drawing has the words "Go back to …" above the sheet, which are announced.
                if run.input == .tap, let wrongCircleWord {
                    UIAccessibility.post(notification: .announcement, argument: wrongCircleWord)
                }
            case .timeRanOut:
                mistakeIndex = nil
                finished = true
            case .none, .detached:
                break
            }
        }
        if finished {
            isOver = true
            activeTouch = nil
            gate.ended()
        }
        if run.input == .draw, mistakeIndex != nil, !run.needsReturn { mistakeIndex = nil }
        setNeedsDisplay()
        rebuildAccessibility()
        onUpdate?(run)
        if finished { onFinished?(run) }
    }

    private func showMistake(_ index: Int) {
        mistakeIndex = index
        mistakeToken += 1
        guard run.input == .tap else { return }   // drawing: red until the line is back
        let token = mistakeToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self, self.mistakeToken == token else { return }
            self.mistakeIndex = nil
            self.setNeedsDisplay()
        }
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard sheetRect.width > 0, let context = UIGraphicsGetCurrentContext() else { return }
        let sheet = run.sheet
        let scale = sheetRect.width
        let radius = sheet.radius * scale

        let paper = UIBezierPath(roundedRect: sheetRect, cornerRadius: 12)
        UIColor.systemBackground.setFill()
        paper.fill()
        UIColor.separator.setStroke()
        paper.lineWidth = 1
        paper.stroke()

        // The line: what was drawn, or straight lines between the circles touched.
        let line = UIBezierPath()
        line.lineWidth = max(3, scale * 0.012)
        line.lineCapStyle = .round
        line.lineJoinStyle = .round
        switch run.input {
        case .draw:
            var stroke = 0
            for point in run.path {
                let place = viewPoint(SheetPoint(x: point.x, y: point.y))
                if point.stroke != stroke {
                    stroke = point.stroke
                    line.move(to: place)
                } else {
                    line.addLine(to: place)
                }
            }
        case .tap:
            for (index, target) in sheet.targets.prefix(run.nextIndex).enumerated() {
                if index == 0 { line.move(to: viewPoint(target.point)) } else { line.addLine(to: viewPoint(target.point)) }
            }
        }
        context.saveGState()
        paper.addClip()
        tintColor.withAlphaComponent(0.75).setStroke()
        line.stroke()
        context.restoreGState()

        let font = UIFont.systemFont(ofSize: radius * 0.95, weight: .semibold)
        let letterFont = Self.letterFont(from: font)
        for (index, target) in sheet.targets.enumerated() {
            let centre = viewPoint(target.point)
            let circle = UIBezierPath(arcCenter: centre, radius: radius - 1, startAngle: 0, endAngle: .pi * 2, clockwise: true)
            let isMistake = index == mistakeIndex
            let isReached = index < run.nextIndex
            var textColour = UIColor.label
            if isMistake {
                UIColor.systemRed.setFill()
                textColour = .white
            } else if isReached, marksReached {
                Self.reachedFill.setFill()
            } else {
                UIColor.systemBackground.setFill()
            }
            circle.fill()
            // The circle to come back to stands out.
            if run.needsReturn, index == run.nextIndex - 1 {
                tintColor.setStroke()
                circle.lineWidth = 5
            } else {
                UIColor.label.setStroke()
                circle.lineWidth = 2
            }
            circle.stroke()

            let labelFont = target.label.contains(where: \.isNumber) ? font : letterFont
            let text = NSAttributedString(string: target.label, attributes: [.font: labelFont, .foregroundColor: textColour])
            let size = text.size()
            text.draw(at: CGPoint(x: centre.x - size.width / 2, y: centre.y - size.height / 2))
        }

        // A cross as well as the colour: red alone says nothing to someone
        // who does not see it as red.
        if let mistakeIndex, sheet.targets.indices.contains(mistakeIndex) {
            let centre = viewPoint(sheet.targets[mistakeIndex].point)
            let badgeRadius = max(9, radius * 0.4)
            let middle = CGPoint(x: centre.x + radius * 0.72, y: centre.y - radius * 0.72)
            let badge = UIBezierPath(arcCenter: middle, radius: badgeRadius, startAngle: 0, endAngle: .pi * 2, clockwise: true)
            UIColor.systemBackground.setFill()
            badge.fill()
            UIColor.systemRed.setStroke()
            badge.lineWidth = 2
            badge.stroke()
            let arm = badgeRadius * 0.42
            let cross = UIBezierPath()
            cross.move(to: CGPoint(x: middle.x - arm, y: middle.y - arm))
            cross.addLine(to: CGPoint(x: middle.x + arm, y: middle.y + arm))
            cross.move(to: CGPoint(x: middle.x + arm, y: middle.y - arm))
            cross.addLine(to: CGPoint(x: middle.x - arm, y: middle.y + arm))
            cross.lineWidth = max(2.5, badgeRadius * 0.26)
            cross.lineCapStyle = .round
            cross.stroke()
        }
    }

    /// The font of the labels that are letters: the system font with its
    /// high-legibility forms, in which a capital I has bars and cannot be
    /// taken for the digit 1. The numbers keep the usual forms.
    private static func letterFont(from font: UIFont) -> UIFont {
        let descriptor = font.fontDescriptor.addingAttributes([
            .featureSettings: [[
                UIFontDescriptor.FeatureKey.type: kStylisticAlternativesType,
                UIFontDescriptor.FeatureKey.selector: kStylisticAltSixOnSelector,
            ]],
        ])
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }

    /// Light enough, in both appearances, for the label to stay readable on it.
    static let reachedFill = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.10, green: 0.32, blue: 0.22, alpha: 1)
            : UIColor(red: 0.78, green: 0.93, blue: 0.84, alpha: 1)
    }

    // MARK: Accessibility

    /// Every circle is an element, so that VoiceOver can find it and, when
    /// answering by touching, activate it.
    private func rebuildAccessibility() {
        guard sheetRect.width > 0 else { return }
        // At least the 44 points a control should offer. Circles are at least
        // one and a half diameters apart, so the frames do not overlap.
        let side = max(44, run.sheet.circleDiameter * sheetRect.width)
        accessibilityElements = run.sheet.targets.enumerated().map { index, target in
            let element = CircleElement(accessibilityContainer: self)
            let centre = viewPoint(target.point)
            element.accessibilityFrameInContainerSpace = CGRect(x: centre.x - side / 2, y: centre.y - side / 2,
                                                                width: side, height: side)
            element.accessibilityLabel = circleName(target.label)
            element.accessibilityValue = index < run.nextIndex ? reachedWord : nil
            element.accessibilityIdentifier = "circle-\(index + 1)"
            element.accessibilityTraits = .button
            element.activate = { [weak self] in
                guard let self, self.run.input == .tap else { return false }
                self.handle([self.run.tap(at: target.point, time: ProcessInfo.processInfo.systemUptime,
                                          tool: .assistive)])
                return true
            }
            return element
        }
    }
}

private final class CircleElement: UIAccessibilityElement {
    var activate: (() -> Bool)?

    override func accessibilityActivate() -> Bool {
        activate?() ?? false
    }
}

/// The sheet in SwiftUI. A new sheet needs a new view: give it an `id`.
struct SheetView: UIViewRepresentable {
    let sheet: TrailSheet
    let session: SessionModel
    let strings: AppStrings

    func makeUIView(context: Context) -> SheetSurface {
        let surface = SheetSurface(
            run: TrailRun(sheet: sheet, input: session.settings.input), settings: session.settings,
            pencilSeen: session.pencilSeen,
            circleName: { [strings] in AppStrings.fill(strings.circle, ["label": $0]) },
            reachedWord: strings.reached)
        surface.wrongCircleWord = strings.wrongCircle
        // The sheet is white on every device (see SessionView).
        surface.overrideUserInterfaceStyle = .light
        surface.onLayout = { [session] width in session.sheetWidthPoints = width }
        surface.onUpdate = { [session] run in session.update(run) }
        surface.onPencil = { [session] in session.pencilSeen = true }
        surface.onFinished = { [session] run in
            // A moment to see the last circle reached, or to read that the
            // time is up, then on.
            DispatchQueue.main.asyncAfter(deadline: .now() + (run.timedOut ? 2 : 0.7)) { session.complete(run) }
        }
        return surface
    }

    func updateUIView(_ surface: SheetSurface, context: Context) {}
}
