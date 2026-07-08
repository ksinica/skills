---
name: video-transcript
description: Download a video transcript with yt-dlp and clean it into a plain-text file ready for summarization. Handles the tricky parts automatically - updating stale yt-dlp, picking manual subtitles over automatic captions, selecting the video's original language, de-duplicating rolling YouTube captions, and falling back to local whisper.cpp (ggml large-v3-turbo) transcription when a video has no subtitles at all. Use this skill whenever the user provides a video URL (YouTube, Vimeo, Twitter/X, Twitch, and other yt-dlp supported sites) and wants a transcript, subtitles, captions, the text of a video, or a summary of a video. Use it even if the user only says "summarize this video" - you need the transcript first.
---

# Video Transcript

Get a clean plain-text transcript from a video URL. The output file is ready to be summarized.

## Quick start (do this first)

Run ONE command. It does everything: checks yt-dlp, reads video info, downloads the best subtitle track, cleans it, and falls back to whisper.cpp transcription if the video has no subtitles.

```bash
bash scripts/get_transcript.sh "VIDEO_URL" transcript.txt
```

- Run it from this skill's directory, or use the absolute path to the script.
- Success looks like a final line: `TRANSCRIPT SAVED: transcript.txt`
- Then read `transcript.txt` and summarize it. Do NOT read the raw `.vtt` files.

That is the whole workflow. Only read further if the command fails or you need to understand what it does.

## Requirements

| Tool | Needed for | Install (macOS) | Install (Linux) |
|---|---|---|---|
| yt-dlp | always | `brew install yt-dlp` | `pip install -U yt-dlp` |
| python3 | always | preinstalled | preinstalled |
| ffmpeg | whisper fallback only | `brew install ffmpeg` | `apt install ffmpeg` |
| whisper-cli | whisper fallback only | `brew install whisper-cpp` | build [whisper.cpp](https://github.com/ggml-org/whisper.cpp) |

The whisper fallback also downloads the `ggml-large-v3-turbo.bin` model (~1.6 GB, one time) into `~/.cache/whisper-cpp/`.

## What the script does, step by step

1. **Updates yt-dlp if stale.** YouTube changes its site often and breaks old yt-dlp versions. Errors like "Unable to extract player response", "Sign in to confirm you're not a bot", or missing subtitles on a video that clearly has them are usually caused by an outdated yt-dlp, NOT by the video. The script updates yt-dlp when its version is older than ~60 days. If you hit those errors, update yt-dlp first and retry before trying anything else.
2. **Fetches video info** with `yt-dlp --dump-single-json --no-download URL`. This gives the title, duration, the video's original language, and two separate subtitle maps: `subtitles` (human-made) and `automatic_captions` (machine-generated).
3. **Picks the best subtitle track**, in this order:
   1. Manual subtitles in the video's original language.
   2. Any manual subtitles (ignoring the fake `live_chat` track - it is chat replay, not subtitles).
   3. Automatic captions in the original language. On YouTube the real speech-recognition track has an `-orig` suffix (e.g. `en-orig`); every other language listed under `automatic_captions` is a machine TRANSLATION of it. Always prefer the `-orig` track - never grab a translated track by accident.
4. **Downloads only the subtitles** (`--skip-download`) as VTT.
5. **Cleans the VTT into plain text**: strips timestamps and `<c>` word-timing tags, removes the duplicated rolling lines YouTube auto-captions are full of (every line appears 2-3 times across cues), drops `[Music]`/`[Applause]` noise, and reflows the text into paragraphs. A metadata header (title, channel, date, duration, URL, transcript source) is written at the top so the summarizer has context.
6. **If no subtitles exist** (or the download comes back empty), it automatically runs the whisper fallback: download the audio only, convert with ffmpeg to 16 kHz mono WAV (the format whisper.cpp expects), transcribe with `whisper-cli` using the ggml **large-v3-turbo** model and automatic language detection, then clean that output the same way.

## Whisper fallback (manual invocation)

Normally automatic. Run it directly only if you want to skip subtitles on purpose (e.g. the auto-captions are garbage):

```bash
bash scripts/whisper_fallback.sh "VIDEO_URL" transcript.txt
```

Transcription speed is roughly real-time ÷ 4-8 on an Apple Silicon Mac. A 1-hour video takes several minutes - tell the user before starting on long videos.

## If the main script fails - error table

| Symptom | Cause | Fix |
|---|---|---|
| `Unable to extract ...` / `Sign in to confirm you're not a bot` | stale yt-dlp | `brew upgrade yt-dlp` or `pip install -U yt-dlp`, retry |
| HTTP 429 on subtitle download | YouTube rate limit | wait ~1 min and retry; the script already sleeps between requests |
| `NO_SUBTITLES` printed, then whisper error | whisper-cli or ffmpeg missing | install them (table above), rerun |
| Model download interrupted | network | delete `~/.cache/whisper-cpp/ggml-large-v3-turbo.bin` and rerun |
| Private / age-gated / members-only video | needs login | ask the user; `--cookies-from-browser chrome` can be added to yt-dlp calls |
| Playlist URL given | script takes one video | ask the user which video, or loop over entries |

## Manual step-by-step (only if the script itself is broken)

```bash
# 1. Inspect what subtitle tracks exist
yt-dlp --list-subs --no-download "URL"

# 2a. Manual subs exist -> download them (replace en with the language shown)
yt-dlp --skip-download --write-subs --sub-langs en --sub-format "vtt/srt/best" -o sub "URL"

# 2b. Only automatic captions -> use the -orig track
yt-dlp --skip-download --write-auto-subs --sub-langs "en-orig,en" --sub-format "vtt/srt/best" -o sub "URL"

# 3. Clean into plain text
python3 scripts/clean_transcript.py sub.*.vtt -o transcript.txt
```

## Output format

```
Title: How CPUs Work
Channel: ExampleChannel
Upload date: 2026-03-14
Duration: 18:22
URL: https://www.youtube.com/watch?v=XXXXXXXXXXX
Transcript source: automatic captions (en-orig)
---

First paragraph of the transcript text...

Next paragraph...
```

Everything after `---` is the transcript. Feed the whole file to the summarizer.
