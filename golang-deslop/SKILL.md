---
name: golang-deslop
description: Remove non-idiomatic AI-generated patterns ("slop") from Go code. Use whenever writing, reviewing, or refactoring Go code - especially code produced by an AI agent. Trigger on "deslop", "make this idiomatic", "clean up this Go code", "Go code review", or before committing generated Go code. Covers nil slices, interface{} vs any, context misuse, Get-prefixed getters, giant functions, fire-and-forget goroutines, cramped code lacking vertical whitespace, and modern Go 1.22-1.26 idioms.
---

# golang-deslop

Apply every rule below to Go code you write or review. Then run the Verify commands.

## 1. Slices returned or serialized must never be nil

Nil slice → JSON `null`, not `[]`.

```go
var out []*T                 // WRONG if returned/marshaled
out := make([]*T, 0, len(rows))  // RIGHT
```

## 2. Rewrite table

| WRONG | RIGHT |
|---|---|
| `interface{}` | `any` |
| `map[string]any` payload with known fields | typed struct |
| `context.Background()` in HTTP handler | `r.Context()` |
| `context.Background()` in gRPC handler | stream/request ctx |
| `context.Background()` when `ctx` param exists | derive from `ctx` |
| `context.Background()` in tests | `t.Context()` |
| `for i := 0; i < n; i++` | `for i := range n` |
| `sort.Slice(s, less)` | `slices.SortFunc(s, cmp)` |
| `sort.SliceStable` | `slices.SortStableFunc` |
| `sort.Strings(s)` | `slices.Sort(s)` |
| `if x == "" { x = "d" }` | `x = cmp.Or(x, "d")` |
| `if v > cap { v = cap }` | `v = min(v, cap)` |
| `if v < lo { v = lo }` | `v = max(v, lo)` |
| `for _, p := range strings.Split(s, ",")` | `for p := range strings.SplitSeq(s, ",")` |
| `strings.Replace(s, a, b, -1)` | `strings.ReplaceAll(s, a, b)` |
| chained `strings.ReplaceAll` calls | one `strings.NewReplacer(...).Replace(s)` |
| hand-rolled sortedKeys(m) | `slices.Sorted(maps.Keys(m))` |
| `tc := tc` / `i := i` before closure | delete (Go 1.22+) |
| `wg.Add(1); go func(){ defer wg.Done(); f() }()` | `wg.Go(f)` (Go 1.25+) |
| `for i := 0; i < b.N; i++` in benchmark | `for b.Loop()` (Go 1.24+) |
| `defer srv.Close()` in test | `t.Cleanup(srv.Close)` |

## 3. Naming table

| WRONG | RIGHT |
|---|---|
| `GetZone(id)` getter | `Zone(id)` (keep `Get` only to match external API) |
| single-method interface `eventVars` | method + `-er`: `headerGetter` |
| bool field `ready` | `isReady` (`is`/`has`/`can` prefix) |
| `NotFoundErr` | `ErrNotFound` (sentinel: `Err` prefix) |
| error string `"Not Ready."` | `"numdb: not ready"` (lowercase, no punctuation, pkg prefix) |
| `Url`, `Id`, `Json` | `URL`, `ID`, `JSON` |
| receiver `this`/`self`/`manager` | 1-2 letters, same on every method: `m` |
| `Point{1, 2}` | `Point{X: 1, Y: 2}` |

## 4. Functions

- Max 4 parameters. 5+ → one config struct: `func New(cfg AgentConfig) *Agent`.
- N scalar fields of one entity → pass the entity: `Upsert(ctx, *RouteLogic)`.
- One function, one job. >50 lines doing decode+validate+upsert+reload = split it.
- Switch with many cases, each with own logic → one method per case.
- Same 5-line block in N handlers → one helper, N calls.
- `if` body ends in `return`/`continue`/`break` → delete the `else`, outdent. Error check first, happy path unindented.

## 5. Errors

- Never silently drop an error. Discarding requires a comment:

```go
_, _ = w.Write([]byte("ok")) // best-effort: status already sent
```

## 6. Goroutines

- Every goroutine needs an exit path. `go SaveThread(store, t)` with no ctx/timeout = leak. Wrap: ctx with timeout, log the error.
- `go f()` inside a loop needs a bound: `sem := make(chan struct{}, 16)` or worker pool.
- `go http.ListenAndServe(...)` = leak. Keep the `*http.Server`, call `srv.Shutdown(ctx)` on `<-ctx.Done()`.
- Never hold a mutex across network I/O: read under lock → unlock → I/O → relock to write.
- Buffer sizes need a comment: `make(chan T, 128) // one per zone, max 128`.

## 7. Declarations: group into blocks

Scattered `x := 0` / `var y = "s"` setup locals → one `var (...)` block (`:=` becomes `=`; zero-values like `err error` join it). Keep `:=` for mid-function results (`v, err := do()`).

```go
var (
    a       = 0
    count   = int64(0)
    name    = "something"
    retries = 3
)
```

Constants: `const (...)` blocks, **one block per theme** (timeouts, header names, table names). One giant mixed block is as bad as scattered one-liners.

```go
const (
    defaultTimeout = 30 * time.Second
    maxRetries     = 3
)

const (
    headerTenantID  = "X-Tenant-ID"
    headerRequestID = "X-Request-ID"
)
```

## 8. Vertical space

Blank line between logical steps (decode / validate / act / respond). Specifically:

- Blank line AFTER each `if err != nil { return }` block.
- NO blank line between a call and its `if err != nil` check.
- Blank line between declaration block and the logic using it, and before a final `return`.
- One blank line max.

```go
zone, err := s.db.CreateZone(r.Context(), req.Name)
if err != nil {
    http.Error(w, "internal error", http.StatusInternalServerError)
    return
}

w.WriteHeader(http.StatusCreated)
```

## 9. Imports: 3 groups, blank-line separated

stdlib / third-party / this module. Enforce with `goimports -local <module>`.

## Verify

Run after every edit; fix all findings:

```bash
gofmt -l .          # must print nothing
go vet ./...
go build ./... && go test ./...
golangci-lint run ./...   # if available
```

Slop greps — each must return nothing or only commented/justified hits:

```bash
grep -rn 'interface{}' --include='*.go' .
grep -rn 'context.Background()' --include='*.go' .
grep -rn 'sort\.\(Slice\|Strings\)' --include='*.go' .
grep -rn 'func Get[A-Z]' --include='*.go' .
grep -rn '^const [a-zA-Z]' --include='*.go' .   # scattered consts
```
