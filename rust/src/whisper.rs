use once_cell::sync::OnceCell;
use std::sync::Mutex;

#[cfg(feature = "whisper")]
use whisper_rs::{FullParams, SamplingStrategy, WhisperContext, WhisperContextParameters};

static WHISPER_MODEL_PATH: OnceCell<Mutex<String>> = OnceCell::new();

pub fn configure_whisper_model(model_path: &str) -> Result<(), String> {
    if let Some(m) = WHISPER_MODEL_PATH.get() {
        let mut g = m.lock().map_err(|e| e.to_string())?;
        *g = model_path.to_string();
    } else {
        let _ = WHISPER_MODEL_PATH.set(Mutex::new(model_path.to_string()));
    }
    Ok(())
}

/// Transcribes 16kHz mono f32 PCM samples on demand.
/// Keeps the Whisper model completely asleep on disk until called, then frees it after transcription.
pub fn transcribe_pcm_f32(samples: &[f32]) -> Result<String, String> {
    if samples.is_empty() {
        return Ok(String::new());
    }

    #[cfg(feature = "whisper")]
    {
        let model_path = WHISPER_MODEL_PATH
            .get()
            .ok_or_else(|| "Whisper model path not configured".to_string())?
            .lock()
            .map_err(|e| e.to_string())?
            .clone();

        if !std::path::Path::new(&model_path).exists() {
            return Err(format!("Whisper model file not found at {model_path}"));
        }

        let ctx = WhisperContext::new_with_params(&model_path, WhisperContextParameters::default())
            .map_err(|e| format!("Failed to load Whisper model: {e}"))?;
        let mut state = ctx
            .create_state()
            .map_err(|e| format!("Failed to create Whisper state: {e}"))?;

        let mut params = FullParams::new(SamplingStrategy::Greedy { best_of: 1 });
        params.set_n_threads(4);
        params.set_language(Some("en"));
        params.set_translate(false);
        params.set_no_context(true);
        params.set_print_special(false);
        params.set_print_progress(false);
        params.set_print_realtime(false);
        params.set_print_timestamps(false);

        state
            .full(params, samples)
            .map_err(|e| format!("Whisper inference failed: {e}"))?;

        let num_segments = state.full_n_segments().map_err(|e| e.to_string())?;
        let mut out = String::new();
        for i in 0..num_segments {
            if let Ok(seg) = state.full_get_segment_text(i) {
                out.push_str(&seg);
                out.push(' ');
            }
        }
        Ok(out.trim().to_string())
    }

    #[cfg(not(feature = "whisper"))]
    {
        let _ = samples;
        Err("Whisper native feature is not enabled in this build".to_string())
    }
}
