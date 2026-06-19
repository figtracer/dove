# dove

minimal macos wav a/b comparison tool.

## what it does

- loads two matching wav files as A and B
- switches the active source from the CoreAudio render callback
- keeps one shared playhead, so A and B stay at the same sample position
- rejects mismatched sample rate, channel count, sample format, or bit depth
- does not run automatic loudness matching, eq, normalization, or hidden dsp
- has manual gain trim for A and B
- has optional clickless switching with a 128-sample crossfade
- space toggles play/pause, tab switches A/B

## audio notes

dove is intentionally strict. it does not resample files in the app. use two wav files with the same format and set your output device to the same sample rate. dove will try to move the default output device to the file sample rate when CoreAudio allows it, and stops playback if the device remains at a different rate.

strict mode at unity gain copies source PCM frames directly into the output render buffer. non-zero gain trim changes the samples by design.

strict hard switching between different waveforms can create a discontinuity at the switch sample. turn on clickless switch to smooth that transition with a tiny 128-sample crossfade. clickless mode is intentionally not bit-perfect during the crossfade window.

## requirements

- macOS 14 or newer
- Apple Silicon mac
- Swift 5.10+ / Xcode command line tools

## quick start

```bash
swift run DoveCheck
swift run Dove
```

## package

```bash
scripts/package_release.sh
open dist/Dove.app
```

the script builds a release binary, creates `Dove.app`, ad-hoc codesigns it, and writes `dist/Dove-macOS-arm64.zip`.

## license

MIT
