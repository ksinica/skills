---
name: golang-serpent-cli
description: "Build idiomatic Go CLI applications using coder/serpent — thin main.go, one package per subcommand exposing New() *serpent.Command, a build package for ldflags-injected version metadata, and Handler closures that wrap errors at every boundary. Includes a step-by-step cobra→serpent migration with a full API mapping table. Use when creating, extending, reviewing, or migrating a Go CLI, when wiring up subcommands/flags/version, when code imports github.com/coder/serpent, or when asked to migrate off spf13/cobra."
user-invocable: true
license: MIT
compatibility: Go projects using github.com/coder/serpent.
allowed-tools: Read Edit Write Glob Grep Bash(go:*) Bash(golangci-lint:*) Bash(git:*) Agent AskUserQuestion
---

# golang-serpent-cli

`github.com/coder/serpent` is a typed, testable command framework (a fork of cobra). A CLI is a tree of `*serpent.Command` structs, each with a `Handler func(*serpent.Invocation) error`, assembled with `AddSubcommands`, invoked once from `main`.

Pick your task:

| Task | Go to |
|---|---|
| New CLI from scratch | §1 Scaffold, then §2–§5 templates |
| Add a subcommand/flag to existing CLI | Read existing tree first, copy its structure; §4, §6 |
| Migrate cobra → serpent | §9 Migration |
| Review a serpent CLI | §10 Mistakes table + §11 Verify |
| Wire real infrastructure (DB, server) | §8 Dependency injection |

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
| Version metadata | `build` package + ldflags (§2) |

Field-name doubts → read the source, don't guess: `Command`/`Invocation` in `command.go`, `Option` in `option.go`, value types in `values.go`.

## 1. Scaffold

Layout — one package per command; `main.go` stays declarative:

```
.
├── main.go                 # build root tree, invoke, exit — nothing else
├── pkg/
│   ├── build/build.go      # name/version via ldflags
│   └── cmd/
│       ├── run/cmd.go      # package run, exports New() *serpent.Command
│       ├── serve/cmd.go    # package serve (may host nested subcommands)
│       └── version/cmd.go  # package version
└── .goreleaser.yaml        # injects build.version
```

Steps:

```sh
go mod init github.com/you/myapp
go get github.com/coder/serpent@latest
mkdir -p pkg/build pkg/cmd/run pkg/cmd/version
```

Then create the files from §2–§5. Verify after scaffolding:

```sh
go build ./... && go vet ./...
./myapp --help        # tree renders, subcommands listed
```

## 2. build package (version/name)

`pkg/build/build.go` — unexported vars overwritten at link time, exported getters:

```go
// Package build provides build-time metadata for the application.
package build

var (
	name    = "myapp"
	version = "undefined"
)

// Name returns the application name.
func Name() string { return name }

// Version returns the application version.
func Version() string { return version }
```

Inject at build time:

```sh
go build -ldflags "-X github.com/you/myapp/pkg/build.version=$(git describe --tags --always)" .
```

```yaml
# .goreleaser.yaml
builds:
  - main: .
    flags: [-trimpath]
    ldflags:
      - -s -w -X github.com/you/myapp/pkg/build.version={{ .Version }}
```

Verify: `./myapp version` prints the injected value, not `undefined`.

Rules: lowercase vars, getters `Name()`/`Version()` (never `GetName()`); default `version = "undefined"`; never read these from flag/env at runtime.

## 3. Thin main.go

```go
package main

import (
	"fmt"
	"os"

	"github.com/coder/serpent"

	"github.com/you/myapp/pkg/build"
	"github.com/you/myapp/pkg/cmd/run"
	"github.com/you/myapp/pkg/cmd/version"

	// Register pluggable extensions via init().
	_ "github.com/you/myapp/pkg/extension/all"
)

func main() {
	cmd := &serpent.Command{
		Use:   build.Name(),
		Short: "One-line description",
		Long:  "Longer description shown in --help.",
	}
	cmd.AddSubcommands(
		run.New(),
		version.New(),
	)

	if err := cmd.Invoke().WithOS().Run(); err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}
}
```

`WithOS()` wires `os.Args`, real std streams, env, and a signal-cancelled context. `main` is the only place that calls `os.Exit`; no Handler ever does.

## 4. Leaf command

Each command package exports exactly one constructor: `New() *serpent.Command`. Package name = command verb.

```go
package run

import (
	"errors"
	"fmt"
	"io"
	"strings"

	"github.com/coder/serpent"

	"github.com/you/myapp/pkg/core"
)

// New returns a serpent command that executes a single interaction.
func New() *serpent.Command {
	return &serpent.Command{
		Use:   "run <config-file> [additional-config-files...]",
		Short: "Execute a single interaction from stdin",
		Long: `Reads input from stdin and streams the response to stdout.

Example:
  echo "hello" | myapp run config.yaml`,
		Handler: func(inv *serpent.Invocation) error {
			if len(inv.Args) == 0 {
				return errors.New("config file is required")
			}

			c, err := core.ReadConfig(inv.Args...)
			if err != nil {
				return fmt.Errorf("read config: %w", err)
			}

			b, err := io.ReadAll(inv.Stdin)
			if err != nil {
				return fmt.Errorf("read stdin: %w", err)
			}

			text := strings.TrimSpace(string(b))
			if text == "" {
				return errors.New("no input provided on stdin")
			}

			if err := c.Run(inv.Context(), text, inv.Stdout); err != nil {
				return fmt.Errorf("run: %w", err)
			}

			return nil
		},
	}
}
```

Rules — every Handler:
- `Use` documents positional grammar: `"run <config-file> [extra...]"`.
- Validate args first: `if len(inv.Args) == 0 { return errors.New("...") }`. Usage errors → `errors.New`, lowercase, no trailing punctuation; wrapping a failure → `fmt.Errorf("step: %w", err)` with a short lowercase step name (`"read config"`, no `failed to`).
- I/O only via `inv.Stdin`/`inv.Stdout`/`inv.Stderr` — never `os.Stdin`/`fmt.Println`. This is what makes commands testable.
- Context only via `inv.Context()`, propagated into everything that blocks.

The version command is the minimal leaf:

```go
package version

import (
	"fmt"

	"github.com/coder/serpent"

	"github.com/you/myapp/pkg/build"
)

// New returns a serpent command that prints the application version.
func New() *serpent.Command {
	return &serpent.Command{
		Use:   "version",
		Short: "Print the application version",
		Handler: func(inv *serpent.Invocation) error {
			_, err := fmt.Fprintln(inv.Stdout, build.Name(), build.Version())
			return err
		},
	}
}
```

## 5. Nested groups

A grouping command has NO Handler — only `Use`/`Short` and children. Children stay unexported; the package exports only the group `New()`.

```go
package serve

func newStdio() *serpent.Command { /* leaf with Handler */ }

func newMCP() *serpent.Command {
	cmd := &serpent.Command{Use: "mcp", Short: "Start an MCP server"}
	cmd.AddSubcommands(newStdio())
	return cmd
}

// New returns the parent "serve" command.
func New() *serpent.Command {
	cmd := &serpent.Command{Use: "serve", Short: "Run as a server"}
	cmd.AddSubcommands(newMCP())
	return cmd
}
```

Server handlers swallow the expected shutdown:

```go
if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
	return fmt.Errorf("listen: %w", err)
}
return nil
```

## 6. Flags (Options)

Declare serpent value-type vars at the top of `New()`, point `Value` at them. Serpent populates them before the Handler runs. Zero values compare cleanly (`serpent.String` == `""`); cast at the use site (`string(providerName)`).

```go
func New() *serpent.Command {
	var (
		providerName serpent.String
		modelName    serpent.String
		verbose      serpent.Bool
	)

	return &serpent.Command{
		Use:   "summarize [flags] <file|->",
		Short: "Run a transcript analysis pipeline",
		Options: serpent.OptionSet{
			{
				Name:          "provider",
				Flag:          "provider",
				FlagShorthand: "p",
				Default:       "openai",
				Description:   "LLM provider: openai, deepseek.",
				Value:         &providerName,
			},
			{
				Name:          "model",
				Flag:          "model",
				FlagShorthand: "m",
				Description:   "Default model (required).",
				Value:         &modelName,
			},
			{
				Name:        "verbose",
				Flag:        "verbose",
				Description: "Enable verbose logging.",
				Value:       &verbose,
			},
		},
		Handler: func(inv *serpent.Invocation) error {
			if modelName == "" {
				return errors.New("--model is required")
			}
			cfg := provider.Config{Provider: string(providerName), Model: string(modelName)}
			...
		},
	}
}
```

Rules:

| Rule | Detail |
|---|---|
| `Name` = `Flag`, kebab-case | `"api-key"` — CLI tokens, not Go identifiers |
| `FlagShorthand` | only for the few most-used flags |
| Defaults | `Default:` on the Option, never `if x == "" { x = ... }` in the Handler |
| Required flags | validate manually in Handler: `errors.New("--model is required")` (serpent's `Required: true` exists but is ignored when `Default` is set) |
| Env fallback | provider-specific → `os.Getenv(...)` in Handler; static → `Env: "MYAPP_MODEL"` on the Option |
| Options on a parent command | parsed for all descendants too (persistent-flag equivalent); a deeper duplicate flag overrides the shallow one |
| Rich config | config file parsed in the Handler; flags are for a handful of operational knobs |
| Native destination wanted | `Value: serpent.StringOf(&s)` where `s` is a plain `string` — used in migration (§9); declared-value-type form above is house style for new code |

## 7. Testing

Drive commands without a shell — everything flows through the `Invocation`:

```go
func TestRun(t *testing.T) {
	var out bytes.Buffer
	inv := run.New().Invoke("config.yaml")
	inv.Stdin = strings.NewReader("hello\n")
	inv.Stdout = &out
	require.NoError(t, inv.WithContext(context.Background()).Run())
	require.Contains(t, out.String(), "expected")
}
```

Test observable behavior (output, returned error), not Handler internals. `require` for control flow, `assert` for comparisons.

## 8. Dependency injection (samber/do)

For commands wiring real infrastructure, build the graph with `github.com/samber/do/v2`. Handler owns the injector lifetime; each package registers its own services.

Handler side:

```go
Handler: func(inv *serpent.Invocation) error {
	di := do.New()
	defer di.Shutdown() //nolint:errcheck // shutdown errors are non-actionable here

	do.ProvideValue(di, inv.Context())

	server.Provide(di)
	clickhouse.Provide(di)

	srv, err := do.Invoke[*server.Server](di)
	if err != nil {
		return fmt.Errorf("invoke server: %w", err)
	}
	if err := srv.Run(inv.Context()); err != nil {
		return fmt.Errorf("run server: %w", err)
	}
	return nil
},
```

Package side — one exported `Provide`, unexported factories:

```go
func provideServer(i do.Injector) (*Server, error) {
	cfg, err := do.Invoke[*Config](i)
	if err != nil {
		return nil, err // no wrapping inside the graph
	}
	return &Server{config: cfg}, nil
}

// Provide wires this package's services into the injector.
func Provide(i do.Injector) {
	do.Provide(i, provideConfig)
	do.Provide(i, provideServer)
}
```

Rules: factories return `(*T, error)` and propagate `do.Invoke` errors verbatim — wrap once at the Handler's `do.Invoke` call site. Cleanup is implicit: implement `ShutdownWithContext(context.Context) error` (or `Close()`) on the service and `defer di.Shutdown()` tears down in reverse order — no manual `defer close` chains. Handler invokes exactly one root service.

## 9. Migrating cobra → serpent

### 9.1 API mapping

| cobra | serpent |
|---|---|
| `&cobra.Command{...}` | `&serpent.Command{...}` |
| `Use`, `Short`, `Long`, `Aliases`, `Hidden` | same field names |
| `RunE: func(cmd *cobra.Command, args []string) error` | `Handler: func(inv *serpent.Invocation) error` |
| `Run:` (no error) | `Handler` returning `nil` |
| `args` parameter | `inv.Args` |
| `cmd.Context()` | `inv.Context()` |
| `cmd.InOrStdin()` / `OutOrStdout()` / `ErrOrStderr()` | `inv.Stdin` / `inv.Stdout` / `inv.Stderr` |
| `rootCmd.Execute()` / `ExecuteContext(ctx)` | `cmd.Invoke().WithOS().Run()` |
| `cmd.AddCommand(a, b)` | `cmd.AddSubcommands(a, b)` |
| `Args: cobra.ExactArgs(1)` | `Middleware: serpent.RequireNArgs(1)` |
| `Args: cobra.NoArgs` | `Middleware: serpent.RequireNArgs(0)` |
| `Args: cobra.RangeArgs(1, 3)` | `Middleware: serpent.RequireRangeArgs(1, 3)` |
| `PreRunE` / `PersistentPreRunE` | `Middleware:` (combine with `serpent.Chain(mw1, mw2)`) |
| `cmd.Flags().StringVarP(&s, "model", "m", "gpt", "desc")` | `serpent.Option{Flag: "model", FlagShorthand: "m", Default: "gpt", Description: "desc", Value: serpent.StringOf(&s)}` |
| `cmd.PersistentFlags().*` | same Option, placed on the parent command (descendants parse it too) |
| `BoolVar` / `Int64Var` / `DurationVar` / `StringSliceVar` | `serpent.BoolOf` / `Int64Of` / `DurationOf` / `StringArrayOf` |
| `IntVar` / `Int32Var` (no serpent equivalent) | `serpent.Int64Of(&i64)`, bounds-check + convert at use site |
| `cmd.MarkFlagRequired("model")` | manual check in Handler: `if s == "" { return errors.New("--model is required") }` |
| `viper.BindEnv("model", "MYAPP_MODEL")` | `Env: "MYAPP_MODEL"` on the Option |
| viper config file | `YAML:` key per Option + one `serpent.YAMLConfigPath` option, or parse config in Handler |
| `Version:` field / `--version` | `version` subcommand + `build` package (§2) |
| `SilenceUsage: true`, `SilenceErrors: true` | delete — serpent has no equivalent and doesn't spam usage on Handler errors |
| `cobra.CheckErr(err)` / `os.Exit` in RunE | return the error; only `main` prints and exits |
| `DisableFlagParsing: true` | `RawArgs: true` |
| `ValidArgsFunction` | `CompletionHandler` (skip unless completions are actually used) |
| `cobra.OnInitialize(initConfig)` | delete; do setup in Middleware or Handler |

### 9.2 Procedure

Migrate bottom-up: leaf commands → groups → main. One command per commit.

1. Add serpent: `go get github.com/coder/serpent@latest`.
2. Pick one leaf command. Rewrite per the mapping table into the §4 shape (constructor `New()`, own package if the cobra code was one fat file). Keep native `string`/`bool` flag vars and wrap them with `serpent.StringOf(&s)` etc. — smallest diff.
3. Move flag registrations from `init()`/`NewXCmd()` body into the `Options: serpent.OptionSet{...}` literal. Delete the `init()`.
4. Replace `RunE` body: `args` → `inv.Args`, `cmd.Context()` → `inv.Context()`, `fmt.Println`/`cmd.Println` → `fmt.Fprintln(inv.Stdout, ...)`.
5. After each command, verify: `go build ./... && go vet ./...`.
6. Repeat for parent groups (`AddCommand` → `AddSubcommands`), then rewrite `main.go` per §3 (`Execute()` → `Invoke().WithOS().Run()`).
7. Remove cobra (and viper if now unused):

```sh
go mod tidy
grep -rn "spf13/cobra\|spf13/viper" --include="*.go" . ; echo "exit=$?"   # want exit=1 (no matches)
```

8. Final verify:

```sh
go build ./... && go vet ./... && go test ./...
./myapp --help                # every former subcommand listed
./myapp <cmd> --help          # flags, shorthands, defaults match the cobra version
./myapp version
```

### 9.3 Migration gotchas

| Symptom | Fix |
|---|---|
| Flag ignored / “unknown flag” | Option missing `Flag:` field — `Name` alone doesn't register a CLI flag |
| Bool flag needs `--verbose=true` | use `serpent.Bool`/`BoolOf` (has `NoOptDefValue`), not a String |
| Persistent flag stopped working on children | move the Option to the parent command — children parse ancestor options automatically |
| `Required: true` never fires | `Required` is ignored when `Default` is set; validate in Handler instead |
| Ctrl-C no longer stops the app | Handler uses `context.Background()` — use `inv.Context()`, and confirm main calls `.WithOS()` |
| Usage text lost `cmd [flags] ARG` shape | serpent doesn't auto-append args — write the full grammar in `Use` yourself |
| `--version` flag gone | intentional: provide the `version` subcommand (§4) |

## 10. Common mistakes (build & review)

| Mistake | Do instead |
|---|---|
| `os.Exit`/`log.Fatal` inside a Handler | return an error; `main` is the only exit point |
| `os.Stdin`/`fmt.Println` in a Handler | `inv.Stdin` / `inv.Stdout` / `inv.Stderr` |
| `context.Background()` in a Handler | `inv.Context()` |
| returning raw `err` from deep calls | wrap once per boundary: `fmt.Errorf("step: %w", err)` |
| hardcoded version string | `build` package + `-X ...build.version=` ldflags |
| fat `main.go` with inline Handlers | one package per command, each exporting `New()` |
| grouping command with a Handler | grouping commands have no Handler — only children |
| skipping arg validation | `if len(inv.Args) == 0 { return errors.New(...) }` first |
| `http.ErrServerClosed` treated as failure | `errors.Is(err, http.ErrServerClosed)` → return nil |
| exported `NewStdio()` leaf in a group package | unexported `newStdio()`; export only the group `New()` |
| constructor named `NewCommand()`/`NewRunCmd()` | `New()` — the package name carries the verb (`run.New()`) |
| helper `runBuildAgent()` in `package run` | `buildAgent()` — don't repeat the package name |
| flag default via `if x == "" { x = ... }` | `Default:` on the Option |
| native var + manual pflag plumbing (new code) | declare `serpent.String`/`Bool`/`Int64` vars; cast at use site |
| hand-constructing DB/server in the Handler | samber/do graph: per-package `Provide`, `do.Invoke` one root (§8) |
| `do.New()` without `defer di.Shutdown()` | always defer it — reverse-order teardown |
| wrapping errors inside `provideX` factories | propagate verbatim; wrap once at the Handler's `do.Invoke` |

## 11. Verify checklist

Run after any change:

```sh
gofmt -l . && goimports -l .      # want: no output
go vet ./...
golangci-lint run
go test ./...
```

Then confirm by hand:
- [ ] `Use` documents positional grammar; `Short` is one line; `Long` has an example.
- [ ] Every fallible step wrapped with a short lowercase prefix.
- [ ] No `os.Exit` outside `main`; no `os.Std*`/`context.Background()` inside Handlers.
- [ ] `./app version` prints the ldflags-injected version.
