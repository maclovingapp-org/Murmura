# Murmura design system: Dusk horizon

Decided 13 November 2026 for version 1.0, within the owner's brief ("a dusk horizon… ink, plum, moss, clay,
sand… Literata for names, Karla for everything else"). Murmura draws its own interface: no Liquid Glass, no
system materials, no SF Symbols and no SF for interface text in its windows. It stays a native Mac app: SwiftUI
and AppKit, real menus with shortcuts, keyboard focus everywhere, VoiceOver, Light/Dark, Increase Contrast,
Reduce Motion and a text size setting.

Code: `App/Sources/Design/DesignSystem.swift` (every colour, type role, space, radius and motion),
`Controls.swift` (pills, round buttons, switch, rail slider, segmented picker, menu pill, field, key cap,
notice), `Glyphs.swift` (the icon set and the menu bar icon). Views never use literal colours, fonts or sizes.
Screenshots of every surface: `docs/design-review/`.

## The idea

A mix is a dusk sky. Each sound is a horizontal band of colour; the lit length of the band is its level, and a
thin light line marks where the light ends (the level marker). The groups stack in the order of the sky at dusk,
top to bottom: **ink** (weather), **iris** (water), **plum** (fire and night), **clay** (places), **sand**
(machines) and **moss** (noise colours, the ground under everything). So the mixer window literally is a horizon,
and a mix is recognisable at a glance by which colours are lit and how far: the same slivers appear as each mix's
swatch in the sidebar, the menu bar panel and the onboarding.

Dark Mode is **dusk** (deep ink window, muted dusk bands, parchment text). Light Mode is **dawn** (warm paper
window, pale dawn tints of the same hues, ink text). The palette comes from the app icon, which is the same
horizon drawn as artwork (`App/Resources/AppIcon.icon/Assets/horizon.svg`).

## Colour roles

| Role | Dawn (light) | Dusk (dark) | Used for |
|---|---|---|---|
| `sky` | #F6F0E6 | #141622 | Window background |
| `surface` | #EEE6DA | #1A1D2B | Sidebar, bottom bar, settings cards |
| `raised` | #FCF9F4 | #232738 | Selected mix, secondary pills, notices, sheets |
| `field` | #FFFFFF | #0F111A | Text fields, slider rails, switch tracks, swatch ground |
| `text` | #1C1F2E | #F2E9DA | All primary text and glyphs, band names and values |
| `text2` | #535870 | #B8B1C2 | Secondary text, group labels |
| `hairline` | #DCD2C3 | #2C3043 | Dividers (decorative) |
| `focus` | #3E4FA6 | #F0C67E | Keyboard focus rings |
| `sun` | #2A2E45 | #EBC488 | The play button, primary pills, switches when on, the selected mix's bar |
| `onSun` | #F6F0E6 | #1A1C28 | Text and glyphs on `sun` |
| `horizon` | #1C1F2E | #F2E9DA | The level marker at the end of each band's fill |
| `warning` | #8E3A1E | #F0B08A | Notices that need attention, a missing output |

Band fills, two tones per hue so neighbouring bands stay apart (tone A for the first sound in a group, B for the
next, and so on). A band's unlit track is its fill mixed 62% toward `sky` (80% with Increase Contrast).

| Hue (group) | Dawn A / B | Dusk A / B |
|---|---|---|
| ink (Weather) | #A8B6D2 / #B6C2DA | #3A4766 / #323E5B |
| iris (Water) | #B8B0DD / #C5BEE4 | #4A4473 / #423C69 |
| plum (Fire and night) | #D9AACC / #E2B9D5 | #643A5D / #5A3353 |
| clay (Places) | #EAAE93 / #EFBDA5 | #86452F / #7A3E2A |
| sand (Machines) | #E9CB97 / #EFD6AB | #755A32 / #6A512C |
| moss (Noise colours) | #B3C79A / #C1D3AA | #45603A / #3D5534 |

**Increase Contrast** swaps in `dawnHighContrast` / `duskHighContrast`: a deeper or brighter window, secondary
text nearly as strong as primary, hairlines strong enough to see (bands also get a hairline outline), and tracks
further from their fills. Colour never carries meaning alone: a band's level is also its length, its marker and its
number; the current mix is also bold and has a bar; switches move their knob.

## Contrast (WCAG 2.2 AA), measured

Every pair below is checked by `Tests/MurmuraTests/DesignSystemTests.swift` against the tokens in code, in all four
palettes (the table shows the standard two). Re-run the tests after changing any colour.

| Pair | Dawn (light) | Dusk (dark) | Needs |
|---|---|---|---|
| Text on window, sidebar, raised, field (lowest) | 13.2:1 | 12.3:1 | 4.5:1 |
| Secondary text on the same (lowest) | 5.7:1 | 7.1:1 | 4.5:1 |
| Warning text on the same (lowest) | 6.1:1 | 8.0:1 | 4.5:1 |
| Focus ring on window, sidebar, raised (lowest) | 5.9:1 | 9.2:1 | 3:1 |
| Play button / primary pill on window, sidebar, raised (lowest) | 10.8:1 | 9.0:1 | 3:1 |
| Text on the play button and primary pills | 11.8:1 | 10.3:1 | 4.5:1 |
| Band names and values on band fills (lowest of 12 tones) | 8.0:1 | 5.3:1 | 4.5:1 |
| Band names and values on band tracks (lowest of 12 tones) | 11.7:1 | 10.7:1 | 4.5:1 |
| Level marker on band fills (lowest of 12 tones) | 8.0:1 | 5.3:1 | 3:1 |
| Level marker on band tracks (lowest of 12 tones) | 11.7:1 | 10.7:1 | 3:1 |
| Focus ring on band fills (lowest of 12 tones) | 3.6:1 | 4.0:1 | 3:1 |

Band tracks against the window are deliberately close (they read as one sky); the slider's state is carried by
the level marker, the band's text value and VoiceOver's value, which all pass. Hairlines are decorative.

## Type

Two bundled typefaces, both SIL Open Font License (`App/Resources/Fonts`, loaded with `ATSApplicationFontsPath`):
**Literata** (variable, optical size follows the point size) for sound and mix names; **Karla** (variable) for
everything else. Numbers use tabular figures where they change (levels, the timer). Sentence case everywhere.

| Role | Face | Size | Weight | Where |
|---|---|---|---|---|
| `caption` | Karla | 11 | 400 | Group labels, notes, settings details |
| `label` | Karla | 12 | 500 | Buttons, band values, menu pills |
| `body` | Karla | 13 | 400 | Sentences |
| `emphasis` | Karla | 13 | 600 | Primary buttons, settings titles |
| `heading` | Karla | 15 | 600 | Settings sections, sheet titles |
| `timer` | Karla | 15 | 500 | Countdown |
| `bandName` | Literata | 15 | 500 | Sound names on bands |
| `mixName` / `mixNameStrong` | Literata | 14 | 400 / 600 | Mix names in lists (strong = current) |
| `panelTitle` | Literata | 18 | 500 | Menu bar panel |
| `title` | Literata | 26 | 500 | The current mix in the mixer |
| `onboardingTitle` | Literata | 28 | 500 | Onboarding page titles |

**Text size** (Settings): Standard, Large (115%), Larger (130%). macOS has no system-wide Dynamic Type for custom
fonts, so Murmura scales its own type roles.

## Space, shape, motion

- Spacing scale 2, 4, 8, 12, 16, 24, 32. Window padding 24.
- Bands: 36 pt high (30 in the menu bar panel), 3 pt apart, 12 pt between groups, 5 pt corners, a 104 pt gutter for
  group names. Sidebar 224 pt. Window 900 × 880 by default (the whole horizon fits), 760 × 520 at the smallest.
- Controls are 28 pt pills (24 compact). Play is a 44 pt circle (36 in the panel). Focus rings are 2 pt, 3 pt outside.
- Motion follows the sound: a mix change animates the bands for the same 3 seconds the audio crossfades; a level
  drag follows the pointer with no animation; selection changes take 0.2 s. Reduce Motion removes the band
  animation (the sound still fades). Nothing bounces.

## Controls (all in `Controls.swift`)

- **Band** (`BandView`): an adjustable slider. Click or drag anywhere on it to set the level (whole percent;
  under 1% is off); Left and Right move 5% (Option: 1%); Home/End or Delete for off and full. VoiceOver: the
  sound's name, "62 percent" or "Off", increment and decrement. While a loop is being prepared for the first time
  its value reads "Preparing"; if a recording can't be read it reads "Unavailable".
- **Play** (`CircleButtonStyle`): sun circle; disabled with its reason as tooltip and VoiceOver hint ("Turn up a
  sound first.").
- **Pills** (`PillButtonStyle`): primary (sun, one per surface), secondary (raised with a hairline), quiet (text
  only), destructive (warning text).
- **Switch** (`DuskToggleStyle`): 34 × 20; off is an outlined field track with a text-coloured knob, on is a solid
  sun track. VoiceOver sees a standard toggle.
- **Rail slider** (`RailSlider`, volume): 3 pt rail filled in text colour to a 14 pt knob; arrow keys and
  VoiceOver adjust in 5% steps.
- **Segmented picker**: two to four options in a field-coloured pill track; the chosen one is a sun pill.
- **Menus**: the timer and the output are native menus (the list itself stays the system's) behind a pill label
  (`MenuPillLabel`). Right-click menus are native.
- **Fields** (`murmuraField`): a field-coloured pill with a hairline, 2 pt focus outline while editing.
- **Notices** (`NoticeBar`): a raised strip with a warning-coloured bar, one sentence, one action, dismiss.

## Glyphs

`Glyphs.swift` draws 22 glyphs on a 16 pt grid with one 1.5 pt round stroke (play and pause are filled): play,
pause, timer, sleep (crescent), focus, drift (a slow wave), plus, more, speaker, close, check, chevron, restore,
trash, pencil, duplicate, window, gear, mic, keyboard, horizon (the app's mark), off. The menu bar icon is a
template image of the horizon mark: three bands, solid while playing, the lower two dimmed while paused.

## What stays the system's

The menu bar and its menus, right-click menus, the timer and output menu lists, the window's traffic lights,
sheets' window frame, alerts, and the shared Macloving About window (never restyled). Onboarding uses the shared
`MaclovingOnboarding` template with Murmura's fonts, colours and buttons through its style hook; the template's
item icons are SF Symbols by design.

## Owner decisions

- 13 Nov 2026 (build prompt): own look, no Liquid Glass; dusk horizon bands; Literata and Karla.
- 13 Nov 2026 (run notes): build the whole app in this look without waiting; the owner reviews
  `docs/design-review/` later.
