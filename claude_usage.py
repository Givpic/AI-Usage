"""Read the built-in /usage screen without sending a model prompt."""
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import pty
import pwd
import re
import select
import struct
import subprocess
import termios
import time
from zoneinfo import ZoneInfo

ANSI = re.compile(r"\x1b\][^\x07]*\x07|\x1b\[[0-?]*[ -/]*[@-~]")
WINDOW = re.compile(
    r"(Current session|Current week\s*\(all models\))\s*"
    r"(\d{1,3})\s*%\s*used\s*Resets\s*"
    r"(?:(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s*(\d{1,2})\s*(?:at\s*)?)?"
    r"(\d{1,2})(?::(\d\d))?\s*(am|pm)\s*\(([^()]+)\)", re.I)


def parse(text, now):
    plain = ANSI.sub(" ", text)
    plain = re.sub(r"[^a-zA-Z0-9_+:%()/.-]+", " ", plain)
    rows = [None, None]
    for label, used, month, day, hour, minute, half, zone in WINDOW.findall(plain):
        idx = int("week" in label.lower())
        if int(used) > 100:
            continue
        try:
            local = dt.datetime.fromtimestamp(now, ZoneInfo(zone.strip()))
            end = local.replace(hour=int(hour) % 12 + (12 if half.lower() == "pm" else 0),
                                minute=int(minute or 0), second=0, microsecond=0)
            if month:
                number = dt.datetime.strptime(month.title(), "%b").month
                end = end.replace(month=number, day=int(day), year=local.year + int(number < local.month))
            elif end <= local:
                end += dt.timedelta(days=1)
            if not 0 < end.timestamp() - now <= (604860 if idx else 18060):
                continue
            rows[idx] = {"pct": 100 - int(used), "reset": end.timestamp()}
        except (ValueError, KeyError):
            continue
    if all(rows):
        return {"rows": rows, "at": now, "source": "live"}


def query(home, binary):
    # Never accept a trust prompt. Only use an already approved local directory.
    config = json.loads((home / ".claude.json").read_text())
    folders = [Path(p) for p, v in config.get("projects", {}).items()
               if v.get("hasTrustDialogAccepted") is True and home in Path(p).parents]
    cwd = next((p for p in sorted(folders, key=lambda x: len(x.parts))
                if p.is_dir() and p.resolve() == p), None)
    if not cwd:
        return None
    env = dict(HOME=str(home), USER=pwd.getpwuid(os.getuid()).pw_name,
               TERM="xterm-256color", PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin",
               DISABLE_AUTOUPDATER="1", LANG="en_US.UTF-8")
    master, slave = pty.openpty()
    proc = None
    try:
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 48, 140, 0, 0))
        proc = subprocess.Popen([binary, "--safe-mode", "--strict-mcp-config", "--tools", ""],
                                cwd=cwd, env=env, stdin=slave, stdout=slave, stderr=slave,
                                start_new_session=True)
        started = time.monotonic()
        phase = 0
        buf = bytearray()
        while proc.poll() is None and time.monotonic() - started < 16 and len(buf) < 1048576:
            if select.select([master], [], [], .15)[0]:
                chunk = os.read(master, 65536)
                if not chunk:
                    break
                buf.extend(chunk)
                if b"\033[6n" in chunk:
                    os.write(master, b"\033[1;1R")
            if b"trust this folder" in buf or b"Quick safety check" in buf:
                break
            if phase == 0 and b"Safe" in buf and time.monotonic() - started >= 2:
                os.write(master, b"/usage")
                typed = time.monotonic()
                phase = 1
            elif phase == 1 and time.monotonic() - typed >= .5 and b"usage" in buf:
                os.write(master, b"\r")
                phase = 2
            elif phase == 2:
                result = parse(buf.decode(errors="replace"), time.time())
                if result:
                    return result
    finally:
        if proc is not None and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=.6)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
        os.close(master)
        os.close(slave)
