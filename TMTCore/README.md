# TMTCore

The trail-making test without any screen: what a sheet is, how it is made,
what a touch means, and what is saved. An app shows the sheets and passes the
touches; everything that decides a result is here, and tested.

```swift
let definition = try TrailDefinition.bundled("trail-making")
let plan = try TrailPlan(definition: definition, language: "en", seed: 2026)

var run = TrailRun(sheet: plan.sheets[0], input: .draw)
run.appeared(at: frameTime)                       // the sheet is on screen
_ = run.strokeBegan(at: point, time: touch.timestamp, tool: .finger)
for outcome in run.strokeMoved(to: point, time: touch.timestamp) { … }   // .reached, .mistake, .finished, .timeRanOut
run.strokeEnded(at: touch.timestamp)

let record = TrailSessionRecord(runs: runs, participant: "P01", …)
TrailSessionRecord.sessionsCSV([record])          // one row per session
TrailSessionRecord.targetsCSV([record])           // one row per circle
```

## The test itself

What a test file holds, how a sheet is generated, what a touch means and what
is saved, with every exported column, are described in [`SPEC.md`](SPEC.md).
That file is not written here: it is the copy of `trail-making/spec.md` from
the project's shared repository, the same for every platform (see "Shared
files" in the [app's README](../README.md)). Its paths are those of the
shared repository; here the test files are in `Sources/TMTCore/Definitions/`,
the vectors in `Tests/TMTCoreTests/Resources/` and the reference script in
`../scripts/`.

The seeded generator (SplitMix64) and the rest of what any test of the
project needs are in the package `OpenTestsKit`. `LayoutTests` requires the
Swift sheet generator to give exactly the numbers of the shared vectors.
`TouchCasesTests` plays the 42 shared sheets of touches
(`Tests/TMTCoreTests/Resources/touch-cases.json`) through `TrailRun` and
requires every answer, and what a session then saves for the sheet, to be
what the case says, number for number.
