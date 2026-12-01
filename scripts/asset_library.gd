class_name AssetLibrary
extends RefCounted

## Drop-in asset lookup helper for future 3D models, props, and audio tracks.
## Any matching file added under res://assets/ automatically replaces procedural placeholders.

const MODEL_EXTENSIONS := [".tscn", ".scn", ".glb", ".gltf", ".fbx"]
const AUDIO_EXTENSIONS := [".ogg", ".wav", ".mp3"]


static func instantiate_character_model(role: String, explicit_scene: PackedScene = null, explicit_path: String = "") -> Node3D:
	if explicit_scene != null:
		var inst := explicit_scene.instantiate()
		if inst is Node3D:
			return inst as Node3D

	var candidates: Array[String] = []
	if not explicit_path.is_empty():
		candidates.append(explicit_path)
	for ext in MODEL_EXTENSIONS:
		candidates.append("res://assets/models/characters/%s%s" % [role, ext])
		candidates.append("res://assets/models/%s%s" % [role, ext])

	return _try_instantiate_first(candidates)


static func try_instantiate_prop(prop_key: String) -> Node3D:
	if prop_key.is_empty():
		return null
	var clean := prop_key.to_lower().replace(" ", "_")
	var candidates: Array[String] = []
	for ext in MODEL_EXTENSIONS:
		candidates.append("res://assets/models/props/%s%s" % [clean, ext])
	return _try_instantiate_first(candidates)


static func try_load_audio(audio_key: String) -> AudioStream:
	if audio_key.is_empty():
		return null
	for folder in ["res://assets/audio/music/", "res://assets/audio/sfx/", "res://assets/audio/"]:
		for ext in AUDIO_EXTENSIONS:
			var path := "%s%s%s" % [folder, audio_key, ext]
			if ResourceLoader.exists(path):
				var res := ResourceLoader.load(path)
				if res is AudioStream:
					return res as AudioStream
	return null


static func _try_instantiate_first(paths: Array[String]) -> Node3D:
	for p in paths:
		if p.is_empty() or not ResourceLoader.exists(p):
			continue
		var res := ResourceLoader.load(p)
		if res is PackedScene:
			var node := (res as PackedScene).instantiate()
			if node is Node3D:
				return node as Node3D
	return null
