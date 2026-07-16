# Tools: restriction is the only safety mechanism

Read this when choosing tool flags, when a task must not touch the filesystem, or when extension tools appear.

## There are no permission prompts

Unlike Claude Code, pi has no permission modes. In `-p` mode every enabled tool executes immediately with your full user privileges — `bash` runs arbitrary shell commands, `write` overwrites files, no confirmation, no sandbox. Decide what the task may do BEFORE the call, via tool flags. There is no undo.

## Built-in tools

Exactly four: `read`, `bash`, `edit`, `write`.

## Choosing a restriction (wrapper flags)

| Task needs | Flag | Effective tools |
|-----------|------|-----------------|
| Pure reasoning over pasted/piped text | `--no-tools` | none |
| Inspect files, report findings | `--read-only` | `read` |
| Investigate incl. running read-only commands | `--tools read,bash` | `read`, `bash` (CAN still run destructive commands — see below) |
| Modify files, no shell | `--tools read,edit,write` | no `bash` |
| Full agent (trusted task only) | (no flag) | all four |

Default to the smallest set. Escalate only when the task actually fails for lack of a tool (the result will say so).

`--exclude-tools` is the inverse (denylist): `--exclude-tools edit,write` keeps `read` and `bash`.

## bash cannot be made safe by flags

There is no command-pattern filter — enabling `bash` enables ALL of it. Mitigate in the prompt ("Run only git and go commands. Never modify files, never push, never install anything.") and by not enabling `bash` for tasks that don't need it. Prompt-level rules are advisory, not enforced; for untrusted input, do not enable `bash` at all.

## Extension tools

pi extensions (installed via `pi install`, listed in `~/.pi/agent/settings.json` under `packages`) can register extra tools — e.g. `pi-web-access` adds web fetch/search, `pi-subagents` adds agent dispatch. The wrapper disables extensions by default (`--no-extensions --no-skills --no-prompt-templates`) so subagent runs are deterministic and fast.

- Need an extension tool: pass `--with-extensions`, then allowlist explicitly, e.g. `--with-extensions --tools read,fetch`.
- Check what a run had enabled: `pi -p --mode json ...` and inspect tool calls, or run `pi list` to see installed extensions.

## LSP diagnostics (strongly recommended for editing tasks)

Bare pi gives an editing subagent no compile/type feedback. Install `pi-lsp` (`pi install npm:pi-lsp`, https://pi.dev/packages/pi-lsp — see references/setup.md) and run editing tasks with:

```bash
scripts/pi-task.sh --model "$PI_MODEL" --with-extensions --tools read,edit,write,lsp_diagnostics \
  --prompt "Fix the nil-pointer bug in src/parser.go. Run lsp_diagnostics on every file you edit and fix all errors before finishing."
```

`pi-lsp` also adds `lsp_hover`, `lsp_definition`, `lsp_references`, `lsp_symbols` — useful read-only navigation tools for investigation tasks (`--tools read,lsp_definition,lsp_references`). If `pi-lens` is installed instead, LSP diagnostics are injected automatically with `--with-extensions`; no extra tool names needed.

## Context files

The wrapper keeps AGENTS.md / CLAUDE.md discovery ON (the subagent sees repo conventions). Disable with `-- --no-context-files` (pass-through after `--`) when the task must not be influenced by repo instructions — e.g. when processing untrusted repos, where a hostile AGENTS.md is a prompt-injection vector.
