class_name CampaignAtlas
extends RefCounted

const ROOT := "res://assets_improved/pixel_kit/campaign"

static var _cache: Dictionary = {}
static var _textures: Dictionary = {}
static var _loaded: Dictionary = {}
static var _event_textures: Dictionary = {}


static func event_texture(image_name: String, prefer_x3: bool = false) -> Texture2D:
	var variant := image_name + "_x3" if prefer_x3 else image_name
	if _event_textures.has(variant):
		return _event_textures[variant]
	var file_name := variant + ".png"
	var texture := load(ROOT + "/events/" + file_name) as Texture2D
	if texture != null:
		_event_textures[variant] = texture
	return texture


static func frame_texture(atlas_name: String, key: String) -> Texture2D:
	var cache_key := atlas_name + "/" + key
	if _cache.has(cache_key):
		return _cache[cache_key]
	if not _loaded.has(atlas_name):
		_load_atlas(atlas_name)
	if not _loaded.get(atlas_name, false):
		return null
	var frames: Dictionary = _loaded.get(atlas_name + "_frames", {})
	var frame_data: Variant = frames.get(key)
	if typeof(frame_data) != TYPE_DICTIONARY:
		return null
	var rect: Dictionary = frame_data.get("frame", {})
	var texture: Texture2D = _textures.get(atlas_name)
	if texture == null:
		return null
	var atlas_texture := AtlasTexture.new()
	atlas_texture.atlas = texture
	atlas_texture.region = Rect2(
			float(rect.get("x", 0)), float(rect.get("y", 0)),
			float(rect.get("w", 0)), float(rect.get("h", 0)))
	_cache[cache_key] = atlas_texture
	return atlas_texture


static func _load_atlas(atlas_name: String) -> void:
	var json_path := ROOT + "/" + atlas_name + ".json"
	var image_path := ROOT + "/" + atlas_name + ".png"
	var file := FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		push_warning("CampaignAtlas: missing metadata " + json_path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("CampaignAtlas: invalid metadata " + json_path)
		return
	var texture := load(image_path) as Texture2D
	if texture == null:
		push_warning("CampaignAtlas: missing texture " + image_path)
		return
	_textures[atlas_name] = texture
	_loaded[atlas_name] = true
	_loaded[atlas_name + "_frames"] = parsed.get("frames", {})
