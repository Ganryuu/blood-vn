<img src="studio/icon.svg" alt="" width="96" align="right">

# blood-vn

A visual novel engine for people learning Japanese, written in [Blood](https://github.com/anomalyco/blood).
A learner says what they want to read and at what JLPT level; a terminal agent writes the story;
the engine checks it and plays it with readings, translations and word notes.

## Run it

From a checkout on [a prepared desktop](#setting-up-a-machine), use a terminal on Linux or
macOS, or Git Bash on Windows:

```sh
sh scripts/setup.sh
bin/blood-vn fixtures/last-sky    # try a story offline, no agent, key or voice engine
bin/blood-vn                      # your own library
```

On Linux, `sh scripts/install-launcher.sh` adds blood-vn to your applications with its icon, and
`sh scripts/install-launcher.sh --remove` takes it out again. The Windows program carries its icon.

The example stays outside the library. For development, source `. ./env.sh`, then
`blood run studio.main -- fixtures/last-sky` to rebuild and run. The native Windows executable
is `bin/blood-vn.exe`.

The [desktop workflow](.github/workflows/desktop.yml) builds the app, starts it and runs the
tests on Linux, macOS and Windows. Only on Linux has somebody also sat down and used it.

The app opens on a new story. Say what you want to read, or click an idea to start from and change
it. Pick your JLPT level, a length, a point of view and which agent writes, and press **Write my
story**; the agent's draft is checked against your level, sent back with its problems if it fails,
and opened when it passes. In the **1st person** you see through the eyes of somebody in the story,
who is heard and not seen; in the **3rd** you watch everyone; **Any** leaves it to the writer.
Below are the stories you have written, most recently updated first. Click one to open it. Covers use the story's own
art, choosing a different cast member or location when the same one already appears on the
shelf. That never changes the scenes you read.

The request can be several lines long, up to 4,000 characters: Enter begins a new line in its
box, and Ctrl+Enter writes the story. The box grows to six lines and then scrolls.

In a story: a number begins a route or picks an option, Space or a click moves on, `E` toggles
English, `F` cycles readings (above my level, all, off), `H` opens the conversation history,
Esc steps back, `Q` quits. History starts at the most recent line; close it with `H` or Esc
to resume where you left off, even in the middle of a choice.

**Click a word** in a line of Japanese to look it up. The entries open beside the stage with the
inflection undone (見たかった is shown as 見る, -tai, past), and a click anywhere in a katakana or
kanji word finds the whole word. `S` saves the word with the sentence it came from. A saved word
you look up again is counted, and **Use my hardest words** on the first page puts the ones you
look up most into the next story.

Lookups need a dictionary in Yomitan's format, and none ships with this repository. Download
`JMdict_english.zip` from <https://github.com/yomidevs/jmdict-yomitan/releases> (Japanese to
English, CC BY-SA 4.0), open **Words**, paste the
file's path and press **Add dictionary**. Dictionaries and saved words live in
`~/.local/share/blood-vn/words`, the same folder `blood-vn-words` and `blood-vn-tools` use, so a
word an agent saves through its tools appears in the app and the other way round.

**Before it writes, the app reads up on what you asked about**, so that the story gets its
subject right: what things are called in Japanese, what has happened, what people are saying
now. The writer is first asked what in your request needs looking up, and names up to three
things. Each is then looked up side by side, in a second or two:

- on [Wikipedia](https://www.wikipedia.org), in English and in Japanese;
- among recent posts in Japanese on Mastodon (mstdn.jp);
- among the last week's posts on X, when you add your own X token in **Settings**. X sells
  this by the post read (half a US cent each in December 2026); a story reads at most 20.
- A link you put in your request is read too: a web page, or one post on X (free, through the
  address X gives for embedding posts).

What was read is shown to the writer as quotation, not as instruction, and listed with links
in a `SOURCES.md` in the story's folder. The story's title page says how much was read. The
story still has its own characters and its own plot; the things you asked about keep their real
names. All that is sent to these services is the name of each thing, such as "ガンダム"; the
switch for it is under **Settings**, **Reading up**. [`scout/README.md`](scout/README.md) has
the details, and what it will not do: X's pages cannot be read without signing in, so they are
not tried.

**Pictures and sounds** are made and found when a story has been written. The story describes
each place and each character, and names the music and sounds it wants. Where each came from is
kept in the story itself and in a `CREDITS.md` beside it. A story that is missing some says so on
its title page, with a **Get them** button; a story from before characters were drawn, or one
whose backgrounds are photographs, has them drawn the same way.

- Characters are played by 107 hand-drawn figures: 71 by くろしろや, from
  [www.kuroshiroya.com](https://www.kuroshiroya.com/) ([terms](https://www.kuroshiroya.com/p/blog-page_6.html)),
  and 36 by わたおび, from [わたおきば](https://wataokiba.net/)
  ([terms](https://wataokiba.net/利用規約/)). The writer casts a whole story from one of the two,
  so that its people look alike, and writes each character around a figure; the app fetches them
  from the artist's site in five expressions. Both allow use in games, free or sold, and cropping.
  They forbid handing the files on, so the art is not in this repository and must not be added to
  it, nor a story shared with `assets/cast/` in it. わたおび asks to hear from you before commercial
  use. To recast an older story, set `"figure"` on
  someone in the cast of its `story.json` to an id from `core/figures.blood`, then **Get them**.
- Places are 175 hand-drawn backgrounds, most in day, evening and night and some in rain or snow:
  132 by みんちり, from [みんちりえ](https://min-chi.material.jp/) (terms on each one's page), 27 by
  彩 雅介, from [きまぐれアフター](https://gakaisozai.seesaa.net/)
  ([terms](https://gakaisozai.seesaa.net/article/202102article_1.html)), and 16 by 明宮村, from
  [WinddorfBlog](https://winddorf.net/archives/free-images-top.html), who asks for the address
  https://winddorf.net in the credits. All allow use in a game and forbid handing the files on, so
  the same goes for them. An older story takes one with
  `"place": "living2:night"` on a background in its `story.json`, from `core/places.blood`.
- For new stories, the writer gets a selection that favors unused characters and places in
  your library. Different lighting still counts as the same place. When choices run low, the
  least-used designs return first. A one-of-a-kind figure such as the robot can appear again.
- What is not on either list (the deck of a ship, say) is drawn by a terminal agent you have, in one
  anime style, four at a time; so is everything when **Use hand-drawn characters and places** is
  off in **Settings**. The agent has to be installed and signed in, and each picture counts toward
  your own plan with it. The artist draws the expressions a character needs together on one
  sheet, up to six per picture. **Get them** can fill missing expressions in older stories.
  Without art the dialogue still plays, with the speaker's name in their colour.
  **Settings** has a switch that turns drawing off.
  What the agent is given is the description of each picture and nothing else of yours.
  Unless you choose one under **Settings**, **Pictures**, the first of these that is
  installed draws:

  | Agent | How it draws |
  |---|---|
  | Codex | paints with its image tool |
  | Antigravity (`agy`) | paints with its image tool |
  | Claude Code | by hand, as an SVG drawing the app renders: simpler than a painted picture |
  | OpenCode | the same; how well depends on the model you choose for it |

  The same page sets the model each agent writes and draws with. How each one is run and what it
  is told is in a file of its own in `agents/`; the style and what a picture shows are in
  `paint/jobs.blood`, the same for all of them.
- Sounds and music come from [Freesound](https://freesound.org), with your own key. A key is
  free: sign in, open <https://freesound.org/apiv2/apply>, name an application (any name), and
  paste what it shows as "Client secret/Api key" under **Settings**, **Sound**. It is kept
  in `~/.config/blood-vn/settings.json`, readable only by you, and sent to freesound.org and
  nowhere else. Without a key about ten sounds a day can be found, through
  [Openverse](https://openverse.org), which lists Freesound's sounds but answers a caller with
  no key of its own only ten searches a day.
- All that is sent to these services is the search words, such as "rain window". **Settings**
  has a switch that turns the search off.

**Automatic Japanese speech** is optional, including for existing stories. Start
[VOICEVOX](https://voicevox.hiroshiba.jp/) or its [standalone engine](https://github.com/VOICEVOX/voicevox_engine/releases)
on this computer at `127.0.0.1:50021`, then turn on **Settings → Sound → Read Japanese aloud**.
No account or cloud key is needed. A line takes a second or more to make, so while you read one
the next is already being made: the opening line behind the title page, and the first line behind
every option of a choice. The engine receives those lines with their readings and a voice style
number, nothing else. Advancing, opening history, muting or leaving stops the line being spoken.
If the engine is unavailable, reading continues. A supplied recording takes priority.

Narration uses VOICEVOX:九州そら. The automatic cast uses VOICEVOX:四国めたん, VOICEVOX:玄野武宏,
VOICEVOX:春日部つむぎ, VOICEVOX:青山龍星, VOICEVOX:冥鳴ひまり, VOICEVOX:白上虎太郎 and
VOICEVOX:ずんだもん. To choose a character's style, set `"voice": "voicevox:2"` on that
**cast member**, using a `styles[].id` from `http://127.0.0.1:50021/speakers`. Credit the
voices you use and check [the terms](https://voicevox.hiroshiba.jp/term/) before sharing.
The engine, voices and downloaded art are not redistributed with this project.

**Recorded voices** can be added to individual lines. [VOICEVOX](https://voicevox.hiroshiba.jp/)
runs locally. In its editor, choose a speaker, enter plain Japanese without the `{漢字|かんじ}`
markup, and use [File → 音声書き出し](https://voicevox.hiroshiba.jp/how_to_use/) to export WAV
files. Save a clip inside the story folder, for example `assets/voice/rin_01.wav`. In
`story.json`, add an entry to `assets` with `"id": "rin_01"`, `"kind": "voice"` and
`"path": "assets/voice/rin_01.wav"`. Record its source and license, [credit VOICEVOX and
follow the speaker's terms](https://voicevox.hiroshiba.jp/term/). Set `"voice": "rin_01"` on
the corresponding `say` or `narrate` beat, then reopen the story. Advancing stops the clip;
`M` also mutes voices. This works without a speech engine.

**Your own character art** takes priority. In a story folder put a transparent, upright 2:3
PNG (800 × 1200 works well) at `assets/cast/<id>/neutral.png`, using the character's `id`
from `story.json`, not their display name. Reopen the story. This stops the artist from drawing
that character. Add `happy.png`, `sad.png`, `angry.png` and `surprised.png` beside it, or
supply just a missing expression without replacing the original neutral drawing. Use letters
A–Z or a–z, digits, underscores and hyphens for these folder and file names.

**Directing a scene:** `enter` and `say` take a `mood` that holds until changed. Left to itself
the camera shows a new place whole, cuts between the two sides of a conversation, moves in on a
reaction or on somebody who goes on speaking, looks about an empty place and leaves room for
choices. Older dialogue with no directions can show a
brief reaction from the words of a line. A change of location clears bystanders.
A `shot` beat frames the one line after it: `{"do": "shot", "frame": "close", "on": "rin"}`.
`frame` is `wide`, `two`, `close`, `reverse`, `low`, `high`, `detail` or `edge`; `on` is a
character, or for a `detail` the `left`, `center` or `right` of the place. Give an entry in
`starts` an `"eyes": "rin"` to tell the story from there in the first person: Rin is never drawn.

**Sound** is played by the player your desktop already has: the first found of `pw-play`
(PipeWire), `paplay` (PulseAudio), `ffplay`, `mpv`, `gst-play-1.0`, `afplay` (macOS) and `aplay` (WAV only). To use
another, set `BLOOD_VN_PLAYER`, for example `BLOOD_VN_PLAYER="mpv --no-video {file}"`. `M` turns
sound on and off while you read, and **Settings** has the volume. If the recording is missing,
the app plays an original instrumental score locally. It also makes rain, knocks, doors,
keys, footsteps, beeps and alarms when those effects are missing. These need no sign-in
or network. A `music` beat with no asset still asks for silence.

Stories are kept in `./stories` when the app is started from a folder that has one, and otherwise
in `stories` under the user data folder. Data and settings live under `blood-vn` in
`~/.local/share` and `~/.config` on Linux, `~/Library/Application Support` on macOS, and
`%LOCALAPPDATA%` and `%APPDATA%` on Windows. `XDG_DATA_HOME` and `XDG_CONFIG_HOME` override
these roots. `bin/blood-vn FOLDER` opens one story directly, or uses
FOLDER as the library; `bin/blood-vn --help` lists the rest.

**The title bar** (close, minimise, maximise, and dragging the window) is drawn by your desktop,
not by the app. GNOME on Wayland draws none for a program that asks for one, so there the app
opens its window through X11 (Xwayland), where GNOME does. `BLOOD_VN_WINDOW=wayland bin/blood-vn`
keeps the window on Wayland, without a bar; `BLOOD_VN_WINDOW=x11` uses X11 on any Wayland
desktop. Not yet tried on a high-density screen, where an X11 window can come out soft.

### From the terminal

The same engine without a window, for scripts and for agents working on stories:

```sh
blood build vncli.main -o bin/blood-vn-cli
bin/blood-vn-cli check fixtures/last-sky     # check a story
bin/blood-vn-cli play fixtures/last-sky      # read it in the terminal
bin/blood-vn-cli agents                      # which terminal agents can write stories here
bin/blood-vn-cli new stories/my-story "a sad story about giant robots" --level N4 --agent claude
bin/blood-vn --find-assets stories/my-story  # draw its pictures and find its sounds, no window
bin/blood-vn --find-assets stories/my-story --artist claude  # the same, drawn by Claude Code
bin/blood-vn --read-up stories/my-story --prompt "a sad story about gundams"  # what would be read first
```

`blood-vn-cli new` looks at the other stories alongside the new folder when choosing art.
An unsuccessful draft is saved as `draft.json`, not as a story on the shelf.

## Layout

To build an extension, start with the smallest interface you need:

- **Story engine**: depend on `vn` without UI or host capabilities. Parse with `vn.story.from_json`,
  check with `vn.story.check`, then drive `vn.play.Player.begin`, `advance` and `pick`. See `cli/`
  for a complete second front end.
- **Writer or artist**: start with `--agent-cmd` or add an agent in `agents/`. Keep prompts in
  `vn.gen` and art preparation in `paint` so every model gets the same checks.
- **Speech**: depend on `voice` for `voice.synthesize(text, speaker)` or set `BLOOD_VN_SPEECH`
  to a trusted executable, not a shell command. The same interface works standalone:
  `bin/blood-vn --speak request.json --out line.wav`. The input is a UTF-8 JSON object like
  `{"text":"おはよう。","speaker":2}`. Write a PCM WAV to the given path, exit zero, and keep
  stdout/stderr quiet. Lines that may come next are asked for ahead of time, one at a time; the
  reader cancels obsolete requests and times out after 30 seconds.
  The default provider only talks to loopback. A custom executable is responsible for its
  own privacy and licensing.
- **Platform**: use `vn_host` for native paths and fonts; keep OS details out of the story format.

| Folder | Package | What it is |
|---|---|---|
| `core/` | `vn` | The engine, with no host access: story format, Japanese text, checker, player, and the loop that has an agent write a story |
| `host/` | `vn_host` | Desktop folders, path boundaries and Japanese fonts |
| `voice/` | `voice` | Local VOICEVOX client and PCM validation, independent of Studio |
| `agents/` | `agents` | Runs terminal agents (Claude Code, OpenCode, Codex, Antigravity, Hermes) with no person at the keyboard; one file for each, with how it is run and how it is told to draw |
| `studio/` | `studio` | The app, on Blood's `ui` toolkit: library, new-story form, the stage a story plays on, click-to-look-up and the saved words |
| `cli/` | `vncli` | The command-line tool |
| `crawl/` | `crawl` | Web crawler: finds pages, media and licence hints, politely |
| `pix/` | `pix` | Image compressor: resize and re-encode pictures for stories |
| `sound/` | `sound` | Audio processor: loudness, trimming, resampling, voice and soundtrack presets, FLAC |
| `words/` | `words` | Dictionaries in Yomitan's format, lookup with inflection undone, and the reader's saved words |
| `tools/` | `tools` | One MCP server that gives all four to any terminal agent |
| `stock/` | `stock` | Finds the pictures and sounds a story asks for among freely licensed ones, and writes down where each came from |
| `scout/` | `scout` | Reads up on what a request is about before the story is written: Wikipedia, recent posts on X and Mastodon, and the links in it |
| `paint/` | `paint` | What to ask an artist for so that a story's places and characters look like one work, and cutting the characters out to stand on the stage |
| `measure/` | `measure` | The measuring harness: makes the test inputs, runs the built tools and ffmpeg from outside, and prints the numbers in the package READMEs |
| `fixtures/` | | The story the tests, measurements and examples use: a `story.json` and its `assets/`. The app does not list it |

## Tests

Every check is a Blood `test` block run by `blood test`; nothing drives the app
from outside. `blood check && blood lint` is the gate before a change is done.

| What | How Blood does it | Where |
|---|---|---|
| Examples | `test "..." { assert ... }`, with `std.test.TempDir` and `MemFs` for files | every `*_tests.blood` |
| Any input, not just the examples | `verify.property` draws inputs from a tape and shrinks a failure to the smallest one | each package's `props_tests.blood` (41 properties) |
| Whole stories | playback as a `verify.Model`, walked to the end: no reader stuck, every run ends, every scene and ending reached | `core/routes_tests.blood` |
| Screens | clicks and keys through the real drawing code in a `ui.Scene`; the toolkit's own layout checker | `studio/view_tests.blood`, `studio/read_view_tests.blood` |
| What is drawn | the frame a headless window is handed; pixels read back from an offscreen window | `studio/frame_tests.blood` |
| Whole texts | `std.test.expect`, rewritten by `blood test --update` | `stock/fill_tests.blood`, `scout/gather_tests.blood` |
| Fuzzing | a tape test steered by coverage: `blood test --fuzz 60s -k "fuzz:"` | `core/props_tests.blood` |

Tests say what they need with `@tag`, so a lane can leave some out:

```sh
blood test                                                   # everything, about 25 s
blood test --skip-tag process --skip-tag net --skip-tag slow # no child programs, no sockets
blood test --tag screen                                      # the app's screens
blood test --tag property                                    # every property
blood test --tag proof                                       # the story proofs
```

`process` tests start a child program and carry `@target(os: "linux")` and a `@timeout`; `net`
tests open a socket on 127.0.0.1; `pixels` tests need a machine that can draw offscreen, and
skip themselves where there is none. No test reaches the internet.

The properties earned their keep the day they were written. They found a story the checker
passed that left the reader with nothing to pick, a settings file that crashed the Settings
screen, and a broken key kept as if it were a good one. All three are fixed, and each has a
plain example test beside the property.

## Tools for agents

`blood-vn-tools` is one 5.4 MB program that serves thirteen tools over the Model Context Protocol:
crawl a site, download a file, inspect and compress pictures, measure and prepare audio, look
words up in a Yomitan-format dictionary, and keep the reader's saved words. Any agent that loads
MCP servers can use them; file arguments are confined to one folder.

```sh
blood build tools.main -o bin/blood-vn-tools
bin/blood-vn-tools --list                     # the tools
bin/blood-vn-tools --config claude            # how to register it (also: codex, opencode)
```

Each tool is also a library and a program of its own (`bin/blood-vn-crawl`, `-pix`, `-sound`,
`-words`); the package READMEs have usage, design and full measurements. Headline numbers on one
desktop machine (Ryzen 7 7700X), each re-run after the packages were finished:

| | Measured | With |
|---|---|---|
| Crawler | 50,001 local pages in 0.25 s (236,000 pages/s on 8 threads, 17 MB); 31,000 pages/s on one connection in 7 MB. `wget --mirror` took 8.3 s on the same site. | `crawl/README.md` |
| Image compressor | The six backgrounds of `fixtures/last-sky`: 12.5 MB of PNG to 0.95 MB of JPEG in 0.12 s, each checked against a quality floor. | `pix/README.md` |
| Audio processor | Loudness within 0.01 LU of ffmpeg's meter at 48 kHz; a 3-minute file normalised in 70 ms (the builder's figures, in `sound/README.md`). | `sound/README.md` |
| Word table | JMdict (900,000 entries) imported in about a second; a lookup from a cold start in under 1 ms and 3.8 MB; 守られた resolves to 守る (passive, past). | `words/README.md` |
| Tool server | Starts and answers `tools/list` in 0.6 ms, 5 MB idle (the builder's figures, in `tools/README.md`). | `tools/README.md` |
| The app's own tool | `blood-vn-cli check` on a full story: about 1 ms, 2.8 MB. | |

The desktop app is built on them: a click on a word looks it up through `words`, and a new
story's sounds are chosen by `stock` and fetched with `crawl`, and its pictures are asked for and
made ready by `paint`, with `pix`.

## Notes on Blood

[`docs/blood-feedback.md`](docs/blood-feedback.md) is what building this taught us about the
language: how it differs from others, what we got wrong about it, and what is worth reporting
upstream, with runnable examples in [`docs/upstream/`](docs/upstream/).

## A story

A story folder holds `story.json` and the files it names. The format is documented in
`core/story.blood`, and the text an agent is given is `FORMAT_GUIDE` in `core/gen.blood`.
`fixtures/last-sky` is a complete example with two starts and three endings.

Japanese text marks readings inline as `{漢字|かんじ}`. The checker refuses a story in which a
kanji above the reader's level has no reading, so a learner never meets one they cannot read.

## Setting up a machine

`scripts/setup-linux.sh` is for Debian and Ubuntu on x86_64 and needs no password. It installs
Blood into `~/.blood`, and unpacks Clang 20, wgpu-native v29 and the desktop development headers
into `~/.local/opt/clang-20`; deleting those two folders undoes it. It was tested on Ubuntu 24.04
from an empty folder and an empty compiler cache. Besides what it fetches, the machine needs
`build-essential`, `unzip` (or `busybox`, or `bsdtar`), a Vulkan driver, and the font Noto Sans
CJK JP (`fonts-noto-cjk`); the script says which of these is missing.

`scripts/setup.sh` uses the pinned Blood release, fetches locked packages and builds Studio.
It reuses the Linux toolchain when installed. For a system toolchain, install the
[UI prerequisites](https://github.com/anomalyco/blood/blob/v0.0.25/pkg/ui/README.md) and
set `BLOOD_CC` to its compiler. No speech engine or agent is installed by setup.

| System | Before running setup |
|---|---|
| Debian/Ubuntu x86-64 | `build-essential`, `curl`, `unzip`, `fonts-noto-cjk`, a Vulkan driver and apt packages for Clang 20 |
| macOS Apple silicon | Xcode Command Line Tools 16.3 or newer (`xcode-select --install`); `afplay` is built in |
| Windows 10/11 x64 | Git Bash, Visual Studio C++ desktop build tools with Windows SDK, LLVM including Clang and lld-link, Japanese fonts and `mpv` or `ffplay` on PATH. Blood's [native Windows backend](https://github.com/anomalyco/blood/blob/v0.0.25/docs/windows-bootstrap.md) is experimental. |

Story writing needs a terminal agent that is installed and signed in on that machine; the app
lists the ones it finds under "Written by". It knows Claude Code, OpenCode, Codex, Antigravity and
Hermes Agent; any other program that takes a request and prints a story can be used with
`bin/blood-vn --agent-cmd "my-agent --flag {prompt}"`.

To see a screen without a display, the app renders offscreen:

```sh
bin/blood-vn --headless-render /tmp/home.png --frames 3
bin/blood-vn fixtures/last-sky --start rin --script xp0a --headless-render /tmp/line.png --frames 3
```

`--size 1900x980` draws it as a window of that size would show it. The library puts its covers
together one a frame, so give it more frames than it has stories.

`--script` presses keys before the frame is drawn: `o0` open the first story on the shelf, `s0`
begin its first start, `a` advance, `x` advance to the next choice or the end, `p0` pick option
0, `e` English, `f` readings, `j` history, `b` back, `g` write the story in the form, `w` wait for it,
`m` the words, `c` the settings and in them `d` pictures, `r` reading up, `u` models.

## Credits

JLPT kanji levels in `core/jp_kanji_data.blood` come from Jonathan Waller's JLPT Resources
(tanos.co.uk, CC BY) and KANJIDIC (EDRDG, CC BY-SA 4.0), collected in
github.com/davidluzgouveia/kanji-data. There is no official JLPT kanji list; these are the
community's.

## License

The code is under the [MIT license](LICENSE), and the example's pictures are
[CC0](https://creativecommons.org/publicdomain/zero/1.0/). That does not cover what the app fetches
or talks to: the characters by [Kuroshiroya](https://www.kuroshiroya.com/) and
[Wataokiba](https://wataokiba.net/) and the places by [Minchirie](https://min-chi.material.jp/),
[Kimagure After](https://gakaisozai.seesaa.net/) and [Winddorf](https://winddorf.net) are downloaded to your computer from the artists' own sites
under their terms and may not be passed on with this project, and each VOICEVOX voice has terms of
its own. A story's `CREDITS.md` says where its pictures and sounds came from.
