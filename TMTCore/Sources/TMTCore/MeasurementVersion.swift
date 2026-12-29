/// The app's measurement version, saved in every session
/// (`environment.measurementVersion`) and written to the sessions table.
///
/// It is raised by one with a change that touches what is measured, and with
/// no other: the timing, what is shown during a sheet and where, the
/// procedure, how a touch is taken. A translation, a new setting or a fix to
/// the export leaves it alone, so that a researcher can tell from the number
/// which sessions were measured in the same way, whatever the app's version.
///
/// The number is not changed by hand. `measurement.json` in the top folder
/// names the files that measure, and `scripts/measurement.py` writes the
/// next number here, with what changed in its log:
///
///     python3 scripts/measurement.py update --raise "What changed."
public let measurementVersion = 1
