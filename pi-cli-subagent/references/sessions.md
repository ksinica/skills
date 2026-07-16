# Sessions and composition: multi-turn, sequential, parallel, background

Read this when a follow-up depends on a previous call's reasoning, or when dispatching more than one task.

All examples assume `PI_MODEL` is set to your chosen `provider/id`, as in SKILL.md Step 1.

## Multi-turn: resume by session ID

Each wrapper call is ephemeral (`--no-session`) unless you pass `--session-id`. Same ID = same conversation; pi creates it on first use:

```bash
SID=$(uuidgen | tr 'A-Z' 'a-z')

scripts/pi-task.sh --model "$PI_MODEL" --session-id "$SID" --read-only \
  --prompt "Analyze src/parser.go and list its public API"

scripts/pi-task.sh --model "$PI_MODEL" --session-id "$SID" --tools read,edit,write \
  --prompt "Now write table-driven tests for the top 3 functions you listed, in src/parser_test.go"
```

Use this instead of stuffing prior results back into a fresh prompt when a follow-up depends on the subagent's own reasoning.

Notes:

- Session files live under `~/.pi/agent/sessions/` keyed by project directory. Add `--session-dir <dir>` to keep a pipeline's sessions in its own directory (pass it on EVERY call of that pipeline).
- The ID must be lowercase UUID format — `uuidgen | tr 'A-Z' 'a-z'`.
- Raw pi equivalents: `--continue`/`-c` resumes the most recent session in the cwd (fragile in scripts — prefer explicit `--session-id`); `--fork <id>` branches a session into a new one without touching the original.

## Sequential (step 2 depends on step 1's data)

```bash
FILES=$(scripts/pi-task.sh --model "$PI_MODEL" --read-only --json --require-keys files \
  --prompt 'List Go files in src/ that lack error wrapping. Return {"files": ["path", ...]}. If none, return {"files": []}.' \
  | jq -r '.files[]')

for f in $FILES; do
  scripts/pi-task.sh --model "$PI_MODEL" --tools read,edit \
    --prompt "Add error wrapping with fmt.Errorf and %w to $f. Preserve behavior."
done
```

## Parallel (independent tasks)

Plain shell jobs. Cap at 3–4 concurrent. NEVER run parallel jobs that write to the same files — there is no locking.

```bash
scripts/pi-task.sh --model "$PI_MODEL" --read-only --prompt "Review src/auth/ for security issues" > auth.out 2> auth.err &
scripts/pi-task.sh --model "$PI_MODEL" --read-only --prompt "Review src/db/ for N+1 queries"      > db.out   2> db.err   &
scripts/pi-task.sh --model "$PI_MODEL" --read-only --prompt "Review src/api/ for missing input validation" > api.out 2> api.err &
wait
for j in auth db api; do
  [ -s "$j.err" ] && echo "JOB $j FAILED:" && cat "$j.err"
done
```

## Background (long task, keep working)

```bash
scripts/pi-task.sh --model "$PI_MODEL" --tools read,edit,write \
  --prompt "Migrate all tests in src/ from testify assert to require" \
  > /tmp/migrate.out 2> /tmp/migrate.err &
BGPID=$!
# ... later:
wait "$BGPID"; echo "exit=$?"; cat /tmp/migrate.out
```

## Scoping the working directory

pi operates relative to its cwd and there is no `--add-dir`. To point a subagent at another repo, `cd` there for the call:

```bash
(cd /path/to/other/repo && /full/path/to/scripts/pi-task.sh --model "$PI_MODEL" --read-only --prompt "...")
```
