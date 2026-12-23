import Foundation
import Testing
@testable import TMTCore

struct LayoutVectors: Decodable {
    struct Case: Decodable {
        var seed: UInt32
        var sheet: Int
        var generatorSeed: String
        var count: Int
        var aspectRatio: Double
        var circleDiameter: Double
        var trailLengthFrom: Double?
        var trailLengthTo: Double?
        var attempts: Int
        var trailLength: Double
        var nearTrail: Int
        var points: [SheetPoint]
    }
    var generator: String
    var cases: [Case]
}

@Test func generatorReproducesTheReferenceImplementation() throws {
    let url = try #require(Bundle.module.url(forResource: "layout-vectors", withExtension: "json"))
    let vectors = try JSONDecoder().decode(LayoutVectors.self, from: Data(contentsOf: url))
    #expect(vectors.generator == SheetGenerator.name)
    #expect(vectors.cases.count >= 15)
    #expect(vectors.cases.filter { $0.trailLengthFrom != nil }.count >= 6)
    for vector in vectors.cases {
        let seed = SheetGenerator.sheetSeed(seed: vector.seed, sheet: vector.sheet)
        #expect(String(seed) == vector.generatorSeed)
        let band = vector.trailLengthFrom.flatMap { from in vector.trailLengthTo.map { from...$0 } }
        let made = try SheetGenerator.points(seed: seed, count: vector.count, aspectRatio: vector.aspectRatio,
                                             circleDiameter: vector.circleDiameter, trailLength: band)
        // Exactly equal, not nearly: the method uses only operations that
        // give the same double everywhere.
        #expect(made.points == vector.points, "seed \(vector.seed) sheet \(vector.sheet)")
        #expect(made.attempts == vector.attempts)
        #expect(SheetGenerator.trailLength(of: made.points) == vector.trailLength)
        #expect(SheetGenerator.nearTrail(made.points, circleDiameter: vector.circleDiameter) == vector.nearTrail)
    }
}

/// The bundled tests ask for trails of nearly one length, so that the sheets
/// of two parts, two sessions or two people differ little in what is best
/// known to change the time.
@Test(arguments: TrailDefinition.bundledIDs)
func theTimedSheetsOfABundledTestHaveTrailsOfNearlyOneLength(id: String) throws {
    let definition = try TrailDefinition.bundled(id)
    let band = try #require(definition.parts[0].trailLength)
    #expect(definition.parts.allSatisfy { $0.trailLength == band })
    // No wider than five per cent of its middle.
    #expect((band.to - band.from) / ((band.to + band.from) / 2) <= 0.05)
    for seed in UInt32(0)..<40 {
        let plan = try TrailPlan(definition: definition, language: "en", seed: seed)
        for sheet in plan.sheets where !sheet.isPractice {
            #expect(sheet.trailLength >= band.from && sheet.trailLength <= band.to)
            #expect(sheet.trailLengthBand == band)
            #expect(sheet.trailLength == SheetGenerator.trailLength(of: sheet.targets.map(\.point)))
        }
        #expect(plan.sheets.filter(\.isPractice).allSatisfy { $0.trailLengthBand == nil })
    }
}

@Test func theMeasuresOfASheetAreWhatTheySay() {
    // Four circles on a line, 0.2 apart, and one 0.1 above the middle of the second line.
    let line = [0.1, 0.3, 0.5, 0.7].map { SheetPoint(x: $0, y: 0.5) }
    #expect(abs(SheetGenerator.trailLength(of: line) - 0.6) < 1e-12)
    #expect(SheetGenerator.trailLength(of: []) == 0 && SheetGenerator.trailLength(of: [line[0]]) == 0)
    // With circles of 0.1, "near" is within 0.15 of a line: no circle is near a line it does not end.
    #expect(SheetGenerator.nearTrail(line, circleDiameter: 0.1) == 0)
    // With circles of 0.14, "near" is within 0.21: each inner line has one
    // other circle near it on each side that exists.
    #expect(SheetGenerator.nearTrail(line, circleDiameter: 0.14) == 4)
    // A fifth circle, last on the trail, 0.1 above the middle of the second
    // line. It is near each of the three lines (0.14 from the ends of the
    // first and third, 0.1 from the second): 3. The new line that leads to it
    // has the second circle 0.14 from its end and the third 0.06 from it: 2.
    let withFifth = line + [SheetPoint(x: 0.4, y: 0.4)]
    #expect(SheetGenerator.nearTrail(withFifth, circleDiameter: 0.1) == 3 + 2)
}

@Test func aBandThatNoSheetMeetsIsRefused() {
    #expect(throws: SheetGenerator.GeneratorError.noSheetFound) {
        try SheetGenerator.points(seed: 1, count: 8, aspectRatio: 0.75, circleDiameter: 0.1, trailLength: 20...21)
    }
    // So is a band that is the wrong way round, which could hold no sheet.
    #expect(throws: SheetGenerator.GeneratorError.noSheetFound) {
        try TrailSheet(partID: "A", isPractice: false, labels: ["1", "2", "3"], seed: 1, sheetIndex: 0,
                       rules: .init(aspectRatio: 0.75, circleDiameter: 0.1), trailLength: .init(from: 3, to: 2))
    }
}

/// The promises a sheet makes, checked on many sheets.
@Test(arguments: [(25, 0.75, 0.1), (8, 0.75, 0.1), (25, 0.6, 0.11), (25, 1.0, 0.08)])
func everySheetKeepsItsPromises(count: Int, aspectRatio: Double, diameter: Double) throws {
    let radius = diameter / 2
    let height = 1 / aspectRatio
    let margin = radius + 0.02
    for seed in UInt32(0)..<60 {
        let points = try SheetGenerator.points(seed: SheetGenerator.sheetSeed(seed: seed, sheet: 1), count: count,
                                               aspectRatio: aspectRatio, circleDiameter: diameter).points
        #expect(points.count == count)
        for point in points {
            #expect(point.x >= margin && point.x <= 1 - margin)
            #expect(point.y >= margin && point.y <= height - margin)
        }
        // Circles apart: at least one and a half diameters between centres.
        for i in 0..<count {
            for j in (i + 1)..<count {
                #expect(points[i].squaredDistance(to: points[j]).squareRoot() >= 3 * radius - 1e-12)
            }
        }
        // No two lines of the trail cross, and each keeps clear of the other circles.
        for i in 0..<(count - 1) {
            for j in (i + 2)..<max(i + 2, count - 1) {
                #expect(!SheetGenerator.cross(points[i], points[i + 1], points[j], points[j + 1]))
            }
            for k in 0..<count where k != i && k != i + 1 {
                let distance = SheetGenerator.squaredDistance(from: points[k], toSegment: points[i], points[i + 1]).squareRoot()
                #expect(distance >= 1.5 * radius - 1e-12)
            }
        }
        // Spread over the sheet.
        var quarters = [0, 0, 0, 0]
        for point in points { quarters[(point.x >= 0.5 ? 1 : 0) + (point.y >= height / 2 ? 2 : 0)] += 1 }
        #expect(quarters.min()! >= count / 8)
    }
}

@Test func theSameSeedGivesTheSameSheetAndAnotherSheetDiffers() throws {
    let rules = TrailDefinition.SheetRules(aspectRatio: 0.75, circleDiameter: 0.1)
    let labels = (1...25).map(String.init)
    let first = try TrailSheet(partID: "A", isPractice: false, labels: labels, seed: 7, sheetIndex: 1, rules: rules)
    let again = try TrailSheet(partID: "A", isPractice: false, labels: labels, seed: 7, sheetIndex: 1, rules: rules)
    let other = try TrailSheet(partID: "A", isPractice: false, labels: labels, seed: 7, sheetIndex: 3, rules: rules)
    let otherSeed = try TrailSheet(partID: "A", isPractice: false, labels: labels, seed: 8, sheetIndex: 1, rules: rules)
    #expect(first == again)
    #expect(first.targets != other.targets)
    #expect(first.targets != otherSeed.targets)
    #expect(first.generator == "untangle-2")
    #expect(first.targets.map(\.label) == labels)
    #expect(first.trailLength > 2 && first.trailLength < 12)
    #expect(first.trailLengthBand == nil)
    // The band is part of what makes the sheet: the same seed with a band gives another sheet.
    let band = TrailDefinition.LengthBand(from: 5.95, to: 6.25)
    let banded = try TrailSheet(partID: "A", isPractice: false, labels: labels, seed: 7, sheetIndex: 1, rules: rules,
                                trailLength: band)
    #expect(banded.trailLengthBand == band)
    #expect(banded.trailLength >= 5.95 && banded.trailLength <= 6.25)
}

@Test func impossibleSheetsAreRefused() {
    #expect(throws: SheetGenerator.GeneratorError.noSheetFound) {
        try SheetGenerator.points(seed: 1, count: 80, aspectRatio: 0.75, circleDiameter: 0.2)
    }
    #expect(throws: SheetGenerator.GeneratorError.circlesDoNotFit) {
        try SheetGenerator.points(seed: 1, count: 1, aspectRatio: 0.75, circleDiameter: 0.1)
    }
    #expect(throws: SheetGenerator.GeneratorError.circlesDoNotFit) {
        try SheetGenerator.points(seed: 1, count: 5, aspectRatio: 0.75, circleDiameter: 0.97)
    }
}
