#!/usr/bin/env python3
"""Say in plain text what a test run did, from its result bundle.

Usage: test_report.py path/to/tmt.xcresult MODE

On GitHub the text goes to the run's page, and every failure is also shown as a
note there: nobody has to download the results to learn what failed. Fails when
the run held no scenario, unless MODE is unit: a mistyped tag would otherwise
give a green run that tested nothing.
"""
import json
import os
import subprocess
import sys


def read(kind, bundle, *more):
    command = ["xcrun", "xcresulttool", "get", "test-results", kind, "--path", bundle, *more]
    return json.loads(subprocess.run(command, check=True, capture_output=True, text=True).stdout)


def scenarios(node):
    """The suites that hold a scenario's steps: "Feature › Scenario"."""
    if node.get("nodeType") == "Test Suite" and " › " in node["name"]:
        yield node
        return
    for child in node.get("children", []):
        yield from scenarios(child)


def last_moments(bundle, failure, count=10):
    """What the test was doing just before it failed, with the seconds since its start."""
    try:
        runs = read("activities", bundle, "--test-id", failure["testIdentifierURL"])["testRuns"]
    except (subprocess.CalledProcessError, KeyError):
        return []
    found = []

    def walk(activity):
        if activity.get("startTime") and not activity["title"].startswith(("kXCT", "Tear Down")):
            found.append((activity["startTime"], activity["title"]))
        for child in activity.get("childActivities", []):
            walk(child)

    for activity in (runs[-1].get("activities", []) if runs else []):
        walk(activity)
    found.sort(key=lambda moment: moment[0])
    return [f"{when - found[0][0]:.0f} s: {title[:140]}" for when, title in found[-count:]]


def note(text):
    """A text for one of GitHub's notes, which ends at the first line break."""
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def main():
    bundle, mode = sys.argv[1:3]
    summary = read("summary", bundle)
    found = [s for node in read("tests", bundle)["testNodes"] for s in scenarios(node)]
    where = ", ".join(f"{d['device']['modelName']}, iOS {d['device']['osVersion']}"
                      for d in summary["devicesAndConfigurations"])
    lines = [f"### {mode}: {where}", "",
             f"{len(found)} scenarios. {summary['totalTestCount']} tests and steps: {summary['passedTests']} passed, "
             f"{summary['failedTests']} failed, {summary['skippedTests']} skipped.", ""]
    for failure in summary["testFailures"]:
        name = failure.get("testIdentifierString") or failure["testName"]
        lines.append(f"- **{name}**: " + " ".join(failure["failureText"].split())[:600])
        if os.environ.get("GITHUB_ACTIONS"):
            moments = "\n".join(last_moments(bundle, failure))
            print("::error title=Test failed::" + note(f"{name}\n{failure['failureText'][:1500]}\nJust before:\n{moments}"))
    text = "\n".join(lines)
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as page:
            page.write(text + "\n")
    if mode != "unit" and not found:
        sys.exit("No scenario was run: check the tags.")


if __name__ == "__main__":
    main()
