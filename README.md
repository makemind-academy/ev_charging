# ev-charging

A charging session is billed for energy, and the only honest measure of energy is the charger's own meter. The session reads the connector's meter when it starts and again when it ends, and bills the difference — not the minutes, and not what the car asked for. A driver who unplugs early ends the session on what the car actually got, and a connector that is already charging cannot start a second session. Commands go to the charger one at a time. The screen subscribes to `charger://bay/4` once and is told at every report.

There is no hardware here: `charger/charger.c` is a C stand-in for a two-connector charger. It keeps a never-reset meter per connector and adds 250 Wh per report while charging. The car on connector B is unplugged by its driver five reports after it starts. The screen says so.

| Session | Connector | How it ended | Energy (meter) | Bill at $0.45/kWh |
|---|---|---|---|---|
| S-1 | A | stopped | 1.50 kWh in the recorded run | $0.68 |
| S-2 | B | unplugged by the driver | 1.25 kWh | $0.56 |

A second Start on A while S-1 is charging is refused.

## What is here

- `charger/` — the C stand-in.
- `charge_server/` — Dart MCP server (`mcp_server` from pub.dev) that opens sessions on the meter reading, refuses a busy connector, closes sessions on stop or unplug, bills the metered difference, publishes the resource and notifies subscribers, and serves the app's page as a `ui://` resource.
- `ev_charging.mbd/` — the app as a folder of JSON. No build step.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

## Open it in AppPlayer

Build the charger (`cc -O2 -o charger charger.c` in `charger/`), then add a server app with command `dart`, arguments `run <absolute path>/charge_server/bin/server.dart`. The server finds its own files from where it is, so no working folder is needed.

## Verify

```bash
bash verify.sh
```

Over MCP first (stopping a connector with no session is refused too), then on the screen. S-1's energy depends on how long A ran before Stop; S-2's is always 1.25 kWh.
