"""A key for every test area. It changes when a file that reaches the area changes.

    python tools/area_keys.py <godot version>     the output of godot --version

Prints one "<area> <key>" line per area, for the files as they are on disk, committed or not. Which file reaches which
area is the picker's decision (affected_areas.py). This tool stores nothing and skips nothing.
"""

import hashlib
import subprocess
import sys

from affected_areas import ROOT, AreaFiles, areas_of, runs_sweeps


def _git(root, *args, stdin=None):
    return subprocess.run(["git", "-C", str(root), *args], input=stdin, check=True, capture_output=True,
                          encoding="utf-8").stdout


def _blobs(root):
    """The git blob id of every file on disk that git does not ignore. A deleted file is absent."""
    listed = _git(root, "ls-files", "-z", "--cached", "--others", "--exclude-standard").split("\0")
    # A name that ends in "/" is another repository inside this one.
    paths = sorted({path for path in listed if path and not path.endswith("/") and (root / path).exists()})
    # Hashes the contents instead of reading the index, which can miss an edit (assume-unchanged).
    ids = _git(root, "hash-object", "--stdin-paths", stdin="".join(f"{path}\n" for path in paths)).split()
    return dict(zip(paths, ids, strict=True))


def area_keys(godot_version, root=ROOT):
    """The key of every area of the runner."""
    if not godot_version.strip():
        raise ValueError("the Godot version is empty")
    tests = AreaFiles(root)
    sweeps = {file.stem.removeprefix("test_") for file in root.glob("tests/sweeps/test_*.gd")}
    keys = {area: hashlib.sha256(godot_version.strip().encode()) for area in tests.areas}
    for path, blob in _blobs(root).items():
        reached = areas_of(path, tests)
        if reached is None:
            reached = tests.areas
        elif runs_sweeps([path]):
            # The entry of a script names no sweep, but the picker's second rule says that the sweeps load it.
            reached = reached | sweeps
        for area in reached & tests.areas:
            keys[area].update(f"\0{path}\0{blob}".encode())
    return {area: key.hexdigest() for area, key in sorted(keys.items())}


def main(argv):
    if len(argv) != 1:
        sys.exit(__doc__)
    for area, key in area_keys(argv[0]).items():
        print(area, key)


if __name__ == "__main__":
    main(sys.argv[1:])
