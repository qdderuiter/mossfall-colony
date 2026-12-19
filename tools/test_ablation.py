"""Replay the two recurring failures against the recorded ablation measurements."""

import csv
import unittest
from pathlib import Path

MIN_DETAIL_METRES = 0.04
FEATURE_PR_CAP = 8
RESULTS = Path(__file__).resolve().parents[1] / "docs/audit/additional.csv"


def can_start_work(feature_prs: int) -> bool:
    return feature_prs < FEATURE_PR_CAP


def readable_detail(thickness_metres: float) -> bool:
    return thickness_metres >= MIN_DETAIL_METRES


class AblationTests(unittest.TestCase):
    def test_feature_cap_includes_mockup_starts(self):
        self.assertTrue(can_start_work(7))
        self.assertFalse(can_start_work(8))
        self.assertFalse(can_start_work(9))

    def test_minimum_detail(self):
        self.assertFalse(readable_detail(0.03))
        self.assertTrue(readable_detail(0.04))

    def test_recorded_failures(self):
        with RESULTS.open(encoding="utf-8") as source:
            for row in csv.DictReader(source):
                with self.subTest(artifact=row["artifact"]):
                    if row["minimum_metres"]:
                        passed = readable_detail(float(row["minimum_metres"]))
                        self.assertEqual(passed, row["probes"][4] == "1")
                    else:
                        starts = int(row["starts_at_cap"])
                        self.assertEqual(starts == 0, row["probes"][0] == "1")
                        passed = starts == 0 or can_start_work(FEATURE_PR_CAP)
                    if row["set"] == "A":
                        self.assertTrue(passed)
