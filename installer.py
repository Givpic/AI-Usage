"""Pinned Apple Silicon releases. Install only after the user clicks Install."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

# URL, SHA-256, archive member (None for a standalone binary), installed name
RELEASES = {
    "higgs": ("https://github.com/higgsfield-ai/cli/releases/download/v1.2.3/hf_1.2.3_darwin_arm64.tar.gz",
              "613d83b9288abdec08b85e0da984df62faf550e391976c7fe4468d5aa34daeae", "hf", "higgsfield"),
    "agy": ("https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.30-6546581994995712/darwin-arm/cli_mac_arm64.tar.gz",
            "c211043dbfdc7883dd93be668cddb0677fb95ddfeaeb5a14a732016c8755bb5e", "antigravity", "agy"),
    "claude": ("https://downloads.claude.ai/claude-code-releases/2.1.332/darwin-arm64/claude",
               "5b8214f8f082f3187420b27b4063b9b4f4d9412cd66ea436d6d1966ad582700f", None, "claude"),
    "codex": ("https://github.com/openai/codex/releases/download/rust-v0.177.4/codex-package-aarch64-apple-darwin.tar.gz",
              "3bde8796924a26ba7a424aca76c739634bad495517d605b712dbf0a1c565c32c", "bin/codex", "codex"),
}


def location(base, name):
    _, digest, _, binary = RELEASES[name]
    return base / "tools" / (name + "-" + digest[:12]) / "bin" / binary


def verify(path, digest):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda: f.read(1024 * 1024), b""):
            h.update(b)
    if h.hexdigest() != digest:
        raise ValueError("checksum")


def stage(name, source, dest):
    _, digest, member, binary = RELEASES[name]
    verify(source, digest)
    (dest / "bin").mkdir(parents=True)
    target = dest / "bin" / binary
    if member is None:
        shutil.copyfile(source, target)
    else:
        with tarfile.open(source, "r:gz") as archive:
            for item in archive:
                if item.isdir() or (name != "codex" and item.name != member):
                    continue
                path = Path(item.name)
                if not item.isfile() or path.is_absolute() or ".." in path.parts:
                    raise ValueError("archive")
                out = dest / path if name == "codex" else target
                out.parent.mkdir(parents=True, exist_ok=True)
                with archive.extractfile(item) as src, out.open("xb") as f:
                    shutil.copyfileobj(src, f)
                out.chmod(0o700 if item.mode & 0o111 else 0o600)
    target.chmod(0o700)


def install(base, name):
    url = RELEASES[name][0]
    target = location(base, name)
    root = base / "tools"
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if target.is_file():
        return
    with tempfile.TemporaryDirectory(dir=root) as temp:
        path = Path(temp)
        subprocess.run(["/usr/bin/curl", "-q", "-fsSL", "--proto", "=https",
                        "--proto-redir", "=https", "--max-time", "300",
                        "--max-filesize", "536870912", "-o", path / "download", url],
                       check=True, timeout=310)
        stage(name, path / "download", path / "ready")
        if not target.exists():
            os.rename(path / "ready", target.parent.parent)
