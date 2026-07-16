---
name: golang-deslop
description: Remove non-idiomatic AI-generated patterns ("slop") from Go code. Use whenever writing, reviewing, or refactoring Go code - especially code produced by an AI agent. Trigger on "deslop", "make this idiomatic", "clean up this Go code", "Go code review", or before committing generated Go code. Covers nil slices, interface{} vs any, context misuse, Get-prefixed getters, giant functions, fire-and-forget goroutines, error wrapping and cardinality, panic vs error, bare type assertions, no-timeout HTTP clients, integer narrowing, cramped code lacking vertical whitespace, and modern Go 1.22-1.26 idioms.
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
| `fmt.Errorf("msg")` no format args | `errors.New("msg")` |
| `err == pgx.ErrNoRows` | `errors.Is(err, pgx.ErrNoRows)` |
| `e, ok := err.(*MyErr)` | `var e *MyErr; errors.As(err, &e)` |
| collect loop errors by hand | `errors.Join(errs...)` |
| `cancel()` called later in function | `defer cancel()` on the next line |
| `v := x.(T)` bare assertion | `v, ok := x.(T)` + handle `!ok` (also in tests) |
| `http.DefaultClient` / `http.Get(url)` | `&http.Client{Timeout: 10 * time.Second}` |
| `int32(n)` from int/int64 | bounds-check first, return error on overflow |
| `json.NewDecoder(r.Body)` in handler | wrap first: `http.MaxBytesReader(w, r.Body, 1<<20)` |
| `v, _ := strconv.Atoi(s)` (any parse func) | handle the error — zero value corrupts silently |
| `math.Pow(2, float64(n))` backoff | `min(base<<n, maxBackoff)` |

## 3. Naming table

| WRONG | RIGHT |
|---|---|
| `GetUser(id)` getter | `User(id)` (keep `Get` only to match external API) |
| single-method interface `fetchConfig` | method + `-er`: `configFetcher` |
| bool field `ready` | `isReady` (`is`/`has`/`can` prefix) |
| `NotFoundErr` | `ErrNotFound` (sentinel: `Err` prefix) |
| error string `"Not Ready."` | `"store: not ready"` (lowercase, no punctuation, pkg prefix) |
| `Url`, `Id`, `Json` | `URL`, `ID`, `JSON` |
| receiver `this`/`self`/`manager` | 1-2 letters, same on every method: `m` |
| `Point{1, 2}` | `Point{X: 1, Y: 2}` |

## 4. Functions

- Max 4 parameters. 5+ → one config struct: `func New(cfg ServerConfig) *Server`.
- N scalar fields of one entity → pass the entity: `Upsert(ctx, *User)`.
- One function, one job. >50 lines doing decode+validate+upsert+reload = split it.
- Switch with many cases, each with own logic → one method per case.
- Same 5-line block in N handlers → one helper, N calls.
- `if` body ends in `return`/`continue`/`break` → delete the `else`, outdent. Error check first, happy path unindented.

## 5. Errors

- Never silently drop an error. Discarding requires a comment:

```go
_, _ = w.Write([]byte("ok")) // best-effort: status already sent
```

- No IDs/keys/paths/IPs inside error strings. Static message; variable data goes to `slog` attrs:

```go
return fmt.Errorf("storage: put %s: %w", key, err)   // WRONG
return fmt.Errorf("storage: put: %w", err)           // RIGHT
slog.Error("put failed", slog.String("key", key), slog.Any("error", err))
```

- `%w` internally; `%v` at boundaries (`status.Errorf`, HTTP body).
- Failure callers must detect → sentinel + wrap: `var ErrInvalidTable = errors.New("db: invalid table")` then `fmt.Errorf("%w: %s", ErrInvalidTable, table)`.
- `panic` only for init-time programmer errors. Expected failure (marshal, I/O, bad input) → return error.

## 6. Goroutines

- Every goroutine needs an exit path. `go SaveThread(store, t)` with no ctx/timeout = leak. Wrap: ctx with timeout, log the error.
- `go f()` inside a loop needs a bound: `sem := make(chan struct{}, 16)` or worker pool.
- `go http.ListenAndServe(...)` = leak. Keep the `*http.Server`, call `srv.Shutdown(ctx)` on `<-ctx.Done()`.
- Never hold a mutex across network I/O: read under lock → unlock → I/O → relock to write.
- Long-lived server worker goroutine: `defer func() { if r := recover(); r != nil { slog.Error("worker panicked", slog.Any("r", r), slog.String("stack", string(debug.Stack()))) } }()`. Short-lived goroutines: let it crash.
- Buffer sizes need a comment: `make(chan T, 128) // one per client, max 128`.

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
user, err := s.db.CreateUser(r.Context(), req.Name)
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
grep -rn 'fmt\.Errorf("[^%"]*")' --include='*.go' .   # no format args → errors.New
grep -rn 'Errorf(".*%[sdqv].*%w' --include='*.go' .   # variable data wrapped into error string
grep -rn 'panic(' --include='*.go' .                  # only init-time programmer errors
grep -rn 'http\.DefaultClient\|http\.Get(' --include='*.go' .   # no-timeout client
grep -rnE '^\s*\w+ :?= \w+\.\([*A-Za-z]' --include='*.go' .     # bare type assertion, no comma-ok
grep -rnE ', _ :?= ' --include='*.go' .               # discarded return — needs comment
```

Vertical space — review each hit; fix where the next line is a distinct logical step:

```bash
# blank line missing after if err != nil { ... } block
find . -name '*.go' ! -name '*_test.go' -exec awk '
  FNR == 1 { in_err = 0; closed = 0 }
  closed && FNR == closed + 1 {
    if ($0 !~ /^[[:space:]]*$/ && $0 !~ /^[[:space:]]*\}/)
      printf "%s:%d: no blank line after if err != nil block\n", FILENAME, FNR
    closed = 0
  }
  /^[[:space:]]*if err != nil \{$/ { in_err = 1; next }
  in_err && /^[[:space:]]*\}$/ { in_err = 0; closed = FNR }
' {} + | head -20
```

Ignored (don't flag): end-of-function returns, happy-path inside the same `if {}` block, closures where the return is the closure's last line.
