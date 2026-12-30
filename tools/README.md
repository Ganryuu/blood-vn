# tools

The four tool packages of blood-vn, served to coding agents as one program. `blood-vn-tools`
speaks the [Model Context Protocol](https://modelcontextprotocol.io) on standard input and
output, so any agent that can load an MCP server (Claude Code, Codex, OpenCode and others) can
crawl a site for media, shrink pictures, prepare sound, and look up and save Japanese words
while it writes a story.

It is one native file of 5.5 MB that links nothing but libc. The crawler with its HTTP and TLS,
the image codecs, the audio processing, FLAC, the dictionary store and the protocol itself are
all [Blood](https://github.com/anomalyco/blood) code inside it. Started by an agent, it has
answered `tools/list` 0.6 ms later and sits in 5 MB of memory until it is called.
[The numbers](#measured), and how they were taken, are below.

## Build and run

```sh
. ./env.sh
blood build tools.main -o bin/blood-vn-tools
blood test tools                     # 44 tests, none leaves the machine

bin/blood-vn-tools --list            # the tools, one line each
bin/blood-vn-tools --config          # how to register it with Claude Code, Codex and OpenCode
bin/blood-vn-tools --help
```

```
blood-vn-tools [--root DIR] [--data DIR] [--allow-private]     serve MCP on stdin and stdout
```

| Option | Default | |
|---|---|---|
| `--root DIR` | the folder it is started in | The one folder the tools read and write files in |
| `--data DIR` | `$XDG_DATA_HOME/blood-vn/words`, else `~/.local/share/blood-vn/words` | Dictionaries and saved words, the same folder `blood-vn-words` and the app use |
| `--allow-private` | off | Lets the crawler reach private and loopback addresses, for a site on this machine |

An agent starts the program itself once it is registered; nobody runs it by hand. While it
serves, nothing but protocol messages goes to standard output, and it writes nothing to
standard error unless it cannot start. It stops when its input is closed.

The dictionary tools need a dictionary: `blood-vn-words import JMdict_english.zip` (see
`words/README.md`). Without one, `lookup_word` and `scan_text` fail with a message that says
how to install it.

## The tools

Optional arguments are in brackets, with their defaults. A count or a pace outside its range
is brought inside it (`max_pages` 5000 is 200, `delay_ms` 0 is 250). A setting that would
change what is written (`format`, `quality`, a size, `loop_ms`) is refused when it is out of
range, and so is an argument the tool does not have, so a misspelled name is noticed.

| Tool | Arguments | What comes back |
|---|---|---|
| `crawl_site` | `url`, [`max_pages` 10, at most 200], [`max_depth` 1], [`delay_ms` 500, at least 250], [`max_media` 20 a page], [`max_seconds` 120] | Each page's address, status, title, counts of links and media, its first media (`url`, `kind`, `alt`) and licence hints; totals; what was skipped and why |
| `download_file` | `url`, `path`, [`max_bytes` 20,000,000] | One file fetched into `path`: bytes, content type, status |
| `image_info` | `path` | Format, width, height, bytes, transparency, greyscale, colour count |
| `compress_image` | `input`, `output`, [`max_width` 0], [`max_height` 0], [`format` `auto`: `auto` `jpeg` `png` `png8` `webp`], [`quality` 0: searched] | The file written, its format and size, how it compares with the input (MS-SSIM, PSNR), how many times smaller |
| `audio_info` | `path` | Format, sample rate, channels, seconds, loudness in LUFS, true peak, loudness range |
| `prepare_voice` | `input`, `output` | A voice line: one channel, rumble out, silence trimmed, -16 LUFS. Levels before and after, and each step taken |
| `prepare_soundtrack` | `input`, `output`, [`loop_ms` 0] | A music bed at -20 LUFS, with faded ends or, with `loop_ms`, made to loop |
| `mix_voice_over_music` | `music`, `voice`, `output`, [`at_ms` 0] | One file: the voice over the music, the music lowered while the voice plays |
| `lookup_word` | `term`, [`limit` 5] | Dictionary entries spelled or read exactly as `term`: reading, meanings, tags |
| `scan_text` | `text`, [`at` 0], [`limit` 8] | The word that starts at character `at`, longest match first, with its dictionary form and the inflections undone |
| `save_word` | `word`, [`reading`], [`meaning`], [`sentence`], [`story`] | The word as stored; a reading or meaning left out comes from the dictionary |
| `saved_words` | [`limit` 50] | The reader's saved words, newest first, and how many there are |
| `hardest_words` | [`n` 10] | The words the reader struggles with most, and `practise`: the same as `word:reading:meaning,...`, which is what the app's "Words to practise" box and `blood-vn-cli new --words` take |

Three things differ from the libraries' own command lines, on purpose:

- `crawl_site` has no way to ignore `robots.txt`, to leave the first page's site, or to reach
  a private address. It lists counts of links, not the links, and caps the media of a page.
- `compress_image` with `auto` writes the file under the chosen format's extension, as `pix`
  does: asked for `bg/hill.png` it may write `bg/hill.jpg`. The result's `output` is the name
  to put in the story.
- `lookup_word` matches exactly. A conjugated form (守られた) is for `scan_text`.

### What an answer looks like

Every answer has the facts as `structuredContent`, one JSON object, and two text blocks: a
sentence, then the same JSON. Agents differ in which they show their model: Claude Code 2.1
shows the structured content and nothing else (checked, see [Checked](#checked)), and a client
that knows only text shows the text. This way both get everything.

```json
{"content":[{"type":"text","text":"守られた is 守る (passive, past). First entry: 守る (まもる): to protect; to guard; to defend."},
            {"type":"text","text":"{\"text\":\"町は守られた。\", ...}"}],
 "structuredContent":{"text":"町は守られた。","at":2,"hits":[{"text":"守られた","chars":4,"base":"守る",
   "inflections":["passive","past"],"more":true,"entries":[{"term":"守る","reading":"まもる",
   "meanings":["to protect; to guard; to defend"],"tags":"1 v5r vt","score":1999800,"dictionary":"JMdict [2026-12-27]"}]}]}}
```

A tool that cannot do what it was asked answers with `isError: true` and one sentence that
says why, in the agent's own terms:

```
nowhere.png cannot be read: there is no such file or folder
format is `gif`; it must be one of auto, jpeg, png, png8, webp
line.mp3: the output must end in .wav or .flac
no dictionary is installed in /home/me/.local/share/blood-vn/words. Get one in Yomitan's format (...) and run: blood-vn-words import JMdict_english.zip --data ...
```

## Register it with an agent

`blood-vn-tools --config [claude|codex|opencode]` prints what to run or paste, with this
program's own path and the folders made absolute. It changes nothing itself.

```console
$ bin/blood-vn-tools --config --root stories
# Claude Code. Register it for the project you are in:
claude mcp add blood-vn -- /home/me/blood-vn/bin/blood-vn-tools --root /home/me/blood-vn/stories
# or put this in .mcp.json at the project's root:
{"mcpServers":{"blood-vn":{"command":"/home/me/blood-vn/bin/blood-vn-tools","args":["--root","/home/me/blood-vn/stories"]}}}

# Codex. Register it:
codex mcp add blood-vn -- /home/me/blood-vn/bin/blood-vn-tools --root /home/me/blood-vn/stories
# or put this in ~/.codex/config.toml:
[mcp_servers.blood-vn]
command = "/home/me/blood-vn/bin/blood-vn-tools"
args = ["--root","/home/me/blood-vn/stories"]

# OpenCode. Put this in opencode.json at the project's root (or ~/.config/opencode/opencode.json):
{"$schema":"https://opencode.ai/config.json","mcp":{"blood-vn":{"type":"local","command":["/home/me/blood-vn/bin/blood-vn-tools","--root","/home/me/blood-vn/stories"],"enabled":true}}}
```

For one run of Claude Code without registering anything:

```sh
claude -p "Look up 約束, then shrink bg/hangar.jpg to 320 pixels wide." \
    --mcp-config '{"mcpServers":{"blood-vn":{"command":"/abs/bin/blood-vn-tools","args":["--root","/abs/fixtures/last-sky/assets"]}}}' \
    --strict-mcp-config --allowedTools "mcp__blood-vn__lookup_word,mcp__blood-vn__compress_image"
```

How far each was tried on this machine is under [Checked](#checked).

## Safety

An agent chooses the paths and the addresses, and a page it read on the internet may have told
it which. So:

- **Files stay in one folder.** Every path argument is relative to `--root`, or absolute and
  inside it. Before anything is read or written the path is made real: `.` and `..` are folded
  and every symbolic link is followed, the last part's too (`std.sys.Fs.resolve`). If the real
  path is not inside the real path of the root, the call is refused: `../x`, `/etc/passwd`, a
  link to a file outside, a link to a folder outside, a link to a file that does not exist
  yet. The libraries are then given the real path, never the text that was sent.
- **Writes replace, they do not write through.** Pictures and downloads are written to a
  temporary file beside the target and renamed over it (`std.sys.Fs.write_atomic`), and the
  sound library does the same (`std.sys.Fs.write`). A rename replaces a name; it cannot change
  a file some other name points at.
- **Only ordinary files.** A folder, a device or a socket is not read or written over. A
  picture over 256 MiB or a sound over 1 GiB is refused before it is read, since both are held
  whole in memory.
- **The data folder is separate.** Saved words go to `--data`, which no path argument reaches.
  Reading the saved words of a reader who has none creates nothing.
- **The crawler stays polite and outside.** `robots.txt` is always obeyed, by `download_file`
  too. A crawl stays on the site it started on, waits at least 250 ms between two requests to
  it, fetches at most 200 pages and stops after `max_seconds`. Only `http://` and `https://`
  are fetched. Addresses on private networks and on this machine are refused, so a page
  cannot send the crawler into the network it runs in. No tool argument changes any of this;
  `--allow-private` is given where the server is started, by the person who registers it.
- **A tool failure is an answer.** Bad arguments, a missing file, a refused path, a site that
  does not answer: each comes back as a tool error and the server goes on serving.

What this does not cover is under [Limits](#limits).

## From Blood

```blood
let desk = tools.Desk { root: tools.Root.open("stories")?, data: "/home/me/.local/share/blood-vn/words" }
let result = tools.answer(desk, "lookup_word", r#"{"term":"約束"}"#)      // an mcp.Tool.Result
let real = desk.root.to_write("assets/bg/hill.jpg")?                     // or fails tools.Fault
```

| File | What is in it | Host access |
|---|---|---|
| `paths.blood` | `Root`: `open`, `locate`, `to_read`, `to_write`, `shown`; `within`, `as_written`; `Fault` | `std.sys.Fs`, to resolve and stat |
| `args.blood` | Each tool's arguments as a `@derive(std.Json)` struct, and the defaults and limits applied to them | none |
| `shape.blood` | What each tool hands back, cut down from the libraries' reports; `Reply` | none |
| `catalog.blood` | Names, descriptions and JSON schemas; `catalog()` for the session | none |
| `serve.blood` | One function a tool, `answer`, and `answer_web`, `answer_pictures`, `answer_sound`, `answer_words`, each needing only what its library needs | files, network, clock, tasks |
| `config.blood` | The text `--config` prints | none |
| `main.blood` | The command line and the loop | everything, provided here |

The protocol is Blood's `mcp` package, which is a state machine with no I/O: `mcp.Session`
answers `initialize`, `ping` and `tools/list` itself and hands each `tools/call` to the loop in
`main.blood` as a value. `mcp.stdio.Runner` moves the lines. So the tools are plain functions
from a tool name and a JSON string to an `mcp.Tool.Result`, and the tests call them that way:
on real files in a temporary folder, on a small dictionary built in the test, against a site
served on 127.0.0.1 from inside the test, and once through an `mcp.Session` fed by hand with
no standard input at all.

Calls are answered one at a time, in the order they arrive.

## Measured

AMD Ryzen 7 7700X (8 cores, 16 threads), 30 GB, Linux 7.0, Blood 0.0.25, default
`blood build`, 2026-12-28. The load average was between 1.2 and 1.4 during these runs. The
server is driven from outside by a Blood program, `blood-vn-measure` (this workspace's
`measure` package, `measure/tools.blood`), which speaks JSON-RPC to it over a pipe as a client
does. It also makes the scratch folder (the two sounds in it with ffmpeg 7.0.2) and reads peak
memory from GNU `time`. It writes only under the folder it is given, and it is a package of
its own so that `tools` and the libraries behind it are granted nothing for its sake. Apart
from the start-up table, the figures below are from an earlier version of it, which made the
same calls on the same files; this one was checked against it transcript for transcript.

```sh
blood build measure.main -o bin/blood-vn-measure
W=/tmp/tools-try
bin/blood-vn-measure tools setup $W /path/to/a/words/data/folder     # a tool folder, two sounds, a copy of the dictionary
bin/blood-vn-crawl-benchsite gen $W/site --pages 40
bin/blood-vn-crawl-benchsite serve $W/site --port 8931 --threads 2 &

bin/blood-vn-measure tools session measure/calls.json -- bin/blood-vn-tools --root $W/root --data $W/data --allow-private
bin/blood-vn-measure tools startup 300 -- bin/blood-vn-tools --root $W/root --data $W/data
bin/blood-vn-measure tools peak "lookup_word" bin/blood-vn-tools --root $W/root --data $W/data -- '{"name":"lookup_word","arguments":{"term":"約束"}}'

# The checks under "Checked": leaving the tool folder, and damaged files.
bin/blood-vn-measure tools session $W/escape.json -- bin/blood-vn-tools --root $W/root --data $W/data --allow-private
(cd $W/outside && sha256sum -c ../outside.sha256)
bin/blood-vn-measure tools damaged $W/root 1000 $W/root/bg/hangar.jpg $W/root/small/hangar-palette.png \
    $W/root/raw/voice.wav $W/root/voice/line-01.flac -- bin/blood-vn-tools --root $W/root --data $W/data
```

The dictionary is JMdict for Yomitan of 2026-12-27 (530,128 entries, 58.7 MB on disk).

**Size.** `bin/blood-vn-tools` is 5,515,680 bytes, stripped, and `ldd` lists libc and nothing
else. The four tools as four programs are 7,550,592 bytes together (`blood-vn-crawl`
2,451,872, `blood-vn-pix` 2,169,248, `blood-vn-words` 1,919,392, `blood-vn-sound` 1,010,080).

**Start-up.** `tools startup` starts a fresh process, writes `initialize`, the `initialized`
notification and `tools/list` to it, and stops the clock when the 13 tools have been read back
(14,806 bytes). 300 processes (this table was measured on 2026-12-29, load average 0.7):

| | median | best | 95th percentile |
|---|---:|---:|---:|
| Started, to `tools/list` answered | 0.55 ms | 0.52 ms | 0.77 ms |
| Started, to exited after its input was closed | 0.71 ms | 0.68 ms | 0.99 ms |
| `/bin/true` started and reaped the same way | 0.31 ms | 0.28 ms | 0.44 ms |

So about 0.2 ms of the 0.55 is the server and the rest is the cost of creating any process.

**Memory.** Maximum resident set size of one process that answers the handshake, `tools/list`
and the calls named, from `/usr/bin/time -v` (`tools peak`). The pictures and sounds are the
ones `tools setup` makes.

| Calls | Peak |
|---|---:|
| None: handshake and `tools/list` only | 4,776 to 5,084 KiB over ten runs |
| `lookup_word` | 6,052 KiB |
| `scan_text` at each of 7 characters | 6,580 KiB |
| `save_word`, `saved_words`, `hardest_words` | 6,184 KiB |
| `image_info`, a 1280x720 JPEG | 9,576 KiB |
| `compress_image`, that JPEG to 640x360, `auto` | 11,236 KiB |
| `compress_image`, that JPEG at full size, `auto` | 21,924 KiB |
| `audio_info`, 3.5 s of stereo WAV | 7,568 KiB |
| `prepare_voice`, the same to FLAC | 8,048 KiB |
| `prepare_soundtrack`, 8 s of stereo WAV to a looping FLAC | 10,556 KiB |
| `crawl_site`, 4 pages of the local site | 6,244 KiB |
| `download_file` from the local site | 6,180 KiB |
| All 15 calls of `measure/calls.json` in one process | 15,984 KiB |
| `/bin/true`, for scale | 1,256 KiB |

In one long session (read from `/proc/PID/status` between calls) the server had one thread and
4,928 KiB resident after the handshake, 21,648 KiB after a full-size `compress_image`,
22,264 KiB after a `prepare_soundtrack`, and the same 22,264 KiB after 200 further lookups:
memory a call needed is kept by the process, not handed back. The thread pool starts with the
first sound call (14 threads here) and stays.

**Time for one call**, from the request being written to the reply being read, in the session
`tools session` prints (one run):

| Call | Time |
|---|---:|
| `lookup_word` 約束, `scan_text` 守られた | 0.2 ms each |
| `saved_words`, `hardest_words` | 0.2 to 0.5 ms |
| `save_word` | 4.0 ms the first time (the table is created), then 0.8 ms |
| `audio_info`, 3.5 s stereo | 1.9 ms |
| `image_info`, 1280x720 JPEG | 3.2 ms |
| `prepare_voice`, 3.5 s stereo WAV to mono FLAC | 4.9 ms |
| `compress_image` to 320x180 palette PNG | 6.1 ms |
| `prepare_soundtrack`, 8 s to a looping FLAC | 10.1 ms |
| `mix_voice_over_music`, two FLACs to a 7 s FLAC | 16.3 ms |
| `compress_image` 1280x720 to 640x360, `auto` (156,014 to 8,223 bytes) | 23.6 ms |
| `download_file`, local site | 250 ms: `robots.txt`, the wait between two requests, the file |
| `crawl_site`, 4 pages, `delay_ms` 250, local site | 1000 ms: paced, not working |

The speed of each library on larger inputs is in its own README.

## Checked

- **`blood test tools`: 44 tests.** Path confinement on a real temporary folder with links to
  a file outside, a folder outside and a file that does not exist; every tool's defaults and
  limits; that no schema offers a switch for `robots.txt` or private addresses, and that each
  schema names exactly the arguments its tool decodes; result shaping; `--config` output parsed
  back; the command line. The tools are called on real pictures and sounds, on a dictionary of
  four words built in the test, and against a site served on 127.0.0.1 inside the test
  (crawl, download, a path `robots.txt` closes, a 404, the same site refused without
  `allow_private`). One test feeds an `mcp.Session` by hand and reads the JSON it queues.
- **A scripted session against the built program** (`blood-vn-measure tools session` with
  the workspace's `measure/calls.json`): `initialize`, `tools/list`, then 15 calls across the
  four families.
  All answered. The files written were read back by other software: Pillow opened the JPEG as
  640x360 and the palette PNG as 320x180, and ffmpeg's `ebur128` measured the voice line at
  -16.0 LUFS and the music at -20.0 LUFS.
- **Leaving the tool folder** (`escape.json`, which `tools setup` writes): 16 calls that try
  `../`, absolute paths, a link to a file, a link to a folder and a `file://` address, for
  reading and for writing, through the picture, sound and download tools. All 16 were refused
  as tool errors; the folder outside held the same two files with the same checksums
  afterwards. An absolute path that is inside the folder was accepted, as it should be; an
  argument no tool has (`allow_outside`) and a tool that does not exist were refused.
- **Without `--allow-private`**, `crawl_site` and `download_file` on `http://127.0.0.1:8931/`,
  `http://localhost:8931/`, `http://192.168.1.1/` and `http://[::1]:8931/` were refused
  (`private address 127.0.0.1 for localhost is not allowed`). On the internet, one call: `crawl_site` of `https://example.com/` with
  `max_pages` 1 answered 200 with the title "Example Domain", over TLS, in 525 ms. That is two
  requests, `robots.txt` and the page, and all that these tools sent to any site.
- **Claude Code 2.1.358**, one real run with `--mcp-config`, `--strict-mcp-config`,
  `--tools ""` and only `mcp__blood-vn__lookup_word` and `mcp__blood-vn__compress_image`
  allowed, asked to look up 約束 and to compress `bg/hangar.jpg` into `cc/hangar.png` at most
  320 pixels wide. It listed all 13 tools, called `lookup_word {"term":"約束","limit":1}` and
  `compress_image {"input":"bg/hangar.jpg","output":"cc/hangar.png","max_width":320}`, and
  answered: 約束 is read やくそく, "promise"; the picture was written to `cc/hangar.jpg` ("the
  tool chose JPEG, so not `.png`"), 320 x 180, 2,490 bytes, 62.66 times smaller. The file is
  there and Pillow reads it as a 320x180 JPEG. The tool results Claude Code handed its model
  were the `structuredContent` JSON alone.
- **Codex 0.147.0:** the printed `codex mcp add` line, run with `CODEX_HOME` set to a scratch
  folder, added the server, and the `config.toml` Codex wrote there is the table `--config`
  prints. `codex mcp list` showed it as enabled. No Codex model call was made.
- **OpenCode 1.18.22:** the printed entry, saved as `opencode.json` in a scratch folder, made
  `opencode mcp list` report `blood-vn connected`: it started the server and completed the
  handshake. No OpenCode model call was made.
- **Damaged files** (`blood-vn-measure tools damaged`): 1,000 damaged copies of a JPEG, a PNG,
  a WAV and a FLAC (bytes changed, cut short, runs overwritten, pieces removed), each given to
  two tools. Of 2,000 calls 64 answered and 1,936 failed as tool errors; the server was still
  up at the end. Lines that are not JSON, a call before `initialize` and arguments of the wrong
  type were each answered with an error and the next request served.

## Limits

- **A trap ends the server.** Blood stops a program on a bug it catches at run time (an index
  out of range, an overflow), and a program cannot catch that for one request and carry on. A
  thousand damaged files did not produce one, but a file that makes a codec trap would take
  the server down with exit status 101, and the agent would have to start it again.
- **Between the check and the use there is a moment.** A path is resolved and checked, and
  then used. Someone who can already write in the tool folder could swap a folder on the way
  for a link in between. Writes are renames, which limits what that can reach, but the tool
  folder should not be one that untrusted programs write to at the same time.
- **A hard link is not a symbolic link.** A second name inside the folder for a file outside
  it reads as an ordinary file. Making one takes access to both places already.
- **One call at a time.** A crawl of 200 pages at the default pace takes 100 seconds, and the
  server answers nothing else until it is done. It sends no progress messages and does not
  act on a cancellation until the call ends; `max_seconds` is what bounds a crawl.
- **`max_seconds` is checked as each page arrives**, so a crawl can run over by one request's
  timeout (30 seconds).
- **Memory is kept.** See [Measured](#measured): after a large picture the process stays at
  its peak. A sound is held whole, several times its size on disk.
- **Sound files are written readable by their owner only** (mode 0600), because that is how
  `std.sys.Fs.write` creates a file and the sound library uses it; pictures and downloads are
  0644.
- **`crawl_site` takes one address.** There is no way to allow a second host, which the
  crawler itself has (`--allow`).
- **What `download_file` writes is not looked at.** It may be an HTML error page saved as
  `.jpg`; `image_info` will say so.
- **Only Claude Code was run with a model.** Codex and OpenCode were taken as far as
  registering and, for OpenCode, connecting. What each shows its model of an answer was
  checked for Claude Code only.
- **Tool descriptions cost context.** `tools/list` is 14,806 bytes, which an agent pays for
  in every session that loads the server.
