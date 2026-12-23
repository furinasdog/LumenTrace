"""Publish the exact tested Iris ZIP built from a tagged source tree."""
import argparse
import hashlib
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile

import build


def eligible(version):
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)(?:-[a-z0-9.]+)?", version)
    if not match:
        raise ValueError("Invalid version")
    return tuple(map(int, match.groups())) >= (0, 2, 18)


def write_notices(archive):
    """Make the historical supplement from the exact files delivered in this ZIP."""
    parts = []
    with ZipFile(archive) as pack:
        for name in ("PROVENANCE.md", "LICENSE.Bruneton", "LICENSE.Hoskins", "LICENSE.MIT"):
            parts.append(b"=== " + name.encode("ascii") + b" ===\n\n" + pack.read(name))
    target = archive.with_name("THIRD_PARTY_NOTICES.txt")
    target.write_bytes(b"\n\n".join(parts))
    return target


def main(publish=False):
    version = Path("VERSION").read_text(encoding="ascii").strip()
    if not eligible(version):
        return
    archive = build.build()
    checksum = archive.with_suffix(".zip.sha256")
    expected = hashlib.sha256(archive.read_bytes()).hexdigest()
    if checksum.read_text(encoding="ascii").strip() != f"{expected}  {archive.name}":
        raise ValueError("Unverified archive")
    notices = write_notices(archive)
    if not publish:
        return
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    tag = "v"+version
    notes = Path("CHANGELOG.md").read_text(encoding="utf-8").split("## "+version+"\n",1)
    if len(notes)!=2:
        raise ValueError("Missing release notes")
    text = notes[1].partition("\n## ")[0].strip()
    cmd = ["gh","release","create",tag,str(archive),str(checksum),str(notices),
           "--target",head,"--title","LumenTrace "+version,"--notes",text]
    if "-" in version:
        cmd.append("--prerelease")
    subprocess.run(cmd, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--publish",action="store_true")
    main(parser.parse_args().publish)
