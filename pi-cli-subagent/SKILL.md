---
name: pi-cli-subagent
description: Drive the pi CLI (pi.dev coding agent) as a subagent from scripts or an orchestrator agent. Use whenever the user asks to delegate a task to pi, invoke pi as a subprocess, run pi -p, shell out to pi, dispatch work to DeepSeek (deepseek-v4-flash, deepseek-v4-pro) via pi, or build a pipeline that calls pi non-interactively. Covers installation, -p/--print mode, --mode json event stream, JSON output validation with jq, model/thinking selection, tool allow/deny lists, session resume, parallel dispatch, and error recovery. All commands verified against pi CLI 0.80.x with the deepseek provider.
---

# pi CLI as a Subagent

The `pi` binary (pi.dev) is a full coding agent you can invoke as a subprocess: it runs one task, prints the result, and exits. Two rules govern everything:

1. **One call = one atomic task.** Calls are stateless unless you pass a session ID. Put everything the subagent needs into the prompt.
2. **Use the wrapper script for every call.** `scripts/pi-task.sh` (in this skill's directory) builds the command and verifies the result for you. Trust its exit code. Do not hand-roll `pi -p` unless a reference file tells you to.

**Safety warning:** `pi -p` has NO permission prompts. The `bash`, `edit`, and `write` tools execute immediately, with your full user privileges. The ONLY guardrail is tool restriction — pass `--read-only` or `--no-tools` unless the task genuinely needs to modify files or run commands.

All paths below are relative to this skill's directory.

## Step 0: Preflight (run once per session)

```bash
which pi && [ -n "$DEEPSEEK_API_KEY" ] && echo AUTH_OK
```

Expected output: a path, then `AUTH_OK`. Anything else → read `references/setup.md` and fix it before proceeding.

## Step 1: Run the task

Text answer (most common):

```bash
scripts/pi-task.sh --read-only \
  --prompt "Review src/parser.go for nil-pointer dereferences. Do NOT edit files."
```

Parsed fields (when your script needs data, not prose):

```bash
scripts/pi-task.sh --read-only --json --require-keys files \
  --prompt 'List Go files in src/ that lack doc comments. Return {"files": ["path", ...]}.'
# stdout is validated JSON — pipe into jq, e.g. | jq -r '.files[]'
```

Pure reasoning, zero risk (no tool execution at all):

```bash
scripts/pi-task.sh --no-tools \
  --prompt "Explain the difference between these two locking strategies: <paste code>"
```

Editing task (only when you intend file changes):

```bash
scripts/pi-task.sh --tools read,edit,write \
  --prompt "Add doc comments to every exported function in src/util/strings.go. Do not change logic."
```

Bare pi has no compiler feedback — an editing subagent can produce code that doesn't compile and still report success. Before editing tasks, check once: `pi list | grep -qE 'pi-lsp|pi-lens' || pi install npm:pi-lsp`, then add `--with-extensions` (and `lsp_diagnostics` to `--tools`) so edits are checked. Details in `references/setup.md` and `references/tools.md`.

Piped context: `git diff | scripts/pi-task.sh --read-only --prompt "Review this diff"` — stdin is appended to the message. Attach whole files with `--file <path>` (repeatable). Pipe only the relevant content, never the whole repo.

Run `head -45 scripts/pi-task.sh` to see all options.

## Step 2: Check the exit code

| Exit | Meaning | Action |
|------|---------|--------|
| 0 | Success | Use stdout |
| 1 | Bad usage or missing dependency | Fix the command; `references/setup.md` if `pi`/`jq` missing |
| 2 | pi process failed | Read stderr, then `references/errors.md` |
| 3 | pi exited 0 but printed nothing | `references/errors.md` |
| 5 | `--json` given but output is not valid JSON / missing keys | `references/structured-output.md` |

Retry ceiling: 2 retries per task, then report failure with the stderr contents. Never retry auth failures (401 in stderr) — the API key must be fixed first.

## Model and thinking level

Provider is `deepseek` (configured in `~/.pi/agent/models.json`, key from `$DEEPSEEK_API_KEY`). Two models:

| Task profile | `--model` | Cost (in/out per 1M) |
|-------------|-----------|----------------------|
| Most tasks: transforms, code review, doc gen, single-file fixes | `deepseek-v4-flash` (wrapper default) | $0.14 / $0.28 |
| Hard debugging, multi-file refactors, architecture analysis | `deepseek-v4-pro` | $1.74 / $3.48 |

Thinking: for deepseek, levels `minimal` through `high` all map to the same API effort (`high`); only `--thinking xhigh` changes anything (maps to `max`). So the real choice is: default (leave it), or `--thinking xhigh` for the hardest reasoning. Other providers use the full `off|minimal|low|medium|high|xhigh` scale.

Cross-provider dispatch works with `--model provider/id` (e.g. `--model openrouter/deepseek/deepseek-r1`) if that provider is authenticated.

## Writing the prompt

The subagent knows nothing about your conversation or previous calls. Four rules:

1. **Explicit output contract.** Bad: "Fix the bugs." Good: "Find nil-pointer dereferences. Report file and line. Do NOT edit files."
2. **Self-contained context.** Never say "the other file" or "as before" — name every file, paste every needed snippet.
3. **State tool boundaries in the prompt too**, not just in flags: "You may read files. You must not edit files or run commands."
4. **Make failure parseable.** "If no issues found, return {\"issues\": []}. If input can't be processed, return {\"error\": \"<reason>\"}."

## When to read more

| Situation | Read this file |
|-----------|----------------|
| `pi` not found, no API key, provider/model config, fresh machine | `references/setup.md` |
| `--json` details, `--mode json` event stream, usage/cost extraction | `references/structured-output.md` |
| Restricting tools, extension tools, why there are no permission prompts | `references/tools.md` |
| Follow-up depends on a previous call; sequential, parallel, or background runs | `references/sessions.md` |
| Non-zero exit, rate limits, hangs, empty output | `references/errors.md` |
| Any flag not covered above | `references/flags.md` |
