#!/usr/bin/env python3
"""Clean a subtitle file (VTT/SRT) or plain whisper output into text for summarization.

- Strips timestamps, cue settings, inline tags (<c>, <00:00:01.000>, <i>...)
- Removes the duplicated rolling lines of YouTube automatic captions
- Drops [Music]/[Applause]-style noise markers
- Reflows the result into paragraphs
- Prepends a metadata header (title/channel/date/duration/URL/source) when
  an info.json from `yt-dlp --dump-single-json` is provided

Usage:
  clean_transcript.py SUBFILE -o OUT.txt [--info-json info.json] [--source "manual subtitles (en)"] [--plain]

--plain treats the input as already-plain text (whisper .txt output): skip
subtitle parsing, only normalize noise markers and reflow paragraphs.
"""
import argparse
import html
import re
import sys
from pathlib import Path

TAG_RE = re.compile(r"<[^>]*>")  # <c>, </c>, <00:00:01.000>, <i>, <b>...
CUE_TIME_RE = re.compile(r"^\s*\d{1,2}:\d{2}(?::\d{2})?[.,]\d{3}\s+-->")
SRT_INDEX_RE = re.compile(r"^\s*\d+\s*$")
VTT_HEADER_RE = re.compile(r"^(WEBVTT|Kind:|Language:|NOTE|STYLE|REGION)", re.I)
# [Music], [Applause], (laughs), ♪ ... - sound descriptions, useless for summarization
NOISE_RE = re.compile(r"(\[[^\]]{1,40}\]|\([^)]{1,40}\)|♪+[^♪\n]*♪+|♪)")
WS_RE = re.compile(r"\s+")

PARA_TARGET_CHARS = 700   # aim for paragraphs around this size
PARA_MAX_WORDS = 130      # hard wrap for punctuation-less auto captions


def extract_lines(raw: str) -> list[str]:
    """Yield normalized text lines from a VTT or SRT file, dropping metadata."""
    lines = []
    for line in raw.splitlines():
        if CUE_TIME_RE.match(line) or SRT_INDEX_RE.match(line) or VTT_HEADER_RE.match(line):
            continue
        if "-->" in line:  # cue line with settings that slipped past the regex
            continue
        line = TAG_RE.sub("", line)
        line = html.unescape(line)
        line = NOISE_RE.sub(" ", line)
        line = WS_RE.sub(" ", line).strip()
        if line:
            lines.append(line)
    return lines


def dedupe_rolling(lines: list[str]) -> list[str]:
    """Drop the repeated lines of rolling captions.

    YouTube auto-caption VTT shows a two-line rolling window, so almost every
    line appears again in the next cue. Comparing against the last few emitted
    lines (not just the previous one) also catches cues that were re-emitted
    verbatim with different timing.
    """
    out: list[str] = []
    for line in lines:
        key = line.casefold()
        if any(key == prev.casefold() for prev in out[-3:]):
            continue
        out.append(line)
    return out


def reflow(lines: list[str]) -> str:
    """Join lines into paragraphs. Prefer sentence boundaries; auto captions
    often have no punctuation at all, so fall back to a word-count wrap."""
    text = WS_RE.sub(" ", " ".join(lines)).strip()
    if not text:
        return ""
    # Split into sentences (keeps the delimiter attached).
    sentences = re.split(r"(?<=[.!?])\s+", text)
    paragraphs: list[str] = []
    current: list[str] = []
    size = 0
    for sentence in sentences:
        words = sentence.split()
        # Punctuation-less blob: chunk it by word count.
        if len(words) > PARA_MAX_WORDS * 2:
            if current:
                paragraphs.append(" ".join(current))
                current, size = [], 0
            for i in range(0, len(words), PARA_MAX_WORDS):
                paragraphs.append(" ".join(words[i:i + PARA_MAX_WORDS]))
            continue
        current.append(sentence)
        size += len(sentence)
        if size >= PARA_TARGET_CHARS:
            paragraphs.append(" ".join(current))
            current, size = [], 0
    if current:
        paragraphs.append(" ".join(current))
    return "\n\n".join(paragraphs)


def format_duration(seconds) -> str:
    try:
        seconds = int(seconds)
    except (TypeError, ValueError):
        return "unknown"
    h, rem = divmod(seconds, 3600)
    m, s = divmod(rem, 60)
    return f"{h}:{m:02d}:{s:02d}" if h else f"{m}:{s:02d}"


def build_header(info_json: Path | None, source: str) -> str:
    title = channel = date = duration = url = "unknown"
    if info_json and info_json.is_file():
        import json
        info = json.loads(info_json.read_text(encoding="utf-8"))
        title = info.get("title") or "unknown"
        channel = info.get("channel") or info.get("uploader") or "unknown"
        raw_date = info.get("upload_date") or ""
        if len(raw_date) == 8:
            date = f"{raw_date[:4]}-{raw_date[4:6]}-{raw_date[6:]}"
        duration = format_duration(info.get("duration"))
        url = info.get("webpage_url") or "unknown"
    return (
        f"Title: {title}\n"
        f"Channel: {channel}\n"
        f"Upload date: {date}\n"
        f"Duration: {duration}\n"
        f"URL: {url}\n"
        f"Transcript source: {source}\n"
        "---\n\n"
    )


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("subfile", type=Path, help="input .vtt/.srt (or .txt with --plain)")
    ap.add_argument("-o", "--output", type=Path, required=True)
    ap.add_argument("--info-json", type=Path, default=None,
                    help="info.json from yt-dlp --dump-single-json, for the header")
    ap.add_argument("--source", default="unknown",
                    help='e.g. "manual subtitles (en)", "whisper large-v3-turbo"')
    ap.add_argument("--plain", action="store_true",
                    help="input is plain text (whisper output), not a subtitle file")
    args = ap.parse_args()

    raw = args.subfile.read_text(encoding="utf-8", errors="replace")
    if args.plain:
        lines = [WS_RE.sub(" ", NOISE_RE.sub(" ", l)).strip() for l in raw.splitlines()]
        lines = [l for l in lines if l]
    else:
        lines = dedupe_rolling(extract_lines(raw))

    body = reflow(lines)
    if not body:
        print(f"ERROR: no text extracted from {args.subfile}", file=sys.stderr)
        return 1

    args.output.write_text(build_header(args.info_json, args.source) + body + "\n",
                           encoding="utf-8")
    words = len(body.split())
    print(f"Cleaned transcript: {words} words -> {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
