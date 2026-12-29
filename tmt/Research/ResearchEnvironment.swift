//
//  ResearchEnvironment.swift
//  tmt
//
//  What a saved session says about the device and about how its times were
//  measured. Keep the two clock descriptions in step with SheetSurface.
//

import OpenTestsKit
import TMTCore
import UIKit

extension RunEnvironment {
    /// How the sheet's appearance is timestamped.
    static let onsetClock = "CADisplayLink.targetTimestamp of the first frame after the sheet was laid out (resolution: one display frame)"
    /// How touches are timestamped.
    static let responseClock = "UITouch.timestamp of every touch sample, coalesced samples included (same time base as the onset)"

    /// The size of the app's window now, in points.
    @MainActor
    static var currentWindowSize: CGSize? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.bounds.size
    }

    /// The system's text size setting, as the factor it applies to body text:
    /// 1 when untouched (body text of 17 points), to two decimals.
    @MainActor
    static var currentTextScale: Double {
        let size = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(
            preferredContentSizeCategory: UIApplication.shared.preferredContentSizeCategory)).pointSize
        return (Double(size) / 17 * 100).rounded() / 100
    }

    @MainActor
    static var current: RunEnvironment {
        let info = Bundle.main.infoDictionary ?? [:]
        return RunEnvironment(
            app: Bundle.main.bundleIdentifier ?? "tmt",
            appVersion: info["CFBundleShortVersionString"] as? String ?? "",
            appBuild: info["CFBundleVersion"] as? String ?? "",
            deviceModel: hardwareModel,
            system: UIDevice.current.systemName,
            systemVersion: UIDevice.current.systemVersion,
            displayHz: Double(UIScreen.main.maximumFramesPerSecond),
            onsetClock: onsetClock,
            responseClock: responseClock,
            measurementVersion: TMTCore.measurementVersion)
    }

    /// The hardware identifier, such as `iPad16,3`. In the simulator, the
    /// identifier of the simulated device.
    static var hardwareModel: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated
        }
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

/// How many points of this screen make an inch, so that a saved session can
/// give the size of a circle in millimetres. iOS does not tell an app the
/// size of its screen, so the figure comes from what Apple publishes.
struct ScreenDensity: Equatable {
    var pointsPerInch: Double
    var basis: TrailSessionRecord.Display.DensityBasis

    /// Pixels per inch of the models that differ from their kind: the mini
    /// iPhones (12 mini, 13 mini) and the iPad mini (5th generation to A17 Pro).
    private static let knownPixelsPerInch: [String: Double] = [
        "iPhone13,1": 476, "iPhone14,4": 476,
        "iPad11,1": 326, "iPad11,2": 326, "iPad14,1": 326, "iPad14,2": 326, "iPad16,1": 326, "iPad16,2": 326,
    ]

    /// - Parameters:
    ///   - model: the hardware identifier.
    ///   - isPad, isPhone: the kind of device.
    ///   - scale: the screen's scale factor (2 or 3).
    ///   - nativeScale: physical pixels per point; larger than `scale` when
    ///     the display is zoomed.
    static func of(model: String, isPad: Bool, isPhone: Bool, scale: Double, nativeScale: Double) -> ScreenDensity? {
        guard nativeScale > 0 else { return nil }
        if let pixels = knownPixelsPerInch[model] {
            return ScreenDensity(pointsPerInch: pixels / nativeScale, basis: .knownModel)
        }
        // iPads have 264 pixels to the inch; iPhones 460 (458 on a few) with
        // three pixels to the point and 326 with two.
        let pixels: Double
        if isPad { pixels = 264 } else if isPhone { pixels = scale >= 3 ? 460 : 326 } else { return nil }
        return ScreenDensity(pointsPerInch: pixels / nativeScale, basis: .deviceType)
    }

    @MainActor
    static var current: ScreenDensity? {
        let idiom = UIDevice.current.userInterfaceIdiom
        return of(model: RunEnvironment.hardwareModel, isPad: idiom == .pad, isPhone: idiom == .phone,
                  scale: Double(UIScreen.main.scale), nativeScale: Double(UIScreen.main.nativeScale))
    }
}
