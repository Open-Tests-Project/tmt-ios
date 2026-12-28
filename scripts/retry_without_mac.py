#!/usr/bin/env python3
"""Start the tests again when GitHub had no free Mac for them.

GitHub waits 15 minutes for a Mac. Then it gives the job up, and the whole run
turns red although no test has failed. This script starts such jobs again until
they get a Mac, and stops when

- every job has run;
- a job that did run has failed: that needs a person, and a second try would hide it;
- a newer run of the same branch has taken this one's place;
- too many attempts or too much time have gone.

Usage, as in .github/workflows/retry.yml:
  GITHUB_REPOSITORY=owner/name GH_TOKEN=... retry_without_mac.py RUN_ID
  retry_without_mac.py RUN_ID --look    # says what it would do, and changes nothing
"""
import json
import os
import sys
import time
import urllib.request

API = os.environ.get("GITHUB_API_URL", "https://api.github.com")
REPOSITORY = os.environ.get("GITHUB_REPOSITORY", "Open-Tests-Project/tmt-ios")
PAUSE = int(os.environ.get("RETRY_PAUSE", 10 * 60))  # seconds before each new try
LOOK_EVERY = int(os.environ.get("RETRY_LOOK_EVERY", 60))
LONGEST = int(os.environ.get("RETRY_LONGEST", 5 * 60 * 60))  # GitHub ends a job after 6 hours
ATTEMPTS = 15
NO_MAC = "not acquired by Runner"  # GitHub's own words, in a note on the job


def ask(path, method="GET"):
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "retry-without-mac"}
    if os.environ.get("GH_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    request = urllib.request.Request(f"{API}/repos/{REPOSITORY}/{path}", method=method, headers=headers)
    for last in (False, False, True):
        try:
            with urllib.request.urlopen(request, timeout=30) as answer:
                return json.loads(answer.read() or b"{}")
        except OSError:
            # Only reading is tried again: a start that went through must not be sent twice.
            if last or method != "GET":
                raise
            time.sleep(min(LOOK_EVERY, 10))


def had_no_mac(job):
    if job["conclusion"] not in ("cancelled", "failure") or job["runner_id"]:
        return False
    return any(NO_MAC in (note["message"] or "") for note in ask(f"check-runs/{job['id']}/annotations"))


def is_newest(run):
    runs = ask(f"actions/workflows/{run['workflow_id']}/runs?per_page=50&event={run['event']}")["workflow_runs"]
    same = [r["id"] for r in runs if r["head_branch"] == run["head_branch"]]
    return not same or max(same) <= run["id"]


def what_to_do(run):
    """Whether to start the run again, and why."""
    if run["conclusion"] == "success":
        return False, "every job has run and passed"
    if not is_newest(run):
        return False, "a newer run of this branch has taken its place"
    jobs = ask(f"actions/runs/{run['id']}/jobs?per_page=100")["jobs"]
    unfinished = [j for j in jobs if j["conclusion"] not in ("success", "skipped")]
    waiting = [j for j in unfinished if had_no_mac(j)]
    others = [j["name"] for j in unfinished if j not in waiting]
    if others:
        return False, "not for want of a Mac: " + ", ".join(others)
    if not waiting:
        return False, "no job is left to run"
    if run["run_attempt"] >= ATTEMPTS:
        return False, f"still no Mac after {ATTEMPTS} attempts"
    return True, "no Mac for: " + ", ".join(j["name"] for j in waiting)


def finished(run_id, after=0):
    """The run, once an attempt later than `after` has finished."""
    while True:
        run = ask(f"actions/runs/{run_id}")
        if run["status"] == "completed" and run["run_attempt"] > after:
            return run
        time.sleep(LOOK_EVERY)


def main():
    run_id = int(sys.argv[1])
    only_look = "--look" in sys.argv[2:]
    start = time.monotonic()
    run = finished(run_id)
    while True:
        again, why = what_to_do(run)
        print(f"attempt {run['run_attempt']}: {run['conclusion']}; {why}", flush=True)
        if not again or only_look:
            return
        if time.monotonic() - start > LONGEST:
            print("no more time: start the run again by hand")
            return
        time.sleep(PAUSE)
        if not is_newest(run):
            print("a newer run of this branch has taken its place")
            return
        ask(f"actions/runs/{run_id}/rerun-failed-jobs", method="POST")
        run = finished(run_id, after=run["run_attempt"])


if __name__ == "__main__":
    main()
