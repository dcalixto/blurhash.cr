# blurhash.cr (fork)

A pure Crystal implementation of [Blurhash](https://github.com/woltapp/blurhash).

Blurhash is an algorithm written by [Dag Ågren](https://github.com/DagAgren) for
[Wolt (woltapp/blurhash)](https://github.com/woltapp/blurhash) that encodes an
image into a short (~20-30 byte) ASCII string. When the string is decoded back
into an image you get a gradient of colors that represents the original one —
useful as an image placeholder before loading, or even to censor the contents of
an image [à la Mastodon](https://blog.joinmastodon.org/2019/05/improving-support-for-adult-content-on-mastodon/).

This fork keeps the algorithm and changes how pixels get in, so it can be used
together with projects that already have their own image pipeline.

## What changed in this fork

1. **PNG only for `encode(path)`.** `stumpy_jpeg` was dropped: it is from 2019
   and raises `Unsupported marker 216` on JPEGs with an embedded EXIF thumbnail
   (`parse_segment`), i.e. exactly the phone/camera photos. It also dragged the
   `matrix` shard in.
2. **Raw pixels entry point.** `encode(x, y, pixels, width, height, channels)`
   takes RGB/RGBA bytes, so any decoder you already have (ffmpeg, libvips,
   stb_image...) can feed the encoder — no extra decoder dependency.
3. **`stumpy_png` by version range** (`>= 4.5.2`) instead of `branch: master`,
   so it resolves in projects that pin `stumpy_png` by tag (the shards resolver
   does not unify a branch with a version requirement).
4. **Two correctness fixes**, validated against the reference C implementation
   (`woltapp/blurhash`):
   - the DC normalisation check compared `x_component` with itself, halving all
     components with `y > 0` and `x == 0`;
   - the AC maximum used the signed maximum instead of the **absolute** one
     (`fabsf` in the reference), which saturated coefficients and produced hashes
     that official decoders (Dart/JS) render differently.

Hashes now match the reference implementation for the same pixels — see
`spec/blurhash_spec.cr`, where the expected values were generated with the C
implementation.

## Installation

```yaml
dependencies:
  blurhash:
    github: dcalixto/blurhash.cr
```

```console
$ shards install
```

## Usage

### From a PNG file

```crystal
require "blurhash"

puts Blurhash.encode(
  x_components: 4,
  y_components: 3,
  path: Path["foo.png"]
)
```

### From decoded pixels (JPEG, WebP, video frame...)

Decode however you like and hand the bytes over. Downscale first: the encoder is
`O(width * height * components)` and a full-size photo would be slow.

```crystal
# ffmpeg: 32x32 RGB24 raw frame
io = IO::Memory.new
Process.run("ffmpeg", args: ["-loglevel", "error", "-i", "photo.jpg",
                             "-vf", "scale=32:32", "-f", "rawvideo",
                             "-pix_fmt", "rgb24", "-"], output: io)

puts Blurhash.encode(4, 3, io.to_slice, 32, 32) # channels defaults to 3 (RGB)
```

`channels: 4` accepts RGBA and ignores alpha.

### Decoding a hash back to pixels

This shard only *encodes*. Decode on the client (every official library has a
`decode`, e.g. `flutter_blurhash` / `blurhash` for Dart and JS).

### CLI

```console
$ ./bin/blurhash 4 3 foo.png
```

## Contributing

This is a fork of [Sija/blurhash.cr](https://github.com/Sija/blurhash.cr);
upstream contributions should go there. For the fork-specific parts open an
issue/PR in this repository.

## Contributors

- [Sijawusz Pur Rahnama](https://github.com/Sija) — original shard
- [Daniel Calixto](https://github.com/dcalixto) — fork (PNG-only + pixels API + fixes)
