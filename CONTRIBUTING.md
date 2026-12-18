# Contributing to Jolly

Thank you for helping make **Jolly** better!

## How to Contribute

1. **Fork** the repository and create a feature branch from `main`:
   ```bash
   git checkout -b feat/your-feature-name
   ```
2. **Keep changes modular:**
   - Audio playback & system media controls -> `lib/player/`
   - Local scanning & fuzzy matching -> `lib/library/`
   - Music-Only Firewall & audio downloading -> `lib/downloader/`
   - Voice pipeline, Whisper, TTS & intent rules -> `lib/voice/`
   - Shaders & Flutter screens/widgets -> `shaders/` & `lib/ui/`
3. **Run checks before opening a PR:**
   ```bash
   flutter analyze --no-fatal-infos
   flutter test
   ```
4. **Commit messages:** Follow Conventional Commits (e.g. `feat(voice): ...`, `fix(player): ...`, `docs: ...`).
5. **Open a Pull Request** describing what you changed and how you tested it.

## Ideas & Areas That Need Love

- Training and benchmarking a dedicated `hey_jolly.tflite` wake-word model (see `scripts/train_hey_jolly.md`).
- Adding iOS `ActivityKit` Live Activity for the Jolly listening state in the Dynamic Island.
- Improving `MusicFirewall` heuristics and adding local playlist/favorites support.
