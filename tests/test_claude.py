import unittest
import claude_usage
from datetime import datetime


class ClaudeUsage(unittest.TestCase):
    def test_rollover(self):
        now = datetime.fromisoformat("2026-12-31T21:33:00+09:00").timestamp()
        screen = ("Current session 0% used Resets 1:30am (Asia/Seoul) "
                  "Current week (all models) 100% used Resets Jan 3 at 12pm (Asia/Seoul)")
        result = claude_usage.parse(screen, now)
        self.assertEqual([r["pct"] for r in result["rows"]], [100, 0])
        for row, expected in zip(result["rows"], ["2027-01-01T01:30:00+09:00", "2027-01-03T12:00:00+09:00"]):
            self.assertEqual(row["reset"], datetime.fromisoformat(expected).timestamp())
        self.assertIsNone(claude_usage.parse(screen.replace("100%", "101%"), now))
        self.assertIsNone(claude_usage.parse("Please sign in", now))
