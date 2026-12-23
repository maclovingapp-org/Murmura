<p align="center">
  <a href="https://macloving.app/apps/murmura"><img src="docs/icon.png" width="128" height="128" alt="Murmura app icon"></a>
</p>

<h1 align="center">Murmura for Mac</h1>

<p align="center"><strong>Mix rain, wind, a café, a fire, waves and coloured noise into the room you work best in.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/murmura"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/murmura">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

An ambient sound mixer for the menu bar: sixteen sounds, each a band you drag to set its level, with mixes, a timer and a global shortcut.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

Murmura mixes ambient sounds for concentration and rest. Each of its sixteen sounds sits on its own band of dusk colour, and the length of the band is its level: drag it to make that sound louder or quieter. Any number of sounds play together.

It lives in the menu bar, with a mixer window when you want it. Six mixes come built in, and you can make your own; levels are remembered per mix. Every start, stop and change of mix fades, so nothing ever cuts in or out.

Use it to:

- Shut out a noisy office or a quiet room that feels too quiet
- Keep the same background sound for every work session
- Fall asleep or wind down to a mix that fades out on its own
- Run a focus period that ends when the sound stops

## Features

- **Sixteen sounds:** Rain, rain on a window, distant thunder, wind, waves, a stream, a fire, night insects, a café, a train, a forest, an air conditioner, an airplane cabin, and white, pink and brown noise.
- **Drag a band to set its level:** Every sound is a band of colour whose length is its level. Bands are sliders for VoiceOver and the keyboard too.
- **Your own mixes:** Six built-in mixes, such as Rainy study, Night train and Deep focus, plus as many of your own as you like. Each remembers its levels.
- **Smooth fades:** Play fades in, pause fades out, and switching mixes crossfades, so the sound never jumps.
- **Play from anywhere:** One click in the menu bar, a global shortcut (Control-Option-Command-M by default), the play key on your keyboard or Control Centre.
- **Timer:** Fade out and stop after 15 minutes to 1 hour 30 minutes, run a 25, 50 or 90 minute focus period, or set your own length up to 12 hours.
- **Drift:** Each level wanders gently within a small range, so a mix never feels like the same loop.
- **Its own output:** Play Murmura on a different output from your other sounds, for example headphones while the speakers stay free.
- **Pause during calls:** Optionally pause while a microphone is in use. Murmura only checks whether a microphone is busy; it never opens one.
- **Shortcuts actions:** Play Mix, Stop Murmura and Set Murmura Timer work in the Shortcuts app.

## Install

1. [Download Murmura](https://macloving.app/download/murmura) from macloving.app.
2. Open the disk image and drag Murmura to Applications.
3. Open it. Murmura checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- Works offline. The sounds are included in the app.

### Permissions

| Permission | Why |
| --- | --- |
| Login Items | Only if you turn on Open at login. macOS may ask you to approve Murmura in Login Items. |

## Privacy

- **Network:** Murmura's features never use the network. It connects to macloving.app only to check for updates, and when you send a problem report.
- **Your data:** Your mixes and settings stay on your Mac, inside Murmura's own sandboxed folder. Nothing is collected or sent.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Does Murmura need the internet?

No. Every sound is included in the app or generated on your Mac. The only connection is the update check.

### Does it listen to my microphone?

No. The optional pause during calls only checks whether another app is using a microphone. Murmura never opens one and asks for no microphone permission.

### Where do the recordings come from?

Every recording is public domain or CC0. The app's licences list each source and its author.

### Will it stop when my Mac sleeps?

Yes. It stops before sleep and, if it was playing, fades back in after your Mac wakes.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/Murmura.git
cd Murmura
open Murmura.xcodeproj
```

Pick the **Murmura** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/Murmura/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [Keyclack](https://github.com/maclovingapp-org/Keyclack): Hear the sound of a mechanical keyboard as you type, on the keyboard you already have.
- [Melo](https://github.com/maclovingapp-org/Melo): A fast, compact native macOS music player that plays virtually every audio format out of the box.
- [MIDI Maker AI](https://macloving.app/apps/midimaker): Turn a recording into MIDI you can edit.
- [MIDI Studio](https://github.com/maclovingapp-org/MIDIStudio): Write, edit and export MIDI songs.

See [all apps](https://macloving.app/apps).

## License

Murmura is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and Murmura names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
