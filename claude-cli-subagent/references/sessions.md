# Sessions and composition: multi-turn, sequential, parallel, background

Read this when a follow-up depends on a previous call's reasoning, or when dispatching more than one task.

## Multi-turn: resume a session

Each call is stateless — but you can continue one. Save the session id with `--session-file`, then `--resume`:

```bash
scripts/claude-task.sh --session-file /tmp/sid.txt \
  --prompt "Analyze src/parser.go and list its public API"

scripts/claude-task.sh --resume "$(cat /tmp/sid.txt)" \
  --prompt "Now write table-driven tests for the top 3 functions you listed"
```

Use this instead of stuffing prior results back into a fresh prompt when a follow-up depends on the subagent's own reasoning.

Notes:
- The wrapper passes `--no-session-persistence` by default; `--session-file` or `--resume` disables that automatically. If calling `claude -p` directly, drop `--no-session-persistence` when you plan multi-turn.
- `--fork-session` together with `--resume` branches into a NEW session id instead of extending the old one (pass it after `--`: `scripts/claude-task.sh --resume "$SID" -- --fork-session ...`).

## Sequential (step 2 depends on step 1)

```bash
FILES=$(scripts/claude-task.sh \
  --json-schema '{"type":"object","properties":{"files":{"type":"array","items":{"type":"string"}}},"required":["files"]}' \
  --prompt "List Go files in src/ that lack error wrapping. Return JSON matching the schema." \
  | jq -r '.files[]')

for f in $FILES; do
  scripts/claude-task.sh --permission-mode acceptEdits \
    --prompt "Add error wrapping with fmt.Errorf and %w to $f. Preserve behavior."
done
```

## Parallel (independent tasks)

Plain shell jobs. Cap at 3–4 concurrent — more invites rate limiting:

```bash
scripts/claude-task.sh --prompt "Add unit tests for src/auth/" > auth.out 2> auth.err &
scripts/claude-task.sh --prompt "Add unit tests for src/db/"   > db.out   2> db.err   &
scripts/claude-task.sh --prompt "Add unit tests for src/api/"  > api.out  2> api.err  &
wait
# Check each job's exit status via its .err file being empty, or re-check:
for j in auth db api; do
  [ -s "$j.err" ] && echo "JOB $j FAILED:" && cat "$j.err"
done
```

If parallel tasks edit the same repo, give each its own worktree so they don't fight over the working tree (pass through: `-- --worktree <name>`).

## Background agents (fire-and-forget)

`claude --bg "<task>"` starts a detached background agent and returns immediately — no `&`, no `wait`. Manage with `claude agents --json` (add `--all` to include completed). Use only for long-running monitoring-style work; for everything else the wrapper is simpler and composes better.
