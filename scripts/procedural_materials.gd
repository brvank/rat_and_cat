extends RefCounted

## Cached procedural PBR material & texture builders using Godot-native NoiseTexture2D
## and lightweight 64x64 geometric patterns for crisp surface detail on Mobile renderer.

static var _cache: Dictionary = {}


static func make_noise_pbr(
	key: String,
	c1: Color,
	c2: Color,
	roughness: float = 0.65,
	metallic: float = 0.0,
	freq: float = 0.06,
	uv_scale: Vector3 = Vector3(0.45, 0.45, 0.45),
	bump_strength: float = 2.8,
	noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH,
	fractal_octaves: int = 3
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var noise := FastNoiseLite.new()
	noise.seed = hash(key)
	noise.noise_type = noise_type
	noise.frequency = freq
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = fractal_octaves

	var grad := Gradient.new()
	grad.set_color(0, c1)
	grad.set_color(1, c2)

	var albedo_tex := NoiseTexture2D.new()
	albedo_tex.width = 192
	albedo_tex.height = 192
	albedo_tex.seamless = true
	albedo_tex.noise = noise
	albedo_tex.color_ramp = grad

	var norm_tex := NoiseTexture2D.new()
	norm_tex.width = 192
	norm_tex.height = 192
	norm_tex.seamless = true
	norm_tex.noise = noise
	norm_tex.as_normal_map = true
	norm_tex.bump_strength = bump_strength

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = albedo_tex
	mat.normal_enabled = true
	mat.normal_texture = norm_tex
	mat.normal_scale = 0.65
	mat.roughness = roughness
	mat.metallic = metallic
	mat.uv1_triplanar = true
	mat.uv1_scale = uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func make_wood_pbr(
	key: String,
	c1: Color,
	c2: Color,
	roughness: float = 0.56,
	uv_scale: Vector3 = Vector3(0.45, 0.45, 0.45),
	bump_strength: float = 3.2
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var noise := FastNoiseLite.new()
	noise.seed = hash(key)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 3

	var grad := Gradient.new()
	grad.set_color(0, c1)
	grad.set_color(1, c2)

	var albedo_tex := NoiseTexture2D.new()
	albedo_tex.width = 192
	albedo_tex.height = 192
	albedo_tex.seamless = true
	albedo_tex.noise = noise
	albedo_tex.color_ramp = grad

	var norm_tex := NoiseTexture2D.new()
	norm_tex.width = 192
	norm_tex.height = 192
	norm_tex.seamless = true
	norm_tex.noise = noise
	norm_tex.as_normal_map = true
	norm_tex.bump_strength = bump_strength

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = albedo_tex
	mat.normal_enabled = true
	mat.normal_texture = norm_tex
	mat.normal_scale = 0.7
	mat.roughness = roughness
	mat.uv1_triplanar = true
	# Stretch along one axis to read as wood grain
	mat.uv1_scale = Vector3(uv_scale.x * 1.9, uv_scale.y * 0.45, uv_scale.z * 1.9)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func make_tile_floor(
	key: String,
	c1: Color,
	c2: Color,
	grout: Color,
	tile_scale: float = 0.45,
	roughness: float = 0.46
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	const SZ := 64
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var norm := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var rough := Image.create(SZ, SZ, false, Image.FORMAT_L8)

	for y in SZ:
		for x in SZ:
			var qx := x % 32
			var qy := y % 32
			var is_grout := qx <= 1 or qy <= 1
			var tile_a := ((x / 32) + (y / 32)) % 2 == 0
			var jitter := sin(float(x) * 0.45 + float(y) * 0.35) * 0.015
			var col := grout if is_grout else (c1 if tile_a else c2)
			if not is_grout:
				# Subtle beveled edge highlight near grout
				if qx == 2 or qy == 2:
					col = col.lightened(0.08)
				elif qx == 31 or qy == 31:
					col = col.darkened(0.08)
				col = Color(clampf(col.r + jitter, 0.0, 1.0), clampf(col.g + jitter, 0.0, 1.0), clampf(col.b + jitter, 0.0, 1.0))
			img.set_pixel(x, y, col)

			var nx := 0.5
			var ny := 0.5
			if qx == 2:
				nx = 0.72
			elif qx == 31:
				nx = 0.28
			if qy == 2:
				ny = 0.72
			elif qy == 31:
				ny = 0.28
			norm.set_pixel(x, y, Color(nx, ny, 0.96))
			rough.set_pixel(x, y, Color(0.92, 0.92, 0.92) if is_grout else Color(roughness, roughness, roughness))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(norm)
	mat.normal_scale = 0.75
	mat.roughness_texture = ImageTexture.create_from_image(rough)
	mat.roughness = 1.0
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(tile_scale, tile_scale, tile_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func make_plank_floor(
	key: String,
	c1: Color,
	c2: Color,
	seam: Color,
	uv_scale: float = 0.35,
	roughness: float = 0.52
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	const SZ := 64
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var norm := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)

	for y in SZ:
		var plank_row := y / 16
		var py := y % 16
		var stagger := (plank_row % 2) * 32
		for x in SZ:
			var px := (x + stagger) % 64
			var is_seam := py == 0 or px == 0
			var tone_shift := ((plank_row * 7 + ((x + stagger) / 64) * 13) % 3) * 0.04
			var grain := sin(float(y) * 1.4 + sin(float(x) * 0.25) * 1.8) * 0.025
			var base := c1.lerp(c2, float(plank_row % 2) * 0.65 + tone_shift)
			var col := seam if is_seam else Color(
				clampf(base.r + grain, 0.0, 1.0),
				clampf(base.g + grain * 0.85, 0.0, 1.0),
				clampf(base.b + grain * 0.7, 0.0, 1.0)
			)
			img.set_pixel(x, y, col)
			var ny := 0.5
			if py == 1:
				ny = 0.68
			elif py == 15:
				ny = 0.32
			norm.set_pixel(x, y, Color(0.5, ny, 0.96))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(norm)
	mat.normal_scale = 0.7
	mat.roughness = roughness
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func make_brick_mat(
	key: String,
	brick_a: Color,
	brick_b: Color,
	mortar: Color,
	uv_scale: float = 0.55
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	const SZ := 64
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var norm := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)

	for y in SZ:
		var row := y / 16
		var ry := y % 16
		var offset := (row % 2) * 16
		for x in SZ:
			var rx := (x + offset) % 32
			var is_mortar := ry <= 1 or rx <= 1
			var idx := (row * 5 + ((x + offset) / 32) * 3) % 4
			var bcol := brick_a.lerp(brick_b, float(idx) / 3.0)
			img.set_pixel(x, y, mortar if is_mortar else bcol)
			var nx := 0.5
			var ny := 0.5
			if not is_mortar:
				if rx == 2:
					nx = 0.75
				elif rx == 31:
					nx = 0.25
				if ry == 2:
					ny = 0.75
				elif ry == 15:
					ny = 0.25
			norm.set_pixel(x, y, Color(nx, ny, 0.94))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(norm)
	mat.normal_scale = 0.9
	mat.roughness = 0.84
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func make_fur_mat(key: String, c1: Color, c2: Color, roughness: float = 0.76) -> StandardMaterial3D:
	return make_noise_pbr(key, c1, c2, roughness, 0.0, 0.18, Vector3(3.2, 3.2, 3.2), 2.4, FastNoiseLite.TYPE_CELLULAR, 2)


static func make_metal_mat(key: String, c1: Color, c2: Color, roughness: float = 0.30, metallic: float = 0.72) -> StandardMaterial3D:
	return make_noise_pbr(key, c1, c2, roughness, metallic, 0.09, Vector3(1.6, 0.35, 1.6), 1.4, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 2)
