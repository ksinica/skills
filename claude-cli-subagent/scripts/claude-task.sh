#!/usr/bin/env bash
# claude-task.sh — run one `claude -p` task and verify the full result envelope.
#
# On success (exit 0) prints the answer to stdout:
#   - default: the model's final text (.result)
#   - with --json-schema: the validated object (.structured_output) as JSON
# On failure prints diagnostics to stderr and exits non-zero (codes below).
#
# Usage:
#   claude-task.sh --prompt "<task>" [options]
#
# Options:
#   --prompt <text>            The task (required). Piped stdin is appended as context.
#   --model <name>             haiku|sonnet|opus|fable|full-name (default: sonnet)
#   --effort <level>           low|medium|high|xhigh|max
#   --permission-mode <mode>   plan|acceptEdits|dontAsk|auto|bypassPermissions
#                              (default: acceptEdits)
#   --json-schema <schema>     Enforce structured output; prints .structured_output
#   --allowed-tools <list>     Tool whitelist, e.g. "Read,Grep,Glob"
#   --disallowed-tools <list>  Tool denylist, e.g. "Bash(git push *)"
#   --no-tools                 Disable all tools (pure reasoning)
#   --resume <session-id>      Continue a prior session
#   --session-file <path>      Save this call's session_id to <path> for later --resume
#   --add-dir <path>           Grant read access to an extra directory (repeatable)
#   --fallback-model <name>    Fall back to <name> if the primary model is overloaded
#   -- <args...>               Pass everything after -- to claude verbatim
#
# Exit codes:
#   0  success — trust stdout
#   1  usage error or missing dependency (claude, jq)
#   2  claude process failed — see stderr, then references/errors.md
#   3  task failed in-band (is_error=true) — error text on stderr, then references/errors.md
#   4  permission denials — result IS printed to stdout but may be incomplete;
#      see references/permissions.md
#   5  --json-schema was given but structured_output is missing —
#      see references/structured-output.md

set -u

die_usage() {
  echo "claude-task.sh: $1" >&2
  echo "Run 'head -40 $0' for usage." >&2
  exit 1
}

command -v claude >/dev/null 2>&1 || die_usage "claude not found on PATH — see references/setup.md"
command -v jq >/dev/null 2>&1 || die_usage "jq not found on PATH — install jq first"

prompt=""
model="sonnet"
effort=""
permission_mode="acceptEdits"
json_schema=""
allowed_tools=""
disallowed_tools=""
no_tools=0
resume=""
session_file=""
fallback_model=""
add_dirs=()
extra_args=()

while [ $# -gt 0 ]; do
  case "$1" in
    --prompt)            prompt="${2:?--prompt needs a value}"; shift 2 ;;
    --model)             model="${2:?--model needs a value}"; shift 2 ;;
    --effort)            effort="${2:?--effort needs a value}"; shift 2 ;;
    --permission-mode)   permission_mode="${2:?--permission-mode needs a value}"; shift 2 ;;
    --json-schema)       json_schema="${2:?--json-schema needs a value}"; shift 2 ;;
    --allowed-tools)     allowed_tools="${2:?--allowed-tools needs a value}"; shift 2 ;;
    --disallowed-tools)  disallowed_tools="${2:?--disallowed-tools needs a value}"; shift 2 ;;
    --no-tools)          no_tools=1; shift ;;
    --resume)            resume="${2:?--resume needs a value}"; shift 2 ;;
    --session-file)      session_file="${2:?--session-file needs a value}"; shift 2 ;;
    --add-dir)           add_dirs+=("${2:?--add-dir needs a value}"); shift 2 ;;
    --fallback-model)    fallback_model="${2:?--fallback-model needs a value}"; shift 2 ;;
    --)                  shift; extra_args=("$@"); break ;;
    *)                   die_usage "unknown option: $1" ;;
  esac
done

[ -n "$prompt" ] || die_usage "--prompt is required"

if [ -n "$json_schema" ]; then
  echo "$json_schema" | jq -e . >/dev/null 2>&1 || die_usage "--json-schema is not valid JSON"
fi

cmd=(claude -p "$prompt"
  --model "$model"
  --output-format json
  --permission-mode "$permission_mode")

[ -n "$effort" ]           && cmd+=(--effort "$effort")
[ -n "$json_schema" ]      && cmd+=(--json-schema "$json_schema")
[ -n "$allowed_tools" ]    && cmd+=(--allowedTools "$allowed_tools")
[ -n "$disallowed_tools" ] && cmd+=(--disallowedTools "$disallowed_tools")
[ "$no_tools" -eq 1 ]      && cmd+=(--tools "")
[ -n "$fallback_model" ]   && cmd+=(--fallback-model "$fallback_model")
for d in ${add_dirs[@]+"${add_dirs[@]}"}; do cmd+=(--add-dir "$d"); done
[ ${#extra_args[@]} -gt 0 ] && cmd+=("${extra_args[@]}")

# Session state on disk only when the caller plans multi-turn.
if [ -n "$resume" ]; then
  cmd+=(--resume "$resume")
elif [ -z "$session_file" ]; then
  cmd+=(--no-session-persistence)
fi

stderr_file=$(mktemp)
trap 'rm -f "$stderr_file"' EXIT

out=$("${cmd[@]}" 2>"$stderr_file")
status=$?

# Check 1: process exit code.
if [ "$status" -ne 0 ]; then
  echo "claude-task.sh: claude exited $status — stderr follows. See references/errors.md" >&2
  cat "$stderr_file" >&2
  exit 2
fi

# Check 2: stdout must be the JSON envelope.
if ! echo "$out" | jq -e . >/dev/null 2>&1; then
  echo "claude-task.sh: stdout is not valid JSON — raw output and stderr follow." >&2
  echo "$out" >&2
  cat "$stderr_file" >&2
  exit 2
fi

if [ -n "$session_file" ]; then
  echo "$out" | jq -r '.session_id' > "$session_file"
fi

# Check 3: in-band error flag. Exit 0 from claude does NOT guarantee success.
if [ "$(echo "$out" | jq -r '.is_error')" = "true" ]; then
  echo "claude-task.sh: task failed in-band (is_error=true). Error text follows. See references/errors.md" >&2
  echo "$out" | jq -r '.result' >&2
  exit 3
fi

# Check 4: with --json-schema, the validated object must be present.
if [ -n "$json_schema" ]; then
  if ! echo "$out" | jq -e '.structured_output != null' >/dev/null 2>&1; then
    echo "claude-task.sh: structured_output missing despite --json-schema. See references/structured-output.md" >&2
    echo "$out" | jq -r '.result' >&2
    exit 5
  fi
  echo "$out" | jq '.structured_output'
else
  echo "$out" | jq -r '.result'
fi

# Check 5: permission denials mean the task may be incomplete.
if [ "$(echo "$out" | jq '.permission_denials | length')" -gt 0 ]; then
  echo "claude-task.sh: WARNING — tools were denied; result above may be incomplete. See references/permissions.md" >&2
  echo "$out" | jq '.permission_denials' >&2
  exit 4
fi

exit 0
