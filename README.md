<p align="center">
  <img src="logo.jpg" alt="Jolly Logo" width="140" style="border-radius: 28px;" />
</p>

<h1 align="center">Jolly</h1>

<p align="center">
  <strong>Offline-first local music player &amp; voice-controlled companion for Android.</strong><br/>
  Zero accounts • Zero cloud • Powered by Flutter, Rust (<code>jolly_core</code>), openWakeWord &amp; whisper.cpp
</p>

---

## Overview

**Jolly** is a Spotify-inspired, offline-first local music player with a living 3D shader companion (**Jolly**) and hands-free voice control (`"Hey Jolly"`). It indexes your device's audio library via Android `MediaStore`, runs a deterministic Rust intent engine shared by voice and text chat, and optionally downloads music-only YouTube audio when a requested song isn't in your local library.

---

## Features

- **Pure Offline Music Library:** Indexes `.m4a`, `.mp3`, `.mp4` audio, `.flac`, `.wav`, and `.ogg` via Android `MediaStore`, with instant fuzzy search, sorting (`A–Z`, `Date Added`, `Size`), and an **Ignored** list (`"Not a song"`) that never deletes files from disk.
- **3D Jolly Character (`FragmentProgram` GLSL):** Pure native shader orb with frosted-crystal / spongy jelly shading, Fresnel rim glow, specular highlights, spring-physics poke reactions, and 6 animated states (`idle`, `hi`, `listening`, `thinking`, `speaking`, `error`).
- **Hands-Free `"Hey Jolly"` Wake Word & Offline Voice STT:**
  - `openWakeWord` (ONNX Runtime) running continuously only while the Jolly session is active.
  - `whisper.cpp` (`whisper-rs` quantized English model) kept asleep until `"Hey Jolly"` fires.
  - Hardware `AcousticEchoCanceler`, `NoiseSuppressor`, and `AutomaticGainControl` (`VOICE_COMMUNICATION` mode) + automatic music ducking.
- **Foreground Playback & MediaStyle Controls:** Background playback and wake-word listening with `PARTIAL_WAKE_LOCK`, lock-screen media controls (`just_audio` + `audio_service`), and clean shutdown on `onTaskRemoved()`.
- **Playlists & Now Playing:** Custom playlists with gallery cover art, multi-playlist membership, and a Spotify-style Now Playing screen with `palette_generator` ambient glow.
- **Ephemeral Jolly Chat:** Tap Jolly from any screen for voice or text commands—zero chat history is ever saved.
- **Music-Only YouTube Downloader:** Share any YouTube link to Jolly (`ACTION_SEND`) or paste/search in chat. A metadata firewall rejects non-music videos, asks confirmation with exact title & duration, downloads `.m4a` (with `.mp3` fallback), embeds cover art & tags, saves to `Jolly/Music`, and scans immediately.

---

## Screenshots

| Home | Playlists | Playlist Detail | Now Playing | Jolly Chat | Ignored |
| :---: | :---: | :---: | :---: | :---: | :---: |
| *Placeholder* | *Placeholder* | *Placeholder* | *Placeholder* | *Placeholder* | *Placeholder* |

---

## Architecture

```
lib/                         # Flutter UI, state, audio handler, shader orb
shaders/jolly_orb.frag       # Native GLSL FragmentProgram for 3D Jolly
rust/                        # jolly_core Rust crate (flutter_rust_bridge v2)
  ├── src/db.rs              # SQLite (rusqlite): tracks, playlists, ignored
  ├── src/search.rs          # Fast fuzzy search & sorting
  ├── src/intent.rs          # Deterministic rule-based intent engine
  └── src/whisper.rs         # On-demand whisper-rs transcription
android/app/src/main/kotlin/ # Foreground service, AEC AudioRecord, openWakeWord, MediaStore, Share intent
assets/models/               # Bundled openWakeWord ONNX + Whisper quantized model
scripts/download_models.ps1  # Automated offline model downloader
```

---

## Build & Install (Android)

### Prerequisites
- Flutter SDK (`3.24+` / Dart `3.5+`)
- Rust toolchain (`rustc`, `cargo`) with Android targets:
  ```bash
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  ```
- Android SDK & NDK (API 24+ minSdk, API 34+ targetSdk)
- `flutter_rust_bridge_codegen` (`v2.x`)

### Steps
1. Fetch offline voice/wake-word models into `assets/models/`:
   ```powershell
   ./scripts/download_models.ps1
   ```
2. Install Dart dependencies & generate FRB bindings (if modifying Rust APIs):
   ```bash
   flutter pub get
   ```
3. Run static analysis & tests:
   ```bash
   flutter analyze
   flutter test
   cargo test --manifest-path rust/Cargo.toml
   ```
4. Build the Android APK:
   ```bash
   flutter build apk --release
   ```

---

## Contributing & License

Contributions for bug fixes and platform support (iOS, Windows, Linux, macOS) are welcome via pull requests.

Licensed under the **Jolly Source-Available Non-Commercial License v1.0** — see [LICENSE](LICENSE).  
Copyright © 2026 **Vaibhav Soni** (`vaibhavsoni280506@gmail.com`).
