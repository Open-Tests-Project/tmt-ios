//
//  ResearchEnvironment.swift
//  tmt
//
//  What a saved session says about the device and about how its times were
//  measured. Keep the two clock descriptions in step with SheetSurface.
//

import OpenTestsKit
import UIKit

extension RunEnvironment {
    /// How the sheet's appearance is timestamped.
    static let onsetClock = "CADisplayLink.targetTimestamp of the first frame after the sheet was laid out (resolution: one display frame)"
    /// How touches are timestamped.
    static let responseClock = "UITouch.timestamp of every touch sample, coalesced samples included (same time base as the onset)"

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
            responseClock: responseClock)
    }

    /// The hardware identifier, such as `iPad16,3`. In the simulator, the
    /// identifier of the simulated device.
    private static var hardwareModel: String {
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
