"""Unit tests for scripts/check_factory_queue.py."""

from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent.parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import check_factory_queue as cfq  # noqa: E402


class TestCheckFactoryQueue(unittest.TestCase):
    def test_extract_linked_pr_issues_from_body_and_branch(self) -> None:
        prs = [
            {
                "number": 72,
                "headRefName": "feat/48-nakama-godot",
                "body": "Implements device auth.\n\nCloses #48",
            },
            {
                "number": 75,
                "headRefName": "fix/66-sim-view",
                "body": "No closing keyword here",
            },
            {
                "number": 76,
                "headRefName": "chore/docs-cleanup",
                "body": "Fixes #99 and resolves #100",
            },
        ]
        self.assertEqual(cfq.extract_linked_pr_issues(prs), {48, 66, 99, 100})

    def test_implement_filters_assigned_linked_and_blocked(self) -> None:
        issues = [
            # Eligible: unassigned, unblocked (blocker #47 is closed)
            {
                "number": 66,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "ready-for-agent"}],
            },
            # Ineligible: already has open PR #72
            {
                "number": 48,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "ready-for-agent"}],
            },
            # Ineligible: assigned to human
            {
                "number": 50,
                "state": "OPEN",
                "assignees": [{"login": "brebory"}],
                "labels": [{"name": "ready-for-agent"}],
            },
            # Ineligible: blocked by open issue #66
            {
                "number": 51,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "ready-for-agent"}],
            },
            # Ineligible: wrong label
            {
                "number": 62,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "wayfinder:grilling"}],
            },
        ]
        open_prs = [
            {
                "number": 72,
                "headRefName": "feat/48-nakama-godot",
                "body": "Closes #48",
            }
        ]
        blockers_by_issue = {
            66: [{"number": 47, "state": "closed"}],
            51: [{"number": 66, "state": "open"}],
        }

        eligible = cfq.find_eligible_issues(
            "implement",
            issues,
            open_prs,
            lambda n: blockers_by_issue.get(n, []),
        )
        self.assertEqual(eligible, [66])

    def test_wayfinding_matches_actionable_labels_and_skips_maps_and_assigned(self) -> None:
        issues = [
            {
                "number": 11,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "wayfinder:map"}],
            },
            {
                "number": 14,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "wayfinder:prototype"}],
            },
            {
                "number": 29,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "wayfinder:research"}],
            },
            {
                "number": 59,
                "state": "OPEN",
                "assignees": [{"login": "brebory"}],
                "labels": [{"name": "wayfinder:grilling"}],
            },
            {
                "number": 61,
                "state": "OPEN",
                "assignees": [],
                "labels": [{"name": "wayfinder:grilling"}],
            },
        ]
        blockers_by_issue = {
            14: [{"number": 12, "state": "open"}],
            29: [],
            61: [{"number": 60, "state": "closed"}],
        }

        eligible = cfq.find_eligible_issues(
            "wayfinding",
            issues,
            [],
            lambda n: blockers_by_issue.get(n, []),
        )
        self.assertEqual(eligible, [29, 61])

    def test_main_writes_false_on_empty_queue(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            out_file = Path(tmpdir) / "github_output.txt"
            with (
                mock.patch.dict(os.environ, {"GITHUB_OUTPUT": str(out_file)}),
                mock.patch.object(cfq, "_fetch_open_issues_by_labels", return_value=[]),
                mock.patch.object(cfq, "_fetch_open_prs", return_value=[]),
            ):
                rc = cfq.main(["--automation", "implement", "--repo", "snackpackgames/ansible"])
            self.assertEqual(rc, 0)
            content = out_file.read_text(encoding="utf-8")
            self.assertIn("has_work=false\n", content)
            self.assertIn("eligible_count=0\n", content)

    def test_main_fails_open_on_api_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            out_file = Path(tmpdir) / "github_output.txt"
            with (
                mock.patch.dict(os.environ, {"GITHUB_OUTPUT": str(out_file)}),
                mock.patch.object(
                    cfq,
                    "_fetch_open_issues_by_labels",
                    side_effect=RuntimeError("HTTP 503"),
                ),
            ):
                rc = cfq.main(["--automation", "wayfinding", "--repo", "snackpackgames/ansible"])
            self.assertEqual(rc, 0)
            content = out_file.read_text(encoding="utf-8")
            self.assertIn("has_work=true\n", content)


if __name__ == "__main__":
    unittest.main()
