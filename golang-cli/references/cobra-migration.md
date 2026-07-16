# Migrating cobra → serpent

## 1. API mapping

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
| `Version:` field / `--version` | `version` subcommand + `build` package (see `scaffold.md`) |
| `SilenceUsage: true`, `SilenceErrors: true` | delete — serpent has no equivalent and doesn't spam usage on Handler errors |
| `cobra.CheckErr(err)` / `os.Exit` in RunE | return the error; only `main` prints and exits |
| `DisableFlagParsing: true` | `RawArgs: true` |
| `ValidArgsFunction` | `CompletionHandler` (skip unless completions are actually used) |
| `cobra.OnInitialize(initConfig)` | delete; do setup in Middleware or Handler |

## 2. Procedure

Migrate bottom-up: leaf commands → groups → main. One command per commit.

1. Add serpent: `go get github.com/coder/serpent@latest`.
2. Pick one leaf command. Rewrite per the mapping table into the leaf-command shape from `commands.md` (constructor `New()`, own package if the cobra code was one fat file). Keep native `string`/`bool` flag vars and wrap them with `serpent.StringOf(&s)` etc. — smallest diff.
3. Move flag registrations from `init()`/`NewXCmd()` body into the `Options: serpent.OptionSet{...}` literal. Delete the `init()`.
4. Replace `RunE` body: `args` → `inv.Args`, `cmd.Context()` → `inv.Context()`, `fmt.Println`/`cmd.Println` → `fmt.Fprintln(inv.Stdout, ...)`.
5. After each command, verify: `go build ./... && go vet ./...`.
6. Repeat for parent groups (`AddCommand` → `AddSubcommands`), then rewrite `main.go` per `scaffold.md` (`Execute()` → `Invoke().WithOS().Run()`).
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

## 3. Migration gotchas

| Symptom | Fix |
|---|---|
| Flag ignored / “unknown flag” | Option missing `Flag:` field — `Name` alone doesn't register a CLI flag |
| Bool flag needs `--verbose=true` | use `serpent.Bool`/`BoolOf` (has `NoOptDefValue`), not a String |
| Persistent flag stopped working on children | move the Option to the parent command — children parse ancestor options automatically |
| `Required: true` never fires | `Required` is ignored when `Default` is set; validate in Handler instead |
| Ctrl-C no longer stops the app | Handler uses `context.Background()` — use `inv.Context()`, and confirm main calls `.WithOS()` |
| Usage text lost `cmd [flags] ARG` shape | serpent doesn't auto-append args — write the full grammar in `Use` yourself |
| `--version` flag gone | intentional: provide the `version` subcommand (see `commands.md`) |
