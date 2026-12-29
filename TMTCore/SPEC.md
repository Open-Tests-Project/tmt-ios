# Trail making: the test file, the sheets, the touches, what is saved

The trail-making test without any screen: what a sheet is, how it is made,
what a touch means, and what is saved. An app shows the sheets and passes the
touches; everything that decides a result is described here, and every app
has to do the same.

Paths are given from this folder, `trail-making/` in the shared repository.
The app for iOS has all of this in Swift, in its package `TMTCore`.

## Test file (`open-tests/trail-definition`, version 1)

One JSON file describes a test. Two come with every app, in English and
Italian, in `definitions/`:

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
| `parts` | In order. Each has an `id`, the `series` it takes labels from in turn (`["numbers"]` gives 1, 2, 3 …; `["numbers", "letters"]` gives 1, A, 2, B …), the number of `targets`, and `practiceTargets` for the practice sheet shown before it (0 for none). Optional: `trailLength`, `{"from": 5.95, "to": 6.25}`, the shortest and longest trail a timed sheet of the part may have, in sheet widths (see Sheets); `timeLimitSeconds`, after which the timed sheet ends, finished or not (practice sheets have no limit) |
| `sheet` | `aspectRatio`: the sheet's width divided by its height; the sheet keeps this shape on every device. `circleDiameter`: in units of the sheet's width. Optional: `reachMargin`, how far outside its edge the circle that is due is still reached, in circle diameters, from 0 to 0.2 (see What a touch means) |
| `texts` | Per language: `howToTap` and `howToDraw`, and for each part a `title`, the text before the `practice` sheet and the text before the `trial`. In those, `{sequence}` becomes the sheet's first labels ("1, A, 2, B, 3, C"; fewer on a sheet of fewer than eight circles), `{first}` and `{last}` its first and last label. `finished` is shown at the end |

An app reads a file, checks it, and tells the researcher everything that is
wrong with it in words: a series that is too short for the number of circles,
a label that appears twice, a missing text, circles that cannot fit the
sheet, a band for the trail's length that no sheet meets. Two files say what
"wrong" is, the same for every app:

- `schema/trail-definition.schema.json`, a JSON Schema: which fields there
  are, of which kind, and the limits of single values. Fields it does not
  name are allowed and ignored; what may be left out may also be `null`.
- `cases/definition-cases.json`: files that must be refused, each with the
  problems an app has to find in it, under a code that is the same on every
  platform, and files that must be accepted. Every app's tests go through
  all of them. The schema alone never refuses a file that an app accepts; it
  cannot see everything an app refuses, and each case says which it is.

A label has 1 to 3 characters as a reader counts them: a letter with an
accent written as a separate sign is one character, however many code points
or bytes it takes.

Both bundled tests set a `reachMargin` of 0.1 and a `timeLimitSeconds` of 300
on each part.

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
square roots and comparisons of doubles, and a random generator (SplitMix64)
that `reference/reference_layout.py` writes out in full. That script is the
method in Python, written apart from any app, and it wrote
`vectors/layout-vectors.json`; the tests of every app (iOS, Android, web)
require its own generator to give exactly the same numbers.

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
made of a longer sheet. `python3 reference/reference_layout.py survey 1500 25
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
since the sheet appeared, to a tenth of a millisecond: the time of the touch
minus the time the sheet appeared, in seconds, times 1000, times 10, to the
nearest whole number with a half going away from zero, divided by 10. The
difference between two saved times (`fromFirstMs`, the interruptions put
together) is rounded in the same way.

**Tapping and drawing are two tests.** A session is answered in one way,
by touching each circle or by drawing a line through them, and every record
says which (`input`: `tap` or `draw`). Times from the two are not to be
pooled or compared, any more than times from the short form and the
25-circle test. On paper the pencil can go through the circles without
stopping; a touch inside each circle is a different movement (Woods et al.,
2015). In one battery the drawn touch-screen version retested less well than
the clicked one (Bergman et al., 2025), and on a 90-number trail a tablet
with a pen was about 5 s faster than the same tablet with a finger
(Rodriguez et al., 2019). We know of no study that compares tapping and
drawing on the same sheet. Tapping gives the time of each circle, the
mistakes and the misses, and nothing that depends on a line; drawing adds
the line, the lifts and the length of the path. What touched the screen
(`finger`, `pencil`) is saved for the same reason.

**The margin.** The circle that is due is reached a little outside its edge:
by `reachMargin`, which in the bundled tests is a tenth of a diameter, so the
circle counts up to 1.2 times its radius (about 1.5 mm beyond the edge on an
11-inch iPad). A line or a touch that stops just short of the circle it was
aimed at is then not lost. The same holds for the circle a line has to come
back to. It does not hold for any other circle: a mistake needs the wrong
circle itself to be entered. Published tablet versions do the same in their
own ways. One added a tolerance of 5 pixels around every circle, after
finding lines that "looked extremely close to entering the circle but were not
actually inside" (Dahmen et al., 2017); another makes the active area of the
last circle 20% larger when it is the next to be reached (Lunardini et al.,
2020). The margin is not drawn. Circles are at least one and a half
diameters apart, so two margins never meet.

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

**Interruptions.** The sheet's clock never stops. Two things can take the
sheet away from the participant while it runs, and both are saved with the
sheet, each with the time it began and the time it ended:

- `stop-question`: the button that stops the test was touched, the question
  "Stop the test?" came up, and the answer was to go on. A stop that is
  confirmed ends the session and is not an interruption.
- `app-inactive`: the app was no longer in front, because of a call, a
  system message, the lock button or another app.

The clock is not stopped for them because a stopped clock would give time
to look at the sheet for nothing, and on paper the examiner's stopwatch
runs on too. A time with an interruption in it is not corrected: whether to
keep the sheet, to correct it or to leave it out is for the researcher to
decide, and the saved times make each of those possible. Only what lies
inside the sheet's own time is saved: an interruption that is still going
when the sheet's time runs out ends there.

**The time limit.** A sheet with a `timeLimitSeconds` ends when that time has
passed since it appeared. What counts is the time stamp of each touch, not the
moment the app noticed: a circle touched after the limit is not reached, and
the touch is not saved. The sheet is then not completed: it has no `totalMs`,
`timedOut` is true and `reached` says how many circles were connected. The
limit is never written in place of a time. (Data sets of the paper test differ
in this: some store 300 for an unfinished part B, some 301, some 300 plus a
count.) Five minutes is the limit most often used for part B on paper; the
bundled tests give it to both parts, as the point where a sheet is given up,
not as a score. The session goes on with the next part.

Practice sheets have no limit and have to be finished: there is no way to the
timed sheet except through the practice sheet's last circle. A session that
is stopped during practice is saved as it stands, in research mode, and shows
which sheet it stopped on.

**What touched the screen.** Every tap and every stroke carries its tool:
`finger`, `pencil` (a stylus the screen can tell from a finger: Apple Pencil
on iOS, the pen an Android device reports as a stylus), `pointer` (mouse or
trackpad) or `assistive` (the circle was activated through VoiceOver or a
similar aid). A stylus without electronics is a `finger` to the screen and
cannot be told apart. Which stylus it was follows from the device model,
which is saved. The sheet's result lists the tools that were used on it.

**The cases.** `cases/touch-cases.json` holds this section as cases: sheets
given by their circles, each with scripted touches, what an app answers to
every one of them, whether the line then has to go back, and what the sheet
saves in the end. `reference/reference_touches.py`, a small implementation
in Python that belongs to no app, works them out, and every app's tests go
through all of them. It was written by someone who knew the Kotlin core, so
it is a second implementation of this section and not a separate reading of
it. The numbers have to be the same to the last digit,
not nearly the same. For a saved time that follows from the rule at the top
of this section. For the moment a line enters a circle it means working it
out the way the reference does, step by step (its function `entry`, and how
a move is followed from one circle met to the next): the same steps on the
same numbers give the same result on every platform. Some cases put a touch
exactly on an edge, with numbers a computer holds exactly, so that "up to
the edge" is held to the last digit too.

## What is saved (`open-tests/trail-session`, version 1)

For each sheet, practice sheets included: the sheet itself, when each circle
was reached, every mistake (which circle, when, which one was due), every lift,
every tap with its position, every interruption (`kind`, `fromMs`, `toMs`),
and in drawing mode the whole line as points with their times. For the session: the participant code, the
researcher's label for when in a study the session took place (`timePoint`:
"before", "after", "2"; saved without spaces around it, and left out when
empty, as in the IAT), and when the researcher
recorded them the hand the participant answered with (`handUsed`: `left` or
`right`) and the hand they write with (`writingHand`: `left`, `right` or
`both`), the test's id, version and
language, the settings it was run with (input, seed, feedback options, the
seconds counted down before each sheet, whether the result was shown), the
size of the sheet and of a circle on the screen, in
points and in millimetres, the device, the system and how time was measured.

`schema/trail-session.schema.json`, a JSON Schema, says how a saved session
is built: which fields there are, of which kind, which may be left out, and
the limits of single values. A field that may be left out may also be null,
and fields the schema does not name are passed over, so that a later app can
add one. A time may be below zero: it is the touch's own time stamp minus
the sheet's, and a touch the system stamped before the sheet's appearance
is saved as it is.

The sizes named in points (`sheetWidthPoints`, `sheetHeightPoints`,
`circleDiameterPoints`, and the columns that end in `_pt`) are in points on
iOS and in dp on Android, the unit that takes the point's place there; the
names are the same on both. `pointsPerInch` is how many of that unit make an
inch on the screen as it was set up. A point and a dp are not one length, so
sizes of two platforms are compared in millimetres.

iOS does not tell an app how large its screen is. The millimetres come from
the pixel density Apple publishes: looked up for the models that differ from
their kind (`densityBasis` is `known-model`), otherwise the usual density of
iPhones or iPads (`device-type`), which a new kind of device may not have. The
device model is saved, so the figure can be checked. Without a density the
millimetres are left empty.

Android gives an app a density for its screen. An Android app works the
millimetres out from that figure and saves `device-type` as well: there the
word means the density the device itself reports, which is usually right
and on some models is not. The device model is saved, so the figure can be
checked there too.

The `environment` of a session can also say how large the app's window was
and how large the text: `windowWidth` and `windowHeight`, the size of the
window when the session started, in points on iOS and in dp on Android (a
size of the layout, not millimetres, and not always the whole screen), both
or neither; and `textScale`, the system's text size setting at that moment,
as the factor it applies to ordinary body text, 1 when the setting was not
touched, to two decimals. A system may scale larger text by less. The
setting is about the texts around the sheet; the size the sheet and a circle
had on the screen is saved apart, as said above. A session saved before the
apps wrote these three does not have them, and its columns in the table are
empty.

The `environment` also holds `measurementVersion`, the app's measurement
version: a whole number from 1 that an app raises only when a change touches
what is measured (see the README, "The measurement version"). A session
saved before the apps wrote it does not have it.

The result of a sheet:

| Field | Meaning |
|---|---|
| `completed`, `timedOut`, `reached` | Whether the last circle was reached; whether the time limit passed first; how many circles were reached |
| `totalMs` | From the sheet's appearance to the last circle. This corresponds to the paper test, where the clock starts at "begin". Empty for a sheet that was not completed |
| `firstTargetMs`, `fromFirstMs` | The time to the first circle, and from the first circle to the last |
| `mistakes`, `lifts`, `misses` | Counts; lifts in drawing, misses in tapping |
| `interruptions`, `interruptedMs` | How many times the sheet was interrupted, and for how long in all; time that two interruptions share is counted once |
| `trailLength`, `pathLength` | The straight lines from the first circle to the last, and the line that was actually drawn, in sheet widths |
| `tools` | What touched the screen, in the order of first use |

For a test with two parts the summary adds `differenceMs` (B − A) and `ratio`
(B / A).

### The two tables

An app exports the saved sessions as two CSV files, and every app writes the
same two files, byte for byte, from the same sessions. `export/` holds four
sessions as examples (`sessions.json`: a tapped session with a touch on no
circle, a mistake and two interruptions; a drawn one with a lift, an Apple
Pencil, a line into a wrong circle and a part that ran out of time during
an interruption; one stopped during a practice,
on a screen of unknown density; one in another alphabet) with the two tables
they give (`sessions.csv`, `targets.csv`). `reference/reference_export.py`
writes the tables in Python, apart from any app.

How the files are written:

- UTF-8 without a byte-order mark; a header row; each row ends with a line
  feed, the last one too. A field that holds a comma, a quote or a line break
  is put in quotes, with the quotes inside it doubled (RFC 4180).
- Sessions oldest first, by `startedAt`, whatever order they were saved in.
- A number has a fixed count of decimals and a dot. It is rounded from the
  shortest decimal text that reads back as the same number, to the nearest,
  and when it lies exactly between two, to the even digit: a sheet 620.45
  points wide is `620.4`, one of 620.55 is `620.6`. This is what the iOS app
  writes. C's `printf` and Java's `String.format` each round some numbers
  that end in a 5 the other way (C writes `620.5` for the first, because a
  computer holds a little more than 620.45), so an app on another platform
  needs its own rounding. A negative number that rounds to zero keeps its
  sign.
- A yes or no is `1` or `0`. What is not known or does not apply is empty.
- Times of day as in the JSON file: `2027-01-15T08:00:00.000Z`.
- `duration_s` is worked out in whole milliseconds, finished minus started,
  and half a tenth rounds up: 265.650 s is `265.7`.

**sessions**: one row per session.

| Column | What it holds | Written as |
|---|---|---|
| `session_id`, `participant` | The record's `id` and the participant code | as saved |
| `test_id`, `test_version`, `language` | Which test, and the language it was run in | as saved |
| `started_at`, `finished_at`, `duration_s` | Wall-clock times, and the time between them | time of day; 1 decimal |
| `input` | `tap` or `draw` | |
| `tools` | What touched the screen in the session, in the order of first use: `finger`, or `finger pencil` when both did | separated by a space |
| `hand_used`, `writing_hand` | Empty unless the researcher recorded them | |
| `seed`, `seed_fixed` | The session's seed; whether the study fixed it | whole number; `1` or `0` |
| `part_1`, `part_2` | The ids of the first two parts (A and B in the standard test). A session with one part has every `part_2` column empty; a test with more has them all in the JSON file and in the targets table | |
| `part_N_completed`, `part_N_timed_out` | Whether the last circle was reached; whether the time limit came first | `1` or `0` |
| `part_N_reached`, `part_N_targets` | Circles reached, of how many | whole numbers |
| `part_N_time_limit_s` | The part's time limit, when it has one | 0 decimals |
| `part_N_total_ms` | From the sheet's appearance to the last circle. Empty for a part that was not completed: never the time limit | 1 decimal |
| `part_N_mistakes` | Count | whole number |
| `part_N_interrupted_ms` | For how long the sheet was interrupted, in all; `0.0` when it was not. It is part of `part_N_total_ms`, not taken out of it | 1 decimal |
| `part_N_trail_length`, `part_N_near_trail` | The sheet's trail length in sheet widths, and the count of circles near its trail | 4 decimals; whole number |
| `difference_ms`, `ratio` | Second part minus first, and second divided by first; empty unless the session has exactly two parts, both completed | 1 decimal; 4 decimals |
| `marks_reached`, `sound_on_mistake`, `sound_on_reached`, `vibration_on_mistake`, `result_shown` | The settings the session ran with | `1` or `0` |
| `countdown_s` | Seconds counted down before each sheet; 0 for none | whole number |
| `reach_margin` | The margin of the session's first sheet, in circle diameters | 3 decimals |
| `sheet_width_pt`, `sheet_height_pt`, `circle_diameter_pt` | Sizes on the screen, in points on iOS and in dp on Android | 1 decimal |
| `sheet_width_mm`, `sheet_height_mm`, `circle_diameter_mm`, `density_basis` | The same in millimetres, and where the screen's density comes from; empty when it is not known | 1 decimal |
| `device_model`, `system`, `system_version` | Where the session ran | as saved |
| `display_hz` | The refresh rate the frames ran at, when known | 0 decimals |
| `app_version`, `app_build` | | as saved |
| `window_width`, `window_height` | The size of the app's window when the session started, when the session has it | 1 decimal |
| `text_scale` | The system's text size setting, when the session has it | 2 decimals |
| `test_file_sha256` | SHA-256 of the test file, when the test was loaded from one | as saved |
| `time_point` | The researcher's label for when in a study the session took place; empty when there is none | as saved |
| `measurement_version` | The app's measurement version; empty when the session does not have it | whole number |

**targets**: one row per circle of every sheet, practice sheets included, in
the order the sheets were shown and the circles are due.

| Column | What it holds | Written as |
|---|---|---|
| `session_id`, `participant`, `test_id`, `test_version`, `language`, `started_at`, `input` | As in the sessions table | |
| `part`, `practice`, `sheet` | The part's id; whether it is the practice sheet; the sheet's number in the session, from 0 | `1` or `0`; whole number |
| `generator`, `seed` | The method that made the sheet and the session's seed | |
| `trail_length`, `near_trail` | Of the sheet | 4 decimals; whole number |
| `position`, `label` | The circle's place in the trail, from 1, and what is written in it | |
| `x`, `y` | The circle's centre, in sheet widths | 4 decimals |
| `distance` | The straight line from the circle before; empty for the first | 4 decimals |
| `reached_ms` | When the circle was reached, since the sheet appeared; empty when it was not | 1 decimal |
| `segment_ms` | The time since the circle before, or for the first circle since the sheet appeared; empty unless both were reached | 1 decimal |
| `mistakes_before` | Mistakes made while this circle was the one due | whole number |
| `time_point` | As in the sessions table | as saved |

The JSON file holds everything, including the drawn line.

**There are no norms and no interpretation.** A time on a touch screen is not
a time on paper, a time on one device is not a time on another, and a time on
the short form is not a time on the 25-circle test: every record says which
test and which device it came from.

### The export

A researcher takes the saved sessions off the device as one zip. The app
hands it to the system's share sheet, and where it goes from there (mail, a
cloud folder, a cable to a computer) is the researcher's choice. The app
sends nothing by itself.

**Which sessions.** All of them, or a selection: the sessions of some tests, those with some time points,
those started within some days. A selection has a part for each of these, and a
part that is left out limits nothing. `tests` holds ids of
tests, `timePoints` time points (the empty text stands for a session that
has none), and a session is held from the instant `from` up to, and not
including, the instant `before`. What counts is the
instant a session started, not the day written in it: the app turns the days
a researcher picks into two instants, in the time zone of the device, the
second one at the start of the day after the last day picked.
`export/selection-cases.json` has the rule and 19 selections of the saved
sessions of `export/sessions.json`, each with the sessions it holds. A
selection that holds no session gives no export.

**The zip** is named `tmt-export-<stamp>.zip`. The stamp is the minute of
the export in the time of the device, as `yyyyMMdd-HHmm`. It holds these
files, in this order, and nothing else:

| File | What it is |
|---|---|
| `tmt-export-<stamp>.json` | What the export is: see below |
| `tmt-sessions-<stamp>.csv` | The sessions table |
| `tmt-targets-<stamp>.csv` | The targets table |
| `tmt-sessions-<stamp>.json` | The sessions as they were saved, as one JSON array, oldest first |

The tables are those of the sessions held, byte for byte as described
above. The bytes of the two JSON files are not fixed, only what they say.

**The first file** says what the export is, so that a part is never taken
for the whole and a file that was cut short shows:

| Member | What it is |
|---|---|
| `format`, `formatVersion` | `open-tests/trail-export`, `1` |
| `app`, `appVersion`, `appBuild` | The app that made the export, as a saved session names it |
| `exportedAt` | When, as a saved session writes a time |
| `stamp` | The stamp of the names |
| `selection` | The selection as it was given; `{}` when every session was asked for |
| `sessions` | How many sessions this export holds: the rows of the sessions table |
| `savedSessions` | How many sessions were saved on the device at that moment, whether the export holds them or not. The two are the same when nothing was left out |
| `files` | For each of the other files, in the order they have in the zip: `name`, `bytes` and `sha256` (lowercase hexadecimal) |

**What the zip must be.** Each platform writes it with tools of its own, so
this is fixed: every file is stored as it is or deflated, and nothing else;
no encryption; no zip64; the checksum and the sizes stand before each file's
bytes, not after them; a name is plain ASCII with no folder and is there
once; there is no entry for a folder, no extra field and no comment; the
time of each file is the minute of the stamp; nothing stands before the
first file or after the list of files. Which bytes a zip has beyond that is
each platform's.

`scripts/check_zip.py` works the selections out again, and reads a zip: is
it such a zip, does its first file say truthfully what it holds, are its
tables what the reference writes from the sessions in it. It reads
`export/tmt-export-20270119-0905.zip`, which the Kotlin core made from two of
the four saved sessions, and any zip it is given, such as one an app has just
made.

## References

- Bergman et al. (2025). *Scandinavian Journal of Psychology*.
  https://pmc.ncbi.nlm.nih.gov/articles/PMC11735254/
- Rodriguez et al. (2019). *Journal of Clinical and Experimental
  Neuropsychology, 41*(7), 730–739.
  https://doi.org/10.1080/13803395.2019.1616079 (abstract only read)
- Dahmen, J., Cook, D., Fellows, R., & Schmitter-Edgecombe, M. (2017). An
  analysis of a digital variant of the Trail Making Test using machine
  learning techniques. *Technology and Health Care, 25*(2), 251–264.
  https://doi.org/10.3233/THC-161274
- Lunardini, F., Luperto, M., Romeo, M., Basilico, N., Daniele, K., Azzolino,
  D., Damanti, S., Abbate, C., Mari, D., Cesari, M., Borghese, N. A., &
  Ferrante, S. (2020). Supervised digital neuropsychological tests for
  cognitive decline in older adults: Usability and clinical validity study.
  *JMIR mHealth and uHealth, 8*(9), e17963. https://doi.org/10.2196/17963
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
