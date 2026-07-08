#!/usr/bin/env bash
# Download a video transcript and clean it into plain text for summarization.
#
# Usage: get_transcript.sh VIDEO_URL [OUTPUT.txt]
#
# Flow:
#   1. verify + freshen yt-dlp (stale yt-dlp is the #1 cause of failures)
#   2. fetch video info json
#   3. pick the best subtitle track (manual > auto-orig > auto)
#   4. download subtitles only, clean into OUTPUT.txt
#   5. no subtitles at all -> whisper_fallback.sh (audio + whisper.cpp)
#
# Success ends with the line:  TRANSCRIPT SAVED: <path>
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

URL="${1:?usage: get_transcript.sh VIDEO_URL [OUTPUT.txt]}"
OUT="${2:-transcript.txt}"

die() { echo "ERROR: $*" >&2; exit 1; }

command -v yt-dlp >/dev/null 2>&1 \
    || die "yt-dlp not found. Install: brew install yt-dlp  (or: pip install -U yt-dlp)"
command -v python3 >/dev/null 2>&1 || die "python3 not found"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# --- 1. freshness check -----------------------------------------------------
# yt-dlp versions are dates (YYYY.MM.DD). YouTube breaks old versions often;
# if ours is >60 days old, try every known update channel and ignore failures.
AGE_DAYS="$(python3 - "$(yt-dlp --version)" <<'PY'
import sys, datetime
try:
    v = datetime.date(*map(int, sys.argv[1].split(".")[:3]))
    print((datetime.date.today() - v).days)
except Exception:
    print(9999)
PY
)"
if [ "$AGE_DAYS" -gt 60 ]; then
    echo "yt-dlp is $AGE_DAYS days old - updating (YouTube breaks stale versions)..."
    yt-dlp -U >/dev/null 2>&1 \
        || brew upgrade yt-dlp >/dev/null 2>&1 \
        || pip3 install -U yt-dlp >/dev/null 2>&1 \
        || echo "WARNING: could not auto-update yt-dlp; continuing with $(yt-dlp --version)" >&2
fi

# --- 2. video info -----------------------------------------------------------
echo "Fetching video info..."
INFO="$WORK/info.json"
yt-dlp --dump-single-json --no-download --no-playlist --no-warnings "$URL" > "$INFO" \
    || die "could not fetch video info. If the message mentions 'Unable to extract' or 'not a bot', update yt-dlp and retry."

TITLE="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("title","?"))' "$INFO")"
echo "Video: $TITLE"

# --- 3. pick subtitle track --------------------------------------------------
read -r MODE LANG < <(python3 "$SCRIPT_DIR/pick_lang.py" "$INFO")
echo "Subtitle track: mode=$MODE lang=$LANG"

# --- 4. download + clean subtitles -------------------------------------------
if [ "$MODE" != "none" ]; then
    SUBFLAG="--write-subs"
    SOURCE="manual subtitles ($LANG)"
    if [ "$MODE" = "auto" ]; then
        SUBFLAG="--write-auto-subs"
        SOURCE="automatic captions ($LANG)"
    fi
    # --sleep-requests: YouTube rate-limits subtitle endpoints (HTTP 429)
    yt-dlp --skip-download --no-playlist "$SUBFLAG" \
        --sub-langs "$LANG" --sub-format "vtt/srt/best" \
        --sleep-requests 1 \
        -o "$WORK/sub.%(ext)s" "$URL" \
        || echo "WARNING: subtitle download failed, will fall back to whisper" >&2

    SUBFILE="$(find "$WORK" -name 'sub.*.vtt' -o -name 'sub.*.srt' | head -n1)"
    if [ -n "$SUBFILE" ] && [ -s "$SUBFILE" ]; then
        python3 "$SCRIPT_DIR/clean_transcript.py" "$SUBFILE" \
            --info-json "$INFO" --source "$SOURCE" -o "$OUT"
        echo "TRANSCRIPT SAVED: $OUT"
        exit 0
    fi
    echo "Subtitle file missing or empty - falling back to whisper." >&2
fi

# --- 5. whisper fallback -------------------------------------------------------
echo "NO_SUBTITLES: transcribing audio with whisper.cpp (this takes a while)..."
exec bash "$SCRIPT_DIR/whisper_fallback.sh" "$URL" "$OUT" "$INFO"
