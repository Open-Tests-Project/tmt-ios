# TMTCore

The trail-making test without any screen: what a sheet is, how it is made,
what a touch means, and what is saved. An app shows the sheets and passes the
touches; everything that decides a result is here, and tested.

```swift
let definition = try TrailDefinition.bundled("trail-making")
let plan = try TrailPlan(definition: definition, language: "en", seed: 2026)

var run = TrailRun(sheet: plan.sheets[0], input: .draw)
run.appeared(at: frameTime)                       // the sheet is on screen
_ = run.strokeBegan(at: point, time: touch.timestamp)
for outcome in run.strokeMoved(to: point, time: touch.timestamp) { … }   // .reached, .mistake, .finished
run.strokeEnded(at: touch.timestamp)

let record = TrailSessionRecord(runs: runs, participant: "P01", …)
TrailSessionRecord.sessionsCSV([record])          // one row per session
TrailSessionRecord.targetsCSV([record])           // one row per circle
```

## Test file (`open-tests/trail-definition`, version 1)

One JSON file describes a test. `Sources/TMTCore/Definitions/trail-making.json`
is the standard one, in English and Italian.

| Field | Meaning |
|---|---|
| `id`, `version`, `name`, `license`, `sources` | Identity, the licence of the texts and where the content comes from |
| `defaultLanguage` | Used when none of the participant's languages is available |
| `series` | Named lists of labels. `{"numbersFrom": 1}` is 1, 2, 3 …; `{"labels": {"en": ["A", "B", …], "it": […]}}` writes them out for each language (`"*"` serves every language without its own list). A label has 1 to 3 characters |
| `parts` | In order. Each has an `id`, the `series` it takes labels from in turn (`["numbers"]` gives 1, 2, 3 …; `["numbers", "letters"]` gives 1, A, 2, B …), the number of `targets`, and `practiceTargets` for the practice sheet shown before it (0 for none) |
| `sheet` | `aspectRatio`: the sheet's width divided by its height; the sheet keeps this shape on every device. `circleDiameter`: in units of the sheet's width |
| `texts` | Per language: `howToTap` and `howToDraw`, and for each part a `title`, the text before the `practice` sheet and the text before the `trial`. In those, `{sequence}` becomes the sheet's first labels ("1, A, 2, B, 3, C"), `{first}` and `{last}` its first and last label. `finished` is shown at the end |

`TrailDefinition.load(from:)` reads and checks a file; `problems()` lists
everything that is wrong with it in words: a series that is too short for the
number of circles, a label that appears twice, a missing text, circles that
cannot fit the sheet.

## Sheets

A sheet is not stored in the test file. It is generated from the session's
seed (a number from 0 to 4,294,967,295) and the sheet's position in the
session, by the method `untangle-1`:

1. Throw the circles: random points, each kept when its centre is at least one
   and a half diameters from those already kept. The order in which they are
   kept is the first trail.
2. Start again unless each quarter of the sheet holds at least an eighth of
   the circles (rounded down).
3. Untangle: while two lines of the trail cross, reverse the stretch of trail
   between them.
4. Start again unless every line passes at least three quarters of a diameter
   from the centre of each circle it does not join.

So on every sheet the lines of the trail do not cross, and a straight line
from one circle to the next touches no other circle. Positions are in units of
the sheet's width: `x` from 0 to 1, `y` from 0 at the top to 1 / aspect ratio.

The same seed gives the same sheets, on every device and in every
implementation: the method uses only additions, multiplications, divisions
and comparisons of doubles, and a random generator (SplitMix64) defined in
`OpenTestsKit`. `scripts/reference_layout.py` implements it a second time, in
Python, and wrote `Tests/TMTCoreTests/Resources/layout-vectors.json`; the
tests require the Swift generator to give exactly the same numbers. Another
client (Android, web) should pass the same vectors.

Every saved sheet carries the method's name, the seed and the position of
every circle, so the data do not depend on the generator staying as it is. A
change to the method gets a new name.

Parts A and B are made by the same method, so on average they are as long and
as crowded as each other. On the printed sheets part B's trail has been
reported to be longer than part A's (Gaudino, Geisler & Squires, 1995), which
is one reason B takes longer there; here the length of each sheet's trail is
saved (`trailLength`) and can be used in the analysis.

## What a touch means

Times are the system's time stamps of the touches, stored in milliseconds
since the sheet appeared.

**Tapping.** A touch inside the next circle reaches it. A touch inside a
circle further along the trail is a mistake; the participant goes on by
touching the right one. A touch on a circle already reached changes nothing,
and so does a touch outside every circle, which is counted as a miss.

**Drawing.**

- The line reaches the next circle when it enters it. The moment is worked out
  between two samples of the finger's position, where the straight line
  between them meets the circle's edge.
- Entering a circle further along the trail is a mistake. After a mistake the
  line must come back to the last correct circle before it can go on.
- The finger may be lifted; each lift is counted. The line goes on from a
  touch inside the last correct circle, or within one circle diameter of where
  the finger was lifted. A stroke that starts anywhere else reaches nothing
  until it passes through the last correct circle.
- Before the first circle is reached, a stroke may start anywhere.
- Passing over a circle that was already reached is not a mistake.

A mistake never adds a penalty: it costs the time it takes to correct, as on
paper.

## What is saved (`open-tests/trail-session`, version 1)

For each sheet, practice sheets included: the sheet itself, when each circle
was reached, every mistake (which circle, when, which one was due), every lift,
every tap with its position, and in drawing mode the whole line as points with
their times. For the session: the participant code, the test's id, version and
language, the settings it was run with (input, seed, feedback options, whether
the result was shown), the size of the sheet on the screen in points, the
device, the system and how time was measured.

The result of a sheet:

| Field | Meaning |
|---|---|
| `totalMs` | From the sheet's appearance to the last circle. This corresponds to the paper test, where the clock starts at "begin" |
| `firstTargetMs`, `fromFirstMs` | The time to the first circle, and from the first circle to the last |
| `mistakes`, `lifts`, `misses` | Counts; lifts in drawing, misses in tapping |
| `trailLength`, `pathLength` | The straight lines from the first circle to the last, and the line that was actually drawn, in sheet widths |

For a test with two parts the summary adds `differenceMs` (B − A) and `ratio`
(B / A).

Two CSV files, UTF-8 with a header row and a dot as decimal separator:

- **sessions**: one row per session. The columns `part_1…` and `part_2…` hold
  the first two parts (A and B in the standard test), then the difference and
  the ratio, the settings, the sheet's size and the device.
- **targets**: one row per circle of every sheet. `reached_ms`; `segment_ms`,
  the time since the circle before (for the first circle, since the sheet
  appeared); `distance`, the straight line from the circle before;
  `mistakes_before`, the mistakes made while this circle was due; `x`, `y`.
  A circle that was not reached has empty times.

The JSON file holds everything, including the drawn line.

**There are no norms and no interpretation.** A time on a touch screen is not
a time on paper, and a time on one device is not a time on another: every
record says which device it came from.
