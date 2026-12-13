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
                run.return_value.stderr = b"not signed in"
                run.return_value.stdout = b""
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

    def test_credit_balance(self):
        self.assertEqual(read.higgs_balance({"data": {"credits_exact": "0.25"}}), "0.25")
        self.assertEqual(read.higgs_balance({"credits": 0}), "0")
        self.assertIsNone(read.higgs_balance({"credits_per_month": 400}))
        for mode in ["bad:read:3", "codex:open:1", "claude:open:../2"]:
            with self.assertRaises(ValueError):
                read.service_action(mode)

    def test_provider_profiles(self):
        import json
        import subprocess
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            tools = root / ".local/bin"
            tools.mkdir(parents=True)
            for exe in ["codex", "claude", "higgsfield"]:
                (tools / exe).touch()
            with patch.object(read, "home", root), patch.object(read, "base", root):
                with patch.object(read.subprocess, "run") as run:
                    for kind in ["claude", "codex", "higgs"]:
                        read.service_action(kind + ":open:12")
                        cmd = root / "profile12" / kind / "Start.command"
                        self.assertEqual(run.call_args.args[0][-1], cmd)
                        self.assertIn(str(cmd.parent), cmd.read_text())
                    run.return_value.returncode = 0
                    run.return_value.stdout = b'[{"credits": 55, "is_selected": false}]'
                    self.assertIn("55", read.service_action("higgs:read:12")["msg"])
                for kind in ["claude", "codex", "higgs"]:
                    subprocess.run(["/bin/zsh", "-n", root / "profile12" / kind / "Start.command"], check=True)
                script = root / "profile12/claude/capture.py"
                subprocess.run(["/usr/bin/python3", "-I", script, "capture"],
                               input=b'{"rate_limits":{"five_hour":{"used_percentage":22}}}', check=True)
                self.assertEqual(read.service_action("claude:read:12")["rows"][0]["pct"], 78)
                self.assertNotIn("rows", read.service_action("claude:read:13"))
                path = root / "profile12/codex/.codex/sessions/2026/12/13"
                path.mkdir(parents=True)
                event = {"timestamp": 1234, "payload": {"rate_limits": {"primary": {"window_minutes": 300, "used_percent": 23}}}}
                (path / "sample.jsonl").write_text(json.dumps(event))
                self.assertEqual(read.service_action("codex:read:12")["rows"][0]["pct"], 77)
                self.assertNotIn("rows", read.service_action("codex:read:13"))

    def test_auth_errors(self):
        from subprocess import CompletedProcess
        for message, expected in [(b"not signed in", "required"), (b"Session expired", "expired"), (b"401", "expired"),
                                  (b"No workspace selected", "workspace"), (b"connection timed out", None)]:
            result = read.auth_error(CompletedProcess([], 1, b"", message))
            self.assertEqual(result.get("auth"), expected)

    def test_private_cli_install(self):
        import installer
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for name in installer.RELEASES:
                self.assertTrue(installer.location(root, name).is_relative_to(root))
                bad = root / "bad"
                bad.write_bytes(b"invalid release")
                with self.assertRaises(ValueError):
                    installer.stage(name, bad, root / name)
                self.assertFalse((root / name).exists())

    def test_keychain_restriction(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            fake = root / ".gemini/bin/agy"
            fake.parent.mkdir(parents=True)
            fake.touch()
            with patch.object(read, "home", root), patch.object(read, "base", root), patch.object(read.subprocess, "run") as run:
                run.return_value.returncode = 0
                run.return_value.stdout = b'{"groups":[]}'
                read.agy("2")
                for call in run.call_args_list:
                    self.assertEqual(call.args[0][0], "/usr/bin/sandbox-exec")
                    self.assertIn('deny process-exec (literal "/usr/bin/security")', call.args[0][2])
                read.agy("2", True)
                self.assertIn("/usr/bin/sandbox-exec", (root / "profile2/Login.command").read_text())

    def test_workspace_resolution(self):
        only = {"is_selected": False, "credits": 0.0}
        self.assertEqual(read.workspace_report([only])["msg"], "남은 크레딧  0")
        self.assertEqual(read.workspace_report([only, only])["auth"], "workspace")
        other = {"is_selected": True, "credits": 21.75}
        self.assertIn("21.75", read.workspace_report([only, other])["msg"])
        self.assertNotIn("at", read.workspace_report([]))
        self.assertIn("12.06", read.workspace_report([{"credits": 12.05999999}])["msg"])
        self.assertNotIn("at", read.workspace_report([{}]))
