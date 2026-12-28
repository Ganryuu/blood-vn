<!-- NOT a new issue. C3 is covered in part by #5863 "[image] A faster `webp_encode` with smaller files, plus
     lossy and animated WebP" (open, Backlog, opened 2026-12-25), which lists a lossy encoder among the parts
     to port but says nothing about transparency and gives no lossy measurement. This is a comment the owner
     may add there. That `webp_encode` is lossless only is documented (README: "`webp_encode(src)` writes
     lossless VP8L"), so there is nothing to report as a bug. -->

One use for the lossy encoder that the issue does not name: transparency. Today the package has no
lossy output that keeps an alpha channel (JPEG drops alpha; PNG, WebP, GIF, QOI and BMP output are
lossless or palette-bound), so a sprite with soft edges can only be written lossless. The decoder
already reads lossy WebP with alpha (`VP8` + `ALPH`); the encoder side is what is missing.

A measurement of the gap, on a 720x1080 photograph cut out by a blurred ellipse (soft alpha):

| Encoder | Bytes |
|---|---|
| `image.png_encode`, Blood 0.0.25 (RGBA8) | 911,044 |
| `image.webp_encode`, Blood 0.0.25 (lossless VP8L) | 790,200 |
| `image.webp_encode`, `dev` d91143d1 (lossless VP8L) | 789,454 |
| libwebp 1.3.2, lossless | 571,598 |
| libwebp 1.3.2, lossy with alpha, quality 90 | 63,750 |
| libwebp 1.3.2, lossy with alpha, quality 75 | 46,036 |

So for this kind of picture the lossy-with-alpha file is 12 to 17 times smaller than the best the
package can write. If the lossy encoder from this issue lands, writing `VP8X` + `ALPH` (the alpha
plane can reuse the lossless coder) is the part that would matter most to anyone shipping sprites.
Found while building an application that compresses game art.
