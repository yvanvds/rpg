@tool
class_name KhrMeshQuantization
extends GLTFDocumentExtension
## Lets Godot read glTF files that require KHR_mesh_quantization: vertex
## data stored in integer types (#211; docs/DESIGN.md, "Hair and beards").
## The procedural hair (tools/blender/build_hair.py, tools/blender/
## glb_quantize.py) stores its shapes, normals and weights that way, at a
## third less size. Godot 4.8 decodes those types already but does not list
## the extension as supported, so it refuses such a file unless an extension
## claims it; this one only claims it.
##
## The editor plugin in addons/khr_mesh_quantization/ registers it for the
## import. Code that reads such a file at run time with GLTFDocument calls
## [method ensure_registered] first.
##
## [codeblock]
## KhrMeshQuantization.ensure_registered()
## GLTFDocument.new().append_from_file(path, state)
## [/codeblock]

const EXTENSION := "KHR_mesh_quantization"

static var _registered: KhrMeshQuantization


func _get_supported_extensions() -> PackedStringArray:
	return PackedStringArray([EXTENSION])


## Registers an instance with GLTFDocument, once per run. Returns it.
static func ensure_registered() -> KhrMeshQuantization:
	if _registered == null:
		_registered = KhrMeshQuantization.new()
		GLTFDocument.register_gltf_document_extension(_registered)
	return _registered


## Unregisters the instance [method ensure_registered] registered, if any.
static func unregister() -> void:
	if _registered != null:
		GLTFDocument.unregister_gltf_document_extension(_registered)
		_registered = null
