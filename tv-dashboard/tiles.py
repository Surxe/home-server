"""The dashboard's tiles: each function reads one source and returns plain data.

A source that is missing or unreadable raises; collect() turns that into None and
the page shows "no data" for that tile only. Nothing here may return private text:
everyone on the LAN can read the result.
"""
import glob
import json
import os
import re
import subprocess
import threading
import time
import urllib.request
from datetime import datetime

REPOS = "/srv/dev/repos"
TRACKED = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../steam-tracker/tracked_apps.json")
PRICES = REPOS + "/steam-price-tracker/data/prices.json"
PROBE = REPOS + "/WRFrontiersDB/apps/orchestrator/data/update_probe_state.json"
DISCOUNTS = "/srv/dev/wrf/discount-logs"
TODO_HUB = REPOS + "/todo-store.git"
AVAILABILITY = "/var/lib/home-server/availability.log"
WEATHER = "https://api.weather.gov/gridpoints/DMX/64,50/forecast"   # Waukee, Iowa

DAY = 86400
NEW_SECS = 3 * DAY             # a patch or discount week counts as new this long
SAMPLE_SECS = 900              # availability is sampled every 5 min


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def output(*cmd):
    return subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                          timeout=10, check=True).stdout


def epoch(iso):
    return datetime.fromisoformat(iso).timestamp()


def fetch_weather():
    req = urllib.request.Request(WEATHER, headers={"User-Agent": "home-server-dashboard"})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.load(r)["properties"]["periods"]


def weather(periods, now):
    """What is left of today: the current period, and tonight if it is still daytime."""
    left = [p for p in periods if epoch(p["endTime"]) > now]
    shown = left[:2] if left[0]["isDaytime"] else left[:1]
    return [{"name": p["name"], "temp": p["temperature"], "high": p["isDaytime"],
             "text": p["shortForecast"],
             "rain": (p.get("probabilityOfPrecipitation") or {}).get("value") or 0} for p in shown]


def steam(now):
    """The 3 games closest to their target price."""
    prices, games = load(PRICES), []
    for app_id, app in load(TRACKED).items():
        price, target = prices.get(app_id), app.get("threshold")
        if price and target:
            above = (price["final"] / 100 - target) / target
            games.append({"name": app["name"], "price": price["final_formatted"],
                          "above": round(above * 100), "hit": above <= 0,
                          "old": now - epoch(price["fetched_at"]) > 2 * DAY, "sort": above})
    games.sort(key=lambda g: g.pop("sort"))
    return games[:3]


def war_robots(now):
    """The last patch and the last discount week, each marked while it is new."""
    seen = load(PROBE)["timeupdated"]
    items = [{"kind": "Patch", "text": datetime.fromtimestamp(seen).strftime("%b %-d"),
              "new": now - seen < NEW_SECS}]
    # A run is only kept for a new week or a failure; only the first logs this event.
    for path in sorted(glob.glob(DISCOUNTS + "/*/03-watch.log"), reverse=True):
        with open(path, encoding="utf-8") as f:
            events = [json.loads(line) for line in f if line.startswith("{")]
        week = next((e["week"] for e in events if e.get("event") == "discount-announced"), None)
        if week:
            at = datetime.strptime(path.split("/")[-2], "%Y-%m-%d_%H%M%S").timestamp()
            items.append({"kind": "Discounts", "text": re.sub(r"([A-Z][a-z]{2})[a-z]+", r"\1", week),
                          "new": now - at < NEW_SECS})
            break
    return items


def server(now):
    """A list of problems; empty means all is well."""
    failed = output("systemctl", "--failed", "--plain", "--no-legend", "--no-pager")
    problems = ["%s failed" % line.split()[0] for line in failed.splitlines() if line.strip()]
    with open(AVAILABILITY, "rb") as f:
        f.seek(max(0, os.path.getsize(AVAILABILITY) - 300))
        at, _, *checks = f.read().decode().splitlines()[-1].split("\t")
    if now - int(at) > SAMPLE_SECS:
        problems.append("availability check stopped")
    else:
        problems += ["%s down" % name for name, state in
                     zip(("Internet", "Discord bot", "API"), checks) if state == "down"]
    return problems


def todos(now):
    """Counts only, from the hub: the todo-store clone beside it syncs once a day."""
    def rows(name):
        # safe.directory: the hub belongs to another user than this service.
        text = output("git", "-c", "safe.directory=" + TODO_HUB, "--git-dir", TODO_HUB,
                      "show", "HEAD:" + name)
        return [json.loads(line) for line in text.splitlines() if line.strip()]

    captures, events, latest = rows("captures.jsonl"), rows("status.jsonl"), {}
    for e in sorted(events, key=lambda e: epoch(e["ts"])):
        latest[e["id"]] = e["status"]
    return {"open": sum(latest.get(c["id"]) not in ("done", "removed") for c in captures),
            "opened": sum(now - epoch(c["created"]) < DAY for c in captures),
            "closed": sum(e["status"] == "done" and now - epoch(e["ts"]) < DAY for e in events)}


class Tiles:
    """Reads the sources only when asked, so nothing runs while the page is closed."""
    LOCAL_SECS, WEATHER_SECS, RETRY_SECS = 20, 1800, 120

    def __init__(self):
        self.lock = threading.Lock()
        self.data, self.read_at = {}, 0
        self.periods, self.weather_due, self.fetching = None, 0, False

    def _fetch(self):
        try:
            self.periods = fetch_weather()
            self.weather_due = time.time() + self.WEATHER_SECS
        except Exception as e:                 # keep the last forecast
            print("weather: %r" % e, flush=True)
            self.weather_due = time.time() + self.RETRY_SECS
        self.fetching = False

    def collect(self):
        with self.lock:
            now = time.time()
            if now >= self.weather_due and not self.fetching:
                self.fetching = True           # in the background: it can take seconds
                threading.Thread(target=self._fetch, daemon=True).start()
            if now - self.read_at >= self.LOCAL_SECS:
                for name, read in (("steam", steam), ("wrf", war_robots),
                                   ("server", server), ("todos", todos)):
                    try:
                        self.data[name] = read(now)
                    except Exception as e:
                        if self.data.get(name, "") is not None:      # log it once
                            print("%s: %r" % (name, e), flush=True)
                        self.data[name] = None
                self.read_at = now
            try:
                forecast = weather(self.periods, now) if self.periods else None
            except Exception as e:
                print("weather: %r" % e, flush=True)
                forecast = None
            return {**self.data, "weather": forecast}
