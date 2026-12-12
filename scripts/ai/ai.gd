extends Node
## The `AI` autoload: holds the active runtime AI provider.
##
## [codeblock]
## var result: AiResult = await AI.request(system_prompt, message, AiProvider.TIER_SMART, schema)
## [/codeblock]
##
## The provider is chosen by the ProjectSettings entry "rpg/ai/provider":
## "claude_cli" (the default) or "fake". The tier-to-model mapping is in
## "rpg/ai/models/fast" and "rpg/ai/models/smart" (CLI model aliases), the
## concurrency cap in "rpg/ai/max_concurrent", and the default timeout in
## "rpg/ai/timeout_sec".

const SETTING_PROVIDER := "rpg/ai/provider"
const SETTING_MAX_CONCURRENT := "rpg/ai/max_concurrent"
const SETTING_TIMEOUT := "rpg/ai/timeout_sec"
const PROVIDER_CLAUDE_CLI := "claude_cli"
const PROVIDER_FAKE := "fake"

var provider: AiProvider


func _ready() -> void:
	set_provider(create_provider(str(ProjectSettings.get_setting(SETTING_PROVIDER, PROVIDER_CLAUDE_CLI))))


## Sends a request to the active provider. See AiProvider.request.
func request(system_prompt: String, user_message: String, tier := AiProvider.TIER_FAST,
		schema := {}, timeout_sec := 0.0, on_partial := Callable()) -> AiResult:
	return await provider.request(system_prompt, user_message, tier, schema, timeout_sec, on_partial)


## Replaces the active provider (for example with a FakeAiProvider in tests).
## Requests still running on the old one are ended with an error.
func set_provider(new_provider: AiProvider) -> void:
	if provider != null:
		provider.queue_free()
	provider = new_provider
	add_child(provider)


## A new, configured provider of the given kind. An unknown kind falls back to
## the fake provider with a warning, so the game still runs.
static func create_provider(kind: String) -> AiProvider:
	var p: AiProvider
	match kind:
		PROVIDER_CLAUDE_CLI:
			var cli := ClaudeCliProvider.new()
			cli.load_settings()
			p = cli
		PROVIDER_FAKE:
			p = FakeAiProvider.new()
		_:
			push_warning("unknown AI provider \"%s\" in %s; using the fake provider" % [kind, SETTING_PROVIDER])
			p = FakeAiProvider.new()
	p.name = kind.to_pascal_case() + "Provider"
	p.max_concurrent = int(ProjectSettings.get_setting(SETTING_MAX_CONCURRENT, AiProvider.DEFAULT_MAX_CONCURRENT))
	p.default_timeout_sec = float(ProjectSettings.get_setting(SETTING_TIMEOUT, AiProvider.DEFAULT_TIMEOUT_SEC))
	return p
