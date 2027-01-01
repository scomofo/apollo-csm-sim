#!/usr/bin/env python3
"""Check Q2, Q3 and R7 evidence from one Quest run. No headset is needed to read the JSON."""
import argparse
import csv
import json
import math
from pathlib import Path
import sys

COCKPIT = Path(__file__).resolve().parents[1] / "data" / "cockpit"
VIEWS = {"Q2": "csm:lunar_orbit", "Q3": "lm:lunar_descent"}
REQUIRED_US = 300_000_000
GAP_US = 1_000_000
DROP_FACTOR = 1.5
MAX_DROPPED_PCT = 1.0


def table(path):
    with path.open(encoding="utf-8-sig", newline="") as fp:
        yield from csv.DictReader(line for line in fp if line.strip() and not line.startswith("#"))


def reach_targets():
    """Use the same panel assignments and installed controls as the APK."""
    targets = {}
    for row in table(COCKPIT / "quest_reach.csv"):
        panel, seat = row["panel"], row["seat"]
        if not panel or panel in targets or seat not in ("CDR", "CMP", "LMP"):
            raise ValueError(f"invalid panel assignment {row}")
        targets[panel] = (seat, set())
    if not targets:
        raise ValueError("no panels in quest_reach.csv")
    for path in COCKPIT.glob("*controls.csv"):
        for row in table(path):
            if (row["panel"] in targets and row["status"] != "placeholder"
                    and row["type"] in ("toggle", "rotary", "pushbutton", "breaker")
                    and row["channel"].startswith("ctl.")):
                targets[row["panel"]][1].add(row["channel"])
    for panel, (_, channels) in targets.items():
        if not channels:
            raise ValueError(f"{panel} has no installed controls in data/cockpit")
    return targets


def number(row, key, *, integer=False, minimum=0):
    value = row.get(key)
    if (type(value) not in (int, float) or not math.isfinite(value)
            or value < minimum or (integer and not isinstance(value, int))):
        raise ValueError(f"missing or invalid {key}")
    return value


def check_device(record):
    if not isinstance(record, dict) or record.get("format_version") != 2:
        raise ValueError("need a version 2 headset JSON record, legacy frame totals cannot show continuity")
    for field, expected in (("platform", "Android"), ("rig", "xr"), ("xr_runtime", "OpenXR"),
                            ("time_source", "monotonic_usec")):
        if record.get(field) != expected:
            raise ValueError(f"expected {field}={expected}, got {record.get(field)!r}")
    if record.get("device_model") not in ("Quest 3", "Meta Quest 3"):
        raise ValueError("missing or unsupported Quest 3 device_model")
    if record.get("focus_seen") is not True or record.get("clean_stop") is not True:
        raise ValueError("missing focused session or clean stop")
    elapsed = number(record, "elapsed_us", integer=True, minimum=1)
    if number(record, "session_begun_after_s") * 1e6 > elapsed:
        raise ValueError("session begins after the record ends")
    return elapsed


def check_stretch(stretch, previous_end, elapsed):
    if not isinstance(stretch, dict) or stretch.get("where") not in VIEWS.values():
        raise ValueError("unknown vehicle or phase")
    if number(stretch, "rate") != 1 or stretch.get("focused") is not True:
        raise ValueError("stretch requires uninterrupted focus at 1x")
    start = number(stretch, "start_us", integer=True)
    end = number(stretch, "end_us", integer=True)
    if not previous_end <= start < end <= elapsed:
        raise ValueError("overlap, reversed clock or stretch outside the run")
    hz = number(stretch, "refresh_hz")
    if hz <= 0 or not math.isclose(number(stretch, "budget_ms"), 1000 / hz, rel_tol=1e-6):
        raise ValueError("refresh_hz and budget_ms disagree")
    count = number(stretch, "count", integer=True, minimum=1)
    dropped = number(stretch, "dropped", integer=True)
    worst = number(stretch, "worst_us", integer=True, minimum=1)
    limit = math.floor(DROP_FACTOR * 1_000_000 / hz)
    if worst >= GAP_US or dropped > count or (worst > limit) != bool(dropped):
        raise ValueError("inconsistent dropped count, worst frame or one-second gap")
    # Bound the elapsed time possible for these counts. A handful of good
    # frames with a claimed five-minute timestamp span cannot qualify.
    maximum = dropped * worst + (count - dropped) * min(worst, limit)
    minimum = worst + max(0, dropped - 1) * (limit + 1) + count - max(dropped, 1)
    if not minimum <= end - start <= maximum:
        raise ValueError("duration inconsistent with count, drops and worst frame")
    return end - start


def pacing(record, elapsed):
    stretches = record.get("pacing_stretches")
    if not isinstance(stretches, list):
        raise ValueError("missing pacing_stretches")
    # The longest single stretch wins. Equal durations retain the first,
    # exactly as in VrAcceptanceRecorder._budget_note().
    best = {}
    previous_end = round(record["session_begun_after_s"] * 1e6)
    for i, stretch in enumerate(stretches):
        try:
            duration = check_stretch(stretch, previous_end, elapsed)
        except ValueError as exc:
            raise ValueError(f"pacing_stretches[{i}] {exc}") from exc
        previous_end = stretch["end_us"]
        where = stretch["where"]
        if where not in best or duration > best[where][0]:
            best[where] = duration, stretch
    for row, where in VIEWS.items():
        if where not in best:
            yield row, False, f"{where} has no qualifying XR frames"
            continue
        duration, sample = best[where]
        drops = 100 * sample["dropped"] / sample["count"]
        ok = duration >= REQUIRED_US and drops <= MAX_DROPPED_PCT
        yield row, ok, (f"{where} {duration / 1e6:.6f}/300 s at {sample['refresh_hz']:g} Hz, "
                        f"budget {sample['budget_ms']:.3f} ms, worst {sample['worst_us'] / 1000:.3f} ms, "
                        f"{sample['dropped']}/{sample['count']} over 1.5× ({drops:.4f}%, limit 1%)")


def reach(record, targets):
    touches = record.get("panel_touches")
    if not isinstance(touches, list):
        raise ValueError("missing panel_touches")
    reached = set()
    for event in touches:
        if not isinstance(event, dict) or not all(isinstance(event.get(key), str)
                                                 for key in ("panel", "vehicle", "seat", "channel")):
            raise ValueError("invalid panel touch")
        xr_count = number(event, "xr_count", integer=True)
        if xr_count > number(event, "count", integer=True, minimum=1):
            raise ValueError("XR touches exceed total touches")
        panel = event["panel"]
        if panel not in targets or event["vehicle"] != "csm" or not xr_count:
            continue
        seat, channels = targets[panel]
        if event["seat"] == seat and event["channel"] in channels:
            reached.add(panel)
    missing = [f"{seat}/{panel}" for panel, (seat, _) in targets.items() if panel not in reached]
    note = f"{len(reached)}/{len(targets)} panels touched from the assigned couch"
    return "R7", not missing, note + (". Missing " + ", ".join(missing) if missing else "")


def evaluate(record, targets):
    elapsed = check_device(record)
    return [*pacing(record, elapsed), reach(record, targets)]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("record", type=Path, help="one version 2 JSON record from user://vr_acceptance")
    args = parser.parse_args(argv)
    try:
        record = json.loads(args.record.read_text(encoding="utf-8-sig"))
        results = evaluate(record, reach_targets())
    except (OSError, ValueError, OverflowError, KeyError, csv.Error) as exc:
        print(f"Invalid or incomplete evidence – {exc}", file=sys.stderr)
        return 2
    for row, ok, note in results:
        print(f"{row} {'PASS' if ok else 'FAIL'}  {note}")
    print("Measured rows only. Confirm hardware, comfort, visibility and interaction in the headset checklist.")
    return 0 if all(ok for _, ok, _ in results) else 1


if __name__ == "__main__":
    sys.exit(main())
