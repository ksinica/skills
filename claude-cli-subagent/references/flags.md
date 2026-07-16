# Flag cheatsheet (all verified on claude CLI 2.1.187)

The wrapper `scripts/claude-task.sh` covers the common flags. For anything else, pass raw flags after `--`, or call `claude -p` directly with these:

```
claude -p "<prompt>"
  --model <haiku|sonnet|opus|fable|full-name>   # capability/cost tier
  --effort <low|medium|high|xhigh|max>          # reasoning budget
  --output-format <text|json|stream-json>       # json for scripts
  --json-schema '<schema>'                      # → .structured_output
  --permission-mode <plan|acceptEdits|dontAsk|auto|bypassPermissions|default>
  --fallback-model <model[,model]>              # overload fallback (print mode only)
  --no-session-persistence                      # no disk state, no resume (print mode only)
  --resume <session_id>                         # continue a prior session
  --fork-session                                # branch instead of extend on resume
  --allowedTools "<list>"                       # tool whitelist
  --disallowedTools "<list>"                    # tool denylist
  --tools ""                                    # disable all tools
  --add-dir <path...>                           # grant extra directory access
  --append-system-prompt <text>                 # add role/context to system prompt
  --worktree [name]                             # isolated git worktree
  --bg                                          # detached background agent
  --bare                                        # minimal fast mode (API-key auth only)
  --safe-mode                                   # strip all customizations
  --dangerously-skip-permissions                # sandbox only! see references/permissions.md
  --allow-dangerously-skip-permissions          # bypass available, not default
```

Notes:
- `-p` / `--print` is mandatory for subagent use. Without it, claude opens an interactive TUI and your script hangs.
- `--no-session-persistence` and `--fallback-model` only work together with `-p`.
- Piped stdin is appended to the prompt as context.
