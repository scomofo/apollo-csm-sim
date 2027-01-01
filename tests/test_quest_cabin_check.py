"""Synthetic evidence exercises the reader. None of these fixtures is a hardware result."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from tools import quest_cabin_check as gate


def stretch(where, start_s, seconds=300, hz=72, dropped=0):
    return dict(where=where, start_us=start_s * 1_000_000, end_us=(start_s + seconds) * 1_000_000,
                count=hz * seconds, dropped=dropped, worst_us=22_000 if dropped else -(-1_000_000 // hz),
                budget_ms=1000 / hz, refresh_hz=hz, focused=True, rate=1.0)


def sample(targets):
    return dict(format_version=2, platform="Android", device_model="Quest 3", rig="xr", xr_runtime="OpenXR",
                time_source="monotonic_usec", clean_stop=True, focus_seen=True, session_begun_after_s=0.1,
                elapsed_us=950_000_000, pacing_stretches=[stretch("csm:lunar_orbit", 1, dropped=216),
                                                         stretch("lm:lunar_descent", 340, hz=90)],
                panel_touches=[dict(panel=panel, seat=seat, vehicle="csm", channel=min(channels),
                                    count=1, xr_count=1, first_at_s=12.5)
                               for panel, (seat, channels) in targets.items()])


class QuestEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.targets = gate.reach_targets()
        self.record = sample(self.targets)

    def rows(self):
        return {name: ok for name, ok, _ in gate.evaluate(self.record, self.targets)}

    def test_five_minutes_and_exactly_one_percent_qualify(self):
        self.assertEqual(self.rows(), {"Q2": True, "Q3": True, "R7": True})
        self.record["pacing_stretches"][0]["dropped"] += 1
        self.assertEqual(self.rows(), {"Q2": False, "Q3": True, "R7": True})

    def test_missing_cabin_and_separate_fragments_cannot_qualify(self):
        self.record["pacing_stretches"] = [stretch("csm:lunar_orbit", 1, 200), stretch("csm:lunar_orbit", 202, 200)]
        self.assertEqual(self.rows(), {"Q2": False, "Q3": False, "R7": True})
        self.record["pacing_stretches"] = [stretch("lm:lunar_descent", 1, 299)]
        self.assertFalse(self.rows()["Q3"])

    def test_longest_stretch_is_used_with_its_original_refresh(self):
        self.record["pacing_stretches"].append(stretch("csm:lunar_orbit", 641, 301, 90, 300))
        self.assertFalse(self.rows()["Q2"])
        self.record["pacing_stretches"][-1] = stretch("csm:lunar_orbit", 641, 300, 90, 300)
        self.assertTrue(self.rows()["Q2"], "equal durations retain the earlier 72 Hz sample")

    def test_legacy_desktop_and_incomplete_runs_are_invalid(self):
        for field, value in [("format_version", 1), ("rig", "desktop"), ("platform", "Linux"),
                             ("device_model", "Quest 2"), ("xr_runtime", "FakeOpenXR"),
                             ("focus_seen", False), ("clean_stop", False), ("elapsed_us", 1000),
                             ("panel_touches", None), ("pacing_stretches", None)]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                gate.evaluate(dict(self.record, **{field: value}), self.targets)

    def test_missing_or_impossible_pacing_is_invalid(self):
        for field, value in [("count", 5), ("count", True), ("worst_us", 9999), ("worst_us", 1_000_000),
                             ("dropped", 30000), ("dropped", -1), ("focused", False), ("rate", 10),
                             ("refresh_hz", 0), ("budget_ms", 11.1), ("budget_ms", float("nan")),
                             ("end_us", 400_000_000), ("where", "lm:lunar_orbit")]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                evidence = sample(self.targets)
                evidence["pacing_stretches"][0][field] = value
                gate.evaluate(evidence, self.targets)
        for field in self.record["pacing_stretches"][0]:
            with self.subTest(missing=field), self.assertRaises(ValueError):
                evidence = sample(self.targets)
                del evidence["pacing_stretches"][0][field]
                gate.evaluate(evidence, self.targets)

    def test_touches_need_the_correct_couch_vehicle_channel_and_xr(self):
        self.assertEqual(len(self.targets), 11)
        self.assertEqual(self.targets["MDC13"][0], "CDR")
        self.assertEqual(self.targets["MDC12"][0], "CMP")
        touches = self.record["panel_touches"]
        original = touches[0]
        touches.append(touches[-1])
        for change in [dict(seat="LEB"), dict(vehicle="lm"), dict(channel=touches[-1]["channel"]), dict(xr_count=0)]:
            with self.subTest(change=change):
                touches[0] = dict(original, **change)
                self.assertFalse(self.rows()["R7"])

    def test_cli_exit_codes_for_valid_failure_and_missing_evidence(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "quest.json"
            for change, expected in [({}, 0), ({"pacing_stretches": []}, 1), ({"format_version": 1}, 2)]:
                path.write_text(json.dumps(dict(self.record, **change)), encoding="utf-8")
                with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    self.assertEqual(gate.main([str(path)]), expected)
            path.write_text("{", encoding="utf-8")
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(gate.main([str(path)]), 2)


if __name__ == "__main__":
    unittest.main()
