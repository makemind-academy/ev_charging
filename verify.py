#!/usr/bin/env python3
"""ev-charging: a charging session is billed for the energy the charger's meter delivered, not for time; an unplugged car closes the session on what it got, and a busy connector cannot start a second session."""
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools"))
from appplayer import AppPlayer  # noqa: E402
from mcpclient import Server  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "charge_server")
CAP = os.path.join(HERE, "captures")
SERVER_ID = "com.makemind.sample.ev_charging"


def bills(st):
    return [b["line"] for b in st["bills"]]


# The rule, over MCP, along the charger's behaviour (B is unplugged after five reports).
with Server(["dart", "run", "bin/server.dart"], cwd=SERVER) as s:
    a = s.call("bay.start", {"connector": "A"})
    assert a["notice"] == "S-1 started on connector A · meter at 1200 Wh", a
    assert s.call("bay.start", {"connector": "A"})["notice"] == "refused: connector A is already charging"
    s.call("bay.start", {"connector": "B"})
    for _ in range(60):
        st = s.call("bay.state")
        if any("unplugged by the driver" in b for b in bills(st)):
            break
        time.sleep(0.2)
    assert any(b.startswith("S-2 · connector B · 1.25 kWh · $0.56 · unplugged by the driver") for b in bills(st)), bills(st)
    stop = s.call("bay.stop", {"connector": "A"})
    assert stop["notice"].startswith("S-1 · connector A · ") and stop["notice"].endswith(" · stopped"), stop
    assert s.call("bay.stop", {"connector": "A"})["notice"] == "refused: no session on connector A"

# The same on the screen, which is told at every report.
ap = AppPlayer()
ap.register_server(SERVER_ID, "EV Charging", server_dir=SERVER)
ap.restart()
ap.open_server(SERVER_ID)
ap.wait_text("CAR PARK · BAY 4 · TWO CONNECTORS")
ap.tap("Start A")
ap.wait_text("S-1 started on connector A")
ap.tap("Start B")
ap.wait_text("S-2 started on connector B")
ap.tap("Start A")
ap.wait_text("refused: connector A is already charging")
ap.wait_text("unplugged by the driver", timeout=20)
ap.expect_text("S-2 · connector B · 1.25 kWh · $0.56")
ap.shot(f"{CAP}/01_unplugged_billed_on_what_it_got.png")
ap.tap("Stop A")
ap.wait_text(" · stopped")
ap.shot(f"{CAP}/02_stopped_billed_by_the_meter.png")
print("ev-charging: a second start on A was refused; B, unplugged early, was billed 1.25 kWh by the meter; A was billed on stop by its meter")
