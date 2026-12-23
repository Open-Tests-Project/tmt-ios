#!/usr/bin/env python3
"""Keep an app's copies of the shared files the same as the shared repository.

An app has to hold its own copy of a test file, a vector or a scenario,
because they are built into it. The copies are taken from one commit of the
shared repository, never edited in the app, and shared.json in the app's top
folder records the commit, where each file goes, and its SHA-256.

    python3 scripts/shared_files.py check
    python3 scripts/shared_files.py update [COMMIT]

check   Every copy has the recorded hash. When the shared repository is
        found, the hashes are also compared with the recorded commit, and a
        note says whether newer commits changed any of these files. Exit
        code 1 when something does not match.
update  Take every file from COMMIT of the shared repository (default: its
        HEAD), write the copies and record the commit and the hashes.

The shared repository is looked for next to the app, in the folder
shared.json names; --shared PATH gives another place. A change to a shared
file is made and committed there first, then brought here with "update".

This script is itself a shared file: its home is scripts/shared_files.py in
the shared repository.
"""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
LOCK = APP / "shared.json"


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def git(shared, *args):
    return subprocess.run(["git", "-C", str(shared), *args], capture_output=True)


def at_commit(shared, commit, path):
    """The bytes of one file in one commit, or None when it is not there."""
    result = git(shared, "show", f"{commit}:{path}")
    return result.stdout if result.returncode == 0 else None


def has_commit(shared, commit):
    return git(shared, "cat-file", "-e", f"{commit}^{{commit}}").returncode == 0


def check(lock, shared):
    problems = 0
    for entry in lock["files"]:
        here = APP / entry["to"]
        if not here.is_file():
            print(f"missing        {entry['to']}")
            problems += 1
        elif sha256(here.read_bytes()) != entry["sha256"]:
            print(f"changed here   {entry['to']}  (edit {entry['from']} in the shared repository instead)")
            problems += 1

    commit = lock["commit"]
    if not (shared / ".git").exists():
        print(f"The shared repository is not at {shared}: compared with the recorded hashes only.")
    elif not has_commit(shared, commit):
        print(f"The shared repository at {shared} has no commit {commit[:7]}.")
        problems += 1
    else:
        for entry in lock["files"]:
            data = at_commit(shared, commit, entry["from"])
            if data is None:
                print(f"not in {commit[:7]}  {entry['from']}")
                problems += 1
            elif sha256(data) != entry["sha256"]:
                print(f"wrong hash     {entry['from']}  (shared.json does not match commit {commit[:7]})")
                problems += 1
        paths = [entry["from"] for entry in lock["files"]]
        newer = git(shared, "diff", "--name-only", commit, "HEAD", "--", *paths).stdout.decode().split()
        if newer:
            print(f"Note: the shared repository has changed {len(newer)} of these files since {commit[:7]}: "
                  + ", ".join(newer))

    total = len(lock["files"])
    if problems:
        print(f"{problems} problem(s) in {total} shared files")
        return 1
    print(f"{total} shared files are those of {lock['repository']} at {commit[:7]}")
    return 0


def update(lock, shared, wanted):
    if not (shared / ".git").exists():
        print(f"The shared repository is not at {shared}.")
        return 1
    resolved = git(shared, "rev-parse", "--verify", f"{wanted}^{{commit}}")
    if resolved.returncode != 0:
        print(f"No commit {wanted} in {shared}.")
        return 1
    commit = resolved.stdout.decode().strip()

    contents = []
    for entry in lock["files"]:
        data = at_commit(shared, commit, entry["from"])
        if data is None:
            print(f"{entry['from']} is not in commit {commit[:7]}: nothing was written.")
            return 1
        contents.append(data)

    written = 0
    for entry, data in zip(lock["files"], contents):
        here = APP / entry["to"]
        if not here.is_file() or here.read_bytes() != data:
            here.parent.mkdir(parents=True, exist_ok=True)
            here.write_bytes(data)
            written += 1
            print(f"written  {entry['to']}")
        entry["sha256"] = sha256(data)
    lock["commit"] = commit
    LOCK.write_text(json.dumps(lock, indent=2) + "\n", encoding="utf-8")
    print(f"{written} of {len(lock['files'])} files written; shared.json records {lock['repository']} at {commit[:7]}")
    return 0


def main(argv):
    args = argv[1:]
    shared = None
    if "--shared" in args:
        at = args.index("--shared")
        if at + 1 >= len(args):
            print(__doc__)
            return 2
        shared = Path(args[at + 1]).resolve()
        del args[at:at + 2]
    if not args or args[0] not in ("check", "update") or len(args) > (2 if args[0] == "update" else 1):
        print(__doc__)
        return 2

    lock = json.loads(LOCK.read_text(encoding="utf-8"))
    if shared is None:
        shared = (APP / ".." / lock["repository"]).resolve()
    if args[0] == "check":
        return check(lock, shared)
    return update(lock, shared, args[1] if len(args) > 1 else "HEAD")


if __name__ == "__main__":
    sys.exit(main(sys.argv))
