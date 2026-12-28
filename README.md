# blood-vn

A visual novel engine for people learning Japanese, written in [Blood](https://github.com/anomalyco/blood).
A learner says what they want to read and at what JLPT level; a terminal agent writes the story;
the engine checks it and plays it with readings, translations and word notes.

The command-line tool is called `kataribe` (語り部, storyteller).

## Run it

```sh
sh scripts/setup-linux.sh                    # once per machine: Blood, Clang and the window libraries
. ./env.sh                                   # in each new shell: puts them on PATH
blood pkg fetch                              # once per machine: downloads the packages in package.lock
blood build kataribe.main -o bin/kataribe    # the command-line tool
blood build studio.main -o bin/studio        # the desktop app

bin/studio stories/last-sky                  # open a story in a window
bin/kataribe play stories/last-sky           # or read it in the terminal
bin/kataribe check stories/last-sky          # check a story
bin/kataribe agents                          # which terminal agents can write stories here
bin/kataribe new stories/my-story "a sad story about giant robots, with action in the middle" \
    --level N4 --agent claude --words 約束:やくそく:promise
```

In the app: a number begins a route or picks an option, Space or a click moves on, `E` toggles
English, `F` cycles readings (above my level, all, off), Esc returns to the title, `Q` quits.

## Layout

| Folder | Package | What it is |
|---|---|---|
| `core/` | `vn` | The engine, with no host access: story format, Japanese text, checker, player, and the loop that has an agent write a story |
| `agents/` | `agents` | Runs terminal agents (Claude Code, OpenCode, Codex, Antigravity, Hermes) with no person at the keyboard |
| `cli/` | `kataribe` | The command-line tool |
| `studio/` | `studio` | The desktop app, on Blood's `ui` toolkit |
| `stories/` | | Story folders: a `story.json` and its `assets/` |

`blood test` runs every test; `blood check && blood lint` is the gate before a change is done.

## A story

A story folder holds `story.json` and the files it names. The format is documented in
`core/story.blood`, and the text an agent is given is `FORMAT_GUIDE` in `core/gen.blood`.
`stories/last-sky` is a complete example with two starts and three endings.

Japanese text marks readings inline as `{漢字|かんじ}`. The checker refuses a story in which a
kanji above the reader's level has no reading, so a learner never meets one they cannot read.

## Setting up a machine

`scripts/setup-linux.sh` is for Debian and Ubuntu on x86_64 and needs no password. It installs
Blood into `~/.blood`, and unpacks Clang 20, wgpu-native v29 and the desktop development headers
into `~/.local/opt/clang-20`; deleting those two folders undoes it. It was tested on Ubuntu 24.04
from an empty folder and an empty compiler cache. Besides what it fetches, the machine needs
`build-essential`, a Vulkan driver, and the font Noto Sans CJK JP (`fonts-noto-cjk`); the script
says which of these is missing.

On anything else, install by hand what [Blood's `ui` package asks for](https://github.com/anomalyco/blood/blob/HEAD/pkg/ui/README.md)
and leave `env.sh` to find Blood alone. Nobody has built this project that way yet:

| System | Needs |
|---|---|
| Linux, system-wide | Clang 19 or newer, a Vulkan driver, wgpu-native v29 in `/usr/local`, and the Wayland, XCB, xkbcommon, FreeType, HarfBuzz and Fontconfig development packages |
| macOS | Xcode Command Line Tools 16.3 or newer. The app asks for Noto Sans CJK JP by name (`studio/main.blood`), which macOS does not ship |

Story writing needs a terminal agent that is installed and signed in on that machine;
`bin/kataribe agents` lists the ones it finds.

To see a screen without a display, the app renders offscreen:

```sh
bin/studio stories/last-sky --start rin --script xp0a --headless-render /tmp/shot.png --frames 3
```

`--script` keys: `a` advance, `x` advance to the next choice or the end, `p0` pick option 0,
`e` English, `f` readings, `t` title.

## Credits

JLPT kanji levels in `core/jp_kanji_data.blood` come from Jonathan Waller's JLPT Resources
(tanos.co.uk, CC BY) and KANJIDIC (EDRDG, CC BY-SA 4.0), collected in
github.com/davidluzgouveia/kanji-data. There is no official JLPT kanji list; these are the
community's.
