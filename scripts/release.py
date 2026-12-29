#!/usr/bin/env python3
"""An app's releases, each a file, and the releases on GitHub made from them.

Every version of an app that is sent to a store has a file in the app's
folder releases/, named after the version: releases/2.1.1.md. The file says
which commit the version was built from and where the version stands with
the store, and then, in Markdown, what the version brings. The shared
repository's README, "The releases", has the rule.

    ---
    title: Implicit Association Test for iOS 2.1.1
    commit: 5c3909f3c90d4f2fc1f6611366192c79874a7819
    store: App Store
    submitted: 2026-12-29
    inStore:
    ---

    What the version brings, in Markdown.

"store" is "App Store" or "Google Play". "inStore" is empty until the store
has the version; then it is the day from which it has it. The tag of a
version is "v" and the version: v2.1.1.

    python3 scripts/release.py check
    python3 scripts/release.py notes 2.1.1
    python3 scripts/release.py tag 2.1.1
    python3 scripts/release.py publish
    python3 scripts/release.py publish --dry-run

check    Every file is as above; its commit is in this repository's history
         and the code at that commit has the file's version; a tag of that
         name, when there is one, is on that commit; a link into the shared
         repository is at the commit the version's shared files were taken
         at. Exit code 1 otherwise.
         In a clone without its history the commits are not looked at, and
         check says so.
notes    The text of the release on GitHub: where the version stands with
         the store, the file's text, and a table for whoever runs a study,
         read from the code at the commit: the build, the commit, the
         measurement version, the commit of the shared files.
tag      Makes the tag of a version on its commit, here; it is not pushed.
publish  For GitHub's own machines (.github/workflows/releases.yml): makes
         the release of every file, or brings it to what the file says now.
         A version the store does not have yet is a pre-release, and the
         last version a store has is the one GitHub shows as the latest.
         The tag must be on GitHub already. Needs GitHub's "gh" and a token,
         and runs nowhere else.
         With --dry-run it asks GitHub nothing and prints each release.

Needs git and nothing beyond Python 3.

This script is itself a shared file: its home is scripts/release.py in the
shared repository.
"""
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import date
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
ORGANISATION = "Open-Tests-Project"
KEYS = ("title", "commit", "store", "submitted", "inStore")
MONTHS = ("January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
          "November", "December")
# For each store: who reviews, the store as a sentence names it, and the words for "the store has it".
STORES = {
    "App Store": ("Apple", "the App Store", "In the App Store"),
    "Google Play": ("Google", "Google Play", "On Google Play"),
}


class Wrong(Exception):
    """What is wrong with a release, in words for whoever runs the script."""


def git(app, *args):
    return subprocess.run(["git", "-C", str(app), *args], capture_output=True)


def at_commit(app, commit, path):
    """A file's text as the commit has it, or None when the commit has no such file."""
    shown = git(app, "show", f"{commit}:{path}")
    if shown.returncode != 0:
        return None
    try:
        return shown.stdout.decode("utf-8")
    except UnicodeDecodeError:
        raise Wrong(f"{path} at commit {commit[:7]} is not text in UTF-8.")


def day(text, key, name):
    try:
        if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", text):
            raise ValueError
        return date.fromisoformat(text)
    except ValueError:
        raise Wrong(f'{name}: "{key}" must be a day written as 2026-12-29; it is "{text}".')


def in_words(when):
    return f"{when.day} {MONTHS[when.month - 1]} {when.year}"


def read(path):
    """One release file: its version, its header and its text."""
    name = f"releases/{path.name}"
    version = path.name[:-len(".md")]
    if not re.fullmatch(r"[0-9]+(\.[0-9]+){1,2}", version):
        raise Wrong(f"{name}: a release file is named after its version, as 2.1.1.md.")
    lines = path.read_text(encoding="utf-8").split("\n")
    if lines[0] != "---" or "---" not in lines[1:]:
        raise Wrong(f'{name}: the file must begin with its header, between two lines of "---".')
    end = lines.index("---", 1)
    header = {}
    for line in lines[1:end]:
        key, colon, value = line.partition(":")
        if not colon or key not in KEYS or key in header:
            raise Wrong(f'{name}: the header has the lines {", ".join(KEYS)}, each once; it has "{line}".')
        header[key] = value.strip()
    missing = [key for key in KEYS if key not in header]
    if missing:
        raise Wrong(f'{name}: the header has no "{missing[0]}".')
    if not header["title"]:
        raise Wrong(f'{name}: "title" is empty.')
    if not header["title"].endswith(" " + version):
        raise Wrong(f'{name}: "title" must end with the version, {version}.')
    if not re.fullmatch(r"[0-9a-f]{40}", header["commit"]):
        raise Wrong(f'{name}: "commit" must be a whole commit id, 40 characters.')
    if header["store"] not in STORES:
        raise Wrong(f'{name}: "store" must be one of {", ".join(STORES)}.')
    submitted = day(header["submitted"], "submitted", name)
    in_store = day(header["inStore"], "inStore", name) if header["inStore"] else None
    if in_store is not None and in_store < submitted:
        raise Wrong(f'{name}: "inStore" is before "submitted".')
    text = "\n".join(lines[end + 1:]).strip()
    if not text:
        raise Wrong(f"{name}: the file does not say what the version brings.")
    return {"name": name, "version": version, "tag": "v" + version, "title": header["title"],
            "commit": header["commit"], "store": header["store"], "submitted": submitted, "inStore": in_store,
            "text": text}


def releases(app):
    """Every release of the app, the earliest first."""
    folder = app / "releases"
    found = [read(path) for path in sorted(folder.glob("*.md"))] if folder.is_dir() else []
    if not found:
        raise Wrong(f"There is no release file in {folder}.")
    return sorted(found, key=lambda release: (release["submitted"],
                                              [int(part) for part in release["version"].split(".")]))


def one(app, version):
    for release in releases(app):
        if release["version"] == version:
            return release
    raise Wrong(f"There is no releases/{version}.md.")


def in_the_code(app, release):
    """What the code at the release's commit says of itself."""
    commit, name = release["commit"], release["name"]
    listed = git(app, "ls-tree", "-r", "--name-only", commit)
    if listed.returncode != 0:
        raise Wrong(f"{name}: commit {commit[:7]} is not in this repository.")
    paths = listed.stdout.decode("utf-8").split("\n")
    projects = [path for path in paths if re.fullmatch(r"[^/]+\.xcodeproj/project\.pbxproj", path)]
    gradle = [path for path in paths if path in ("app/build.gradle.kts", "app/build.gradle")]
    if len(projects) == 1 and not gradle:
        where, build_name = projects[0], "build"
        patterns = (("MARKETING_VERSION", r"MARKETING_VERSION = ([^;\s]+);"),
                    ("CURRENT_PROJECT_VERSION", r"CURRENT_PROJECT_VERSION = ([^;\s]+);"))
    elif len(gradle) == 1 and not projects:
        where, build_name = gradle[0], "version code"
        patterns = (("versionName", r'versionName\s*=?\s*"([^"]+)"'),
                    ("versionCode", r"versionCode\s*=?\s*([0-9]+)"))
    else:
        raise Wrong(f"{name}: commit {commit[:7]} must have one Xcode project or one app/build.gradle.kts, "
                    "where the version is written.")
    text = at_commit(app, commit, where)
    if gradle:
        # A line that is only a note, or the end of a line after //, sets nothing.
        text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
        text = "\n".join(line.split("//")[0] for line in text.split("\n"))
    found = []
    for setting, pattern in patterns:
        values = set(re.findall(pattern, text))
        if len(values) != 1:
            raise Wrong(f"{name}: {where} at commit {commit[:7]} must have one value for {setting}; "
                        f"it has {sorted(values)}.")
        found.append(values.pop())
    said = {"version": found[0], "build": found[1], "buildName": build_name, "measurementVersion": None,
            "shared": None}
    for file, key, into in (("measurement.json", "version", "measurementVersion"), ("shared.json", "commit", "shared")):
        text = at_commit(app, commit, file)
        if text is not None:
            try:
                said[into] = json.loads(text)[key]
            except (ValueError, KeyError, TypeError):
                raise Wrong(f'{name}: {file} at commit {commit[:7]} has no "{key}" to read.')
    number = said["measurementVersion"]
    if number is not None and (not isinstance(number, int) or isinstance(number, bool) or number < 1):
        raise Wrong(f'{name}: the "version" of measurement.json at commit {commit[:7]} is not a whole number from 1.')
    if said["shared"] is not None:
        if not isinstance(said["shared"], str) or not re.fullmatch(r"[0-9a-f]{40}", said["shared"]):
            raise Wrong(f'{name}: the "commit" of shared.json at commit {commit[:7]} is not a whole commit id.')
        said["sharedRepository"] = json.loads(at_commit(app, commit, "shared.json")).get("repository")
        if not isinstance(said["sharedRepository"], str) or not said["sharedRepository"]:
            raise Wrong(f'{name}: shared.json at commit {commit[:7]} has no "repository" to read.')
    return said


def has_history(app):
    return git(app, "rev-parse", "--is-shallow-repository").stdout.decode().strip() == "false"


def tagged(app, release):
    """The commit the release's tag is on, or None when there is no such tag here."""
    found = git(app, "rev-parse", "-q", "--verify", f'refs/tags/{release["tag"]}^{{commit}}')
    return found.stdout.decode().strip() if found.returncode == 0 else None


def problems(app, release):
    """What check finds in one release beyond the file's own form, one line for each thing."""
    name, commit = release["name"], release["commit"]
    said = in_the_code(app, release)
    found = []
    if said["version"] != release["version"]:
        found.append(f'{name}: the code at commit {commit[:7]} is version {said["version"]}.')
    if git(app, "merge-base", "--is-ancestor", commit, "HEAD").returncode != 0:
        found.append(f"{name}: commit {commit[:7]} is not in the history of this branch.")
    # A link into the shared repository shows the files the version was built with, not today's.
    if said["shared"] is not None:
        place = rf'github\.com/{ORGANISATION}/{re.escape(said["sharedRepository"])}/(?:blob|tree)/([^/)\s]+)'
        for at in sorted(set(re.findall(place, release["text"]))):
            if at != said["shared"]:
                found.append(f'{name}: a link into {said["sharedRepository"]} is at "{at}"; the version was built with '
                             f'its commit {said["shared"]}, and the link must be at that.')
    on = tagged(app, release)
    if on is not None and on != commit:
        found.append(f'{name}: the tag {release["tag"]} is on commit {on[:7]}, and the file names {commit[:7]}.')
    return found


def check(app):
    found = releases(app)
    if not has_history(app):
        print(f"{len(found)} release files are well formed; this clone has no history, "
              "so their commits were not looked at")
        return 0
    wrong = [line for release in found for line in problems(app, release)]
    for line in wrong:
        print(line)
    if wrong:
        return 1
    print(f"{len(found)} release files name commits whose code has their versions"
          f'; the latest is {found[-1]["version"]}')
    return 0


def standing(release):
    """Where the version stands with the store, in a sentence."""
    reviewer, store, has_it = STORES[release["store"]]
    if release["inStore"] is None:
        # The file knows the day the version was sent, not what the store has decided since.
        return (f'Sent to {reviewer} for review on {in_words(release["submitted"])}. '
                f"Once {store} has this version, this page says since when.")
    return f'{has_it} since {in_words(release["inStore"])}.'


def notes(app, release):
    """The text of the release on GitHub."""
    said = in_the_code(app, release)
    rows = [("Version", f'{said["version"]}, {said["buildName"]} {said["build"]}'),
            ("Built from", release["commit"])]
    if said["measurementVersion"] is not None:
        rows.append(("Measurement version", str(said["measurementVersion"])))
    if said["shared"] is not None:
        rows.append(("Shared files", f'{ORGANISATION}/{said["sharedRepository"]}@{said["shared"]}'))
    table = "\n".join(["| | |", "|---|---|"] + [f"| {key} | {value} |" for key, value in rows])
    return f'**{standing(release)}**\n\n{release["text"]}\n\n## For a study\n\n{table}\n'


def tag(app, version):
    release = one(app, version)
    wrong = problems(app, release)
    if wrong:
        raise Wrong("\n".join(wrong))
    if tagged(app, release) is not None:
        print(f'The tag {release["tag"]} is already on commit {release["commit"][:7]}.')
        return 0
    said = in_the_code(app, release)
    made = git(app, "tag", "-a", release["tag"], release["commit"], "-m",
               f'{release["title"]}: the code of {said["buildName"]} {said["build"]}')
    if made.returncode != 0:
        raise Wrong(made.stderr.decode().strip())
    print(f'The tag {release["tag"]} is on commit {release["commit"][:7]}. It is not pushed: '
          f'git push origin {release["tag"]}')
    return 0


def publish(app, dry_run=False):
    # Only there are the tags known to be GitHub's: a tag made here and not pushed would pass for one.
    if not dry_run and os.environ.get("GITHUB_ACTIONS") != "true":
        raise Wrong("publish is for GitHub's own machines. Here, see what it would do with --dry-run.")
    found = releases(app)
    wrong = [line for release in found for line in problems(app, release)]
    wrong += [f'{release["name"]}: the tag {release["tag"]} is not on GitHub. Make it with '
              f'"python3 scripts/release.py tag {release["version"]}" and push it.'
              for release in found if tagged(app, release) is None]
    if wrong:
        raise Wrong("\n".join(wrong))
    # GitHub shows one release as the latest: the last one a store has.
    in_stores = [release["tag"] for release in found if release["inStore"] is not None]
    with tempfile.TemporaryDirectory() as folder:
        for release in found:
            text = Path(folder) / f'{release["version"]}.md'
            text.write_text(notes(app, release), encoding="utf-8")
            early = "true" if release["inStore"] is None else "false"
            there = (not dry_run
                     and subprocess.run(["gh", "release", "view", release["tag"], "--json", "tagName"],
                                        cwd=app, capture_output=True).returncode == 0)
            if there:
                command = ["gh", "release", "edit", release["tag"]]
            else:
                command = ["gh", "release", "create", release["tag"], "--verify-tag"]
            latest = "true" if in_stores and release["tag"] == in_stores[-1] else "false"
            command += ["--title", release["title"], "--notes-file", str(text), f"--prerelease={early}",
                        f"--latest={latest}"]
            if dry_run:
                print(f'would make or bring up to date  {release["tag"]}  {release["title"]}'
                      + ("  (pre-release)" if early == "true" else ""))
                print(text.read_text(encoding="utf-8"))
                continue
            ran = subprocess.run(command, cwd=app, capture_output=True)
            if ran.returncode != 0:
                raise Wrong(f'{release["name"]}: GitHub did not take the release: {ran.stderr.decode().strip()}')
            print(f'{"brought up to date" if there else "made"}  {release["tag"]}  {release["title"]}'
                  + ("  (pre-release)" if early == "true" else ""))
    return 0


def main(argv):
    args = argv[1:]
    try:
        if args == ["check"]:
            return check(APP)
        if len(args) == 2 and args[0] == "notes":
            print(notes(APP, one(APP, args[1])), end="")
            return 0
        if len(args) == 2 and args[0] == "tag":
            return tag(APP, args[1])
        if args == ["publish"]:
            return publish(APP)
        if args == ["publish", "--dry-run"]:
            return publish(APP, dry_run=True)
    except Wrong as error:
        print(error)
        return 1
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
