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
    return subprocess.run(["git", "-C", str(root), *args], input=stdin, check=True, stdout=subprocess.PIPE,
                          encoding="utf-8").stdout


def _blobs(root, tests):
    """The git blob id of every file that git does not ignore, as it is on disk. A deleted file is absent."""
    blobs, on_disk = {}, set()
    for entry in _git(root, "ls-files", "-z", "-t", "--stage").split("\0")[:-1]:
        info, path = entry.split("\t", 1)
        tag, _mode, blob, _stage = info.split()
        if (root / path).exists():
            on_disk.add(path)
        elif tag == "S":  # left out by a sparse checkout, not deleted
            blobs[path] = blob
    for path in _git(root, "ls-files", "-z", "--others", "--exclude-standard").split("\0")[:-1]:
        if not path.endswith("/"):
            on_disk.add(path)
        elif areas_of(path, tests) != set():
            raise ValueError(f"{path} is another git repository, so its files have no blob id here; move or ignore it")
    # Hashes the contents instead of reading the index, which can miss an edit (assume-unchanged).
    paths = sorted(on_disk)
    ids = _git(root, "hash-object", "--stdin-paths", stdin="".join(f"{path}\n" for path in paths)).split()
    blobs.update(zip(paths, ids, strict=True))
    return blobs


def area_keys(godot_version, root=ROOT):
    """The key of every area of the runner."""
    if not godot_version.strip():
        raise ValueError("the Godot version is empty")
    tests = AreaFiles(root)
    sweeps = {file.stem.removeprefix("test_") for file in root.glob("tests/sweeps/test_*.gd")}
    keys = {area: hashlib.sha256(godot_version.strip().encode()) for area in tests.areas}
    for path, blob in sorted(_blobs(root, tests).items()):
        reached = areas_of(path, tests)
        if reached is None:
            reached = tests.areas
        elif runs_sweeps([path], root):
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
