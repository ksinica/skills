---
name: qmd
description: Index and search local markdown/text/code knowledge bases with the qmd CLI (tobi/qmd, "Quick Markdown Search") - a local hybrid search engine with BM25 keyword search, vector search, and LLM reranking. Use this skill whenever the user wants to search notes, docs, journals, or a codebase semantically; index a new folder or dataset; update or re-index an existing qmd index; set up a project-local or named index; or install qmd. Trigger on words like "qmd", "index my notes", "search my knowledge base", "semantic search over these files", "find in my docs".
compatibility: Requires the qmd CLI (npm install -g @tobilu/qmd). Node.js >= 22 or Bun >= 1.0. macOS also needs `brew install sqlite`.
metadata:
  upstream: https://github.com/tobi/qmd
---

# qmd - Quick Markdown Search

qmd indexes folders of markdown/text/code into a local SQLite database and searches them three ways: BM25 keywords (`lex`), vector similarity (`vec`), and hypothetical-answer matching (`hyde`). Everything runs locally. Models (~2 GB) download automatically on first use.

## Rules

1. Always run `qmd status` first. It tells you if qmd is installed, which collections exist, and whether embeddings are pending. Decide your next step from its output.
2. After ANY change to collections or files, run `qmd update` and then `qmd embed`. Search results are stale until you do.
3. Verify every step by running `qmd status` again. Do not assume a command worked.
4. Never edit `index.sqlite` or `index.yml` by hand. Use qmd commands only.

## Step 0: Check installation

```bash
qmd status
```

- Output starts with `QMD Status` → installed. Continue.
- `command not found` → install it (next section).

## Installing

**macOS:**
```bash
brew install sqlite        # required: SQLite extension support
npm install -g @tobilu/qmd
```

**Linux:**
```bash
npm install -g @tobilu/qmd
```

Requires Node.js >= 22. With Bun (>= 1.0) instead: `bun install -g @tobilu/qmd`.
One-off run without installing: `npx @tobilu/qmd status`.

Verify:
```bash
qmd status
```

First `qmd query` or `qmd embed` downloads ~2 GB of GGUF models to `~/.cache/qmd/models/`. This is normal and happens once.

## Indexing a new dataset

A "collection" is one indexed folder. To index a new dataset, run these four commands in order:

```bash
# 1. Register the folder (default pattern: **/*.md)
qmd collection add ~/path/to/folder --name myname

# 2. Index the files
qmd update

# 3. Generate vector embeddings (required for semantic search)
qmd embed

# 4. Verify: the collection must appear with a file count > 0, Pending: 0
qmd status
```

Options for step 1:
- Non-markdown files: add `--mask` with a glob, e.g. `--mask "**/*.{md,txt}"` or `--mask "**/*.go"`.
- Pick a short, memorable `--name`. You will use it to filter searches (`-c myname`).

For code datasets, embed with AST-aware chunking (splits at function/class boundaries; supports typescript, tsx, javascript, python, go, rust):
```bash
qmd embed --chunk-strategy auto
```

Improve search quality by attaching a one-line description to the collection:
```bash
qmd context add qmd://myname "Team meeting notes for the payments project, 2024-2026"
```

## Updating an existing index

Files changed or were added inside an already-registered folder:

```bash
qmd update    # re-scan all collections
qmd embed     # embed new/changed documents (skips unchanged ones)
```

If the collection is a git repo, pull first:
```bash
qmd update --pull
```

Or attach a permanent refresh command that runs automatically before each update:
```bash
qmd collection update-cmd myname 'git pull --rebase'
```

Only use `qmd embed -f` (force re-embed everything) after changing the embedding model. It is slow; never use it for routine updates.

Other maintenance:
```bash
qmd collection list                # show all collections
qmd collection remove myname      # unregister a collection
qmd ls myname                      # list indexed files in a collection
qmd cleanup                        # clear caches, vacuum the database
```

## Searching

Pick the command from this table:

| Situation | Command |
|---|---|
| Default: any question | `qmd query "how does auth work"` |
| Exact keywords/identifiers, need speed, no LLM | `qmd search "rate limiter"` |
| Restrict to one collection | `qmd query -c myname "question"` |
| More results | add `-n 20` |
| Machine-readable output | add `--json` (or `--files`, `--csv`, `--md`) |
| Slow machine / no GPU | add `--no-rerank` |
| Read a full result document | `qmd get path/inside/collection.md` or `qmd get "#docid"` |
| Read many documents | `qmd multi-get "journals/2026-*.md" -l 40` |

`qmd query` auto-expands your question with a local LLM and reranks results. It is the best default.

### Structured queries (better recall)

For hard searches, give qmd multiple typed lines in one query. Use bash `$'...'` quoting - it turns `\n` into real newlines:

```bash
qmd query $'lex: refund webhook retry\nvec: how are failed refunds retried in the payment service'
```

Line types:
- `lex:` - 2-5 exact keywords. Supports `"quoted phrase"` and `-excluded` terms. Best for names, code identifiers.
- `vec:` - a full natural-language question. Best when you do not know the exact words used in the docs.
- `hyde:` - 50-100 words of what the *answer* would look like, using vocabulary you expect in the result.
- `intent:` - optional first line to disambiguate, e.g. `intent: web page load times, not team performance`. It steers ranking; it does not search by itself.

Rules: do not mix a plain (untyped) line with typed lines. The first line gets 2x weight - put your best guess first. `-term` exclusion works only in `lex:` lines.

Example combining all:
```bash
qmd query $'intent: database consistency tradeoffs\nlex: CAP theorem\nvec: can a distributed system be consistent and available during a partition\nhyde: The CAP theorem states a distributed system can provide only two of consistency, availability, and partition tolerance.'
```

## Non-standard index locations

By default qmd keeps ONE global index: database at `~/.cache/qmd/index.sqlite`, config at `~/.config/qmd/index.yml`. Two ways to deviate:

**1. Named index** - separate knowledge bases under the same user (e.g. work vs personal). Pass `--index <name>` to EVERY command, including searches:
```bash
qmd --index work collection add ~/work/notes --name notes
qmd --index work update
qmd --index work embed
qmd --index work query "quarterly goals"
```
Without `--index`, commands hit the default index named `index`. Forgetting `--index` on one command is the most common mistake - the command silently uses the wrong index.

**2. Environment variables** - relocate the files entirely (set before every qmd command, e.g. in the shell profile or a wrapper script):
- `QMD_CONFIG_DIR` - exact directory for the config file (highest priority)
- `XDG_CONFIG_HOME` - config goes to `$XDG_CONFIG_HOME/qmd/`
- `XDG_CACHE_HOME` - database goes to `$XDG_CACHE_HOME/qmd/`

Warning: the ~2 GB models cache also follows `XDG_CACHE_HOME`. Do not point it inside a git repo, or the models will be re-downloaded there and may get committed.

## Best practices

- **Always the same order: add → update → embed → status.** Skipping `embed` means `vec`/`hyde`/`query` miss the new documents; only keyword `search` would find them.
- **Run `qmd status` before searching.** If it shows `Pending: N need embedding`, run `qmd embed` first, or semantic results will be incomplete.
- **Add `qmd context add` descriptions** to every collection. The reranker uses them; they measurably improve result quality.
- **Filter with `-c <collection>`** when you know where the answer lives. Fewer candidates = better precision and speed.
- **Prefer `qmd query`; fall back to `qmd search`** when you need exact identifiers, or when there is no GPU and reranking is too slow (`--no-rerank` is the middle ground).
- **Use `--json --explain`** when you need to debug why a result ranked where it did.
- **Big datasets:** if `qmd embed` runs out of memory, cap batches: `qmd embed --max-docs-per-batch 50 --max-batch-mb 32`.
- **Do not index generated or vendored files.** Scope the `--mask` glob to source/docs only.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `command not found: qmd` | Install: `npm install -g @tobilu/qmd` (macOS: `brew install sqlite` first) |
| SQLite extension error on macOS | `brew install sqlite`, then retry |
| Search finds nothing after adding files | Run `qmd update` then `qmd embed` |
| `qmd query` slow / hangs on first run | It is downloading ~2 GB of models; wait once |
| Semantic results seem incomplete | `qmd status` shows pending embeddings → `qmd embed` |
| Out of memory during embed | `qmd embed --max-docs-per-batch 50 --max-batch-mb 32` |
| Slow reranking on CPU-only machine | Add `--no-rerank` to the search command |
| GPU initialization crashes | `export QMD_LLAMA_GPU=false` (forces CPU) |
| Wrong index being used | Check the `Index:` path in `qmd status`; pass `--index <name>` or `cd` into the `qmd init` project |
