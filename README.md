# skills

A collection of agent skills.


## Skills

| Skill | What it does |
|---|---|
| [claude-cli-subagent](claude-cli-subagent/SKILL.md) | Drive the `claude` CLI (Claude Code) as a subagent from scripts or an orchestrator agent. Covers `-p`/print mode, JSON output parsing with `jq`, structured output via `--json-schema`, model/effort selection, permission modes, tool restrictions, session resume, parallel dispatch, and error recovery. |
| [qmd](qmd/SKILL.md) | Index and search local markdown/text/code knowledge bases with the [qmd](https://github.com/tobi/qmd) CLI — a local hybrid search engine combining BM25 keyword search, vector search, and LLM reranking. Covers installation, creating and updating collections, and querying. |
| [video-transcript](video-transcript/SKILL.md) | Download a video transcript with `yt-dlp` and clean it into plain text ready for summarization. Picks manual subtitles over auto-captions, selects the original language, de-duplicates rolling YouTube captions, and falls back to local whisper.cpp transcription when a video has no subtitles. Includes the scripts that do the work. |
