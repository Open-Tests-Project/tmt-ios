# Trail making for iOS

[![Tests](https://github.com/Open-Tests-Project/tmt-ios/actions/workflows/tests.yml/badge.svg?event=push)](https://github.com/Open-Tests-Project/tmt-ios/actions/workflows/tests.yml)
[![Quality gate status](https://sonarcloud.io/api/project_badges/measure?project=Open-Tests-Project_tmt-ios&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=Open-Tests-Project_tmt-ios)
[![Coverage](https://sonarcloud.io/api/project_badges/measure?project=Open-Tests-Project_tmt-ios&metric=coverage)](https://sonarcloud.io/summary/new_code?id=Open-Tests-Project_tmt-ios)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A free and open-source trail-making test for iPhone and iPad, for research:
circles to connect in order, first numbers (part A), then numbers and letters
in turn (part B). It is the iOS counterpart of
[tmt-android](https://github.com/Open-Tests-Project/tmt-android) and part of
[Open-Tests-Project](https://github.com/Open-Tests-Project).

**Status: version 1.0.1 is with Apple for review since 29 December 2026** and is
not in the App Store yet. The app runs a whole session, saves it in research
mode and exports the sessions; it has not been tried with participants.

What each version brings, and the commit it was built from, is on the
[Releases](https://github.com/Open-Tests-Project/tmt-ios/releases) page, made from the files in
[`releases/`](releases/).

| Path | Contents |
|---|---|
| `tmt/` | The app (SwiftUI): start screen, instructions, the sheet, result, settings, saved sessions and export |
| [`TMTCore/`](TMTCore/README.md) | The test itself, without any screen: the test file format, the sheet generator, the engine that reads taps and drawn lines, and the session record with its CSV and JSON export |
| `OpenTestsKit/` | What every Open-Tests app needs: a seeded random generator, timestamps, CSV writing, the archive of saved sessions, the export's selection and zip, and the project's colours and sizes (`DesignTokens`) |
| `Features/`, `tmtUITests/` | What the app does, written as Gherkin scenarios, and the steps that run them on a simulator |
| `tmtTests/` | Unit tests of the app's own logic |
| `scripts/reference_layout.py` | A second, independent implementation of the sheet generator, which produces the test vectors the Swift one must match |
| `shared.json`, `scripts/shared_files.py` | Which files come from the project's shared repository, and the check that they are unchanged (see "Shared files") |

What it does differently from a paper sheet, and from the Android app:

- **Every sheet is generated**, from a seed that is saved with the session. A
  study can give everyone the same sheets or new ones at every session, so a
  retest is not the same sheet. No printed sheet is copied.
- **Sheets differ, their trails hardly do**: every timed sheet has a trail
  whose length is within 2.5% of the same value, because the length of the
  trail is what is best known to change the time a sheet takes. The length
  and a measure of how crowded the trail is are saved with every sheet.
- **Two tests, by the size of the screen**: 25 circles on an iPad, where a
  circle is about 15 mm across; a short form with 13 larger circles on an
  iPhone, where the 25-circle sheet would give circles of about 6.5 mm. A
  researcher can choose either on any device. They have two names and their
  times cannot be compared. Every session saves the size of its circles in
  millimetres.
- **Two ways to answer**: touching each circle, or drawing one line through
  them without lifting the finger. These too are two tests: times from
  touching and times from drawing are never to be pooled or compared, and
  every session saves how it was answered and with what (finger or pencil).
  Why is in [`TMTCore/SPEC.md`](TMTCore/SPEC.md), "What a touch means".
- **The clock never stops**: a question about stopping that is answered
  with "no", and the app leaving the front of the screen, are saved with the
  sheet as interruptions, with when they began and ended. The time is not
  corrected; the researcher decides what to do with such a sheet.
- **A near miss is not a miss**: the circle that is due counts a little
  outside its edge, by a margin the test file sets and every session saves. A
  wrong circle is a mistake only when the circle itself is entered.
- **The instructions show it, too**: before each part's practice a small
  moving example connects that sheet's first three circles, by a line or by
  touches as the session is set. It stands still when the device asks for
  reduced motion.
- **The clock starts when the participant is looking**: three seconds are
  counted down between the instructions and each sheet (a study can turn this
  off). The time runs from the sheet's appearance.
- **The same sheet for everyone**: from the first instructions to the last
  sheet the screen is light on every device, whatever its appearance setting:
  dark circles on white, like the paper. The result and the rest of the app
  follow the device.
- **A sheet that is given up ends as "not completed"**: after five minutes,
  with the number of circles reached and no time, never with the limit
  written in place of a time.
- **Everything is timed in milliseconds and saved**: when each circle was
  reached, every mistake, every lift of the finger, the drawn line, and
  whether a finger or an Apple Pencil drew it. Once a pencil is used, the hand
  resting on the screen no longer counts.
- **The hand, when a study wants it**: a research setting adds two questions
  for the researcher to the start screen, the hand the participant answers
  with and the hand they write with.
- **The test is a file**: sequences in any alphabet, the number of circles,
  the texts in each language.

> There are no norms. Times on a touch screen are not comparable with times
> on paper, and the app is not a diagnostic tool.

## Research mode

Off until a researcher turns it on in the settings. With it on, every session
is saved on the device with a participant code, finished or stopped, and the
saved sessions are exported as one zip (`tmt-export-….zip`), handed to the
system's share sheet: all of them, or those of some tests, some time points
and some days. The
zip holds one row per session (`tmt-sessions-….csv`), one row per circle
(`tmt-targets-….csv`), the full records with every touch
(`tmt-sessions-….json`), and a first file that says what the export holds, so
that a part is never taken for the whole. Nothing is sent anywhere. The
columns, the selection and the zip are described in
[`TMTCore/SPEC.md`](TMTCore/SPEC.md); `OpenTestsKit` writes the zip by hand,
and the shared repository's `scripts/check_zip.py` reads one an app has made.

**The time point.** The settings of research mode have
a field for a label that says when in a study the sessions take place
("before", "after", "2"). It is kept until it is changed, the start screen
shows it under the words "Research mode", and every session started while it
is set is saved with it (`timePoint`), without spaces around it. Both tables
have it in the column `time_point`, a saved session shows it, and the export
page offers a choice of time points when the saved sessions have more than
one.

**The measurement version.** Every saved session names
the app's version, which changes for many reasons that leave the measurement
alone. So it also names a second number, `environment.measurementVersion`,
in the sessions table `measurement_version`: it is raised only when a change
touches what is measured (the timing, what is shown during a sheet and
where, the procedure, how a touch is taken), so sessions of this app with
one number were measured in the same way. A session saved before has none.
The number is this app's own: the same number in the Android app says
nothing about this one. [`measurement.json`](measurement.json) names the
files that measure, each with its SHA-256, and has the log of the numbers;
the shared repository's README has the rule.

```sh
python3 scripts/measurement.py check                           # the measuring files are the ones recorded
python3 scripts/measurement.py update                          # one changed, and what is measured did not
python3 scripts/measurement.py update --raise "What changed."  # it did: the next number, in the code and in the log
```

Both test scripts run the check, and stop when a measuring file was changed
without one of the two answers. The files that measure are the sheet
generator, the sheet and the run in `TMTCore`, the random generator and the
design tokens in `OpenTestsKit`, and in the app the session, its screen, the
sheet's surface, the moving example, the sounds and the vibration. Not among
them: what saves and exports a session, the settings (each one a session ran
with is saved in it), the test files, which have their own version, and
`AppStrings.swift`, although a few of its words are shown above a sheet.

## Build and test

Open `tmt.xcodeproj` in Xcode 16 or later (iOS 17 and later).

```sh
scripts/test.sh            # the shared files, the measuring files and the two packages, on the Mac
scripts/ci-test.sh unit    # the app's unit tests, on a simulator
scripts/ci-test.sh smoke   # unit tests and the Gherkin scenarios
scripts/ci-test.sh full    # these, and the pictures of every screen and of the App Store
IOS_VERSION=18 DEVICE="iPhone 16" scripts/ci-test.sh smoke   # on a given system and device
```

If `xcode-select` points at the Command Line Tools, prefix the commands with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

GitHub Actions runs the same scripts (`.github/workflows/tests.yml`): the
packages and `smoke` on every push to `main` and on every pull request, on an
iPhone with iOS 18, 26 and 27; `full` each Monday, on an iPhone with iOS 18 and
27 and on an iPad with iOS 27. The page of a run says which scenarios ran and
what failed. The app also supports iOS 17, which these runs do not cover yet.
A push that changes only texts (`*.md`, `docs/`, `appstore/`, `CITATION.cff`)
starts no run.

When GitHub has no free Mac, it ends a job after 15 minutes without running a
test. `.github/workflows/retry.yml` then starts that job again. It never repeats
a test that failed.

On a slow Mac, Apple's own test tool can run out of time. Where nothing else
failed, `scripts/second_try.py` has those scenarios run once more, and the
page of the run says so.

## Shared files

What makes this the same test on every platform is not kept here but in the
project's shared repository (`open-tests-spec`): the description of the test
([`TMTCore/SPEC.md`](TMTCore/SPEC.md)), the two test files, the layout
vectors, the files a test must refuse or accept, 42 sheets with scripted
touches and what each touch gives, four saved sessions with
the two tables they must give, the three reference scripts, the scenarios `Forms`, `Research`,
`Session` and `StartAndInfo` in `Features/`, the two sounds in `tmt/Sounds`,
and the design tokens: the
colours of the sheet and of the screens around it and the widths of the
circles' outlines, each named by its role
(`OpenTestsKit/Sources/OpenTestsKit/Design/open-tests.tokens.json`).
`DesignTokens` reads them and `tmt/App/Design.swift` gives them to the
screens, which write no colour of their own; the accent is in the asset
catalogue, where the system needs it, and a test holds it to the tokens. This repository holds copies,
taken from one commit; [`shared.json`](shared.json) records the commit, each
file and its SHA-256. **Do not edit those files here.** Change them in the
shared repository, commit there, then:

```sh
python3 scripts/shared_files.py update   # take the shared repository's latest commit
python3 scripts/shared_files.py check    # are the copies the recorded ones?
```

Both test scripts run the check first. It looks for the shared repository in
the folder `open-tests-spec` next to this one; without it, the copies are
compared with the recorded hashes only. The scenarios `Accessibility` and
`Screens` belong to this app and are not shared.

## Licence

The code and the texts are released under the [MIT License](LICENSE). The
method is that of the Trail Making Test of the Army Individual Test Battery
(1944) as described in the research literature; no sheet, instruction text or
norm of any published edition is used.

The two sounds are the project's own as well: each is one sine tone, written
by `trail-making/sounds/make_sounds.py` of the shared repository, not a
recording and not taken from anywhere.
