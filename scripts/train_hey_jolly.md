# Training a Custom "Hey Jolly" Wake-Word Model

Jolly ships with `openWakeWord` feature extractors (`melspectrogram.tflite`, `embedding_model.tflite`) and a baseline wake-word classifier (`hey_jarvis_v0.1.tflite`) embedded in `assets/models/`.

Because `openWakeWord` does not publish a pre-trained `"Hey Jolly"` `.tflite` binary in its default release assets, you can train your own custom `hey_jolly.tflite` in ~15 minutes using the official Google Colab / synthetic speech pipeline:

1. Open the official **openWakeWord Automatic Model Training** notebook:
   <https://github.com/dscripka/openWakeWord/blob/main/notebooks/automatic_model_training.ipynb>
2. Set the target wake phrase to:
   ```python
   target_word = "hey_jolly"
   ```
3. Run the Piper TTS synthetic sample generation + augmentation + classifier training cells.
4. Export `hey_jolly.tflite` and copy it into:
   ```text
   assets/models/hey_jolly.tflite
   ```
5. Update `WakeWordService.kt` (`MODEL_WAKE_WORD = "hey_jolly.tflite"`) and `pubspec.yaml` to point to the new asset.
