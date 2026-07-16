# Flags (Options)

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
| Native destination wanted | `Value: serpent.StringOf(&s)` where `s` is a plain `string` — used in cobra migration; declared-value-type form above is house style for new code |
