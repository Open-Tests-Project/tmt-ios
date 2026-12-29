#!/usr/bin/env python3
"""Reference implementation of the two tables an app exports.

It is written apart from any app, from the description in spec.md ("The two
tables"), and turns saved sessions (open-tests/trail-session, version 1) into
the sessions table and the targets table. Every app must write the same two
files, byte for byte, from the same sessions: export/sessions.json gives
export/sessions.csv and export/targets.csv.

    python3 reference_export.py sessions sessions.json > sessions.csv
    python3 reference_export.py targets sessions.json > targets.csv

Its home is the folder trail-making/reference/ of the shared repository.
"""
import json
import math
import sys
from datetime import datetime, timezone
from decimal import ROUND_HALF_EVEN, Decimal

SESSION_COLUMNS = [
    "session_id", "participant", "test_id", "test_version", "language", "started_at", "finished_at",
    "duration_s", "input", "tools", "hand_used", "writing_hand", "seed", "seed_fixed",
    "part_1", "part_1_completed", "part_1_timed_out", "part_1_reached", "part_1_targets", "part_1_time_limit_s",
    "part_1_total_ms", "part_1_mistakes", "part_1_interrupted_ms", "part_1_trail_length",
    "part_1_near_trail",
    "part_2", "part_2_completed", "part_2_timed_out", "part_2_reached", "part_2_targets", "part_2_time_limit_s",
    "part_2_total_ms", "part_2_mistakes", "part_2_interrupted_ms", "part_2_trail_length",
    "part_2_near_trail",
    "difference_ms", "ratio",
    "marks_reached", "sound_on_mistake", "sound_on_reached", "vibration_on_mistake", "result_shown",
    "countdown_s", "reach_margin",
    "sheet_width_pt", "sheet_height_pt", "circle_diameter_pt",
    "sheet_width_mm", "sheet_height_mm", "circle_diameter_mm", "density_basis",
    "device_model", "system", "system_version", "display_hz", "app_version", "app_build",
    "window_width", "window_height", "text_scale",
    "test_file_sha256", "time_point", "measurement_version",
]

TARGET_COLUMNS = [
    "session_id", "participant", "test_id", "test_version", "language", "started_at", "input",
    "part", "practice", "sheet", "generator", "seed", "trail_length", "near_trail",
    "position", "label", "x", "y", "distance",
    "reached_ms", "segment_ms", "mistakes_before", "time_point",
]


def number(value, decimals):
    """A fixed number of decimals with a dot; empty for a value that is absent.

    It is rounded from the shortest decimal text that reads back as the same
    number (620.45, not the 620.4500000000000455 a computer holds for it), to
    the nearest, and when it lies exactly between two, to the even digit:
    620.45 is 620.4 and 620.55 is 620.6. A negative number that rounds to zero
    keeps its sign. This is what the iOS app writes; C's printf and Java's
    String.format each differ from it for some numbers that end in a 5.
    """
    if value is None:
        return ""
    return format(Decimal(repr(float(value))).quantize(Decimal(1).scaleb(-decimals), rounding=ROUND_HALF_EVEN), "f")


def flag(value):
    return "1" if value else "0"


def milliseconds(stamp):
    """Whole milliseconds since 1970 of a time like 2027-01-15T08:00:00.000Z."""
    whole, _, fraction = stamp.rstrip("Z").partition(".")
    seconds = int(datetime.strptime(whole, "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc).timestamp())
    return seconds * 1000 + int((fraction + "000")[:3])


def duration(started, finished):
    """Seconds with one decimal, from whole milliseconds; half a tenth rounds up."""
    tenths = (milliseconds(finished) - milliseconds(started) + 50) // 100
    return ("-" if tenths < 0 else "") + "%d.%d" % divmod(abs(tenths), 10)


def tools(record):
    """What touched the screen during the session, in the order of first use."""
    seen = []
    for sheet in record["sheets"]:
        for tool in sheet["result"]["tools"]:
            if tool not in seen:
                seen.append(tool)
    return " ".join(seen)


def oldest_first(records):
    return sorted(records, key=lambda record: milliseconds(record["startedAt"]))


def session_rows(records):
    rows = [SESSION_COLUMNS]
    for record in oldest_first(records):
        test, settings, summary = record["test"], record["settings"], record["summary"]
        display, environment = record["display"], record["environment"]
        row = [
            record["id"], record["participant"], test["id"], test["version"], test["language"],
            record["startedAt"], record["finishedAt"], duration(record["startedAt"], record["finishedAt"]),
            settings["input"], tools(record), record.get("handUsed") or "", record.get("writingHand") or "",
            str(settings["seed"]), flag(settings["seedFixed"]),
        ]
        for index in range(2):
            if index < len(summary["parts"]):
                part = summary["parts"][index]
                row += [
                    part["id"], flag(part["completed"]), flag(part["timedOut"]), str(part["reached"]),
                    str(part["targets"]), number(part.get("timeLimitSeconds"), 0), number(part.get("totalMs"), 1),
                    str(part["mistakes"]), number(part["interruptedMs"], 1),
                    number(part["trailLength"], 4), str(part["nearTrail"]),
                ]
            else:
                row += [""] * 11
        first_sheet = record["sheets"][0]["sheet"] if record["sheets"] else None
        row += [
            number(summary.get("differenceMs"), 1), number(summary.get("ratio"), 4),
            flag(settings["marksReached"]), flag(settings["soundOnMistake"]), flag(settings["soundOnReached"]),
            flag(settings["vibrationOnMistake"]), flag(settings["resultShown"]), str(settings["countdownSeconds"]),
            number(first_sheet["reachMargin"] if first_sheet else None, 3),
            number(display["sheetWidthPoints"], 1), number(display["sheetHeightPoints"], 1),
            number(display["circleDiameterPoints"], 1),
            number(display.get("sheetWidthMm"), 1), number(display.get("sheetHeightMm"), 1),
            number(display.get("circleDiameterMm"), 1), display.get("densityBasis") or "",
            environment["deviceModel"], environment["system"], environment["systemVersion"],
            number(environment.get("displayHz"), 0), environment["appVersion"], environment["appBuild"],
            number(environment.get("windowWidth"), 1), number(environment.get("windowHeight"), 1),
            number(environment.get("textScale"), 2),
            test.get("fileSHA256") or "", record.get("timePoint") or "",
            str(environment["measurementVersion"]) if environment.get("measurementVersion") is not None else "",
        ]
        rows.append(row)
    return rows


def target_rows(records):
    rows = [TARGET_COLUMNS]
    for record in oldest_first(records):
        test = record["test"]
        for entry in record["sheets"]:
            sheet, reached = entry["sheet"], entry["reachedMs"]
            for index, target in enumerate(sheet["targets"]):
                when = reached[index] if index < len(reached) else None
                if index == 0:
                    before, distance = 0, None
                else:
                    before = reached[index - 1] if index - 1 < len(reached) else None
                    previous = sheet["targets"][index - 1]
                    dx, dy = target["x"] - previous["x"], target["y"] - previous["y"]
                    distance = math.sqrt(dx * dx + dy * dy)
                segment = when - before if when is not None and before is not None else None
                rows.append([
                    record["id"], record["participant"], test["id"], test["version"], test["language"],
                    record["startedAt"], record["settings"]["input"],
                    sheet["partID"], flag(sheet["isPractice"]), str(sheet["sheetIndex"]), sheet["generator"],
                    str(sheet["seed"]), number(sheet["trailLength"], 4), str(sheet["nearTrail"]),
                    str(index + 1), target["label"], number(target["x"], 4), number(target["y"], 4),
                    number(distance, 4), number(when, 1), number(segment, 1),
                    str(sum(1 for mistake in entry["mistakes"] if mistake["expected"] == index)),
                    record.get("timePoint") or "",
                ])
    return rows


def csv(rows):
    """RFC 4180: a field with a comma, a quote or a line break is quoted, and quotes in it doubled."""
    def field(text):
        if any(character in text for character in ',"\n\r'):
            return '"' + text.replace('"', '""') + '"'
        return text
    return "".join(",".join(field(text) for text in row) + "\n" for row in rows)


def main(argv):
    if len(argv) != 3 or argv[1] not in ("sessions", "targets"):
        print(__doc__)
        return 2
    with open(argv[2], encoding="utf-8") as file:
        records = json.load(file)
    rows = session_rows(records) if argv[1] == "sessions" else target_rows(records)
    sys.stdout.buffer.write(csv(rows).encode("utf-8"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
