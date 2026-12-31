# TV dashboard

A page the home-server serves and the TV's built-in browser shows, so the PC can
be off: clock, weather, Steam prices, War Robots news, todo counts, server state,
and three buttons.

- `www/index.html` -- the page. Black background, so the Mini LED backlight can switch off.
- `tiles.py` -- what the tiles show and where it comes from. A source that is missing
  only empties its own tile. Sources are read while the page is open, never otherwise.
- `server.py` -- serves the page and `/data` on 8787, takes the button presses, and
  keeps the PC's connection on 8788. It has no adb key.
- `tv-dashboard on <port> | off | button | status` -- drives the TV over ADB. `on` acts
  only if the TV is asleep, so it never replaces the PC input, an app or Home. It turns
  the TV's auto-sleep and screensaver off meanwhile; `off` and every button restore
  them. `off` turns the TV off only if the dashboard is still showing.
- `install.sh` -- enables the page service, the button socket and the timers.

Schedule (Central): on 08:00 and 17:00, off 10:00 and 21:00, in
`../systemd/hs-tv-dashboard-{on,off}.timer`. If the TV is in use at the start time,
that window is skipped. The PC's side repeats these times: my-system's
`tv-dashboard-link` and its timer. Logs: `journalctl -t tv-dashboard -t tv-dashboard-web`.

## Buttons

The TV's browser gives a page no arrow keys: they move its own pointer, and OK clicks.
The pointer starts in the middle of the screen, so the buttons are one row there. Hold
left or right for about half a second to reach the next one.

- **PC mode** -- shown while the PC is connected. Sends it the word `tv-mode`; the PC
  switches its own screens and the TV's input.
- **YouTube** -- opens the TV's app.
- **TV off**

A press counts only from the TV's address and with a header other web pages cannot
send. `server.py` passes the name to `hs-tv-dashboard-button.socket`, which runs
`tv-dashboard button` as dev, the user whose adb key the TV accepts.

TV requirements: USB debugging on, this box's adb key approved once, and Energy
Modes > Optimized. In standby the TV leaves the network and only Wake-on-LAN
wakes it, which was tested with that mode.

The page is readable by anyone on the LAN: put nothing private on it, and never
forward 8787 or 8788 on the router.
