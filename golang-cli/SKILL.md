---
name: golang-cli
description: "Opinionated Golang CLI application development using coder/serpent — thin main.go, one package per subcommand exposing New() *serpent.Command, a build package for ldflags-injected version metadata, Handler closures that wrap errors at every boundary, and samber/do dependency injection. Includes a step-by-step cobra→serpent migration with a full API mapping table. Use when creating, extending, reviewing, or migrating a Go CLI, when wiring up subcommands/flags/version, when code imports github.com/coder/serpent, or when asked to migrate off spf13/cobra."
user-invocable: true
license: MIT
compatibility: Go projects using github.com/coder/serpent.
allowed-tools: Read Edit Write Glob Grep Bash(go:*) Bash(golangci-lint:*) Bash(git:*) Agent AskUserQuestion
---

# golang-cli

This is an OPINIONATED skill. It prescribes one way to build Go CLIs: `github.com/coder/serpent` (a typed, testable fork of cobra), one package per subcommand, ldflags version injection, and samber/do for dependency injection. Do not substitute cobra, urfave/cli, or stdlib flag — if the user wants a different framework, say so and stop using this skill.

A serpent CLI is a tree of `*serpent.Command` structs, each with a `Handler func(*serpent.Invocation) error`, assembled with `AddSubcommands`, invoked once from `main`.

## Task routing

Find your task in this table. Read ONLY the listed reference files, in order. Each file is in the `references/` directory next to this SKILL.md.

| Task | Read |
|---|---|
| New CLI from scratch | `references/scaffold.md`, then `references/commands.md`, then `references/flags.md` |
| Add a subcommand to an existing CLI | read the existing command tree first, copy its structure; then `references/commands.md` |
| Add or change flags | `references/flags.md` |
| Write tests for commands | `references/commands.md` (§Testing) |
| Wire real infrastructure (DB, server) | `references/dependency-injection.md` |
| Migrate cobra → serpent | `references/cobra-migration.md` |
| Review a serpent CLI | `references/review.md` |

## Quick reference (verified against serpent source)

| Concern | API |
|---|---|
| Command struct | `&serpent.Command{Use, Aliases, Short, Long, Hidden, Options, Middleware, Handler}` |
| Handler | `func(inv *serpent.Invocation) error` |
| Subcommands | `cmd.AddSubcommands(child1.New(), child2.New())` |
| Run from main | `cmd.Invoke().WithOS().Run()` |
| Positional args | `inv.Args` (`[]string`, remaining after flags) |
| I/O | `inv.Stdin`, `inv.Stdout`, `inv.Stderr` |
| Context (signal-aware via `WithOS`) | `inv.Context()` |
| Arg count enforcement | `Middleware: serpent.RequireNArgs(1)` / `serpent.RequireRangeArgs(1, 3)` |
| Chain middleware | `serpent.Chain(mw1, mw2)` |
| Flag option | `serpent.Option{Name, Flag, FlagShorthand, Env, YAML, Default, Required, Description, Value}` |
| Flag value types | `serpent.String`, `Bool`, `Int64`, `Float64`, `Duration`, `URL`, `StringArray`, `Enum`, `HostPort`, `Regexp`, `YAMLConfigPath` |
| Native destinations | `serpent.StringOf(&s)`, `BoolOf(&b)`, `Int64Of(&i)`, `DurationOf(&d)`, `StringArrayOf(&ss)`, `EnumOf(&s, "a", "b")` |
| Unparsed args (no flag parsing) | `RawArgs: true` |

Field-name doubts → read the serpent source, don't guess: `Command`/`Invocation` in `command.go`, `Option` in `option.go`, value types in `values.go`.

## Non-negotiable rules

These apply to every task. The reference files repeat them with examples.

1. `main` is the only place that calls `os.Exit`. Handlers return errors.
2. Handlers use `inv.Stdin`/`inv.Stdout`/`inv.Stderr` — never `os.Stdin` or `fmt.Println`. This is what makes commands testable.
3. Handlers use `inv.Context()` — never `context.Background()`.
4. Wrap every fallible step once: `fmt.Errorf("step: %w", err)` with a short lowercase step name (`"read config"`, no `failed to`).
5. One package per command; each exports exactly one constructor `New() *serpent.Command`.
6. Version comes from the `build` package via ldflags, never hardcoded.

## Verify after every change

```sh
gofmt -l . && goimports -l .      # want: no output
go build ./... && go vet ./...
golangci-lint run
go test ./...
./myapp --help                    # tree renders, subcommands listed
```
