#!/usr/bin/env python3
"""Keep an app's measurement version honest.

Every saved session names the app's measurement version: a whole number the
app raises only when a change touches what is measured (the timing, what is
shown and where, the procedure, how an answer is taken). The shared
repository's README, "The measurement version", has the rule.

measurement.json in the app's top folder holds the number, the place in the
code where the same number is written, the files that measure, each with
its SHA-256, and a log with one entry for each number.

    python3 scripts/measurement.py check
    python3 scripts/measurement.py update
    python3 scripts/measurement.py update --raise "What changed, in a sentence."

check   The files that measure are those recorded, byte for byte, none is
        missing and none is new; the code's number is the recorded one; the
        log has one entry for each number up to it. Exit code 1 otherwise.
update  A measuring file changed and what is measured did not: record the
        files as they are now. The number stays.
update --raise TEXT
        What is measured changed: the next number, written in the code too,
        with TEXT and today's date in the log, and the files as they are.

Which files measure is said by "measures", a list of paths from the app's
top folder; a path may have * and ** as in a shell. A file that is not text
is taken as it is. Needs nothing beyond Python 3.

This script is itself a shared file: its home is scripts/measurement.py in
the shared repository.
"""
import hashlib
import json
import re
import sys
from datetime import date
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
FORMAT = "open-tests/measurement"


class Wrong(Exception):
    """What is wrong with measurement.json, in words for whoever runs the script."""


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def read(app):
    path = app / "measurement.json"
    if not path.is_file():
        raise Wrong(f"There is no measurement.json in {app}.")
    try:
        record = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        raise Wrong(f"measurement.json is not JSON: {error}")
    if not isinstance(record, dict) or record.get("format") != FORMAT or record.get("formatVersion") != 1:
        raise Wrong(f'measurement.json is not of the format "{FORMAT}", version 1.')
    version = record.get("version")
    if not isinstance(version, int) or isinstance(version, bool) or version < 1:
        raise Wrong('"version" must be a whole number from 1.')
    constant = record.get("constant")
    if (not isinstance(constant, dict) or not isinstance(constant.get("file"), str)
            or not isinstance(constant.get("pattern"), str)):
        raise Wrong('"constant" must name a "file" and a "pattern".')
    try:
        if re.compile(constant["pattern"]).groups != 1:
            raise Wrong('The "pattern" of "constant" must have one group, around the number.')
    except re.error as error:
        raise Wrong(f'The "pattern" of "constant" is not a pattern: {error}')
    measures = record.get("measures")
    if not isinstance(measures, list) or not measures or not all(isinstance(item, str) and item for item in measures):
        raise Wrong('"measures" must list at least one path.')
    files = record.get("files")
    if not isinstance(files, list) or not all(
            isinstance(item, dict) and isinstance(item.get("path"), str) and isinstance(item.get("sha256"), str)
            for item in files):
        raise Wrong('"files" must be a list of files, each with its "path" and "sha256".')
    log = record.get("log")
    if not isinstance(log, list) or not all(
            isinstance(item, dict) and isinstance(item.get("version"), int) and isinstance(item.get("date"), str)
            and isinstance(item.get("what"), str) and item["what"].strip() for item in log):
        raise Wrong('"log" must be a list of entries, each with its "version", "date" and "what".')
    return record


def measuring(app, record):
    """The files that measure as they are now: their paths, sorted, each with its bytes."""
    found = {}
    for pattern in record["measures"]:
        if pattern.startswith("/") or ".." in Path(pattern).parts:
            raise Wrong(f'"{pattern}" is not a path inside the app.')
        matched = [path for path in app.glob(pattern) if path.is_file()]
        if not matched:
            raise Wrong(f'No file is at "{pattern}", which "measures" names.')
        for path in matched:
            found[path.relative_to(app).as_posix()] = path.read_bytes()
    return dict(sorted(found.items()))


def in_the_code(app, record):
    """The number as the code has it, with the text of its file and where the number is."""
    constant = record["constant"]
    path = app / constant["file"]
    if not path.is_file():
        raise Wrong(f'{constant["file"]}, where the code has the number, is not there.')
    text = path.read_text(encoding="utf-8")
    matches = list(re.finditer(constant["pattern"], text))
    if len(matches) != 1 or not re.fullmatch(r"[0-9]+", matches[0].group(1) or ""):
        raise Wrong(f'{constant["file"]} must have the number in one place, as "{constant["pattern"]}" says; '
                    f"it is found {len(matches)} times.")
    return int(matches[0].group(1)), text, matches[0].span(1)


def problems(app, record):
    """What check finds, one line for each thing."""
    found = []
    now = measuring(app, record)
    recorded = {item["path"]: item["sha256"] for item in record["files"]}
    for path, data in now.items():
        if path not in recorded:
            found.append(f"new        {path}")
        elif sha256(data) != recorded[path]:
            found.append(f"changed    {path}")
    found += [f"gone       {path}" for path in recorded if path not in now]
    number, _, _ = in_the_code(app, record)
    if number != record["version"]:
        found.append(f'The code says {number} and measurement.json says {record["version"]}.')
    logged = [item["version"] for item in record["log"]]
    if logged != list(range(1, record["version"] + 1)):
        found.append(f'The log must have one entry for each number from 1 to {record["version"]}, in order; '
                     f"it has {logged}.")
    return found


def check(app):
    record = read(app)
    found = problems(app, record)
    if not found:
        print(f'{len(record["files"])} measuring files are the ones recorded; the measurement version is {record["version"]}')
        return 0
    for line in found:
        print(line)
    if any(line.split(" ")[0] in ("new", "changed", "gone") for line in found):
        print("These files measure. Does the change touch what is measured (the timing, what is shown and\n"
              "where, the procedure, how an answer is taken)?\n"
              '  yes: python3 scripts/measurement.py update --raise "What changed, in a sentence."\n'
              "  no:  python3 scripts/measurement.py update")
    return 1


def update(app, what=None, today=None):
    record = read(app)
    number, text, (start, end) = in_the_code(app, record)
    if what is None:
        if number != record["version"]:
            raise Wrong(f'The code says {number} and measurement.json says {record["version"]}: '
                        "put the code right first, or raise the number with --raise.")
    else:
        if not what.strip():
            raise Wrong("--raise needs a sentence that says what changed.")
        record["version"] += 1
        constant = app / record["constant"]["file"]
        constant.write_text(text[:start] + str(record["version"]) + text[end:], encoding="utf-8")
        record["log"].append({"version": record["version"], "date": (today or date.today()).isoformat(),
                              "what": what.strip()})
    # After the number is in the code: its file may be one of those that measure.
    record["files"] = [{"path": path, "sha256": sha256(data)} for path, data in measuring(app, record).items()]
    (app / "measurement.json").write_text(json.dumps(record, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f'{len(record["files"])} measuring files recorded; the measurement version is {record["version"]}'
          + (", a new number" if what is not None else ", as before"))
    return 0


def main(argv):
    args = argv[1:]
    try:
        if args == ["check"]:
            return check(APP)
        if args == ["update"]:
            return update(APP)
        if len(args) == 3 and args[:2] == ["update", "--raise"]:
            return update(APP, args[2])
    except Wrong as error:
        print(error)
        return 1
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
