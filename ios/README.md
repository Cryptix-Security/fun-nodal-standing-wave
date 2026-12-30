# Nodal Glass for iPhone

A native iPhone version of [Nodal Glass](../README.md), the browser app that plays slow ambient tones and draws them as standing-wave (Chladni) patterns on a plate. The web app is the main product and the spec; this app ports it feature for feature.

This folder is source code for people who want to build the app themselves with Xcode. The app is not on the App Store. To just use Nodal Glass on a phone, [open it in your browser](https://cryptix-security.github.io/fun-nodal-standing-wave/).

It is a real native app, not a web view: SwiftUI for the controls, Metal for the picture, AVAudioEngine for the sound. It makes no network requests, uses only system fonts, and has no analytics.

Nodal Glass is not a medical device. No frequency or beat in it is claimed to treat or cure anything, or to change brain waves.

## Status

An early version. Everything the web app does is here:

- **Music.** The plate fills the screen. Controls live in a bottom sheet: Presets, Mode, Voices, Play along, Sound (scale, tone, pace, volume, reverb, binaural beat with rate and level), Tuning, Visuals, Record.
- **Patterns.** Step through the 16 patterns one at a time, each with its own note.
- **Primes.** A wave summed from up to 1,000 Riemann zeros is drawn in a strip under the plate while a marker counts from 2 to 100. Each peak strikes a note and flashes a pattern. The "Hear the primes" preset starts it.
- **Play along.** Eight notes of the scale to hold, up to four at once, with the voices running or stopped.
- **Share links.** "Share this setup" makes a link in the web app's format, so it opens the same setup on the website. "Open a copied link" reads one from the clipboard.
- **Recording.** An MP4 (H.264 and AAC) at 1080p, 1440p, 720p, Shorts or square, 30 or 60 fps, with the 3 second fade and the auto-stop timer. Saved through the system share sheet (Save Video, Save to Files).
- **About box.** A bar at the bottom of the controls explains whatever was last tapped or changed. It starts closed.
- Sound keeps playing with the screen locked and the ring switch on silent (playback audio session and the audio background mode).
- Settings are saved between launches.

Not built: an iPad layout, an App Store release, and links that open the app directly.

It has 43 automated tests, which check the sound by measuring it (frequencies and levels) and check a recorded video by opening the file. It has been tried in the iPhone simulator and on one iPhone. Treat it as a work in progress.

## Build and run

Needs Xcode 26 and, to regenerate the project, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
```

```bash
xcodebuild -project NodalGlass.xcodeproj -scheme NodalGlass -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build
```

```bash
xcodebuild -project NodalGlass.xcodeproj -scheme NodalGlass -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build test
```

Or open `NodalGlass.xcodeproj` in Xcode and press Run.

The simulator needs no signing. To run on a physical phone:

1. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and put your Apple team ID in it. Git ignores that file.
2. Change the bundle id in `project.yml` (`com.mtoren.nodalglass`) to one of your own, and run `xcodegen generate`.
3. Connect and unlock the phone, then build with `-allowProvisioningUpdates` and a `-destination` naming the phone, or press Run in Xcode.

## Layout

| Folder | What is in it |
| --- | --- |
| `NodalGlass/Model` | Scales, tunings, the voice table, presets, settings and their storage. Ported from `SCALES`, `baseFreq`, `degFreq`, `JI`, `V` and `PRESETS` in the web app. Also `Primes` (the Riemann zeros and the wave they sum to) and `SetupLink` (share links). |
| `NodalGlass/Audio` | `SynthCore` (oscillators, struck notes, low-pass, reverb, compressor, binaural pair, master fade), `AudioEngine` (AVAudioEngine and the audio session), lock-screen controls. |
| `NodalGlass/Engine` | `Conductor`: the drifting-voice scheduler, the three modes, held notes, and the link between settings, sound and picture. `Conductor+Primes` and `Conductor+Recording` hold those two features. |
| `NodalGlass/Render` | The Metal renderer and the plate shader, ported from the web app's WebGL fragment shader. `VideoRecorder` writes the MP4. |
| `NodalGlass/UI` | The SwiftUI screen, the controls sheet, the Primes number strip, the Record section and the About box texts (`Help`). |
| `NodalGlassTests` | Unit tests for pitch, the synth, the scheduler and modes, the primes maths, share links and the video recorder. |

## Things worth knowing

- **The shader is compiled at launch.** It is bundled as text (`Render/Plate.metal.txt`) and compiled with `makeLibrary(source:)`, because the Mac this was built on does not have Xcode's optional Metal Toolchain component. With the toolchain installed (`xcodebuild -downloadComponent MetalToolchain`) it could be renamed to `Plate.metal` and compiled at build time.
- **The audio is tested without hardware.** All sound is produced by `SynthCore`, which the tests render directly and through AVAudioEngine's offline mode, then check with an FFT: note frequencies, levels, timbres, the binaural pair in each ear, reverb tail, fade to silence.
- **A debug probe prints what the speaker gets.** In a Debug build, launch with the environment variable `NODAL_AUDIO_PROBE=1` and the app logs `AUDIOPROBE` lines with the output level and the strongest frequencies in each ear.
- **Differences from the web app.** The reverb is a custom convolution with a fixed seed (the browser makes a new random one per load). The compressor uses the browser's curve but simpler timing. The sand grain uses an integer hash, because the web shader's float hash shows a woven grid when zoomed far in. Added for the phone: pinch to zoom, lock-screen play and pause, a "Keep the screen on while playing" switch.
- **Recording draws its own frames.** The browser records its canvas. Here each recorded frame is drawn a second time, off screen, at the chosen frame size, so a portrait phone still makes a 16:9 video. The sound comes from a tap on the engine's output. Nothing can be drawn in the background, so a recording ends (and is kept) if the app leaves the screen. The readout, the controls and the Primes number strip are not in the video.
- **Share links point at the website.** The app has no link scheme of its own, so a link opens the web app. To open one in this app, copy it and use "Open a copied link".

## Privacy

The app collects nothing and makes no network requests. See [PRIVACY.md](PRIVACY.md).

## License

The [license](../LICENSE) at the top of this repository covers this folder too: Nodal Glass is free to use, but it is not open source.
