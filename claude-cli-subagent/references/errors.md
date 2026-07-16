# Errors: symptom table and retry policy

Read this when the wrapper exits 2 or 3, when a call hangs, or when output is empty.

Success requires BOTH: exit code 0 AND `is_error == false`. The wrapper checks both; if you called `claude -p` directly, check both yourself every time.

## Symptom table

| Symptom | Likely cause | Action |
|---------|-------------|--------|
| Hangs | Not authenticated, or `--permission-mode default` waiting for approval | `claude auth status --json`; use a non-interactive permission mode |
| Exit non-zero, stderr mentions rate limit | Too many concurrent calls or plan usage limit reached | Wait 30s, retry; max 3 attempts; reduce concurrency to 3–4 |
| Exit non-zero, stderr mentions overload | Model at capacity | Add `--fallback-model haiku` (or one tier down) |
| Exit 0 but `is_error: true` (wrapper exit 3) | Task failed in-band | Read the error text on stderr, decide |
| Task incomplete, permission denials (wrapper exit 4) | Tools blocked | See references/permissions.md |
| `structured_output` missing (wrapper exit 5) | Schema too loose or task too hard | See references/structured-output.md |
| Auth error | Token expired | Tell user to re-auth. NEVER retry auth failures |

## Retry policy

- Ceiling: 2 retries per task, then report failure with the stderr contents.
- Rate limit: wait 30 seconds between attempts.
- Auth failures: zero retries — user action is required; retrying wastes time.
- Always keep stderr — exit 0 can hide partial failures logged there. The wrapper prints it on every failure path.

## Avoid creating errors in the first place

- Cap concurrency at 3–4 parallel calls; queue the rest.
- Match model to task (see the table in SKILL.md) — `fable`/`opus` on trivial transforms wastes budget; `haiku` on hard debugging produces garbage you'll retry anyway.
- Build commands with argument arrays, never `eval` with interpolated prompts — eval + quotes = breakage and injection.
- Never interpolate untrusted text into a prompt that runs with skip-permissions.
