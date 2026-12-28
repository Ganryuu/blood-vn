This is a Blood workspace (`workspace.blood` lists member packages): a visual novel engine for people learning Japanese. Read `README.md` first.

Run `. ./env.sh` before any `blood` command; it puts the compiler and its C toolchain on PATH. On a machine that has never built this, run `sh scripts/setup-linux.sh` and `blood pkg fetch` first.
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood test` after edits, and `blood check && blood lint` before calling a change done (all auto-sync disk).

- The app is `studio/` (`blood build studio.main -o bin/blood-vn`). `studio/app.blood` and `studio/book.blood` hold what it knows and take no host access; `studio/job.blood` is where it touches files, the clock and agents; `home.blood` and `view.blood` draw.
- `core/` (`vn`) has no host access (`caps: []`). Keep file, process and window code out of it so every part stays testable.
- A change to the story format touches `core/story.blood`, the checker in `core/check.blood`, and `FORMAT_GUIDE` in `core/gen.blood`, which is what agents are told. Keep the three in step.
- `BLOOD_VN_TRACE=1 bin/blood-vn` prints each message the app handles. The window loop is `ui.app.Runner` on purpose: on Linux a bare `ui.Window` loop sleeps until input arrives, so `Cmds.after` timers never fire in an idle window.
- To look at the desktop app without a display, render it offscreen (see "Setting up a machine" in `README.md`) and read the PNG.
- Stories written for learners must pass `bin/blood-vn-cli check <folder>` (build it with `blood build vncli.main -o bin/blood-vn-cli`).
