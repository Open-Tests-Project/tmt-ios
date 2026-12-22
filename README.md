# Trail making for iOS

A free and open-source trail-making test for iPhone and iPad, for research:
circles to connect in order, first numbers (part A), then numbers and letters
in turn (part B). It is the iOS counterpart of
[tmt-android](https://github.com/Open-Tests-Project/tmt-android) and part of
[Open-Tests-Project](https://github.com/Open-Tests-Project).

**Status: the core is written and tested; there is no app yet.** This
repository holds two Swift packages:

| Path | Contents |
|---|---|
| [`TMTCore/`](TMTCore/README.md) | The test itself, without any screen: the test file format, the sheet generator, the engine that reads taps and drawn lines, and the session record with its CSV and JSON export |
| `OpenTestsKit/` | What every Open-Tests app needs: a seeded random generator, timestamps, CSV writing, and the archive of saved sessions |
| `scripts/reference_layout.py` | A second, independent implementation of the sheet generator, which produces the test vectors the Swift one must match |

What it does differently from a paper sheet, and from the Android app:

- **Every sheet is generated**, from a seed that is saved with the session. A
  study can give everyone the same sheets or new ones at every session, so a
  retest is not the same sheet. No printed sheet is copied.
- **Two ways to answer**: touching each circle, or drawing one line through
  them without lifting the finger.
- **Everything is timed in milliseconds and saved**: when each circle was
  reached, every mistake, every lift of the finger, and the drawn line.
- **The test is a file**: sequences in any alphabet, the number of circles,
  the texts in each language.

> There are no norms. Times on a touch screen are not comparable with times
> on paper, and the app is not a diagnostic tool.

## Tests

```sh
scripts/test.sh        # both packages
```

If `xcode-select` points at the Command Line Tools, prefix the command with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## Licence

The code and the texts are released under the [MIT License](LICENSE). The
method is that of the Trail Making Test of the Army Individual Test Battery
(1944) as described in the research literature; no sheet, instruction text or
norm of any published edition is used.
