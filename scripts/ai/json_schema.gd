class_name JsonSchemaLite
extends RefCounted
## A small JSON Schema checker for runtime AI replies.
##
## The engine never trusts the model's output (see docs/design/runtime-ai.md,
## "AI proposes, engine disposes"), so every structured reply is checked here
## even when the provider already enforced the schema.
##
## Supported keywords: type (a name or a list of names), enum, const,
## properties, required, additionalProperties (bool or schema), items,
## minItems, maxItems, minLength, maxLength, minimum, maximum. Other keywords
## are ignored. Values are what JSON.parse_string returns: every number is a
## float, so "integer" means a float with no fractional part.


## Returns "" when [param value] matches [param schema], otherwise a readable
## description of the first mismatch.
static func validate(value: Variant, schema: Dictionary) -> String:
	return _check(value, schema, "$")


static func _check(value: Variant, schema: Dictionary, path: String) -> String:
	if schema.has("type"):
		var types: Array = schema.type if schema.type is Array else [schema.type]
		var matched := false
		for t in types:
			if _is_type(value, str(t)):
				matched = true
				break
		if not matched:
			return "%s: expected %s, got %s" % [path, " or ".join(types.map(str)), _type_name(value)]

	if schema.has("const") and not _json_equal(value, schema.const):
		return "%s: expected %s" % [path, JSON.stringify(schema.const)]

	if schema.has("enum"):
		var found := false
		for option in schema.enum:
			if _json_equal(value, option):
				found = true
				break
		if not found:
			return "%s: %s is not one of %s" % [path, JSON.stringify(value), JSON.stringify(schema.enum)]

	if value is String:
		if schema.has("minLength") and value.length() < int(schema.minLength):
			return "%s: shorter than %d characters" % [path, int(schema.minLength)]
		if schema.has("maxLength") and value.length() > int(schema.maxLength):
			return "%s: longer than %d characters" % [path, int(schema.maxLength)]

	if value is float or value is int:
		if schema.has("minimum") and value < float(schema.minimum):
			return "%s: %s is below the minimum %s" % [path, value, schema.minimum]
		if schema.has("maximum") and value > float(schema.maximum):
			return "%s: %s is above the maximum %s" % [path, value, schema.maximum]

	if value is Dictionary:
		var properties: Dictionary = schema.get("properties", {})
		for key in schema.get("required", []):
			if not value.has(key):
				return "%s: missing required property \"%s\"" % [path, key]
		for key in value:
			var child_path := "%s.%s" % [path, key]
			if properties.has(key):
				var err := _check(value[key], properties[key], child_path)
				if err != "":
					return err
			elif schema.has("additionalProperties"):
				var extra: Variant = schema.additionalProperties
				if extra is bool and not extra:
					return "%s: unexpected property" % child_path
				if extra is Dictionary:
					var err := _check(value[key], extra, child_path)
					if err != "":
						return err

	if value is Array:
		if schema.has("minItems") and value.size() < int(schema.minItems):
			return "%s: fewer than %d items" % [path, int(schema.minItems)]
		if schema.has("maxItems") and value.size() > int(schema.maxItems):
			return "%s: more than %d items" % [path, int(schema.maxItems)]
		if schema.get("items") is Dictionary:
			for i in value.size():
				var err := _check(value[i], schema.items, "%s[%d]" % [path, i])
				if err != "":
					return err

	return ""


static func _is_type(value: Variant, type_name: String) -> bool:
	match type_name:
		"object":
			return value is Dictionary
		"array":
			return value is Array
		"string":
			return value is String
		"boolean":
			return value is bool
		"null":
			return value == null
		"number":
			return value is float or value is int
		"integer":
			return value is int or (value is float and is_finite(value) and value == floorf(value))
	return false


static func _type_name(value: Variant) -> String:
	if value == null:
		return "null"
	if value is Dictionary:
		return "object"
	if value is Array:
		return "array"
	if value is String:
		return "string"
	if value is bool:
		return "boolean"
	if value is float or value is int:
		return "number"
	return type_string(typeof(value))


static func _json_equal(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b
