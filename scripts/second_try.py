#!/usr/bin/env python3
"""Name the scenarios that Apple's test tool, not the app, stopped.

Usage: second_try.py path/to/results.xcresult

On a very slow Mac the tool that drives the app can run out of time while it
reads the screen: "Timed out while evaluating UI query", or, in an accessibility
audit, "Audit failed to complete in time". Such a failure says nothing about the
app. This script prints the scenarios it stopped, as
file:line and separated by commas, so that ci-test.sh can run them once more.

It prints nothing, and there is no second try, when any test failed for another
reason, or when the tool failed in more than five scenarios.
"""
import pathlib
import re
import sys

from test_report import read

TOOL_FAILURE = re.compile(
    r"^Failed to (get matching snapshots?|get snapshot|snapshot)[^:]*: Timed out while evaluating UI query"
    r"|^XCTAssertNoThrow failed: threw error \"Error Domain=com\.apple\.xcode\.xctest\.accessibilityAudit Code=-56 ")
MOST = 5


def lines_of_scenarios(folder):
    """(feature, pattern for the scenario's name, file:line) for every scenario."""
    for path in sorted([*folder.glob("Features/*.feature"), *folder.glob("*UITests/Features/*.feature")]):
        feature = ""
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if found := re.match(r"\s*Feature: (.+?)\s*$", line):
                feature = found[1]
            elif found := re.match(r"\s*Scenario(?: Outline)?: (.+?)\s*$", line):
                parts = re.split(r"<[^>]+>", found[1])
                yield feature, re.compile(".+".join(map(re.escape, parts))), f"Features/{path.name}:{number}"


def to_repeat(failures, known):
    places = []
    for failure in failures:
        if not TOOL_FAILURE.match(failure["failureText"]):
            return []
        # "Feature › Scenario/08 › And the step"
        suite = failure.get("testIdentifierString", "").rsplit("/", 1)[0]
        feature, _, scenario = suite.partition(" › ")
        found = {place for name, pattern, place in known if name == feature and pattern.fullmatch(scenario)}
        if len(found) != 1:
            return []
        places += [place for place in found if place not in places]
    return places if len(places) <= MOST else []


def main():
    known = list(lines_of_scenarios(pathlib.Path(__file__).resolve().parent.parent))
    print(",".join(to_repeat(read("summary", sys.argv[1])["testFailures"], known)))


if __name__ == "__main__":
    main()
