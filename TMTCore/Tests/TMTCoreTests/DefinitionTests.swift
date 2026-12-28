import Foundation
import Testing
@testable import TMTCore

func standard() throws -> TrailDefinition { try TrailDefinition.bundled("trail-making") }

@Test func theBundledTestIsSound() throws {
    for id in TrailDefinition.bundledIDs {
        let definition = try TrailDefinition.bundled(id)
        #expect(definition.problems().isEmpty)
        #expect(definition.id == id)
    }
    let definition = try standard()
    #expect(definition.languages == ["en", "it"])
    #expect(definition.parts.map(\.id) == ["A", "B"])
    #expect(definition.parts.map(\.targets) == [25, 25])
}

@Test func theShortFormIsATestOfItsOwn() throws {
    let short = try TrailDefinition.bundled("trail-making-short")
    let full = try standard()
    #expect(short.id != full.id && short.displayName(in: "en") != full.displayName(in: "en"))
    #expect(short.parts.map(\.targets) == [13, 13] && short.parts.map(\.practiceTargets) == [6, 6])
    // Larger circles on a narrower sheet.
    #expect(short.sheet.circleDiameter > 1.8 * full.sheet.circleDiameter)
    #expect(short.sheet.aspectRatio < full.sheet.aspectRatio)
    #expect(try short.labels(for: short.parts[1], count: 13, language: "en").suffix(3) == ["6", "F", "7"])
    // The same instructions, with the short sheets' own labels.
    #expect(short.texts["en"]!.parts == full.texts["en"]!.parts)
    let practice = try short.labels(for: short.parts[1], count: 6, language: "en")
    #expect(TrailDefinition.fill(short.texts["en"]!.parts["B"]!.practice, labels: practice)
        .contains("1, A, 2, B and so on, up to C."))
    let plan = try TrailPlan(definition: short, language: "it", seed: 11)
    #expect(plan.sheets.map(\.targets.count) == [6, 13, 6, 13])
}

@Test func partATakesNumbersAndPartBTakesNumbersAndLettersInTurn() throws {
    let definition = try standard()
    let a = definition.parts[0], b = definition.parts[1]
    #expect(try definition.labels(for: a, count: 25, language: "en") == (1...25).map(String.init))
    let english = try definition.labels(for: b, count: 25, language: "en")
    #expect(english.prefix(6) == ["1", "A", "2", "B", "3", "C"])
    #expect(english.suffix(4) == ["K", "12", "L", "13"])
    #expect(english.count == 25)
    // The Italian alphabet has no J and K.
    let italian = try definition.labels(for: b, count: 25, language: "it")
    #expect(italian.suffix(6) == ["L", "11", "M", "12", "N", "13"])
    #expect(try definition.labels(for: b, count: 8, language: "it") == ["1", "A", "2", "B", "3", "C", "4", "D"])
}

@Test func instructionsNameTheSheetsOwnLabels() throws {
    let definition = try standard()
    let labels = try definition.labels(for: definition.parts[1], count: 8, language: "en")
    let text = TrailDefinition.fill(definition.texts["en"]!.parts["B"]!.practice, labels: labels)
    #expect(text.contains("1, A, 2, B, 3, C and so on, up to D."))
    #expect(!text.contains("{"))
    // A short sheet names fewer labels, never its last two.
    #expect(TrailDefinition.fill("{sequence} … {last}", labels: ["1", "2", "3", "4"]) == "1, 2 … 4")
    #expect(TrailDefinition.fill("{sequence} … {last}", labels: ["1", "2"]) == "1, 2 … 2")
}

@Test func theParticipantsLanguageIsChosen() throws {
    let definition = try standard()
    #expect(definition.language(for: ["it-IT", "en"]) == "it")
    #expect(definition.language(for: ["fr-FR", "de"]) == "en")
    #expect(definition.language(for: []) == "en")
    #expect(definition.displayName(in: "it") == "Trail Making Test")
}

@Test func aDefinitionSurvivesWritingAndReading() throws {
    let definition = try standard()
    let data = try JSONEncoder().encode(definition)
    #expect(try TrailDefinition.load(from: data) == definition)
}

@Test func everyMistakeInAFileIsNamed() throws {
    let good = try standard()
    func problems(_ change: (inout TrailDefinition) -> Void) -> [TrailDefinition.Problem] {
        var copy = good
        change(&copy)
        return copy.problems()
    }
    #expect(problems { $0.id = " " } == [.missingID])
    #expect(problems { $0.version = "" } == [.missingVersion])
    #expect(problems { $0.parts = [] } == [.noParts])
    #expect(problems { $0.parts[1].id = "A" }.contains(.repeatedPart("A")))
    #expect(problems { $0.defaultLanguage = "fr" } == [.defaultLanguageWithoutTexts("fr")])
    #expect(problems { $0.name["it"] = nil } == [.missingName(language: "it")])
    #expect(problems { $0.parts[0].series = ["digits"] }
        == [.unknownSeries(part: "A", series: "digits")])
    #expect(problems { $0.parts[0].series = [] } == [.partWithoutSeries("A")])
    #expect(problems { $0.series["letters"] = .init(numbersFrom: 1) }.contains(.repeatedLabel(part: "B", language: "en", label: "1")))
    #expect(problems { $0.series["numbers"]!.labels = ["*": ["1"]] } == [.seriesNeedsNumbersOrLabels("numbers")])
    // 27 circles in part B need 13 letters; the alphabets in the file have 12.
    #expect(problems { $0.parts[1].targets = 27 }
        == [.seriesTooShort(part: "B", series: "letters", language: "en", needed: 13),
            .seriesTooShort(part: "B", series: "letters", language: "it", needed: 13)])
    #expect(problems { $0.parts[0].targets = 1; $0.parts[0].practiceTargets = 0 } == [.tooFewTargets(part: "A")])
    #expect(problems { $0.parts[0].practiceTargets = 1 } == [.practiceOutOfRange(part: "A")])
    #expect(problems { $0.parts[0].practiceTargets = 26 } == [.practiceOutOfRange(part: "A")])
    #expect(problems { $0.series["letters"]!.labels!["en"]![2] = "A" }
        .contains(.repeatedLabel(part: "B", language: "en", label: "A")))
    #expect(problems { $0.series["letters"]!.labels!["en"]![0] = "Alpha" }
        == [.labelTooLong(part: "B", language: "en", label: "Alpha")])
    #expect(problems { $0.texts["it"]!.parts["B"] = nil } == [.missingPartTexts(part: "B", language: "it")])
    #expect(problems { $0.texts["en"]!.howToDraw = " " } == [.emptyText(language: "en", text: "howToDraw")])
    #expect(problems { $0.texts["en"]!.parts["A"]!.trial = "" } == [.emptyText(language: "en", text: "A.trial")])
    #expect(problems { $0.sheet.aspectRatio = 3 } == [.sheetShapeOutOfRange])
    #expect(problems { $0.sheet.circleDiameter = 0.5 } == [.circleSizeOutOfRange])
    #expect(problems { $0.sheet.circleDiameter = 0.2 }
        == [.sheetCannotBeMade(part: "A", targets: 25), .sheetCannotBeMade(part: "B", targets: 25)])
    #expect(problems { $0.parts[0].trailLength = .init(from: 6.3, to: 6.1) } == [.trailLengthOutOfOrder(part: "A")])
    #expect(problems { $0.parts[0].trailLength = .init(from: 0, to: 6.1) } == [.trailLengthOutOfOrder(part: "A")])
    #expect(problems { $0.parts[1].trailLength = .init(from: 12, to: 13) } == [.trailLengthCannotBeMet(part: "B")])
    #expect(problems { $0.sheet.reachMargin = 0.3 } == [.reachMarginOutOfRange])
    #expect(problems { $0.sheet.reachMargin = -0.1 } == [.reachMarginOutOfRange])
    #expect(problems { $0.parts[1].timeLimitSeconds = 0 } == [.timeLimitOutOfRange(part: "B")])
    // Neither a margin nor a time limit is required.
    #expect(problems { $0.sheet.reachMargin = nil; $0.parts[0].timeLimitSeconds = nil }.isEmpty)
    // A band is not required.
    #expect(problems { $0.parts[0].trailLength = nil; $0.parts[1].trailLength = nil }.isEmpty)
    // A part without practice needs no practice text.
    #expect(problems { $0.parts[0].practiceTargets = 0; $0.texts["en"]!.parts["A"]!.practice = "" }.isEmpty)
    for problem in problems({ $0.parts[1].targets = 27; $0.sheet.aspectRatio = 3; $0.id = "" }) {
        #expect(!problem.description.isEmpty)
    }
}

@Test func filesThatAreNotTestsAreRefusedInWords() throws {
    #expect(throws: TrailDefinition.Problem.unreadable("it is not a JSON object")) {
        try TrailDefinition.load(from: Data("hello".utf8))
    }
    #expect(throws: TrailDefinition.Problem.notATrailDefinition("open-tests/iat-definition")) {
        try TrailDefinition.load(from: Data(#"{"format":"open-tests/iat-definition","formatVersion":1}"#.utf8))
    }
    #expect(throws: TrailDefinition.Problem.unsupportedVersion(2)) {
        try TrailDefinition.load(from: Data(#"{"format":"open-tests/trail-definition","formatVersion":2}"#.utf8))
    }
    #expect(throws: TrailDefinition.Problem.unreadable("\"id\" is missing")) {
        try TrailDefinition.load(from: Data(#"{"format":"open-tests/trail-definition","formatVersion":1}"#.utf8))
    }
    var broken = try standard()
    broken.parts[0].series = ["digits"]
    #expect(throws: TrailDefinition.Problem.unknownSeries(part: "A", series: "digits")) {
        try TrailDefinition.load(from: JSONEncoder().encode(broken))
    }
}

@Test func aPlanHasPracticeAndTrialSheetsForEachPart() throws {
    let definition = try standard()
    let plan = try TrailPlan(definition: definition, language: "it", seed: 2026)
    #expect(plan.sheets.map(\.partID) == ["A", "A", "B", "B"])
    #expect(plan.sheets.map(\.isPractice) == [true, false, true, false])
    #expect(plan.sheets.map(\.targets.count) == [8, 25, 8, 25])
    #expect(plan.sheets.map(\.sheetIndex) == [0, 1, 2, 3])
    #expect(plan.sheets[3].targets.suffix(2).map(\.label) == ["N", "13"])
    #expect(try TrailPlan(definition: definition, language: "it", seed: 2026) == plan)
    #expect(try TrailPlan(definition: definition, language: "it", seed: 2027) != plan)

    // The timed sheets carry the part's time limit, the practice sheets none;
    // every sheet carries the margin.
    #expect(plan.sheets.map(\.timeLimitSeconds) == [nil, 300, nil, 300])
    #expect(plan.sheets.allSatisfy { $0.reachMargin == 0.1 && abs($0.reachRadius - 0.06) < 1e-12 })

    var short = definition
    short.parts[0].practiceTargets = 0
    #expect(try TrailPlan(definition: short, language: "en", seed: 1).sheets.map(\.isPractice) == [false, true, false])
}
