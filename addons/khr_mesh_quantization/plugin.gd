@tool
extends EditorPlugin
## Registers KhrMeshQuantization (scripts/gltf/khr_mesh_quantization.gd) with
## the glTF importer while the editor runs, so files that require
## KHR_mesh_quantization (the procedural hair, #211) import. Enabled in
## project.godot; a headless --import loads it too.

## By path, not class name: on a fresh checkout the first import runs before
## the global class list exists.
const EXTENSION := preload("res://scripts/gltf/khr_mesh_quantization.gd")


func _enter_tree() -> void:
	EXTENSION.ensure_registered()


func _exit_tree() -> void:
	EXTENSION.unregister()
