#!/usr/bin/env python3
"""Moves a simulator along the journey that the app guides there, second by second and in real time.

    scripts/travel.py <id of the simulator> [--late 120] [--stops-more 1] [--no-signal 300-420]

Tap "Avvia" first. The traveller leaves when it is time, walks, waits, rides by the times that the app knows, and gets off.
It reads the state that the app saves, so it can also be started in the middle of a journey.
"""
import argparse, json, math, random, subprocess, time

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("simulator")
parser.add_argument("--late", type=float, default=0, help="seconds that each vehicle is later than the app knows")
parser.add_argument("--stops-more", type=int, default=0, help="stops beyond the right one, on the first ride")
parser.add_argument("--no-signal", default="0-0", help="from-to, in seconds after the start of the script")
options = parser.parse_args()

SPEED, DWELL, EPOCH = 1.3, 12, 978307200  # Metres a second, seconds at a stop, 2001 in the time of Unix.
silent_from, silent_to = map(float, options.no_signal.split("-"))
start, error, is_silent = time.time(), [0.0, 0.0], False


def simctl(*arguments):
    return subprocess.run(["xcrun", "simctl", *arguments], check=True, capture_output=True, text=True).stdout.strip()


def guide():
    # The folder of the app is another one after an installation.
    container = simctl("get_app_container", options.simulator, "io.github.justcris654.transitmesh", "data")
    try:
        with open(container + "/Library/Application Support/guidance.json") as file:
            return json.loads(file.read().split("\n", 1)[1])["guide"]
    except FileNotFoundError:
        raise SystemExit("The app guides no journey.")


def clock(moment):
    return moment["instant"] + EPOCH


def metres(a, b):
    east = (b["longitude"] - a["longitude"]) * math.cos(math.radians(a["latitude"]))
    return math.hypot(east, b["latitude"] - a["latitude"]) * 111195


def point(path, along):
    for a, b in zip(path, path[1:]):
        length = metres(a, b)
        if length >= along:
            share = along / length if length else 0
            return {key: a[key] + (b[key] - a[key]) * share for key in a}
        along -= length
    return path[-1]


def be_at(place):
    """For one second."""
    global is_silent
    # The error of a phone in a town lasts some seconds.
    error[:] = [e * 0.9 + (random.random() - 0.5) * 3 for e in error]
    if silent_from <= time.time() - start < silent_to:
        if not is_silent: simctl("location", options.simulator, "clear")
        is_silent = True
    else:
        is_silent = False
        north, east = error[0] / 111195, error[1] / 78000
        simctl("location", options.simulator, "set", f"{place['latitude'] + north:.6f},{place['longitude'] + east:.6f}")
    time.sleep(1 - time.time() % 1)


def move(path, begin, end, since, until):
    while time.time() < until:
        be_at(point(path, begin + (end - begin) * max(0, time.time() - since) / (until - since)))


def tell(text):
    print(time.strftime("%H:%M:%S"), text, flush=True)


index, place = guide()["leg"], None
while index < len(guide()["journey"]["legs"]):
    leg, track = guide()["journey"]["legs"][index], guide()["tracks"][index]
    if "walk" in leg["kind"]:
        path = track["path"]
        # Two minutes to spare at the stop, as the guide wants it.
        while place is None and time.time() < clock(leg["departure"]["best"]) - 120: be_at(path[0] if path else leg["from"]["coordinate"])
        # Who got off elsewhere waits for the way from there.
        for _ in range(60):
            if not place or (path and metres(place, path[0]) < 60): break
            be_at(place)
            path = guide()["tracks"][index]["path"]
        length = sum(metres(a, b) for a, b in zip(path, path[1:]))
        tell(f"on foot to {leg['to']['name'] or 'the destination'}, {length:.0f} m")
        if length: move(path, 0, length, time.time(), time.time() + length / SPEED)
        place = leg["to"]["coordinate"]
    else:
        tell(f"waiting for {leg['kind']['ride']['_0']['line'].get('shortName')} at {leg['from']['name']}")
        place = leg["from"]["coordinate"]
        # The time can change until the last moment.
        while time.time() < clock(guide()["journey"]["legs"][index]["departure"]["best"]) + options.late: be_at(place)
        track, more, options.stops_more = guide()["tracks"][index], options.stops_more, 0
        stops = track["stops"][track["board"]:track["alight"] + 1 + more]
        leaves = clock(stops[0]["departure"]) + options.late
        fastest = 50 if leg["kind"]["ride"]["_0"]["line"]["mode"] == "rail" else 15
        for stop, following in zip(stops, stops[1:]):
            # Two stops of a town can have the same minute.
            arrival = max(clock(following["arrival"]) + options.late, leaves + (following["along"] - stop["along"]) / fastest)
            tell(f"riding to {following['name']}, there at {time.strftime('%H:%M:%S', time.localtime(arrival))}")
            move(track["path"], stop["along"], following["along"], leaves, arrival)
            leaves = max(arrival + DWELL, clock(following["departure"]) + options.late)
            place = point(track["path"], following["along"])
            while time.time() < leaves and following is not stops[-1]: be_at(place)
    index += 1
tell("there")
for _ in range(90): be_at(place)
