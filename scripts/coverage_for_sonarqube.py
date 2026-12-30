#!/usr/bin/env python3
"""Which lines the packages' tests reach, in the form SonarQube reads.

`swift test --enable-code-coverage` writes one JSON file for a package;
`swift test --show-codecov-path` says where. This script reads one or more
of them and prints SonarQube's own report ("generic test data"), with every
file named from the repository's root:

    python3 scripts/coverage_for_sonarqube.py TMTCore.json OpenTestsKit.json > coverage/swift.xml

Only a package's own code is reported, the files under a `Sources` folder
of this repository: not its tests, and not what the build writes.

The JSON holds no list of lines. It holds segments: places in a file where
the count of runs changes. Which lines are code, and which of them ran, is
worked out from the segments the way LLVM's own report does it
(`LineCoverageStats` in CoverageMapping.cpp). On 30 December 2026 the lines
were compared with those of `llvm-cov export -format=lcov` for every file of
the packages and their tests, and were the same. The totals the JSON gives
for a file are not the same thing and are larger: they count a line once
for every function and closure it is in.

Needs nothing beyond Python 3. It is used by .github/workflows/sonarqube.yml.
"""
import json
import os
import sys
from pathlib import Path
from xml.sax.saxutils import quoteattr

APP = Path(__file__).resolve().parent.parent
# The repository's folder as the disk names it, and as this script was called.
ROOTS = {str(APP), os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))}
# No source file is this long: a larger line number means a damaged report.
LONGEST_FILE = 1_000_000


def lines_of(segments):
    """(line, ran) for every line that is code, from a file's segments.

    A segment is [line, column, count, has a count, begins a region, is a gap].
    Segments that are not in the order of the lines, or that name a line no
    file has, are refused: they are not what Swift writes.
    """
    at = {}
    last = 0
    for segment in segments:
        if not isinstance(segment, list) or len(segment) < 6:
            raise ValueError("a segment is not a list of six values")
        line = segment[0]
        if type(line) is not int or not last <= line <= LONGEST_FILE or line < 1:
            raise ValueError(f"a segment names line {line!r} after line {last}")
        at.setdefault(line, []).append(segment)
        last = line
    lines = []
    wrapped = None
    for line in range(min(at, default=1), last + 1):
        here = at.get(line, [])
        starts = [s for s in here if s[3] and s[4] and not s[5]]
        skipped = bool(here) and not here[0][3] and here[0][4]
        mapped = not skipped and ((wrapped is not None and wrapped[3]) or bool(starts))
        mapped = mapped or any(s[4] and s[3] for s in here)
        if mapped:
            count = wrapped[2] if wrapped is not None else 0
            for segment in starts:
                count = max(count, segment[2])
            lines.append((line, count > 0))
        if here:
            wrapped = here[-1]
    return lines


def own_code(filename):
    """The file's path from the repository's root, or None when it is not the packages' own code.

    The name is compared as it is written; the disk is not asked about it.
    """
    if not isinstance(filename, str):
        raise ValueError("a file's name is not text")
    name = os.path.normpath(filename)
    for root in ROOTS:
        if name.startswith(root + os.sep):
            parts = name[len(root) + 1:].split(os.sep)
            if ".build" in parts or "Sources" not in parts:
                return None
            return "/".join(parts)
    return None


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    report = {}
    for name in argv[1:]:
        try:
            document = json.loads(Path(name).read_text(encoding="utf-8"))
            for export in document["data"]:
                for entry in export["files"]:
                    path = own_code(entry["filename"])
                    if path is None:
                        continue
                    # A file two packages use is in both their files: a line
                    # ran if it ran in either.
                    lines = report.setdefault(path, {})
                    for line, did in lines_of(entry["segments"]):
                        lines[line] = lines.get(line, False) or did
        except (OSError, ValueError, KeyError, TypeError) as error:
            print(f"No report: {name} is not a coverage file of Swift ({error!r}).", file=sys.stderr)
            return 1
    if not report:
        print("No report: none of the packages' own code is in the file(s).", file=sys.stderr)
        return 1
    print('<?xml version="1.0" encoding="UTF-8"?>')
    print('<coverage version="1">')
    for path in sorted(report):
        print(f"  <file path={quoteattr(path)}>")
        for line, did in sorted(report[path].items()):
            print(f'    <lineToCover lineNumber="{line}" covered="{"true" if did else "false"}"/>')
        print("  </file>")
    print("</coverage>")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
