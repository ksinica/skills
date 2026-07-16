# Review: common mistakes and verify checklist

## Common mistakes (build & review)

| Mistake | Do instead |
|---|---|
| `os.Exit`/`log.Fatal` inside a Handler | return an error; `main` is the only exit point |
| `os.Stdin`/`fmt.Println` in a Handler | `inv.Stdin` / `inv.Stdout` / `inv.Stderr` |
| `context.Background()` in a Handler | `inv.Context()` |
| returning raw `err` from deep calls | wrap once per boundary: `fmt.Errorf("step: %w", err)` |
| hardcoded version string | `build` package + `-X ...build.version=` ldflags (see `scaffold.md`) |
| fat `main.go` with inline Handlers | one package per command, each exporting `New()` |
| grouping command with a Handler | grouping commands have no Handler — only children |
| skipping arg validation | `if len(inv.Args) == 0 { return errors.New(...) }` first |
| `http.ErrServerClosed` treated as failure | `errors.Is(err, http.ErrServerClosed)` → return nil |
| exported `NewStdio()` leaf in a group package | unexported `newStdio()`; export only the group `New()` |
| constructor named `NewCommand()`/`NewRunCmd()` | `New()` — the package name carries the verb (`run.New()`) |
| helper `runBuildAgent()` in `package run` | `buildAgent()` — don't repeat the package name |
| flag default via `if x == "" { x = ... }` | `Default:` on the Option |
| native var + manual pflag plumbing (new code) | declare `serpent.String`/`Bool`/`Int64` vars; cast at use site |
| hand-constructing DB/server in the Handler | samber/do graph: per-package `Provide`, `do.Invoke` one root (see `dependency-injection.md`) |
| `do.New()` without `defer di.Shutdown()` | always defer it — reverse-order teardown |
| wrapping errors inside `provideX` factories | propagate verbatim; wrap once at the Handler's `do.Invoke` |

## Verify checklist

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
