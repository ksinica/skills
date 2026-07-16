# Setup: install and authenticate the claude CLI

Read this when `claude` is not on PATH, `claude auth status` fails, or you are on a fresh machine.

## Install

```bash
# Preferred: official installer (macOS, Linux, WSL)
curl -fsSL https://claude.ai/install.sh | bash

# macOS alternative: Homebrew
brew install --cask claude-code

# Alternative if Node.js >= 18 is already present
npm install -g @anthropic-ai/claude-code
```

Verify:

```bash
claude --version
```

Expected: `2.1.x` or newer.

If the shell can't find `claude` right after the curl installer, it's in `~/.local/bin` — add that to PATH or open a new shell:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

## Authenticate

An unauthenticated `claude -p` fails or stalls. Verify:

```bash
claude auth status --json
```

Expected output (fields verified on CLI 2.1.187):

```json
{
  "loggedIn": true,
  "authMethod": "claude.ai",
  "email": "user@example.com",
  "subscriptionType": "team"
}
```

Check: `claude auth status --json | jq -r '.loggedIn'` must print `true`.

Warning: the field is `.loggedIn` (boolean). There is no `.account` field — do not read one.

If it prints `false`:

- Tell the user to run `claude auth login` (browser sign-in) or `claude setup-token` (long-lived token for CI, needs a subscription).
- Do NOT retry, do NOT work around it. There is no offline fallback. Report the failure and stop.

## Smoke test (optional, cheap ~$0.02)

```bash
scripts/claude-task.sh --model haiku --prompt "Reply with exactly: OK"
# → OK  (exit 0)
```
