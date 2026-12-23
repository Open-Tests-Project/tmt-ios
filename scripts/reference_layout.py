#!/usr/bin/env python3
"""Reference implementation of the sheet generator "untangle-2".

It is written independently of the Swift code in TMTCore, from the description
in TMTCore/README.md, and produces the test vectors that the Swift generator
must reproduce exactly (Tests/TMTCoreTests/Resources/layout-vectors.json).
Another client (Android, web) should pass the same vectors.

Only +, -, *, / and comparisons on IEEE 754 doubles are used, so the result is
the same on every platform.

    python3 scripts/reference_layout.py vectors > layout-vectors.json
    python3 scripts/reference_layout.py svg SEED COUNT ASPECT DIAMETER [FROM TO] > sheet.svg
    python3 scripts/reference_layout.py survey SHEETS COUNT ASPECT DIAMETER [FROM TO]

"survey" makes many sheets and prints how long their trails are and how many
circles lie near them: the figures a test file's trailLength band is chosen
from (see TMTCore/README.md).
"""
import json
import math
import sys

MASK = (1 << 64) - 1


class SplitMix64:
    def __init__(self, seed):
        self.state = seed & MASK

    def next(self):
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
        return z ^ (z >> 31)

    def unit(self):
        """A double in [0, 1) from the top 53 bits."""
        return (self.next() >> 11) * (1.0 / 9007199254740992.0)


def sheet_seed(seed, sheet):
    """The generator seed of one sheet of a session (sheet counts from 0)."""
    mixed = (seed & MASK) ^ (((sheet + 1) * 0xD6E8FEB86659FD93) & MASK)
    return SplitMix64(mixed).next()


MAX_THROWS = 4000    # random points tried for one sheet's circles
MAX_ATTEMPTS = 20000  # whole sheets tried before giving up
MAX_CROWDED = 50     # attempts in a row whose circles could not even be placed


def dist2(a, b):
    dx = a[0] - b[0]
    dy = a[1] - b[1]
    return dx * dx + dy * dy


def point_segment_dist2(p, a, b):
    abx = b[0] - a[0]
    aby = b[1] - a[1]
    length2 = abx * abx + aby * aby
    t = ((p[0] - a[0]) * abx + (p[1] - a[1]) * aby) / length2
    if t < 0.0:
        t = 0.0
    elif t > 1.0:
        t = 1.0
    qx = a[0] + t * abx
    qy = a[1] + t * aby
    dx = p[0] - qx
    dy = p[1] - qy
    return dx * dx + dy * dy


def cross(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def segments_cross(a, b, c, d):
    d1 = cross(a, b, c)
    d2 = cross(a, b, d)
    d3 = cross(c, d, a)
    d4 = cross(c, d, b)
    return ((d1 > 0.0 and d2 < 0.0) or (d1 < 0.0 and d2 > 0.0)) and \
           ((d3 > 0.0 and d4 < 0.0) or (d3 < 0.0 and d4 > 0.0))


def trail_length(points):
    """The straight lines from the first circle to the last, added in order."""
    total = 0.0
    for i in range(len(points) - 1):
        total += math.sqrt(dist2(points[i], points[i + 1]))
    return total


NEAR_DIAMETERS = 1.5  # "near the trail": centre within this many diameters of a line


def near_trail(points, diameter):
    """How many times a circle lies near a line it does not belong to: for
    every line of the trail, the circles other than its two ends whose centre
    is within one and a half diameters of it, added over the lines."""
    near2 = (NEAR_DIAMETERS * diameter) * (NEAR_DIAMETERS * diameter)
    total = 0
    for i in range(len(points) - 1):
        for k in range(len(points)):
            if k != i and k != i + 1 and \
                    point_segment_dist2(points[k], points[i], points[i + 1]) < near2:
                total += 1
    return total


def generate(seed, count, aspect, diameter, length_from=None, length_to=None):
    """Returns (points, attempts). Points are (x, y) in units of the sheet's
    width: x in 0...1, y in 0...1/aspect. The trail visits them in order.
    With length_from and length_to, only a sheet whose trail length is
    between them (both included) is accepted."""
    rng = SplitMix64(seed)
    height = 1.0 / aspect
    radius = diameter / 2.0
    margin = radius + 0.02
    spacing2 = (3.0 * radius) * (3.0 * radius)
    clearance2 = (1.5 * radius) * (1.5 * radius)
    span_x = 1.0 - 2.0 * margin
    span_y = height - 2.0 * margin
    per_quarter = count // 8
    if count < 2 or span_x <= 0.0 or span_y <= 0.0:
        raise ValueError("the circles do not fit the sheet")

    crowded = 0
    for attempt in range(1, MAX_ATTEMPTS + 1):
        # 1. Throw the circles: random points, each kept when it is far enough
        #    from those already kept. The order of keeping is the first trail.
        points = []
        throws = 0
        while len(points) < count and throws < MAX_THROWS:
            throws += 1
            x = margin + rng.unit() * span_x
            y = margin + rng.unit() * span_y
            p = (x, y)
            far = True
            for q in points:
                if dist2(p, q) < spacing2:
                    far = False
                    break
            if far:
                points.append(p)
        if len(points) < count:
            crowded += 1
            if crowded == MAX_CROWDED:
                break
            continue
        crowded = 0

        # 2. The circles spread over the sheet: each quarter holds its share.
        quarters = [0, 0, 0, 0]
        for p in points:
            quarters[(1 if p[0] >= 0.5 else 0) + (2 if p[1] >= height / 2.0 else 0)] += 1
        if min(quarters) < per_quarter:
            continue

        # 3. Untangle: while two lines of the trail cross, reverse the stretch
        #    between them. Every reversal makes the trail shorter, so this ends.
        changed = True
        while changed:
            changed = False
            for i in range(count - 1):
                for j in range(i + 2, count - 1):
                    if segments_cross(points[i], points[i + 1], points[j], points[j + 1]):
                        lo = i + 1
                        hi = j
                        while lo < hi:
                            points[lo], points[hi] = points[hi], points[lo]
                            lo += 1
                            hi -= 1
                        changed = True

        # 4. Every line keeps clear of the circles it does not join.
        clear = True
        for i in range(count - 1):
            for k in range(count):
                if k != i and k != i + 1 and \
                        point_segment_dist2(points[k], points[i], points[i + 1]) < clearance2:
                    clear = False
                    break
            if not clear:
                break
        if not clear:
            continue

        # 5. The trail is as long as the test asks.
        if length_from is not None:
            length = trail_length(points)
            if length < length_from or length > length_to:
                continue
        return points, attempt
    raise ValueError("no sheet found")


def svg(points, aspect, diameter, labels=None):
    height = 1.0 / aspect
    r = diameter / 2.0
    out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 %.4f" width="450" height="%d">' % (height, round(450 * height)),
           '<rect width="1" height="%.4f" fill="white" stroke="#999" stroke-width="0.004"/>' % height]
    path = " ".join("%.4f,%.4f" % p for p in points)
    out.append('<polyline points="%s" fill="none" stroke="#9cc" stroke-width="0.006"/>' % path)
    for i, p in enumerate(points):
        out.append('<circle cx="%.4f" cy="%.4f" r="%.4f" fill="white" stroke="black" stroke-width="0.005"/>' % (p[0], p[1], r))
        label = labels[i] if labels else str(i + 1)
        out.append('<text x="%.4f" y="%.4f" font-size="%.4f" text-anchor="middle" font-family="Helvetica">%s</text>' % (p[0], p[1] + r * 0.35, r, label))
    out.append("</svg>")
    return "\n".join(out)


def vectors():
    cases = []
    for seed, sheet, count, aspect, diameter, band in [
        (1, 0, 8, 0.75, 0.1, None), (1, 1, 25, 0.75, 0.1, None), (1, 2, 8, 0.75, 0.1, None),
        (1, 3, 25, 0.75, 0.1, None), (0, 0, 25, 0.75, 0.1, None), (99, 0, 2, 0.75, 0.1, None),
        (7, 1, 25, 0.6, 0.11, None), (7, 1, 25, 1.3333333333333333, 0.07, None), (12345, 1, 30, 0.75, 0.09, None),
        # The bundled test: 25 circles, trail between 5.95 and 6.25.
        (1, 1, 25, 0.75, 0.1, (5.95, 6.25)), (1, 3, 25, 0.75, 0.1, (5.95, 6.25)),
        (2026, 1, 25, 0.75, 0.1, (5.95, 6.25)), (4294967295, 3, 25, 0.75, 0.1, (5.95, 6.25)),
        # The bundled short form: 13 larger circles on a narrow sheet.
        (1, 0, 6, 0.55, 0.19, None), (1, 1, 13, 0.55, 0.19, (4.71, 4.95)), (1, 3, 13, 0.55, 0.19, (4.71, 4.95)),
        (2026, 3, 13, 0.55, 0.19, (4.71, 4.95)),
    ]:
        generator_seed = sheet_seed(seed, sheet)
        if band:
            points, attempts = generate(generator_seed, count, aspect, diameter, band[0], band[1])
        else:
            points, attempts = generate(generator_seed, count, aspect, diameter)
        case = {
            "seed": seed, "sheet": sheet, "generatorSeed": str(generator_seed),
            "count": count, "aspectRatio": aspect, "circleDiameter": diameter,
        }
        if band:
            case["trailLengthFrom"] = band[0]
            case["trailLengthTo"] = band[1]
        case.update({
            "attempts": attempts,
            "trailLength": trail_length(points),
            "nearTrail": near_trail(points, diameter),
            "points": [{"x": p[0], "y": p[1]} for p in points],
        })
        cases.append(case)
    return {
        "description": "Sheets of the generator untangle-2, computed by scripts/reference_layout.py. "
                       "Coordinates and lengths are doubles printed with enough digits to read back exactly.",
        "generator": "untangle-2",
        "cases": cases,
    }


def survey(sheets, count, aspect, diameter, length_from=None, length_to=None):
    """Makes `sheets` sheets (session seeds 0, 1, 2 ..., sheet 1) and prints
    what a trailLength band is chosen from."""
    lengths, near, attempts = [], [], []
    for seed in range(sheets):
        points, tried = generate(sheet_seed(seed, 1), count, aspect, diameter, length_from, length_to)
        lengths.append(trail_length(points))
        near.append(near_trail(points, diameter))
        attempts.append(tried)
    lengths.sort()
    near.sort()

    def at(values, share):
        return values[min(len(values) - 1, int(share * len(values)))]

    mean = sum(lengths) / len(lengths)
    sd = math.sqrt(sum((x - mean) * (x - mean) for x in lengths) / (len(lengths) - 1)) if len(lengths) > 1 else 0.0
    print("%d sheets of %d circles, aspect ratio %s, circle diameter %s%s" % (
        sheets, count, aspect, diameter,
        "" if length_from is None else ", trail length %s to %s" % (length_from, length_to)))
    print("trail length (sheet widths): mean %.3f, standard deviation %.3f (%.1f%% of the mean)" % (mean, sd, 100.0 * sd / mean))
    print("  5%%: %.3f   25%%: %.3f   median: %.3f   75%%: %.3f   95%%: %.3f" % (
        at(lengths, 0.05), at(lengths, 0.25), at(lengths, 0.5), at(lengths, 0.75), at(lengths, 0.95)))
    median = at(lengths, 0.5)
    for width in (0.02, 0.025, 0.05):
        inside = sum(1 for x in lengths if median * (1.0 - width) <= x <= median * (1.0 + width))
        print("  within %.1f%% of the median (%.2f to %.2f): %.0f%% of the sheets" % (
            100.0 * width, median * (1.0 - width), median * (1.0 + width), 100.0 * inside / len(lengths)))
    print("circles near the trail: mean %.1f, 5%%: %d, median: %d, 95%%: %d" % (
        sum(near) / len(near), at(near, 0.05), at(near, 0.5), at(near, 0.95)))
    print("sheets tried for one that is kept: mean %.0f, most %d (limit %d)" % (
        sum(attempts) / len(attempts), max(attempts), MAX_ATTEMPTS))


if __name__ == "__main__":
    if sys.argv[1] == "vectors":
        print(json.dumps(vectors(), indent=1))
    elif sys.argv[1] == "svg":
        seed, count, aspect, diameter = int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5])
        band = [float(v) for v in sys.argv[6:8]] if len(sys.argv) >= 8 else [None, None]
        points, attempts = generate(sheet_seed(seed, 1), count, aspect, diameter, band[0], band[1])
        sys.stderr.write("attempts: %d, trail length: %.4f, near the trail: %d\n" % (
            attempts, trail_length(points), near_trail(points, diameter)))
        print(svg(points, aspect, diameter))
    elif sys.argv[1] == "survey":
        band = [float(v) for v in sys.argv[6:8]] if len(sys.argv) >= 8 else [None, None]
        survey(int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5]), band[0], band[1])
