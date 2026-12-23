# Training a Universal `hey_jolly.onnx` Wake Word Model (Google Colab)

Jolly uses the **openWakeWord** pipeline (`melspectrogram.onnx` -> `embedding_model.onnx` -> `hey_jolly.onnx`).
Until `hey_jolly.onnx` is placed in `assets/models/hey_jolly.onnx`, Jolly uses your calibrated on-device speech embedding (`hey_jolly_embed.bin`).

To train a universal, accent-independent `hey_jolly.onnx` in ~20 minutes on a free Colab T4 GPU:

1. Open the official openWakeWord automatic training notebook:
   `https://colab.research.google.com/github/dscripka/openWakeWord/blob/main/notebooks/automatic_model_training.ipynb`
2. Set **Runtime -> Change runtime type -> T4 GPU**.
3. Set `target_word = "hey jolly"` and run all cells.
4. Download the generated `hey_jolly.onnx` and place it at:
   `assets/models/hey_jolly.onnx`
5. Rebuild the APK (`flutter build apk --release --target-platform android-arm64`). `OpenWakeWordEngine.kt` will automatically load `hey_jolly.onnx`!
