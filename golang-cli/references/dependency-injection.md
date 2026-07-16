# Dependency injection (samber/do)

For commands wiring real infrastructure (DB, HTTP server, queues), build the graph with `github.com/samber/do/v2`. Handler owns the injector lifetime; each package registers its own services.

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

Rules:
- Factories return `(*T, error)` and propagate `do.Invoke` errors verbatim — wrap once at the Handler's `do.Invoke` call site.
- Cleanup is implicit: implement `ShutdownWithContext(context.Context) error` (or `Close()`) on the service and `defer di.Shutdown()` tears down in reverse order — no manual `defer close` chains.
- Handler invokes exactly one root service.
- Never `do.New()` without `defer di.Shutdown()`.
