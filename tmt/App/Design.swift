//
//  Design.swift
//  tmt
//

import OpenTestsKit
import SwiftUI
import UIKit

/// The project's colours and sizes by role, as SwiftUI and UIKit take them.
/// The values are those of the shared design tokens, which OpenTestsKit
/// reads: the sheet and the screens around it write no colour of their own.
/// The app's accent is a colour of the asset catalogue, which the system
/// needs there; a test holds it to the tokens.
enum Design {
    private static let tokens = DesignTokens.bundled

    /// The app's accent as the tokens give it, which the catalogue repeats:
    /// trail making's own colour in the project's family.
    static let accent: UIColor = {
        let light = UIColor(tokens.accent(of: .trailMaking, dark: false))
        let dark = UIColor(tokens.accent(of: .trailMaking, dark: true))
        return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }()

    /// The fill of a large button, and the words on it: the accent of a light
    /// screen on a dark one too, close to the green of the app's icon.
    static let button = UIColor(tokens.accent(of: .trailMaking, dark: false))
    static let onButton = UIColor(tokens.colour(.onAccent, dark: false))

    /// A colour of the sheet, the same on every device.
    static func instrument(_ role: DesignTokens.Instrument) -> UIColor {
        UIColor(tokens.colour(role))
    }

    /// A colour of what is around the sheet, which follows the device.
    static func interface(_ role: DesignTokens.Interface) -> UIColor {
        let light = UIColor(tokens.colour(role, dark: false))
        let dark = UIColor(tokens.colour(role, dark: true))
        return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    /// The three bands of the project's picture, from the top: the project's
    /// maroon, the white band and the navy. The same on every device.
    static let projectMark: (top: UIColor, band: UIColor, ground: UIColor) =
        (UIColor(tokens.mark(of: .hub)), UIColor(tokens.colour(DesignTokens.Mark.band)),
         UIColor(tokens.colour(DesignTokens.Mark.ground)))

    /// A size of the sheet in points.
    static func size(_ role: DesignTokens.Size) -> CGFloat {
        tokens.size(role)
    }
}

private extension UIColor {
    convenience init(_ colour: DesignTokens.Colour) {
        self.init(red: colour.red, green: colour.green, blue: colour.blue, alpha: colour.alpha)
    }
}

extension ShapeStyle where Self == Color {
    static func instrument(_ role: DesignTokens.Instrument) -> Color { Color(uiColor: Design.instrument(role)) }
    static func interface(_ role: DesignTokens.Interface) -> Color { Color(uiColor: Design.interface(role)) }
}
