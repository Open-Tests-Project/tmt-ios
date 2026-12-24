import Foundation

/// The colours and sizes the project's apps share, read from the design
/// tokens file of the shared repository (`design/open-tests.tokens.json`,
/// in the Design Tokens Format Module 2025.10). A value changes in that file
/// and nowhere else; this type knows the names and nothing about the values.
public struct DesignTokens: Sendable {
    /// A colour in sRGB, each part from 0 to 1.
    public struct Colour: Sendable, Equatable {
        public let red, green, blue, alpha: Double

        public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }
    }

    /// What a participant answers on: the trial screen of the IAT, the sheet
    /// of trail making. Light on every device, so each role has one colour.
    public enum Instrument: String, CaseIterable, Sendable {
        case page, ink, attribute, error, onError = "on-error", reached, line
        case `return`, outline, answer, onAnswer = "on-answer"
    }

    /// Everything around the instrument. It follows the device, so each role
    /// has a colour for a light screen and one for a dark screen.
    public enum Interface: String, CaseIterable, Sendable {
        case onAccent = "on-accent", page, grouped, raised, text
        case textSecondary = "text-secondary", border, warning, positive
    }

    /// The bands of the mark that are the same for every project: the navy
    /// below and the white band. The band above is the project's own colour.
    public enum Mark: String, CaseIterable, Sendable {
        case ground, band
    }

    /// The projects of the family. Each has one colour of its own: in the
    /// mark, and as the accent of what can be pressed.
    public enum Project: String, CaseIterable, Sendable {
        case hub, iat, trailMaking = "trail-making"
    }

    /// The sizes of the instrument, in points, before the system's text size
    /// and before the enlargement of a tablet. `tabletScale` is a factor.
    public enum Size: String, CaseIterable, Sendable {
        case stimulusText = "stimulus-text", picture, errorMark = "error-mark"
        case answerArea = "answer-area", answerLabelMax = "answer-label-max"
        case tabletScale = "tablet-scale", circleOutline = "circle-outline"
        case returnOutline = "return-outline"
    }

    /// Why a tokens file was not taken.
    public struct Unreadable: Error, Equatable, CustomStringConvertible {
        public let description: String
    }

    private struct Pair: Sendable {
        let light, dark: Colour
    }

    private let instrument: [Instrument: Colour]
    private let interface: [Interface: Pair]
    private let marks: [Mark: Colour]
    private let projectMarks: [Project: Colour]
    private let accents: [Project: Pair]
    private let sizes: [Size: Double]

    public func colour(_ role: Instrument) -> Colour { instrument[role]! }

    public func colour(_ role: Interface, dark: Bool) -> Colour {
        let pair = interface[role]!
        return dark ? pair.dark : pair.light
    }

    public func colour(_ role: Mark) -> Colour { marks[role]! }

    /// A project's colour in the upper band of the mark.
    public func mark(of project: Project) -> Colour { projectMarks[project]! }

    /// A project's colour for buttons, links and what is chosen. An app uses
    /// its own project's, and never on the instrument.
    public func accent(of project: Project, dark: Bool) -> Colour {
        let pair = accents[project]!
        return dark ? pair.dark : pair.light
    }

    public func size(_ role: Size) -> Double { sizes[role]! }

    /// Reads a tokens file. Every role named above must be in it, with a
    /// value this type understands; a file with more names than these is
    /// taken, and the rest is left unread.
    public init(data: Data) throws {
        guard let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Unreadable(description: "the file is not a JSON object")
        }
        func token(_ path: [String]) throws -> [String: Any] {
            var group = file
            for name in path {
                guard let next = group[name] as? [String: Any] else {
                    throw Unreadable(description: "no token \(path.joined(separator: "."))")
                }
                group = next
            }
            return group
        }
        func colour(_ path: String...) throws -> Colour {
            let name = path.joined(separator: ".")
            guard let value = try token(path)["$value"] as? [String: Any],
                  value["colorSpace"] as? String == "srgb",
                  let hex = value["hex"] as? String,
                  hex.utf8.count == 7, hex.hasPrefix("#"),
                  let number = UInt32(hex.dropFirst(), radix: 16)
            else { throw Unreadable(description: "\(name) is not an sRGB colour with a hex of six digits") }
            let alpha = value["alpha"] == nil ? 1 : (value["alpha"] as? NSNumber)?.doubleValue
            guard let alpha, (0...1).contains(alpha) else { throw Unreadable(description: "\(name) has an alpha that is not from 0 to 1") }
            return Colour(red: Double(number >> 16 & 0xFF) / 255, green: Double(number >> 8 & 0xFF) / 255,
                          blue: Double(number & 0xFF) / 255, alpha: alpha)
        }
        func size(_ role: Size) throws -> Double {
            let value = try token(["size", role.rawValue])["$value"]
            // A dimension is a number of px, which is a point here; a factor is a bare number.
            let number: NSNumber? = if let dimension = value as? [String: Any] {
                dimension["unit"] as? String == "px" ? dimension["value"] as? NSNumber : nil
            } else {
                value as? NSNumber
            }
            guard let number, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue > 0 else {
                throw Unreadable(description: "size.\(role.rawValue) is not a number or a number of px above zero")
            }
            return number.doubleValue
        }
        instrument = try Dictionary(uniqueKeysWithValues: Instrument.allCases.map {
            ($0, try colour("instrument", $0.rawValue))
        })
        interface = try Dictionary(uniqueKeysWithValues: Interface.allCases.map {
            ($0, Pair(light: try colour("interface", $0.rawValue, "light"), dark: try colour("interface", $0.rawValue, "dark")))
        })
        marks = try Dictionary(uniqueKeysWithValues: Mark.allCases.map { ($0, try colour("mark", $0.rawValue)) })
        projectMarks = try Dictionary(uniqueKeysWithValues: Project.allCases.map {
            ($0, try colour("project", $0.rawValue, "mark"))
        })
        accents = try Dictionary(uniqueKeysWithValues: Project.allCases.map {
            ($0, Pair(light: try colour("project", $0.rawValue, "accent", "light"),
                      dark: try colour("project", $0.rawValue, "accent", "dark")))
        })
        sizes = try Dictionary(uniqueKeysWithValues: Size.allCases.map { ($0, try size($0)) })
    }

    /// The tokens this package carries: a copy of the shared repository's
    /// file. The package's tests read it, so a copy that cannot be read does
    /// not reach an app.
    public static let bundled: DesignTokens = {
        guard let url = Bundle.module.url(forResource: "open-tests.tokens", withExtension: "json", subdirectory: "Design"),
              let data = try? Data(contentsOf: url)
        else { fatalError("the design tokens are not in the package") }
        do {
            return try DesignTokens(data: data)
        } catch {
            fatalError("the design tokens cannot be read: \(error)")
        }
    }()
}
