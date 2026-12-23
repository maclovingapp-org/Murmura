# Permissions and entitlements

Murmura asks for no macOS privacy permission. This table matches `App/Resources/Murmura.entitlements` (generated from
`project.yml`) and the Info.plist.

| Capability | Mechanism | Why | When |
|---|---|---|---|
| App Sandbox | `com.apple.security.app-sandbox` | Murmura only needs its own container. | Always |
| Outgoing connections | `com.apple.security.network.client` | MaclovingKit: update checks (Sparkle feed on macloving.app) and Report a Problem. Murmura's own features never use the network. | When checking for updates |
| Macloving keychain group | `keychain-access-groups` = `<team>.com.airlystudio.macloving` | MaclovingKit's shared sign-in for membership apps (unused while Murmura is free). | Only if membership is turned on |
| Sparkle installer | `temporary-exception.mach-lookup.global-name` for `-spks`, `-spki` | Sparkle 2 installs an update from inside the sandbox. | When installing an update |
| Hardened Runtime | `ENABLE_HARDENED_RUNTIME = YES` | Required for Developer ID notarization. No runtime exceptions. | Always |
| Open at login | `SMAppService.mainApp` | The person turns it on in Settings or onboarding; off by default. macOS may ask them to approve it in Login Items. | When turned on |
| Global shortcut | Carbon `RegisterEventHotKey` | Play and pause from any app. Sees only its own key combination, so no Input Monitoring or Accessibility. | Always (can be cleared) |
| Media keys, Now Playing | MediaPlayer (`MPRemoteCommandCenter`, `MPNowPlayingInfoCenter`) | The keyboard's play key and Control Centre. No permission. | After the first play |
| "Microphone in use" | Core Audio process objects (`kAudioProcessPropertyIsRunningInput`) | Pause during calls. Reads state only; the microphone is never opened, so no Microphone permission and no usage string. | Only when the setting is on |
| Output device | Core Audio device list, `AUAudioUnit.setDeviceID` | Play somewhere other than the system default. No permission. | When chosen |
| Shortcuts actions | App Intents | Play Mix, Stop, Set Timer. No permission. | When run |

Not used: Microphone, Accessibility, Input Monitoring, Screen Recording, Full Disk Access, Automation, notifications,
location, files outside the container.

Data: mixes in `~/Library/Containers/com.macloving.murmura/Data/Library/Application Support/Murmura/Mixes.json`;
settings in the container's preferences; prepared loops in the container's `Library/Caches/Loops` (safe to delete).
Logs contain no mix names, file paths or audio.
