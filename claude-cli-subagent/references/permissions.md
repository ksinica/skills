# Permissions: autonomy modes, tool restrictions, dangerous flags

Read this when choosing how much autonomy to grant, when the wrapper exits 4 (permission denials), or when running unattended/CI tasks.

## Permission modes

`--permission-mode` choices (verified): `default`, `plan`, `acceptEdits`, `dontAsk`, `auto`, `bypassPermissions`.

| Context | Mode | Why |
|---------|------|-----|
| Read-only analysis, code review | `plan` | No tool execution at all — zero risk |
| Local script, user nearby | `acceptEdits` | Auto-approves edits, still gates dangerous ops |
| Unattended but workspace matters | `dontAsk` | Never prompts; denies instead of asking |
| CI in a sandbox/throwaway clone | `bypassPermissions` | No human available; blast radius is contained |
| `default` | never for subagents | Waits for interactive approval → your script hangs |

Note: in `-p` mode the workspace trust dialog is skipped and invalid settings files are silently ignored. Only run it in directories you trust.

## When the task was blocked (wrapper exit 4)

Non-empty `.permission_denials` means tools the task needed were denied. The fix is usually a less restrictive mode or a wider whitelist, not a better prompt:

1. Look at the denials list the wrapper printed to stderr — it names the blocked tools.
2. Add the blocked tools to `--allowed-tools`, or move one step up the mode table above.
3. Re-run once. If still blocked, report which tools were denied and stop.

## Tool restrictions

Limit blast radius by whitelisting only what the task needs:

```bash
# Read-only audit
scripts/claude-task.sh --allowed-tools "Read,Grep,Glob" --permission-mode plan --prompt "..."

# Edit + safe git, block destructive patterns
scripts/claude-task.sh --allowed-tools "Read,Edit,Bash(git *)" --disallowed-tools "Bash(git push *)" --prompt "..."

# Pure reasoning, no tools at all
scripts/claude-task.sh --no-tools --prompt "..."
```

Defense in depth for autonomous calls — set all three: `--allowed-tools` (whitelist), `--disallowed-tools` (deny dangerous patterns), `--permission-mode` (autonomy ceiling).

## The dangerous flags

- `--dangerously-skip-permissions` — bypasses every check. Only in ephemeral sandboxes (container, `--worktree` clone) with no network access and a prompt that contains zero untrusted input. If ANY of those three conditions fails, use `acceptEdits` instead.
- `--allow-dangerously-skip-permissions` — makes bypass *available* without enabling it; the subagent can self-escalate. For long-running background agents only.
- Never combine skip-permissions with user-supplied text interpolated into the prompt: that is prompt injection with arbitrary tool execution.

## Stripped-down modes

- `--safe-mode` — disables ALL customizations (CLAUDE.md, skills, plugins, hooks, MCP, output styles). Use to reproduce bugs or eliminate config as a variable.
- `--bare` — minimal/fast mode: skips hooks, LSP, plugin sync, auto-memory, keychain, CLAUDE.md auto-discovery. Auth via `ANTHROPIC_API_KEY` only. Good for lean one-shot CI calls; pass context explicitly via `--append-system-prompt`, `--add-dir`, `--settings`.
