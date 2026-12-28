<!-- NOT a new issue. C1 is already filed as #1731 "pkg/image: smaller JPEGs with optimal Huffman tables"
     (open, Backlog, opened 2026-12-23, with a patch in the author's fork). It covers our claim exactly:
     default tables only, 4:2:0 output byte-identical to libjpeg-turbo, optimal tables proposed, default
     kept as an alternative. This is a comment the owner may add to #1731; it adds measurements on a
     different kind of picture, where the saving is three to five times what the issue reports. -->

More numbers for this, from a different kind of picture. The issue measures six Kodak photographs
(1.2% to 5.5% smaller). On flat illustrations, gradients and grainy backgrounds, the kind of picture
a game or a visual novel ships, the saving is larger: 2.8% to 25.3%, 10.6% at the median, on nine
pictures at two qualities.

Method: Blood 0.0.25, `image.jpeg_encode_420(src, q)`, against libjpeg-turbo 2.1.5's `cjpeg`
with `-quality q -sample 2x2`, without and with `-optimize`, all from the same pixels. In all 18
cases the Blood file is byte for byte the `cjpeg` file without `-optimize` (`cmp`), and the
`-optimize` file decodes to the same pixels (`djpeg` of both, `cmp`), so the difference is the
Huffman tables alone. `jpegtran -optimize` on the Blood file gives the same bytes as
`cjpeg -optimize`. `pkg/image` at `dev` d91143d1 writes the same bytes as 0.0.25 on the three
files I compared.

| Picture | Size | Quality | `jpeg_encode_420` | optimal tables | Smaller by |
|---|---|---|---|---|---|
| flat test card (`testsrc2`) | 1920x1080 | 75 | 81,764 | 66,738 | 18.4% |
| | | 90 | 117,071 | 104,420 | 10.8% |
| fractal (`mandelbrot`) | 1280x720 | 75 | 57,991 | 54,752 | 5.6% |
| | | 90 | 96,499 | 93,780 | 2.8% |
| gradient with noise | 1280x720 | 75 | 681,452 | 643,528 | 5.6% |
| | | 90 | 990,636 | 876,579 | 11.5% |
| painted background 1 (grain over gradients) | 1280x720 | 75 | 51,240 | 38,252 | 25.3% |
| | | 90 | 156,083 | 137,969 | 11.6% |
| painted background 2 | 1280x720 | 75 | 56,968 | 43,829 | 23.1% |
| | | 90 | 167,160 | 149,881 | 10.3% |
| painted background 3 | 1280x720 | 75 | 72,975 | 58,373 | 20.0% |
| | | 90 | 144,066 | 131,082 | 9.0% |
| photograph, clouds | 1920x1080 | 75 | 86,719 | 73,174 | 15.6% |
| | | 90 | 188,324 | 178,300 | 5.3% |
| photograph, desert | 1920x1077 | 75 | 127,669 | 117,641 | 7.9% |
| | | 90 | 198,555 | 188,224 | 5.2% |
| illustration | 1920x1080 | 75 | 101,121 | 87,964 | 13.0% |
| | | 90 | 191,992 | 183,819 | 4.3% |

The three painted backgrounds were themselves decoded from quality-90 JPEGs before this test; the
other six were not. The first three pictures can be made by anyone:

```sh
ffmpeg -f lavfi -i testsrc2=size=1920x1080:rate=1 -frames:v 1 -pix_fmt rgb24 testsrc2.png
ffmpeg -f lavfi -i mandelbrot=size=1280x720:rate=1 -frames:v 1 -pix_fmt rgb24 mandelbrot.png
ffmpeg -f lavfi -i "gradients=size=1280x720:rate=1:seed=7,noise=alls=12:allf=u" -frames:v 1 -pix_fmt rgb24 gradnoise.png
```

and the two reference files for each with libjpeg-turbo's own tools:

```sh
ffmpeg -i testsrc2.png -pix_fmt rgb24 testsrc2.ppm
cjpeg -quality 75 -sample 2x2 testsrc2.ppm | wc -c             # 81764, the bytes jpeg_encode_420 writes
cjpeg -quality 75 -sample 2x2 -optimize testsrc2.ppm | wc -c   # 66738
```

On the question in the issue of default or option: the 4:2:0 encoder is tested for byte equality
with libjpeg-turbo's default tables (`pkg/image/jpeg_internal_tests.blood:85-92`), so an option
(for example `jpeg_encode_with(src, JpegEncodeOptions { quality, subsampling, optimize: true })`)
keeps that guarantee and the four pinned CRCs. Found while building an application that
re-encodes backgrounds; it would take the option every time.
