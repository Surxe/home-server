# TV dashboard (early version)

A page the home-server serves and the TV's built-in browser shows, so the PC can
be off. For now it is only a clock.

- `www/` -- the page. Black background, so the Mini LED backlight can switch off.
- `tv-dashboard on <port> | off | status` -- drives the TV over ADB. `on` acts only if
  the TV is asleep, so it never replaces the PC input, an app or Home. It turns
  the TV's auto-sleep and screensaver off meanwhile; `off` restores them, and
  turns the TV off only if the dashboard is still showing.
- `install.sh` -- enables the page service and the timers.

Schedule (Central): on 08:00 and 17:00, off 10:00 and 21:00, in
`../systemd/hs-tv-dashboard-{on,off}.timer`. If the TV is in use at the start time,
that window is skipped. Logs: `journalctl -t tv-dashboard`.

TV requirements: USB debugging on, this box's adb key approved once, and Energy
Modes > Optimized. In standby the TV leaves the network and only Wake-on-LAN
wakes it, which was tested with that mode.

The page is readable by anyone on the LAN: put nothing private on it.
