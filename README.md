# blood-vn

A visual novel engine for people learning Japanese, written in [Blood](https://github.com/anomalyco/blood).
A learner says what they want to read and at what JLPT level; a terminal agent writes the story;
the engine checks it and plays it with readings, translations and word notes.

## Run it

```sh
sh scripts/setup-linux.sh                # once per machine: Blood, Clang and the window libraries
. ./env.sh                               # in each new shell: puts them on PATH
blood pkg fetch                          # once per machine: downloads the packages in package.lock
blood build studio.main -o bin/blood-vn  # the app
bin/blood-vn                             # open it
```

The app opens on the library. On the left, say what you want to read, pick your JLPT level, a
length and which agent writes, and press **Write my story**; the agent's draft is checked against
your level, sent back with its problems if it fails, and opened when it passes. On the right are
the stories you already have; click one to read it.

In a story: a number begins a route or picks an option, Space or a click moves on, `E` toggles
English, `F` cycles readings (above my level, all, off), Esc steps back, `Q` quits.

Stories are kept in `./stories` when the app is started from a folder that has one, as this
repository does, and otherwise in `~/.local/share/blood-vn/stories`. `bin/blood-vn FOLDER` opens
one story directly, or uses FOLDER as the library; `bin/blood-vn --help` lists the rest.

### From the terminal

The same engine without a window, for scripts and for agents working on stories:

```sh
blood build vncli.main -o bin/blood-vn-cli
bin/blood-vn-cli check stories/last-sky      # check a story
bin/blood-vn-cli play stories/last-sky       # read it in the terminal
bin/blood-vn-cli agents                      # which terminal agents can write stories here
bin/blood-vn-cli new stories/my-story "a sad story about giant robots" --level N4 --agent claude
```

## Layout

| Folder | Package | What it is |
|---|---|---|
| `core/` | `vn` | The engine, with no host access: story format, Japanese text, checker, player, and the loop that has an agent write a story |
| `agents/` | `agents` | Runs terminal agents (Claude Code, OpenCode, Codex, Antigravity, Hermes) with no person at the keyboard |
| `studio/` | `studio` | The app, on Blood's `ui` toolkit: library, new-story form, and the stage a story plays on |
| `cli/` | `vncli` | The command-line tool |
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

Story writing needs a terminal agent that is installed and signed in on that machine; the app
lists the ones it finds under "Written by". It knows Claude Code, OpenCode, Codex, Antigravity and
Hermes Agent; any other program that takes a request and prints a story can be used with
`bin/blood-vn --agent-cmd "my-agent --flag {prompt}"`.

To see a screen without a display, the app renders offscreen:

```sh
bin/blood-vn --headless-render /tmp/home.png --frames 3
bin/blood-vn stories/last-sky --start rin --script xp0a --headless-render /tmp/line.png --frames 3
```

`--script` presses keys before the frame is drawn: `o0` open the first story on the shelf, `s0`
begin its first start, `a` advance, `x` advance to the next choice or the end, `p0` pick option
0, `e` English, `f` readings, `b` back, `g` write the story in the form, `w` wait for it.

## Credits

JLPT kanji levels in `core/jp_kanji_data.blood` come from Jonathan Waller's JLPT Resources
(tanos.co.uk, CC BY) and KANJIDIC (EDRDG, CC BY-SA 4.0), collected in
github.com/davidluzgouveia/kanji-data. There is no official JLPT kanji list; these are the
community's.
