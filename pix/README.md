# pix

Makes pictures small enough to ship in a story folder. A story's backgrounds and sprites
arrive large, from a generator or the internet; `pix` shrinks them to fit a maximum size and
writes them again in whichever format comes out smallest while still looking like the
original. It is a Blood library (`namespace pix`) and a command-line program,
`blood-vn-pix`, that prints what it did as JSON for the agent that called it.

Everything is Blood: decoding, resizing and the JPEG, PNG, WebP, GIF, QOI, BMP and PPM
encoders come from Blood's `image` package; the palette quantiser, the indexed and greyscale
PNG writer, the quality measures and the choosing are written here. The binary is 2.1 MB and
links nothing but libc.

On this repository's own six backgrounds (`fixtures/last-sky/assets/bg`, 12.5 MB of PNG) one
command gives 0.95 MB of JPEG, 13 times smaller, in a tenth of a second:

```
$ bin/blood-vn-pix batch fixtures/last-sky/assets/bg -o /tmp/bg-small
```

## Build and run

```
. ./env.sh
blood build pix.main -o bin/blood-vn-pix
blood test pix        # 56 tests
```

```
blood-vn-pix compress IN -o OUT        resize and re-encode one picture
blood-vn-pix batch IN_DIR -o OUT_DIR   every picture in a folder and the folders in it, in parallel
blood-vn-pix info FILE...              what a picture holds
blood-vn-pix curve FILE                JPEG at eight qualities, each measured
blood-vn-pix compare A B               how close picture B is to picture A
```

| Option | Meaning |
|---|---|
| `--format F` | `auto` (default), `jpeg`, `png`, `png8`, `webp`, `gif`, `qoi`, `bmp`, `ppm` |
| `--max-width N`, `--max-height N` | shrink to fit, keeping the shape; a picture is never enlarged |
| `--quality N` | JPEG quality 1-100; left out, the lowest from 75 to 95 that holds the floor is found |
| `--chroma C` | JPEG colour: `auto` (default), `444`, `420` |
| `--colors N` | palette size for `png8`, `gif` and the palette `auto` tries, 2-256 (default 256) |
| `--dither` | dither palette pictures: grain instead of bands, and a larger file |
| `--min-ms-ssim X` | the floor a lossy result must reach: multi-scale SSIM, 0-1 (default 0.99) |
| `--min-psnr DB`, `--min-ssim X` | further floors, off by default |
| `--effort E` | `fast`, `balanced` (default), `small` |
| `--filter F` | `lanczos3` (default), `lanczos`, `mks2021`, `mks2013`, `bicubic`, `hamming`, `bilinear`, `box`, `nearest` |
| `--background HEX` | `RRGGBB` laid under transparency for `jpeg` and `ppm` (default `ffffff`) |
| `--jobs N` | `batch`: pictures at once (default: one per core) |
| `--compact` | print the report on one line |

It reads PNG (8 and 16 bit, grey, palette, alpha), JPEG (baseline and progressive), GIF,
WebP (lossy and lossless; the first frame of an animation, as for GIF), BMP, QOI and PPM.
Each was checked on files written by other software (ffmpeg, libwebp, whatever made
Ubuntu's wallpapers), not only on its own output. PGM and TIFF are refused.

Exit status: 0 done, 1 a picture failed, 2 the command line was wrong.

With `--format auto` the format is not known until the picture has been tried, so the
extension of `-o` is replaced by the chosen format's. The report's `"output"` is the path
that was written: a story that named `bg/hill.png` has to be told it is now `bg/hill.jpg`.

```
$ blood-vn-pix compress hill.png -o out/hill.png
{
  "input": "hill.png",
  "output": "out/hill.jpg",
  "in_format": "png",   "in_bytes": 2269609, "in_width": 1280, "in_height": 720, "in_alpha": false,
  "out_format": "jpeg", "out_bytes": 167183, "out_width": 1280, "out_height": 720, "out_alpha": false,
  "settings": "quality 90, 4:2:0",
  "lossless": false, "kept_input": false,
  "psnr_db": 33.68, "ssim": 0.913, "ms_ssim": 0.9905, "max_delta": 35, "meets_floor": true,
  "ratio": 13.58, "saved_percent": 92.6,
  "decode_ms": 6.161, "resize_ms": 0.034, "encode_ms": 78.027, "total_ms": 84.221, "megapixels_per_second": 10.9,
  "candidates": [
    { "format": "jpeg", "settings": "quality 90, 4:2:0", "bytes": 167183, "ms_ssim": 0.9905, "meets_floor": true, ... },
    { "format": "jpeg", "settings": "quality 90, 4:4:4", "bytes": 241046, ... },
    { "format": "png",  "settings": "palette of 256 colours", "bytes": 578777, "ms_ssim": 0.9851, "meets_floor": false, ... },
    { "format": "png",  "settings": "lossless", "bytes": 1700783, ... },
    { "format": "webp", "settings": "lossless", "bytes": 1719682, ... }
  ]
}
```

(Line breaks rearranged; times are from one run.) `batch` prints one such report per
picture under `"files"`, plus `"failed"`, `"skipped"` (files whose names do not end like a
picture, and symbolic links), totals, `"jobs"` and `"wall_ms"`.

## How `auto` chooses

1. Decode with `image.decode`. Shrink to fit with Lanczos-3 on premultiplied colour
   (`image.resize`), if the picture is over the limits.
2. Make every encoding that could be the answer:
   - **JPEG**, if nothing is transparent: the lowest quality from 75 to 95 that holds the
     floor, found by bisection (quality 75 is tried first, and most clean pictures pass
     there). 4:2:0 is used unless it costs more than 2 dB of PSNR against 4:4:4 at the same
     quality, which is what halved colour does to thin saturated lines; then 4:4:4 is.
   - **PNG without loss**: the `image` package's own, a palette PNG when the picture has at
     most 256 colours, and this package's greyscale writer when it is grey.
   - **WebP without loss.**
   - **PNG with a palette of 256 colours**, when the picture has more than that.

   `--effort fast` leaves out the palettes and the greyscale writer.
3. Decode each lossy one again and measure it against the resized picture.
4. Take the smallest that holds the floor. There always is one, since lossless holds it.
5. If nothing was resized and the input is already no larger than the winner, hand the input
   back untouched (`"kept_input": true`).

The bytes that come back have always been decoded again with `image.decode`, the call the
app loads pictures with, and compared with what they were made from. A lossless encoding
that did not decode to the same pixels would be struck out, not written.

### The floor

The default floor is a multi-scale SSIM of 0.99. Three measures are reported, and the choice
of which to decide by was made on these pictures, not in advance:

| JPEG 4:2:0 of `hill.png` | bytes | PSNR | SSIM | MS-SSIM | at 4x zoom |
|---|---|---|---|---|---|
| quality 60 | 36,969 | 32.91 | 0.849 | 0.9765 | 8x8 blocks show |
| quality 80 | 82,654 | 33.25 | 0.877 | 0.9851 | |
| quality 90 | 167,183 | 33.68 | 0.913 | 0.9905 | not told from the original |
| quality 95 | 299,967 | 34.38 | 0.959 | 0.9947 | |

(`blood-vn-pix curve fixtures/last-sky/assets/bg/hill.png`; the last column is one person
looking at one crop.) Those backgrounds are smooth gradients under film grain. A JPEG
cannot keep grain, so PSNR sits near 33 dB at every quality and tells quality 60 from
quality 90 by 0.8 dB; a PSNR floor of 38 dB would have sent them all to PNG. Multi-scale
SSIM compares structure at five scales, where grain averages out and blocks do not.

On clean pictures 0.99 is reached well below quality 75, where ringing shows on flat-shaded
art whatever the measure says, so the search does not go below 75. `--min-psnr` and
`--min-ssim` add further floors; `--quality` fixes the quality and skips the search.

PSNR here agrees with ffmpeg's `psnr` filter: for a 256-colour palette PNG of `hill.png`,
`blood-vn-pix compare` reports 41.26 dB and
`ffmpeg -i hill-p8.png -i hill.png -lavfi "[0:v]format=rgb24[a];[1:v]format=rgb24[b];[a][b]psnr" -f null -`
reports an average of 41.262 dB.
SSIM is the 8x8-window, step-4 form that x264 and ffmpeg's `ssim` filter use; ffmpeg gives
0.9826 where `pix` gives 0.9825 (their luma conversions differ slightly).

## As a library

```blood
// package.blood of the caller
deps: [
    Dep { name: "pix", caps: [.Fs, .Stdio, .Env, .Clock, .Scheduler] }
    Dep { name: "image", source: .Blood }
]
```

```blood
// No host access: bytes in, bytes and a report out.
let done = pix.compress(bytes, pix.Options { max_width: 1280, max_height: 720 })?
// done.bytes: Vec<u8>, done.format: image.Format, done.report: pix.Report

// Files and folders. `batch` needs std.tasks.Tasks: provide std.tasks.PoolTasks.
let report = pix.compress_file("in/hill.png", "out/hill.png", pix.Options {})?
let all = pix.batch("assets", "assets-small", pix.Options { max_height: 1080 }, 0)?
```

| | |
|---|---|
| `compress(input: [u8], options: Options) -> Compressed fails { Error }` | the whole pipeline, no host access |
| `Options { max_width, max_height, filter, target, quality, chroma, colors, dither, floor, effort, background, caps }` | every field has a default |
| `Target`: `Auto Jpeg Png Png8 Webp Gif Qoi Bmp Ppm`; `Chroma`: `Auto Full Half`; `Effort`: `Fast Balanced Small`; `Filter`: `Lanczos3 Lanczos Mks2021 ...` | |
| `Floor { min_ms_ssim = 0.99, min_psnr_db = 0, min_ssim = 0, max_chroma_loss_db = 2 }` | |
| `Compressed { bytes: Vec<u8>, format: image.Format, report: Report }` | |
| `Report`, `Candidate`, `Batch`, `Info`, `Comparison`, `Failure` | all `@derive(std.Json)` |
| `compress_file(input: str, output: str, options: Options) -> Report needs { std.sys.Fs } fails { Failure }` | |
| `batch(in_dir: str, out_dir: str, options: Options, jobs: u64) -> Batch needs { std.sys.Fs, std.tasks.Tasks } fails { Failure }` | `jobs` 0 is one per core |
| `info_file(path: str) -> Info needs { std.sys.Fs } fails { Failure }`, `describe(input: [u8], caps: image.Caps) -> Info fails { Error }` | |
| `compare_files(expected: str, actual: str) -> Comparison needs { std.sys.Fs } fails { Failure }` | |
| `jpeg_curve(input: [u8], options: Options) -> Vec<Candidate> fails { Error }` | |
| `measure(expected, actual: view image.Image) -> Quality fails { image.Error }`, also `psnr`, `ssim`, `ms_ssim` | `Quality { psnr_db, ssim, ms_ssim, max_delta }` |
| `fit(w, h, max_w, max_h: u32) -> (u32, u32)`, `resize(source: view image.Image, w, h: u32, filter: Filter) -> image.Image fails { image.Error }` | |
| `exact_palette(source: view image.Image, max_colors: u32) -> Option<Indexed>`, `quantize(source, colors: u32) -> Indexed fails { image.Error }`, `quantize_dithered` | `Indexed { w, h, palette, indexes }`, `.to_image()` |
| `png_indexed(p: Indexed, level: u8) -> Vec<u8> fails { image.Error }`, `png_lossless(source: view image.Image, level: u8) -> Vec<u8> fails { image.Error }` | palette and greyscale PNG, which `image.png_encode` does not write |

## Design

| File | What is in it | Host access |
|---|---|---|
| `pix.blood` | options, the report, `compress`, the JPEG search, how `auto` chooses | none |
| `metric.blood` | PSNR, SSIM, multi-scale SSIM | none |
| `quant.blood` | exact palettes; median-cut and k-means quantiser; dithering | none |
| `png.blood` | PNG writer for palettes (1, 2, 4, 8 bit, `tRNS`) and greyscale, adaptive row filters | none |
| `files.blood` | one file, a folder in parallel, `info`, `compare` | `std.sys.Fs`, `std.tasks.Tasks` |
| `main.blood` | the command line | `Fs`, `Env`, `Stdio` |

The pixel work takes bytes and gives bytes, so its tests build pictures in code and need no
files. The file layer is tested against `std.sys.MemFs`, and `batch` against a real
temporary folder with the thread pool.

Two loops are vectorised with `std.simd`, each tested against a plain version of itself:
the squared-error sum behind PSNR (36 times faster than the first, branching, version: 7.8 ms
to 0.2 ms at 1280x720), and the nearest-centre search of k-means (the palette PNG of a
256x256 icon: 21 ms to 5 ms). Colour is quantised premultiplied, so a nearly transparent pixel's colour counts for
little and a fully transparent one's for nothing, which is how the measures count them too.

Things tried, measured and left out or off:

- **Scaled JPEG decoding** (`image.jpeg_decode` at 4/8) to shrink large JPEGs faster: on two
  4K JPEGs it was slower than a full decode here (155 ms against 111 ms; 110 against 78).
  That is Blood 0.0.25; upstream fixed it afterwards (anomalyco/blood#2500), so this is worth
  trying again on the next release.
- **Dithering by default**: on a painted sprite it lowered PSNR from 40.6 to 36.4 dB, left
  multi-scale SSIM where it was and grew the file from 151 KB to 267 KB; on a photograph it
  was worse on all three. It is `--dither`, off unless asked for.
- **`--effort small`** (this package's PNG writer on every picture, deflate level 9): PNGs
  0 to 3% smaller for 3 to 6 times the time. Not the default.

## Measured

AMD Ryzen 7 7700X (8 cores, 16 threads), Linux 7.0, Blood 0.0.25,
`blood build pix.main -o bin/blood-vn-pix` with no other flags. **The machine was shared
while these ran** (load average 4 to 9 of 16 from other builds), so times carry a few
milliseconds of noise; sizes and quality figures are exact. Every time is the median of 7
runs of a fresh process (5 for `batch`). "Total" is the report's `total_ms`: decode, resize,
every candidate encoded, the lossy ones decoded again and measured. "Wall" is the whole
process, start to exit, timed from outside. Peak memory is `/usr/bin/time -v`. "MP/s" is
input megapixels over total time.

Inputs: the six backgrounds of this repository; Ubuntu's own wallpapers and icons from
`/usr/share/backgrounds` and `/usr/share/icons` (real photographs and illustrations, not
copied into this repository); and three made with ffmpeg:

```
ffmpeg -f lavfi -i testsrc2=size=1920x1080:rate=1 -frames:v 1 -pix_fmt rgb24 flat_testsrc2.png
ffmpeg -f lavfi -i smptehdbars=size=1920x1080:rate=1 -frames:v 1 -pix_fmt rgb24 flat_bars.png
ffmpeg -i Little_numbat_boy_by_azskalt.png -vf "crop=1440:2160:1200:0,format=rgba,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='255*clip((1-hypot((X-W/2)/(W/2),(Y-H/2)/(H/2)))*10,0,1)'" sprite.png
```

### `auto`, one picture at a time

`blood-vn-pix compress IN -o OUT`, plus the resize shown.

| Picture | In | Out | Smaller | MS-SSIM / PSNR | Total ms | MP/s | Peak MB |
|---|---|---|---|---|---|---|---|
| briefing (grainy gradient) | PNG 1280x720, 1,986,371 | JPEG q90 4:2:0, 161,874 | 12.3x | 0.9905 / 33.7 | 85 | 10.8 | 22 |
| hangar | PNG 1280x720, 1,911,451 | JPEG q90 4:2:0, 156,014 | 12.3x | 0.9906 / 33.9 | 78 | 11.8 | 22 |
| hill | PNG 1280x720, 2,269,609 | JPEG q90 4:2:0, 167,183 | 13.6x | 0.9905 / 33.7 | 80 | 11.5 | 23 |
| sky | PNG 1280x720, 2,313,841 | JPEG q88 4:2:0, 139,983 | 16.5x | 0.9901 / 33.6 | 81 | 11.4 | 23 |
| town | PNG 1280x720, 1,915,393 | JPEG q90 4:2:0, 162,279 | 11.8x | 0.9905 / 33.7 | 76 | 12.1 | 22 |
| workshop | PNG 1280x720, 2,064,660 | JPEG q90 4:2:0, 161,897 | 12.8x | 0.9905 / 33.8 | 78 | 11.9 | 23 |
| photo, to 1280x720 | JPEG 3840x2160, 4,032,506 | JPEG q75 4:2:0, 42,873 | 94x | 0.9946 / 41.5 | 186 | 45 | 63 |
| photo, to 1280x720 | PNG 3841x2160, 6,340,600 | JPEG q75 4:2:0, 47,328 | 134x | 0.9953 / 40.3 | 100 | 83 | 46 |
| photo, to 1280x720 | WebP 3840x2160, 1,393,746 | JPEG q75 4:2:0, 57,097 | 24x | 0.9945 / 40.5 | 160 | 52 | 40 |
| painting, to 1280x720 | PNG 3840x2160, 5,925,697 | JPEG q75 4:2:0, 65,772 | 90x | 0.9929 / 36.9 | 129 | 65 | 45 |
| soft illustration, to 1280x720 | PNG 3840x2160, 5,528,773 | JPEG q75 4:2:0, 26,073 | 212x | 0.9975 / 49.6 | 128 | 65 | 45 |
| saturated illustration, to 1080x720 | PNG 3840x2560, 6,810,694 | JPEG q75 4:4:4, 83,666 | 81x | 0.9981 / 39.8 | 93 | 106 | 51 |
| flat illustration, to 1280x718 | JPEG 4736x2656, 1,957,897 | PNG, 256-colour palette, 77,644 | 25x | 0.9993 / 44.4 | 135 | 93 | 90 |
| flat test card | PNG 1920x1080, 231,867 | PNG, 256-colour palette, 77,265 | 3.0x | 0.9998 / 49.9 | 83 | 25 | 35 |
| colour bars | PNG 1920x1080, 38,165 | WebP lossless, 1,828 | 21x | lossless | 65 | 32 | 35 |
| icon, transparent | PNG 1024x1024, 304,906 | PNG, 256-colour palette, 106,569 | 2.9x | 0.9976 / 47.1 | 52 | 20 | 18 |
| icon, transparent | PNG 256x256, 32,441 | PNG, 256-colour palette, 9,040 | 3.6x | 0.9985 / 45.7 | 7 | 9 | 5 |
| painted sprite, transparent, to 720x1080 | PNG 1440x2160, 3,645,371 | WebP lossless, 718,620 | 5.1x | lossless | 73 | 43 | 23 |

Three of these show the choosing at work. The saturated illustration got 4:4:4 because
4:2:0 cost it 3.2 dB. The flat illustration went to a palette PNG because 4:2:0 was ruled
out the same way and the palette was smaller than 4:4:4. The painted sprite stayed lossless
because its palette version scored 0.9899, a hair under the floor; with
`--min-ms-ssim 0.985` it is a 151,273 byte palette PNG, 24 times smaller than the input.

### One format, fixed settings

Without the search, `auto`'s several encoders and the palette, the same pipeline is much
quicker. Input is `hangar.png` (1280x720) or the 3841x2160 PNG photograph.

| Task | Options | Out bytes | Total ms | MP/s | Peak MB |
|---|---|---|---|---|---|
| 720p PNG to JPEG | `--format jpeg --quality 90 --chroma 420` | 156,014 | 11.7 | 79 | 16 |
| 720p PNG to JPEG, quality searched | `--format jpeg` | 156,014 | 48 | 19 | 17 |
| 720p PNG to PNG | `--format png --effort fast` | 1,669,076 | 12.9 | 71 | 16 |
| 720p PNG to palette PNG | `--format png8` | 640,347 | 32 | 29 | 16 |
| 720p PNG to WebP lossless | `--format webp` | 1,704,312 | 15.7 | 59 | 19 |
| 720p PNG to QOI | `--format qoi` | 2,765,293 | 12.4 | 74 | 17 |
| 720p, `auto` at each effort | `--effort fast` / default / `--effort small` | 156,014 | 60 / 80 / 143 | 16 / 12 / 7 | 19 / 22 / 24 |
| 4K PNG to 1280x720 JPEG | `--max-width 1280 --max-height 720 --format jpeg --quality 90 --chroma 420` | 87,572 | 37 | 227 | 46 |
| 4K PNG to 1280x720, `auto` | `--max-width 1280 --max-height 720` | 47,328 | 99 | 84 | 46 |
| 4K PNG to 4K JPEG | `--format jpeg --quality 90 --chroma 420` | 715,566 | 87 | 96 | 97 |
| 4K PNG to 4K, `auto` | (none) | 361,407 | 634 | 13 | 133 |

The 37 ms of the 4K-to-720p row is 22 ms decoding the PNG, 8 ms resizing 8.3 megapixels
and 5 ms encoding the JPEG, decoding it again and measuring it. `auto` at full 4K is slow
because it encodes the lossless candidates in full (PNG about 230 ms, WebP about 140 ms)
though the JPEG is 16 times smaller than either; resizing first is what a story wants anyway.

### A folder, on one core and on sixteen

`blood-vn-pix batch DIR -o OUT --jobs N`. One task per picture on Blood's thread pool
(`std.tasks.for_n_bounded`).

| Folder | Jobs | Wall ms | MP/s | Peak MB |
|---|---|---|---|---|
| the six backgrounds (5.5 MP, 12.5 MB to 0.95 MB) | 1 | 442 | 12.5 | 26 |
| | 2 | 245 | 22.6 | 43 |
| | 4 | 167 | 33.2 | 73 |
| | 6 | 103 | 53.8 | 103 |
| | 16 (6 used) | 112 | 49.4 | 104 |
| sixteen mixed pictures, to 1280x720 (75.6 MP, 48.6 MB to 1.54 MB) | 1 | 1412 | 54 | 151 |
| | 2 | 714 | 106 | 146 |
| | 4 | 546 | 139 | 215 |
| | 8 | 341 | 222 | 317 |
| | 16 | 281 | 269 | 424 |

4.3 times faster on six pictures with six tasks, 5.0 times on sixteen with sixteen. It does
not go further because a batch cannot finish before its slowest picture: the 4K JPEG alone
takes about 190 ms, most of it decoding, and the machine has 8 cores under its 16 threads.
Memory grows with the pictures held at once.

### Against ffmpeg and Pillow

ffmpeg 7.0.2 (static build, with libwebp) and the Pillow 10.2 imaging library (libjpeg-turbo,
zlib 1.3, libwebp 1.3.2) were the other image tools on this machine: no `cjpeg`, `pngquant`, `oxipng`,
`optipng`, `cwebp` or ImageMagick, so none of those was run. For `pix` and ffmpeg the time is
the wall time of one process, median of 7. For Pillow it is the one library call (`save`,
`resize`, `load`) timed on its own, median of 7, which leaves out starting its interpreter
and reading the input: compare it with a stage time of `pix`, not a wall time. Quality of
every tool's output was measured the same way, with `blood-vn-pix compare`. Both are outside
baselines, run by hand on this machine.

**JPEG**, `hangar.png` (1280x720) to 4:2:0:

| Tool | Settings | Bytes | MS-SSIM | PSNR | Time ms | Peak MB |
|---|---|---|---|---|---|---|
| pix | `--format jpeg --quality 90 --chroma 420` | 156,014 | 0.9906 | 33.89 | 14 wall (5 decode, 7 encode and check) | 16 |
| Pillow | `quality=90, subsampling=2` | 156,014 | 0.9906 | 33.89 | 1.7 encode only | |
| Pillow | `quality=90, subsampling=2, optimize=True` | 137,794 | 0.9906 | 33.89 | 3.6 encode only | |
| pix | `--format jpeg --quality 87 --chroma 420` | 117,915 | 0.9887 | 33.70 | | |
| ffmpeg | `-pix_fmt yuvj420p -q:v 2` (its best) | 117,953 | 0.9891 | 34.17 | 42 wall | 34 |
| ffmpeg | `-pix_fmt yuvj420p -q:v 3` | 52,159 | 0.9833 | 33.62 | 40 wall | 33 |

Blood's 4:2:0 JPEG is **byte for byte the file libjpeg-turbo writes** at the same quality:
`cmp` finds no difference on this picture or on three others tried (`hill.png` at quality
75, `sky.png` at 88, a 1280x720 photograph at 75). So nothing is lost against the usual
encoder at its defaults. (Its 4:4:4 files are not identical to libjpeg-turbo's; on the two
tried they were 0.2% and 4.5% smaller.) What neither does by default is choose Huffman tables to suit the
picture: with `optimize=True` libjpeg-turbo writes the same pixels in 11 to 23% fewer bytes
on those four files (12% here). ffmpeg does that too, which is why at the same size it
scores slightly better than `pix`; `pix` needs quality 88, 129,918 bytes, to match its
0.9891. ffmpeg's best setting stops short of the 0.99 floor on this picture.

**Decode and resize**, the 3841x2160 PNG photograph: decoding takes `pix` 22 ms and Pillow
61 ms; Lanczos to 1280x720 takes `pix` 8 ms and Pillow 61 ms. The whole job, PNG in, 1280x720
JPEG out, is 44 ms of wall time for `pix` at a fixed quality and 102 ms with `auto`, against
208 ms for `ffmpeg -vf scale=1280:720:flags=lanczos -pix_fmt yuvj420p -q:v 3`; 47,328 and
47,729 bytes. Quality was not compared there: the two resize differently, so there is no
common reference.

**Lossless**, bytes and wall time (Pillow: `save` only):

| Picture | pix PNG (`--effort fast`) | pix PNG (`--effort small`) | ffmpeg PNG (default) | ffmpeg PNG (`-pred mixed -compression_level 9`) | pix WebP | libwebp via ffmpeg (`-lossless 1`) |
|---|---|---|---|---|---|---|
| 720p grainy | 1,669,076, 21 ms | 1,669,076, 90 ms | 1,911,451, 110 ms | 1,801,037, 124 ms | 1,704,312, 19 ms | 1,537,450, 637 ms |
| 1080p flat test card | 193,383, 22 ms | 192,399, 62 ms | 231,867, 43 ms | 205,077, 129 ms | 223,958, 19 ms | 122,348, 330 ms |
| 4K soft illustration | input kept (6,428,659), 274 ms | input kept (5,952,510), 1043 ms | 6,812,506, 1296 ms | 6,137,818, 10,927 ms | 6,968,076, 217 ms | 4,841,198, 3969 ms |
| 1024 icon, transparent | input kept (359,053), 22 ms | input kept (345,474), 61 ms | 342,430, 57 ms | 361,286, 309 ms | 398,206, 18 ms | 229,488, 270 ms |

On the first row Pillow writes a PNG of 1,723,910 bytes in 93 ms and, with `optimize=True`,
1,657,469 bytes in 108 ms; its lossless WebP is 1,536,980 bytes in 571 ms.

"Input kept" means the file it was given (5,528,773 and 304,906 bytes, both already
optimised by whoever made them) was smaller than anything written here, so it was passed
through; the figure in brackets is what would have been written. Read plainly: Blood's PNG
writer is 2 to 5 times faster than ffmpeg's and smaller on three of the four, though not on
the icon, and on the grainy picture it is within 1% of Pillow's `optimize=True` in a fifth
of the time; Blood's lossless WebP writer is 15 to 34 times faster than libwebp and 11 to
83% larger. Nothing here beats a PNG that has already been through an optimiser.

## Limits

- **No lossy format that keeps transparency.** Blood's `image` package writes lossless WebP
  only, so a sprite is a palette PNG or lossless. For a painted sprite that is the
  difference between 151 KB and 719 KB above; a lossy WebP with alpha would sit between or
  below. This is the largest thing missing.
- **JPEG is baseline with the standard Huffman tables**, 4:4:4 or 4:2:0: no progressive, and
  no tables fitted to the picture, which would make the same pixels 11 to 23% smaller (see
  the comparison above). A lossless pass that rewrites the tables is the next thing worth
  writing here; the decode-again check would make it safe to switch on.
- **PNG deflate is `std.compress.deflate` at level 6 or 9**: no zopfli-style search, so an
  already optimised PNG is kept, not beaten.
- **32 megapixels** is the decode limit (`image.Caps` default); a 10000x5622 JPEG is
  refused. A library caller can raise `Options.caps`, up to the `image` package's ceiling
  of 67 megapixels; the command line cannot.
- **Animations** are read as their first frame. Metadata (EXIF, ICC, orientation) is
  neither applied nor kept.
- **Colour hidden under full transparency** is not kept by resizing or by palette
  quantising (it becomes transparent black); a lossless write of an unresized picture
  keeps it.
- `batch` lists **symbolic links** under `"skipped"`.
- The quality figures are computed measures. Only one crop of one background was looked at
  by eye to settle the default floor.
