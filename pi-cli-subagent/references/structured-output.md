# Structured output: --json, the event stream, usage and cost

Read this when the wrapper exits 5, when you need machine-readable output, or when you need token/cost accounting.

## How --json works (wrapper)

pi has no server-side schema enforcement (no `--json-schema` equivalent). The wrapper's `--json` flag is prompt-enforced:

1. It appends "Output ONLY a single JSON value…" to your prompt.
2. It strips optional ```json fences from the output.
3. It validates the result with `jq -e .` and (optionally) `--require-keys`.
4. On failure it exits 5 with the raw output on stderr.

Because enforcement is by prompt, help the model succeed:

- **Show the exact shape in the prompt**, with an example: `Return {"files": ["src/a.go"]}`.
- **Keep the shape flat and small.** Deeply nested schemas fail more often, especially on `deepseek-v4-flash`.
- **Define the failure shape too**: "If nothing found, return {\"files\": []}."

## Exit 5 recovery

1. Read the raw output on stderr — usually the model added prose around valid JSON or renamed a key.
2. Tighten the prompt: restate the exact shape, add "no explanation before or after".
3. If it still fails after 2 retries, escalate the model: `--model deepseek-v4-pro`.

## The raw event stream: --mode json

Bypass the wrapper when you need per-event data (tool calls, token usage, cost). `pi -p --mode json` prints one JSON object per line (JSONL): `session`, `agent_start`, `turn_start`, `message_start`, `message_update` (streaming deltas), `message_end`, `turn_end`, `agent_end`.

Final answer text:

```bash
pi -p --mode json --no-session --model deepseek-v4-flash "..." \
  | jq -r 'select(.type=="agent_end") | .messages[-1].content[] | select(.type=="text") | .text'
```

Token usage and cost for the last turn (numbers in USD):

```bash
pi -p --mode json --no-session --model deepseek-v4-flash "..." \
  | jq 'select(.type=="turn_end") | .message.usage | {input, output, cacheRead, reasoning, cost: .cost.total}'
```

Tool calls made during the run:

```bash
... | jq -r 'select(.type=="message_end" and .message.role=="assistant")
             | .message.content[] | select(.type=="toolCall") | .name'
```

Notes:

- `message_update` events stream token-by-token deltas — huge output. Filter by `.type` immediately; never buffer the whole stream into a variable for large tasks.
- Assistant messages include a `thinking` content block (deepseek reasoning). The final answer is the `text` block.
- `--mode rpc` exists for bidirectional programmatic control; out of scope here.
