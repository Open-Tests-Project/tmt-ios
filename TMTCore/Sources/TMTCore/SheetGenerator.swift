import OpenTestsKit

/// A position on a sheet, in units of the sheet's width: `x` runs from 0 to 1
/// and `y` from 0 (top) to 1 / aspect ratio (bottom).
public struct SheetPoint: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    func squaredDistance(to other: SheetPoint) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return dx * dx + dy * dy
    }
}

/// Makes the sheets: where the circles are, and in which order the trail
/// visits them.
///
/// The printed sheets of the classic test are not copied. Every sheet is new,
/// and the same seed always gives the same sheet, so a study can give everyone
/// the same one or a different one at each session.
///
/// The method, `untangle-2`:
/// 1. Throw the circles: random points, each kept when its centre is at least
///    one and a half diameters from those already kept. The order in which
///    they are kept is the first trail.
/// 2. Start again unless each quarter of the sheet holds at least an eighth
///    of the circles (rounded down).
/// 3. Untangle: while two lines of the trail cross, reverse the stretch of
///    trail between them. Every reversal shortens the trail, so this ends.
/// 4. Start again unless every line passes at least three quarters of a
///    diameter from the centre of each circle it does not join.
/// 5. When the test asks for a trail of a given length, start again unless
///    the trail's length is inside that band.
///
/// It gives up after 20,000 sheets, or after 50 in a row whose circles could
/// not even be placed.
///
/// So a sheet has no crossing lines, a straight line from one circle to the
/// next touches no other circle, and the sheets of a test that sets a band
/// have trails of nearly the same length: the property of a sheet best known
/// to change the time it takes. Only additions, multiplications, divisions,
/// square roots and comparisons of doubles are used, so the result is the
/// same on every platform; `scripts/reference_layout.py` is a second
/// implementation and the tests compare the two.
public enum SheetGenerator {
    /// Saved with every sheet. A change to the method gets a new name.
    public static let name = "untangle-2"

    static let maximumThrows = 4000
    static let maximumAttempts = 20000
    /// "Near the trail" means a centre within this many diameters of a line.
    public static let nearTrailDiameters = 1.5
    /// Attempts in a row whose circles could not even be placed: the sheet is too crowded.
    static let maximumCrowded = 50

    public enum GeneratorError: Error, Equatable, CustomStringConvertible {
        case circlesDoNotFit
        case noSheetFound

        public var description: String {
            switch self {
            case .circlesDoNotFit: "the circles are too large for the sheet"
            case .noSheetFound: "no sheet could be made: too many circles for their size"
            }
        }
    }

    /// The generator seed of one sheet of a session. A session has one seed;
    /// its sheets (practice and trial of each part) count from 0.
    public static func sheetSeed(seed: UInt32, sheet: Int) -> UInt64 {
        let mixed = UInt64(seed) ^ (UInt64(sheet + 1) &* 0xD6E8_FEB8_6659_FD93)
        var generator = SeededGenerator(seed: mixed)
        return generator.next()
    }

    /// The centres of `count` circles in trail order.
    /// - Parameters:
    ///   - aspectRatio: the sheet's width divided by its height.
    ///   - circleDiameter: in units of the sheet's width.
    ///   - trailLength: when given, only a sheet whose trail length is inside
    ///     this band is accepted.
    public static func points(seed: UInt64, count: Int, aspectRatio: Double, circleDiameter: Double,
                              trailLength: ClosedRange<Double>? = nil) throws -> (points: [SheetPoint], attempts: Int) {
        var generator = SeededGenerator(seed: seed)
        let height = 1.0 / aspectRatio
        let radius = circleDiameter / 2.0
        let margin = radius + 0.02
        let spacing2 = (3.0 * radius) * (3.0 * radius)
        let clearance2 = (1.5 * radius) * (1.5 * radius)
        let spanX = 1.0 - 2.0 * margin
        let spanY = height - 2.0 * margin
        let perQuarter = count / 8
        guard count >= 2, spanX > 0, spanY > 0 else { throw GeneratorError.circlesDoNotFit }

        var crowded = 0
        attempts: for attempt in 1...maximumAttempts {
            // 1. Throw the circles.
            var points: [SheetPoint] = []
            points.reserveCapacity(count)
            var throwsMade = 0
            while points.count < count, throwsMade < maximumThrows {
                throwsMade += 1
                let x = margin + generator.unit() * spanX
                let y = margin + generator.unit() * spanY
                let point = SheetPoint(x: x, y: y)
                if !points.contains(where: { point.squaredDistance(to: $0) < spacing2 }) {
                    points.append(point)
                }
            }
            guard points.count == count else {
                crowded += 1
                if crowded == maximumCrowded { break }
                continue
            }
            crowded = 0

            // 2. Each quarter of the sheet holds its share.
            var quarters = [0, 0, 0, 0]
            for point in points {
                quarters[(point.x >= 0.5 ? 1 : 0) + (point.y >= height / 2.0 ? 2 : 0)] += 1
            }
            guard quarters.min()! >= perQuarter else { continue }

            // 3. Untangle.
            var changed = true
            while changed {
                changed = false
                for i in 0..<(count - 1) {
                    var j = i + 2
                    while j < count - 1 {
                        if cross(points[i], points[i + 1], points[j], points[j + 1]) {
                            points[(i + 1)...j].reverse()
                            changed = true
                        }
                        j += 1
                    }
                }
            }

            // 4. Every line keeps clear of the circles it does not join.
            for i in 0..<(count - 1) {
                for k in 0..<count where k != i && k != i + 1 {
                    if squaredDistance(from: points[k], toSegment: points[i], points[i + 1]) < clearance2 {
                        continue attempts
                    }
                }
            }

            // 5. The trail is as long as the test asks.
            if let trailLength, !trailLength.contains(self.trailLength(of: points)) { continue }
            return (points, attempt)
        }
        throw GeneratorError.noSheetFound
    }

    /// The length of the straight lines from the first circle to the last,
    /// added in order, in units of the sheet's width.
    public static func trailLength(of points: [SheetPoint]) -> Double {
        var total = 0.0
        for i in 0..<max(0, points.count - 1) {
            total += points[i].squaredDistance(to: points[i + 1]).squareRoot()
        }
        return total
    }

    /// How crowded the trail is: for every line of the trail, the circles
    /// other than its two ends whose centre is within one and a half diameters
    /// of the line, added over the lines. A circle near two lines counts twice.
    public static func nearTrail(_ points: [SheetPoint], circleDiameter: Double) -> Int {
        let near2 = (nearTrailDiameters * circleDiameter) * (nearTrailDiameters * circleDiameter)
        var total = 0
        for i in 0..<max(0, points.count - 1) {
            for k in 0..<points.count where k != i && k != i + 1 {
                if squaredDistance(from: points[k], toSegment: points[i], points[i + 1]) < near2 { total += 1 }
            }
        }
        return total
    }

    static func squaredDistance(from p: SheetPoint, toSegment a: SheetPoint, _ b: SheetPoint) -> Double {
        let abx = b.x - a.x
        let aby = b.y - a.y
        let length2 = abx * abx + aby * aby
        var t = ((p.x - a.x) * abx + (p.y - a.y) * aby) / length2
        if t < 0.0 { t = 0.0 } else if t > 1.0 { t = 1.0 }
        let qx = a.x + t * abx
        let qy = a.y + t * aby
        let dx = p.x - qx
        let dy = p.y - qy
        return dx * dx + dy * dy
    }

    private static func turn(_ o: SheetPoint, _ a: SheetPoint, _ b: SheetPoint) -> Double {
        (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
    }

    /// Whether the lines a–b and c–d cross at a point inside both.
    static func cross(_ a: SheetPoint, _ b: SheetPoint, _ c: SheetPoint, _ d: SheetPoint) -> Bool {
        let d1 = turn(a, b, c)
        let d2 = turn(a, b, d)
        let d3 = turn(c, d, a)
        let d4 = turn(c, d, b)
        return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
    }
}
