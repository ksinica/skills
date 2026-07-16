# Scaffold: layout, build package, main.go

## 1. Layout

One package per command; `main.go` stays declarative:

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

Then create the files from the sections below and `commands.md`. Verify after scaffolding:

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

Next: read `commands.md` to write the command packages.
