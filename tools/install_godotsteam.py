#!/usr/bin/env python3
"""Put the pinned GodotSteam plug-in in addons/godotsteam, for Steam invites (#603).

The game runs without it, so it stays out of git. Run this once, then import the project again.
Only the Windows and Linux libraries are kept: Linux is what CI exports the Windows build with.
"""
from __future__ import annotations

import hashlib
import io
import pathlib
import urllib.request
import zipfile

VERSION = "4.24"
URL = (
    "https://codeberg.org/godotsteam/godotsteam/releases/download/"
    f"v{VERSION}-gde/godotsteam-{VERSION}-gdextension-plugin-4.4.zip"
)
SHA256 = "d4358888959a03f4df0c71aafbcdca8f34b8cb9d4522aa5c8454f0e9e3debbf7"
ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = "addons/godotsteam/"
KEPT = (ADDON + "godotsteam.gdextension", ADDON + "license.md", ADDON + "win64/", ADDON + "linux64/")
TIMEOUT_SECONDS = 120


def main() -> None:
    with urllib.request.urlopen(URL, timeout=TIMEOUT_SECONDS) as response:
        data = response.read()
    found = hashlib.sha256(data).hexdigest()
    if found != SHA256:
        raise SystemExit(f"GodotSteam {VERSION} has SHA-256 {found}, expected {SHA256}")
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        names = [n for n in archive.namelist() if n.startswith(KEPT) and not n.endswith("/")]
        archive.extractall(ROOT, names)
    print(f"GodotSteam {VERSION}: {len(names)} files in {ADDON}")


if __name__ == "__main__":
    main()
