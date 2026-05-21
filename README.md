# wallpaper-creator

A dependency-free Swift command-line tool that turns **two images** (one for
Light mode, one for Dark mode) into a single macOS **dynamic wallpaper** — a
`.heic` file that the system swaps automatically with the Light/Dark appearance
setting. Built directly on **ImageIO** for maximum quality.

## How it works

A macOS appearance wallpaper is one HEIC container holding two frames plus an
`apple_desktop:apr` metadata tag — a base64-encoded binary plist `{ "l": 0,
"d": 1 }` that maps **l**ight → frame 0 and **d**ark → frame 1. This tool builds
exactly that.

## Quality

- **Full resolution** — sources are decoded without thumbnailing or downscaling.
- **Deep color (10-bit, on by default)** — frames are encoded as HEVC *Main10*.
  10-bit (1024 levels per channel) is the maximum bit depth the HEIC wallpaper
  format supports; it is what keeps gradients free of banding. True 16-bit is
  not representable in a dynamic wallpaper because the container must be
  HEIC/HEVC — feed 16-bit PNG/TIFF sources and they are carried to 10-bit with
  minimal loss. Use `--no-deep-color` for smaller 8-bit files.
- **Wide gamut preserved** — Display P3 / sRGB color profiles are kept as-is.
- **Quality 1.0** — the maximum the ImageIO HEIC encoder offers (default).

After writing, the tool reads the file back and reports the actual frame count,
bit depth, color space, and whether the appearance metadata is present.

## Build

```sh
swift build -c release
```

The binary lands at `.build/release/wallpaper-creator`.

## Usage

```sh
wallpaper-creator --light day.png --dark night.png --output ~/Desktop/Mountains.heic
```

| Flag | Description |
| --- | --- |
| `-l, --light <file>` | Image shown in Light mode (frame 0) — **required** |
| `-d, --dark <file>` | Image shown in Dark mode (frame 1) — **required** |
| `-o, --output <file>` | Output `.heic` path (default `wallpaper.heic`) |
| `-q, --quality <0..1>` | HEIC quality, `1.0` = maximum (default) |
| `--no-deep-color` | Encode 8-bit instead of 10-bit |
| `--set` | Set the result as the desktop wallpaper |
| `-h, --help` | Show usage |

Source images should share the same pixel dimensions; otherwise macOS scales
them and the tool prints a warning.

## Setting the wallpaper

Pass `--set`, or do it manually in **System Settings → Wallpaper**. macOS reads
the appearance metadata and switches frames with the system Light/Dark setting.
# wallpaper_creator
