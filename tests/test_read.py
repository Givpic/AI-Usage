import unittest
from unittest.mock import patch
import tempfile
from pathlib import Path
import read


class UsageTests(unittest.TestCase):
    def test_commands(self):
        for number in range(2, 25):
            self.assertEqual(read.profile_action(str(number)), (str(number), False))
            self.assertEqual(read.profile_action("login" + str(number)), (str(number), True))
        for invalid in ["login0", "login1", "2/../3", "login", "02", "login-2"]:
            with self.assertRaises(ValueError):
                read.profile_action(invalid)

    def test_isolation(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fake = root / ".gemini/bin/agy"
            fake.parent.mkdir(parents=True)
            fake.touch()
            with patch.object(read, "home", root), patch.object(read, "base", root), patch.object(read.subprocess, "run") as run:
                run.return_value.returncode = 1
                for i in ["2", "12"]:
                    read.agy(i)
                    self.assertEqual(run.call_args.kwargs["env"]["HOME"], str(root / ("profile" + i)))
                    read.agy(i, True)
                    self.assertEqual(run.call_args.args[0][-1], root / ("profile" + i) / "Login.command")

    def test_windows(self):
        group = {"label": "Gemini", "buckets": [
            {"id": "FIVE_HOUR", "remaining_fraction": 0.5},
            {"id": "weekly", "remaining_fraction": 0}]}
        self.assertEqual([r["pct"] for r in read.parse({"groups": [group]})["rows"]], [50, 0])
