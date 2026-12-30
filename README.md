# Nodal Glass

**Slow, meditative music that draws itself.** Nodal Glass plays soft, overlapping tones and shows each one as the pattern it would make on a vibrating plate, like sand dancing on a metal sheet, lit up like stained glass. You can watch, play along, and record the result as a video ready for YouTube.

![A 12-fold mandala pattern from Nodal Glass](screenshots/frame-mandala-12.jpg)

**[Open Nodal Glass in your browser](https://cryptix-security.github.io/fun-nodal-standing-wave/)**. Nothing to install, and it's free.

Nodal Glass is a just-for-fun side project from [Cryptix Security](https://github.com/Cryptix-Security). If you enjoy it, you can [support it on GitHub Sponsors](https://github.com/sponsors/Cryptix-Security). That's entirely optional.

[![Sponsor Cryptix Security](https://img.shields.io/badge/Sponsor-Cryptix%20Security-E6D3AE?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/Cryptix-Security)

## See it in action

[![Play the sample video](screenshots/sample-video-poster.jpg)](https://cryptix-security.github.io/fun-nodal-standing-wave/samples/nodal-glass-a432-just-minor-penta.mp4)

This sample runs for three and a half minutes and was made with Nodal Glass's own recorder. It uses a mandala plate, A = 432 Hz tuning, just intonation and the minor pentatonic scale. Click the picture to play it, with your sound on.

The repository holds a compressed copy of about 43 MB to keep downloads small. The app itself records at full quality.

### A four-minute walkthrough

[![Watch the walkthrough on YouTube](screenshots/walkthrough-thumbnail.jpg)](https://youtu.be/RV5Xv3F_HGA)

[This captioned walkthrough on YouTube](https://youtu.be/RV5Xv3F_HGA) shows every part of the app in about four minutes, including the Riemann zeros scale and Hear the primes. There is no voice-over. The sound is the app itself.

## Recent improvements

### December 2026

![Primes mode: a wave that jumps at the prime numbers, under a mandala](screenshots/frame-primes.jpg)

- **Hear the primes.** A new Primes mode adds up waves from the Riemann zeros and strikes a note wherever the sum jumps, which happens at the prime numbers. See [Hear the primes](#hear-the-primes).
- **Pattern explorer.** A new Patterns mode steps through the 16 plate patterns one at a time, each with its own note and an explanation. See [Mode](#mode).
- **Real sand.** A switch that shows one sand shared by all the notes, as on a real plate. See [why several notes at once is tricky](#why-several-notes-at-once-is-tricky).
- **Riemann zeros scale.** Notes spaced like numbers tied to the primes. See [Notes from the prime numbers](#notes-from-the-prime-numbers).
- **The About box.** A fixed box at the bottom of the panel explains whatever you point at or tap. See [The About box](#the-about-box).
- **Presets.** Six one-tap setups, including the three from [Suggested settings](#suggested-settings).
- **Share links.** Copy a link that opens Nodal Glass with your exact setup. Links copied from a downloaded copy point at the public site, so anyone can open them. See [Presets and share links](#presets-and-share-links).
- **Binaural beat.** An optional headphone mode that plays a slightly different tone in each ear, from 1 to 40 Hz apart. See [Sound](#sound).
- **A walkthrough video.** A four-minute captioned tour of the whole app, on YouTube. See [A four-minute walkthrough](#a-four-minute-walkthrough).
- **iPhone app source.** An early native iPhone version, as source code to build with Xcode. See [An iPhone app, for builders](#an-iphone-app-for-builders).

### September 2026

- **First release**, with the four voices, play-along keys, tunings, mandala and square plates, and the video recorder.
- **A sample video** in this guide. See [See it in action](#see-it-in-action).
- **New starting setup**: the 12-fold mandala, A = 432 Hz tuning, and the note readout hidden until you turn it on.

---

## Contents

- [See it in action](#see-it-in-action)
- [Recent improvements](#recent-improvements)
- [Getting started](#getting-started)
- [A tour of the controls](#a-tour-of-the-controls)
- [Recording a video for YouTube](#recording-a-video-for-youtube)
- [Suggested settings](#suggested-settings)
- [The science: standing waves in plain words](#the-science-standing-waves-in-plain-words)
- [Privacy](#privacy)
- [License and support](#license-and-support)

---

## Getting started

### The easy way

1. Open **[cryptix-security.github.io/fun-nodal-standing-wave](https://cryptix-security.github.io/fun-nodal-standing-wave/)**.
2. Press **Start**, or tap the Space bar. Browsers only allow sound after you click something, which is why nothing plays until you do.
3. Turn your volume to a comfortable level and let it run.

![The full app: the pattern on the left, controls on the right](screenshots/app-overview.jpg)

### Running it from your own computer

You can also keep a copy that works without the website.

1. [Download the ZIP file](https://github.com/Cryptix-Security/fun-nodal-standing-wave/archive/refs/heads/main.zip).
2. Unzip it.
3. Double-click **index.html**. It opens in your web browser.

It works offline. The only difference is that the lettering falls back to your computer's standard fonts.

### What you need

- A recent version of Chrome, Edge, Safari or Firefox, on a computer, tablet or phone.
- Speakers or headphones. Headphones bring out the low drone best.
- Nothing else. There's no account, sign-up or app store.

On phones the pattern sits on top and the controls scroll underneath.

<p align="center"><img src="screenshots/phone.jpg" width="300" alt="Nodal Glass on a phone"></p>

### An iPhone app, for builders

The [ios](ios/) folder holds the source code of an early native iPhone version, with the same modes, sounds and patterns. It isn't on the App Store, so using it means building it yourself with Xcode on a Mac. [Its own guide](ios/README.md) explains how.

For everyone else, the website above is still the way to use Nodal Glass on a phone.

---

## A tour of the controls

The panel on the right holds every setting. Press **H** to hide it for a clean, full view of the pattern, and **F** for full screen. Your settings are remembered the next time you open the page in the same browser.

### The About box

<img src="screenshots/panel-about.png" width="380" align="right" alt="The About box explaining the Real sand switch">

A box pinned to the bottom of the panel explains whatever you point at, tab to, tap or change: what it does, what to look or listen for, and which parts are real science and which are artistic. When you aren't pointing at anything, it describes what is playing. Press the **About** bar to fold it down to one line, which is how it starts on phones.

<br clear="right">

### Presets and share links

<img src="screenshots/panel-presets.png" width="380" align="right" alt="The Presets panel">

- **Presets** are one-tap setups: Calm 528 Hz, Classic plate, Cool blues, Real sand, Riemann zeros and Hear the primes. Each one sets everything up and starts the sound. Your volume and recording settings are left alone.
- **Copy share link** copies a link that holds your current sound, tuning, colors, visuals and mode. Anyone who opens it gets the same setup.
- **Reset all** puts the sound, tuning, colors and visuals back to how they started.

<br clear="right">

### Mode

<img src="screenshots/panel-mode-patterns.png" width="380" align="right" alt="The Mode panel, set to Patterns">

- **Music** plays the four drifting voices. This is the normal mode.
- **Patterns** steps through the 16 plate patterns one at a time. Each one plays its own note, and the About box explains its numbers and its shape. Use the arrow buttons or the **←** and **→** keys.
- **Primes** plays a wave built from the Riemann zeros that jumps at the prime numbers. See [Hear the primes](#hear-the-primes).

The four voices pause in Patterns and Primes.

<br clear="right">

![Pattern 6 of 16 on the square plate, in Patterns mode](screenshots/frame-pattern.jpg)

### Voices

<img src="screenshots/panel-voices.png" width="380" align="right" alt="The Voices panel">

Four voices play at once, from the low **Drone** up to the **High** voice. Each one drifts to a nearby note on its own clock, every few seconds for the high voice and every twenty or so for the drone. Because the clocks never line up, the music and the pattern never repeat exactly.

- **Switch** turns a voice on or off.
- **Color dot** opens a color picker, so you can choose each voice's color. **Reset colors** brings back the originals.
- The small text shows the note's exact frequency in hertz (Hz, vibrations per second) and its pattern number, for example `(2,5)`.

<br clear="right">

### Play along

<img src="screenshots/panel-play.png" width="380" align="right" alt="The Play along panel">

Eight notes you can add on top of the voices. Tap one to hold it and tap again to let it fade. You can hold up to four at once, or use the number keys **1** to **8**. Played notes have their own color, which you can also change.

<br clear="right">

### Sound

<img src="screenshots/panel-sound.png" width="380" align="right" alt="The Sound panel, with the binaural beat switched on">

- **Scale** is the set of notes the voices choose from.
- **Tone** is the character of the sound: Soft organ, Pure sine, Hollow or Warm reed.
- **Pace** is how often notes change. Lower is slower and calmer.
- **Volume** sets the listening level. It also sets the level of any video you record.
- **Reverb** adds a sense of space, like a large quiet room.
- **Binaural beat, for headphones** adds a quiet pure tone in each ear, a few hertz apart. Through headphones your hearing combines the two into a slow pulse. It's off by default.
  - *Beat rate* sets how many times a second the pulse comes, from 1 to 40 Hz. The left ear gets the key note and the right ear is higher by the rate you choose.
  - *Beat level* sets how loud the two tones are next to the music.
  - Through speakers the tones mix in the air and you hear an ordinary wobble instead. Studies disagree on whether binaural beats change brain waves, so Nodal Glass doesn't claim that they do.

<br clear="right">

| Scale | What it feels like |
|---|---|
| Major pentatonic | Open, bright and peaceful. No note ever clashes with another. |
| Minor pentatonic | Gentle and inward. Also clash-free. |
| Dorian | Thoughtful, with a little more movement. |
| Lydian | Dreamy and floating. |
| Hirajōshi | A Japanese scale, spare and slightly melancholy. |
| Plate resonances | Every note is played at the real relative pitch of its pattern. Otherworldly. See [the science](#from-strings-to-plates). |
| Riemann zeros | Notes spaced like numbers tied to the primes. Tense and strange, and some notes clash. See [the science](#notes-from-the-prime-numbers). |

### Tuning

<img src="screenshots/panel-tuning.png" width="380" align="right" alt="The Tuning panel">

- **Reference** picks what the music is tuned to.
  - *Standard, A = 440 Hz* is the tuning almost all modern music uses.
  - *A = 432 Hz*, the default, is a popular alternative that sits slightly lower.
  - *Built on a frequency* builds the whole scale on any frequency you type in. Buttons for the commonly used Solfeggio set (174, 285, 396, 417, 528, 639, 741, 852 and 963 Hz) are one tap away. The hint underneath tells you where that exact frequency appears, for example "528 Hz itself comes up … on key 7."
- **Key** (standard tunings only) chooses the home note.
- **Intonation**
  - *Equal* is the tuning of a piano, where every step is the same size.
  - *Just* tunes every interval to a simple whole-number ratio. Long held notes then blend smoothly, without a slow wobble.
- **Hold the drone on the key note** keeps the lowest voice on the home note as a steady anchor while the others wander.

<br clear="right">

### Visuals

<img src="screenshots/panel-visuals.png" width="380" align="right" alt="The Visuals panel">

- **Plate** chooses the shape: a 12-, 8- or 6-fold mandala, or a square plate. The 12-fold mandala is the default.
- **Zoom** moves the pattern closer or farther.
- **Rotation** slowly turns the pattern, in degrees per minute. Set it to 0 to keep it still.
- **Shimmer** sets how fast the colored panes pulse.
- **Glass** sets how strongly the panes between the lines are colored.
- **Sand lines** sets how thick the bright lines are.
- **Real sand** shows one sand shared by all the notes, as on a real plate. See [why several notes at once is tricky](#why-several-notes-at-once-is-tricky).
- **Show the note readout** adds a list of the sounding notes, with their frequencies, in the corner of the stage. It's off by default and never appears in recordings.

<br clear="right">

### Keyboard shortcuts

| Key | What it does |
|---|---|
| Space | Start or stop |
| 1 to 8 | Hold or release a play-along note |
| ← and → | Previous or next pattern, in Patterns mode |
| R | Start or stop recording |
| H | Hide or show the controls |
| F | Full screen |

---

## Recording a video for YouTube

<img src="screenshots/panel-record.png" width="380" align="right" alt="The Record panel">

Nodal Glass can record the pattern and the sound together into a video file. The frame you see on screen is exactly what gets recorded. The controls, the note readout, the number strip in Primes mode and your mouse pointer are left out.

1. **Frame** picks the video's shape and size.
   - 1920 × 1080 is standard YouTube HD.
   - 2560 × 1440 is sharper, with bigger files.
   - 1280 × 720 is lighter, for slower computers.
   - 1080 × 1920 is for YouTube Shorts.
   - 1080 × 1080 is square.
2. **Frame rate**: 30 fps is plenty for slow music, and 60 fps is extra smooth.
3. **Quality**: *Standard* uses YouTube's recommended upload bitrate. *High* makes larger files.
4. **Stop after** records for a set time, from 1 to 30 minutes, then stops by itself.
5. **Fade in and out** eases the picture and sound in at the start and out at the end.
6. Press **Record**, or **R**. The line above the button estimates the file size.
7. When it's done, a preview appears. Press **Save video** to download the file.

<br clear="right">

<p align="center"><img src="screenshots/panel-recorded.png" width="300" alt="A finished recording, ready to save"></p>

**File types.** Chrome, Edge and Safari usually save an MP4 file; Firefox saves WebM. YouTube accepts both. To upload, open [YouTube Studio](https://studio.youtube.com), choose **Create**, then **Upload videos**.

**Tips for a clean recording**

- **Keep the Nodal Glass tab in front.** Browsers slow down tabs you aren't looking at, which makes the video stutter.
- **Plug in a laptop** for long recordings, and close other heavy apps.
- **Long videos make big files.** Thirty minutes at 1080p is roughly 1.8 GB.
- **Name files by tuning.** File names include the tuning and scale, for example `nodal-glass-528hz-just-major-penta-20260928-1733.mp4`, so takes stay easy to tell apart.
- **Recording on phones** depends on the phone's browser. A computer gives the most reliable results.

---

## Suggested settings

Here are three starting points. Each one is also a one-tap button under **Presets**. Mix and match freely.

**Calm 528 Hz mandala**

- **Plate:** 12-fold mandala
- **Scale:** Major pentatonic
- **Tuning:** Built on a frequency, 528 Hz, Just intonation, Hold the drone on
- **Motion:** Pace 0.7×, Rotation +6°/min, Shimmer 0.6×
- **Tone:** Soft organ or Pure sine, Reverb about 60%

![Calm 528 Hz mandala](screenshots/frame-mandala-12.jpg)

**Classic plate**

- **Plate:** Square plate
- **Scale:** Minor pentatonic
- **Tuning:** Standard
- **Everything else:** default settings. This is closest to the real sand-on-metal experiment.

![Square plate](screenshots/frame-square-plate.jpg)

**Cool blues**

- **Plate:** 8-fold mandala
- **Colors:** set each voice to a shade of blue or violet
- **Visuals:** Glass about 130%, Sand lines about 3.5

![Blue and violet mandala](screenshots/frame-mandala-blues.jpg)

---

## The science: standing waves in plain words

### What is a standing wave?

Pluck a guitar string and it doesn't just wobble randomly. Waves race along it, bounce off both ends and overlap with themselves. At certain pitches the overlapping waves line up perfectly and settle into a steady shape that seems to stand still while it vibrates. That's a **standing wave**.

![A vibrating string showing nodes and antinodes](screenshots/science-string.png)

- **Nodes** are the points that never move.
- **Antinodes** are the points that swing the most.

A string can only do this at particular pitches. Those pitches are its natural notes, or **resonances**, and each one has its own shape.

### From strings to plates

In 1787 the German scientist **Ernst Chladni** sprinkled sand on a thin metal plate and made it ring with a violin bow. The sand bounced off the moving parts and gathered along the lines that stayed still: the plate's nodes. At each resonant pitch, a different pattern appeared. These are now called **Chladni figures**, and the study of visible sound patterns is often called **cymatics**.

Nodal Glass draws these patterns mathematically for an idealized square plate. Each pattern has a pair of numbers, like `(2,5)`, that describe how many times it ripples across and down. Low notes make simple patterns and high notes make busy ones, just like a real plate.

![Eight plate patterns, from simple to complex](screenshots/science-modes.jpg)

For this kind of plate, a pattern's pitch rises with the two numbers squared and added: m² + n². Pick the **Plate resonances** scale to hear each pattern at that true relative pitch.

### What the colors mean

- **The bright lines** are where sand would gather: the parts of the plate that stay still.
- **The colored panes** between them are the parts that move. Neighboring panes always move in opposite directions: one rises while the other falls.
- **The slow pulsing** is that back-and-forth. A real plate does it hundreds of times per second. Nodal Glass slows it down to a few seconds so you can see it.

### Why several notes at once is tricky

When two notes sound together on a real plate, the sand can only settle where *both* patterns are still at the same time. Usually that's just a few scattered points, so the beautiful lines break into dots. Nodal Glass lets each voice keep its own lines in its own color instead. The science is real, and this last step is the artistic part.

To see what one sand would really do, turn on **Real sand** under Visuals, or tap the **Real sand** preset. Then switch voices off one at a time and watch the lines come back.

![Real sand with two notes: the lines break into scattered spots](screenshots/frame-real-sand.jpg)

![Two notes on a real plate versus in Nodal Glass](screenshots/science-two-notes.jpg)

### About the mandalas

The mandala plates fold the square plate's pattern like a kaleidoscope, mirroring one slice around the circle. They're inspired by the round, symmetrical patterns that sound makes on the surface of water in a dish. The folding is an artistic choice rather than a simulation of a round plate.

### Notes from the prime numbers

In 1859 the mathematician **Bernhard Riemann** found that the prime numbers (2, 3, 5, 7, 11 and so on) are tied to a second list of numbers, now called the **Riemann zeros**. The list starts 14.13, 21.02, 25.01, and it never ends.

Treat each zero as the frequency of a wave and add a great many of them together. The combined wave peaks at the primes and at their powers, such as 4, 8 and 9. You can [read more and hear 100 zeros layered together](https://web.math.ucsb.edu/~stopple/explicit) on Jeffrey Stopple's page.

The **Riemann zeros** scale uses the first 16 zeros as notes. Here's what is real and what is artistic:

- **The spacing is real.** The second zero is 1.487 times the first, so the second note is 1.487 times the pitch of the first, and so on up the list.
- **The starting pitch is a choice.** The zeros aren't sounds and have no pitch of their own, so the lowest note is simply whatever you pick under Tuning.
- **You won't hear the primes themselves in this scale.** That takes many zeros added together in step, not a few slowly drifting voices. For that, use Primes mode, described next.
- **The patterns are the usual plate patterns.** They don't draw the primes.

It's a real piece of mathematics to listen to. It isn't a hidden message.

### Hear the primes

![Primes mode: the wave jumps at 17, 19 and 23, and more gently at 16](screenshots/frame-primes.jpg)

Set **Mode** to **Primes**, or tap the **Hear the primes** preset. A marker counts slowly upward from 2, and a strip under the pattern shows a wave: the sum of one wave for each Riemann zero. Wherever the wave jumps, a note is struck and a pattern lights up.

Nobody tells the wave what a prime is. Nodal Glass works out the zeros itself and adds up their waves, and the jumps land on the primes by themselves. They also land, more gently, on powers of primes such as 4, 8 and 9.

<img src="screenshots/panel-mode-primes.png" width="380" align="right" alt="The Mode panel, set to Primes, with the Zeros slider and the running count">

The **Zeros** slider sets how many zeros go into the sum, and it's the heart of the idea:

- **One zero** gives a single smooth wave that only hints at the first few primes.
- **Ten zeros** give bumps, some in the right places and some not.
- **A few hundred zeros** give a flat line that jumps right at the primes. From 2 to 100 there are 35 primes and prime powers. With 300 or 1,000 zeros the wave has exactly 35 clear peaks, one on each.

The panel keeps count as it plays, so you can check this for yourself.

<br clear="right">

What's real and what's artistic:

- **The wave and where it jumps are real mathematics.**
- **The notes, the patterns and the counting speed are artistic choices.** Each strike plays one of the 16 zero notes in turn, at a pitch set by your tuning.
- **The number strip is a guide.** It isn't included in recordings.

### A note on "healing frequencies"

Many people find slow, steady tones deeply relaxing, and calm music and meditation can genuinely help with stress. Nodal Glass is made for relaxation, meditation, creativity and curiosity. It is not a medical device, and it doesn't claim that any frequency treats or cures anything.

---

## Privacy

- **Everything runs inside your browser.** Nothing you play, choose or record is uploaded anywhere.
- **Recordings** are saved straight to your own computer.
- **Settings** are remembered only in your own browser.
- **Share links** hold settings only, such as the scale, tuning and colors. They're created on your own device.
- **The only outside connection** is to Google Fonts, for the lettering.

---

## License and support

**Free to use, not open source.** You can use Nodal Glass for free, personally or commercially. The videos and recordings you make with it are yours to publish and monetize, including on YouTube. A credit line such as "Made with Nodal Glass by Cryptix Security" is appreciated but not required.

What the license doesn't allow, without permission:

- selling the app
- redistributing modified versions
- removing the credits

See [LICENSE](LICENSE) for the full terms.

**Supporting the project.** Nodal Glass is free and always will be. If it brings you some calm and you'd like to say thanks, you can [sponsor Cryptix Security on GitHub](https://github.com/sponsors/Cryptix-Security).

**Credits.** A just-for-fun side project from [Cryptix Security](https://github.com/Cryptix-Security). The lettering uses [Syne](https://fonts.google.com/specimen/Syne), [Manrope](https://fonts.google.com/specimen/Manrope) and [IBM Plex Mono](https://fonts.google.com/specimen/IBM+Plex+Mono), served by Google Fonts under the SIL Open Font License.
