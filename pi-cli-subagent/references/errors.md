# Errors: symptom table and retry policy

Read this when the wrapper exits 2 or 3, when a call hangs, or when output is empty.

pi signals failure two ways: a non-zero exit code (wrapper exit 2), or exit 0 with empty stdout (wrapper exit 3). The wrapper checks both and prints pi's stderr on every failure path — always read it.

## Symptom table

| Symptom | Likely cause | Action |
|---------|-------------|--------|
| Exit 1, stderr `401 … authentication_error` | `DEEPSEEK_API_KEY` missing/invalid | Fix the key (references/setup.md). NEVER retry auth failures |
| Exit 1, stderr `Model "…" not found` | Typo, or model missing from `~/.pi/agent/models.json` | `pi --list-models deepseek`; fix the name |
| Exit 1, stderr mentions `429` / rate limit | Too many concurrent calls | Wait 30s, retry; max 2 retries; cap concurrency at 3–4 |
| Exit 1, stderr mentions `5xx` / server/overload error | Provider at capacity | Wait 30s, retry once; if `deepseek-v4-pro`, try `deepseek-v4-flash` |
| Hangs | Waiting on interactive input — `-p` was lost from the command, or a bash tool call ran an interactive command (editor, pager, `ssh`) | Kill it. Verify `-p` is present. Add to the prompt: "Use only non-interactive commands (e.g. `git --no-pager`)." |
| Exit 0 but empty output (wrapper exit 3) | Model spent the run on tool calls / thinking and produced no final text | Retry with an explicit output contract: "End with a summary of what you did." |
| Task "done" but wrong / incomplete | Prompt underspecified, or tool it needed was disabled | Check output for "I could not…" phrasing; fix prompt or widen `--tools` deliberately |
| Very slow run | `xhigh` thinking or an over-broad task | Split the task; drop `--thinking xhigh` unless needed |

## Retry policy

- Ceiling: 2 retries per task, then report failure with the stderr contents.
- Rate limit / overload: wait 30 seconds between attempts.
- Auth failures: zero retries — the key must be fixed first; retrying wastes time.
- Invalid JSON (`--json`, exit 5): retry with a tightened prompt, then escalate the model — see references/structured-output.md.

## Avoid creating errors in the first place

- Cap concurrency at 3–4 parallel calls; queue the rest.
- Match model to task (table in SKILL.md) — `deepseek-v4-pro` on trivial transforms wastes 12x the budget; flash on hard debugging produces garbage you'll retry anyway.
- Build commands with argument arrays, never `eval` with interpolated prompts — eval + quotes = breakage and injection.
- Never interpolate untrusted text into a prompt for a run that has `bash`, `edit`, or `write` enabled — there are no permission prompts to save you.
- Add a timeout in the caller for unattended pipelines: `timeout 600 scripts/pi-task.sh ...` (exit 124 = timed out).
