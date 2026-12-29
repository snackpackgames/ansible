import io
import os
import sys
import tempfile
import unittest
import urllib.error
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import check_gemini_budget as budget  # noqa: E402
import pr_triage_judge as judge  # noqa: E402

# Body returned in the scheduled run of 2026-12-29.
CAP_BODY = (
    '{"error":{"message":"Your project has exceeded its monthly spending cap. Please go to '
    'AI Studio at https://aistudio.google.com/spend to manage your project spend cap.",'
    '"code":"too_many_requests"}}'
)
RATE_LIMIT_BODY = '{"error":{"message":"Rate limit exceeded.","code":"too_many_requests"}}'


def http_error(status, body):
    return urllib.error.HTTPError("https://example.test", status, "", {}, io.BytesIO(body.encode()))


class BudgetCheckTest(unittest.TestCase):
    def run_main(self, side_effect):
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, "out")
            env = {"GEMINI_API_KEY": "k", "GITHUB_OUTPUT": out,
                   "GITHUB_STEP_SUMMARY": os.path.join(tmp, "summary")}
            with mock.patch.dict(os.environ, env), \
                    mock.patch("urllib.request.urlopen", side_effect=side_effect), \
                    mock.patch("sys.stdout", new_callable=io.StringIO) as stdout:
                self.assertEqual(budget.main(), 0)
            with open(out, encoding="utf-8") as handle:
                return handle.read(), stdout.getvalue()

    def test_spending_cap_skips_with_warning(self):
        output, stdout = self.run_main(http_error(429, CAP_BODY))
        self.assertEqual(output, "available=false\n")
        self.assertIn("::warning", stdout)

    def test_success_and_other_errors_let_the_run_proceed(self):
        for effect in (
            [mock.MagicMock()],
            http_error(429, RATE_LIMIT_BODY),
            http_error(403, "spending cap"),
            urllib.error.URLError("down"),
            TimeoutError("slow"),
        ):
            with self.subTest(effect=effect):
                output, _ = self.run_main(effect)
                self.assertEqual(output, "available=true\n")


class TriageSpendingCapTest(unittest.TestCase):
    def process(self, status, body):
        pr = {"number": 7, "title": "t", "body": "", "head": {"sha": "abc"},
              "labels": [{"name": judge.LOW_RISK_LABEL}]}
        entry = {"number": 7, "rule": "PASS", "head_sha": "abc", "reason": "ok"}
        with mock.patch.object(judge, "gh_json", return_value=pr), \
                mock.patch.object(judge, "find_existing_triage_comment", return_value=None), \
                mock.patch.object(judge, "gh_api", return_value="diff") as gh_api, \
                mock.patch("urllib.request.urlopen", side_effect=http_error(status, body)):
            result = judge.process_entry(entry, "o/r", "k", "m")
        writes = [(c.kwargs["method"], c.args[0]) for c in gh_api.call_args_list if "method" in c.kwargs]
        return result, writes

    def test_cap_defers_and_only_clears_stale_label(self):
        result, writes = self.process(429, CAP_BODY)
        self.assertEqual(result["verdict"], "DEFERRED")
        self.assertEqual(writes, [("DELETE", "repos/o/r/issues/7/labels/merge%3Alow-risk")])

    def test_ordinary_rate_limit_still_fails_closed(self):
        result, writes = self.process(429, RATE_LIMIT_BODY)
        self.assertEqual((result["verdict"], result["rule"]), ("merge:high-risk", "E0"))
        self.assertIn(("POST", "repos/o/r/issues/7/comments"), writes)


if __name__ == "__main__":
    unittest.main()
