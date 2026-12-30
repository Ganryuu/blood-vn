# Notes for the Blood team, from building blood-vn

Field notes from writing a real application in [Blood](https://github.com/anomalyco/blood) 0.0.25
on Linux x86-64: a desktop app, a command-line tool, and tool packages (web crawler, image
compressor, audio processor, dictionary and word store), about 20,000 lines in two days. Most of
the code was written by coding agents, so this is also a report on how the language holds up when
the author has never seen it before.

**Second edition, 2026-12-28.** The first edition listed twelve things to send upstream. We then
checked every statement in it: a minimal program using documented API only, run at the v0.0.25
tag and, where possible, against upstream `dev` at `d91143d`; a reading of Blood's source and docs
for intent; and a search of upstream's issues. Most of the twelve did not survive. Eight of our
statements were wrong or partly wrong, thirteen findings were already filed, four were already
fixed after the tag, and seven are documented design. Eight findings are new. This edition says
which is which, and [`upstream/`](upstream/) holds the programs and the drafts. A third round on
2026-12-29 (the UI kit, pictures from the internet, sound) and a fourth the same day (Blood's own
test directives: properties, proofs, fuzzing, screens) are near the end.

Upstream takes issues, not outside pull requests ("We're not taking outside pull requests; please
open an issue instead"), so "filing" below means an issue or a comment on one. **Nothing has been
filed.**

## What Blood does differently, and what that bought us

| | Blood | The usual alternative | What it meant here |
|---|---|---|---|
| Ownership | `mut` and `move` written at the call site, `view T` for borrows, no lifetime annotations | Rust: lifetimes and a borrow checker; Go, Swift, Java: a collector or reference counts | Agents new to the language wrote ownership-correct code from compiler messages alone. The call site shows what a function may change, which made review quick. |
| Must-use resources | `linear` types: a value that must be consumed exactly once, on every path | Rust: `Drop` runs implicitly and cannot fail; Go: `defer` by convention | The compiler refused to build until every exit path stopped or read the child process running an agent (`std.sys.IoChild`). The bug class "the app quit and left the agent running" is gone at compile time. |
| Effects | `needs { std.sys.Fs }` and `fails { E }` are part of a function's type; services are swapped with `provide { .. }` | Rust: `Result` plus traits or generics for injection; Go: interfaces and `context`; Java: checked exceptions for errors only | The story engine (`core/`) is declared `caps: []`: it cannot touch files, the network or the clock, and the compiler holds it to that. Tests run the real code against an in-memory file system or a fake clock with no mocking library. |
| Supply chain | Every package declares `caps`; a dependency gets only what the `Dep` line grants; C code needs `allow_ffi` | Cargo, npm, pip: any dependency can open sockets and read files | Adding the HTTP client printed exactly which permissions it and each transitive package needed. The image and zip packages take none. |
| Standard packages | HTTP/1.1 and 2, TLS 1.3, images, audio DSP, FLAC, an LSM store, zip, MCP, a GPU UI toolkit, all first-party and pinned to the compiler version | A registry of third-party packages of mixed quality | The four tool packages were built without one third-party dependency. There is also no registry: anything missing, you write. |
| Tooling | `check`, `test`, `lint`, `bench`, `profile`, `guide`, and greppable signature files for std and every package ship in one binary | Separate tools per job | An agent could find any function's signature with `grep`. `blood lint` caught swallowed errors and unsafe byte pushes that review would have missed. |
| Testing | Tests may `provide` fakes; property tests take a seed and a `std.Tape`; a VM engine runs tasks deterministically | Add-on libraries | "Any sequence of choices reaches an ending" is a fourteen-line property test in `core/play_tests.blood`. |
| Output | Native code through Clang; our binaries link only libc and are 1 to 3 MB | Go: larger static binaries with a runtime; Node and other scripting languages: an interpreter | The whole command-line tool is 974 KB and checks a full story in about 1 ms with 2.8 MB of memory. |
| Maturity | Pre-alpha: APIs change between releases, TLS is unaudited, Linux UI lacks IME and screen-reader support | Stable languages | The findings below. Nothing here should carry production secrets yet. |

The short version: Blood reads like a scripting language, is checked like Rust, and makes
dependencies and side effects visible in a way the mainstream languages do not. Its cost today is
immaturity, not design.

## What worked better than expected

- **Compiler messages name the fix**, more often than we noticed: asking for `"ABC".to_lower()`
  answers "use `s.lower()`". We missed that hint by cutting the output short, and wrote in the
  first edition that the function did not exist.
- **Speed of the loop.** `blood check` on the workspace is under a second warm; a full build of
  the GPU app from an empty cache took 7 s, including fetching and compiling the UI package's C.
- **Linear types are practical.** "Take it out of the `Option`, use it, put it back or consume it"
  is clunky to write and exactly right to read.
- **Offscreen rendering.** Every `ui` program accepts `--headless-render out.png`, so an agent with
  no display can look at its own window, and timers run in simulated time there.
- **A package can be tested at an unreleased commit** by pointing its `Dep` at
  `.Git { url, rev, path: "pkg/ui" }`, with the installed compiler. That is how the "fixed after
  the tag" rows below were confirmed by running, not by reading.
- **Upstream's tracker.** Thirteen of our findings were already there, most with a reproduction and
  several with a patch.
- **A screen can be clicked in a test, with no window.** `ui.Scene.open`, `ui.FakeShell` and
  `Scene.input_with` run pointer events through the app's real `draw` function, so
  `studio/view_tests.blood` sweeps clicks over the stage and collects the messages they send. It
  worked on the first attempt, and a real window under real clicks (xdotool on a private X
  display) sent the same messages. A nested `on_click` winning over its parent's is tested
  upstream, which is what let every character of a line be its own thing to click inside a stage
  that is itself one.
- **The linear rule caught a real leak in a test.** A `?` after a child-process handle was bound
  could have left the process running on failure; the compiler refused the test until the
  fallible setup came first.

## What we got wrong

These were in the first edition, or in our code comments, and are withdrawn.

| We said | What is true | How we know |
|---|---|---|
| On Linux, `Cmds.after` never fires in an idle `ui.Window.run_with` loop. | It fires. Our app had queued the timer with `ui.dispatch_prepare` / `ui.dispatch_commit` from outside a message; those are internal (their doc comments say so), and the effect was dropped. Upstream has since made them private. | [`upstream/timer`](upstream/timer/): a 60-line program on a private X display with real key presses and clicks, at the tag and at `d91143d`. |
| `--headless-render` cannot test timers; a live `--frames N` does not quit. | Timers fire in simulated time offscreen. `--frames` counts *presented* frames, so a window with nothing to redraw never reaches N: with a timer running, `--frames 20` quit after 4 s. | Same program. |
| `std` has no `to_lower`/`to_upper`, and tests have no way to fail with a message. | `std.text.lower` / `upper` (`s.lower()`), `std.test.fail_msg`, `std.test.assert_msg`. | Ran; `std/text/case.blood`, `blood guide testing`. |
| `kv` scan callbacks cannot stop on an error. | `scan_each_while` / `scan_prefix_each_while` exist, and `words/store.blood` already used one. | Ran. |
| A scoped `blood check pkg` fails on any error in a sibling package. | `check` with a path survives a sibling's *syntax* error. It is refused for an undefined name or duplicate definition, and `lint`, `build`, `run` and inline tests are refused in more cases. | A two-member workspace, eight commands by three kinds of error. |
| `for c in s.chars()` needs a typed binder for arithmetic. | Arithmetic and comparison work untyped; only *storing* the value (`Vec<u32>.push(c)`) needs `c: u32`. | Ran. |
| Opening a `kv` store "starts a write-ahead log". | It takes an exclusive lock and opens the existing log; nothing is written to a clean store. | `strace`. |
| The allocator maps slabs at three times the live heap. | Not reproduced: 1.0 to 1.6 times in small programs. Dropped. | Ran. |

## New findings

Each has a program that was run, exact output, and source lines, in the draft named. "Twice" means
the draft's own code was run again by a second party.

| | Finding | Kind | Evidence | Draft |
|---|---|---|---|---|
| 1 | A callback parameter called after moving a local that a `fork` had borrowed passes `blood check` and `blood lint`, then fails `build`, `test` and `run` with `BIR ownership rule UseUninit`. Calling the callback before the move builds. | Compiler bug; a new shape in the family of upstream #8017 and #569 | 12 lines, run twice, with five controls. Not run on `dev`. | [`B2`](upstream/drafts/B2-useuninit-callback-after-moving-fork-borrowed-local.md) |
| 2 | `kv.SstSink.install` returns an `OpenTable` whose linear field is private and whose only closer is private, so no code outside `pkg/kv` can compile a use of `SstSink`. | Bug in a public API | Run twice at the tag, and against `kv` at `d91143d`. | [`C6`](upstream/drafts/C6-kv-sstsink-install-unconsumable.md) |
| 3 | `kv.KvDb` has no read-only open: a second process gets `kv.Error.Locked`, so an app and a tool cannot read one store together. Single ownership is the stated design; nothing covers readers. | Feature request | Two processes, at the tag and at `d91143d`. | [`C5`](upstream/drafts/C5-kv-read-only-open.md) |
| 4 | `kv.SstReader.get_into` checksums the block on every read (the source says so) and has no in-memory index: 266 to 944 ns a read against 80 to 93 ns through `KvDb`. | Performance request | One million reads at three block sizes. | [`C7`](upstream/drafts/C7-kv-sstreader-verified-once.md) |
| 5 | `image.png_encode` cannot write 8-bit greyscale: a grey 1280x720 picture is 276,077 bytes as RGB against 148,571 as grey. (Palette output is upstream #9884.) | Feature request, or a comment on #9884 | Run at the tag and at `d91143d`. | [`C2`](upstream/drafts/C2-png-greyscale-output.md) |
| 6 | With one C header missing, building `ui` says only "clang failed without a verifiable depfile; compiler diagnostics withheld". `clang -M -MG` would name the header without leaking anything. | Diagnostics request; related to #8827 | Run; `compiler/emit/native/probe/external.blood`. | [`B8b`](upstream/drafts/B8b-withheld-diagnostics-hide-missing-header.md) |
| 7 | `panic("x")`, `unreachable()`, `todo()` and `assert(false, "msg")` get a bare `unbound_name` or a type mismatch, with no hint towards `std.test.fail_msg` or `assert_msg`, although many other foreign spellings get one. | Diagnostics request, small | Run; `compiler/syntax/parse_foreign.blood`. | [`B4`](upstream/drafts/B4-no-hint-for-panic-unreachable-assert-message.md) |
| 8 | `std.sys.Fs.write` and `write_text` are durable (two `fsync`s a call: 618 µs a file against 44 µs for `write_atomic`). The API doc says so; `blood guide std`, `perf` and `traps` do not. | Docs request, small | 2,000 files each way, `strace -c`. | [`B6`](upstream/drafts/B6-guide-note-fs-write-is-durable.md) |

One more, not yet drafted and minor: `ui.app.Runner.font` returns nothing where `ui.Window.font`
returns whether the face was found, so an app on the runner cannot tell that a font is missing.
No existing issue was found for it.

## Already filed upstream, where we could add evidence

| Ours | Upstream | What we could add | Draft |
|---|---|---|---|
| A pending timer keeps a `run_with` loop waking at display rate | #2727, open, reported on Wayland with a patch | X11 numbers at the tag and at `d91143d`: 1,287 `poll` calls in 10 s with a 1 s timer, 249 without | [`upstream/timer`](upstream/timer/) |
| Building `ui` downstream refuses headers given through a `BLOOD_CC` wrapper's `-I`; the README's wrapper only works from Blood's own repository | #5959, open | The layout that works without root (save the wrapper in `<prefix>/bin`, headers in `<prefix>/include`), and why the README's own check cannot catch it | [`B8`](upstream/drafts/B8-ui-wgpu-wrapper-header-trust-comment-5959.md) |
| Scoped commands are refused because of an unrelated workspace member | #9515 and #5673, open | The command-by-error table, including `lint` and inline tests | [`B1`](upstream/drafts/B1-scoped-commands-unrelated-member-comment.md) |
| No in-place binder for an `Option`'s payload | #9708, open, needs a decision | A nine-line `Option.modify` that needs no language change | [`B3`](upstream/drafts/B3-option-in-place-update-comment-9708.md) |
| JPEG encoder writes standard Huffman tables only | #1731, open, with a patch | Savings on nine pictures: 2.8 to 25.3%, median 10.6% (our first figure, "11 to 23%", was too narrow) | [`C1`](upstream/drafts/C1-comment-for-1731-jpeg-optimised-huffman.md) |
| No lossy format that keeps transparency | #5863, open | A soft-alpha sprite: 790 KB lossless against 46 to 64 KB lossy | [`C3`](upstream/drafts/C3-comment-for-5863-lossy-webp-alpha.md) |
| `zip` has no streaming reader | #2093, open | Memory on a real 15.7 MB archive | [`C9`](upstream/drafts/C9-comment-for-2093-zip-reader-memory.md) |
| A window on GNOME's Wayland has no title bar | #1901, open; #10828, #10829, #10830 for the calls an app's own bar would need | A run on mutter 46.2 with what it offers, the X11 window's frame and buttons exercised, and a stop-gap inside the host | [`C10`](upstream/drafts/C10-comment-for-1901-gnome-wayland-no-title-bar.md) |
| A text field's label is drawn as bright as its value | #533, open | Nothing new; still so at `d91143d` ([`upstream/uicheck`](upstream/uicheck/)) | |
| Japanese, Chinese and Korean text is boxes on Linux in the default font | #2861, open | Nothing new; still so at `d91143d` | |
| Palette PNG output | #9884, open | | |
| Storing a `chars()` element gives a vague type error | #2549, open, fix in review | | |
| `unwired_export` flags a library that also ships a program | #2257, open | Two opt-outs exist: `blood-lint.json`, or a `libs/` folder | |
| Test names share a namespace with functions | #2379 | | |

## Already fixed after v0.0.25

| Ours | Fixed by | Confirmed |
|---|---|---|
| `text_align: Center` is ignored for text that wraps, on Linux | #2267, PR #10486 | Run at `d91143d`: centred ([`upstream/uicheck`](upstream/uicheck/)) |
| Scaled JPEG decode is slower than full decode (it was, on every file: 34 ms against 8 ms) | #2500, PR #7271 | Run at `d91143d`: 5 ms |
| A fresh clone fails until `blood pkg fetch` | PR #8257, merged the day after the tag | Read |
| `ui.dispatch_prepare` / `dispatch_commit` could be called from outside the package | Now private | Building against `d91143d` |

## By design, and what we do about it

| | Where it is stated | In this project |
|---|---|---|
| `http`'s pooled client is HTTP/1.1; the batch call buffers bodies and times from batch start | `pkg/http/README.md` | The crawler drives `ClientReactorCore`, which is public but undocumented and may change. |
| `kv`: one owner per directory | `pkg/kv/README.md` | `words/` reads table files directly. |
| `zip`: 128 MiB total-inflated limit | `pkg/zip/README.md` | Raised through `zip.Options` for dictionaries. |
| `--lto thin` needs a compiler whose name matches `clang*` | The error message | Our wrapper is called `blood-cc`, so LTO is off. Renaming it is a to-do. |
| `blood profile --sample` needs `perf_event_paranoid` below 4 | The error message | `--heap-live` and `blood bench` were enough. |
| No `Stdio.println`: writing to stdout can fail, so it is `write_out` | The compiler's hint | |
| A raw string containing `"#` needs `r##"..."##` | Not in the guides | A one-line note in `blood guide language` would help. |
| A `Dep` must grant every capability the dependency's package declares, whichever of its functions are called | `blood guide packages`; the error names the missing ones | `words` is a library and a command-line program in one package, so the app grants `.Stdio`, `.Env` and `.Clock` to a library that only reads files. Splitting each tool into a library package and a program package would let a dependent grant less. Worth asking upstream whether `caps` could be stated per entry point. |
| A `priv` function's bare name is taken in every file of its namespace, test files included | `blood guide language`, "Definitions & visibility" | Two files each wanted a `priv fn scan`; one was renamed. The message names both files. |
| `std.sys.Fs.resolve` succeeds for a file that is not there; only the folders before it must exist | The doc comment on `Fs.resolve` | We used it as an existence check and started an import on a missing file; a test caught it. `Fs.exists` follows it now. |

## Leads not yet checked

Reported by the builders of the tool packages after the checks above, and **not verified**: no
minimal program, no search upstream. They are listed so they are not lost, not as claims.

- A trap in one request ends a long-running server (exit 101); there is no way to contain it.
- `mcp.Tool.Result.structured` fixes the text block to the JSON; a result with its own sentence
  plus structured content has to be built by hand.
- `std.json.Bad.format()` puts derive-internal names such as `Token.Str` into text a user sees.
- `?` on an `Option` is refused inside a test, and there is no unwrap for tests.
- A `const` string passed to a `move` parameter needs `.clone()`.
- `"\x89PNG"` in a `str` literal is refused without a pointer to `b"..."`.
- `std.sys.Fs.write` creates files with mode 0600 and `write_atomic` with 0644.
- No `std.os.current_exe()`.
- `http` needs `.Process` granted even for a program that starts no process.
- `audio.decode_wav` always returns stereo with no channel count or bit depth; `audio`'s WAV
  writers dither, so they cannot round-trip bit for bit; `audio.master_buffer_lufs` missed its
  target by 0.12 LU on one long file; `flac` has no parallel path.
- `@inline` was not honoured on one hot loop where `@inline(always)` was.
- Freed mid-size blocks stay resident on Linux until `std.mem.trim_heap()` is called (possibly
  upstream #5309 or #6255).
- `std.sys.Command.env` replaces the child's whole environment, so adding one variable means
  copying `Env.vars()` by hand (met while writing the measuring harness).


## Third round, 2026-12-29: the kit, pictures from the internet, and sound

The owner tried the app and asked why it did not use Blood's own design patterns, and why a
written story had no pictures and no sound. Answering that meant three pieces of work: moving
every screen to `ui.kit`, `ui.Theme` and `ui.tokens`; a package that finds freely licensed
pictures and sounds (`stock/`); and playing sound. What follows was met on the way. Nothing here
has been searched for in upstream's tracker yet, so none of it is a claim that it is new.

### Worked

- **The whole look moved to the kit in one pass.** Buttons, segments, cards, badges, switches,
  dividers, progress bars, `kbd` chips and callouts replaced hand-drawn ones, and every colour
  literal in the drawing files went (`studio/look.blood` holds what the kit has no word for).
  `ui.lint_layout` runs on a windowless `ui.Scene`, so a test lints every screen's layout, and a
  click sweep proves a kit button with `disabled` sends nothing (`studio/view_tests.blood`).
- **A capability boundary gave the design.** `stock` holds no network capability: `stock.fill`
  takes a function that fetches one address. Its tests hand it canned answers; the app hands it
  `crawl.fetch`. The package that decides what to download cannot itself reach the network.
- **`std.Json` reads another service's JSON with small structs.** Unknown keys are skipped, and a
  field typed `Option<T>` takes `null`. Three services' answers are read with a dozen fields each.
- **The linear rule again.** A sound that is playing is an `Option<std.sys.IoChild>` in a struct.
  Assigning a new child to the field was refused ("overwriting `d.music` would discard its
  unconsumed linear value"), which is a player left running that the compiler found. The fix the
  message names, `std.mem.replace`, became the one helper that swaps a child and stops the old.

### Gaps, each seen by us

| | Finding | How we know | What we do |
|---|---|---|---|
| 9 | **Nothing in `std` or Blood's packages plays sound.** `audio` synthesises and writes WAV and `flac` reads and writes FLAC, but no package reaches a sound card on any platform. | `git grep -il` for `alsa`, `pulseaudio`, `pipewire`, `coreaudio`, `AudioUnit`, `AVAudio` and `snd_pcm` over `pkg`, `std` and `docs` at the v0.0.25 tag matched six files, none of them audio (Brotli tables, PNG and zlib code, scrypt's "salsa"). | The app starts the desktop's own player (`pw-play`, `paplay`, ...) as a child for each sound, and starts music again when the child ends. So there is no mixing, no fading, and a short gap at a loop. |
| 10 | **No decoder for Ogg Vorbis or MP3**, which is what Freesound gives a key (its previews). | The package list: `audio` decodes WAV, `flac` FLAC. | Found sounds are kept as they come and cannot be trimmed or levelled by our own `sound` package. |
| 11 | **`std.Json` derive fails `Bad` on `null` for a field that has a default.** `{"filesize": null}` into `filesize: u64 = 0` is an error; a missing key is not. | Four probe tests, since deleted: unknown key passes, `null` into `Option<u64>` passes, `null` into `u64 = 0` and into `str = ""` fail. (This was an unverified lead in the second edition.) | Every field a service may send as `null` is an `Option`, with the default applied by hand. |
| 12 | **A `const` list of strings typed `[str]` is refused with `view_escapes`**, and the hint says to `.clone()`, which a constant cannot do. `[str; 32]` is accepted. | The compiler's output on `priv const FILLER: [str] = ["a", ...]`. | Sized arrays. The message could say so. |

### By design, as far as we can tell

- A layer can be provided only at `main` or a test. A helper that `provide`d
  `std.tasks.PoolTasks` and `http.DnsLookup` for one mode of the program was refused; the message
  names the fix (declare `needs` with the services, provide at `main`).
- A linear local bound in a test must be consumed before any later `?`, so tests of code that
  holds a child process collect what they saw, close the handle, and assert afterwards.

### Reported by the builder of the kit screens, with evidence, not re-run by us

- **Kit controls cannot draw Japanese on Linux.** They use the system face slots, `Window.font`
  binds only slots from `FACE_USER` up, and the Linux host has no fallback family: a badge or
  toast with kana or kanji draws boxes while ★ draws. Related to upstream #2861. Our `notice` and
  `tag` in `studio/look.blood` redraw the kit's callout and badge in the Japanese face.
- **`ui.kit.spinner` repaints the window at display rate while it is shown**: 397 CPU ticks in
  4 s on the writing screen under software Vulkan, against 37 for three dots moved by the app's
  own timer. The app uses the dots.
- **Kit cards have no hover or pressed state and cannot fill a height; `drawer` is modal only;
  `ui.kit.field` needs a `ui.TextField` in the app's state**, with no form over a plain `str`.
- A dependency already locked through another package needs `blood pkg lock` again when it is
  named directly ("exceeds its package.blood edge: the ref pin").
## Fourth round, 2026-12-29: Blood's own test directives

The owner asked whether the tests used Blood's test directives, and said everything should be
done in Blood. Every test already was a Blood `test` block run by `blood test`, but only the
plain kind: no tags, no timeouts, one seeded test, no properties. And the checks of the real
window had been done from outside, with an X server, a key-sending tool and a screen grabber.
This round moved all of it into `blood test` and used what the language and its packages offer.
The suite went from 431 tests to 479. As before, nothing here has been searched for upstream.

### Worked

- **Property tests found three real bugs on the day they were written.** `verify.property`
  draws inputs from a tape and shrinks a failure. (1) A story the checker passed that left the
  reader with nothing to pick: 40 draws shrunk in 226 replays to one option with one condition,
  `trust < 0`. The comment on `vn.play.Stuck` promised that a story the checker passes never
  does that. (2) The Settings screen trapped (`utf8_boundary`) on a settings file whose key held
  a non-ASCII character, because the mask cut it at byte 4. (3) A key that was not a key was kept
  on load. None of the 431 example tests had met any of them.
- **Model checking is a library, and it fit a visual novel.** Playback is a `verify.Model`
  (state: scene, beat, flags, what is on offer; actions: advance, pick), and
  `verify.spec(...).explore(...)` then `liveness(...)` prove each story on the shelf: no reader
  is stuck, every run of picks ends, and every scene and ending is reached following the flags
  (102 and 135 states). `verify.breaks(...).assert_caught()` is the test that the proof can
  fail: a hidden choice, a loop, and a counter that never stops are each caught, the last as
  `.Bounded` rather than a false "proved".
- **One tape, three uses.** The same `std.Tape` feeds `verify.property`, a `(seed, mut t:
  std.Tape)` test, and `blood test --fuzz 20s`, which steered by coverage (335 cases, a corpus
  of 54, 4,925 edges on the damaged-story target) and prints a `bt1_` token to replay a failure.
- **`@tag`, `@timeout`, `@target` do what they say**, several `@tag` lines stack, and
  `--tag`/`--skip-tag` select by them. `blood test --skip-tag process --skip-tag net --skip-tag
  slow` is a lane with no child programs and no sockets.
- **`std.test.expect` with `blood test --update`** wrote the expected text into the source at
  the call, and the next run passed. No snapshot files.
- **The window is testable without a window.** `ui.Window.headless` keeps the frame it is
  handed, so a test asserts that the stage draws one image at 0, 0, 1280 by 720. And
  `ui.Window.open(..., .Headless {})` with `flush_offscreen` and `read_pixels` gives real
  pixels inside `blood test` on a machine with no display: a PNG written to a story folder is
  loaded, drawn and read back as its own colour. That replaced the outside rig entirely.
- **`test_caps` and `test_deps`** let the core package stay `caps: []` while its tests read the
  story files and use `verify`. A `provide { std.sys.MemFs }` around a property gives the
  closure an in-memory file system with no change to the code under test.

### Gaps and rough edges, each seen by us

| | Finding | How we know | What we do |
|---|---|---|---|
| 13 | **A trap inside a property ends the run with no shrunk input and no token.** A property that returns false is shrunk and printed; one whose body traps is reported as the trap alone. | The `masked_key` failure printed `blood trap: utf8_boundary in studio:studio.masked_key` and a backtrace, with no draws; the two properties that returned false printed draws, a shrunk input and a `bt1_` token. | We read the trap site and wrote the example by hand. `std.test.run_child` exists, so a trial could run in a child. |
| 14 | **`blood guide testing` does not mention `std.test.expect`**, and `blood guide ui` mentions neither `ui.lint_layout` nor `read_pixels`. | `blood guide testing \| grep -c 'expect('` is 0; the other two likewise in `blood guide ui`. We found all three with `blood map --sig` and by reading the `ui` package's own tests. | Listed in `AGENTS.md` so the next author finds them. |
| 15 | **Coverage-guided fuzzing and shrinking properties are two mechanisms.** `--fuzz` steers a `(seed, mut t: std.Tape)` test, which runs in the VM; `verify.property` runs natively with a fixed number of trials. To have both we wrote the body once as a helper and called it from two tests. | `core/props_tests.blood`: `survives_damage` and its two callers. `blood guide testing` says tape parameters "run only in the VM". | Fine as it is; one switch that lets `--fuzz` drive a `verify.property` would remove the second test. |
| 16 | **A `simd<f32, 4>` cannot be indexed, and the message does not say how to read a lane.** | `rect[0]` on `ui.engine.ImageInst.rect`: "cannot index this type with `[]`; `x[i]` indexes an array, a slice, a `Vec` or an `Arena`". The answer, `std.simd.f32x4.to_array(v)[0]`, came from the `ui` package's tests. | A hint naming `to_array` or `lane` would do. |
| 17 | **Indexing an array literal of strings gives the right error and then a wrong one.** | `["a", "b"][t.pick(2)]` stored in a struct field: `view_escapes` (right: it needs `.clone()`), followed by `mut_place_empty` on the function's last line, which is not where anything is wrong. | Cloned through a helper. Same family as gap 12. |

### By design, as far as we can tell

- `blood pkg add` wants to be run inside a member's folder; at the workspace root it says so.
- `@derive(Clone)` on a plain struct is refused with the reason (non-linear types clone by
  their fields). The message is exact.
- `@target(os: ...)` names one system. We did not try whether two of them mean "either".
- `std.test.TempDir.new_in(".", prefix)` fails with "Invalid argument": the base has to be a whole
  path. And a test that fails by `?` leaves its temporary folder behind, since a failed test stops
  without running `defer`, as `std.test.skip` documents.

### Compared with other languages

In Rust the same suite would draw on five or six projects: `proptest` or `quickcheck` for
properties, `cargo-fuzz` for coverage, `insta` for snapshots, `stateright` or `loom` for models,
and a UI toolkit's own harness if it has one, each with its own way of replaying a failure. Go
ships fuzzing but neither shrinking properties nor a model checker. Zig ships `test` blocks and
a fuzzer. In Blood these were one `test_deps` line and one token format, and the UI toolkit's
tests need no display. What Blood lacks beside them is age: the pieces are new, the guides lag
the packages (gap 14), and we met the seams above in one afternoon.
## Fifth round, 2026-12-30: reading up before writing

The app now looks a request's subject up on the internet before the story is written: a new
package, `scout` (1,575 lines in five files, 44 tests), a per-site header in `crawl`, and three
more steps in the app's writing job. Everything below was met that day, at 0.0.25.

### What worked

- **A package that reads the internet's text and can reach nothing.** `scout/package.blood`
  says `caps: []`. It builds addresses and reads answers; the app fetches. That the package
  which handles a reader's X token never opens a socket or a file is a line in a manifest the
  compiler holds it to, not something a reviewer has to keep checking. Rust and Go
  have no such line: any parsing library there may do I/O.
- **Linear values caught a leak in a test.** `agents.Running` (a child program) must be stopped
  or read on every path. A test with a `?` between starting one and dismissing it was refused
  with `linear_not_consumed`, naming both lines: had the `?` failed, the child would have been
  left running. We had written that bug; the compiler would not build it.
- **The first property run found a real gap.** `verify.property` shrank it to three draws: the
  text "　" (one wide space). Our markup reader made ASCII spaces single and let every other
  blank, zero-width mark and right-to-left override through. Every caller happened to clean
  its result afterwards, so nothing had reached a writer; that is the kind of luck a property
  is for. Web text is where those characters are used to hide words from a person and show
  them to a model.
- **Lint spoke up four times on new code, each with the fix**: `manual_for_else`,
  `sleep_in_test`, `empty_catch_swallow`, `silent_try_discard`.
- **First-party `html`, `http`, `std.json` and `verify` were enough** for a client of four web
  services with canned-answer tests. `http.header(rx, head, name)` let the crawler's test site
  say back what `Authorization` it was sent, which is the whole test of the per-site header.

### Gaps and rough edges, each seen by us

| | Finding | How we know | What we do |
|---|---|---|---|
| 18 | **A closure inside a `verify.property` block cannot draw from the tape.** | The property about `scout.gather` handed it a fetch closure that called `t.pick`: "`block_expand`: a closure inside a block captures the block's `mut` parameter, and that closure is not expanded". | The answers are drawn into a `Vec` first and the closure reads from it (`scout/props_tests.blood`). It works, but the answers can no longer depend on what was asked. |
| 19 | **`std` has no percent-encoding for an address's query.** | `blood guide std \| grep -i -c "percent\|url"` is 0, and we found none by name in `http`. This repository now has three: `crawl/url.blood`, `stock.encode`, `scout.encode`. Read, not exhaustively searched. | Written a third time, 15 lines. One `std.text` or `http` function would retire all three. |
| 20 | **A type mismatch that does not name the type it wanted.** | `let none = read_x(..) catch { std.json.Bad { .. } => [Note { .. }] }`: "expected another type, found `[scout.Note; 1]`". The wanted type was `Vec<scout.Note>`. | Annotated the `let`. The message has the type in hand. |
| 21 | **We wrote an HTML entity reader before finding `html.decode_entities_into`.** Ours read nine names; the package reads them all. | `blood guide packages` lists "`html` (early): entities and escaping", and `crawl/` already used it. Nothing pointed there from `std.text`. | Ours is deleted. The lesson is ours: read `blood guide packages` first. A "see also" from the `str` card would have saved the detour. |

### By design, as far as we can tell

- A `///` comment with a blank line after it is a syntax error that says what to do.
- An array constant's declared length must match (`[str; 118]` against 119 items); the message
  gives both numbers.
- `assert a == b` prints both sides and where they first differ; there is no `assert_eq`.

### Compared with other languages

The same feature in Rust would be `reqwest`, `serde`, `scraper` or `html5ever`, `proptest` and
`insta`, with the token's reach a matter of code review. In Go it would be the standard library
and hand-written property loops. Here it was first-party packages throughout, the snapshot and
property tools of the fourth round, and two guarantees neither of those languages gives: the
package that reads untrusted text holds no capability, and a started child cannot be forgotten.
What was missing was small and ordinary (gaps 19 and 20), and one seam in `verify` (gap 18).
## Sixth round, 2026-12-30: the window's title bar

The owner ran the app on a laptop and its window had no title bar: no close, minimise or
maximise button, and nothing to drag it by. On this station the bar had always been there. The
difference is the desktop: this one runs GNOME on X11, the laptop GNOME on Wayland. Met at
0.0.25; the host code is the same at `d91143d` (read, not run).

### What we found

`ui` draws no title bar on Linux. On X11 the window manager adds one. On Wayland the host asks
the compositor to add one (`zxdg_toplevel_decoration_v1`, server side), only if the compositor
offers that protocol, and GNOME's does not. We ran the app on GNOME's own compositor (mutter
46.2, headless, on a private bus) with `WAYLAND_DEBUG=1`: the list of what it offers has no
`zxdg_decoration_manager_v1`, and the window is created with a title, an app id and nothing
else. Nothing is printed.

Upstream knows: #1901 (open) asks for app-drawn title bars, and a comment there names GNOME and
the same way round it we took. #10828, #10829 and #10830 (open) ask for the calls a bar of the
app's own would need.

### What we do

On a Wayland desktop that lists GNOME (or Pantheon, built on the same library), the app starts
itself again without `WAYLAND_DISPLAY`, the host opens an X11 window through Xwayland, and GNOME
frames it (`studio/titlebar.blood`, 135 lines; nine tests, one a property). If no X11 window can
be opened the app goes back to Wayland. Checked on mutter with its own pointer: drag, maximise,
restore, minimise and close all work, and the program ends with 0
([`C10`](upstream/drafts/C10-comment-for-1901-gnome-wayland-no-title-bar.md) has the numbers).

### What worked

- **The environment is a value.** `std.sys.Env.snapshot()` gives an `EnvMap` with `unset` and
  `set` that return a new map. The two environments the app restarts with are plain functions
  of a map, so "the app starts itself at most twice, whatever the environment says" is a
  property over 600 drawn environments, with no process started.
- **The FFI is one visible line.** `std.sys.exec_replace` needs a C service, and the compiler
  refused it with the line to add to `package.blood` and why. A reader of the package file sees
  that the app reaches C, and for what.
- **Struct update keeps table tests short**: `Desktop { names: n.clone(), ..gnome_on_wayland() }`.

### Gaps, each seen by us

| | Finding | How we know | What we do |
|---|---|---|---|
| 22 | **A `ui` window on GNOME's Wayland has no title bar, and nothing says so.** There is no fallback (a bar drawn by `ui`, libdecor, or X11) and no line on standard error. | Run on mutter 46.2; `linux/wayland_linux.c`, `create_toplevel`. Already #1901. | Restart through X11. `C10` proposes the same inside the host: a few lines, no new API. |
| 23 | **An app cannot draw a working title bar itself.** `ui` has `quit` and `fullscreen` and no call to move, resize, maximise or minimise a window. | `grep` of `window/*.blood`, `app.blood` and `host/abi.blood` for those words finds `toggle_fullscreen` only; the host never calls `xdg_toplevel_move`. Already #10828 and #10829. | Nothing possible in the app. |
| 24 | **`ui` does not say which display server the window opened on, or whether the system framed it.** | No such name in `pkg.sig`. | We go by `XDG_CURRENT_DESKTOP`, a name where a fact was wanted. |
| 25 | **`std.sys.Net` has no Unix-domain socket.** `SocketAddr` is `V4` or `V6`. | `std.sig`. An app cannot ask the Wayland compositor what it offers, or talk to D-Bus or PipeWire, without FFI. | Same as 24. |
| 26 | **Replacing the running program takes an FFI declaration.** `std.sys.exec_replace` is public and documented, but it `needs { std.sys.ProcSys }`, a C service, so a package with `caps: [.Process]` is refused until it adds `ffi: Ffi {}`. `std.sys.Process` has `run`, `kill` and `exit` and no `exec`. | `blood check`: "cannot provide `std.sys.ProcSys`: package does not declare capability `.Ffi`". | Added the line, with a comment saying it covers one call. A `.Process` operation would keep the app free of FFI. |

### What we got wrong

Every look at the app before this was either offscreen (`--headless-render`, no window manager
at all) or on X11. A window's frame is the one part of the app that neither can show. We now
check a change to how the window opens on a Wayland GNOME (`AGENTS.md` has the recipe).

### Compared with other toolkits

As far as we know (not checked today): GTK and Qt draw their own bars on GNOME, SDL and GLFW
use libdecor there, and winit draws one through `sctk-adwaita`. Blood's `ui` is
where those were before, with one thing in its favour: the host is C in one file per
display server and already falls back from Wayland to X11, so the stop-gap is small.

## How a finding gets into this file

1. Write the smallest program that shows it, with documented API only. If it needs a window, run
   it on a private display (`upstream/timer/README.md` has the recipe) and send real input.
2. Run it at the installed version. Then run it against upstream by pointing the dependency at a
   commit, or read the source there and say "read, not run".
3. Read Blood's source, README and tests for intent. A doc comment that says "internal" settles it.
4. Search upstream's issues. Assume it is already there.
5. Only then write it down, with which of those four steps were done.

The first edition skipped steps 1, 2 and 4. That is the lesson of this one.
