# sound

The audio processor of blood-vn: it prepares soundtracks and voice lines for stories.

Sound files arrive at any loudness, sample rate and length. Before they go into a story folder
this makes them consistent and small: voice lines at one level with the dead air cut off, music
beds at a level that leaves room for the voices and ready to loop, everything at one sample
rate, as FLAC. It is a Blood library (`namespace sound`) and a command-line program,
`blood-vn-sound`, that prints a JSON report of what it did so that an agent can read it.

It reads and writes WAV (16 and 24-bit PCM, 32-bit float; it also reads 8 and 32-bit PCM) and
FLAC, in one or two channels. It does not play sound.

## Use

```sh
. ./env.sh
blood build sound.main -o bin/blood-vn-sound

# A voice line: one channel, rumble out, silence cut from both ends, -16 LUFS, peaks under -1 dBTP.
bin/blood-vn-sound voice raw/line-03.wav stories/my-story/assets/line-03.flac --rate 48000 --bits 16

# A music bed at -20 LUFS, made to loop: its last two seconds are folded into its first two.
bin/blood-vn-sound soundtrack raw/theme.wav stories/my-story/assets/theme.flac --loop 2000

# Hear them together: the bed drops 12 dB while the voice plays, starting 1.5 s in.
bin/blood-vn-sound mix assets/theme.flac assets/line-03.flac preview.flac --at 1500

# Every line in a folder, side by side on all cores.
bin/blood-vn-sound batch voice raw/lines stories/my-story/assets/voice --format flac --rate 48000 --bits 16

# What is in a file.
bin/blood-vn-sound info assets/theme.flac
```

| Command | What it does | Options (defaults) |
|---|---|---|
| `info FILE...` | Format, length, integrated loudness, true peak, sample peak, loudness range | |
| `normalize IN OUT` | Brings to a loudness under a true-peak ceiling | `--target -16` `--ceiling -1` `--no-limiter` `--max-gain 40` |
| `trim IN OUT` | Cuts silence from both ends | `--threshold -50` (dBFS) `--from-peak` `--keep 10` (ms kept around the sound) |
| `fade IN OUT` | Fades in and out along a raised cosine | `--in MS` `--out MS` |
| `resample IN OUT` | Changes the sample rate | `--rate HZ` |
| `voice IN OUT` | The voice preset: one channel, 80 Hz high-pass, trim, 5 ms and 30 ms fades, -16 LUFS | `--target` `--ceiling` `--highpass 80` `--threshold -50` (below the line's own peak) `--keep 20` `--fade-in 5` `--fade-out 30` `--rate` `--stereo` `--no-limiter` |
| `soundtrack IN OUT` | The music preset: -20 LUFS, then either 20 ms and 1 s fades, or a seamless loop | `--target -20` `--ceiling -1` `--loop MS` `--fade-in 20` `--fade-out 1000` `--rate` `--no-limiter` |
| `mix BED VOICE OUT` | The voice over the bed, the bed ducked while the voice plays | `--at 0` `--duck -12` `--threshold -45` `--attack 80` `--hold 300` `--release 600` `--voice-db 0` `--bed-db 0` `--target LUFS` `--ceiling -1` |
| `vocal-cut IN OUT` | **Crude.** Left minus right, to drop a singer mixed to the centre | |
| `batch JOB IN_DIR OUT_DIR` | `JOB` on every WAV and FLAC file of a folder, several at once | `--format wav\|flac` `--jobs N`, and the job's own options |

Every command that writes also takes `--bits 16|24|32f` (default: what the input has; floats
become 24-bit in FLAC), `--rate HZ`, `--mono`, `--stereo` and `--compact` (the report on one
line). The output's extension picks WAV or FLAC. A command never writes over a file it reads.

Exit status is 0 when the work was done, 1 when it failed (the report is then
`{"ok": false, "error": "..."}`, with the same words on standard error) and 2 when the command
line was wrong.

### The report

```json
{
  "ok": true,
  "job": "voice",
  "input": {
    "path": "bench/lines/line-02.wav", "format": "wav", "samples": "pcm24", "bits": 24,
    "bytes": 3091926, "rate": 48000, "channels": 1, "seconds": 21.471,
    "lufs": -43.57, "true_peak_db": -28.59, "sample_peak_db": -28.60, "range_lu": 2.63
  },
  "output": {
    "path": "out/line-02.flac", "format": "flac", "samples": "pcm16", "bits": 16,
    "bytes": 670913, "rate": 48000, "channels": 1, "seconds": 18.959,
    "lufs": -16.02, "true_peak_db": -1.10, "sample_peak_db": -1.11, "range_lu": 2.08
  },
  "steps": [
    { "step": "highpass", "hz": 80.0 },
    { "step": "trim", "head_ms": 709.6, "tail_ms": 1802.6 },
    { "step": "fade", "in_ms": 5.0, "out_ms": 30.0 },
    { "step": "normalize", "target_lufs": -16.00, "ceiling_db": -1.00, "gain_db": 27.55, "limited": true, "on_target": true }
  ],
  "ms": 30.38,
  "times_real_time": 706.7,
  "phases_ms": { "read": 1.21, "decode": 3.90, "measure": 2.38, "steps": 15.77, "encode": 5.28, "write": 1.83 }
}
```

The output's levels are measured on the samples as they are in the file, after rounding to its
bit depth. `on_target` is false when the sound is not within 0.1 LU of the target: with
`--no-limiter` and no headroom, when `--max-gain` stopped it, or when the sound is so dense
that no limiter could reach the target cleanly. `lufs` and the peaks are `null` for silence.
`batch` prints one object with totals and a `results` array of these reports; a file that
failed has `{"ok": false, "input": ..., "error": ...}` in its place and does not stop the rest.

## From Blood

Add `Dep { name: "sound", caps: [.Fs, .Stdio, .Env, .Clock, .Scheduler] }` to a workspace
package: a dependency's capabilities are granted on that line, and these are the ones
`sound/package.blood` declares (the program in the same package is what uses `.Stdio` and
`.Env`).

```blood
// One file to another, on every thread the scheduler has. The report is what the CLI prints.
fn prepare(line: str, out: str) -> sound.Report needs { std.sys.Fs, std.tasks.Tasks } fails { sound.Error } {
    sound.convert("voice", line, out, sound.Voice { rate: 48000 }.steps(), .Some(sound.Depth.Pcm16))?
}

// In memory, with no host access at all.
fn level(mut clip: sound.Clip) -> sound.Normalized {
    let before = sound.loudness(clip)
    sound.normalize(mut clip, before, sound.Normalize { target_lufs: -16.0, ceiling_db: -1.0 })
}
```

| | |
|---|---|
| `Clip` | A sound in memory: stereo frames of `f32` in an `audio.Buffer`, with its channel count and sample format. `Clip.from_mono`, `Clip.from_stereo` |
| `decode(bytes)`, `encode(clip, container, depth)`, `settle(mut clip, depth)` | WAV and FLAC as bytes. `settle` rounds to what a file will hold, so it can be measured first |
| `loudness(clip) -> Loudness`, `measure(clip) -> Levels` | The meter. `Loudness.levels()`, `.at(gain_db)`, `.gain_for(target_lufs)` |
| `gain`, `trim`, `find_edges`, `crop`, `fade`, `highpass`, `resample`, `to_mono`, `to_stereo`, `loop_crossfade`, `vocal_cut` | One operation each, in place |
| `mix(bed, voice, Duck) -> Mixed`, `duck_gains` | Sidechain ducking |
| `normalize(mut clip, before, Normalize) -> Normalized` | Loudness to a target under a true-peak ceiling |
| `Step`, `Voice.steps()`, `Soundtrack.steps()`, `run(mut clip, steps, measured) -> Outcome` | Steps in order, and the two presets as lists of steps |
| `load`, `save`, `inspect`, `convert`, `convert_alone`, `mix_files`, `batch` | Files, with a `Report` (`.to_json(pretty)`) |

Everything above the last row takes no host access. The heavy operations come in two forms:
the plain one runs on the calling thread and needs nothing (`loudness`, `resample`,
`normalize`, `run`, `decode`, `encode`, `settle`, `load`, `convert_alone`), and the `_par`
one (`loudness_par`, `run_par`, ..., `convert`) `needs { std.tasks.Tasks }` and uses every
thread of the scheduler. Both give the same samples and the same figures, to the last bit, so
a file comes out the same on a laptop as on a workstation; `batch` runs files side by side,
each on one thread.

## Design

- **One shape in memory.** Blood's `audio` package works on interleaved stereo `f32`
  buffers, so a `Clip` is one, and a one-channel sound is held with the same signal on both
  sides. `channels` remembers what it is: a one-channel sound is measured as one channel (the
  figure ffmpeg gives for the file) and written as one.
- **The meter is written here, on `audio`'s coefficients.** `audio.measure_lufs` returns only
  the final figures. `sound.loudness` keeps the K-weighted energy of every 100 ms, which buys
  two things. Turning a sound up scales every energy alike, so the gain that reaches a target
  and the loudness and peaks afterwards are worked out from one pass, without measuring
  again (and exactly: quiet blocks crossing the -70 LUFS gate are accounted for). And a sound
  can be cut into five-second pieces, measured on separate threads with half a second of
  run-in for the filters, and joined. The true-peak filter (BS.1770's four-phase FIR) runs
  four frames at a time with SIMD. The tests hold this meter to `audio.measure_lufs` within
  0.005 LU.
- **Normalising is a gain when a gain is enough.** If the gain to the target keeps the true
  peak under the ceiling, that is all that happens. Otherwise the sound goes through
  `audio.apply_true_peak_limiter` and the drive is searched (limit, measure, correct by the
  slope so far) until the loudness is within 0.05 LU. The sound is limited in eight-second
  pieces, each with a second of run-in, on as many threads as there are; a loop is limited
  with its other end as its surroundings, so the join is not disturbed. If more drive stops
  adding loudness the search steps back and reports `on_target: false` instead of flattening
  the sound.
- **The pieces do not depend on the thread count.** Metering, limiting, dithering and
  resampling cut a sound the same way on one thread as on sixteen, so the bytes written are
  the same (tested, and checked on the files below with 1, 3 and 16 threads).
- **Resampling** uses the filter bank of `audio.PolyphaseResampler` (Blackman-windowed sinc,
  64 taps going up, 106 from 48 to 44.1 kHz), laid out so that one output frame is a few
  eight-wide multiply-adds. Frames at the edges are left to `audio`. Tests compare the two
  frame for frame.
- **Nothing is changed that need not be.** Samples already on the output's integer grid are
  written as they are, so a sound that was only read, or only cut, comes back bit for bit
  (tested for 16 and 24-bit and float, WAV and FLAC). Anything else is rounded, and 16-bit
  output gets triangular dither of one step from a fixed seed. `audio`'s own WAV writers
  dither and rescale every sample, which is why writing is done here.
- **From `audio`:** WAV decoding (`decode_wav`; the parallel path unpacks the common layouts
  itself with the same arithmetic and falls back to it), the K-weighting and true-peak
  coefficients, the `Hp4` high-pass, the resampler's filter bank, the true-peak limiter, the
  settling-time helpers for the ducker, `seam_delta`. **From `flac`:** `decode` and `encode`.
- **Presets are lists of steps.** `voice` is mono, high-pass, trim, resample, fade, normalise;
  `soundtrack` is resample, then loop or fade, then normalise. Normalising is last, so what it
  promises holds for the finished file. The report lists the steps that did something.

## Measured

On a Ryzen 7 7700X (8 cores, 16 threads), Linux 7.0, Blood 0.0.25, 2026-12-28. The machine was
shared with other work while these ran (load average between 1 and 3), so each command was
run several times and the fastest kept; expect the numbers to move by 10 to 20%. The harness
is a Blood program too, in this workspace's `measure` package (`measure/sound.blood`). It
starts `blood-vn-sound` and ffmpeg 7.0.2 from outside, as a user would, and writes nothing
into the repository:

```sh
blood build measure.main -o bin/blood-vn-measure
W=/tmp/sound-bench
bin/blood-vn-measure sound corpus $W            # the test audio, the same bytes every time
RUNS=7 bin/blood-vn-measure sound speed bin/blood-vn-sound $W
RUNS=5 bin/blood-vn-measure sound batch bin/blood-vn-sound $W
bin/blood-vn-measure sound accuracy bin/blood-vn-sound $W/in/music_* $W/in/speech_* $W/bench/beds/* $W/bench/lines/* $W/out/b_lines/* $W/out/b_beds/*
bin/blood-vn-measure sound verify -16 -1 $W/out/b_lines/*.flac
bin/blood-vn-measure sound verify -20 -1 $W/out/b_beds/*.flac
```

`measure` is a package of its own so that `sound` needs no right to start a process. The
figures below are from an earlier version of the harness, which ran the same commands on the
same bytes; this one was checked against it file for file and table for table.

The test audio: 180 s of synthesised music (stereo, 48 kHz, 16-bit, 34.6 MB), 123.5 s shaped
like speech (one channel, 48 kHz, 16-bit, 11.9 MB), and a corpus of 48 voice lines (784 s in
all, real speech: the spoken words that ship with ALSA, strung together with pauses at
different levels, at 22.05, 44.1 and 48 kHz, 16-bit, 24-bit and float, WAV and FLAC) and 6
synthesised beds (675 s).

The binary is 1,010,080 bytes. `blood test sound` runs 56 tests in 2.4 seconds.

### Against ffmpeg's meter

`ffmpeg -i f -af ebur128=peak=true -f null -` for integrated loudness and range (read to three
decimals from its frame metadata), and the true peak `loudnorm=print_format=json` reports (two
decimals). 113 files: the corpus, the long files, and the 54 files the two batches wrote.

| | files | mean difference | largest |
|---|---|---|---|
| Integrated loudness, 48 kHz | 77 | +0.005 LU | 0.010 LU |
| Integrated loudness, 44.1 kHz | 19 | +0.001 LU | 0.005 LU |
| Integrated loudness, 22.05 kHz | 17 | -0.045 LU | 0.049 LU |
| True peak, all rates | 113 | 0.001 dB | 0.02 dB |
| Loudness range, files of 30 s or more | 17 | 0.006 LU | 0.10 LU |
| Loudness range, shorter files | 96 | 0.07 LU | 1.24 LU |

This tool prints two decimals, so 0.005 of each loudness difference is rounding. The offset at
22.05 kHz is the same on all 17 files, and is what the high-pass stage of the K-weighting
would explain: BS.1770 gives coefficients for 48 kHz only, `audio` rescales them so the
passband gain is the same at every rate, and the derivation libebur128 uses lets it rise by
0.05 dB at 22.05 kHz. That is worked out from the formulas; ffmpeg's source was not read to
confirm it. On short clips the loudness range differs from ffmpeg's by up to 1.2 LU, and the
cause was not tracked down. For scale, the integrated loudness of ffmpeg's two meters
(`ebur128` and `loudnorm`) differs by 0.12 LU on average on the same files, 0.45 at most.

What the batches wrote, read back by ffmpeg: the 48 voice lines are all within 0.05 LU of
-16 LUFS with the highest true peak at -1.01 dBTP, and the 6 beds within 0.005 LU of -20 LUFS.
ffmpeg's own one-pass `loudnorm` on the same lines leaves 33 of 48 more than 0.1 LU from the
target, 0.5 LU at most; in one pass it works as a compressor that follows the sound, not as
one gain.

### Speed, one file

Wall-clock time of the whole process, reading and writing included, fastest of 7. "x real" is
seconds of sound per second of work; MB/s is the input file's size over the time.
`BLOOD_THREADS=1` gives the one-thread column.

| `blood-vn-sound` | sound | 16 threads | x real | MB/s | 1 thread | x real | MB/s |
|---|---|---|---|---|---|---|---|
| `info` | 180 s | 30 ms | 6054 | 1162 | 78 ms | 2299 | 441 |
| `normalize --target -20` (a gain) | 180 s | 70 ms | 2571 | 494 | 196 ms | 918 | 176 |
| `normalize --target -9` (through the limiter) | 180 s | 185 ms | 973 | 187 | 986 ms | 183 | 35 |
| `trim` | 123.5 s | 36 ms | 3480 | 334 | 111 ms | 1115 | 107 |
| `fade --in 50 --out 2000` | 180 s | 73 ms | 2483 | 477 | 203 ms | 885 | 170 |
| `resample --rate 44100` | 180 s | 79 ms | 2277 | 437 | 312 ms | 577 | 111 |
| `voice` to FLAC (through the limiter) | 123.5 s | 192 ms | 643 | 62 | 903 ms | 137 | 13 |
| `voice` to WAV | 123.5 s | 167 ms | 738 | 71 | 865 ms | 143 | 14 |
| `soundtrack` to FLAC | 180 s | 142 ms | 1267 | 243 | 296 ms | 608 | 117 |
| `soundtrack` to WAV | 180 s | 75 ms | 2410 | 463 | 234 ms | 771 | 148 |
| `soundtrack --loop 2000` to WAV | 180 s | 73 ms | 2465 | 473 | 232 ms | 777 | 149 |
| `mix` (both inputs FLAC, to FLAC) | 180 s | 374 ms | 482 | 28 | 517 ms | 348 | 20 |
| `vocal-cut` | 180 s | 55 ms | 3293 | 632 | 163 ms | 1108 | 213 |

| ffmpeg 7.0.2, same files | time | x real | nearest above |
|---|---|---|---|
| `-af ebur128=peak=true -f null -` | 464 ms | 388 | `info`: 15.6 times faster, 5.9 on one thread |
| `-af loudnorm=I=-20:TP=-1:LRA=11`, one pass | 2986 ms | 60 | `normalize` through the limiter: 16 times faster, 3.0 on one thread |
| `loudnorm` in two passes, the second `linear=true` | 3142 ms | 57 | `normalize`, a gain: 45 times faster, 16 on one thread |
| `-af volume=-4.22dB` (a gain, nothing measured) | 30 ms | 5918 | `normalize`, a gain: 2.3 times **slower** (it measures before and after) |
| `silenceremove` at both ends (with `areverse`) | 35 ms | 3524 | `trim`: the same; 3.2 times **slower** on one thread |
| `-ar 44100` (swresample's default, a 32-tap filter by its documentation; ours has 106) | 57 ms | 3153 | `resample`: 1.4 times **slower**, 5.5 on one thread |
| `-af aresample=44100:resampler=soxr:precision=28` | 132 ms | 1360 | `resample`: 1.7 times faster; 2.4 times **slower** on one thread |
| high-pass, `silenceremove`, fade, `loudnorm`, to FLAC | 1154 ms | 107 | `voice` to FLAC: 6.0 times faster, 1.3 on one thread |
| `-c:a flac` (level 5), encode only | 197 ms | 912 | |

FLAC of the same samples (180 s, stereo, 16-bit): 10,846,796 bytes from Blood's `flac`
package (31.4% of the WAV), 10,746,064 from ffmpeg at its default level 5 (31.1%) and
10,209,656 at level 12 (29.5%), which takes 3.3 s. ffmpeg decodes ours to the same samples.

Peak memory (`/usr/bin/time -v`, maximum resident set size): 3 MiB for a one-second file;
for the 180 s file (34.6 MB on disk, 69 MB as floats) 101 MiB for `info` and `normalize` as a
gain, 130 MiB for `resample`, 187 MiB through the limiter. ffmpeg, which streams, takes 15 MiB
to resample and 125 MiB for `loudnorm`.

### Speed, a folder

Fastest of 5. The files written on 16 threads and on one are byte for byte the same.

| | time | x real | MB/s |
|---|---|---|---|
| `batch voice`, 48 lines (784 s), 16 threads | 342 ms | 2295 | 218 |
| the same, `BLOOD_THREADS=1` | 2782 ms | 282 | 27 |
| ffmpeg voice chain, one file after another | 7808 ms | 100 | 10 |
| ffmpeg voice chain, `xargs -P 16` | 1103 ms | 711 | 67 |
| `batch soundtrack`, 6 beds (675 s), 6 at once | 331 ms | 2038 | 477 |
| the same, `BLOOD_THREADS=1` | 1170 ms | 577 | 135 |
| ffmpeg fade and `loudnorm`, one file after another | 11386 ms | 59 | 14 |
| ffmpeg fade and `loudnorm`, `xargs -P 16` | 3907 ms | 173 | 40 |

Sixteen threads are 8.1 times faster than one on the lines: the machine has eight cores. The
ffmpeg commands are the nearest equivalents, not the same processing (its `loudnorm` in one
pass is a dynamic compressor, its trim threshold is fixed, its filters differ), so the outputs
differ in size for more than one reason: 24.0 MB against 21.8 MB for the lines, 40.7 MB
against 38.6 MB for the beds, from 74.4 MB and 158.0 MB of input.

## Limits

- A whole file is held in memory, about three times the size of a 16-bit WAV and five and a
  half times through the limiter. An hour of stereo at 48 kHz is 1.4 GB as floats.
- FLAC is encoded and decoded on one thread by the `flac` package, at about 2000 and 1150
  times real time for stereo at 48 kHz (88 ms and 155 ms for the 180 s file); it is most of
  the time of any job that reads or writes FLAC.
- One channel is measured as one channel, as ffmpeg and other file meters do. Played on two
  speakers it sounds 3 LU louder than a two-channel file with the same figure.
- `trim` looks at sample peaks against one threshold. For the `voice` preset the threshold is
  50 dB under the line's own peak, so a recording whose noise floor is higher than that is
  not cut; give `--threshold`.
- `--loop` crossfades the end into the start with equal power. It does not look for a musical
  point to loop at, and a loop is shorter than its source by the crossfade.
- `vocal-cut` is subtraction, not source separation: it removes the bass and the kick with the
  singer and leaves the singer's reverb.
- The limiter is `audio`'s: a clean look-ahead peak limiter, not a mastering chain. It is asked
  to stay 0.1 dB under the ceiling, so limited files peak at about -1.1 dBTP.
- Tags, cue points and other chunks of the input are not carried over. No MP3, Ogg or AAC.
- Sample rates from 8 to 384 kHz; a ratio that repeats only after more than 65,536 output
  frames is resampled by `audio`'s slower frame-at-a-time path.
