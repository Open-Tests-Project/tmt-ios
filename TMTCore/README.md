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

One JSON file describes a test. Two come with the package, in English and
Italian, in `Sources/TMTCore/Definitions/`:

| File | Circles | Sheet | Made for |
|---|---|---|---|
| `trail-making.json` | 25 on each sheet, 8 on the practice sheets | 3 : 4, circles a tenth of its width | A tablet: on an 11-inch iPad a circle is about 15 mm across |
| `trail-making-short.json` | 13 and 6 | 0.55 : 1, circles 0.19 of its width | A phone: a circle is about 12 to 13 mm across, where the 25-circle sheet would give about 6.5 mm |

They are two tests with two ids. A time on one cannot be compared with a time
on the other, and nothing here says how they relate.

| Field | Meaning |
|---|---|
| `id`, `version`, `name`, `license`, `sources` | Identity, the licence of the texts and where the content comes from |
| `defaultLanguage` | Used when none of the participant's languages is available |
| `series` | Named lists of labels. `{"numbersFrom": 1}` is 1, 2, 3 …; `{"labels": {"en": ["A", "B", …], "it": […]}}` writes them out for each language (`"*"` serves every language without its own list). A label has 1 to 3 characters |
| `parts` | In order. Each has an `id`, the `series` it takes labels from in turn (`["numbers"]` gives 1, 2, 3 …; `["numbers", "letters"]` gives 1, A, 2, B …), the number of `targets`, and `practiceTargets` for the practice sheet shown before it (0 for none). Optional: `trailLength`, `{"from": 5.95, "to": 6.25}`, the shortest and longest trail a timed sheet of the part may have, in sheet widths (see Sheets) |
| `sheet` | `aspectRatio`: the sheet's width divided by its height; the sheet keeps this shape on every device. `circleDiameter`: in units of the sheet's width |
| `texts` | Per language: `howToTap` and `howToDraw`, and for each part a `title`, the text before the `practice` sheet and the text before the `trial`. In those, `{sequence}` becomes the sheet's first labels ("1, A, 2, B, 3, C"; fewer on a sheet of fewer than eight circles), `{first}` and `{last}` its first and last label. `finished` is shown at the end |

`TrailDefinition.load(from:)` reads and checks a file; `problems()` lists
everything that is wrong with it in words: a series that is too short for the
number of circles, a label that appears twice, a missing text, circles that
cannot fit the sheet, a band for the trail's length that no sheet meets.

## Sheets

A sheet is not stored in the test file. It is generated from the session's
seed (a number from 0 to 4,294,967,295) and the sheet's position in the
session, by the method `untangle-2`:

1. Throw the circles: random points, each kept when its centre is at least one
   and a half diameters from those already kept. The order in which they are
   kept is the first trail.
2. Start again unless each quarter of the sheet holds at least an eighth of
   the circles (rounded down).
3. Untangle: while two lines of the trail cross, reverse the stretch of trail
   between them.
4. Start again unless every line passes at least three quarters of a diameter
   from the centre of each circle it does not join.
5. When the part sets a `trailLength`, start again unless the trail's length
   is inside that band. Practice sheets are not held to it.

So on every sheet the lines of the trail do not cross, and a straight line
from one circle to the next touches no other circle. Positions are in units of
the sheet's width: `x` from 0 to 1, `y` from 0 at the top to 1 / aspect ratio.

The same seed gives the same sheets, on every device and in every
implementation: the method uses only additions, multiplications, divisions,
square roots and comparisons of doubles, and a random generator (SplitMix64) defined in
`OpenTestsKit`. `scripts/reference_layout.py` implements it a second time, in
Python, and wrote `Tests/TMTCoreTests/Resources/layout-vectors.json`; the
tests require the Swift generator to give exactly the same numbers. Another
client (Android, web) should pass the same vectors.

Every saved sheet carries the method's name, the seed, the band and the
position of every circle, so the data do not depend on the generator staying
as it is. A change to the method gets a new name. (`untangle-1`, never
released, had no step 5.)

### Why the trail's length is held in a band

The length of the trail is the property of a sheet best known to change the
time it takes: longer lines take longer to draw (Woods, Wyma, Herron & Yund,
2015), and on the printed sheets part B's trail is about a third longer than
part A's (Gaudino, Geisler & Squires, 1995; Woods et al., 2015), which is one
reason B takes longer there. Sheets made freely differ in it: over 1,500
sheets of the 25-circle test the trail's length has a standard deviation of
6.9% of its mean. A new sheet at every session would add that to every
comparison between two parts, two sessions or two people.

So the bundled tests set one band for both parts, 2.5% either side of the
middle sheet's length:

| Test | `trailLength` | Sheets inside it | Standard deviation left |
|---|---|---|---|
| `trail-making` | 5.95 to 6.25 | 29% | 1.4% of the mean |
| `trail-making-short` | 4.71 to 4.95 | 25% | 1.4% of the mean |

Parts A and B of a session therefore have trails that differ by at most 5%,
and usually by much less; the difference between the parts (B − A) is not
made of a longer sheet. `python3 scripts/reference_layout.py survey 1500 25
0.75 0.1` prints the figures a band is chosen from, for any number of circles,
shape and size.

### What else is saved about a sheet

- `trailLength`: the straight lines from the first circle to the last, in
  sheet widths.
- `nearTrail`: how crowded the trail is. For every line of the trail, the
  circles other than its two ends whose centre is within one and a half
  diameters of the line, added over the lines. It follows the "visual
  interference" count of Zeng and colleagues (2017), who counted the circles
  within 3 cm of each line on their tablet; here the distance is tied to the
  circle's size, so the figures are not theirs.

`nearTrail` is saved and not held in a band: that clutter near the trail makes
a sheet harder is reported, but how much is not measured. With the figure in
every record, the data can answer it.

### What the rules cost

Rule 4, which keeps every line clear of the other circles, is there for the
finger: without it a straight line to the next circle could pass through
another one, and the mistake would be the sheet's. It is also the rule that
changes the sheets most. Of the sheets that pass rules 1 to 3, one in about 60
passes rule 4 (25 circles); those that pass have trails 14% shorter and fewer
circles near the trail (10 on average instead of 16). The sheets are therefore
tidier than freely thrown ones, and probably tidier than the printed sheets,
which nobody here has measured. They are not made to look like the printed
sheets, whose trail winds outward from the middle: here the circles are spread
evenly.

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
the result was shown), the size of the sheet and of a circle on the screen, in
points and in millimetres, the device, the system and how time was measured.

iOS does not tell an app how large its screen is. The millimetres come from
the pixel density Apple publishes: looked up for the models that differ from
their kind (`densityBasis` is `known-model`), otherwise the usual density of
iPhones or iPads (`device-type`), which a new kind of device may not have. The
device model is saved, so the figure can be checked. Without a density the
millimetres are left empty.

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
  the first two parts (A and B in the standard test), each with its time, its
  mistakes and its sheet's `trail_length` and `near_trail`; then the
  difference and the ratio, the settings, the sheet's and the circle's size in
  points and millimetres, and the device.
- **targets**: one row per circle of every sheet. The sheet's `trail_length`
  and `near_trail`; `reached_ms`; `segment_ms`,
  the time since the circle before (for the first circle, since the sheet
  appeared); `distance`, the straight line from the circle before;
  `mistakes_before`, the mistakes made while this circle was due; `x`, `y`.
  A circle that was not reached has empty times.

The JSON file holds everything, including the drawn line.

**There are no norms and no interpretation.** A time on a touch screen is not
a time on paper, a time on one device is not a time on another, and a time on
the short form is not a time on the 25-circle test: every record says which
test and which device it came from.

## References

- Gaudino, E. A., Geisler, M. W., & Squires, N. K. (1995). Construct validity
  in the Trail Making Test: What makes Part B harder? *Journal of Clinical and
  Experimental Neuropsychology, 17*(4), 529–535.
  https://doi.org/10.1080/01688639508405143 (read here as an abstract and
  through the papers that cite it).
- Woods, D. L., Wyma, J. M., Herron, T. J., & Yund, E. W. (2015). The effects
  of aging, malingering, and traumatic brain injury on computerized
  trail-making test performance. *PLoS ONE, 10*(6), e0124345.
  https://doi.org/10.1371/journal.pone.0124345
- Zeng, Z., Miao, C., Leung, C., & Shen, Z. (2017). Computerizing Trail Making
  Test for long-term cognitive self-assessment. *International Journal of
  Crowd Science, 1*(1), 83–99. https://doi.org/10.1108/IJCS-12-2016-0002
