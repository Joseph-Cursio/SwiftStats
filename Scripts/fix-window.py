#!/usr/bin/env python3
"""Write a labelled repository's fix-label window as a fixture.

Reads Tests/Fixtures/FixLabels/<name>.json (written by label-sample.py) and
lists every commit in its window, the commits label-sample.py sampled from:
the same `git log <commit> --no-merges --since=<windowStart> -- <pathspec>`,
with the pathspec `<packagePath>/*.swift` (`*.swift` for a package at the
top level), in git's default order. It writes
Tests/Fixtures/FixLabels/<name>.window.json:

    {"commit", "windowStart", "packagePath", "about",
     "commits": [{"commit", "time", "subject", "body", "swiftFiles"}]}

- time: the committer time in seconds since 1970 (git's %ct).
- subject and body: git's %s and %b, as SwiftStats' history walk reads them
  (GitHistoryWalk): the body keeps its trailers and the line break ending its
  last line (a GitHub squash merge's message can end without one), and is
  empty for a subject-only message. A subject or body that isn't UTF-8 is read
  as Latin-1, as the walk reads it.
- swiftFiles: the files the commit changed that match the pathspec, a rename
  counting once, by whichever of its paths the pathspec keeps. The walk diffs
  the whole package directory and counts a change by its new path (its old
  path for a deletion), so the two can differ: a rename of Foo.swift to
  Foo.md counts 1 here, as a deletion, and 0 in the walk. With
  SWIFTSTATS_LABEL_REPOS=1, LabelFixtureTests checks each count against the
  walk. This approximates history's sweep count, which counts only files
  some target compiles (history.bulk_files).

LabelFixtureTests pins the counts and the labelled commits without git; with
SWIFTSTATS_LABEL_REPOS=1 it also checks every commit against the walk. Only
git log runs in the repository, read-only (--no-optional-locks). Usage:

    Scripts/fix-window.py <name> <repo>

for example `Scripts/fix-window.py SwiftProjectLintRules ~/xcode_projects/SwiftProjectLint`.
"""

import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIX_LABELS = os.path.join(ROOT, "Tests", "Fixtures", "FixLabels")
# The first field of each commit in git's output, whose fields end in NUL. A
# message can hold the same text, so it is looked for only after the fields a
# message is in.
COMMIT_START = re.compile(rb"\x01[0-9a-f]{40}")
# Hash, time, subject, body and the empty field ending the format.
FIELDS_BEFORE_FILES = 5
ABOUT = ("Every commit in the fix-label window of {name}.json, as Scripts/fix-window.py lists it: "
         "git log <commit> --no-merges --since=<windowStart> -- {pathspec}. swiftFiles counts the "
         "changed files matching that pathspec, an approximation of history's sweep count, which "
         "counts only files some target compiles.")


def decoded(data):
    """The text of one field, read as the history walk reads it."""
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        return data.decode("latin-1")


def window(repo, labels):
    package_path = labels["packagePath"]
    pathspec = f"{package_path}/*.swift" if package_path else "*.swift"
    # The selection is label-sample.py's; the rest pins what a user's git
    # configuration could change, as the history walk does.
    arguments = [
        "git", "--no-optional-locks", "-c", "core.quotepath=off", "-c", "diff.renames=true",
        "log", labels["commit"], "--no-merges", f"--since={labels['windowStart']}",
        "-M", "-l100000", "--no-relative", "--name-only", "-z", "--no-show-signature", "--no-color",
        "--no-mailmap", "--no-ext-diff", "--no-textconv",
        "--format=%x01%H%x00%ct%x00%s%x00%b%x00", "--", pathspec,
    ]
    output = subprocess.run(arguments, cwd=repo, check=True, capture_output=True).stdout
    commits = []
    rest = output.split(b"\0")[:-1]
    while rest:
        start, rest = rest[:FIELDS_BEFORE_FILES], rest[FIELDS_BEFORE_FILES:]
        if len(start) < FIELDS_BEFORE_FILES or not COMMIT_START.fullmatch(start[0]):
            sys.exit(f"unexpected git output: {start!r}")
        count = next((index for index, field in enumerate(rest) if COMMIT_START.fullmatch(field)), len(rest))
        names, rest = rest[:count], rest[count:]
        fields = [decoded(field) for field in start]
        # The first file name follows the format's line break.
        files = [decoded(name).removeprefix("\n") for name in names]
        commits.append({
            "commit": fields[0][1:], "time": int(fields[1]), "subject": fields[2], "body": fields[3],
            "swiftFiles": len([name for name in files if name]),
        })
    return pathspec, commits


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    name, repo = sys.argv[1:]
    with open(os.path.join(FIX_LABELS, f"{name}.json")) as handle:
        labels = json.load(handle)
    pathspec, commits = window(repo, labels)
    expected = labels["windowCommitsTouchingSwift"]
    if len(commits) != expected:
        sys.exit(f"{name}: the window holds {len(commits)} commits, but {name}.json counted {expected}")
    missing = {item["commit"] for item in labels["commits"]} - {item["commit"] for item in commits}
    if missing:
        sys.exit(f"{name}: labelled commits missing from the window: {sorted(missing)}")
    path = os.path.join(FIX_LABELS, f"{name}.window.json")
    with open(path, "w") as handle:
        json.dump({
            "commit": labels["commit"], "windowStart": labels["windowStart"],
            "packagePath": labels["packagePath"], "about": ABOUT.format(name=name, pathspec=pathspec),
            "commits": commits,
        }, handle, indent=2, sort_keys=True)
        handle.write("\n")
    print(f"wrote {os.path.relpath(path, ROOT)}: {len(commits)} commits")


if __name__ == "__main__":
    main()
