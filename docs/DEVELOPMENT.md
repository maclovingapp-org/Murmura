# Working on Murmura

## Architecture

```
Packages/MurmuraCore      Domain logic, no interface code, tested with Swift Testing
  Catalog, Mix, MixLibrary  the sounds and groups; mixes and the person's library (pure values)
  LibraryStore              versioned JSON, atomic writes, damaged files set aside, newer formats refused
  VoiceKernel               the real-time render kernel: loop or noise, power-domain level ramps, master fade, drift
  LoopBuilder, SeamMetrics  turns "loop + overlap" into a seamless loop; measures seams
  Noise, Drift, SessionTimer, KeyCombo
App/Sources
  Audio/AudioEngine         AVAudioEngine host: one AVAudioSourceNode per playing sound → main mixer → peak limiter
                            → output. Stops entirely when nothing can be heard. Output device and config changes.
  Audio/LoopCache           decodes a loop once (off the main thread), crossfades it, writes it to Caches and
                            memory-maps it read-only
  Audio/OutputDevices, MicrophoneMonitor, NowPlaying   Core Audio and MediaPlayer, event-driven (no polling)
  System/HotKey, LoginItem  Carbon hot key; SMAppService
  Model/AppModel            the one model: library, playback, timer, notices, sleep/wake, output, microphone
  Intents                   App Intents for Shortcuts
  Design                    tokens (DesignSystem.swift), controls, glyphs: see docs/design-system.md
  Views                     mixer window, bands, sidebar, menu bar panel, settings, onboarding (MaclovingOnboarding)
  Debug                     fixtures and the snapshot renderer (Debug builds only)
Tests/MurmuraTests          app tests: offline engine renders, every bundled loop's seam, contrast, the model
```

Audio path: the interface sets targets in lock-free atomics; each sound's kernel ramps toward them sample by sample
on the audio thread. Mix changes crossfade over 3 s at constant power; play fades in over 2.5 s; pause fades out
over 2 s; the timer's closing fade glides the master to silence. The engine stops (zero CPU) after the last fade.

## Build and run

```bash
script/build_and_run.sh
```

```bash
script/test.sh
```

Builds use `~/Library/Developer/Xcode/DerivedData/Murmura-local` because this folder is on an SMB drive.
`project.yml` (XcodeGen) is the source of truth for the project.

## Permissions

None. Murmura is sandboxed and asks for no privacy permission. The "pause while the microphone is in use" option
reads Core Audio's state of other processes and never opens a microphone. The only network use is MaclovingKit's
update check. Details: `docs/Permissions.md`.

## Data

- Mixes: `~/Library/Containers/com.macloving.murmura/Data/Library/Application Support/Murmura/Mixes.json`
- Settings: the container's `Library/Preferences/com.macloving.murmura.plist`
- Prepared loops: the container's `Library/Caches/Loops` (rebuilt when missing)

## Troubleshooting

- **No sound:** check the output in the bottom bar or Settings. If a chosen output was disconnected, Murmura pauses
  and offers "Play on System Output".
- **A band says "Unavailable":** its recording couldn't be read. Delete the container's `Library/Caches/Loops`
  folder and play again; if it persists, reinstall Murmura.
- **"Your mixes file was damaged":** Murmura moved it aside (Show File) and started with the built-in mixes.
- **"Saved by a newer Murmura":** your mixes open read-only until you update, so the newer file is never damaged.
- **The shortcut does nothing:** another app may own it; Settings says so. Choose another.
- **Paused by itself:** the microphone option (a call started), the timer, sleep, or a disconnected output. The menu
  bar panel says which.

## Licences

Recordings (all CC0 or public domain), the two OFL typefaces and the code dependencies: `LICENSES.md`.
