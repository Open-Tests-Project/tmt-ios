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
        var attempts: Int
        var points: [SheetPoint]
    }
    var generator: String
    var cases: [Case]
}

@Test func generatorReproducesTheReferenceImplementation() throws {
    let url = try #require(Bundle.module.url(forResource: "layout-vectors", withExtension: "json"))
    let vectors = try JSONDecoder().decode(LayoutVectors.self, from: Data(contentsOf: url))
    #expect(vectors.generator == SheetGenerator.name)
    #expect(vectors.cases.count >= 10)
    for vector in vectors.cases {
        let seed = SheetGenerator.sheetSeed(seed: vector.seed, sheet: vector.sheet)
        #expect(String(seed) == vector.generatorSeed)
        let made = try SheetGenerator.points(seed: seed, count: vector.count, aspectRatio: vector.aspectRatio,
                                             circleDiameter: vector.circleDiameter)
        // Exactly equal, not nearly: the method uses only operations that
        // give the same double everywhere.
        #expect(made.points == vector.points, "seed \(vector.seed) sheet \(vector.sheet)")
        #expect(made.attempts == vector.attempts)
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
    #expect(first.generator == "untangle-1")
    #expect(first.targets.map(\.label) == labels)
    #expect(first.trailLength > 2 && first.trailLength < 12)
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
