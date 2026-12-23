# Licences

Everything Murmura ships that it did not write itself. Murmura's own code and artwork (the app icon, the glyphs): GPL-3.0 (see LICENSE). © 2026 Macloving, a Space Cherries LLC product.

## Sound recordings

Every recording is in the public domain: CC0 1.0 or an explicit public-domain dedication. Each was checked on its source page on 13 November 2026. The loops in `App/Resources/Sounds` were cut from these files by `script/make-loops.swift` with the ranges in `script/loops.json` (moved up to 2 seconds later so a loop point never lands on a transient; trimmed, converted to 44.1 kHz stereo, levelled, AAC 160 kbps). Recordings from freesound.org are the site's high-quality MP3 previews, the only version downloadable without an account.

| Sound | File | Source | Author | Licence | Used (about) |
|---|---|---|---|---|---|
| Rain | `rain.m4a` | [Storm in Quebec on August 10, 2023.flac](https://commons.wikimedia.org/wiki/File:Storm_in_Quebec_on_August_10,_2023.flac) | Wilfredo Rafael Rodriguez Hernandez (User:Wilfredor) | CC0 1.0 ([deed](https://creativecommons.org/publicdomain/zero/1.0/)) | 21:30 to 22:49 |
| Rain on a window | `rainroof.m4a` | [RAIN on glass window.wav by nicoproson](https://freesound.org/people/nicoproson/sounds/648529/) | nicoproson (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:10 to 1:29 |
| Distant thunder | `thunder.m4a` | [Distant Thunder by richwise](https://freesound.org/people/richwise/sounds/361401/) | richwise (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 1:25 to 4:01 |
| Wind | `wind.m4a` | [Wind and Leaves.wav by ecfike](https://freesound.org/people/ecfike/sounds/183496/) | ecfike (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:10 to 1:55 |
| Waves | `waves.m4a` | [Beach Waves 04.wav by DylanTheFish](https://freesound.org/people/DylanTheFish/sounds/463250/) | DylanTheFish (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:20 to 1:55 |
| Stream | `stream.m4a` | [Forest lawn creek.ogg](https://commons.wikimedia.org/wiki/File:Forest_lawn_creek.ogg) | Dsw4 (Wikimedia Commons user) | Public domain (author's dedication, {{PD-self}}) ([deed](https://commons.wikimedia.org/wiki/Template:PD-self)) | 1:06 to 2:40 |
| Fire | `fire.m4a` | [crackling_fire_021012.wav by moxobna](https://freesound.org/people/moxobna/sounds/145774/) | moxobna (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:05 to 1:39 |
| Night insects | `night.m4a` | [Night Crickets Back Porch.aiff by hdfreema](https://freesound.org/people/hdfreema/sounds/333221/) | hdfreema (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:05 to 1:39 |
| Café | `cafe.m4a` | [coffee shop ambience by waweee](https://freesound.org/people/waweee/sounds/370973/) | waweee (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 1:02 to 2:47 |
| Train | `train.m4a` | [inside train by baekhsong](https://freesound.org/people/baekhsong/sounds/372890/) | baekhsong (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 1:42 to 3:26 |
| Forest | `forest.m4a` | [Birdlife at Målsjon in Kristdala Sweden.wav by straget](https://freesound.org/people/straget/sounds/415646/) | straget (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:08 to 1:53 |
| Air conditioner | `fan.m4a` | [Looping Air Conditioning Unit by tijaylfs](https://freesound.org/people/tijaylfs/sounds/446319/) | tijaylfs (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 5:00 to 6:04 |
| Airplane cabin | `airplane.m4a` | [Airplane cabin ambience / atmosphere Airbus A330-300 by FillSoko](https://freesound.org/people/FillSoko/sounds/456092/) | FillSoko (freesound.org) | CC0 1.0 ([deed](http://creativecommons.org/publicdomain/zero/1.0/)) | 0:05 to 1:29 |

White, pink and brown noise are generated in code (`Packages/MurmuraCore/Sources/MurmuraCore/Noise.swift`); the pink noise filter is Paul Kellett's public-domain design from the music-dsp archive.

## Typefaces

- **Literata** (sound and mix names), Copyright 2017 The Literata Project Authors, SIL Open Font License 1.1. `App/Resources/Fonts/Literata.ttf`, licence in `App/Resources/Fonts/OFL-Literata.txt`.
- **Karla** (everything else), Copyright 2019 The Karla Project Authors, SIL Open Font License 1.1. `App/Resources/Fonts/Karla.ttf`, licence in `App/Resources/Fonts/OFL-Karla.txt`.

## Code

- **MaclovingKit** 1.0.0, MIT, https://github.com/maclovingapp-org/macloving-kit (About window, updates, onboarding).
- **Sparkle** 2.10.0 (updates, through MaclovingKit), MIT licence, https://github.com/sparkle-project/Sparkle.
- **SplitMix64** (drift seeds), public-domain algorithm by Sebastiano Vigna.
