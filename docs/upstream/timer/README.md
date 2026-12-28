# Do timers fire in an idle window on Linux?

**Yes.** We had written that on Linux a `Cmds.after` timer never fires in a
`ui.Window.run_with` loop until input arrives. That was wrong. This folder is the
program that settled it, and what it printed.

## What the program does

`main.blood` opens a small window on `ui.Window.run_with`. `Go` (the button, or the `g` key)
arms a 200 ms `Cmds.after`, and every `Tick` arms it again, so once started the count should rise
about five times a second with no further input. `q` quits, and the program then prints every
message it handled with the time since start. `app_main.blood` is the same window on
`ui.app.run`. Environment variables choose the variant; they are listed at the top of
`main.blood`.

## How it was run

On a private X display, so no real screen and no real keyboard were involved:

```sh
apt-get download xvfb && dpkg -x xvfb_*.deb xvfb-root        # no root needed
xvfb-root/usr/bin/Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &
cp -r docs/upstream/timer /tmp/timer && cd /tmp/timer          # outside the workspace
blood pkg lock && blood build repro.main -o repro && blood build repro.app.main -o repro-app

DISPLAY=:99 ./repro                                             # press g, wait three seconds, press q
DISPLAY=:99 REPRO_KICK=later REPRO_QUIT_AFTER=21 ./repro        # or with no input at all
```

On a display you can see, run `./repro`, press `g` or click "Start timer", leave the keyboard and
mouse alone for a few seconds, and press `q`: the program then prints every message it handled
with its time. The second line needs no input: the first tick is queued before the loop starts
and the program quits by itself after 21 ticks.

On the private display there is no keyboard, so the runs recorded below were driven with
synthetic input through the X server's XTEST extension: the pointer moved onto the button at 1.5 s,
`g` pressed (or the button clicked) at 1.8 s, `q` three seconds later. `xdotool` is the standard
tool for that (`DISPLAY=:99 xdotool key g`, `xdotool mousemove 70 32 click 1`). The GPU was Mesa's
software Vulkan driver. Blood 0.0.25, Ubuntu 24.04, x86-64, X11.

## What it printed

| Variant | Input | Result |
|---|---|---|
| `run_with`, `g` pressed at 1.8 s | none after that | `Go` at 1816 ms, then a `Tick` every 200 to 209 ms: 14 ticks in 3 s |
| `run_with`, button clicked at 1.8 s | none after that | the same: 14 ticks in 3 s |
| `run_with`, first tick queued before the loop (`REPRO_KICK=later`) | none at all | first `Tick` at 334 ms, 21 ticks by 4.5 s |
| `ui.app.run`, `g` pressed at 1.8 s | none after that | a `Tick` every 200 to 201 ms |
| `run_with` offscreen (`--headless-render`) | the host's test input | ticks fire in simulated time |
| `run_with`, timer queued with `ui.dispatch_prepare` / `ui.dispatch_commit` before the loop (`REPRO_KICK=dispatch`) | none | **0 timers queued, no ticks** |

The last row is what our app had done. Those two functions are public in 0.0.25 but their doc
comments say "Internal to `pkg/ui`" (`pkg/ui/step.blood`): effects committed outside a routed
message are parked where nothing runs them. That is our misuse, not a host bug, and upstream has
since made the functions private (building this folder's `REPRO_KICK=dispatch` branch against
upstream `d91143d` fails with `unbound_name: ui.dispatch_commit`).

Run against the `ui` package at upstream `d91143d` (2026-12-28) with the same compiler, the first
four rows behave the same (14 ticks in 3 s for the key press, the click and `ui.app.run`).

## Why it works, from the source

At v0.0.25, `Scene.wants_frame` is true while any `Cmds.after` is queued; `run_present`
(`pkg/ui/window/run.blood`) passes that to the host as `active`; the Linux host sets `animating`
from it when a frame is presented (`pkg/ui/linux/shell_linux.c`, around line 1657), and while
`animating` is set `blood_linux_poll` caps each wait at the next display tick and posts `EV_TICK`
(lines 1204 to 1251). The path is the same for X11 and Wayland. A due timer is delivered on one
of those ticks.

## What is true instead

A pending timer keeps the loop waking at display rate. With a one-second timer and
`wait_ms = 1000`, over ten seconds:

| | `poll` calls, v0.0.25 | `poll` calls, upstream `d91143d` |
|---|---:|---:|
| no timer | 249 | 254 |
| one 1 s timer pending | 1,287 | 1,287 |

```sh
REPRO_KICK=later REPRO_EVERY=1000 REPRO_WAIT=1000 timeout 10 strace -f -c -e trace=poll,ppoll ./repro
```

That is upstream issue [#2727](https://github.com/anomalyco/blood/issues/2727), reported on
Wayland with a patch; these numbers show it on X11 as well, and still present at `d91143d`.
`ui.app.Runner` does not have the problem (it sleeps until the next deadline), which is why the
app uses it.

## What we changed because of this

- `studio/main.blood` keeps `ui.app.Runner`, with the reason corrected in its comment.
- The item was withdrawn from `docs/blood-feedback.md`.
- The only thing left that could go upstream is a comment on #2727 with the X11 numbers.
