#!/usr/bin/env bash
# Transcribe a video's audio locally with whisper.cpp (ggml large-v3-turbo).
# Used when a video has no subtitles, or invoked directly to bypass bad
# auto-captions.
#
# Usage: whisper_fallback.sh VIDEO_URL [OUTPUT.txt] [INFO_JSON]
#
# Flow: download audio only -> ffmpeg to 16 kHz mono WAV (the sample rate
# whisper.cpp requires) -> whisper-cli with language auto-detection -> clean.
# The model (~1.6 GB) is downloaded once into ~/.cache/whisper-cpp/.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

URL="${1:?usage: whisper_fallback.sh VIDEO_URL [OUTPUT.txt] [INFO_JSON]}"
OUT="${2:-transcript.txt}"
INFO="${3:-}"

MODEL_DIR="${WHISPER_MODEL_DIR:-$HOME/.cache/whisper-cpp}"
MODEL="$MODEL_DIR/ggml-large-v3-turbo.bin"
MODEL_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin"

die() { echo "ERROR: $*" >&2; exit 1; }

# whisper.cpp installs under different names depending on version/packager
WHISPER=""
for bin in whisper-cli whisper-cpp whisper; do
    if command -v "$bin" >/dev/null 2>&1; then WHISPER="$bin"; break; fi
done
[ -n "$WHISPER" ] || die "whisper.cpp not found. Install: brew install whisper-cpp"
command -v ffmpeg  >/dev/null 2>&1 || die "ffmpeg not found. Install: brew install ffmpeg"
command -v yt-dlp  >/dev/null 2>&1 || die "yt-dlp not found. Install: brew install yt-dlp"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# --- model -------------------------------------------------------------------
if [ ! -s "$MODEL" ]; then
    echo "Downloading whisper model ggml-large-v3-turbo (~1.6 GB, one time)..."
    mkdir -p "$MODEL_DIR"
    # download to a temp name so an interrupted download never looks complete
    curl -L --fail --progress-bar -o "$MODEL.part" "$MODEL_URL" \
        || die "model download failed. Delete $MODEL.part and retry."
    mv "$MODEL.part" "$MODEL"
fi

# --- info json (for the metadata header) if not passed in ---------------------
if [ -z "$INFO" ] || [ ! -s "$INFO" ]; then
    INFO="$WORK/info.json"
    yt-dlp --dump-single-json --no-download --no-playlist --no-warnings "$URL" > "$INFO" \
        || INFO=""
fi

# --- audio -------------------------------------------------------------------
echo "Downloading audio..."
yt-dlp -f "bestaudio/best" --no-playlist -o "$WORK/audio.%(ext)s" "$URL" \
    || die "audio download failed"
AUDIO="$(find "$WORK" -name 'audio.*' | head -n1)"
[ -n "$AUDIO" ] || die "audio file not found after download"

echo "Converting to 16 kHz mono WAV..."
ffmpeg -hide_banner -loglevel error -y -i "$AUDIO" \
    -ar 16000 -ac 1 -c:a pcm_s16le "$WORK/audio16k.wav" \
    || die "ffmpeg conversion failed"

# --- transcribe ----------------------------------------------------------------
echo "Transcribing with $WHISPER (large-v3-turbo, language auto-detect)..."
"$WHISPER" -m "$MODEL" -f "$WORK/audio16k.wav" -l auto \
    -otxt -of "$WORK/whisper_out" >/dev/null \
    || die "whisper transcription failed"
[ -s "$WORK/whisper_out.txt" ] || die "whisper produced no output"

# --- clean ---------------------------------------------------------------------
CLEAN_ARGS=(--plain --source "whisper.cpp (large-v3-turbo)" -o "$OUT")
[ -n "$INFO" ] && CLEAN_ARGS+=(--info-json "$INFO")
python3 "$SCRIPT_DIR/clean_transcript.py" "$WORK/whisper_out.txt" "${CLEAN_ARGS[@]}"

echo "TRANSCRIPT SAVED: $OUT"
