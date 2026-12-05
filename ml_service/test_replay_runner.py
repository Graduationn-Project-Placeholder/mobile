"""Tests for the replay runner. Standard library only:
python -m unittest discover -s ml_service
"""
import io
import json
import os
import tempfile
import unittest
import urllib.error
from datetime import datetime, timezone
from unittest import mock

import replay_runner as rr

NOW = datetime(2027, 3, 1, 12, 0, 0, tzinfo=timezone.utc)


def write_csv(text: str) -> str:
    f = tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, encoding="utf-8", newline="")
    f.write(text)
    f.close()
    return f.name


class ShiftRows(unittest.TestCase):
    def test_newest_row_lands_at_now_and_spacing_is_kept(self):
        rows = [
            {"recorded_at": "2025-06-01T10:00:08Z", "active_power_w": "2150"},
            {"recorded_at": "2025-06-01T10:00:00Z", "active_power_w": "150"},
            {"recorded_at": "2025-06-01T10:00:16+03:00", "active_power_w": "150"},
        ]
        out = rr.shift_rows(rows, NOW)
        # The +03:00 row is the oldest (07:00:16 UTC), so it comes first.
        self.assertEqual([r["recorded_at"] for r in out],
                         ["2027-03-01T09:00:08Z", "2027-03-01T11:59:52Z", "2027-03-01T12:00:00Z"])
        self.assertEqual([r["active_power_w"] for r in out], [150.0, 150.0, 2150.0])

    def test_empty_optional_values_are_left_out(self):
        rows = [{"recorded_at": "2025-06-01T10:00:00Z", "active_power_w": "500", "voltage_v": "231",
                 "power_factor": "", "reactive_power_var": " ", "max_power_w": "650"}]
        self.assertEqual(rr.shift_rows(rows, NOW), [{
            "recorded_at": "2027-03-01T12:00:00Z", "active_power_w": 500.0, "max_power_w": 650.0, "voltage_v": 231.0,
        }])

    def test_a_time_without_a_zone_is_refused(self):
        with self.assertRaises(ValueError):
            rr.shift_rows([{"recorded_at": "2025-06-01T10:00:00", "active_power_w": "1"}], NOW)


class Replay(unittest.TestCase):
    def test_uploads_of_60_rows_paced_under_the_rate_limit(self):
        lines = ["recorded_at,active_power_w"] + [
            f"2025-06-01T10:{i * 8 // 60:02d}:{i * 8 % 60:02d}Z,150" for i in range(130)]
        path = write_csv("\n".join(lines) + "\n")
        self.addCleanup(os.unlink, path)
        sent, sleeps = [], []
        n = rr.replay_csv(path, "http://ingest", "ew_key", now=NOW, post=lambda req: sent.append(req) or "{}",
                          sleep=sleeps.append)
        self.assertEqual(n, 3)
        self.assertEqual([len(json.loads(r.data)["readings"]) for r in sent], [60, 60, 10])
        self.assertEqual(sleeps, [rr.UPLOAD_GAP_S, rr.UPLOAD_GAP_S])
        self.assertLess(60 / rr.UPLOAD_GAP_S, 15)
        self.assertEqual(sent[0].get_header("Authorization"), "Bearer ew_key")
        self.assertEqual(sent[0].get_method(), "POST")

    def test_an_empty_file_sends_nothing(self):
        path = write_csv("recorded_at,active_power_w\n")
        self.addCleanup(os.unlink, path)
        self.assertEqual(rr.replay_csv(path, "http://ingest", "k", now=NOW, post=self.fail), 0)


class Retry(unittest.TestCase):
    def _error(self, code, retry_after=None):
        headers = {"Retry-After": retry_after} if retry_after else {}
        return urllib.error.HTTPError("http://ingest", code, "x", headers, io.BytesIO(b""))

    def test_429_and_5xx_are_retried_then_succeed(self):
        ok = mock.MagicMock()
        ok.__enter__.return_value.read.return_value = b'{"accepted": 1}'
        calls = [self._error(429, "3"), self._error(503), ok]
        with mock.patch("urllib.request.urlopen", side_effect=calls), mock.patch("time.sleep") as slept:
            self.assertEqual(rr._post_with_retry(mock.sentinel.req), '{"accepted": 1}')
        self.assertEqual([c.args[0] for c in slept.call_args_list], [3.0, 4.0])

    def test_401_is_not_retried(self):
        with mock.patch("urllib.request.urlopen", side_effect=[self._error(401)]), mock.patch("time.sleep"):
            with self.assertRaises(urllib.error.HTTPError):
                rr._post_with_retry(mock.sentinel.req)

    def test_gives_up_after_five_tries(self):
        errors = [self._error(500) for _ in range(rr.MAX_RETRIES)]
        with mock.patch("urllib.request.urlopen", side_effect=errors) as opened, mock.patch("time.sleep"):
            with self.assertRaises(urllib.error.HTTPError):
                rr._post_with_retry(mock.sentinel.req)
        self.assertEqual(opened.call_count, rr.MAX_RETRIES)


if __name__ == "__main__":
    unittest.main()
