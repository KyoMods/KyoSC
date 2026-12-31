<p align="center">
  <img src="docs/kyosc-icon.png" width="112" alt="KyoSC icon" />
</p>

<h1 align="center">KyoSC</h1>

<p align="center">
  iOS tweak for <strong>SoundCloud 9.3.0</strong> (<code>com.soundcloud.TouchApp</code>) packaged under <code>app.kyosc.ios</code> (<code>app.kyosc.ios.*</code> for <code>PlugIns/*.appex</code>), with native Liquid Glass UI, Chroma OLED theme, karaoke lyrics, ad & upsell removal, sideloading fixes, and 9 alternate KyoCloud app icons.
</p>

<p align="center">
  <code>arm64</code> · <code>iOS 16.0+ (SDK 16.5)</code> · <code>Theos / Logos</code> · <code>UIDesignRequiresCompatibility = false</code> · <code>AGPL-3.0</code>
</p>

---

## Features

### Liquid Glass UI & Player
- Native `UIGlassEffect` dock with floating tab bar and mini-player (suppresses SoundCloud's stock tab bar and mini-player).
- Full-screen glass player with continuous morph transition from the mini-player, scrubber, likes sync, shuffle/repeat controls, and dynamic animated artwork backdrop (`KyoSCFlowLayer`).
- Quick access to SoundCloud's native player and comments from the player menu (`...`), plus artist profile navigation.
- **Download MP3**: a glass download button under the like button (also in the `...` menu) saves the current track's progressive stream to `Files → On My iPhone → SoundCloud → KyoSC Downloads`.

### Chroma OLED Theme
- True `#000000` dark styling across layers, navigation bars, cells, bottom sheets, and SwiftUI containers.
- Native glass cards and headers on Home, Library, and Detail views, with Studio pill-aware `Home` title alignment.
- Scroll performance optimizations for Low Power Mode (early exit on unchanged `bounds.size`, throttled `PlatformGroupContainer` layout passes, disabled implicit `CALayer` animations).

### Karaoke & Lyrics
- 5 lyrics providers enabled by default: **BiniLyrics**, **Musixmatch**, **Unison**, **NetEase**, and **LRCLIB**.
- TTML parser with backing vocals (`ttm:role="x-bg"` and `lrc:byModel="true"` fallback / parenthesized backing vocals), duet alignment, and RTL support.
- Word-by-word sweep rendering (`KyoSCKaraokeView`), estimated word timing for line-synced lyrics, CJK unspaced script handling, instrumental breaks, and optional provider credit label.

### Ad & Upsell Blocking
- Blocks audio, video, queue-start, companion, banner, and interstitial ads (`Ads`, `AdPlayQueueManager`, `Tude`, `TrackPlayerViewController` ad container).
- Removes Go+ / Listen Ad-Free / creator upsell prompts, sponsored playlists, and onboarding sheets.

### Sideloading Support
- App Group container fallback (`NSFileManager`) and CoreData store fallback (`NSPersistentStoreCoordinator`).
- Automatic `keychainGroup` remapping in `_TtC12SCFoundation8Keychain` based on the app's `embedded.mobileprovision` `application-identifier`.

### Native Settings
Dark `UITableViewStyleInsetGrouped` settings sheet (`KyoSC Settings`) organized into sections:
- **Appearance:** App Icon picker, Native Liquid Glass, Home Glass Cards, Library Glass Card
- **General:** Hide Ads & Upsells
- **Player:** Explicit Badge (`E`)
- **Lyrics:** Simulate Word Timing, Show Source Credit
- **Lyrics Services:** Toggle individual lyrics providers

---

## App Icons (KyoCloud)

9 custom vector-rendered app icons bundled as opaque RGB PNGs (`@2x`, `@3x`, `@2x~ipad`) alongside SoundCloud's original icons. Switch between them in **KyoSC Settings → Appearance → App Icon**.

| | | |
| :---: | :---: | :---: |
| <img src="docs/icons/Classic.png" width="72" alt="Classic" /><br/>**Classic** | <img src="docs/icons/OLED.png" width="72" alt="OLED" /><br/>**OLED** | <img src="docs/icons/Sunset.png" width="72" alt="Sunset" /><br/>**Sunset** |
| <img src="docs/icons/Frost.png" width="72" alt="Frost" /><br/>**Frost** | <img src="docs/icons/Spring.png" width="72" alt="Spring" /><br/>**Spring** | <img src="docs/icons/Summer.png" width="72" alt="Summer" /><br/>**Summer** |
| <img src="docs/icons/Autumn.png" width="72" alt="Autumn" /><br/>**Autumn** | <img src="docs/icons/Halloween.png" width="72" alt="Halloween" /><br/>**Halloween** | <img src="docs/icons/Christmas.png" width="72" alt="Christmas" /><br/>**Christmas** |

Original vector sources are stored in [`Assets/AppIcons/SVG/`](Assets/AppIcons/SVG/).

---

## Project Structure

```text
KyoSC/
├── Assets/
│   └── AppIcons/
│       ├── PNG/                 # Rendered opaque RGB icons (@2x, @3x, @2x~ipad)
│       └── SVG/                 # Original KyoCloud vector icons
├── Sources/
│   ├── Tweak.x                  # %ctor entry point
│   ├── Core/                    # Glass primitives, FlowLayer, artwork loader, playback bridge
│   ├── Hooks/                   # Sideload, AdBlock, and Upsell Logos hooks + SC private headers
│   ├── Theme/                   # Chroma AMOLED theme & native glass overlays
│   ├── UI/
│   │   ├── KyoSCGlassUI.x       # Dock coordinator, native player & comments launcher hooks
│   │   ├── TabBar/              # Liquid Glass tab bar & mini-player dock
│   │   ├── Player/              # Full-screen glass player & custom controls
│   │   └── Settings/            # KyoSCSettings, AppIconManager, AppIconPickerViewController
│   └── Lyrics/
│       ├── KyoSCLyricsTiming.m  # Models, word-timing estimation, CJK & voice alignment
│       ├── KyoSCTTMLParser.m    # TTML parser & backing vocal splitting
│       ├── KyoSCLyricsProviders.m # BiniLyrics, Musixmatch, Unison, NetEase, LRCLIB
│       ├── KyoSCLyricsManager.m # HTTP helpers, normalization, cache & orchestrator
│       └── Karaoke/             # Karaoke line/word/break elements & view
├── scripts/
│   ├── build-theos.sh           # Builds arm64 KyoSC.dylib via Theos
│   └── package-ipa.sh           # Injects dylib, registers KyoCloud icons, outputs unsigned IPA
└── Makefile
```

---

## Building

### Requirements
- Linux with [Theos](https://theos.dev), an iPhoneOS Linux toolchain (`clang`, `ld`, `ldid`, `otool`, `lipo`), and `iPhoneOS16.5.sdk` (defaults to `.theos/` in the project root)
- `python3`, `zip`, `unzip`, `file`
- Decrypted `SoundCloud_9.3.0.ipa` (`cryptid == 0`)

### Build the dylib

```bash
./scripts/build-theos.sh
```

Output: `build/theos/KyoSC.dylib`

### Package into an unsigned IPA

```bash
SOURCE_IPA="/path/to/SoundCloud_9.3.0.ipa" ./scripts/package-ipa.sh
```

Output: `build/theos/KyoSC-9.3.0-inject-only-unsigned.ipa`

The packaging script:
1. Builds `KyoSC.dylib` and removes existing signatures (`ldid -r`).
2. Injects `LC_LOAD_DYLIB` for `@executable_path/Frameworks/KyoSC.dylib` into the SoundCloud Mach-O binary.
3. Rewrites `CFBundleIdentifier` to `app.kyosc.ios` (and `app.kyosc.ios.*` plus any `com.soundcloud.TouchApp` references in `PlugIns/*.appex/Info.plist`), strips old `_CodeSignature` directories from the app and its extensions, and sets `UIDesignRequiresCompatibility = false` in `Info.plist` for native Liquid Glass on iOS 26/27.
4. Copies all `Assets/AppIcons/PNG/KyoCloud-*.png` assets into `Payload/SoundCloud.app/` and merges them into `CFBundleIcons` and `CFBundleIcons~ipad`.
5. Validates the resulting archive (`unzip -tq`, `otool -D`, `otool -L`).

Sign the output IPA with your preferred signing tool (e.g. `zsign`, AltStore, SideStore, or Sideloadly) and install it on your device.

---

## License

Copyright (C) 2026 **nurssssky** / **KyoSC** contributors.

KyoSC is licensed under the **GNU Affero General Public License v3.0 (AGPL-3.0)** — see the full text in [`LICENSE`](LICENSE).

Third-party components or code taken from upstream projects remain subject to their respective upstream licenses.
