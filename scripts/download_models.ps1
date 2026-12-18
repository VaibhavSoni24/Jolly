# Re-downloads or verifies the embedded offline AI models for Jolly.
# Models are committed in assets/models/ so the app works offline out of the box,
# but this script can be used to refresh or verify them.

$ErrorActionPreference = "Stop"
$ModelsDir = Join-Path $PSScriptRoot "..\assets\models"
New-Item -ItemType Directory -Force -Path $ModelsDir | Out-Null

$Downloads = @(
    @{
        Name = "ggml-base.en-q5_1.bin"
        Url  = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en-q5_1.bin"
    },
    @{
        Name = "melspectrogram.tflite"
        Url  = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/melspectrogram.tflite"
    },
    @{
        Name = "embedding_model.tflite"
        Url  = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/embedding_model.tflite"
    },
    @{
        Name = "hey_jarvis_v0.1.tflite"
        Url  = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/hey_jarvis_v0.1.tflite"
    }
)

foreach ($item in $Downloads) {
    $dest = Join-Path $ModelsDir $item.Name
    Write-Host "Downloading $($item.Name)..." -ForegroundColor Cyan
    curl.exe -L -o $dest $item.Url
}

Write-Host "`nAll embedded models are ready in $ModelsDir" -ForegroundColor Green
Get-ChildItem $ModelsDir | Format-Table Name, Length
