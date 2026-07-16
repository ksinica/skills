# Setup: install, authenticate, verify

Read this when `pi` is not on PATH, the preflight fails, or you are configuring a fresh machine.

## 1. Install pi

macOS (Homebrew):

```bash
brew install pi-coding-agent
```

Any platform (npm, requires Node 20+):

```bash
npm install -g @earendil-works/pi-ai
```

Update an existing install:

```bash
pi update self
```

Verify:

```bash
which pi && pi --version
```

Expected: a path and a version like `0.80.3`. This skill was verified against 0.80.x.

## 2. Install jq

The wrapper script needs it: `brew install jq` (macOS) or `apt-get install -y jq` (Debian/Ubuntu).

## 3. Authenticate a provider

pi ships with built-in providers (Anthropic, OpenAI, Google, ...) and supports custom ones. Interactive setup: `pi config` (TUI — not for scripts). For API-key providers, pi reads the key from an environment variable — the standard one for built-ins (e.g. `$ANTHROPIC_API_KEY`, `$OPENAI_API_KEY`), or whatever variable `~/.pi/agent/models.json` names for a custom provider:

```bash
[ -n "$YOUR_PROVIDER_API_KEY" ] && echo AUTH_OK || echo "MISSING — export it or add it to your shell profile"
```

Never echo the key itself; only test that it is set. Keys for OAuth-style or stored-key providers live in `~/.pi/agent/auth.json` (mode 600 — never print its contents).

## 4. Provider and model configuration

Custom providers/models live in `~/.pi/agent/models.json`. Example — an OpenAI-compatible provider (here DeepSeek, models `deepseek-v4-flash` and `deepseek-v4-pro`):

```json
{
  "providers": {
    "deepseek": {
      "baseUrl": "https://api.deepseek.com",
      "api": "openai-completions",
      "apiKey": "$DEEPSEEK_API_KEY",
      "models": [ { "id": "deepseek-v4-pro", ... }, { "id": "deepseek-v4-flash", ... } ]
    }
  }
}
```

Defaults (default provider/model/thinking) live in `~/.pi/agent/settings.json`, but they only affect interactive pi — the wrapper requires an explicit `--model provider/id` on every call, so wrapper behavior never depends on local defaults.

## 5. Recommended: LSP diagnostics for editing tasks

Bare pi has only `read`/`bash`/`edit`/`write` — no compiler feedback. Without an LSP extension, a subagent can write code that does not even compile and report success. Check and install:

```bash
pi list | grep -qE 'pi-lsp|pi-lens' || pi install npm:pi-lsp
```

`pi-lsp` (https://pi.dev/packages/pi-lsp) adds `lsp_diagnostics`, `lsp_hover`, `lsp_definition`, `lsp_references`, and `lsp_symbols` tools plus automatic diagnostics after every edit. It works with any LSP server via config in `~/.pi/agent/lsp.json` (global) or `.pi/lsp.json` (project) — examples exist for gopls, pyright, and clangd. `pi-lens` is a heavier alternative that bundles LSP with formatting, linting, and test running; if either is installed, the check above passes.

Note: the wrapper disables extensions by default. For editing tasks where diagnostics matter, pass `--with-extensions` — see references/tools.md.

## 6. End-to-end verification

```bash
pi --list-models                   # must list the model(s) you intend to use
scripts/pi-task.sh --model "$PI_MODEL" --no-tools --prompt "Reply with exactly: OK"
```

Expected: model table, then `OK` with exit 0. A `401` on the second command means the API key is set but invalid — get a new key; do not retry.
