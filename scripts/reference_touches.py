#!/usr/bin/env python3
"""Reference implementation of what a touch means.

It is written apart from any app, from the description in spec.md ("What a
touch means"), and turns the touches of one sheet into what an app answers
to each of them and what a saved session then holds for the sheet. Every
app must give the same, number for number: cases/touch-cases.json holds
sheets with scripted touches and what this reference makes of them.

    python3 reference_touches.py touch-cases.json

prints the file with "gives", "goBack" and "saves" worked out again for
every case, which is how a new case gets them.

Its home is the folder trail-making/reference/ of the shared repository.
"""
import json
import math
import sys

TOOLS = ("finger", "pencil", "pointer", "assistive")
KINDS = ("stop-question", "app-inactive")


def rounded(value):
    """To the nearest whole number, a half away from zero."""
    whole = math.ceil(value) if value < 0 else math.floor(value)
    if abs(value - whole) >= 0.5:
        return whole + (-1.0 if value < 0 else 1.0)
    return float(whole)


def tenth(value):
    """To one decimal, as every saved time is."""
    return rounded(value * 10) / 10


def dist2(a, b):
    dx = a[0] - b[0]
    dy = a[1] - b[1]
    return dx * dx + dy * dy


def trail_length(points):
    total = 0.0
    for i in range(len(points) - 1):
        total += math.sqrt(dist2(points[i], points[i + 1]))
    return total


def entry(centre, radius, a, b):
    """Where along the straight line from a to b (0 at a, 1 at b) it enters
    the circle; nothing when it does not, or when a is already inside."""
    fx = a[0] - centre[0]
    fy = a[1] - centre[1]
    c = fx * fx + fy * fy - radius * radius
    if not c > 0:
        return None
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    aa = dx * dx + dy * dy
    if not aa > 0:
        return None
    half = fx * dx + fy * dy
    discriminant = half * half - aa * c
    if not discriminant >= 0:
        return None
    t = (-half - math.sqrt(discriminant)) / aa
    return t if 0.0 <= t <= 1.0 else None


class Run:
    """One sheet being worked on. Positions are in units of the sheet's
    width; times are in seconds on the clock of the touches."""

    def __init__(self, sheet, how):
        self.circles = [tuple(circle) for circle in sheet["circles"]]
        self.diameter = sheet["circleDiameter"]
        self.radius = self.diameter / 2
        self.reach_radius = self.diameter * (0.5 + (sheet.get("reachMargin") or 0.0))
        self.limit = sheet.get("timeLimitSeconds")
        self.how = how
        self.onset = None
        self.reached = []
        self.mistakes = []
        self.taps = []
        self.path = []
        self.lifts = []
        self.stroke_tools = []
        self.interruptions = []
        self.timed_out = False
        # Drawing: the stroke under way, and what the line may do next.
        self.stroke = 0
        self.last_point = None
        self.last_time = 0.0
        self.attached = False
        self.must_return = False
        self.lift_point = None

    # The state of the sheet

    @property
    def due(self):
        return len(self.reached)

    @property
    def finished(self):
        return len(self.reached) == len(self.circles)

    @property
    def over(self):
        return self.finished or self.timed_out

    @property
    def go_back(self):
        """Drawing: the line has to come back to the last correct circle."""
        if self.how != "draw" or self.due == 0 or self.over:
            return False
        return self.must_return or (self.last_point is not None and not self.attached)

    def ms(self, time):
        return tenth((time - (time if self.onset is None else self.onset)) * 1000)

    def reach(self, time):
        self.reached.append(self.ms(time))
        return "finished" if self.finished else "reached %d" % (len(self.reached) - 1)

    # The margin

    def inside(self, point, index, radius):
        return 0 <= index < len(self.circles) and dist2(self.circles[index], point) <= radius * radius

    def circle(self, point, returning):
        """The circle a point is in. In the margin of the circle that is due,
        or of the one to come back to, it is in that circle."""
        for index in range(len(self.circles)):
            if self.inside(point, index, self.radius):
                return index
        if self.inside(point, self.due, self.reach_radius):
            return self.due
        if returning and self.inside(point, self.due - 1, self.reach_radius):
            return self.due - 1
        return None

    def meeting_radius(self, index):
        return self.reach_radius if index in (self.due, self.due - 1) else self.radius

    # The sheet's time

    def appeared(self, time):
        if self.onset is None:
            self.onset = time

    def limit_passed(self):
        """The app's own clock says the time is up."""
        if self.over:
            return False
        self.timed_out = True
        self.last_point = None
        self.lift_point = None
        self.attached = False
        return True

    def runs_out(self, time):
        if self.limit is None or self.onset is None:
            return False
        if not time - self.onset >= self.limit:
            return False
        return self.limit_passed()

    def interrupted(self, kind, start, end):
        if self.onset is None:
            return
        begin = max(0.0, self.ms(start))
        finish = self.ms(end)
        if self.finished and self.reached:
            finish = min(finish, self.reached[-1])
        elif self.timed_out and self.limit is not None:
            finish = min(finish, float(self.limit) * 1000)
        if not finish > begin:
            return
        self.interruptions.append({"kind": kind, "fromMs": begin, "toMs": finish})

    # Tapping

    def tap(self, point, time, tool="finger"):
        if self.how != "tap" or self.over:
            return "none"
        if self.onset is None:
            self.onset = time
        if self.runs_out(time):
            return "timeRanOut"
        hit = self.circle(point, returning=False)
        tap = {"ms": self.ms(time), "x": point[0], "y": point[1], "tool": tool}
        if hit is not None:
            tap["target"] = hit
        self.taps.append(tap)
        if hit is None or hit < self.due:
            return "none"
        if hit == self.due:
            return self.reach(time)
        self.mistakes.append({"ms": self.ms(time), "target": hit, "expected": self.due})
        return "mistake %d" % hit

    # Drawing

    def down(self, point, time, tool="finger"):
        if self.how != "draw" or self.over:
            return "none"
        if self.onset is None:
            self.onset = time
        if self.runs_out(time):
            return "timeRanOut"
        self.stroke += 1
        self.stroke_tools.append(tool)
        self.path.append({"stroke": self.stroke, "ms": self.ms(time), "x": point[0], "y": point[1]})
        self.last_point = point
        self.last_time = time
        hit = self.circle(point, returning=True)
        if self.due == 0:
            self.attached = True
        elif hit == self.due - 1:
            self.attached = True
            self.must_return = False
        elif not self.must_return and self.lift_point is not None and \
                dist2(self.lift_point, point) <= self.diameter * self.diameter:
            self.attached = True
        else:
            self.attached = False
        self.lift_point = None
        if not self.attached or self.must_return:
            return "detached"
        if hit is None:
            return "none"
        return self.enter(hit, time)

    def move(self, point, time):
        start = self.last_point
        if self.how != "draw" or self.over or start is None:
            return []
        if self.runs_out(time):
            return ["timeRanOut"]
        self.path.append({"stroke": self.stroke, "ms": self.ms(time), "x": point[0], "y": point[1]})
        start_time = self.last_time
        self.last_point = point
        self.last_time = time
        # The line is followed from one circle met to the next, because
        # reaching a circle changes which circle is met at its margin.
        given = []
        here = start
        here_time = start_time
        met = set()
        while not self.finished:
            first_t = 0.0
            first = -1
            for index, centre in enumerate(self.circles):
                if index in met:
                    continue
                t = entry(centre, self.meeting_radius(index), here, point)
                if t is None:
                    continue
                if first < 0 or t < first_t:
                    first_t = t
                    first = index
            if first < 0:
                break
            met.add(first)
            moment = here_time + first_t * (time - here_time)
            here = (here[0] + first_t * (point[0] - here[0]), here[1] + first_t * (point[1] - here[1]))
            here_time = moment
            if self.due > 0 and first == self.due - 1:
                # Back in the last correct circle: the line may go on.
                self.attached = True
                self.must_return = False
                continue
            if not self.attached or self.must_return:
                continue
            outcome = self.enter(first, moment)
            if outcome != "none":
                given.append(outcome)
        return given

    def up(self, time):
        point = self.last_point
        if self.how != "draw" or point is None:
            return
        if self.due > 0 and not self.over:
            self.lifts.append(self.ms(time))
        self.lift_point = point if self.attached and not self.must_return else None
        self.last_point = None
        self.attached = False

    def enter(self, index, time):
        if index == self.due:
            return self.reach(time)
        if index < self.due:
            return "none"
        self.mistakes.append({"ms": self.ms(time), "target": index, "expected": self.due})
        if self.due > 0:
            self.must_return = True
        return "mistake %d" % index

    # What is saved

    def result(self):
        first = self.reached[0] if self.reached else None
        last = self.reached[-1] if self.finished and self.reached else None
        used = self.stroke_tools if self.how == "draw" else [tap["tool"] for tap in self.taps]
        tools = []
        for tool in used:
            if tool not in tools:
                tools.append(tool)
        # The length of the interruptions put together.
        together = 0.0
        covered = -math.inf
        for interruption in sorted(self.interruptions, key=lambda one: one["fromMs"]):
            if not interruption["toMs"] > covered:
                continue
            together += interruption["toMs"] - max(interruption["fromMs"], covered)
            covered = interruption["toMs"]
        result = {
            "completed": self.finished, "timedOut": self.timed_out, "reached": len(self.reached),
            "mistakes": len(self.mistakes), "lifts": len(self.lifts),
            "misses": sum(1 for tap in self.taps if "target" not in tap),
            "interruptions": len(self.interruptions), "interruptedMs": tenth(together),
            "trailLength": trail_length(self.circles), "tools": tools,
        }
        if last is not None:
            result["totalMs"] = last
        if first is not None:
            result["firstTargetMs"] = first
        if last is not None and first is not None:
            result["fromFirstMs"] = tenth(last - first)
        if self.how == "draw":
            length = 0.0
            for a, b in zip(self.path, self.path[1:]):
                if a["stroke"] == b["stroke"]:
                    length += math.sqrt(dist2((a["x"], a["y"]), (b["x"], b["y"])))
            result["pathLength"] = length
        return result

    def saves(self):
        return {
            "result": self.result(), "reachedMs": list(self.reached), "mistakes": list(self.mistakes),
            "liftsMs": list(self.lifts), "taps": list(self.taps), "interruptions": list(self.interruptions),
            "path": list(self.path), "strokeTools": list(self.stroke_tools),
        }


def play(case):
    """A case with what the reference gives: for each event its "gives" (and
    "goBack" when the sheet is drawn on), and for the sheet its "saves"."""
    run = Run(case["sheet"], case["input"])
    events = []
    for event in case["events"]:
        event = {key: value for key, value in event.items() if key not in ("gives", "goBack")}
        if "appeared" in event:
            run.appeared(event["appeared"])
        elif "tap" in event:
            event["gives"] = run.tap(tuple(event["tap"]), event["at"], event.get("tool", "finger"))
        elif "down" in event:
            event["gives"] = run.down(tuple(event["down"]), event["at"], event.get("tool", "finger"))
        elif "move" in event:
            event["gives"] = run.move(tuple(event["move"]), event["at"])
        elif "up" in event:
            run.up(event["up"])
        elif "interrupted" in event:
            run.interrupted(event["interrupted"], event["from"], event["to"])
        elif "limitPassed" in event:
            event["gives"] = "timeRanOut" if run.limit_passed() else "none"
        else:
            raise ValueError("an event this reference does not know: %r" % (event,))
        if case["input"] == "draw":
            event["goBack"] = run.go_back
        events.append(event)
    played = {key: value for key, value in case.items() if key not in ("events", "saves")}
    played["events"] = events
    played["saves"] = run.saves()
    return played


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    with open(argv[1], encoding="utf-8") as file:
        document = json.load(file)
    document["cases"] = [play(case) for case in document["cases"]]
    json.dump(document, sys.stdout, indent=1, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
