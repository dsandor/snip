# Snip

macOS menu bar screenshot tool. Free, no ads, no account.

Snip sits in the menu bar. Drag to capture a region, or capture a scrolling region and stitch it into one long image. After a capture you can highlight, draw a box or circle, or add an arrow.

## Features

Snip lives in the menu bar. Capture a region, capture a scrolling region, toggle clipboard copy, open Settings, or quit.

![Snip menu bar menu](screenshots/menu-bar.png)

Settings holds the shortcuts, save folder, and clipboard options.

![Snip Settings](screenshots/settings.png)

Region capture dims the screen. Drag a box and release.

![Region capture](screenshots/region-capture.png)

The annotator opens with the clip. Highlight, box, circle, or arrow, then copy or save.

![Annotate a screenshot](screenshots/annotate.png)

Scrolling capture keeps a border around the selected region. Scroll the content, then click Done. Snip stitches the frames into one long image.

![Scrolling capture](screenshots/scroll-capture.png)

## Install

Download the latest notarized build from [Releases](https://github.com/dsandor/snip/releases).

1. Unzip and move `Snip.app` to Applications.
2. Open Snip and allow Screen Recording when macOS asks.
3. Quit Snip from the menu bar and open it again.

Needs macOS 14 or later.

## Use

- Region capture: `⌘⇧6`
- Scrolling capture: `⌘⇧7`
- Screenshots save to `~/Pictures/Snip`

Change shortcuts, the save folder, and clipboard options from Settings in the menu bar menu.

Each capture mode can copy the clipping to the clipboard automatically. Turn that on in Settings, or from **Copy Region Capture to Clipboard** and **Copy Scrolling Capture to Clipboard**. Saving can still copy the annotated screenshot separately.

During a scrolling capture, scroll the selected region, then press Return or click Done. Escape cancels.

## Build from source

Needs a Mac with the Xcode command line tools.

```zsh
./build.sh
open Snip.app
```

`build.sh` signs the app with an Apple Development identity when one is in the keychain, so Screen Recording permission stays attached across rebuilds. If permission looks enabled but capture still fails, quit Snip and open it again.

## Package and release

`python3 scripts/package.py` builds a universal `Snip.app`, signs it, and writes `build/Snip-<version>-macos.zip`.

Signing uses environment variables. With none set, the build is ad hoc. With only some set, packaging stops.

```zsh
export SNIP_MACOS_IDENTITY="Developer ID Application: DevSQL, LLC (TEAMID)"
export SNIP_NOTARY_PROFILE="your-notary-profile"
python3 scripts/package.py --require-signing
```

`SNIP_NOTARY_API_KEY_JSON` can be used instead of `SNIP_NOTARY_PROFILE`. The release build is signed with a Developer ID Application identity and the hardened runtime, then notarized with `notarytool` and stapled.

```zsh
python3 scripts/release.py
```

`scripts/release.py` requires signing, then publishes the zip to GitHub Releases.

## License

Snip is free and must stay free of charge. It may not be resold, and it may not be bundled with commercial software. Selling it requires prior written approval from David Sandor and compensation to him. See [LICENSE](LICENSE).
