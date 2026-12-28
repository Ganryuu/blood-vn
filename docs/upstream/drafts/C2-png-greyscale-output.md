<!-- Feature request. Suggested title: -->
# [image] Write 8-bit greyscale and grey-alpha PNG (colour types 0 and 4)

<!-- Checked before writing: #9884 (open, 2026-12-27) asks for indexed PNG output (colour type 3, PLTE, tRNS)
     and covers palettes; it does not mention greyscale. #8293 (open) covers 16-bit. This is the remaining
     piece. It could equally be posted as a comment on #9884 if one "PNG output colour types" issue is
     preferred. -->

**Problem**

`image.png_encode` writes colour type 2 (RGB8) or 6 (RGBA8) whatever the picture holds, as the
README says ("`png_encode(src)` writes RGB8 if opaque, otherwise RGBA8"). A grey picture comes out
about 85% larger than it needs to be, and a grey picture with transparency about 55% larger. The
decoder already reads every PNG colour type, so a decode and encode of a grey PNG grows the file.

Found while building an application that re-encodes pictures to the smallest lossless form; we
carry our own greyscale PNG writer for this.

Reproduction (Blood 0.0.25, Linux x86_64; `png_encode` writes the same colour types with
`pkg/image` at `dev` d91143d1 built by the 0.0.25 compiler):

```sh
blood new repro && cd repro
blood pkg add image
# main.blood as below
blood build repro.main -o repro
ffmpeg -f lavfi -i mandelbrot=size=1280x720:rate=1 -frames:v 1 -pix_fmt gray grey.png
ffmpeg -f lavfi -i mandelbrot=size=1280x720:rate=1 -frames:v 1 \
  -vf "format=ya8,geq=lum='lum(X,Y)':a='255*gt(hypot(X-W/2,Y-H/2),200)'" -pix_fmt ya8 greyalpha.png
./repro grey.png grey-out.png
./repro greyalpha.png greyalpha-out.png
```

```blood
namespace repro

// usage: repro IN.png OUT.png
// Decodes IN, writes it with image.png_encode, and prints the header of what was written.
pub fn main() fails { std.sys.IoError, image.Error } {
    provide { std.sys.Host } {
        let a = std.os.args()
        let bytes = std.sys.Fs.read(a[0])?
        let info = image.inspect(bytes, image.Caps.default())?
        let src = image.decode(bytes, image.Caps.default())?
        let png = image.png_encode(src)?
        // PNG IHDR: byte 24 is the bit depth, byte 25 the colour type (0 grey, 2 RGB, 3 palette, 4 grey+alpha, 6 RGBA).
        std.sys.Stdio.write_out("in: ${bytes.len()} bytes, ${info.channels} channel(s); png_encode: ${png.len()} bytes, bit depth ${png[24]}, colour type ${png[25]}\n")?
        std.sys.Fs.write(a[1], png)?
    }
}
```

Output:

```
in: 150078 bytes, 1 channel(s); png_encode: 276077 bytes, bit depth 8, colour type 2
in: 178351 bytes, 2 channel(s); png_encode: 290378 bytes, bit depth 8, colour type 6
```

The same pixels written in their own colour type by Pillow 10.2 (zlib), decoded pixels identical
in every case:

| Picture (1280x720) | `image.png_encode` | Grey PNG, default settings | Grey PNG, `optimize=True` |
|---|---|---|---|
| grey | 276,077 (RGB8) | 148,571 (8-bit grey) | 137,401 |
| grey with transparency | 290,378 (RGBA8) | 186,252 (8-bit grey + alpha) | 174,056 |

At `dev` d91143d1 the package can write greyscale PNG only at 16 bits (`png_encode_16` with
`ColorType.Gray`): the first picture, widened to 16 bits, is 238,359 bytes. TGA and TIFF output at
`dev` already take a colour choice (`TgaEncodeOptions { color: .Gray }`,
`tiff_encode(src, color = .Gray)`); 8-bit PNG is the one without it.

Source: `pkg/image/png/encode.blood:222-229` picks between three and four bytes a pixel from
`image.opaque_fast` alone (`:217-224` at `dev`).

**Proposed behavior**

Either of:

- an explicit choice, in the style `dev` already uses for TGA and TIFF:
  `image.png_encode_as(src, color: image.ColorType)` with `.Gray`, `.GrayAlpha`, `.Rgb`, `.Rgba`,
  writing the red channel for the grey types as `tiff_encode` and `tga_encode` do; or
- an automatic one: `png_encode` writes colour type 0 or 4 when every pixel has R = G = B. The scan
  is one pass that can stop at the first coloured pixel, next to the opacity scan it already does.
  This changes the bytes `png_encode` writes for grey input, so tests that pin a CRC would move.

Indexed output (#9884) would sit beside it as a third lossless choice.

**Alternatives**

- Writing the PNG ourselves on top of `std.compress.deflate`, which is what we do now, duplicating
  the package's row filtering.
- `png_encode_16` with `ColorType.Gray` at `dev`: greyscale, but two bytes a sample for 8-bit data.
