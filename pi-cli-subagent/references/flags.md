# Flags: raw pi options not surfaced by the wrapper

Read this only when the wrapper's options are not enough. Pass raw flags through the wrapper after `--`:

```bash
scripts/pi-task.sh --model "$PI_MODEL" --read-only --prompt "..." -- --no-context-files --verbose
```

## Core (relevant to subagent use)

| Flag | Purpose |
|------|---------|
| `-p`, `--print` | Non-interactive: process the prompt and exit. The wrapper always sets this |
| `--mode text\|json\|rpc` | Output mode. `json` = JSONL event stream (references/structured-output.md); `rpc` = bidirectional protocol |
| `--provider <name>` / `--api-key <key>` | Override provider / key for one call |
| `--model <pattern>` | Model pattern or ID; supports `provider/id` and `:<thinking>` suffix (`provider/model:xhigh`) |
| `--thinking off\|minimal\|low\|medium\|high\|xhigh` | Reasoning effort (some providers collapse adjacent levels — SKILL.md) |
| `--system-prompt <text>` | REPLACE the default coding-agent system prompt (rarely what you want) |
| `--append-system-prompt <text\|file>` | Append to the system prompt — the right way to add standing rules; repeatable |
| `@<file>` (positional) | Attach file contents to the message (wrapper: `--file`) |
| `--list-models [search]` | List configured models |

## Tools and inputs

| Flag | Purpose |
|------|---------|
| `--tools`, `-t <list>` | Allowlist (built-in + extension + custom names) |
| `--exclude-tools`, `-xt <list>` | Denylist |
| `--no-tools`, `-nt` | Disable all tools |
| `--no-builtin-tools`, `-nbt` | Disable built-ins, keep extension/custom tools |
| `--no-context-files`, `-nc` | Skip AGENTS.md / CLAUDE.md discovery (untrusted repos) |
| `--no-extensions` `-ne` / `--no-skills` `-ns` / `--no-prompt-templates` `-np` / `--no-themes` | Disable discovery of each resource type (wrapper default, except themes) |
| `--extension`, `-e <path>` / `--skill <path>` | Load a specific extension/skill file even with discovery off; repeatable |
| `--approve`, `-a` / `--no-approve`, `-na` | Trust / ignore project-local `.pi/` files for this run (a repo's own extensions run code — do not `-a` untrusted repos) |
| `--offline` | Skip startup network operations (update checks) |

## Sessions

| Flag | Purpose |
|------|---------|
| `--no-session` | Ephemeral run (wrapper default) |
| `--session-id <id>` | Use exact session ID, creating it if missing (wrapper: `--session-id`) |
| `--session <path\|id>` / `--session-dir <dir>` | Use a specific session file / storage directory |
| `--continue`, `-c` | Continue the most recent session in this cwd |
| `--resume`, `-r` | Interactive session picker — do NOT use in scripts |
| `--fork <path\|id>` | Branch a session into a new one |
| `--name`, `-n <name>` | Human-readable session name |
| `--export <file>` | Export a session to HTML |

## Maintenance commands

`pi install <source>` / `pi remove <source>` / `pi list` — manage extension packages. `pi update self` — update pi. `pi config` — interactive TUI (not for scripts).
