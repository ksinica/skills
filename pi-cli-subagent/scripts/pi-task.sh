#!/usr/bin/env bash
# pi-task.sh — run one `pi -p` task and verify the result.
#
# On success (exit 0) prints the answer to stdout:
#   - default: the model's final text
#   - with --json: the extracted, validated JSON value
# On failure prints diagnostics to stderr and exits non-zero (codes below).
#
# Usage:
#   pi-task.sh --prompt "<task>" [options]
#
# Options:
#   --prompt <text>          The task (required). Piped stdin is appended as context.
#   --model <provider/id>    Model to use (required), in provider/id form,
#                            e.g. anthropic/claude-haiku-4-5, deepseek/deepseek-v4-flash
#   --thinking <level>       off|minimal|low|medium|high|xhigh (default: pi's default)
#   --tools <list>           Tool allowlist, e.g. "read,bash" (built-ins: read,bash,edit,write)
#   --exclude-tools <list>   Tool denylist, e.g. "edit,write"
#   --no-tools               Disable all tools (pure reasoning)
#   --read-only              Shorthand for --tools read
#   --json                   Require the output to be a single JSON value; extracts it
#                            (strips code fences), validates with jq, prints it
#   --require-keys <list>    With --json: comma-separated top-level keys that must exist
#   --file <path>            Attach a file to the message (repeatable; pi @file syntax)
#   --session-id <id>        Persist/continue a session with this exact ID (else ephemeral)
#   --session-dir <dir>      Where session files live (use with --session-id)
#   --with-extensions        Keep pi extensions/skills enabled (disabled by default for
#                            speed and determinism)
#   -- <args...>             Pass everything after -- to pi verbatim
#
# Exit codes:
#   0  success — trust stdout
#   1  usage error or missing dependency (pi, jq)
#   2  pi process failed — see stderr, then references/errors.md
#   3  pi exited 0 but produced no output — see references/errors.md
#   5  --json was given but output is not valid JSON (or misses --require-keys) —
#      see references/structured-output.md

set -u

die_usage() {
  echo "pi-task.sh: $1" >&2
  echo "Run 'head -45 $0' for usage." >&2
  exit 1
}

command -v pi >/dev/null 2>&1 || die_usage "pi not found on PATH — see references/setup.md"
command -v jq >/dev/null 2>&1 || die_usage "jq not found on PATH — install jq first"

prompt=""
model=""
thinking=""
tools=""
exclude_tools=""
no_tools=0
read_only=0
json_mode=0
require_keys=""
session_id=""
session_dir=""
with_extensions=0
files=()
extra_args=()

while [ $# -gt 0 ]; do
  case "$1" in
    --prompt)          prompt="${2:?--prompt needs a value}"; shift 2 ;;
    --model)           model="${2:?--model needs a value}"; shift 2 ;;
    --thinking)        thinking="${2:?--thinking needs a value}"; shift 2 ;;
    --tools)           tools="${2:?--tools needs a value}"; shift 2 ;;
    --exclude-tools)   exclude_tools="${2:?--exclude-tools needs a value}"; shift 2 ;;
    --no-tools)        no_tools=1; shift ;;
    --read-only)       read_only=1; shift ;;
    --json)            json_mode=1; shift ;;
    --require-keys)    require_keys="${2:?--require-keys needs a value}"; shift 2 ;;
    --file)            files+=("${2:?--file needs a value}"); shift 2 ;;
    --session-id)      session_id="${2:?--session-id needs a value}"; shift 2 ;;
    --session-dir)     session_dir="${2:?--session-dir needs a value}"; shift 2 ;;
    --with-extensions) with_extensions=1; shift ;;
    --)                shift; extra_args=("$@"); break ;;
    *)                 die_usage "unknown option: $1" ;;
  esac
done

[ -n "$prompt" ] || die_usage "--prompt is required"
[ -n "$model" ] || die_usage "--model is required (provider/id, e.g. deepseek/deepseek-v4-flash)"
case "$model" in
  */*) ;;
  *) die_usage "--model must be provider/id (got \"$model\") — run 'pi --list-models' to see providers" ;;
esac
[ "$no_tools" -eq 1 ] && [ -n "$tools" ] && die_usage "--no-tools conflicts with --tools"
[ "$read_only" -eq 1 ] && [ -n "$tools" ] && die_usage "--read-only conflicts with --tools"
[ -n "$require_keys" ] && [ "$json_mode" -eq 0 ] && die_usage "--require-keys needs --json"

cmd=(pi -p --model "$model")

if [ "$with_extensions" -eq 0 ]; then
  cmd+=(--no-extensions --no-skills --no-prompt-templates)
fi

[ -n "$thinking" ]       && cmd+=(--thinking "$thinking")
[ "$no_tools" -eq 1 ]    && cmd+=(--no-tools)
[ "$read_only" -eq 1 ]   && cmd+=(--tools read)
[ -n "$tools" ]          && cmd+=(--tools "$tools")
[ -n "$exclude_tools" ]  && cmd+=(--exclude-tools "$exclude_tools")

# Session state on disk only when the caller plans multi-turn.
if [ -n "$session_id" ]; then
  cmd+=(--session-id "$session_id")
  [ -n "$session_dir" ] && cmd+=(--session-dir "$session_dir")
else
  cmd+=(--no-session)
fi

[ ${#extra_args[@]} -gt 0 ] && cmd+=("${extra_args[@]}")

if [ "$json_mode" -eq 1 ]; then
  prompt="$prompt

Output ONLY a single JSON value. No prose, no markdown fences, no explanation before or after."
fi

for f in ${files[@]+"${files[@]}"}; do cmd+=("@$f"); done
cmd+=("$prompt")

stderr_file=$(mktemp)
trap 'rm -f "$stderr_file"' EXIT

out=$("${cmd[@]}" 2>"$stderr_file")
status=$?

# Check 1: process exit code.
if [ "$status" -ne 0 ]; then
  echo "pi-task.sh: pi exited $status — stderr follows. See references/errors.md" >&2
  cat "$stderr_file" >&2
  exit 2
fi

# Check 2: exit 0 with empty output means the run silently produced nothing.
if [ -z "$out" ]; then
  echo "pi-task.sh: pi exited 0 but printed no output — stderr follows. See references/errors.md" >&2
  cat "$stderr_file" >&2
  exit 3
fi

if [ "$json_mode" -eq 0 ]; then
  printf '%s\n' "$out"
  exit 0
fi

# Check 3: --json — strip optional markdown fences, then validate.
json=$(printf '%s\n' "$out" | sed -e 's/^```json$//' -e 's/^```$//')
if ! printf '%s\n' "$json" | jq -e . >/dev/null 2>&1; then
  echo "pi-task.sh: output is not valid JSON despite --json. Raw output follows. See references/structured-output.md" >&2
  printf '%s\n' "$out" >&2
  exit 5
fi

# Check 4: required top-level keys.
if [ -n "$require_keys" ]; then
  IFS=',' read -ra keys <<< "$require_keys"
  for k in "${keys[@]}"; do
    if ! printf '%s\n' "$json" | jq -e --arg k "$k" 'has($k)' >/dev/null 2>&1; then
      echo "pi-task.sh: JSON output is missing required key \"$k\". Raw output follows. See references/structured-output.md" >&2
      printf '%s\n' "$out" >&2
      exit 5
    fi
  done
fi

printf '%s\n' "$json" | jq .
exit 0
