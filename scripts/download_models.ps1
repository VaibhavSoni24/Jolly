# Automated offline model download script for Jolly
# Downloads openWakeWord ONNX models + quantized whisper.cpp base.en model into assets/models/
$ErrorActionPreference = "Stop"

$ModelsDir = Join-Path $PSScriptRoot "..\assets\models"
New-Item -ItemType Directory -Force -Path $ModelsDir | Out-Null

$Downloads = @(
    @{
        Name = "melspectrogram.onnx"
        Url  = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/melspectrogram.onnx"
    },
    @{
        Name = "embedding_model.onnx"
        Url  = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/embedding_model.onnx"
    },
    @{
        Name = "hey_jarvis_v0.1.onnx"
        Url  = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/hey_jarvis_v0.1.onnx"
    },
    @{
        Name = "ggml-base.en-q5_1.bin"
        Url  = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en-q5_1.bin"
    }
)

foreach ($item in $Downloads) {
    $dest = Join-Path $ModelsDir $item.Name
    if (Test-Path $dest) {
        Write-Host "[OK] $($item.Name) already exists."
        continue
    }
    Write-Host "Downloading $($item.Name)..."
    Invoke-WebRequest -Uri $item.Url -OutFile $dest
    Write-Host "[DONE] $($item.Name)"
}

Write-Host "All offline models are ready in assets/models/."
