//
//  SheetSurface.swift
//  tmt
//
//  The sheet on screen: it draws the circles and the line, and passes every
//  touch with the system's own time stamp to the run in TMTCore, which decides
//  what the touch means. Keep RunEnvironment's two clock descriptions in step
//  with this file.
//

import SwiftUI
import TMTCore
import UIKit

final class SheetSurface: UIView {
    private(set) var run: TrailRun
    private let marksReached: Bool
    private let circleName: (String) -> String
    private let reachedWord: String
    private let feedback: Feedback

    /// After every touch that changed the run.
    var onUpdate: ((TrailRun) -> Void)?
    /// When the last circle was reached.
    var onFinished: ((TrailRun) -> Void)?
    /// The width of the sheet in points, whenever it is laid out.
    var onLayout: ((Double) -> Void)?

    private var sheetRect = CGRect.zero
    private var activeTouch: UITouch?
    private var mistakeIndex: Int?
    private var mistakeToken = 0
    private var onsetLink: CADisplayLink?

    init(run: TrailRun, settings: TrailSessionRecord.Settings, circleName: @escaping (String) -> String,
         reachedWord: String) {
        self.run = run
        self.marksReached = settings.marksReached
        self.circleName = circleName
        self.reachedWord = reachedWord
        self.feedback = Feedback(settings: settings)
        super.init(frame: .zero)
        backgroundColor = .systemGroupedBackground
        isMultipleTouchEnabled = false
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
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            onsetLink?.invalidate()
            onsetLink = nil
        }
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first, sheetRect.width > 0 else { return }
        let point = sheetPoint(touch.location(in: self))
        switch run.input {
        case .tap:
            handle([run.tap(at: point, time: touch.timestamp)])
        case .draw:
            activeTouch = touch
            handle([run.strokeBegan(at: point, time: touch.timestamp)])
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        // Every sample the system collected since the last event, not only the latest.
        var outcomes: [TrailRun.Outcome] = []
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            outcomes += run.strokeMoved(to: sheetPoint(sample.location(in: self)), time: sample.timestamp)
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
        handle([])
    }

    private func handle(_ outcomes: [TrailRun.Outcome]) {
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
            case .none, .detached:
                break
            }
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

            let text = NSAttributedString(string: target.label, attributes: [.font: font, .foregroundColor: textColour])
            let size = text.size()
            text.draw(at: CGPoint(x: centre.x - size.width / 2, y: centre.y - size.height / 2))
        }
    }

    /// Light enough, in both appearances, for the label to stay readable on it.
    private static let reachedFill = UIColor { traits in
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
                self.handle([self.run.tap(at: target.point, time: ProcessInfo.processInfo.systemUptime)])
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
            circleName: { [strings] in AppStrings.fill(strings.circle, ["label": $0]) },
            reachedWord: strings.reached)
        surface.onLayout = { [session] width in session.sheetWidthPoints = width }
        surface.onUpdate = { [session] run in session.update(run) }
        surface.onFinished = { [session] run in
            // A moment to see the last circle reached, then on.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { session.complete(run) }
        }
        return surface
    }

    func updateUIView(_ surface: SheetSurface, context: Context) {}
}
