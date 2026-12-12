extends GutTest
## Tests for the `AI` autoload (scripts/ai/ai.gd).

const AiAutoload := preload("res://scripts/ai/ai.gd")


func test_autoload_uses_the_configured_provider() -> void:
	var ai := get_tree().root.get_node_or_null("AI")
	assert_not_null(ai, "AI autoload is registered")
	assert_eq(ProjectSettings.get_setting(AiAutoload.SETTING_PROVIDER), AiAutoload.PROVIDER_CLAUDE_CLI)
	assert_true(ai.provider is ClaudeCliProvider)
	assert_eq(ai.provider.max_concurrent, ProjectSettings.get_setting(AiAutoload.SETTING_MAX_CONCURRENT))


func test_create_fake_provider() -> void:
	var p: AiProvider = autofree(AiAutoload.create_provider(AiAutoload.PROVIDER_FAKE))
	assert_true(p is FakeAiProvider)


func test_unknown_provider_falls_back_to_fake() -> void:
	var p: AiProvider = autofree(AiAutoload.create_provider("carrier_pigeon"))
	assert_true(p is FakeAiProvider)


func test_request_goes_through_the_active_provider() -> void:
	var ai := get_tree().root.get_node("AI")
	var original: AiProvider = ai.provider
	ai.remove_child(original)
	var fake := FakeAiProvider.new()
	fake.replies = [{"text": "via autoload"}]
	ai.provider = fake
	ai.add_child(fake)

	var result: AiResult = await ai.request("s", "m")

	ai.set_provider(original)
	assert_true(result.ok)
	assert_eq(result.text, "via autoload")
