#!/usr/bin/env python3
"""Pick the best subtitle track from a yt-dlp info.json.

Prints exactly one line: "<mode> <lang>" where mode is manual|auto|none.

Selection order:
  1. manual subtitles in the video's original language
  2. any manual subtitles (never the fake `live_chat` track)
  3. automatic captions in the original language, preferring the `-orig`
     variant (on YouTube, `xx-orig` is the real speech-recognition track;
     all other automatic_captions languages are machine translations of it)
  4. none - caller must fall back to whisper transcription

Usage: pick_lang.py info.json
"""
import json
import sys
from pathlib import Path

IGNORED_TRACKS = {"live_chat", "rechat"}  # chat replay, not subtitles


def main() -> int:
    info = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    orig = (info.get("language") or "").lower()
    manual = {k: v for k, v in (info.get("subtitles") or {}).items()
              if k.lower() not in IGNORED_TRACKS}
    auto = info.get("automatic_captions") or {}

    # 1. manual in original language (exact or regional variant like en-US)
    if orig:
        for lang in manual:
            if lang.lower() == orig or lang.lower().startswith(orig + "-"):
                print(f"manual {lang}")
                return 0
    # 2. any manual track
    if manual:
        print(f"manual {next(iter(manual))}")
        return 0
    # 3. automatic captions: -orig track first, then plain original language
    if orig and f"{orig}-orig" in auto:
        print(f"auto {orig}-orig")
        return 0
    orig_tracks = [k for k in auto if k.lower().endswith("-orig")]
    if orig_tracks:
        print(f"auto {orig_tracks[0]}")
        return 0
    if orig and orig in auto:
        print(f"auto {orig}")
        return 0
    if auto:  # last resort: no language metadata at all, take the first track
        print(f"auto {next(iter(auto))}")
        return 0
    print("none -")
    return 0


if __name__ == "__main__":
    sys.exit(main())
