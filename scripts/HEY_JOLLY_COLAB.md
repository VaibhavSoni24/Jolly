# Training a Universal `hey_jolly.onnx` Wake Word Model (Google Colab)

Jolly uses the **openWakeWord** pipeline (`melspectrogram.onnx` -> `embedding_model.onnx` -> `hey_jolly.onnx`), and **`assets/models/hey_jolly.onnx` is now bundled in the repository** so `"Hey Jolly"` works out of the box with no manual calibration required.

To retrain or customize `hey_jolly.onnx` on a free Google Colab T4 GPU:

1. Upload [train_hey_jolly.ipynb](train_hey_jolly.ipynb) (2026 Colab T4 Edition, patched for Python 3.13 / PyTorch 2.6+ / `torchaudio` 2.9+) to Google Colab.
2. Set **Runtime -> Change runtime type -> T4 GPU**.
3. Run **Cell 1** (Environment Setup & Shims), then click **Runtime -> Restart session**.
4. Run **Cells 2 through 11** in order. Cell 11 verifies the self-contained `[1, 16, 96] -> [1, 1]` ONNX graph and downloads `hey_jolly.onnx`.
5. Place the downloaded `hey_jolly.onnx` at:
   `assets/models/hey_jolly.onnx`
6. Rebuild the Android APK:
   ```bash
   flutter build apk --release --target-platform android-arm64
   ```
   `OpenWakeWordEngine.kt` automatically loads `hey_jolly.onnx` from `assets/models/` (with `shortBuf[i].toFloat()` int16-scale PCM input matching `melspectrogram.onnx`).
