extends GutTest
## Tests for JsonSchemaLite, the schema check applied to every structured reply.

const NPC_SCHEMA := {
	"type": "object",
	"properties": {
		"speech": {"type": "string", "minLength": 1},
		"mood": {"enum": ["calm", "angry"]},
		"gold": {"type": "integer", "minimum": 0, "maximum": 100},
		"actions": {"type": "array", "maxItems": 2, "items": {"type": "string"}},
	},
	"required": ["speech", "mood"],
	"additionalProperties": false,
}


func _check(value: Variant) -> String:
	return JsonSchemaLite.validate(value, NPC_SCHEMA)


func test_valid_value_passes() -> void:
	assert_eq(_check({"speech": "Hi", "mood": "calm", "gold": 5.0, "actions": ["wave"]}), "")


func test_missing_required_property() -> void:
	assert_string_contains(_check({"speech": "Hi"}), "missing required property \"mood\"")


func test_wrong_type_names_the_path() -> void:
	assert_string_contains(_check({"speech": 3.0, "mood": "calm"}), "$.speech: expected string")


func test_enum_mismatch() -> void:
	assert_string_contains(_check({"speech": "Hi", "mood": "sad"}), "not one of")


func test_integer_rejects_fraction() -> void:
	assert_string_contains(_check({"speech": "Hi", "mood": "calm", "gold": 1.5}), "expected integer")


func test_range_limits() -> void:
	assert_string_contains(_check({"speech": "Hi", "mood": "calm", "gold": 101.0}), "maximum")
	assert_string_contains(_check({"speech": "Hi", "mood": "calm", "gold": -1.0}), "minimum")


func test_additional_properties_false() -> void:
	assert_string_contains(_check({"speech": "Hi", "mood": "calm", "hp": 1.0}), "$.hp: unexpected property")


func test_array_items_and_size() -> void:
	assert_string_contains(_check({"speech": "Hi", "mood": "calm", "actions": ["a", 1.0]}), "$.actions[1]")
	assert_string_contains(_check({"speech": "Hi", "mood": "calm", "actions": ["a", "b", "c"]}), "more than 2")


func test_min_length() -> void:
	assert_string_contains(_check({"speech": "", "mood": "calm"}), "shorter than 1")


func test_top_level_type() -> void:
	assert_string_contains(_check(["not", "an", "object"]), "$: expected object, got array")


func test_type_list_and_null() -> void:
	var schema := {"type": ["string", "null"]}
	assert_eq(JsonSchemaLite.validate(null, schema), "")
	assert_eq(JsonSchemaLite.validate("x", schema), "")
	assert_ne(JsonSchemaLite.validate(1.0, schema), "")
