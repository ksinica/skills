---
name: claude-cli-subagent
description: Drive the claude CLI (Claude Code) as a subagent from scripts or an orchestrator agent. Use whenever the user asks to delegate a task to Claude, invoke claude as a subprocess, run claude -p, shell out to claude, dispatch work to a Claude model (opus, sonnet, haiku, fable), or build a pipeline that calls Claude Code non-interactively. Covers installation (macOS/Linux), -p/--print mode, output parsing with jq, --json-schema structured output, model/effort selection, permission modes, tool restrictions, session resume, parallel dispatch, and error recovery. All commands verified against claude CLI 2.1.x.
---

# Claude CLI as a Subagent

The `claude` binary is a full coding agent you can invoke as a subprocess: it runs one task, prints the result, and exits. Two rules govern everything:

1. **One call = one atomic task.** Calls are stateless unless resumed. Put everything the subagent needs into the prompt.
2. **Use the wrapper script for every call.** `scripts/claude-task.sh` (in this skill's directory) builds the command and verifies the result envelope for you. Trust its exit code. Do not hand-roll `claude -p` + `jq` unless a reference file tells you to.

All paths below are relative to this skill's directory.

## Step 0: Preflight (run once per session)

```bash
which claude && claude auth status --json | jq -r '.loggedIn'
```

Expected output: a path, then `true`. Anything else → read `references/setup.md` and fix it before proceeding.

## Step 1: Run the task

Text answer (most common):

```bash
scripts/claude-task.sh --model sonnet \
  --prompt "Review src/parser.go for nil-pointer dereferences. Do NOT edit files."
```

Parsed fields (when your script needs data, not prose):

```bash
scripts/claude-task.sh --model sonnet \
  --json-schema '{"type":"object","properties":{"files":{"type":"array","items":{"type":"string"}}},"required":["files"]}' \
  --prompt "List Go files in src/ that lack doc comments. Return JSON matching the schema."
# stdout is the validated JSON object — pipe into jq, e.g. | jq -r '.files[]'
```

Read-only analysis (zero risk, no tool execution):

```bash
scripts/claude-task.sh --permission-mode plan --allowed-tools "Read,Grep,Glob" \
  --prompt "Audit src/auth/ for hardcoded credentials. Report file and line."
```

Piped context: `git diff | scripts/claude-task.sh --prompt "Review this diff"` — stdin is appended after the prompt. Pipe only the relevant content, never the whole repo; use `--add-dir <path>` to grant read access to extra directories instead.

Run `head -40 scripts/claude-task.sh` to see all options.

## Step 2: Check the exit code

| Exit | Meaning | Action |
|------|---------|--------|
| 0 | Success | Use stdout |
| 1 | Bad usage or missing dependency | Fix the command; `references/setup.md` if `claude`/`jq` missing |
| 2 | claude process failed | Read stderr, then `references/errors.md` |
| 3 | Task failed in-band (`is_error=true`) | Error text is on stderr; `references/errors.md` |
| 4 | Tools denied — stdout has a result but it may be incomplete | `references/permissions.md` |
| 5 | Structured output missing despite `--json-schema` | `references/structured-output.md` |

Retry ceiling: 2 retries per task, then report failure with the stderr contents. Never retry auth failures — the user must re-login.

## Model and effort

Pick the cheapest model that can do the task. Cost and capability rise in this order: `haiku` → `sonnet` → `opus` → `fable`. Warning: `fable` (Fable 5) is the TOP tier, not the cheap one.

| Task profile | `--model` | `--effort` |
|-------------|-----------|------------|
| Trivial transforms: rename, reformat, extract | `haiku` | `low` |
| Most tasks: code review, doc gen, single-file fixes | `sonnet` | `medium` (default) |
| Multi-file refactors, test generation | `sonnet` | `high` |
| Hard debugging, architecture analysis | `opus` | `high` |
| Hardest reasoning, deep audits | `fable` | `xhigh` |

Pin a full model name when reproducibility matters: `--model claude-sonnet-4-6`.

## Writing the prompt

The subagent knows nothing about your conversation or previous calls. Four rules:

1. **Explicit output contract.** Bad: "Fix the bugs." Good: "Find nil-pointer dereferences. Return JSON matching the schema. Do NOT edit files."
2. **Self-contained context.** Never say "the other file" or "as before" — name every file, paste every needed snippet.
3. **State tool boundaries in the prompt too**, not just in flags: "You may read files and run git commands. You must not edit files."
4. **Make failure parseable.** "If no issues found, return {\"issues\": []}. If input can't be processed, return {\"error\": \"<reason>\"}."

## When to read more

| Situation | Read this file |
|-----------|----------------|
| `claude` not found, auth check fails, fresh machine | `references/setup.md` |
| You need the raw JSON envelope, `--json-schema` details, or stream output | `references/structured-output.md` |
| Choosing a permission mode, restricting tools, sandbox/CI autonomy, exit 4 | `references/permissions.md` |
| Follow-up depends on a previous call; running tasks in sequence, in parallel, or in background | `references/sessions.md` |
| Non-zero exit, rate limits, overload, hangs, empty output | `references/errors.md` |
| Any flag not covered above | `references/flags.md` |
