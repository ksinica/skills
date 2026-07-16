# Output: the JSON envelope, --json-schema, and stream formats

Read this when you need the raw envelope (bypassing the wrapper), when `structured_output` came back missing (wrapper exit 5), or when you need streaming progress.

## The JSON envelope

With `--output-format json`, claude's stdout is a single JSON object. The fields that matter (verified on 2.1.187):

```json
{
  "type": "result",
  "subtype": "success",
  "is_error": false,
  "result": "<the model's final text answer>",
  "structured_output": { "only": "present with --json-schema" },
  "session_id": "81b54c1a-...",
  "num_turns": 2,
  "permission_denials": [],
  "usage": { "input_tokens": 10, "output_tokens": 129 }
}
```

## Manual parsing (only when not using the wrapper)

`scripts/claude-task.sh` already does all of this. If you must call `claude -p` directly, perform ALL three checks — exit code 0 alone does NOT mean success:

```bash
OUT=$(claude -p "$PROMPT" --model sonnet --output-format json --no-session-persistence 2>stderr.log)
EXIT=$?

# 1. Check the process exit code
[ "$EXIT" -ne 0 ] && { cat stderr.log; exit 1; }

# 2. Check the in-band error flag (exit 0 does NOT guarantee success)
[ "$(echo "$OUT" | jq -r '.is_error')" = "true" ] && { echo "$OUT" | jq -r '.result'; exit 1; }

# 3. Extract what you need
echo "$OUT" | jq -r '.result'            # final answer (text)
echo "$OUT" | jq    '.structured_output'  # validated object (only with --json-schema)
echo "$OUT" | jq -r '.session_id'         # save this to resume later
echo "$OUT" | jq    '.permission_denials' # non-empty = task was blocked by permissions
```

Always capture stderr (`2>stderr.log`) — exit 0 can hide partial failures logged there.

## Structured output with --json-schema

When your script must parse fields, don't ask nicely — enforce a schema. The CLI validates the output and puts the parsed object in `.structured_output`:

```bash
claude -p "List exported Go functions in src/ that lack doc comments" \
  --model sonnet \
  --output-format json \
  --json-schema '{
    "type": "object",
    "properties": {
      "functions": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "file": {"type": "string"},
            "line": {"type": "number"},
            "name": {"type": "string"}
          },
          "required": ["file", "line", "name"]
        }
      }
    },
    "required": ["functions"]
  }' | jq '.structured_output.functions'
```

Warning: read `.structured_output` (already-parsed object), not `.result` — `.result` holds the same data as an escaped string and parsing it is a bug.

## When structured_output comes back missing (wrapper exit 5)

The schema was too loose or the task too hard. In order:

1. Tighten the `--json-schema`: add `required` on every level, constrain types.
2. Add `--effort high`.
3. Retry once. If still missing, report failure — do not fall back to parsing `.result` prose.

## Other output formats

| Format | When | How to consume |
|--------|------|----------------|
| `--output-format json` | Default choice for scripts | `jq` as above |
| `--output-format text` (CLI default) | Human will read it directly | stdout as-is |
| `--output-format stream-json` | Live progress in a pipeline | one JSON event per line; add `--include-partial-messages` for token-level chunks |
