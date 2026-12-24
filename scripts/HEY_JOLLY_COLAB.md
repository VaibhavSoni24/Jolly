# Training a Universal `hey_jolly.onnx` Wake Word Model (Google Colab)

Jolly uses the **openWakeWord** pipeline (`melspectrogram.onnx` -> `embedding_model.onnx` -> `hey_jolly.onnx`), and **`assets/models/hey_jolly.onnx`** is bundled in the repository.

### Improving Accuracy for Your Voice & Multiple Accents
The initial `hey_jolly.onnx` was trained purely on US-English Piper TTS (`"hey jolly"` `/dʒɑːli/`). To make it respond effortlessly to **your natural voice and your friends' accents**:

1. **Collect Real Recordings (Best Impact):**
   - Record yourself saying `"Hey Jolly"` **50–100 times** (normal, fast, slow, quiet, loud, near/far from phone).
   - Optionally ask 3–5 friends to send 10–20 voice notes each saying `"Hey Jolly"` (`.m4a`, `.wav`, or `.mp3` are all fine).
2. **Convert & Mix into Training Clips in Colab:**
   - Upload [train_hey_jolly.ipynb](train_hey_jolly.ipynb) to Google Colab (**Runtime -> Change runtime type -> T4 GPU**).
   - Run **Cell 1**, then **Runtime -> Restart session**.
   - Before running **Cell 10** (`--augment_clips` & `--train_model`), upload your `.m4a`/`.wav` clips into `/content/my_custom_model/hey_jolly/positive_train/` (converted to 16 kHz mono `.wav` via `ffmpeg -i in.m4a -ar 16000 -ac 1 out.wav`), and optionally add `"hey jaw lee"` alongside `"hey jolly"` in `target_phrase` for broader vowel coverage.
   - Run **Cells 10–12** to generate the updated `hey_jolly.onnx`.
3. **Drop Into Jolly & Rebuild:**
   - Replace `assets/models/hey_jolly.onnx` with your new model.
   - Rebuild the APK:
     ```bash
     flutter build apk --release --target-platform android-arm64
     ```
