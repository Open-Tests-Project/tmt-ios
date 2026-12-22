import Foundation

/// One sheet of a session: the circles, their labels and where they are.
public struct TrailSheet: Codable, Sendable, Equatable {
    public struct Target: Codable, Sendable, Equatable {
        public var label: String
        /// The centre, in units of the sheet's width (see `SheetPoint`).
        public var x: Double
        public var y: Double

        public var point: SheetPoint { SheetPoint(x: x, y: y) }
    }

    public var partID: String
    public var isPractice: Bool
    /// The method that made the sheet (`SheetGenerator.name`).
    public var generator: String
    /// The session's seed and this sheet's number in the session, from 0.
    /// Together with the rules below they rebuild the sheet.
    public var seed: UInt32
    public var sheetIndex: Int
    public var aspectRatio: Double
    public var circleDiameter: Double
    /// In trail order.
    public var targets: [Target]

    public var radius: Double { circleDiameter / 2 }
    public var height: Double { 1 / aspectRatio }

    /// The length of the straight lines from the first circle to the last, in
    /// units of the sheet's width.
    public var trailLength: Double {
        zip(targets, targets.dropFirst()).reduce(0) { $0 + $1.0.point.squaredDistance(to: $1.1.point).squareRoot() }
    }

    /// Makes the sheet for these labels.
    public init(partID: String, isPractice: Bool, labels: [String], seed: UInt32, sheetIndex: Int,
                rules: TrailDefinition.SheetRules) throws {
        let points = try SheetGenerator.points(
            seed: SheetGenerator.sheetSeed(seed: seed, sheet: sheetIndex), count: labels.count,
            aspectRatio: rules.aspectRatio, circleDiameter: rules.circleDiameter).points
        self.partID = partID
        self.isPractice = isPractice
        self.generator = SheetGenerator.name
        self.seed = seed
        self.sheetIndex = sheetIndex
        self.aspectRatio = rules.aspectRatio
        self.circleDiameter = rules.circleDiameter
        self.targets = zip(labels, points).map { Target(label: $0, x: $1.x, y: $1.y) }
    }

    /// A sheet with given positions, for tests.
    init(partID: String, isPractice: Bool, seed: UInt32, sheetIndex: Int, aspectRatio: Double,
         circleDiameter: Double, targets: [Target]) {
        self.partID = partID
        self.isPractice = isPractice
        self.generator = "manual"
        self.seed = seed
        self.sheetIndex = sheetIndex
        self.aspectRatio = aspectRatio
        self.circleDiameter = circleDiameter
        self.targets = targets
    }

    /// The index of the circle that contains the point, if any.
    public func target(at point: SheetPoint) -> Int? {
        let radius2 = radius * radius
        return targets.firstIndex { $0.point.squaredDistance(to: point) <= radius2 }
    }
}

/// The sheets of one session, in the order they are shown: for each part its
/// practice sheet, when it has one, and then the sheet that is timed.
public struct TrailPlan: Sendable, Equatable {
    public var language: String
    public var seed: UInt32
    public var sheets: [TrailSheet]

    /// - Parameter seed: the same seed gives the same sheets. Pass a fixed one
    ///   to give every participant the same sheets, or a random one (the
    ///   default) for new sheets at every session.
    public init(definition: TrailDefinition, language: String,
                seed: UInt32 = UInt32.random(in: 0...UInt32.max)) throws {
        self.language = language
        self.seed = seed
        var sheets: [TrailSheet] = []
        for part in definition.parts {
            for (count, isPractice) in [(part.practiceTargets, true), (part.targets, false)] where count > 0 {
                let labels = try definition.labels(for: part, count: count, language: language)
                sheets.append(try TrailSheet(partID: part.id, isPractice: isPractice, labels: labels, seed: seed,
                                             sheetIndex: sheets.count, rules: definition.sheet))
            }
        }
        self.sheets = sheets
    }
}
