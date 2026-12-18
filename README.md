# Jolly

**Open-source, offline-first, hands-free voice music player** built with Flutter, embedded `whisper.cpp`, `openWakeWord`, and a custom 3D frosted-crystal GLSL orb.

Control 300+ local songs while washing dishes, cooking, or driving—without touching your screen with wet hands.

---

## Key Features

- **Hands-Free Voice Control (`"Hey Jolly"`):**
  - Two-stage offline pipeline: lightweight **`openWakeWord` (`.tflite`)** listens in an Android Foreground Service, then wakes embedded **`whisper.cpp` (`ggml-base.en-q5_1.bin`)** to transcribe your command locally.
  - **Acoustic Echo Cancellation (AEC) & Noise Suppression (NS):** Uses Android `VOICE_COMMUNICATION` audio effects + automatic music ducking so Jolly hears you over loud music and running kitchen water.
  - **Battery-Smart Lifecycle:** Keeps playing music & listening with the screen off or in other apps, and automatically shuts down the mic (`onTaskRemoved`) the moment you swipe Jolly away from Recents.
- **Pure-White 3D Crystal Jelly Orb (`shaders/jolly_orb.frag`):**
  - Custom Flutter GLSL Fragment Shader + spring-physics tap poke + expressive blinking/smiling face. Runs natively on Android, iOS, and Web at 60/120fps with zero WebViews.
- **Offline Rule-Based Chat & Voice Engine:**
  - Supports compound commands (`"Turn on shuffle and skip this song"`), fuzzy local song matching (`"Flower in a Hurricane"`), volume control, pause/resume, and friendly error recovery (`"I didn't quite get that. Please say it again."`).
- **Music-Only Firewall + YouTube Audio Import:**
  - If a requested song isn't in your local storage, Jolly searches YouTube, blocks gameplay/podcasts/vlogs via `MusicFirewall`, and asks before downloading audio-only to your local folder.
  - Also supports pasting a YouTube link or using **Share -> Jolly** from the YouTube app on Android.
- **System Media Integration:**
  - Android `MediaStyle` lock-screen/notification controls & iOS `MPNowPlayingInfoCenter` / Dynamic Island via `just_audio` + `audio_service`.

---

## Embedded AI Models (`assets/models/`)

All offline models are bundled directly in `assets/models/` and packaged into the release APK/IPA:

| File | Role | Size |
| :--- | :--- | :--- |
| `ggml-base.en-q5_1.bin` | Offline `whisper.cpp` speech-to-text | ~57 MB |
| `melspectrogram.tflite` | `openWakeWord` audio feature extractor | ~1.0 MB |
| `embedding_model.tflite` | `openWakeWord` speech embeddings | ~1.3 MB |
| `hey_jarvis_v0.1.tflite` | Baseline wake-word classifier (see [`scripts/train_hey_jolly.md`](scripts/train_hey_jolly.md) to swap in a custom `hey_jolly.tflite`) | ~1.2 MB |

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.24` / Dart `>= 3.4`)
- Android Studio / Android SDK (API 35) for Android builds, or Xcode for iOS

### Run Locally
```bash
git clone https://github.com/VaibhavSoni24/Jolly.git
cd Jolly
flutter pub get
flutter run
```

### Build Release APK (with embedded models)
```bash
flutter build apk --release
```
The compiled APK is output to `build/app/outputs/flutter-apk/app-release.apk` (and is also built automatically by GitHub Actions on every push to `main`).

---

## Project Structure

```text
Jolly/
├── assets/models/          # Embedded Whisper GGML + openWakeWord TFLite models
├── shaders/jolly_orb.frag  # Pure-white 3D frosted-crystal jelly orb GLSL shader
├── lib/
│   ├── core/               # Obsidian + Lime theme, Song & JollyIntent models
│   ├── player/             # just_audio + audio_service handler & dynamic palette controller
│   ├── library/            # SQLite cache, ID3 scanner, Levenshtein fuzzy song matcher
│   ├── downloader/         # Music-Only Firewall & youtube_explode_dart audio importer
│   ├── voice/              # Rule-based IntentParser, WhisperService, TTS, WakeWordBridge
│   └── ui/                 # JollyOrb, MiniPlayer, JollyChatSheet, Home/Library/Import/NowPlaying
├── android/                # Kotlin WakeWordService (openWakeWord + AEC/NS) & MediaStyle config
├── ios/                    # Background audio & Dynamic Island Info.plist configuration
├── web/                    # Web PWA entry point
└── test/                   # Unit tests for IntentParser, FuzzySongMatcher, MusicFirewall
```

---

## Contributing & License

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).  
Licensed under the [MIT License](LICENSE).
