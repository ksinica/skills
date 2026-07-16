# Commands: leaf commands, nested groups, testing

## Leaf command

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

## Nested groups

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

## Testing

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

If the command needs flags, read `flags.md` next.
