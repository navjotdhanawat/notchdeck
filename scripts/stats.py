#!/usr/bin/env python3
"""How often NotchDeck was downloaded, and who looked at its page on GitHub.

    scripts/stats.py

Asks GitHub only, through `gh`. The app and the website send nothing. GitHub forgets views after
14 days, so each run adds them to a file outside the repository, which is public.
"""
import json, os, subprocess, sys
from datetime import date
from pathlib import Path

REPO = "repos/navjotdhanawat/notchdeck"
FILE = Path(os.environ.get("STATS_FILE", Path.home() / "Library/Application Support/NotchDeck Stats/history.json"))


def ask(path):
    result = subprocess.run(["gh", "api", f"{REPO}/{path}"], capture_output=True, text=True)
    if result.returncode:
        sys.exit(f"GitHub did not answer: {result.stderr.strip()}")
    return json.loads(result.stdout)


def save(history):
    FILE.parent.mkdir(parents=True, exist_ok=True)
    # Written next to it first, so a stop halfway never loses what was there.
    draft = FILE.with_suffix(".new")
    draft.write_text(json.dumps(history, indent=1, sort_keys=True))
    draft.replace(FILE)


def main():
    history = json.loads(FILE.read_text()) if FILE.exists() else {"downloads": {}, "views": {}}
    releases = ask("releases?per_page=100")
    now = {r["tag_name"]: sum(a["download_count"] for a in r["assets"]) for r in releases}
    today = date.today().isoformat()
    earlier = max((day for day in history["downloads"] if day < today), default=None)
    before = history["downloads"].get(earlier, {})

    print("Downloads" + (f", and since {earlier}" if earlier else ""))
    for release in releases:
        tag = release["tag_name"]
        new = f"  +{now[tag] - before.get(tag, 0)}" if earlier else ""
        print(f"  {tag:<8} {release['published_at'][:10]} {now[tag]:>6}{new}")
    print(f"  {'all':<8} {'':10} {sum(now.values()):>6}" + (f"  +{sum(now.values()) - sum(before.values())}" if earlier else ""))

    views = ask("traffic/views")
    print(f"\nPage on GitHub, last 14 days: {views['count']} views by {views['uniques']} people")
    for source in ask("traffic/popular/referrers"):
        print(f"  {source['referrer']:<20} {source['count']:>4} views, {source['uniques']} people")

    # The first and last day of the 14 are not whole, so the larger count is the right one.
    for day in views["views"]:
        key, old = day["timestamp"][:10], history["views"].get(day["timestamp"][:10], {"views": 0, "people": 0})
        history["views"][key] = {"views": max(old["views"], day["count"]), "people": max(old["people"], day["uniques"])}
    history["downloads"][today] = now
    save(history)
    print(f"\nViews since {min(history['views'], default=today)}: {sum(d['views'] for d in history['views'].values())}. Kept in {FILE}")
    print("Updates and test downloads count too, so there are fewer people than downloads.")


if __name__ == "__main__":
    main()
